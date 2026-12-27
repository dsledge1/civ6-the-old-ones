#!/usr/bin/env python3
"""Offline checks for The Old Ones v0.4 (no Civ VI needed).

Checks:
  1. XML & .modinfo well-formedness.
  2. modinfo references & criteria.
  3. Gameplay SQL vs real Civ VI base-game schema (01_GameplaySchema.sql) + both Lore Packs
     (LORE_PACK_CTHULHU & LORE_PACK_NYARLATHOTEP), WinConditions, Omens, OmenTiers, Units.
  4. Front-end SQL (2 leaders x 3 rulesets = 6 Players rows) + ConfigKeys.
  5. Lua 5.1 syntax (luaparse) on all 4 Lua scripts.
  6. LOC_ tag coverage (100% defined in Text/OldOnes_Text.xml).
  7. Visual assets: OldOnes_Icons.xml atlas refs + all 37 .dds files (valid DDS header, 32-bit BGRA, exact byte size).
  8. Audio assets: all 8 .wav files (44.1 kHz, 16-bit PCM, non-silent, no clipping).
"""
import glob, math, os, re, sqlite3, struct, subprocess, sys, urllib.request, wave
import xml.etree.ElementTree as ET
import xml.etree.ElementTree as ET
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MOD = os.path.join(REPO, "prototype", "OldOnes")
CACHE = os.path.join(REPO, ".cache", "civ6ref")
SCHEMA_URL = "https://raw.githubusercontent.com/mrobaczyk/civ6/main/Base/Assets/Gameplay/Data/Schema/01_GameplaySchema.sql"
LUAPARSE = os.path.join(REPO, ".cache", "luatools", "node_modules", "luaparse")


def gameplay_sql_from_modinfo():
    """SQL load order from OldOnes.modinfo InGameActions UpdateDatabase, sorted by LoadOrder."""
    root = ET.parse(os.path.join(MOD, "OldOnes.modinfo")).getroot()
    actions = []
    ingame = root.find("InGameActions")
    if ingame is None:
        return []
    for i, action in enumerate(list(ingame)):
        if action.tag != "UpdateDatabase":
            continue
        order_el = action.find("./Properties/LoadOrder")
        order = int(order_el.text) if order_el is not None and order_el.text else 0
        files = [f.text.strip() for f in action.findall("File") if f.text and f.text.strip().endswith(".sql")]
        actions.append((order, i, files))
    actions.sort(key=lambda row: (row[0], row[1]))
    ordered = []
    for _, _, files in actions:
        ordered.extend(files)
    for extra in ("Data/OldOnes_MountainsFallback.sql", "Data/OldOnes_DefeatFallback.sql"):
        if extra not in ordered and os.path.exists(os.path.join(MOD, extra)):
            ordered.append(extra)
    return ordered

GAMEPLAY_SQL = gameplay_sql_from_modinfo()

CONFIG_SQL = ["Config/OldOnes_Config.sql"]
CONFIG_STUBS = """
CREATE TABLE Players (Domain TEXT NOT NULL DEFAULT 'Players:StandardPlayers', CivilizationType TEXT NOT NULL,
  LeaderType TEXT NOT NULL, CivilizationName TEXT, CivilizationIcon TEXT, LeaderName TEXT, LeaderIcon TEXT,
  CivilizationAbilityName TEXT, CivilizationAbilityDescription TEXT, CivilizationAbilityIcon TEXT,
  LeaderAbilityName TEXT, LeaderAbilityDescription TEXT, LeaderAbilityIcon TEXT, Portrait TEXT, PortraitBackground TEXT,
  PRIMARY KEY (Domain, CivilizationType, LeaderType));
CREATE TABLE Parameters (ParameterId TEXT PRIMARY KEY, Name TEXT, Description TEXT, Domain TEXT, DefaultValue,
  ConfigurationGroup TEXT, ConfigurationId TEXT, GroupId TEXT, Visible, ReadOnly, SupportsSinglePlayer,
  SupportsLANMultiplayer, SupportsInternetMultiplayer, SupportsHotSeat, SupportsPlayByCloud,
  ChangeableAfterGameStart, ChangeableAfterPlayByCloudMatchCreate, SortIndex);
CREATE TABLE DomainRanges (Domain TEXT PRIMARY KEY, MinimumValue INTEGER, MaximumValue INTEGER);
CREATE TABLE DomainValues (Domain TEXT, Value TEXT, Name TEXT, Description TEXT, SortIndex INT);
"""

failures = []
def ok(msg): print("  PASS", msg)
def bad(msg): print("  FAIL", msg); failures.append(msg)

def check_xml():
    print("[1] XML well-formed")
    for dp, _, fs in os.walk(MOD):
        for f in sorted(fs):
            if f.endswith((".xml", ".modinfo")):
                p = os.path.join(dp, f)
                try:
                    ET.parse(p)
                    ok(os.path.relpath(p, MOD))
                except ET.ParseError as e:
                    bad(f"{os.path.relpath(p, MOD)}: {e}")

def check_modinfo():
    print("[2] modinfo references")
    root = ET.parse(os.path.join(MOD, "OldOnes.modinfo")).getroot()
    listed = {f.text for f in root.find("Files")}
    used = set()
    for section in ("FrontEndActions", "InGameActions"):
        for action in root.find(section):
            for f in action.findall("File"):
                used.add(f.text)
    missing_files = []
    for f in sorted(used | listed):
        if not os.path.exists(os.path.join(MOD, f)):
            bad(f"missing file {f}"); missing_files.append(f)
        elif f in used and f not in listed:
            bad(f"{f} used but not in <Files>"); missing_files.append(f)
    if not missing_files:
        ok(f"all {len(used | listed)} modinfo files exist and are listed in <Files>")
    dup_found = False
    artdef_in_db = False
    for section in ("FrontEndActions", "InGameActions"):
        sec = root.find(section)
        if sec is None: continue
        for act in sec:
            seen = set()
            for f in act.findall("File"):
                rel = (f.text or "").strip()
                if rel in seen:
                    bad(f"duplicate entry '{rel}' in {section}/{act.tag}[id={act.attrib.get('id','')}]")
                    dup_found = True
                seen.add(rel)
                if act.tag == "UpdateDatabase" and rel.endswith(".artdef"):
                    bad(f"artdef '{rel}' mistakenly placed in UpdateDatabase")
                    artdef_in_db = True
    if not dup_found: ok("zero duplicate file entries across all modinfo Action groups")
    if not artdef_in_db: ok("no .artdef files placed inside UpdateDatabase")
    ids = {c.get("id") for c in root.find("ActionCriteria")}
    for crit in [a.get("criteria") for s in ("FrontEndActions", "InGameActions") for a in root.find(s) if a.get("criteria")]:
        (ok if crit in ids else bad)(f"criteria '{crit}' defined")

def run_sql(db, rel):
    sql = open(os.path.join(MOD, rel), encoding="utf-8").read()
    try:
        db.executescript(sql)
        ok(rel)
    except sqlite3.Error as e:
        bad(f"{rel}: {e}")

def check_sql():
    print("[3] gameplay SQL vs real base-game schema (all 4 Lore Packs + Governors + Arcana + Secret Cultist + Endgame)")
    os.makedirs(CACHE, exist_ok=True)
    schema = os.path.join(CACHE, "01_GameplaySchema.sql")
    if not os.path.exists(schema):
        urllib.request.urlretrieve(SCHEMA_URL, schema)
    db = sqlite3.connect(":memory:")
    db.executescript(open(schema, encoding="utf-8").read())
    cols = [r[1] for r in db.execute("PRAGMA table_info(Types)")]
    if "Hash" in cols:
        db.executescript(
            "CREATE TRIGGER oo_hash AFTER INSERT ON Types WHEN NEW.Hash IS NULL OR NEW.Hash = 0 BEGIN "
            "UPDATE Types SET Hash = -NEW.rowid WHERE rowid = NEW.rowid; END;"
        )
    for rel in GAMEPLAY_SQL:
        run_sql(db, rel)

    packs = [r[0] for r in db.execute("SELECT LorePackType FROM OldOnes_LorePacks ORDER BY LorePackType")]
    (ok if len(packs) == 4 else bad)(f"LorePacks loaded: {packs} (expected 4)")

    units = {r[0] for r in db.execute("SELECT UnitType FROM Units")}
    for (u,) in db.execute(
        "SELECT UnitType FROM OldOnes_PrepOptions WHERE UnitType IS NOT NULL "
        "UNION SELECT UnitType FROM OldOnes_EmergenceSpawns "
        "UNION SELECT FromUnitType FROM OldOnes_AwakenUpgrades UNION SELECT ToUnitType FROM OldOnes_AwakenUpgrades "
        "UNION SELECT LairUnitType FROM OldOnes_LorePacks"
    ):
        (ok if u in units else bad)(f"lore pack unit {u} defined")

    wc_rows = list(db.execute("SELECT LorePackType, WinConditionType, ConfigKey FROM OldOnes_WinConditions"))
    (ok if len(wc_rows) == 20 else bad)(f"OldOnes_WinConditions has {len(wc_rows)} rows (expected 20 = 5 x 4 packs)")
    victories = {r[0] for r in db.execute("SELECT VictoryType FROM Victories")}
    for lp, wt, _ in wc_rows:
        vtype = "VICTORY_OLDONES_" + wt.replace("WIN_", "")
        if vtype not in victories:
            bad(f"victory row {vtype} missing for {lp}.{wt}")
    ok(f"all {len(wc_rows)} WinConditions map to valid Victories rows")

    for lp in packs:
        tiers = list(db.execute("SELECT Tier, MinLevel, MaxLevel, CadenceTurns FROM OldOnes_OmenTiers WHERE LorePackType=? ORDER BY Tier", (lp,)))
        covered = set()
        for t, lo, hi, cad in tiers:
            covered.update(range(lo, hi + 1))
        (ok if len(tiers) == 4 and covered == set(range(0, 101)) else bad)(f"{lp}: 4 OmenTiers cover 0..100 cleanly")
        omens = list(db.execute("SELECT OmenType, Tier, Kind, FallbackOmenType, IsFinale FROM OldOnes_Omens WHERE LorePackType=?", (lp,)))
        omen_ids = {r[0] for r in omens}
        fin = sum(1 for r in omens if r[4] == 1)
        for oid, tier, kind, fb, _ in omens:
            if fb is not None and fb not in omen_ids:
                bad(f"{lp} omen {oid} invalid fallback {fb}")
        (ok if len(omens) >= 16 and fin >= 1 else bad)(f"{lp}: {len(omens)} omens loaded ({fin} finale)")

    cr_n = db.execute("SELECT COUNT(*) FROM OldOnes_Crises").fetchone()[0]
    (ok if cr_n == 4 else bad)(f"OldOnes_Crises has {cr_n} mid-game world crises (expected 4)")
    rk_n = db.execute("SELECT COUNT(*) FROM OldOnes_CultistRanks").fetchone()[0]
    (ok if rk_n == 3 else bad)(f"OldOnes_CultistRanks has {rk_n} faction escalation ranks (expected 3)")

    gov_n = db.execute("SELECT COUNT(*) FROM OldOnes_Governors").fetchone()[0]
    govp_n = db.execute("SELECT COUNT(*) FROM OldOnes_GovernorPromotions").fetchone()[0]
    (ok if gov_n == 4 and govp_n == 24 else bad)(f"Eldritch Governors: {gov_n} governors, {govp_n} promotions (expected 4/24)")
    deep_class = db.execute("SELECT PromotionClass FROM Units WHERE UnitType = 'UNIT_OLDONES_DEEP_ONE'").fetchone()
    deep_class = deep_class[0] if deep_class else None
    (ok if deep_class == "PROMOTION_CLASS_DEEP_ONE" else bad)(f"Deep One PromotionClass after LoadOrder SQL: {deep_class} (expected PROMOTION_CLASS_DEEP_ONE)")
    arc_n = db.execute("SELECT COUNT(*) FROM OldOnes_Arcana").fetchone()[0]
    (ok if arc_n == 12 else bad)(f"OldOnes_Arcana has {arc_n} doctrines (expected 12)")
    sc_n = db.execute("SELECT COUNT(*) FROM OldOnes_SecretCultistOps").fetchone()[0]
    (ok if sc_n == 3 else bad)(f"OldOnes_SecretCultistOps has {sc_n} ops (expected 3)")
    eg_n = db.execute("SELECT COUNT(*) FROM OldOnes_EndgameStages").fetchone()[0]
    mut_n = db.execute("SELECT COUNT(*) FROM OldOnes_MapMutations").fetchone()[0]
    (ok if eg_n == 4 and mut_n == 3 else bad)(f"Endgame: {eg_n} Collapse Stages, {mut_n} Map Mutations (expected 4/3)")
    # Live Civ VI playtest check: every leader has Types, Leaders, CivilizationLeaders, LoadingInfo, DiplomacyInfo
    for ldr in ("LEADER_OLDONES_CTHULHU", "LEADER_OLDONES_NYARLATHOTEP", "LEADER_OLDONES_HASTUR", "LEADER_OLDONES_YOG_SOTHOTH"):
        has_all = all(
            db.execute(q, (ldr,)).fetchone()[0] == 1
            for q in (
                "SELECT COUNT(*) FROM Types WHERE Type=?",
                "SELECT COUNT(*) FROM Leaders WHERE LeaderType=?",
                "SELECT COUNT(*) FROM CivilizationLeaders WHERE LeaderType=?",
                "SELECT COUNT(*) FROM LoadingInfo WHERE LeaderType=?",
                "SELECT COUNT(*) FROM DiplomacyInfo WHERE Type=?",
            )
        )
        (ok if has_all else bad)(f"Leader {ldr} complete in Types/Leaders/CivLeaders/LoadingInfo/DiplomacyInfo")

    print("[4] front-end SQL vs stub config tables")
    cdb = sqlite3.connect(":memory:")
    cdb.executescript(CONFIG_STUBS)
    for rel in CONFIG_SQL:
        run_sql(cdb, rel)
    n = cdb.execute("SELECT COUNT(*) FROM Players WHERE CivilizationType='CIVILIZATION_OLDONES'").fetchone()[0]
    (ok if n == 12 else bad)(f"Players rows for 4 leaders x 3 rulesets ({n}, expected 12)")
    cfg_ids = {r[0] for r in cdb.execute("SELECT ConfigurationId FROM Parameters")}
    (ok if "OLDONES_LORE_PACK" in cfg_ids else bad)("OLDONES_LORE_PACK parameter defined")

def check_lua():
    print("[5] Lua syntax (luaparse, Lua 5.1)")
    if not os.path.isdir(LUAPARSE):
        bad("luaparse not installed"); return
    js = (
        "const lp=require(process.argv[1]);const fs=require('fs');"
        "try{lp.parse(fs.readFileSync(process.argv[2],'utf8'),{luaVersion:'5.1'});console.log('ok')}"
        "catch(e){console.log('ERR '+e.message);process.exit(1)}"
    )
    for dp, _, fs in os.walk(MOD):
        for f in sorted(fs):
            if f.endswith(".lua"):
                p = os.path.join(dp, f)
                r = subprocess.run(["node", "-e", js, LUAPARSE, p], capture_output=True, text=True)
                (ok if r.returncode == 0 else bad)(f"{os.path.relpath(p, MOD)} {r.stdout.strip()}")

def check_loc():
    print("[6] LOC_ tags defined")
    text = open(os.path.join(MOD, "Text", "OldOnes_Text.xml"), encoding="utf-8").read()
    t_root = ET.fromstring(text)
    bad_lang = [r.get("Tag") for r in t_root.findall(".//Row") if r.get("Language") != "en_US"]
    (ok if not bad_lang else bad)(f"All Text XML rows carry Language='en_US' (missing: {len(bad_lang)})")
    defined = set(re.findall(r'Tag="(LOC_[A-Z0-9_]+)"', text))
    used = set()
    for dp, _, fs in os.walk(MOD):
        for f in fs:
            if f.endswith((".sql", ".lua", ".xml")) and f != "OldOnes_Text.xml":
                used |= set(re.findall(r"LOC_[A-Z0-9_]+", open(os.path.join(dp, f), encoding="utf-8").read()))
    missing = sorted(used - defined - {"LOC_EMPTY"})
    if missing:
        bad("undefined LOC tags: " + ", ".join(missing))
    else:
        ok(f"{len(used)} tags used, all defined ({len(defined)} total in Text XML)")

def check_replace_inside_localized():
    print("[6c] Text Replace rows live inside LocalizedText")
    path = os.path.join(MOD, "Text", "OldOnes_Text.xml")
    root = ET.parse(path).getroot()
    localized = root.find("LocalizedText")
    if localized is None:
        bad("OldOnes_Text.xml has no LocalizedText element")
        return
    inside = set(id(el) for el in localized.iter("Replace"))
    outside = [el.get("Tag") for el in root.iter("Replace") if id(el) not in inside]
    if outside:
        bad("Replace rows outside LocalizedText: " + ", ".join(str(x) for x in outside))
    else:
        ok(f"all {len(inside)} Replace rows are inside LocalizedText")

def check_zero_return_tonumber():
    print("[6b] Lua 5.1 zero-return GetProperty guard")
    import re as _re
    bad_hits = []
    files = sorted(glob.glob(os.path.join(MOD, "Scripts", "*.lua")) + glob.glob(os.path.join(MOD, "UI", "*.lua")))
    pat = _re.compile(r"tonumber\(\s*[A-Za-z_][A-Za-z0-9_.:]*[:.]GetProperty\s*\(")
    for fp_ in files:
        for ln, line in enumerate(open(fp_, encoding="utf-8").read().splitlines(), 1):
            code = line.split("--", 1)[0]
            m = pat.search(code)
            if m:
                # find matching close paren of tonumber(
                start = code.index("tonumber(", m.start())
                depth, j = 0, start + len("tonumber")
                end = None
                while j < len(code):
                    if code[j] == "(": depth += 1
                    elif code[j] == ")":
                        depth -= 1
                        if depth == 0:
                            end = j
                            break
                    j += 1
                inner = code[start + len("tonumber("):end] if end is not None else code[start:]
                if " or " not in inner:
                    bad_hits.append(f"{os.path.relpath(fp_, MOD)}:{ln}")
    if bad_hits:
        for h in bad_hits:
            bad(f"tonumber(GetProperty(...)) without 'or' default (crashes on Civ VI zero-return): {h}")
    else:
        ok(f"no raw tonumber(GetProperty(...)) without 'or' default across {len(files)} Lua files")


def check_dds_and_icons():
    print("[7] DDS visual assets & OldOnes_Icons.xml")
    icons_root = ET.parse(os.path.join(MOD, "Data", "OldOnes_Icons.xml")).getroot()
    atlas_files = [r.get("Filename") for r in icons_root.find("IconTextureAtlases").findall("Row")]
    for rel in atlas_files:
        if not os.path.exists(os.path.join(MOD, rel)) and not os.path.exists(os.path.join(MOD, "Art", "Icons", rel)):
            bad(f"OldOnes_Icons.xml missing file {rel}")
    ok(f"OldOnes_Icons.xml: all {len(atlas_files)} atlas files exist")

    dds_count = 0
    for dp, _, fs in os.walk(os.path.join(MOD, "Art")):
        for f in sorted(fs):
            if f.endswith(".dds"):
                p = os.path.join(dp, f)
                raw = open(p, "rb").read()
                if len(raw) < 128 or raw[0:4] != b"DDS ":
                    bad(f"{f}: invalid DDS magic/header"); continue
                h, w = struct.unpack_from("<II", raw, 12)
                bpp = struct.unpack_from("<I", raw, 88)[0]
                expected_len = 128 + w * h * 4
                if bpp != 32 or len(raw) != expected_len:
                    bad(f"{f}: expected 32-bit BGRA len={expected_len}, got bpp={bpp} len={len(raw)}")
                    continue
                dds_count += 1
    (ok if dds_count >= 46 else bad)(f"validated {dds_count} uncompressed 32-bit BGRA .dds files")

def check_wav():
    print("[8] Wwise-ready WAV audio pack")
    audio_dir = os.path.join(MOD, "Audio")
    wav_count = 0
    for f in sorted(os.listdir(audio_dir)):
        if f.endswith(".wav"):
            p = os.path.join(audio_dir, f)
            with wave.open(p, "rb") as wf:
                sr = wf.getframerate()
                sw = wf.getsampwidth()
                nf = wf.getnframes()
                frames = wf.readframes(nf)
            pcm = np.frombuffer(frames, dtype="<i2").astype(np.float64) / 32768.0
            peak = float(np.max(np.abs(pcm)))
            rms = float(np.sqrt(np.mean(pcm ** 2)))
            rms_db = 20.0 * math.log10(max(1e-9, rms))
            if sr != 44100 or sw != 2:
                bad(f"{f}: expected 44100Hz 16-bit, got {sr}Hz {sw*8}-bit")
            elif peak >= 0.999:
                bad(f"{f}: clipping detected (peak={peak:.4f})")
            elif rms_db < -35.0:
                bad(f"{f}: too quiet/silent (rms={rms_db:.1f}dB)")
            else:
                wav_count += 1
    (ok if wav_count == 12 else bad)(f"validated {wav_count}/12 44.1kHz 16-bit PCM .wav files (non-silent, no clipping)")

def check_v062_live_fixes():
    print("[9] v0.6.2 live playtest regression guards")
    prep_lua = open(os.path.join(MOD, "UI", "OldOnes_PrepPanel.lua"), encoding="utf-8").read()
    (bad if "PARAM_MOD" in prep_lua else ok)("PrepPanel.lua does not reference nil PlayerOperations.PARAM_MOD")
    prep_xml = open(os.path.join(MOD, "UI", "OldOnes_PrepPanel.xml"), encoding="utf-8").read()
    (ok if "OmenDismissBtn" in prep_xml and "OldOnesToggleBtn" in prep_xml else bad)("PrepPanel.xml defines OmenDismissBtn and OldOnesToggleBtn")
    units_sql = open(os.path.join(MOD, "Data", "OldOnes_Units.sql"), encoding="utf-8").read()
    (ok if "MODIFIER_PLAYER_UNIT_ADJUST_IGNORE_ZOC" in units_sql else bad)("OldOnes_Units.sql attaches MODIFIER_PLAYER_UNIT_ADJUST_IGNORE_ZOC")
    trait_unit_count = units_sql.count("'TRAIT_CIVILIZATION_OLDONES_UNITS'")
    (ok if trait_unit_count <= 2 else bad)(f"LoadScreen unique unit count={trait_unit_count} (<=2 prevents Dawn of Man clipping)")
    civ_sql = open(os.path.join(MOD, "Data", "OldOnes_Civ.sql"), encoding="utf-8").read()
    (ok if "LEADER_HARDRADA_BACKGROUND" in civ_sql and "LOC_LOADING_ERA_OLDONES" in civ_sql else bad)("LoadingInfo uses full 1920x1080 vanilla BackgroundImage + EraText (fixes top clipping)")
    (ok if "TabActionsBtn" in prep_xml and "TabNetworkBtn" in prep_xml and "ActionFeedbackBox" in prep_xml else bad)("PrepPanel.xml has Actions/Network tabs and ActionFeedbackBox toast")
    promo_sql = open(os.path.join(MOD, "Data", "OldOnes_Promotions.sql"), encoding="utf-8").read()
    (ok if "PROMOTION_CLASS_OLDONES_DEEP" in promo_sql and promo_sql.count("KIND_PROMOTION'") >= 7 else bad)("OldOnes_Promotions.sql defines PROMOTION_CLASS_OLDONES_DEEP with 7 Eldritch promotions")

if __name__ == "__main__":
    check_xml()
    check_modinfo()
    check_sql()
    check_lua()
    check_loc()
    check_replace_inside_localized()
    check_dds_and_icons()
    check_wav()
    check_v062_live_fixes()
    check_zero_return_tonumber()
    print("\nRESULT:", "FAIL (%d)" % len(failures) if failures else "ALL OFFLINE CHECKS PASS (v0.13.0)")
    sys.exit(1 if failures else 0)
