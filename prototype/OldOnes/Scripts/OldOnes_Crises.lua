-- =====================================================================================
-- The Old Ones v0.5 - Dynamic Mid-Game World Crises & 3-Rank Cultist Faction Escalation.
-- Deterministic, MP-safe (Gameplay context; runs in lockstep on every machine).
-- =====================================================================================

local M = {}

local P_ACTIVE_CRISIS    = "OO_ACTIVE_CRISIS"
local P_CRISES_RESOLVED  = "OO_CRISES_RESOLVED"
local P_LAST_WORLD_RESP  = "OO_LAST_WORLD_RESPONSE"
local P_CULTIST_XP       = "OO_CULTIST_XP"
local P_CULTIST_RANK     = "OO_CULTIST_RANK"
local P_CRISIS_DONE_FMT  = "OO_CRISIS_DONE_"

local function Log(...)
    print("[OldOnes:Crises]", "T" .. tostring(Game.GetCurrentGameTurn()), ...)
end

local function GNum(k)
    local v = Game.GetProperty(k)
    return type(v) == "number" and v or 0
end

-- ---------- 3-Rank Cultist Faction Escalation ----------
function M.GetCultistRank(xp)
    local best = { level = 1, name = "LOC_CULTIST_RANK_1_NAME", minXP = 0, swayBonusPct = 0, madnessBonusPct = 0, exposureExtra = 0 }
    if GameInfo ~= nil and GameInfo.OldOnes_CultistRanks ~= nil then
        for row in GameInfo.OldOnes_CultistRanks() do
            if xp >= (row.MinXP or 0) and (row.RankLevel or 1) >= best.level then
                best = {
                    level = row.RankLevel or 1,
                    name = row.Name or best.name,
                    minXP = row.MinXP or 0,
                    swayBonusPct = row.SwayBonusPct or 0,
                    madnessBonusPct = row.MadnessBonusPct or 0,
                    exposureExtra = row.ExposureExtra or 0,
                }
            end
        end
    end
    return best
end

function M.AwardCultistXP(amount, why)
    local cur = GNum(P_CULTIST_XP) + (amount or 0)
    if cur < 0 then cur = 0 end
    Game.SetProperty(P_CULTIST_XP, cur)
    local prevRank = GNum(P_CULTIST_RANK)
    if prevRank < 1 then prevRank = 1 end
    local info = M.GetCultistRank(cur)
    Game.SetProperty(P_CULTIST_RANK, info.level)
    if info.level > prevRank then
        Log("Cultist Faction promoted to Rank " .. info.level .. " (" .. tostring(info.name) .. ") at XP=" .. cur .. " [" .. tostring(why) .. "]")
    end
    return info
end

function M.GetCurrentCultistRank()
    return M.GetCultistRank(GNum(P_CULTIST_XP))
end

-- ---------- 4 Deterministic Mid-Game World Crises ----------
local function CollectSortedCrises()
    local list = {}
    if GameInfo ~= nil and GameInfo.OldOnes_Crises ~= nil then
        for row in GameInfo.OldOnes_Crises() do
            table.insert(list, row)
        end
    end
    table.sort(list, function(a, b)
        local sa, sb = (a.SortIndex or 0), (b.SortIndex or 0)
        if sa ~= sb then return sa < sb end
        return tostring(a.CrisisType) < tostring(b.CrisisType)
    end)
    return list
end

local function FindCrisisRow(crisisType)
    if GameInfo == nil or GameInfo.OldOnes_Crises == nil then return nil end
    for row in GameInfo.OldOnes_Crises() do
        if row.CrisisType == crisisType then return row end
    end
    return nil
end

function M.CheckAndTriggerCrises(ctx)
    local active = Game.GetProperty(P_ACTIVE_CRISIS)
    if type(active) == "string" and active ~= "" and active ~= "0" and active ~= "NONE" then
        return active
    end
    local list = CollectSortedCrises()
    for i = 1, #list do
        local c = list[i]
        if GNum(P_CRISIS_DONE_FMT .. c.CrisisType) == 0 then
            local triggered = false
            local thr = c.TriggerThreshold or 0
            if c.TriggerKind == "EXPOSURE" then
                triggered = (ctx.exposure or 0) >= thr
            elseif c.TriggerKind == "FLOOD" then
                triggered = (ctx.floodPct or 0) >= thr
            elseif c.TriggerKind == "MADNESS" then
                local total = ctx.totalForeignCities or 0
                local madPct = (total > 0) and math.floor(100 * (ctx.madCities or 0) / total) or 0
                triggered = madPct >= thr
            elseif c.TriggerKind == "CULT_NETWORK" then
                triggered = ((ctx.cultistCount or 0) >= 3) or ((ctx.maxSway or 0) >= thr)
            end
            if triggered then
                Game.SetProperty(P_ACTIVE_CRISIS, c.CrisisType)
                Game.SetProperty("OO_CRISIS_SOUND", c.SoundEvent or "Play_OldOnes_Crisis_Alert")
                Log("TRIGGERED Mid-Game Crisis: " .. c.CrisisType)
                if NotificationManager ~= nil and NotificationManager.SendNotification ~= nil then
                    pcall(function()
                        NotificationManager.SendNotification(ctx.oldOnesID, NotificationTypes.USER_DEFINED_1, c.Name, c.Description)
                    end)
                end
                return c.CrisisType
            end
        end
    end
    return nil
end

-- Resolve active crisis via MP-safe player operation ("SUPPRESS" or "ESCALATE")
function M.ResolveCrisis(ctx, crisisType, choice)
    local active = Game.GetProperty(P_ACTIVE_CRISIS)
    if active ~= crisisType then return false end
    local row = FindCrisisRow(crisisType)
    if row == nil then return false end

    local isEscalate = (choice == "ESCALATE")
    if crisisType == "CRISIS_INNSMOUTH_INQUIRY" then
        if isEscalate then
            ctx.addDread(140, "crisis escalate: Innsmouth")
            ctx.addExposure(12, "crisis escalate: Innsmouth")
            -- World Response: Inquisition Sweep (rival cities lose 1 influence if Exposure high)
            if ctx.worldInquisitionSweep then ctx.worldInquisitionSweep() end
        else
            ctx.addExposure(-14, "crisis suppress: Innsmouth")
            ctx.spendWhisper(1)
        end
    elseif crisisType == "CRISIS_DEAD_LEVIATHANS" then
        if isEscalate then
            ctx.addClimatePressure(360, "crisis escalate: Leviathans")
            ctx.addDread(100, "crisis escalate: Leviathans")
            ctx.addExposure(8, "crisis escalate: Leviathans")
        else
            ctx.addExposure(-10, "crisis suppress: Leviathans")
            ctx.addClimatePressure(120, "crisis suppress: Leviathans")
        end
    elseif crisisType == "CRISIS_FORBIDDEN_PLAY" then
        if isEscalate then
            ctx.addGlobalMadness(18, "crisis escalate: Forbidden Play")
            ctx.addExposure(10, "crisis escalate: Forbidden Play")
            -- World Response: Censor the Play (rivals purge 8 Madness from capitals)
            if ctx.worldCensorPlay then ctx.worldCensorPlay() end
        else
            ctx.addExposure(-12, "crisis suppress: Forbidden Play")
            ctx.addLeaderSwayLowest(8)
        end
    elseif crisisType == "CRISIS_HIDDEN_CHOIR_SCHISM" then
        if isEscalate then
            ctx.addLeaderSwayAll(15)
            M.AwardCultistXP(35, "crisis escalate: Hidden Choir")
            ctx.addExposure(14, "crisis escalate: Hidden Choir")
            if ctx.worldInquisitionSweep then ctx.worldInquisitionSweep() end
        else
            ctx.addExposure(-15, "crisis suppress: Hidden Choir")
            M.AwardCultistXP(20, "crisis suppress: Hidden Choir")
        end
    end

    Game.SetProperty(P_CRISIS_DONE_FMT .. crisisType, 1)
    Game.SetProperty(P_ACTIVE_CRISIS, "")
    Game.SetProperty(P_CRISES_RESOLVED, GNum(P_CRISES_RESOLVED) + 1)
    if isEscalate then
        Game.SetProperty(P_LAST_WORLD_RESP, row.WorldResponseName or "")
    end
    Log("RESOLVED Crisis " .. crisisType .. " -> " .. tostring(choice))
    return true
end

OldOnes_Crises = M
return M
