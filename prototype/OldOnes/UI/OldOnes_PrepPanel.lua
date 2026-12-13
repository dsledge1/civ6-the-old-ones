-- =====================================================================================
-- The Old Ones - preparation panel v2 (UI context "InGame"). UNTESTED.
-- UI code runs only on the local machine. It must NEVER change game state directly.
-- Every action is sent as a player operation:
--     UI.RequestPlayerOperation(localPlayer, PlayerOperations.EXECUTE_SCRIPT, { OnStart = "<GameEventName>", ... })
-- which the engine replicates to all machines and delivers to GameEvents.<GameEventName>(playerID, params)
-- in the gameplay script. Params must be a FLAT table of numbers/strings (nested tables crashed the game).
-- Everything shown here is read-only display of synced Game/Player properties.
-- =====================================================================================
include("InstanceManager")

local OO_CIV = "CIVILIZATION_OLDONES"
local DEBUG_PING_FOR_EVERYONE = true   -- risk C test: show the Ping button to every player. Set false for real games.

local m_OptionIM = InstanceManager:new("OptionInstance", "Button", Controls.OptionStack)

local function LocalID() return Game.GetLocalPlayer() end

local function IsLocalOldOnes()
    local id = LocalID()
    if id == nil or id < 0 then return false end
    local cfg = PlayerConfigurations[id]
    return cfg ~= nil and cfg:GetCivilizationTypeName() == OO_CIV
end

local function OldOnesPlayerID()
    for i = 0, 62 do
        local cfg = PlayerConfigurations[i]
        if cfg ~= nil and cfg:GetCivilizationTypeName() == OO_CIV then return i end
    end
    return -1
end

local function RequestScript(eventName, params)
    params = params or {}
    params.OnStart = eventName
    UI.RequestPlayerOperation(LocalID(), PlayerOperations.EXECUTE_SCRIPT, params)
end

local function SelectedPlot()
    local unit = UI.GetHeadSelectedUnit()     -- TO VERIFY name (used by base UI files)
    if unit ~= nil then return unit:GetX(), unit:GetY() end
    return -1, -1
end

local function OnOptionClicked(optionType)
    local x, y = SelectedPlot()
    RequestScript("OldOnes_DoPrep", { OptionType = optionType, X = x, Y = y })
end

local function OnInvestigateClicked()
    local city = UI.GetHeadSelectedCity()     -- TO VERIFY name
    if city ~= nil then RequestScript("OldOnes_Investigate", { X = city:GetX(), Y = city:GetY() }) end
end

local m_PingNonce = 0
local function OnPingClicked()
    m_PingNonce = m_PingNonce + 1
    RequestScript("OldOnes_Ping", { Nonce = m_PingNonce })
end

local function Refresh()
    local show = IsLocalOldOnes()
    local ooID = OldOnesPlayerID()
    local awakened = (Game.GetProperty("OO_AWAKENED") or 0) == 1
    -- Other civs get an Investigate button once the Old Ones exist and haven't awakened.
    local showInvestigate = (not show) and ooID >= 0 and not awakened
    Controls.Root:SetHide(not (show or DEBUG_PING_FOR_EVERYONE or showInvestigate))
    Controls.OptionStack:SetHide(not show)
    Controls.InvestigateButton:SetHide(not showInvestigate)
    Controls.PingButton:SetHide(not DEBUG_PING_FOR_EVERYONE)
    Controls.PingButton:SetText("Ping (MP sync test): " .. tostring(Game.GetProperty("OO_PING_COUNT") or 0))
    if not show then Controls.Status:SetText(""); return end

    local pPlayer = Players[LocalID()]
    local whispers = pPlayer:GetProperty("OO_WHISPERS") or 0
    local dread = pPlayer:GetProperty("OO_DREAD") or 0
    local exposure = pPlayer:GetProperty("OO_EXPOSURE") or 0
    local hold = pPlayer:GetProperty("OO_CABAL_HOLD") or 0
    Controls.Status:SetText("Whispers " .. whispers .. "   Dread " .. dread .. "   Exposure " .. exposure ..
        "   Concord " .. hold .. (awakened and "   AWAKENED" or ""))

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
    Events.LoadScreenClose.Add(Refresh)
    Events.LocalPlayerTurnBegin.Add(Refresh)
    Events.PlayerOperationComplete.Add(Refresh)      -- may not fire for scripts
    Events.GameCoreEventPublishComplete.Add(Refresh) -- TO VERIFY; cheap way to refresh after any game-core change
end

Initialize()
