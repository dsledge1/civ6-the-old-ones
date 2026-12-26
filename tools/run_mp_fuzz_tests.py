#!/usr/bin/env python3
"""Automated Multiplayer Desync & Save-Load Fuzz Test Suite for The Old Ones v0.5."""
import json, os, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MOD = os.path.join(REPO, "prototype", "OldOnes")
FENGARI = os.path.join(REPO, ".cache", "luatools", "node_modules", "fengari")

sys.path.insert(0, HERE)
from run_lua_tests import export_sql_data

FUZZ_JS = r"""
const fs = require('fs');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(process.argv[1]);
const dataFile = process.argv[2];
const modRoot = process.argv[3];
const numCampaigns = parseInt(process.argv[4] || '120', 10);
const sqlData = JSON.parse(fs.readFileSync(dataFile, 'utf8'));

function pushJS(L, val) {
  if (val === null || val === undefined) { lua.lua_pushnil(L); return; }
  if (typeof val === 'boolean') { lua.lua_pushboolean(L, val); return; }
  if (typeof val === 'number') { lua.lua_pushnumber(L, val); return; }
  if (typeof val === 'string') { lua.lua_pushstring(L, to_luastring(val)); return; }
  if (Array.isArray(val)) {
    lua.lua_newtable(L);
    for (let i = 0; i < val.length; i++) { pushJS(L, val[i]); lua.lua_rawseti(L, -2, i + 1); }
    return;
  }
  if (typeof val === 'object') {
    lua.lua_newtable(L);
    for (const [k, v] of Object.entries(val)) { lua.lua_pushstring(L, to_luastring(k)); pushJS(L, v); lua.lua_rawset(L, -3); }
    return;
  }
  lua.lua_pushnil(L);
}

const HARNESS_LUA = [
'local function MakeEnv(opts)',
'  local seed = opts.seed or 42',
'  local rng = seed',
'  local function NextRand(n) rng = (rng * 1103515245 + 12345) % 2147483648; if n <= 0 then return 0 end; return math.floor(rng / 65536) % n end',
'  local curTurn = opts.startTurn or 1',
'  local gi = {}',
'  local function MakeTable(rows, keyField)',
'    local t, list = {}, {}',
'    for i = 1, #rows do local r = {}; for k, v in pairs(rows[i]) do r[k] = v end; r.Index = i - 1; list[i] = r; if keyField and r[keyField] ~= nil then t[r[keyField]] = r end; t[r.Index] = r end',
'    setmetatable(t, { __call = function() local idx = 0; return function() idx = idx + 1; return list[idx] end end }); return t',
'  end',
'  gi.OldOnes_LorePacks = MakeTable(__SQL_DATA.OldOnes_LorePacks, "LorePackType")',
'  gi.OldOnes_WinConditions = MakeTable(__SQL_DATA.OldOnes_WinConditions, "WinConditionType")',
'  gi.OldOnes_PrepOptions = MakeTable(__SQL_DATA.OldOnes_PrepOptions, "PrepOptionType")',
'  gi.OldOnes_HarvestSources = MakeTable(__SQL_DATA.OldOnes_HarvestSources, nil)',
'  gi.OldOnes_DreadEvents = MakeTable(__SQL_DATA.OldOnes_DreadEvents, "EventType")',
'  gi.OldOnes_EmergenceSpawns = MakeTable(__SQL_DATA.OldOnes_EmergenceSpawns, nil)',
'  gi.OldOnes_AwakenUpgrades = MakeTable(__SQL_DATA.OldOnes_AwakenUpgrades, nil)',
'  gi.OldOnes_Catastrophes = MakeTable(__SQL_DATA.OldOnes_Catastrophes, nil)',
'  gi.OldOnes_OmenTiers = MakeTable(__SQL_DATA.OldOnes_OmenTiers, nil)',
'  gi.OldOnes_Omens = MakeTable(__SQL_DATA.OldOnes_Omens, "OmenType")',
'  gi.OldOnes_Crises = MakeTable(__SQL_DATA.OldOnes_Crises, "CrisisType")',
'  gi.OldOnes_CultistRanks = MakeTable(__SQL_DATA.OldOnes_CultistRanks, "RankLevel")',
'  gi.OldOnes_Governors = MakeTable(__SQL_DATA.OldOnes_Governors, "GovernorType")',
'  gi.OldOnes_GovernorPromotions = MakeTable(__SQL_DATA.OldOnes_GovernorPromotions, "PromotionType")',
'  gi.OldOnes_Arcana = MakeTable(__SQL_DATA.OldOnes_Arcana, "ArcanaType")',
'  gi.OldOnes_SecretCultistOps = MakeTable(__SQL_DATA.OldOnes_SecretCultistOps, "OpType")',
'  gi.OldOnes_EndgameStages = MakeTable(__SQL_DATA.OldOnes_EndgameStages, "StageLevel")',
'  gi.OldOnes_MapMutations = MakeTable(__SQL_DATA.OldOnes_MapMutations, "MutationType")',
'  gi.Units = MakeTable(__SQL_DATA.Units, "UnitType")',
'  gi.Victories = MakeTable(__SQL_DATA.Victories, "VictoryType")',
'  gi.Terrains = MakeTable({ { TerrainType="TERRAIN_OCEAN" }, { TerrainType="TERRAIN_COAST" }, { TerrainType="TERRAIN_GRASS" }, { TerrainType="TERRAIN_DESERT" }, { TerrainType="TERRAIN_PLAINS" }, { TerrainType="TERRAIN_GRASS_MOUNTAIN" } }, "TerrainType")',
'  gi.Features = MakeTable({ { FeatureType="FEATURE_VOLCANO", NaturalWonder=false }, { FeatureType="FEATURE_LAKE", NaturalWonder=false } }, "FeatureType")',
'  gi.Districts = MakeTable({ { DistrictType="DISTRICT_HOLY_SITE" }, { DistrictType="DISTRICT_THEATER" } }, "DistrictType")',
'  gi.GameSpeeds = MakeTable({ { GameSpeedType="GAMESPEED_TEST", CostMultiplier=opts.speedMult or 100 } }, "GameSpeedType")',
'  local W, H = 12, 8',
'  local plots, unitGrid = {}, {}',
'  for y = 0, H - 1 do for x = 0, W - 1 do',
'    local idx = y * W + x; local isWater = (x < 6); local isCoastal = (x == 6)',
'    local tIdx = isWater and gi.Terrains["TERRAIN_OCEAN"].Index or gi.Terrains["TERRAIN_GRASS"].Index',
'    plots[idx] = { _x=x, _y=y, _idx=idx, _water=isWater, _coastal=isCoastal, _terrain=tIdx, _feature=-1, _owner=-1,',
'      GetX=function(s) return s._x end, GetY=function(s) return s._y end, GetIndex=function(s) return s._idx end,',
'      IsWater=function(s) return s._water end, IsCoastalLand=function(s) return s._coastal end, IsLake=function() return false end, IsMountain=function() return false end, IsCity=function() return false end, IsImpassable=function() return false end,',
'      IsNaturalWonder=function() return false end, GetTerrainType=function(s) return s._terrain end, GetFeatureType=function(s) return s._feature end,',
'      GetOwner=function(s) return s._owner end, IsFlooded=function() return false end, GetImprovementType=function() return -1 end, IsImprovementPillaged=function() return false end }',
'    unitGrid[idx] = {}',
'  end end',
'  local MapMock = { GetGridSize=function() return W, H end, GetPlotCount=function() return W * H end,',
'    GetPlot=function(x, y) if x < 0 or x >= W or y < 0 or y >= H then return nil end; return plots[y * W + x] end,',
'    GetPlotByIndex=function(i) return plots[i] end, GetPlotDistance=function(x1, y1, x2, y2) return math.abs(x1 - x2) + math.abs(y1 - y2) end }',
'  local nextUID = 1',
'  local function MakeUnit(owner, unitTypeName, x, y)',
'    local uRow = gi.Units[unitTypeName]',
'    local u = { _id=nextUID, _owner=owner, _type=uRow.Index, _typeName=unitTypeName, _x=x, _y=y, _alive=true,',
'      GetID=function(s) return s._id end, GetOwner=function(s) return s._owner end, GetType=function(s) return s._type end,',
'      GetX=function(s) return s._x end, GetY=function(s) return s._y end, IsDead=function(s) return not s._alive end }',
'    nextUID = nextUID + 1; table.insert(unitGrid[y * W + x], u); return u',
'  end',
'  local function MakeCity(owner, cid, x, y, hasPsychic)',
'    return { _owner=owner, _id=cid, _x=x, _y=y, _hasPsychic=hasPsychic, GetID=function(s) return s._id end, GetX=function(s) return s._x end, GetY=function(s) return s._y end,',
'      IsOriginalCapital=function(s) return s._id % 10 == 1 end, GetOriginalOwner=function(s) return s._owner end,',
'      GetDistricts=function(s) return { HasDistrict=function(_, d) return s._hasPsychic and d == gi.Districts["DISTRICT_THEATER"].Index end } end }',
'  end',
'  local PlayersMock, PlayerConfigsMock = {}, {}',
'  local function MakePlayer(id, isHuman, civType, leaderType)',
'    local props, units, cities, met = {}, {}, {}, {}',
'    local p = { _id=id, _human=isHuman, _props=props, _units=units, _cities=cities,',
'      IsAlive=function() return true end, IsMajor=function() return true end, IsHuman=function(s) return s._human end, GetTeam=function(s) return s._id end, GetStartingPlot=function() return plots[2 * W + 2] end,',
'      GetProperty=function(s, k) return s._props[k] end, SetProperty=function(s, k, v) s._props[k] = v end,',
'      GetUnits=function(s) return { Members=function() return ipairs(s._units) end, GetCount=function() return #s._units end } end,',
'      GetCities=function(s) return { Members=function() return ipairs(s._cities) end, GetCount=function() return #s._cities end, GetCapitalCity=function() return s._cities[1] end,',
'        Create=function(_, x, y) local c = MakeCity(id, #s._cities + 1, x, y, false); table.insert(s._cities, c); return c end } end,',
'      GetDiplomacy=function() return { HasMet=function(_, o) return met[o] == true end, SetHasMet=function(_, o) met[o] = true end,',
'        IsAtWarWith=function() return false end, DeclareWarOn=function() end, NeverMakePeaceWith=function() end } end,',
'      GetCulture=function() return { GetTouristsTo=function() return 0 end, GetStaycationers=function() return 100 end } end }',
'    PlayersMock[id] = p',
'    PlayerConfigsMock[id] = { GetCivilizationTypeName=function() return civType end, GetLeaderTypeName=function() return leaderType end }',
'    return p',
'  end',
'  local pOO = MakePlayer(0, opts.oldOnesHuman, "CIVILIZATION_OLDONES", opts.leader)',
'  for r = 1, 3 do',
'    local pr = MakePlayer(r, false, "CIVILIZATION_RIVAL_" .. r, "LEADER_RIVAL_" .. r)',
'    table.insert(pr._cities, MakeCity(r, r * 10 + 1, 7 + r, 2, true)); table.insert(pr._cities, MakeCity(r, r * 10 + 2, 7 + r, 5, false))',
'    plots[2 * W + (7 + r)]._owner = r; plots[5 * W + (7 + r)]._owner = r',
'  end',
'  local gameProps = {}',
'  local GameMock = { GetCurrentGameTurn=function() return curTurn end, GetProperty=function(k) return gameProps[k] end,',
'    SetProperty=function(k, v) gameProps[k] = v end, GetRandNum=function(n) return NextRand(n) end, SetWinningPlayer=function() end }',
'  local cfgVals = { OLDONES_MODE=1, OLDONES_LORE_PACK=opts.lorePack, OLDONES_AWAKEN_TURN=opts.awakenTurn or 200, OLDONES_OMENS_ENABLED=1, OLDONES_R12_MITIGATION=1, OLDONES_SECRET_CULTIST_MODE=opts.secretCultist and 1 or 0, OLDONES_ENDGAME_COLLAPSE=1,',
'    OLDONES_PATH_CABAL=1, OLDONES_PATH_RITUAL=1, OLDONES_PATH_CONQUEST=1, OLDONES_PATH_SUNKEN_AGE=1, OLDONES_PATH_DREAMING=1 }',
'  local GameConfigMock = { GetValue=function(k) return cfgVals[k] end, GetGameSpeedType=function() return 0 end }',
'  local function MakeEvent() local hs = {}; return { Add=function(fn) table.insert(hs, fn) end, Fire=function(...) for i=1,#hs do hs[i](...) end end } end',
'  local GameEventsMock = { OnGameTurnStarted=MakeEvent(), OldOnes_DoPrep=MakeEvent(), OldOnes_Ping=MakeEvent(),',
'    OldOnes_Investigate=MakeEvent(), OldOnes_SanityPurge=MakeEvent(), OldOnes_SealRift=MakeEvent(), OldOnes_ResolveCrisis=MakeEvent(), OldOnes_UnlockGovPromo=MakeEvent(), OldOnes_UnlockArcana=MakeEvent(), OldOnes_SecretOp=MakeEvent(), OldOnes_UnmaskVote=MakeEvent(), OldOnes_CleanseWonder=MakeEvent(), OnPillage=MakeEvent() }',
'  local UnitManagerMock = {',
'    InitUnit=function(o, ut, x, y) local u = MakeUnit(o, ut, x, y); table.insert(PlayersMock[o]._units, u); return u end,',
'    InitUnitValidAdjacentHex=function(o, ut, x, y) local u = MakeUnit(o, ut, x, y); table.insert(PlayersMock[o]._units, u); return u end,',
'    Kill=function(u) u._alive = false; local ps = PlayersMock[u._owner]._units; for i=#ps,1,-1 do if ps[i]==u then table.remove(ps,i) end end; local g = unitGrid[u._y*W+u._x]; for i=#g,1,-1 do if g[i]==u then table.remove(g,i) end end end }',
'  GameInfo = gi; Map = MapMock; Players = PlayersMock; PlayerConfigurations = PlayerConfigsMock',
'  Game = GameMock; GameConfiguration = GameConfigMock; GameEvents = GameEventsMock; UnitManager = UnitManagerMock',
'  Units = { GetUnitsInPlot=function(pl) return pl and unitGrid[pl:GetIndex()] or {} end }',
'  TerrainBuilder = { SetTerrainType=function(pl, ti) pl._terrain = ti; pl._water = false end }',
'  ImprovementBuilder = { SetImprovementPillaged=function() end }',
'  GameRandomEvents = { ApplyEvent=function() end }; GameClimate = { AddCO2=function() end }',
'  include = nil; OldOnes_Omens = nil; OldOnes_AIBoss = nil; OldOnes_Crises = nil; OldOnes_SecretCultist = nil; OldOnes_Endgame = nil; OldOnes_Gameplay = nil',
'  if opts.snapshot ~= nil then',
'    rng = opts.snapshot.rng; curTurn = opts.snapshot.turn; nextUID = opts.snapshot.nextUID',
'    for k, v in pairs(opts.snapshot.gameProps) do gameProps[k] = v end',
'    for k, v in pairs(opts.snapshot.ooProps) do pOO._props[k] = v end',
'    for _, su in ipairs(opts.snapshot.ooUnits) do local u = MakeUnit(0, su.ut, su.x, su.y); u._id = su.id; table.insert(pOO._units, u) end',
'  end',
'  local _origPrint = print; print = function() end',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_Omens.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_AIBoss.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_Crises.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_SecretCultist.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_Endgame.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_Gameplay.lua")',
'  print = _origPrint',
'  return {',
'    stepTurn = function(t) curTurn = t; print = function() end; GameEventsMock.OnGameTurnStarted.Fire(t); print = _origPrint end,',
'    fire = function(ev, ...) print = function() end; GameEventsMock[ev].Fire(...); print = _origPrint end,',
'    hash = function() return OldOnes_Gameplay.ComputeStateHash() end,',
'    snapshot = function()',
'      local gp, op, ou = {}, {}, {}',
'      for k, v in pairs(gameProps) do gp[k] = v end',
'      for k, v in pairs(pOO._props) do op[k] = v end',
'      for _, u in ipairs(pOO._units) do table.insert(ou, { id=u._id, ut=u._typeName, x=u._x, y=u._y }) end',
'      return { rng=rng, turn=curTurn, nextUID=nextUID, gameProps=gp, ooProps=op, ooUnits=ou }',
'    end,',
'  }',
'end',
'__MakeEnv = MakeEnv'
].join('\n');

function initBaseVM() {
  const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
  pushJS(L, sqlData); lua.lua_setglobal(L, to_luastring('__SQL_DATA'));
  lua.lua_pushstring(L, to_luastring(modRoot)); lua.lua_setglobal(L, to_luastring('__MOD_ROOT'));
  if (lauxlib.luaL_dostring(L, to_luastring(HARNESS_LUA)) !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
  return L;
}
function resetVM(L, opts) {
  lua.lua_getglobal(L, to_luastring('__MakeEnv')); pushJS(L, opts);
  if (lua.lua_pcall(L, 1, 1, 0) !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
  lua.lua_setglobal(L, to_luastring('__ENV'));
  return L;
}
const VM_A = initBaseVM(), VM_B = initBaseVM(), VM_B_RELOAD = initBaseVM();
function callLua(L, code) {
  if (lauxlib.luaL_dostring(L, to_luastring(code)) !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
  const out = to_jsstring(lua.lua_tostring(L, -1)); lua.lua_pop(L, 1); return out;
}
function extractSnapshot(L) {
  const code = [
    'local s = __ENV.snapshot()',
    'local Q = string.char(34)',
    'local B = string.char(92); local function esc(str) return Q .. tostring(str):gsub(B, B..B):gsub(Q, B..Q) .. Q end',
    'local function tbl(t) local out = {}; for k, v in pairs(t) do local vs = (type(v)=="number") and tostring(v) or esc(v); table.insert(out, esc(k)..":"..vs) end; return "{"..table.concat(out, ",").."}" end',
    'local us = {}; for _, u in ipairs(s.ooUnits) do table.insert(us, "{"..esc("id")..":"..u.id..","..esc("ut")..":"..esc(u.ut)..","..esc("x")..":"..u.x..","..esc("y")..":"..u.y.."}") end',
    'return "{"..esc("rng")..":"..s.rng..","..esc("turn")..":"..s.turn..","..esc("nextUID")..":"..s.nextUID..","..esc("gameProps")..":"..tbl(s.gameProps)..","..esc("ooProps")..":"..tbl(s.ooProps)..","..esc("ooUnits")..":["..table.concat(us, ",").."]}"'
  ].join('\n');
  return JSON.parse(callLua(L, code));
}

const PACKS = [
  { lorePack: 'LORE_PACK_CTHULHU', leader: 'LEADER_OLDONES_CTHULHU', preps: ['PREP_CTHULHU_CULTIST', 'PREP_CTHULHU_DREAMS', 'PREP_CTHULHU_DEEP_ONE'] },
  { lorePack: 'LORE_PACK_NYARLATHOTEP', leader: 'LEADER_OLDONES_NYARLATHOTEP', preps: ['PREP_NYAR_CULTIST', 'PREP_NYAR_DREAMS', 'PREP_NYAR_DEEP_ONE'] },
  { lorePack: 'LORE_PACK_HASTUR', leader: 'LEADER_OLDONES_HASTUR', preps: ['PREP_HASTUR_CULTIST', 'PREP_HASTUR_DREAMS', 'PREP_HASTUR_DEEP_ONE'] },
  { lorePack: 'LORE_PACK_YOG_SOTHOTH', leader: 'LEADER_OLDONES_YOG_SOTHOTH', preps: ['PREP_YOG_CULTIST', 'PREP_YOG_DREAMS', 'PREP_YOG_DEEP_ONE'] },
];
let totalTurns = 0, totalReloads = 0, desyncs = 0, crisesResolved = 0, totalPaidPreps = 0, humanRequests = 0;
for (let c = 0; c < numCampaigns; c++) {
  const pk = PACKS[c % 4];
  const oldOnesHuman = (Math.floor(c / 4) % 2 === 0);
  const speedMult = (Math.floor(c / 8) % 2 === 0) ? 100 : 50;
  const seed = 1000 + c * 37;
  const reloadTurn = 16 + (c % 12);
  const secretCultist = (c % 2 === 1);
  const awakenTurn = (Math.floor(c / 16) % 2 === 0) ? 28 : 200; const opts = { lorePack: pk.lorePack, leader: pk.leader, oldOnesHuman, speedMult, seed, secretCultist, awakenTurn };
  const vmA = resetVM(VM_A, opts);
  let vmB = resetVM(VM_B, opts);
  let fz = seed * 13 + 7;
  const fRand = (m) => { fz = (fz * 1664525 + 1013904223) >>> 0; return fz % m; };
  for (let t = 2; t <= 45; t++) {
    callLua(vmA, '__ENV.stepTurn(' + t + '); return ""');
    callLua(vmB, '__ENV.stepTurn(' + t + '); return ""');
    if (oldOnesHuman && fRand(3) === 0) {
      const prep = pk.preps[fRand(pk.preps.length)];
      const wx = 2 + fRand(3), wy = 2 + fRand(4);
      humanRequests++;
      const opCode = '__ENV.fire("OldOnes_DoPrep", 0, { OptionType="' + prep + '", X=' + wx + ', Y=' + wy + ' }); return ""';
      callLua(vmA, opCode); callLua(vmB, opCode);
    }
    const acA = callLua(vmA, 'return tostring(Game.GetProperty("OO_ACTIVE_CRISIS") or "")');
    if (acA !== '' && oldOnesHuman) {
      const choice = (fRand(2) === 0) ? 'SUPPRESS' : 'ESCALATE';
      const cOp = '__ENV.fire("OldOnes_ResolveCrisis", 0, { CrisisType="' + acA + '", Choice="' + choice + '" }); return ""';
      callLua(vmA, cOp); callLua(vmB, cOp); crisesResolved++;
    }
    if (t === reloadTurn) {
      const snap = extractSnapshot(vmB);
      vmB = resetVM(VM_B_RELOAD, { ...opts, startTurn: t, snapshot: snap });
      totalReloads++;
    }
    if (t === 45) totalPaidPreps += Number(callLua(vmA, 'return tostring(Game.GetProperty("OO_PAID_PREPS") or 0)'));
    const hA = callLua(vmA, 'return __ENV.hash()');
    const hB = callLua(vmB, 'return __ENV.hash()');
    totalTurns++;
    if (hA !== hB) {
      desyncs++; console.error('DESYNC c=' + c + ' t=' + t + ' A=' + hA + ' B=' + hB); break;
    }
  }
}
console.log(JSON.stringify({ numCampaigns, totalTurns, totalReloads, humanRequests, totalPaidPreps, crisesResolved, desyncs }));
process.exit((desyncs > 0 || totalPaidPreps <= 0) ? 1 : 0);
"""

def main():
    t0 = time.time()
    data = export_sql_data()
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as tf:
        json.dump(data, tf)
        data_path = tf.name
    try:
        res = subprocess.run(["node", "-e", FUZZ_JS, FENGARI, data_path, MOD, "160"], capture_output=True, text=True)
        elapsed = time.time() - t0
        if res.stderr:
            print(res.stderr, end="", file=sys.stderr)
        if res.returncode != 0:
            print(f"MP FUZZ RESULT: FAIL ({elapsed:.2f}s)")
            return 1
        s = json.loads(res.stdout.strip())
        print(
            f"MP FUZZ RESULT: PASS — {s['numCampaigns']} randomized campaigns "
            f"(40 Cthulhu + 40 Nyarlathotep + 40 Hastur + 40 Yog-Sothoth; Human + AI Boss; Secret Cultist + Endgame), "
            f"{s['totalTurns']} turn hashes checked, {s['totalReloads']} mid-game Save->Fresh-VM-Reloads, "
            f"{s['totalPaidPreps']}/{s['humanRequests']} paid preps, {s['crisesResolved']} crises resolved, {s['desyncs']} desyncs ({elapsed:.2f}s)"
        )
        return 0
    finally:
        os.unlink(data_path)

if __name__ == "__main__":
    sys.exit(main())