-- =====================================================================================
-- The Old Ones - gameplay script v3 (Gameplay context; runs on EVERY machine in lockstep).
-- UNTESTED in live Civ VI; verified offline against mocked Civ VI APIs (tests/test_gameplay.lua).
-- API names/arguments marked "TO VERIFY" are not yet confirmed in a live Civ VI session.
-- Logs: Lua.log, lines tagged [OldOnes].
--
-- Multiplayer rules followed here:
--  * State changes happen only in this context, triggered by GameEvents (synced), never by UI events.
--  * Randomness only via Game.GetRandNum. No math.random / os.time.
--  * Fixed iteration order (numeric for-loops / ipairs / GameInfo order); never pairs() for gameplay.
--  * Persistent state lives in Game/Player properties (saved with the game, same on all machines).
--
-- Scaling rule: all authored turn counts and costs are STANDARD speed, ~6 majors.
--   ScaleTurns(n)    = n * GameSpeeds.CostMultiplier / 100          (Online x0.5, Quick x0.67, Epic x1.5, Marathon x3)
--   ScaleByMajors(n) = n * clamp(0.4 + 0.1 * totalMajors, 0.6, 1.6) (6 majors = x1.0)
-- =====================================================================================

if include ~= nil then
    include("OldOnes_Omens.lua")
end

local OO_CIV = "CIVILIZATION_OLDONES"
local DEFAULT_AWAKEN_TURN = 200      -- Standard-speed turns; scaled by game speed
local MAX_PLAYER_SLOTS = 63          -- iterate 0..62; Players[i] is nil for unused slots

local P_AWAKENED       = "OO_AWAKENED"          -- Game: 1 after awakening
local P_AWAKEN_TURN    = "OO_AWAKEN_ACTUAL_TURN"-- Game: turn Awakening occurred
local P_AWAKEN_WAVE    = "OO_AWAKEN_WAVE_DONE"  -- Game: highest emergence wave spawned (1..AwakenWaveCount)
local P_AWAKEN_BANNER  = "OO_AWAKEN_BANNER_TURN"-- Game: turn to trigger UI awakening banner/horn
local P_SITES          = "OO_SITES"             -- Game: "plotIndex;plotIndex;..."
local P_RIFTS          = "OO_RIFTS"             -- Game: "plotIndex;plotIndex;..." (Abyssal Rifts for Sunken Age)
local P_SUNKEN_CO2     = "OO_SUNKEN_CO2"        -- Game: accumulated climate/flood pressure from Rifts & Omens
local P_FLOOD_PCT      = "OO_FLOOD_PCT"         -- Game: 0..100 effective coastal flood percentage
local P_SUNKEN_HOLD    = "OO_SUNKEN_HOLD"       -- Old Ones player: consecutive turns Sunken Age threshold held
local P_DREAM_HOLD     = "OO_DREAM_HOLD"        -- Old Ones player: consecutive turns Dreaming threshold held
local P_PING           = "OO_PING_COUNT"        -- Game: MP sync test counter
local P_WINNER_TEAM    = "OO_WINNER_TEAM"       -- Game: winning team ID (offline test & victory log)
local P_WINNER_PATH    = "OO_WINNER_PATH"       -- Game: winning path name
local P_WHISPERS       = "OO_WHISPERS"          -- Old Ones player: spendable preparation points
local P_DREAD          = "OO_DREAD"             -- Old Ones player: ritual resource
local P_EXPOSURE       = "OO_EXPOSURE"          -- Old Ones player: 0-100, how much the world suspects
local P_USES           = "OO_USES_"             -- Old Ones player: per prep option use counter
local P_CABAL_HOLD     = "OO_CABAL_HOLD"        -- Old Ones player: consecutive turns the Concord has held
local P_CABAL_DEAD     = "OO_CABAL_FORFEIT"     -- Old Ones player: 1 once the Cabal path is lost
local P_CHAN_START     = "OO_CHANNEL_START"     -- Old Ones player: turn the ritual channel began (0 = none)
local P_CHAN_PLOT      = "OO_CHANNEL_PLOT"      -- Old Ones player: plot index of the channel
local P_LEADER_FMT     = "OO_LEADERSWAY_"       -- Old Ones player: per target civ, 0-30
local P_SEEN_FMT       = "OO_SEEN_"             -- Old Ones player: 1 once civ N has sighted us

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

local function IsWinPathEnabled(winType)
    if g_Pack == nil then return false end
    if GameInfo.OldOnes_WinConditions ~= nil then
        for row in GameInfo.OldOnes_WinConditions() do
            if row.LorePackType == g_Pack.LorePackType and row.WinConditionType == winType then
                if (row.EnabledByDefault or 0) == 0 and CfgNumber(row.ConfigKey, 0) == 0 then return false end
                return CfgNumber(row.ConfigKey, row.EnabledByDefault or 1) ~= 0
            end
        end
        return false
    end
    -- Fallback if OldOnes_WinConditions table not present
    return CfgNumber("OLDONES_PATH_" .. string.gsub(winType, "^WIN_", ""), 1) ~= 0
end

local function GetAwakenTurn()
    local v = CfgNumber("OLDONES_AWAKEN_TURN", DEFAULT_AWAKEN_TURN)
    if v <= 0 then v = DEFAULT_AWAKEN_TURN end
    return ScaleTurns(v)
end

local function IsAwakened() return (Game.GetProperty(P_AWAKENED) or 0) == 1 end
local function PNum(pPlayer, key) return pPlayer:GetProperty(key) or 0 end
local function GNum(key) return Game.GetProperty(key) or 0 end

local function SplitList(propKey)
    local s = Game.GetProperty(propKey) or ""
    local out = {}
    for token in string.gmatch(s, "[^;]+") do table.insert(out, tonumber(token)) end
    return out
end

local function SaveList(propKey, list)
    local parts = {}
    for i = 1, #list do parts[i] = tostring(list[i]) end
    Game.SetProperty(propKey, table.concat(parts, ";"))
end

local function SplitSites() return SplitList(P_SITES) end
local function SplitRifts() return SplitList(P_RIFTS) end

local function AddToListUnique(propKey, plotIndex)
    local list = SplitList(propKey)
    for i = 1, #list do
        if list[i] == plotIndex then return false end
    end
    table.insert(list, plotIndex)
    SaveList(propKey, list)
    return true
end

local function RemoveFromList(propKey, plotIndex)
    local list = SplitList(propKey)
    local out = {}
    local removed = false
    for i = 1, #list do
        if list[i] == plotIndex and not removed then
            removed = true
        else
            table.insert(out, list[i])
        end
    end
    if removed then SaveList(propKey, out) end
    return removed
end

local function AddSite(plotIndex) return AddToListUnique(P_SITES, plotIndex) end
local function AddRift(plotIndex) return AddToListUnique(P_RIFTS, plotIndex) end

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

-- ---------- influence (Cabal) & madness (The Dreaming) ----------
local function InfluenceKey(ownerID, cityID) return "OO_INF_" .. ownerID .. "_" .. cityID end
local function MadnessKey(ownerID, cityID)   return "OO_MAD_" .. ownerID .. "_" .. cityID end

local function GetInfluence(ownerID, cityID) return GNum(InfluenceKey(ownerID, cityID)) end
local function GetMadness(ownerID, cityID)   return GNum(MadnessKey(ownerID, cityID)) end

local function AddMadness(ownerID, cityID, delta, why)
    local cur = GetMadness(ownerID, cityID)
    local nxt = math.max(0, math.min(100, cur + delta))
    Game.SetProperty(MadnessKey(ownerID, cityID), nxt)
    Log("Madness civ " .. ownerID .. " city " .. cityID .. " " .. (delta >= 0 and "+" or "") .. delta ..
        " (" .. tostring(why) .. ") -> " .. nxt)
    return nxt
end

local function CityHasPsychicDistrict(city)
    -- TO VERIFY: City:GetDistricts():HasDistrict(districtIndex) in Civ VI Gameplay context.
    local ok, has = pcall(function()
        local dists = city:GetDistricts()
        if dists == nil then return false end
        local theater = GameInfo.Districts and GameInfo.Districts["DISTRICT_THEATER"]
        local holy = GameInfo.Districts and GameInfo.Districts["DISTRICT_HOLY_SITE"]
        if theater ~= nil and dists:HasDistrict(theater.Index) then return true end
        if holy ~= nil and dists:HasDistrict(holy.Index) then return true end
        return false
    end)
    return ok and has == true
end

local function FindCityNearPlot(plot, capitalOnly)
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

local function ComputeAverageSway()
    local sum, cnt = 0, 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            sum = sum + ComputeSway(i)
            cnt = cnt + 1
        end
    end
    if cnt == 0 then return 0 end
    return math.floor(sum / cnt)
end

local function ComputeMadnessStats()
    local totalCities, dreamingCities, sumMadness = 0, 0, 0
    local thresh = g_Pack.DreamingCityThreshold or 75
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            for _, city in p:GetCities():Members() do
                totalCities = totalCities + 1
                local m = GetMadness(i, city:GetID())
                sumMadness = sumMadness + m
                if m >= thresh then dreamingCities = dreamingCities + 1 end
            end
        end
    end
    local avg = (totalCities > 0) and math.floor(sumMadness / totalCities) or 0
    return totalCities, dreamingCities, avg
end

local function TickInfluenceAndMadness()
    local pPlayer = Players[g_OldOnesID]
    local tithe = 0
    local decay = g_Pack.DreamingMadnessDecay or 1
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            local lw = PNum(pPlayer, P_LEADER_FMT .. i)
            if lw > 0 then pPlayer:SetProperty(P_LEADER_FMT .. i, lw - 1) end
            for _, city in p:GetCities():Members() do
                local cid = city:GetID()
                local lvl = GetInfluence(i, cid)
                if lvl > 0 then
                    tithe = tithe + lvl * g_Pack.TithePerInfluenceLevel
                    -- Synergy: influenced cities passively accumulate eldritch Madness.
                    AddMadness(i, cid, lvl * 2, "influence spread")
                    if not p:IsHuman() then
                        local chance = g_Pack.PurgeBasePercent + math.floor(PNum(pPlayer, P_EXPOSURE) * g_Pack.PurgePerExposure / 100)
                        if Game.GetRandNum(100, "OldOnes purge") < chance then
                            Game.SetProperty(InfluenceKey(i, cid), lvl - 1)
                            Log("PURGE: AI player " .. i .. " city " .. cid .. " influence -> " .. (lvl - 1))
                        end
                    end
                else
                    -- Uninfluenced cities slowly recover sanity unless reinforced by Dream-Weaving or Omens.
                    local m = GetMadness(i, cid)
                    if m > 0 then
                        Game.SetProperty(MadnessKey(i, cid), math.max(0, m - decay))
                    end
                end
                -- AI sanity purge counterplay when Madness is high
                local curM = GetMadness(i, cid)
                if not p:IsHuman() and curM >= 40 then
                    local purgeChance = math.floor(curM / 20) + math.floor(PNum(pPlayer, P_EXPOSURE) / 10)
                    if Game.GetRandNum(100, "OldOnes AI sanity purge") < purgeChance then
                        AddMadness(i, cid, -35, "AI sanity purge")
                    end
                end
            end
        end
    end
    if tithe > 0 then AddDread(tithe, "tithe from influenced cities") end
end

-- ---------- The Sunken Age (climate / coastal flood progression) ----------
local function AddClimatePressure(amount, why)
    local cur = GNum(P_SUNKEN_CO2) + amount
    Game.SetProperty(P_SUNKEN_CO2, cur)
    -- TO VERIFY: GameClimate.AddCO2 or equivalent Gathering Storm API.
    if GameClimate ~= nil and GameClimate.AddCO2 ~= nil then
        pcall(function() GameClimate.AddCO2(amount) end)
    end
    Log("Climate pressure +" .. amount .. " (" .. tostring(why) .. ") -> " .. cur)
end

local function ComputeCoastalFloodPercent()
    -- If Gathering Storm exposes flooded coastal tile counts, combine with scripted Abyssal Rift pressure.
    local totalCoastal, floodedCoastal = 0, 0
    if Map ~= nil and Map.GetPlotCount ~= nil then
        for idx = 0, Map.GetPlotCount() - 1 do
            local plot = Map.GetPlotByIndex(idx)
            if plot ~= nil and plot:IsCoastalLand() then
                totalCoastal = totalCoastal + 1
                local okF, isF = pcall(function() return plot.IsFlooded ~= nil and plot:IsFlooded() end)
                if okF and isF then floodedCoastal = floodedCoastal + 1 end
            end
        end
    end
    local enginePct = (totalCoastal > 0) and math.floor(100 * floodedCoastal / totalCoastal) or 0
    -- Scripted CO2 -> effective coastal flood % (scales cleanly with game speed and table size).
    local targetCO2 = ScaleByMajors(ScaleTurns(2400))
    local scriptPct = math.min(100, math.floor(100 * GNum(P_SUNKEN_CO2) / math.max(1, targetCO2)))
    local eff = math.max(enginePct, scriptPct)
    Game.SetProperty(P_FLOOD_PCT, eff)
    return eff
end

local function TickSunkenAge()
    if not IsWinPathEnabled("WIN_SUNKEN_AGE") then return end
    local rifts = SplitRifts()
    if #rifts > 0 then
        local perRift = g_Pack.SunkenRiftCO2PerTurn or 18
        AddClimatePressure(#rifts * perRift, "abyssal rifts (" .. #rifts .. ")")
        -- AI counterplay: high Exposure or high flood % lets AI navies occasionally seal an unprotected rift.
        local pPlayer = Players[g_OldOnesID]
        local exp = PNum(pPlayer, P_EXPOSURE)
        local floodPct = ComputeCoastalFloodPercent()
        if floodPct >= 25 then
            local sealChance = math.floor(exp / 15) + math.floor(floodPct / 25)
            if Game.GetRandNum(100, "OldOnes AI seal rift") < sealChance then
                local victimIdx = rifts[Game.GetRandNum(#rifts, "OldOnes AI seal rift pick") + 1]
                local plot = Map.GetPlotByIndex(victimIdx)
                if plot == nil or not PlayerHasUnitOnPlot(g_OldOnesID, plot) then
                    RemoveFromList(P_RIFTS, victimIdx)
                    AddExposure(5, "AI sealed Abyssal Rift")
                    Log("AI SEALED RIFT at plot " .. tostring(victimIdx))
                end
            end
        end
    end
    ComputeCoastalFloodPercent()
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
        if typeName == "UNIT_OLDONES_DEEP_ONE" then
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

local function SiteCap() return math.max(3, CountLivingMajors()) end
local function RiftCap() return math.max(3, math.ceil(CountLivingMajors() * 0.75)) end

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
            applied = AddSite(plot:GetIndex())
            if not applied then Log("DoPrep MARK_SITE rejected: plot already a site") end
        else Log("DoPrep MARK_SITE rejected: need a water plot with one of our units") end
    elseif row.Kind == "OPEN_RIFT" then
        if #SplitRifts() >= RiftCap() then
            Log("DoPrep OPEN_RIFT rejected: active rift cap reached")
        elseif plot ~= nil and plot:IsWater() and PlayerHasUnitOnPlot(playerID, plot) and IsWinPathEnabled("WIN_SUNKEN_AGE") then
            applied = AddRift(plot:GetIndex())
            if applied then
                AddClimatePressure(40, "new Abyssal Rift")
                Log("OPEN_RIFT at plot " .. plot:GetIndex())
            else
                Log("DoPrep OPEN_RIFT rejected: rift already open on plot")
            end
        else Log("DoPrep OPEN_RIFT rejected: Sunken Age off or need unit on water plot") end
    elseif row.Kind == "DREAD" then
        AddDread(row.Amount, "dreams"); applied = true
    elseif row.Kind == "INFILTRATE" then
        if plot ~= nil and PlayerHasUnitOnPlot(playerID, plot) and IsWinPathEnabled("WIN_CABAL") then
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
    elseif row.Kind == "DREAM_WEAVE" then
        if plot ~= nil and PlayerHasUnitOnPlot(playerID, plot) and IsWinPathEnabled("WIN_DREAMING") then
            local owner, city = FindCityNearPlot(plot, false)
            if city ~= nil then
                local bonus = CityHasPsychicDistrict(city) and (g_Pack.DreamingDistrictBonus or 10) or 0
                AddMadness(owner, city:GetID(), (row.Amount or 25) + bonus, "dream-weave")
                applied = true
            else Log("DoPrep DREAM_WEAVE rejected: no foreign city within 1 tile") end
        else Log("DoPrep DREAM_WEAVE rejected: Dreaming path off or no unit on plot") end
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

-- ---------- human counterplay actions (all MP-safe via EXECUTE_SCRIPT) ----------
local function OnInvestigate(playerID, params)
    if g_OldOnesID < 0 or playerID == g_OldOnesID or IsAwakened() then return end
    local p = Players[playerID]
    if p == nil or params == nil then return end
    local x, y = tonumber(params.X), tonumber(params.Y)
    if x == nil or y == nil then return end
    for _, city in p:GetCities():Members() do
        if city:GetX() == x and city:GetY() == y then
            local cost = ScaleTurns(100)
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

local function OnSanityPurge(playerID, params)
    if g_OldOnesID < 0 or playerID == g_OldOnesID then return end
    local p = Players[playerID]
    if p == nil or params == nil then return end
    local x, y = tonumber(params.X), tonumber(params.Y)
    if x == nil or y == nil then return end
    for _, city in p:GetCities():Members() do
        if city:GetX() == x and city:GetY() == y then
            local cost = ScaleTurns(80)
            local okG, gold = pcall(function() return p:GetTreasury():GetGoldBalance() end)
            if not okG or gold < cost then Log("SanityPurge rejected: not enough gold"); return end
            pcall(function() p:GetTreasury():ChangeGoldBalance(-cost) end)
            local m = GetMadness(playerID, city:GetID())
            if m > 0 then
                AddMadness(playerID, city:GetID(), -50, "human sanity purge")
                AddExposure(8, "sanity purge by " .. playerID)
            end
            return
        end
    end
end

local function OnSealRift(playerID, params)
    if g_OldOnesID < 0 or playerID == g_OldOnesID then return end
    local p = Players[playerID]
    if p == nil or params == nil then return end
    local x, y = tonumber(params.X), tonumber(params.Y)
    if x == nil or y == nil then return end
    local plot = Map.GetPlot(x, y)
    if plot == nil then return end
    local cost = ScaleTurns(120)
    local okG, gold = pcall(function() return p:GetTreasury():GetGoldBalance() end)
    if not okG or gold < cost then Log("SealRift rejected: not enough gold"); return end
    if RemoveFromList(P_RIFTS, plot:GetIndex()) then
        pcall(function() p:GetTreasury():ChangeGoldBalance(-cost) end)
        AddExposure(12, "rift sealed by " .. playerID)
        Log("SEAL_RIFT: player " .. playerID .. " sealed rift at plot " .. plot:GetIndex())
    else
        Log("SEAL_RIFT: no rift at", x, y)
    end
end

local function OnPing(playerID, params)
    local n = GNum(P_PING) + 1
    Game.SetProperty(P_PING, n)
    local roll = Game.GetRandNum(1000, "OldOnes ping")
    Log("PING from player " .. tostring(playerID) .. " count=" .. n .. " roll=" .. tostring(roll) ..
        " nonce=" .. tostring(params and params.Nonce))
end

-- ---------- AI-controlled Old Ones ("Autopilot", MVP stub) ----------
local function Autopilot()
    local pPlayer = Players[g_OldOnesID]
    if pPlayer:IsHuman() then return end
    local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
    if lair ~= nil and #SplitSites() == 0 then
        AddSite(Map.GetPlot(lair:GetX(), lair:GetY()):GetIndex())
    end
    local guard = 0
    while PNum(pPlayer, P_WHISPERS) >= 1 and guard < 5 do
        guard = guard + 1
        local pick = Game.GetRandNum(2, "OldOnes autopilot")
        local opt = (pick == 0) and "PREP_CTHULHU_DEEP_ONE" or "PREP_CTHULHU_DREAMS"
        if not ApplyPrep(g_OldOnesID, opt, -1, -1) then break end
    end
end

-- ---------- Awakening sequence (multi-wave emergence + GS catastrophe) ----------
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

local function EmergeWave(waveNum)
    local sites = SplitSites()
    if #sites == 0 then
        local lair = FindUnitOfType(Players[g_OldOnesID], g_Pack.LairUnitType)
        if lair ~= nil then sites = { Map.GetPlot(lair:GetX(), lair:GetY()):GetIndex() } end
    end
    local spawned = 0
    for _, plotIndex in ipairs(sites) do
        local plot = Map.GetPlotByIndex(plotIndex)
        if plot ~= nil then
            for row in GameInfo.OldOnes_EmergenceSpawns() do
                if row.LorePackType == g_Pack.LorePackType and (row.WaveNumber or 1) == waveNum then
                    for _ = 1, row.CountPerSite do
                        local ok, u = pcall(function()
                            return UnitManager.InitUnitValidAdjacentHex(g_OldOnesID, row.UnitType, plot:GetX(), plot:GetY())
                        end)
                        if ok and u ~= nil then
                            spawned = spawned + 1
                        else
                            if SpawnUnit(g_OldOnesID, row.UnitType, plot:GetX(), plot:GetY()) ~= nil then
                                spawned = spawned + 1
                            end
                        end
                    end
                end
            end
        end
    end
    if waveNum == 1 and #sites > 0 then
        -- Dread synergy: stored Dread converts into extra Spawn at the first site, capped by player count.
        local bonus = math.min(ScaleByMajors(6), math.floor(PNum(Players[g_OldOnesID], P_DREAD) / 50))
        if bonus > 0 then
            local plot = Map.GetPlotByIndex(sites[1])
            for _ = 1, bonus do
                if SpawnUnit(g_OldOnesID, "UNIT_OLDONES_SPAWN", plot:GetX(), plot:GetY()) ~= nil then
                    spawned = spawned + 1
                end
            end
            Log("Dread bonus Spawn at first site:", bonus)
        end
    end
    Game.SetProperty(P_AWAKEN_WAVE, waveNum)
    Log("Emergence wave " .. waveNum .. " spawned " .. spawned .. " units across " .. #sites .. " sites")
    return spawned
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
            -- TO VERIFY: SetHasMet(otherID), DeclareWarOn(otherID), NeverMakePeaceWith(otherID).
            pcall(function() if not pDiplo:HasMet(i) then pDiplo:SetHasMet(i) end end)
            local ok, err = pcall(function() pDiplo:DeclareWarOn(i) end)
            pcall(function() pDiplo:NeverMakePeaceWith(i) end)
            Log("War on " .. i .. " (human=" .. tostring(p:IsHuman()) .. ") ok=" .. tostring(ok), tostring(err))
        end
    end
end

local function CollectCatastropheTargets(kind)
    local targets = {}
    if kind == "VOLCANO" then
        local vf = GameInfo.Features and GameInfo.Features["FEATURE_VOLCANO"]
        if vf ~= nil then
            for idx = 0, Map.GetPlotCount() - 1 do
                local plot = Map.GetPlotByIndex(idx)
                if plot ~= nil and plot:GetFeatureType() == vf.Index then table.insert(targets, plot) end
            end
        end
        return targets
    end
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() then
            for _, city in p:GetCities():Members() do
                local plot = Map.GetPlot(city:GetX(), city:GetY())
                if plot ~= nil then
                    if kind == "COASTAL_CITY" and plot:IsCoastalLand() then
                        table.insert(targets, plot)
                    elseif kind == "RIVER_CITY" and (plot.IsRiver == nil or plot:IsRiver()) then
                        table.insert(targets, plot)
                    end
                end
            end
        end
    end
    return targets
end

local function Catastrophe()
    if GameInfo.RandomEvents == nil then
        Log("No RandomEvents table (no Gathering Storm?) - catastrophe fallback active")
        return 0
    end
    local fired = 0
    for row in GameInfo.OldOnes_Catastrophes() do
        local ev = GameInfo.RandomEvents[row.RandomEventType]
        if row.LorePackType == g_Pack.LorePackType and ev ~= nil then
            local targets = CollectCatastropheTargets(row.TargetKind or "COASTAL_CITY")
            if #targets > 0 then
                for k = 1, row.Count do
                    local plot = targets[((k - 1) % #targets) + 1]
                    if row.TargetKind ~= "VOLCANO" then
                        plot = targets[Game.GetRandNum(#targets, "OldOnes catastrophe") + 1]
                    end
                    -- TO VERIFY: GameRandomEvents.ApplyEvent argument table in Gathering Storm.
                    local ok, err = pcall(function()
                        GameRandomEvents.ApplyEvent({ EventType = ev.Index, X = plot:GetX(), Y = plot:GetY() })
                    end)
                    if ok then fired = fired + 1 end
                    Log("Catastrophe " .. row.RandomEventType .. " at " .. plot:GetX() .. "," .. plot:GetY() .. " ok=" .. tostring(ok), tostring(err))
                end
            end
        end
    end
    return fired
end

local function DoAwaken(reason)
    local pPlayer = Players[g_OldOnesID]
    local turn = Game.GetCurrentGameTurn()
    Game.SetProperty(P_AWAKENED, 1)
    Game.SetProperty(P_AWAKEN_TURN, turn)
    Game.SetProperty(P_AWAKEN_BANNER, turn)
    pPlayer:SetProperty(P_CABAL_DEAD, 1)
    pPlayer:SetProperty(P_CABAL_HOLD, 0)
    Log("=== THE OLD ONES AWAKEN (" .. tostring(reason) .. "); Cabal path forfeited ===")
    EmergeWave(1)
    UpgradeHiddenUnits(pPlayer)
    RaiseLair(pPlayer)
    DeclareWarOnAll(pPlayer)
    Catastrophe()
end

local function TickAwakeningWaves(turn)
    if not IsAwakened() then return end
    local waveDone = GNum(P_AWAKEN_WAVE)
    local maxWaves = g_Pack.AwakenWaveCount or 3
    if waveDone >= maxWaves then return end
    local awakenTurn = GNum(P_AWAKEN_TURN)
    local interval = ScaleTurns(g_Pack.AwakenWaveIntervalTurns or 5)
    local nextWave = waveDone + 1
    if turn >= awakenTurn + (nextWave - 1) * interval then
        EmergeWave(nextWave)
    end
end

-- ---------- 5 Data-Driven Old Ones Win Paths ----------
local function Win(pathName, winnerTeamID)
    local teamID = winnerTeamID
    if teamID == nil then teamID = Players[g_OldOnesID]:GetTeam() end
    Game.SetProperty(P_WINNER_TEAM, teamID)
    Game.SetProperty(P_WINNER_PATH, pathName)
    Log("*** VICTORY CONDITION MET: " .. pathName .. " (team " .. tostring(teamID) .. ") ***")
    -- TO VERIFY: Game.SetWinningTeam(teamID, victoryTypeIndex) in live Civ VI.
    if Game.SetWinningTeam ~= nil and GameInfo.Victories ~= nil then
        local vRow = GameInfo.Victories["VICTORY_OLDONES_" .. pathName] or GameInfo.Victories[pathName]
        if vRow ~= nil then
            pcall(function() Game.SetWinningTeam(teamID, vRow.Index) end)
        end
    end
end

local function CheckCabal()
    local pPlayer = Players[g_OldOnesID]
    if not IsWinPathEnabled("WIN_CABAL") or PNum(pPlayer, P_CABAL_DEAD) == 1 or IsAwakened() then return end
    local living, aligned = 0, 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            living = living + 1
            if ComputeSway(i) >= g_Pack.CabalAlignedSway then aligned = aligned + 1 end
        end
    end
    local need = math.ceil(living * g_Pack.CabalAlignedPercent / 100)
    local exposure = PNum(pPlayer, P_EXPOSURE)
    if living > 0 and aligned >= need and exposure < g_Pack.CabalExposureLimit then
        local hold = PNum(pPlayer, P_CABAL_HOLD) + 1
        pPlayer:SetProperty(P_CABAL_HOLD, hold)
        if hold >= ScaleTurns(g_Pack.CabalHoldTurns) then Win("CABAL") end
    else
        pPlayer:SetProperty(P_CABAL_HOLD, 0)
    end
end

local function CheckRitual()
    local pPlayer = Players[g_OldOnesID]
    if not IsWinPathEnabled("WIN_RITUAL") then return end
    local target = ScaleByMajors(ScaleTurns(g_Pack.RitualDreadTarget))
    local dread = PNum(pPlayer, P_DREAD)
    local start = PNum(pPlayer, P_CHAN_START)
    local turn = Game.GetCurrentGameTurn()
    if start == 0 then
        if dread >= target then
            local sites = SplitSites()
            if #sites == 0 then return end
            pPlayer:SetProperty(P_CHAN_START, turn)
            pPlayer:SetProperty(P_CHAN_PLOT, sites[1])
            Log("RITUAL CHANNEL BEGINS at plot " .. sites[1])
        end
        return
    end
    local plot = Map.GetPlotByIndex(PNum(pPlayer, P_CHAN_PLOT))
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
    if turn - start >= need and PlayerHasUnitOnPlot(g_OldOnesID, plot) then Win("RITUAL") end
end

local function CheckConquest()
    if not IsWinPathEnabled("WIN_CONQUEST") or not IsAwakened() then return end
    local own, total = 0, 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if p ~= nil and p:IsMajor() and i ~= g_OldOnesID then
            -- TO VERIFY: City:IsOriginalCapital() / GetOriginalOwner() in live Civ VI.
            total = total + 1
        end
    end
    local pOO = Players[g_OldOnesID]
    for _, city in pOO:GetCities():Members() do
        local okOrig, isOrig = pcall(function() return city:IsOriginalCapital() and city:GetOriginalOwner() ~= g_OldOnesID end)
        if okOrig and isOrig then own = own + 1 end
    end
    local need = math.max(1, math.ceil(total * (g_Pack.ConquestCapitalsPercent or 50) / 100))
    if total > 0 and own >= need then Win("CONQUEST") end
end

local function CheckSunkenAge()
    if not IsWinPathEnabled("WIN_SUNKEN_AGE") then return end
    local pPlayer = Players[g_OldOnesID]
    local floodPct = ComputeCoastalFloodPercent()
    local rifts = SplitRifts()
    local needPct = g_Pack.SunkenFloodPercent or 40
    local minRifts = g_Pack.SunkenMinRifts or 2
    if floodPct >= needPct and #rifts >= minRifts then
        local hold = PNum(pPlayer, P_SUNKEN_HOLD) + 1
        pPlayer:SetProperty(P_SUNKEN_HOLD, hold)
        if hold >= ScaleTurns(g_Pack.SunkenHoldTurns or 8) then Win("SUNKEN_AGE") end
    else
        pPlayer:SetProperty(P_SUNKEN_HOLD, 0)
    end
end

local function CheckDreaming()
    if not IsWinPathEnabled("WIN_DREAMING") then return end
    local pPlayer = Players[g_OldOnesID]
    local totalCities, dreamingCities = ComputeMadnessStats()
    local need = math.max(1, math.ceil(totalCities * (g_Pack.DreamingCityPercent or 60) / 100))
    if totalCities > 0 and dreamingCities >= need then
        local hold = PNum(pPlayer, P_DREAM_HOLD) + 1
        pPlayer:SetProperty(P_DREAM_HOLD, hold)
        if hold >= ScaleTurns(g_Pack.DreamingHoldTurns or 10) then Win("DREAMING") end
    else
        pPlayer:SetProperty(P_DREAM_HOLD, 0)
    end
end

-- ---------- Risk R12 Mitigation: Non-Old-Ones Domination & Culture Victory ----------
-- While the Old Ones are unawakened (cityless & hidden), exclude them from Domination & Culture
-- victory denominators so human/AI players are never soft-locked out of winning.
-- Once R'lyeh rises on Awakening, the Old Ones rejoin normal victory rules automatically.
local function CheckNonOldOnesVictories()
    if IsAwakened() or CfgNumber("OLDONES_R12_MITIGATION", 1) == 0 then return end

    -- 1. R12 Domination: check if any non-Old-Ones major owns every living non-Old-Ones original capital.
    local nonOOMajors = {}
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
            table.insert(nonOOMajors, i)
        end
    end
    if #nonOOMajors >= 2 then
        for _, cid in ipairs(nonOOMajors) do
            local p = Players[cid]
            local heldOtherCaps = 0
            local hasOwnCap = false
            for _, city in p:GetCities():Members() do
                local okO, isCap = pcall(function() return city:IsOriginalCapital() end)
                local okOwner, origOwner = pcall(function() return city:GetOriginalOwner() end)
                if okO and isCap and okOwner and origOwner ~= g_OldOnesID then
                    if origOwner == cid then hasOwnCap = true else heldOtherCaps = heldOtherCaps + 1 end
                end
            end
            if hasOwnCap and heldOtherCaps >= (#nonOOMajors - 1) then
                Win("VICTORY_CONQUEST", p:GetTeam())
                return
            end
        end
    end

    -- 2. R12 Culture: check if any non-Old-Ones major has Foreign Tourists > max Domestic Tourists of other non-OO majors.
    -- TO VERIFY: Player:GetCulture():GetTouristsTo() / GetStaycationers() method names in Civ VI.
    if #nonOOMajors >= 2 then
        for _, cid in ipairs(nonOOMajors) do
            local p = Players[cid]
            local okF, foreign = pcall(function() return p:GetCulture():GetTouristsTo() end)
            if okF and type(foreign) == "number" and foreign > 0 then
                local beatsAll = true
                for _, oid in ipairs(nonOOMajors) do
                    if oid ~= cid then
                        local okD, dom = pcall(function() return Players[oid]:GetCulture():GetStaycationers() end)
                        if not okD or type(dom) ~= "number" or foreign <= dom then
                            beatsAll = false
                            break
                        end
                    end
                end
                if beatsAll then
                    Win("VICTORY_CULTURE", p:GetTeam())
                    return
                end
            end
        end
    end
end

-- ---------- Deterministic state hash (for MP sync verification & offline tests) ----------
local function ComputeStateHash()
    if g_OldOnesID < 0 then return "IDLE" end
    local p = Players[g_OldOnesID]
    local parts = {
        "T=" .. tostring(Game.GetCurrentGameTurn()),
        "W=" .. tostring(PNum(p, P_WHISPERS)),
        "D=" .. tostring(PNum(p, P_DREAD)),
        "E=" .. tostring(PNum(p, P_EXPOSURE)),
        "A=" .. tostring(GNum(P_AWAKENED)),
        "AW=" .. tostring(GNum(P_AWAKEN_WAVE)),
        "S=" .. tostring(Game.GetProperty(P_SITES) or ""),
        "R=" .. tostring(Game.GetProperty(P_RIFTS) or ""),
        "CO2=" .. tostring(GNum(P_SUNKEN_CO2)),
        "FL=" .. tostring(GNum(P_FLOOD_PCT)),
        "OL=" .. tostring(GNum("OO_OMEN_LEVEL")),
        "OC=" .. tostring(GNum("OO_OMEN_COUNT")),
        "OT=" .. tostring(Game.GetProperty("OO_OMEN_LAST_TYPE") or ""),
        "CH=" .. tostring(PNum(p, P_CABAL_HOLD)),
        "SH=" .. tostring(PNum(p, P_SUNKEN_HOLD)),
        "DH=" .. tostring(PNum(p, P_DREAM_HOLD)),
        "WP=" .. tostring(Game.GetProperty(P_WINNER_PATH) or ""),
    }
    return table.concat(parts, "|")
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
        TickInfluenceAndMadness()
        TickSunkenAge()

        -- Data-driven Omens Engine (pre-awakening only)
        if CfgNumber("OLDONES_OMENS_ENABLED", 1) ~= 0 and OldOnes_Omens ~= nil then
            local _, _, avgMadness = ComputeMadnessStats()
            OldOnes_Omens.TickOmens({
                turn               = turn,
                awakenTurn         = GetAwakenTurn(),
                dread              = PNum(pPlayer, P_DREAD),
                dreadTarget        = ScaleByMajors(ScaleTurns(g_Pack.RitualDreadTarget)),
                avgSway            = ComputeAverageSway(),
                sitesCount         = #SplitSites(),
                siteCap            = SiteCap(),
                avgMadness         = avgMadness,
                exposure           = PNum(pPlayer, P_EXPOSURE),
                pack               = g_Pack,
                oldOnesID          = g_OldOnesID,
                maxSlots           = MAX_PLAYER_SLOTS,
                scaleTurns         = ScaleTurns,
                addMadness         = AddMadness,
                addExposure        = AddExposure,
                addClimatePressure = AddClimatePressure,
            })
        end

        CheckCabal()
        CheckRitual()
        CheckSunkenAge()
        CheckDreaming()
        CheckNonOldOnesVictories()

        if turn >= GetAwakenTurn() then DoAwaken("scheduled turn " .. GetAwakenTurn()) end
    else
        TickAwakeningWaves(turn)
        TickInfluenceAndMadness()
        TickSunkenAge()
        CheckRitual()
        CheckSunkenAge()
        CheckDreaming()
        CheckConquest()
    end
end

local function Initialize()
    GameEvents.OldOnes_Ping.Add(OnPing)
    GameEvents.OldOnes_Investigate.Add(OnInvestigate)
    GameEvents.OldOnes_SanityPurge.Add(OnSanityPurge)
    GameEvents.OldOnes_SealRift.Add(OnSealRift)
    g_OldOnesID = FindOldOnesPlayer()
    g_Pack = FindPack()
    if g_OldOnesID < 0 or g_Pack == nil then
        print("[OldOnes] No Old Ones player or lore pack in this game; script idle.")
        return
    end
    if CfgNumber("OLDONES_MODE", 1) == 0 then
        print("[OldOnes] WARNING: Old Ones civ present but 'The Old Ones' setup option is OFF.")
    end
    print("[OldOnes] Old Ones player = " .. g_OldOnesID .. ", pack = " .. g_Pack.LorePackType ..
          ", awaken turn = " .. GetAwakenTurn() .. ", speed% = " .. SpeedPercent())
    GameEvents.OnGameTurnStarted.Add(OnGameTurnStarted)
    GameEvents.OldOnes_DoPrep.Add(OnDoPrep)
    GameEvents.OnPillage.Add(OnPillage)
    local ok, err = pcall(EnsureLair)
    if not ok then Log("EnsureLair at load failed (will retry on turn start):", tostring(err)) end
end

OldOnes_Gameplay = {
    ComputeStateHash = ComputeStateHash,
    ComputeSway = ComputeSway,
    ComputeMadnessStats = ComputeMadnessStats,
    ComputeCoastalFloodPercent = ComputeCoastalFloodPercent,
    ApplyPrep = ApplyPrep,
    DoAwaken = DoAwaken,
    GetOldOnesID = function() return g_OldOnesID end,
}

Initialize()
