-- Core: ESX session, settings, visibility and the player status rings.

local ESX = exports['es_extended']:getSharedObject()

HUD = {
    loaded = false,       -- an ESX character is loaded
    uiReady = false,      -- the NUI page has said hello
    hidden = false,       -- hidden by /togglehud or an export
    settingsOpen = false,
    visible = false,
    inVehicle = false,    -- kept up to date by client/vehicle.lua
    radio = {},           -- vi_radio state, kept up to date by the handler below
    needs = {},           -- hunger / thirst / drunk in percent
    builtinNeeds = false, -- true once server/needs.lua sends hunger and thirst
    settings = nil,
}

local KVP_KEY = 'rs-hud:settings'
local sent = {}
local radioActive = false
local oxygenPeak = 10.0

function L(key)
    local strings = Locales[Config.Locale] or Locales.en
    return strings[key] or Locales.en[key] or key
end

-- BOOL natives can come back as true or 1
function HUD.truthy(value)
    return value == true or value == 1
end

function HUD.percent(value, max)
    if not value or not max or max <= 0 then return 0 end
    local percent = math.floor(value / max * 100 + 0.5)
    return math.max(0, math.min(100, percent))
end

local truthy, percent = HUD.truthy, HUD.percent

function HUD.send(action, data)
    SendNUIMessage({ action = action, data = data or {} })
end

-- Sends `data` only if it differs from the last message with the same action.
function HUD.push(action, data)
    local last = sent[action]
    if last then
        local same = true
        for key, value in pairs(data) do
            if last[key] ~= value then same = false break end
        end
        if same then
            for key in pairs(last) do
                if data[key] == nil then same = false break end
            end
        end
        if same then return end
    end
    sent[action] = data
    HUD.send(action, data)
end

function HUD.resync()
    sent = {}
end

---------------------------------------------------------------------------
-- Settings (saved per player with KVP)
---------------------------------------------------------------------------

local function defaultSettings()
    local settings = {
        units = Config.Defaults.units == 'mph' and 'mph' or 'kmh',
        card = Config.Defaults.card ~= false,
        info = Config.Defaults.info ~= false,
        weapon = Config.Defaults.weapon ~= false,
        location = Config.Defaults.location ~= false,
        gang = Config.Defaults.gang ~= false,
        lowOnly = Config.Defaults.lowOnly == true,
        colors = {},
    }
    for name, color in pairs(Config.Colors) do settings.colors[name] = color end
    return settings
end

-- Puts saved values over the defaults and drops anything malformed.
local function mergeSettings(saved)
    local settings = defaultSettings()
    if type(saved) ~= 'table' then return settings end

    if saved.units == 'kmh' or saved.units == 'mph' then settings.units = saved.units end
    for _, key in ipairs({ 'card', 'info', 'weapon', 'location', 'gang', 'lowOnly' }) do
        if type(saved[key]) == 'boolean' then settings[key] = saved[key] end
    end
    if type(saved.colors) == 'table' then
        for name in pairs(settings.colors) do
            local color = saved.colors[name]
            if type(color) == 'string' and color:match('^#%x%x%x%x%x%x$') then
                settings.colors[name] = color
            end
        end
    end
    return settings
end

local function loadSettings()
    local raw = GetResourceKvpString(KVP_KEY)
    if not raw then return defaultSettings() end
    local ok, saved = pcall(json.decode, raw)
    return mergeSettings(ok and saved or nil)
end

function HUD.openSettings()
    if not HUD.loaded or not HUD.uiReady or HUD.settingsOpen then return end
    if HUD.radio.panelOpen then return end -- the radio panel has the mouse
    HUD.settingsOpen = true
    SetNuiFocus(true, true)
    HUD.send('openSettings')
    HUD.updateVisibility()
end

function HUD.closeSettings()
    HUD.settingsOpen = false
    SetNuiFocus(false, false)
    HUD.send('closeSettings')
    HUD.updateVisibility()
end

---------------------------------------------------------------------------
-- Visibility
---------------------------------------------------------------------------

local function shouldShow()
    if not HUD.loaded then return false end
    if HUD.settingsOpen then return true end
    if HUD.radio.panelOpen then return false end -- vi_radio's On Demand panel is up
    if HUD.hidden or truthy(IsPauseMenuActive()) or truthy(IsScreenFadedOut()) then return false end
    if Config.HideWhenInventoryOpen and LocalPlayer.state.invOpen then return false end
    return true
end

function HUD.updateVisibility()
    HUD.visible = shouldShow()
    -- the overlay (notifications, progress bar) only hides behind the pause menu
    HUD.push('visibility', { hud = HUD.visible, overlay = not truthy(IsPauseMenuActive()) })
end

function HUD.setHidden(hidden)
    HUD.hidden = hidden == true
    HUD.updateVisibility()
end

---------------------------------------------------------------------------
-- Status rings
---------------------------------------------------------------------------

local function readStatus()
    local ped, player = PlayerPedId(), PlayerId()
    local proximity = LocalPlayer.state.proximity -- pma-voice

    local status = {
        id = GetPlayerServerId(player),
        -- peds die at 100 health; female peds max out at 175 instead of 200
        health = percent(GetEntityHealth(ped) - 100, GetEntityMaxHealth(ped) - 100),
        armor = percent(GetPedArmour(ped), 100),
        stamina = percent(100 - GetPlayerSprintStaminaRemaining(player), 100),
        hunger = HUD.needs.hunger,
        thirst = HUD.needs.thirst,
        drunk = HUD.needs.drunk,
        voice = percent(proximity and proximity.index or 2, Config.VoiceModes),
        talking = truthy(NetworkIsPlayerTalking(player)),
        radio = radioActive,
    }

    if truthy(IsPedSwimmingUnderWater(ped)) then
        local remaining = GetPlayerUnderwaterTimeRemaining(player)
        -- scuba gear raises the limit, so scale against the highest value seen
        oxygenPeak = math.max(oxygenPeak, remaining)
        status.oxygen = percent(remaining, oxygenPeak)
    end

    return status
end

local function readLayout()
    local layout = HUD.mapRect()
    -- percent of the screen kept free on each side
    layout.safe = math.floor((1.0 - GetSafeZoneSize()) * 5000 + 0.5) / 100
    return layout
end

CreateThread(function()
    while true do
        local wait = 500
        if HUD.uiReady then
            HUD.updateVisibility()
            if HUD.loaded then
                wait = 200
                if HUD.visible then
                    HUD.push('layout', readLayout())
                    HUD.push('status', readStatus())
                end
                HUD.updateRadar()
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('esx_status:onTick', function(statuses)
    if HUD.builtinNeeds then return end
    for i = 1, #statuses do
        local status = statuses[i]
        local name = status.name
        if name == 'hunger' or name == 'thirst' or name == 'drunk' then
            local value = math.floor((status.percent or (status.val or 0) / 10000) + 0.5)
            if name == 'drunk' and value <= 0 then value = nil end
            HUD.needs[name] = value
        end
    end
end)

-- esx_status with Config.Display = true shows its own bars again on load and after
-- the pause menu; hide them once it is done
AddEventHandler('esx_status:setDisplay', function(value)
    if (tonumber(value) or 0) <= 0 then return end
    Wait(0)
    TriggerEvent('esx_status:setDisplay', 0.0)
end)

AddEventHandler('pma-voice:radioActive', function(active)
    radioActive = truthy(active)
end)

-- vi_radio pushes its state here whenever the wheel, the mute or On Demand
-- changes. This is the whole sync between the two resources: the minimap
-- stays hidden while the wheel is open (client/minimap.lua), the HUD hides
-- behind the On Demand panel, and the page dims the side panels a little
-- while the wheel is up instead of both UIs fighting for attention.
AddEventHandler('rs-hud:radioState', function(state)
    if Config.RadioSync == false or type(state) ~= 'table' then return end

    HUD.radio = {
        wheelOpen = state.wheelOpen == true,
        panelOpen = state.panelOpen == true,
        muted = state.muted == true,
        onDemand = state.onDemand == true,
        station = type(state.station) == 'string' and state.station or nil,
        title = type(state.title) == 'string' and state.title or nil,
        artist = type(state.artist) == 'string' and state.artist or nil,
    }

    if HUD.radio.panelOpen and HUD.settingsOpen then HUD.closeSettings() end
    if HUD.uiReady then HUD.send('radioState', HUD.radio) end
    if HUD.updateRadar then HUD.updateRadar() end
    HUD.updateVisibility()
end)

-- vi_radio asks for this before it takes the mouse for its own panel, so the
-- two NUI focuses never collide.
AddEventHandler('rs-hud:closeSettings', function()
    if HUD.settingsOpen then HUD.closeSettings() end
end)

---------------------------------------------------------------------------
-- ESX session
---------------------------------------------------------------------------

local function onLoaded()
    HUD.loaded = true
    HUD.resync()
    TriggerEvent('esx_status:setDisplay', 0.0) -- hide esx_status' own bars
    HUD.loadMinimap()
end

RegisterNetEvent('esx:playerLoaded', function()
    onLoaded()
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    HUD.loaded = false
    HUD.needs = {}
    HUD.radio = {}
    HUD.builtinNeeds = false
    if HUD.settingsOpen then HUD.closeSettings() end
    HUD.updateVisibility()
    DisplayRadar(false)
end)

-- resource restarted while already playing
CreateThread(function()
    if ESX.IsPlayerLoaded() then onLoaded() end
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------

RegisterNUICallback('uiReady', function(_, cb)
    cb('ok')
    HUD.uiReady = true
    HUD.settings = HUD.settings or loadSettings()
    HUD.send('init', {
        rtl = Config.Locale == 'fa',
        strings = Locales[Config.Locale] or Locales.en,
        server = { name = Config.ServerName, discord = Config.Discord, logo = Config.Logo },
        settings = HUD.settings,
        defaults = defaultSettings(),
        lowThreshold = Config.Defaults.lowThreshold,
        cancelKey = Config.ProgressCancelKey,
        currency = Config.Currency,
        hideIdle = Config.HideIdleStats == true,
        radio = HUD.radio,
    })
    HUD.resync()
    HUD.updateVisibility()
    HUD.flushNotifications()
end)

RegisterNUICallback('saveSettings', function(data, cb)
    HUD.settings = mergeSettings(data)
    SetResourceKvp(KVP_KEY, json.encode(HUD.settings))
    cb('ok')
end)

RegisterNUICallback('closeSettings', function(_, cb)
    HUD.closeSettings()
    cb('ok')
end)

---------------------------------------------------------------------------
-- Commands, events and exports
---------------------------------------------------------------------------

RegisterCommand(Config.SettingsCommand, function()
    HUD.openSettings()
end, false)

RegisterCommand(Config.ToggleCommand, function()
    HUD.setHidden(not HUD.hidden)
end, false)

-- TriggerClientEvent('rs-hud:toggle', source, false)
RegisterNetEvent('rs-hud:toggle', function(show)
    HUD.setHidden(show == false)
end)

-- exports['rs-hud']:ToggleHud(false); without an argument it flips
exports('ToggleHud', function(show)
    if show == nil then show = HUD.hidden end
    HUD.setHidden(not show)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if HUD.settingsOpen then SetNuiFocus(false, false) end
    HUD.restoreMinimap()
    if HUD.loaded then DisplayRadar(true) end
end)
