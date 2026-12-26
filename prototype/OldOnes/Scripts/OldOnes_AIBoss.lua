-- =====================================================================================
-- The Old Ones - AI-Held Boss Mode Strategist (Gameplay context; deterministic & MP-safe).
-- Enables co-op play where human players unite against an AI-controlled Old One.
-- Adapts to the active Lore Pack (Cthulhu = ABYSSAL; Nyarlathotep = MANIPULATOR).
-- Never uses math.random, os.time, or pairs().
-- =====================================================================================

OldOnes_AIBoss = OldOnes_AIBoss or {}
local M = OldOnes_AIBoss

local function Log(...)
    print("[OldOnes:AIBoss]", "T" .. tostring(Game.GetCurrentGameTurn()), ...)
end

local function FindPrepByKind(packType, kind, unitType)
    for row in GameInfo.OldOnes_PrepOptions() do
        if row.LorePackType == packType and row.Kind == kind then
            if unitType == nil or row.UnitType == unitType then
                return row
            end
        end
    end
    return nil
end

local function CountUnitsOfType(pPlayer, unitTypeName)
    local row = GameInfo.Units[unitTypeName]
    if row == nil then return 0 end
    local n = 0
    for _, u in pPlayer:GetUnits():Members() do
        if u:GetType() == row.Index then n = n + 1 end
    end
    return n
end

local function PickTargetForeignCity(oldOnesID, maxSlots, mode, getInf, getMad, maxInf)
    local best = nil
    for i = 0, maxSlots - 1 do
        local p = Players[i]
        if i ~= oldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            local cap = p:GetCities():GetCapitalCity()
            for _, city in p:GetCities():Members() do
                local cid = city:GetID()
                local isCap = (cap ~= nil and cap:GetID() == cid)
                if mode == "INFILTRATE" then
                    local lvl = getInf(i, cid)
                    if lvl < maxInf then
                        local score = (isCap and 0 or 10) + lvl
                        if best == nil or score < best.score then
                            best = { score = score, owner = i, city = city }
                        end
                    end
                elseif mode == "DREAM_WEAVE" then
                    local m = getMad(i, cid)
                    if m < 85 then
                        local score = m
                        if best == nil or score < best.score then
                            best = { score = score, owner = i, city = city }
                        end
                    end
                elseif mode == "CAPITAL" and isCap then
                    if best == nil then best = { score = i, owner = i, city = city } end
                end
            end
        end
    end
    return best
end

local function FindWaterPlotNearLair(lair)
    if lair == nil then return nil end
    local lx, ly = lair:GetX(), lair:GetY()
    for idx = 0, Map.GetPlotCount() - 1 do
        local plot = Map.GetPlotByIndex(idx)
        if plot ~= nil and plot:IsWater() and not plot:IsLake() then
            local d = Map.GetPlotDistance(lx, ly, plot:GetX(), plot:GetY())
            if d >= 0 and d <= 3 then return plot end
        end
    end
    return Map.GetPlot(lx, ly)
end

-- Main deterministic AI Boss turn decision function.
function M.TakeTurn(ctx)
    local pPlayer = Players[ctx.oldOnesID]
    if pPlayer == nil or pPlayer:IsHuman() then return 0 end

    local pack = ctx.pack
    local style = pack.AIBossStyle or "ABYSSAL"
    local lair = ctx.findUnitOfType(pPlayer, pack.LairUnitType)

    -- Always ensure at least 1 emergence site at the lair
    if lair ~= nil and ctx.getSiteCount() == 0 then
        local lp = Map.GetPlot(lair:GetX(), lair:GetY())
        if lp ~= nil then ctx.addSite(lp:GetIndex()) end
    end

    local actionsTaken = 0
    local guard = 0
    while ctx.getWhispers() >= 1 and guard < 6 do
        guard = guard + 1
        local whispers = ctx.getWhispers()
        local exposure = ctx.getExposure()
        local deepCount = CountUnitsOfType(pPlayer, "UNIT_OLDONES_DEEP_ONE")
        local cultCount = CountUnitsOfType(pPlayer, "UNIT_OLDONES_CULTIST")
        local applied = false

        if style == "PLANAR" then
            -- Yog-Sothoth (PLANAR) AI Boss: prioritizes Planar Gateways, Dunwich Horrors, Silver Key Dread, and Threshold Sites
            if deepCount < 2 then
                local opt = FindPrepByKind(pack.LorePackType, "SPAWN_UNIT", "UNIT_OLDONES_DEEP_ONE")
                if opt ~= nil then applied = ctx.applyPrep(ctx.oldOnesID, opt.PrepOptionType, -1, -1) end
            end
            if not applied and ctx.getRiftCount() < (pack.SunkenMinRifts or 3) then
                local opt = FindPrepByKind(pack.LorePackType, "OPEN_RIFT", nil)
                if opt ~= nil then
                    if whispers < opt.Cost then break end
                    local wp = FindWaterPlotNearLair(lair)
                    if wp ~= nil then applied = ctx.applyBossWaterOp(opt.PrepOptionType, wp) end
                end
            end
            if not applied and ctx.getSiteCount() < ctx.siteCap() then
                local opt = FindPrepByKind(pack.LorePackType, "MARK_SITE", nil)
                local wp = FindWaterPlotNearLair(lair)
                if opt ~= nil and wp ~= nil then applied = ctx.applyBossWaterOp(opt.PrepOptionType, wp) end
            end
            if not applied then
                local opt = FindPrepByKind(pack.LorePackType, "DREAD", nil)
                if opt ~= nil then applied = ctx.applyPrep(ctx.oldOnesID, opt.PrepOptionType, -1, -1) end
            end
        elseif style == "THEATRICAL" then
            -- Hastur (THEATRICAL) AI Boss: prioritizes Cultists, Yellow Play (Dream-Weave), Infiltrate, Pallid Masquerade, and Carcosa Shores
            if cultCount < 2 then
                local opt = FindPrepByKind(pack.LorePackType, "SPAWN_UNIT", "UNIT_OLDONES_CULTIST")
                if opt ~= nil then applied = ctx.applyPrep(ctx.oldOnesID, opt.PrepOptionType, -1, -1) end
            end
            if not applied then
                local target = PickTargetForeignCity(ctx.oldOnesID, ctx.maxSlots, "DREAM_WEAVE", ctx.getInfluence, ctx.getMadness, pack.MaxInfluenceLevel)
                local opt = FindPrepByKind(pack.LorePackType, "DREAM_WEAVE", nil)
                if target ~= nil and opt ~= nil then
                    applied = ctx.applyBossCityOp(opt.PrepOptionType, target.owner, target.city)
                end
            end
            if not applied and exposure < 55 then
                local target = PickTargetForeignCity(ctx.oldOnesID, ctx.maxSlots, "INFILTRATE", ctx.getInfluence, ctx.getMadness, pack.MaxInfluenceLevel)
                local opt = FindPrepByKind(pack.LorePackType, "INFILTRATE", nil)
                if target ~= nil and opt ~= nil then
                    applied = ctx.applyBossCityOp(opt.PrepOptionType, target.owner, target.city)
                end
            end
            if not applied then
                local target = PickTargetForeignCity(ctx.oldOnesID, ctx.maxSlots, "INFILTRATE", ctx.getInfluence, ctx.getMadness, pack.MaxInfluenceLevel)
                local opt = FindPrepByKind(pack.LorePackType, "LEADER_DREAM", nil)
                if target ~= nil and opt ~= nil then
                    applied = ctx.applyBossCityOp(opt.PrepOptionType, target.owner, target.city)
                end
            end
            if not applied and ctx.getSiteCount() < ctx.siteCap() then
                local opt = FindPrepByKind(pack.LorePackType, "MARK_SITE", nil)
                local wp = FindWaterPlotNearLair(lair)
                if opt ~= nil and wp ~= nil then applied = ctx.applyBossWaterOp(opt.PrepOptionType, wp) end
            end
            if not applied then
                local opt = FindPrepByKind(pack.LorePackType, "DREAD", nil)
                if opt ~= nil then applied = ctx.applyPrep(ctx.oldOnesID, opt.PrepOptionType, -1, -1) end
            end
        elseif style == "MANIPULATOR" then
            -- Nyarlathotep AI Boss: prioritizes Cultist network, Shadow Cabal (if Exposure < 45), & The Dreaming
            if cultCount < 3 then
                local opt = FindPrepByKind(pack.LorePackType, "SPAWN_UNIT", "UNIT_OLDONES_CULTIST")
                if opt ~= nil then applied = ctx.applyPrep(ctx.oldOnesID, opt.PrepOptionType, -1, -1) end
            end
            if not applied and exposure < 45 then
                local target = PickTargetForeignCity(ctx.oldOnesID, ctx.maxSlots, "INFILTRATE", ctx.getInfluence, ctx.getMadness, pack.MaxInfluenceLevel)
                local opt = FindPrepByKind(pack.LorePackType, "INFILTRATE", nil)
                if target ~= nil and opt ~= nil then
                    applied = ctx.applyBossCityOp(opt.PrepOptionType, target.owner, target.city)
                end
            end
            if not applied then
                local target = PickTargetForeignCity(ctx.oldOnesID, ctx.maxSlots, "DREAM_WEAVE", ctx.getInfluence, ctx.getMadness, pack.MaxInfluenceLevel)
                local opt = FindPrepByKind(pack.LorePackType, "DREAM_WEAVE", nil)
                if target ~= nil and opt ~= nil then
                    applied = ctx.applyBossCityOp(opt.PrepOptionType, target.owner, target.city)
                end
            end
            if not applied then
                local opt = FindPrepByKind(pack.LorePackType, "DREAD", nil)
                if opt ~= nil then applied = ctx.applyPrep(ctx.oldOnesID, opt.PrepOptionType, -1, -1) end
            end
        else
            -- Cthulhu (ABYSSAL) AI Boss: prioritizes Deep Ones, Abyssal Rifts, Emergence Sites, and Ritual Dread
            if deepCount < 3 then
                local opt = FindPrepByKind(pack.LorePackType, "SPAWN_UNIT", "UNIT_OLDONES_DEEP_ONE")
                if opt ~= nil then applied = ctx.applyPrep(ctx.oldOnesID, opt.PrepOptionType, -1, -1) end
            end
            if not applied and ctx.getRiftCount() < (pack.SunkenMinRifts or 3) then
                local opt = FindPrepByKind(pack.LorePackType, "OPEN_RIFT", nil)
                if opt ~= nil then
                    if whispers < opt.Cost then
                        break -- save Whispers for the next Abyssal Rift
                    end
                    local wp = FindWaterPlotNearLair(lair)
                    if wp ~= nil then
                        applied = ctx.applyBossWaterOp(opt.PrepOptionType, wp)
                    end
                end
            end
            if not applied and ctx.getSiteCount() < ctx.siteCap() then
                local opt = FindPrepByKind(pack.LorePackType, "MARK_SITE", nil)
                local wp = FindWaterPlotNearLair(lair)
                if opt ~= nil and wp ~= nil then
                    applied = ctx.applyBossWaterOp(opt.PrepOptionType, wp)
                end
            end
            if not applied then
                local opt = FindPrepByKind(pack.LorePackType, "DREAD", nil)
                if opt ~= nil then applied = ctx.applyPrep(ctx.oldOnesID, opt.PrepOptionType, -1, -1) end
            end
        end

        if applied then
            actionsTaken = actionsTaken + 1
        else
            break
        end
    end

    if actionsTaken > 0 then
        Log("AI Boss (" .. style .. ") took " .. actionsTaken .. " action(s); Whispers left=" .. tostring(ctx.getWhispers()))
    end
    return actionsTaken
end

return M
