-- =====================================================================================
-- The Old Ones v0.6 - Optional "Secret Cultist Among Players" Traitor/Infiltration Mode.
-- Deterministic, MP-safe (Gameplay context; runs in lockstep on every machine).
-- =====================================================================================

local M = {}

local P_ENABLED    = "OO_SC_ENABLED"
local P_TRAITOR    = "OO_SC_TRAITOR_ID"
local P_SUSPICION  = "OO_SC_SUSPICION"
local P_UNMASKED   = "OO_SC_UNMASKED"
local P_OPS_DONE   = "OO_SC_OPS_DONE"
local P_CD_UNTIL   = "OO_SC_CD_UNTIL"
local P_VOTES_CAST = "OO_SC_VOTES_CAST"
local P_SHARED_WIN = "OO_SC_SHARED_WIN"

local function GNum(k)
    local v = Game.GetProperty(k)
    return type(v) == "number" and v or 0
end

local function Log(...)
    print("[OldOnes:SecretCultist]", "T" .. tostring(Game.GetCurrentGameTurn()), ...)
end

function M.IsEnabled()
    return GNum(P_ENABLED) == 1
end

function M.AssignTraitor(oldOnesID, maxSlots)
    if GNum(P_TRAITOR) > 0 or Game.GetProperty(P_TRAITOR) ~= nil then
        return Game.GetProperty(P_TRAITOR)
    end
    local candidates = {}
    for i = 0, (maxSlots or 63) - 1 do
        local p = Players[i]
        if i ~= oldOnesID and p ~= nil and p:IsMajor() and p:IsAlive() then
            table.insert(candidates, i)
        end
    end
    if #candidates == 0 then return -1 end
    local pick = candidates[Game.GetRandNum(#candidates, "OldOnes secret cultist pick") + 1]
    Game.SetProperty(P_ENABLED, 1)
    Game.SetProperty(P_TRAITOR, pick)
    Game.SetProperty(P_SUSPICION, 0)
    Game.SetProperty(P_UNMASKED, 0)
    Game.SetProperty(P_OPS_DONE, 0)
    Game.SetProperty(P_CD_UNTIL, 0)
    Log("Assigned Secret Cultist traitor = player " .. tostring(pick))
    return pick
end

local function FindOp(opType)
    if GameInfo == nil or GameInfo.OldOnes_SecretCultistOps == nil then return nil end
    for row in GameInfo.OldOnes_SecretCultistOps() do
        if row.OpType == opType then return row end
    end
    return nil
end

function M.ExecuteSabotage(ctx, actorID, opType)
    if not M.IsEnabled() or GNum(P_UNMASKED) == 1 then return false end
    local traitorID = Game.GetProperty(P_TRAITOR)
    if actorID ~= traitorID then return false end
    local turn = Game.GetCurrentGameTurn()
    if turn < GNum(P_CD_UNTIL) then return false end

    local op = FindOp(opType)
    if op == nil then return false end

    if op.EffectKind == "MADNESS_WAVE" then
        ctx.addGlobalMadness(op.EffectValue or 22, "secret cultist: drain sanity")
    elseif op.EffectKind == "FLOOD_SURGE" then
        ctx.addClimatePressure(op.EffectValue or 180, "secret cultist: coastal gate")
    elseif op.EffectKind == "DREAD_SIPHON" then
        ctx.addDread(op.EffectValue or 90, "secret cultist: leak intel")
    end

    local susp = math.min(100, GNum(P_SUSPICION) + (op.SuspicionDelta or 15))
    Game.SetProperty(P_SUSPICION, susp)
    Game.SetProperty(P_OPS_DONE, GNum(P_OPS_DONE) + 1)
    Game.SetProperty(P_CD_UNTIL, turn + (op.CooldownTurns or 5))
    Log("Traitor P" .. tostring(actorID) .. " executed " .. opType .. " -> Suspicion=" .. susp)
    return true
end

function M.CastInquisitionVote(ctx, voterID, accusedID)
    if not M.IsEnabled() or GNum(P_UNMASKED) == 1 then return false end
    if voterID == ctx.oldOnesID then return false end
    local traitorID = Game.GetProperty(P_TRAITOR)
    local votes = GNum(P_VOTES_CAST) + 1
    Game.SetProperty(P_VOTES_CAST, votes)
    if accusedID == traitorID and (GNum(P_SUSPICION) >= 30 or votes >= 2) then
        Game.SetProperty(P_UNMASKED, 1)
        ctx.addExposure(15, "secret cultist unmasked")
        Log("INQUISITION SUCCESS: Player " .. tostring(accusedID) .. " UNMASKED as Secret Cultist!")
        return true
    else
        -- False accusation sows paranoia (+20 Dread to Old Ones)
        ctx.addDread(20, "failed inquisition accusation")
        Log("Inquisition vote by P" .. tostring(voterID) .. " on P" .. tostring(accusedID) .. " failed.")
        return false
    end
end

function M.TickSecretCultist(ctx, turn)
    if not M.IsEnabled() or GNum(P_UNMASKED) == 1 then return end
    local traitorID = Game.GetProperty(P_TRAITOR)
    if type(traitorID) ~= "number" or traitorID < 0 then return end
    local pT = Players[traitorID]
    if pT == nil or not pT:IsAlive() then return end

    -- Deterministic AI traitor executes sabotage periodically when off cooldown
    if not pT:IsHuman() and turn >= GNum(P_CD_UNTIL) and (turn % 7) == 0 then
        local ops = { "SC_OP_LEAK_INTEL", "SC_OP_DRAIN_SANITY", "SC_OP_COASTAL_GATE" }
        local pick = ops[Game.GetRandNum(#ops, "OldOnes AI traitor op") + 1]
        M.ExecuteSabotage(ctx, traitorID, pick)
    end
    -- AI loyalists may call an Inquisition Vote if Suspicion >= 45
    if GNum(P_SUSPICION) >= 45 and (turn % 10) == 0 then
        for i = 0, (ctx.maxSlots or 63) - 1 do
            local p = Players[i]
            if i ~= ctx.oldOnesID and i ~= traitorID and p ~= nil and p:IsMajor() and p:IsAlive() and not p:IsHuman() then
                if Game.GetRandNum(100, "OldOnes AI inquisition") < 35 then
                    M.CastInquisitionVote(ctx, i, traitorID)
                end
                break
            end
        end
    end
end

function M.RecordVictory(winnerTeam, oldOnesTeam)
    if M.IsEnabled() and winnerTeam == oldOnesTeam and GNum(P_UNMASKED) == 0 then
        Game.SetProperty(P_SHARED_WIN, 1)
    end
end

OldOnes_SecretCultist = M
return M
