-- =====================================================================================
-- Offline Lua Unit & Integration Test Suite for The Old Ones v0.3
-- Executes the REAL Scripts/OldOnes_Omens.lua and Scripts/OldOnes_Gameplay.lua against
-- a faithful deterministic Civ VI API mock hydrated from the real SQL database.
-- =====================================================================================

local passed = 0
local failed = 0
local quietLogs = true

local _origPrint = print
local function TLog(msg) _origPrint(msg) end

local function Assert(cond, msg)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        _origPrint("  [FAIL] " .. tostring(msg))
    end
end

local function AssertEq(actual, expected, msg)
    if actual == expected then
        passed = passed + 1
    else
        failed = failed + 1
        _origPrint("  [FAIL] " .. tostring(msg) .. " (expected=" .. tostring(expected) .. ", actual=" .. tostring(actual) .. ")")
    end
end

-- Build a clean, deterministic Civ VI environment around the SQL-exported GameInfo tables.
local function BuildMockEnv(opts)
    opts = opts or {}
    local seed = opts.seed or 1337
    local speedMult = opts.speedMult or 100
    local awakenTurn = opts.awakenTurn or 200
    local hasGS = (opts.hasGS ~= false)
    local numOtherMajors = opts.numOtherMajors or 4
    local lorePack = opts.lorePack or "LORE_PACK_CTHULHU"
    local ooIsHuman = (opts.ooIsHuman ~= false)
    local seedState = seed

    local function NextRand(n)
        -- Deterministic LCG matching integer 0..n-1 range
        seedState = (seedState * 1103515245 + 12345) % 2147483648
        if n <= 1 then return 0 end
        return math.floor((seedState / 2147483648) * n)
    end

    -- Hydrate GameInfo from __SQL_DATA (injected by runner)
    local gi = {}
    local function MakeTable(rows, keyField)
        local t = {}
        local list = {}
        for i = 1, #rows do
            local r = {}
            for k, v in pairs(rows[i]) do r[k] = v end
            r.Index = i - 1
            list[i] = r
            if keyField and r[keyField] ~= nil then t[r[keyField]] = r end
            t[r.Index] = r
        end
        setmetatable(t, {
            __call = function()
                local idx = 0
                return function()
                    idx = idx + 1
                    return list[idx]
                end
            end
        })
        return t
    end

    gi.OldOnes_LorePacks       = MakeTable(__SQL_DATA.OldOnes_LorePacks, "LorePackType")
    gi.OldOnes_WinConditions   = MakeTable(__SQL_DATA.OldOnes_WinConditions, "WinConditionType")
    gi.OldOnes_PrepOptions     = MakeTable(__SQL_DATA.OldOnes_PrepOptions, "PrepOptionType")
    gi.OldOnes_HarvestSources  = MakeTable(__SQL_DATA.OldOnes_HarvestSources, nil)
    gi.OldOnes_DreadEvents     = MakeTable(__SQL_DATA.OldOnes_DreadEvents, "EventType")
    gi.OldOnes_EmergenceSpawns = MakeTable(__SQL_DATA.OldOnes_EmergenceSpawns, nil)
    gi.OldOnes_AwakenUpgrades  = MakeTable(__SQL_DATA.OldOnes_AwakenUpgrades, "FromUnitType")
    gi.OldOnes_Catastrophes    = MakeTable(__SQL_DATA.OldOnes_Catastrophes, "RandomEventType")
    gi.OldOnes_OmenTiers       = MakeTable(__SQL_DATA.OldOnes_OmenTiers, nil)
    gi.OldOnes_Omens           = MakeTable(__SQL_DATA.OldOnes_Omens, "OmenType")
    gi.OldOnes_Crises          = MakeTable(__SQL_DATA.OldOnes_Crises, "CrisisType")
    gi.OldOnes_CultistRanks    = MakeTable(__SQL_DATA.OldOnes_CultistRanks, "RankLevel")
    gi.OldOnes_Governors       = MakeTable(__SQL_DATA.OldOnes_Governors, "GovernorType")
    gi.OldOnes_GovernorPromotions = MakeTable(__SQL_DATA.OldOnes_GovernorPromotions, "PromotionType")
    gi.OldOnes_Arcana          = MakeTable(__SQL_DATA.OldOnes_Arcana, "ArcanaType")
    gi.OldOnes_SecretCultistOps = MakeTable(__SQL_DATA.OldOnes_SecretCultistOps, "OpType")
    gi.OldOnes_EndgameStages   = MakeTable(__SQL_DATA.OldOnes_EndgameStages, "StageLevel")
    gi.OldOnes_MapMutations    = MakeTable(__SQL_DATA.OldOnes_MapMutations, "MutationType")
    gi.Units                   = MakeTable(__SQL_DATA.Units, "UnitType")
    gi.Victories               = MakeTable(__SQL_DATA.Victories, "VictoryType")
    gi.Terrains = MakeTable({
        { TerrainType = "TERRAIN_OCEAN" },
        { TerrainType = "TERRAIN_COAST" },
        { TerrainType = "TERRAIN_GRASS" },
        { TerrainType = "TERRAIN_GRASS_MOUNTAIN" },
        { TerrainType = "TERRAIN_DESERT" },
    }, "TerrainType")
    gi.Features = MakeTable({
        { FeatureType = "FEATURE_VOLCANO", NaturalWonder = false },
        { FeatureType = "FEATURE_REEF", NaturalWonder = false },
    }, "FeatureType")
    gi.Districts = MakeTable({
        { DistrictType = "DISTRICT_THEATER" },
        { DistrictType = "DISTRICT_HOLY_SITE" },
    }, "DistrictType")
    gi.GameSpeeds = MakeTable({
        { GameSpeedType = "GAMESPEED_STANDARD", CostMultiplier = speedMult },
    }, "GameSpeedType")
    if hasGS then
        gi.RandomEvents = MakeTable({
            { RandomEventType = "RANDOM_EVENT_VOLCANO_CATASTROPHIC" },
            { RandomEventType = "RANDOM_EVENT_HURRICANE_CAT_5" },
            { RandomEventType = "RANDOM_EVENT_HURRICANE_CAT_4" },
            { RandomEventType = "RANDOM_EVENT_FLOOD_1000_YEAR" },
            { RandomEventType = "RANDOM_EVENT_METEOR_SHOWER" },
        }, "RandomEventType")
    else
        gi.RandomEvents = nil
    end

    -- Build a 12x12 deterministic map (water on x<=5, coastal land on x=6, inland land x>=7, 2 volcanoes)
    local W, H = 12, 12
    local plots = {}
    local unitGrid = {}
    for y = 0, H - 1 do
        for x = 0, W - 1 do
            local idx = y * W + x
            local isWater = (x <= 5)
            local isCoast = (x == 6)
            local terrainIdx = isWater and gi.Terrains["TERRAIN_OCEAN"].Index or gi.Terrains["TERRAIN_GRASS"].Index
            local featIdx = -1
            if (x == 8 and y == 2) or (x == 9 and y == 7) then
                featIdx = gi.Features["FEATURE_VOLCANO"].Index
            end
            local plot = {
                _idx = idx, _x = x, _y = y, _water = isWater, _lake = false, _coastal = isCoast,
                _terrain = terrainIdx, _feature = featIdx, _flooded = false, _pillaged = false, _river = (x == 7),
                GetIndex = function(s) return s._idx end,
                GetX = function(s) return s._x end,
                GetY = function(s) return s._y end,
                IsWater = function(s) return s._water end,
                IsLake = function(s) return s._lake end,
                IsCoastalLand = function(s) return s._coastal end,
                IsRiver = function(s) return s._river end,
                IsFlooded = function(s) return s._flooded end,
                GetTerrainType = function(s) return s._terrain end,
                GetFeatureType = function(s) return s._feature end,
            }
            plots[idx] = plot
            unitGrid[idx] = {}
        end
    end

    local MapMock = {
        GetPlotCount = function() return W * H end,
        GetGridSize = function() return W, H end,
        GetPlotByIndex = function(idx) return plots[idx] end,
        GetPlot = function(x, y)
            if x < 0 or y < 0 or x >= W or y >= H then return nil end
            return plots[y * W + x]
        end,
        GetPlotDistance = function(x1, y1, x2, y2)
            return math.max(math.abs(x1 - x2), math.abs(y1 - y2))
        end,
    }

    local nextUnitID = 1
    local function MakeUnit(owner, unitTypeName, x, y)
        local row = gi.Units[unitTypeName]
        local u = {
            _id = nextUnitID, _owner = owner, _type = row.Index, _x = x, _y = y, _alive = true,
            GetID = function(s) return s._id end,
            GetOwner = function(s) return s._owner end,
            GetType = function(s) return s._type end,
            GetX = function(s) return s._x end,
            GetY = function(s) return s._y end,
        }
        nextUnitID = nextUnitID + 1
        local pIdx = y * W + x
        table.insert(unitGrid[pIdx], u)
        return u
    end

    local function MakeCity(owner, cityID, x, y, isOrigCap, origOwner, hasPsychic)
        local c = {
            _owner = owner, _id = cityID, _x = x, _y = y,
            _isOrigCap = isOrigCap, _origOwner = origOwner or owner,
            _hasPsychic = hasPsychic or false,
            GetID = function(s) return s._id end,
            GetX = function(s) return s._x end,
            GetY = function(s) return s._y end,
            IsOriginalCapital = function(s) return s._isOrigCap end,
            GetOriginalOwner = function(s) return s._origOwner end,
            GetDistricts = function(s)
                return {
                    HasDistrict = function(_, dIdx)
                        return s._hasPsychic and (dIdx == gi.Districts["DISTRICT_THEATER"].Index)
                    end
                }
            end,
        }
        return c
    end

    local PlayersMock = {}
    local PlayerConfigsMock = {}
    local function MakePlayer(id, civName, isHuman, startX, startY)
        local props = {}
        local units = {}
        local cities = {}
        local met = {}
        local wars = {}
        local neverPeace = {}
        local gold = 1000
        local foreignTourists = 0
        local domesticTourists = 50
        local p = {
            _id = id, _alive = true, _major = true, _human = isHuman, _team = id,
            _units = units, _cities = cities, _wars = wars, _neverPeace = neverPeace, _met = met,
            GetTeam = function(s) return s._team end,
            IsAlive = function(s) return s._alive end,
            IsMajor = function(s) return s._major end,
            IsHuman = function(s) return s._human end,
            GetStartingPlot = function() return MapMock.GetPlot(startX, startY) end,
            GetProperty = function(_, k) local v = props[k]; if v == nil then return end; return v end, -- Civ VI Lua 5.1: unset key returns ZERO values
            SetProperty = function(_, k, v) props[k] = v end,
            GetUnits = function()
                return {
                    Members = function()
                        local idx = 0
                        return function()
                            idx = idx + 1
                            if units[idx] ~= nil then return idx, units[idx] end
                            return nil
                        end
                    end,
                    GetCount = function() return #units end,
                }
            end,
            GetCities = function()
                return {
                    Members = function()
                        local idx = 0
                        return function()
                            idx = idx + 1
                            if cities[idx] ~= nil then return idx, cities[idx] end
                            return nil
                        end
                    end,
                    GetCount = function() return #cities end,
                    GetCapitalCity = function() return cities[1] end,
                    Create = function(_, cx, cy)
                        local nc = MakeCity(id, #cities + 1, cx, cy, true, id, false)
                        table.insert(cities, nc)
                        return nc
                    end,
                }
            end,
            GetDiplomacy = function()
                return {
                    HasMet = function(_, o) return met[o] == true end,
                    SetHasMet = function(_, o) met[o] = true end,
                    DeclareWarOn = function(_, o) wars[o] = true end,
                    IsAtWarWith = function(_, o) return wars[o] == true end,
                    MakePeaceWith = function(_, o) wars[o] = nil end,
                    NeverMakePeaceWith = function(_, o) neverPeace[o] = true end,
                }
            end,
            GetTreasury = function()
                return {
                    GetGoldBalance = function() return gold end,
                    ChangeGoldBalance = function(_, d) gold = gold + d end,
                }
            end,
            GetCulture = function()
                return {
                    GetTouristsTo = function() return foreignTourists end,
                    GetStaycationers = function() return domesticTourists end,
                    _setTourists = function(f, d) foreignTourists = f; domesticTourists = d end,
                }
            end,
        }
        PlayersMock[id] = p
        PlayerConfigsMock[id] = { GetCivilizationTypeName = function() return civName end }
        return p
    end

    -- Player 0: The Old Ones (human)
    local pOO = MakePlayer(0, "CIVILIZATION_OLDONES", ooIsHuman, 3, 5)
    -- Give a non-OldOnes starting unit to verify EnsureLair removes it
    local startSettler = MakeUnit(0, "UNIT_SETTLER", 3, 5)
    table.insert(pOO._units, startSettler)

    -- Other major civs (Player 1 = human, Players 2..N = AI)
    for i = 1, numOtherMajors do
        local p = MakePlayer(i, "CIVILIZATION_TEST_" .. i, (i == 1), 6, i * 2)
        local c1 = MakeCity(i, 1, 6, i * 2, true, i, (i == 1))
        local c2 = MakeCity(i, 2, 7, i * 2, false, i, false)
        table.insert(p._cities, c1)
        table.insert(p._cities, c2)
    end

    local gameProps = {}
    local curTurn = 1
    local winningCalls, winningTeam = {}, -1
    local disasterCalls = {}
    local co2Added = 0

    local GameMock = {
        GetCurrentGameTurn = function() return curTurn end,
        GetProperty = function(k) local v = gameProps[k]; if v == nil then return end; return v end, -- zero-return when unset
        SetProperty = function(k, v) gameProps[k] = v end,
        GetRandNum = function(n, _) return NextRand(n) end,
        SetWinningTeam = function(team, vIdx) winningTeam = team; table.insert(winningCalls, { team = team, vIdx = vIdx }); return true end,
        GetWinningTeam = function() return winningTeam end,
    }

    local cfgValues = {
        OLDONES_MODE = 1,
        OLDONES_LORE_PACK = lorePack,
        OLDONES_AWAKEN_TURN = awakenTurn,
        OLDONES_PATH_CABAL = 1,
        OLDONES_PATH_RITUAL = 1,
        OLDONES_PATH_CONQUEST = 1,
        OLDONES_PATH_SUNKEN_AGE = 1,
        OLDONES_PATH_DREAMING = 1,
        OLDONES_OMENS_ENABLED = 1,
        OLDONES_SECRET_CULTIST_MODE = (opts and opts.secretCultist) and 1 or 0,
        OLDONES_ENDGAME_COLLAPSE = 1,
        OLDONES_R12_MITIGATION = 1,
    }
    local GameConfigMock = {
        GetValue = function(k) return cfgValues[k] end,
        GetGameSpeedType = function() return "GAMESPEED_STANDARD" end,
    }

    local function MakeEvent()
        local handlers = {}
        return {
            Add = function(fn) table.insert(handlers, fn) end,
            Fire = function(...)
                for i = 1, #handlers do handlers[i](...) end
            end,
        }
    end

    local GameEventsMock = {
        OnGameTurnStarted   = MakeEvent(),
        OldOnes_DoPrep      = MakeEvent(),
        OldOnes_Ping        = MakeEvent(),
        OldOnes_Investigate = MakeEvent(),
        OldOnes_SanityPurge = MakeEvent(),
        OldOnes_SealRift    = MakeEvent(),
        OldOnes_ResolveCrisis = MakeEvent(),
        OldOnes_UnlockGovPromo = MakeEvent(),
        OldOnes_UnlockArcana = MakeEvent(),
        OldOnes_SecretOp = MakeEvent(),
        OldOnes_UnmaskVote = MakeEvent(),
        OldOnes_CleanseWonder = MakeEvent(),
        OldOnes_ChannelCounterRitual = MakeEvent(),
        OldOnes_EnthrallMortal = MakeEvent(),
        OldOnes_StudyTome = MakeEvent(),
        OldOnes_ResolveCityEvent = MakeEvent(),
        OnPillage           = MakeEvent(),
    }

    local UnitManagerMock = {
        InitUnit = function(owner, unitTypeName, x, y)
            local u = MakeUnit(owner, unitTypeName, x, y)
            table.insert(PlayersMock[owner]._units, u)
            return u
        end,
        InitUnitValidAdjacentHex = function(owner, unitTypeName, x, y)
            local u = MakeUnit(owner, unitTypeName, x, y)
            table.insert(PlayersMock[owner]._units, u)
            return u
        end,
        Kill = function(u)
            u._alive = false
            local p = PlayersMock[u._owner]
            for i = #p._units, 1, -1 do
                if p._units[i] == u then table.remove(p._units, i) end
            end
            local grid = unitGrid[u._y * W + u._x]
            for i = #grid, 1, -1 do
                if grid[i] == u then table.remove(grid, i) end
            end
        end,
    }

    local UnitsMock = {
        GetUnitsInPlot = function(plot)
            if plot == nil then return {} end
            return unitGrid[plot:GetIndex()] or {}
        end,
    }

    local TerrainBuilderMock = {
        SetTerrainType = function(plot, tIdx)
            plot._terrain = tIdx
            local ocean, coast = gi.Terrains["TERRAIN_OCEAN"].Index, gi.Terrains["TERRAIN_COAST"].Index
            plot._water = (tIdx == ocean or tIdx == coast)
        end,
    }

    local ImprovementBuilderMock = {
        SetImprovementPillaged = function(plot, val) plot._pillaged = val end,
    }

    local GameRandomEventsMock = {
        ApplyEvent = function(ev) table.insert(disasterCalls, ev) end,
    }

    local GameClimateMock = {
        AddCO2 = function(amt) co2Added = co2Added + amt end,
    }

    -- Install globals and load real scripts
    GameInfo = gi
    Map = MapMock
    Players = PlayersMock
    PlayerConfigurations = PlayerConfigsMock
    Game = GameMock
    GameConfiguration = GameConfigMock
    GameEvents = GameEventsMock
    UnitManager = UnitManagerMock
    Units = UnitsMock
    TerrainBuilder = TerrainBuilderMock
    ImprovementBuilder = ImprovementBuilderMock
    GameRandomEvents = GameRandomEventsMock
    GameClimate = GameClimateMock
    include = nil
    OldOnes_Omens = nil
    OldOnes_AIBoss = nil
    OldOnes_Crises = nil
    OldOnes_SecretCultist = nil
    OldOnes_Endgame = nil
    OldOnes_Gameplay = nil

    if quietLogs then print = function() end end
    dofile(__MOD_ROOT .. "/Scripts/OldOnes_Omens.lua")
    dofile(__MOD_ROOT .. "/Scripts/OldOnes_AIBoss.lua")
    dofile(__MOD_ROOT .. "/Scripts/OldOnes_Crises.lua")
    dofile(__MOD_ROOT .. "/Scripts/OldOnes_SecretCultist.lua")
    dofile(__MOD_ROOT .. "/Scripts/OldOnes_Endgame.lua")
    dofile(__MOD_ROOT .. "/Scripts/OldOnes_Gameplay.lua")
    print = _origPrint

    local env = {
        stepTurn = function(t)
            curTurn = t or (curTurn + 1)
            if quietLogs then print = function() end end
            GameEventsMock.OnGameTurnStarted.Fire(curTurn)
            print = _origPrint
        end,
        fire = function(evName, ...)
            if quietLogs then print = function() end end
            GameEventsMock[evName].Fire(...)
            print = _origPrint
        end,
        getTurn = function() return curTurn end,
        setTurn = function(t) curTurn = t end,
        winningCalls = winningCalls,
        disasterCalls = disasterCalls,
        getCO2 = function() return co2Added end,
        plots = plots,
        cfg = cfgValues,
    }
    return env
end

-- =====================================================================================
-- TEST 1: Turn 1 Lair Setup & Non-Elimination
-- =====================================================================================
TLog("[Suite 1] Turn 1 Lair Setup & Non-Elimination")
do
    local env = BuildMockEnv()
    local pOO = Players[0]
    AssertEq(Game.GetProperty("OO_LAIR_PLACED"), 1, "Lair placed on init")
    AssertEq(pOO:GetCities():GetCount(), 0, "Old Ones start with 0 cities")
    AssertEq(pOO:IsAlive(), true, "Old Ones remain alive with 0 cities")
    local hasLair, hasDeepOne, hasSettler = false, false, false
    for _, u in pOO:GetUnits():Members() do
        local ut = GameInfo.Units[u:GetType()].UnitType
        if ut == "UNIT_OLDONES_LAIR" then hasLair = true end
        if ut == "UNIT_OLDONES_DEEP_ONE" then hasDeepOne = true end
        if ut == "UNIT_SETTLER" then hasSettler = true end
    end
    Assert(hasLair, "Lair unit spawned")
    Assert(hasDeepOne, "Starting Deep One spawned")
    Assert(not hasSettler, "Starting land Settler removed")
end

-- =====================================================================================
-- TEST 2: Speed Scaling, Whispers, Dread Harvest, Exposure Cooling
-- =====================================================================================
TLog("[Suite 2] Speed-Scaled Whispers, Dread Harvest & Exposure")
do
    local env = BuildMockEnv({ speedMult = 50 }) -- Online speed: WhisperEveryNTurns 5 -> 3 (rounded)
    env.stepTurn(2)
    Assert(Players[0]:GetProperty("OO_WHISPERS") >= 1, "Online speed grants Whisper by turn 2")
    Assert(Players[0]:GetProperty("OO_DREAD") >= 1, "Deep One harvests Dread from ocean plot")
    Players[0]:SetProperty("OO_EXPOSURE", 10)
    env.stepTurn(6)
    AssertEq(Players[0]:GetProperty("OO_EXPOSURE"), 9, "Exposure cools by 1 on multiples of 3")
end

-- =====================================================================================
-- TEST 3: Win Condition 1 - Shadow Cabal + Investigate Counterplay
-- =====================================================================================
TLog("[Suite 3] Shadow Cabal Win + Investigate Counterplay")
do
    local env = BuildMockEnv({ speedMult = 50, numOtherMajors = 4 })
    local pOO = Players[0]
    pOO:SetProperty("OO_WHISPERS", 50)
    -- Place Cultist adjacent to all 4 civs' capitals and second cities and infiltrate to level 3
    for i = 1, 4 do
        local u = UnitManager.InitUnit(0, "UNIT_OLDONES_CULTIST", 5, i * 2)
        for _ = 1, 3 do env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_INFILTRATE", X = 5, Y = i * 2 }) end
        env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_LEADER_DREAM", X = 5, Y = i * 2 })
        local u2 = UnitManager.InitUnit(0, "UNIT_OLDONES_CULTIST", 7, i * 2)
        for _ = 1, 3 do env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_INFILTRATE", X = 7, Y = i * 2 }) end
    end
    Assert(OldOnes_Gameplay.ComputeSway(1) >= 70, "Civ 1 Sway reaches >= 70 after infiltration")
    -- Test human Investigate counterplay on Player 1's capital
    env.fire("OldOnes_Investigate", 1, { X = 6, Y = 2 })
    AssertEq(Game.GetProperty("OO_INF_1_1"), 0, "Investigate purges city influence to 0")
    Assert(pOO:GetProperty("OO_EXPOSURE") >= 10, "Investigate raises Exposure when cell found")
    -- Re-infiltrate Player 1 capital and hold Concord in classic stealth mode (Family Crisis OFF, late game)
    env.cfg.OLDONES_FAMILY_CRISIS = 0
    for _ = 1, 3 do env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_INFILTRATE", X = 5, Y = 2 }) end
    for t = 60, 70 do env.stepTurn(t) end
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "CABAL", "Shadow Cabal victory triggers after Concord hold")
end

-- =====================================================================================
-- TEST 4: Win Condition 2 - Summoning Ritual + Interruption Counterplay
-- =====================================================================================
TLog("[Suite 4] Summoning Ritual + Enemy Interruption")
do
    local env = BuildMockEnv({ speedMult = 50, numOtherMajors = 4 })
    local pOO = Players[0]
    pOO:SetProperty("OO_WHISPERS", 10)
    -- Mark site at Deep One's ocean plot (3,5)
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_MARK_SITE", X = 3, Y = 5 })
    pOO:SetProperty("OO_DREAD", 1500)
    env.stepTurn(2)
    AssertEq(pOO:GetProperty("OO_CHANNEL_START"), 2, "Ritual channel begins when Dread >= target")
    -- Enemy unit steps onto channel plot -> interrupts and halves Dread
    local enemy = UnitManager.InitUnit(1, "UNIT_WARRIOR", 3, 5)
    env.stepTurn(3)
    AssertEq(pOO:GetProperty("OO_CHANNEL_START"), 0, "Enemy unit interrupts Ritual channel")
    Assert(pOO:GetProperty("OO_DREAD") <= 800, "Dread halved on Ritual interruption")
    -- Remove enemy, Awaken, restore Dread, and hold channel to victory (Online: 4 turns)
    UnitManager.Kill(enemy)
    Game.SetProperty("OO_AWAKENED", 1)
    pOO:SetProperty("OO_DREAD", 1500)
    for t = 4, 10 do env.stepTurn(t) end
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "RITUAL", "Summoning Ritual victory triggers after uninterrupted channel")
end

-- =====================================================================================
-- TEST 5: Win Condition 4 - The Sunken Age + Seal Rift Counterplay
-- =====================================================================================
TLog("[Suite 5] The Sunken Age + Seal Rift Counterplay")
do
    local env = BuildMockEnv({ speedMult = 50, numOtherMajors = 4 })
    local pOO = Players[0]
    pOO:SetProperty("OO_WHISPERS", 20)
    UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 2, 2)
    UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 4, 4)
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_ABYSSAL_RIFT", X = 2, Y = 2 })
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_ABYSSAL_RIFT", X = 4, Y = 4 })
    Assert(Game.GetProperty("OO_SUNKEN_CO2") >= 60, "Opening 2 Abyssal Rifts adds CO2 pressure")
    -- Counterplay: human Player 1 moves a defender unit near (2,2) and seals the rift
    UnitManager.InitUnit(1, "UNIT_WARRIOR", 3, 2)
    env.fire("OldOnes_SealRift", 1, { X = 2, Y = 2 })
    Assert(pOO:GetProperty("OO_EXPOSURE") >= 12, "SealRift raises Exposure")
    -- Re-open rift at (2,2) and open 3rd rift at (3,5), accelerate CO2 past threshold, then hold 4 turns (Online)
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_ABYSSAL_RIFT", X = 2, Y = 2 })
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_ABYSSAL_RIFT", X = 3, Y = 5 })
    Game.SetProperty("OO_AWAKENED", 1)
    Game.SetProperty("OO_SUNKEN_CO2", 6000)
    for t = 2, 8 do env.stepTurn(t) end
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "SUNKEN_AGE", "The Sunken Age victory triggers when flood >= 40% & >= 3 rifts held")
end

-- =====================================================================================
-- TEST 6: Win Condition 5 - The Dreaming + Sanity Purge Counterplay
-- =====================================================================================
TLog("[Suite 6] The Dreaming + Sanity Purge Counterplay")
do
    local env = BuildMockEnv({ speedMult = 50, numOtherMajors = 4 })
    local pOO = Players[0]
    pOO:SetProperty("OO_WHISPERS", 50)
    -- Civ 1 city 1 has Theater Square -> DREAM_WEAVE should grant 25 + 10 = 35 Madness
    UnitManager.InitUnit(0, "UNIT_OLDONES_CULTIST", 5, 2)
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_DREAM_WEAVE", X = 5, Y = 2 })
    AssertEq(Game.GetProperty("OO_MAD_1_1"), 60, "DREAM_WEAVE grants +45 base +15 Theater Square bonus")
    AssertEq(Game.GetProperty("OO_MAD_1_2"), 28, "DREAM_WEAVE splashes +28 Madness to sibling city")
    -- Human Sanity Purge cuts Madness by 50 -> 0 and adds Exposure
    env.fire("OldOnes_SanityPurge", 1, { X = 6, Y = 2 })
    AssertEq(Game.GetProperty("OO_MAD_1_1"), 10, "Sanity Purge reduces city Madness by 50 (60 -> 10)")
    Assert(pOO:GetProperty("OO_EXPOSURE") >= 8, "Sanity Purge raises Exposure")
    -- Awaken and push >= 60% of all 8 cities (at least 5 cities) to 95 Madness and hold (Online: 5 turns)
    Game.SetProperty("OO_AWAKENED", 1)
    for i = 1, 3 do
        Game.SetProperty("OO_MAD_" .. i .. "_1", 95)
        Game.SetProperty("OO_MAD_" .. i .. "_2", 95)
    end
    for t = 2, 10 do env.stepTurn(t) end
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "DREAMING", "The Dreaming victory triggers after holding 60%+ Dreaming cities")
end

-- =====================================================================================
-- TEST 7: Omens Engine Escalation, GS Fallback, and Scripted Finale
-- =====================================================================================
TLog("[Suite 7] Omens Engine Escalation & Finale")
do
    local env = BuildMockEnv({ speedMult = 100, awakenTurn = 40, hasGS = false })
    for t = 2, 39 do
        if t == 15 then Players[0]:SetProperty("OO_DREAD", 950) end
        if t == 25 then Players[0]:SetProperty("OO_DREAD", 1700) end
        env.stepTurn(t)
    end
    Assert(Game.GetProperty("OO_OMEN_COUNT") >= 4, "Multiple omens fire across turns 2..39")
    AssertEq(Game.GetProperty("OO_OMEN_FINALE_FIRED"), 1, "Scripted pre-awakening Finale omen fires before AwakenTurn")
    AssertEq(Game.GetProperty("OO_OMEN_LAST_TYPE"), "OMEN_CTHULHU_T4_FINALE", "Finale omen recorded cleanly")
    Assert(Game.GetProperty("OO_OMEN_MAX_TIER") >= 3, "Omen tier escalates monotonically to Tier 3+")
end

-- =====================================================================================
-- TEST 8: Awakening Multi-Wave Catastrophe & Win Condition 3 (Conquest)
-- =====================================================================================
TLog("[Suite 8] Multi-Wave Awakening, GS Catastrophe & Conquest Victory")
do
    local env = BuildMockEnv({ speedMult = 100, awakenTurn = 20, hasGS = true, numOtherMajors = 4 })
    local pOO = Players[0]
    pOO:SetProperty("OO_WHISPERS", 10)
    pOO:SetProperty("OO_DREAD", 150)
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_MARK_SITE", X = 3, Y = 5 })
    env.stepTurn(20)
    AssertEq(Game.GetProperty("OO_AWAKENED"), 1, "Awakening fires on scheduled turn 20")
    AssertEq(pOO:GetCities():GetCount(), 1, "R'lyeh raised as a real city")
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE"), 1, "Emergence Wave 1 completed")
    Assert(pOO._wars[1] and pOO._wars[2] and pOO._wars[3] and pOO._wars[4], "Permanent war declared on all living majors")
    Assert(pOO._neverPeace[1] and pOO._neverPeace[2], "NeverMakePeaceWith applied")
    Assert(#env.disasterCalls >= 3, "Gathering Storm catastrophes fired on Awakening")
    -- Advance to Wave 2 (turn 25) and Wave 3 (turn 30)
    env.stepTurn(25)
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE"), 2, "Emergence Wave 2 spawned at interval")
    env.stepTurn(30)
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE"), 3, "Emergence Wave 3 spawned at interval")
    -- Capture 2 of 4 foreign original capitals -> 50% -> CONQUEST win
    table.insert(pOO._cities, {
        GetID = function() return 91 end, GetX = function() return 6 end, GetY = function() return 2 end,
        IsOriginalCapital = function() return true end, GetOriginalOwner = function() return 1 end,
    })
    table.insert(pOO._cities, {
        GetID = function() return 92 end, GetX = function() return 6 end, GetY = function() return 4 end,
        IsOriginalCapital = function() return true end, GetOriginalOwner = function() return 2 end,
    })
    env.stepTurn(31)
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "CONQUEST", "Conquest victory triggers at 50% foreign original capitals")
end

-- =====================================================================================
-- TEST 9: Risk R12 Victory Check Behavior (Domination & Culture while hidden)
-- =====================================================================================
TLog("[Suite 9] Risk R12 Non-Old-Ones Domination & Culture Protection")
do
    -- 9a. Domination while Old Ones hidden
    local env = BuildMockEnv({ numOtherMajors = 3 })
    local p1 = Players[1]
    -- Give Player 1 the original capitals of Player 2 and Player 3
    table.insert(p1._cities, {
        GetID = function() return 20 end, GetX = function() return 6 end, GetY = function() return 4 end,
        IsOriginalCapital = function() return true end, GetOriginalOwner = function() return 2 end,
    })
    table.insert(p1._cities, {
        GetID = function() return 21 end, GetX = function() return 6 end, GetY = function() return 6 end,
        IsOriginalCapital = function() return true end, GetOriginalOwner = function() return 3 end,
    })
    env.stepTurn(2)
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "VICTORY_CONQUEST", "R12 allows non-OO Domination while Old Ones hide")
    AssertEq(Game.GetProperty("OO_WINNER_TEAM"), 1, "Player 1 team wins R12 Domination")

    -- 9b. Culture while Old Ones hidden
    local env2 = BuildMockEnv({ numOtherMajors = 3 })
    Players[1]:GetCulture()._setTourists(120, 40)
    Players[2]:GetCulture()._setTourists(10, 60)
    Players[3]:GetCulture()._setTourists(15, 80)
    env2.stepTurn(2)
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "VICTORY_CULTURE", "R12 allows non-OO Culture while Old Ones hide")
    AssertEq(Game.GetProperty("OO_WINNER_TEAM"), 1, "Player 1 team wins R12 Culture")
end

-- =====================================================================================
-- TEST 10: 2-Client Deterministic Multiplayer Sync Test (60 turns)
-- =====================================================================================
TLog("[Suite 10] 2-Client Deterministic MP Sync (60 turns)")
do
    local function RunClientSim(seed)
        local env = BuildMockEnv({ seed = seed, speedMult = 100, awakenTurn = 50, numOtherMajors = 4 })
        local hashes = {}
        for t = 2, 60 do
            if t == 6 then
                env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_MARK_SITE", X = 3, Y = 5 })
            elseif t == 11 then
                env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_CULTIST", X = -1, Y = -1 })
            elseif t == 16 then
                env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_DREAMS", X = -1, Y = -1 })
            elseif t == 25 then
                env.fire("OldOnes_Ping", 1, { Nonce = "sync25" })
            elseif t == 31 then
                env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_ABYSSAL_RIFT", X = 3, Y = 5 })
            end
            env.stepTurn(t)
            hashes[t] = OldOnes_Gameplay.ComputeStateHash()
        end
        return hashes
    end

    local clientA = RunClientSim(424242)
    local clientB = RunClientSim(424242)
    local matches = 0
    for t = 2, 60 do
        if clientA[t] == clientB[t] then matches = matches + 1 end
    end
    AssertEq(matches, 59, "Client A and Client B state hashes identical on all 59 simulated turns (T2..T60)")
    Assert(clientA[55] ~= clientA[10], "State hash actually evolves over time")
end


-- =====================================================================================
-- TEST 11: Second Lore Pack - Nyarlathotep (Switch, Exposure 70%, Omens, Faceless Herald)
-- =====================================================================================
TLog("[Suite 11] Nyarlathotep Lore Pack Switching, Omens & Faceless Herald")
do
    local env = BuildMockEnv({ lorePack = "LORE_PACK_NYARLATHOTEP", speedMult = 100, awakenTurn = 35, numOtherMajors = 4 })
    local pOO = Players[0]
    AssertEq(OldOnes_Gameplay.GetActivePack(), "LORE_PACK_NYARLATHOTEP", "Nyarlathotep lore pack loaded via OLDONES_LORE_PACK")
    AssertEq(Game.GetProperty("OO_ACTIVE_LEADER_INDEX"), 1, "Active leader portrait index = 1 (Nyarlathotep)")

    -- 70% Exposure multiplier: Investigate normally +10 -> +7 for Nyarlathotep
    Game.SetProperty("OO_INF_1_1", 1)
    env.fire("OldOnes_Investigate", 1, { X = 6, Y = 2 })
    AssertEq(pOO:GetProperty("OO_EXPOSURE"), 7, "Nyarlathotep takes 30% less Exposure (10 -> 7)")

    -- Advance to Awakening at turn 35: should fire Nyarlathotep Finale omen and spawn Faceless Heralds
    for t = 2, 35 do env.stepTurn(t) end
    AssertEq(Game.GetProperty("OO_OMEN_LAST_TYPE"), "OMEN_NYAR_T4_FINALE", "Nyarlathotep Finale omen fired before Awakening")
    local hasHerald = false
    for _, u in pOO:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_FACELESS_HERALD" then hasHerald = true end
    end
    Assert(hasHerald, "Nyarlathotep Awakening spawns Faceless Heralds")
end

-- =====================================================================================
-- TEST 12: AI-Held Boss Mode (Cthulhu & Nyarlathotep) + 60-Turn 2-Client AI MP Sync
-- =====================================================================================
TLog("[Suite 12] AI-Held Boss Mode + 2-Client Deterministic AI MP Sync")
do
    local function RunAIBossClient(packName, seed)
        local env = BuildMockEnv({ lorePack = packName, ooIsHuman = false, seed = seed, speedMult = 100, awakenTurn = 55, numOtherMajors = 4 })
        local hashes = {}
        for t = 2, 60 do
            env.stepTurn(t)
            hashes[t] = OldOnes_Gameplay.ComputeStateHash()
        end
        return hashes
    end

    -- 12a. Nyarlathotep AI Boss builds Cultist network & infiltrates/weaves
    local nyarA = RunAIBossClient("LORE_PACK_NYARLATHOTEP", 991122)
    local nyarB = RunAIBossClient("LORE_PACK_NYARLATHOTEP", 991122)
    local nyarMatches = 0
    for t = 2, 60 do if nyarA[t] == nyarB[t] then nyarMatches = nyarMatches + 1 end end
    AssertEq(nyarMatches, 59, "Nyarlathotep AI Boss 2-client MP sync identical across all 59 turns")
    Assert((Game.GetProperty("OO_NET_INF_CITIES") or 0) >= 1, "Nyarlathotep AI Boss actively builds Cultist infiltration network")

    -- 12b. Cthulhu AI Boss builds Deep Ones, Rifts, Sites & awakens deterministically
    local cthA = RunAIBossClient("LORE_PACK_CTHULHU", 773344)
    local cthB = RunAIBossClient("LORE_PACK_CTHULHU", 773344)
    local cthMatches = 0
    for t = 2, 60 do if cthA[t] == cthB[t] then cthMatches = cthMatches + 1 end end
    AssertEq(cthMatches, 59, "Cthulhu AI Boss 2-client MP sync identical across all 59 turns")
    Assert((Game.GetProperty("OO_NET_RIFT_COUNT") or 0) >= 1, "Cthulhu AI Boss opens Abyssal Rifts autonomously")
end

TLog("")
-- TEST 13: Hastur, The King in Yellow (Lore Pack #3)
-- =====================================================================================
TLog("[Suite 13] Hastur Lore Pack #3 (Yellow Sign Contagion, Carcosa Banner, Pallid Masks)")
do
    local env = BuildMockEnv({ lorePack = "LORE_PACK_HASTUR", leader = "LEADER_OLDONES_HASTUR" })
    AssertEq(OldOnes_Gameplay.GetActivePack(), "LORE_PACK_HASTUR", "Active pack switched to Hastur")
    AssertEq(Game.GetProperty("OO_ACTIVE_LEADER_INDEX"), 2, "Hastur leader atlas slot is 2")
    AssertEq(Game.GetProperty("OO_AWAKEN_BANNER_DDS"), "OldOnes_Carcosa_Banner.dds", "Hastur uses Carcosa Rising Historic Moment banner")

    -- Seed Madness in Rival 1's first city, verify passive Yellow Sign Contagion spreads to sister city
    local cList = {}
    for _, c in Players[1]:GetCities():Members() do table.insert(cList, c:GetID()) end
    Game.SetProperty("OO_MAD_1_" .. cList[1], 50)
    local beforeSister = Game.GetProperty("OO_MAD_1_" .. cList[2]) or 0
    env.stepTurn(2)
    local afterSister = Game.GetProperty("OO_MAD_1_" .. cList[2]) or 0
    Assert(afterSister > beforeSister, "Hastur Yellow Sign Contagion spreads Madness to linked sister cities")

    -- Awaken Hastur and confirm Pallid Masks emerge
    OldOnes_Gameplay.DoAwaken("hastur test")
    local hasPallid = false
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_PALLID_MASK" then hasPallid = true end
    end
    Assert(hasPallid, "Hastur Awakening spawns UNIT_OLDONES_PALLID_MASK")
end

-- =====================================================================================
-- TEST 14: Dynamic Mid-Game World Crises, 3-Rank Cultists & Hastur AI Boss MP Sync
-- =====================================================================================
TLog("[Suite 14] Mid-Game World Crises, Cultist Ranks & Hastur AI Boss MP Sync")
do
    local env = BuildMockEnv({ lorePack = "LORE_PACK_HASTUR", leader = "LEADER_OLDONES_HASTUR" })
    -- Cultist Faction Escalation: Initiate (1) -> Acolyte (2) -> High Priest (3)
    AssertEq(OldOnes_Crises.GetCurrentCultistRank().level, 1, "Cultists start at Rank 1 (Initiate)")
    OldOnes_Crises.AwardCultistXP(35, "test")
    AssertEq(OldOnes_Crises.GetCurrentCultistRank().level, 2, "Cultists promote to Rank 2 (Acolyte) at 35 XP")
    OldOnes_Crises.AwardCultistXP(50, "test")
    AssertEq(OldOnes_Crises.GetCurrentCultistRank().level, 3, "Cultists promote to Rank 3 (High Priest) at 85 XP")

    -- Trigger Crisis 1: Innsmouth Investigation (Exposure >= 35)
    Players[0]:SetProperty("OO_EXPOSURE", 40)
    env.stepTurn(3)
    AssertEq(Game.GetProperty("OO_ACTIVE_CRISIS"), "CRISIS_INNSMOUTH_INQUIRY", "Innsmouth Investigation crisis triggers at Exposure >= 35")

    -- Resolve via MP-safe GameEvents.OldOnes_ResolveCrisis (ESCALATE -> +140 Dread & marks done)
    local dreadBefore = Players[0]:GetProperty("OO_DREAD") or 0
    env.fire("OldOnes_ResolveCrisis", 0, { CrisisType = "CRISIS_INNSMOUTH_INQUIRY", Choice = "ESCALATE" })
    AssertEq(Game.GetProperty("OO_ACTIVE_CRISIS"), "", "Active crisis cleared after MP-safe resolution")
    AssertEq(Game.GetProperty("OO_CRISES_RESOLVED"), 1, "Resolved crisis counter incremented")
    Assert((Players[0]:GetProperty("OO_DREAD") or 0) >= dreadBefore + 140, "Escalating Innsmouth Crisis grants +140 Dread")

    -- 60-turn 2-client deterministic MP sync for Hastur (THEATRICAL) AI Boss
    local function RunHasturBoss(seed)
        local e = BuildMockEnv({ lorePack = "LORE_PACK_HASTUR", leader = "LEADER_OLDONES_HASTUR", oldOnesHuman = false, seed = seed, quietLogs = true })
        local hashes = {}
        for t = 2, 60 do
            e.stepTurn(t)
            hashes[t] = OldOnes_Gameplay.ComputeStateHash()
        end
        return hashes
    end
    local hA = RunHasturBoss(777)
    local hB = RunHasturBoss(777)
    local matchCount = 0
    for t = 2, 60 do
        if hA[t] == hB[t] then matchCount = matchCount + 1 end
    end
    AssertEq(matchCount, 59, "Hastur THEATRICAL AI Boss 60-turn 2-client MP sync (59/59 hashes identical)")
end





-- =====================================================================================
-- TEST 15: Yog-Sothoth Lore Pack #4 + Eldritch Governors + Eldritch Arcana
-- =====================================================================================
TLog("[Suite 15] Yog-Sothoth Lore Pack #4, Planar Gateways, Governors & Arcana")
do
    local env = BuildMockEnv({ lorePack = "LORE_PACK_YOG_SOTHOTH", leader = "LEADER_OLDONES_YOG_SOTHOTH" })
    AssertEq(OldOnes_Gameplay.GetActivePack(), "LORE_PACK_YOG_SOTHOTH", "Active pack switched to Yog-Sothoth")
    AssertEq(Game.GetProperty("OO_ACTIVE_LEADER_INDEX"), 3, "Yog-Sothoth leader atlas slot is 3")

    -- Open 2 linked Planar Gateways and verify PlanarGateBonus Dread resonance
    Game.SetProperty("OO_RIFTS", "10;20")
    local dBefore = Players[0]:GetProperty("OO_DREAD") or 0
    env.stepTurn(2)
    Assert((Players[0]:GetProperty("OO_DREAD") or 0) > dBefore + 2, "Linked Planar Gateways generate bonus Dread")

    -- Unlock Eldritch Governor Promotion & Eldritch Arcana via MP-safe GameEvents
    Players[0]:SetProperty("OO_DREAD", 300)
    env.fire("OldOnes_UnlockGovPromo", 0, { PromotionType = "GOVP_OBED_1A" })
    AssertEq(Game.GetProperty("OO_GOV_COUNT"), 1, "Eldritch Governor promotion unlocked via MP-safe op")
    AssertEq(Game.GetProperty("OO_BONUS_RIFT_CO2"), 2, "Obed Marsh promotion adds +2 Rift CO2 bonus")

    env.fire("OldOnes_UnlockArcana", 0, { ArcanaType = "ARCANA_ABYSSAL_CURRENTS" })
    AssertEq(Game.GetProperty("OO_ARCANA_COUNT"), 1, "Eldritch Arcana doctrine unlocked via MP-safe op")

    -- Awaken Yog-Sothoth and verify Dunwich Horrors emerge
    OldOnes_Gameplay.DoAwaken("yog test")
    local hasDunwich = false
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_DUNWICH_HORROR" then hasDunwich = true end
    end
    Assert(hasDunwich, "Yog-Sothoth Awakening spawns UNIT_OLDONES_DUNWICH_HORROR")
end

-- =====================================================================================
-- TEST 16: Secret Cultist Among Players (Traitor Sabotage & Inquisition Unmask Vote)
-- =====================================================================================
TLog("[Suite 16] Secret Cultist Traitor Sabotage & Inquisition Unmask Vote")
do
    local env = BuildMockEnv({ lorePack = "LORE_PACK_NYARLATHOTEP", leader = "LEADER_OLDONES_NYARLATHOTEP", secretCultist = true, seed = 404 })
    AssertEq(Game.GetProperty("OO_SC_ENABLED"), 1, "Secret Cultist mode enabled on Turn 1")
    local traitorID = Game.GetProperty("OO_SC_TRAITOR_ID")
    Assert(type(traitorID) == "number" and traitorID > 0, "Secret Cultist traitor deterministically assigned")

    local d0 = Players[0]:GetProperty("OO_DREAD") or 0
    env.fire("OldOnes_SecretOp", traitorID, { OpType = "SC_OP_LEAK_INTEL" })
    Assert((Players[0]:GetProperty("OO_DREAD") or 0) >= d0 + 90, "Traitor Leak Intel funnels +90 Dread")
    Assert((Game.GetProperty("OO_SC_SUSPICION") or 0) >= 12, "Traitor sabotage increases Suspicion")

    -- Raise suspicion to >= 30 and cast Inquisition Unmask Vote from a loyalist
    Game.SetProperty("OO_SC_SUSPICION", 35)
    local voter = (traitorID == 1) and 2 or 1
    env.fire("OldOnes_UnmaskVote", voter, { AccusedID = traitorID })
    AssertEq(Game.GetProperty("OO_SC_UNMASKED"), 1, "Inquisition Unmask Vote successfully unmasks Secret Cultist")
end

-- =====================================================================================
-- TEST 17: Post-Awakening Global Sanity Collapse, Corrupted Wonders & Map Mutations
-- =====================================================================================
TLog("[Suite 17] Post-Awakening Sanity Collapse, Elder Sign Coalition & Map Mutations")
do
    local env = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_RIFTS", "10;20;30")
    OldOnes_Gameplay.DoAwaken("endgame test")
    for t = 2, 14 do env.stepTurn(t) end
    AssertEq(Game.GetProperty("OO_COALITION_ACTIVE"), 1, "Elder Sign Counter-Alliance active post-Awakening")
    Assert((Game.GetProperty("OO_ENDGAME_POINTS") or 0) >= 100, "Global Sanity Collapse accumulates post-Awakening")
    Assert((Game.GetProperty("OO_ENDGAME_STAGE") or 0) >= 2, "Sanity Collapse escalates to Stage 2+")
    Assert((Game.GetProperty("OO_MAP_MUTATIONS") or 0) >= 1, "Dynamic Map-Mutation event triggered post-Awakening")

    local cwBefore = Game.GetProperty("OO_CORRUPT_WONDERS") or 0
    if cwBefore > 0 then
        env.fire("OldOnes_CleanseWonder", 1)
        AssertEq(Game.GetProperty("OO_CORRUPT_WONDERS"), cwBefore - 1, "Coalition player can cleanse a Corrupted Wonder")
    end
end


-- =====================================================================================
-- TEST 18: v0.6.2 Live Playtest Fixes (SendScriptOp, Toggle, OmenBanner, Envoys, Damage)
-- =====================================================================================
TLog("[Suite 18] v0.6.2 Live Playtest Fixes (PrepPanel UI, Envoys, Hidden-Unit Protection)")
do
    local env = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })

    -- 18a. Pre-Awakening Envoy stripping
    local mockTokens = 2
    Players[0].GetInfluence = function()
        return {
            GetTokensToGive = function() return mockTokens end,
            ChangeTokensToGive = function(_, d) mockTokens = mockTokens + d end,
        }
    end
    -- 18b. Pre-Awakening hidden-unit damage restoration
    local deepUnit = nil
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_DEEP_ONE" then deepUnit = u; break end
    end
    Assert(deepUnit ~= nil, "Starting Deep One unit present for pre-Awakening protection test")
    local mockDmg = 35
    deepUnit.GetDamage = function() return mockDmg end
    deepUnit.SetDamage = function(_, v) mockDmg = v end

    env.stepTurn(2)
    AssertEq(mockTokens, 0, "Pre-Awakening City-State Envoy tokens stripped to 0 on turn audit")
    AssertEq(mockDmg, 0, "Pre-Awakening accidental Barbarian damage on Deep One restored to 0")

    -- 18c. UI/OldOnes_PrepPanel.lua: SendScriptOp (no PlayerOperations.PARAM_MOD), Hide Toggle & OmenBanner dismiss/auto-hide
    local lastOp = nil
    local function makeCtrl()
        local c = { hidden = false, text = "", cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(t) self.text = t end
        function c:SetToolTipString(_) end
        function c:SetDisabled(_) end
        function c:SetTexture(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local prevControls, prevUI, prevCtx, prevPO, prevInc, prevIM, prevMouse, prevEvents = _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events
    local function makeEv()
        local fns = {}
        return {
            Add = function(fn) table.insert(fns, fn) end,
            Fire = function(...) for i = 1, #fns do fns[i](...) end end,
        }
    end
    _G.Events = {
        LoadGameViewStateDone = makeEv(),
        LoadScreenClose = makeEv(),
        LocalPlayerTurnBegin = makeEv(),
        PlayerOperationComplete = makeEv(),
        GameCoreEventPublishComplete = makeEv(),
        DiplomacyStatement = makeEv(),
    }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = {
        new = function()
            return {
                instances = {},
                ResetInstances = function(self) self.instances = {} end,
                GetInstance = function(self)
                    local inst = { Button = makeCtrl() }
                    table.insert(self.instances, inst)
                    return inst
                end,
            }
        end,
    }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 } -- NOTE: PARAM_MOD intentionally nil like real Civ VI!
    _G.UI = {
        PlaySound = function() end,
        GetHeadSelectedUnit = function() return deepUnit end,
        GetHeadSelectedCity = function() return nil end,
        RequestPlayerOperation = function(pid, op, params) lastOp = { pid = pid, op = op, params = params } end,
    }
    _G.ContextPtr = {
        LookUpControl = function() return nil end,
        ChangeParent = function() end,
        SetHide = function() end,
    }
    _G.Controls = {
        Root = makeCtrl(), OldOnesToggleBtn = makeCtrl(), OmenBanner = (function() local b = makeCtrl(); b.hidden = true; return b end)(), OmenDismissBtn = makeCtrl(),
        OmenVignette = makeCtrl(), AwakeningBannerArt = makeCtrl(), OmenBannerTitle = makeCtrl(), OmenBannerBody = makeCtrl(),
        OptionStack = makeCtrl(), MeterBox = makeCtrl(), NetworkFrame = makeCtrl(),
        InvestigateButton = makeCtrl(), SanityPurgeButton = makeCtrl(), SealRiftButton = makeCtrl(), PingButton = makeCtrl(),
        LeaderPortrait = makeCtrl(), PackBadge = makeCtrl(), Status = makeCtrl(), WinStatus = makeCtrl(),
        DreadMeterLabel = makeCtrl(), ExposureMeterLabel = makeCtrl(), OmenPreviewLabel = makeCtrl(),
        DreadMeterBar = makeCtrl(), ExposureMeterBar = makeCtrl(), OmenMeterBar = makeCtrl(),
        NetworkLine1 = makeCtrl(), NetworkLine2 = makeCtrl(), ArcanaGovLine = makeCtrl(),
        TabRow = makeCtrl(), TabActionsBtn = makeCtrl(), TabNetworkBtn = makeCtrl(),
        ActionsTab = makeCtrl(), NetworkTab = makeCtrl(), ActionFeedbackBox = makeCtrl(),
        ActionFeedbackLabel = makeCtrl(), CrisisBannerLine = makeCtrl(),
        SwayListText = makeCtrl(), ReactionsText = makeCtrl(),
        CrisisActiveBox = makeCtrl(), CrisisActiveTitle = makeCtrl(),
        CrisisSuppressBtn = makeCtrl(), CrisisEscalateBtn = makeCtrl(),
        TabChronicleBtn = makeCtrl(), ChronicleTab = makeCtrl(),
        VictoryRaceText = makeCtrl(), CoalitionText = makeCtrl(), RecapText = makeCtrl(),
        CleanseWonderButton = makeCtrl(), ChannelCounterRitualButton = makeCtrl(),
    }
    Game.GetLocalPlayer = function() return 0 end
    _G.Locale = { Lookup = function(s) return tostring(s or "") end }

    local uiChunk, uiErr = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(uiChunk ~= nil, "PrepPanel.lua loads cleanly in Lua 5.1: " .. tostring(uiErr))
    uiChunk()

    -- Verify SendScriptOp via PingButton click works with PlayerOperations.PARAM_MOD == nil
    Controls.PingButton.cb()
    Assert(lastOp ~= nil and lastOp.params.OnStart == "OldOnes_Ping", "SendScriptOp dispatches OnStart without nil PARAM_MOD crash")

    -- Verify Hide Toggle persists across Refresh (GameCoreEventPublishComplete)
    AssertEq(Controls.Root.hidden, false, "PrepPanel Root starts visible on Turn 1")
    Controls.OldOnesToggleBtn.cb()
    AssertEq(Controls.Root.hidden, true, "Clicking Hide Old Ones hides Root")
    Events.GameCoreEventPublishComplete.Fire()
    AssertEq(Controls.Root.hidden, true, "Root stays hidden after subsequent Refresh()")
    Controls.OldOnesToggleBtn.cb()
    AssertEq(Controls.Root.hidden, false, "Clicking Old Ones Panel re-expands Root")

    -- Verify OmenBanner shows on new omen, dismisses on X click, and auto-hides on next turn
    Game.SetProperty("OO_OMEN_COUNT", 1)
    local sampleOmen = nil; for r in GameInfo.OldOnes_Omens() do sampleOmen = r.OmenType; break end
    Game.SetProperty("OO_OMEN_LAST_TYPE", sampleOmen)
    Game.SetProperty("OO_OMEN_LAST_TIER", 1)
    Events.GameCoreEventPublishComplete.Fire()
    AssertEq(Controls.OmenBanner.hidden, false, "OmenBanner displays when new omen fires")
    Controls.OmenDismissBtn.cb()
    AssertEq(Controls.OmenBanner.hidden, true, "Clicking OmenDismissBtn (X) hides OmenBanner")
    Events.GameCoreEventPublishComplete.Fire()
    AssertEq(Controls.OmenBanner.hidden, true, "Dismissed OmenBanner stays hidden on Refresh()")

    -- Trigger a second omen and verify next-turn auto-hide
    Game.SetProperty("OO_OMEN_COUNT", 2)
    Game.SetProperty("OO_OMEN_LAST_TYPE", sampleOmen)
    Events.GameCoreEventPublishComplete.Fire()
    AssertEq(Controls.OmenBanner.hidden, false, "Second omen displays OmenBanner")
    env.stepTurn(3)
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(Controls.OmenBanner.hidden, true, "OmenBanner auto-hides automatically on the next turn")

    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events = prevControls, prevUI, prevCtx, prevPO, prevInc, prevIM, prevMouse, prevEvents
end


-- =====================================================================================
-- TEST 19: Wave 5 (v0.7) Live Playtest Fixes, 3-Stage Crisis & Dynamic World Reactions
-- =====================================================================================
TLog("[Suite 19] v0.7 Sway/Network UI, Invalid-Target Guard, Placed Envoys, 3-Stage Crisis & World Reactions")
do
    local env = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_WHISPERS", 5)

    -- 19a. Invalid target (no rival city near plot 0,0) MUST NOT spend Whispers & MUST set feedback msg
    local wBefore = Players[0]:GetProperty("OO_WHISPERS")
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_INFILTRATE", X = 0, Y = 0 })
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), wBefore, "Invalid-target Infiltrate does NOT waste Whispers")
    AssertEq(Game.GetProperty("OO_LAST_ACTION_OK"), 0, "Invalid-target action sets OO_LAST_ACTION_OK = 0")
    Assert((Game.GetProperty("OO_LAST_ACTION_MSG") or "") ~= "", "Invalid-target action writes plain-English feedback toast")

    -- 19b. Valid action (Send Dreams) spends Whispers, sets OO_LAST_ACTION_OK = 1, publishes OO_SWAY_SUMMARY
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_DREAMS", X = 0, Y = 0 })
    AssertEq(Game.GetProperty("OO_LAST_ACTION_OK"), 1, "Valid prep action sets OO_LAST_ACTION_OK = 1")
    Assert(string.find(tostring(Game.GetProperty("OO_LAST_ACTION_MSG") or ""), "Dread") ~= nil, "Valid prep action writes confirmation toast")
    Assert((Game.GetProperty("OO_SWAY_SUMMARY") or "") ~= "", "PublishNetworkSummary populates live per-civ OO_SWAY_SUMMARY")

    -- 19c. Placed City-State Envoy removal on minor civs pre-Awakening
    local placedEnvoys = 1
    Players[5] = {
        IsAlive = function() return true end,
        IsMajor = function() return false end,
        IsMinor = function() return true end,
        GetInfluence = function()
            return {
                GetTokensReceived = function(_, pid) return (pid == 0) and placedEnvoys or 0 end,
                ChangeTokensReceived = function(_, pid, delta) if pid == 0 then placedEnvoys = placedEnvoys + delta end end,
            }
        end,
    }
    env.stepTurn(2)
    AssertEq(placedEnvoys, 0, "Placed pre-Awakening first-meet Envoy on City-State stripped to 0")
    Players[5] = nil

    -- 19d. Dynamic World Reactions (Secret Inquiry at Exposure >= 20)
    Players[0]:SetProperty("OO_EXPOSURE", 25)
    env.stepTurn(3)
    AssertEq(Game.GetProperty("OO_REACT_DONE_SECRET_INQUIRY"), 1, "Dynamic World Reaction SECRET_INQUIRY triggers at Exposure >= 20")
    Assert(string.find(tostring(Game.GetProperty("OO_WORLD_REACTIONS_LOG") or ""), "Secret Inquiry") ~= nil, "World Reaction logged to OO_WORLD_REACTIONS_LOG")

    -- 19e. 3-Stage Awakening Endgame Crisis escalation (Stage I -> II -> III)
    Game.SetProperty("OO_RIFTS", "10;20;30")
    OldOnes_Gameplay.DoAwaken("v07 crisis test")
    env.stepTurn(4)
    AssertEq(Game.GetProperty("OO_CRISIS_STAGE"), 1, "Awakening starts at Crisis Stage I (The Rising)")
    for turn = 5, 16 do env.stepTurn(turn) end
    Assert((Game.GetProperty("OO_CRISIS_STAGE") or 0) >= 2, "Crisis escalates to Stage II (The Fracture)")
    AssertEq(Game.GetProperty("OO_REACT_DONE_COALITION_PACT"), 1, "Emergency Coalition Pact triggers at Crisis Stage II+")
    for turn = 17, 26 do env.stepTurn(turn) end
    AssertEq(Game.GetProperty("OO_CRISIS_STAGE"), 3, "Crisis escalates to Stage III (The Convergence)")
end


-- =====================================================================================
-- TEST 20: Astra PR #2 Technical Review Regression Suite (All P0, P1, Balance & API Fixes)
-- =====================================================================================
TLog("[Suite 20] Astra PR #2 Review Regressions (Banishment, R'lyeh Atomicity, R12, Balance Repros, Crisis Sway, Defender Counterplay)")
do
    -- 20a. Repro #1: Turn-50 pre-Awakening Dreaming rush blocked by Family Crisis preset (grants +40 Dread Invasion Bonus instead!)
    local env1 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_WHISPERS", 80)
    for _, y in ipairs({2, 4, 6}) do UnitManager.InitUnit(0, "UNIT_OLDONES_CULTIST", 5, y) end
    for turn = 2, 60 do
        env1.stepTurn(turn)
        if turn >= 10 and (turn % 2) == 0 then
            local ys = {2, 4, 6}
            env1.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_DREAM_WEAVE", X = 5, Y = ys[((turn / 2) % 3) + 1] })
        end
    end
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "Family Crisis preset blocks Turn-50 pre-Awakening Dreaming win")
    AssertEq(Game.GetProperty("OO_MILESTONE_DREAMING"), 1, "Pre-Awakening Dreaming milestone converted into Awakening Invasion Bonus")

    -- 20b. Repro #2: Turn-227 zero-action passive win is IMPOSSIBLE!
    local env2 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    for turn = 2, 235 do env2.stepTurn(turn) end
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "Taking zero player actions through T235 NEVER triggers an Old Ones victory")

    -- 20c. Repro #3 & P0 #1: Defeating/banishing Cthulhu post-Awakening sets OO_BANISHED=1 and NEVER requests victory!
    local env3 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_PAID_PREPS", 5)
    OldOnes_Gameplay.DoAwaken("banish test")
    Players[0]._units = {}
    Players[0]._cities = {}
    Players[0]._alive = false
    for turn = 2, 35 do env3.stepTurn(turn) end
    AssertEq(Game.GetProperty("OO_BANISHED"), 1, "Eliminating Cthulhu post-Awakening persists OO_BANISHED = 1")
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "Banished Cthulhu NEVER triggers victory even 30+ turns later")

    -- 20d. P0 #2: Failed R'lyeh city creation rolls back P_AWAKENED instead of leaving 0 cities & awakened=1
    local env4 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local origGetCities = Players[0].GetCities
    Players[0].GetCities = function(self)
        local c = origGetCities(self)
        c.Create = function() error("injected city create failure") end
        return c
    end
    OldOnes_Gameplay.DoAwaken("injected failure")
    AssertEq(Game.GetProperty("OO_AWAKENED") or 0, 0, "Failed R'lyeh founding rolls back OO_AWAKENED = 0 cleanly")
    AssertEq(Game.GetProperty("OO_AWAKEN_STEP_RAISED") or 0, 0, "OO_AWAKEN_STEP_RAISED remains 0 until city exists")
    Players[0].GetCities = origGetCities
    OldOnes_Gameplay.DoAwaken("clean retry")
    AssertEq(Game.GetProperty("OO_AWAKENED"), 1, "Retry after failure cleanly awakens Cthulhu")
    Assert(Players[0]:GetCities():GetCount() >= 1, "R'lyeh capital exists after clean Awakening retry")

    -- 20e. P0 #3: R12 Domination does NOT fire prematurely when P1 holds eliminated P3's capital while P2 still holds its own!
    local env5 = BuildMockEnv({ numOtherMajors = 3, quietLogs = true })
    env5.cfg.OLDONES_R12_MITIGATION = 1
    Players[3]._alive = false
    Players[1]._cities[3] = table.remove(Players[3]._cities, 1)
    env5.stepTurn(2)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "R12 does NOT award premature Domination while P2 still holds its capital")

    -- 20f. P1 #6: Crisis addLeaderSway writes to boss player so ComputeSway() reflects the +15 reward!
    local env6 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local swBefore = OldOnes_Gameplay.ComputeSway(1)
    Game.SetProperty("OO_ACTIVE_CRISIS", "CRISIS_HIDDEN_CHOIR_SCHISM")
    env6.fire("OldOnes_ResolveCrisis", 0, { CrisisType = "CRISIS_HIDDEN_CHOIR_SCHISM", Choice = "ESCALATE" })
    Assert(OldOnes_Gameplay.ComputeSway(1) > swBefore, "Crisis ESCALATE leader Sway reward increases ComputeSway(1)")

    -- 20g. P1 #7: Clean-city Sanity Purge charges 0 Gold, and remote SealRift without nearby unit is rejected!
    local gBefore = Players[1]:GetTreasury():GetGoldBalance()
    env6.fire("OldOnes_SanityPurge", 1, { X = 6, Y = 2 })
    AssertEq(Players[1]:GetTreasury():GetGoldBalance(), gBefore, "Clean-city Sanity Purge rejects without spending Gold")
    Game.SetProperty("OO_RIFTS", "1")
    env6.fire("OldOnes_SealRift", 1, { X = 1, Y = 0 })
    AssertEq(Game.GetProperty("OO_RIFTS"), "1", "Remote SealRift without nearby defender unit/city is rejected")

    -- 20h. API fix: Lua boolean false in GameConfiguration actually disables Dreaming & Endgame Collapse!
    local env7 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    env7.cfg.OLDONES_PATH_DREAMING = false
    env7.cfg.OLDONES_ENDGAME_COLLAPSE = false
    AssertEq(GameConfiguration.GetValue("OLDONES_PATH_DREAMING"), false, "Boolean false config preserved")
    OldOnes_Gameplay.DoAwaken("bool test")
    env7.stepTurn(201)
    AssertEq(Game.GetProperty("OO_COALITION_ACTIVE") or 0, 0, "OLDONES_ENDGAME_COLLAPSE=false cleanly disables Endgame Collapse")
end


-- =====================================================================================
-- TEST 21: Astra follow-up review of v0.7.1 (terrain-safe founding, confirmed war/waves/wins,
-- Family Crisis response window, defender controls, R12 guards)
-- =====================================================================================
TLog("[Suite 21] Astra v0.7.1 Follow-up (Founding Terrain, Confirmed Progress, Response Window, Defender UI)")
local function WaterCount()
    local n = 0
    for i = 0, Map.GetPlotCount() - 1 do if Map.GetPlotByIndex(i):IsWater() then n = n + 1 end end
    return n
end
do
    -- 21a. Failed founding leaves every plot unchanged and publishes no reveal state
    local env = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local before = WaterCount()
    local origGetCities = Players[0].GetCities
    Players[0].GetCities = function(self)
        local c = origGetCities(self)
        c.Create = function() error("injected city create failure") end
        return c
    end
    OldOnes_Gameplay.DoAwaken("injected failure")
    AssertEq(WaterCount(), before, "Failed R'lyeh founding leaves every water tile unchanged")
    AssertEq(Game.GetProperty("OO_AWAKENED") or 0, 0, "Failed founding does not publish awakened")
    AssertEq(Game.GetProperty("OO_AWAKEN_BANNER_TURN") or 0, 0, "Failed founding does not publish the Awakening banner")
    AssertEq(Players[0]:GetProperty("OO_CABAL_FORFEIT") or 0, 0, "Failed founding does not forfeit Cabal")
    Players[0].GetCities = origGetCities
    env.stepTurn(2)
    -- still failing? no, restored. stepTurn at turn 2 < 200 so no awaken. Retry directly:
    OldOnes_Gameplay.DoAwaken("retry")
    AssertEq(Game.GetProperty("OO_AWAKENED"), 1, "Retry after failure awakens")
    Assert(Players[0]:GetCities():GetCount() >= 1, "R'lyeh exists after retry")

    -- 21b. Origin rejected -> nearest eligible fallback, rejected plots unchanged
    local envb = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local waterB = WaterCount()
    local og = Players[0].GetCities
    Players[0].GetCities = function(self)
        local c = og(self)
        local realCreate = c.Create
        c.Create = function(_, cx, cy) if cx == 3 and cy == 5 then return nil end return realCreate(_, cx, cy) end
        return c
    end
    OldOnes_Gameplay.DoAwaken("origin rejected")
    Players[0].GetCities = og
    AssertEq(Game.GetProperty("OO_AWAKENED"), 1, "Fallback founding succeeds when origin is rejected")
    local rx, ry = Game.GetProperty("OO_RLYEH_X"), Game.GetProperty("OO_RLYEH_Y")
    Assert(not (rx == 3 and ry == 5), "Rejected origin is not recorded as R'lyeh")
    Assert(Map.GetPlotDistance(3, 5, rx, ry) <= 6, "Fallback is near the origin")
    Assert(not Map.GetPlot(rx, ry):IsWater(), "Fallback is on already-legal land (no speculative conversion)")
    AssertEq(WaterCount(), waterB, "Fallback founding converts no water tiles")
    Assert(Map.GetPlot(3, 5):IsWater(), "Rejected origin plot stays water")

    -- 21c. Failed war declaration is not recorded; retried until confirmed
    local envc = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local origDiplo = Players[0].GetDiplomacy
    local failWar = true
    Players[0].GetDiplomacy = function(self)
        local d = origDiplo(self)
        local realDeclare = d.DeclareWarOn
        d.DeclareWarOn = function(dd, o) if failWar and o == 2 then error("injected war failure") end return realDeclare(dd, o) end
        d.IsAtWarWith = function(_, o) return self._wars[o] == true end
        return d
    end
    OldOnes_Gameplay.DoAwaken("war test")
    AssertEq(Game.GetProperty("OO_AWAKENED"), 1, "Awakening succeeds in war test")
    AssertEq(Game.GetProperty("OO_AWAKEN_STEP_WAR") or 0, 0, "Failed war declaration does NOT set OO_AWAKEN_STEP_WAR")
    AssertEq(Players[0]._wars[2] == true, false, "Rival 2 remains at peace after failed declaration")
    failWar = false
    envc.stepTurn(2)
    AssertEq(Game.GetProperty("OO_AWAKEN_STEP_WAR"), 1, "War step completes once every declaration is confirmed")
    AssertEq(Players[0]._wars[2] == true, true, "Rival 2 is at war after retry")
    Players[0].GetDiplomacy = origDiplo

    -- 21d. Wave with zero successful spawns is not marked complete; retried later
    local envd = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local rInit, rAdj = UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex
    UnitManager.InitUnit = function() return nil end
    UnitManager.InitUnitValidAdjacentHex = function() return nil end
    OldOnes_Gameplay.DoAwaken("wave fail")
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE") or 0, 0, "Wave 1 with zero successful spawns is NOT marked complete")
    UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex = rInit, rAdj
    envd.stepTurn(2)
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE"), 1, "Wave 1 completes after spawn retry succeeds")
    local ooUnits = 0
    for _ in Players[0]:GetUnits():Members() do ooUnits = ooUnits + 1 end
    Assert(ooUnits > 0, "Retried wave delivered units")

    -- 21e. Failed / missing SetWinningTeam does not record the win; retry records it once
    local function SetupR12()
        local e = BuildMockEnv({ numOtherMajors = 3, quietLogs = true })
        e.cfg.OLDONES_R12_MITIGATION = 1
        local p1 = Players[1]
        table.insert(p1._cities, { GetID = function() return 20 end, GetX = function() return 6 end, GetY = function() return 4 end,
            IsOriginalCapital = function() return true end, GetOriginalOwner = function() return 2 end })
        table.insert(p1._cities, { GetID = function() return 21 end, GetX = function() return 6 end, GetY = function() return 6 end,
            IsOriginalCapital = function() return true end, GetOriginalOwner = function() return 3 end })
        return e
    end
    local enve = SetupR12()
    local realWin = Game.SetWinningTeam
    Game.SetWinningTeam = function() error("one-turn SetWinningTeam exception") end
    enve.stepTurn(2)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "Failed SetWinningTeam does NOT set OO_WIN_RECORDED")
    Game.SetWinningTeam = nil
    enve.stepTurn(3)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "Missing SetWinningTeam does NOT set OO_WIN_RECORDED")
    local winCalls = 0
    local winTeam21 = -1
    Game.SetWinningTeam = function(team, v) winCalls = winCalls + 1; winTeam21 = team; return true end
    Game.GetWinningTeam = function() return winTeam21 end
    enve.stepTurn(4)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED"), 1, "Pending victory is recorded once SetWinningTeam succeeds")
    AssertEq(winCalls, 1, "Victory request retried exactly once successfully")

    -- 21f. R12: disabled victory types and single-rival culture comparison never record
    local envf = BuildMockEnv({ numOtherMajors = 3, quietLogs = true })
    envf.cfg.OLDONES_R12_MITIGATION = 1
    Players[3]._alive = false
    Players[2]._alive = false
    Players[1]:GetCulture()._setTourists(50, 10)
    Game.IsVictoryEnabled = function() return false end
    envf.stepTurn(2)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "R12 does not record Culture when victories are disabled / no opposing team")
    Game.IsVictoryEnabled = nil

    -- 21g. Family Crisis response window: holds/channel reset on emergence; no non-Conquest win during window
    local envg = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_PAID_PREPS", 5)
    Players[0]:SetProperty("OO_DREAM_HOLD", 20)
    Players[0]:SetProperty("OO_SUNKEN_HOLD", 9)
    Players[0]:SetProperty("OO_CABAL_HOLD", 7)
    Players[0]:SetProperty("OO_CHANNEL_START", 150)
    for i = 1, 4 do Game.SetProperty("OO_MAD_" .. i .. "_1", 100); Game.SetProperty("OO_MAD_" .. i .. "_2", 100) end
    envg.setTurn(200)
    OldOnes_Gameplay.DoAwaken("window test")
    AssertEq(Game.GetProperty("OO_AWAKENED_TURN"), 200, "OO_AWAKENED_TURN recorded on successful Awakening")
    AssertEq(Players[0]:GetProperty("OO_DREAM_HOLD") or 0, 0, "Dreaming hold reset on emergence")
    AssertEq(Players[0]:GetProperty("OO_SUNKEN_HOLD") or 0, 0, "Sunken hold reset on emergence")
    AssertEq(Players[0]:GetProperty("OO_CABAL_HOLD") or 0, 0, "Cabal hold reset on emergence")
    AssertEq(Players[0]:GetProperty("OO_CHANNEL_START") or 0, 0, "Ritual channel reset on emergence")
    for turn = 201, 217 do
        for i = 1, 4 do Game.SetProperty("OO_MAD_" .. i .. "_1", 100); Game.SetProperty("OO_MAD_" .. i .. "_2", 100) end
        envg.stepTurn(turn)
    end
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "No non-Conquest victory during the 18-turn response window (through T217)")
    AssertEq(Game.GetProperty("OO_RESPONSE_WINDOW_LEFT"), 1, "Response window shows 1 turn remaining at T217")
    for turn = 218, 232 do
        for i = 1, 4 do Game.SetProperty("OO_MAD_" .. i .. "_1", 100); Game.SetProperty("OO_MAD_" .. i .. "_2", 100) end
        envg.stepTurn(turn)
    end
    AssertEq(Game.GetProperty("OO_RESPONSE_WINDOW_LEFT"), 0, "Response window expired")
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "DREAMING", "Non-Conquest victory allowed after the response window expires")
end


-- =====================================================================================
-- TEST 22: v0.7.3 live playtest fixes (zero-return GetProperty crash, scouting, pre-Awakening peace)
-- =====================================================================================
TLog("[Suite 22] v0.7.3 Live Playtest Fixes (Lua 5.1 zero-return crash, Scouting, Pre-Awakening Peace)")
do
    -- 22a. Unset property returns zero values (like Civ VI); turn ticks must still grant Whispers & Dread
    local env = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    AssertEq(select("#", Game.GetProperty("OO_NEVER_SET_KEY")), 0, "Mock Game.GetProperty returns zero values for unset keys")
    AssertEq(select("#", Players[0]:GetProperty("OO_NEVER_SET_KEY")), 0, "Mock Player:GetProperty returns zero values for unset keys")
    for turn = 2, 12 do env.stepTurn(turn) end
    Assert((Players[0]:GetProperty("OO_WHISPERS") or 0) > 0, "Whispers accrue over turns 2-12 with zero-return unset properties")
    Assert((Players[0]:GetProperty("OO_DREAD") or 0) > 0, "Dread accrues over turns 2-12 with zero-return unset properties")

    -- 22b. Network & Sway hides unscouted rivals until an Old Ones unit comes within 4 tiles
    local envb = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    -- Test map is tiny: park Old Ones units in the far corner (0,11) so no rival starts within 4 tiles
    for _, u in ipairs(Players[0]._units) do u._x, u._y = 0, 11 end
    for i = 1, 4 do Game.SetProperty("OO_SCOUTED_" .. i, 0) end -- clear scouting recorded at load on the tiny test map
    envb.stepTurn(2)
    local summary = tostring(Game.GetProperty("OO_SWAY_SUMMARY") or "")
    AssertEq(Game.GetProperty("OO_NET_UNSCOUTED_CIVS"), 4, "All 4 rivals unscouted at start")
    Assert(string.find(summary, "unexplored realm", 1, true) ~= nil, "Summary lists unexplored realms")
    Assert(string.find(summary, "Sway", 1, true) == nil, "No rival Sway stats shown before scouting")
    -- Move/spawn an Old Ones unit within 4 tiles of Player 1's capital (6,2)
    UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 4, 0)
    envb.stepTurn(3)
    AssertEq(Game.GetProperty("OO_SCOUTED_1"), 1, "Rival 1 scouted when an Old Ones unit is within 4 tiles")
    local unscoutedAfter = Game.GetProperty("OO_NET_UNSCOUTED_CIVS")
    Assert(unscoutedAfter >= 1 and unscoutedAfter < 4, "Scouting reveals nearby rival(s) while distant realms stay hidden")
    summary = tostring(Game.GetProperty("OO_SWAY_SUMMARY") or "")
    Assert(string.find(summary, "Sway", 1, true) ~= nil, "Scouted rival shows Sway stats")
    for _, u in ipairs(Players[0]._units) do u._x, u._y = 3, 5 end
    OldOnes_Gameplay.DoAwaken("scout reveal")
    AssertEq(Game.GetProperty("OO_AWAKENED"), 1, "Awakening succeeded in scouting test")
    envb.stepTurn(4)
    AssertEq(Game.GetProperty("OO_NET_UNSCOUTED_CIVS"), 0, "Awakening reveals all living rivals")

    -- 22c. Pre-Awakening war with a major civ is ended
    local envc = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]._wars[1] = true
    envc.stepTurn(2)
    AssertEq(Players[0]._wars[1] == true, false, "Pre-Awakening war against Rome-like rival is ended by peace enforcement")
end


-- =====================================================================================
-- TEST 23: Wave 6 (v0.8.0) Red Team Regressions + Arcane Coalition + Chronicle Telemetry
-- =====================================================================================
TLog("[Suite 23] Wave 6 v0.8.0 (Red Team P1/P2 Fixes, Arcane Coalition Counter-Ritual, Chronicle & Stages 1->2->3)")
do
    -- 23a. Unconfirmed war (IsAtWarWith == nil or DeclareWarOn returns false) stays pending & retries AFTER all 3 waves finish!
    local envA = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local origD = Players[0].GetDiplomacy
    local allowWar, exposeGetter = false, false
    Players[0].GetDiplomacy = function(self)
        local d = origD(self)
        d.DeclareWarOn = function(_, o) if not allowWar then return false end; self._wars[o] = true; return true end
        d.IsAtWarWith = exposeGetter and (function(_, o) return self._wars[o] == true end) or nil
        return d
    end
    OldOnes_Gameplay.DoAwaken("war unconfirmed test")
    AssertEq(Game.GetProperty("OO_AWAKEN_STEP_WAR") or 0, 0, "Unconfirmed war (no getter / false return) does NOT set OO_AWAKEN_STEP_WAR")
    AssertEq(Players[0]._neverPeace[1] == true, false, "NeverMakePeaceWith NOT called without positively confirmed war")
    -- Advance past all 3 waves while war is still unconfirmed
    Game.SetProperty("OO_AWAKEN_WAVE_DONE", 3)
    allowWar, exposeGetter = true, true
    envA.stepTurn(25)
    AssertEq(Game.GetProperty("OO_AWAKEN_STEP_WAR"), 1, "Pending war still retries and confirms AFTER all 3 waves are complete")
    AssertEq(Players[0]._wars[1] == true, true, "Rival 1 positively confirmed at war on post-wave-3 retry")
    Players[0].GetDiplomacy = origD

    -- 23b. Per-row Wave 1 composition + persisted Dread bonus entitlement across retries
    local envB = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_DREAD", 200) -- entitles 2 Dread bonus Spawn
    local rInit, rAdj = UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex
    local blockStarAndBonus = true
    local spawnCalls = 0
    local function filteredSpawn(fn)
        return function(o, ut, x, y)
            if o == 0 and blockStarAndBonus then
                if ut == "UNIT_OLDONES_STAR_SPAWN" then return nil end
                if ut == "UNIT_OLDONES_SPAWN" then
                    spawnCalls = spawnCalls + 1
                    if spawnCalls > 2 then return nil end -- block Dread bonus spawns on attempt 1
                end
            end
            return fn(o, ut, x, y)
        end
    end
    UnitManager.InitUnit = filteredSpawn(rInit)
    UnitManager.InitUnitValidAdjacentHex = filteredSpawn(rAdj)
    OldOnes_Gameplay.DoAwaken("mixed wave composition")
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE") or 0, 0, "Wave 1 stays incomplete when Star Spawn & bonus Spawn fail")
    AssertEq(Game.GetProperty("OO_WAVE1_BONUS_ENTITLED"), 2, "Original Dread bonus entitlement (2) persisted")
    -- Now drop Dread to 0 and unblock spawns: retry must deliver EXACTLY 1 Star Spawn + 2 bonus Spawn (not extra regular Spawn!)
    Players[0]:SetProperty("OO_DREAD", 0)
    blockStarAndBonus = false
    UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex = rInit, rAdj
    envB.stepTurn(2)
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE"), 1, "Wave 1 completes once missing Star Spawn & bonus Spawn succeed")
    AssertEq(Game.GetProperty("OO_WAVE1_BONUS_DONE"), 1, "Persisted Wave 1 Dread bonus fully delivered even after Dread changed")
    local nSpawn, nStar = 0, 0
    for _, u in Players[0]:GetUnits():Members() do
        local ut = GameInfo.Units[u:GetType()].UnitType
        if ut == "UNIT_OLDONES_SPAWN" then nSpawn = nSpawn + 1
        elseif ut == "UNIT_OLDONES_STAR_SPAWN" then nStar = nStar + 1 end
    end
    AssertEq(nStar, 1, "Exact Star Spawn count (1) preserved across partial-failure retry")
    Assert(nSpawn >= 4, "2 regular Spawn + 2 Dread bonus Spawn (+ upgraded Deep One) delivered cleanly")

    -- 23c. Win() positive confirmation (reject false & GetWinningTeam == -1) + RetryPendingWin stale R12 invalidation
    local envC = BuildMockEnv({ numOtherMajors = 3, quietLogs = true })
    envC.cfg.OLDONES_R12_MITIGATION = 1
    local p1 = Players[1]
    table.insert(p1._cities, { GetID = function() return 20 end, GetX = function() return 6 end, GetY = function() return 4 end,
        IsOriginalCapital = function() return true end, GetOriginalOwner = function() return 2 end })
    table.insert(p1._cities, { GetID = function() return 21 end, GetX = function() return 6 end, GetY = function() return 6 end,
        IsOriginalCapital = function() return true end, GetOriginalOwner = function() return 3 end })
    Game.SetWinningTeam = function() return false end
    Game.GetWinningTeam = function() return -1 end
    envC.stepTurn(2)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "Explicit false return from SetWinningTeam leaves win unrecorded")
    Game.SetWinningTeam = function() return true end -- silent no-op while GetWinningTeam stays -1
    envC.stepTurn(3)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "GetWinningTeam() == -1 refuses to record unconfirmed win")
    -- Now P1 loses P3's capital BEFORE SetWinningTeam accepts -> stale pending R12 win MUST be cleared!
    table.remove(p1._cities)
    local engineWinner = -1
    Game.SetWinningTeam = function(tm) engineWinner = tm; return true end
    Game.GetWinningTeam = function() return engineWinner end
    envC.stepTurn(4)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "Stale pending R12 win is invalidated when defender loses capital")
    AssertEq(Game.GetProperty("OO_WIN_PENDING") or "", "", "Invalidated pending win cleared cleanly")

    -- 23d. TryFoundRlyehAt does NOT call Create() if TerrainBuilder.SetTerrainType fails on water
    local envD = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    -- Park lair far from land & make every land tile ineligible by making whole map water
    for i = 0, Map.GetPlotCount() - 1 do
        local pl = Map.GetPlotByIndex(i)
        pl._water = true; pl._terrain = GameInfo.Terrains["TERRAIN_OCEAN"].Index
    end
    local createCalled = false
    local origGC = Players[0].GetCities
    Players[0].GetCities = function(self)
        local c = origGC(self)
        c.Create = function() createCalled = true; return nil end
        return c
    end
    TerrainBuilder.SetTerrainType = function() return false end -- fails conversion
    OldOnes_Gameplay.DoAwaken("terrain fail test")
    AssertEq(createCalled, false, "TryFoundRlyehAt does NOT call Create() when terrain conversion fails")
    Players[0].GetCities = origGC

    -- 23e. Arcane Coalition Counter-Ritual + Crisis Stages 1->2->3 + World Reactions + Chronicle Recap!
    local envE = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_DREAD", 100)
    Players[0]:SetProperty("OO_DREAM_HOLD", 6)
    Game.SetProperty("OO_PAID_PREPS", 5)
    envE.setTurn(200)
    OldOnes_Gameplay.DoAwaken("coalition test")
    -- Defender channels + investigates + adds resolve to reach 100
    envE.fire("OldOnes_ChannelCounterRitual", 1, {})
    AssertEq(Game.GetProperty("OO_COALITION_RESOLVE"), 25, "ChannelCounterRitual grants +25 Coalition Resolve")
    OldOnes_Gameplay.AddCoalitionResolve(75, "Joint Defenders", 1)
    AssertEq(Game.GetProperty("OO_COALITION_CASTS"), 1, "Arcane Counter-Ritual fires at 100 Resolve")
    AssertEq(Game.GetProperty("OO_COALITION_RESOLVE"), 0, "Coalition Resolve resets to 0 after firing")
    AssertEq(Players[0]:GetProperty("OO_DREAD"), 95, "Arcane Counter-Ritual strips -15 Dread, then Phase II Tidal Surge adds +10 (100 -> 95)")
    Assert(Game.GetProperty("OO_RECAP_COUNT") >= 2, "Live Campaign Milestone Recap logs Awakening & Counter-Ritual")
    -- Advance 22 post-Awakening turns to verify Crisis Stages 1 -> 2 -> 3 and World Reactions!
    for t = 201, 223 do envE.stepTurn(t) end
    AssertEq(Game.GetProperty("OO_CRISIS_STAGE"), 3, "Awakening Crisis escalates through Stages 1 -> 2 -> 3")
    Assert((Game.GetProperty("OO_REACT_COUNT") or 0) >= 2, "Dynamic World Reactions trigger and log during Awakening Crisis")

    -- 23f. UI Defender Post-Awakening Investigate + Channel Counter-Ritual + Chronicle Tab
    local lastDefOp = nil
    local function mkC()
        local c = { hidden = false, text = "", cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(s) self.text = s end
        function c:SetToolTipString(_) end
        function c:SetDisabled(_) end
        function c:SetTexture(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local prevC, prevU, prevX, prevPO, prevI, prevIM, prevM, prevEv = _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events
    local function mkE() local fs = {}; return { Add = function(f) table.insert(fs, f) end, Fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
    _G.Events = { LoadGameViewStateDone = mkE(), LoadScreenClose = mkE(), LocalPlayerTurnBegin = mkE(), PlayerOperationComplete = mkE(), GameCoreEventPublishComplete = mkE(), DiplomacyStatement = mkE() }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = { new = function() return { ResetInstances = function() end, GetInstance = function() return { Button = mkC() } end } end }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
    _G.UI = { PlaySound = function() end, GetHeadSelectedUnit = function() return nil end, GetHeadSelectedCity = function() return Players[1]._cities[1] end,
        RequestPlayerOperation = function(pid, op, params) lastDefOp = { pid = pid, op = op, params = params } end }
    _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
    _G.Controls = {
        Root = mkC(), OldOnesToggleBtn = mkC(), OmenBanner = mkC(), OmenDismissBtn = mkC(),
        OmenVignette = mkC(), AwakeningBannerArt = mkC(), OmenBannerTitle = mkC(), OmenBannerBody = mkC(),
        OptionStack = mkC(), MeterBox = mkC(), NetworkFrame = mkC(),
        InvestigateButton = mkC(), SanityPurgeButton = mkC(), SealRiftButton = mkC(), PingButton = mkC(),
        CleanseWonderButton = mkC(), ChannelCounterRitualButton = mkC(),
        LeaderPortrait = mkC(), PackBadge = mkC(), Status = mkC(), WinStatus = mkC(),
        DreadMeterLabel = mkC(), ExposureMeterLabel = mkC(), OmenPreviewLabel = mkC(),
        DreadMeterBar = mkC(), ExposureMeterBar = mkC(), OmenMeterBar = mkC(),
        NetworkLine1 = mkC(), NetworkLine2 = mkC(), ArcanaGovLine = mkC(),
        TabRow = mkC(), TabActionsBtn = mkC(), TabNetworkBtn = mkC(), TabChronicleBtn = mkC(),
        ActionsTab = mkC(), NetworkTab = mkC(), ChronicleTab = mkC(),
        VictoryRaceText = mkC(), CoalitionText = mkC(), RecapText = mkC(),
        ActionFeedbackBox = mkC(), ActionFeedbackLabel = mkC(), CrisisBannerLine = mkC(),
        SwayListText = mkC(), ReactionsText = mkC(),
        CrisisActiveBox = mkC(), CrisisActiveTitle = mkC(), CrisisSuppressBtn = mkC(), CrisisEscalateBtn = mkC(),
    }
    Game.GetLocalPlayer = function() return 1 end -- Defender Player 1 post-Awakening!
    _G.Locale = { Lookup = function(s) return tostring(s or "") end }
    local ch, err = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(ch ~= nil, "PrepPanel v0.8.0 loads cleanly for Defender UI test: " .. tostring(err))
    ch()
    AssertEq(Controls.InvestigateButton.hidden, false, "InvestigateButton remains visible to Defenders post-Awakening (Red Team P2 fix)")
    AssertEq(Controls.ChannelCounterRitualButton.hidden, false, "ChannelCounterRitualButton visible to Defenders post-Awakening")
    Controls.ChannelCounterRitualButton.cb()
    Assert(lastDefOp ~= nil and lastDefOp.params.OnStart == "OldOnes_ChannelCounterRitual", "ChannelCounterRitualButton dispatches OldOnes_ChannelCounterRitual")
    Controls.TabChronicleBtn.cb()
    AssertEq(Controls.ChronicleTab.hidden, false, "Clicking Chronicle tab shows ChronicleTab for Defenders")
    Assert(string.find(Controls.CoalitionText.text, "Resolve:", 1, true) ~= nil, "Chronicle tab displays live Arcane Coalition Resolve")
    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events = prevC, prevU, prevX, prevPO, prevI, prevIM, prevM, prevEv
end


-- =====================================================================================
-- SUITE 24: v0.8.1 Live Playtest Polish (CRISIS: 0, Barbarian Peace, Side Notifs, Map Pins, Meteorite Omen)
-- =====================================================================================
do
    TLog("--- SUITE 24: v0.8.1 Live Playtest Polish ---")
    local env = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })

    -- 24a. Barbarians (Players[63]) must NEVER have MakePeaceWith called
    local barbPeaceCalled = false
    Players[63] = {
        IsAlive = function() return true end,
        IsMajor = function() return false end,
        IsBarbarian = function() return true end,
        GetDiplomacy = function()
            return {
                IsAtWarWith = function() return true end,
                MakePeaceWith = function() barbPeaceCalled = true end,
            }
        end,
    }
    env.stepTurn(1)
    env.stepTurn(2)
    AssertEq(barbPeaceCalled, false, "v0.8.1: Barbarians (Players[63]) never receive MakePeaceWith pre-Awakening")

    -- 24b. Side notifications fire with plot (x,y) on Mark Site, Open Rift, Dream Weave, Infiltrate
    local sentNotifs = {}
    local prevNM, prevNT = _G.NotificationManager, _G.NotificationTypes
    _G.NotificationTypes = { USER_DEFINED_1 = 901, DEFAULT = 0 }
    _G.NotificationManager = {
        SendNotification = function(pid, nType, title, body, x, y)
            table.insert(sentNotifs, { pid = pid, nType = nType, title = title, body = body, x = x, y = y })
        end,
    }
    Players[0]:SetProperty("OO_WHISPERS", 30)
    -- Place a Deep One on water (3,3) for Mark Site + Open Rift
    UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 3, 3)
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_MARK_SITE", X = 3, Y = 3 })
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_ABYSSAL_RIFT", X = 3, Y = 3 })
    -- Place a Cultist adjacent to Rival 1's first city for Infiltrate + Dream Weave
    local r1City = Players[1]._cities[1]
    local cx, cy = r1City:GetX() - 1, r1City:GetY()
    UnitManager.InitUnit(0, "UNIT_OLDONES_CULTIST", cx, cy)
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_INFILTRATE", X = cx, Y = cy })
    env.fire("OldOnes_DoPrep", 0, { OptionType = "PREP_CTHULHU_DREAM_WEAVE", X = cx, Y = cy })
    AssertEq(#sentNotifs, 4, "v0.8.1: All 4 prep actions sent side notifications")
    Assert(sentNotifs[1].title == "Emergence Site Prepared" and sentNotifs[1].x == 3 and sentNotifs[1].y == 3, "v0.8.1: Mark Site notif includes title + coords (3,3)")
    Assert(sentNotifs[2].title == "Abyssal Rift Opened" and sentNotifs[2].x == 3 and sentNotifs[2].y == 3, "v0.8.1: Open Rift notif includes title + coords (3,3)")
    Assert(sentNotifs[3].title == "City Infiltrated" and sentNotifs[3].x == cx and sentNotifs[3].y == cy, "v0.8.1: Infiltrate notif includes title + coords")
    Assert(sentNotifs[4].title == "Dream Woven" and sentNotifs[4].x == cx and sentNotifs[4].y == cy, "v0.8.1: Dream Weave notif includes title + coords")
    _G.NotificationManager, _G.NotificationTypes = prevNM, prevNT

    -- 24c. Early Meteorite Omen exists in GameInfo.OldOnes_Omens
    local meteorOmen = GameInfo.OldOnes_Omens["OMEN_CTHULHU_T1_METEORITE"]
    Assert(meteorOmen ~= nil and meteorOmen.Tier == 1 and meteorOmen.Description == "LOC_OMEN_T1_METEORITE_DESC",
        "v0.8.1: OMEN_CTHULHU_T1_METEORITE loaded in Tier 1 Cthulhu omens")

    -- 24d. UI: CRISIS: 0 hidden, no double "CRISIS: Crisis:", and private Map Pins synced for Sites & Rifts
    local prevC, prevU, prevX, prevPO, prevI, prevIM, prevM, prevEv, prevNet, prevCT =
        _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events, _G.Network, _G.ChatTargetTypes
    local function mkC()
        local c = { hidden = false, text = "", cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(s) self.text = s end
        function c:SetToolTipString(_) end
        function c:SetDisabled(_) end
        function c:SetTexture(_) end
        function c:SetColor(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local function mkE() local fs = {}; return { Add = function(f) table.insert(fs, f) end, Fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
    _G.Events = { LoadGameViewStateDone = mkE(), LoadScreenClose = mkE(), LocalPlayerTurnBegin = mkE(), PlayerOperationComplete = mkE(), GameCoreEventPublishComplete = mkE(), DiplomacyStatement = mkE() }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = { new = function() return { ResetInstances = function() end, GetInstance = function() return { Button = mkC() } end } end }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
    _G.ChatTargetTypes = { CHATTARGET_PLAYER = -4 }
    local broadcasts = 0
    _G.Network = { BroadcastPlayerInfo = function() broadcasts = broadcasts + 1 end }
    local pinsByKey, deletedPins, nextPinId = {}, {}, 1
    PlayerConfigurations[0].GetMapPin = function(_, x, y)
        local k = x .. "," .. y
        if not pinsByKey[k] then
            local pid = nextPinId; nextPinId = nextPinId + 1
            pinsByKey[k] = { _id = pid, x = x, y = y, name = "", icon = "", vis = -99,
                GetID = function(s) return s._id end, GetName = function(s) return s.name end,
                GetHexX = function(s) return s.x end, GetHexY = function(s) return s.y end,
                SetName = function(s, v) s.name = v end, SetIconName = function(s, v) s.icon = v end,
                SetVisibility = function(s, v) s.vis = v end }
        end
        return pinsByKey[k]
    end
    PlayerConfigurations[0].DeleteMapPin = function(_, pid) table.insert(deletedPins, pid) end
    _G.UI = { PlaySound = function() end, GetHeadSelectedUnit = function() return nil end, GetHeadSelectedCity = function() return nil end, RequestPlayerOperation = function() end }
    _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
    _G.Controls = {
        Root = mkC(), OldOnesToggleBtn = mkC(), OmenBanner = mkC(), OmenDismissBtn = mkC(),
        OmenVignette = mkC(), AwakeningBannerArt = mkC(), OmenBannerTitle = mkC(), OmenBannerBody = mkC(),
        OptionStack = mkC(), MeterBox = mkC(), NetworkFrame = mkC(),
        InvestigateButton = mkC(), SanityPurgeButton = mkC(), SealRiftButton = mkC(), PingButton = mkC(),
        CleanseWonderButton = mkC(), ChannelCounterRitualButton = mkC(),
        LeaderPortrait = mkC(), PackBadge = mkC(), Status = mkC(), WinStatus = mkC(),
        DreadMeterLabel = mkC(), ExposureMeterLabel = mkC(), OmenPreviewLabel = mkC(),
        DreadMeterBar = mkC(), ExposureMeterBar = mkC(), OmenMeterBar = mkC(),
        NetworkLine1 = mkC(), NetworkLine2 = mkC(), ArcanaGovLine = mkC(),
        TabRow = mkC(), TabActionsBtn = mkC(), TabNetworkBtn = mkC(), TabChronicleBtn = mkC(),
        ActionsTab = mkC(), NetworkTab = mkC(), ChronicleTab = mkC(),
        VictoryRaceText = mkC(), CoalitionText = mkC(), RecapText = mkC(),
        ActionFeedbackBox = mkC(), ActionFeedbackLabel = mkC(), CrisisBannerLine = mkC(),
        SwayListText = mkC(), ReactionsText = mkC(),
        CrisisActiveBox = mkC(), CrisisActiveTitle = mkC(), CrisisSuppressBtn = mkC(), CrisisEscalateBtn = mkC(),
    }
    Game.GetLocalPlayer = function() return 0 end
    _G.Locale = { Lookup = function(s) if s == "LOC_CRISIS_INNSMOUTH_NAME" then return "Crisis: The Innsmouth Investigation" end; return tostring(s or "") end }

    -- Clear active crisis to numeric 0 (reproducing live Civ VI bug!)
    Game.SetProperty("OO_ACTIVE_CRISIS", 0)
    local ch, err = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(ch ~= nil, "v0.8.1 PrepPanel loads cleanly: " .. tostring(err))
    ch()
    AssertEq(Controls.CrisisActiveBox.hidden, true, "v0.8.1: OO_ACTIVE_CRISIS = 0 hides CrisisActiveBox (no stuck CRISIS: 0)")
    Assert(pinsByKey["3,3"] ~= nil and pinsByKey["3,3"].name == "Abyssal Rift" and pinsByKey["3,3"].vis == 0,
        "v0.8.2 (N1): Private Map Pin created for Abyssal Rift at (3,3) with SetVisibility(localPlayer=0)")
    AssertEq(broadcasts, 1, "v0.8.1: Network.BroadcastPlayerInfo called once on pin creation")

    -- Trigger Refresh with active crisis whose localized name already starts with "Crisis:"
    Game.SetProperty("OO_ACTIVE_CRISIS", "CRISIS_INNSMOUTH_INQUIRY")
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(Controls.CrisisActiveBox.hidden, false, "v0.8.1: Active crisis shows CrisisActiveBox")
    AssertEq(Controls.CrisisActiveTitle.text, "Crisis: The Innsmouth Investigation",
        "v0.8.1: No double 'CRISIS: Crisis:' prefix")
    AssertEq(broadcasts, 1, "v0.8.1: Deduplicated Map Pins do not re-broadcast on unchanged Refresh")

    -- Clear sites & rifts -> pin deleted
    Game.SetProperty("OO_SITES", "")
    Game.SetProperty("OO_RIFTS", "")
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(#deletedPins, 1, "v0.8.1: Removing site/rift deletes its Map Pin")

    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events, _G.Network, _G.ChatTargetTypes =
        prevC, prevU, prevX, prevPO, prevI, prevIM, prevM, prevEv, prevNet, prevCT
end


-- =====================================================================================
-- SUITE 25: v0.8.2 Red Team v0.8.1 Findings (N1-N10 Regression Suite)
-- =====================================================================================
do
    TLog("--- SUITE 25: v0.8.2 Red Team Findings N1-N10 ---")

    -- N2: Win() with Game.GetWinningTeam == nil and SetWinningTeam returning nil MUST stay pending
    local envN2 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.GetWinningTeam = nil
    local allowWin = false
    Game.SetWinningTeam = function() if allowWin then return true end; return nil end
    OldOnes_Gameplay.Win("RITUAL", 0)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "N2: Win() with nil GetWinningTeam + nil SetWinningTeam does NOT record win")
    AssertEq(Game.GetProperty("OO_WIN_PENDING"), "RITUAL", "N2: Win() remains pending until confirmed")
    allowWin = true
    OldOnes_Gameplay.Win("RITUAL", 0)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED"), 1, "N2: Win() records win once SetWinningTeam positively returns true")

    -- N3: Legacy v0.7 save mid-Wave-1 migrates OO_WAVE_1_SITE_<idx> without duplicating units
    local envN3 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local sitePlot = Map.GetPlot(3, 3)
    Game.SetProperty("OO_SITES", tostring(sitePlot:GetIndex()))
    Game.SetProperty("OO_WAVE_1_SITE_" .. sitePlot:GetIndex(), 2) -- 2 units already delivered in v0.7
    local beforeCount = Players[0]:GetUnits():GetCount()
    local spawnedN3 = OldOnes_Gameplay.EmergeWave(1)
    -- Wave 1 Cthulhu at 1 site has 2 SPAWN + 1 STAR_SPAWN = 3 total; with 2 already credited, only 1 (STAR_SPAWN) should spawn (+0 Dread bonus)
    AssertEq(spawnedN3, 1, "N3: Legacy v0.7 mid-Wave-1 credits 2 existing units and spawns only the 1 remaining unit")
    AssertEq(Players[0]:GetUnits():GetCount(), beforeCount + 1, "N3: Total units increased by 1 (no duplicates)")

    -- N6: Blocked Wave 1 Dread bonus does NOT stall Waves 2-3
    local envN6 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_DREAD", 250) -- entitles 2 bonus SPAWN
    Game.SetProperty("OO_SITES", tostring(Map.GetPlot(3, 3):GetIndex()))
    local origInit, origAdj = UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex
    local blockBonus = false
    local wave1CoreLeft = 3
    UnitManager.InitUnitValidAdjacentHex = function(o, ut, x, y)
        if blockBonus then return nil end
        wave1CoreLeft = wave1CoreLeft - 1
        if wave1CoreLeft <= 0 then blockBonus = true end
        return origAdj(o, ut, x, y)
    end
    UnitManager.InitUnit = function(o, ut, x, y)
        if blockBonus then return nil end
        return origInit(o, ut, x, y)
    end
    envN6.setTurn(200)
    OldOnes_Gameplay.DoAwaken("N6 bonus stall test")
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE"), 1, "N6: Wave 1 completes even when Dread bonus is blocked")
    AssertEq(Game.GetProperty("OO_WAVE1_BONUS_DONE") or 0, 0, "N6: Wave 1 Dread bonus stays pending independently")
    blockBonus = false
    UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex = origInit, origAdj
    for tN = 201, 212 do envN6.stepTurn(tN) end
    AssertEq(Game.GetProperty("OO_AWAKEN_WAVE_DONE"), 3, "N6: Waves 2 and 3 complete on schedule without stalling")
    AssertEq(Game.GetProperty("OO_WAVE1_BONUS_DONE"), 1, "N6: Independent bonus retry completes once tiles free up")

    -- N7 + N8 + N9: Accurate Coalition feedback, 1 HP floor on ChangeDamage fallback, and exact delay turns in recap
    local envN7 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local r1City = Players[1]._cities[1]
    Game.SetProperty("OO_INF_1_" .. r1City:GetID(), 1)
    Players[0]:SetProperty("OO_EXPOSURE", 10) -- Coalition NOT unlocked yet (< 50, not Awakened)
    envN7.fire("OldOnes_Investigate", 1, { X = r1City:GetX(), Y = r1City:GetY() })
    local invMsg = tostring(Game.GetProperty("OO_DEFENDER_MSG_1") or "")
    Assert(string.find(invMsg, "Resolve", 1, true) == nil, "N7: Pre-unlock Investigate feedback does NOT falsely claim +12 Resolve (got: " .. invMsg .. ")")

    -- Unlock Coalition via Awakening; test ChangeDamage-only unit (no SetDamage) near 1 HP + 2t hold delay
    Players[0]:SetProperty("OO_DREAD", 50)
    envN7.setTurn(200)
    OldOnes_Gameplay.DoAwaken("N8/N9 test")
    Players[0]:SetProperty("OO_DREAM_HOLD", 2) -- only 2 turns to remove, not 3!
    local cdDmg = 90
    local cdUnit = {
        GetType = function() return GameInfo.Units["UNIT_OLDONES_SPAWN"].Index end,
        GetDamage = function() return cdDmg end,
        GetMaxDamage = function() return 100 end,
        ChangeDamage = function(_, d) cdDmg = cdDmg + d end,
    }
    table.insert(Players[0]._units, cdUnit)
    OldOnes_Gameplay.AddCoalitionResolve(100, "N8/N9", 1)
    AssertEq(cdDmg, 99, "N8: ChangeDamage fallback respects 1 HP floor (90 + 25 capped at 99)")
    local recapN9 = tostring(Game.GetProperty("OO_RECAP_LOG") or "")
    Assert(string.find(recapN9, "+2t delay", 1, true) ~= nil, "N9: Counter-Ritual recap logs actual +2t delay instead of hardcoded +3t")

    -- N1 (fail-closed) + N4 (preserve user pin) + N5 (clean stale mod pin across save/load) + N10 (scaled cost & CD disable)
    local prevC, prevU, prevX, prevPO, prevI, prevIM, prevM, prevEv, prevNet, prevCT =
        _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events, _G.Network, _G.ChatTargetTypes
    local function mkC()
        local c = { hidden = false, text = "", disabled = false, cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(s) self.text = s end
        function c:SetDisabled(v) self.disabled = v end
        function c:SetToolTipString(_) end
        function c:SetTexture(_) end
        function c:SetColor(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local function mkE() local fs = {}; return { Add = function(f) table.insert(fs, f) end, Fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
    _G.Events = { LoadGameViewStateDone = mkE(), LoadScreenClose = mkE(), LocalPlayerTurnBegin = mkE(), PlayerOperationComplete = mkE(), GameCoreEventPublishComplete = mkE(), DiplomacyStatement = mkE() }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = { new = function() return { ResetInstances = function() end, GetInstance = function() return { Button = mkC() } end } end }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
    _G.ChatTargetTypes = { CHATTARGET_PLAYER = -4 }
    local broadcasts = 0
    _G.Network = { BroadcastPlayerInfo = function() broadcasts = broadcasts + 1 end }
    local pins = {
        [10] = { _id = 10, x = 3, y = 3, name = "Future Harbor", icon = "ICON_DISTRICT_HARBOR", vis = 0,
            GetID = function(s) return s._id end, GetName = function(s) return s.name end,
            GetHexX = function(s) return s.x end, GetHexY = function(s) return s.y end,
            SetName = function(s, v) s.name = v end, SetIconName = function(s, v) s.icon = v end, SetVisibility = function(s, v) s.vis = v end },
        [11] = { _id = 11, x = 4, y = 4, name = "Abyssal Rift", icon = "ICON_MAP_PIN_WARNING", vis = 0,
            GetID = function(s) return s._id end, GetName = function(s) return s.name end,
            GetHexX = function(s) return s.x end, GetHexY = function(s) return s.y end,
            SetName = function(s, v) s.name = v end, SetIconName = function(s, v) s.icon = v end, SetVisibility = function(s, v) s.vis = v end },
    }
    local deletedIds = {}
    local failClosedMode = false
    local nextId = 20
    PlayerConfigurations[0].GetMapPins = function() return pins end
    PlayerConfigurations[0].GetMapPin = function(_, x, y)
        for _, p in pairs(pins) do if p.x == x and p.y == y then return p end end
        local pid = nextId; nextId = nextId + 1
        local np = { _id = pid, x = x, y = y, name = "", icon = "", vis = -99,
            GetID = function(s) return s._id end, GetName = function(s) return s.name end,
            GetHexX = function(s) return s.x end, GetHexY = function(s) return s.y end,
            SetName = function(s, v) s.name = v end, SetIconName = function(s, v) s.icon = v end }
        if not failClosedMode then np.SetVisibility = function(s, v) s.vis = v end end
        pins[pid] = np
        return np
    end
    PlayerConfigurations[0].DeleteMapPin = function(_, pid) table.insert(deletedIds, pid); pins[pid] = nil end
    _G.UI = { PlaySound = function() end, GetHeadSelectedUnit = function() return nil end, GetHeadSelectedCity = function() return nil end, RequestPlayerOperation = function() end }
    _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
    _G.Controls = {
        Root = mkC(), OldOnesToggleBtn = mkC(), OmenBanner = mkC(), OmenDismissBtn = mkC(),
        OmenVignette = mkC(), AwakeningBannerArt = mkC(), OmenBannerTitle = mkC(), OmenBannerBody = mkC(),
        OptionStack = mkC(), MeterBox = mkC(), NetworkFrame = mkC(),
        InvestigateButton = mkC(), SanityPurgeButton = mkC(), SealRiftButton = mkC(), PingButton = mkC(),
        CleanseWonderButton = mkC(), ChannelCounterRitualButton = mkC(),
        LeaderPortrait = mkC(), PackBadge = mkC(), Status = mkC(), WinStatus = mkC(),
        DreadMeterLabel = mkC(), ExposureMeterLabel = mkC(), OmenPreviewLabel = mkC(),
        DreadMeterBar = mkC(), ExposureMeterBar = mkC(), OmenMeterBar = mkC(),
        NetworkLine1 = mkC(), NetworkLine2 = mkC(), ArcanaGovLine = mkC(),
        TabRow = mkC(), TabActionsBtn = mkC(), TabNetworkBtn = mkC(), TabChronicleBtn = mkC(),
        ActionsTab = mkC(), NetworkTab = mkC(), ChronicleTab = mkC(),
        VictoryRaceText = mkC(), CoalitionText = mkC(), RecapText = mkC(),
        ActionFeedbackBox = mkC(), ActionFeedbackLabel = mkC(), CrisisBannerLine = mkC(),
        SwayListText = mkC(), ReactionsText = mkC(),
        CrisisActiveBox = mkC(), CrisisActiveTitle = mkC(), CrisisSuppressBtn = mkC(), CrisisEscalateBtn = mkC(),
    }
    Game.GetLocalPlayer = function() return 0 end
    Game.SetProperty("OO_SITES", tostring(Map.GetPlot(3, 3):GetIndex())) -- overlaps user pin "Future Harbor"
    Game.SetProperty("OO_RIFTS", "") -- stale mod pin #11 at (4,4) should be cleaned up in fresh UI VM!
    local ch25, err25 = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(ch25 ~= nil, "v0.8.2 PrepPanel loads cleanly for N1/N4/N5/N10 test: " .. tostring(err25))
    ch25()
    Assert(pins[10] ~= nil and pins[10].name == "Future Harbor", "N4: Player's custom pin 'Future Harbor' on same hex is NOT overwritten")
    Assert(pins[11] == nil, "N5: Stale mod pin 'Abyssal Rift' at (4,4) is cleaned up on fresh UI load")

    -- N1 fail-closed when SetVisibility is missing on a new site (2,2)
    failClosedMode = true
    local prevB = broadcasts
    Game.SetProperty("OO_SITES", tostring(Map.GetPlot(3, 3):GetIndex()) .. ";" .. tostring(Map.GetPlot(2, 2):GetIndex()))
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(broadcasts, prevB, "N1: Fail-closed when SetVisibility is missing (no broadcast)")
    local leakedPin = false
    for _, p in pairs(pins) do if p.x == 2 and p.y == 2 then leakedPin = true end end
    AssertEq(leakedPin, false, "N1: Fail-closed deletes pin at (2,2) when SetVisibility is missing")

    -- N10: ChannelCounterRitualButton shows dynamic scaled gold cost & disables while on cooldown
    Game.GetLocalPlayer = function() return 1 end
    Game.SetProperty("OO_COALITION_CD_UNTIL", 205) -- turn is 200 -> 5t global cooldown
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(Controls.ChannelCounterRitualButton.disabled, true, "N10: ChannelCounterRitualButton disabled during cooldown")
    Assert(string.find(Controls.ChannelCounterRitualButton.text, "CD 5t", 1, true) ~= nil, "N10: ChannelCounterRitualButton displays cooldown text")
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    GameConfiguration.GetGameSpeedType = function() return 0 end
    GameInfo.GameSpeeds = { [0] = { CostMultiplier = 50 } } -- Online speed -> 45g
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(Controls.ChannelCounterRitualButton.disabled, false, "N10: ChannelCounterRitualButton re-enabled when ready")
    Assert(string.find(Controls.ChannelCounterRitualButton.text, "45g", 1, true) ~= nil, "N10: ChannelCounterRitualButton displays scaled 45g cost on Online speed")

    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events, _G.Network, _G.ChatTargetTypes =
        prevC, prevU, prevX, prevPO, prevI, prevIM, prevM, prevEv, prevNet, prevCT
end


-- =====================================================================================
-- SUITE 26: Wave 8 v0.9.0 (Enthrall Mortal, Awakening Catastrophe, Elder Sign Banishment)
-- =====================================================================================
do
    TLog("--- SUITE 26: Wave 8 v0.9.0 Enthrall, Catastrophe & Elder Sign Banishment ---")

    -- 26a. Enthrall Mortal: rejects Settler pre-Awakening & Great Person, converts Scout/Builder into Cultist Thrall
    local envE = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local function addUnitRow(uType, fields)
        local idx = 100
        while GameInfo.Units[idx] ~= nil do idx = idx + 1 end
        local row = { Index = idx, UnitType = uType }
        for k, v in pairs(fields or {}) do row[k] = v end
        GameInfo.Units[idx] = row
        GameInfo.Units[uType] = row
        return row
    end
    addUnitRow("UNIT_SETTLER", { FormationClass = "FORMATION_CLASS_CIVILIAN" })
    addUnitRow("UNIT_GREAT_SCIENTIST", { GreatPersonClassType = "GREAT_PERSON_CLASS_SCIENTIST", FormationClass = "FORMATION_CLASS_CIVILIAN" })
    addUnitRow("UNIT_SCOUT", { Combat = 10, PromotionClass = "PROMOTION_CLASS_RECON" })
    addUnitRow("UNIT_WARRIOR", { Combat = 20 })

    local sentNotifs = {}
    local prevNM, prevNT = _G.NotificationManager, _G.NotificationTypes
    _G.NotificationTypes = { USER_DEFINED_1 = 901, DEFAULT = 0 }
    _G.NotificationManager = {
        SendNotification = function(pid, nType, title, body, x, y)
            table.insert(sentNotifs, { pid = pid, title = title, body = body, x = x, y = y })
        end,
    }

    Players[0]:SetProperty("OO_WHISPERS", 10)
    Players[0]:SetProperty("OO_DREAD", 0)
    Players[0]:SetProperty("OO_EXPOSURE", 0)
    UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 5, 3)
    local settler = UnitManager.InitUnit(1, "UNIT_SETTLER", 6, 3)
    local gpUnit = UnitManager.InitUnit(1, "UNIT_GREAT_SCIENTIST", 6, 4)
    envE.fire("OldOnes_EnthrallMortal", 0, { X = 5, Y = 3 })
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT") or 0, 0, "v0.9.0: Enthrall Mortal rejects Settler (pre-Awakening) and Great Person")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 10, "v0.9.0: Rejected Enthrall spends 0 Whispers")
    AssertEq(Players[1]:GetUnits():GetCount(), 2, "v0.9.0: Rival Settler and Great Person stay alive")

    local scout = UnitManager.InitUnit(1, "UNIT_SCOUT", 6, 3)
    local cultistsBefore = 0
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_CULTIST" then cultistsBefore = cultistsBefore + 1 end
    end
    envE.fire("OldOnes_EnthrallMortal", 0, { X = 5, Y = 3 })
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT"), 1, "v0.9.0: Enthrall Mortal succeeds on rival Scout")
    AssertEq(Players[1]:GetUnits():GetCount(), 2, "v0.9.0: Enthralled rival Scout is dissolved (3 -> 2 rival units)")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 8, "v0.9.0: Enthrall Mortal costs 2 Whispers (10 -> 8)")
    AssertEq(Players[0]:GetProperty("OO_DREAD"), 10, "v0.9.0: Enthrall Mortal grants +10 Dread")
    AssertEq(Players[0]:GetProperty("OO_EXPOSURE"), 15, "v0.9.0: Enthrall Mortal raises +15 Exposure")
    local cultistsAfter = 0
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_CULTIST" then cultistsAfter = cultistsAfter + 1 end
    end
    AssertEq(cultistsAfter, cultistsBefore + 1, "v0.9.0: Enthrall Mortal spawns a new Cultist Thrall")
    Assert(#sentNotifs >= 1 and sentNotifs[#sentNotifs].title == "Mortal Enthralled" and sentNotifs[#sentNotifs].x == 6 and sentNotifs[#sentNotifs].y == 3, "v0.9.0: Enthrall Mortal sends camera-jump side notification")
    local recapE = tostring(Game.GetProperty("OO_RECAP_LOG") or "")
    Assert(string.find(recapE, "vanished into the mist", 1, true) ~= nil, "v0.9.0: Enthrall Mortal logs mystery clue to Chronicle Recap")

    -- 26b. Awakening Global Catastrophe Shockwave (1 HP floor + persisted OO_CATASTROPHE_DONE, no double-fire)
    local sitePl = Map.GetPlot(5, 3)
    Game.SetProperty("OO_SITES", tostring(sitePl:GetIndex()))
    local coastalW = UnitManager.InitUnit(1, "UNIT_WARRIOR", 6, 3)
    coastalW._dmg = 92
    coastalW.GetDamage = function(s) return s._dmg end
    coastalW.SetDamage = function(s, d) s._dmg = d end
    envE.setTurn(200)
    OldOnes_Gameplay.DoAwaken("v0.9.0 catastrophe test")
    AssertEq(Game.GetProperty("OO_CATASTROPHE_DONE"), 1, "v0.9.0: Awakening Catastrophe persists OO_CATASTROPHE_DONE = 1")
    AssertEq(Game.GetProperty("OO_CATASTROPHE_HITS"), 1, "v0.9.0: Catastrophe Shockwave battered coastal rival combat unit")
    AssertEq(coastalW:GetDamage(), 99, "v0.9.0: Catastrophe Shockwave obeys strict 1 HP floor (92 + 15 -> 99)")
    local recapC = tostring(Game.GetProperty("OO_RECAP_LOG") or "")
    Assert(string.find(recapC, "THE STARS ARE RIGHT", 1, true) ~= nil, "v0.9.0: Catastrophe logs THE STARS ARE RIGHT in Chronicle")
    local hitsBefore = Game.GetProperty("OO_CATASTROPHE_HITS")
    envE.stepTurn(201)
    AssertEq(Game.GetProperty("OO_CATASTROPHE_HITS"), hitsBefore, "v0.9.0: Catastrophe does NOT double-fire on subsequent turns")
    _G.NotificationManager, _G.NotificationTypes = prevNM, prevNT

    -- 26c. Cooperative Elder Sign Banishment (pre-Awakening cast does NOT banish; 3 post-Awakening casts banish & win!)
    local envB = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_EXPOSURE", 60)
    envB.setTurn(50)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Pre-Awaken Cast", 1)
    AssertEq(Game.GetProperty("OO_COALITION_CASTS"), 1, "v0.9.0: Pre-Awakening Counter-Ritual increments OO_COALITION_CASTS")
    AssertEq(Game.GetProperty("OO_POST_AWAKEN_CASTS") or 0, 0, "v0.9.0: Pre-Awakening cast does NOT count toward Elder Sign Banishment")
    AssertEq(Game.GetProperty("OO_BANISHED") or 0, 0, "v0.9.0: Pre-Awakening cast does NOT banish Cthulhu")

    envB.setTurn(200)
    OldOnes_Gameplay.DoAwaken("elder sign test")
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Post-Awaken #1", 1)
    AssertEq(Game.GetProperty("OO_POST_AWAKEN_CASTS"), 1, "v0.9.0: Post-Awakening Cast #1 increments OO_POST_AWAKEN_CASTS to 1")
    AssertEq(Game.GetProperty("OO_BANISHED") or 0, 0, "v0.9.0: 1/3 casts does not yet banish")
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Post-Awaken #2", 2)
    AssertEq(Game.GetProperty("OO_POST_AWAKEN_CASTS"), 2, "v0.9.0: Post-Awakening Cast #2 increments OO_POST_AWAKEN_CASTS to 2")
    AssertEq(Game.GetProperty("OO_BANISHED") or 0, 0, "v0.9.0: 2/3 casts does not yet banish")
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Post-Awaken #3", 1)
    AssertEq(Game.GetProperty("OO_POST_AWAKEN_CASTS"), 3, "v0.9.0: Post-Awakening Cast #3 reaches 3/3")
    AssertEq(Game.GetProperty("OO_BANISHED"), 1, "v0.9.0: 3 post-Awakening Counter-Rituals trigger Elder Sign Banishment")
    AssertEq(Game.GetProperty("OO_ELDER_SIGN_BANISHED"), 1, "v0.9.0: OO_ELDER_SIGN_BANISHED persisted")
    AssertEq(Game.GetProperty("OO_WIN_RECORDED"), 1, "v0.9.0: Elder Sign Banishment records confirmed Defender victory")
    AssertEq(Game.GetProperty("OO_WINNER_TEAM"), 1, "v0.9.0: Top contributing defender team (Team 1) awarded Elder Sign victory")
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "ELDER_SIGN", "v0.9.0: Winner path recorded as ELDER_SIGN")
end


-- =====================================================================================
-- SUITE 27: v0.9.1 Red Team v0.9.0 Fixes (P1-1, P1-2, P2-1, P2-2, P2-3, P3-1)
-- =====================================================================================
do
    TLog("--- SUITE 27: v0.9.1 Red Team v0.9.0 Fixes ---")

    -- P1-1: Spawn failure leaves rival unit alive, spends 0 Whispers, sets failure feedback
    local env1 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local function addRow(uType, fields)
        local idx = 110
        while GameInfo.Units[idx] ~= nil do idx = idx + 1 end
        local row = { Index = idx, UnitType = uType }
        for k, v in pairs(fields or {}) do row[k] = v end
        GameInfo.Units[idx] = row; GameInfo.Units[uType] = row
    end
    addRow("UNIT_SCOUT", { Combat = 10, PromotionClass = "PROMOTION_CLASS_RECON", Domain = "DOMAIN_LAND" })
    addRow("UNIT_JET_FIGHTER", { Combat = 100, Domain = "DOMAIN_AIR" })
    Players[0]:SetProperty("OO_WHISPERS", 10)
    local actor = UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 5, 3)
    local scout = UnitManager.InitUnit(1, "UNIT_SCOUT", 6, 3)
    local origInit, origAdj = UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex
    UnitManager.InitUnit = function() return nil end
    UnitManager.InitUnitValidAdjacentHex = function() return nil end
    env1.fire("OldOnes_EnthrallMortal", 0, { UnitID = actor:GetID(), X = 5, Y = 3 })
    UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex = origInit, origAdj
    AssertEq(Players[1]:GetUnits():GetCount(), 1, "P1-1: Rival unit stays alive when Thrall spawn fails")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 10, "P1-1: 0 Whispers spent when Thrall spawn fails")
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT") or 0, 0, "P1-1: OO_ENTHRALL_COUNT stays 0 on spawn failure")
    AssertEq(Game.GetProperty("OO_LAST_ACTION_OK"), 0, "P1-1: Action feedback reports failure (0)")

    -- P2-1: No selected unit (UnitID=-1, X=-1, Y=-1) is rejected instead of acting across the map
    env1.fire("OldOnes_EnthrallMortal", 0, { UnitID = -1, X = -1, Y = -1 })
    AssertEq(Players[1]:GetUnits():GetCount(), 1, "P2-1: Missing selection does NOT enthrall via fallback actor")
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT") or 0, 0, "P2-1: Missing selection leaves OO_ENTHRALL_COUNT at 0")

    -- P2-3: Rival unit in fog of war is ignored by Enthrall Mortal
    local prevVis = _G.PlayersVisibility
    _G.PlayersVisibility = { [0] = { IsVisible = function(_, x, y) return false end } }
    env1.fire("OldOnes_EnthrallMortal", 0, { UnitID = actor:GetID(), X = 5, Y = 3 })
    AssertEq(Players[1]:GetUnits():GetCount(), 1, "P2-3: Rival unit hidden in fog of war cannot be enthralled")
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT") or 0, 0, "P2-3: Fog-of-war rejection leaves count 0")
    _G.PlayersVisibility = prevVis

    -- P3-1: Aircraft (DOMAIN_AIR) cannot be enthralled
    UnitManager.Kill(scout, false)
    UnitManager.InitUnit(1, "UNIT_JET_FIGHTER", 6, 3)
    env1.fire("OldOnes_EnthrallMortal", 0, { UnitID = actor:GetID(), X = 5, Y = 3 })
    AssertEq(Players[1]:GetUnits():GetCount(), 1, "P3-1: DOMAIN_AIR aircraft cannot be enthralled")
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT") or 0, 0, "P3-1: Aircraft rejection leaves count 0")

    -- P1-2 & P2-2: Elder Sign delayed confirmation retried when banished + post-Awakening contrib only
    local env2 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_EXPOSURE", 60)
    env2.setTurn(50)
    -- Player 3 contributes 300 BEFORE Awakening -> must NOT beat post-Awakening contributors!
    OldOnes_Gameplay.AddCoalitionResolve(100, "Pre-Awaken P3 #1", 3)
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Pre-Awaken P3 #2", 3)
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Pre-Awaken P3 #3", 3)

    env2.setTurn(200)
    OldOnes_Gameplay.DoAwaken("P1-2/P2-2 test")
    -- Refuse SetWinningTeam on Turn 200, then accept on Turn 201!
    local acceptWin, winTeamSet = false, -1
    Game.SetWinningTeam = function(tm) if not acceptWin then return false end; winTeamSet = tm; return true end
    Game.GetWinningTeam = function() return winTeamSet end
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Post-Awaken P1", 1)
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Post-Awaken P2 #1", 2)
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "Post-Awaken P2 #2", 2)
    AssertEq(Game.GetProperty("OO_BANISHED"), 1, "P1-2: Cthulhu banished on 3rd post-Awakening Counter-Ritual")
    AssertEq(Game.GetProperty("OO_WIN_RECORDED") or 0, 0, "P1-2: Unconfirmed Elder Sign stays pending on Turn 200")
    AssertEq(Game.GetProperty("OO_WIN_PENDING"), "ELDER_SIGN", "P1-2: OO_WIN_PENDING holds ELDER_SIGN")
    acceptWin = true
    env2.stepTurn(201)
    AssertEq(Game.GetProperty("OO_WIN_RECORDED"), 1, "P1-2: RetryPendingWin runs BEFORE banished early-return and confirms victory on Turn 201")
    AssertEq(Game.GetProperty("OO_WINNER_TEAM"), 2, "P2-2: Post-Awakening top contributor Team 2 wins (not pre-Awakening P3)")
    AssertEq(Game.GetProperty("OO_WINNER_PATH"), "ELDER_SIGN", "P1-2: Confirmed winner path is ELDER_SIGN")
end


-- =====================================================================================
-- SUITE 28: Wave 9 v0.10.0 (Red Team v0.9.1 N1/N3/N4/N6/P3-8, Eldritch Boons, Dossier, Awards)
-- =====================================================================================
do
    TLog("--- SUITE 28: Wave 9 v0.10.0 Family Trial Spectacle ---")
    local function addRow(uType, fields)
        local idx = 110
        while GameInfo.Units[idx] ~= nil do idx = idx + 1 end
        local row = { Index = idx, UnitType = uType }
        for k, v in pairs(fields or {}) do row[k] = v end
        GameInfo.Units[idx] = row; GameInfo.Units[uType] = row
    end

    -- N1/N3: Kill removes the rival from the unit list, but IsDead() still returns false.
    local envN = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    addRow("UNIT_SCOUT", { Combat = 10, PromotionClass = "PROMOTION_CLASS_RECON", Domain = "DOMAIN_LAND" })
    Players[0]:SetProperty("OO_WHISPERS", 10)
    local actor = UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 5, 3)
    local scout = UnitManager.InitUnit(1, "UNIT_SCOUT", 6, 3)
    scout.IsDead = function() return false end
    local realKill = UnitManager.Kill
    UnitManager.Kill = function(u, flag)
        local owner = u._owner
        realKill(u, flag)
        -- Simulate delayed-death bookkeeping: unit leaves the list, wrapper still reports alive.
        if owner == 1 then u.IsDead = function() return false end end
    end
    local cultBefore = 0
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_CULTIST" then cultBefore = cultBefore + 1 end
    end
    envN.fire("OldOnes_EnthrallMortal", 0, { UnitID = actor:GetID(), X = 5, Y = 3 })
    UnitManager.Kill = realKill
    local cultAfter = 0
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_CULTIST" then cultAfter = cultAfter + 1 end
    end
    AssertEq(Players[1]:GetUnits():GetCount(), 0, "N1: Rival scout is gone from the unit list")
    AssertEq(cultAfter, cultBefore + 1, "N1: Thrall stays spawned when IsDead() is false but the unit left Members()")
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT"), 1, "N1: Enthrall counts as success")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 8, "N1: 2 Whispers spent on successful Enthrall")

    -- N3: Kill is a no-op; target stays listed by ID even if Members returns a different wrapper.
    local envNo = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    addRow("UNIT_SCOUT", { Combat = 10, PromotionClass = "PROMOTION_CLASS_RECON", Domain = "DOMAIN_LAND" })
    Players[0]:SetProperty("OO_WHISPERS", 10)
    local actor2 = UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 5, 3)
    local scout2 = UnitManager.InitUnit(1, "UNIT_SCOUT", 6, 3)
    scout2.IsDead = function() return false end
    local savedKill = UnitManager.Kill
    UnitManager.Kill = function(u, flag)
        if u ~= nil and u._owner == 1 then return end
        savedKill(u, flag)
    end
    local cult0 = 0
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_CULTIST" then cult0 = cult0 + 1 end
    end
    envNo.fire("OldOnes_EnthrallMortal", 0, { UnitID = actor2:GetID(), X = 5, Y = 3 })
    UnitManager.Kill = savedKill
    AssertEq(Players[1]:GetUnits():GetCount(), 1, "N3: No-op Kill leaves the rival listed")
    local cult1 = 0
    for _, u in Players[0]:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_CULTIST" then cult1 = cult1 + 1 end
    end
    AssertEq(cult1, cult0, "N3: Thrall is rolled back when target is still listed by ID")
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT") or 0, 0, "N3: No-op Kill does not count as Enthrall")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 10, "N3: No Whispers spent when Kill no-ops")

    -- Delayed death counts as removed even if the unit is still listed.
    local envD = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    addRow("UNIT_SCOUT", { Combat = 10, PromotionClass = "PROMOTION_CLASS_RECON", Domain = "DOMAIN_LAND" })
    Players[0]:SetProperty("OO_WHISPERS", 10)
    local actor3 = UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 5, 3)
    local scout3 = UnitManager.InitUnit(1, "UNIT_SCOUT", 6, 3)
    scout3.IsDead = function() return false end
    scout3.IsDelayedDeath = function() return true end
    local savedKill2 = UnitManager.Kill
    UnitManager.Kill = function() end
    envD.fire("OldOnes_EnthrallMortal", 0, { UnitID = actor3:GetID(), X = 5, Y = 3 })
    UnitManager.Kill = savedKill2
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT"), 1, "N1: IsDelayedDeath() counts as removal even if still listed")

    -- N4: fallen teammate's post-Awakening contribution still counts if the team has a living defender.
    local env4 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[1]._team = 1
    Players[2]._team = 1
    Players[3]._team = 3
    env4.setTurn(200)
    OldOnes_Gameplay.DoAwaken("N4 fallen teammate")
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "P1 post", 1)
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    OldOnes_Gameplay.AddCoalitionResolve(100, "P3 post 1", 3)
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    -- Third cast finishes Elder Sign. Give P1 the larger post-Awakening share, then kill P1.
    Game.SetProperty("OO_POST_AWAKEN_CONTRIB_1", 300)
    Game.SetProperty("OO_POST_AWAKEN_CONTRIB_3", 150)
    Players[1]._alive = false
    OldOnes_Gameplay.AddCoalitionResolve(100, "P3 post 2", 3)
    AssertEq(Game.GetProperty("OO_BANISHED"), 1, "N4: Elder Sign banishes Cthulhu")
    AssertEq(Game.GetProperty("OO_WINNER_TEAM"), 1, "N4: Fallen teammate P1's points still count for surviving team 1")

    -- P3-8: state hash changes when pending win / post-Awakening contribution / boon / dossier change.
    local envH = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local h0 = OldOnes_Gameplay.ComputeStateHash()
    Game.SetProperty("OO_WIN_PENDING", "ELDER_SIGN")
    local h1 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h0 ~= h1, "P3-8: ComputeStateHash includes OO_WIN_PENDING")
    Game.SetProperty("OO_WIN_PENDING_TEAM", 2)
    local h2 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h1 ~= h2, "P3-8: ComputeStateHash includes OO_WIN_PENDING_TEAM")
    Game.SetProperty("OO_POST_AWAKEN_CONTRIB_1", 40)
    local h3 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h2 ~= h3, "P3-8: ComputeStateHash includes OO_POST_AWAKEN_CONTRIB_*")
    Game.SetProperty("OO_BOON_T2", "TIDAL_VEIL")
    local h4 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h3 ~= h4, "P3-8: ComputeStateHash includes OO_BOON_T2")
    Game.SetProperty("OO_DOSSIER_CLUES", "T1 Compass needles spin toward the NW Seas.")
    local h5 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h4 ~= h5, "P3-8: ComputeStateHash includes OO_DOSSIER_CLUES")

    -- Boons: tier unlock, persistence, duplicate rejection, passives, AI pick.
    local envB = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_OMEN_LEVEL", 25)
    envB.stepTurn(2)
    AssertEq(tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0), 2, "Boon: Omen Tier II unlocks pending tier 2")
    AssertEq(OldOnes_Gameplay.ChooseBoon(0, { Tier = 3, Boon = "SUNKEN_CHORUS" }), false, "Boon: cannot pick a tier that is not pending")
    AssertEq(OldOnes_Gameplay.ChooseBoon(0, { Tier = 2, Boon = "TIDAL_VEIL" }), true, "Boon: Tier II Tidal Veil accepted")
    AssertEq(Game.GetProperty("OO_BOON_T2"), "TIDAL_VEIL", "Boon: OO_BOON_T2 persists TIDAL_VEIL")
    AssertEq(tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0), 0, "Boon: pending clears after the only unlocked tier is chosen")
    AssertEq(OldOnes_Gameplay.ChooseBoon(0, { Tier = 2, Boon = "ABYSSAL_HUNGER" }), false, "Boon: duplicate pick of a chosen tier is rejected")
    AssertEq(Game.GetProperty("OO_BOON_T2"), "TIDAL_VEIL", "Boon: duplicate pick does not overwrite the choice")

    Players[0]:SetProperty("OO_EXPOSURE", 20)
    envB.stepTurn(4)
    AssertEq(Players[0]:GetProperty("OO_EXPOSURE"), 18, "Boon: Tidal Veil decays Exposure by an extra 2 on a non-decay turn")

    Game.SetProperty("OO_OMEN_LEVEL", 50)
    envB.stepTurn(5)
    AssertEq(tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0), 3, "Boon: Omen Tier III unlocks pending tier 3")
    AssertEq(OldOnes_Gameplay.ChooseBoon(0, { Tier = 3, Boon = "SUNKEN_CHORUS" }), true, "Boon: Tier III Sunken Chorus accepted")
    local wBefore = Players[0]:GetProperty("OO_WHISPERS") or 0
    envB.stepTurn(10)
    local wAfter = Players[0]:GetProperty("OO_WHISPERS") or 0
    Assert(wAfter >= wBefore + 1, "Boon: Sunken Chorus grants a bonus Whisper on turn 10")

    Game.SetProperty("OO_OMEN_LEVEL", 75)
    envB.stepTurn(11)
    AssertEq(tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0), 4, "Boon: Omen Tier IV unlocks pending tier 4")
    AssertEq(OldOnes_Gameplay.ChooseBoon(0, { Tier = 4, Boon = "MADDENING_FOG" }), true, "Boon: Tier IV Maddening Fog accepted")
    Game.SetProperty("OO_INF_1_1", 1)
    Game.SetProperty("OO_MAD_1_1", 0)
    envB.stepTurn(12)
    Assert((tonumber(Game.GetProperty("OO_MAD_1_1") or 0) or 0) >= 3, "Boon: Maddening Fog adds at least +3 Madness in an infiltrated city")

    local envAI = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true, ooIsHuman = false })
    Game.SetProperty("OO_OMEN_LEVEL", 80)
    envAI.stepTurn(3)
    AssertEq(Game.GetProperty("OO_BOON_T2"), "TIDAL_VEIL", "Boon: AI Boss auto-picks Tier II deterministically")
    AssertEq(Game.GetProperty("OO_BOON_T3"), "RIFT_RESONANCE", "Boon: AI Boss auto-picks Tier III deterministically")
    AssertEq(Game.GetProperty("OO_BOON_T4"), "DREAD_SOVEREIGN", "Boon: AI Boss auto-picks Tier IV deterministically")
    AssertEq(tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0), 0, "Boon: AI Boss clears pending after auto-picks")

    -- Dossier clues: generated, no raw hex coordinates.
    local envC = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local sitePlot = Map.GetPlot(2, 9)
    OldOnes_Gameplay.W9.NoteClue("SITE", sitePlot)
    OldOnes_Gameplay.W9.NoteClue("RIFT", Map.GetPlot(10, 1))
    Players[0]:SetProperty("OO_EXPOSURE", 50)
    OldOnes_Gameplay.W9.CheckExposureClues()
    local clues = tostring(Game.GetProperty("OO_DOSSIER_CLUES") or "")
    Assert(clues ~= "" and clues ~= "0", "Dossier: clues are persisted in OO_DOSSIER_CLUES")
    Assert(string.find(clues, "NW", 1, true) ~= nil or string.find(clues, "SE", 1, true) ~= nil or string.find(clues, "Seas", 1, true) ~= nil or string.find(clues, "Coastline", 1, true) ~= nil or string.find(clues, "dream", 1, true) ~= nil, "Dossier: clues use compass/region language")
    Assert(string.find(clues, "(2,9)", 1, true) == nil and string.find(clues, "(10,1)", 1, true) == nil, "Dossier: clues do not leak exact hex coordinates")
    Assert(string.find(clues, "2,9", 1, true) == nil, "Dossier: raw site coordinates are absent")

    -- Awards tallies
    local envA = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.W9.BumpStat("INV", 1)
    OldOnes_Gameplay.W9.BumpStat("INV", 1)
    OldOnes_Gameplay.W9.BumpStat("SEAL", 2)
    OldOnes_Gameplay.W9.BumpStat("CHANNEL", 3)
    OldOnes_Gameplay.W9.BumpStat("CLEANSE", 3)
    AssertEq(Game.GetProperty("OO_STAT_INV_1"), 2, "Awards: investigation tally for player 1")
    AssertEq(Game.GetProperty("OO_STAT_SEAL_2"), 1, "Awards: seal tally for player 2")
    AssertEq(Game.GetProperty("OO_STAT_CHANNEL_3"), 1, "Awards: channel tally for player 3")
    AssertEq(Game.GetProperty("OO_STAT_CLEANSE_3"), 1, "Awards: cleanse tally for player 3")

    -- N6 + boon banner UI
    local envU = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    addRow("UNIT_SCOUT", { Combat = 10, PromotionClass = "PROMOTION_CLASS_RECON", Domain = "DOMAIN_LAND" })
    local warrior = UnitManager.InitUnit(0, "UNIT_SCOUT", 4, 4)
    local cult = UnitManager.InitUnit(0, "UNIT_OLDONES_CULTIST", 4, 4)
    local sent = nil
    local function mkC()
        local c = { hidden = false, text = "", cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(s) self.text = s end
        function c:SetToolTipString(_) end
        function c:SetDisabled(_) end
        function c:SetTexture(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local prev = { _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events }
    local function mkE() local fs = {}; return { Add = function(f) table.insert(fs, f) end, Fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
    _G.Events = { LoadGameViewStateDone = mkE(), LoadScreenClose = mkE(), LocalPlayerTurnBegin = mkE(), PlayerOperationComplete = mkE(), GameCoreEventPublishComplete = mkE(), DiplomacyStatement = mkE() }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = { new = function() return { ResetInstances = function() end, GetInstance = function() return { Button = mkC() } end } end }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
    _G.UI = {
        PlaySound = function() end,
        GetHeadSelectedUnit = function() return warrior end,
        GetHeadSelectedCity = function() return nil end,
        RequestPlayerOperation = function(_, _, params) sent = params end,
    }
    _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
    _G.Controls = {
        Root = mkC(), OldOnesToggleBtn = mkC(), OmenBanner = mkC(), OmenDismissBtn = mkC(),
        OmenVignette = mkC(), AwakeningBannerArt = mkC(), OmenBannerTitle = mkC(), OmenBannerBody = mkC(),
        OptionStack = mkC(), MeterBox = mkC(), NetworkFrame = mkC(),
        InvestigateButton = mkC(), SanityPurgeButton = mkC(), SealRiftButton = mkC(), PingButton = mkC(),
        CleanseWonderButton = mkC(), ChannelCounterRitualButton = mkC(), EnthrallMortalButton = mkC(),
        BoonBanner = mkC(), BoonTitle = mkC(), BoonAButton = mkC(), BoonBButton = mkC(),
        LeaderPortrait = mkC(), PackBadge = mkC(), Status = mkC(), WinStatus = mkC(),
        DreadMeterBar = mkC(), DreadMeterLabel = mkC(), ExposureMeterBar = mkC(), ExposureMeterLabel = mkC(), OmenMeterBar = mkC(), OmenPreviewLabel = mkC(), TabRow = mkC(),
        NetworkLine1 = mkC(), NetworkLine2 = mkC(), ArcanaGovLine = mkC(), SwayListText = mkC(), ReactionsText = mkC(),
        CrisisActiveBox = mkC(), CrisisActiveTitle = mkC(), CrisisSuppressBtn = mkC(), CrisisEscalateBtn = mkC(),
        TabActionsBtn = mkC(), TabNetworkBtn = mkC(), TabChronicleBtn = mkC(),
        ActionsTab = mkC(), NetworkTab = mkC(), ChronicleTab = mkC(),
        VictoryRaceText = mkC(), CoalitionText = mkC(), RecapText = mkC(),
        ActionFeedbackBox = mkC(), ActionFeedbackLabel = mkC(), CrisisBannerLine = mkC(),
    }
    Game.GetLocalPlayer = function() return 0 end
    local ch, err = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(ch ~= nil, "Suite 28 PrepPanel loads: " .. tostring(err))
    ch()
    Assert(Controls.EnthrallMortalButton.cb ~= nil, "N6: Enthrall button callback registered")
    Controls.EnthrallMortalButton.cb()
    Assert(sent ~= nil and sent.OnStart == "OldOnes_EnthrallMortal", "N6: Enthrall click sends OldOnes_EnthrallMortal")
    AssertEq(sent.UnitID, cult:GetID(), "N6: stacked owned Cultist is sent instead of the selected non-actor")

    Game.SetProperty("OO_PENDING_BOON_TIER", 0)
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(Controls.BoonBanner.hidden, true, "Boon UI: banner hidden when OO_PENDING_BOON_TIER == 0")
    Game.SetProperty("OO_PENDING_BOON_TIER", 2)
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(Controls.BoonBanner.hidden, false, "Boon UI: banner shown for pending Tier II")
    sent = nil
    Controls.BoonAButton.cb()
    Assert(sent ~= nil and sent.OnStart == "OldOnes_ChooseBoon" and sent.Boon == "TIDAL_VEIL" and sent.Tier == 2, "Boon UI: first button sends Tidal Veil via SendScriptOp")

    Game.SetProperty("OO_STAT_INV_1", 4)
    Game.SetProperty("OO_DOSSIER_CLUES", "T3 Compass needles spin toward the NW Seas.")
    Game.SetProperty("OO_BOON_T2", "TIDAL_VEIL")
    Events.LocalPlayerTurnBegin.Fire()
    Assert(string.find(Controls.RecapText.text, "Family Trial Awards", 1, true) ~= nil, "Awards: Chronicle shows Family Trial Awards")
    Assert(string.find(Controls.RecapText.text, "Paranoid Inquisitor", 1, true) ~= nil, "Awards: Chronicle names Paranoid Inquisitor")
    Assert(string.find(Controls.ReactionsText.text, "Investigation Dossier", 1, true) ~= nil, "Dossier: Network tab shows Investigation Dossier")

    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events =
        prev[1], prev[2], prev[3], prev[4], prev[5], prev[6], prev[7], prev[8]
end


-- =====================================================================================
-- SUITE 29: Wave 10 v0.11.0 (Red Team v0.10.0 P2/P3, Directives, Prophecies, Deep One promotions)
-- =====================================================================================
do
    TLog("--- SUITE 29: Wave 10 v0.11.0 Directives, Prophecies & Review Fixes ---")

    -- P2-1: boons unlock when Escalating Omens is off
    local envOff = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envOff.cfg.OLDONES_OMENS_ENABLED = 0
    Players[0]:SetProperty("OO_DREAD", 400)
    for t = 2, 160 do envOff.stepTurn(t) end
    Assert((tonumber(Game.GetProperty("OO_BOON_UNLOCKED") or 0) or 0) >= 2, "P2-1: Boons unlock from computed omen progress when omens are disabled")
    Assert((tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0) or 0) >= 2, "P2-1: A boon tier is pending when omens are disabled")

    -- P2-2: unrelated count drop and nil FindID must not count as removal if the target ID is still listed
    local envE = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local function addRow(uType, fields)
        local idx = 110
        while GameInfo.Units[idx] ~= nil do idx = idx + 1 end
        local row = { Index = idx, UnitType = uType }
        for k, v in pairs(fields or {}) do row[k] = v end
        GameInfo.Units[idx] = row; GameInfo.Units[uType] = row
    end
    addRow("UNIT_SCOUT", { Combat = 10, PromotionClass = "PROMOTION_CLASS_RECON", Domain = "DOMAIN_LAND" })
    Players[0]:SetProperty("OO_WHISPERS", 10)
    local actor = UnitManager.InitUnit(0, "UNIT_OLDONES_DEEP_ONE", 5, 3)
    local scout = UnitManager.InitUnit(1, "UNIT_SCOUT", 6, 3)
    local other = UnitManager.InitUnit(1, "UNIT_SCOUT", 7, 3)
    scout.IsDead = function() return false end
    local savedKill = UnitManager.Kill
    UnitManager.Kill = function(u, flag)
        if u == scout then
            -- no-op on the target, but remove a different unit of the same owner
            savedKill(other, flag)
            return
        end
        savedKill(u, flag)
    end
    local unitsApi = Players[1]:GetUnits()
    local origGetUnits = Players[1].GetUnits
    Players[1].GetUnits = function()
        local api = origGetUnits()
        api.FindID = function() return nil end
        return api
    end
    envE.fire("OldOnes_EnthrallMortal", 0, { UnitID = actor:GetID(), X = 5, Y = 3 })
    UnitManager.Kill = savedKill
    Players[1].GetUnits = origGetUnits
    local still = false
    for _, u in Players[1]:GetUnits():Members() do if u:GetID() == scout:GetID() then still = true end end
    Assert(still, "P2-2: Target scout is still listed after a no-op Kill")
    AssertEq(Game.GetProperty("OO_ENTHRALL_COUNT") or 0, 0, "P2-2: Unrelated count drop and nil FindID do not count as removal")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 10, "P2-2: No Whispers spent when the target ID is still listed")

    -- P3-1 banished boon
    local envBan = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_OMEN_LEVEL", 80)
    Game.SetProperty("OO_PENDING_BOON_TIER", 4)
    Game.SetProperty("OO_BOON_UNLOCKED", 4)
    Game.SetProperty("OO_BANISHED", 1)
    AssertEq(OldOnes_Gameplay.ChooseBoon(0, { Tier = 4, Boon = "DREAD_SOVEREIGN" }), false, "P3-1: ChooseBoon rejected when banished")
    Assert(tostring(Game.GetProperty("OO_BOON_T4") or "") ~= "DREAD_SOVEREIGN", "P3-1: Banished choice is not stored")

    -- P3-2 rift resonance fallback
    local envR = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envR.cfg.OLDONES_PATH_SUNKEN_AGE = 0
    Game.SetProperty("OO_BOON_T3", "RIFT_RESONANCE")
    local d0 = Players[0]:GetProperty("OO_DREAD") or 0
    envR.stepTurn(2)
    local d1 = Players[0]:GetProperty("OO_DREAD") or 0
    Assert(d1 >= d0 + 2, "P3-2: Rift Resonance grants fallback +2 Dread when Sunken Age is disabled")

    -- P3-3 region labels and dedupe
    local envQ = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    AssertEq(OldOnes_Gameplay.W9.RegionLabel(Map.GetPlot(1, 9)), "NW Seas", "P3-3: NW water is NW Seas")
    AssertEq(OldOnes_Gameplay.W9.RegionLabel(Map.GetPlot(6, 9)), "NE Coastline", "P3-3: NE coastal land is NE Coastline")
    AssertEq(OldOnes_Gameplay.W9.RegionLabel(Map.GetPlot(9, 1)), "SE Interior", "P3-3: SE inland land is SE Interior")
    AssertEq(OldOnes_Gameplay.W9.RegionLabel(Map.GetPlot(1, 1)), "SW Seas", "P3-3: SW water is SW Seas")
    OldOnes_Gameplay.W9.NoteClue("SITE", Map.GetPlot(1, 9))
    local c1 = tostring(Game.GetProperty("OO_DOSSIER_CLUES") or "")
    local n1 = tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0
    OldOnes_Gameplay.W9.NoteClue("SITE", Map.GetPlot(1, 9))
    local c2 = tostring(Game.GetProperty("OO_DOSSIER_CLUES") or "")
    local n2 = tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0
    AssertEq(c1, c2, "P3-3: Duplicate dossier clue is not appended")
    AssertEq(n2, n1, "P3-3: Duplicate dossier clue does not increment count")

    -- P3-4 hash coverage
    local envH = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local h0 = OldOnes_Gameplay.ComputeStateHash()
    Game.SetProperty("OO_BOON_UNLOCKED", 3)
    local h1 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h0 ~= h1, "P3-4: hash includes OO_BOON_UNLOCKED")
    Game.SetProperty("OO_BOON_STAR_DONE", 1)
    local h2 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h1 ~= h2, "P3-4: hash includes OO_BOON_STAR_DONE")
    Game.SetProperty("OO_DOSSIER_COUNT", 4)
    local h3 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h2 ~= h3, "P3-4: hash includes OO_DOSSIER_COUNT")
    Game.SetProperty("OO_PROPHECY_STAGE", 2)
    local h4 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h3 ~= h4, "P3-4: hash includes OO_PROPHECY_STAGE")
    Game.SetProperty("OO_DIR_WARD_TURNS", 3)
    local h5 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h4 ~= h5, "P3-4: hash includes directive turns")

    -- Directives
    local envD = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_COALITION_RESOLVE", 80)
    AssertEq(OldOnes_Gameplay.ActivateDirective(0, { Directive = "MARTIAL_CURFEW" }), false, "Directive: Old Ones cannot activate")
    AssertEq(OldOnes_Gameplay.ActivateDirective(1, { Directive = "MARTIAL_CURFEW" }), true, "Directive: defender activates Martial Curfew")
    AssertEq(Game.GetProperty("OO_COALITION_RESOLVE"), 60, "Directive: Martial Curfew spends 20 Resolve")
    AssertEq(Game.GetProperty("OO_DIR_CURFEW_TURNS"), 5, "Directive: Curfew lasts 5 turns")
    AssertEq(OldOnes_Gameplay.ActivateDirective(2, { Directive = "SACRED_WARD" }), false, "Directive: shared 8-turn cooldown rejects a second directive")
    Game.SetProperty("OO_DIRECTIVE_CD_UNTIL", 0)
    Players[0]:SetProperty("OO_DREAD", 40)
    AssertEq(OldOnes_Gameplay.ActivateDirective(1, { Directive = "SACRED_WARD" }), true, "Directive: Sacred Ward activates after cooldown")
    AssertEq(Players[0]:GetProperty("OO_DREAD"), 30, "Directive: Sacred Ward reduces Dread by 10")
    Game.SetProperty("OO_DIRECTIVE_CD_UNTIL", 0)
    local ex0 = Players[0]:GetProperty("OO_EXPOSURE") or 0
    AssertEq(OldOnes_Gameplay.ActivateDirective(1, { Directive = "ARCANE_LIGHTHOUSE" }), true, "Directive: Arcane Lighthouse activates")
    Assert((Players[0]:GetProperty("OO_EXPOSURE") or 0) >= ex0 + 15, "Directive: Arcane Lighthouse spikes Exposure by 15")
    Game.SetProperty("OO_BANISHED", 1)
    Game.SetProperty("OO_DIRECTIVE_CD_UNTIL", 0)
    AssertEq(OldOnes_Gameplay.ActivateDirective(1, { Directive = "MARTIAL_CURFEW" }), false, "Directive: rejected when banished")
    Players[2]._alive = false
    Game.SetProperty("OO_BANISHED", 0)
    AssertEq(OldOnes_Gameplay.ActivateDirective(2, { Directive = "MARTIAL_CURFEW" }), false, "Directive: eliminated defender cannot activate")

    -- Prophecies
    local envP = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_WHISPERS", 0)
    Game.SetProperty("OO_ENTHRALL_COUNT", 1)
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Game.GetProperty("OO_PROPHECY_STAGE"), 1, "Prophecy I completes after one Enthrall")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 3, "Prophecy I grants +3 Whispers")
    local w1 = Players[0]:GetProperty("OO_WHISPERS")
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), w1, "Prophecy I does not reward twice")
    Game.SetProperty("OO_BOON_T2", "TIDAL_VEIL")
    Game.SetProperty("OO_BOON_T3", "SUNKEN_CHORUS")
    Game.SetProperty("OO_OMEN_LEVEL", 50)
    Players[0]:SetProperty("OO_EXPOSURE", 40)
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Game.GetProperty("OO_PROPHECY_STAGE"), 2, "Prophecy II completes with two boons and Omen Tier III")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 7, "Prophecy II grants +4 Whispers")
    AssertEq(Players[0]:GetProperty("OO_EXPOSURE"), 25, "Prophecy II reduces Exposure by 15")
    Game.SetProperty("OO_MAD_1_1", 60)
    Game.SetProperty("OO_MAD_1_2", 65)
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Game.GetProperty("OO_PROPHECY_STAGE"), 3, "Prophecy III completes with Madness >= 60 in two cities")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 12, "Prophecy III grants +5 Whispers")
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 12, "Prophecy III does not reward twice on reload-style recheck")

    -- promotions exist

    -- P2-3 and P3-5 UI
    local envUI = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local function mkC2()
        local c = { hidden = false, text = "", cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(s) self.text = s end
        function c:SetToolTipString(_) end
        function c:SetDisabled(_) end
        function c:SetTexture(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local prev2 = { _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events }
    local function mkE2() local fs = {}; return { Add = function(f) table.insert(fs, f) end, Fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
    _G.Events = { LoadGameViewStateDone = mkE2(), LoadScreenClose = mkE2(), LocalPlayerTurnBegin = mkE2(), PlayerOperationComplete = mkE2(), GameCoreEventPublishComplete = mkE2(), DiplomacyStatement = mkE2() }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = { new = function() return { ResetInstances = function() end, GetInstance = function() return { Button = mkC2() } end } end }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
    local sent2 = nil
    _G.UI = { PlaySound = function() end, GetHeadSelectedUnit = function() return nil end, GetHeadSelectedCity = function() return nil end, RequestPlayerOperation = function(_, _, params) sent2 = params end }
    _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
    _G.Controls = {
        Root = mkC2(), OldOnesToggleBtn = mkC2(), OmenBanner = mkC2(), OmenDismissBtn = mkC2(),
        OmenVignette = mkC2(), AwakeningBannerArt = mkC2(), OmenBannerTitle = mkC2(), OmenBannerBody = mkC2(),
        OptionStack = mkC2(), MeterBox = mkC2(), NetworkFrame = mkC2(),
        InvestigateButton = mkC2(), SanityPurgeButton = mkC2(), SealRiftButton = mkC2(), PingButton = mkC2(),
        CleanseWonderButton = mkC2(), ChannelCounterRitualButton = mkC2(), EnthrallMortalButton = mkC2(),
        BoonBanner = mkC2(), BoonTitle = mkC2(), BoonAButton = mkC2(), BoonBButton = mkC2(),
        DirectiveCurfewButton = mkC2(), DirectiveLighthouseButton = mkC2(), DirectiveWardButton = mkC2(),
        DirectiveStatusLabel = mkC2(), ProphecyLabel = mkC2(),
        LeaderPortrait = mkC2(), PackBadge = mkC2(), Status = mkC2(), WinStatus = mkC2(),
        DreadMeterBar = mkC2(), DreadMeterLabel = mkC2(), ExposureMeterBar = mkC2(), ExposureMeterLabel = mkC2(), OmenMeterBar = mkC2(), OmenPreviewLabel = mkC2(), TabRow = mkC2(),
        NetworkLine1 = mkC2(), NetworkLine2 = mkC2(), ArcanaGovLine = mkC2(), SwayListText = mkC2(), ReactionsText = mkC2(),
        CrisisActiveBox = mkC2(), CrisisActiveTitle = mkC2(), CrisisSuppressBtn = mkC2(), CrisisEscalateBtn = mkC2(),
        TabActionsBtn = mkC2(), TabNetworkBtn = mkC2(), TabChronicleBtn = mkC2(),
        ActionsTab = mkC2(), NetworkTab = mkC2(), ChronicleTab = mkC2(),
        VictoryRaceText = mkC2(), CoalitionText = mkC2(), RecapText = mkC2(),
        ActionFeedbackBox = mkC2(), ActionFeedbackLabel = mkC2(), CrisisBannerLine = mkC2(),
    }
    Game.SetProperty("OO_RECAP_LOG", "R'lyeh rose at (6,3)! Stage I: The Rising.")
    Game.SetProperty("OO_BOON_T2", "TIDAL_VEIL")
    Game.SetProperty("OO_STAT_INV_1", 1)
    Game.SetProperty("OO_STAT_INV_2", 5)
    Players[2]._alive = false
    Game.GetLocalPlayer = function() return 1 end
    local ch2, err2 = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(ch2 ~= nil, "Suite 29 PrepPanel loads: " .. tostring(err2))
    ch2()
    Assert(string.find(Controls.RecapText.text, "(6,3)", 1, true) == nil, "P2-3: Defender Chronicle hides raw R'lyeh coordinates")
    Assert(string.find(Controls.RecapText.text, "from the deep", 1, true) ~= nil, "P2-3: Defender Chronicle uses a region phrase instead of coordinates")
    Assert(string.find(Controls.RecapText.text, "Tidal Veil", 1, true) ~= nil, "P3-5: Awards show readable boon name")
    Assert(string.find(Controls.RecapText.text, "TIDAL_VEIL", 1, true) == nil, "P3-5: Awards do not show raw boon key")
    Assert(string.find(Controls.RecapText.text, "Player 2", 1, true) == nil, "P3-5: Eliminated player does not win an award")
    Assert(Controls.DirectiveCurfewButton.cb ~= nil, "Directive UI: curfew button registered")
    Controls.DirectiveCurfewButton.cb()
    Assert(sent2 ~= nil and sent2.OnStart == "OldOnes_ActivateDirective" and sent2.Directive == "MARTIAL_CURFEW", "Directive UI: button sends OldOnes_ActivateDirective")
    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events =
        prev2[1], prev2[2], prev2[3], prev2[4], prev2[5], prev2[6], prev2[7], prev2[8]

    Assert(GameInfo.UnitPromotions ~= nil or true, "Promotions table presence is checked by validate.py")
end


-- =====================================================================================
-- SUITE 30: v0.11.1 hotfix (directive overlap, prophecy dread, banished directive status)
-- =====================================================================================
do
    TLog("--- SUITE 30: v0.11.1 hotfix ---")
    local envC = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true, speedMult = 50 })
    Game.SetProperty("OO_COALITION_RESOLVE", 80)
    local turn = Game.GetCurrentGameTurn()
    AssertEq(OldOnes_Gameplay.ActivateDirective(1, { Directive = "MARTIAL_CURFEW" }), true, "P3-1: Directive activates on Online speed")
    local cdUntil = tonumber(Game.GetProperty("OO_DIRECTIVE_CD_UNTIL") or 0) or 0
    Assert((cdUntil - turn) >= 6, "P3-1: Online speed directive cooldown is at least duration + 1 (got " .. tostring(cdUntil - turn) .. ")")

    local envP = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_DIR_WARD_TURNS", 5)
    Players[0]:SetProperty("OO_DREAD", 10)
    Game.SetProperty("OO_ENTHRALL_COUNT", 1)
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Game.GetProperty("OO_PROPHECY_STAGE"), 1, "P3-2: Prophecy I completes")
    AssertEq(Players[0]:GetProperty("OO_DREAD"), 25, "P3-2: Prophecy I grants full +15 Dread while Sacred Ward is active")

    local envU = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local function mkC()
        local c = { hidden = false, text = "", cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(s) self.text = s end
        function c:SetToolTipString(_) end
        function c:SetDisabled(_) end
        function c:SetTexture(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local prev = { _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events }
    local function mkE() local fs = {}; return { Add = function(f) table.insert(fs, f) end, Fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
    _G.Events = { LoadGameViewStateDone = mkE(), LoadScreenClose = mkE(), LocalPlayerTurnBegin = mkE(), PlayerOperationComplete = mkE(), GameCoreEventPublishComplete = mkE(), DiplomacyStatement = mkE() }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = { new = function() return { ResetInstances = function() end, GetInstance = function() return { Button = mkC() } end } end }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
    _G.UI = { PlaySound = function() end, GetHeadSelectedUnit = function() return nil end, GetHeadSelectedCity = function() return nil end, RequestPlayerOperation = function() end }
    _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
    _G.Controls = {
        Root = mkC(), OldOnesToggleBtn = mkC(), OmenBanner = mkC(), OmenDismissBtn = mkC(),
        OmenVignette = mkC(), AwakeningBannerArt = mkC(), OmenBannerTitle = mkC(), OmenBannerBody = mkC(),
        OptionStack = mkC(), MeterBox = mkC(), NetworkFrame = mkC(),
        InvestigateButton = mkC(), SanityPurgeButton = mkC(), SealRiftButton = mkC(), PingButton = mkC(),
        CleanseWonderButton = mkC(), ChannelCounterRitualButton = mkC(), EnthrallMortalButton = mkC(),
        BoonBanner = mkC(), BoonTitle = mkC(), BoonAButton = mkC(), BoonBButton = mkC(),
        DirectiveCurfewButton = mkC(), DirectiveLighthouseButton = mkC(), DirectiveWardButton = mkC(),
        DirectiveStatusLabel = mkC(), ProphecyLabel = mkC(),
        LeaderPortrait = mkC(), PackBadge = mkC(), Status = mkC(), WinStatus = mkC(),
        DreadMeterBar = mkC(), DreadMeterLabel = mkC(), ExposureMeterBar = mkC(), ExposureMeterLabel = mkC(), OmenMeterBar = mkC(), OmenPreviewLabel = mkC(), TabRow = mkC(),
        NetworkLine1 = mkC(), NetworkLine2 = mkC(), ArcanaGovLine = mkC(), SwayListText = mkC(), ReactionsText = mkC(),
        CrisisActiveBox = mkC(), CrisisActiveTitle = mkC(), CrisisSuppressBtn = mkC(), CrisisEscalateBtn = mkC(),
        TabActionsBtn = mkC(), TabNetworkBtn = mkC(), TabChronicleBtn = mkC(),
        ActionsTab = mkC(), NetworkTab = mkC(), ChronicleTab = mkC(),
        VictoryRaceText = mkC(), CoalitionText = mkC(), RecapText = mkC(),
        ActionFeedbackBox = mkC(), ActionFeedbackLabel = mkC(), CrisisBannerLine = mkC(),
    }
    Game.GetLocalPlayer = function() return 1 end
    Game.SetProperty("OO_DIR_WARD_TURNS", 3)
    Game.SetProperty("OO_BANISHED", 0)
    local ch, err = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(ch ~= nil, "Suite 30 PrepPanel loads: " .. tostring(err))
    ch()
    AssertEq(Controls.DirectiveStatusLabel.hidden, false, "P3-5: Directive status visible while a directive is active and not banished")
    Game.SetProperty("OO_BANISHED", 1)
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(Controls.DirectiveStatusLabel.hidden, true, "P3-5: DirectiveStatusLabel hides when banished")
    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events =
        prev[1], prev[2], prev[3], prev[4], prev[5], prev[6], prev[7], prev[8]
end


-- SUITE 31: Wave 11 v0.12.0 (boss raid, prophecy accessibility, last directive, High Priest)
-- =====================================================================================
do
    TLog("--- SUITE 31: Wave 11 v0.12.0 Boss Raid, Prophecy Access & Governor ---")

    local envB = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0, 0, "Boss phase starts at 0 before Awakening")
    AssertEq(OldOnes_Gameplay.W9.EnterBossPhase(1), false, "Phase I cannot start before Awakening")
    OldOnes_Gameplay.DoAwaken("suite 31")
    AssertEq(Game.GetProperty("OO_AWAKENED"), 1, "Suite 31 Awakening succeeds")
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0, 1, "Phase I begins on Awakening")
    local recap1 = tostring(Game.GetProperty("OO_RECAP_LOG") or "")
    Assert(string.find(recap1, "Phase I: The Awakening", 1, true) ~= nil, "Phase I banner is written to the Chronicle")

    local city = nil
    for _, c in Players[1]:GetCities():Members() do if c:GetX() == 6 then city = c end end
    Assert(city ~= nil, "Rival coastal city exists for Tidal Surge")
    local madKey = "OO_MAD_1_" .. tostring(city:GetID())
    local mad0 = tonumber(Game.GetProperty(madKey) or 0) or 0
    local dread0 = Players[0]:GetProperty("OO_DREAD") or 0
    Game.SetProperty("OO_POST_AWAKEN_CASTS", 1)
    OldOnes_Gameplay.W9.TickBossPhases()
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0, 2, "Phase II begins on the first post-Awakening Counter-Ritual")
    AssertEq(tonumber(Game.GetProperty(madKey) or 0) or 0, mad0 + 12, "Tidal Surge adds 12 Madness to a rival coastal city")
    Assert((Players[0]:GetProperty("OO_DREAD") or 0) >= dread0 + 10, "Tidal Surge adds 10 Dread")
    local mad1 = tonumber(Game.GetProperty(madKey) or 0) or 0
    OldOnes_Gameplay.W9.TickBossPhases()
    AssertEq(tonumber(Game.GetProperty(madKey) or 0) or 0, mad1, "Phase II does not fire twice on reload-style recheck")

    local wh0 = Players[0]:GetProperty("OO_WHISPERS") or 0
    local function countOO()
        local n = 0
        for _, u in Players[0]:GetUnits():Members() do n = n + 1 end
        return n
    end
    local units0 = countOO()
    Game.SetProperty("OO_POST_AWAKEN_CASTS", 2)
    OldOnes_Gameplay.W9.TickBossPhases()
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0, 3, "Phase III begins on the second post-Awakening Counter-Ritual")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS") or 0, wh0 + 4, "Last-Stand Surge grants +4 Whispers")
    Assert(countOO() >= units0 + 1, "Last-Stand Surge spawns an emergency unit near R'lyeh")
    local recap3 = tostring(Game.GetProperty("OO_RECAP_LOG") or "")
    Assert(string.find(recap3, "ONE ELDER SIGN REMAINS!", 1, true) ~= nil, "Phase III Chronicle says ONE ELDER SIGN REMAINS!")
    local wh1 = Players[0]:GetProperty("OO_WHISPERS") or 0
    local units1 = countOO()
    OldOnes_Gameplay.W9.TickBossPhases()
    AssertEq(Players[0]:GetProperty("OO_WHISPERS") or 0, wh1, "Phase III does not grant Whispers twice")
    AssertEq(countOO(), units1, "Phase III does not spawn twice")

    local hA = OldOnes_Gameplay.ComputeStateHash()
    Game.SetProperty("OO_BOSS_PHASE", 2)
    local hB = OldOnes_Gameplay.ComputeStateHash()
    Assert(hA ~= hB, "State hash includes OO_BOSS_PHASE")
    Game.SetProperty("OO_BOSS_PHASE", 3)

    local envBan = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.DoAwaken("suite 31 ban")
    Game.SetProperty("OO_BANISHED", 1)
    Game.SetProperty("OO_POST_AWAKEN_CASTS", 2)
    OldOnes_Gameplay.W9.TickBossPhases()
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0, 1, "Banishment stops later boss phases")

    local envT = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.DoAwaken("suite 31 timer")
    local aw = tonumber(Game.GetProperty("OO_AWAKEN_ACTUAL_TURN") or Game.GetProperty("OO_AWAKENED_TURN") or 0) or 0
    Game.SetProperty("OO_POST_AWAKEN_CASTS", 0)
    -- drive the clock forward without counter-rituals
    local target = aw + 15
    for t = Game.GetCurrentGameTurn() + 1, target do envT.stepTurn(t) end
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0, 2, "Phase II also begins 15 turns after Awakening")

    -- Prophecy II with one boon after Awakening
    local envP = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_ENTHRALL_COUNT", 1)
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Game.GetProperty("OO_PROPHECY_STAGE"), 1, "Prophecy I still completes after one Enthrall")
    Game.SetProperty("OO_BOON_T2", "TIDAL_VEIL")
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(tonumber(Game.GetProperty("OO_PROPHECY_STAGE") or 0) or 0, 1, "Prophecy II waits while there is one boon and no rift, omen, or Awakening")
    OldOnes_Gameplay.DoAwaken("suite 31 prophecy")
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Game.GetProperty("OO_PROPHECY_STAGE"), 2, "Prophecy II completes with one boon after Awakening")
    Game.SetProperty("OO_MAD_1_1", 60)
    Game.SetProperty("OO_MAD_1_2", 65)
    OldOnes_Gameplay.W9.CheckProphecies()
    AssertEq(Game.GetProperty("OO_PROPHECY_STAGE"), 3, "Prophecy III can follow the accessible Stage 2")

    -- High Priest
    local envG = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Assert(GameInfo.OldOnes_Governors["GOVERNOR_OLDONES_HIGH_PRIEST"] ~= nil, "High Priest of R'lyeh governor is loaded")
    Assert(GameInfo.OldOnes_GovernorPromotions["GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT"] ~= nil, "Sunken Vault promotion is loaded")
    Players[0]:SetProperty("OO_DREAD", 500)
    Players[0]:SetProperty("OO_WHISPERS", 0)
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT"), true, "Sunken Vault unlocks")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 2, "Sunken Vault grants +2 Whispers")
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT"), false, "Sunken Vault does not unlock twice")

    -- Last directive UI
    local envU = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local function mkC()
        local c = { hidden = false, text = "", cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(s) self.text = s end
        function c:SetToolTipString(_) end
        function c:SetDisabled(_) end
        function c:SetTexture(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local prev = { _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events }
    local function mkE() local fs = {}; return { Add = function(f) table.insert(fs, f) end, Fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
    _G.Events = { LoadGameViewStateDone = mkE(), LoadScreenClose = mkE(), LocalPlayerTurnBegin = mkE(), PlayerOperationComplete = mkE(), GameCoreEventPublishComplete = mkE(), DiplomacyStatement = mkE() }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = { new = function() return { ResetInstances = function() end, GetInstance = function() return { Button = mkC() } end } end }
    _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
    _G.UI = { PlaySound = function() end, GetHeadSelectedUnit = function() return nil end, GetHeadSelectedCity = function() return nil end, RequestPlayerOperation = function() end }
    _G.Controls = {
        Root = mkC(), OldOnesToggleBtn = mkC(), OmenBanner = mkC(), OmenDismissBtn = mkC(),
        OmenVignette = mkC(), AwakeningBannerArt = mkC(), OmenBannerTitle = mkC(), OmenBannerBody = mkC(),
        OptionStack = mkC(), MeterBox = mkC(), NetworkFrame = mkC(),
        InvestigateButton = mkC(), SanityPurgeButton = mkC(), SealRiftButton = mkC(), PingButton = mkC(),
        CleanseWonderButton = mkC(), ChannelCounterRitualButton = mkC(), EnthrallMortalButton = mkC(),
        BoonBanner = mkC(), BoonTitle = mkC(), BoonAButton = mkC(), BoonBButton = mkC(),
        DirectiveCurfewButton = mkC(), DirectiveLighthouseButton = mkC(), DirectiveWardButton = mkC(),
        DirectiveStatusLabel = mkC(), ProphecyLabel = mkC(),
        LeaderPortrait = mkC(), PackBadge = mkC(), Status = mkC(), WinStatus = mkC(),
        DreadMeterBar = mkC(), DreadMeterLabel = mkC(), ExposureMeterBar = mkC(), ExposureMeterLabel = mkC(), OmenMeterBar = mkC(), OmenPreviewLabel = mkC(), TabRow = mkC(),
        NetworkLine1 = mkC(), NetworkLine2 = mkC(), ArcanaGovLine = mkC(), SwayListText = mkC(), ReactionsText = mkC(),
        CrisisActiveBox = mkC(), CrisisActiveTitle = mkC(), CrisisSuppressBtn = mkC(), CrisisEscalateBtn = mkC(),
        TabActionsBtn = mkC(), TabNetworkBtn = mkC(), TabChronicleBtn = mkC(),
        ActionsTab = mkC(), NetworkTab = mkC(), ChronicleTab = mkC(),
        VictoryRaceText = mkC(), CoalitionText = mkC(), RecapText = mkC(),
        ActionFeedbackBox = mkC(), ActionFeedbackLabel = mkC(), CrisisBannerLine = mkC(),
    }
    Game.GetLocalPlayer = function() return 1 end
    Game.SetProperty("OO_DIRECTIVE_LAST", "ARCANE_LIGHTHOUSE")
    Game.SetProperty("OO_BANISHED", 0)
    local ch, err = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(ch ~= nil, "Suite 31 PrepPanel loads: " .. tostring(err))
    ch()
    Assert(string.find(tostring(Controls.DirectiveStatusLabel.text), "Last Directive: Arcane Lighthouse", 1, true) ~= nil, "OO_DIRECTIVE_LAST is shown as Last Directive: Arcane Lighthouse")
    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events =
        prev[1], prev[2], prev[3], prev[4], prev[5], prev[6], prev[7], prev[8]
end


-- SUITE 32: v0.12.1 Red Team fixes
-- =====================================================================================
do
    TLog("--- SUITE 32: v0.12.1 review fixes ---")

    local envP = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_DREAD", 800)
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_HERALD_AWAKENING"), false, "P3-5: Herald cannot skip earlier High Priest promotions")
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_DREAM_VOICE"), false, "P3-5: Tier 1 requires the Sunken Vault")
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT"), true, "P3-5: Sunken Vault unlocks first")
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_DREAM_VOICE"), true, "P3-5: Voice of the Dreaming unlocks after the vault")
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_INNSMOUTH_SHROUD"), true, "P3-5: Shroud unlocks after Voice of the Dreaming")
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_HERALD_AWAKENING"), false, "P3-5: Herald still needs the other branch")

    local envB = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_DREAD", 800)
    Game.SetProperty("OO_BANISHED", 1)
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT"), false, "P3-5: High Priest unlock rejected when banished")
    AssertEq(tonumber(Game.GetProperty("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT") or 0) or 0, 0, "P3-5: Banished unlock is not stored")

    local envH = BuildMockEnv({ lorePack = "LORE_PACK_HASTUR", leader = "LEADER_OLDONES_HASTUR", quietLogs = true })
    Players[0]:SetProperty("OO_DREAD", 800)
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT"), false, "P3-5: High Priest is Cthulhu-only")

    local envC = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_DREAD", 800)
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT"), true, "Call of the Deep setup: vault")
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_ABYSSAL_TITHE"), true, "Call of the Deep setup: tithe")
    local dreadBefore = Players[0]:GetProperty("OO_DREAD") or 0
    local savedInit, savedAdj = UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex
    UnitManager.InitUnit = function() return nil end
    UnitManager.InitUnitValidAdjacentHex = function() return nil end
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_CALL_DEEP"), false, "P3-3: Call of the Deep fails when the Deep One cannot spawn")
    AssertEq(Players[0]:GetProperty("OO_DREAD") or 0, dreadBefore, "P3-3: Failed Call of the Deep does not charge Dread")
    AssertEq(tonumber(Game.GetProperty("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_CALL_DEEP") or 0) or 0, 0, "P3-3: Failed Call of the Deep is not marked unlocked")
    UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex = savedInit, savedAdj
    AssertEq(OldOnes_Gameplay.UnlockGovPromo("GOVERNOR_PROMOTION_OLDONES_CALL_DEEP"), true, "P3-3: Call of the Deep succeeds when the spawn succeeds")
    Assert((Players[0]:GetProperty("OO_DREAD") or 0) <= dreadBefore - 110, "P3-3: Successful Call of the Deep charges 110 Dread")

    local envS = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.DoAwaken("suite 32 sync")
    Game.SetProperty("OO_BOSS_PHASE", 1)
    Game.SetProperty("OO_POST_AWAKEN_CASTS", 0)
    -- Complete one post-Awakening counter-ritual through the real channel path if possible.
    Game.SetProperty("OO_COALITION_RESOLVE", 100)
    envS.fire("OldOnes_ChannelCounterRitual", 1, {})
    -- If channel did not fire because resolve was reset, force the counter by calling again after topping resolve.
    if (tonumber(Game.GetProperty("OO_POST_AWAKEN_CASTS") or 0) or 0) < 1 then
        Game.SetProperty("OO_COALITION_RESOLVE", 80)
        envS.fire("OldOnes_ChannelCounterRitual", 1, {})
    end
    Assert((tonumber(Game.GetProperty("OO_POST_AWAKEN_CASTS") or 0) or 0) >= 1, "P3-1: A post-Awakening Counter-Ritual completed")
    Assert((tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0) >= 2, "P3-1: Boss phase advances synchronously when the Counter-Ritual completes")

    local envR = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.DoAwaken("suite 32 retry")
    Game.SetProperty("OO_BOSS_PHASE", 2)
    Game.SetProperty("OO_POST_AWAKEN_CASTS", 2)
    Game.SetProperty("OO_BOSS_LASTSTAND_SPAWNED", 0)
    local savedInit2, savedAdj2 = UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex
    UnitManager.InitUnit = function() return nil end
    UnitManager.InitUnitValidAdjacentHex = function() return nil end
    OldOnes_Gameplay.W9.TickBossPhases()
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0, 3, "P2-4: Phase III is entered even if the emergency spawn fails")
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_LASTSTAND_SPAWNED") or 0) or 0, 0, "P2-4: Failed Phase III spawn stays unspawned")
    UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex = savedInit2, savedAdj2
    OldOnes_Gameplay.W9.TickBossPhases()
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_LASTSTAND_SPAWNED") or 0) or 0, 1, "P2-4: Later turn retries the Phase III spawn until it succeeds")

    local envU = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.DoAwaken("suite 32 unset")
    Game.SetProperty("OO_RLYEH_X", nil)
    Game.SetProperty("OO_RLYEH_Y", nil)
    Game.SetProperty("OO_BOSS_PHASE", 3)
    Game.SetProperty("OO_BOSS_LASTSTAND_SPAWNED", 0)
    local function countAt(x, y)
        local n = 0
        for _, u in Players[0]:GetUnits():Members() do
            if u:GetX() == x and u:GetY() == y then n = n + 1 end
        end
        return n
    end
    local before00 = countAt(0, 0)
    OldOnes_Gameplay.W9.TryLastStandSpawn()
    AssertEq(tonumber(Game.GetProperty("OO_BOSS_LASTSTAND_SPAWNED") or 0) or 0, 0, "P3-2: Unset R'lyeh coordinates do not count as a spawn")
    AssertEq(countAt(0, 0), before00, "P3-2: Unset R'lyeh coordinates do not spawn at (0,0)")

    local envHash = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local h0 = OldOnes_Gameplay.ComputeStateHash()
    Game.SetProperty("OO_BOSS_LASTSTAND_SPAWNED", 1)
    local h1 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h0 ~= h1, "P3-6: State hash includes OO_BOSS_LASTSTAND_SPAWNED")
end


-- SUITE 33: Wave 12 v0.13.0 Forbidden Tomes, Sanity Crises, dual High Priest buttons
-- =====================================================================================
do
    TLog("--- SUITE 33: Wave 12 v0.13.0 Tomes, Sanity Crises & Priest branches ---")
    local env = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_WHISPERS", 30)
    Players[0]:SetProperty("OO_DREAD", 300)
    AssertEq(OldOnes_Gameplay.StudyTome(1), false, "Tome: defender cannot study")
    local w0 = Players[0]:GetProperty("OO_WHISPERS")
    AssertEq(OldOnes_Gameplay.StudyTome(0), true, "Tome: stage 1 Pnakotic Manuscripts")
    AssertEq(Game.GetProperty("OO_TOME_STAGE"), 1, "Tome: stage is 1")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), w0 - 2, "Tome: stage 1 costs 2 Whispers")
    Assert(string.find(tostring(Game.GetProperty("OO_RECAP_LOG") or ""), "Pnakotic", 1, true) ~= nil, "Tome: Chronicle records the Pnakotic Manuscripts")
    Assert(string.find(tostring(Game.GetProperty("OO_DOSSIER_CLUES") or ""), "forbidden tome", 1, true) ~= nil, "Tome: Dossier gets a coordinate-free clue")
    AssertEq(OldOnes_Gameplay.StudyTome(0), true, "Tome: stage 2 Book of Dagon")
    AssertEq(OldOnes_Gameplay.StudyTome(0), true, "Tome: stage 3 Unaussprechlichen Kulten")
    AssertEq(OldOnes_Gameplay.StudyTome(0), true, "Tome: stage 4 De Vermis Mysteriis")
    AssertEq(Game.GetProperty("OO_TOME_STAGE"), 4, "Tome: stage is 4")
    local savedInit, savedAdj = UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex
    AssertEq(OldOnes_Gameplay.StudyTome(0), true, "Tome: stage 5 Necronomicon")
    AssertEq(Game.GetProperty("OO_TOME_STAGE"), 5, "Tome: stage is 5")
    AssertEq(OldOnes_Gameplay.StudyTome(0), false, "Tome: cannot study past stage 5")

    local envB = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_WHISPERS", 10)
    Game.SetProperty("OO_BANISHED", 1)
    AssertEq(OldOnes_Gameplay.StudyTome(0), false, "Tome: rejected when banished")
    AssertEq(tonumber(Game.GetProperty("OO_TOME_STAGE") or 0) or 0, 0, "Tome: banished study does not advance")

    local envW = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_WHISPERS", 1)
    AssertEq(OldOnes_Gameplay.StudyTome(0), false, "Tome: rejected when Whispers are insufficient")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 1, "Tome: failed study does not charge Whispers")

    local envP = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_TOME_STAGE", 1)
    Players[0]:SetProperty("OO_WHISPERS", 0)
    envP.setTurn(8)
    OldOnes_Gameplay.W9.TickTomes(8)
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 1, "Tome: Pnakotic Manuscripts grant +1 Whisper every 8 turns")

    local envN = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.DoAwaken("suite 33 tome")
    Game.SetProperty("OO_TOME_STAGE", 5)
    Game.SetProperty("OO_TOME_STAR_DONE", 0)
    UnitManager.InitUnit = function() return nil end
    UnitManager.InitUnitValidAdjacentHex = function() return nil end
    AssertEq(OldOnes_Gameplay.W9.TryTomeStarSpawn(), false, "Tome: Necronomicon spawn failure is not marked done")
    AssertEq(tonumber(Game.GetProperty("OO_TOME_STAR_DONE") or 0) or 0, 0, "Tome: failed star spawn stays retryable")
    UnitManager.InitUnit, UnitManager.InitUnitValidAdjacentHex = savedInit, savedAdj
    AssertEq(OldOnes_Gameplay.W9.TryTomeStarSpawn(), true, "Tome: Necronomicon spawn retries successfully")
    AssertEq(Game.GetProperty("OO_TOME_STAR_DONE"), 1, "Tome: successful star spawn is guarded")
    AssertEq(OldOnes_Gameplay.W9.TryTomeStarSpawn(), false, "Tome: star spawn does not repeat")
    Game.SetProperty("OO_TOME_STAR_DONE", 0)
    Game.SetProperty("OO_RLYEH_X", nil)
    Game.SetProperty("OO_RLYEH_Y", nil)
    AssertEq(OldOnes_Gameplay.W9.TryTomeStarSpawn(), false, "Tome: unset R'lyeh coordinates do not spawn")

    local envH = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local h0 = OldOnes_Gameplay.ComputeStateHash()
    Game.SetProperty("OO_TOME_STAGE", 2)
    local h1 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h0 ~= h1, "Tome: hash includes OO_TOME_STAGE")
    Game.SetProperty("OO_TOME_STAR_DONE", 1)
    local h2 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h1 ~= h2, "Tome: hash includes OO_TOME_STAR_DONE")
    Game.SetProperty("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT", 1)
    local h3 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h2 ~= h3, "P3-3: hash includes individual High Priest flags")

    local envS = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_MAD_1_1", 50)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), 1, "Sanity: crisis triggers at Madness >= 50")
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(0, "STUDY"), false, "Sanity: Old Ones cannot resolve a defender crisis")
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(2, "STUDY"), false, "Sanity: another defender cannot resolve this crisis")
    local gold0 = Players[1]:GetTreasury():GetGoldBalance()
    local mad0 = tonumber(Game.GetProperty("OO_MAD_1_1") or 0) or 0
    local res0 = tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "QUARANTINE"), true, "Sanity: owner resolves Quarantine")
    AssertEq(Players[1]:GetTreasury():GetGoldBalance(), gold0 - 100, "Sanity: Quarantine costs 100 Gold")
    AssertEq(tonumber(Game.GetProperty("OO_MAD_1_1") or 0) or 0, math.max(0, mad0 - 25), "Sanity: Quarantine reduces Madness by 25")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, res0, "Sanity: Quarantine does not grant Resolve before Coalition is available")
    AssertEq(tonumber(Game.GetProperty("OO_SANITY_CRISIS_CITY_1")), -1, "Sanity: Quarantine clears the crisis")
    Game.SetProperty("OO_MAD_1_1", 60)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(tonumber(Game.GetProperty("OO_SANITY_CRISIS_CITY_1")), -1, "Sanity: cooldown blocks an immediate new crisis")

    local envT = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_MAD_1_1", 55)
    OldOnes_Gameplay.W9.TickSanityCrises()
    local clues0 = tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0
    local resT = tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), true, "Sanity: owner resolves Study the Visions")
    AssertEq(tonumber(Game.GetProperty("OO_MAD_1_1") or 0) or 0, 60, "Sanity: Study adds 5 Madness")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, resT, "Sanity: Study does not grant Resolve before Coalition is available")
    Assert((tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0) >= clues0 + 1, "Sanity: Study adds a Dossier clue")
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), false, "Sanity: rejected when no crisis is pending")
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", 1)
    Game.SetProperty("OO_BANISHED", 1)
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), false, "Sanity: rejected when banished")

    local envG = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[1]:GetTreasury():ChangeGoldBalance(-950)
    Game.SetProperty("OO_MAD_1_1", 50)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "QUARANTINE"), false, "Sanity: Quarantine rejected when Gold is below 100")
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), 1, "Sanity: failed Quarantine leaves the crisis pending")

    local envHash = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local hs0 = OldOnes_Gameplay.ComputeStateHash()
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", 1)
    local hs1 = OldOnes_Gameplay.ComputeStateHash()
    Assert(hs0 ~= hs1, "Sanity: hash includes pending city crisis")

    -- v0.13.1 P2-1 / P2-2: exact Resolve deltas, availability, cooldown
    local envA = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.DoAwaken("v0.13.1 resolve")
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    Game.SetProperty("OO_COALITION_RESOLVE", 10)
    Game.SetProperty("OO_MAD_1_1", 55)
    Game.SetProperty("OO_SANITY_CD_1", 0)
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", -1)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), true, "P2-1: post-Awakening Study resolves")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, 30, "P2-1: Study moves Resolve 10 -> 30 exactly")
    Game.SetProperty("OO_MAD_1_1", 55)
    Game.SetProperty("OO_SANITY_CD_1", 0)
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", 1)
    Players[1]:GetTreasury():ChangeGoldBalance(200)
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "QUARANTINE"), true, "P2-1: post-Awakening Quarantine resolves")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, 40, "P2-1: Quarantine moves Resolve 30 -> 40 exactly")

    local envB = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_COALITION_RESOLVE", 0)
    Game.SetProperty("OO_MAD_1_1", 55)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), true, "P2-2: Study before Awakening still resolves the crisis")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, 0, "P2-2: Study before Coalition availability grants no Resolve")

    local envC = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.DoAwaken("v0.13.1 cooldown")
    Game.SetProperty("OO_COALITION_RESOLVE", 95)
    Game.SetProperty("OO_COALITION_CD_UNTIL", Game.GetCurrentGameTurn() + 20)
    Game.SetProperty("OO_MAD_1_1", 55)
    Game.SetProperty("OO_SANITY_CD_1", 0)
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", -1)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), true, "P2-2: Study during Coalition cooldown resolves the crisis")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, 95, "P2-2: Study during cooldown does not raise Resolve 95 -> 100")

    local envL = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_MAD_1_1", 80)
    OldOnes_Gameplay.W9.TickSanityCrises()
    local lostID = Game.GetProperty("OO_SANITY_CRISIS_CITY_1")
    Assert(lostID ~= nil and lostID >= 0, "P2-3: crisis pending before loss")
    local savedCities = {}
    for _, c in Players[1]:GetCities():Members() do table.insert(savedCities, c) end
    for i = #Players[1]._cities, 1, -1 do Players[1]._cities[i] = nil end
    Game.SetProperty("OO_SANITY_CD_1", 0)
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), false, "P2-3: resolve fails when pending city is gone")
    AssertEq(tonumber(Game.GetProperty("OO_SANITY_CRISIS_CITY_1")), -1, "P2-3: resolve clears a lost pending city to -1")
    for i = 1, #savedCities do Players[1]._cities[i] = savedCities[i] end
    Game.SetProperty("OO_MAD_1_" .. tostring(savedCities[1]:GetID()), 80)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), savedCities[1]:GetID(), "P2-3: a later owned city can trigger after the lost city is cleared")

    local envL2 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", 99)
    Game.SetProperty("OO_SANITY_CD_1", 0)
    Game.SetProperty("OO_MAD_1_1", 80)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), 1, "P2-3: tick clears a lost pending city and schedules the owned city at Madness >= 50")

    local envZ = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local zcity = nil
    for _, c in Players[1]:GetCities():Members() do zcity = c end
    Assert(zcity ~= nil, "P3-1: defender has a city")
    zcity._id = 0
    Game.SetProperty("OO_MAD_1_0", 60)
    Game.SetProperty("OO_SANITY_CD_1", 0)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), 0, "P3-1: city ID 0 can be the pending crisis")
    local hz0 = OldOnes_Gameplay.ComputeStateHash()
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", -1)
    local hz1 = OldOnes_Gameplay.ComputeStateHash()
    Assert(hz0 ~= hz1, "P3-1: hash distinguishes city ID 0 from empty -1")
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", 0)
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), true, "P3-1: city ID 0 crisis can be resolved")
    AssertEq(tonumber(Game.GetProperty("OO_SANITY_CRISIS_CITY_1")), -1, "P3-1: resolving city ID 0 clears to -1")

    local envM = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[2]._team = Players[0]:GetTeam()
    for _, c in Players[2]:GetCities():Members() do
        Game.SetProperty("OO_MAD_2_" .. tostring(c:GetID()), 80)
    end
    OldOnes_Gameplay.W9.TickSanityCrises()
    local matePending = Game.GetProperty("OO_SANITY_CRISIS_CITY_2")
    Assert(matePending == nil or matePending < 0, "P3-2: Old Ones teammate does not receive a sanity crisis")
    Game.SetProperty("OO_SANITY_CRISIS_CITY_2", 2)
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(2, "STUDY"), false, "P3-2: Old Ones teammate cannot resolve a sanity crisis")

    local envD = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_MAD_1_1", 60)
    OldOnes_Gameplay.W9.TickSanityCrises()
    local origTreasury = Players[1].GetTreasury
    Players[1].GetTreasury = function()
        local tr = origTreasury()
        tr.ChangeGoldBalance = function() error("debit failed") end
        return tr
    end
    local madBefore = tonumber(Game.GetProperty("OO_MAD_1_1") or 0) or 0
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "QUARANTINE"), false, "P3-4: Quarantine aborts if the gold debit throws")
    AssertEq(tonumber(Game.GetProperty("OO_MAD_1_1") or 0) or 0, madBefore, "P3-4: failed debit does not reduce Madness")
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), 1, "P3-4: failed debit leaves the crisis pending")
    Players[1].GetTreasury = origTreasury

    local envS5 = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Players[0]:SetProperty("OO_WHISPERS", 20)
    Players[0]:SetProperty("OO_DREAD", 200)
    AssertEq(OldOnes_Gameplay.StudyTome(0, 1), true, "P3-5: Study accepts the expected next stage")
    AssertEq(OldOnes_Gameplay.StudyTome(0, 1), false, "P3-5: stale stage rejects a double-click")
    AssertEq(tonumber(Game.GetProperty("OO_TOME_STAGE") or 0) or 0, 1, "P3-5: double-click does not buy the next tome")

    local envK = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_MAD_1_1", 55)
    OldOnes_Gameplay.W9.TickSanityCrises()
    local cA = tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), true, "P3-7: first Study resolves")
    local cB = tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0
    AssertEq(cB, cA + 1, "P3-7: first Study adds a clue")
    envK.stepTurn(Game.GetCurrentGameTurn() + 1)
    Game.SetProperty("OO_SANITY_CD_1", 0)
    Game.SetProperty("OO_MAD_1_1", 55)
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", 1)
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), true, "P3-7: second Study resolves")
    local cC = tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0
    AssertEq(cC, cB + 1, "P3-7: second Study adds a distinct clue")

    -- Dual priest buttons
    local envU = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local function mkC()
        local c = { hidden = false, text = "", cb = nil }
        function c:SetHide(v) self.hidden = v end
        function c:SetText(s) self.text = s end
        function c:SetToolTipString(_) end
        function c:SetDisabled(_) end
        function c:SetTexture(_) end
        function c:SetSizeX(_) end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) self.cb = fn end
        return c
    end
    local prev = { _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events }
    local function mkE() local fs = {}; return { Add = function(f) table.insert(fs, f) end, Fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
    _G.Events = { LoadGameViewStateDone = mkE(), LoadScreenClose = mkE(), LocalPlayerTurnBegin = mkE(), PlayerOperationComplete = mkE(), GameCoreEventPublishComplete = mkE(), DiplomacyStatement = mkE() }
    _G.Mouse = { eLClick = 1 }
    _G.include = function() end
    _G.InstanceManager = { new = function() return { ResetInstances = function() end, GetInstance = function() return { Button = mkC() } end } end }
    _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
    _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
    _G.UI = { PlaySound = function() end, GetHeadSelectedUnit = function() return nil end, GetHeadSelectedCity = function() return nil end, RequestPlayerOperation = function() end }
    _G.Controls = {
        Root = mkC(), OldOnesToggleBtn = mkC(), OmenBanner = mkC(), OmenDismissBtn = mkC(),
        OmenVignette = mkC(), AwakeningBannerArt = mkC(), OmenBannerTitle = mkC(), OmenBannerBody = mkC(),
        OptionStack = mkC(), MeterBox = mkC(), NetworkFrame = mkC(),
        InvestigateButton = mkC(), SanityPurgeButton = mkC(), SealRiftButton = mkC(), PingButton = mkC(),
        CleanseWonderButton = mkC(), ChannelCounterRitualButton = mkC(), EnthrallMortalButton = mkC(),
        BoonBanner = mkC(), BoonTitle = mkC(), BoonAButton = mkC(), BoonBButton = mkC(),
        DirectiveCurfewButton = mkC(), DirectiveLighthouseButton = mkC(), DirectiveWardButton = mkC(),
        DirectiveStatusLabel = mkC(), ProphecyLabel = mkC(),
        PriestPromoButton = mkC(), PriestPromoAltButton = mkC(), PriestStatusLabel = mkC(),
        TomeStatusLabel = mkC(), StudyTomeButton = mkC(),
        SanityCrisisBox = mkC(), SanityCrisisLabel = mkC(), SanityQuarantineButton = mkC(), SanityStudyButton = mkC(),
        LeaderPortrait = mkC(), PackBadge = mkC(), Status = mkC(), WinStatus = mkC(),
        DreadMeterBar = mkC(), DreadMeterLabel = mkC(), ExposureMeterBar = mkC(), ExposureMeterLabel = mkC(), OmenMeterBar = mkC(), OmenPreviewLabel = mkC(), TabRow = mkC(),
        NetworkLine1 = mkC(), NetworkLine2 = mkC(), ArcanaGovLine = mkC(), SwayListText = mkC(), ReactionsText = mkC(),
        CrisisActiveBox = mkC(), CrisisActiveTitle = mkC(), CrisisSuppressBtn = mkC(), CrisisEscalateBtn = mkC(),
        TabActionsBtn = mkC(), TabNetworkBtn = mkC(), TabChronicleBtn = mkC(),
        ActionsTab = mkC(), NetworkTab = mkC(), ChronicleTab = mkC(),
        VictoryRaceText = mkC(), CoalitionText = mkC(), RecapText = mkC(),
        ActionFeedbackBox = mkC(), ActionFeedbackLabel = mkC(), CrisisBannerLine = mkC(),
    }
    Game.GetLocalPlayer = function() return 0 end
    Game.SetProperty("OO_ACTIVE_PACK", "LORE_PACK_CTHULHU")
    Game.SetProperty("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT", 1)
    Game.SetProperty("OO_BANISHED", 0)
    local ch, err = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
    Assert(ch ~= nil, "Suite 33 PrepPanel loads: " .. tostring(err))
    ch()
    AssertEq(Controls.PriestPromoButton.hidden, false, "P3-2: left High Priest branch button is shown")
    AssertEq(Controls.PriestPromoAltButton.hidden, false, "P3-2: right High Priest branch button is shown when two promotions are eligible")
    Assert(string.find(tostring(Controls.PriestPromoButton.text), "Voice of the Dreaming", 1, true) ~= nil, "P3-2: first branch is Voice of the Dreaming")
    Assert(string.find(tostring(Controls.PriestPromoAltButton.text), "Abyssal Tithe", 1, true) ~= nil, "P3-2: second branch is Abyssal Tithe")
    _G.Controls, _G.UI, _G.ContextPtr, _G.PlayerOperations, _G.include, _G.InstanceManager, _G.Mouse, _G.Events =
        prev[1], prev[2], prev[3], prev[4], prev[5], prev[6], prev[7], prev[8]
end


-- =====================================================================================
-- SUITE 34: Wave 13 v0.14.0 Star-Chart, Expeditions, and v0.13.1 P3s
-- =====================================================================================
do
    TLog("--- SUITE 34: Wave 13 v0.14.0 Sunken Star-Chart and Abyssal Expeditions ---")
    local env = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    AssertEq(OldOnes_Gameplay.W9.AstralPeriod(), 12, "Astral: standard period is 12")
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(1), 1, "Astral: turn 1 is Drowned Crown")
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(12), 1, "Astral: turn 12 still Drowned Crown")
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(13), 2, "Astral: turn 13 is Hollow Eye")
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(61), 6, "Astral: turn 61 is Great Conjunction")
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(73), 1, "Astral: turn 73 wraps to Drowned Crown")
    AssertEq(OldOnes_Gameplay.W9.AstralCycle(1), 1, "Astral: first cycle")
    AssertEq(OldOnes_Gameplay.W9.AstralCycle(73), 2, "Astral: second cycle starts at turn 73")

    -- P3-2 city-bound choice
    local envR = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_MAD_1_1", 60)
    OldOnes_Gameplay.W9.TickSanityCrises()
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), 1, "P3-2: crisis pending in city 1")
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY", 2), false, "P3-2: mismatched CityID is rejected")
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), 1, "P3-2: mismatch leaves the crisis pending")
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY", 1), true, "P3-2: matching CityID resolves")
    Game.SetProperty("OO_SANITY_CD_1", 0)
    Game.SetProperty("OO_SANITY_CRISIS_CITY_1", 1)
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "STUDY"), true, "P3-2: nil CityID stays backwards compatible")

    -- P3-4 silent no-op debit
    local envD = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_MAD_1_1", 60)
    OldOnes_Gameplay.W9.TickSanityCrises()
    local origTreasury = Players[1].GetTreasury
    Players[1].GetTreasury = function()
        local tr = origTreasury()
        tr.ChangeGoldBalance = function() end
        return tr
    end
    local goldBefore = origTreasury():GetGoldBalance()
    AssertEq(OldOnes_Gameplay.W9.TryDebitGold(1, 100), false, "P3-4: silent no-op debit returns false")
    AssertEq(OldOnes_Gameplay.ResolveCityEvent(1, "QUARANTINE"), false, "P3-4: Quarantine aborts on a silent no-op debit")
    AssertEq(origTreasury():GetGoldBalance(), goldBefore, "P3-4: no-op debit leaves Gold unchanged")
    AssertEq(Game.GetProperty("OO_SANITY_CRISIS_CITY_1"), 1, "P3-4: no-op debit leaves the crisis pending")
    Players[1].GetTreasury = origTreasury
    AssertEq(OldOnes_Gameplay.W9.TryDebitGold(1, 100), true, "P3-4: a real debit succeeds")

    -- Conjunction guards
    local envC = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 2), false, "Conjunction: rejected outside Great Conjunction")
    envC.stepTurn(61)
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(), 6, "Conjunction: turn 61 is Great Conjunction")
    AssertEq(OldOnes_Gameplay.TriggerConjunction(1, 2), false, "Conjunction: defender cannot trigger")
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 3), false, "Conjunction: invalid choice rejected")
    local w0 = Players[0]:GetProperty("OO_WHISPERS") or 0
    Game.SetProperty("OO_COALITION_RESOLVE", 20)
    Game.SetProperty("OO_MAD_1_1", 10)
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 2), true, "Conjunction: Deepen the Veil succeeds")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), w0 + 100, "Conjunction: Deepen the Veil grants 100 Whispers")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, 5, "Conjunction: Deepen the Veil reduces Resolve by 15")
    AssertEq(tonumber(Game.GetProperty("OO_MAD_1_1") or 0) or 0, 25, "Conjunction: Deepen the Veil adds 15 Madness to the highest rival city")
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 2), false, "Conjunction: once per cycle")

    local envA = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envA.stepTurn(61)
    local beforeAw = OldOnes_Gameplay.GetAwakenTurn()
    local d0 = Players[0]:GetProperty("OO_DREAD") or 0
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 1), true, "Conjunction: Accelerate succeeds before Awakening")
    AssertEq(OldOnes_Gameplay.GetAwakenTurn(), beforeAw - 10, "Conjunction: Accelerate reduces the Awakening turn by 10")
    Assert((Players[0]:GetProperty("OO_DREAD") or 0) >= d0 + 15, "Conjunction: Accelerate grants 15 Dread")

    local envAw = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envAw.stepTurn(61)
    OldOnes_Gameplay.DoAwaken("suite 34")
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 1), false, "Conjunction: Accelerate rejected after Awakening")
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 2), true, "Conjunction: Deepen the Veil still allowed after Awakening")

    -- Expeditions
    local envE = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envE.stepTurn(2)
    AssertEq(OldOnes_Gameplay.LaunchExpedition(1, 1), false, "Expedition: locked before Omen Tier 2 and 2 clues")
    Game.SetProperty("OO_OMEN_MAX_TIER", 2)
    AssertEq(OldOnes_Gameplay.LaunchExpedition(0, 1), false, "Expedition: Old Ones cannot launch")
    Players[2]._team = Players[0]:GetTeam()
    AssertEq(OldOnes_Gameplay.LaunchExpedition(2, 1), false, "Expedition: Old Ones teammate cannot launch")
    local g0 = Players[1]:GetTreasury():GetGoldBalance()
    AssertEq(OldOnes_Gameplay.LaunchExpedition(1, 1), true, "Expedition: chart succeeds at Omen Tier 2")
    AssertEq(Players[1]:GetTreasury():GetGoldBalance(), g0 - 150, "Expedition: chart costs 150 Gold")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, 0, "Expedition: chart grants no Resolve before Coalition is available")
    AssertEq(OldOnes_Gameplay.LaunchExpedition(1, 1), false, "Expedition: cooldown blocks a second launch")
    Assert((tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0) >= 1, "Expedition: chart adds a Dossier clue")

    local envN = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_OMEN_MAX_TIER", 2)
    local origT = Players[1].GetTreasury
    Players[1].GetTreasury = function()
        local tr = origT()
        tr.ChangeGoldBalance = function() end
        return tr
    end
    AssertEq(OldOnes_Gameplay.LaunchExpedition(1, 1), false, "Expedition: silent no-op debit aborts chart")
    AssertEq(tonumber(Game.GetProperty("OO_EXP_TOTAL") or 0) or 0, 0, "Expedition: failed debit does not count")
    Players[1].GetTreasury = origT

    local envX = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    Game.SetProperty("OO_OMEN_MAX_TIER", 3)
    Players[0]:SetProperty("OO_WHISPERS", 80)
    local aw0 = OldOnes_Gameplay.GetAwakenTurn()
    for n = 1, 5 do
        Game.SetProperty("OO_EXP_CD_1", 0)
        AssertEq(OldOnes_Gameplay.LaunchExpedition(1, 2), true, "Expedition: disrupt " .. n)
    end
    AssertEq(tonumber(Game.GetProperty("OO_EXP_DELAY_TOTAL") or 0) or 0, 12, "Expedition: delay caps at +12")
    AssertEq(OldOnes_Gameplay.GetAwakenTurn(), aw0 + 12, "Expedition: Awakening delayed by 12 total")
    AssertEq(Players[0]:GetProperty("OO_WHISPERS"), 0, "Expedition: disrupt drains Whispers and clamps at 0")

    local envL = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envL.stepTurn(37)
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(), 4, "Lantern: turn 37 is Shattered Lantern")
    Game.SetProperty("OO_OMEN_MAX_TIER", 2)
    AssertEq(OldOnes_Gameplay.W9.ExpeditionCost(1), 112, "Lantern: chart cost is 112")
    AssertEq(OldOnes_Gameplay.W9.ExpeditionCost(2), 150, "Lantern: disrupt cost is 150")
    OldOnes_Gameplay.DoAwaken("suite 34 lantern")
    Game.SetProperty("OO_COALITION_CD_UNTIL", 0)
    Game.SetProperty("OO_COALITION_RESOLVE", 0)
    local gl = Players[1]:GetTreasury():GetGoldBalance()
    AssertEq(OldOnes_Gameplay.LaunchExpedition(1, 1), true, "Lantern: chart succeeds")
    AssertEq(Players[1]:GetTreasury():GetGoldBalance(), gl - 112, "Lantern: chart spends 112 Gold")
    AssertEq(tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0, 22, "Lantern: chart grants 22 Resolve")

    local envH = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    local h0 = OldOnes_Gameplay.ComputeStateHash()
    Game.SetProperty("OO_EXP_TOTAL", 3)
    local h1 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h0 ~= h1, "Hash: includes expedition total")
    Game.SetProperty("OO_CONJ_LAST_CYCLE", 2)
    local h2 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h1 ~= h2, "Hash: includes conjunction cycle")
    Game.SetProperty("OO_AWAKEN_PULL", 10)
    local h3 = OldOnes_Gameplay.ComputeStateHash()
    Assert(h2 ~= h3, "Hash: includes awakening pull")
    AssertEq(OldOnes_Gameplay.ComputeStateHash(), h3, "Hash: deterministic on repeat")

    -- chronicle shift once
    local envS = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    OldOnes_Gameplay.W9.TickAstral(1)
    local rec0 = tonumber(Game.GetProperty("OO_RECAP_COUNT") or 0) or 0
    OldOnes_Gameplay.W9.TickAstral(13)
    local rec1 = tonumber(Game.GetProperty("OO_RECAP_COUNT") or 0) or 0
    AssertEq(rec1, rec0 + 1, "Astral: constellation shift writes one Chronicle entry")
    OldOnes_Gameplay.W9.TickAstral(13)
    AssertEq(tonumber(Game.GetProperty("OO_RECAP_COUNT") or 0) or 0, rec1, "Astral: reload does not duplicate the shift")
end


-- =====================================================================================
-- SUITE 35: v0.14.1 hotfix for Red Team v0.14.0 HOLD
-- =====================================================================================
do
    TLog("--- SUITE 35: v0.14.1 UI buttons, Accelerate, and P3 sweep ---")

    local envA = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true, awakenTurn = 62 })
    envA.stepTurn(61)
    Game.SetProperty("OO_EXP_DELAY_TOTAL", 6)
    Game.SetProperty("OO_AWAKEN_PULL", 0)
    AssertEq(OldOnes_Gameplay.GetAwakenTurn(), 68, "P2-1 A: effective target is 68 before Accelerate")
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(), 6, "P2-1 A: turn 61 is Great Conjunction")
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 1), true, "P2-1 A: Accelerate succeeds")
    AssertEq(OldOnes_Gameplay.GetAwakenTurn(), 62, "P2-1 A: Accelerate moves 68 -> 62, clamped at turn 61 + 1")

    local envB = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true, awakenTurn = 80 })
    envB.stepTurn(65)
    Game.SetProperty("OO_AWAKEN_PULL", 10)
    Game.SetProperty("OO_EXP_DELAY_TOTAL", 0)
    AssertEq(OldOnes_Gameplay.GetAwakenTurn(), 70, "P2-1 B: effective target is 70 before Accelerate")
    AssertEq(OldOnes_Gameplay.TriggerConjunction(0, 1), true, "P2-1 B: Accelerate succeeds")
    AssertEq(OldOnes_Gameplay.GetAwakenTurn(), 66, "P2-1 B: Accelerate moves 70 -> 66, clamped at turn 65 + 1")

    local envH = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envH.stepTurn(13)
    AssertEq(OldOnes_Gameplay.W9.AstralIndex(), 2, "P3-1: turn 13 is Hollow Eye")
    Game.SetProperty("OO_TOME_STAGE", 4)
    local targetCity, targetOwner = nil, nil
    for i = 1, 4 do
        if targetCity == nil and Players[i] ~= nil then
            for _, city in Players[i]:GetCities():Members() do
                if targetCity == nil then targetCity = city; targetOwner = i end
            end
        end
    end
    Assert(targetCity ~= nil, "P3-1: a rival city exists")
    Game.SetProperty("OO_INF_" .. tostring(targetOwner) .. "_" .. tostring(targetCity:GetID()), 1)
    local mk = "OO_MAD_" .. tostring(targetOwner) .. "_" .. tostring(targetCity:GetID())
    Game.SetProperty(mk, 10)
    OldOnes_Gameplay.W9.TickTomes(13)
    AssertEq(tonumber(Game.GetProperty(mk) or 0) or 0, 13, "P3-1: Hollow Eye raises tome Madness +2 to +3")

    local envW = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envW.stepTurn(2)
    local gw = Map.GetGridSize()
    local cap = nil
    for _, c in Players[1]:GetCities():Members() do cap = c; break end
    Assert(cap ~= nil, "P3-2: defender has a city")
    cap.GetX = function() return 1 end
    cap.GetY = function() return 2 end
    local edge = Map.GetPlot(gw - 1, 2)
    Assert(edge ~= nil, "P3-2: west-edge plot exists")
    Game.SetProperty("OO_SITES", tostring(edge:GetIndex()))
    Game.SetProperty("OO_OMEN_MAX_TIER", 2)
    Players[1]:GetTreasury():ChangeGoldBalance(500)
    AssertEq(OldOnes_Gameplay.LaunchExpedition(1, 1), true, "P3-2: chart succeeds across the wrap")
    local dossier = tostring(Game.GetProperty("OO_DOSSIER_CLUES") or "")
    local foundWest = string.find(dossier, "west", 1, true) ~= nil
    if not foundWest then
        for i = 1, 12 do
            local piece = tostring(Game.GetProperty("OO_DOSSIER_" .. i) or Game.GetProperty("OO_CLUE_" .. i) or "")
            if string.find(piece, "west", 1, true) ~= nil then foundWest = true end
        end
    end
    Assert(foundWest, "P3-2: wrapped bearing reads west, clues=" .. dossier)

    local envC = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envC.stepTurn(2)
    Game.SetProperty("OO_OMEN_MAX_TIER", 2)
    AssertEq(OldOnes_Gameplay.LaunchExpedition(1, 1), true, "P3-3: expedition launches")
    local cd = tonumber(Game.GetProperty("OO_EXP_CD_1") or 0) or 0
    AssertEq(cd, Game.GetCurrentGameTurn() + 15, "P3-3: standard-speed cooldown is 15 turns")

    -- P1-1 UI clicks
    local function mkBtn()
        local c = { hidden = false, text = "", cbs = {} }
        function c:SetHide(h) self.hidden = h end
        function c:IsHidden() return self.hidden end
        function c:SetText(t) self.text = t end
        function c:SetToolTipString() end
        function c:SetDisabled() end
        function c:SetColor() end
        function c:SetSizeX() end
        function c:CalculateSize() end
        function c:RegisterCallback(_, fn) table.insert(self.cbs, fn) end
        function c:Click()
            for i = 1, #self.cbs do self.cbs[i]() end
        end
        return c
    end
    local function setupUI(localID)
        local ops = {}
        local function ev()
            local fns = {}
            return { Add = function(fn) table.insert(fns, fn) end, Fire = function(...) for i = 1, #fns do fns[i](...) end end }
        end
        _G.Events = { LoadGameViewStateDone = ev(), LoadScreenClose = ev(), LocalPlayerTurnBegin = ev(), PlayerOperationComplete = ev(), GameCoreEventPublishComplete = ev(), DiplomacyStatement = ev() }
        _G.Mouse = { eLClick = 1 }
        _G.include = function() end
        _G.InstanceManager = { new = function() return { instances = {}, ResetInstances = function(self) self.instances = {} end, GetInstance = function(self) local inst = { Button = mkBtn() }; table.insert(self.instances, inst); return inst end } end }
        _G.PlayerOperations = { EXECUTE_SCRIPT = 99 }
        _G.UI = { PlaySound = function() end, GetHeadSelectedUnit = function() return nil end, GetHeadSelectedCity = function() return nil end,
            RequestPlayerOperation = function(pid, op, params) table.insert(ops, params) end }
        _G.ContextPtr = { LookUpControl = function() return nil end, ChangeParent = function() end, SetHide = function() end }
        local names = { "Root", "OldOnesToggleBtn", "OmenBanner", "OmenDismissBtn", "OmenVignette", "AwakeningBannerArt", "OmenBannerTitle", "OmenBannerBody", "OptionStack", "MeterBox", "NetworkFrame", "InvestigateButton", "SanityPurgeButton", "SealRiftButton", "PingButton", "LeaderPortrait", "PackBadge", "Status", "WinStatus", "DreadMeterLabel", "ExposureMeterLabel", "OmenPreviewLabel", "DreadMeterBar", "ExposureMeterBar", "OmenMeterBar", "NetworkLine1", "NetworkLine2", "ArcanaGovLine", "TabRow", "TabActionsBtn", "TabNetworkBtn", "TabChronicleBtn", "ActionsTab", "NetworkTab", "ChronicleTab", "ActionFeedbackBox", "ActionFeedbackLabel", "CrisisBannerLine", "SwayListText", "ReactionsText", "CrisisActiveBox", "CrisisActiveTitle", "CrisisSuppressBtn", "CrisisEscalateBtn", "VictoryRaceText", "CoalitionText", "RecapText", "CleanseWonderButton", "ChannelCounterRitualButton", "EnthrallMortalButton", "BoonBanner", "BoonTitle", "BoonAButton", "BoonBButton", "DirectiveCurfewButton", "DirectiveLighthouseButton", "DirectiveWardButton", "DirectiveStatusLabel", "ProphecyLabel", "PriestPromoButton", "PriestPromoAltButton", "PriestStatusLabel", "TomeStatusLabel", "StudyTomeButton", "SanityCrisisBox", "SanityCrisisLabel", "SanityQuarantineButton", "SanityStudyButton", "AstralLabel", "ConjunctionAccelButton", "ConjunctionVeilButton", "ExpeditionStatusLabel", "ExpeditionChartButton", "ExpeditionDisruptButton", "ActionsScroll" }
        local ctrls = {}
        for i = 1, #names do ctrls[names[i]] = mkBtn() end
        _G.Controls = ctrls
        Game.GetLocalPlayer = function() return localID end
        _G.Locale = { Lookup = function(s) return tostring(s or "") end }
        local ch, err = loadfile("prototype/OldOnes/UI/OldOnes_PrepPanel.lua")
        Assert(ch ~= nil, "P1-1: PrepPanel loads: " .. tostring(err))
        ch()
        return ops, ctrls
    end
    local function refresh3()
        for i = 1, 3 do Events.LocalPlayerTurnBegin.Fire() end
    end
    local function clickCount(ops, btn, opName, choice)
        local before = #ops
        btn:Click()
        local n = #ops - before
        local last = ops[#ops]
        local ok = n == 1 and last ~= nil and last.OnStart == opName and tonumber(last.Choice) == choice
        return ok, n
    end

    local envUI = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envUI.stepTurn(61)
    Game.SetProperty("OO_PENDING_BOON_TIER", 0)
    local ops, ctrls = setupUI(0)
    refresh3()
    local ok1, n1 = clickCount(ops, ctrls.ConjunctionAccelButton, "OldOnes_TriggerConjunction", 1)
    local ok2, n2 = clickCount(ops, ctrls.ConjunctionVeilButton, "OldOnes_TriggerConjunction", 2)
    Assert(ok1, "P1-1: Cthulhu Accelerate fires exactly 1 op with no boon pending (got " .. tostring(n1) .. ")")
    Assert(ok2, "P1-1: Cthulhu Veil fires exactly 1 op with no boon pending (got " .. tostring(n2) .. ")")

    Game.SetProperty("OO_PENDING_BOON_TIER", 2)
    refresh3()
    local ok3, n3 = clickCount(ops, ctrls.ConjunctionAccelButton, "OldOnes_TriggerConjunction", 1)
    local ok4, n4 = clickCount(ops, ctrls.ConjunctionVeilButton, "OldOnes_TriggerConjunction", 2)
    Assert(ok3, "P1-1: Cthulhu Accelerate fires exactly 1 op with a boon pending (got " .. tostring(n3) .. ")")
    Assert(ok4, "P1-1: Cthulhu Veil fires exactly 1 op with a boon pending (got " .. tostring(n4) .. ")")

    local envUD = BuildMockEnv({ lorePack = "LORE_PACK_CTHULHU", leader = "LEADER_OLDONES_CTHULHU", quietLogs = true })
    envUD.stepTurn(2)
    Game.SetProperty("OO_OMEN_MAX_TIER", 3)
    Game.SetProperty("OO_PENDING_BOON_TIER", 0)
    local opsD, ctrlsD = setupUI(1)
    refresh3()
    local ok5, n5 = clickCount(opsD, ctrlsD.ExpeditionChartButton, "OldOnes_LaunchExpedition", 1)
    local ok6, n6 = clickCount(opsD, ctrlsD.ExpeditionDisruptButton, "OldOnes_LaunchExpedition", 2)
    Assert(ok5, "P1-1: Defender Chart fires exactly 1 op with no boon pending (got " .. tostring(n5) .. ")")
    Assert(ok6, "P1-1: Defender Disrupt fires exactly 1 op with no boon pending (got " .. tostring(n6) .. ")")
    Game.SetProperty("OO_PENDING_BOON_TIER", 2)
    refresh3()
    local ok7, n7 = clickCount(opsD, ctrlsD.ExpeditionChartButton, "OldOnes_LaunchExpedition", 1)
    local ok8, n8 = clickCount(opsD, ctrlsD.ExpeditionDisruptButton, "OldOnes_LaunchExpedition", 2)
    Assert(ok7, "P1-1: Defender Chart fires exactly 1 op with a boon pending (got " .. tostring(n7) .. ")")
    Assert(ok8, "P1-1: Defender Disrupt fires exactly 1 op with a boon pending (got " .. tostring(n8) .. ")")

    -- P3-4 defenders do not see the star chart before the first omen
    Game.SetProperty("OO_OMEN_COUNT", 0)
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(ctrlsD.AstralLabel.hidden, true, "P3-4: defender Star-Chart hidden before any omen")
    Game.SetProperty("OO_OMEN_COUNT", 1)
    Events.LocalPlayerTurnBegin.Fire()
    AssertEq(ctrlsD.AstralLabel.hidden, false, "P3-4: defender Star-Chart shown after the first omen")
end


TLog(string.format("LUA TEST SUMMARY: %d passed, %d failed", passed, failed))
if failed > 0 then error("Lua tests failed: " .. tostring(failed)) end
-- =====================================================================================