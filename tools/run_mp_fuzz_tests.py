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
'    local props, units, cities, met, wars = {}, {}, {}, {}, {}\n    local gold = 2000',
'    local p = { _id=id, _gold=gold, _human=isHuman, _props=props, _units=units, _cities=cities,',
'      IsAlive=function() return true end, IsMajor=function() return true end, IsHuman=function(s) return s._human end, GetTeam=function(s) return s._id end, GetStartingPlot=function() return plots[2 * W + 2] end,',
'      GetProperty=function(s, k) local v = s._props[k]; if v == nil then return end; return v end, SetProperty=function(s, k, v) s._props[k] = v end,',
'      GetUnits=function(s) return { Members=function() return ipairs(s._units) end, GetCount=function() return #s._units end } end,',
'      GetCities=function(s) return { Members=function() return ipairs(s._cities) end, GetCount=function() return #s._cities end, GetCapitalCity=function() return s._cities[1] end,',
'        Create=function(_, x, y) local c = MakeCity(id, #s._cities + 1, x, y, false); table.insert(s._cities, c); return c end } end,',
'      GetDiplomacy=function() return { HasMet=function(_, o) return met[o] == true end, SetHasMet=function(_, o) met[o] = true end,',
'        IsAtWarWith=function(_, o) return wars[o] == true end, DeclareWarOn=function(_, o) wars[o] = true end, NeverMakePeaceWith=function() end } end,',
'      _wars=wars,',
'      GetTreasury=function(s) return { GetGoldBalance=function() return s._gold end, ChangeGoldBalance=function(_, d) s._gold = s._gold + d end } end,',
      'GetCulture=function() return { GetTouristsTo=function() return 0 end, GetStaycationers=function() return 100 end } end }',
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
'  local GameMock = { GetCurrentGameTurn=function() return curTurn end, GetProperty=function(k) local v = gameProps[k]; if v == nil then return end; return v end,',
'    SetProperty=function(k, v) gameProps[k] = v end, GetRandNum=function(n) return NextRand(n) end, SetWinningTeam=function() end }',
'  local cfgVals = { OLDONES_MODE=1, OLDONES_LORE_PACK=opts.lorePack, OLDONES_AWAKEN_TURN=opts.awakenTurn or 200, OLDONES_OMENS_ENABLED=1, OLDONES_R12_MITIGATION=1, OLDONES_SECRET_CULTIST_MODE=opts.secretCultist and 1 or 0, OLDONES_ENDGAME_COLLAPSE=1,',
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
'  TerrainBuilder = { SetTerrainType=function(pl, ti) pl._terrain = ti; pl._water = (ti == gi.Terrains["TERRAIN_OCEAN"].Index or ti == gi.Terrains["TERRAIN_COAST"].Index) end }',
'  ImprovementBuilder = { SetImprovementPillaged=function() end }',
'  GameRandomEvents = { ApplyEvent=function() end }; GameClimate = { AddCO2=function() end }',
'  include = nil; OldOnes_Omens = nil; OldOnes_AIBoss = nil; OldOnes_Crises = nil; OldOnes_SecretCultist = nil; OldOnes_Endgame = nil; OldOnes_Gameplay = nil',
'  if opts.snapshot ~= nil then',
'    rng = opts.snapshot.rng; curTurn = opts.snapshot.turn',
'    for k, v in pairs(opts.snapshot.gameProps) do if type(v) == "number" then v = math.floor(v) end; gameProps[k] = v end',
'    for pid = 0, 3 do',
'      local p = PlayersMock[pid]; local sp = opts.snapshot.players[pid + 1]',
'      for _, u in ipairs(p._units) do local g = unitGrid[u._y * W + u._x]; for i = #g, 1, -1 do if g[i] == u then table.remove(g, i) end end end',
'      for i = #p._units, 1, -1 do p._units[i] = nil end',
'      for i = #p._cities, 1, -1 do p._cities[i] = nil end',
'      for _, su in ipairs(sp.units) do local u = MakeUnit(pid, su.ut, math.floor(su.x), math.floor(su.y)); u._id = math.floor(su.id); table.insert(p._units, u) end',
'      for _, sc in ipairs(sp.cities) do table.insert(p._cities, MakeCity(pid, math.floor(sc.id), math.floor(sc.x), math.floor(sc.y), (sc.psy or 0) == 1)) end',
'      for k, v in pairs(sp.props) do if type(v) == "number" then v = math.floor(v) end; p._props[k] = v end\n      if sp.gold ~= nil then p._gold = math.floor(sp.gold) end',
'      for _, w in ipairs(sp.wars) do p._wars[w] = true end',
'    end',
'    for i = 0, W * H - 1 do plots[i]._water = opts.snapshot.tiles[i + 1].w == 1; plots[i]._terrain = opts.snapshot.tiles[i + 1].t end',
'    nextUID = math.floor(opts.snapshot.nextUID)',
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
'      local gp, op, pl, tl = {}, {}, {}, {}',
'      for k, v in pairs(gameProps) do gp[k] = v end',
'      for k, v in pairs(pOO._props) do op[k] = v end',
'      for pid = 0, 3 do',
'        local p = PlayersMock[pid]; local pu, pc, pp, pw = {}, {}, {}, {}',
'        for _, u in ipairs(p._units) do table.insert(pu, { id=u._id, ut=u._typeName, x=u._x, y=u._y }) end',
'        for _, c in ipairs(p._cities) do table.insert(pc, { id=c._id, x=c._x, y=c._y, psy=(c._hasPsychic and 1 or 0) }) end',
'        for k, v in pairs(p._props) do pp[k] = v end',
'        for k, v in pairs(p._wars) do if v then table.insert(pw, k) end end',
'        table.insert(pl, { units=pu, cities=pc, props=pp, wars=pw, gold=p._gold })',
'      end',
'      for i = 0, W * H - 1 do table.insert(tl, { w=plots[i]._water and 1 or 0, t=plots[i]._terrain }) end',
'      return { rng=rng, turn=curTurn, nextUID=nextUID, gameProps=gp, ooProps=op, players=pl, tiles=tl }',
'    end,',
'    world = function()',
'      local parts = { "uid=" .. nextUID }',
'      for pid = 0, 3 do',
'        local p = PlayersMock[pid]',
'        table.insert(parts, "P" .. pid .. "c" .. #p._cities .. "u" .. #p._units)',
'        for _, c in ipairs(p._cities) do table.insert(parts, c._x .. ":" .. c._y) end',
'        local ws = {}; for k, v in pairs(p._wars) do if v then table.insert(ws, k) end end; table.sort(ws)',
'        table.insert(parts, "w" .. table.concat(ws, "."))',
'      end',
'      local water = 0; for i = 0, W * H - 1 do if plots[i]._water then water = water + 1 end end',
'      table.insert(parts, "water=" .. water)',
'      return table.concat(parts, "/")',
'    end,',
'    dropCity = function() table.remove(pOO._cities) end,',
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
    'local function us(list) local o = {}; for _, u in ipairs(list) do table.insert(o, "{"..esc("id")..":"..u.id..","..esc("ut")..":"..esc(u.ut)..","..esc("x")..":"..u.x..","..esc("y")..":"..u.y.."}") end; return "["..table.concat(o, ",").."]" end',
    'local function cs(list) local o = {}; for _, c in ipairs(list) do table.insert(o, "{"..esc("id")..":"..c.id..","..esc("x")..":"..c.x..","..esc("y")..":"..c.y..","..esc("psy")..":"..(c.psy or 0).."}") end; return "["..table.concat(o, ",").."]" end',
    'local pls = {}; for _, p in ipairs(s.players) do local ws = {}; for _, w in ipairs(p.wars) do table.insert(ws, tostring(w)) end; table.insert(pls, "{"..esc("units")..":"..us(p.units)..","..esc("cities")..":"..cs(p.cities)..","..esc("props")..":"..tbl(p.props)..","..esc("wars")..":["..table.concat(ws, ",").."],"..esc("gold")..":"..tostring(p.gold or 2000).."}") end',
    'local tls = {}; for _, t in ipairs(s.tiles) do table.insert(tls, "{"..esc("w")..":"..t.w..","..esc("t")..":"..t.t.."}") end',
    'return "{"..esc("rng")..":"..s.rng..","..esc("turn")..":"..s.turn..","..esc("nextUID")..":"..s.nextUID..","..esc("gameProps")..":"..tbl(s.gameProps)..","..esc("ooProps")..":"..tbl(s.ooProps)..","..esc("players")..":["..table.concat(pls, ",").."],"..esc("tiles")..":["..table.concat(tls, ",").."]}"'
  ].join('\n');
  return JSON.parse(callLua(L, code));
}

const PREP_ROWS = sqlData.OldOnes_PrepOptions || [];
const PACKS = [
  { lorePack: 'LORE_PACK_CTHULHU', leader: 'LEADER_OLDONES_CTHULHU' },
  { lorePack: 'LORE_PACK_NYARLATHOTEP', leader: 'LEADER_OLDONES_NYARLATHOTEP' },
  { lorePack: 'LORE_PACK_HASTUR', leader: 'LEADER_OLDONES_HASTUR' },
  { lorePack: 'LORE_PACK_YOG_SOTHOTH', leader: 'LEADER_OLDONES_YOG_SOTHOTH' },
].map(p => ({ ...p, rows: PREP_ROWS.filter(r => r.LorePackType === p.lorePack) }));
for (const p of PACKS) { if (p.rows.length === 0) throw new Error('no prep options in SQL for ' + p.lorePack); }
// Lua helper: choose a coordinate that satisfies the prep kind, using the boss's own units.
const TARGET_LUA = [
  'function __TargetFor(kind)',
  '  local p = Players[0]',
  '  local units = {}',
  '  for _, u in p:GetUnits():Members() do table.insert(units, u) end',
  '  table.sort(units, function(a, b) return a:GetID() < b:GetID() end)',
  '  if kind == "MARK_SITE" or kind == "OPEN_RIFT" then',
  '    for _, u in ipairs(units) do local pl = Map.GetPlot(u:GetX(), u:GetY()); if pl ~= nil and pl:IsWater() then return u:GetX(), u:GetY() end end',
  '  elseif kind == "INFILTRATE" or kind == "DREAM_WEAVE" or kind == "LEADER_DREAM" then',
  '    for _, u in ipairs(units) do',
  '      for r = 1, 3 do',
  '        for _, c in Players[r]:GetCities():Members() do',
  '          if Map.GetPlotDistance(u:GetX(), u:GetY(), c:GetX(), c:GetY()) <= 1 then return u:GetX(), u:GetY() end',
  '        end',
  '      end',
  '    end',
  '  end',
  '  if units[1] ~= nil then return units[1]:GetX(), units[1]:GetY() end',
  '  return 3, 5',
  'end',
].join('\n');
let totalTurns = 0, totalReloads = 0, desyncs = 0, worldMismatches = 0, crisesResolved = 0, crisesEffective = 0;
let humanBoonPicks = 0, directiveActivations = 0, humanPaid = 0, humanRequests = 0, aiPaid = 0, postAwakenReloads = 0, humanPostAwakenReloads = 0, defenderClicks = 0, defenderEffective = 0;
let mutationDetected = false, stage3Campaigns = 0, totalWorldReactions = 0, totalCoalitionCasts = 0;
const paidByPackRole = {};
const kindSuccess = {};
for (let c = 0; c < numCampaigns; c++) {
  const pk = PACKS[c % 4];
  const oldOnesHuman = (Math.floor(c / 4) % 2 === 0);
  const speedMult = (Math.floor(c / 8) % 2 === 0) ? 100 : 50;
  const seed = 1000 + c * 37;
  const awakenTurn = (Math.floor(c / 16) % 2 === 0) ? 28 : 200;
  const endTurn = awakenTurn === 200 ? 226 : 60;
  const reloadTurn = awakenTurn === 200 ? ((c % 3 === 0) ? 205 : 16 + (c % 12)) : 30 + (c % 20);
  const secretCultist = (c % 2 === 1);
  const opts = { lorePack: pk.lorePack, leader: pk.leader, oldOnesHuman, speedMult, seed, secretCultist, awakenTurn };
  const vmA = resetVM(VM_A, opts);
  let vmB = resetVM(VM_B, opts);
  callLua(vmA, TARGET_LUA + '; return ""'); callLua(vmB, TARGET_LUA + '; return ""');
  let fz = seed * 13 + 7;
  const fRand = (m) => { fz = (fz * 1664525 + 1013904223) >>> 0; return fz % m; };
  const paid = (vm) => Number(callLua(vm, 'return tostring(Game.GetProperty("OO_PAID_PREPS") or 0)'));
  let prevPaidA = paid(vmA);
  const prKey = pk.lorePack + (oldOnesHuman ? '/human' : '/ai');
  paidByPackRole[prKey] = paidByPackRole[prKey] || 0;
  for (let t = 2; t <= endTurn; t++) {
    callLua(vmA, '__ENV.stepTurn(' + t + '); return ""');
    callLua(vmB, '__ENV.stepTurn(' + t + '); return ""');
    if (!oldOnesHuman) { const now = paid(vmA); const d = Math.max(0, now - prevPaidA); aiPaid += d; paidByPackRole[prKey] += d; prevPaidA = now; }
    const awakened = callLua(vmA, 'return tostring(Game.GetProperty("OO_AWAKENED") or 0)') === '1';
    if (oldOnesHuman && !awakened && fRand(3) === 0) {
      const row = pk.rows[fRand(pk.rows.length)];
      const xy = callLua(vmA, 'local x, y = __TargetFor("' + row.Kind + '"); return tostring(x) .. "," .. tostring(y)').split(',');
      humanRequests++;
      const before = paid(vmA);
      const opCode = '__ENV.fire("OldOnes_DoPrep", 0, { OptionType="' + row.PrepOptionType + '", X=' + xy[0] + ', Y=' + xy[1] + ' }); return ""';
      callLua(vmA, opCode); callLua(vmB, opCode);
      const after = paid(vmA);
      if (after > before) { humanPaid += after - before; paidByPackRole[prKey] += after - before; kindSuccess[row.Kind] = (kindSuccess[row.Kind] || 0) + 1; }
      prevPaidA = after;
    }
    // Human defender counterplay clicks (rival player 1)
    if (fRand(6) === 0) {
      const rifts = callLua(vmA, 'return tostring(Game.GetProperty("OO_RIFTS") or "")');
      let dOp;
      if (awakened && fRand(2) === 0) {
        dOp = '__ENV.fire("OldOnes_ChannelCounterRitual", 1, {}); return ""';
      } else if (awakened && rifts !== '') {
        const rc = callLua(vmA, 'local s = tostring(Game.GetProperty("OO_RIFT_COORDS") or ""); local x, y = string.match(s, "%((%-?%d+),(%-?%d+)%)"); return tostring(x) .. "," .. tostring(y)');
        if (!rc.startsWith('nil')) { dOp = '__ENV.fire("OldOnes_SealRift", 1, { X=' + rc.split(',')[0] + ', Y=' + rc.split(',')[1] + ' }); return ""'; }
      } else if (!awakened) {
        dOp = '__ENV.fire("OldOnes_Investigate", 1, { X=8, Y=2 }); return ""';
      }
      if (dOp) {
        const b = callLua(vmA, 'return tostring(Game.GetProperty("OO_DEFENDER_MSG_1") or "") .. "|" .. tostring(Game.GetProperty("OO_RIFTS") or "") .. "|" .. tostring(Game.GetProperty("OO_NET_INF_CITIES") or "")');
        callLua(vmA, dOp); callLua(vmB, dOp); defenderClicks++;
        const a = callLua(vmA, 'return tostring(Game.GetProperty("OO_DEFENDER_MSG_1") or "") .. "|" .. tostring(Game.GetProperty("OO_RIFTS") or "") .. "|" .. tostring(Game.GetProperty("OO_NET_INF_CITIES") or "")');
        if (a !== b) defenderEffective++;
      }
    }
    if (oldOnesHuman) {
      const pending = Number(callLua(vmA, 'return tostring(Game.GetProperty("OO_PENDING_BOON_TIER") or 0)'));
      if (pending >= 2 && pending <= 4) {
        const picks = { 2: 'TIDAL_VEIL', 3: 'SUNKEN_CHORUS', 4: 'DREAD_SOVEREIGN' };
        const bOp = '__ENV.fire("OldOnes_ChooseBoon", 0, { Tier=' + pending + ', Boon="' + picks[pending] + '" }); return ""';
        callLua(vmA, bOp); callLua(vmB, bOp);
        humanBoonPicks++;
      }
    }
    if (oldOnesHuman) {
      const priest = ['GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT','GOVERNOR_PROMOTION_OLDONES_DREAM_VOICE','GOVERNOR_PROMOTION_OLDONES_ABYSSAL_TITHE','GOVERNOR_PROMOTION_OLDONES_INNSMOUTH_SHROUD','GOVERNOR_PROMOTION_OLDONES_CALL_DEEP','GOVERNOR_PROMOTION_OLDONES_HERALD_AWAKENING'];
      for (const promo of priest) {
        const beforeP = Number(callLua(vmA, 'return tostring(Game.GetProperty("OO_GOVP_' + promo + '") or 0)'));
        if (beforeP !== 1) {
          const pOp = '__ENV.fire("OldOnes_UnlockGovPromo", 0, { Promo="' + promo + '" }); return ""';
          callLua(vmA, pOp); callLua(vmB, pOp);
          break;
        }
      }
      const tOp = '__ENV.fire("OldOnes_StudyTome", 0, {}); return ""';
      callLua(vmA, tOp); callLua(vmB, tOp);
    }
    for (const pid of [1, 2, 3]) {
      const pendingRaw = String(callLua(vmA, 'local v = Game.GetProperty("OO_SANITY_CRISIS_CITY_' + pid + '"); if v == nil then return "nil" end; return tostring(v)'));
      const pending = (pendingRaw === 'nil' || pendingRaw === '') ? -1 : Number(pendingRaw);
      if (pending >= 0) {
        const choice = (t % 2 === 0) ? 'STUDY' : 'QUARANTINE';
        const sOp = '__ENV.fire("OldOnes_ResolveCityEvent", ' + pid + ', { Choice="' + choice + '", CityID=' + pending + ' }); return ""';
        callLua(vmA, sOp); callLua(vmB, sOp);
      }
    }
    {
      const cChoice = (t % 2 === 0) ? 2 : 1;
      const cOp = '__ENV.fire("OldOnes_TriggerConjunction", 0, { Choice=' + cChoice + ' }); return ""';
      callLua(vmA, cOp); callLua(vmB, cOp);
      for (const pid of [1, 2]) {
        const eChoice = (t % 3 === 0) ? 2 : 1;
        const eOp = '__ENV.fire("OldOnes_LaunchExpedition", ' + pid + ', { Choice=' + eChoice + ' }); return ""';
        callLua(vmA, eOp); callLua(vmB, eOp);
      }
    }
    if (fRand(5) === 0) {
      const dirs = ['MARTIAL_CURFEW', 'ARCANE_LIGHTHOUSE', 'SACRED_WARD'];
      const dName = dirs[fRand(3)];
      const beforeD = Number(callLua(vmA, 'return tostring(Game.GetProperty("OO_DIRECTIVE_COUNT") or 0)'));
      const dirOp = '__ENV.fire("OldOnes_ActivateDirective", 1, { Directive="' + dName + '" }); return ""';
      callLua(vmA, dirOp); callLua(vmB, dirOp);
      const afterD = Number(callLua(vmA, 'return tostring(Game.GetProperty("OO_DIRECTIVE_COUNT") or 0)'));
      if (afterD > beforeD) directiveActivations += (afterD - beforeD);
    }
    const acA = callLua(vmA, 'return tostring(Game.GetProperty("OO_ACTIVE_CRISIS") or "")');
    if (acA !== '' && oldOnesHuman) {
      const choice = (fRand(2) === 0) ? 'SUPPRESS' : 'ESCALATE';
      const cOp = '__ENV.fire("OldOnes_ResolveCrisis", 0, { CrisisType="' + acA + '", Choice="' + choice + '" }); return ""';
      callLua(vmA, cOp); callLua(vmB, cOp); crisesResolved++;
      const acAfter = callLua(vmA, 'return tostring(Game.GetProperty("OO_ACTIVE_CRISIS") or "")');
      if (acAfter !== acA) crisesEffective++;
    }
    if (t === reloadTurn) {
      const snap = extractSnapshot(vmB);
      const wasAwake = callLua(vmB, 'return tostring(Game.GetProperty("OO_AWAKENED") or 0)') === '1';
      vmB = resetVM(VM_B_RELOAD, { ...opts, startTurn: t, snapshot: snap });
      callLua(vmB, TARGET_LUA + '; return ""');
      totalReloads++;
      if (wasAwake) { postAwakenReloads++; if (oldOnesHuman) humanPostAwakenReloads++; }
      const wA0 = callLua(vmA, 'return __ENV.world()'), wB0 = callLua(vmB, 'return __ENV.world()');
      if (wA0 !== wB0) { worldMismatches++; desyncs++; console.error('RELOAD WORLD MISMATCH c=' + c + ' t=' + t + ' A=' + wA0 + ' B=' + wB0); }
      if (!mutationDetected && wasAwake) {
        // Negative control: delete the boss city on the reloaded peer; the world comparison must catch it.
        const before = callLua(vmB, 'return Players[0]:GetCities():GetCount()');
        if (Number(before) > 0) {
          callLua(vmB, '__ENV.dropCity(); return ""');
          mutationDetected = callLua(vmA, 'return __ENV.world()') !== callLua(vmB, 'return __ENV.world()');
          vmB = resetVM(VM_B_RELOAD, { ...opts, startTurn: t, snapshot: snap });
          callLua(vmB, TARGET_LUA + '; return ""');
        }
      }
    }
    const hA = callLua(vmA, 'return __ENV.hash()');
    const hB = callLua(vmB, 'return __ENV.hash()');
    const wA = callLua(vmA, 'return __ENV.world()');
    const wB = callLua(vmB, 'return __ENV.world()');
    totalTurns++;
    if (hA !== hB) { desyncs++; console.error('DESYNC c=' + c + ' t=' + t + ' A=' + hA + ' B=' + hB); break; }
    if (wA !== wB) { worldMismatches++; desyncs++; console.error('WORLD DESYNC c=' + c + ' t=' + t + ' A=' + wA + ' B=' + wB); break; }
  }
  if (Number(callLua(vmA, 'return tostring(Game.GetProperty("OO_CRISIS_STAGE") or 0)')) >= 3) stage3Campaigns++;
  totalWorldReactions += Number(callLua(vmA, 'return tostring(Game.GetProperty("OO_REACT_COUNT") or 0)'));
  totalCoalitionCasts += Number(callLua(vmA, 'return tostring(Game.GetProperty("OO_COALITION_CASTS") or 0)'));
}
const packRoleOk = Object.values(paidByPackRole).every(v => v > 0) && Object.keys(paidByPackRole).length === 8;
console.log(JSON.stringify({ numCampaigns, totalTurns, totalReloads, postAwakenReloads, humanPostAwakenReloads, humanRequests, humanPaid, humanBoonPicks, directiveActivations, aiPaid, paidByPackRole, kindSuccess, crisesResolved, crisesEffective, defenderClicks, defenderEffective, stage3Campaigns, totalWorldReactions, totalCoalitionCasts, worldMismatches, mutationDetected, desyncs }));
const ok = desyncs === 0 && humanPaid > 0 && packRoleOk && crisesEffective > 0 && mutationDetected && postAwakenReloads > 0 && stage3Campaigns > 0 && totalWorldReactions > 0;
process.exit(ok ? 0 : 1);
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
            print(res.stdout)
            print(f"MP FUZZ RESULT: FAIL ({elapsed:.2f}s)")
            return 1
        s = json.loads(res.stdout.strip())
        print(
            f"MP FUZZ RESULT: PASS — {s['numCampaigns']} randomized campaigns "
            f"(40 Cthulhu + 40 Nyarlathotep + 40 Hastur + 40 Yog-Sothoth; Human + AI Boss; Secret Cultist + Endgame), "
            f"{s['totalTurns']} turn hashes checked, {s['totalReloads']} mid-game Save->Fresh-VM-Reloads, "
            f"{s['humanPaid']} paid HUMAN preps ({s['humanRequests']} human requests) + {s['aiPaid']} paid AI-boss preps, "
            f"paid by pack/role {s['paidByPackRole']}, paid by kind {s['kindSuccess']}, "
            f"{s['crisesEffective']}/{s['crisesResolved']} crisis dispatches changed state, "
            f"{s['defenderEffective']}/{s['defenderClicks']} defender actions changed state, "
            f"{s['postAwakenReloads']} post-Awakening reloads ({s['humanPostAwakenReloads']} human Cthulhu), "
            f"Stage3={s['stage3Campaigns']} campaigns, WorldReactions={s['totalWorldReactions']}, CoalitionCasts={s['totalCoalitionCasts']}, {s['worldMismatches']} world mismatches, deleted-city negative control detected={s['mutationDetected']}, {s['desyncs']} desyncs ({elapsed:.2f}s)"
        )
        return 0
    finally:
        os.unlink(data_path)

if __name__ == "__main__":
    sys.exit(main())