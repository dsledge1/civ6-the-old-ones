-- =====================================================================================
-- The Old Ones - Data-Driven Omens Engine (Gameplay context; lockstep MP-safe).
-- Runs on every machine via OldOnes_Gameplay.lua. Never uses math.random, os.time, or pairs().
-- Records chosen omens in synced Game properties so UI scripts only READ and render
-- (2D edge-vignette overlay, banner notification, and Wwise 2015.1.9 UI.PlaySound hook).
-- =====================================================================================

OldOnes_Omens = OldOnes_Omens or {}
local M = OldOnes_Omens

local P_OMEN_LEVEL      = "OO_OMEN_LEVEL"
local P_OMEN_MAX_TIER   = "OO_OMEN_MAX_TIER"
local P_OMEN_LAST_TURN  = "OO_OMEN_LAST_TURN"
local P_OMEN_LAST_TYPE  = "OO_OMEN_LAST_TYPE"
local P_OMEN_LAST_TIER  = "OO_OMEN_LAST_TIER"
local P_OMEN_LAST_CIV   = "OO_OMEN_LAST_CIV"
local P_OMEN_LAST_X     = "OO_OMEN_LAST_X"
local P_OMEN_LAST_Y     = "OO_OMEN_LAST_Y"
local P_OMEN_COUNT      = "OO_OMEN_COUNT"
local P_OMEN_FINALE     = "OO_OMEN_FINALE_FIRED"
local P_OMEN_LOG        = "OO_OMEN_LOG"

local function GNum(k) return Game.GetProperty(k) or 0 end
local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function Log(...)
    print("[OldOnes:Omens]", "T" .. tostring(Game.GetCurrentGameTurn()), ...)
end

-- Deterministic 0..100 intensity score from synced state.
-- ctx fields: turn, awakenTurn, dread, dreadTarget, avgSway, sitesCount, siteCap, avgMadness, exposure, pack
function M.ComputeOmenLevel(ctx)
    local pack = ctx.pack
    local timeFrac    = Clamp(ctx.turn / math.max(1, ctx.awakenTurn), 0, 1)
    local dreadFrac   = Clamp(ctx.dread / math.max(1, ctx.dreadTarget), 0, 1)
    local swayFrac    = Clamp((ctx.avgSway or 0) / 100, 0, 1)
    local siteFrac    = Clamp((ctx.sitesCount or 0) / math.max(1, ctx.siteCap or 1), 0, 1)
    local madnessFrac = Clamp((ctx.avgMadness or 0) / 100, 0, 1)
    local expBonus    = Clamp((ctx.exposure or 0) / 100, 0, 1) * (pack.OmenExposureBonus or 10)

    local wSum = (pack.OmenWeightTime or 35) + (pack.OmenWeightDread or 20) +
                 (pack.OmenWeightSway or 15) + (pack.OmenWeightSites or 15) +
                 (pack.OmenWeightMadness or 15)
    if wSum <= 0 then wSum = 100 end

    local base = (
        timeFrac    * (pack.OmenWeightTime or 35) +
        dreadFrac   * (pack.OmenWeightDread or 20) +
        swayFrac    * (pack.OmenWeightSway or 15) +
        siteFrac    * (pack.OmenWeightSites or 15) +
        madnessFrac * (pack.OmenWeightMadness or 15)
    ) * (100 / wSum)

    return Clamp(math.floor(base + expBonus + 0.5), 0, 100)
end

-- Monotonic tier lookup: once the world reaches a tier, it does not regress.
function M.GetTierRow(lorePackType, level)
    local matched = nil
    local maxTier = GNum(P_OMEN_MAX_TIER)
    if maxTier < 1 then maxTier = 1 end

    for row in GameInfo.OldOnes_OmenTiers() do
        if row.LorePackType == lorePackType then
            if level >= row.MinLevel and level <= row.MaxLevel then
                matched = row
            end
        end
    end

    local desiredTier = (matched ~= nil) and matched.Tier or 1
    if desiredTier > maxTier then
        maxTier = desiredTier
        Game.SetProperty(P_OMEN_MAX_TIER, maxTier)
    end

    for row in GameInfo.OldOnes_OmenTiers() do
        if row.LorePackType == lorePackType and row.Tier == maxTier then
            return row
        end
    end
    return matched
end

local function HasExpansion2()
    -- Presence of RandomEvents table indicates Gathering Storm is active.
    return GameInfo.RandomEvents ~= nil
end

local function ResolveOmenFallback(omenRow)
    if omenRow == nil then return nil end
    if omenRow.RequiresExpansion == "EXPANSION2" and not HasExpansion2() then
        if omenRow.FallbackOmenType ~= nil and GameInfo.OldOnes_Omens[omenRow.FallbackOmenType] ~= nil then
            return GameInfo.OldOnes_Omens[omenRow.FallbackOmenType]
        end
    end
    return omenRow
end

local function CollectTargetCities(oldOnesID, maxSlots)
    local cities = {}
    for i = 0, maxSlots - 1 do
        local p = Players[i]
        if i ~= oldOnesID and p ~= nil and p:IsAlive() and p:IsMajor() then
            for _, city in p:GetCities():Members() do
                table.insert(cities, { owner = i, city = city, x = city:GetX(), y = city:GetY() })
            end
        end
    end
    return cities
end

local function CollectVolcanoPlots()
    local plots = {}
    if Map == nil or Map.GetPlotCount == nil then return plots end
    local volcanoFeat = GameInfo.Features and GameInfo.Features["FEATURE_VOLCANO"]
    if volcanoFeat == nil then return plots end
    for idx = 0, Map.GetPlotCount() - 1 do
        local plot = Map.GetPlotByIndex(idx)
        if plot ~= nil and plot:GetFeatureType() == volcanoFeat.Index then
            table.insert(plots, plot)
        end
    end
    return plots
end

local function ApplyOmenEffect(omenRow, targetEntry, ctx)
    local et = omenRow.EffectType or "NONE"
    local tx = targetEntry and targetEntry.x or -1
    local ty = targetEntry and targetEntry.y or -1

    -- Madness bump (ties Omens into The Dreaming win path)
    if (omenRow.MadnessDelta or 0) > 0 and ctx.addMadness ~= nil then
        if targetEntry ~= nil then
            ctx.addMadness(targetEntry.owner, targetEntry.city:GetID(), omenRow.MadnessDelta, "omen:" .. omenRow.OmenType)
        end
    end

    if et == "NONE" or et == "MADNESS_SURGE" then
        return
    elseif et == "EXPOSURE_WHISPER" then
        if ctx.addExposure ~= nil then
            ctx.addExposure(omenRow.EffectMagnitude or 3, "omen:" .. omenRow.OmenType)
        end
    elseif et == "RIFT_SURGE" then
        if ctx.addClimatePressure ~= nil then
            ctx.addClimatePressure(omenRow.EffectMagnitude or 10, "omen:" .. omenRow.OmenType)
        end
    elseif et == "COAST_YIELD_DIP" then
        -- Tracked as a lightweight synced counter; full tile modifier attachment is TO VERIFY in-game.
        Game.SetProperty("OO_COAST_DIP_COUNT", GNum("OO_COAST_DIP_COUNT") + (omenRow.EffectMagnitude or 1))
        Log("Coastal yield dip omen applied at", tx, ty)
    elseif et == "SCRIPT_QUAKE" then
        -- Civ VI has no native earthquake disaster; optionally pillages 1-2 improvements near target city.
        -- TO VERIFY: ImprovementBuilder.SetImprovementPillaged(plot, true) in Gameplay context.
        if tx >= 0 and ty >= 0 and ImprovementBuilder ~= nil and ImprovementBuilder.SetImprovementPillaged ~= nil then
            local plot = Map.GetPlot(tx, ty)
            if plot ~= nil then
                pcall(function() ImprovementBuilder.SetImprovementPillaged(plot, true) end)
            end
        end
        Log("Scripted earthquake omen at", tx, ty, "mag=" .. tostring(omenRow.EffectMagnitude))
    elseif et == "GS_DISASTER" then
        if HasExpansion2() and omenRow.EffectArg ~= nil and GameInfo.RandomEvents[omenRow.EffectArg] ~= nil then
            local ev = GameInfo.RandomEvents[omenRow.EffectArg]
            if tx >= 0 and ty >= 0 and GameRandomEvents ~= nil and GameRandomEvents.ApplyEvent ~= nil then
                -- TO VERIFY: GameRandomEvents.ApplyEvent argument table in Gathering Storm.
                local ok, err = pcall(function()
                    GameRandomEvents.ApplyEvent({ EventType = ev.Index, X = tx, Y = ty })
                end)
                Log("GS_DISASTER", omenRow.EffectArg, tx, ty, "ok=" .. tostring(ok), tostring(err))
            end
        end
    elseif et == "GS_ALL_VOLCANOES" then
        local volcanoes = CollectVolcanoPlots()
        local ev = HasExpansion2() and omenRow.EffectArg ~= nil and GameInfo.RandomEvents[omenRow.EffectArg] or nil
        if ev ~= nil and GameRandomEvents ~= nil and GameRandomEvents.ApplyEvent ~= nil then
            local cap = math.min(#volcanoes, math.max(1, omenRow.EffectMagnitude or 4))
            for k = 1, cap do
                local vp = volcanoes[k]
                -- TO VERIFY: simultaneous multi-volcano ApplyEvent calls on the same turn.
                pcall(function()
                    GameRandomEvents.ApplyEvent({ EventType = ev.Index, X = vp:GetX(), Y = vp:GetY() })
                end)
            end
            Log("GS_ALL_VOLCANOES erupted", cap, "of", #volcanoes, "volcanoes")
        else
            Log("GS_ALL_VOLCANOES fallback (no GS/volcanoes): logged global tremor")
        end
    end
end

local function RecordOmen(turn, omenRow, targetEntry)
    local count = GNum(P_OMEN_COUNT) + 1
    local owner = targetEntry and targetEntry.owner or -1
    local tx = targetEntry and targetEntry.x or -1
    local ty = targetEntry and targetEntry.y or -1

    Game.SetProperty(P_OMEN_LAST_TURN, turn)
    Game.SetProperty(P_OMEN_LAST_TYPE, omenRow.OmenType)
    Game.SetProperty(P_OMEN_LAST_TIER, omenRow.Tier)
    Game.SetProperty(P_OMEN_LAST_CIV,  owner)
    Game.SetProperty(P_OMEN_LAST_X,    tx)
    Game.SetProperty(P_OMEN_LAST_Y,    ty)
    Game.SetProperty(P_OMEN_COUNT,     count)

    -- Compact synced ring log (last 8 omens) for UI history and MP sync verification.
    local prev = Game.GetProperty(P_OMEN_LOG) or ""
    local entry = tostring(turn) .. ":" .. omenRow.OmenType .. ":" .. tostring(owner)
    if prev ~= "" then
        local entries = {}
        for tok in string.gmatch(prev, "[^;]+") do table.insert(entries, tok) end
        table.insert(entries, entry)
        while #entries > 8 do table.remove(entries, 1) end
        Game.SetProperty(P_OMEN_LOG, table.concat(entries, ";"))
    else
        Game.SetProperty(P_OMEN_LOG, entry)
    end

    Log("OMEN #" .. count .. " [T" .. omenRow.Tier .. "] " .. omenRow.OmenType ..
        " targetCiv=" .. tostring(owner) .. " (" .. tostring(tx) .. "," .. tostring(ty) .. ")")
end

local function SelectWeightedOmen(lorePackType, tier, lastType)
    local pool = {}
    local totalWeight = 0
    for row in GameInfo.OldOnes_Omens() do
        if row.LorePackType == lorePackType and row.Tier == tier and (row.IsFinale or 0) == 0 then
            local w = row.Weight or 10
            if row.OmenType == lastType and w > 1 then w = math.max(1, math.floor(w / 4)) end
            table.insert(pool, { row = row, weight = w })
            totalWeight = totalWeight + w
        end
    end
    if #pool == 0 or totalWeight <= 0 then return nil end
    local roll = Game.GetRandNum(totalWeight, "OldOnes omen select")
    local acc = 0
    for i = 1, #pool do
        acc = acc + pool[i].weight
        if roll < acc then return ResolveOmenFallback(pool[i].row) end
    end
    return ResolveOmenFallback(pool[#pool].row)
end

local function FindFinaleOmen(lorePackType)
    for row in GameInfo.OldOnes_Omens() do
        if row.LorePackType == lorePackType and (row.IsFinale or 0) == 1 then
            return ResolveOmenFallback(row)
        end
    end
    return nil
end

-- Main per-turn entry point called from OldOnes_Gameplay.lua (pre-awakening only).
function M.TickOmens(ctx)
    local pack = ctx.pack
    local level = M.ComputeOmenLevel(ctx)
    Game.SetProperty(P_OMEN_LEVEL, level)

    local tierRow = M.GetTierRow(pack.LorePackType, level)
    if tierRow == nil then return nil end

    local turn = ctx.turn
    local lastTurn = GNum(P_OMEN_LAST_TURN)
    local cadence = ctx.scaleTurns(tierRow.CadenceTurns or 10)
    local cities = CollectTargetCities(ctx.oldOnesID, ctx.maxSlots or 63)

    -- Scripted pre-awakening finale omen (fires once, ~2 scaled turns before Awakening).
    local finaleLead = math.max(1, ctx.scaleTurns(2))
    if GNum(P_OMEN_FINALE) == 0 and turn >= (ctx.awakenTurn - finaleLead) then
        local finale = FindFinaleOmen(pack.LorePackType)
        if finale ~= nil then
            Game.SetProperty(P_OMEN_FINALE, 1)
            local target = (#cities > 0) and cities[Game.GetRandNum(#cities, "OldOnes finale target") + 1] or nil
            ApplyOmenEffect(finale, target, ctx)
            RecordOmen(turn, finale, target)
            return finale
        end
    end

    -- Cadence check: wait at least cadence turns since last omen (first omen after turn >= cadence/2).
    if lastTurn == 0 then
        if turn < math.max(2, math.floor(cadence / 2)) then return nil end
    elseif (turn - lastTurn) < cadence then
        return nil
    end

    local lastType = Game.GetProperty(P_OMEN_LAST_TYPE) or ""
    local chosen = SelectWeightedOmen(pack.LorePackType, tierRow.Tier, lastType)
    if chosen == nil then return nil end

    local target = (#cities > 0) and cities[Game.GetRandNum(#cities, "OldOnes omen target") + 1] or nil
    ApplyOmenEffect(chosen, target, ctx)
    RecordOmen(turn, chosen, target)
    return chosen
end

return M
