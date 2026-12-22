--Create Team Dev Karimi
if not Config.Needs.enabled then return end

local ESX = exports['es_extended']:getSharedObject()
local truthy = HUD.truthy

local NAMES = { hunger = true, thirst = true }

local EAT = {
    animation = { dict = 'mp_player_inteat@burger', lib = 'mp_player_int_eat_burger_fp', flag = 49 },
    prop = { model = 'prop_cs_burger_01', bone = 18905,
             coords = { x = 0.13, y = 0.05, z = 0.02 }, rotation = { x = -50.0, y = 16.0, z = 60.0 } },
}
local DRINK = {
    animation = { dict = 'mp_player_intdrink', lib = 'loop_bottle', flag = 49 },
    prop = { model = 'prop_ld_flow_bottle', bone = 18905,
             coords = { x = 0.12, y = 0.028, z = 0.001 }, rotation = { x = 10.0, y = 175.0, z = 0.0 } },
}

local values = nil

RegisterNetEvent('P_hud:needs:update', function(hunger, thirst)
    values = { hunger = hunger, thirst = thirst }
    HUD.builtinNeeds = true

    HUD.needs.hunger = math.ceil(hunger / 10000 - 0.001)
    HUD.needs.thirst = math.ceil(thirst / 10000 - 0.001)
end)

local function request()
    TriggerServerEvent('P_hud:needs:request')
end

RegisterNetEvent('esx:playerLoaded', request)

RegisterNetEvent('esx:onPlayerLogout', function()
    values = nil
end)

CreateThread(function()
    if ESX.IsPlayerLoaded() then request() end
end)

local function change(name, value, absolute)
    if values and NAMES[name] and type(value) == 'number' then
        TriggerServerEvent('P_hud:needs:change', name, value, absolute)
    end
end

RegisterNetEvent('esx_status:add', function(name, value)
    change(name, value)
end)

RegisterNetEvent('esx_status:remove', function(name, value)
    if type(value) == 'number' then change(name, -value) end
end)

RegisterNetEvent('esx_status:set', function(name, value)
    change(name, value, true)
end)

local function statusObject(name)
    local value = values[name]
    return { name = name, val = value, percent = value / 10000, getPercent = function() return value / 10000 end }
end

AddEventHandler('esx_status:getStatus', function(name, cb)
    if values and values[name] then cb(statusObject(name)) end
end)

AddEventHandler('esx_status:getAllStatus', function(cb)
    if values then cb({ statusObject('hunger'), statusObject('thirst') }) end
end)

local function healPed()
    local ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
end

RegisterNetEvent('P_hud:needs:heal', healPed)

AddEventHandler('esx_basicneeds:resetStatus', function()
    if GetResourceState('esx_basicneeds') == 'started' then return end
    change('hunger', 500000, true)
    change('thirst', 500000, true)
end)

RegisterNetEvent('esx_basicneeds:healPlayer', function()
    if GetResourceState('esx_basicneeds') == 'started' then return end
    change('hunger', 1000000, true)
    change('thirst', 1000000, true)
    healPed()
end)

RegisterNetEvent('P_hud:needs:consume', function(name)
    local item = Config.Needs.items[name]
    if not item then return end
    local drink = (item.thirst or 0) > (item.hunger or 0)
    local preset = drink and DRINK or EAT

    local function report(finished)
        TriggerServerEvent('P_hud:needs:consumed', name, finished)
    end

    local started = HUD.progress(L(drink and 'drinking' or 'eating'), item.usetime or 2500, {
        animation = preset.animation,
        prop = { model = item.prop or preset.prop.model, bone = preset.prop.bone,
                 coords = preset.prop.coords, rotation = preset.prop.rotation },
        onFinish = function() report(true) end,
        onCancel = function() report(false) end,
    })
    if not started then report(false) end
end)

local regenOff = false

local function defaultRegen()
    local ok, disabled = pcall(function() return ESX.GetConfig('DisableHealthRegeneration') end)
    return (ok and disabled) and 0.0 or 1.0
end

local function restoreRegen()
    if not regenOff then return end
    SetPlayerHealthRechargeMultiplier(PlayerId(), defaultRegen())
    regenOff = false
end

CreateThread(function()
    local stages, warnedAt = {}, {}
    local lastHit, wasDead = nil, false

    local function warn(name, now)
        local percent = values[name] / 10000
        local stage = percent <= 0 and 2 or (percent <= Config.Needs.warnPercent and 1 or 0)
        if stage > (stages[name] or 0) or (stage == 2 and now - (warnedAt[name] or 0) >= 60000) then
            HUD.notify(stage == 2 and 'error' or 'warning', L(name .. (stage == 2 and '_empty' or '_low')), 5000)
            warnedAt[name] = now
        end
        stages[name] = stage
    end

    while true do
        Wait(1000)
        local ped = PlayerPedId()
        local starving = false

        if HUD.loaded and values then
            local dead = truthy(IsPedDeadOrDying(ped, true)) or LocalPlayer.state.isDead == true
            if wasDead and not dead then TriggerServerEvent('P_hud:needs:respawn') end
            wasDead = dead

            if not dead then
                local now = GetGameTimer()
                warn('hunger', now)
                warn('thirst', now)
                starving = values.hunger <= 0 or values.thirst <= 0
            end
        end

        if starving then
            SetPlayerHealthRechargeMultiplier(PlayerId(), 0.0)
            regenOff = true
            local now = GetGameTimer()
            lastHit = lastHit or now
            if now - lastHit >= Config.Needs.damage.interval * 1000 then
                SetEntityHealth(ped, math.max(0, GetEntityHealth(ped) - Config.Needs.damage.amount))
                lastHit = now
            end
        else
            lastHit = nil
            restoreRegen()
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then restoreRegen() end
end)
