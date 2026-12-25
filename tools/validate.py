#!/usr/bin/env python3
"""Offline checks for The Old Ones v0.3 prototype (no Civ VI needed).

What it checks:
  1. Every .xml / .modinfo file is well-formed XML.
  2. Every file referenced by a modinfo action exists and is listed in <Files>.
  3. Gameplay SQL runs against the real base-game gameplay schema (01_GameplaySchema.sql),
     plus cross-table checks for LorePacks, WinConditions, PrepOptions, Omens, OmenTiers,
     EmergenceSpawns, and Victories.
  4. Front-end SQL runs against STUB config tables and matches WinConditions.ConfigKey.
  5. Lua files parse (luaparse via node, Lua 5.1 grammar) - syntax only.
  6. Every LOC_ tag used anywhere is defined in Text/OldOnes_Text.xml.
Run:  python3 tools/validate.py
"""
import os, re, sqlite3, subprocess, sys, urllib.request
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MOD = os.path.join(REPO, "prototype", "OldOnes")
CACHE = os.path.join(REPO, ".cache", "civ6ref")
SCHEMA_URL = "https://raw.githubusercontent.com/mrobaczyk/civ6/main/Base/Assets/Gameplay/Data/Schema/01_GameplaySchema.sql"
LUAPARSE = os.path.join(REPO, ".cache", "luatools", "node_modules", "luaparse")

GAMEPLAY_SQL = [
    "Data/OldOnes_LorePackSchema.sql",
    "Data/OldOnes_Civ.sql",
    "Data/OldOnes_Units.sql",
    "Data/LorePack_Cthulhu.sql",
    "Data/OldOnes_StealthRules.sql",
    "Data/OldOnes_R12_VictoryFix.sql",
    "Data/OldOnes_NoReligiousVictory.sql",
    "Data/OldOnes_MountainsFallback.sql",
    "Data/OldOnes_DefeatFallback.sql",
]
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
"""

failures = []
def ok(msg): print("  PASS", msg)
def bad(msg): print("  FAIL", msg); failures.append(msg)

def check_xml():
    print("[1] XML well-formed")
    for dp, _, fs in os.walk(MOD):
        for f in fs:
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
    for f in sorted(used | listed):
        if not os.path.exists(os.path.join(MOD, f)):
            bad(f"missing file {f}")
        elif f in used and f not in listed:
            bad(f"{f} used but not in <Files>")
        else:
            ok(f)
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
    print("[3] gameplay SQL vs real base-game schema")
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

    # Cross-references: units
    units = {r[0] for r in db.execute("SELECT UnitType FROM Units")}
    for (u,) in db.execute(
        "SELECT UnitType FROM OldOnes_PrepOptions WHERE UnitType IS NOT NULL "
        "UNION SELECT UnitType FROM OldOnes_EmergenceSpawns "
        "UNION SELECT FromUnitType FROM OldOnes_AwakenUpgrades "
        "UNION SELECT ToUnitType FROM OldOnes_AwakenUpgrades "
        "UNION SELECT LairUnitType FROM OldOnes_LorePacks"
    ):
        (ok if u in units else bad)(f"lore pack unit {u} defined")

    # Cross-references: WinConditions & Victories
    wc_rows = list(db.execute("SELECT LorePackType, WinConditionType, ConfigKey FROM OldOnes_WinConditions"))
    (ok if len(wc_rows) >= 5 else bad)(f"OldOnes_WinConditions has {len(wc_rows)} rows (expected >= 5)")
    victories = {r[0] for r in db.execute("SELECT VictoryType FROM Victories")}
    for lp, wt, _ in wc_rows:
        vtype = "VICTORY_OLDONES_" + wt.replace("WIN_", "")
        (ok if vtype in victories else bad)(f"victory row {vtype} defined for {lp}.{wt}")

    # Cross-references: Omens & OmenTiers
    tiers = list(db.execute("SELECT LorePackType, Tier, MinLevel, MaxLevel, CadenceTurns FROM OldOnes_OmenTiers ORDER BY Tier"))
    (ok if len(tiers) == 4 else bad)(f"OldOnes_OmenTiers has {len(tiers)} tiers (expected 4)")
    if len(tiers) == 4:
        covered = set()
        for _, t, lo, hi, cad in tiers:
            covered.update(range(lo, hi + 1))
            if cad <= 0:
                bad(f"OmenTier {t} cadence <= 0")
        (ok if covered == set(range(0, 101)) else bad)(f"OmenTiers cover 0..100 cleanly ({len(covered)} levels)")

    omens = list(db.execute("SELECT OmenType, LorePackType, Tier, Kind, FallbackOmenType, IsFinale FROM OldOnes_Omens"))
    omen_ids = {r[0] for r in omens}
    (ok if len(omens) >= 28 else bad)(f"OldOnes_Omens has {len(omens)} omens (expected >= 28)")
    valid_kinds = {"REAL_EFFECT", "NOTIFY", "VISUAL_AUDIO"}
    finale_count = 0
    for oid, lp, tier, kind, fb, is_fin in omens:
        if kind not in valid_kinds:
            bad(f"Omen {oid} invalid Kind '{kind}'")
        if tier not in (1, 2, 3, 4):
            bad(f"Omen {oid} invalid Tier {tier}")
        if fb is not None and fb not in omen_ids:
            bad(f"Omen {oid} FallbackOmenType '{fb}' not found")
        if is_fin == 1:
            finale_count += 1
    (ok if finale_count >= 1 else bad)(f"Omen finale count = {finale_count}")

    # Emergence wave numbers within AwakenWaveCount
    for lp, wt, wn, maxw in db.execute(
        "SELECT s.LorePackType, s.UnitType, s.WaveNumber, p.AwakenWaveCount "
        "FROM OldOnes_EmergenceSpawns s JOIN OldOnes_LorePacks p ON s.LorePackType = p.LorePackType"
    ):
        (ok if 1 <= wn <= maxw else bad)(f"EmergenceSpawn {wt} wave {wn} within 1..{maxw}")

    print("[4] front-end SQL vs stub config tables (syntax/columns best-effort)")
    cdb = sqlite3.connect(":memory:")
    cdb.executescript(CONFIG_STUBS)
    for rel in CONFIG_SQL:
        run_sql(cdb, rel)
    n = cdb.execute("SELECT COUNT(*) FROM Players WHERE CivilizationType='CIVILIZATION_OLDONES'").fetchone()[0]
    (ok if n == 3 else bad)(f"Players rows for 3 rulesets ({n})")
    cfg_ids = {r[0] for r in cdb.execute("SELECT ConfigurationId FROM Parameters")}
    for lp, wt, ck in wc_rows:
        (ok if ck in cfg_ids else bad)(f"ConfigKey '{ck}' for {wt} defined in Parameters")

def check_lua():
    print("[5] Lua syntax (luaparse, Lua 5.1)")
    if not os.path.isdir(LUAPARSE):
        bad("luaparse not installed: cd .cache/luatools && npm i luaparse@0.3.1")
        return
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
    defined = set(re.findall(r'Tag="(LOC_[A-Z0-9_]+)"', text))
    used = set()
    for dp, _, fs in os.walk(MOD):
        for f in fs:
            if f.endswith((".sql", ".lua", ".xml")) and f != "OldOnes_Text.xml":
                used |= set(re.findall(r"LOC_[A-Z0-9_]+", open(os.path.join(dp, f), encoding="utf-8").read()))
    base_tags = {"LOC_EMPTY"}
    missing = sorted(used - defined - base_tags)
    if missing:
        bad("undefined LOC tags: " + ", ".join(missing))
    else:
        ok(f"{len(used)} tags used, all defined ({len(defined)} total in Text XML)")

if __name__ == "__main__":
    check_xml()
    check_modinfo()
    check_sql()
    check_lua()
    check_loc()
    print("\nRESULT:", "FAIL (%d)" % len(failures) if failures else "ALL OFFLINE CHECKS PASS (in-game behaviour still untested)")
    sys.exit(1 if failures else 0)
