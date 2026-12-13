-- =====================================================================================
-- The Old Ones - gameplay script v2 (Gameplay context; runs on EVERY machine in lockstep).
-- UNTESTED: written without access to Civ VI. API names/arguments marked "TO VERIFY" are not
-- confirmed by the sources in docs/DESIGN.md (Research notes). Logs: Lua.log, lines tagged [OldOnes].
--
-- Multiplayer rules followed here (see DESIGN.md section 10):
--  * State changes happen only in this context, triggered by GameEvents (synced), never by UI events.
--  * Randomness only via Game.GetRandNum. No math.random / os.time.
--  * Fixed iteration order (numeric for-loops / ipairs / GameInfo order); never pairs() for gameplay.
--  * Persistent state lives in Game/Player properties (saved with the game, same on all machines).
--
-- Scaling rule (DESIGN.md section 2.3): all authored turn counts and costs are STANDARD speed, ~6 majors.
--   ScaleTurns(n)  = n * GameSpeeds.CostMultiplier / 100            (Online x0.5, Quick x0.67, Epic x1.5, Marathon x3)
--   ScaleByMajors(n) = n * clamp(0.4 + 0.1 * livingMajors, 0.6, 1.6)  (6 majors = x1.0)
-- =====================================================================================

local OO_CIV = "CIVILIZATION_OLDONES"
local DEFAULT_AWAKEN_TURN = 200      -- Standard-speed turns; scaled by game speed
local MAX_PLAYER_SLOTS = 63          -- iterate 0..62; Players[i] is nil for unused slots

local P_AWAKENED   = "OO_AWAKENED"          -- Game: 1 after awakening
local P_SITES      = "OO_SITES"             -- Game: "plotIndex;plotIndex;..."
local P_PING       = "OO_PING_COUNT"        -- Game: MP sync test counter
local P_WHISPERS   = "OO_WHISPERS"          -- Old Ones player: spendable preparation points
local P_DREAD      = "OO_DREAD"             -- Old Ones player: ritual resource
local P_EXPOSURE   = "OO_EXPOSURE"          -- Old Ones player: 0-100, how much the world suspects
local P_USES       = "OO_USES_"             -- Old Ones player: per prep option use counter
local P_CABAL_HOLD = "OO_CABAL_HOLD"        -- Old Ones player: consecutive turns the Concord has held
local P_CABAL_DEAD = "OO_CABAL_FORFEIT"     -- Old Ones player: 1 once the Cabal path is lost
local P_CHAN_START = "OO_CHANNEL_START"     -- Old Ones player: turn the ritual channel began (0 = none)
local P_CHAN_PLOT  = "OO_CHANNEL_PLOT"      -- Old Ones player: plot index of the channel
local P_LEADER_FMT = "OO_LEADERSWAY_"       -- Old Ones player: per target civ, 0-30
local P_SEEN_FMT   = "OO_SEEN_"             -- Old Ones player: 1 once civ N has sighted us

local g_OldOnesID = -1
local g_Pack = nil

local function Log(...)
    print("[OldOnes]", "T" .. tostring(Game.GetCurrentGameTurn()), ...)
end

-- ---------- scaling ----------
local function SpeedPercent()
    -- TO VERIFY: GameConfiguration.GetGameSpeedType() returns a hash usable as GameInfo.GameSpeeds[...] key.
    local ok, pct = pcall(function()
        return GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()].CostMultiplier
    end)
    if ok and type(pct) == "number" and pct > 0 then return pct end
    return 100
end

local function ScaleTurns(n)
    return math.max(1, math.floor(n * SpeedPercent() / 100 + 0.5))
end

local function CountLivingMajors()
    local n = 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if p ~= nil and p:IsMajor() and p:IsAlive() and i ~= g_OldOnesID then n = n + 1 end
    end
    return n
end

local function ScaleByMajors(n)
    local f = 0.4 + 0.1 * (CountLivingMajors() + 1)   -- +1: the Old Ones themselves count for table size
    if f < 0.6 then f = 0.6 end
    if f > 1.6 then f = 1.6 end
    return math.max(1, math.floor(n * f + 0.5))
end

-- ---------- setup helpers ----------
local function FindOldOnesPlayer()
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local cfg = PlayerConfigurations[i]
        local p = Players[i]
        if cfg ~= nil and p ~= nil and cfg:GetCivilizationTypeName() == OO_CIV then return i end
    end
    return -1
end

local function FindPack()
    for row in GameInfo.OldOnes_LorePacks() do
        if row.CivilizationType == OO_CIV then return row end
    end
    return nil
end

local function CfgNumber(key, default)
    -- TO VERIFY: GameConfiguration.GetValue reads a setup Parameter by ConfigurationId.
    local ok, v = pcall(function() return GameConfiguration.GetValue(key) end)
    if ok and type(v) == "number" then return v end
    return default
end

local function PathEnabled(key) return CfgNumber(key, 1) ~= 0 end

local function GetAwakenTurn()
    local v = CfgNumber("OLDONES_AWAKEN_TURN", DEFAULT_AWAKEN_TURN)
    if v <= 0 then v = DEFAULT_AWAKEN_TURN end
    return ScaleTurns(v)
end

local function IsAwakened() return (Game.GetProperty(P_AWAKENED) or 0) == 1 end
local function PNum(pPlayer, key) return pPlayer:GetProperty(key) or 0 end
local function GNum(key) return Game.GetProperty(key) or 0 end

local function SplitSites()
    local s = Game.GetProperty(P_SITES) or ""
    local out = {}
    for token in string.gmatch(s, "[^;]+") do table.insert(out, tonumber(token)) end
    return out
end

local function AddSite(plotIndex)
    local s = Game.GetProperty(P_SITES) or ""
    if s ~= "" then s = s .. ";" end
    Game.SetProperty(P_SITES, s .. tostring(plotIndex))
end

local function FindUnitOfType(pPlayer, unitTypeName)
    local wanted = GameInfo.Units[unitTypeName]
    if wanted == nil then return nil end
    for _, pUnit in pPlayer:GetUnits():Members() do
        if pUnit:GetType() == wanted.Index then return pUnit end
    end
    return nil
end

local function PlayerHasUnitOnPlot(playerID, plot)
    local units = Units.GetUnitsInPlot(plot)
    if units == nil then return false end
    for _, pUnit in ipairs(units) do
        if pUnit:GetOwner() == playerID then return true end
    end
    return false
end

local function SpawnUnit(playerID, unitTypeName, x, y)
    -- TO VERIFY: UnitManager.InitUnit(playerID, unitTypeName, x, y) returns the unit.
    local ok, unitOrErr = pcall(function() return UnitManager.InitUnit(playerID, unitTypeName, x, y) end)
    if not ok or unitOrErr == nil then
        Log("SpawnUnit FAILED", unitTypeName, x, y, tostring(unitOrErr))
        return nil
    end
    return unitOrErr
end

local function AddDread(n, why)
    local pPlayer = Players[g_OldOnesID]
    pPlayer:SetProperty(P_DREAD, PNum(pPlayer, P_DREAD) + n)
    Log("Dread +" .. n .. " (" .. why .. ") -> " .. PNum(pPlayer, P_DREAD))
end

local function AddExposure(n, why)
    local pPlayer = Players[g_OldOnesID]
    local v = math.max(0, math.min(100, PNum(pPlayer, P_EXPOSURE) + n))
    pPlayer:SetProperty(P_EXPOSURE, v)
    Log("Exposure " .. (n >= 0 and "+" or "") .. n .. " (" .. why .. ") -> " .. v)
end

-- ---------- risk A: hidden lair / non-elimination ----------
-- Nearest non-lake water plot to the start, ties broken by plot index (deterministic on all machines).
local function FindLairPlot(startPlot)
    local sx, sy = startPlot:GetX(), startPlot:GetY()
    local best, bestDist = nil, 999999
    for idx = 0, Map.GetPlotCount() - 1 do
        local plot = Map.GetPlotByIndex(idx)
        -- TO VERIFY: Plot:IsWater(), Plot:IsLake(), Map.GetPlotDistance(x1, y1, x2, y2).
        if plot ~= nil and plot:IsWater() and not plot:IsLake() then
            local d = Map.GetPlotDistance(sx, sy, plot:GetX(), plot:GetY())
            if d < bestDist then best, bestDist = plot, d end
        end
    end
    return best
end

-- Turn-1 setup: put the lair in the sea and remove the normal starting units (they would stand visibly on land).
local function EnsureLair()
    if (Game.GetProperty("OO_LAIR_PLACED") or 0) == 1 then return end
    local pPlayer = Players[g_OldOnesID]
    local start = pPlayer:GetStartingPlot()
    if start == nil then Log("No starting plot yet; will retry next turn"); return end
    local plot = FindLairPlot(start)
    if plot == nil then Log("No water on this map for the lair!"); return end
    local lair = SpawnUnit(g_OldOnesID, g_Pack.LairUnitType, plot:GetX(), plot:GetY())
    if lair == nil then return end
    Game.SetProperty("OO_LAIR_PLACED", 1)
    Log("Lair placed at", plot:GetX(), plot:GetY())
    local todo = {}
    for _, pUnit in pPlayer:GetUnits():Members() do table.insert(todo, pUnit) end
    for _, pUnit in ipairs(todo) do
        local t = GameInfo.Units[pUnit:GetType()].UnitType
        if string.sub(t, 1, 13) ~= "UNIT_OLDONES_" then
            Log("Removing starting unit", t)
            pcall(function() UnitManager.Kill(pUnit) end)
        end
    end
    SpawnUnit(g_OldOnesID, "UNIT_OLDONES_DEEP_ONE", plot:GetX(), plot:GetY())
end

local function AuditAlive()
    local pPlayer = Players[g_OldOnesID]
    local hasLair = FindUnitOfType(pPlayer, g_Pack.LairUnitType) ~= nil
    Log("ALIVE CHECK alive=" .. tostring(pPlayer:IsAlive()) .. " cities=" .. pPlayer:GetCities():GetCount() .. " lair=" .. tostring(hasLair))
end

-- ---------- isolation audit + sightings ----------
-- A "sighting" is the first time another civ has met the Old Ones (adjacent unit saw a hidden unit).
-- Prototype response: log, raise Exposure. The UI later suppresses the diplomacy screens (DESIGN.md section 5).
local function AuditIsolation()
    if IsAwakened() then return end
    local pPlayer = Players[g_OldOnesID]
    local pDiplo = pPlayer:GetDiplomacy()
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            if pDiplo:HasMet(i) and PNum(pPlayer, P_SEEN_FMT .. i) == 0 then
                pPlayer:SetProperty(P_SEEN_FMT .. i, 1)
                Log("SIGHTING: player " .. i .. " has met the Old Ones (human=" .. tostring(p:IsHuman()) .. ")")
                AddExposure(20, "sighted by " .. i)
            end
        end
    end
end

-- ---------- influence (Cabal path) ----------
local function InfluenceKey(ownerID, cityID) return "OO_INF_" .. ownerID .. "_" .. cityID end

local function GetInfluence(ownerID, cityID) return GNum(InfluenceKey(ownerID, cityID)) end

local function FindCityNearPlot(plot, capitalOnly)
    -- Returns ownerID, city of the first (player order, city order) foreign city within 1 tile of the plot.
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            for _, city in p:GetCities():Members() do
                if Map.GetPlotDistance(plot:GetX(), plot:GetY(), city:GetX(), city:GetY()) <= 1 then
                    if not capitalOnly then return i, city end
                    local cap = p:GetCities():GetCapitalCity()
                    if cap ~= nil and cap:GetID() == city:GetID() then return i, city end
                end
            end
        end
    end
    return nil, nil
end

-- Sway of one civ: share of its (capital-weighted) influence capacity that is filled, plus decaying leader whispers.
local function ComputeSway(civID)
    local p = Players[civID]
    local pPlayer = Players[g_OldOnesID]
    local cap = p:GetCities():GetCapitalCity()
    local have, maxv = 0, 0
    for _, city in p:GetCities():Members() do
        local w = 1
        if cap ~= nil and cap:GetID() == city:GetID() then w = 3 end
        have = have + w * GetInfluence(civID, city:GetID())
        maxv = maxv + w * g_Pack.MaxInfluenceLevel
    end
    local sway = 0
    if maxv > 0 then sway = math.floor(100 * have / maxv) end
    sway = sway + PNum(pPlayer, P_LEADER_FMT .. civID)
    return math.min(100, sway)
end

local function TickInfluence()
    local pPlayer = Players[g_OldOnesID]
    local tithe = 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            -- decay leader whispers by 1 per turn
            local lw = PNum(pPlayer, P_LEADER_FMT .. i)
            if lw > 0 then pPlayer:SetProperty(P_LEADER_FMT .. i, lw - 1) end
            for _, city in p:GetCities():Members() do
                local lvl = GetInfluence(i, city:GetID())
                if lvl > 0 then
                    tithe = tithe + lvl * g_Pack.TithePerInfluenceLevel
                    -- Purge: AI cities are purged by script. Human-owned cities rely on the Investigate action.
                    if not p:IsHuman() then
                        local chance = g_Pack.PurgeBasePercent + math.floor(PNum(pPlayer, P_EXPOSURE) * g_Pack.PurgePerExposure / 100)
                        if Game.GetRandNum(100, "OldOnes purge") < chance then
                            Game.SetProperty(InfluenceKey(i, city:GetID()), lvl - 1)
                            Log("PURGE: AI player " .. i .. " city " .. city:GetID() .. " influence -> " .. (lvl - 1))
                        end
                    end
                end
            end
        end
    end
    if tithe > 0 then AddDread(tithe, "tithe from influenced cities") end
end

-- ---------- Dread harvesting (Ritual path) ----------
local function HarvestSourceFor(plot)
    local terrain = GameInfo.Terrains[plot:GetTerrainType()]
    local feature = nil
    if plot:GetFeatureType() ~= -1 then feature = GameInfo.Features[plot:GetFeatureType()] end
    for row in GameInfo.OldOnes_HarvestSources() do
        if row.LorePackType == g_Pack.LorePackType then
            if row.SourceKind == "TERRAIN" and terrain ~= nil and terrain.TerrainType == row.SourceType then return row end
            if row.SourceKind == "FEATURE" and feature ~= nil and feature.FeatureType == row.SourceType then return row end
            if row.SourceKind == "NATURAL_WONDER" and feature ~= nil and feature.NaturalWonder then return row end
        end
    end
    return nil
end

local function TickHarvest()
    if IsAwakened() then return end
    local pPlayer = Players[g_OldOnesID]
    local total = 0
    for _, pUnit in pPlayer:GetUnits():Members() do
        local typeName = GameInfo.Units[pUnit:GetType()].UnitType
        if typeName == "UNIT_OLDONES_DEEP_ONE" then    -- only Deep Ones harvest in the prototype
            local plot = Map.GetPlot(pUnit:GetX(), pUnit:GetY())
            local row = HarvestSourceFor(plot)
            if row ~= nil then
                local key = "OO_H_" .. plot:GetIndex()
                local used = GNum(key)
                if used < ScaleTurns(row.DepletionTurns) then
                    Game.SetProperty(key, used + 1)
                    total = total + row.DreadPerTurn
                end
            end
        end
    end
    if total > 0 then AddDread(total, "harvest") end
end

-- Dread from raids. TO VERIFY: GameEvents.OnPillage argument order; we assume the pillager's playerID is first.
local function OnPillage(playerID)
    if g_OldOnesID < 0 or playerID ~= g_OldOnesID then return end
    for row in GameInfo.OldOnes_DreadEvents() do
        if row.LorePackType == g_Pack.LorePackType and row.EventType == "PILLAGE" then AddDread(row.Dread, "raid") end
    end
end

-- ---------- preparation steps ----------
local function GrantWhispers(turn)
    local n = ScaleTurns(g_Pack.WhisperEveryNTurns)
    if n <= 0 or (turn % n) ~= 0 then return end
    local pPlayer = Players[g_OldOnesID]
    local pts = PNum(pPlayer, P_WHISPERS) + g_Pack.WhispersPerStep
    pPlayer:SetProperty(P_WHISPERS, pts)
    Log("Whispers now", pts, "(cadence every " .. n .. " turns)")
end

local function SiteCap()
    return math.max(3, CountLivingMajors())    -- more civs, more targets: scale with table size
end

-- Called by UI.RequestPlayerOperation(..., EXECUTE_SCRIPT, {OnStart="OldOnes_DoPrep", ...}); runs on every machine.
-- Validate EVERYTHING: the request comes from a client.
local function ApplyPrep(playerID, optionType, x, y)
    if playerID ~= g_OldOnesID then Log("DoPrep rejected: not the Old Ones player", playerID); return false end
    if IsAwakened() then Log("DoPrep rejected: already awakened"); return false end
    local row = GameInfo.OldOnes_PrepOptions[optionType]
    if row == nil or row.LorePackType ~= g_Pack.LorePackType then
        Log("DoPrep rejected: unknown option", tostring(optionType)); return false
    end
    local pPlayer = Players[playerID]
    local pts = PNum(pPlayer, P_WHISPERS)
    if pts < row.Cost then Log("DoPrep rejected: not enough Whispers", pts, row.Cost); return false end
    local usesKey = P_USES .. row.PrepOptionType
    local uses = PNum(pPlayer, usesKey)
    local maxUses = row.MaxUses
    if row.Kind == "MARK_SITE" then maxUses = SiteCap() end
    if maxUses > 0 and uses >= maxUses then Log("DoPrep rejected: max uses", row.PrepOptionType); return false end
    local plot = nil
    if x ~= nil and y ~= nil and x >= 0 and y >= 0 then plot = Map.GetPlot(x, y) end

    local applied = false
    if row.Kind == "SPAWN_UNIT" then
        local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
        if lair ~= nil and row.UnitType ~= nil then
            applied = SpawnUnit(playerID, row.UnitType, lair:GetX(), lair:GetY()) ~= nil
        end
    elseif row.Kind == "MARK_SITE" then
        if plot ~= nil and plot:IsWater() and PlayerHasUnitOnPlot(playerID, plot) then
            AddSite(plot:GetIndex()); applied = true
        else Log("DoPrep MARK_SITE rejected: need a water plot with one of our units") end
    elseif row.Kind == "DREAD" then
        AddDread(row.Amount, "dreams"); applied = true
    elseif row.Kind == "INFILTRATE" then
        if plot ~= nil and PlayerHasUnitOnPlot(playerID, plot) and PathEnabled("OLDONES_PATH_CABAL") then
            local owner, city = FindCityNearPlot(plot, false)
            if city ~= nil then
                local lvl = GetInfluence(owner, city:GetID())
                if lvl < g_Pack.MaxInfluenceLevel then
                    Game.SetProperty(InfluenceKey(owner, city:GetID()), lvl + 1)
                    Log("INFILTRATE player " .. owner .. " city " .. city:GetID() .. " influence -> " .. (lvl + 1))
                    applied = true
                else Log("DoPrep INFILTRATE rejected: city already at max influence") end
            else Log("DoPrep INFILTRATE rejected: no foreign city within 1 tile") end
        else Log("DoPrep INFILTRATE rejected: Cabal path off or no unit on that plot") end
    elseif row.Kind == "LEADER_DREAM" then
        if plot ~= nil and PlayerHasUnitOnPlot(playerID, plot) then
            local owner, city = FindCityNearPlot(plot, true)
            if city ~= nil then
                local key = P_LEADER_FMT .. owner
                pPlayer:SetProperty(key, math.min(30, PNum(pPlayer, key) + row.Amount))
                Log("LEADER_DREAM player " .. owner .. " -> " .. PNum(pPlayer, key)); applied = true
            else Log("DoPrep LEADER_DREAM rejected: no foreign capital within 1 tile") end
        end
    end

    if applied then
        pPlayer:SetProperty(P_WHISPERS, pts - row.Cost)
        pPlayer:SetProperty(usesKey, uses + 1)
        Log("DoPrep applied", row.PrepOptionType, "Whispers left", pts - row.Cost)
    end
    return applied
end

local function OnDoPrep(playerID, params)
    if params == nil or params.OptionType == nil then Log("DoPrep rejected: no option"); return end
    ApplyPrep(playerID, params.OptionType, tonumber(params.X), tonumber(params.Y))
end

-- Counterplay for HUMAN civs: pay gold to search one of your own cities. Also called Investigate in the UI.
-- TO VERIFY: Player:GetTreasury():GetGoldBalance() / ChangeGoldBalance(n).
local function OnInvestigate(playerID, params)
    if g_OldOnesID < 0 or playerID == g_OldOnesID or IsAwakened() then return end
    local p = Players[playerID]
    if p == nil or params == nil then return end
    local x, y = tonumber(params.X), tonumber(params.Y)
    if x == nil or y == nil then return end
    for _, city in p:GetCities():Members() do
        if city:GetX() == x and city:GetY() == y then
            local cost = ScaleTurns(100)   -- gold cost scales with game speed like other costs
            local okG, gold = pcall(function() return p:GetTreasury():GetGoldBalance() end)
            if not okG or gold < cost then Log("Investigate rejected: not enough gold", tostring(gold), cost); return end
            pcall(function() p:GetTreasury():ChangeGoldBalance(-cost) end)
            local lvl = GetInfluence(playerID, city:GetID())
            if lvl > 0 then
                Game.SetProperty(InfluenceKey(playerID, city:GetID()), 0)
                AddExposure(10, "investigation by " .. playerID .. " found a cell")
                Log("INVESTIGATE: player " .. playerID .. " purged city " .. city:GetID() .. " (was level " .. lvl .. ")")
            else
                Log("INVESTIGATE: player " .. playerID .. " city " .. city:GetID() .. " clean")
            end
            return
        end
    end
end

-- Risk C test hook: any player can press "Ping"; every machine should log the SAME counter and roll.
local function OnPing(playerID, params)
    local n = GNum(P_PING) + 1
    Game.SetProperty(P_PING, n)
    local roll = Game.GetRandNum(1000, "OldOnes ping")
    Log("PING from player " .. tostring(playerID) .. " count=" .. n .. " roll=" .. tostring(roll) ..
        " nonce=" .. tostring(params and params.Nonce))
end

-- ---------- AI-controlled Old Ones ("Autopilot", MVP stub; see DESIGN.md section 4.3) ----------
-- If nobody human holds the Old Ones, a deterministic policy spends Whispers in the Lua script.
-- Units are left to the engine AI (TO VERIFY how it treats hidden units). Awakening works as normal.
local function Autopilot()
    local pPlayer = Players[g_OldOnesID]
    if pPlayer:IsHuman() then return end
    local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
    if lair ~= nil and #SplitSites() == 0 then
        AddSite(Map.GetPlot(lair:GetX(), lair:GetY()):GetIndex())   -- the lair itself is always a site
    end
    local guard = 0
    while PNum(pPlayer, P_WHISPERS) >= 1 and guard < 5 do
        guard = guard + 1
        local pick = Game.GetRandNum(2, "OldOnes autopilot")
        local opt = (pick == 0) and "PREP_CTHULHU_DEEP_ONE" or "PREP_CTHULHU_DREAMS"
        if not ApplyPrep(g_OldOnesID, opt, -1, -1) then break end
    end
end

-- ---------- awakening ----------
local function RaiseLair(pPlayer)
    local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
    if lair == nil then Log("RaiseLair: no lair unit"); return end
    local x, y = lair:GetX(), lair:GetY()
    local plot = Map.GetPlot(x, y)
    local terrain = GameInfo.Terrains[g_Pack.RisenTerrainType]
    -- TO VERIFY: TerrainBuilder.SetTerrainType works mid-game and redraws on all clients.
    local okT, errT = pcall(function() TerrainBuilder.SetTerrainType(plot, terrain.Index) end)
    Log("RaiseLair terrain change ok=" .. tostring(okT), tostring(errT))
    -- TO VERIFY: PlayerCities:Create(x, y) founds a city in Gameplay context.
    local okC, city = pcall(function() return pPlayer:GetCities():Create(x, y) end)
    Log("RaiseLair city create ok=" .. tostring(okC), tostring(city))
    if okC and city ~= nil then pcall(function() UnitManager.Kill(lair) end) end
end

local function EmergeAtSites()
    local sites = SplitSites()
    for _, plotIndex in ipairs(sites) do
        local plot = Map.GetPlotByIndex(plotIndex)
        if plot ~= nil then
            -- Dread bonus: every 50 Dread stored adds one extra Spawn at the first site (Conquest path synergy).
            for row in GameInfo.OldOnes_EmergenceSpawns() do
                if row.LorePackType == g_Pack.LorePackType then
                    for _ = 1, row.CountPerSite do
                        local ok, err = pcall(function()
                            return UnitManager.InitUnitValidAdjacentHex(g_OldOnesID, row.UnitType, plot:GetX(), plot:GetY())
                        end)
                        if not ok then
                            Log("Emerge fallback at site", plotIndex, tostring(err))
                            SpawnUnit(g_OldOnesID, row.UnitType, plot:GetX(), plot:GetY())
                        end
                    end
                end
            end
        end
    end
    local bonus = math.floor(PNum(Players[g_OldOnesID], P_DREAD) / 50)
    if bonus > 0 and #sites > 0 then
        local plot = Map.GetPlotByIndex(sites[1])
        for _ = 1, math.min(bonus, 6) do SpawnUnit(g_OldOnesID, "UNIT_OLDONES_SPAWN", plot:GetX(), plot:GetY()) end
        Log("Dread bonus Spawn at first site:", math.min(bonus, 6))
    end
    Log("Emergence done at " .. #sites .. " sites")
end

local function UpgradeHiddenUnits(pPlayer)
    local todo = {}
    for _, pUnit in pPlayer:GetUnits():Members() do table.insert(todo, pUnit) end
    for _, pUnit in ipairs(todo) do
        local typeName = GameInfo.Units[pUnit:GetType()].UnitType
        for row in GameInfo.OldOnes_AwakenUpgrades() do
            if row.LorePackType == g_Pack.LorePackType and row.FromUnitType == typeName then
                if SpawnUnit(g_OldOnesID, row.ToUnitType, pUnit:GetX(), pUnit:GetY()) ~= nil then
                    pcall(function() UnitManager.Kill(pUnit) end)
                end
            end
        end
    end
end

local function DeclareWarOnAll(pPlayer)
    local pDiplo = pPlayer:GetDiplomacy()
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            -- TO VERIFY: SetHasMet(otherID), DeclareWarOn(otherID[, warType]), NeverMakePeaceWith(otherID) argument lists.
            pcall(function() if not pDiplo:HasMet(i) then pDiplo:SetHasMet(i) end end)
            local ok, err = pcall(function() pDiplo:DeclareWarOn(i) end)
            pcall(function() pDiplo:NeverMakePeaceWith(i) end)
            Log("War on " .. i .. " (human=" .. tostring(p:IsHuman()) .. ") ok=" .. tostring(ok), tostring(err))
        end
    end
end

local function Catastrophe()
    if GameInfo.RandomEvents == nil then Log("No RandomEvents table (no Gathering Storm?) - skipping catastrophe"); return end
    local targets = {}
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() then
            for _, city in p:GetCities():Members() do
                local plot = Map.GetPlot(city:GetX(), city:GetY())
                if plot ~= nil and plot:IsCoastalLand() then table.insert(targets, plot) end   -- TO VERIFY: IsCoastalLand
            end
        end
    end
    for row in GameInfo.OldOnes_Catastrophes() do
        local ev = GameInfo.RandomEvents[row.RandomEventType]
        if row.LorePackType == g_Pack.LorePackType and ev ~= nil and #targets > 0 then
            for _ = 1, row.Count do
                local plot = targets[Game.GetRandNum(#targets, "OldOnes catastrophe") + 1]
                -- TO VERIFY: the argument table GameRandomEvents.ApplyEvent expects.
                local kEvent = { EventType = ev.Index, X = plot:GetX(), Y = plot:GetY() }
                local ok, err = pcall(function() GameRandomEvents.ApplyEvent(kEvent) end)
                Log("Catastrophe " .. row.RandomEventType .. " at " .. plot:GetX() .. "," .. plot:GetY() .. " ok=" .. tostring(ok), tostring(err))
            end
        end
    end
end

local function DoAwaken(reason)
    local pPlayer = Players[g_OldOnesID]
    Game.SetProperty(P_AWAKENED, 1)             -- first, so a partial failure never re-runs the event
    pPlayer:SetProperty(P_CABAL_DEAD, 1)        -- manifesting forfeits the Cabal path
    pPlayer:SetProperty(P_CABAL_HOLD, 0)
    Log("=== THE OLD ONES AWAKEN (" .. tostring(reason) .. "); Cabal path forfeited ===")
    EmergeAtSites()
    UpgradeHiddenUnits(pPlayer)
    RaiseLair(pPlayer)
    DeclareWarOnAll(pPlayer)
    Catastrophe()
end

-- ---------- win paths (prototype: log only; SetWinningTeam stays disabled until tested) ----------
local function Win(pathName)
    Log("*** OLD ONES VICTORY CONDITION MET: " .. pathName .. " ***")
    -- TO VERIFY: Game.SetWinningTeam(teamID, victoryTypeIndex). Needs a Victories row (milestone 3).
    -- Game.SetWinningTeam(Players[g_OldOnesID]:GetTeam(), GameInfo.Victories["VICTORY_OLDONES_" .. pathName].Index)
end

local function CheckCabal()
    local pPlayer = Players[g_OldOnesID]
    if not PathEnabled("OLDONES_PATH_CABAL") or PNum(pPlayer, P_CABAL_DEAD) == 1 or IsAwakened() then return end
    local living, aligned = 0, 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            living = living + 1
            local sway = ComputeSway(i)
            if sway >= g_Pack.CabalAlignedSway then aligned = aligned + 1 end
            Log("Sway civ " .. i .. " = " .. sway)
        end
    end
    local need = math.ceil(living * g_Pack.CabalAlignedPercent / 100)
    local exposure = PNum(pPlayer, P_EXPOSURE)
    if living > 0 and aligned >= need and exposure < g_Pack.CabalExposureLimit then
        local hold = PNum(pPlayer, P_CABAL_HOLD) + 1
        pPlayer:SetProperty(P_CABAL_HOLD, hold)
        Log("CONCORD holding " .. hold .. "/" .. ScaleTurns(g_Pack.CabalHoldTurns) .. " (aligned " .. aligned .. "/" .. need .. " needed of " .. living .. ")")
        if hold >= ScaleTurns(g_Pack.CabalHoldTurns) then Win("CABAL") end
    else
        if PNum(pPlayer, P_CABAL_HOLD) > 0 then Log("CONCORD broken") end
        pPlayer:SetProperty(P_CABAL_HOLD, 0)
        Log("Cabal: aligned " .. aligned .. "/" .. need .. " needed of " .. living .. ", exposure " .. exposure)
    end
end

local function CheckRitual()
    local pPlayer = Players[g_OldOnesID]
    if not PathEnabled("OLDONES_PATH_RITUAL") then return end
    local target = ScaleByMajors(ScaleTurns(g_Pack.RitualDreadTarget))
    local dread = PNum(pPlayer, P_DREAD)
    local start = PNum(pPlayer, P_CHAN_START)
    local turn = Game.GetCurrentGameTurn()
    if start == 0 then
        if dread >= target then
            local sites = SplitSites()
            if #sites == 0 then Log("Ritual ready (" .. dread .. "/" .. target .. ") but no site prepared"); return end
            pPlayer:SetProperty(P_CHAN_START, turn)
            pPlayer:SetProperty(P_CHAN_PLOT, sites[1])
            Log("RITUAL CHANNEL BEGINS at plot " .. sites[1] .. " - site is revealed to everyone (UI notification: milestone 3)")
        else
            Log("Ritual progress Dread " .. dread .. "/" .. target)
        end
        return
    end
    local plot = Map.GetPlotByIndex(PNum(pPlayer, P_CHAN_PLOT))
    -- Interruption: any non-Old-Ones unit standing on the channel plot.
    local units = Units.GetUnitsInPlot(plot)
    if units ~= nil then
        for _, u in ipairs(units) do
            if u:GetOwner() ~= g_OldOnesID then
                pPlayer:SetProperty(P_DREAD, math.floor(dread / 2))
                pPlayer:SetProperty(P_CHAN_START, 0)
                Log("RITUAL INTERRUPTED by player " .. u:GetOwner() .. "; Dread halved")
                return
            end
        end
    end
    local need = ScaleTurns(g_Pack.RitualChannelTurns)
    Log("Ritual channel " .. (turn - start) .. "/" .. need)
    if turn - start >= need and PlayerHasUnitOnPlot(g_OldOnesID, plot) then Win("RITUAL") end
end

local function CheckConquest()
    if not PathEnabled("OLDONES_PATH_CONQUEST") or not IsAwakened() then return end
    local own, total = 0, 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if p ~= nil and p:IsMajor() and p:GetCities():GetOriginalCapitalCity() ~= nil then
            total = total + 1   -- TO VERIFY: original-capital lookup; prototype counts current holders
        end
    end
    Log("Conquest check: prototype logs only (capitals held " .. own .. " of " .. total .. ")")
end

-- ---------- event wiring ----------
local function OnGameTurnStarted(turn)
    if g_OldOnesID < 0 then return end
    EnsureLair()
    AuditAlive()
    local pPlayer = Players[g_OldOnesID]
    -- Exposure cools slowly
    local ex = PNum(pPlayer, P_EXPOSURE)
    if ex > 0 and (turn % 3) == 0 then pPlayer:SetProperty(P_EXPOSURE, ex - 1) end
    if not IsAwakened() then
        AuditIsolation()
        GrantWhispers(turn)
        if not pPlayer:IsHuman() then Autopilot() end
        TickHarvest()
        TickInfluence()
        CheckCabal()
        CheckRitual()
        if turn >= GetAwakenTurn() then DoAwaken("scheduled turn " .. GetAwakenTurn()) end
    else
        CheckRitual()
        CheckConquest()
    end
end

local function Initialize()
    GameEvents.OldOnes_Ping.Add(OnPing)            -- works even without an Old Ones player (MP sync test)
    GameEvents.OldOnes_Investigate.Add(OnInvestigate)
    g_OldOnesID = FindOldOnesPlayer()
    g_Pack = FindPack()
    if g_OldOnesID < 0 or g_Pack == nil then
        print("[OldOnes] No Old Ones player or lore pack in this game; script idle.")
        return
    end
    if CfgNumber("OLDONES_MODE", 1) == 0 then
        print("[OldOnes] WARNING: the Old Ones civ is in the game but the 'The Old Ones' setup option is OFF; stealth rules are missing.")
    end
    if not Players[g_OldOnesID]:IsHuman() then
        print("[OldOnes] NOTE: the Old Ones are AI-controlled; Autopilot stub will spend Whispers (boss mode).")
    end
    print("[OldOnes] Old Ones player = " .. g_OldOnesID .. ", pack = " .. g_Pack.LorePackType ..
          ", awaken turn = " .. GetAwakenTurn() .. ", speed% = " .. SpeedPercent())
    GameEvents.OnGameTurnStarted.Add(OnGameTurnStarted)
    GameEvents.OldOnes_DoPrep.Add(OnDoPrep)
    GameEvents.OnPillage.Add(OnPillage)
    local ok, err = pcall(EnsureLair)
    if not ok then Log("EnsureLair at load failed (will retry on turn start):", tostring(err)) end
end

Initialize()
