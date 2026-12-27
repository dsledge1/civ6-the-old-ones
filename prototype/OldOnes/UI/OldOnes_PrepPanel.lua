-- =====================================================================================
-- The Old Ones v0.7 - Tabbed Preparation Dashboard (Actions + Live Network & Sway),
-- Instant Action Feedback Toast, Dismissible Omen Banner & Audio Hooks.
-- Runs ONLY on the local machine; NEVER mutates game state directly.
-- Every button sends UI.RequestPlayerOperation(..., PlayerOperations.EXECUTE_SCRIPT, ...).
-- =====================================================================================

include("InstanceManager")

local OO_CIV = "CIVILIZATION_OLDONES"
local DEBUG_PING_FOR_EVERYONE = false
local METER_MAX_W = 292

local TIER_OVERLAYS = {
    [1] = "OldOnes_Overlay_T1_Whispers.dds",
    [2] = "OldOnes_Overlay_T2_Portents.dds",
    [3] = "OldOnes_Overlay_T3_Ruptures.dds",
    [4] = "OldOnes_Overlay_T4_Rising.dds",
}

local PACK_PORTRAITS = {
    LORE_PACK_CTHULHU      = "OldOnes_Loading_Cthulhu.dds",
    LORE_PACK_NYARLATHOTEP = "OldOnes_Loading_Nyarlathotep.dds",
    LORE_PACK_HASTUR       = "OldOnes_Loading_Hastur.dds",
    LORE_PACK_YOG_SOTHOTH  = "OldOnes_Loading_YogSothoth.dds",
}

local m_OptionIM = InstanceManager:new("OptionInstance", "Button", Controls.OptionStack)
local m_PanelExpanded = true
local m_ActiveTab = "ACTIONS"
local m_NextPriestPromo = nil
local m_AltPriestPromo = nil -- "ACTIONS" or "NETWORK"
local m_LastRenderedOmenCount = 0
local m_DismissedOmenCount = 0
local m_OmenBannerTurn = -1
local m_LastAwakenBannerTurn = 0

local function LocalID() return Game.GetLocalPlayer() end

local function FindOldOnesID()
    for i = 0, 62 do
        local cfg = PlayerConfigurations[i]
        if cfg ~= nil and cfg:GetCivilizationTypeName() == OO_CIV then return i end
    end
    return -1
end

local function IsLocalOldOnes()
    local id = LocalID()
    if id < 0 then return false end
    local cfg = PlayerConfigurations[id]
    return cfg ~= nil and cfg:GetCivilizationTypeName() == OO_CIV
end

local function PlaySoundSafe(eventName)
    if eventName == nil or eventName == "" then return end
    if UI ~= nil and UI.PlaySound ~= nil then
        pcall(function() UI.PlaySound(eventName) end)
    end
end

local function SelectedPlotCoords()
    local unit = UI.GetHeadSelectedUnit()
    if unit ~= nil then return unit:GetX(), unit:GetY() end
    local city = UI.GetHeadSelectedCity()
    if city ~= nil then return city:GetX(), city:GetY() end
    return -1, -1
end

-- Civ VI EXECUTE_SCRIPT only needs params.OnStart + custom keys (no mod-name key).
local function SendScriptOp(onStart, extra)
    local params = { OnStart = onStart }
    if extra ~= nil then
        for i = 1, #extra do params[extra[i].k] = extra[i].v end
    end
    UI.RequestPlayerOperation(LocalID(), PlayerOperations.EXECUTE_SCRIPT, params)
end

local function ApplyTabVisibility(isOldOnes)
    if Controls.TabRow then Controls.TabRow:SetHide(false) end
    if Controls.TabNetworkBtn then Controls.TabNetworkBtn:SetHide(not isOldOnes) end
    if not isOldOnes and m_ActiveTab == "NETWORK" then m_ActiveTab = "ACTIONS" end
    local showActions = (m_ActiveTab == "ACTIONS")
    local showNetwork = isOldOnes and (m_ActiveTab == "NETWORK")
    local showChronicle = (m_ActiveTab == "CHRONICLE")
    if Controls.ActionsTab then Controls.ActionsTab:SetHide(not showActions) end
    if Controls.ActionsScroll then Controls.ActionsScroll:SetHide(not showActions) end
    if Controls.NetworkTab then Controls.NetworkTab:SetHide(not showNetwork) end
    if Controls.ChronicleTab then Controls.ChronicleTab:SetHide(not showChronicle) end
    if Controls.TabActionsBtn then Controls.TabActionsBtn:SetText(showActions and "[Actions]" or "Actions") end
    if Controls.TabNetworkBtn then Controls.TabNetworkBtn:SetText(showNetwork and "[Network]" or "Network") end
    if Controls.TabChronicleBtn then Controls.TabChronicleBtn:SetText(showChronicle and "[Chronicle]" or "Chronicle") end
end

local function OnTabActionsClicked()
    m_ActiveTab = "ACTIONS"
    ApplyTabVisibility(IsLocalOldOnes())
end

local function OnTabNetworkClicked()
    m_ActiveTab = "NETWORK"
    ApplyTabVisibility(IsLocalOldOnes())
end

local function OnTabChronicleClicked()
    m_ActiveTab = "CHRONICLE"
    ApplyTabVisibility(IsLocalOldOnes())
end

local function OnTogglePanelClicked()
    m_PanelExpanded = not m_PanelExpanded
    if Controls.Root then Controls.Root:SetHide(not m_PanelExpanded) end
    if Controls.OldOnesToggleBtn then
        Controls.OldOnesToggleBtn:SetText(m_PanelExpanded and "Hide Old Ones" or "Old Ones Panel")
    end
end

local function OnDismissOmenClicked()
    m_DismissedOmenCount = Game.GetProperty("OO_OMEN_COUNT") or m_LastRenderedOmenCount
    m_OmenBannerTurn = -1
    if Controls.OmenBanner then Controls.OmenBanner:SetHide(true) end
end

local function OnOptionClicked(optionType, kind)
    if kind == "INFILTRATE" or kind == "LEADER_DREAM" then
        PlaySoundSafe("Play_OldOnes_Action_Infiltrate")
    elseif kind == "OPEN_RIFT" then
        PlaySoundSafe("Play_OldOnes_Action_Rift")
    elseif kind == "DREAD" or kind == "DREAM_WEAVE" then
        PlaySoundSafe("Play_OldOnes_Action_Ritual")
    end
    local x, y = SelectedPlotCoords()
    SendScriptOp("OldOnes_DoPrep", {
        { k = "OptionType", v = optionType },
        { k = "X", v = x },
        { k = "Y", v = y },
    })
end

local function OnInvestigateClicked()
    local city = UI.GetHeadSelectedCity()
    if city == nil then return end
    PlaySoundSafe("Play_OldOnes_Action_Infiltrate")
    SendScriptOp("OldOnes_Investigate", { { k = "X", v = city:GetX() }, { k = "Y", v = city:GetY() } })
end

local function OnSanityPurgeClicked()
    local city = UI.GetHeadSelectedCity()
    if city == nil then return end
    PlaySoundSafe("Play_OldOnes_Action_Ritual")
    SendScriptOp("OldOnes_SanityPurge", { { k = "X", v = city:GetX() }, { k = "Y", v = city:GetY() } })
end

local function ParseRiftCoords()
    local out = {}
    local s = tostring(Game.GetProperty("OO_RIFT_COORDS") or "")
    for xs, ys in string.gmatch(s, "%((%-?%d+),(%-?%d+)%)") do
        table.insert(out, { x = tonumber(xs), y = tonumber(ys) })
    end
    return out
end

-- Seal targets the selected tile if it is a rift; otherwise the nearest published rift within
-- 2 tiles of the selected unit/city (gameplay still enforces the distance check).
local function OnSealRiftClicked()
    local x, y = SelectedPlotCoords()
    if x < 0 or y < 0 then return end
    local rifts = ParseRiftCoords()
    local tx, ty = x, y
    local onRift = false
    for _, r in ipairs(rifts) do if r.x == x and r.y == y then onRift = true; break end end
    if not onRift then
        local best, bestD = nil, 3
        for _, r in ipairs(rifts) do
            local d = Map.GetPlotDistance(x, y, r.x, r.y)
            if d < bestD then best, bestD = r, d end
        end
        if best ~= nil then tx, ty = best.x, best.y end
    end
    PlaySoundSafe("Play_OldOnes_Action_Rift")
    SendScriptOp("OldOnes_SealRift", { { k = "X", v = tx }, { k = "Y", v = ty } })
end

local function OnCleanseWonderClicked()
    SendScriptOp("OldOnes_CleanseWonder", nil)
end

local function UnitTypeName(u)
    if u == nil or u.GetType == nil or GameInfo == nil or GameInfo.Units == nil then return "" end
    local row = GameInfo.Units[u:GetType()]
    return (row ~= nil and tostring(row.UnitType or "")) or ""
end

local function IsEnthrallActor(u)
    local t = UnitTypeName(u)
    return t == "UNIT_OLDONES_DEEP_ONE" or t == "UNIT_OLDONES_CULTIST"
end

local function OnEnthrallMortalClicked()
    local u = UI.GetHeadSelectedUnit and UI.GetHeadSelectedUnit() or nil
    local uid, x, y = -1, -1, -1
    if u ~= nil then
        uid = (u.GetID ~= nil and u:GetID()) or -1
        x, y = u:GetX(), u:GetY()
        -- N6: if the selected unit is stacked with an owned Deep One or Cultist, send that actor instead.
        if not IsEnthrallActor(u) then
            local me = LocalID()
            local plot = Map.GetPlot(x, y)
            local stacked = nil
            if plot ~= nil and Units ~= nil and Units.GetUnitsInPlot ~= nil then
                local okS, list = pcall(function() return Units.GetUnitsInPlot(plot) end)
                if okS and list ~= nil then stacked = list end
            end
            if stacked ~= nil then
                for _, su in ipairs(stacked) do
                    if su ~= nil and su.GetOwner ~= nil and su:GetOwner() == me and IsEnthrallActor(su) then
                        uid = (su.GetID ~= nil and su:GetID()) or uid
                        break
                    end
                end
            end
        end
    end
    PlaySoundSafe("Play_OldOnes_Action_Infiltrate")
    SendScriptOp("OldOnes_EnthrallMortal", { { k = "UnitID", v = uid }, { k = "X", v = x }, { k = "Y", v = y } })
end

local function OnBoonClicked(which)
    local tier = tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0) or 0
    if tier < 2 or tier > 4 then return end
    local picks = {
        [2] = { "TIDAL_VEIL", "ABYSSAL_HUNGER" },
        [3] = { "SUNKEN_CHORUS", "RIFT_RESONANCE" },
        [4] = { "DREAD_SOVEREIGN", "MADDENING_FOG" },
    }
    local boon = picks[tier][which]
    PlaySoundSafe("Play_OldOnes_Action_Ritual")
    SendScriptOp("OldOnes_ChooseBoon", { { k = "Tier", v = tier }, { k = "Boon", v = boon } })
end

local function OnDirectiveClicked(key)
    PlaySoundSafe("Play_OldOnes_Action_Ritual")
    SendScriptOp("OldOnes_ActivateDirective", { { k = "Directive", v = key } })
end

local function OnChannelCounterRitualClicked()
    PlaySoundSafe("Play_OldOnes_Action_Ritual")
    SendScriptOp("OldOnes_ChannelCounterRitual", nil)
end

local function ResponseWindowText()
    local left = tonumber(Game.GetProperty("OO_RESPONSE_WINDOW_LEFT") or 0) or 0
    if left <= 0 then return "" end
    return "Crisis Response Window: " .. tostring(left) .. " turns remaining"
end

local function LocalDefenderMsg()
    local id = LocalID()
    local msg = tostring(Game.GetProperty("OO_DEFENDER_MSG_" .. tostring(id)) or "")
    local t = tonumber(Game.GetProperty("OO_DEFENDER_MSG_TURN_" .. tostring(id)) or -99) or -99
    if msg == "" or (Game.GetCurrentGameTurn() - t) > 2 then return "" end
    return msg
end

local function IsValidActiveCrisis(v)
    if v == nil then return false end
    local s = tostring(v)
    return s ~= "" and s ~= "0" and s ~= "NONE" and s ~= "nil"
end

local m_SyncedMapPins = {} -- key "x,y" -> { kind = "SITE"|"RIFT", pinID = id }

local function SplitCSVInts(str)
    local out = {}
    if type(str) ~= "string" or str == "" then return out end
    for token in str:gmatch("[^;,]+") do
        local n = tonumber(token)
        if n ~= nil then table.insert(out, n) end
    end
    return out
end

local function IsModMapPinName(name)
    local s = tostring(name or "")
    return s == "Emergence Site" or s == "Abyssal Rift" or s == "[OO] Emergence Site" or s == "[OO] Abyssal Rift"
end

local function PinCoords(pin)
    if pin == nil then return nil, nil end
    local okX, x = pcall(function() return pin.GetHexX and pin:GetHexX() or (pin.GetX and pin:GetX()) end)
    local okY, y = pcall(function() return pin.GetHexY and pin:GetHexY() or (pin.GetY and pin:GetY()) end)
    if okX and okY and type(x) == "number" and type(y) == "number" then return x, y end
    return nil, nil
end

local function SyncSiteAndRiftMapPins(localPlayer)
    if type(localPlayer) ~= "number" or localPlayer < 0 then return end
    if PlayerConfigurations == nil or Map == nil or Map.GetPlotByIndex == nil then return end
    local pPlayerCfg = PlayerConfigurations[localPlayer]
    if pPlayerCfg == nil or pPlayerCfg.GetMapPin == nil then return end

    local desired = {} -- key "x,y" -> { x=x, y=y, kind="SITE"|"RIFT", name=..., icon=... }
    local sites = SplitCSVInts(tostring(Game.GetProperty("OO_SITES") or ""))
    for i = 1, #sites do
        local pl = Map.GetPlotByIndex(sites[i])
        if pl ~= nil then
            local x, y = pl:GetX(), pl:GetY()
            desired[x .. "," .. y] = { x = x, y = y, kind = "SITE", name = "Emergence Site", icon = "ICON_MAP_PIN_STRENGTH" }
        end
    end
    local rifts = SplitCSVInts(tostring(Game.GetProperty("OO_RIFTS") or ""))
    for i = 1, #rifts do
        local pl = Map.GetPlotByIndex(rifts[i])
        if pl ~= nil then
            local x, y = pl:GetX(), pl:GetY()
            desired[x .. "," .. y] = { x = x, y = y, kind = "RIFT", name = "Abyssal Rift", icon = "ICON_MAP_PIN_WARNING" }
        end
    end

    local changed = false
    local existingByKey = {}
    -- Scan existing pins (handles save/load stale mod pins & protects user-owned custom pins)
    if pPlayerCfg.GetMapPins ~= nil then
        local okAll, allPins = pcall(function() return pPlayerCfg:GetMapPins() end)
        if okAll and type(allPins) == "table" then
            for _, pin in pairs(allPins) do
                local px, py = PinCoords(pin)
                if px ~= nil and py ~= nil then
                    local k = px .. "," .. py
                    local pName = (pin.GetName ~= nil) and tostring(pin:GetName() or "") or ""
                    local pId = (pin.GetID ~= nil) and pin:GetID() or nil
                    existingByKey[k] = { pin = pin, name = pName, id = pId }
                    -- Clean up stale mod-owned pins across save/load
                    if IsModMapPinName(pName) and desired[k] == nil and pId ~= nil and pPlayerCfg.DeleteMapPin ~= nil then
                        pcall(function() pPlayerCfg:DeleteMapPin(pId) end)
                        m_SyncedMapPins[k] = nil
                        existingByKey[k] = nil
                        changed = true
                    end
                end
            end
        end
    end

    -- Remove tracked mod pins for sealed rifts or cleared sites
    for k, prev in pairs(m_SyncedMapPins) do
        if desired[k] == nil then
            if prev.pinID ~= nil and pPlayerCfg.DeleteMapPin ~= nil then
                pcall(function() pPlayerCfg:DeleteMapPin(prev.pinID) end)
                changed = true
            end
            m_SyncedMapPins[k] = nil
        end
    end

    -- Create or update private mod pins (fail closed if SetVisibility(localPlayer) is unavailable)
    for k, info in pairs(desired) do
        local ex = existingByKey[k]
        if ex ~= nil and ex.name ~= "" and not IsModMapPinName(ex.name) then
            -- Never overwrite a player's own custom map pin on the same hex
            m_SyncedMapPins[k] = nil
        else
            local prev = m_SyncedMapPins[k]
            if prev == nil or prev.kind ~= info.kind then
                pcall(function()
                    local pPin = pPlayerCfg:GetMapPin(info.x, info.y)
                    if pPin ~= nil then
                        local curName = (pPin.GetName ~= nil) and tostring(pPin:GetName() or "") or ""
                        if curName ~= "" and not IsModMapPinName(curName) then
                            return
                        end
                        local pid = (pPin.GetID ~= nil) and pPin:GetID() or nil
                        -- Private visibility in Civ VI is the owner's player ID (>= 0); fail closed!
                        if type(pPin.SetVisibility) ~= "function" then
                            if pid ~= nil and pPlayerCfg.DeleteMapPin ~= nil then
                                pcall(function() pPlayerCfg:DeleteMapPin(pid) end)
                            end
                            return
                        end
                        local okVis = pcall(function() pPin:SetVisibility(localPlayer) end)
                        if not okVis then
                            if pid ~= nil and pPlayerCfg.DeleteMapPin ~= nil then
                                pcall(function() pPlayerCfg:DeleteMapPin(pid) end)
                            end
                            return
                        end
                        if pPin.SetName ~= nil then pPin:SetName(info.name) end
                        if pPin.SetIconName ~= nil then pPin:SetIconName(info.icon) end
                        m_SyncedMapPins[k] = { kind = info.kind, pinID = pid }
                        changed = true
                    end
                end)
            end
        end
    end
    if changed and Network ~= nil and Network.BroadcastPlayerInfo ~= nil then
        pcall(function() Network.BroadcastPlayerInfo() end)
    end
end

local function OnCrisisChoice(choice)
    local activeCrisis = Game.GetProperty("OO_ACTIVE_CRISIS")
    if not IsValidActiveCrisis(activeCrisis) then return end
    SendScriptOp("OldOnes_ResolveCrisis", {
        { k = "CrisisType", v = tostring(activeCrisis) },
        { k = "Choice", v = choice },
    })
end

local function OnPingClicked()
    SendScriptOp("OldOnes_Ping", { { k = "Nonce", v = tostring(Game.GetCurrentGameTurn()) } })
end

local function SetBarPct(ctrl, pct)
    local clamped = math.max(0, math.min(100, pct or 0))
    local w = math.max(2, math.floor(METER_MAX_W * clamped / 100))
    pcall(function() ctrl:SetSizeX(w) end)
end

local function RefreshOmenPresentation()
    local curTurn = Game.GetCurrentGameTurn()
    local omenCount = Game.GetProperty("OO_OMEN_COUNT") or 0
    local omenType = Game.GetProperty("OO_OMEN_LAST_TYPE")
    local omenTier = Game.GetProperty("OO_OMEN_LAST_TIER") or 1
    local awakenBannerTurn = Game.GetProperty("OO_AWAKEN_BANNER_TURN") or 0

    if m_OmenBannerTurn >= 0 and curTurn > m_OmenBannerTurn then
        m_OmenBannerTurn = -1
        if Controls.OmenBanner then Controls.OmenBanner:SetHide(true) end
    end

    if awakenBannerTurn > 0 and awakenBannerTurn ~= m_LastAwakenBannerTurn then
        m_LastAwakenBannerTurn = awakenBannerTurn
        m_OmenBannerTurn = curTurn
        PlaySoundSafe("Play_OldOnes_Awakening_Horn")
        pcall(function() Controls.OmenVignette:SetTexture(TIER_OVERLAYS[4]) end)
        Controls.OmenVignette:SetHide(false)
        local bTex = tostring(Game.GetProperty("OO_AWAKEN_BANNER_DDS") or "OldOnes_Awakening_Banner.dds")
        pcall(function() Controls.AwakeningBannerArt:SetTexture(bTex) end)
        Controls.AwakeningBannerArt:SetHide(false)
        Controls.OmenBannerTitle:SetText(Locale.Lookup("LOC_OLDONES_AWAKEN_BANNER_TITLE"))
        Controls.OmenBannerBody:SetText(Locale.Lookup("LOC_OLDONES_AWAKEN_BANNER_BODY"))
        Controls.OmenBanner:SetHide(false)
        return
    end

    if omenCount > m_LastRenderedOmenCount and omenCount > m_DismissedOmenCount and omenType ~= nil and GameInfo.OldOnes_Omens ~= nil then
        m_LastRenderedOmenCount = omenCount
        m_OmenBannerTurn = curTurn
        local row = GameInfo.OldOnes_Omens[omenType]
        if row ~= nil then
            Controls.AwakeningBannerArt:SetHide(true)
            Controls.OmenBannerTitle:SetText(Locale.Lookup(row.Name))
            Controls.OmenBannerBody:SetText(Locale.Lookup(row.Description))
            Controls.OmenBanner:SetHide(false)
            local tex = TIER_OVERLAYS[omenTier] or TIER_OVERLAYS[1]
            pcall(function() Controls.OmenVignette:SetTexture(tex) end)
            Controls.OmenVignette:SetHide(row.OverlayPreset == "NONE")
            PlaySoundSafe(row.SoundEvent)
        end
    end
end

-- Auto-close intrusive first-contact Diplomacy popups for the hidden Old Ones player pre-Awakening.
local function OnDiplomacyStatementSuppress(fromPlayer, toPlayer, kVariants)
    local me = LocalID()
    if not IsLocalOldOnes() then return end
    if fromPlayer ~= me and toPlayer ~= me then return end
    if (Game.GetProperty("OO_AWAKENED") or 0) == 1 then return end
    if kVariants ~= nil and kVariants.SessionID ~= nil and DiplomacyManager ~= nil and DiplomacyManager.CloseSession ~= nil then
        pcall(function() DiplomacyManager.CloseSession(kVariants.SessionID) end)
    end
end

local function NextTierPreviewText(level)
    if level < 25 then return "Tier I -> II at 25%" end
    if level < 50 then return "Tier II -> III at 50%" end
    if level < 75 then return "Tier III -> IV at 75%" end
    return "Tier IV - Climax Imminent"
end

local function Refresh()
    if ContextPtr ~= nil then ContextPtr:SetHide(false) end
    RefreshOmenPresentation()

    local show = IsLocalOldOnes()
    local ooID = FindOldOnesID()
    local awakened = (Game.GetProperty("OO_AWAKENED") or 0) == 1
    local showCounterplay = (not show) and ooID >= 0
    local activePack = Game.GetProperty("OO_ACTIVE_PACK") or "LORE_PACK_CTHULHU"
    local canShow = show or DEBUG_PING_FOR_EVERYONE or showCounterplay

    if Controls.OldOnesToggleBtn then
        Controls.OldOnesToggleBtn:SetHide(not canShow)
        Controls.OldOnesToggleBtn:SetText(m_PanelExpanded and "Hide Old Ones" or "Old Ones Panel")
    end
    Controls.Root:SetHide(not (m_PanelExpanded and canShow))
    ApplyTabVisibility(show)

    Controls.OptionStack:SetHide(not show)
    if Controls.EnthrallMortalButton then Controls.EnthrallMortalButton:SetHide(not (show and (tonumber(Game.GetProperty("OO_BANISHED") or 0) or 0) == 0)) end
    local banishedNow = (tonumber(Game.GetProperty("OO_BANISHED") or 0) or 0) == 1
    local showDir = showCounterplay and not banishedNow
    if Controls.DirectiveCurfewButton then Controls.DirectiveCurfewButton:SetHide(not showDir) end
    if Controls.DirectiveLighthouseButton then Controls.DirectiveLighthouseButton:SetHide(not showDir) end
    if Controls.DirectiveWardButton then Controls.DirectiveWardButton:SetHide(not showDir) end
    if Controls.DirectiveStatusLabel then
        local bits = {}
        local curfew = tonumber(Game.GetProperty("OO_DIR_CURFEW_TURNS") or 0) or 0
        local light = tonumber(Game.GetProperty("OO_DIR_LIGHTHOUSE_TURNS") or 0) or 0
        local ward = tonumber(Game.GetProperty("OO_DIR_WARD_TURNS") or 0) or 0
        if curfew > 0 then table.insert(bits, "Martial Curfew " .. tostring(curfew) .. "t") end
        if light > 0 then table.insert(bits, "Arcane Lighthouse " .. tostring(light) .. "t") end
        if ward > 0 then table.insert(bits, "Sacred Ward " .. tostring(ward) .. "t") end
        local status = (#bits > 0) and ("Directives: " .. table.concat(bits, ", ")) or ""
        local last = tostring(Game.GetProperty("OO_DIRECTIVE_LAST") or "")
        local lastNames = { MARTIAL_CURFEW = "Martial Curfew", ARCANE_LIGHTHOUSE = "Arcane Lighthouse", SACRED_WARD = "Sacred Ward" }
        if last ~= "" and last ~= "0" and lastNames[last] ~= nil then
            local lastTxt = "Last Directive: " .. lastNames[last]
            status = (status == "") and lastTxt or (status .. " | " .. lastTxt)
        end
        Controls.DirectiveStatusLabel:SetText(status)
        Controls.DirectiveStatusLabel:SetHide(status == "" or banishedNow)
    end
    if Controls.PriestPromoButton or Controls.PriestStatusLabel then
        local priestPack = (Game.GetProperty("OO_ACTIVE_PACK") or "LORE_PACK_CTHULHU") == "LORE_PACK_CTHULHU"
        local order = {
            { key = "GOVERNOR_PROMOTION_OLDONES_SUNKEN_VAULT", name = "Keeper of the Sunken Vault", cost = 0, effect = "+2 Whispers and +2 Dread" },
            { key = "GOVERNOR_PROMOTION_OLDONES_DREAM_VOICE", name = "Voice of the Dreaming", cost = 60, effect = "+3 Whispers" },
            { key = "GOVERNOR_PROMOTION_OLDONES_ABYSSAL_TITHE", name = "Abyssal Tithe", cost = 60, effect = "+8 Dread" },
            { key = "GOVERNOR_PROMOTION_OLDONES_INNSMOUTH_SHROUD", name = "Shroud of Innsmouth", cost = 110, effect = "-4 Exposure" },
            { key = "GOVERNOR_PROMOTION_OLDONES_CALL_DEEP", name = "Call of the Deep", cost = 110, effect = "Calls one Deep One" },
            { key = "GOVERNOR_PROMOTION_OLDONES_HERALD_AWAKENING", name = "Herald of Awakening", cost = 180, effect = "+4 Whispers and +6 Dread" },
        }
        local function unlocked(k) return (tonumber(Game.GetProperty("OO_GOVP_" .. k) or 0) or 0) == 1 end
        local base = unlocked(order[1].key)
        local left1 = unlocked(order[2].key)
        local right1 = unlocked(order[3].key)
        local left2 = unlocked(order[4].key)
        local right2 = unlocked(order[5].key)
        local function prereq(k)
            if k == order[1].key then return true end
            if k == order[2].key or k == order[3].key then return base end
            if k == order[4].key then return base and left1 end
            if k == order[5].key then return base and right1 end
            if k == order[6].key then return base and left1 and right1 and left2 and right2 end
            return false
        end
        local eligible = {}
        local allDone = true
        for i = 1, #order do
            if not unlocked(order[i].key) then
                allDone = false
                if prereq(order[i].key) then table.insert(eligible, order[i]) end
            end
        end
        local nextPromo = eligible[1]
        local altPromo = eligible[2]
        local showPriest = show and priestPack and not banishedNow and not allDone and nextPromo ~= nil
        local showAlt = showPriest and altPromo ~= nil
        m_NextPriestPromo = showPriest and nextPromo.key or nil
        m_AltPriestPromo = showAlt and altPromo.key or nil
        if Controls.PriestPromoAltButton then
            Controls.PriestPromoAltButton:SetHide(not showAlt)
            if showAlt then
                Controls.PriestPromoAltButton:SetText(altPromo.name .. " (" .. tostring(altPromo.cost) .. " Dread)")
            end
        end
        if Controls.PriestPromoButton then
            Controls.PriestPromoButton:SetHide(not showPriest)
            if showPriest then
                Controls.PriestPromoButton:SetText("High Priest: " .. nextPromo.name .. " (" .. tostring(nextPromo.cost) .. " Dread)")
            end
        end
        if Controls.PriestStatusLabel then
            Controls.PriestStatusLabel:SetHide(not showPriest)
            if showPriest then
                Controls.PriestStatusLabel:SetText("High Priest of R'lyeh: " .. nextPromo.name .. " — " .. nextPromo.effect)
            end
        end
    end
    if Controls.StudyTomeButton or Controls.TomeStatusLabel then
        local tomeStage = tonumber(Game.GetProperty("OO_TOME_STAGE") or 0) or 0
        local tomeNames = { "The Pnakotic Manuscripts", "The Book of Dagon", "Unaussprechlichen Kulten", "De Vermis Mysteriis", "The Necronomicon" }
        local tomeCosts = { "2 Whispers", "3 Whispers, 20 Dread", "3 Whispers, 35 Dread", "4 Whispers, 50 Dread", "5 Whispers, 80 Dread" }
        local showTome = show and not banishedNow and tomeStage < 5
        if Controls.StudyTomeButton then
            Controls.StudyTomeButton:SetHide(not showTome)
            if showTome then
                Controls.StudyTomeButton:SetText("Study: " .. tomeNames[tomeStage + 1] .. " (" .. tomeCosts[tomeStage + 1] .. ")")
            end
        end
        if Controls.TomeStatusLabel then
            Controls.TomeStatusLabel:SetHide(not show)
            if tomeStage >= 5 then
                Controls.TomeStatusLabel:SetText("Forbidden Tomes: all 5 volumes studied")
            else
                Controls.TomeStatusLabel:SetText("Forbidden Tomes: " .. tostring(tomeStage) .. "/5 studied")
            end
            if not show or banishedNow then Controls.TomeStatusLabel:SetHide(true) end
        end
    end
    if Controls.SanityCrisisBox then
        local localID = Game.GetLocalPlayer()
        local rawPending = Game.GetProperty("OO_SANITY_CRISIS_CITY_" .. tostring(localID))
        local pending = tonumber(rawPending)
        local ooID = FindOldOnesID()
        local mate = false
        if ooID ~= nil and ooID >= 0 and localID ~= nil and localID >= 0 and Players[ooID] ~= nil and Players[localID] ~= nil then
            local okT, same = pcall(function() return Players[localID]:GetTeam() == Players[ooID]:GetTeam() end)
            mate = okT and same
        end
        local showCrisis = (not show) and (not mate) and pending ~= nil and pending >= 0 and not banishedNow
        Controls.SanityCrisisBox:SetHide(not showCrisis)
    end

    if Controls.AstralLabel or Controls.ConjunctionAccelButton then
        local turn = Game.GetCurrentGameTurn()
        local period = 12
        local speedPct = 100
        if GameInfo ~= nil and GameInfo.GameSpeeds ~= nil and GameConfiguration ~= nil and GameConfiguration.GetGameSpeedType ~= nil then
            local row = GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()]
            if row ~= nil and row.CostMultiplier ~= nil then speedPct = row.CostMultiplier end
        end
        period = math.max(4, math.floor(12 * speedPct / 100 + 0.5))
        local idx = math.floor((math.max(1, turn) - 1) / period) % 6 + 1
        local cycle = math.floor((math.max(1, turn) - 1) / (period * 6)) + 1
        local left = period - ((math.max(1, turn) - 1) % period)
        local names = { "The Drowned Crown", "The Hollow Eye", "The Sunken Maw", "The Shattered Lantern", "The Pale Eclipse", "The Great Conjunction" }
        local effects = {
            "+25% Whisper generation",
            "+25% Madness from Weave the Dream and Forbidden Tomes",
            "-20% Whisper cost on Emergence Sites, Abyssal Rifts, and the Summoning Ritual",
            "Defenders: +50% Coalition Resolve from Sanity Crises and Expeditions, -25% Expedition Gold",
            "+1 Dread per turn",
            "The Stars Are Right",
        }
        local omen = tonumber(Game.GetProperty("OO_OMEN_MAX_TIER") or 0) or 0
        if omen < 1 then omen = 1 end
        local omensBegun = (tonumber(Game.GetProperty("OO_OMEN_COUNT") or 0) or 0) > 0
        local visible = show or omensBegun
        if Controls.AstralLabel then
            Controls.AstralLabel:SetHide(not visible or banishedNow)
            if visible then
                Controls.AstralLabel:SetText(names[idx] .. " — " .. effects[idx] .. " (" .. tostring(left) .. " turns)")
            end
        end
        local used = tonumber(Game.GetProperty("OO_CONJ_LAST_CYCLE") or 0) or 0
        local canConj = show and idx == 6 and used ~= cycle and not banishedNow
        if Controls.ConjunctionAccelButton then
            Controls.ConjunctionAccelButton:SetHide(not (canConj and not awakened))
        end
        if Controls.ConjunctionVeilButton then
            Controls.ConjunctionVeilButton:SetHide(not canConj)
        end
    end
    if Controls.ExpeditionChartButton or Controls.ExpeditionStatusLabel then
        local localID = Game.GetLocalPlayer()
        local ooID = FindOldOnesID()
        local mate = false
        if ooID ~= nil and ooID >= 0 and localID ~= nil and Players[ooID] ~= nil and Players[localID] ~= nil then
            local okT, same = pcall(function() return Players[localID]:GetTeam() == Players[ooID]:GetTeam() end)
            mate = okT and same
        end
        local omen = tonumber(Game.GetProperty("OO_OMEN_MAX_TIER") or 0) or 0
        if omen < 1 then omen = 1 end
        local clues = tonumber(Game.GetProperty("OO_DOSSIER_COUNT") or 0) or 0
        local eligible = (not show) and (not mate) and (omen >= 2 or clues >= 2) and not banishedNow
        local turn = Game.GetCurrentGameTurn()
        local cd = tonumber(Game.GetProperty("OO_EXP_CD_" .. tostring(localID)) or 0) or 0
        local cooling = turn < cd
        local period = 12
        if GameInfo ~= nil and GameInfo.GameSpeeds ~= nil and GameConfiguration ~= nil and GameConfiguration.GetGameSpeedType ~= nil then
            local row = GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()]
            if row ~= nil and row.CostMultiplier ~= nil then period = math.max(4, math.floor(12 * row.CostMultiplier / 100 + 0.5)) end
        end
        local idx = math.floor((math.max(1, turn) - 1) / period) % 6 + 1
        local lantern = idx == 4
        local chartCost = lantern and 112 or 150
        local disruptCost = lantern and 150 or 200
        if Controls.ExpeditionStatusLabel then
            Controls.ExpeditionStatusLabel:SetHide(not eligible)
            if eligible then
                local msg = "Abyssal Expeditions"
                if cooling then msg = msg .. ": cooldown " .. tostring(cd - turn) .. " turns" end
                if lantern then msg = msg .. " (Shattered Lantern discount)" end
                Controls.ExpeditionStatusLabel:SetText(msg)
            end
        end
        if Controls.ExpeditionChartButton then
            Controls.ExpeditionChartButton:SetHide(not eligible)
            Controls.ExpeditionChartButton:SetText("Chart the Abyssal Trench (" .. tostring(chartCost) .. " Gold)")
            if Controls.ExpeditionChartButton.SetDisabled ~= nil then Controls.ExpeditionChartButton:SetDisabled(cooling) end
        end
        local disruptOk = eligible and (omen >= 3 or awakened)
        if Controls.ExpeditionDisruptButton then
            Controls.ExpeditionDisruptButton:SetHide(not disruptOk)
            Controls.ExpeditionDisruptButton:SetText("Disrupt the Ley-Lines (" .. tostring(disruptCost) .. " Gold)")
            if Controls.ExpeditionDisruptButton.SetDisabled ~= nil then Controls.ExpeditionDisruptButton:SetDisabled(cooling) end
        end
    end
    if Controls.ProphecyLabel then
        local stage = tonumber(Game.GetProperty("OO_PROPHECY_STAGE") or 0) or 0
        local txt = "Dark Prophecy I: First Blood of the Deep"
        if stage >= 3 then txt = "Dark Prophecies fulfilled: The Sunken Choir"
        elseif stage == 2 then txt = "Dark Prophecy III: The Sunken Choir"
        elseif stage == 1 then txt = "Dark Prophecy II: When the Stars Align" end
        Controls.ProphecyLabel:SetText(txt)
        Controls.ProphecyLabel:SetHide(not show)
    end
    if Controls.BoonBanner then
        local pendingBoon = tonumber(Game.GetProperty("OO_PENDING_BOON_TIER") or 0) or 0
        local showBoon = show and pendingBoon >= 2 and pendingBoon <= 4 and (tonumber(Game.GetProperty("OO_BANISHED") or 0) or 0) == 0
        Controls.BoonBanner:SetHide(not showBoon)
        if showBoon then
            local labels = {
                [2] = { "Tidal Veil", "Abyssal Hunger", "Eldritch Boon — Omen Tier II" },
                [3] = { "Sunken Chorus", "Rift Resonance", "Eldritch Boon — Omen Tier III" },
                [4] = { "Dread Sovereign", "Maddening Fog", "Eldritch Boon — Omen Tier IV" },
            }
            if Controls.BoonTitle then Controls.BoonTitle:SetText(labels[pendingBoon][3]) end
        
    if Controls.BoonAButton then Controls.BoonAButton:SetText(labels[pendingBoon][1]) end
            if Controls.BoonBButton then Controls.BoonBButton:SetText(labels[pendingBoon][2]) end
        end
    end
    Controls.MeterBox:SetHide(not show)
    Controls.InvestigateButton:SetHide(not showCounterplay)
    Controls.SanityPurgeButton:SetHide(not showCounterplay)
    Controls.SealRiftButton:SetHide(not showCounterplay)
    if Controls.CleanseWonderButton then
        local cw = tonumber(Game.GetProperty("OO_CORRUPT_WONDERS") or 0) or 0
        Controls.CleanseWonderButton:SetHide(not (showCounterplay and awakened and cw > 0))
    end
    local ooPlayer = (ooID >= 0) and Players[ooID] or nil
    local ooExp = (ooPlayer ~= nil and (ooPlayer:GetProperty("OO_EXPOSURE") or 0)) or 0
    local coalitionActive = awakened or ooExp >= 50
    if Controls.ChannelCounterRitualButton then
        local showCh = showCounterplay and coalitionActive
        Controls.ChannelCounterRitualButton:SetHide(not showCh)
        if showCh then
            local mult = 100
            pcall(function()
                if GameConfiguration ~= nil and GameConfiguration.GetGameSpeedType ~= nil and GameInfo ~= nil and GameInfo.GameSpeeds ~= nil then
                    local sp = GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()]
                    if sp ~= nil and sp.CostMultiplier ~= nil then mult = sp.CostMultiplier end
                end
            end)
            local chCost = math.max(1, math.floor(90 * mult / 100 + 0.5))
            local curT = Game.GetCurrentGameTurn()
            local gCd = math.max(0, (tonumber(Game.GetProperty("OO_COALITION_CD_UNTIL") or 0) or 0) - curT)
            local pCd = math.max(0, (tonumber(Game.GetProperty("OO_CHANNEL_CD_" .. tostring(LocalID())) or 0) or 0) - curT)
            local remCd = math.max(gCd, pCd)
            if remCd > 0 then
                Controls.ChannelCounterRitualButton:SetText("Channel Counter-Ritual (CD " .. tostring(remCd) .. "t)")
                pcall(function() Controls.ChannelCounterRitualButton:SetDisabled(true) end)
            else
                Controls.ChannelCounterRitualButton:SetText("Channel Counter-Ritual (" .. tostring(chCost) .. "g)")
                pcall(function() Controls.ChannelCounterRitualButton:SetDisabled(false) end)
            end
        end
    end
    -- Update Live Chronicle Tab (available to BOTH Old Ones & Defenders)
    if Controls.VictoryRaceText then
        local flood = tonumber(Game.GetProperty("OO_FLOOD_PCT") or 0) or 0
        local inf = tonumber(Game.GetProperty("OO_NET_INF_CITIES") or 0) or 0
        local totC = tonumber(Game.GetProperty("OO_NET_TOTAL_CITIES") or 0) or 0
        local drm = tonumber(Game.GetProperty("OO_NET_DREAM_CITIES") or 0) or 0
        local rwTxt = ResponseWindowText()
        local line = "Infiltrated " .. inf .. "/" .. totC .. " | Dreaming " .. drm .. "/" .. totC .. " | Flood " .. flood .. "%"
        if rwTxt ~= "" then line = line .. "[NEWLINE]" .. rwTxt end
        Controls.VictoryRaceText:SetText(line)
    end
    if Controls.CoalitionText then
        local res = tonumber(Game.GetProperty("OO_COALITION_RESOLVE") or 0) or 0
        local casts = tonumber(Game.GetProperty("OO_COALITION_CASTS") or 0) or 0
        local cdUntil = tonumber(Game.GetProperty("OO_COALITION_CD_UNTIL") or 0) or 0
        local remCd = math.max(0, cdUntil - Game.GetCurrentGameTurn())
        if coalitionActive then
            local cdTxt = remCd > 0 and (" | Recharging " .. remCd .. "t") or " | Ready"
            local pCasts = tonumber(Game.GetProperty("OO_POST_AWAKEN_CASTS") or 0) or 0
            Controls.CoalitionText:SetText("Resolve: " .. res .. "/100 | Casts: " .. casts .. cdTxt .. "[NEWLINE]Elder Sign Banishment: " .. pCasts .. "/3 Counter-Rituals")
        else
            Controls.CoalitionText:SetText("Unlocks at 50% Exposure or Awakening.")
        end
    end
    if Controls.RecapText then
        local recap = tostring(Game.GetProperty("OO_RECAP_LOG") or "")
        if not show then
            recap = string.gsub(recap, "%(%s*%-?%d+%s*,%s*%-?%d+%s*%)", "from the deep")
        end
        local dossier = tostring(Game.GetProperty("OO_DOSSIER_CLUES") or "")
        if dossier == "0" then dossier = "" end
        local awards = ""
        local bestInv, bestInvN, bestSeal, bestSealN, bestVoice, bestVoiceN = -1, 0, -1, 0, -1, 0
        for i = 0, 63 do
            local aliveDefender = false
            pcall(function()
                local pl = Players[i]
                aliveDefender = pl ~= nil and pl:IsAlive() and pl:IsMajor() and i ~= ooID
            end)
            local inv = tonumber(Game.GetProperty("OO_STAT_INV_" .. i) or 0) or 0
            local seal = tonumber(Game.GetProperty("OO_STAT_SEAL_" .. i) or 0) or 0
            local voice = (tonumber(Game.GetProperty("OO_STAT_CHANNEL_" .. i) or 0) or 0) + (tonumber(Game.GetProperty("OO_STAT_CLEANSE_" .. i) or 0) or 0)
            if aliveDefender then
                if inv > bestInvN then bestInvN, bestInv = inv, i end
                if seal > bestSealN then bestSealN, bestSeal = seal, i end
                if voice > bestVoiceN then bestVoiceN, bestVoice = voice, i end
            end
        end
        local function who(pid)
            if pid < 0 then return "none yet" end
            local name = "Player " .. tostring(pid)
            pcall(function()
                local cfg = PlayerConfigurations[pid]
                if cfg ~= nil and cfg.GetPlayerName ~= nil then name = cfg:GetPlayerName() end
            end)
            return name
        end
        local boonNames = {
            TIDAL_VEIL = "Tidal Veil", ABYSSAL_HUNGER = "Abyssal Hunger",
            SUNKEN_CHORUS = "Sunken Chorus", RIFT_RESONANCE = "Rift Resonance",
            DREAD_SOVEREIGN = "Dread Sovereign", MADDENING_FOG = "Maddening Fog",
        }
        local boons = {}
        for _, tier in ipairs({ 2, 3, 4 }) do
            local b = tostring(Game.GetProperty("OO_BOON_T" .. tier) or "")
            if b ~= "" and b ~= "0" then table.insert(boons, boonNames[b] or b) end
        end
        local bossPhase = tonumber(Game.GetProperty("OO_BOSS_PHASE") or 0) or 0
        local bossNames = { [1] = "Phase I: The Awakening", [2] = "Phase II: The Rising Tide", [3] = "Phase III: The Final Convergence" }
        local bossLine = ""
        if bossPhase >= 1 and bossNames[bossPhase] ~= nil then
            bossLine = "Raid Boss " .. bossNames[bossPhase] .. "[NEWLINE]"
        end
        awards = bossLine .. "Family Trial Awards[NEWLINE]Paranoid Inquisitor: " .. who(bestInv) .. " (" .. bestInvN .. ")"
            .. "[NEWLINE]Seal-Bearer: " .. who(bestSeal) .. " (" .. bestSealN .. ")"
            .. "[NEWLINE]Voice of the Coalition: " .. who(bestVoice) .. " (" .. bestVoiceN .. ")"
            .. "[NEWLINE]Chosen Boons: " .. ((#boons > 0) and table.concat(boons, ", ") or "none yet")
        local dossierBlock = ""
        if not show then
            dossierBlock = "[NEWLINE][NEWLINE]Investigation Dossier[NEWLINE]" .. ((dossier ~= "") and dossier or "No clues yet.")
        elseif dossier ~= "" then
            dossierBlock = "[NEWLINE][NEWLINE]Investigation Dossier[NEWLINE]" .. dossier
        end
        local body = (recap ~= "" and recap or "No major milestones recorded yet.")
        Controls.RecapText:SetText(body .. "[NEWLINE][NEWLINE]" .. awards .. dossierBlock)
    end
    Controls.PingButton:SetHide(not DEBUG_PING_FOR_EVERYONE)

    -- Hide Old Ones identity from rival defenders until Awakening!
    local revealIdentity = show or awakened
    if Controls.LeaderPortrait then Controls.LeaderPortrait:SetHide(not revealIdentity) end
    if revealIdentity then
        local portraitTex = PACK_PORTRAITS[activePack] or PACK_PORTRAITS.LORE_PACK_CTHULHU
        pcall(function() Controls.LeaderPortrait:SetTexture(portraitTex) end)
    end

    if Controls.PackBadge ~= nil then
        if revealIdentity then
            local packRow = GameInfo.OldOnes_LorePacks and GameInfo.OldOnes_LorePacks[activePack]
            local packLabel = (packRow and Locale.Lookup(packRow.Name)) or activePack
            Controls.PackBadge:SetText(packLabel)
        else
            Controls.PackBadge:SetText("Strange Rumors")
        end
    end

    if not show then
        if Controls.CrisisActiveBox then Controls.CrisisActiveBox:SetHide(true) end
        if showCounterplay then
            local omenLvl = Game.GetProperty("OO_OMEN_LEVEL") or 0
            local rifts = Game.GetProperty("OO_NET_RIFT_COUNT") or 0
            local defMsg = LocalDefenderMsg()
            if Controls.ActionFeedbackBox and Controls.ActionFeedbackLabel then
                Controls.ActionFeedbackBox:SetHide(defMsg == "")
                if defMsg ~= "" then Controls.ActionFeedbackLabel:SetText(defMsg) end
            end
            if (Game.GetProperty("OO_BANISHED") or 0) == 1 then
                Controls.Status:SetText("Crisis Ended: Old Ones Banished!")
                Controls.WinStatus:SetText("The supernatural threat has been defeated.")
            elseif awakened then
                local rx, ry = Game.GetProperty("OO_RLYEH_X") or 0, Game.GetProperty("OO_RLYEH_Y") or 0
                local rCoords = tostring(Game.GetProperty("OO_RIFT_COORDS") or "")
                local ritPub = tostring(Game.GetProperty("OO_RITUAL_PUBLIC") or "")
                local rw = ResponseWindowText()
                Controls.Status:SetText(tostring(Game.GetProperty("OO_CRISIS_STAGE_TEXT") or "AWAKENED"))
                local intel = "R'lyeh (" .. rx .. "," .. ry .. ") | Rifts: " .. rifts .. (rCoords ~= "" and (" " .. rCoords) or "")
                if ritPub ~= "" then intel = intel .. " | " .. ritPub end
                intel = intel .. " | Objective: interrupt rituals, seal rifts, purge cult cells, cleanse wonders."
                if rw ~= "" then intel = rw .. " | " .. intel end
                Controls.WinStatus:SetText(intel)
            else
                Controls.Status:SetText("Omens: " .. omenLvl .. "% | Detected Rifts: " .. rifts)
                Controls.WinStatus:SetText("Select your city (Investigate / Purge) or move near a Rift (Seal).")
            end
        else
            Controls.Status:SetText("")
            Controls.WinStatus:SetText("")
        end
        return
    end

    local p = Players[LocalID()]
    local whispers   = p:GetProperty("OO_WHISPERS") or 0
    local dread      = p:GetProperty("OO_DREAD") or 0
    local exposure   = p:GetProperty("OO_EXPOSURE") or Game.GetProperty("OO_EXPOSURE") or 0
    local omenLvl    = Game.GetProperty("OO_OMEN_LEVEL") or 0
    local floodPct   = Game.GetProperty("OO_FLOOD_PCT") or 0
    local hold       = p:GetProperty("OO_CABAL_HOLD") or 0
    local sunkenHold = p:GetProperty("OO_SUNKEN_HOLD") or Game.GetProperty("OO_SUNKEN_HOLD") or 0
    local dreamHold  = p:GetProperty("OO_DREAM_HOLD") or 0

    -- Exact property keys published by OldOnes_Gameplay.lua PublishNetworkSummary()
    local infC = Game.GetProperty("OO_NET_INF_CITIES") or 0
    local drmC = Game.GetProperty("OO_NET_DREAM_CITIES") or 0
    local totC = Game.GetProperty("OO_NET_TOTAL_CITIES") or 0
    local alnV = Game.GetProperty("OO_NET_ALIGNED_CIVS") or 0
    local totV = Game.GetProperty("OO_NET_TOTAL_CIVS") or 0
    local rifts = Game.GetProperty("OO_NET_RIFT_COUNT") or 0
    local sites = Game.GetProperty("OO_NET_SITE_COUNT") or 0

    Controls.Status:SetText("Whispers: " .. whispers .. (awakened and " [AWAKENED]" or " [HIDDEN]"))
    Controls.DreadMeterLabel:SetText("Dread: " .. dread .. " | Flood: " .. floodPct .. "%")
    Controls.ExposureMeterLabel:SetText("Exposure: " .. exposure .. "%")
    Controls.OmenPreviewLabel:SetText("Omens " .. omenLvl .. "% (" .. NextTierPreviewText(omenLvl) .. ")")
    SetBarPct(Controls.DreadMeterBar, math.min(100, math.floor(dread / 18)))
    SetBarPct(Controls.ExposureMeterBar, exposure)
    SetBarPct(Controls.OmenMeterBar, omenLvl)

    -- Instant Action Feedback Toast
    local lastMsg = tostring(Game.GetProperty("OO_LAST_ACTION_MSG") or "")
    local lastOk  = (Game.GetProperty("OO_LAST_ACTION_OK") or 0) == 1
    local lastTurn = tonumber(Game.GetProperty("OO_LAST_ACTION_TURN") or -99) or -99
    local curTurn = Game.GetCurrentGameTurn()
    if Controls.ActionFeedbackBox and Controls.ActionFeedbackLabel then
        if lastMsg ~= "" and (curTurn - lastTurn) <= 2 then
            Controls.ActionFeedbackBox:SetHide(false)
            Controls.ActionFeedbackLabel:SetText((lastOk and "[OK] " or "[!] ") .. lastMsg)
            pcall(function()
                Controls.ActionFeedbackBox:SetColor(lastOk and 0xE6284414 or 0xE618385A)
            end)
        else
            Controls.ActionFeedbackBox:SetHide(true)
        end
    end

    -- Sync private Map Pins for Emergence Sites & Abyssal Rifts
    SyncSiteAndRiftMapPins(LocalID())

    -- Active Midgame Crisis Resolution Box (human Old Ones player)
    local rawCrisis = Game.GetProperty("OO_ACTIVE_CRISIS")
    if Controls.CrisisActiveBox and Controls.CrisisActiveTitle then
        if IsValidActiveCrisis(rawCrisis) and not awakened then
            local activeCrisis = tostring(rawCrisis)
            local cRow = GameInfo.OldOnes_Crises and GameInfo.OldOnes_Crises[activeCrisis]
            local cName = (cRow and Locale.Lookup(cRow.Name)) or activeCrisis
            local prefix = (cName:lower():sub(1, 7) == "crisis:") and "" or "CRISIS: "
            Controls.CrisisActiveTitle:SetText(prefix .. cName)
            Controls.CrisisActiveBox:SetHide(false)
        else
            Controls.CrisisActiveBox:SetHide(true)
        end
    end

    -- Awakening Crisis Stage indicator
    local crisisTxt = tostring(Game.GetProperty("OO_CRISIS_STAGE_TEXT") or "")
    if Controls.CrisisBannerLine then
        Controls.CrisisBannerLine:SetText(awakened and crisisTxt or ("Pre-Awakening | Aligned " .. alnV .. "/" .. totV .. " | Inf " .. infC .. "/" .. totC))
    end

    Controls.NetworkLine1:SetText("Aligned: " .. alnV .. "/" .. totV .. " | Infiltrated: " .. infC .. "/" .. totC)
    Controls.NetworkLine2:SetText("Dreaming: " .. drmC .. "/" .. totC .. " | Rifts: " .. rifts .. " | Sites: " .. sites)
    if Controls.ArcanaGovLine then
        local egStage = tonumber(Game.GetProperty("OO_ENDGAME_STAGE") or 0) or 0
        local cStage = tonumber(Game.GetProperty("OO_CRISIS_STAGE") or 0) or 0
        Controls.ArcanaGovLine:SetText("Crisis Stage " .. cStage .. "/3 | Collapse " .. egStage .. "/4")
    end
    if Controls.SwayListText then
        local swaySummary = tostring(Game.GetProperty("OO_SWAY_SUMMARY") or "")
        Controls.SwayListText:SetText(swaySummary ~= "" and swaySummary or "No rival civilizations tracked yet.")
    end
    if Controls.ReactionsText then
        local reactLog = tostring(Game.GetProperty("OO_WORLD_REACTIONS_LOG") or "")
        local dossier = tostring(Game.GetProperty("OO_DOSSIER_CLUES") or "")
        if dossier == "0" then dossier = "" end
        local base = reactLog ~= "" and reactLog or "The mortal world remains oblivious."
        if dossier ~= "" then base = base .. "[NEWLINE][NEWLINE]Investigation Dossier[NEWLINE]" .. dossier end
        Controls.ReactionsText:SetText(base)
    end

    local rwOO = ResponseWindowText()
    Controls.WinStatus:SetText("Holds: Cabal " .. hold .. " | Sunken " .. sunkenHold .. " | Dream " .. dreamHold .. (rwOO ~= "" and (" | " .. rwOO) or ""))

    m_OptionIM:ResetInstances()
    if awakened then return end
    for row in GameInfo.OldOnes_PrepOptions() do
        if row.LorePackType == activePack then
            local inst = m_OptionIM:GetInstance()
            inst.Button:SetText(Locale.Lookup(row.Name) .. " (" .. row.Cost .. ")")
            inst.Button:SetToolTipString(Locale.Lookup(row.Description or ""))
            inst.Button:SetDisabled(whispers < row.Cost)
            local optionType = row.PrepOptionType
            local kind = row.Kind
            inst.Button:RegisterCallback(Mouse.eLClick, function() OnOptionClicked(optionType, kind) end)
        end
    end
    Controls.OptionStack:CalculateSize()
end

local function Initialize()
    local hud = ContextPtr:LookUpControl("/InGame/HUD")
    if hud ~= nil then ContextPtr:ChangeParent(hud) end
    ContextPtr:SetHide(false)
    if Controls.OldOnesToggleBtn then Controls.OldOnesToggleBtn:RegisterCallback(Mouse.eLClick, OnTogglePanelClicked) end
    if Controls.OmenDismissBtn then Controls.OmenDismissBtn:RegisterCallback(Mouse.eLClick, OnDismissOmenClicked) end
    if Controls.TabActionsBtn then Controls.TabActionsBtn:RegisterCallback(Mouse.eLClick, OnTabActionsClicked) end
    if Controls.TabNetworkBtn then Controls.TabNetworkBtn:RegisterCallback(Mouse.eLClick, OnTabNetworkClicked) end
    if Controls.TabChronicleBtn then Controls.TabChronicleBtn:RegisterCallback(Mouse.eLClick, OnTabChronicleClicked) end
    if Controls.CrisisSuppressBtn then Controls.CrisisSuppressBtn:RegisterCallback(Mouse.eLClick, function() OnCrisisChoice("SUPPRESS") end) end
    if Controls.CrisisEscalateBtn then Controls.CrisisEscalateBtn:RegisterCallback(Mouse.eLClick, function() OnCrisisChoice("ESCALATE") end) end
    Controls.PingButton:RegisterCallback(Mouse.eLClick, OnPingClicked)
    Controls.InvestigateButton:RegisterCallback(Mouse.eLClick, OnInvestigateClicked)
    Controls.SanityPurgeButton:RegisterCallback(Mouse.eLClick, OnSanityPurgeClicked)
    Controls.SealRiftButton:RegisterCallback(Mouse.eLClick, OnSealRiftClicked)
    if Controls.CleanseWonderButton then Controls.CleanseWonderButton:RegisterCallback(Mouse.eLClick, OnCleanseWonderClicked) end
    if Controls.ChannelCounterRitualButton then Controls.ChannelCounterRitualButton:RegisterCallback(Mouse.eLClick, OnChannelCounterRitualClicked) end
    if Controls.EnthrallMortalButton then Controls.EnthrallMortalButton:RegisterCallback(Mouse.eLClick, OnEnthrallMortalClicked) end
    if Controls.DirectiveCurfewButton then Controls.DirectiveCurfewButton:RegisterCallback(Mouse.eLClick, function() OnDirectiveClicked("MARTIAL_CURFEW") end) end
    if Controls.DirectiveLighthouseButton then Controls.DirectiveLighthouseButton:RegisterCallback(Mouse.eLClick, function() OnDirectiveClicked("ARCANE_LIGHTHOUSE") end) end
    if Controls.DirectiveWardButton then Controls.DirectiveWardButton:RegisterCallback(Mouse.eLClick, function() OnDirectiveClicked("SACRED_WARD") end) end
    if Controls.PriestPromoButton then Controls.PriestPromoButton:RegisterCallback(Mouse.eLClick, function()
        if m_NextPriestPromo ~= nil then
            SendScriptOp("OldOnes_UnlockGovPromo", { { k = "Promo", v = m_NextPriestPromo } })
        end
    end) end
    if Controls.PriestPromoAltButton then Controls.PriestPromoAltButton:RegisterCallback(Mouse.eLClick, function()
        if m_AltPriestPromo ~= nil then
            SendScriptOp("OldOnes_UnlockGovPromo", { { k = "Promo", v = m_AltPriestPromo } })
        end
    end) end
    if Controls.StudyTomeButton then Controls.StudyTomeButton:RegisterCallback(Mouse.eLClick, function()
        local nextStage = (tonumber(Game.GetProperty("OO_TOME_STAGE") or 0) or 0) + 1
        SendScriptOp("OldOnes_StudyTome", { { k = "Stage", v = nextStage } })
    end) end
    if Controls.SanityQuarantineButton then Controls.SanityQuarantineButton:RegisterCallback(Mouse.eLClick, function()
        local rawCid = Game.GetProperty("OO_SANITY_CRISIS_CITY_" .. tostring(Game.GetLocalPlayer()))
        local cid = (rawCid ~= nil) and tonumber(rawCid) or -1
        SendScriptOp("OldOnes_ResolveCityEvent", { { k = "Choice", v = "QUARANTINE" }, { k = "CityID", v = cid } })
    end) end
    if Controls.SanityStudyButton then Controls.SanityStudyButton:RegisterCallback(Mouse.eLClick, function()
        local rawCid = Game.GetProperty("OO_SANITY_CRISIS_CITY_" .. tostring(Game.GetLocalPlayer()))
        local cid = (rawCid ~= nil) and tonumber(rawCid) or -1
        SendScriptOp("OldOnes_ResolveCityEvent", { { k = "Choice", v = "STUDY" }, { k = "CityID", v = cid } })
    end) end
    if Controls.ConjunctionAccelButton then Controls.ConjunctionAccelButton:RegisterCallback(Mouse.eLClick, function()
        SendScriptOp("OldOnes_TriggerConjunction", { { k = "Choice", v = 1 } })
    end) end
    if Controls.ConjunctionVeilButton then Controls.ConjunctionVeilButton:RegisterCallback(Mouse.eLClick, function()
        SendScriptOp("OldOnes_TriggerConjunction", { { k = "Choice", v = 2 } })
    end) end
    if Controls.ExpeditionChartButton then Controls.ExpeditionChartButton:RegisterCallback(Mouse.eLClick, function()
        SendScriptOp("OldOnes_LaunchExpedition", { { k = "Choice", v = 1 } })
    end) end
    if Controls.ExpeditionDisruptButton then Controls.ExpeditionDisruptButton:RegisterCallback(Mouse.eLClick, function()
        SendScriptOp("OldOnes_LaunchExpedition", { { k = "Choice", v = 2 } })
    end) end
    if Controls.BoonAButton then Controls.BoonAButton:RegisterCallback(Mouse.eLClick, function() OnBoonClicked(1) end) end
    if Controls.BoonBButton then Controls.BoonBButton:RegisterCallback(Mouse.eLClick, function() OnBoonClicked(2) end) end
    Events.LoadGameViewStateDone.Add(Refresh)
    Events.LoadScreenClose.Add(Refresh)
    Events.LocalPlayerTurnBegin.Add(Refresh)
    Events.PlayerOperationComplete.Add(Refresh)
    Events.GameCoreEventPublishComplete.Add(Refresh)
    if Events.DiplomacyStatement ~= nil then Events.DiplomacyStatement.Add(OnDiplomacyStatementSuppress) end
    print("[OldOnes:UI] PrepPanel v0.14.1 initialized")
    local ok, err = pcall(Refresh)
    if not ok then print("[OldOnes:UI] Initial Refresh error: " .. tostring(err)) end
end

Initialize()
