-- Notifications and progress bar.

local truthy = HUD.truthy

local TYPES = {
    success = 'success', error = 'error', info = 'info', warning = 'warning',
    inform = 'info', primary = 'info',
}

local pending = {} -- notifications sent before the NUI page was ready
local progress = nil

---------------------------------------------------------------------------
-- Notifications
---------------------------------------------------------------------------

local function notify(kind, message, duration, title)
    if message == nil then return end
    duration = tonumber(duration) or 5000
    if duration > 0 and duration < 100 then duration = duration * 1000 end -- accept seconds too

    local data = {
        type = TYPES[kind] or 'info',
        message = tostring(message),
        title = title and tostring(title) or nil,
        duration = math.floor(math.max(1000, math.min(duration, 60000))),
    }

    if HUD.uiReady then
        HUD.send('notify', data)
    elseif #pending < 20 then
        pending[#pending + 1] = data
    end
end

HUD.notify = notify

function HUD.flushNotifications()
    for i = 1, #pending do HUD.send('notify', pending[i]) end
    pending = {}
end

---------------------------------------------------------------------------
-- Progress bar
---------------------------------------------------------------------------

local function finishProgress(completed)
    local current = progress
    if not current then return end
    progress = nil

    local ped = PlayerPedId()
    if current.animated then ClearPedTasks(ped) end
    if current.freeze then FreezeEntityPosition(ped, false) end
    if current.prop then DeleteEntity(current.prop) end

    HUD.send('progressEnd', { cancelled = not completed })

    local callback
    if completed then callback = current.onFinish else callback = current.onCancel end
    if callback then callback() end
end

local function playAnimation(current, animation, length)
    local ped = PlayerPedId()
    if animation.type == 'Scenario' and animation.Scenario then
        TaskStartScenarioInPlace(ped, animation.Scenario, 0, true)
        current.animated = true
    elseif animation.dict and animation.lib then
        RequestAnimDict(animation.dict)
        local timeout = GetGameTimer() + 3000
        while not truthy(HasAnimDictLoaded(animation.dict)) and GetGameTimer() < timeout do Wait(10) end
        if progress ~= current then return end
        TaskPlayAnim(ped, animation.dict, animation.lib, 4.0, 4.0, length, animation.flag or 1, 0.0, false, false, false)
        RemoveAnimDict(animation.dict)
        current.animated = true
    end
end

local function attachProp(current, prop)
    local model = type(prop.model) == 'string' and GetHashKey(prop.model) or prop.model
    if not truthy(IsModelInCdimage(model)) then return end

    RequestModel(model)
    local timeout = GetGameTimer() + 3000
    while not truthy(HasModelLoaded(model)) and GetGameTimer() < timeout do Wait(10) end
    if progress ~= current then return end

    local ped = PlayerPedId()
    local coords = prop.coords or { x = 0.0, y = 0.0, z = 0.0 }
    local rotation = prop.rotation or { x = 0.0, y = 0.0, z = 0.0 }
    current.prop = CreateObject(model, 0.0, 0.0, 0.0, true, true, false)
    AttachEntityToEntity(current.prop, ped, GetPedBoneIndex(ped, prop.bone or 57005),
        coords.x, coords.y, coords.z, rotation.x, rotation.y, rotation.z,
        true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
end

-- Same arguments as esx_progressbar:
--   message, length in ms, { animation = { type, dict, lib, Scenario }, FreezePlayer, onFinish, onCancel }
-- plus optional prop = { model, bone, coords, rotation } and canCancel = false.
-- Returns false if another progress bar is running.
local function startProgress(message, length, options)
    if progress then return false end
    options = options or {}
    length = math.max(100, math.floor(tonumber(length) or 3000))

    local current = {
        finishAt = GetGameTimer() + length,
        freeze = options.FreezePlayer == true or options.freeze == true,
        canCancel = options.canCancel ~= false,
        onFinish = options.onFinish,
        onCancel = options.onCancel,
    }
    progress = current

    if current.freeze then FreezeEntityPosition(PlayerPedId(), true) end
    HUD.send('progressStart', { label = tostring(message or ''), duration = length, canCancel = current.canCancel })

    CreateThread(function()
        if options.animation then playAnimation(current, options.animation, length) end
        if progress == current and options.prop and options.prop.model then attachProp(current, options.prop) end

        while progress == current do
            if truthy(IsEntityDead(PlayerPedId())) then
                finishProgress(false)
            elseif GetGameTimer() >= current.finishAt then
                finishProgress(true)
            else
                Wait(50)
            end
        end
    end)

    return true
end

HUD.progress = startProgress

local function cancelProgress()
    finishProgress(false)
end

RegisterCommand('rshud_cancel', function()
    if progress and progress.canCancel then cancelProgress() end
end, false)
RegisterKeyMapping('rshud_cancel', 'HUD: cancel progress bar', 'keyboard', Config.ProgressCancelKey)

---------------------------------------------------------------------------
-- Exports and events
---------------------------------------------------------------------------

-- exports['rs-hud']:Notify('success', 'Saved', 5000, 'Title')
exports('Notify', notify)
exports('Progressbar', startProgress)
exports('CancelProgressbar', cancelProgress)
exports('IsProgressActive', function() return progress ~= nil end)

-- TriggerClientEvent('rs-hud:notify', source, 'success', 'Saved', 5000, 'Title')
RegisterNetEvent('rs-hud:notify', notify)

AddEventHandler('onResourceStop', function(stopping)
    if stopping == GetCurrentResourceName() then
        cancelProgress() -- never leave the player frozen
    end
end)
