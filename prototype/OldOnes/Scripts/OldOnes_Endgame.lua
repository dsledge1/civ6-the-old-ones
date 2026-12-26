-- =====================================================================================
-- The Old Ones v0.7.1 - Post-Awakening Global Sanity Collapse, Elder Sign Counter-Alliance,
-- Corrupted Wonders, and Dynamic Map-Mutation Events.
-- Deterministic, MP-safe (Gameplay context; runs in lockstep on every machine).
-- =====================================================================================

local M = {}

local P_POINTS      = "OO_ENDGAME_POINTS"
local P_STAGE       = "OO_ENDGAME_STAGE"
local P_COALITION   = "OO_COALITION_ACTIVE"
local P_WONDERS     = "OO_CORRUPT_WONDERS"
local P_MUT_COUNT   = "OO_MAP_MUTATIONS"
local P_LAST_MUT    = "OO_LAST_MUTATION"

local function GNum(k)
    local v = Game.GetProperty(k)
    return type(v) == "number" and v or 0
end

local function Log(...)
    print("[OldOnes:Endgame]", "T" .. tostring(Game.GetCurrentGameTurn()), ...)
end

local function StageForPoints(pts)
    local best = { level = 1, name = "LOC_ENDGAME_S1_NAME", mad = 2, flood = 12, coal = 5, sound = "Play_OldOnes_Sanity_Collapse" }
    if GameInfo ~= nil and GameInfo.OldOnes_EndgameStages ~= nil then
        for row in GameInfo.OldOnes_EndgameStages() do
            if pts >= (row.MinCollapsePoints or 0) and (row.StageLevel or 1) >= best.level then
                best = {
                    level = row.StageLevel or 1,
                    name  = row.Name or best.name,
                    mad   = row.MadnessPerTurn or 2,
                    flood = row.FloodPerTurn or 12,
                    coal  = row.CoalitionBonus or 5,
                    sound = row.SoundEvent or best.sound,
                }
            end
        end
    end
    return best
end

function M.OnAwakened(ctx)
    if GNum("OO_BANISHED") == 1 then return end
    Game.SetProperty(P_COALITION, 1)
    Game.SetProperty(P_STAGE, 1)
    Game.SetProperty(P_POINTS, 10)
    -- Seed Corrupted Wonders strictly proportional to active Rifts (0 rifts = 0 Corrupted Wonders!)
    local cw = math.max(0, math.min(4, ctx.riftCount or 0))
    Game.SetProperty(P_WONDERS, cw)
    Log("Post-Awakening Endgame initialized: Elder Sign Coalition active, Corrupted Wonders=" .. cw)
end

function M.CleanseWonder(ctx, playerID)
    if playerID == ctx.oldOnesID or GNum("OO_BANISHED") == 1 then return false end
    local cw = GNum(P_WONDERS)
    if cw <= 0 then return false end
    Game.SetProperty(P_WONDERS, cw - 1)
    local pts = math.max(0, GNum(P_POINTS) - 35)
    Game.SetProperty(P_POINTS, pts)
    Log("Coalition P" .. tostring(playerID) .. " cleansed a Corrupted Wonder! Remaining=" .. (cw - 1))
    return true
end

local function FindFirstAICoalitionID(ctx)
    local maxSlots = ctx.maxSlots or 63
    for i = 0, maxSlots - 1 do
        local p = Players[i]
        if i ~= ctx.oldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() and (p.IsHuman == nil or not p:IsHuman()) then
            return i
        end
    end
    return -1
end

function M.TickEndgame(ctx, turn)
    if GNum("OO_BANISHED") == 1 then return end
    if GNum(P_COALITION) == 0 then M.OnAwakened(ctx) end

    local rifts = ctx.riftCount or 0
    local infCities = GNum("OO_NET_INF_CITIES")
    local cw = GNum(P_WONDERS)
    -- Tie collapse pressure to active Rifts, Corrupted Wonders, or Infiltrated Cults (0 threats = 0 passive collapse!)
    if rifts == 0 and cw == 0 and infCities == 0 then return end

    local accelPct = ctx.collapseAccelPct or 0
    local gain = math.floor((6 + rifts * 6 + cw * 8 + infCities * 2) * (100 + accelPct) / 100)
    local pts = GNum(P_POINTS) + gain
    Game.SetProperty(P_POINTS, pts)

    local prevStage = GNum(P_STAGE)
    local st = StageForPoints(pts)
    Game.SetProperty(P_STAGE, st.level)
    if st.level > prevStage then
        Game.SetProperty("OO_ENDGAME_SOUND", st.sound)
        Log("Global Sanity Collapse escalated to Stage " .. st.level .. " (points=" .. pts .. ")")
    end

    -- Apply Stage Sanity Collapse pressure proportional to surviving threats
    if st.mad > 0 and (rifts > 0 or infCities > 0) then
        ctx.addGlobalMadness(math.min(st.mad, 1 + rifts + infCities), "sanity collapse stage " .. st.level)
    end
    if st.flood > 0 and rifts > 0 then ctx.addClimatePressure(st.flood, "sanity collapse flood") end
    if cw > 0 then ctx.addDread(cw * 6, "corrupted wonders") end

    -- Dynamic Map-Mutation Event every 6 post-awakening turns while active Rifts/Wonders exist
    if (turn % 6) == 0 and (rifts > 0 or cw > 0) and GameInfo ~= nil and GameInfo.OldOnes_MapMutations ~= nil then
        local eligible = {}
        for row in GameInfo.OldOnes_MapMutations() do
            if (row.MinStage or 1) <= st.level then table.insert(eligible, row) end
        end
        if #eligible > 0 then
            table.sort(eligible, function(a, b) return tostring(a.MutationType) < tostring(b.MutationType) end)
            local mut = eligible[Game.GetRandNum(#eligible, "OldOnes map mutation") + 1]
            Game.SetProperty(P_MUT_COUNT, GNum(P_MUT_COUNT) + 1)
            Game.SetProperty(P_LAST_MUT, mut.MutationType)
            if mut.EffectKind == "COASTAL_SUBSIDENCE" then
                ctx.addClimatePressure(120 * (mut.Magnitude or 1), "map mutation: coastal subsidence")
            elseif mut.EffectKind == "OBSIDIAN_MONOLITH" then
                ctx.addDread(65 * (mut.Magnitude or 1), "map mutation: obsidian monolith")
                ctx.addGlobalMadness(4, "map mutation: obsidian monolith")
            elseif mut.EffectKind == "ELDRITCH_STORM" then
                ctx.addGlobalMadness(6, "map mutation: eldritch storm")
                ctx.addClimatePressure(80, "map mutation: eldritch storm")
            end
            Log("MAP MUTATION triggered: " .. mut.MutationType .. " (Stage " .. st.level .. ")")
        end
    end

    -- AI-only Elder Sign Coalition counterplay (never hijacks a human player!)
    if cw > 0 and (turn % 9) == 0 then
        local aiID = FindFirstAICoalitionID(ctx)
        if aiID >= 0 and Game.GetRandNum(100, "OldOnes AI cleanse wonder") < (15 + st.coal) then
            M.CleanseWonder(ctx, aiID)
        end
    end
end

OldOnes_Endgame = M
return M
