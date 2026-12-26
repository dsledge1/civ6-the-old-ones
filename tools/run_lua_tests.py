#!/usr/bin/env python3
"""Run offline Lua unit/integration tests for The Old Ones using Node + fengari.

Hydrates GameInfo directly from the real SQL files in prototype/OldOnes/Data/ so
the Lua scripts execute against the exact schema and Cthulhu lore pack data.
"""
import json, os, sqlite3, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MOD = os.path.join(REPO, "prototype", "OldOnes")
CACHE = os.path.join(REPO, ".cache", "civ6ref")
FENGARI = os.path.join(REPO, ".cache", "luatools", "node_modules", "fengari")

GAMEPLAY_SQL = [
    "Data/OldOnes_LorePackSchema.sql",
    "Data/OldOnes_Civ.sql",
    "Data/OldOnes_Promotions.sql",
    "Data/OldOnes_Units.sql",
    "Data/LorePack_Cthulhu.sql",
    "Data/LorePack_Nyarlathotep.sql",
    "Data/LorePack_Hastur.sql",
    "Data/OldOnes_Crises.sql",
    "Data/LorePack_YogSothoth.sql",
    "Data/OldOnes_Governors.sql",
    "Data/OldOnes_Arcana.sql",
    "Data/OldOnes_SecretCultist.sql",
    "Data/OldOnes_Endgame.sql",
    "Data/OldOnes_StealthRules.sql",
    "Data/OldOnes_R12_VictoryFix.sql",
    "Data/OldOnes_NoReligiousVictory.sql",
]

TABLES_TO_EXPORT = [
    "OldOnes_LorePacks",
    "OldOnes_WinConditions",
    "OldOnes_PrepOptions",
    "OldOnes_HarvestSources",
    "OldOnes_DreadEvents",
    "OldOnes_EmergenceSpawns",
    "OldOnes_AwakenUpgrades",
    "OldOnes_Catastrophes",
    "OldOnes_OmenTiers",
    "OldOnes_Omens",
    "OldOnes_Crises",
    "OldOnes_CultistRanks",
    "OldOnes_Governors",
    "OldOnes_GovernorPromotions",
    "OldOnes_Arcana",
    "OldOnes_SecretCultistOps",
    "OldOnes_EndgameStages",
    "OldOnes_MapMutations",
    "Units",
    "Victories",
]

def export_sql_data():
    schema = os.path.join(CACHE, "01_GameplaySchema.sql")
    if not os.path.exists(schema):
        raise RuntimeError("Run tools/validate.py first to cache 01_GameplaySchema.sql")
    db = sqlite3.connect(":memory:")
    db.row_factory = sqlite3.Row
    db.executescript(open(schema, encoding="utf-8").read())
    cols = [r[1] for r in db.execute("PRAGMA table_info(Types)")]
    if "Hash" in cols:
        db.executescript(
            "CREATE TRIGGER oo_hash AFTER INSERT ON Types WHEN NEW.Hash IS NULL OR NEW.Hash = 0 BEGIN "
            "UPDATE Types SET Hash = -NEW.rowid WHERE rowid = NEW.rowid; END;"
        )
    # Add base UNIT_SETTLER and UNIT_WARRIOR stubs so mock tests can spawn them
    db.executescript(
        "INSERT OR IGNORE INTO Types (Type, Kind) VALUES ('UNIT_SETTLER','KIND_UNIT'),('UNIT_WARRIOR','KIND_UNIT');"
        "INSERT OR IGNORE INTO Units (UnitType, Cost, BaseMoves, BaseSightRange, ZoneOfControl, Domain, FormationClass, Name) VALUES "
        "('UNIT_SETTLER',80,2,2,0,'DOMAIN_LAND','FORMATION_CLASS_CIVILIAN','LOC_UNIT_SETTLER_NAME'),"
        "('UNIT_WARRIOR',40,2,2,1,'DOMAIN_LAND','FORMATION_CLASS_LAND_COMBAT','LOC_UNIT_WARRIOR_NAME');"
    )
    # Stock (base-game) victory rows exist in real Civ VI; stub them so R12 winner requests resolve.
    db.executescript(
        "INSERT OR IGNORE INTO Types (Type, Kind) VALUES ('VICTORY_CONQUEST','KIND_VICTORY'),('VICTORY_CULTURE','KIND_VICTORY');"
        "INSERT OR IGNORE INTO Victories (VictoryType, Name, Blurb, RequirementSetId, EnabledByDefault) VALUES "
        "('VICTORY_CONQUEST','LOC_VICTORY_CONQUEST_NAME','LOC_VICTORY_CONQUEST_NAME','',1),('VICTORY_CULTURE','LOC_VICTORY_CULTURE_NAME','LOC_VICTORY_CULTURE_NAME','',1);"
    )
    for rel in GAMEPLAY_SQL:
        db.executescript(open(os.path.join(MOD, rel), encoding="utf-8").read())
    out = {}
    for tbl in TABLES_TO_EXPORT:
        out[tbl] = [dict(r) for r in db.execute(f"SELECT * FROM {tbl}")]
    return out

def main():
    if not os.path.isdir(FENGARI):
        print("FAIL: fengari not installed in .cache/luatools; run npm i fengari", file=sys.stderr)
        return 1
    data = export_sql_data()
    js_runner = r"""
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(process.argv[1]);
const dataFile = process.argv[2];
const modRoot = process.argv[3];
const testFile = process.argv[4];

const sqlData = JSON.parse(fs.readFileSync(dataFile, 'utf8'));

function pushJS(L, val) {
  if (val === null || val === undefined) { lua.lua_pushnil(L); return; }
  if (typeof val === 'boolean') { lua.lua_pushboolean(L, val); return; }
  if (typeof val === 'number') { lua.lua_pushnumber(L, val); return; }
  if (typeof val === 'string') { lua.lua_pushstring(L, to_luastring(val)); return; }
  if (Array.isArray(val)) {
    lua.lua_newtable(L);
    for (let i = 0; i < val.length; i++) {
      pushJS(L, val[i]);
      lua.lua_rawseti(L, -2, i + 1);
    }
    return;
  }
  if (typeof val === 'object') {
    lua.lua_newtable(L);
    for (const [k, v] of Object.entries(val)) {
      lua.lua_pushstring(L, to_luastring(k));
      pushJS(L, v);
      lua.lua_rawset(L, -3);
    }
    return;
  }
  lua.lua_pushnil(L);
}

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);

// Inject __SQL_DATA and __MOD_ROOT
pushJS(L, sqlData);
lua.lua_setglobal(L, to_luastring('__SQL_DATA'));
lua.lua_pushstring(L, to_luastring(modRoot));
lua.lua_setglobal(L, to_luastring('__MOD_ROOT'));

const status = lauxlib.luaL_dofile(L, to_luastring(testFile));
if (status !== lua.LUA_OK) {
  const err = to_jsstring(lua.lua_tostring(L, -1));
  console.error('LUA ERROR:', err);
  process.exit(1);
}
"""
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as tf:
        json.dump(data, tf)
        data_path = tf.name
    try:
        res = subprocess.run(
            ["node", "-e", js_runner, FENGARI, data_path, MOD, os.path.join(REPO, "tests", "test_gameplay.lua")],
            capture_output=True, text=True
        )
        print(res.stdout, end="")
        if res.stderr:
            print(res.stderr, end="", file=sys.stderr)
        return res.returncode
    finally:
        os.unlink(data_path)

if __name__ == "__main__":
    sys.exit(main())
