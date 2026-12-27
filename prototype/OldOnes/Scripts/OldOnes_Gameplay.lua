-- =====================================================================================
-- The Old Ones - gameplay script v4 (Gameplay context; runs on EVERY machine in lockstep).
-- Supports multiple Lore Packs (Cthulhu, Nyarlathotep), 5 data-driven win conditions,
-- 4-tier Omens Engine, multi-wave Awakening, Risk R12 protection, and AI-Held Boss Mode.
-- =====================================================================================

if include ~= nil then
    include("OldOnes_Omens.lua")
    include("OldOnes_AIBoss.lua")
    include("OldOnes_Crises.lua")
    include("OldOnes_SecretCultist.lua")
    include("OldOnes_Endgame.lua")
end

local OO_CIV = "CIVILIZATION_OLDONES"
local DEFAULT_AWAKEN_TURN = 200
local MAX_PLAYER_SLOTS = 63

local P_AWAKENED       = "OO_AWAKENED"
local P_AWAKEN_TURN    = "OO_AWAKEN_ACTUAL_TURN"
local P_AWAKEN_WAVE    = "OO_AWAKEN_WAVE_DONE"
local P_AWAKEN_BANNER  = "OO_AWAKEN_BANNER_TURN"
local P_ACTIVE_PACK    = "OO_ACTIVE_PACK"
local P_ACTIVE_LEADER  = "OO_ACTIVE_LEADER_INDEX"
local P_SITES          = "OO_SITES"
local P_RIFTS          = "OO_RIFTS"
local P_SUNKEN_CO2     = "OO_SUNKEN_CO2"
local P_FLOOD_PCT      = "OO_FLOOD_PCT"
local P_SUNKEN_HOLD    = "OO_SUNKEN_HOLD"
local P_DREAM_HOLD     = "OO_DREAM_HOLD"
local P_PING           = "OO_PING_COUNT"
local P_WINNER_TEAM    = "OO_WINNER_TEAM"
local P_WINNER_PATH    = "OO_WINNER_PATH"
local P_WHISPERS       = "OO_WHISPERS"
local P_DREAD          = "OO_DREAD"
local P_EXPOSURE       = "OO_EXPOSURE"
local P_USES           = "OO_USES_"
local P_CABAL_HOLD     = "OO_CABAL_HOLD"
local P_CABAL_DEAD     = "OO_CABAL_FORFEIT"
local P_CHAN_START     = "OO_CHANNEL_START"
local P_CHAN_PLOT      = "OO_CHANNEL_PLOT"
local P_LEADER_FMT     = "OO_LEADERSWAY_"
local P_SEEN_FMT       = "OO_SEEN_"

local g_OldOnesID = -1
local g_Pack = nil

local function I(v) return string.format("%d", math.floor(tonumber(v) or 0)) end
local function Log(...)
    print("[OldOnes]", "T" .. I(Game.GetCurrentGameTurn()), ...)
end

local W9 = {} -- Wave 9 namespace (keeps Lua 5.1 top-level locals well under 200)

-- Live Family-Trial Campaign Milestone Recap (ring buffer, last 14 entries, newest first)
local function AppendRecapEvent(turn, tag, msg)
    local cur = (Game.GetProperty("OO_RECAP_COUNT") or 0) + 1
    Game.SetProperty("OO_RECAP_COUNT", cur)
    local prev = tostring(Game.GetProperty("OO_RECAP_LOG") or "")
    local entry = "T" .. I(turn) .. " [" .. tostring(tag) .. "] " .. tostring(msg)
    local nxt = (prev == "") and entry or (entry .. "[NEWLINE]" .. prev)
    local lines = {}
    for part in string.gmatch(nxt .. "[NEWLINE]", "(.-)%[NEWLINE%]") do
        if part ~= "" and #lines < 14 then table.insert(lines, part) end
    end
    Game.SetProperty("OO_RECAP_LOG", table.concat(lines, "[NEWLINE]"))
end

-- ---------- scaling ----------
local function SpeedPercent()
    -- TO VERIFY: GameConfiguration.GetGameSpeedType() hash lookup.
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
    local f = 0.4 + 0.1 * (CountLivingMajors() + 1)
    if f < 0.6 then f = 0.6 end
    if f > 1.6 then f = 1.6 end
    return math.max(1, math.floor(n * f + 0.5))
end

-- ---------- setup helpers ----------
local function CfgValue(key, default)
    local ok, v = pcall(function() return GameConfiguration.GetValue(key) end)
    if ok and v ~= nil then return v end
    return default
end

local function CfgNumber(key, default)
    local v = CfgValue(key, default)
    if type(v) == "number" then return v end
    if type(v) == "boolean" then return v and 1 or 0 end
    return default
end

local function IsBanished() return (Game.GetProperty("OO_BANISHED") or 0) == 1 end

local function CheckBossBanished()
    if g_OldOnesID < 0 then return false end
    if IsBanished() then return true end
    local pPlayer = Players[g_OldOnesID]
    if pPlayer == nil or not pPlayer:IsAlive() then
        Game.SetProperty("OO_BANISHED", 1)
        Game.SetProperty("OO_ACTIVE_CRISIS", "")
        AppendRecapEvent(Game.GetCurrentGameTurn(), "BANISHED", "The Old Ones were defeated — supernatural crisis ended!")
        Log("=== THE OLD ONES HAVE BEEN BANISHED! Supernatural crisis ended. ===")
        return true
    end
    if (Game.GetProperty(P_AWAKENED) or 0) == 1 then
        local cities = pPlayer:GetCities():GetCount()
        local units = 0
        for _ in pPlayer:GetUnits():Members() do units = units + 1 end
        if cities == 0 and units == 0 then
            Game.SetProperty("OO_BANISHED", 1)
            Game.SetProperty("OO_ACTIVE_CRISIS", "")
            pPlayer:SetProperty(P_CHAN_START, 0)
            AppendRecapEvent(Game.GetCurrentGameTurn(), "BANISHED", "The Old Ones lost all cities and units — banished!")
            Log("=== THE OLD ONES HAVE BEEN BANISHED (0 cities, 0 units)! Supernatural crisis ended. ===")
            return true
        end
    end
    return false
end

local function FindOldOnesPlayer()
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local cfg = PlayerConfigurations[i]
        local p = Players[i]
        if cfg ~= nil and p ~= nil and cfg:GetCivilizationTypeName() == OO_CIV then return i end
    end
    return -1
end

-- Dynamic Lore Pack loader: checks OLDONES_LORE_PACK setup option first, then leader type, then Cthulhu default.
local function FindPack(ooID)
    local wantedPack = CfgValue("OLDONES_LORE_PACK", nil)
    if type(wantedPack) == "string" and wantedPack ~= "" then
        for row in GameInfo.OldOnes_LorePacks() do
            if row.LorePackType == wantedPack then return row end
        end
    end
    if ooID ~= nil and ooID >= 0 and PlayerConfigurations[ooID] ~= nil then
        local okL, leaderName = pcall(function() return PlayerConfigurations[ooID]:GetLeaderTypeName() end)
        if okL and type(leaderName) == "string" then
            for row in GameInfo.OldOnes_LorePacks() do
                if row.LeaderType == leaderName then return row end
            end
        end
    end
    for row in GameInfo.OldOnes_LorePacks() do
        if row.CivilizationType == OO_CIV then return row end
    end
    return nil
end

local function IsWinPathEnabled(winType)
    if g_Pack == nil then return false end
    if GameInfo.OldOnes_WinConditions ~= nil then
        for row in GameInfo.OldOnes_WinConditions() do
            if row.LorePackType == g_Pack.LorePackType and row.WinConditionType == winType then
                return CfgNumber(row.ConfigKey, row.EnabledByDefault or 1) ~= 0
            end
        end
        return false
    end
    return CfgNumber("OLDONES_PATH_" .. string.gsub(winType, "^WIN_", ""), 1) ~= 0
end

local function GetAwakenTurn()
    local v = CfgNumber("OLDONES_AWAKEN_TURN", DEFAULT_AWAKEN_TURN)
    if v <= 0 then v = DEFAULT_AWAKEN_TURN end
    local base = ScaleTurns(v)
    if W9 ~= nil and W9.GetAwakenTurnAdjustedBase ~= nil then
        return W9.GetAwakenTurnAdjustedBase(base)
    end
    return base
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

local function AddSite(plotIndex)
    local ok = AddToListUnique(P_SITES, plotIndex)
    if ok then W9.NoteClue("SITE", Map.GetPlotByIndex(plotIndex)) end
    return ok
end
local function AddRift(plotIndex)
    local ok = AddToListUnique(P_RIFTS, plotIndex)
    if ok then
        Game.SetProperty("OO_RIFTS_OPENED", GNum("OO_RIFTS_OPENED") + 1)
        W9.NoteClue("RIFT", Map.GetPlotByIndex(plotIndex))
    end
    return ok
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
    if n > 0 and GNum("OO_DIR_WARD_TURNS") > 0 then
        n = math.floor(n / 2)
    end
    if n > 0 and GNum("OO_DIR_LIGHTHOUSE_TURNS") > 0 and why ~= nil and string.find(string.lower(tostring(why)), "rift", 1, true) ~= nil then
        n = math.floor(n / 2)
    end
    pPlayer:SetProperty(P_DREAD, PNum(pPlayer, P_DREAD) + n)
    Log("Dread +" .. n .. " (" .. why .. ") -> " .. PNum(pPlayer, P_DREAD))
end

local function AddExposure(n, why)
    local pPlayer = Players[g_OldOnesID]
    local scaled = n
    if n > 0 and g_Pack ~= nil and (g_Pack.ExposureMultiplierPct or 100) ~= 100 then
        scaled = math.max(1, math.floor(n * g_Pack.ExposureMultiplierPct / 100 + 0.5))
    end
    local v = math.max(0, math.min(100, PNum(pPlayer, P_EXPOSURE) + scaled))
    pPlayer:SetProperty(P_EXPOSURE, v)
    Log("Exposure " .. (scaled >= 0 and "+" or "") .. scaled .. " (" .. why .. ") -> " .. v)
end

-- ---------- risk A: hidden lair / non-elimination ----------
local function FindLairPlot(startPlot)
    local sx, sy = startPlot:GetX(), startPlot:GetY()
    local best, bestDist = nil, 999999
    for idx = 0, Map.GetPlotCount() - 1 do
        local plot = Map.GetPlotByIndex(idx)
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
    Game.SetProperty("OO_LAIR_ORIGIN_X", plot:GetX())
    Game.SetProperty("OO_LAIR_ORIGIN_Y", plot:GetY())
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
    local landPlot = nil
    if start ~= nil and (not start:IsWater()) and (start.IsImpassable == nil or not start:IsImpassable()) then
        landPlot = start
    else
        local bestD = 999999
        local count = Map.GetPlotCount()
        for i = 0, count - 1 do
            local p = Map.GetPlotByIndex(i)
            if p ~= nil and (not p:IsWater()) and (p.IsImpassable == nil or not p:IsImpassable()) then
                local d = math.abs(plot:GetX() - p:GetX()) + math.abs(plot:GetY() - p:GetY())
                if d < bestD then bestD = d; landPlot = p end
            end
        end
    end
    local sx, sy = (landPlot or plot):GetX(), (landPlot or plot):GetY()
    SpawnUnit(g_OldOnesID, "UNIT_OLDONES_DEEP_ONE", sx, sy)
    SpawnUnit(g_OldOnesID, "UNIT_OLDONES_CULTIST", sx, sy)
    Log("Starting Deep One & Cultist placed at", sx, sy)
    -- Unlock Turn-1 Embarkation (Shipbuilding EmbarkAll) so Deep Ones & Cultists enter Coast & Ocean immediately.
    pcall(function()
        local techs = pPlayer:GetTechs()
        if techs ~= nil and techs.SetTech ~= nil and GameInfo.Technologies ~= nil then
            for _, tName in ipairs({"TECH_SAILING", "TECH_SHIPBUILDING"}) do
                local tRow = GameInfo.Technologies[tName]
                if tRow ~= nil then techs:SetTech(tRow.Index, true) end
            end
        end
    end)
end

local function AuditAlive()
    local pPlayer = Players[g_OldOnesID]
    local hasLair = FindUnitOfType(pPlayer, g_Pack.LairUnitType) ~= nil
    if (not hasLair) and (not IsAwakened()) and (Game.GetProperty("OO_LAIR_PLACED") or 0) == 1 then
        local start = pPlayer:GetStartingPlot()
        local plot = start ~= nil and FindLairPlot(start) or nil
        if plot ~= nil then
            SpawnUnit(g_OldOnesID, g_Pack.LairUnitType, plot:GetX(), plot:GetY())
            hasLair = true
            Log("Sunken R'lyeh re-manifested beneath the waves at", plot:GetX(), plot:GetY())
        end
    end
    Log("ALIVE CHECK alive=" .. tostring(pPlayer:IsAlive()) .. " cities=" .. pPlayer:GetCities():GetCount() .. " lair=" .. tostring(hasLair))
end

local function StripPreAwakeningEnvoys(pPlayer)
    if IsAwakened() or pPlayer == nil then return end
    -- 1. Strip unspent Influence tokens in Old Ones pool
    pcall(function()
        local inf = pPlayer:GetInfluence()
        if inf ~= nil and inf.GetTokensToGive ~= nil and inf.ChangeTokensToGive ~= nil then
            local tokens = inf:GetTokensToGive() or 0
            if tokens > 0 then
                inf:ChangeTokensToGive(-tokens)
                Log("Stripped " .. tostring(tokens) .. " unspent pre-Awakening Envoy token(s)")
            end
        end
    end)
    -- 2. Strip placed first-meet Envoys directly on any alive minor civ (City-State)
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local pMinor = Players[i]
        if i ~= g_OldOnesID and pMinor ~= nil and pMinor:IsAlive() and pMinor.IsMinor ~= nil and pMinor:IsMinor() then
            pcall(function()
                local mInf = pMinor:GetInfluence()
                if mInf ~= nil and mInf.GetTokensReceived ~= nil then
                    local placed = mInf:GetTokensReceived(g_OldOnesID) or 0
                    if placed > 0 then
                        if mInf.ChangeTokensReceived ~= nil then
                            mInf:ChangeTokensReceived(g_OldOnesID, -placed)
                            Log("Stripped " .. tostring(placed) .. " placed Envoy(s) on minor civ " .. tostring(i))
                        elseif mInf.RemoveTokens ~= nil then
                            mInf:RemoveTokens(g_OldOnesID, placed)
                            Log("Removed " .. tostring(placed) .. " placed Envoy(s) on minor civ " .. tostring(i))
                        end
                    end
                end
            end)
        end
    end
    -- Note: NEVER call MakePeaceWith on Barbarians (Players[63]); doing so triggers a spurious "Barbarians negotiated Peace" popup.
end

local function RestoreHiddenPreAwakeningUnits(pPlayer)
    if IsAwakened() or pPlayer == nil then return end
    pcall(function()
        for _, u in pPlayer:GetUnits():Members() do
            local ut = GameInfo.Units[u:GetType()]
            if ut ~= nil and (ut.UnitType == g_Pack.LairUnitType or ut.UnitType == "UNIT_OLDONES_DEEP_ONE" or ut.UnitType == "UNIT_OLDONES_CULTIST") then
                if u.GetDamage ~= nil and u.SetDamage ~= nil and (u:GetDamage() or 0) > 0 then
                    u:SetDamage(0)
                end
            end
        end
    end)
end

local function IsAtWarSafe(pDiplo, i)
    if pDiplo == nil or pDiplo.IsAtWarWith == nil then return nil end
    local ok, w = pcall(function() return pDiplo:IsAtWarWith(i) end)
    if not ok then return nil end
    return w and true or false
end

local function ClearPreAwakeningGrievancesSafe(pOO, pOther, otherID)
    -- Vanilla Civ VI GS Gameplay Lua does not expose a Grievance-mutator on PlayerDiplomacy,
    -- so we defensively invoke any extended/future API inside pcall without erroring.
    pcall(function()
        local od = pOther and pOther:GetDiplomacy() or nil
        if od ~= nil and od.GetGrievancesAgainst ~= nil and od.ChangeGrievancesAgainst ~= nil then
            local g = tonumber(od:GetGrievancesAgainst(g_OldOnesID) or 0) or 0
            if g ~= 0 then od:ChangeGrievancesAgainst(g_OldOnesID, -g) end
        end
    end)
    pcall(function()
        local gd = Game.GetDiplomacy and Game.GetDiplomacy() or nil
        if gd ~= nil and gd.GetGrievanceScore ~= nil and gd.ChangeGrievanceScore ~= nil then
            local g = tonumber(gd:GetGrievanceScore(otherID, g_OldOnesID) or 0) or 0
            if g ~= 0 then gd:ChangeGrievanceScore(otherID, g_OldOnesID, -g) end
        end
    end)
end

-- Pre-Awakening the Old Ones must stay out of war with major civs (never touch Barbarians or City-States).
function EnforcePreAwakeningPeace(pPlayer)
    if IsAwakened() or pPlayer == nil then return end
    local okD, pDiplo = pcall(function() return pPlayer:GetDiplomacy() end)
    if not okD or pDiplo == nil then return end
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        local isBarb = (p ~= nil and p.IsBarbarian ~= nil and p:IsBarbarian()) or (i == 63)
        if i ~= g_OldOnesID and not isBarb and p ~= nil and p:IsAlive() and p:IsMajor() then
            local atWar = IsAtWarSafe(pDiplo, i)
            if atWar == true then
                pcall(function() pDiplo:MakePeaceWith(i, true) end)
                pcall(function()
                    local od = p:GetDiplomacy()
                    if od ~= nil and od.MakePeaceWith ~= nil then od:MakePeaceWith(g_OldOnesID, true) end
                end)
                ClearPreAwakeningGrievancesSafe(pPlayer, p, i)
                Log("PRE-AWAKENING PEACE: ended war with major player " .. tostring(i))
            end
        end
    end
end

local function OnDiplomacyDeclareWarPreAwakening(player1ID, player2ID)
    if g_OldOnesID < 0 or IsAwakened() then return end
    local otherID = nil
    if player1ID == g_OldOnesID then otherID = player2ID
    elseif player2ID == g_OldOnesID then otherID = player1ID end
    if otherID == nil or otherID == 63 then return end
    local pOther = Players[otherID]
    if pOther == nil or not pOther:IsMajor() or (pOther.IsBarbarian ~= nil and pOther:IsBarbarian()) then return end
    EnforcePreAwakeningPeace(Players[g_OldOnesID])
end

-- ---------- scouting (Network & Sway hides unscouted rivals pre-Awakening) ----------
local SCOUT_RANGE = 4
local function MarkScoutedRivals()
    local pOO = Players[g_OldOnesID]
    if pOO == nil then return end
    local awakened = IsAwakened()
    local units = {}
    if not awakened then
        for _, u in pOO:GetUnits():Members() do table.insert(units, u) end
    end
    local vis = nil
    pcall(function() if PlayersVisibility ~= nil then vis = PlayersVisibility[g_OldOnesID] end end)
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsMajor() then
            local key = "OO_SCOUTED_" .. i
            if awakened then
                if p:IsAlive() then Game.SetProperty(key, 1) end
            elseif GNum(key) ~= 1 then
                local found = false
                local targets = {}
                for _, c in p:GetCities():Members() do table.insert(targets, { x = c:GetX(), y = c:GetY() }) end
                for _, u in p:GetUnits():Members() do table.insert(targets, { x = u:GetX(), y = u:GetY() }) end
                for _, t in ipairs(targets) do
                    for _, u in ipairs(units) do
                        if Map.GetPlotDistance(u:GetX(), u:GetY(), t.x, t.y) <= SCOUT_RANGE then found = true; break end
                    end
                    if not found and vis ~= nil and vis.IsVisible ~= nil then
                        local okV, v = pcall(function() return vis:IsVisible(t.x, t.y) end)
                        if okV and v then found = true end
                    end
                    if found then break end
                end
                if found then
                    Game.SetProperty(key, 1)
                    if GNum("OO_RECAP_FIRST_SCOUT") == 0 then
                        Game.SetProperty("OO_RECAP_FIRST_SCOUT", 1)
                        AppendRecapEvent(Game.GetCurrentGameTurn(), "SCOUT", "First mortal realm located in the dark.")
                    end
                    Log("SCOUTED rival player " .. tostring(i))
                end
            end
        end
    end
end

local function AuditIsolation()
    if IsAwakened() then return end
    local pPlayer = Players[g_OldOnesID]
    if pPlayer == nil then return end
    StripPreAwakeningEnvoys(pPlayer)
    RestoreHiddenPreAwakeningUnits(pPlayer)
    local pDiplo = pPlayer:GetDiplomacy()
    EnforcePreAwakeningPeace(pPlayer)
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            if pDiplo:HasMet(i) and PNum(pPlayer, P_SEEN_FMT .. i) == 0 then
                pPlayer:SetProperty(P_SEEN_FMT .. i, 1)
                Log("SIGHTING: player " .. i .. " has met the Old Ones")
                AddExposure(20, "sighted by " .. i)
            end
        end
    end
end

local function OnDiplomacyMeetPreAwakening(player1ID, player2ID)
    if g_OldOnesID < 0 or IsAwakened() then return end
    if player1ID == g_OldOnesID or player2ID == g_OldOnesID then
        StripPreAwakeningEnvoys(Players[g_OldOnesID])
    end
end

local function OnUnitDamagePreAwakening(playerID, unitID, newDamage, prevDamage)
    if g_OldOnesID < 0 or playerID ~= g_OldOnesID or IsAwakened() then return end
    if (newDamage or 0) > 0 then
        RestoreHiddenPreAwakeningUnits(Players[g_OldOnesID])
    end
end

-- ---------- influence (Cabal) & madness (The Dreaming) ----------
local function InfluenceKey(ownerID, cityID) return "OO_INF_" .. ownerID .. "_" .. cityID end
local function MadnessKey(ownerID, cityID)   return "OO_MAD_" .. I(ownerID) .. "_" .. I(cityID) end

local function GetInfluence(ownerID, cityID) return GNum(InfluenceKey(ownerID, cityID)) end
local function GetMadness(ownerID, cityID)   return GNum(MadnessKey(ownerID, cityID)) end

local function AddMadness(ownerID, cityID, delta, why)
    if delta > 0 and GNum("OO_DIR_CURFEW_TURNS") > 0 then
        delta = math.floor(delta / 2)
    end
    local cur = GetMadness(ownerID, cityID)
    local nxt = math.max(0, math.min(100, cur + delta))
    Game.SetProperty(MadnessKey(ownerID, cityID), nxt)
    return nxt
end

local function CityHasPsychicDistrict(city)
    -- TO VERIFY: City:GetDistricts():HasDistrict(districtIndex).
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

-- Synced summary stats for the Custom Preparation Dashboard UI (Cultist Network Tracker).
local function PublishNetworkSummary()
    local infCities, totalCities, alignedCivs, totalCivs = 0, 0, 0, 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            totalCivs = totalCivs + 1
            if ComputeSway(i) >= g_Pack.CabalAlignedSway then alignedCivs = alignedCivs + 1 end
            for _, city in p:GetCities():Members() do
                totalCities = totalCities + 1
                if GetInfluence(i, city:GetID()) > 0 then infCities = infCities + 1 end
            end
        end
    end
    local _, dreamCities, avgMad = ComputeMadnessStats()
    Game.SetProperty("OO_NET_INF_CITIES", infCities)
    Game.SetProperty("OO_NET_DREAM_CITIES", dreamCities)
    Game.SetProperty("OO_NET_TOTAL_CITIES", totalCities)
    Game.SetProperty("OO_NET_ALIGNED_CIVS", alignedCivs)
    Game.SetProperty("OO_NET_TOTAL_CIVS", totalCivs)
    -- Per-civ live Shadow Network & Sway breakdown for PrepPanel [Network & Sway] tab
    MarkScoutedRivals()
    local parts = {}
    local unscouted = 0
    local hideUnscouted = not IsAwakened()
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() and hideUnscouted and GNum("OO_SCOUTED_" .. i) ~= 1 then
            unscouted = unscouted + 1
        elseif i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            local sw = ComputeSway(i)
            local cInf, cTot, cMadSum = 0, 0, 0
            for _, city in p:GetCities():Members() do
                cTot = cTot + 1
                if GetInfluence(i, city:GetID()) > 0 then cInf = cInf + 1 end
                cMadSum = cMadSum + GetMadness(i, city:GetID())
            end
            local avgM = (cTot > 0) and math.floor(cMadSum / cTot) or 0
            local cfg = PlayerConfigurations and PlayerConfigurations[i]
            local lName = "Civ " .. tostring(i)
            if cfg ~= nil then
                pcall(function()
                    local lt = cfg:GetLeaderTypeName()
                    if lt ~= nil and GameInfo.Leaders ~= nil and GameInfo.Leaders[lt] ~= nil then
                        lName = GameInfo.Leaders[lt].Name or lt
                        if Locale ~= nil and Locale.Lookup ~= nil then lName = Locale.Lookup(lName) end
                    elseif cfg.GetPlayerName ~= nil then
                        lName = tostring(cfg:GetPlayerName())
                    end
                end)
            end
            local tag = (sw >= (g_Pack.CabalAlignedSway or 60)) and " [ALIGNED]" or ""
            table.insert(parts, lName .. ": Sway " .. tostring(sw) .. "%" .. tag .. " | Inf " .. tostring(cInf) .. "/" .. tostring(cTot) .. " | Mad " .. tostring(avgM) .. "%")
        end
    end
    if unscouted > 0 then
        table.insert(parts, "+ " .. tostring(unscouted) .. " unexplored realm" .. (unscouted == 1 and "" or "s") .. " remain (scout with Deep Ones/Cultists)")
    end
    Game.SetProperty("OO_SWAY_SUMMARY", table.concat(parts, "[NEWLINE]"))
    Game.SetProperty("OO_NET_UNSCOUTED_CIVS", unscouted)
    local rCoords = {}
    for _, idx in ipairs(SplitRifts()) do
        local rp = Map.GetPlotByIndex(idx)
        if rp ~= nil then table.insert(rCoords, "(" .. rp:GetX() .. "," .. rp:GetY() .. ")") end
    end
    Game.SetProperty("OO_RIFT_COORDS", table.concat(rCoords, ", "))
    Game.SetProperty("OO_NET_AVG_MADNESS", avgMad)
    Game.SetProperty("OO_NET_RIFT_COUNT", #SplitRifts())
    Game.SetProperty("OO_NET_SITE_COUNT", #SplitSites())
end

local function TickInfluenceAndMadness(turn)
    local pPlayer = Players[g_OldOnesID]
    local tithe = 0
    local decay = g_Pack.DreamingMadnessDecay or 1
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            -- Leader Sway decays by 1 every 2 turns
            if (turn % 2) == 0 then
                local lw = PNum(pPlayer, P_LEADER_FMT .. i)
                if lw > 0 then pPlayer:SetProperty(P_LEADER_FMT .. i, lw - 1) end
            end
            for _, city in p:GetCities():Members() do
                local cid = city:GetID()
                local lvl = GetInfluence(i, cid)
                if lvl > 0 then
                    tithe = tithe + lvl * g_Pack.TithePerInfluenceLevel
                    AddMadness(i, cid, lvl * 2, "influence spread")
                    if not p:IsHuman() then
                        local chance = g_Pack.PurgeBasePercent + math.floor(PNum(pPlayer, P_EXPOSURE) * g_Pack.PurgePerExposure / 100)
                        if Game.GetRandNum(100, "OldOnes purge") < chance then
                            Game.SetProperty(InfluenceKey(i, cid), lvl - 1)
                            Log("PURGE: AI player " .. i .. " city " .. cid .. " influence -> " .. (lvl - 1))
                        end
                    end
                else
                    local m = GetMadness(i, cid)
                    if m > 0 then
                        Game.SetProperty(MadnessKey(i, cid), math.max(0, m - decay))
                    end
                end
                local curM = GetMadness(i, cid)
                if not p:IsHuman() and curM >= 65 then
                    local purgeChance = math.floor(curM / 25) + math.floor(PNum(pPlayer, P_EXPOSURE) / 12)
                    if Game.GetRandNum(100, "OldOnes AI sanity purge") < purgeChance then
                        AddMadness(i, cid, -30, "AI sanity purge")
                    end
                end
            end
        end
    end
    -- Hastur Yellow Sign Contagion: passive Madness spread between linked cities of the same civ
    local contagion = g_Pack.MadnessContagionPerTurn or 0
    if contagion > 0 then
        for i = 0, MAX_PLAYER_SLOTS - 1 do
            local p = Players[i]
            if i ~= g_OldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
                local hasCarrier = false
                for _, city in p:GetCities():Members() do
                    if GetInfluence(i, city:GetID()) > 0 or GetMadness(i, city:GetID()) >= 40 then
                        hasCarrier = true; break
                    end
                end
                if hasCarrier then
                    for _, city in p:GetCities():Members() do
                        local m = GetMadness(i, city:GetID())
                        if m < 100 then
                            AddMadness(i, city:GetID(), contagion, "yellow sign contagion")
                        end
                    end
                end
            end
        end
    end
    if tithe > 0 then AddDread(tithe, "tithe from influenced cities") end
end

-- ---------- The Sunken Age ----------
local function AddClimatePressure(amount, why)
    local cur = GNum(P_SUNKEN_CO2) + amount
    Game.SetProperty(P_SUNKEN_CO2, cur)
    -- Note: Vanilla Civ VI GS GameClimate Lua API is read-only; OO_FLOOD_PCT drives Sunken Age progress while GameClimate.AddCO2 stays guarded.
    if GameClimate ~= nil and GameClimate.AddCO2 ~= nil then
        pcall(function() GameClimate.AddCO2(amount) end)
    end
end

local function ComputeCoastalFloodPercent()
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
    -- v0.4 tuned targetCO2 = 3400 (Standard 6p) so Sunken Age paces around T175-T205
    local targetCO2 = ScaleByMajors(ScaleTurns(3400))
    local scriptPct = math.min(100, math.floor(100 * GNum(P_SUNKEN_CO2) / math.max(1, targetCO2)))
    local eff = math.max(enginePct, scriptPct)
    Game.SetProperty(P_FLOOD_PCT, eff)
    return eff
end

local function AnyAIRival()
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() and p.IsHuman ~= nil and not p:IsHuman() then return true end
    end
    return false
end

local function TickSunkenAge()
    if not IsWinPathEnabled("WIN_SUNKEN_AGE") then return end
    local rifts = SplitRifts()
    if #rifts > 0 then
        local perRift = g_Pack.SunkenRiftCO2PerTurn or 3
        local govArcRift = GNum("OO_BONUS_RIFT_CO2")
        AddClimatePressure(#rifts * (perRift + govArcRift), "abyssal rifts")
        if W9.HasBoon("RIFT_RESONANCE") then
            AddDread(3 * #rifts, "Rift Resonance boon")
            AddClimatePressure(#rifts, "Rift Resonance flood surge")
        end
        local gateBonus = g_Pack.PlanarGateBonus or 0
        if gateBonus > 0 and #rifts >= 2 then
            local gateDread = math.max(1, math.floor((#rifts - 1) * gateBonus / 5))
            AddDread(gateDread, "planar gateway resonance")
        end
        local pPlayer = Players[g_OldOnesID]
        local exp = PNum(pPlayer, P_EXPOSURE)
        local floodPct = ComputeCoastalFloodPercent()
        if floodPct >= 20 then
            local sealChance = math.floor(exp / 12) + math.floor(floodPct / 20)
            if AnyAIRival() and Game.GetRandNum(100, "OldOnes AI seal rift") < sealChance then
                local victimIdx = rifts[Game.GetRandNum(#rifts, "OldOnes AI seal rift pick") + 1]
                local plot = Map.GetPlotByIndex(victimIdx)
                if plot == nil or not PlayerHasUnitOnPlot(g_OldOnesID, plot) then
                    RemoveFromList(P_RIFTS, victimIdx)
                    AddExposure(5, "AI sealed Abyssal Rift")
                end
            end
        end
    end
    ComputeCoastalFloodPercent()
end

-- ---------- Dread harvesting ----------
local function HarvestSourceFor(plot)
    if plot == nil then return nil end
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
        if typeName == "UNIT_OLDONES_DEEP_ONE" or typeName == g_Pack.LairUnitType then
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
    local gain = g_Pack.WhispersPerStep
    if gain > 0 and W9 ~= nil and W9.CrownWhisperBonus ~= nil then
        gain = gain + W9.CrownWhisperBonus(gain)
    end
    pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) + gain)
end

local function SiteCap() return math.max(3, CountLivingMajors()) end
local function RiftCap() return math.max(3, math.ceil(CountLivingMajors() * 0.75)) end

local function ApplyDreamWeaveToCity(owner, city, baseAmount)
    local bonus = CityHasPsychicDistrict(city) and (g_Pack.DreamingDistrictBonus or 15) or 0
    local rank = (OldOnes_Crises ~= nil) and OldOnes_Crises.GetCurrentCultistRank() or { madnessBonusPct = 0, exposureExtra = 0 }
    local scaled = math.floor((baseAmount + bonus) * (100 + (rank.madnessBonusPct or 0)) / 100)
    if W9 ~= nil and W9.AstralIndex ~= nil and W9.AstralIndex() == 2 then scaled = math.floor(scaled * 125 / 100) end
    AddMadness(owner, city:GetID(), scaled, "dream-weave")
    if OldOnes_Crises ~= nil then
        OldOnes_Crises.AwardCultistXP(15, "dream-weave")
        if (rank.exposureExtra or 0) > 0 then AddExposure(rank.exposureExtra, "high-rank cultist dream-weave") end
    end
    -- Collective Dream resonance: splash Madness to other cities of the same civ
    local splash = g_Pack.DreamWeaveSplash or 15
    if splash > 0 then
        local p = Players[owner]
        if p ~= nil then
            for _, otherCity in p:GetCities():Members() do
                if otherCity:GetID() ~= city:GetID() then
                    local splashAmt = splash
                    if W9 ~= nil and W9.AstralIndex ~= nil and W9.AstralIndex() == 2 then splashAmt = math.floor(splashAmt * 125 / 100) end
                    AddMadness(owner, otherCity:GetID(), splashAmt, "dream-weave resonance")
                end
            end
        end
    end
end

local function SetActionFeedback(ok, msg)
    Game.SetProperty("OO_LAST_ACTION_OK", ok and 1 or 0)
    Game.SetProperty("OO_LAST_ACTION_MSG", tostring(msg or ""))
    Game.SetProperty("OO_LAST_ACTION_TURN", Game.GetCurrentGameTurn())
end

local function SafeCityName(city)
    if city == nil then return "City" end
    local ok, n = pcall(function()
        local raw = city:GetName()
        if Locale ~= nil and Locale.Lookup ~= nil then return Locale.Lookup(raw) end
        return tostring(raw)
    end)
    return (ok and n and n ~= "") and n or "City"
end

local function NotifyOldOnes(playerID, title, summary, plotX, plotY)
    Game.SetProperty("OO_LAST_NOTIF_TITLE", tostring(title or ""))
    Game.SetProperty("OO_LAST_NOTIF_BODY", tostring(summary or ""))
    if NotificationManager == nil or NotificationManager.SendNotification == nil then return end
    pcall(function()
        local nType = (NotificationTypes ~= nil and (NotificationTypes.USER_DEFINED_1 or NotificationTypes.DEFAULT)) or 0
        if plotX ~= nil and plotY ~= nil then
            NotificationManager.SendNotification(playerID, nType, title, summary, plotX, plotY)
        else
            NotificationManager.SendNotification(playerID, nType, title, summary)
        end
    end)
end

local function ApplyPrep(playerID, optionType, x, y)
    if playerID ~= g_OldOnesID then return false end
    if IsAwakened() then SetActionFeedback(false, "Already Awakened — preparation phase ended."); return false end
    local row = GameInfo.OldOnes_PrepOptions[optionType]
    if row == nil or row.LorePackType ~= g_Pack.LorePackType then return false end
    local pPlayer = Players[playerID]
    local pts = PNum(pPlayer, P_WHISPERS)
    local prepCost = row.Cost
    if W9 ~= nil and W9.PrepWhisperCost ~= nil then prepCost = W9.PrepWhisperCost(row) end
    if pts < prepCost then SetActionFeedback(false, "Need " .. tostring(prepCost) .. " Whispers (have " .. tostring(pts) .. ")."); return false end
    local usesKey = P_USES .. row.PrepOptionType
    local uses = PNum(pPlayer, usesKey)
    local maxUses = row.MaxUses
    if row.Kind == "MARK_SITE" then maxUses = SiteCap() end
    if maxUses > 0 and uses >= maxUses then SetActionFeedback(false, "Maximum uses reached for this preparation."); return false end
    local plot = nil
    if x ~= nil and y ~= nil and x >= 0 and y >= 0 then plot = Map.GetPlot(x, y) end

    local applied = false
    local feedback = ""
    if row.Kind == "SPAWN_UNIT" then
        local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
        if lair ~= nil and row.UnitType ~= nil then
            applied = SpawnUnit(playerID, row.UnitType, lair:GetX(), lair:GetY()) ~= nil
            feedback = applied and ("Summoned " .. tostring(row.UnitType:gsub("UNIT_OLDONES_", "")) .. " near Sunken R'lyeh.") or "No valid spawn tile near Lair."
        else
            feedback = "Sunken Lair not found."
        end
    elseif row.Kind == "MARK_SITE" then
        if plot == nil or not PlayerHasUnitOnPlot(playerID, plot) then
            feedback = "Select one of your units on a water tile first."
        elseif not plot:IsWater() then
            feedback = "Emergence Sites must be marked on Coast or Ocean."
        else
            applied = AddSite(plot:GetIndex())
            feedback = applied and ("Emergence Site marked at (" .. plot:GetX() .. "," .. plot:GetY() .. ")!") or "Tile is already an Emergence Site."
        end
    elseif row.Kind == "OPEN_RIFT" then
        if not IsWinPathEnabled("WIN_SUNKEN_AGE") then
            feedback = "The Sunken Age victory path is disabled."
        elseif #SplitRifts() >= RiftCap() then
            feedback = "Abyssal Rift cap reached (" .. tostring(RiftCap()) .. ")."
        elseif plot == nil or not PlayerHasUnitOnPlot(playerID, plot) or not plot:IsWater() then
            feedback = "Select one of your units on a water tile to open a Rift."
        else
            applied = AddRift(plot:GetIndex())
            if applied then
                AddClimatePressure(30, "new Abyssal Rift")
                feedback = "Abyssal Rift opened at (" .. plot:GetX() .. "," .. plot:GetY() .. ")!"
            else
                feedback = "Tile already holds an Abyssal Rift."
            end
        end
    elseif row.Kind == "DREAD" then
        AddDread(row.Amount, "dreams")
        applied = true
        feedback = "Sent Dreams: +" .. tostring(row.Amount) .. " Dread!"
    elseif row.Kind == "INFILTRATE" then
        if not IsWinPathEnabled("WIN_CABAL") then
            feedback = "Shadow Cabal path is disabled."
        elseif plot == nil or not PlayerHasUnitOnPlot(playerID, plot) then
            feedback = "Select a Cultist or Deep One adjacent to a rival city."
        else
            local owner, city = FindCityNearPlot(plot, false)
            if city == nil then
                feedback = "No rival city within 1 tile of selected unit."
            else
                local lvl = GetInfluence(owner, city:GetID())
                if lvl < g_Pack.MaxInfluenceLevel then
                    Game.SetProperty(InfluenceKey(owner, city:GetID()), lvl + 1)
                    applied = true
                    feedback = "Infiltrated " .. SafeCityName(city) .. "! (Influence " .. tostring(lvl + 1) .. "/" .. tostring(g_Pack.MaxInfluenceLevel) .. ")"
                else
                    feedback = SafeCityName(city) .. " is already at max Influence (" .. tostring(g_Pack.MaxInfluenceLevel) .. ")."
                end
            end
        end
    elseif row.Kind == "LEADER_DREAM" then
        if plot == nil or not PlayerHasUnitOnPlot(playerID, plot) then
            feedback = "Select a Cultist or Deep One adjacent to a rival capital."
        else
            local owner, city = FindCityNearPlot(plot, true)
            if city == nil then
                feedback = "No rival capital within 1 tile of selected unit."
            else
                local key = P_LEADER_FMT .. owner
                local prev = PNum(pPlayer, key)
                if prev >= 40 then
                    feedback = "Leader Whisper bonus already maxed (40) for this civ."
                else
                    local nxt = math.min(40, prev + row.Amount)
                    pPlayer:SetProperty(key, nxt)
                    applied = true
                    feedback = "Whispered to " .. SafeCityName(city) .. " — Total Sway now " .. tostring(ComputeSway(owner)) .. "%!"
                end
            end
        end
    elseif row.Kind == "DREAM_WEAVE" then
        if not IsWinPathEnabled("WIN_DREAMING") then
            feedback = "The Dreaming path is disabled."
        elseif plot == nil or not PlayerHasUnitOnPlot(playerID, plot) then
            feedback = "Select a Cultist or Deep One adjacent to a rival city."
        else
            local owner, city = FindCityNearPlot(plot, false)
            if city == nil then
                feedback = "No rival city within 1 tile of selected unit."
            else
                ApplyDreamWeaveToCity(owner, city, row.Amount or 45)
                applied = true
                feedback = "Wove Madness in " .. SafeCityName(city) .. "! (Madness " .. tostring(GetMadness(owner, city:GetID())) .. "%)"
            end
        end
    end

    if applied then
        pPlayer:SetProperty(P_WHISPERS, pts - prepCost)
        pPlayer:SetProperty(usesKey, uses + 1)
        Game.SetProperty("OO_PAID_PREPS", GNum("OO_PAID_PREPS") + 1)
        PublishNetworkSummary()
        local nTitle = "The Old Ones"
        local nX, nY = nil, nil
        if plot ~= nil then nX, nY = plot:GetX(), plot:GetY() end
        if row.Kind == "MARK_SITE" then
            nTitle = "Emergence Site Prepared"
        elseif row.Kind == "OPEN_RIFT" then
            nTitle = "Abyssal Rift Opened"
        elseif row.Kind == "DREAM_WEAVE" then
            nTitle = "Dream Woven"
        elseif row.Kind == "INFILTRATE" then
            nTitle = "City Infiltrated"
        elseif row.Kind == "LEADER_DREAM" then
            nTitle = "Leader Whispered"
        elseif row.Kind == "DREAD" then
            nTitle = "Dreams Sent"
            local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
            if lair ~= nil then nX, nY = lair:GetX(), lair:GetY() end
        elseif row.Kind == "SPAWN_UNIT" then
            nTitle = "Servant Summoned"
            local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
            if lair ~= nil then nX, nY = lair:GetX(), lair:GetY() end
        end
        NotifyOldOnes(playerID, nTitle, feedback, nX, nY)
    end
    SetActionFeedback(applied, feedback)
    return applied
end

-- AI Boss helper ops (since Civ VI engine AI does not path hidden Cultists to specific plots reliably).
local function ApplyBossCityOp(optionType, owner, city)
    local row = GameInfo.OldOnes_PrepOptions[optionType]
    if row == nil or row.LorePackType ~= g_Pack.LorePackType then return false end
    local pPlayer = Players[g_OldOnesID]
    local pts = PNum(pPlayer, P_WHISPERS)
    if pts < row.Cost then return false end
    local applied = false
    if row.Kind == "INFILTRATE" and IsWinPathEnabled("WIN_CABAL") then
        local lvl = GetInfluence(owner, city:GetID())
        if lvl < g_Pack.MaxInfluenceLevel then
            Game.SetProperty(InfluenceKey(owner, city:GetID()), lvl + 1)
            applied = true
        end
    elseif row.Kind == "DREAM_WEAVE" and IsWinPathEnabled("WIN_DREAMING") then
        ApplyDreamWeaveToCity(owner, city, row.Amount or 45)
        applied = true
    end
    if applied then
        pPlayer:SetProperty(P_WHISPERS, pts - row.Cost)
        pPlayer:SetProperty(P_USES .. row.PrepOptionType, PNum(pPlayer, P_USES .. row.PrepOptionType) + 1)
        Game.SetProperty("OO_PAID_PREPS", GNum("OO_PAID_PREPS") + 1)
    end
    return applied
end

local function ApplyBossWaterOp(optionType, plot)
    local row = GameInfo.OldOnes_PrepOptions[optionType]
    if row == nil or row.LorePackType ~= g_Pack.LorePackType or plot == nil then return false end
    local pPlayer = Players[g_OldOnesID]
    local pts = PNum(pPlayer, P_WHISPERS)
    local prepCost = row.Cost
    if W9 ~= nil and W9.PrepWhisperCost ~= nil then prepCost = W9.PrepWhisperCost(row) end
    if pts < prepCost then return false end
    local applied = false
    if row.Kind == "OPEN_RIFT" and #SplitRifts() < RiftCap() and IsWinPathEnabled("WIN_SUNKEN_AGE") then
        applied = AddRift(plot:GetIndex())
        if applied then AddClimatePressure(30, "AI Boss Abyssal Rift") end
    elseif row.Kind == "MARK_SITE" and #SplitSites() < SiteCap() then
        applied = AddSite(plot:GetIndex())
    end
    if applied then
        pPlayer:SetProperty(P_WHISPERS, pts - prepCost)
        pPlayer:SetProperty(P_USES .. row.PrepOptionType, PNum(pPlayer, P_USES .. row.PrepOptionType) + 1)
        Game.SetProperty("OO_PAID_PREPS", GNum("OO_PAID_PREPS") + 1)
    end
    return applied
end

local function OnDoPrep(playerID, params)
    if params == nil or params.OptionType == nil then return end
    ApplyPrep(playerID, params.OptionType, tonumber(params.X), tonumber(params.Y))
end

-- Thematic "Enthrall Mortal" (Brainwash) Prep Action: 2 Whispers, converts a nearby rival non-city land unit
-- (never Great People, never Settlers pre-Awakening) into a Cultist Thrall with +10 Dread & +15 Exposure.
local function IsGreatPersonRow(uRow)
    if uRow == nil then return false end
    if uRow.GreatPersonClassType ~= nil and tostring(uRow.GreatPersonClassType) ~= "" then return true end
    local ut = tostring(uRow.UnitType or "")
    return string.find(ut, "GREAT_", 1, true) ~= nil
end

local function EnthrallPriority(uRow)
    if uRow == nil then return 99 end
    local ut = tostring(uRow.UnitType or "")
    if ut == "UNIT_BUILDER" or ut == "UNIT_TRADER" or ut == "UNIT_SCOUT" or ut == "UNIT_SKIRMISHER" or ut == "UNIT_RANGER" then
        return 1
    end
    if uRow.FormationClass == "FORMATION_CLASS_CIVILIAN" or uRow.PromotionClass == "PROMOTION_CLASS_RECON" then
        return 1
    end
    return 2
end

local function OnEnthrallMortal(playerID, params)
    if g_OldOnesID < 0 or playerID ~= g_OldOnesID or IsBanished() then return false end
    local pPlayer = Players[playerID]
    if pPlayer == nil then return false end
    local cost = 2
    local pts = PNum(pPlayer, P_WHISPERS)
    if pts < cost then
        SetActionFeedback(false, "Need " .. tostring(cost) .. " Whispers to Enthrall Mortal (have " .. tostring(pts) .. ").")
        return false
    end

    -- P2-1: Require an explicitly selected/passed Deep One or Cultist (no silent cross-map fallback)
    local reqUnitID = params and tonumber(params.UnitID) or nil
    local px = params and tonumber(params.X) or nil
    local py = params and tonumber(params.Y) or nil
    local actorPlot = nil
    if (reqUnitID ~= nil and reqUnitID >= 0) or (px ~= nil and py ~= nil and px >= 0 and py >= 0) then
        for _, u in pPlayer:GetUnits():Members() do
            local ur = GameInfo.Units[u:GetType()]
            if ur ~= nil and (ur.UnitType == "UNIT_OLDONES_DEEP_ONE" or ur.UnitType == "UNIT_OLDONES_CULTIST") then
                local idMatch = (reqUnitID ~= nil and reqUnitID >= 0 and u.GetID ~= nil and u:GetID() == reqUnitID)
                local xyMatch = (reqUnitID == nil or reqUnitID < 0) and (px ~= nil and py ~= nil and u:GetX() == px and u:GetY() == py)
                if idMatch or xyMatch then
                    actorPlot = Map.GetPlot(u:GetX(), u:GetY())
                    break
                end
            end
        end
    end
    if actorPlot == nil then
        SetActionFeedback(false, "Select a Deep One or Cultist within 2 tiles of a rival mortal land unit.")
        return false
    end

    local ooTeam = pPlayer:GetTeam()
    local vis = nil
    pcall(function() if PlayersVisibility ~= nil then vis = PlayersVisibility[g_OldOnesID] end end)

    local bestU, bestOwner, bestPrio, bestDist, bestUID = nil, nil, 99, 99, 999999999
    local awakened = IsAwakened()
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local pOther = Players[i]
        local isBarb = (pOther ~= nil and pOther.IsBarbarian ~= nil and pOther:IsBarbarian()) or (i == 63)
        -- P3-2: Exclude Old Ones' own team as well as Old Ones player
        if i ~= g_OldOnesID and not isBarb and pOther ~= nil and pOther:IsAlive() and pOther:IsMajor() and pOther:GetTeam() ~= ooTeam then
            for _, u in pOther:GetUnits():Members() do
                local alive = true
                if u.IsDead ~= nil then
                    local okD, dead = pcall(function() return u:IsDead() end)
                    if okD and dead then alive = false end
                end
                if alive then
                    local ux, uy = u:GetX(), u:GetY()
                    local dist = Map.GetPlotDistance(actorPlot:GetX(), actorPlot:GetY(), ux, uy)
                    if dist <= 2 then
                        -- P2-3: Respect fog of war when PlayersVisibility is available
                        local canSee = true
                        if vis ~= nil and vis.IsVisible ~= nil then
                            local okV, vRes = pcall(function() return vis:IsVisible(ux, uy) end)
                            if okV and not vRes then canSee = false end
                        end
                        if canSee then
                            local uPlot = Map.GetPlot(ux, uy)
                            local isWater = (uPlot ~= nil and uPlot.IsWater ~= nil and uPlot:IsWater()) and true or false
                            local isCity = (uPlot ~= nil and uPlot.IsCity ~= nil and uPlot:IsCity()) and true or false
                            if not isWater and not isCity then
                                local uRow = GameInfo.Units[u:GetType()]
                                local uType = uRow and tostring(uRow.UnitType or "") or ""
                                -- P3-1: Exclude aircraft and naval domains
                                local badDomain = uRow ~= nil and (uRow.Domain == "DOMAIN_AIR" or uRow.Domain == "DOMAIN_SEA")
                                local forbidden = badDomain or IsGreatPersonRow(uRow) or (not awakened and uType == "UNIT_SETTLER")
                                if not forbidden then
                                    local prio = EnthrallPriority(uRow)
                                    local uid = (u.GetID ~= nil and u:GetID()) or 0
                                    if prio < bestPrio
                                       or (prio == bestPrio and dist < bestDist)
                                       or (prio == bestPrio and dist == bestDist and i < (bestOwner or 999))
                                       or (prio == bestPrio and dist == bestDist and i == bestOwner and uid < bestUID) then
                                        bestU, bestOwner, bestPrio, bestDist, bestUID = u, i, prio, dist, uid
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if bestU == nil then
        SetActionFeedback(false, "No visible rival mortal land unit within 2 tiles of selected unit (no Great People; no Settlers pre-Awakening).")
        return false
    end

    -- P1-1: Spawn the Cultist Thrall FIRST and confirm non-nil BEFORE killing the rival unit or charging Whispers!
    local tx, ty = bestU:GetX(), bestU:GetY()
    local thrall = nil
    local okSp, uSp = pcall(function()
        return UnitManager.InitUnitValidAdjacentHex(g_OldOnesID, "UNIT_OLDONES_CULTIST", actorPlot:GetX(), actorPlot:GetY())
    end)
    if okSp and uSp ~= nil then
        thrall = uSp
    else
        thrall = SpawnUnit(g_OldOnesID, "UNIT_OLDONES_CULTIST", actorPlot:GetX(), actorPlot:GetY())
    end
    if thrall == nil then
        SetActionFeedback(false, "No valid tile to place the Enthralled Cultist (0 Whispers spent).")
        return false
    end

    -- Kill the rival target and confirm removal by ANY signal (count drop, FindID/ID scan, IsDead, IsDelayedDeath).
    -- Compare by GetID(), never by object identity (Civ VI may hand out distinct wrappers).
    local targetID = (bestU.GetID ~= nil) and bestU:GetID() or nil
    local countBefore = Players[bestOwner]:GetUnits():GetCount()
    pcall(function() UnitManager.Kill(bestU, false) end)
    local targetRemoved = W9.TargetRemoved(bestOwner, bestU, targetID, countBefore)
    if not targetRemoved then
        pcall(function() UnitManager.Kill(thrall, false) end)
        SetActionFeedback(false, "Failed to enthrall target unit (0 Whispers spent).")
        return false
    end

    pPlayer:SetProperty(P_WHISPERS, pts - cost)
    Game.SetProperty("OO_PAID_PREPS", GNum("OO_PAID_PREPS") + 1)
    Game.SetProperty("OO_ENTHRALL_COUNT", GNum("OO_ENTHRALL_COUNT") + 1)
    AddDread(10, "Enthrall Mortal")
    AddExposure(15, "Enthrall Mortal")
    if GNum("OO_TOME_STAGE") >= 3 then
        AddDread(10, "Unaussprechlichen Kulten")
        AddExposure(-5, "Unaussprechlichen Kulten")
    end
    PublishNetworkSummary()

    local civLabel = "Rival " .. tostring(bestOwner)
    pcall(function()
        if PlayerConfigurations ~= nil and PlayerConfigurations[bestOwner] ~= nil then
            local cn = PlayerConfigurations[bestOwner]:GetCivilizationTypeName()
            if cn ~= nil and cn ~= "" then
                civLabel = tostring(cn):gsub("CIVILIZATION_", ""):gsub("_", " ")
            end
        end
    end)
    local fb = "Enthralled a " .. civLabel .. " mortal into a Cultist Thrall! (+10 Dread, +15 Exposure)"
    SetActionFeedback(true, fb)
    NotifyOldOnes(g_OldOnesID, "Mortal Enthralled", fb, tx, ty)
    AppendRecapEvent(Game.GetCurrentGameTurn(), "ENTHRALL", "Enthrallment: A " .. civLabel .. " patrol vanished into the mist—glassy-eyed zealots returned.")
    W9.NoteClue("ENTHRALL", Map.GetPlot(tx, ty))
    return true
end

-- ---------- human counterplay actions ----------
local function DebitGoldChecked(p, cost)
    local okG, gold = pcall(function() return p:GetTreasury():GetGoldBalance() end)
    if not okG or type(gold) ~= "number" or gold < cost then return false end
    local okD = pcall(function() p:GetTreasury():ChangeGoldBalance(-cost) end)
    return okD
end

local function DefenderNearPlot(playerID, plot, maxDist)
    local p = Players[playerID]
    if p == nil or plot == nil then return false end
    local px, py = plot:GetX(), plot:GetY()
    for _, u in p:GetUnits():Members() do
        if Map.GetPlotDistance(u:GetX(), u:GetY(), px, py) <= maxDist then return true end
    end
    for _, c in p:GetCities():Members() do
        if Map.GetPlotDistance(c:GetX(), c:GetY(), px, py) <= maxDist then return true end
    end
    return false
end

local function SetDefenderMsg(playerID, msg)
    Game.SetProperty("OO_DEFENDER_MSG_" .. tostring(playerID), tostring(msg or ""))
    Game.SetProperty("OO_DEFENDER_MSG_TURN_" .. tostring(playerID), Game.GetCurrentGameTurn())
end

-- =====================================================================================
-- Wave 6 (v0.8.0): Rival "Arcane Coalition" Counter-Ritual & Joint-Response System
-- =====================================================================================
local Win -- forward declaration for Elder Sign Banishment

local function IsCoalitionAvailable()
    if g_OldOnesID < 0 or IsBanished() then return false end
    local pOO = Players[g_OldOnesID]
    if pOO == nil then return false end
    return IsAwakened() or PNum(pOO, P_EXPOSURE) >= 50
end

local function FireArcaneCounterRitual(turn, triggerDesc)
    if g_OldOnesID < 0 or IsBanished() then return false, "" end
    local pOO = Players[g_OldOnesID]
    if pOO == nil then return false, "" end
    -- 1. Strip -15 Dread
    local prevD = PNum(pOO, P_DREAD)
    local dreadLost = math.min(prevD, 15)
    pOO:SetProperty(P_DREAD, math.max(0, prevD - 15))
    -- 2. Extend active non-Conquest victory hold / ritual countdown by up to +3 turns
    local maxDelay = 0
    local cHold = PNum(pOO, P_CABAL_HOLD)
    if cHold > 0 then
        local cNew = math.max(0, cHold - 3); pOO:SetProperty(P_CABAL_HOLD, cNew)
        maxDelay = math.max(maxDelay, cHold - cNew)
    end
    local sHold = PNum(pOO, P_SUNKEN_HOLD)
    if sHold > 0 then
        local sNew = math.max(0, sHold - 3); pOO:SetProperty(P_SUNKEN_HOLD, sNew)
        maxDelay = math.max(maxDelay, sHold - sNew)
    end
    local dHold = PNum(pOO, P_DREAM_HOLD)
    if dHold > 0 then
        local dNew = math.max(0, dHold - 3); pOO:SetProperty(P_DREAM_HOLD, dNew)
        maxDelay = math.max(maxDelay, dHold - dNew)
    end
    local chStart = PNum(pOO, P_CHAN_START)
    if chStart > 0 then
        pOO:SetProperty(P_CHAN_START, chStart + 3)
        maxDelay = math.max(maxDelay, 3)
    end
    -- 3. Damage active Spawn / Star Spawn units (-25 HP, strictly floored at 1 HP)
    local damaged = 0
    for _, u in pOO:GetUnits():Members() do
        local row = GameInfo.Units[u:GetType()]
        if row ~= nil and (row.UnitType == "UNIT_OLDONES_SPAWN" or row.UnitType == "UNIT_OLDONES_STAR_SPAWN") then
            local okD = pcall(function()
                local maxHp = (u.GetMaxDamage ~= nil and u:GetMaxDamage()) or 100
                local curDmg = (u.GetDamage ~= nil and u:GetDamage()) or 0
                local cap = math.max(0, maxHp - 1)
                if u.GetDamage ~= nil and u.SetDamage ~= nil then
                    u:SetDamage(math.min(cap, curDmg + 25))
                    damaged = damaged + 1
                elseif u.ChangeDamage ~= nil then
                    local delta = math.max(0, math.min(25, cap - curDmg))
                    if delta > 0 then
                        u:ChangeDamage(delta)
                        damaged = damaged + 1
                    end
                end
            end)
            if not okD then end
        end
    end
    local casts = GNum("OO_COALITION_CASTS") + 1
    Game.SetProperty("OO_COALITION_CASTS", casts)
    Game.SetProperty("OO_COALITION_RESOLVE", 0)
    Game.SetProperty("OO_COALITION_CD_UNTIL", turn + ScaleTurns(6))
    Game.SetProperty("OO_COALITION_LAST_TURN", turn)
    local delayTxt = (maxDelay > 0) and ("+" .. tostring(maxDelay) .. "t delay") or "no active hold delayed"
    local summary = "Arcane Counter-Ritual #" .. tostring(casts) .. " (" .. tostring(triggerDesc) .. "): -" .. tostring(dreadLost) .. " Dread, " .. delayTxt .. ", " .. tostring(damaged) .. " Spawn struck!"
    AppendRecapEvent(turn, "COALITION", summary)
    Log("ARCANE COUNTER-RITUAL: " .. summary)

    -- Cooperative "Elder Sign Banishment": 3 post-Awakening Counter-Rituals banish Cthulhu!
    if IsAwakened() then
        local pCasts = GNum("OO_POST_AWAKEN_CASTS") + 1
        Game.SetProperty("OO_POST_AWAKEN_CASTS", pCasts)
        if pCasts >= 3 and not IsBanished() then
            Game.SetProperty("OO_BANISHED", 1)
            Game.SetProperty("OO_ELDER_SIGN_BANISHED", 1)
            local ooTeam = Players[g_OldOnesID] and Players[g_OldOnesID]:GetTeam() or -1
            -- Aggregate post-Awakening Coalition contributions by defender team (excluding Old Ones' own team)
            local teamScores, teamOrder = {}, {}
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local pd = Players[i]
                if i ~= g_OldOnesID and pd ~= nil and pd:IsMajor() and pd:GetTeam() ~= ooTeam and W9.TeamHasLivingDefender(pd:GetTeam(), ooTeam) then
                    local tm = pd:GetTeam()
                    if teamScores[tm] == nil then
                        teamScores[tm] = 0
                        table.insert(teamOrder, tm)
                    end
                    teamScores[tm] = teamScores[tm] + GNum("OO_POST_AWAKEN_CONTRIB_" .. tostring(i))
                end
            end
            local bestTeam, bestScore = nil, -1
            for _, tm in ipairs(teamOrder) do
                if teamScores[tm] > bestScore then
                    bestScore = teamScores[tm]
                    bestTeam = tm
                end
            end
            AppendRecapEvent(turn, "BANISHMENT", "ELDER SIGN BANISHMENT: The Arcane Coalition sealed the Sleeper beneath the abyss!")
            Log("ELDER SIGN BANISHMENT achieved on turn " .. tostring(turn) .. " (winner team=" .. tostring(bestTeam) .. ")")
            if bestTeam ~= nil then
                Game.SetProperty("OO_WIN_PENDING", "ELDER_SIGN")
                Game.SetProperty("OO_WIN_PENDING_TEAM", bestTeam)
                if Win ~= nil then Win("ELDER_SIGN", bestTeam) end
            end
            summary = "ELDER SIGN BANISHMENT! The Arcane Coalition sealed the Sleeper beneath the abyss!"
        end
    end
    if W9 ~= nil and W9.TickBossPhases ~= nil then W9.TickBossPhases() end
    return true, summary
end

-- Returns (fired, addedDelta)
local function AddCoalitionResolve(amount, reason, actorID)
    if amount <= 0 or not IsCoalitionAvailable() then return false, 0 end
    local turn = Game.GetCurrentGameTurn()
    if turn < GNum("OO_COALITION_CD_UNTIL") then return false, 0 end
    local prev = GNum("OO_COALITION_RESOLVE")
    local res = math.min(100, prev + amount)
    local delta = res - prev
    Game.SetProperty("OO_COALITION_RESOLVE", res)
    if actorID ~= nil and delta > 0 then
        local cKey = "OO_COALITION_CONTRIB_" .. tostring(actorID)
        Game.SetProperty(cKey, GNum(cKey) + delta)
        if IsAwakened() then
            local pKey = "OO_POST_AWAKEN_CONTRIB_" .. tostring(actorID)
            Game.SetProperty(pKey, GNum(pKey) + delta)
        end
    end
    if res >= 100 then
        local _, summary = FireArcaneCounterRitual(turn, reason)
        if actorID ~= nil then
            SetDefenderMsg(actorID, summary ~= "" and summary or "Arcane Counter-Ritual unleashed!")
        end
        return true, delta
    end
    return false, delta
end

local function OnChannelCounterRitual(playerID, params)
    if g_OldOnesID < 0 or playerID == g_OldOnesID or IsBanished() then return end
    local p = Players[playerID]
    if p == nil or not p:IsAlive() then return end
    if not IsCoalitionAvailable() then
        SetDefenderMsg(playerID, "Arcane Coalition unlocks at 50% Exposure or Awakening.")
        return
    end
    local turn = Game.GetCurrentGameTurn()
    local globalCd = GNum("OO_COALITION_CD_UNTIL")
    if turn < globalCd then
        SetDefenderMsg(playerID, "Coalition Counter-Ritual recharging (" .. tostring(globalCd - turn) .. "t left).")
        return
    end
    local cdKey = "OO_CHANNEL_CD_" .. tostring(playerID)
    local pCd = GNum(cdKey)
    if turn < pCd then
        SetDefenderMsg(playerID, "Your mages need " .. tostring(pCd - turn) .. "t before channeling again.")
        return
    end
    local cost = ScaleTurns(90)
    if not DebitGoldChecked(p, cost) then
        SetDefenderMsg(playerID, "Need " .. tostring(cost) .. " Gold to Channel Counter-Ritual.")
        return
    end
    Game.SetProperty(cdKey, turn + ScaleTurns(4))
    W9.BumpStat("CHANNEL", playerID)
    local fired = AddCoalitionResolve(25, "P" .. tostring(playerID) .. " Channel", playerID)
    if not fired then
        SetDefenderMsg(playerID, "Channeled Arcane Counter-Ritual (+25 Resolve -> " .. tostring(GNum("OO_COALITION_RESOLVE")) .. "/100).")
    end
end

local function TickAICoalition(turn)
    if not IsCoalitionAvailable() or not AnyAIRival() then return end
    if turn < GNum("OO_COALITION_CD_UNTIL") then return end
    if (turn % 4) == 0 then
        AddCoalitionResolve(6, "AI Coalition", nil)
    end
end

local function OnInvestigate(playerID, params)
    -- Defenders may root out cult cells before AND after Awakening (post-rise counterplay).
    if g_OldOnesID < 0 or playerID == g_OldOnesID or IsBanished() then return end
    local p = Players[playerID]
    if p == nil or params == nil then return end
    local x, y = tonumber(params.X), tonumber(params.Y)
    if x == nil or y == nil then return end
    for _, city in p:GetCities():Members() do
        if city:GetX() == x and city:GetY() == y then
            local cost = ScaleTurns(100)
            if not DebitGoldChecked(p, cost) then
                SetDefenderMsg(playerID, "Need " .. tostring(cost) .. " Gold to Investigate.")
                return
            end
            local lvl = GetInfluence(playerID, city:GetID())
            if lvl > 0 then
                Game.SetProperty(InfluenceKey(playerID, city:GetID()), 0)
                AddExposure(10, "investigation by " .. playerID)
                W9.BumpStat("INV", playerID)
                local fired, rDelta = AddCoalitionResolve(12, "Investigate", playerID)
                PublishNetworkSummary()
                if not fired then
                    local rTxt = (rDelta > 0) and (", +" .. tostring(rDelta) .. " Resolve") or ""
                    SetDefenderMsg(playerID, "Cult cell rooted out in " .. SafeCityName(city) .. "! (+10 Exposure" .. rTxt .. ")")
                end
            else
                SetDefenderMsg(playerID, "Investigation of " .. SafeCityName(city) .. " found no cult presence.")
            end
            return
        end
    end
end

local function OnSanityPurge(playerID, params)
    if g_OldOnesID < 0 or playerID == g_OldOnesID or IsBanished() then return end
    local p = Players[playerID]
    if p == nil or params == nil then return end
    local x, y = tonumber(params.X), tonumber(params.Y)
    if x == nil or y == nil then return end
    for _, city in p:GetCities():Members() do
        if city:GetX() == x and city:GetY() == y then
            if GetMadness(playerID, city:GetID()) <= 0 then
                SetDefenderMsg(playerID, SafeCityName(city) .. " has no Madness to purge (0 Gold spent).")
                return
            end
            local cost = ScaleTurns(80)
            if not DebitGoldChecked(p, cost) then
                SetDefenderMsg(playerID, "Need " .. tostring(cost) .. " Gold for Sanity Purge.")
                return
            end
            AddMadness(playerID, city:GetID(), -50, "human sanity purge")
            AddExposure(8, "sanity purge by " .. playerID)
            PublishNetworkSummary()
            SetDefenderMsg(playerID, "Sanity Purge calmed " .. SafeCityName(city) .. " (-50 Madness).")
            return
        end
    end
end

local function OnSealRift(playerID, params)
    if g_OldOnesID < 0 or playerID == g_OldOnesID or IsBanished() then return end
    local p = Players[playerID]
    if p == nil or params == nil then return end
    local x, y = tonumber(params.X), tonumber(params.Y)
    if x == nil or y == nil then return end
    local plot = Map.GetPlot(x, y)
    if plot == nil then return end
    if not DefenderNearPlot(playerID, plot, 2) then
        SetDefenderMsg(playerID, "Move a unit within 2 tiles of the Rift to seal it.")
        return
    end
    local cost = ScaleTurns(120)
    -- Verify Rift exists BEFORE debiting Gold
    local hasRift = false
    for _, idx in ipairs(SplitRifts()) do if idx == plot:GetIndex() then hasRift = true; break end end
    if not hasRift then
        SetDefenderMsg(playerID, "No Abyssal Rift on selected tile (0 Gold spent).")
        return
    end
    if not DebitGoldChecked(p, cost) then
        SetDefenderMsg(playerID, "Need " .. tostring(cost) .. " Gold to Seal Rift.")
        return
    end
    if RemoveFromList(P_RIFTS, plot:GetIndex()) then
        if #SplitRifts() == 0 and GNum("OO_CORRUPT_WONDERS") > 0 then
            Game.SetProperty("OO_CORRUPT_WONDERS", 0)
        end
        AddExposure(12, "rift sealed by " .. playerID)
        W9.BumpStat("SEAL", playerID)
        local fired, rDelta = AddCoalitionResolve(20, "Seal Rift", playerID)
        PublishNetworkSummary()
        if not fired then
            local rTxt = (rDelta > 0) and (" (+" .. tostring(rDelta) .. " Resolve)") or ""
            SetDefenderMsg(playerID, "Abyssal Rift sealed at (" .. x .. "," .. y .. ")!" .. rTxt)
        end
    end
end

local function OnPing(playerID, params)
    local n = GNum(P_PING) + 1
    Game.SetProperty(P_PING, n)
    local roll = Game.GetRandNum(1000, "OldOnes ping")
    Log("PING from player " .. tostring(playerID) .. " count=" .. n .. " roll=" .. tostring(roll))
end

-- ---------- Awakening sequence ----------
local function PlotCall(plot, method)
    if plot == nil or plot[method] == nil then return nil end
    local ok, v = pcall(function() return plot[method](plot) end)
    if ok then return v end
    return nil
end

local function PlotHasAnyCity(plot)
    if PlotCall(plot, "IsCity") == true then return true end
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if p ~= nil and p.GetCities ~= nil then
            local okC, cities = pcall(function() return p:GetCities() end)
            if okC and cities ~= nil then
                for _, c in cities:Members() do
                    if c:GetX() == plot:GetX() and c:GetY() == plot:GetY() then return true end
                end
            end
        end
    end
    return false
end

-- Eligible for R'lyeh only if not a mountain, not a city, not rival-owned, and free of features/improvements.
local function IsEligibleRlyehPlot(plot)
    if plot == nil then return false end
    if PlotCall(plot, "IsMountain") == true or PlotCall(plot, "IsImpassable") == true then return false end
    if PlotCall(plot, "IsNaturalWonder") == true then return false end
    if PlotHasAnyCity(plot) then return false end
    local owner = PlotCall(plot, "GetOwner")
    if type(owner) == "number" and owner >= 0 and owner ~= g_OldOnesID then return false end
    local feat = PlotCall(plot, "GetFeatureType")
    if type(feat) == "number" and feat >= 0 then return false end
    local imp = PlotCall(plot, "GetImprovementType")
    if type(imp) == "number" and imp >= 0 then return false end
    return true
end

-- Found without speculative map edits. Only the intended origin (the sunken lair plot) may be
-- raised from water, and its terrain is restored if the city is not actually created.
local function TryFoundRlyehAt(pPlayer, plot, allowConvert)
    if plot == nil then return nil end
    local wasWater = PlotCall(plot, "IsWater") == true
    local oldTerrain = PlotCall(plot, "GetTerrainType")
    if wasWater then
        if not allowConvert then return nil end
        local terrain = GameInfo.Terrains[g_Pack.RisenTerrainType] or GameInfo.Terrains["TERRAIN_GRASS"]
        if terrain == nil then return nil end
        local okT, resT = pcall(function() return TerrainBuilder.SetTerrainType(plot, terrain.Index) end)
        local stillWater = PlotCall(plot, "IsWater") == true
        local curT = PlotCall(plot, "GetTerrainType")
        if not okT or resT == false or stillWater or (type(curT) == "number" and curT ~= terrain.Index) then
            if oldTerrain ~= nil then pcall(function() TerrainBuilder.SetTerrainType(plot, oldTerrain) end) end
            return nil
        end
    end
    local before = pPlayer:GetCities():GetCount()
    local okC, city = pcall(function() return pPlayer:GetCities():Create(plot:GetX(), plot:GetY()) end)
    if okC and city ~= nil and pPlayer:GetCities():GetCount() > before then return city end
    if wasWater and oldTerrain ~= nil then
        pcall(function() TerrainBuilder.SetTerrainType(plot, oldTerrain) end)
    end
    return nil
end

local function RaiseLair(pPlayer)
    if GNum("OO_AWAKEN_STEP_RAISED") == 1 and pPlayer:GetCities():GetCount() > 0 then return true end
    local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
    local ox = (lair ~= nil) and lair:GetX() or GNum("OO_LAIR_ORIGIN_X")
    local oy = (lair ~= nil) and lair:GetY() or GNum("OO_LAIR_ORIGIN_Y")
    local originPlot = Map.GetPlot(ox, oy)

    local function Commit(cPlot)
        Game.SetProperty("OO_AWAKEN_STEP_RAISED", 1)
        Game.SetProperty("OO_RLYEH_X", cPlot:GetX())
        Game.SetProperty("OO_RLYEH_Y", cPlot:GetY())
        if lair ~= nil then pcall(function() UnitManager.Kill(lair) end) end
        Log("R'lyeh founded at (" .. cPlot:GetX() .. "," .. cPlot:GetY() .. ")")
    end

    -- 1) The origin itself, if it is already legal land.
    if IsEligibleRlyehPlot(originPlot) and PlotCall(originPlot, "IsWater") ~= true then
        if TryFoundRlyehAt(pPlayer, originPlot, false) ~= nil then Commit(originPlot); return true end
    end

    -- 2) Nearest eligible, unowned, already-legal land (coastal preferred), ordered by distance,
    --    then coastal preference, then plot index. No terrain is changed.
    local w, h = 20, 20
    if Map.GetGridSize ~= nil then w, h = Map.GetGridSize() end
    local land = {}
    for radius = 1, 6 do
        for dx = -radius, radius do
            for dy = -radius, radius do
                local px, py = (ox + dx) % w, oy + dy
                if py >= 0 and py < h then
                    local p = Map.GetPlot(px, py)
                    if p ~= nil and Map.GetPlotDistance(ox, oy, px, py) == radius
                        and PlotCall(p, "IsWater") ~= true and IsEligibleRlyehPlot(p) then
                        table.insert(land, { plot = p, dist = radius, coast = (PlotCall(p, "IsCoastalLand") == true) and 0 or 1 })
                    end
                end
            end
        end
    end
    table.sort(land, function(a, b)
        if a.dist ~= b.dist then return a.dist < b.dist end
        if a.coast ~= b.coast then return a.coast < b.coast end
        return a.plot:GetIndex() < b.plot:GetIndex()
    end)
    for _, c in ipairs(land) do
        if TryFoundRlyehAt(pPlayer, c.plot, false) ~= nil then Commit(c.plot); return true end
    end

    -- 3) Last resort: raise the intended origin from the water, restoring it if Create fails.
    if IsEligibleRlyehPlot(originPlot) and PlotCall(originPlot, "IsWater") == true then
        if TryFoundRlyehAt(pPlayer, originPlot, true) ~= nil then Commit(originPlot); return true end
    end
    Log("ERROR: Failed to found R'lyeh near (" .. ox .. "," .. oy .. "); will retry next turn without locking awakened state.")
    return false
end

local function WaveSites()
    local sites = SplitSites()
    if #sites == 0 then
        local lair = FindUnitOfType(Players[g_OldOnesID], g_Pack.LairUnitType)
        if lair ~= nil then
            sites = { Map.GetPlot(lair:GetX(), lair:GetY()):GetIndex() }
        elseif GNum("OO_AWAKEN_STEP_RAISED") == 1 then
            local rp = Map.GetPlot(GNum("OO_RLYEH_X"), GNum("OO_RLYEH_Y"))
            if rp ~= nil then sites = { rp:GetIndex() } end
        end
    end
    return sites
end

-- Deliver Wave 1 Dread bonus spawns independently across all emergence sites so retries never drop or stall Waves 2-3.
local function DeliverWave1Bonus()
    if GNum("OO_WAVE1_BONUS_DONE") == 1 then return 0, true end
    local sites = WaveSites()
    if #sites == 0 then return 0, false end
    if GNum("OO_WAVE1_BONUS_ENTITLED_SET") == 0 then
        local entitled = math.min(ScaleByMajors(6), math.floor(PNum(Players[g_OldOnesID], P_DREAD) / 100))
        Game.SetProperty("OO_WAVE1_BONUS_ENTITLED", entitled)
        Game.SetProperty("OO_WAVE1_BONUS_ENTITLED_SET", 1)
    end
    local entitled = GNum("OO_WAVE1_BONUS_ENTITLED")
    local done = GNum("OO_WAVE1_BONUS_SPAWNED")
    local spawned = 0
    for _ = done + 1, entitled do
        local placed = nil
        for _, sIdx in ipairs(sites) do
            local plot = Map.GetPlotByIndex(sIdx)
            if plot ~= nil then
                local ok, u = pcall(function()
                    return UnitManager.InitUnitValidAdjacentHex(g_OldOnesID, "UNIT_OLDONES_SPAWN", plot:GetX(), plot:GetY())
                end)
                placed = (ok and u ~= nil) and u or SpawnUnit(g_OldOnesID, "UNIT_OLDONES_SPAWN", plot:GetX(), plot:GetY())
                if placed ~= nil then break end
            end
        end
        if placed ~= nil then
            spawned = spawned + 1
            done = done + 1
        else
            break
        end
    end
    Game.SetProperty("OO_WAVE1_BONUS_SPAWNED", done)
    if done >= entitled then
        Game.SetProperty("OO_WAVE1_BONUS_DONE", 1)
        return spawned, true
    end
    Log("Wave 1 Dread bonus incomplete (" .. tostring(done) .. "/" .. tostring(entitled) .. "); will retry independently.")
    return spawned, false
end

-- Spawns only missing units per (wave, site, unitType), migrating legacy v0.7 site counts so reloads never duplicate.
local function EmergeWave(waveNum)
    local sites = WaveSites()
    if #sites == 0 then
        Log("Wave " .. waveNum .. " has no emergence site yet; will retry.")
        return 0, false
    end
    local waveRows = {}
    for row in GameInfo.OldOnes_EmergenceSpawns() do
        if row.LorePackType == g_Pack.LorePackType and (row.WaveNumber or 1) == waveNum then
            table.insert(waveRows, row)
        end
    end
    local spawned = 0
    local complete = true
    for _, plotIndex in ipairs(sites) do
        local plot = Map.GetPlotByIndex(plotIndex)
        if plot ~= nil then
            -- Legacy v0.7 migration: if no per-unitType keys exist yet, credit OO_WAVE_<w>_SITE_<idx> in row order.
            local anyNewKey = false
            for _, row in ipairs(waveRows) do
                if GNum("OO_W" .. waveNum .. "_S" .. plotIndex .. "_" .. tostring(row.UnitType)) > 0 then
                    anyNewKey = true; break
                end
            end
            if not anyNewKey then
                local legacyKey = "OO_WAVE_" .. waveNum .. "_SITE_" .. plotIndex
                local legacyLeft = GNum(legacyKey)
                if legacyLeft > 0 then
                    for _, row in ipairs(waveRows) do
                        local target = row.CountPerSite or 1
                        local credit = math.min(target, legacyLeft)
                        if credit > 0 then
                            Game.SetProperty("OO_W" .. waveNum .. "_S" .. plotIndex .. "_" .. tostring(row.UnitType), credit)
                            legacyLeft = legacyLeft - credit
                        end
                    end
                    Game.SetProperty(legacyKey, 0)
                end
            end
            for _, row in ipairs(waveRows) do
                local rowKey = "OO_W" .. waveNum .. "_S" .. plotIndex .. "_" .. tostring(row.UnitType)
                local delivered = GNum(rowKey)
                local target = row.CountPerSite or 1
                for _ = delivered + 1, target do
                    local ok, u = pcall(function()
                        return UnitManager.InitUnitValidAdjacentHex(g_OldOnesID, row.UnitType, plot:GetX(), plot:GetY())
                    end)
                    local made = (ok and u ~= nil) and u or SpawnUnit(g_OldOnesID, row.UnitType, plot:GetX(), plot:GetY())
                    if made ~= nil then
                        delivered = delivered + 1
                        spawned = spawned + 1
                    else
                        break
                    end
                end
                Game.SetProperty(rowKey, delivered)
                if delivered < target then complete = false end
            end
        else
            complete = false
        end
    end
    if waveNum == 1 then
        local bSpawned, _ = DeliverWave1Bonus()
        spawned = spawned + bSpawned
        -- Bonus spawns retry independently via TickAwakeningWaves so a blocked bonus never stalls Waves 2-3.
    end
    if complete then
        Game.SetProperty(P_AWAKEN_WAVE, math.max(GNum(P_AWAKEN_WAVE), waveNum))
    else
        Log("Wave " .. waveNum .. " incomplete (spawn failures); will retry missing units.")
    end
    return spawned, complete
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

local function RivalAtWar(pDiplo, i)
    if pDiplo.IsAtWarWith == nil then return nil end
    local ok, w = pcall(function() return pDiplo:IsAtWarWith(i) end)
    if not ok then return nil end
    return w and true or false
end

-- Declares war on every living rival major and requires positive confirmation. Returns true only if all are confirmed at war.
local function DeclareWarOnAll(pPlayer)
    local okD, pDiplo = pcall(function() return pPlayer:GetDiplomacy() end)
    if not okD or pDiplo == nil or pDiplo.DeclareWarOn == nil then
        Log("WAR: diplomacy API unavailable; war step stays pending.")
        return false
    end
    local allOk = true
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            local atWar = RivalAtWar(pDiplo, i)
            if atWar ~= true then
                pcall(function() if not pDiplo:HasMet(i) then pDiplo:SetHasMet(i) end end)
                local ok, res = pcall(function() return pDiplo:DeclareWarOn(i) end)
                atWar = RivalAtWar(pDiplo, i)
                local confirmed = (ok and res ~= false and atWar == true)
                if not confirmed then
                    allOk = false
                    Log("WAR: declaration against player " .. i .. " not positively confirmed; stays pending.")
                end
            end
            if atWar == true then
                pcall(function() pDiplo:NeverMakePeaceWith(i) end)
            end
        end
    end
    return allOk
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
                    if kind == "COASTAL_CITY" and plot:IsCoastalLand() then table.insert(targets, plot)
                    elseif kind == "RIVER_CITY" and (plot.IsRiver == nil or plot:IsRiver()) then table.insert(targets, plot) end
                end
            end
        end
    end
    return targets
end

local function Catastrophe()
    if GameInfo.RandomEvents == nil then return 0 end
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
                    local ok = pcall(function() GameRandomEvents.ApplyEvent({ EventType = ev.Index, X = plot:GetX(), Y = plot:GetY() }) end)
                    if ok then fired = fired + 1 end
                end
            end
        end
    end
    return fired
end

local function FamilyCrisisOn()
    return CfgNumber("OLDONES_FAMILY_CRISIS", 1) ~= 0
end

local function ResponseWindowTurns()
    -- 18 turns on Standard; never fewer than 10 (Online speed scales 18 -> 9, floored to 10).
    return math.max(10, ScaleTurns(18))
end

local function ResponseWindowLeft()
    if not FamilyCrisisOn() or not IsAwakened() then return 0 end
    local aw = GNum("OO_AWAKENED_TURN")
    if aw <= 0 then aw = GNum(P_AWAKEN_TURN) end
    if aw <= 0 then return 0 end
    return math.max(0, aw + ResponseWindowTurns() - Game.GetCurrentGameTurn())
end

local function PublishResponseWindow()
    Game.SetProperty("OO_RESPONSE_WINDOW_LEFT", ResponseWindowLeft())
end

-- Finish any Awakening sub-step that has not been confirmed yet (war, waves, disaster).
local function CompleteAwakenSteps(pPlayer)
    if GNum(P_AWAKEN_WAVE) < 1 then EmergeWave(1) end
    if GNum("OO_AWAKEN_STEP_WAR") == 0 then
        if DeclareWarOnAll(pPlayer) then
            Game.SetProperty("OO_AWAKEN_STEP_WAR", 1)
        end
    end
    if GNum("OO_AWAKEN_STEP_DISASTER") == 0 then
        Catastrophe()
        Game.SetProperty("OO_AWAKEN_STEP_DISASTER", 1)
    end
    if GNum("OO_CATASTROPHE_DONE") == 0 then
        local sites = WaveSites()
        local siteCount = math.min(4, #sites)
        local shockSites = {}
        for idx = 1, siteCount do
            local pl = Map.GetPlotByIndex(sites[idx])
            if pl ~= nil then table.insert(shockSites, pl) end
        end
        local hits = 0
        local seenUnit = {}
        for i = 0, MAX_PLAYER_SLOTS - 1 do
            local pOther = Players[i]
            local isBarb = (pOther ~= nil and pOther.IsBarbarian ~= nil and pOther:IsBarbarian()) or (i == 63)
            if i ~= g_OldOnesID and not isBarb and pOther ~= nil and pOther:IsAlive() and pOther:IsMajor() then
                for _, u in pOther:GetUnits():Members() do
                    local uid = tostring(i) .. ":" .. tostring((u.GetID ~= nil and u:GetID()) or 0)
                    if not seenUnit[uid] then
                        local uRow = GameInfo.Units[u:GetType()]
                        local isCombat = uRow ~= nil and ((uRow.Combat or 0) > 0 or (uRow.RangedCombat or 0) > 0 or (uRow.Bombard or 0) > 0)
                        if isCombat then
                            for _, sPlot in ipairs(shockSites) do
                                if Map.GetPlotDistance(u:GetX(), u:GetY(), sPlot:GetX(), sPlot:GetY()) <= 2 then
                                    seenUnit[uid] = true
                                    pcall(function()
                                        local maxHp = (u.GetMaxDamage ~= nil and u:GetMaxDamage()) or 100
                                        local curDmg = (u.GetDamage ~= nil and u:GetDamage()) or 0
                                        local cap = math.max(0, maxHp - 1)
                                        if u.GetDamage ~= nil and u.SetDamage ~= nil then
                                            u:SetDamage(math.min(cap, curDmg + 15))
                                            hits = hits + 1
                                        elseif u.GetDamage ~= nil and u.ChangeDamage ~= nil then
                                            local delta = math.max(0, math.min(15, cap - curDmg))
                                            if delta > 0 then u:ChangeDamage(delta); hits = hits + 1 end
                                        end
                                    end)
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
        Game.SetProperty("OO_CATASTROPHE_HITS", hits)
        Game.SetProperty("OO_CATASTROPHE_DONE", 1)
        local nX = GNum("OO_RLYEH_X")
        local nY = GNum("OO_RLYEH_Y")
        if #shockSites > 0 and nX == 0 and nY == 0 then
            nX, nY = shockSites[1]:GetX(), shockSites[1]:GetY()
        end
        local catSummary = "THE STARS ARE RIGHT: Abyssal tremors & tidal surges rock " .. tostring(#shockSites) .. " coastlines (" .. tostring(hits) .. " rival units battered)!"
        AppendRecapEvent(Game.GetCurrentGameTurn(), "CATASTROPHE", catSummary)
        Log("AWAKENING CATASTROPHE: " .. catSummary)
        for i = 0, MAX_PLAYER_SLOTS - 1 do
            local pAny = Players[i]
            if pAny ~= nil and pAny:IsAlive() and pAny:IsMajor() then
                NotifyOldOnes(i, "THE STARS ARE RIGHT", catSummary, nX, nY)
            end
        end
    end
end

local function DoAwaken(reason)
    local pPlayer = Players[g_OldOnesID]
    local turn = Game.GetCurrentGameTurn()
    if IsBanished() then return end
    if not RaiseLair(pPlayer) then
        -- Nothing is published (no awakened flag, banner, or Cabal forfeiture) until the city exists.
        Game.SetProperty(P_AWAKENED, 0)
        return
    end
    Game.SetProperty(P_AWAKENED, 1)
    Game.SetProperty(P_AWAKEN_TURN, turn)
    Game.SetProperty("OO_AWAKENED_TURN", turn)
    Game.SetProperty(P_AWAKEN_BANNER, turn)
    pPlayer:SetProperty(P_CABAL_DEAD, 1)
    if GNum("OO_AWAKEN_HOLDS_RESET") == 0 then
        Game.SetProperty("OO_AWAKEN_HOLDS_RESET", 1)
        -- Emergence resets every non-Conquest victory countdown so pre-Awakening progress
        -- can never produce an instant post-reveal victory.
        pPlayer:SetProperty(P_CABAL_HOLD, 0)
        pPlayer:SetProperty(P_SUNKEN_HOLD, 0)
        pPlayer:SetProperty(P_DREAM_HOLD, 0)
        pPlayer:SetProperty(P_CHAN_START, 0)
        Game.SetProperty("OO_RITUAL_PUBLIC", "")
    end
    PublishResponseWindow()
    Log("=== THE OLD ONES AWAKEN (" .. tostring(reason) .. ") ===")
    UpgradeHiddenUnits(pPlayer)
    CompleteAwakenSteps(pPlayer)
    Game.SetProperty("OO_CRISIS_STAGE", 1)
    Game.SetProperty("OO_CRISIS_STAGE_TEXT", "Stage I: The Rising (0%)")
    AppendRecapEvent(turn, "AWAKEN", "R'lyeh rose at (" .. I(GNum("OO_RLYEH_X")) .. "," .. I(GNum("OO_RLYEH_Y")) .. ")! Stage I: The Rising.")
    W9.EnterBossPhase(1)
    W9.DeliverBoonStarSpawn()
    W9.TryTomeStarSpawn()
end

local function TickAwakeningWaves(turn)
    if not IsAwakened() then return end
    -- Always retry pending war declarations and undelivered Wave 1 Dread bonus even after all 3 waves finish!
    if GNum("OO_AWAKEN_STEP_WAR") == 0 and g_OldOnesID >= 0 then
        if DeclareWarOnAll(Players[g_OldOnesID]) then Game.SetProperty("OO_AWAKEN_STEP_WAR", 1) end
    end
    if GNum("OO_WAVE1_BONUS_DONE") == 0 and GNum("OO_WAVE1_BONUS_ENTITLED_SET") == 1 then
        DeliverWave1Bonus()
    end
    W9.DeliverBoonStarSpawn()
    local waveDone = GNum(P_AWAKEN_WAVE)
    if waveDone >= (g_Pack.AwakenWaveCount or 3) then return end
    local awakenTurn = GNum(P_AWAKEN_TURN)
    local interval = ScaleTurns(g_Pack.AwakenWaveIntervalTurns or 5)
    local nextWave = waveDone + 1
    if turn >= awakenTurn + (nextWave - 1) * interval then EmergeWave(nextWave) end
end

-- ---------- 5 Data-Driven Win Paths + Risk R12 ----------
local function AwardPreAwakeningMilestone(pathName)
    local key = "OO_MILESTONE_" .. pathName
    if GNum(key) == 1 then return end
    Game.SetProperty(key, 1)
    AddDread(40, "pre-awakening milestone: " .. pathName)
    Log("FAMILY CRISIS MILESTONE [" .. pathName .. "]: +40 Dread Awakening Invasion Bonus!")
end

local function CanOldOnesWinNow(pathName)
    if IsBanished() or GNum("OO_WIN_RECORDED") == 1 then return false end
    -- Anti-passive-win guard: doing literally nothing can NEVER win a non-Conquest eldritch path
    if pathName ~= "CONQUEST" and GNum("OO_PAID_PREPS") < 1 then return false end
    if IsAwakened() and pathName ~= "CONQUEST" and ResponseWindowLeft() > 0 then
        -- Family Crisis response window: defenders get time to react before any non-Conquest win.
        return false
    end
    if not IsAwakened() then
        -- Family Crisis preset (default ON): guarantees the Awakening reveal; pre-Awakening milestones grant invasion bonuses!
        if CfgNumber("OLDONES_FAMILY_CRISIS", 1) ~= 0 then
            AwardPreAwakeningMilestone(pathName)
            return false
        end
        -- Even in classic stealth mode, prevent ultra-early Turn-50 rush wins
        if Game.GetCurrentGameTurn() < ScaleTurns(100) then return false end
    end
    return true
end

local function VictoryRowFor(pathName)
    if GameInfo.Victories == nil then return nil end
    if pathName == "ELDER_SIGN" then return GameInfo.Victories["VICTORY_CONQUEST"] end
    return GameInfo.Victories["VICTORY_OLDONES_" .. pathName] or GameInfo.Victories[pathName]
end

-- Helper: re-checks whether a specific team currently satisfies R12 Domination or Culture.
local function TeamSatisfiesR12(pathName, teamID)
    if IsAwakened() or CfgNumber("OLDONES_R12_MITIGATION", 0) == 0 then return false end
    local row = GameInfo.Victories and GameInfo.Victories[pathName]
    if row == nil then return false end
    if Game.IsVictoryEnabled ~= nil then
        local okE, en = pcall(function() return Game.IsVictoryEnabled(row.Index) end)
        if not okE or not en then return false end
    end
    local allFoundingNonOO, livingNonOO = {}, {}
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsMajor() then
            table.insert(allFoundingNonOO, i)
            if p:IsAlive() then table.insert(livingNonOO, i) end
        end
    end
    if #allFoundingNonOO < 2 then return false end
    if pathName == "VICTORY_CONQUEST" then
        for _, cid in ipairs(livingNonOO) do
            local p = Players[cid]
            if p:GetTeam() == teamID then
                local heldDistinct, heldCount = {}, 0
                for _, city in p:GetCities():Members() do
                    local okO, isCap = pcall(function() return city:IsOriginalCapital() end)
                    local okOwner, origOwner = pcall(function() return city:GetOriginalOwner() end)
                    local inRoster = false
                    for _, fid in ipairs(allFoundingNonOO) do if fid == origOwner then inRoster = true; break end end
                    if okO and isCap and okOwner and inRoster and not heldDistinct[origOwner] then
                        heldDistinct[origOwner] = true
                        heldCount = heldCount + 1
                    end
                end
                if heldDistinct[cid] and heldCount >= #allFoundingNonOO then return true end
            end
        end
        return false
    elseif pathName == "VICTORY_CULTURE" then
        if #livingNonOO < 2 then return false end
        for _, cid in ipairs(livingNonOO) do
            local p = Players[cid]
            if p:GetTeam() == teamID then
                local okF, foreign = pcall(function() return p:GetCulture():GetTouristsTo() end)
                if okF and type(foreign) == "number" and foreign > 0 then
                    local beatsAll = true
                    for _, oid in ipairs(livingNonOO) do
                        if oid ~= cid then
                            local okD, dom = pcall(function() return Players[oid]:GetCulture():GetStaycationers() end)
                            if not okD or type(dom) ~= "number" or foreign <= dom then beatsAll = false; break end
                        end
                    end
                    if beatsAll then return true end
                end
            end
        end
        return false
    end
    return false
end

-- Records a winner ONLY after the engine accepts AND positively confirms the victory request.
Win = function(pathName, winnerTeamID)
    if GNum("OO_WIN_RECORDED") == 1 then return end
    local isOldOnesWin = (winnerTeamID == nil) or (g_OldOnesID >= 0 and Players[g_OldOnesID] ~= nil and winnerTeamID == Players[g_OldOnesID]:GetTeam())
    if isOldOnesWin and IsBanished() then return end
    local teamID = winnerTeamID
    if teamID == nil then teamID = Players[g_OldOnesID]:GetTeam() end
    Game.SetProperty("OO_WIN_PENDING", pathName)
    Game.SetProperty("OO_WIN_PENDING_TEAM", teamID)
    if Game.SetWinningTeam == nil then
        Log("WIN pending [" .. tostring(pathName) .. "]: Game.SetWinningTeam unavailable.")
        return
    end
    local vRow = VictoryRowFor(pathName)
    if vRow == nil then
        Log("WIN pending [" .. tostring(pathName) .. "]: victory row missing.")
        return
    end
    local ok, setRes = pcall(function() return Game.SetWinningTeam(teamID, vRow.Index) end)
    if not ok or setRes == false then
        Log("WIN pending [" .. tostring(pathName) .. "]: SetWinningTeam failed/rejected; will retry.")
        return
    end
    if Game.GetWinningTeam ~= nil then
        local okG, wt = pcall(function() return Game.GetWinningTeam() end)
        if not okG or type(wt) ~= "number" or wt ~= teamID then
            Log("WIN pending [" .. tostring(pathName) .. "]: GetWinningTeam did not confirm team " .. tostring(teamID) .. " (got " .. tostring(wt) .. ").")
            return
        end
    elseif setRes ~= true then
        Log("WIN pending [" .. tostring(pathName) .. "]: GetWinningTeam unavailable and SetWinningTeam did not return true; will retry.")
        return
    end
    Game.SetProperty("OO_WIN_RECORDED", 1)
    Game.SetProperty(P_WINNER_TEAM, teamID)
    Game.SetProperty(P_WINNER_PATH, pathName)
    Game.SetProperty("OO_WIN_PENDING", "")
    AppendRecapEvent(Game.GetCurrentGameTurn(), "VICTORY", "Team " .. tostring(teamID) .. " achieved " .. tostring(pathName) .. "!")
end

local function RetryPendingWin()
    if GNum("OO_WIN_RECORDED") == 1 then return end
    local pending = Game.GetProperty("OO_WIN_PENDING")
    if pending == nil or pending == "" then return end
    local pathName = tostring(pending)
    local team = Game.GetProperty("OO_WIN_PENDING_TEAM")
    local teamID = type(team) == "number" and team or nil
    if pathName == "ELDER_SIGN" then
        if GNum("OO_ELDER_SIGN_BANISHED") ~= 1 or not IsBanished() then
            Game.SetProperty("OO_WIN_PENDING", "")
            Log("WIN pending [ELDER_SIGN] cleared: no longer eligible.")
            return
        end
        local ooTeam = Players[g_OldOnesID] and Players[g_OldOnesID]:GetTeam() or -1
        local teamAlive = false
        if teamID ~= nil and teamID ~= ooTeam then
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local pd = Players[i]
                if i ~= g_OldOnesID and pd ~= nil and pd:IsAlive() and pd:IsMajor() and pd:GetTeam() == teamID then
                    teamAlive = true; break
                end
            end
        end
        if not teamAlive then
            -- Re-pick highest post-Awakening contributing living defender team
            local teamScores, teamOrder = {}, {}
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local pd = Players[i]
                if i ~= g_OldOnesID and pd ~= nil and pd:IsMajor() and pd:GetTeam() ~= ooTeam and W9.TeamHasLivingDefender(pd:GetTeam(), ooTeam) then
                    local tm = pd:GetTeam()
                    if teamScores[tm] == nil then teamScores[tm] = 0; table.insert(teamOrder, tm) end
                    teamScores[tm] = teamScores[tm] + GNum("OO_POST_AWAKEN_CONTRIB_" .. tostring(i))
                end
            end
            local bestTeam, bestScore = nil, -1
            for _, tm in ipairs(teamOrder) do
                if teamScores[tm] > bestScore then bestScore = teamScores[tm]; bestTeam = tm end
            end
            if bestTeam == nil then
                Game.SetProperty("OO_WIN_PENDING", "")
                Log("WIN pending [ELDER_SIGN] cleared: no living defender team remains.")
                return
            end
            teamID = bestTeam
            Game.SetProperty("OO_WIN_PENDING_TEAM", teamID)
        end
    elseif pathName == "VICTORY_CONQUEST" or pathName == "VICTORY_CULTURE" then
        if teamID == nil or not TeamSatisfiesR12(pathName, teamID) then
            Game.SetProperty("OO_WIN_PENDING", "")
            Log("WIN pending [" .. pathName .. "] cleared: no longer eligible.")
            return
        end
    else
        if not CanOldOnesWinNow(pathName) then
            Game.SetProperty("OO_WIN_PENDING", "")
            Log("WIN pending [" .. pathName .. "] cleared: no longer eligible.")
            return
        end
    end
    Win(pathName, teamID)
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
    if living > 0 and aligned >= need and PNum(pPlayer, P_EXPOSURE) < g_Pack.CabalExposureLimit then
        local hold = PNum(pPlayer, P_CABAL_HOLD) + 1
        pPlayer:SetProperty(P_CABAL_HOLD, hold)
        if hold >= ScaleTurns(g_Pack.CabalHoldTurns) and CanOldOnesWinNow("CABAL") then Win("CABAL") end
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
            if GNum("OO_TOME_STAGE") >= 5 and GNum("OO_TOME_RITUAL_BONUS") == 0 then
                Game.SetProperty("OO_TOME_RITUAL_BONUS", 1)
                AddDread(math.floor(dread * 20 / 100), "Necronomicon ritual milestone")
            end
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
                Game.SetProperty("OO_RITUAL_PUBLIC", "")
                return
            end
        end
    end
    local rem = math.max(0, ScaleTurns(g_Pack.RitualChannelTurns) - (turn - start))
    if plot ~= nil then Game.SetProperty("OO_RITUAL_PUBLIC", "Ritual at (" .. plot:GetX() .. "," .. plot:GetY() .. ") — " .. rem .. "t left") end
    if turn - start >= ScaleTurns(g_Pack.RitualChannelTurns) and PlayerHasUnitOnPlot(g_OldOnesID, plot) and CanOldOnesWinNow("RITUAL") then
        Win("RITUAL")
    end
end

local function CheckConquest()
    if not IsWinPathEnabled("WIN_CONQUEST") or not IsAwakened() then return end
    local own, total = 0, 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if p ~= nil and p:IsMajor() and i ~= g_OldOnesID then total = total + 1 end
    end
    for _, city in Players[g_OldOnesID]:GetCities():Members() do
        local okO, isOrig = pcall(function() return city:IsOriginalCapital() and city:GetOriginalOwner() ~= g_OldOnesID end)
        if okO and isOrig then own = own + 1 end
    end
    local need = math.max(1, math.ceil(total * (g_Pack.ConquestCapitalsPercent or 50) / 100))
    if total > 0 and own >= need and CanOldOnesWinNow("CONQUEST") then Win("CONQUEST") end
end

local function CheckSunkenAge()
    if not IsWinPathEnabled("WIN_SUNKEN_AGE") then return end
    local pPlayer = Players[g_OldOnesID]
    local floodPct = ComputeCoastalFloodPercent()
    local rifts = SplitRifts()
    if floodPct >= (g_Pack.SunkenFloodPercent or 50) and #rifts >= (g_Pack.SunkenMinRifts or 3) then
        local hold = PNum(pPlayer, P_SUNKEN_HOLD) + 1
        pPlayer:SetProperty(P_SUNKEN_HOLD, hold)
        if hold >= ScaleTurns(g_Pack.SunkenHoldTurns or 8) and CanOldOnesWinNow("SUNKEN_AGE") then Win("SUNKEN_AGE") end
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
        if hold >= ScaleTurns(g_Pack.DreamingHoldTurns or 10) and CanOldOnesWinNow("DREAMING") then Win("DREAMING") end
    else
        pPlayer:SetProperty(P_DREAM_HOLD, 0)
    end
end

local function VictoryTypeEnabled(vtype)
    local row = GameInfo.Victories and GameInfo.Victories[vtype]
    if row == nil then return false end
    if Game.IsVictoryEnabled == nil then return true end
    local ok, en = pcall(function() return Game.IsVictoryEnabled(row.Index) end)
    if not ok then return false end
    return en and true or false
end

local function CheckNonOldOnesVictories()
    if IsAwakened() or CfgNumber("OLDONES_R12_MITIGATION", 0) == 0 then return end
    -- Fixed founding major denominator (includes eliminated founding majors so losing P3 never hands P1 premature Domination!)
    local allFoundingNonOO, livingNonOO = {}, {}
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsMajor() then
            table.insert(allFoundingNonOO, i)
            if p:IsAlive() then table.insert(livingNonOO, i) end
        end
    end
    if #allFoundingNonOO >= 2 then
        for _, cid in ipairs(livingNonOO) do
            local p = Players[cid]
            local heldDistinct = {}
            local heldCount = 0
            for _, city in p:GetCities():Members() do
                local okO, isCap = pcall(function() return city:IsOriginalCapital() end)
                local okOwner, origOwner = pcall(function() return city:GetOriginalOwner() end)
                local inRoster = false
                for _, fid in ipairs(allFoundingNonOO) do if fid == origOwner then inRoster = true; break end end
                if okO and isCap and okOwner and inRoster and not heldDistinct[origOwner] then
                    heldDistinct[origOwner] = true
                    heldCount = heldCount + 1
                end
            end
            if heldDistinct[cid] and heldCount >= #allFoundingNonOO and VictoryTypeEnabled("VICTORY_CONQUEST") then Win("VICTORY_CONQUEST", p:GetTeam()); return end
        end
        local nonOOMajors = livingNonOO
        -- Culture needs at least one eligible opposing team to compare against, and the victory must be enabled.
        for _, cid in ipairs((#nonOOMajors >= 2 and VictoryTypeEnabled("VICTORY_CULTURE")) and nonOOMajors or {}) do
            local p = Players[cid]
            local okF, foreign = pcall(function() return p:GetCulture():GetTouristsTo() end)
            if okF and type(foreign) == "number" and foreign > 0 then
                local beatsAll = true
                for _, oid in ipairs(nonOOMajors) do
                    if oid ~= cid then
                        local okD, dom = pcall(function() return Players[oid]:GetCulture():GetStaycationers() end)
                        if not okD or type(dom) ~= "number" or foreign <= dom then beatsAll = false; break end
                    end
                end
                if beatsAll then Win("VICTORY_CULTURE", p:GetTeam()); return end
            end
        end
    end
end

-- =====================================================================================
-- Wave 5 (v0.7): 3-Stage Awakening Endgame Crisis + 5 Dynamic World Reaction Events
-- 100% deterministic & MP-safe via Game.SetProperty (zero local RNG drift).
-- =====================================================================================
local function AppendWorldReaction(turn, id, label)
    if GNum("OO_REACT_DONE_" .. id) == 1 then return false end
    Game.SetProperty("OO_REACT_DONE_" .. id, 1)
    Game.SetProperty("OO_REACT_COUNT", GNum("OO_REACT_COUNT") + 1)
    local prev = tostring(Game.GetProperty("OO_WORLD_REACTIONS_LOG") or "")
    local entry = "T" .. tostring(turn) .. " " .. label
    local nxt = (prev == "") and entry or (entry .. "[NEWLINE]" .. prev)
    -- Keep last 6 entries compact for UI
    local lines = {}
    for part in string.gmatch(nxt .. "[NEWLINE]", "(.-)%[NEWLINE%]") do
        if part ~= "" and #lines < 6 then table.insert(lines, part) end
    end
    Game.SetProperty("OO_WORLD_REACTIONS_LOG", table.concat(lines, "[NEWLINE]"))
    AppendRecapEvent(turn, "REACTION", label)
    Log("WORLD REACTION [" .. id .. "]: " .. label)
    return true
end

local function TickWorldReactions(turn)
    if g_OldOnesID < 0 then return end
    local pPlayer = Players[g_OldOnesID]
    local exposure = PNum(pPlayer, P_EXPOSURE)
    local floodPct = ComputeCoastalFloodPercent()
    local infCities = GNum("OO_NET_INF_CITIES")
    local crisisStage = GNum("OO_CRISIS_STAGE")

    if exposure >= 20 and GNum("OO_REACT_DONE_SECRET_INQUIRY") == 0 then
        if AppendWorldReaction(turn, "SECRET_INQUIRY", "Secret Inquiry: Rival scholars compare shared nightmares.") then
            AddExposure(5, "world reaction: secret inquiry")
        end
    end
    if floodPct >= 20 and GNum("OO_REACT_DONE_COASTAL_EVAC") == 0 then
        if AppendWorldReaction(turn, "COASTAL_EVAC", "Coastal Evacuation Decree: Seawalls raised against rising tides.") then
            AddDread(15, "world reaction: coastal panic")
        end
    end
    if infCities >= 2 and GNum("OO_REACT_DONE_CULTIST_SCHISM") == 0 then
        if AppendWorldReaction(turn, "CULTIST_SCHISM", "Cultist Schism: Zealous cells surge Dread (+10) & Whispers (+1).") then
            AddDread(10, "world reaction: cultist schism")
            local tomeGain = 1 + W9.CrownWhisperBonus(1)
        pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) + tomeGain)
        end
    end
    if exposure >= 55 and GNum("OO_REACT_DONE_INQUISITION") == 0 then
        if AppendWorldReaction(turn, "INQUISITION", "Inquisition Sweep: Rival courts purge a suspected cult lodge.") then
            -- Deterministic purge: reduce Madness by 10 on the highest-madness rival city
            local bestOwner, bestCity, bestMad = -1, nil, 0
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local p = Players[i]
                if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
                    for _, city in p:GetCities():Members() do
                        local m = GetMadness(i, city:GetID())
                        if m > bestMad then bestMad = m; bestOwner = i; bestCity = city end
                    end
                end
            end
            if bestCity ~= nil then AddMadness(bestOwner, bestCity:GetID(), -10, "world reaction: inquisition") end
        end
    end
    if crisisStage >= 2 and GNum("OO_REACT_DONE_COALITION_PACT") == 0 then
        AppendWorldReaction(turn, "COALITION_PACT", "Emergency Coalition Pact: Surviving empires rally around the Elder Sign.")
    end
end

local function TickAwakeningCrisis(turn)
    if not IsAwakened() or g_OldOnesID < 0 then
        Game.SetProperty("OO_CRISIS_STAGE", 0)
        Game.SetProperty("OO_CRISIS_PRESSURE", 0)
        return
    end
    local awakenTurn = GNum("OO_AWAKEN_BANNER_TURN")
    if awakenTurn <= 0 then awakenTurn = turn; Game.SetProperty("OO_AWAKEN_BANNER_TURN", turn) end
    local elapsed = math.max(0, turn - awakenTurn)
    local rifts = #SplitRifts()
    local floodPct = ComputeCoastalFloodPercent()
    local _, _, avgMad = ComputeMadnessStats()
    local pressure = math.min(100, math.floor(elapsed * 4 + rifts * 8 + floodPct * 0.35 + avgMad * 0.25))
    Game.SetProperty("OO_CRISIS_PRESSURE", pressure)

    local prevStage = GNum("OO_CRISIS_STAGE")
    local stage = 1
    if elapsed >= ScaleTurns(20) or pressure >= 80 then stage = 3
    elseif elapsed >= ScaleTurns(10) or pressure >= 50 then stage = 2 end

    Game.SetProperty("OO_CRISIS_STAGE", stage)
    if stage == 1 then Game.SetProperty("OO_CRISIS_STAGE_TEXT", "Stage I: The Rising (" .. pressure .. "%)")
    elseif stage == 2 then Game.SetProperty("OO_CRISIS_STAGE_TEXT", "Stage II: The Fracture (" .. pressure .. "%)")
    else Game.SetProperty("OO_CRISIS_STAGE_TEXT", "Stage III: The Convergence (" .. pressure .. "%)") end

    if stage >= 2 and GNum("OO_CRISIS_REWARDED_2") == 0 then
        Game.SetProperty("OO_CRISIS_REWARDED_2", 1)
        AddDread(25, "Crisis Stage II: The Fracture")
        AppendWorldReaction(turn, "CRISIS_STAGE_2", "Crisis Stage II: The Fracture — Abyssal Rifts pulse & Counter-Rituals begin!")
    end
    if stage >= 3 and GNum("OO_CRISIS_REWARDED_3") == 0 then
        Game.SetProperty("OO_CRISIS_REWARDED_3", 1)
        AddDread(35, "Crisis Stage III: The Convergence")
        AppendWorldReaction(turn, "CRISIS_STAGE_3", "Crisis Stage III: The Convergence — Final cosmic race!")
    end
    -- Stage II/III Rift reinforcement pulse every 5 turns
    if stage >= 2 and rifts > 0 and (elapsed % 5) == 0 then
        AddDread(rifts * 5, "Abyssal Rift Crisis Pulse")
    end
end

local function BuildCrisisContext()
    local pPlayer = Players[g_OldOnesID]
    local totalCities, madCities = ComputeMadnessStats()
    local cultists = 0
    for _, u in pPlayer:GetUnits():Members() do
        if GameInfo.Units[u:GetType()].UnitType == "UNIT_OLDONES_CULTIST" then cultists = cultists + 1 end
    end
    local maxSway = 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
            local sw = ComputeSway(i)
            if sw > maxSway then maxSway = sw end
        end
    end
    return {
        oldOnesID          = g_OldOnesID,
        exposure           = PNum(pPlayer, P_EXPOSURE),
        floodPct           = ComputeCoastalFloodPercent(),
        totalForeignCities = totalCities,
        madCities          = madCities,
        cultistCount       = cultists,
        maxSway            = maxSway,
        addDread           = AddDread,
        addExposure        = function(delta, why)
            if delta >= 0 then AddExposure(delta, why)
            else pPlayer:SetProperty(P_EXPOSURE, math.max(0, PNum(pPlayer, P_EXPOSURE) + delta)) end
        end,
        spendWhisper       = function(n)
            pPlayer:SetProperty(P_WHISPERS, math.max(0, PNum(pPlayer, P_WHISPERS) - n))
        end,
        addClimatePressure = AddClimatePressure,
        addGlobalMadness   = function(delta, why)
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local p = Players[i]
                if i ~= g_OldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
                    for _, city in p:GetCities():Members() do AddMadness(i, city:GetID(), delta, why) end
                end
            end
        end,
        addLeaderSwayLowest = function(delta)
            local bestID, bestSw = -1, 999999
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local p = Players[i]
                if i ~= g_OldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
                    local sw = ComputeSway(i)
                    if sw < bestSw then bestSw = sw; bestID = i end
                end
            end
            if bestID >= 0 then
                local k = P_LEADER_FMT .. bestID
                pPlayer:SetProperty(k, math.min(40, PNum(pPlayer, k) + delta))
                PublishNetworkSummary()
            end
        end,
        addLeaderSwayAll = function(delta)
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local p = Players[i]
                if i ~= g_OldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
                    local k = P_LEADER_FMT .. i
                    pPlayer:SetProperty(k, math.min(40, PNum(pPlayer, k) + delta))
                end
            end
            PublishNetworkSummary()
        end,
        worldInquisitionSweep = function()
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local p = Players[i]
                if i ~= g_OldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
                    for _, city in p:GetCities():Members() do
                        local lvl = GetInfluence(i, city:GetID())
                        if lvl > 0 then Game.SetProperty(InfluenceKey(i, city:GetID()), lvl - 1); break end
                    end
                end
            end
        end,
        worldCensorPlay = function()
            for i = 0, MAX_PLAYER_SLOTS - 1 do
                local p = Players[i]
                if i ~= g_OldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
                    for _, city in p:GetCities():Members() do
                        if GetMadness(i, city:GetID()) > 0 then AddMadness(i, city:GetID(), -8, "world censor play"); break end
                    end
                end
            end
        end,
    }
end

local function ResolveCrisisOp(crisisType, choice)
    if OldOnes_Crises == nil or g_OldOnesID < 0 then return false end
    return OldOnes_Crises.ResolveCrisis(BuildCrisisContext(), crisisType, choice)
end

local function OnResolveCrisis(playerID, params)
    if playerID ~= g_OldOnesID or params == nil then return end
    ResolveCrisisOp(params.CrisisType, params.Choice)
end

local function UnlockGovPromo(promoType)
    if g_OldOnesID < 0 or GameInfo.OldOnes_GovernorPromotions == nil then return false end
    if IsBanished() then return false end
    local key = "OO_GOVP_" .. tostring(promoType)
    if GNum(key) == 1 then return false end
    local row = GameInfo.OldOnes_GovernorPromotions[promoType]
    if row == nil then return false end
    if row.GovernorType == "GOVERNOR_OLDONES_HIGH_PRIEST" then
        if g_Pack == nil or g_Pack.LorePackType ~= "LORE_PACK_CTHULHU" then return false end
        if not W9.PriestPrereqsMet(promoType) then return false end
    end
    local pPlayer = Players[g_OldOnesID]
    local dread = PNum(pPlayer, P_DREAD)
    local cost = row.CostDread or 80
    if dread < cost then return false end
    if row.EffectKind == "CALL_DEEP" and not W9.TryCallOfTheDeep() then return false end
    pPlayer:SetProperty(P_DREAD, dread - cost)
    Game.SetProperty(key, 1)
    Game.SetProperty("OO_GOV_COUNT", GNum("OO_GOV_COUNT") + 1)
    if row.EffectKind == "RIFT_CO2_BONUS" then Game.SetProperty("OO_BONUS_RIFT_CO2", GNum("OO_BONUS_RIFT_CO2") + (row.EffectValue or 0))
    elseif row.EffectKind == "EXTRA_WHISPER" then pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) + (row.EffectValue or 1))
    elseif row.EffectKind == "COLLAPSE_ACCEL" then Game.SetProperty("OO_COLLAPSE_ACCEL", GNum("OO_COLLAPSE_ACCEL") + (row.EffectValue or 0))
    else W9.ApplyPriestEffect(row.EffectKind) end
    Log("Unlocked Eldritch Governor Promotion: " .. tostring(promoType))
    return true
end

local function UnlockArcana(arcanaType)
    if g_OldOnesID < 0 or GameInfo.OldOnes_Arcana == nil then return false end
    local key = "OO_ARC_" .. tostring(arcanaType)
    if GNum(key) == 1 then return false end
    local row = GameInfo.OldOnes_Arcana[arcanaType]
    if row == nil then return false end
    if row.PrereqArcana ~= nil and row.PrereqArcana ~= "" and GNum("OO_ARC_" .. tostring(row.PrereqArcana)) == 0 then return false end
    local pPlayer = Players[g_OldOnesID]
    local dread = PNum(pPlayer, P_DREAD)
    local cost = row.CostDread or 100
    if dread < cost then return false end
    pPlayer:SetProperty(P_DREAD, dread - cost)
    Game.SetProperty(key, 1)
    Game.SetProperty("OO_ARCANA_COUNT", GNum("OO_ARCANA_COUNT") + 1)
    if row.EffectKind == "RIFT_CO2_BONUS" then Game.SetProperty("OO_BONUS_RIFT_CO2", GNum("OO_BONUS_RIFT_CO2") + (row.EffectValue or 0))
    elseif row.EffectKind == "PLANAR_DREAD" then AddDread(row.EffectValue or 15, "arcana planar dread")
    elseif row.EffectKind == "COLLAPSE_ACCEL" then Game.SetProperty("OO_COLLAPSE_ACCEL", GNum("OO_COLLAPSE_ACCEL") + (row.EffectValue or 0)) end
    Log("Unlocked Eldritch Arcana: " .. tostring(arcanaType))
    return true
end

local function OnUnlockGovPromo(playerID, params)
    if playerID ~= g_OldOnesID or params == nil then return end
    UnlockGovPromo(params.PromotionType or params.Promo)
end

local function OnUnlockArcana(playerID, params)
    if playerID ~= g_OldOnesID or params == nil then return end
    UnlockArcana(params.ArcanaType)
end

local function BuildEndgameContext()
    local ctx = BuildCrisisContext()
    ctx.maxSlots = MAX_PLAYER_SLOTS
    ctx.riftCount = #SplitRifts()
    ctx.collapseAccelPct = GNum("OO_COLLAPSE_ACCEL")
    return ctx
end

local function OnSecretOp(playerID, params)
    if OldOnes_SecretCultist == nil or params == nil then return end
    OldOnes_SecretCultist.ExecuteSabotage(BuildEndgameContext(), playerID, params.OpType)
end

local function OnUnmaskVote(playerID, params)
    if OldOnes_SecretCultist == nil or params == nil then return end
    OldOnes_SecretCultist.CastInquisitionVote(BuildEndgameContext(), playerID, params.AccusedID)
end

local function OnCleanseWonder(playerID)
    if OldOnes_Endgame == nil then return end
    local ok = OldOnes_Endgame.CleanseWonder(BuildEndgameContext(), playerID)
    if ok then
        W9.BumpStat("CLEANSE", playerID)
        local fired, rDelta = AddCoalitionResolve(25, "Cleanse Wonder", playerID)
        if not fired then
            local rTxt = (rDelta > 0) and (" (+" .. tostring(rDelta) .. " Coalition Resolve)") or ""
            SetDefenderMsg(playerID, "Corrupted Wonder cleansed!" .. rTxt)
        end
    end
end

local function ComputeStateHash()
    if g_OldOnesID < 0 then return "IDLE" end
    local p = Players[g_OldOnesID]
    return table.concat({
        "P=" .. tostring(g_Pack and g_Pack.LorePackType or ""),
        "T=" .. I(Game.GetCurrentGameTurn()),
        "W=" .. I(PNum(p, P_WHISPERS)),
        "D=" .. I(PNum(p, P_DREAD)),
        "E=" .. I(PNum(p, P_EXPOSURE)),
        "A=" .. I(GNum(P_AWAKENED)),
        "AW=" .. I(GNum(P_AWAKEN_WAVE)),
        "S=" .. tostring(Game.GetProperty(P_SITES) or ""),
        "R=" .. tostring(Game.GetProperty(P_RIFTS) or ""),
        "CO2=" .. I(GNum(P_SUNKEN_CO2)),
        "FL=" .. I(GNum(P_FLOOD_PCT)),
        "OL=" .. I(GNum("OO_OMEN_LEVEL")),
        "OC=" .. I(GNum("OO_OMEN_COUNT")),
        "OT=" .. tostring(Game.GetProperty("OO_OMEN_LAST_TYPE") or ""),
        "CH=" .. I(PNum(p, P_CABAL_HOLD)),
        "SH=" .. I(PNum(p, P_SUNKEN_HOLD)),
        "DH=" .. I(PNum(p, P_DREAM_HOLD)),
        "INF=" .. I(GNum("OO_NET_INF_CITIES")),
        "DRM=" .. I(GNum("OO_NET_DREAM_CITIES")),
        "AC=" .. tostring(Game.GetProperty("OO_ACTIVE_CRISIS") or ""),
        "CR=" .. I(GNum("OO_CRISES_RESOLVED")),
        "CXP=" .. I(GNum("OO_CULTIST_XP")),
        "CRK=" .. I(GNum("OO_CULTIST_RANK")),
        "GOV=" .. I(GNum("OO_GOV_COUNT")),
        "ARC=" .. I(GNum("OO_ARCANA_COUNT")),
        "SCT=" .. I(GNum("OO_SC_TRAITOR_ID")),
        "SCS=" .. I(GNum("OO_SC_SUSPICION")),
        "SCU=" .. I(GNum("OO_SC_UNMASKED")),
        "EGS=" .. I(GNum("OO_ENDGAME_STAGE")),
        "EGP=" .. I(GNum("OO_ENDGAME_POINTS")),
        "EGM=" .. I(GNum("OO_MAP_MUTATIONS")),
        "CST=" .. I(GNum("OO_CRISIS_STAGE")),
        "CPR=" .. I(GNum("OO_CRISIS_PRESSURE")),
        "WRC=" .. I(GNum("OO_REACT_COUNT")),
        "BAN=" .. I(GNum("OO_BANISHED")),
        "PPR=" .. I(GNum("OO_PAID_PREPS")),
        "CRES=" .. I(GNum("OO_COALITION_RESOLVE")),
        "CCST=" .. I(GNum("OO_COALITION_CASTS")),
        "RCNT=" .. I(GNum("OO_RECAP_COUNT")),
        "ENTH=" .. I(GNum("OO_ENTHRALL_COUNT")),
        "CAT=" .. I(GNum("OO_CATASTROPHE_DONE")),
        "CHIT=" .. I(GNum("OO_CATASTROPHE_HITS")),
        "PCAST=" .. I(GNum("OO_POST_AWAKEN_CASTS")),
        "ESB=" .. I(GNum("OO_ELDER_SIGN_BANISHED")),
        "WP=" .. tostring(Game.GetProperty(P_WINNER_PATH) or ""),
        "WPN=" .. tostring(Game.GetProperty("OO_WIN_PENDING") or ""),
        "WPT=" .. W9.PendingTeamHash(),
        "PAC=" .. W9.ContribHash(),
        "B2=" .. tostring(Game.GetProperty("OO_BOON_T2") or ""),
        "B3=" .. tostring(Game.GetProperty("OO_BOON_T3") or ""),
        "B4=" .. tostring(Game.GetProperty("OO_BOON_T4") or ""),
        "BP=" .. I(GNum("OO_PENDING_BOON_TIER")),
        "DOS=" .. tostring(Game.GetProperty("OO_DOSSIER_CLUES") or ""),
        "STAT=" .. W9.StatHash(),
        "BU=" .. I(GNum("OO_BOON_UNLOCKED")),
        "BSD=" .. I(GNum("OO_BOON_STAR_DONE")),
        "DE25=" .. I(GNum("OO_DOSSIER_EXP_25")),
        "DE50=" .. I(GNum("OO_DOSSIER_EXP_50")),
        "DE75=" .. I(GNum("OO_DOSSIER_EXP_75")),
        "DC=" .. I(GNum("OO_DOSSIER_COUNT")),
        "DCD=" .. I(GNum("OO_DIRECTIVE_CD_UNTIL")),
        "DCU=" .. I(GNum("OO_DIR_CURFEW_TURNS")),
        "DLH=" .. I(GNum("OO_DIR_LIGHTHOUSE_TURNS")),
        "DWD=" .. I(GNum("OO_DIR_WARD_TURNS")),
        "DACT=" .. I(GNum("OO_DIRECTIVE_COUNT")),
        "PROP=" .. I(GNum("OO_PROPHECY_STAGE")),
        "BOSS=" .. I(GNum("OO_BOSS_PHASE")),
        "BLSS=" .. I(GNum("OO_BOSS_LASTSTAND_SPAWNED")),
        "DLST=" .. tostring(Game.GetProperty("OO_DIRECTIVE_LAST") or ""),
        "GP1=" .. I(GNum("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT")),
        "GP2=" .. I(GNum("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_DREAM_VOICE")),
        "GP3=" .. I(GNum("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_ABYSSAL_TITHE")),
        "GP4=" .. I(GNum("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_INNSMOUTH_SHROUD")),
        "GP5=" .. I(GNum("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_CALL_DEEP")),
        "GP6=" .. I(GNum("OO_GOVP_GOVERNOR_PROMOTION_OLDONES_HERALD_AWAKENING")),
        "TOME=" .. I(GNum("OO_TOME_STAGE")),
        "TSTAR=" .. I(GNum("OO_TOME_STAR_DONE")),
        "TRIT=" .. I(GNum("OO_TOME_RITUAL_BONUS")),
        "SAN=" .. W9.SanityHash(),
        "AST=" .. W9.AstralHash(),
        "ROPN=" .. I(GNum("OO_RIFTS_OPENED")),
    }, "|")
end


-- =====================================================================================
-- Wave 9 (v0.10.0): Red Team v0.9.1 follow-ups + Eldritch Boons + Defender Dossier + Awards
-- All helpers live on the W9 namespace so Lua 5.1 top-level locals stay well under 200.
-- =====================================================================================
function W9.TargetRemoved(ownerID, unit, targetID, countBefore)
    local pOwner = Players[ownerID]
    if pOwner == nil then return false end
    local units = pOwner:GetUnits()
    -- P2-2: decide from the exact ID scan plus death flags. Count drop is only a fallback when the target has no ID.
    if unit ~= nil and unit.IsDead ~= nil then
        local okD, dead = pcall(function() return unit:IsDead() end)
        if okD and dead then return true end
    end
    if unit ~= nil and unit.IsDelayedDeath ~= nil then
        local okD, delayed = pcall(function() return unit:IsDelayedDeath() end)
        if okD and delayed then return true end
    end
    -- Still listed by ID and not dead/delayed-dead => not removed.
    if targetID ~= nil then
        local listed = false
        for _, remU in units:Members() do
            local rid = (remU.GetID ~= nil) and remU:GetID() or nil
            if rid == targetID then listed = true; break end
        end
        return not listed
    end
    return units:GetCount() < countBefore
end

function W9.TeamHasLivingDefender(teamID, ooTeam)
    if teamID == nil or teamID == ooTeam then return false end
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local pd = Players[i]
        if i ~= g_OldOnesID and pd ~= nil and pd:IsAlive() and pd:IsMajor() and pd:GetTeam() == teamID then
            return true
        end
    end
    return false
end

function W9.HasBoon(name)
    for _, tier in ipairs({ 2, 3, 4 }) do
        if tostring(Game.GetProperty("OO_BOON_T" .. tier) or "") == name then return true end
    end
    return false
end

W9.BOONS = {
    [2] = { a = "TIDAL_VEIL", b = "ABYSSAL_HUNGER", aName = "Tidal Veil", bName = "Abyssal Hunger" },
    [3] = { a = "SUNKEN_CHORUS", b = "RIFT_RESONANCE", aName = "Sunken Chorus", bName = "Rift Resonance" },
    [4] = { a = "DREAD_SOVEREIGN", b = "MADDENING_FOG", aName = "Dread Sovereign", bName = "Maddening Fog" },
}

function W9.EnsureOmenLevel()
    if CfgNumber("OLDONES_OMENS_ENABLED", 1) ~= 0 then return end
    if g_OldOnesID < 0 or g_Pack == nil then return end
    local pPlayer = Players[g_OldOnesID]
    if pPlayer == nil then return end
    local level = nil
    if OldOnes_Omens ~= nil and OldOnes_Omens.ComputeOmenLevel ~= nil then
        local _, _, avgMadness = ComputeMadnessStats()
        local ok, v = pcall(function()
            return OldOnes_Omens.ComputeOmenLevel({
                turn = Game.GetCurrentGameTurn(),
                awakenTurn = GetAwakenTurn(),
                dread = PNum(pPlayer, P_DREAD),
                dreadTarget = ScaleByMajors(ScaleTurns(g_Pack.RitualDreadTarget)),
                avgSway = ComputeAverageSway(),
                sitesCount = #SplitSites(),
                siteCap = SiteCap(),
                avgMadness = avgMadness,
                exposure = PNum(pPlayer, P_EXPOSURE),
                pack = g_Pack,
            })
        end)
        if ok then level = tonumber(v) end
    end
    if level == nil then
        level = math.floor(100 * Game.GetCurrentGameTurn() / math.max(1, GetAwakenTurn()))
    end
    level = math.max(0, math.min(100, math.floor(level)))
    if level > GNum("OO_OMEN_LEVEL") then Game.SetProperty("OO_OMEN_LEVEL", level) end
end

function W9.RefreshPendingBoon()
    W9.EnsureOmenLevel()
    local level = GNum("OO_OMEN_LEVEL")
    local unlocked = GNum("OO_BOON_UNLOCKED")
    if level >= 75 then unlocked = math.max(unlocked, 4)
    elseif level >= 50 then unlocked = math.max(unlocked, 3)
    elseif level >= 25 then unlocked = math.max(unlocked, 2) end
    Game.SetProperty("OO_BOON_UNLOCKED", unlocked)
    local pending = 0
    for _, tier in ipairs({ 2, 3, 4 }) do
        local chosen = tostring(Game.GetProperty("OO_BOON_T" .. tier) or "")
        if unlocked >= tier and (chosen == "" or chosen == "0") then
            pending = tier
            break
        end
    end
    Game.SetProperty("OO_PENDING_BOON_TIER", pending)
    return pending
end

function W9.CheckBoonUnlocks()
    if g_OldOnesID < 0 or IsBanished() then return end
    local pending = W9.RefreshPendingBoon()
    local pOO = Players[g_OldOnesID]
    if pending > 0 and pOO ~= nil and pOO.IsHuman ~= nil and not pOO:IsHuman() then
        local opts = W9.BOONS[pending]
        -- Deterministic AI pick: alternate by tier so both branches get exercised, no RNG.
        local pick = ((pending % 2) == 0) and opts.a or opts.b
        W9.OnChooseBoon(g_OldOnesID, { Tier = pending, Boon = pick })
    end
end

function W9.OnChooseBoon(playerID, params)
    if g_OldOnesID < 0 or playerID ~= g_OldOnesID or params == nil then return false end
    if IsBanished() then
        SetActionFeedback(false, "The Old Ones are banished; no Eldritch Boon can be chosen.")
        return false
    end
    local tier = tonumber(params.Tier)
    local boon = tostring(params.Boon or "")
    local pending = tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0) or 0
    if tier == nil or tier < 2 or tier > 4 then return false end
    local chosen = tostring(Game.GetProperty("OO_BOON_T" .. tier) or "")
    if chosen ~= "" and chosen ~= "0" then
        SetActionFeedback(false, "That Eldritch Boon tier is already chosen.")
        return false
    end
    if pending ~= tier then
        SetActionFeedback(false, "No Eldritch Boon is waiting for that tier.")
        return false
    end
    local opts = W9.BOONS[tier]
    if boon ~= opts.a and boon ~= opts.b then
        SetActionFeedback(false, "Unknown Eldritch Boon.")
        return false
    end
    Game.SetProperty("OO_BOON_T" .. tier, boon)
    local label = (boon == opts.a) and opts.aName or opts.bName
    AppendRecapEvent(Game.GetCurrentGameTurn(), "BOON", "Eldritch Boon chosen (Tier " .. tier .. "): " .. label .. ".")
    SetActionFeedback(true, "Eldritch Boon: " .. label .. "!")
    W9.RefreshPendingBoon()
    W9.CheckBoonUnlocks()
    return true
end

function W9.TickBoons(turn)
    if g_OldOnesID < 0 or IsBanished() then return end
    local pOO = Players[g_OldOnesID]
    if pOO == nil then return end
    if W9.HasBoon("TIDAL_VEIL") then
        local ex = PNum(pOO, P_EXPOSURE)
        if ex > 0 then pOO:SetProperty(P_EXPOSURE, math.max(0, ex - 2)) end
    end
    if W9.HasBoon("ABYSSAL_HUNGER") then AddDread(2, "Abyssal Hunger boon") end
    if W9.HasBoon("RIFT_RESONANCE") and not IsWinPathEnabled("WIN_SUNKEN_AGE") then
        AddDread(2, "Rift Resonance fallback")
    end
    if W9.HasBoon("SUNKEN_CHORUS") then
        local n = ScaleTurns(10)
        if n > 0 and (turn % n) == 0 then
            pOO:SetProperty(P_WHISPERS, PNum(pOO, P_WHISPERS) + 1)
        end
    end
    W9.CheckExposureClues()
end

function W9.TickMadnessFog()
    if not W9.HasBoon("MADDENING_FOG") or g_OldOnesID < 0 then return end
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            for _, city in p:GetCities():Members() do
                if GetInfluence(i, city:GetID()) > 0 then
                    AddMadness(i, city:GetID(), 3, "Maddening Fog boon")
                end
            end
        end
    end
end

function W9.DeliverBoonStarSpawn()
    if not W9.HasBoon("DREAD_SOVEREIGN") or not IsAwakened() then return end
    if GNum("OO_BOON_STAR_DONE") == 1 then return end
    local sites = WaveSites()
    local plot = (#sites > 0) and Map.GetPlotByIndex(sites[1]) or nil
    if plot == nil then
        local rx, ry = GNum("OO_RLYEH_X"), GNum("OO_RLYEH_Y")
        plot = Map.GetPlot(rx, ry)
    end
    if plot == nil then return end
    local made = nil
    local ok, u = pcall(function()
        return UnitManager.InitUnitValidAdjacentHex(g_OldOnesID, "UNIT_OLDONES_STAR_SPAWN", plot:GetX(), plot:GetY())
    end)
    made = (ok and u ~= nil) and u or SpawnUnit(g_OldOnesID, "UNIT_OLDONES_STAR_SPAWN", plot:GetX(), plot:GetY())
    if made ~= nil then
        Game.SetProperty("OO_BOON_STAR_DONE", 1)
        AppendRecapEvent(Game.GetCurrentGameTurn(), "BOON", "Dread Sovereign: a bonus Star Spawn rises.")
    end
end

function W9.RegionLabel(plot)
    if plot == nil or Map.GetGridSize == nil then return "distant waters" end
    local w, h = Map.GetGridSize()
    local x, y = plot:GetX(), plot:GetY()
    local ns = (y >= (h / 2)) and "N" or "S"
    local ew = (x < (w / 2)) and "W" or "E"
    local water, coastal = false, false
    pcall(function() water = plot.IsWater ~= nil and plot:IsWater() end)
    pcall(function() coastal = plot.IsCoastalLand ~= nil and plot:IsCoastalLand() end)
    local kind = "Interior"
    if water then kind = "Seas"
    elseif coastal then kind = "Coastline" end
    return ns .. ew .. " " .. kind
end

function W9.NoteClue(kind, plot)
    local region = W9.RegionLabel(plot)
    local text
    if kind == "SITE" then
        text = "Compass needles spin toward the " .. region .. "."
    elseif kind == "RIFT" then
        text = "The tide runs backward along the " .. region .. "."
    elseif kind == "ENTHRALL" then
        text = "A patrol vanished near the " .. region .. "; glassy-eyed strangers returned."
    else
        text = "Strange dreams spread from the " .. region .. "."
    end
    W9.AppendClue(text)
end

function W9.AppendClue(text)
    local prev = tostring(Game.GetProperty("OO_DOSSIER_CLUES") or "")
    if prev == "0" then prev = "" end
    for part in string.gmatch(prev .. "[NEWLINE]", "(.-)%[NEWLINE%]") do
        local body = string.match(part, "^T%d+ (.*)$") or part
        if body == text then return end
    end
    local entry = "T" .. I(Game.GetCurrentGameTurn()) .. " " .. text
    local nxt = (prev == "") and entry or (entry .. "[NEWLINE]" .. prev)
    local lines = {}
    for part in string.gmatch(nxt .. "[NEWLINE]", "(.-)%[NEWLINE%]") do
        if part ~= "" and #lines < 8 then table.insert(lines, part) end
    end
    Game.SetProperty("OO_DOSSIER_CLUES", table.concat(lines, "[NEWLINE]"))
    Game.SetProperty("OO_DOSSIER_COUNT", GNum("OO_DOSSIER_COUNT") + 1)
end

function W9.CheckExposureClues()
    local pOO = Players[g_OldOnesID]
    if pOO == nil then return end
    local ex = PNum(pOO, P_EXPOSURE)
    local marks = { 25, 50, 75 }
    for _, m in ipairs(marks) do
        local key = "OO_DOSSIER_EXP_" .. m
        if ex >= m and GNum(key) == 0 then
            Game.SetProperty(key, 1)
            if m == 25 then
                W9.AppendClue("Fishermen report lights moving beneath the " .. W9.RegionLabel(nil) .. ".")
            elseif m == 50 then
                W9.AppendClue("A dream-epidemic alert spreads through coastal towns.")
            else
                W9.AppendClue("Scholars whisper that the stars are nearly right.")
            end
        end
    end
end

function W9.BumpStat(kind, pid)
    if pid == nil then return end
    local key = "OO_STAT_" .. kind .. "_" .. tostring(pid)
    Game.SetProperty(key, GNum(key) + 1)
end

function W9.PendingTeamHash()
    local v = Game.GetProperty("OO_WIN_PENDING_TEAM")
    if v == nil then return "" end
    if tonumber(v) ~= nil then return I(v) end
    return tostring(v)
end

function W9.ContribHash()
    local parts = {}
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        parts[#parts + 1] = I(GNum("OO_POST_AWAKEN_CONTRIB_" .. i))
    end
    return table.concat(parts, ",")
end

function W9.StatHash()
    local parts = {}
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        parts[#parts + 1] = I(GNum("OO_STAT_INV_" .. i)) .. "/" .. I(GNum("OO_STAT_SEAL_" .. i)) .. "/" .. I(GNum("OO_STAT_CLEANSE_" .. i)) .. "/" .. I(GNum("OO_STAT_CHANNEL_" .. i))
    end
    return table.concat(parts, ",")
end


-- =====================================================================================
-- Wave 10 (v0.11.0): Coalition Directives + Dark Prophecies. Helpers stay on W9.
-- =====================================================================================
W9.DIRECTIVES = {
    MARTIAL_CURFEW = { cost = 20, key = "OO_DIR_CURFEW_TURNS", name = "Martial Curfew" },
    ARCANE_LIGHTHOUSE = { cost = 25, key = "OO_DIR_LIGHTHOUSE_TURNS", name = "Arcane Lighthouse" },
    SACRED_WARD = { cost = 30, key = "OO_DIR_WARD_TURNS", name = "Sacred Ward" },
}

function W9.OnActivateDirective(playerID, params)
    if g_OldOnesID < 0 or params == nil then return false end
    if playerID == g_OldOnesID then
        SetActionFeedback(false, "Only the defenders can issue a Coalition Directive.")
        return false
    end
    if IsBanished() then
        SetDefenderMsg(playerID, "The Old Ones are banished; directives are closed.")
        return false
    end
    local p = Players[playerID]
    if p == nil or not p:IsAlive() or not p:IsMajor() then return false end
    local oo = Players[g_OldOnesID]
    if oo ~= nil and p:GetTeam() == oo:GetTeam() then return false end
    local key = tostring(params.Directive or "")
    local spec = W9.DIRECTIVES[key]
    if spec == nil then
        SetDefenderMsg(playerID, "Unknown Coalition Directive.")
        return false
    end
    local turn = Game.GetCurrentGameTurn()
    local cd = GNum("OO_DIRECTIVE_CD_UNTIL")
    if turn < cd then
        SetDefenderMsg(playerID, "Coalition Directives recharging (" .. tostring(cd - turn) .. "t left).")
        return false
    end
    local resolve = GNum("OO_COALITION_RESOLVE")
    if resolve < spec.cost then
        SetDefenderMsg(playerID, "Need " .. tostring(spec.cost) .. " Coalition Resolve for " .. spec.name .. " (have " .. tostring(resolve) .. ").")
        return false
    end
    Game.SetProperty("OO_COALITION_RESOLVE", resolve - spec.cost)
    Game.SetProperty(spec.key, 5)
    Game.SetProperty("OO_DIRECTIVE_CD_UNTIL", turn + math.max(6, ScaleTurns(8)))
    Game.SetProperty("OO_DIRECTIVE_COUNT", GNum("OO_DIRECTIVE_COUNT") + 1)
    Game.SetProperty("OO_DIRECTIVE_LAST", key)
    if key == "MARTIAL_CURFEW" then
        W9.AppendClue("Martial Curfew: watchfires burn and the dreams grow quieter.")
    elseif key == "ARCANE_LIGHTHOUSE" then
        AddExposure(15, "Arcane Lighthouse directive")
    elseif key == "SACRED_WARD" then
        local dread = PNum(oo, P_DREAD)
        oo:SetProperty(P_DREAD, math.max(0, dread - 10))
    end
    AppendRecapEvent(turn, "DIRECTIVE", "Coalition Directive: " .. spec.name .. " (" .. tostring(spec.cost) .. " Resolve).")
    SetDefenderMsg(playerID, spec.name .. " enacted for 5 turns.")
    return true
end

function W9.TickDirectives()
    for _, key in ipairs({ "OO_DIR_CURFEW_TURNS", "OO_DIR_LIGHTHOUSE_TURNS", "OO_DIR_WARD_TURNS" }) do
        local left = GNum(key)
        if left > 0 then Game.SetProperty(key, left - 1) end
    end
end

function W9.CountBoons()
    local n = 0
    for _, tier in ipairs({ 2, 3, 4 }) do
        local b = tostring(Game.GetProperty("OO_BOON_T" .. tier) or "")
        if b ~= "" and b ~= "0" then n = n + 1 end
    end
    return n
end

function W9.CitiesWithMadness(threshold)
    local n = 0
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if i ~= g_OldOnesID and p ~= nil and p:IsMajor() then
            for _, city in p:GetCities():Members() do
                if GetMadness(i, city:GetID()) >= threshold then n = n + 1 end
            end
        end
    end
    return n
end

function W9.GrantProphecy(stage)
    local pOO = Players[g_OldOnesID]
    if pOO == nil then return end
    if GNum("OO_PROPHECY_STAGE") >= stage then return end
    if stage == 1 then
        pOO:SetProperty(P_WHISPERS, PNum(pOO, P_WHISPERS) + 3)
        pOO:SetProperty(P_DREAD, PNum(pOO, P_DREAD) + W9.TomeMilestoneDread(15))
        AppendRecapEvent(Game.GetCurrentGameTurn(), "PROPHECY", "Dark Prophecy I: First Blood of the Deep (+3 Whispers, +15 Dread).")
    elseif stage == 2 then
        pOO:SetProperty(P_WHISPERS, PNum(pOO, P_WHISPERS) + 4)
        local ex = PNum(pOO, P_EXPOSURE)
        pOO:SetProperty(P_EXPOSURE, math.max(0, ex - 15))
        AppendRecapEvent(Game.GetCurrentGameTurn(), "PROPHECY", "Dark Prophecy II: When the Stars Align (+4 Whispers, -15 Exposure).")
    elseif stage == 3 then
        pOO:SetProperty(P_WHISPERS, PNum(pOO, P_WHISPERS) + 5)
        pOO:SetProperty(P_DREAD, PNum(pOO, P_DREAD) + W9.TomeMilestoneDread(25))
        AppendRecapEvent(Game.GetCurrentGameTurn(), "PROPHECY", "Dark Prophecy III: The Sunken Choir (+5 Whispers, +25 Dread).")
    end
    Game.SetProperty("OO_PROPHECY_STAGE", stage)
end

function W9.CheckProphecies()
    if g_OldOnesID < 0 or IsBanished() then return end
    local stage = GNum("OO_PROPHECY_STAGE")
    if stage < 1 then
        if GNum("OO_ENTHRALL_COUNT") >= 1 or GNum("OO_NET_INF_CITIES") >= 2 then
            W9.GrantProphecy(1)
            stage = 1
        end
    end
    if stage == 1 then
        local omen = GNum("OO_OMEN_LEVEL")
        if W9.CountBoons() >= 1 and (GNum("OO_RIFTS_OPENED") >= 2 or #SplitRifts() >= 2 or omen >= 50 or IsAwakened()) then
            W9.GrantProphecy(2)
            stage = 2
        end
    end
    if stage == 2 then
        local awakenedSites = IsAwakened() and #SplitSites() >= 2
        if W9.CitiesWithMadness(60) >= 2 or awakenedSites then
            W9.GrantProphecy(3)
        end
    end
end


-- Wave 11 (v0.12.0): 3-phase post-Awakening raid boss. Helpers stay on W9.
function W9.NotifyAll(title, body)
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if p ~= nil and p:IsAlive() and p:IsMajor() then
            NotifyOldOnes(i, title, body)
        end
    end
end

function W9.EnterBossPhase(phase)
    if IsBanished() then return false end
    local cur = GNum("OO_BOSS_PHASE")
    if phase <= cur then return false end
    if phase == 1 then
        if not IsAwakened() then return false end
        Game.SetProperty("OO_BOSS_PHASE", 1)
        AppendRecapEvent(Game.GetCurrentGameTurn(), "BOSS", "Raid Boss Phase I: The Awakening.")
        return true
    end
    if phase == 2 then
        if cur < 1 or not IsAwakened() then return false end
        Game.SetProperty("OO_BOSS_PHASE", 2)
        for i = 0, MAX_PLAYER_SLOTS - 1 do
            local p = Players[i]
            if i ~= g_OldOnesID and p ~= nil and p:IsMajor() then
                for _, city in p:GetCities():Members() do
                    local plot = Map.GetPlot(city:GetX(), city:GetY())
                    local coastal = false
                    if plot ~= nil then
                        pcall(function() coastal = plot.IsCoastalLand ~= nil and plot:IsCoastalLand() end)
                    end
                    if coastal then AddMadness(i, city:GetID(), 12, "Tidal Surge") end
                end
            end
        end
        AddDread(10, "Tidal Surge")
        AppendRecapEvent(Game.GetCurrentGameTurn(), "BOSS", "Raid Boss Phase II: The Rising Tide. A Tidal Surge breaks over the coastal cities.")
        W9.NotifyAll("The Rising Tide", "Tidal Surge: coastal cities reel as the deep rises.")
        return true
    end
    if phase == 3 then
        if cur < 2 or not IsAwakened() then return false end
        Game.SetProperty("OO_BOSS_PHASE", 3)
        local pOO = Players[g_OldOnesID]
        if pOO ~= nil then pOO:SetProperty(P_WHISPERS, PNum(pOO, P_WHISPERS) + 4) end
        W9.TryLastStandSpawn()
        AppendRecapEvent(Game.GetCurrentGameTurn(), "BOSS", "Raid Boss Phase III: The Final Convergence. ONE ELDER SIGN REMAINS!")
        W9.NotifyAll("ONE ELDER SIGN REMAINS!", "The Final Convergence: The Old One makes a last stand.")
        return true
    end
    return false
end

function W9.TickBossPhases()
    if g_OldOnesID < 0 or IsBanished() or not IsAwakened() then return end
    if GNum("OO_BOSS_PHASE") < 1 then W9.EnterBossPhase(1) end
    local phase = GNum("OO_BOSS_PHASE")
    local casts = GNum("OO_POST_AWAKEN_CASTS")
    local awakenTurn = GNum(P_AWAKEN_TURN)
    local turn = Game.GetCurrentGameTurn()
    if phase == 1 and (casts >= 1 or (awakenTurn > 0 and turn >= awakenTurn + ScaleTurns(15))) then
        W9.EnterBossPhase(2)
        phase = GNum("OO_BOSS_PHASE")
    end
    if phase == 2 and casts >= 2 then
        W9.EnterBossPhase(3)
    end
    if GNum("OO_BOSS_PHASE") == 3 and GNum("OO_BOSS_LASTSTAND_SPAWNED") == 0 then
        W9.TryLastStandSpawn()
    end
end


-- Wave 11: High Priest of R'lyeh promotions. The custom governor tables are not
-- vanilla city governors (the base schema has no Governors table, and the lair is a unit),
-- so each promotion pays out through the Old Ones' own resources.
function W9.ApplyPriestEffect(kind)
    if g_OldOnesID < 0 then return end
    local pPlayer = Players[g_OldOnesID]
    if pPlayer == nil then return end
    local value = 0
    if GameInfo.OldOnes_GovernorPromotions ~= nil then
        for row in GameInfo.OldOnes_GovernorPromotions() do
            if row.EffectKind == kind then value = row.EffectValue or 0; break end
        end
    end
    if kind == "SUNKEN_VAULT" then
        pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) + value)
        AddDread(value, "Keeper of the Sunken Vault")
    elseif kind == "DREAM_VOICE" then
        pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) + value)
    elseif kind == "ABYSSAL_TITHE" then
        AddDread(value, "Abyssal Tithe")
    elseif kind == "INNSMOUTH_SHROUD" then
        AddExposure(-value, "Shroud of Innsmouth")
    elseif kind == "CALL_DEEP" then
        -- Spawn already confirmed before the Dread charge.
    elseif kind == "HERALD_AWAKENING" then
        pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) + value)
        AddDread(6, "Herald of Awakening")
    end
end

function W9.PriestUnlocked(promoType)
    return GNum("OO_GOVP_" .. tostring(promoType)) == 1
end

function W9.PriestPrereqsMet(promoType)
    local base = W9.PriestUnlocked("GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT")
    local left1 = W9.PriestUnlocked("GOVERNOR_PROMOTION_OLDONES_DREAM_VOICE")
    local right1 = W9.PriestUnlocked("GOVERNOR_PROMOTION_OLDONES_ABYSSAL_TITHE")
    local left2 = W9.PriestUnlocked("GOVERNOR_PROMOTION_OLDONES_INNSMOUTH_SHROUD")
    local right2 = W9.PriestUnlocked("GOVERNOR_PROMOTION_OLDONES_CALL_DEEP")
    if promoType == "GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT" then return true end
    if promoType == "GOVERNOR_PROMOTION_OLDONES_DREAM_VOICE" or promoType == "GOVERNOR_PROMOTION_OLDONES_ABYSSAL_TITHE" then
        return base
    end
    if promoType == "GOVERNOR_PROMOTION_OLDONES_INNSMOUTH_SHROUD" then return base and left1 end
    if promoType == "GOVERNOR_PROMOTION_OLDONES_CALL_DEEP" then return base and right1 end
    if promoType == "GOVERNOR_PROMOTION_OLDONES_HERALD_AWAKENING" then return base and left1 and right1 and left2 and right2 end
    return false
end

function W9.TryCallOfTheDeep()
    if g_OldOnesID < 0 or g_Pack == nil then return false end
    local pPlayer = Players[g_OldOnesID]
    if pPlayer == nil then return false end
    local lair = FindUnitOfType(pPlayer, g_Pack.LairUnitType)
    if lair == nil then return false end
    local x, y = lair:GetX(), lair:GetY()
    if x == nil or y == nil or x < 0 or y < 0 then return false end
    if Map.GetPlot(x, y) == nil then return false end
    return SpawnUnit(g_OldOnesID, "UNIT_OLDONES_DEEP_ONE", x, y) ~= nil
end

function W9.TryLastStandSpawn()
    if IsBanished() or GNum("OO_BOSS_LASTSTAND_SPAWNED") == 1 then return false end
    local rawX = Game.GetProperty("OO_RLYEH_X")
    local rawY = Game.GetProperty("OO_RLYEH_Y")
    if rawX == nil or rawY == nil then return false end
    local rx, ry = tonumber(rawX), tonumber(rawY)
    if rx == nil or ry == nil or rx < 0 or ry < 0 then return false end
    local plot = Map.GetPlot(rx, ry)
    if plot == nil then return false end
    local made = nil
    local ok, u = pcall(function()
        return UnitManager.InitUnitValidAdjacentHex(g_OldOnesID, "UNIT_OLDONES_STAR_SPAWN", rx, ry)
    end)
    made = (ok and u ~= nil) and u or SpawnUnit(g_OldOnesID, "UNIT_OLDONES_DEEP_ONE", rx, ry)
    if made ~= nil then
        Game.SetProperty("OO_BOSS_LASTSTAND_SPAWNED", 1)
        return true
    end
    return false
end


-- Wave 12 (v0.13.0): Forbidden Tomes and defender City Sanity Crises.
function W9.PendingCrisisCity(pid)
    local raw = Game.GetProperty("OO_SANITY_CRISIS_CITY_" .. tostring(pid))
    if raw == nil then return nil end
    local n = tonumber(raw)
    if n == nil or n < 0 then return nil end
    return n
end

function W9.SanityHash()
    local parts = {}
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local pending = W9.PendingCrisisCity(i)
        table.insert(parts, pending == nil and "-1" or I(pending))
        table.insert(parts, I(GNum("OO_SANITY_CD_" .. tostring(i))))
    end
    return table.concat(parts, ",")
end

function W9.IsOldOnesTeam(pid)
    if g_OldOnesID < 0 or pid == nil then return false end
    if pid == g_OldOnesID then return true end
    local oo = Players[g_OldOnesID]
    local p = Players[pid]
    if oo == nil or p == nil or p.GetTeam == nil or oo.GetTeam == nil then return false end
    local okA, teamA = pcall(function() return p:GetTeam() end)
    local okB, teamB = pcall(function() return oo:GetTeam() end)
    return okA and okB and teamA == teamB
end

function W9.OwnsCity(pid, cityID)
    local p = Players[pid]
    if p == nil or cityID == nil then return false end
    for _, c in p:GetCities():Members() do
        if c:GetID() == cityID then return true, c end
    end
    return false
end

function W9.TomeMilestoneDread(base)
    if GNum("OO_TOME_STAGE") >= 5 then return math.floor(base * 120 / 100) end
    return base
end

function W9.TryTomeStarSpawn()
    if GNum("OO_TOME_STAGE") < 5 or GNum("OO_TOME_STAR_DONE") == 1 then return false end
    if IsBanished() or not IsAwakened() then return false end
    local rawX = Game.GetProperty("OO_RLYEH_X")
    local rawY = Game.GetProperty("OO_RLYEH_Y")
    if rawX == nil or rawY == nil then return false end
    local rx, ry = tonumber(rawX), tonumber(rawY)
    if rx == nil or ry == nil or rx < 0 or ry < 0 then return false end
    if Map.GetPlot(rx, ry) == nil then return false end
    local made = nil
    local ok, u = pcall(function()
        return UnitManager.InitUnitValidAdjacentHex(g_OldOnesID, "UNIT_OLDONES_STAR_SPAWN", rx, ry)
    end)
    made = (ok and u ~= nil) and u or SpawnUnit(g_OldOnesID, "UNIT_OLDONES_STAR_SPAWN", rx, ry)
    if made ~= nil then
        Game.SetProperty("OO_TOME_STAR_DONE", 1)
        return true
    end
    return false
end

W9.TOMES = {
    { name = "The Pnakotic Manuscripts", whispers = 2, dread = 0, omen = "The Pnakotic Manuscripts whisper of cities that dreamed before the sea." },
    { name = "The Book of Dagon", whispers = 3, dread = 20, omen = "The Book of Dagon names the tides that will carry the Deep Ones ashore." },
    { name = "Unaussprechlichen Kulten", whispers = 3, dread = 35, omen = "Unaussprechlichen Kulten records rites no living tongue should finish." },
    { name = "De Vermis Mysteriis", whispers = 4, dread = 50, omen = "De Vermis Mysteriis opens, and the infiltrated cities begin to dream together." },
    { name = "The Necronomicon", whispers = 5, dread = 80, omen = "The Necronomicon is read aloud, and something vast turns in its sleep." },
}

function W9.StudyTome(playerID, expectedStage)
    if playerID ~= g_OldOnesID or g_OldOnesID < 0 then return false end
    if IsBanished() then return false end
    local stage = GNum("OO_TOME_STAGE")
    if stage >= 5 then return false end
    if expectedStage ~= nil and tonumber(expectedStage) ~= stage + 1 then return false end
    local tome = W9.TOMES[stage + 1]
    if tome == nil then return false end
    local pPlayer = Players[g_OldOnesID]
    if pPlayer == nil then return false end
    if PNum(pPlayer, P_WHISPERS) < tome.whispers then return false end
    if PNum(pPlayer, P_DREAD) < tome.dread then return false end
    pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) - tome.whispers)
    pPlayer:SetProperty(P_DREAD, PNum(pPlayer, P_DREAD) - tome.dread)
    Game.SetProperty("OO_TOME_STAGE", stage + 1)
    AppendRecapEvent(Game.GetCurrentGameTurn(), "TOME", tome.omen)
    W9.AppendClue("A forbidden tome was studied: " .. tome.name .. ".")
    if stage + 1 >= 5 then W9.TryTomeStarSpawn() end
    Log("Studied forbidden tome " .. tostring(stage + 1) .. ": " .. tome.name)
    return true
end

function W9.OnStudyTome(playerID, params)
    local expected = nil
    if params ~= nil then expected = params.Stage end
    W9.StudyTome(playerID, expected)
end

function W9.TickTomes(turn)
    if g_OldOnesID < 0 or IsBanished() then return end
    local stage = GNum("OO_TOME_STAGE")
    local pPlayer = Players[g_OldOnesID]
    if pPlayer == nil then return end
    if stage >= 1 and turn > 0 and (turn % ScaleTurns(8)) == 0 then
        pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) + 1)
    end
    if stage >= 2 then
        local sites = #SplitSites()
        if sites > 0 then AddDread(2 * sites, "Book of Dagon") end
    end
    if stage >= 4 then
        for i = 0, MAX_PLAYER_SLOTS - 1 do
            local p = Players[i]
            if i ~= g_OldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
                for _, city in p:GetCities():Members() do
                    if GetInfluence(i, city:GetID()) > 0 then
                        local tomeMad = 2
                        if W9.AstralIndex() == 2 then tomeMad = math.max(tomeMad + 1, math.floor(tomeMad * 125 / 100)) end
                        AddMadness(i, city:GetID(), tomeMad, "De Vermis Mysteriis")
                    end
                end
            end
        end
    end
    if stage >= 5 then W9.TryTomeStarSpawn() end
    PublishNetworkSummary()
end

function W9.TickSanityCrises()
    if g_OldOnesID < 0 or IsBanished() then return end
    local turn = Game.GetCurrentGameTurn()
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        local p = Players[i]
        if not W9.IsOldOnesTeam(i) and p ~= nil and p:IsAlive() and p:IsMajor() then
            local pendingKey = "OO_SANITY_CRISIS_CITY_" .. tostring(i)
            local cdKey = "OO_SANITY_CD_" .. tostring(i)
            local pending = W9.PendingCrisisCity(i)
            if pending ~= nil and not W9.OwnsCity(i, pending) then
                Game.SetProperty(pendingKey, -1)
                pending = nil
            end
            if pending == nil and turn >= GNum(cdKey) then
                for _, city in p:GetCities():Members() do
                    if GetMadness(i, city:GetID()) >= 50 then
                        Game.SetProperty(pendingKey, city:GetID())
                        break
                    end
                end
            end
        end
    end
end

function W9.ResolveCityEvent(playerID, choice, cityIDWanted)
    if g_OldOnesID < 0 or playerID == nil or W9.IsOldOnesTeam(playerID) then return false end
    if IsBanished() then return false end
    local p = Players[playerID]
    if p == nil or not p:IsAlive() or not p:IsMajor() then return false end
    local pendingKey = "OO_SANITY_CRISIS_CITY_" .. tostring(playerID)
    local cityID = W9.PendingCrisisCity(playerID)
    if cityID == nil then return false end
    if cityIDWanted ~= nil and tonumber(cityIDWanted) ~= cityID then return false end
    local owned, city = W9.OwnsCity(playerID, cityID)
    if not owned then
        Game.SetProperty(pendingKey, -1)
        return false
    end
    local turn = Game.GetCurrentGameTurn()
    if choice == "QUARANTINE" then
        if not W9.TryDebitGold(playerID, 100) then return false end
        AddMadness(playerID, cityID, -25, "Quarantine and Burn Tomes")
        AddCoalitionResolve(W9.LanternResolve(10), "Quarantine and Burn Tomes", playerID)
    elseif choice == "STUDY" then
        local cur = GetMadness(playerID, cityID)
        local add = math.min(5, math.max(0, 100 - cur))
        if add > 0 then AddMadness(playerID, cityID, add, "Study the Visions") end
        AddCoalitionResolve(W9.LanternResolve(20), "Study the Visions", playerID)
        local plot = Map.GetPlot(city:GetX(), city:GetY())
        W9.AppendClue("A defender studied forbidden visions in " .. SafeCityName(city) .. " (" .. W9.RegionLabel(plot) .. ", turn " .. I(turn) .. ").")
    else
        return false
    end
    Game.SetProperty(pendingKey, -1)
    Game.SetProperty("OO_SANITY_CD_" .. tostring(playerID), turn + ScaleTurns(10))
    PublishNetworkSummary()
    return true
end

function W9.OnResolveCityEvent(playerID, params)
    if params == nil then return false end
    return W9.ResolveCityEvent(playerID, params.Choice, params.CityID)
end


-- Wave 13 (v0.14.0): Sunken Star-Chart and Abyssal Expeditions.
W9.ASTRAL = {
    { id = "DROWNED_CROWN", name = "The Drowned Crown", effect = "+25% Whisper generation" },
    { id = "HOLLOW_EYE", name = "The Hollow Eye", effect = "+25% Madness from Weave the Dream and Forbidden Tomes" },
    { id = "SUNKEN_MAW", name = "The Sunken Maw", effect = "-20% Whisper cost on Emergence Sites, Abyssal Rifts, and the Summoning Ritual" },
    { id = "SHATTERED_LANTERN", name = "The Shattered Lantern", effect = "Defenders: +50% Coalition Resolve from Sanity Crises and Expeditions, -25% Expedition Gold" },
    { id = "PALE_ECLIPSE", name = "The Pale Eclipse", effect = "+1 Dread per turn once Omen Tier is 1 or higher" },
    { id = "GREAT_CONJUNCTION", name = "The Great Conjunction", effect = "The Stars Are Right: Cthulhu may act once this cycle" },
}

function W9.CrownWhisperBonus(gain)
    if gain == nil or gain <= 0 or W9.AstralIndex() ~= 1 then return 0 end
    local frac = GNum("OO_ASTRAL_WHISPER_FRAC") + gain * 25
    local bonus = math.floor(frac / 100)
    Game.SetProperty("OO_ASTRAL_WHISPER_FRAC", frac - bonus * 100)
    return bonus
end

function W9.AstralPeriod()
    return math.max(4, ScaleTurns(12))
end

function W9.AstralIndex(turn)
    turn = tonumber(turn) or Game.GetCurrentGameTurn()
    local period = W9.AstralPeriod()
    return math.floor((math.max(1, turn) - 1) / period) % 6 + 1
end

function W9.AstralCycle(turn)
    turn = tonumber(turn) or Game.GetCurrentGameTurn()
    local period = W9.AstralPeriod()
    return math.floor((math.max(1, turn) - 1) / (period * 6)) + 1
end

function W9.AstralTurnsLeft(turn)
    turn = tonumber(turn) or Game.GetCurrentGameTurn()
    local period = W9.AstralPeriod()
    local pos = (math.max(1, turn) - 1) % period
    return period - pos
end

function W9.OmenTier()
    local t = GNum("OO_OMEN_MAX_TIER")
    if t < 1 then t = 1 end
    return t
end

function W9.IsLantern()
    return W9.AstralIndex() == 4
end

function W9.LanternResolve(amount)
    if W9.IsLantern() then return math.floor(amount * 150 / 100) end
    return amount
end

function W9.PrepWhisperCost(row)
    local cost = row.Cost or 0
    if W9.AstralIndex() == 3 and (row.Kind == "MARK_SITE" or row.Kind == "OPEN_RIFT" or row.Kind == "RITUAL" or row.Path == "RITUAL") then
        cost = math.max(1, math.floor(cost * 0.8))
    end
    return cost
end

function W9.GetAwakenTurnAdjustedBase(base)
    local target = base - GNum("OO_AWAKEN_PULL") + GNum("OO_EXP_DELAY_TOTAL")
    if target < 1 then target = 1 end
    return target
end

function W9.TickAstral(turn)
    if g_OldOnesID < 0 or IsBanished() then return end
    local idx = W9.AstralIndex(turn)
    local last = Game.GetProperty("OO_ASTRAL_LAST_ID")
    if last == nil or tonumber(last) ~= idx then
        Game.SetProperty("OO_ASTRAL_LAST_ID", idx)
        if last ~= nil then
            local c = W9.ASTRAL[idx]
            AppendRecapEvent(turn, "ASTRAL", "The sky turns: " .. c.name .. ". " .. c.effect .. ".")
        end
    end
    if idx == 5 and W9.OmenTier() >= 1 then
        AddDread(1, "The Pale Eclipse")
    end
end

function W9.TriggerConjunction(playerID, choice)
    if g_OldOnesID < 0 or playerID ~= g_OldOnesID then return false end
    if IsBanished() then return false end
    choice = tonumber(choice)
    if choice ~= 1 and choice ~= 2 then return false end
    local turn = Game.GetCurrentGameTurn()
    if W9.AstralIndex(turn) ~= 6 then return false end
    local cycle = W9.AstralCycle(turn)
    if GNum("OO_CONJ_LAST_CYCLE") == cycle then return false end
    local pPlayer = Players[g_OldOnesID]
    if pPlayer == nil then return false end
    if choice == 1 then
        if IsAwakened() then return false end
        local effective = GetAwakenTurn()
        local newTarget = math.max(turn + 1, effective - 10)
        local pulled = effective - newTarget
        if pulled < 0 then pulled = 0 end
        Game.SetProperty("OO_AWAKEN_PULL", GNum("OO_AWAKEN_PULL") + pulled)
        AddDread(15, "Accelerate the Awakening")
        AppendRecapEvent(turn, "CONJUNCTION", "The Great Conjunction: the Awakening is pulled forward.")
    else
        pPlayer:SetProperty(P_WHISPERS, PNum(pPlayer, P_WHISPERS) + 100)
        Game.SetProperty("OO_COALITION_RESOLVE", math.max(0, GNum("OO_COALITION_RESOLVE") - 15))
        local bestOwner, bestCity, bestMad = nil, nil, -1
        for i = 0, MAX_PLAYER_SLOTS - 1 do
            local p = Players[i]
            if not W9.IsOldOnesTeam(i) and p ~= nil and p:IsAlive() and p:IsMajor() then
                local ids = {}
                for _, city in p:GetCities():Members() do table.insert(ids, city:GetID()) end
                table.sort(ids)
                for n = 1, #ids do
                    local mad = GetMadness(i, ids[n])
                    if mad > bestMad then
                        bestMad = mad
                        bestOwner = i
                        bestCity = ids[n]
                    end
                end
            end
        end
        if bestOwner ~= nil then AddMadness(bestOwner, bestCity, 15, "Deepen the Veil") end
        AppendRecapEvent(turn, "CONJUNCTION", "The Great Conjunction: the veil deepens over the dreaming cities.")
    end
    Game.SetProperty("OO_CONJ_LAST_CYCLE", cycle)
    PublishNetworkSummary()
    return true
end

function W9.OnTriggerConjunction(playerID, params)
    if params == nil then return false end
    return W9.TriggerConjunction(playerID, params.Choice)
end

function W9.TryDebitGold(playerID, cost)
    cost = tonumber(cost) or 0
    local p = Players[playerID]
    if p == nil then return false end
    local okHas, hasT = pcall(function() return p.GetTreasury end)
    if not okHas or hasT == nil then return false end
    local okT, treasury = pcall(function() return p:GetTreasury() end)
    if not okT or treasury == nil then return false end
    local okB, before = pcall(function() return treasury:GetGoldBalance() end)
    if not okB or type(before) ~= "number" or before < cost then return false end
    local okD = pcall(treasury.ChangeGoldBalance, treasury, -cost)
    if not okD then return false end
    local okA, after = pcall(function() return treasury:GetGoldBalance() end)
    if not okA or type(after) ~= "number" then return false end
    if after > before - cost then return false end
    return true
end

function W9.ExpeditionCost(choice)
    local base = (tonumber(choice) == 2) and 200 or 150
    if W9.IsLantern() then return math.floor(base * 75 / 100) end
    return base
end

function W9.CompassBearing(dx, dy)
    if dx == 0 and dy == 0 then return "here" end
    local ns = ""
    local ew = ""
    if dy > 0 then ns = "north" elseif dy < 0 then ns = "south" end
    if dx > 0 then ew = "east" elseif dx < 0 then ew = "west" end
    if ns ~= "" and ew ~= "" then
        if math.abs(dx) * 2 < math.abs(dy) then return ns end
        if math.abs(dy) * 2 < math.abs(dx) then return ew end
        return ns .. ew
    end
    if ns ~= "" then return ns end
    return ew
end

function W9.ExpeditionTarget(playerID)
    local p = Players[playerID]
    local origin = nil
    if p ~= nil then
        local cities = p:GetCities()
        if cities ~= nil and cities.GetCapitalCity ~= nil then origin = cities:GetCapitalCity() end
        if origin == nil then
            for _, c in p:GetCities():Members() do origin = c; break end
        end
    end
    local ox, oy = 0, 0
    if origin ~= nil then ox, oy = origin:GetX(), origin:GetY() end
    local best, bestDist, label = nil, nil, nil
    local sites = SplitSites()
    for n = 1, #sites do
        local plot = Map.GetPlotByIndex(sites[n])
        if plot ~= nil then
            local d = Map.GetPlotDistance(ox, oy, plot:GetX(), plot:GetY())
            if bestDist == nil or d < bestDist then
                bestDist = d
                best = plot
                label = "a prepared emergence site"
            end
        end
    end
    if best == nil then
        local rx = Game.GetProperty("OO_RLYEH_X")
        local ry = Game.GetProperty("OO_RLYEH_Y")
        if rx == nil or ry == nil then
            rx = Game.GetProperty("OO_LAIR_ORIGIN_X")
            ry = Game.GetProperty("OO_LAIR_ORIGIN_Y")
        end
        if rx ~= nil and ry ~= nil then
            local plot = Map.GetPlot(tonumber(rx), tonumber(ry))
            if plot ~= nil then
                best = plot
                bestDist = Map.GetPlotDistance(ox, oy, plot:GetX(), plot:GetY())
                label = "sunken R'lyeh"
            end
        end
    end
    if best == nil then return nil end
    local dx = best:GetX() - ox
    if Map.GetGridSize ~= nil then
        local w = Map.GetGridSize()
        if w ~= nil and w > 0 then
            if dx > w / 2 then dx = dx - w elseif dx < -w / 2 then dx = dx + w end
        end
    end
    return best, bestDist or 0, label, dx, best:GetY() - oy
end

function W9.LaunchExpedition(playerID, choice)
    choice = tonumber(choice)
    if choice ~= 1 and choice ~= 2 then return false end
    if g_OldOnesID < 0 or playerID == nil or W9.IsOldOnesTeam(playerID) then return false end
    if IsBanished() then return false end
    local p = Players[playerID]
    if p == nil or not p:IsAlive() or not p:IsMajor() then return false end
    local tier = W9.OmenTier()
    local clues = GNum("OO_DOSSIER_COUNT")
    if tier < 2 and clues < 2 then return false end
    if choice == 2 and tier < 3 and not IsAwakened() then return false end
    local turn = Game.GetCurrentGameTurn()
    local cdKey = "OO_EXP_CD_" .. tostring(playerID)
    if turn < GNum(cdKey) then return false end
    local cost = W9.ExpeditionCost(choice)
    if choice == 1 then
        local plot, dist, label, dx, dy = W9.ExpeditionTarget(playerID)
        if plot == nil then return false end
        if not W9.TryDebitGold(playerID, cost) then return false end
        local bearing = W9.CompassBearing(dx, dy)
        W9.AppendClue("Expedition charted " .. label .. ": " .. tostring(dist) .. ((dist == 1) and " tile " or " tiles ") .. bearing .. " (turn " .. I(turn) .. ", P" .. tostring(playerID) .. ").")
        AddCoalitionResolve(W9.LanternResolve(15), "Chart the Abyssal Trench", playerID)
        AppendRecapEvent(turn, "EXPEDITION", "Defenders charted the Abyssal Trench.")
    else
        if not W9.TryDebitGold(playerID, cost) then return false end
        local oo = Players[g_OldOnesID]
        if oo ~= nil then oo:SetProperty(P_WHISPERS, math.max(0, PNum(oo, P_WHISPERS) - 40)) end
        if not IsAwakened() then
            local used = GNum("OO_EXP_DELAY_TOTAL")
            local add = math.min(3, math.max(0, 12 - used))
            if add > 0 then Game.SetProperty("OO_EXP_DELAY_TOTAL", used + add) end
            AppendRecapEvent(turn, "EXPEDITION", "Ley-lines disrupted: the Awakening slips by " .. tostring(add) .. " turns.")
        else
            AddCoalitionResolve(W9.LanternResolve(25), "Disrupt the Ley-Lines", playerID)
            AppendRecapEvent(turn, "EXPEDITION", "Ley-lines disrupted after the Awakening.")
        end
    end
    Game.SetProperty(cdKey, turn + math.max(4, ScaleTurns(15)))
    local ck = "OO_EXP_COUNT_" .. tostring(playerID)
    Game.SetProperty(ck, GNum(ck) + 1)
    Game.SetProperty("OO_EXP_TOTAL", GNum("OO_EXP_TOTAL") + 1)
    PublishNetworkSummary()
    return true
end

function W9.OnLaunchExpedition(playerID, params)
    if params == nil then return false end
    return W9.LaunchExpedition(playerID, params.Choice)
end

function W9.AstralHash()
    local parts = {
        I(GNum("OO_ASTRAL_LAST_ID")),
        I(GNum("OO_CONJ_LAST_CYCLE")),
        I(GNum("OO_AWAKEN_PULL")),
        I(GNum("OO_EXP_DELAY_TOTAL")),
        I(GNum("OO_EXP_TOTAL")),
        I(GNum("OO_ASTRAL_WHISPER_FRAC")),
    }
    for i = 0, MAX_PLAYER_SLOTS - 1 do
        table.insert(parts, I(GNum("OO_EXP_CD_" .. tostring(i))))
        table.insert(parts, I(GNum("OO_EXP_COUNT_" .. tostring(i))))
    end
    return table.concat(parts, ",")
end

-- ---------- event wiring ----------
local function OnGameTurnStarted(turn)
    if g_OldOnesID < 0 then return end
    -- P1-2: Retry pending wins (including Elder Sign Banishment) BEFORE banished early return!
    RetryPendingWin()
    if CheckBossBanished() then return end
    EnsureLair()
    AuditAlive()
    local pPlayer = Players[g_OldOnesID]
    local ex = PNum(pPlayer, P_EXPOSURE)
    if ex > 0 and (turn % 3) == 0 then pPlayer:SetProperty(P_EXPOSURE, ex - 1) end
    W9.TickBoons(turn)
    W9.TickDirectives()
    W9.CheckProphecies()
    W9.TickBossPhases()
    W9.TickTomes(turn)
    W9.TickSanityCrises()
    W9.TickAstral(turn)

    if not IsAwakened() then
        AuditIsolation()
        GrantWhispers(turn)
        if not pPlayer:IsHuman() and OldOnes_AIBoss ~= nil then
            OldOnes_AIBoss.TakeTurn({
                oldOnesID        = g_OldOnesID,
                pack             = g_Pack,
                maxSlots         = MAX_PLAYER_SLOTS,
                findUnitOfType   = FindUnitOfType,
                getWhispers      = function() return PNum(pPlayer, P_WHISPERS) end,
                getExposure      = function() return PNum(pPlayer, P_EXPOSURE) end,
                getSiteCount     = function() return #SplitSites() end,
                getRiftCount     = function() return #SplitRifts() end,
                siteCap          = SiteCap,
                addSite          = AddSite,
                getInfluence     = GetInfluence,
                getMadness       = GetMadness,
                applyPrep        = ApplyPrep,
                applyBossCityOp  = ApplyBossCityOp,
                applyBossWaterOp = ApplyBossWaterOp,
                resolveCrisis    = ResolveCrisisOp,
            })
        end
        TickHarvest()
        TickInfluenceAndMadness(turn)
        W9.TickMadnessFog()
        TickSunkenAge()
        PublishNetworkSummary()
        if OldOnes_Crises ~= nil then
            OldOnes_Crises.CheckAndTriggerCrises(BuildCrisisContext())
        end
        if OldOnes_SecretCultist ~= nil and OldOnes_SecretCultist.IsEnabled() then
            OldOnes_SecretCultist.TickSecretCultist(BuildEndgameContext(), turn)
        end

        W9.CheckBoonUnlocks()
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
        W9.CheckBoonUnlocks()

        PublishNetworkSummary()
        TickWorldReactions(turn)
        TickAICoalition(turn)
        CheckCabal()
        CheckRitual()
        CheckSunkenAge()
        CheckDreaming()
        CheckNonOldOnesVictories()
        RetryPendingWin()

        if turn >= GetAwakenTurn() then DoAwaken("scheduled turn " .. GetAwakenTurn()) end
    else
        W9.CheckBoonUnlocks()
        TickAwakeningWaves(turn)
        TickAwakeningCrisis(turn)
        PublishResponseWindow()
        TickWorldReactions(turn)
        TickAICoalition(turn)
        if CfgNumber("OLDONES_ENDGAME_COLLAPSE", 1) ~= 0 and OldOnes_Endgame ~= nil then
            OldOnes_Endgame.TickEndgame(BuildEndgameContext(), turn)
        end
        TickInfluenceAndMadness(turn)
        W9.TickMadnessFog()
        TickSunkenAge()
        PublishNetworkSummary()
        CheckRitual()
        CheckSunkenAge()
        CheckDreaming()
        CheckConquest()
        RetryPendingWin()
    end
end

local function Initialize()
    GameEvents.OldOnes_Ping.Add(OnPing)
    GameEvents.OldOnes_Investigate.Add(OnInvestigate)
    GameEvents.OldOnes_SanityPurge.Add(OnSanityPurge)
    GameEvents.OldOnes_SealRift.Add(OnSealRift)
    g_OldOnesID = FindOldOnesPlayer()
    g_Pack = FindPack(g_OldOnesID)
    if g_OldOnesID < 0 or g_Pack == nil then
        print("[OldOnes] No Old Ones player or lore pack in this game; script idle.")
        return
    end
    Game.SetProperty(P_ACTIVE_PACK, g_Pack.LorePackType)
    local lIdx = 0
    if g_Pack.LorePackType == "LORE_PACK_NYARLATHOTEP" then lIdx = 1
    elseif g_Pack.LorePackType == "LORE_PACK_HASTUR" then lIdx = 2
    elseif g_Pack.LorePackType == "LORE_PACK_YOG_SOTHOTH" then lIdx = 3 end
    Game.SetProperty(P_ACTIVE_LEADER, lIdx)
    Game.SetProperty("OO_AWAKEN_BANNER_DDS", g_Pack.AwakeningBannerDDS or "OldOnes_Awakening_Banner.dds")
    print("[OldOnes] Old Ones player = " .. g_OldOnesID .. ", pack = " .. g_Pack.LorePackType ..
          ", bossAI = " .. tostring(not Players[g_OldOnesID]:IsHuman()) .. ", awaken turn = " .. GetAwakenTurn())
    GameEvents.OnGameTurnStarted.Add(OnGameTurnStarted)
    GameEvents.OldOnes_DoPrep.Add(OnDoPrep)
    GameEvents.OldOnes_ResolveCrisis.Add(OnResolveCrisis)
    GameEvents.OldOnes_UnlockGovPromo.Add(OnUnlockGovPromo)
    GameEvents.OldOnes_UnlockArcana.Add(OnUnlockArcana)
    GameEvents.OldOnes_SecretOp.Add(OnSecretOp)
    GameEvents.OldOnes_UnmaskVote.Add(OnUnmaskVote)
    GameEvents.OldOnes_CleanseWonder.Add(OnCleanseWonder)
    if GameEvents.OldOnes_ChannelCounterRitual ~= nil then
        GameEvents.OldOnes_ChannelCounterRitual.Add(OnChannelCounterRitual)
    end
    if GameEvents.OldOnes_EnthrallMortal ~= nil then
        GameEvents.OldOnes_EnthrallMortal.Add(OnEnthrallMortal)
    end
    if GameEvents.OldOnes_ChooseBoon ~= nil then
        GameEvents.OldOnes_ChooseBoon.Add(W9.OnChooseBoon)
    end
    if GameEvents.OldOnes_StudyTome ~= nil then
        GameEvents.OldOnes_StudyTome.Add(W9.OnStudyTome)
    end
    if GameEvents.OldOnes_ResolveCityEvent ~= nil then
        GameEvents.OldOnes_ResolveCityEvent.Add(W9.OnResolveCityEvent)
    end
    if GameEvents.OldOnes_TriggerConjunction ~= nil then
        GameEvents.OldOnes_TriggerConjunction.Add(W9.OnTriggerConjunction)
    end
    if GameEvents.OldOnes_LaunchExpedition ~= nil then
        GameEvents.OldOnes_LaunchExpedition.Add(W9.OnLaunchExpedition)
    end
    if GameEvents.OldOnes_ActivateDirective ~= nil then
        GameEvents.OldOnes_ActivateDirective.Add(W9.OnActivateDirective)
    end
    if Events ~= nil and Events.DiplomacyMeet ~= nil then Events.DiplomacyMeet.Add(OnDiplomacyMeetPreAwakening) end
    if Events ~= nil and Events.DiplomacyDeclareWar ~= nil then Events.DiplomacyDeclareWar.Add(OnDiplomacyDeclareWarPreAwakening) end
    if Events ~= nil and Events.UnitDamageChanged ~= nil then Events.UnitDamageChanged.Add(OnUnitDamagePreAwakening) end
    if CfgNumber("OLDONES_SECRET_CULTIST_MODE", 0) ~= 0 and OldOnes_SecretCultist ~= nil then
        OldOnes_SecretCultist.AssignTraitor(g_OldOnesID, MAX_PLAYER_SLOTS)
    end
    GameEvents.OnPillage.Add(OnPillage)
    local ok, err = pcall(EnsureLair)
    if not ok then Log("EnsureLair at load failed:", tostring(err)) end
    PublishNetworkSummary()
end

OldOnes_Gameplay = {
    ComputeStateHash = ComputeStateHash,
    ComputeSway = ComputeSway,
    ComputeMadnessStats = ComputeMadnessStats,
    ComputeCoastalFloodPercent = ComputeCoastalFloodPercent,
    ApplyPrep = ApplyPrep,
    DoAwaken = DoAwaken,
    ResolveCrisis = ResolveCrisisOp,
    UnlockGovPromo = UnlockGovPromo,
    UnlockArcana = UnlockArcana,
    GetOldOnesID = function() return g_OldOnesID end,
    GetActivePack = function() return g_Pack and g_Pack.LorePackType or nil end,
    AddCoalitionResolve = AddCoalitionResolve,
    ChannelCounterRitual = OnChannelCounterRitual,
    Win = Win,
    EmergeWave = EmergeWave,
    EnthrallMortal = OnEnthrallMortal,
    ChooseBoon = function(playerID, params) return W9.OnChooseBoon(playerID, params) end,
    ActivateDirective = function(playerID, params) return W9.OnActivateDirective(playerID, params) end,
    W9 = W9,
    StudyTome = function(playerID, stage) return W9.StudyTome(playerID, stage) end,
    ResolveCityEvent = function(playerID, choice, cityID) return W9.ResolveCityEvent(playerID, choice, cityID) end,
    TriggerConjunction = function(playerID, choice) return W9.TriggerConjunction(playerID, choice) end,
    LaunchExpedition = function(playerID, choice) return W9.LaunchExpedition(playerID, choice) end,
    GetAwakenTurn = function() return GetAwakenTurn() end,
}

Initialize()
