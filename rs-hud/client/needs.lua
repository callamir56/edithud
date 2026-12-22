-- Built-in hunger and thirst, client side. server/needs.lua keeps the values; this
-- file shows them, answers the esx_status client events so other scripts keep
-- working, plays the eating animation and hurts a starving player.

if not Config.Needs.enabled then return end

local ESX = exports['es_extended']:getSharedObject()
local truthy = HUD.truthy

local NAMES = { hunger = true, thirst = true }

-- left hand bone and the prop positions for eating and drinking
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

local values = nil -- { hunger, thirst } from 0 to 1000000, once the server sends them

RegisterNetEvent('rs-hud:needs:update', function(hunger, thirst)
    values = { hunger = hunger, thirst = thirst }
    HUD.builtinNeeds = true
    -- rounded up, so a ring only shows 0% when it is really empty
    HUD.needs.hunger = math.ceil(hunger / 10000 - 0.001)
    HUD.needs.thirst = math.ceil(thirst / 10000 - 0.001)
end)

local function request()
    TriggerServerEvent('rs-hud:needs:request')
end

RegisterNetEvent('esx:playerLoaded', request)

RegisterNetEvent('esx:onPlayerLogout', function()
    values = nil
end)

CreateThread(function()
    if ESX.IsPlayerLoaded() then request() end -- resource restarted mid-session
end)

---------------------------------------------------------------------------
-- esx_status / esx_basicneeds client events
---------------------------------------------------------------------------

local function change(name, value, absolute)
    if values and NAMES[name] and type(value) == 'number' then
        TriggerServerEvent('rs-hud:needs:change', name, value, absolute)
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

RegisterNetEvent('rs-hud:needs:heal', healPed)

-- sent by death and admin scripts; if esx_basicneeds runs, it handles these itself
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

---------------------------------------------------------------------------
-- Eating and drinking (items from Config.Needs.items)
---------------------------------------------------------------------------

RegisterNetEvent('rs-hud:needs:consume', function(name)
    local item = Config.Needs.items[name]
    if not item then return end
    local drink = (item.thirst or 0) > (item.hunger or 0)
    local preset = drink and DRINK or EAT

    local function report(finished)
        TriggerServerEvent('rs-hud:needs:consumed', name, finished)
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

---------------------------------------------------------------------------
-- Starving, warnings and respawn
---------------------------------------------------------------------------

local regenOff = false

-- es_extended can switch health regeneration off; restore whatever it chose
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

    -- a warning when a need gets low, and every minute while it is empty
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
            if wasDead and not dead then TriggerServerEvent('rs-hud:needs:respawn') end
            wasDead = dead

            if not dead then
                local now = GetGameTimer()
                warn('hunger', now)
                warn('thirst', now)
                starving = values.hunger <= 0 or values.thirst <= 0
            end
        end

        if starving then
            -- otherwise GTA heals part of it back
            SetPlayerHealthRechargeMultiplier(PlayerId(), 0.0)
            regenOff = true
            local now = GetGameTimer()
            lastHit = lastHit or now -- the first hit comes after one interval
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
