--Create Team Dev Karimi
if not Config.VehicleMenu.enabled then return end

local DOORS = { 0, 1, 2, 3, 4, 5 }
local open = false

local function currentVehicle()
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    return veh ~= 0 and veh or 0
end

local function doorOpen(veh, door)
    return GetVehicleDoorAngleRatio(veh, door) > 0.05
end

local function menuPayload(veh)
    local doors = {}
    for i = 1, #DOORS do
        local door = DOORS[i]
        doors[tostring(door)] = doorOpen(veh, door)
    end

    local label = GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(veh)))
    if label == 'NULL' then label = '' end

    return {
        open = true,
        engine = HUD.truthy(GetIsVehicleEngineRunning(veh)),
        doors = doors,
        label = label,
    }
end

function HUD.vehMenuClose()
    if not open then return end
    open = false
    HUD.vehMenuActive = false
    SetNuiFocus(false, false)
    HUD.send('vehmenu', { open = false })
end

local function refresh()
    local veh = currentVehicle()
    if veh == 0 then
        HUD.vehMenuClose()
        return
    end
    HUD.send('vehmenu', menuPayload(veh))
end

function HUD.vehMenuOpen()
    if open or not HUD.loaded or not HUD.uiReady then return end

    local veh = currentVehicle()
    if veh == 0 then return end

    if HUD.settingsOpen then HUD.closeSettings() end
    if HUD.radio and HUD.radio.panelOpen then return end

    open = true
    HUD.vehMenuActive = true
    SetNuiFocus(true, true)
    refresh()
end

local function toggle()
    if open then
        HUD.vehMenuClose()
    else
        HUD.vehMenuOpen()
    end
end

local function toggleDoor(veh, door)
    if doorOpen(veh, door) then
        SetVehicleDoorShut(veh, door, false)
    else
        SetVehicleDoorOpen(veh, door, false, false)
    end
end

local function toggleEngine(veh)
    if HUD.truthy(GetIsVehicleEngineRunning(veh)) then
        SetVehicleEngineOn(veh, false, true, true)
    else
        SetVehicleEngineOn(veh, true, true, false)
    end
end

RegisterNUICallback('vehAction', function(data, cb)
    local action = type(data) == 'table' and data.action or nil
    local veh = currentVehicle()

    if open and veh ~= 0 and type(action) == 'string' then
        if action == 'engine' then
            toggleEngine(veh)
        else
            local door = tonumber(action:match('^door_(%d)$'))
            if door and door >= 0 and door <= 5 then toggleDoor(veh, door) end
        end
        refresh()
    end

    cb({ ok = true })
end)

RegisterNUICallback('vehClose', function(_, cb)
    HUD.vehMenuClose()
    cb({ ok = true })
end)

RegisterCommand('P_hud_vehmenu', toggle, false)
RegisterKeyMapping('P_hud_vehmenu', 'HUD: vehicle menu', 'keyboard', Config.VehicleMenu.key)

RegisterCommand(Config.VehicleMenu.command or 'vehmenu', toggle, false)

CreateThread(function()
    while true do
        if open then
            local ped = PlayerPedId()
            if currentVehicle() == 0 or HUD.truthy(IsEntityDead(ped)) then
                HUD.vehMenuClose()
            else
                refresh()
            end
            Wait(250)
        else
            Wait(400)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)
