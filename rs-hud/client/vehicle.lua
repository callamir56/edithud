-- Speedometer, fuel and seatbelt.

local truthy, percent = HUD.truthy, HUD.percent

local FUEL_RESOURCES = { 'ox_fuel', 'LegacyFuel', 'cdn-fuel', 'okokGasStation' }
-- motorcycles, bicycles, boats, helicopters, planes and trains have no belt
local NO_BELT_CLASSES = { [8] = true, [13] = true, [14] = true, [15] = true, [16] = true, [21] = true }
local BICYCLE_CLASS = 13

local vehicle = 0
local vehicleClass = -1
local fuelSource = 'native'
local hasBelt = false
local belted = false
local signal = nil    -- 'left' or 'right' while a turn signal is on
local signalOn = false -- blink phase of the car indicators

---------------------------------------------------------------------------
-- Seatbelt
---------------------------------------------------------------------------

local function applyWindscreen(ped)
    -- ped config flag 32 = may fly through the windscreen
    -- (needs `setr game_enableFlyThroughWindscreen true` in server.cfg)
    SetPedConfigFlag(ped, 32, not belted)
    if not belted then
        SetFlyThroughWindscreenParams(Config.Seatbelt.ejectSpeed / 3.6, 1.0, 17.0, 10.0)
    end
end

local function setSeatbelt(state)
    state = state == true
    if not hasBelt or state == belted then return end
    belted = state
    applyWindscreen(PlayerPedId())
    HUD.send('sound', { name = belted and 'buckle' or 'unbuckle' })
end

if Config.Seatbelt.enabled then
    RegisterCommand('rshud_seatbelt', function()
        if truthy(IsPauseMenuActive()) then return end
        setSeatbelt(not belted)
    end, false)
    RegisterKeyMapping('rshud_seatbelt', 'HUD: toggle seatbelt', 'keyboard', Config.Seatbelt.key)

    CreateThread(function()
        while true do
            if belted and Config.Seatbelt.blockExit then
                DisableControlAction(0, 75, true) -- exit vehicle
                DisableControlAction(27, 75, true)
                if truthy(IsDisabledControlJustPressed(0, 75)) then
                    HUD.notify('warning', L('seatbelt_exit'), 2500)
                end
                Wait(0)
            else
                Wait(250)
            end
        end
    end)
end

exports('IsSeatbeltOn', function() return belted end)
exports('SetSeatbelt', setSeatbelt)

---------------------------------------------------------------------------
-- Readings
---------------------------------------------------------------------------

local function findFuelSource()
    if Config.FuelSystem ~= 'auto' then return Config.FuelSystem end
    for _, name in ipairs(FUEL_RESOURCES) do
        if GetResourceState(name) == 'started' then return name end
    end
    return 'native'
end

local function readFuel(veh)
    if fuelSource == 'none' then return nil end
    local level
    if fuelSource == 'ox_fuel' then
        level = Entity(veh).state.fuel
    elseif fuelSource ~= 'native' then
        local ok, value = pcall(function() return exports[fuelSource]:GetFuel(veh) end)
        if ok then level = value end
    end
    return percent(tonumber(level) or GetVehicleFuelLevel(veh), 100)
end

local function readDetails(veh)
    local _, lightsOn, highBeams = GetVehicleLightsState(veh)
    local lockStatus = GetVehicleDoorLockStatus(veh)
    return {
        engine = truthy(GetIsVehicleEngineRunning(veh)),
        engineDamaged = GetVehicleEngineHealth(veh) < 400.0,
        locked = lockStatus ~= 0 and lockStatus ~= 1,
        lights = truthy(highBeams) and 2 or (truthy(lightsOn) and 1 or 0),
        fuel = readFuel(veh),
    }
end

local function readDashboard(veh, details)
    local speed = GetEntitySpeed(veh) -- metres per second; the UI converts to km/h or mph
    local gear = GetVehicleCurrentGear(veh)

    local data = {
        show = true,
        speed = math.floor(speed * 10 + 0.5) / 10,
        rpm = details.engine and percent(GetVehicleCurrentRpm(veh), 1.0) or 0,
        gear = speed < 0.5 and 'N' or (gear == 0 and 'R' or tostring(gear)),
        bicycle = vehicleClass == BICYCLE_CLASS,
        engine = details.engine,
        engineDamaged = details.engineDamaged,
        locked = details.locked,
        lights = details.lights,
        fuel = details.fuel,
        signal = signal,
    }

    if hasBelt then
        data.belt = belted
        data.beltWarn = not belted and speed * 3.6 > Config.Seatbelt.warnSpeed
    end

    return data
end

---------------------------------------------------------------------------
-- Main loop
---------------------------------------------------------------------------

local function enterVehicle(veh, ped)
    vehicle = veh
    vehicleClass = GetVehicleClass(veh)
    fuelSource = vehicleClass == BICYCLE_CLASS and 'none' or findFuelSource()
    belted = false
    signal, signalOn = nil, false
    hasBelt = Config.Seatbelt.enabled and not NO_BELT_CLASSES[vehicleClass]
    if hasBelt then applyWindscreen(ped) end
    HUD.inVehicle = true
end

local function leaveVehicle()
    if vehicle ~= 0 then
        SetVehicleIndicatorLights(vehicle, 0, false)
        SetVehicleIndicatorLights(vehicle, 1, false)
    end
    signal, signalOn = nil, false
    vehicle = 0
    belted = false
    hasBelt = false
    HUD.inVehicle = false
    HUD.push('vehicle', { show = false })
end

CreateThread(function()
    local tick, details = 0, nil

    while true do
        local wait = 500
        local ped = PlayerPedId()
        local current = HUD.loaded and GetVehiclePedIsIn(ped, false) or 0

        if current ~= vehicle then
            if current == 0 then
                leaveVehicle()
            else
                enterVehicle(current, ped)
                tick = 0
            end
            HUD.updateRadar()
        end

        if vehicle ~= 0 then
            wait = 80
            if belted and truthy(IsEntityDead(ped)) then belted = false end

            if HUD.visible then
                -- the slower readings refresh about twice a second
                if tick % 6 == 0 then
                    details = readDetails(vehicle)
                end
                HUD.push('vehicle', readDashboard(vehicle, details))
                tick = tick + 1
            else
                tick = 0
            end
        end

        Wait(wait)
    end
end)

---------------------------------------------------------------------------
-- Turn signals
---------------------------------------------------------------------------

local function applySignalLights()
    if vehicle == 0 then return end
    SetVehicleIndicatorLights(vehicle, 0, signal == 'left' and signalOn)
    SetVehicleIndicatorLights(vehicle, 1, signal == 'right' and signalOn)
end

local function toggleSignal(side)
    if not Config.TurnSignals.enabled or vehicle == 0 or not HUD.loaded then return end
    if truthy(IsPauseMenuActive()) then return end
    -- only the driver gets to signal
    if GetPedInVehicleSeat(vehicle, -1) ~= PlayerPedId() then return end

    -- the same key again turns the signal off
    if signal == side then
        signal = nil
    else
        signal = side
    end
    signalOn = signal ~= nil
    applySignalLights()
end

if Config.TurnSignals.enabled then
    RegisterCommand('rshud_signal_left', function() toggleSignal('left') end, false)
    RegisterCommand('rshud_signal_right', function() toggleSignal('right') end, false)
    RegisterKeyMapping('rshud_signal_left', 'HUD: left turn signal', 'keyboard', Config.TurnSignals.leftKey)
    RegisterKeyMapping('rshud_signal_right', 'HUD: right turn signal', 'keyboard', Config.TurnSignals.rightKey)

    CreateThread(function()
        while true do
            if signal and vehicle ~= 0 then
                signalOn = not signalOn
                applySignalLights()
                Wait(Config.TurnSignals.blinkMs)
            else
                Wait(200)
            end
        end
    end)
end
