#!/usr/bin/env python3
"""Offline checks for The Old Ones prototype (no Civ VI needed).

What it checks:
  1. Every .xml / .modinfo file is well-formed XML.
  2. Every file referenced by a modinfo action exists and is listed in <Files>.
  3. Gameplay SQL runs against the real base-game gameplay schema (01_GameplaySchema.sql from the
     public mrobaczyk/civ6 mirror), so wrong table/column names fail here.
  4. Front-end SQL runs against STUB tables (column names taken from base Players.xml and the
     CivFanatics game-setup HOWTO) - syntax only, columns are best-effort.
  5. Lua files parse (luaparse via node, Lua 5.1 grammar) - syntax only, no API checks.
  6. Every LOC_ tag used anywhere is defined in Text/OldOnes_Text.xml; lore-pack unit references exist.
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

GAMEPLAY_SQL = ["Data/OldOnes_LorePackSchema.sql", "Data/OldOnes_Civ.sql", "Data/OldOnes_Units.sql",
                "Data/LorePack_Cthulhu.sql", "Data/OldOnes_StealthRules.sql", "Data/OldOnes_NoReligiousVictory.sql",
                "Data/OldOnes_MountainsFallback.sql", "Data/OldOnes_DefeatFallback.sql"]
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
                try: ET.parse(p); ok(os.path.relpath(p, MOD))
                except ET.ParseError as e: bad(f"{os.path.relpath(p, MOD)}: {e}")

def check_modinfo():
    print("[2] modinfo references")
    root = ET.parse(os.path.join(MOD, "OldOnes.modinfo")).getroot()
    listed = {f.text for f in root.find("Files")}
    used = set()
    for section in ("FrontEndActions", "InGameActions"):
        for action in root.find(section):
            for f in action.findall("File"): used.add(f.text)
    for f in sorted(used | listed):
        if not os.path.exists(os.path.join(MOD, f)): bad(f"missing file {f}")
        elif f in used and f not in listed: bad(f"{f} used but not in <Files>")
        else: ok(f)
    for crit in [a.get("criteria") for s in ("FrontEndActions", "InGameActions") for a in root.find(s) if a.get("criteria")]:
        ids = {c.get("id") for c in root.find("ActionCriteria")}
        (ok if crit in ids else bad)(f"criteria '{crit}' defined")

def run_sql(db, rel):
    sql = open(os.path.join(MOD, rel), encoding="utf-8").read()
    try: db.executescript(sql); ok(rel)
    except sqlite3.Error as e: bad(f"{rel}: {e}")

def check_sql():
    print("[3] gameplay SQL vs real base-game schema")
    os.makedirs(CACHE, exist_ok=True)
    schema = os.path.join(CACHE, "01_GameplaySchema.sql")
    if not os.path.exists(schema):
        urllib.request.urlretrieve(SCHEMA_URL, schema)
    db = sqlite3.connect(":memory:")
    db.executescript(open(schema, encoding="utf-8").read())
    # The game fills Types.Hash itself; give it a default so plain INSERTs work offline.
    cols = [r[1] for r in db.execute("PRAGMA table_info(Types)")]
    if "Hash" in cols:
        db.executescript("CREATE TRIGGER oo_hash AFTER INSERT ON Types WHEN NEW.Hash IS NULL OR NEW.Hash = 0 BEGIN "
                         "UPDATE Types SET Hash = -NEW.rowid WHERE rowid = NEW.rowid; END;")
    for rel in GAMEPLAY_SQL: run_sql(db, rel)
    # cross-references inside our own data
    units = {r[0] for r in db.execute("SELECT UnitType FROM Units")}
    for (u,) in db.execute("SELECT UnitType FROM OldOnes_PrepOptions WHERE UnitType IS NOT NULL "
                           "UNION SELECT UnitType FROM OldOnes_EmergenceSpawns "
                           "UNION SELECT FromUnitType FROM OldOnes_AwakenUpgrades UNION SELECT ToUnitType FROM OldOnes_AwakenUpgrades "
                           "UNION SELECT LairUnitType FROM OldOnes_LorePacks"):
        (ok if u in units else bad)(f"lore pack unit {u} defined")
    print("[4] front-end SQL vs stub config tables (syntax/columns best-effort)")
    cdb = sqlite3.connect(":memory:"); cdb.executescript(CONFIG_STUBS)
    for rel in CONFIG_SQL: run_sql(cdb, rel)
    n = cdb.execute("SELECT COUNT(*) FROM Players WHERE CivilizationType='CIVILIZATION_OLDONES'").fetchone()[0]
    (ok if n == 3 else bad)(f"Players rows for 3 rulesets ({n})")

def check_lua():
    print("[5] Lua syntax (luaparse, Lua 5.1)")
    if not os.path.isdir(LUAPARSE):
        bad("luaparse not installed: cd .cache/luatools && npm i luaparse@0.3.1"); return
    js = ("const lp=require(process.argv[1]);const fs=require('fs');"
          "try{lp.parse(fs.readFileSync(process.argv[2],'utf8'),{luaVersion:'5.1'});console.log('ok')}"
          "catch(e){console.log('ERR '+e.message);process.exit(1)}")
    for dp, _, fs in os.walk(MOD):
        for f in fs:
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
    if missing: bad("undefined LOC tags: " + ", ".join(missing))
    else: ok(f"{len(used)} tags used, all defined")

if __name__ == "__main__":
    check_xml(); check_modinfo(); check_sql(); check_lua(); check_loc()
    print("\nRESULT:", "FAIL (%d)" % len(failures) if failures else "ALL OFFLINE CHECKS PASS (in-game behaviour still untested)")
    sys.exit(1 if failures else 0)
