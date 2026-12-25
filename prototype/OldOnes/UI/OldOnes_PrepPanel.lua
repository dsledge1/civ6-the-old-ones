-- =====================================================================================
-- The Old Ones - UI panel + 2D Omen Banner/Overlay + Wwise 2015.1.9 Audio Hook (UI context).
-- UNTESTED in live Civ VI. Runs ONLY on the local machine; NEVER mutates game state.
-- Every button sends UI.RequestPlayerOperation(..., PlayerOperations.EXECUTE_SCRIPT, ...)
-- which the game syncs to all machines before firing the matching GameEvent.
-- =====================================================================================

include("InstanceManager")

local OO_CIV = "CIVILIZATION_OLDONES"
local DEBUG_PING_FOR_EVERYONE = true

local m_OptionIM = InstanceManager:new("OptionInstance", "Button", Controls.OptionStack)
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

-- Safe Wwise 2015.1.9 sound hook (no-op if custom soundbank is not yet packed/loaded).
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
        for i = 1, #extra do
            params[extra[i].k] = extra[i].v
        end
    end
    UI.RequestPlayerOperation(LocalID(), PlayerOperations.EXECUTE_SCRIPT, params)
end

local function OnOptionClicked(optionType)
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
    SendScriptOp("OldOnes_Investigate", { { k = "X", v = city:GetX() }, { k = "Y", v = city:GetY() } })
end

local function OnSanityPurgeClicked()
    local city = UI.GetHeadSelectedCity()
    if city == nil then return end
    SendScriptOp("OldOnes_SanityPurge", { { k = "X", v = city:GetX() }, { k = "Y", v = city:GetY() } })
end

local function OnSealRiftClicked()
    local x, y = SelectedPlotCoords()
    if x < 0 or y < 0 then return end
    SendScriptOp("OldOnes_SealRift", { { k = "X", v = x }, { k = "Y", v = y } })
end

local function OnPingClicked()
    SendScriptOp("OldOnes_Ping", { { k = "Nonce", v = tostring(Game.GetCurrentGameTurn()) } })
end

-- Renders 2D Omen banner + edge-vignette tint + Wwise audio hook from synced Game properties.
local function RefreshOmenPresentation()
    local omenCount = Game.GetProperty("OO_OMEN_COUNT") or 0
    local omenType = Game.GetProperty("OO_OMEN_LAST_TYPE")
    local awakenBannerTurn = Game.GetProperty("OO_AWAKEN_BANNER_TURN") or 0

    if awakenBannerTurn > 0 and awakenBannerTurn ~= m_LastAwakenBannerTurn then
        m_LastAwakenBannerTurn = awakenBannerTurn
        PlaySoundSafe("Play_OldOnes_Awakening_Horn")
        Controls.OmenBannerTitle:SetText(Locale.Lookup("LOC_OLDONES_AWAKEN_BANNER_TITLE"))
        Controls.OmenBannerBody:SetText(Locale.Lookup("LOC_OLDONES_AWAKEN_BANNER_BODY"))
        Controls.OmenBanner:SetHide(false)
        Controls.OmenVignette:SetHide(false)
        return
    end

    if omenCount > m_LastRenderedOmenCount and omenType ~= nil and GameInfo.OldOnes_Omens ~= nil then
        m_LastRenderedOmenCount = omenCount
        local row = GameInfo.OldOnes_Omens[omenType]
        if row ~= nil then
            Controls.OmenBannerTitle:SetText(Locale.Lookup(row.Name))
            Controls.OmenBannerBody:SetText(Locale.Lookup(row.Description))
            Controls.OmenBanner:SetHide(false)
            Controls.OmenVignette:SetHide(row.OverlayPreset == "NONE")
            PlaySoundSafe(row.SoundEvent)
        end
    end
end

local function Refresh()
    RefreshOmenPresentation()

    local show = IsLocalOldOnes()
    local ooID = FindOldOnesID()
    local awakened = (Game.GetProperty("OO_AWAKENED") or 0) == 1
    local showCounterplay = (not show) and ooID >= 0

    Controls.Root:SetHide(not (show or DEBUG_PING_FOR_EVERYONE or showCounterplay))
    Controls.OptionStack:SetHide(not show)
    Controls.InvestigateButton:SetHide(not (showCounterplay and not awakened))
    Controls.SanityPurgeButton:SetHide(not showCounterplay)
    Controls.SealRiftButton:SetHide(not showCounterplay)
    Controls.PingButton:SetHide(not DEBUG_PING_FOR_EVERYONE)
    Controls.PingButton:SetText("Ping (MP sync test): " .. tostring(Game.GetProperty("OO_PING_COUNT") or 0))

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

    Controls.Status:SetText("Whispers " .. whispers .. "  Dread " .. dread .. "  Exposure " .. exposure ..
        "  Omens " .. omenLvl .. "%" .. (awakened and "  [AWAKENED]" or ""))
    Controls.WinStatus:SetText("Cabal " .. hold .. " | Flood " .. floodPct .. "% (" .. sunkenHold .. ") | Dream " .. dreamHold)

    m_OptionIM:ResetInstances()
    if awakened then return end
    for row in GameInfo.OldOnes_PrepOptions() do
        local inst = m_OptionIM:GetInstance()
        inst.Button:SetText(Locale.Lookup(row.Name) .. " (" .. row.Cost .. ")")
        inst.Button:SetToolTipString(Locale.Lookup(row.Description or ""))
        inst.Button:SetDisabled(whispers < row.Cost)
        local optionType = row.PrepOptionType
        inst.Button:RegisterCallback(Mouse.eLClick, function() OnOptionClicked(optionType) end)
    end
    Controls.OptionStack:CalculateSize()
end

local function Initialize()
    Controls.PingButton:RegisterCallback(Mouse.eLClick, OnPingClicked)
    Controls.InvestigateButton:RegisterCallback(Mouse.eLClick, OnInvestigateClicked)
    Controls.SanityPurgeButton:RegisterCallback(Mouse.eLClick, OnSanityPurgeClicked)
    Controls.SealRiftButton:RegisterCallback(Mouse.eLClick, OnSealRiftClicked)
    Events.LoadScreenClose.Add(Refresh)
    Events.LocalPlayerTurnBegin.Add(Refresh)
    Events.PlayerOperationComplete.Add(Refresh)
    Events.GameCoreEventPublishComplete.Add(Refresh)
end

Initialize()
