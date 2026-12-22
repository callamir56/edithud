-- Built-in hunger and thirst, server side.
--
-- Values run from 0 to 1,000,000 (the scale esx_status and ox_inventory use) and are
-- saved in the character's ESX metadata, so no database changes are needed.
-- The esx_status server events are answered here, so ox_inventory food, admin tools
-- and death scripts work without esx_status.

if not Config.Needs.enabled then return end

local ESX = exports['es_extended']:getSharedObject()

local MAX = 1000000
local META = 'rshud_needs'
local TICK = 10 -- seconds between updates
local NAMES = { 'hunger', 'thirst' }

local players = {} -- [source] = { hunger = n, thirst = n }
local using = {}   -- [source] = { name, at } while an item from Config.Needs.items is used

local function locale(key)
    local strings = Locales[Config.Locale] or Locales.en
    return strings[key] or Locales.en[key] or key
end

-- a running esx_status does the job instead (rs-hud's stand-in in bridge/ does not count)
local function active()
    local state = GetResourceState('esx_status')
    if state ~= 'started' and state ~= 'starting' then return true end
    return GetResourceMetadata('esx_status', 'rs_hud_bridge', 0) == 'yes'
end

local function clamp(value)
    return math.max(0, math.min(MAX, value))
end

local function isNumber(value)
    return type(value) == 'number' and value == value -- rejects NaN
end

local function sync(src)
    local values = players[src]
    TriggerClientEvent('rs-hud:needs:update', src, values.hunger, values.thirst)
end

local function save(src)
    local xPlayer = ESX.GetPlayerFromId(src)
    local values = players[src]
    if xPlayer and values then
        xPlayer.setMeta(META, { hunger = math.floor(values.hunger), thirst = math.floor(values.thirst) })
    end
end

local function loadPlayer(src, xPlayer)
    xPlayer = xPlayer or ESX.GetPlayerFromId(src)
    if not xPlayer then return end
    local meta = xPlayer.getMeta() or {}
    local saved = type(meta[META]) == 'table' and meta[META] or {}
    local start = MAX * Config.Needs.startPercent / 100
    players[src] = {
        hunger = clamp(tonumber(saved.hunger) or start),
        thirst = clamp(tonumber(saved.thirst) or start),
    }
    sync(src)
end

local function change(src, name, value, absolute)
    local values = players[src]
    if not values or not values[name] or not isNumber(value) or not active() then return end
    values[name] = clamp(absolute and value or values[name] + value)
    sync(src)
    save(src)
end

local function refill(src)
    change(src, 'hunger', MAX, true)
    change(src, 'thirst', MAX, true)
    TriggerClientEvent('rs-hud:needs:heal', src)
end

---------------------------------------------------------------------------
-- Session
---------------------------------------------------------------------------

AddEventHandler('esx:playerLoaded', function(src, xPlayer)
    if active() then loadPlayer(src, xPlayer) end
end)

AddEventHandler('esx:playerDropped', function(src)
    if players[src] then save(src) end
    players[src], using[src] = nil, nil
end)

RegisterNetEvent('rs-hud:needs:request', function()
    local src = source
    if not active() then return end
    if players[src] then sync(src) else loadPlayer(src) end
end)

-- the client passes on esx_status client events (same trust level as esx_status)
RegisterNetEvent('rs-hud:needs:change', function(name, value, absolute)
    change(source, name, value, absolute == true)
end)

RegisterNetEvent('rs-hud:needs:respawn', function()
    local src = source
    local values = players[src]
    if not values then return end
    local floor = MAX * Config.Needs.respawnPercent / 100
    for _, name in ipairs(NAMES) do
        if values[name] < floor then change(src, name, floor, true) end
    end
end)

---------------------------------------------------------------------------
-- esx_status server events (ox_inventory, admin menus, death scripts)
---------------------------------------------------------------------------

AddEventHandler('esx_status:add', function(src, name, value)
    change(tonumber(src), name, value)
end)

AddEventHandler('esx_status:remove', function(src, name, value)
    if isNumber(value) then change(tonumber(src), name, -value) end
end)

AddEventHandler('esx_status:set', function(src, name, value)
    change(tonumber(src), name, value, true)
end)

AddEventHandler('esx_status:getStatus', function(src, name, cb)
    local values = players[tonumber(src)]
    if values and values[name] and active() then
        cb({ name = name, val = values[name], percent = values[name] / 10000 })
    end
end)

AddEventHandler('txAdmin:events:healedPlayer', function(data)
    if GetInvokingResource() ~= 'monitor' or type(data) ~= 'table' or not active() then return end
    if data.id == -1 then
        for src in pairs(players) do refill(src) end
    elseif tonumber(data.id) then
        refill(tonumber(data.id))
    end
end)

---------------------------------------------------------------------------
-- Items from Config.Needs.items
-- (items with client.status in ox_inventory are handled by ox_inventory itself)
---------------------------------------------------------------------------

-- the client plays the animation first; the item is taken when it finishes
local function useItem(src, name)
    if not players[src] or not active() then return end
    local current = using[src]
    if current and GetGameTimer() - current.at < 30000 then return end
    using[src] = { name = name, at = GetGameTimer() }
    TriggerClientEvent('rs-hud:needs:consume', src, name)
end

RegisterNetEvent('rs-hud:needs:consumed', function(name, finished)
    local src = source
    local current = using[src]
    if not current or current.name ~= name then return end
    using[src] = nil
    if finished ~= true or not active() then return end

    local item = Config.Needs.items[name]
    local xPlayer = ESX.GetPlayerFromId(src)
    local owned = xPlayer and xPlayer.getInventoryItem(name)
    if not item or not owned or (owned.count or 0) < 1 then return end

    xPlayer.removeInventoryItem(name, 1)
    if item.hunger then change(src, 'hunger', item.hunger) end
    if item.thirst then change(src, 'thirst', item.thirst) end
end)

---------------------------------------------------------------------------
-- Start up and decay
---------------------------------------------------------------------------

CreateThread(function()
    Wait(1000) -- every resource in server.cfg has started by now
    if not active() then
        print('^3[rs-hud] esx_status is running, so the built-in hunger and thirst are off. To use them, '
            .. 'remove "ensure esx_status" and "ensure esx_basicneeds" from server.cfg.^0')
        return
    end

    for name in pairs(Config.Needs.items) do
        ESX.RegisterUsableItem(name, function(src) useItem(src, name) end)
    end

    -- players already online (the resource was restarted)
    for _, xPlayer in pairs(ESX.GetExtendedPlayers()) do
        loadPlayer(xPlayer.source, xPlayer)
    end

    -- esx_basicneeds brings its own /heal; without it, provide one
    if GetResourceState('esx_basicneeds') ~= 'started' then
        ESX.RegisterCommand('heal', 'admin', function(xPlayer, args, showError)
            local target = tonumber(args.playerId) or (xPlayer and xPlayer.source)
            if not target or not players[target] then return showError(locale('player_offline')) end
            refill(target)
        end, true, { help = locale('heal_help'), validate = false, arguments = {
            { name = 'playerId', help = locale('heal_target'), type = 'any' },
        } })
    end
end)

CreateThread(function()
    local function perTick(minutes)
        return minutes > 0 and MAX * TICK / (minutes * 60) or 0
    end
    local drain = { hunger = perTick(Config.Needs.hungerMinutes), thirst = perTick(Config.Needs.thirstMinutes) }

    while true do
        Wait(TICK * 1000)
        if active() then
            for src, values in pairs(players) do
                for _, name in ipairs(NAMES) do
                    values[name] = clamp(values[name] - drain[name])
                end
                sync(src)
                save(src)
            end
        end
    end
end)
