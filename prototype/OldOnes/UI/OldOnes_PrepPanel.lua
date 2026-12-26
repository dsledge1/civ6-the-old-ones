-- =====================================================================================
-- The Old Ones v0.4 - Custom Preparation Dashboard + 2D Omen Overlays + Wwise Audio Hook.
-- Runs ONLY on the local machine; NEVER mutates game state directly.
-- Every button sends UI.RequestPlayerOperation(..., PlayerOperations.EXECUTE_SCRIPT, ...).
-- =====================================================================================

include("InstanceManager")

local OO_CIV = "CIVILIZATION_OLDONES"
local DEBUG_PING_FOR_EVERYONE = true
local METER_MAX_W = 296

local TIER_OVERLAYS = {
    [1] = "OldOnes_Overlay_T1_Whispers.dds",
    [2] = "OldOnes_Overlay_T2_Portents.dds",
    [3] = "OldOnes_Overlay_T3_Ruptures.dds",
    [4] = "OldOnes_Overlay_T4_Rising.dds",
}

local m_OptionIM = InstanceManager:new("OptionInstance", "Button", Controls.OptionStack)
local m_PanelExpanded = true

local function OnTogglePanelClicked()
    m_PanelExpanded = not m_PanelExpanded
    if Controls.Root then Controls.Root:SetHide(not m_PanelExpanded) end
    if Controls.OldOnesToggleBtn then
        Controls.OldOnesToggleBtn:SetText(m_PanelExpanded and "Hide Old Ones" or "Old Ones Panel")
    end
end
local m_LastRenderedOmenCount = 0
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

local function SendScriptOp(onStart, extra)
    local params = {}
    params[PlayerOperations.PARAM_MOD] = "OldOnes"
    params.OnStart = onStart
    if extra ~= nil then
        for i = 1, #extra do params[extra[i].k] = extra[i].v end
    end
    UI.RequestPlayerOperation(LocalID(), PlayerOperations.EXECUTE_SCRIPT, params)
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

local function OnSealRiftClicked()
    local x, y = SelectedPlotCoords()
    if x < 0 or y < 0 then return end
    PlaySoundSafe("Play_OldOnes_Action_Rift")
    SendScriptOp("OldOnes_SealRift", { { k = "X", v = x }, { k = "Y", v = y } })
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
    local omenCount = Game.GetProperty("OO_OMEN_COUNT") or 0
    local omenType = Game.GetProperty("OO_OMEN_LAST_TYPE")
    local omenTier = Game.GetProperty("OO_OMEN_LAST_TIER") or 1
    local awakenBannerTurn = Game.GetProperty("OO_AWAKEN_BANNER_TURN") or 0

    if awakenBannerTurn > 0 and awakenBannerTurn ~= m_LastAwakenBannerTurn then
        m_LastAwakenBannerTurn = awakenBannerTurn
        PlaySoundSafe("Play_OldOnes_Awakening_Horn")
        pcall(function() Controls.OmenVignette:SetTexture(TIER_OVERLAYS[4]) end)
        Controls.OmenVignette:SetHide(false)
        Controls.AwakeningBannerArt:SetHide(false)
        Controls.OmenBannerTitle:SetText(Locale.Lookup("LOC_OLDONES_AWAKEN_BANNER_TITLE"))
        Controls.OmenBannerBody:SetText(Locale.Lookup("LOC_OLDONES_AWAKEN_BANNER_BODY"))
        Controls.OmenBanner:SetHide(false)
        return
    end

    if omenCount > m_LastRenderedOmenCount and omenType ~= nil and GameInfo.OldOnes_Omens ~= nil then
        m_LastRenderedOmenCount = omenCount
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

local function NextTierPreviewText(level)
    if level < 25 then return "Tier I (Whispers) -> Tier II at 25%" end
    if level < 50 then return "Tier II (Portents) -> Tier III at 50%" end
    if level < 75 then return "Tier III (Ruptures) -> Tier IV at 75%" end
    return "Tier IV (The Rising) - Climax Imminent"
end

local function Refresh()
    if ContextPtr ~= nil then ContextPtr:SetHide(false) end
    RefreshOmenPresentation()

    local show = IsLocalOldOnes()
    local ooID = FindOldOnesID()
    local awakened = (Game.GetProperty("OO_AWAKENED") or 0) == 1
    local showCounterplay = (not show) and ooID >= 0
    local activePack = Game.GetProperty("OO_ACTIVE_PACK") or "LORE_PACK_CTHULHU"

    Controls.Root:SetHide(not (show or DEBUG_PING_FOR_EVERYONE or showCounterplay))
    Controls.OptionStack:SetHide(not show)
    Controls.MeterBox:SetHide(not show)
    Controls.NetworkFrame:SetHide(not show)
    Controls.InvestigateButton:SetHide(not (showCounterplay and not awakened))
    Controls.SanityPurgeButton:SetHide(not showCounterplay)
    Controls.SealRiftButton:SetHide(not showCounterplay)
    Controls.PingButton:SetHide(not DEBUG_PING_FOR_EVERYONE)
    Controls.PingButton:SetText("Ping (MP sync test): " .. tostring(Game.GetProperty("OO_PING_COUNT") or 0))

    if activePack == "LORE_PACK_NYARLATHOTEP" then
        Controls.LorePackName:SetText(Locale.Lookup("LOC_LORE_PACK_NYARLATHOTEP_NAME"))
    elseif activePack == "LORE_PACK_HASTUR" then
        Controls.LorePackName:SetText(Locale.Lookup("LOC_LORE_PACK_HASTUR_NAME"))
    else
        Controls.LorePackName:SetText(Locale.Lookup("LOC_LORE_PACK_CTHULHU_NAME"))
    end

    if not show then
        local lvl = Game.GetProperty("OO_OMEN_LEVEL") or 0
        local flood = Game.GetProperty("OO_FLOOD_PCT") or 0
        Controls.Status:SetText("Omen Tension " .. lvl .. "%   Coastal Flood " .. flood .. "%")
        Controls.WinStatus:SetText("")
        return
    end

    local pPlayer = Players[LocalID()]
    local whispers = pPlayer:GetProperty("OO_WHISPERS") or 0
    local dread = pPlayer:GetProperty("OO_DREAD") or 0
    local exposure = pPlayer:GetProperty("OO_EXPOSURE") or 0
    local omenLvl = Game.GetProperty("OO_OMEN_LEVEL") or 0
    local hold = pPlayer:GetProperty("OO_CABAL_HOLD") or 0
    local sunkenHold = pPlayer:GetProperty("OO_SUNKEN_HOLD") or 0
    local dreamHold = pPlayer:GetProperty("OO_DREAM_HOLD") or 0
    local floodPct = Game.GetProperty("OO_FLOOD_PCT") or 0

    local infC = Game.GetProperty("OO_NET_INF_CITIES") or 0
    local drmC = Game.GetProperty("OO_NET_DREAM_CITIES") or 0
    local totC = Game.GetProperty("OO_NET_TOTAL_CITIES") or 0
    local alnV = Game.GetProperty("OO_NET_ALIGNED_CIVS") or 0
    local totV = Game.GetProperty("OO_NET_TOTAL_CIVS") or 0
    local rifts = Game.GetProperty("OO_NET_RIFT_COUNT") or 0
    local sites = Game.GetProperty("OO_NET_SITE_COUNT") or 0

    Controls.Status:SetText("Whispers: " .. whispers .. (awakened and "  [AWAKENED]" or "  [HIDDEN]"))
    Controls.DreadMeterLabel:SetText("Dread: " .. dread .. "   |   Coastal Flood: " .. floodPct .. "%")
    Controls.ExposureMeterLabel:SetText("Exposure: " .. exposure .. "%")
    Controls.OmenPreviewLabel:SetText("Omens " .. omenLvl .. "% - " .. NextTierPreviewText(omenLvl))
    SetBarPct(Controls.DreadMeterBar, math.min(100, math.floor(dread / 18)))
    SetBarPct(Controls.ExposureMeterBar, exposure)
    SetBarPct(Controls.OmenMeterBar, omenLvl)

    Controls.NetworkLine1:SetText("Aligned Civs: " .. alnV .. "/" .. totV .. "   |   Infiltrated: " .. infC .. "/" .. totC)
    Controls.NetworkLine2:SetText("Dreaming: " .. drmC .. "/" .. totC .. "   |   Rifts: " .. rifts .. "   |   Sites: " .. sites)
    if Controls.ArcanaGovLine then
        local egStage = tonumber(Game.GetProperty("OldOnes_EndgameStage") or 0) or 0
        local egTxt = egStage > 0 and (" | Collapse Stage " .. egStage) or ""
        Controls.ArcanaGovLine:SetText("Eldritch Arcana & Governors Ready" .. egTxt)
    end
    Controls.WinStatus:SetText("Holds -> Cabal " .. hold .. " | Sunken " .. sunkenHold .. " | Dream " .. dreamHold)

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
    if Controls.OldOnesToggleBtn then Controls.OldOnesToggleBtn:RegisterCallback(Mouse.eLClick, OnTogglePanelClicked) end
    Controls.PingButton:RegisterCallback(Mouse.eLClick, OnPingClicked)
    Controls.InvestigateButton:RegisterCallback(Mouse.eLClick, OnInvestigateClicked)
    Controls.SanityPurgeButton:RegisterCallback(Mouse.eLClick, OnSanityPurgeClicked)
    Controls.SealRiftButton:RegisterCallback(Mouse.eLClick, OnSealRiftClicked)
    Events.LoadGameViewStateDone.Add(Refresh)
    Events.LoadScreenClose.Add(Refresh)
    Events.LocalPlayerTurnBegin.Add(Refresh)
    Events.PlayerOperationComplete.Add(Refresh)
    Events.GameCoreEventPublishComplete.Add(Refresh)
    if ContextPtr ~= nil then
        local hud = ContextPtr:LookUpControl("/InGame/HUD")
        if hud ~= nil then pcall(function() ContextPtr:ChangeParent(hud) end) end
        ContextPtr:SetHide(false)
    end
    print("[OldOnes:UI] PrepPanel initialized (ContextPtr shown)")
    local ok, err = pcall(Refresh)
    if not ok then print("[OldOnes:UI] Initial Refresh error: " .. tostring(err)) end
end

Initialize()
