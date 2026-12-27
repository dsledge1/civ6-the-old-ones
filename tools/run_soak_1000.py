#!/usr/bin/env python3
"""1,000-Game Balance, Arcane Coalition & Multiplayer Desync Soak for The Old Ones (v0.8.0).
Executes the REAL Lua gameplay scripts in Fengari across 4 parallel worker processes.
"""
import concurrent.futures, json, os, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOD = os.path.join(ROOT, "prototype", "OldOnes")
FENGARI = os.path.join(ROOT, ".cache", "luatools", "node_modules", "fengari")
REPORT = os.path.join(ROOT, "docs", "SOAK_1000_REPORT.md")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from run_lua_tests import export_sql_data

WORKER_JS = r"""
const fs = require('fs');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(process.argv[1]);
const sqlData = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const modRoot = process.argv[3];
const startIdx = parseInt(process.argv[4], 10);
const count = parseInt(process.argv[5], 10);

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

const LUA_HARNESS = [
'local function MakeTable(rows, pk)',
'  local t, list = {}, {}',
'  for i, r in ipairs(rows or {}) do r.Index = i - 1; list[i] = r; t[r.Index] = r; if pk and r[pk] then t[r[pk]] = r end end',
'  return setmetatable(t, { __call = function() local i = 0; return function() i = i + 1; return list[i] end end })',
'end',
'local function MakeEnv(opts)',
'  local rng = opts.seed or 1337',
'  local function NextRand(n) rng = (rng * 1103515245 + 12345) % 2147483648; if n <= 1 then return 0 end; return math.floor((rng / 2147483648) * n) end',
'  local curTurn = 1',
'  local gi = {}',
'  gi.OldOnes_LorePacks = MakeTable(__SQL_DATA.OldOnes_LorePacks, "LorePackType")',
'  gi.OldOnes_PrepOptions = MakeTable(__SQL_DATA.OldOnes_PrepOptions, "PrepOptionType")',
'  gi.OldOnes_WinConditions = MakeTable(__SQL_DATA.OldOnes_WinConditions, "WinConditionType")',
'  gi.OldOnes_EmergenceSpawns = MakeTable(__SQL_DATA.OldOnes_EmergenceSpawns, nil)',
'  gi.OldOnes_AwakenUpgrades = MakeTable(__SQL_DATA.OldOnes_AwakenUpgrades, nil)',
'  gi.OldOnes_Catastrophes = MakeTable(__SQL_DATA.OldOnes_Catastrophes, nil)',
'  gi.OldOnes_DreadSources = MakeTable(__SQL_DATA.OldOnes_DreadSources, nil)',
'  gi.OldOnes_HarvestSources = MakeTable(__SQL_DATA.OldOnes_HarvestSources, nil)',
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
'  local uList = {}; for i, r in ipairs(__SQL_DATA.Units) do uList[i] = r end; table.insert(uList, { UnitType="UNIT_SCOUT", Combat=10, PromotionClass="PROMOTION_CLASS_RECON" }); gi.Units = MakeTable(uList, "UnitType")',
'  gi.Victories = MakeTable(__SQL_DATA.Victories, "VictoryType")',
'  gi.Terrains = MakeTable({ { TerrainType="TERRAIN_OCEAN" }, { TerrainType="TERRAIN_COAST" }, { TerrainType="TERRAIN_GRASS" }, { TerrainType="TERRAIN_DESERT" }, { TerrainType="TERRAIN_PLAINS" } }, "TerrainType")',
'  gi.Features = MakeTable({ { FeatureType="FEATURE_VOLCANO", NaturalWonder=false } }, "FeatureType")',
'  gi.Districts = MakeTable({ { DistrictType="DISTRICT_HOLY_SITE" }, { DistrictType="DISTRICT_THEATER" } }, "DistrictType")',
'  gi.GameSpeeds = MakeTable({ { GameSpeedType="GAMESPEED_TEST", CostMultiplier=opts.speedMult or 100 } }, "GameSpeedType")',
'  local W, H = 12, 8; local plots, unitGrid = {}, {}',
'  for y = 0, H - 1 do for x = 0, W - 1 do',
'    local idx = y * W + x; local isWater = (x < 6); local isCoastal = (x == 6)',
'    local tIdx = isWater and gi.Terrains["TERRAIN_OCEAN"].Index or gi.Terrains["TERRAIN_GRASS"].Index',
'    plots[idx] = { _x=x, _y=y, _idx=idx, _water=isWater, _coastal=isCoastal, _terrain=tIdx, _feature=-1, _owner=-1,',
'      GetX=function(s) return s._x end, GetY=function(s) return s._y end, GetIndex=function(s) return s._idx end,',
'      IsWater=function(s) return s._water end, IsCoastalLand=function(s) return s._coastal end, IsLake=function() return false end, IsMountain=function() return false end, IsCity=function() return false end, IsImpassable=function() return false end,',
'      IsNaturalWonder=function() return false end, GetTerrainType=function(s) return s._terrain end, GetFeatureType=function(s) return s._feature end,',
'      GetOwner=function(s) return s._owner end, IsFlooded=function() return false end, GetImprovementType=function() return -1 end }',
'    unitGrid[idx] = {}',
'  end end',
'  local MapMock = { GetGridSize=function() return W, H end, GetPlotCount=function() return W * H end,',
'    GetPlot=function(x, y) if x < 0 or x >= W or y < 0 or y >= H then return nil end; return plots[y * W + x] end,',
'    GetPlotByIndex=function(i) return plots[i] end, GetPlotDistance=function(x1, y1, x2, y2) return math.abs(x1 - x2) + math.abs(y1 - y2) end }',
'  local nextUID = 1',
'  local function MakeUnit(owner, unitTypeName, x, y)',
'    local uRow = gi.Units[unitTypeName]',
'    local u = { _id=nextUID, _owner=owner, _type=uRow.Index, _typeName=unitTypeName, _x=x, _y=y, _alive=true, _dmg=0,',
'      GetID=function(s) return s._id end, GetOwner=function(s) return s._owner end, GetType=function(s) return s._type end,',
'      GetX=function(s) return s._x end, GetY=function(s) return s._y end, IsDead=function(s) return not s._alive end,',
'      GetDamage=function(s) return s._dmg end, SetDamage=function(s, d) s._dmg = d end }',
'    nextUID = nextUID + 1; table.insert(unitGrid[y * W + x], u); return u',
'  end',
'  local function MakeCity(owner, cid, x, y)',
'    return { _owner=owner, _id=cid, _x=x, _y=y, GetID=function(s) return s._id end, GetX=function(s) return s._x end, GetY=function(s) return s._y end,',
'      IsOriginalCapital=function(s) return s._id % 10 == 1 end, GetOriginalOwner=function(s) return s._owner end,',
'      GetDistricts=function() return { HasDistrict=function() return false end } end }',
'  end',
'  local PlayersMock, PlayerConfigsMock = {}, {}',
'  local function MakePlayer(id, isHuman, civType, leaderType)',
'    local props, units, cities, met, wars = {}, {}, {}, {}, {}',
'    local gold = 2000',
'    local p = { _id=id, _human=isHuman, _props=props, _units=units, _cities=cities, _wars=wars,',
'      IsAlive=function() return true end, IsMajor=function() return true end, IsHuman=function(s) return s._human end, GetTeam=function(s) return s._id end, GetStartingPlot=function() return plots[2 * W + 2] end,',
'      GetProperty=function(s, k) local v = s._props[k]; if v == nil then return end; return v end, SetProperty=function(s, k, v) s._props[k] = v end,',
'      GetUnits=function(s) return { Members=function() return ipairs(s._units) end, GetCount=function() return #s._units end } end,',
'      GetCities=function(s) return { Members=function() return ipairs(s._cities) end, GetCount=function() return #s._cities end, GetCapitalCity=function() return s._cities[1] end,',
'        Create=function(_, x, y) local c = MakeCity(id, #s._cities + 1, x, y); table.insert(s._cities, c); return c end } end,',
'      GetDiplomacy=function() return { HasMet=function(_, o) return met[o] == true end, SetHasMet=function(_, o) met[o] = true end,',
'        IsAtWarWith=function(_, o) return wars[o] == true end, DeclareWarOn=function(_, o) wars[o] = true; return true end, MakePeaceWith=function(_, o) wars[o] = nil end, NeverMakePeaceWith=function() end } end,',
'      GetTreasury=function() return { GetGoldBalance=function() return gold end, ChangeGoldBalance=function(_, d) gold = gold + d end } end,',
'      GetCulture=function() return { GetTouristsTo=function() return 0 end, GetStaycationers=function() return 100 end } end }',
'    PlayersMock[id] = p',
'    PlayerConfigsMock[id] = { GetCivilizationTypeName=function() return civType end, GetLeaderTypeName=function() return leaderType end }',
'    return p',
'  end',
'  local pOO = MakePlayer(0, opts.oldOnesHuman, "CIVILIZATION_OLDONES", "LEADER_OLDONES_CTHULHU")',
'  for r = 1, 3 do',
'    local pr = MakePlayer(r, r == 1, "CIVILIZATION_RIVAL_" .. r, "LEADER_RIVAL_" .. r)',
'    table.insert(pr._cities, MakeCity(r, r * 10 + 1, 7 + r, 2)); table.insert(pr._cities, MakeCity(r, r * 10 + 2, 7 + r, 5))',
'    plots[2 * W + (7 + r)]._owner = r; plots[5 * W + (7 + r)]._owner = r',
'  end',
'  local gameProps, winTeam = {}, -1',
'  local GameMock = { GetCurrentGameTurn=function() return curTurn end,',
'    GetProperty=function(k) local v = gameProps[k]; if v == nil then return end; return v end,',
'    SetProperty=function(k, v) gameProps[k] = v end, GetRandNum=function(n) return NextRand(n) end,',
'    SetWinningTeam=function(t) winTeam = t; return true end, GetWinningTeam=function() return winTeam end }',
'  local cfgVals = { OLDONES_MODE=1, OLDONES_LORE_PACK="LORE_PACK_CTHULHU", OLDONES_AWAKEN_TURN=opts.awakenTurn, OLDONES_FAMILY_CRISIS=opts.familyCrisis, OLDONES_OMENS_ENABLED=1, OLDONES_R12_MITIGATION=0, OLDONES_ENDGAME_COLLAPSE=1,',
'    OLDONES_PATH_CABAL=1, OLDONES_PATH_RITUAL=1, OLDONES_PATH_CONQUEST=1, OLDONES_PATH_SUNKEN_AGE=1, OLDONES_PATH_DREAMING=1 }',
'  local GameConfigMock = { GetValue=function(k) return cfgVals[k] end, GetGameSpeedType=function() return 0 end }',
'  local function MakeEvent() local hs = {}; return { Add=function(fn) table.insert(hs, fn) end, Fire=function(...) for i=1,#hs do hs[i](...) end end } end',
'  local GameEventsMock = { OnGameTurnStarted=MakeEvent(), OldOnes_DoPrep=MakeEvent(), OldOnes_Ping=MakeEvent(),',
'    OldOnes_Investigate=MakeEvent(), OldOnes_SanityPurge=MakeEvent(), OldOnes_SealRift=MakeEvent(), OldOnes_ResolveCrisis=MakeEvent(), OldOnes_UnlockGovPromo=MakeEvent(), OldOnes_UnlockArcana=MakeEvent(), OldOnes_SecretOp=MakeEvent(), OldOnes_UnmaskVote=MakeEvent(), OldOnes_CleanseWonder=MakeEvent(), OldOnes_ChannelCounterRitual=MakeEvent(), OldOnes_EnthrallMortal=MakeEvent(), OldOnes_ChooseBoon=MakeEvent(), OldOnes_ActivateDirective=MakeEvent(), OldOnes_StudyTome=MakeEvent(), OldOnes_ResolveCityEvent=MakeEvent(), OldOnes_TriggerConjunction=MakeEvent(), OldOnes_LaunchExpedition=MakeEvent(), OnPillage=MakeEvent() }',
'  local UnitManagerMock = {',
'    InitUnit=function(o, ut, x, y) local u = MakeUnit(o, ut, x, y); table.insert(PlayersMock[o]._units, u); return u end,',
'    InitUnitValidAdjacentHex=function(o, ut, x, y) local u = MakeUnit(o, ut, x, y); table.insert(PlayersMock[o]._units, u); return u end,',
'    Kill=function(u) u._alive = false; local ps = PlayersMock[u._owner]._units; for i=#ps,1,-1 do if ps[i]==u then table.remove(ps,i) end end; local g = unitGrid[u._y*W+u._x]; for i=#g,1,-1 do if g[i]==u then table.remove(g,i) end end end }',
'  GameInfo = gi; Map = MapMock; Players = PlayersMock; PlayerConfigurations = PlayerConfigsMock',
'  Game = GameMock; GameConfiguration = GameConfigMock; GameEvents = GameEventsMock; UnitManager = UnitManagerMock',
'  Units = { GetUnitsInPlot=function(pl) return pl and unitGrid[pl:GetIndex()] or {} end }',
'  TerrainBuilder = { SetTerrainType=function(pl, ti) pl._terrain = ti; pl._water = (ti == gi.Terrains["TERRAIN_OCEAN"].Index or ti == gi.Terrains["TERRAIN_COAST"].Index); return true end }',
'  ImprovementBuilder = { SetImprovementPillaged=function() end }',
'  GameRandomEvents = { ApplyEvent=function() end }; GameClimate = { AddCO2=function() end }',
'  include = nil; OldOnes_Omens = nil; OldOnes_AIBoss = nil; OldOnes_Crises = nil; OldOnes_SecretCultist = nil; OldOnes_Endgame = nil; OldOnes_Gameplay = nil',
'  local _origPrint = print; print = function() end',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_Omens.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_AIBoss.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_Crises.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_Endgame.lua")',
'  dofile(__MOD_ROOT .. "/Scripts/OldOnes_Gameplay.lua")',
'  print = _origPrint',
'  return {',
'    step = function(t) curTurn = t; print = function() end; GameEventsMock.OnGameTurnStarted.Fire(t); print = _origPrint end,',
'    fire = function(ev, ...) print = function() end; GameEventsMock[ev].Fire(...); print = _origPrint end,',
'    hash = function() return OldOnes_Gameplay.ComputeStateHash() end,',
'  }',
'end',
'__MakeEnv = MakeEnv'
].join('\n');

function initVM() {
  const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
  pushJS(L, sqlData); lua.lua_setglobal(L, to_luastring('__SQL_DATA'));
  lua.lua_pushstring(L, to_luastring(modRoot)); lua.lua_setglobal(L, to_luastring('__MOD_ROOT'));
  if (lauxlib.luaL_dostring(L, to_luastring(LUA_HARNESS)) !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
  return L;
}
function resetVM(L, opts) {
  lua.lua_getglobal(L, to_luastring('__MakeEnv')); pushJS(L, opts);
  if (lua.lua_pcall(L, 1, 1, 0) !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
  lua.lua_setglobal(L, to_luastring('__ENV'));
}
function evalLua(L, code) {
  if (lauxlib.luaL_dostring(L, to_luastring(code)) !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
  const out = to_jsstring(lua.lua_tostring(L, -1)); lua.lua_pop(L, 1); return out;
}

const VMA = initVM(), VMB = initVM();
const PREPS = ['PREP_CTHULHU_DREAMS', 'PREP_CTHULHU_CULTIST', 'PREP_CTHULHU_DEEP_ONE', 'PREP_CTHULHU_MARK_SITE', 'PREP_CTHULHU_ABYSSAL_RIFT', 'PREP_CTHULHU_DREAM_WEAVE', 'PREP_CTHULHU_INFILTRATE'];
const stats = {
  campaigns: 0, pairedChecked: 0, desyncs: 0, crashes: 0, zeroActionWins: 0, responseWindowViolations: 0,
  stage3Reached: 0, totalWorldReactions: 0, totalCoalitionCasts: 0, totalPaidPreps: 0, totalEnthralls: 0, catastropheFired: 0, elderSignBanishments: 0, boonPicks: 0, dossierClues: 0, boonGames: 0, dossierGames: 0, humanBoonPicks: 0, directiveActivations: 0, prophecyStageSum: 0, prophecyDone: 0, bossPhase2: 0, bossPhase3: 0, cthulhuWins: 0,
  winsByPath: {}, cohorts: {}, dreadSum: 0, exposureSum: 0
};

for (let i = 0; i < count; i++) {
  const id = startIdx + i;
  const cohortIdx = id % 4;
  const cohortNames = ['STANDARD_FAMILY_HUMAN', 'ONLINE_FAMILY_AIBOSS', 'STANDARD_CLASSIC_HUMAN', 'ZERO_ACTION_CONTROL'];
  const cName = cohortNames[cohortIdx];
  stats.cohorts[cName] = (stats.cohorts[cName] || 0) + 1;
  const opts = {
    seed: 5000 + id * 17,
    speedMult: cohortIdx === 1 ? 50 : 100,
    awakenTurn: cohortIdx === 1 ? 25 : 35,
    familyCrisis: cohortIdx === 2 ? 0 : 1,
    oldOnesHuman: cohortIdx !== 1,
  };
  const endTurn = cohortIdx === 0 ? (opts.awakenTurn + 44) : (opts.awakenTurn + 28);
  const checkPair = (id % 5 === 0);
  try {
    resetVM(VMA, opts);
    if (checkPair) { resetVM(VMB, opts); stats.pairedChecked++; }
    if (cohortIdx !== 3 && opts.oldOnesHuman) {
      const setupOp = 'UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 5, 2); UnitManager.InitUnit(1, "UNIT_SCOUT", 6, 2); return ""';
      evalLua(VMA, setupOp); if (checkPair) evalLua(VMB, setupOp);
    }
    let fz = opts.seed * 31 + 9;
    const fRand = (m) => { fz = (fz * 1664525 + 1013904223) >>> 0; return fz % m; };
    for (let t = 2; t <= endTurn; t++) {
      evalLua(VMA, '__ENV.step(' + t + '); return ""');
      if (checkPair) evalLua(VMB, '__ENV.step(' + t + '); return ""');
      if (cohortIdx !== 3) {
        if (opts.oldOnesHuman && t < opts.awakenTurn && fRand(3) === 0) {
          const p = PREPS[fRand(PREPS.length)];
          const op = '__ENV.fire("OldOnes_DoPrep", 0, { OptionType="' + p + '", X=2, Y=2 }); return ""';
          evalLua(VMA, op); if (checkPair) evalLua(VMB, op);
        }
        if (opts.oldOnesHuman && t === 12) {
          const eOp = '__ENV.fire("OldOnes_EnthrallMortal", 0, { X=5, Y=2 }); return ""';
          evalLua(VMA, eOp); if (checkPair) evalLua(VMB, eOp);
        }
        if (t >= opts.awakenTurn && (t % 4) === 0) {
          const op = '__ENV.fire("OldOnes_ChannelCounterRitual", 1, {}); return ""';
          evalLua(VMA, op); if (checkPair) evalLua(VMB, op);
          if (cohortIdx === 0) {
            const op2 = '__ENV.fire("OldOnes_ChannelCounterRitual", 2, {}); return ""';
            const op3 = '__ENV.fire("OldOnes_ChannelCounterRitual", 3, {}); return ""';
            evalLua(VMA, op2); evalLua(VMA, op3);
            if (checkPair) { evalLua(VMB, op2); evalLua(VMB, op3); }
          }
        }
      }
      if (opts.oldOnesHuman && cohortIdx !== 3) {
        const pending = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_PENDING_BOON_TIER") or 0)'));
        if (pending >= 2 && pending <= 4) {
          const picks = { 2: 'ABYSSAL_HUNGER', 3: 'RIFT_RESONANCE', 4: 'MADDENING_FOG' };
          const bOp = '__ENV.fire("OldOnes_ChooseBoon", 0, { Tier=' + pending + ', Boon="' + picks[pending] + '" }); return ""';
          evalLua(VMA, bOp); if (checkPair) evalLua(VMB, bOp);
          stats.humanBoonPicks++;
        }
      }
      if (opts.oldOnesHuman && (cohortIdx === 0 || cohortIdx === 2)) {
        const priest = ['GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT','GOVERNOR_PROMOTION_OLDONES_DREAM_VOICE','GOVERNOR_PROMOTION_OLDONES_ABYSSAL_TITHE','GOVERNOR_PROMOTION_OLDONES_INNSMOUTH_SHROUD','GOVERNOR_PROMOTION_OLDONES_CALL_DEEP','GOVERNOR_PROMOTION_OLDONES_HERALD_AWAKENING'];
        for (const promo of priest) {
          const beforeP = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_GOVP_' + promo + '") or 0)'));
          if (beforeP !== 1) {
            const pOp = '__ENV.fire("OldOnes_UnlockGovPromo", 0, { Promo="' + promo + '" }); return ""';
            evalLua(VMA, pOp); if (checkPair) evalLua(VMB, pOp);
            const afterP = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_GOVP_' + promo + '") or 0)'));
            if (afterP === 1) stats.priestUnlocks = (stats.priestUnlocks || 0) + 1;
            break;
          }
        }
        const beforeT = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_TOME_STAGE") or 0)'));
        const tOp = '__ENV.fire("OldOnes_StudyTome", 0, {}); return ""';
        evalLua(VMA, tOp); if (checkPair) evalLua(VMB, tOp);
        const afterT = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_TOME_STAGE") or 0)'));
        if (afterT > beforeT) stats.tomeStudies = (stats.tomeStudies || 0) + (afterT - beforeT);
      }
      if (cohortIdx !== 3) {
        for (const pid of [1, 2, 3]) {
          const pendingRaw = String(evalLua(VMA, 'local v = Game.GetProperty("OO_SANITY_CRISIS_CITY_' + pid + '"); if v == nil then return "nil" end; return tostring(v)'));
          const pending = (pendingRaw === 'nil' || pendingRaw === '') ? -1 : Number(pendingRaw);
          if (pending >= 0) {
            const choice = (t % 2 === 0) ? 'STUDY' : 'QUARANTINE';
            const sOp = '__ENV.fire("OldOnes_ResolveCityEvent", ' + pid + ', { Choice="' + choice + '", CityID=' + pending + ' }); return ""';
            evalLua(VMA, sOp); if (checkPair) evalLua(VMB, sOp);
            const afterRaw = String(evalLua(VMA, 'local v = Game.GetProperty("OO_SANITY_CRISIS_CITY_' + pid + '"); if v == nil then return "nil" end; return tostring(v)'));
            const afterS = (afterRaw === 'nil' || afterRaw === '') ? -1 : Number(afterRaw);
            if (afterS === -1) stats.sanityResolves = (stats.sanityResolves || 0) + 1;
          }
        }
      }
      if (cohortIdx !== 3) {
        const beforeC = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_CONJ_LAST_CYCLE") or 0)'));
        const cChoice = (t % 2 === 0) ? 2 : 1;
        const cOp = '__ENV.fire("OldOnes_TriggerConjunction", 0, { Choice=' + cChoice + ' }); return ""';
        evalLua(VMA, cOp); if (checkPair) evalLua(VMB, cOp);
        const afterC = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_CONJ_LAST_CYCLE") or 0)'));
        if (afterC > beforeC) stats.conjunctions = (stats.conjunctions || 0) + 1;
        for (const pid of [1, 2, 3]) {
          const beforeE = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_EXP_TOTAL") or 0)'));
          const eChoice = (t % 3 === 0) ? 2 : 1;
          const eOp = '__ENV.fire("OldOnes_LaunchExpedition", ' + pid + ', { Choice=' + eChoice + ' }); return ""';
          evalLua(VMA, eOp); if (checkPair) evalLua(VMB, eOp);
          const afterE = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_EXP_TOTAL") or 0)'));
          if (afterE > beforeE) stats.expeditions = (stats.expeditions || 0) + (afterE - beforeE);
        }
      }
      if (cohortIdx !== 3 && (t % 6) === 0) {
        const dirs = ['MARTIAL_CURFEW', 'ARCANE_LIGHTHOUSE', 'SACRED_WARD'];
        const dName = dirs[t % 3];
        const beforeD = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_DIRECTIVE_COUNT") or 0)'));
        const dirOp = '__ENV.fire("OldOnes_ActivateDirective", 1, { Directive="' + dName + '" }); return ""';
        evalLua(VMA, dirOp); if (checkPair) evalLua(VMB, dirOp);
        const afterD = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_DIRECTIVE_COUNT") or 0)'));
        if (afterD > beforeD) stats.directiveActivations += (afterD - beforeD);
      }
      if (opts.familyCrisis === 1) {
        const rw = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_RESPONSE_WINDOW_LEFT") or 0)'));
        const wp = evalLua(VMA, 'return tostring(Game.GetProperty("OO_WINNER_PATH") or "")');
        if (rw > 0 && wp !== '' && wp !== 'CONQUEST' && wp !== 'ELDER_SIGN') stats.responseWindowViolations++;
      }
      if (checkPair) {
        if (evalLua(VMA, 'return __ENV.hash()') !== evalLua(VMB, 'return __ENV.hash()')) stats.desyncs++;
        stats.pairedTurnChecks = (stats.pairedTurnChecks || 0) + 1;
      }
    }
    const wp = evalLua(VMA, 'return tostring(Game.GetProperty("OO_WINNER_PATH") or "")');
    if (wp !== '') {
      stats.winsByPath[wp] = (stats.winsByPath[wp] || 0) + 1;
      if (cohortIdx === 3) stats.zeroActionWins++;
    }
    if (Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_CRISIS_STAGE") or 0)')) >= 3) stats.stage3Reached++;
    stats.totalWorldReactions += Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_REACT_COUNT") or 0)'));
    stats.totalCoalitionCasts += Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_COALITION_CASTS") or 0)'));
    stats.totalPaidPreps += Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_PAID_PREPS") or 0)'));
    stats.totalEnthralls += Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_ENTHRALL_COUNT") or 0)'));
    if (Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_CATASTROPHE_DONE") or 0)')) === 1) stats.catastropheFired++;
    if (wp === 'ELDER_SIGN') stats.elderSignBanishments++;
    stats.dreadSum += Number(evalLua(VMA, 'return tostring(Players[0]:GetProperty("OO_DREAD") or 0)'));
    let boons = 0;
    for (const tier of [2, 3, 4]) {
      const b = evalLua(VMA, 'return tostring(Game.GetProperty("OO_BOON_T' + tier + '") or "")');
      if (b !== '' && b !== '0') boons++;
    }
    stats.boonPicks += boons;
    if (boons > 0) stats.boonGames++;
    const prop = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_PROPHECY_STAGE") or 0)'));
    stats.prophecyStageSum += prop;
    if (prop >= 3) stats.prophecyDone++;
    const boss = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_BOSS_PHASE") or 0)'));
    if (boss >= 2) stats.bossPhase2++;
    if (boss >= 3) stats.bossPhase3++;
    if (wp === 'RITUAL' || wp === 'CABAL' || wp === 'DREAMING' || wp === 'SUNKEN_AGE' || wp === 'CONQUEST') stats.cthulhuWins++;
    const clues = Number(evalLua(VMA, 'return tostring(Game.GetProperty("OO_DOSSIER_COUNT") or 0)'));
    stats.dossierClues += clues;
    if (clues > 0) stats.dossierGames++;
    stats.exposureSum += Number(evalLua(VMA, 'return tostring(Players[0]:GetProperty("OO_EXPOSURE") or 0)'));
    stats.campaigns++;
  } catch (e) {
    stats.crashes++;
    console.error('CRASH id=' + id + ': ' + e.message);
  }
}
console.log(JSON.stringify(stats));
"""

def run_chunk(args):
    data_path, start_idx, count = args
    res = subprocess.run(["node", "-e", WORKER_JS, FENGARI, data_path, MOD, str(start_idx), str(count)], capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"Worker {start_idx} failed: {res.stderr}")
    return json.loads(res.stdout.strip())

def main():
    t0 = time.time()
    data = export_sql_data()
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as tf:
        json.dump(data, tf)
        data_path = tf.name
    try:
        chunks = [(data_path, i * 250, 250) for i in range(4)]
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            results = list(ex.map(run_chunk, chunks))
        elapsed = time.time() - t0
        agg = {
            "campaigns": sum(r["campaigns"] for r in results),
            "pairedChecked": sum(r["pairedChecked"] for r in results),
            "pairedTurnChecks": sum(r.get("pairedTurnChecks", 0) for r in results),
            "desyncs": sum(r["desyncs"] for r in results),
            "crashes": sum(r["crashes"] for r in results),
            "zeroActionWins": sum(r["zeroActionWins"] for r in results),
            "responseWindowViolations": sum(r["responseWindowViolations"] for r in results),
            "stage3Reached": sum(r["stage3Reached"] for r in results),
            "totalWorldReactions": sum(r["totalWorldReactions"] for r in results),
            "totalCoalitionCasts": sum(r["totalCoalitionCasts"] for r in results),
            "totalPaidPreps": sum(r["totalPaidPreps"] for r in results),
            "totalEnthralls": sum(r["totalEnthralls"] for r in results),
            "catastropheFired": sum(r["catastropheFired"] for r in results),
            "elderSignBanishments": sum(r["elderSignBanishments"] for r in results),
            "boonPicks": sum(r.get("boonPicks", 0) for r in results),
            "boonGames": sum(r.get("boonGames", 0) for r in results),
            "dossierClues": sum(r.get("dossierClues", 0) for r in results),
            "dossierGames": sum(r.get("dossierGames", 0) for r in results),
            "humanBoonPicks": sum(r.get("humanBoonPicks", 0) for r in results),
            "directiveActivations": sum(r.get("directiveActivations", 0) for r in results),
            "prophecyDone": sum(r.get("prophecyDone", 0) for r in results),
            "bossPhase2": sum(r.get("bossPhase2", 0) for r in results),
            "bossPhase3": sum(r.get("bossPhase3", 0) for r in results),
            "cthulhuWins": sum(r.get("cthulhuWins", 0) for r in results),
            "priestUnlocks": sum(r.get("priestUnlocks", 0) for r in results),
            "tomeStudies": sum(r.get("tomeStudies", 0) for r in results),
            "sanityResolves": sum(r.get("sanityResolves", 0) for r in results),
            "conjunctions": sum(r.get("conjunctions", 0) for r in results),
            "expeditions": sum(r.get("expeditions", 0) for r in results),
            "avgDread": round(sum(r["dreadSum"] for r in results) / max(1, sum(r["campaigns"] for r in results)), 1),
            "avgExposure": round(sum(r["exposureSum"] for r in results) / max(1, sum(r["campaigns"] for r in results)), 1),
            "winsByPath": {},
            "cohorts": {},
        }
        for r in results:
            for k, v in r["winsByPath"].items(): agg["winsByPath"][k] = agg["winsByPath"].get(k, 0) + v
            for k, v in r["cohorts"].items(): agg["cohorts"][k] = agg["cohorts"].get(k, 0) + v

        os.makedirs(os.path.dirname(REPORT), exist_ok=True)
        md = [
            "# The Old Ones v0.14.0 — 1,000-Game organic Balance & Desync Soak Report",
            "",
            f"- **Total campaigns simulated:** {agg['campaigns']} (real Lua scripts via Fengari, {elapsed:.1f}s)",
            f"- **Paired 2-VM lockstep MP desync checks:** {agg['pairedChecked']} campaigns -> **{agg['desyncs']} desyncs**",
            f"- **Paired turn-by-turn hash checks:** {agg['pairedTurnChecks']}",
            "- **Organic soak:** no synthetic Dread or Madness injection.",
            f"- **Crashes:** **{agg['crashes']}**",
            f"- **Zero-action passive wins (250-game control cohort):** **{agg['zeroActionWins']}**",
            f"- **Post-Awakening Family Crisis Response Window violations:** **{agg['responseWindowViolations']}**",
            f"- **Awakening Crisis Stage III reached:** {agg['stage3Reached']}/{agg['campaigns']} campaigns",
            f"- **Dynamic World Reactions triggered:** {agg['totalWorldReactions']}",
            f"- **Arcane Coalition Counter-Rituals cast:** {agg['totalCoalitionCasts']}",
            f"- **Paid preparations executed:** {agg['totalPaidPreps']}",
            f"- **Enthrall Mortal conversions:** {agg['totalEnthralls']}",
            f"- **Awakening Global Catastrophes fired:** {agg['catastropheFired']}/{agg['campaigns']}",
            f"- **Elder Sign Banishment victories:** {agg['elderSignBanishments']}",
            f"- **Eldritch Boon picks:** {agg['boonPicks']} across {agg['boonGames']} campaigns",
            f"- **Defender Dossier clues generated:** {agg['dossierClues']} across {agg['dossierGames']} campaigns",
            f"- **Human Eldritch Boon picks (script op):** {agg['humanBoonPicks']}",
            f"- **Coalition Directive activations:** {agg['directiveActivations']}",
            f"- **Dark Prophecies completed (stage 3):** {agg['prophecyDone']}",
            f"- **Raid Boss Phase II reached:** {agg['bossPhase2']}",
            f"- **Raid Boss Phase III reached:** {agg['bossPhase3']}",
            f"- **Cthulhu victories (Ritual/Cabal/Dreaming/Sunken Age/Conquest):** {agg['cthulhuWins']}",
            f"- **High Priest promotions unlocked via script op:** {agg.get('priestUnlocks', 0)}",
            f"- **Forbidden Tomes studied via script op:** {agg.get('tomeStudies', 0)}",
            f"- **City Sanity Crises resolved via script op:** {agg.get('sanityResolves', 0)}\n- **Great Conjunction actions:** {agg.get('conjunctions', 0)}\n- **Abyssal Expeditions launched:** {agg.get('expeditions', 0)}",
            f"- **Mean final Dread / Exposure:** {agg['avgDread']} Dread / {agg['avgExposure']}% Exposure",
            "",
            "## Cohorts (250 campaigns each)",
            "",
        ]
        for k, v in sorted(agg["cohorts"].items()):
            md.append(f"- {k}: {v}")
        md.extend(["", "## Victory Distribution", ""])
        if agg["winsByPath"]:
            for k, v in sorted(agg["winsByPath"].items()):
                md.append(f"- {k}: {v}")
        else:
            md.append("- No early wins within the post-Awakening soak window (defenders & response window held).")
        open(REPORT, "w", encoding="utf-8").write("\n".join(md) + "\n")

        ok = (
            agg["campaigns"] == 1000
            and agg["desyncs"] == 0
            and agg["crashes"] == 0
            and agg["zeroActionWins"] == 0
            and agg["responseWindowViolations"] == 0
            and agg["stage3Reached"] > 0
            and agg["totalWorldReactions"] > 0
            and agg["totalCoalitionCasts"] > 0
            and agg["bossPhase2"] > 0
            and agg["bossPhase3"] > 0
                        and agg["elderSignBanishments"] > 0
        )
        print(
            f"SOAK 1000 RESULT: {'PASS' if ok else 'FAIL'} — {agg['campaigns']} campaigns ({agg['pairedChecked']} paired MP), "
            f"{agg['desyncs']} desyncs, {agg['crashes']} crashes, {agg['zeroActionWins']} zero-action wins, "
            f"{agg['responseWindowViolations']} window violations, Stage3={agg['stage3Reached']}, "
            f"WorldReactions={agg['totalWorldReactions']}, CoalitionCasts={agg['totalCoalitionCasts']}, "
            f"PaidPreps={agg['totalPaidPreps']} ({elapsed:.1f}s)"
        )
        return 0 if ok else 1
    finally:
        os.unlink(data_path)

if __name__ == "__main__":
    sys.exit(main())
