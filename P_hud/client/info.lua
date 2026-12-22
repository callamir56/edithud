--Create Team Dev Karimi
local ESX = exports['es_extended']:getSharedObject()

local UNARMED = GetHashKey('WEAPON_UNARMED')

local data = {}
local shownKey, shownImage

local gangConfig = Config.Gang or {}
local gangJobs, notGangs = {}, {}
for _, name in ipairs(gangConfig.jobs or {}) do gangJobs[string.lower(name)] = true end
for _, name in ipairs(gangConfig.notGangs or {}) do notGangs[string.lower(name)] = true end
local everyJob = gangConfig.everyJob == true

local playerData = {}
local externalGang, serverGang, gangSource = nil, nil, 'none'

local function withGrade(label, grade)
    if type(grade) ~= 'string' or grade == '' or grade == label then return label end
    return ('%s · %s'):format(label, grade)
end

local function normalizeGang(value)
    if type(value) == 'string' then
        if value == '' then return nil end
        return value
    end
    if type(value) ~= 'table' then return nil end

    local label = value.label or value.name or value.gangLabel
    if type(label) ~= 'string' or label == '' then return nil end
    return withGrade(label, value.grade_label or value.grade_name or value.rank)
end

local function gangFromTable(gang)
    if gangConfig.enabled == false then return nil end
    return normalizeGang(gang)
end

local function gangFromJob(job)
    if gangConfig.enabled == false or type(job) ~= 'table' or not job.name then return nil end

    local name = string.lower(job.name)
    local isGang = gangJobs[name] == true or job.type == 'gang' or (everyJob and notGangs[name] ~= true)
    if not isGang then return nil end
    return withGrade(job.label or job.name, job.grade_label)
end

local function readGang(current)
    gangSource = 'none'
    if gangConfig.enabled == false then return nil end
    current = type(current) == 'table' and current or {}

    if externalGang then
        gangSource = 'event'
        return externalGang
    end

    if type(gangConfig.getter) == 'function' then
        local ok, value = pcall(gangConfig.getter, current)
        local gang = ok and normalizeGang(value) or nil
        if gang then
            gangSource = 'getter'
            return gang
        end
    end

    local gang = gangFromTable(current.gang)
    if gang then
        gangSource = 'esx'
        return gang
    end

    gang = normalizeGang(LocalPlayer.state.gang) or normalizeGang(LocalPlayer.state.gangLabel)
    if gang then
        gangSource = 'statebag'
        return gang
    end

    if serverGang then
        gangSource = 'server'
        return serverGang
    end

    gang = gangFromJob(current.job)
    if gang then
        gangSource = 'job'
        return gang
    end

    return nil
end

local function read(payload)
    if type(payload) ~= 'table' then return end

    for key, value in pairs(payload) do
        if key ~= 'cash' and key ~= 'bank' then playerData[key] = value end
    end

    if type(playerData.accounts) == 'table' then
        for _, account in ipairs(playerData.accounts) do
            if account.name == 'money' then
                data.cash = account.money
            elseif account.name == 'bank' then
                data.bank = account.money
            end
        end
    end

    if type(playerData.job) == 'table' then
        data.job = playerData.job.label or playerData.job.name
        data.grade = playerData.job.grade_label
    end
end

local function describe(value)
    if type(value) ~= 'table' then return tostring(value) end

    local parts = {}
    for key, item in pairs(value) do
        if type(item) ~= 'table' then parts[#parts + 1] = ('%s=%s'):format(key, tostring(item)) end
    end
    table.sort(parts)
    return '{' .. table.concat(parts, ', ') .. '}'
end

local function itemImage(item)
    local metadata = item.metadata or {}
    if metadata.imageurl then return tostring(metadata.imageurl) end
    local folder = GetConvar('inventory:imagepath', 'nui://ox_inventory/web/images')
    if metadata.image then return ('%s/%s.png'):format(folder, metadata.image) end

    local ok, info = pcall(function() return exports.ox_inventory:Items(item.name) end)
    if ok and info and info.client and info.client.image then return info.client.image end
    return ('%s/%s.png'):format(folder, item.name)
end

local function readWeapon(ped)
    local hash = GetSelectedPedWeapon(ped)
    if hash == UNARMED then return nil end

    if GetResourceState('ox_inventory') == 'started' then
        local item = exports.ox_inventory:getCurrentWeapon()
        if not item then return nil end

        local metadata = item.metadata or {}
        local key = ('%s|%s|%s|%s'):format(item.name, item.slot, metadata.image, metadata.imageurl)
        if key ~= shownKey then shownKey, shownImage = key, itemImage(item) end
        local weapon = { show = true, name = metadata.label or item.label, image = shownImage }
        if item.ammo then
            weapon.clip = GetAmmoInPedWeapon(ped, hash)
            weapon.reserve = exports.ox_inventory:GetItemCount(item.ammo)
        elseif item.throwable then
            weapon.clip = exports.ox_inventory:GetItemCount(item.name)
        end
        return weapon
    end

    local info = ESX.GetWeaponFromHash(hash)
    if not info then return nil end
    local weapon = { show = true, name = info.label }
    if info.ammo then
        local _, clip = GetAmmoInClip(ped, hash)
        weapon.clip = clip
        weapon.reserve = math.max(0, GetAmmoInPedWeapon(ped, hash) - clip)
    end
    return weapon
end

local function onGangFromEvent(value)
    externalGang = normalizeGang(value)
    read(ESX.GetPlayerData())
end

RegisterNetEvent('esx:playerLoaded', function(payload)
    data = {}
    playerData = {}
    externalGang, serverGang = nil, nil
    read(payload)
end)

AddEventHandler('esx:setJob', function(job)
    read({ job = job })
end)

AddEventHandler('esx:setAccountMoney', function(account)
    if type(account) ~= 'table' or type(account.name) ~= 'string' then return end

    local accounts = playerData.accounts or {}
    for i = 1, #accounts do
        if accounts[i].name == account.name then
            accounts[i] = account
            return
        end
    end
    accounts[#accounts + 1] = account
    read({ accounts = accounts })
end)

AddEventHandler('esx:setGang', function(gang)
    read({ gang = gang })
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    data = {}
    playerData = {}
    externalGang, serverGang = nil, nil
end)

RegisterNetEvent('P_hud:setGang', onGangFromEvent)
RegisterNetEvent('rs-hud:setGang', onGangFromEvent)

RegisterNetEvent('P_hud:gang:data', function(gang)
    serverGang = normalizeGang(gang)
end)

if type(gangConfig.event) == 'string' and gangConfig.event ~= '' then
    RegisterNetEvent(gangConfig.event, onGangFromEvent)
end

local gangEvents = {
    'esx_gangs:playerLoaded', 'esx_gangs:setGang', 'esx_gangsystem:setGang',
    'P_gang:playerLoaded', 'P_gang:setGang', 'gangs:setGang',
    'fxgangs:client:gangSpots', 'fxgangs:client:setBlip',
}
for i = 1, #gangEvents do
    RegisterNetEvent(gangEvents[i], onGangFromEvent)
end

CreateThread(function()
    Wait(1500)
    for _ = 1, 3 do
        TriggerServerEvent('P_hud:gang:request')
        TriggerServerEvent('fxgangs:server:requestGangInfo')
        Wait(8000)
    end
    while true do
        TriggerServerEvent('P_hud:gang:request')
        Wait(60000)
    end
end)

RegisterCommand(gangConfig.command or 'ganginfo', function()
    local current = ESX.GetPlayerData()
    current = type(current) == 'table' and current or {}

    print(('[P_hud] job: %s'):format(describe(current.job)))
    print(('[P_hud] esx gang: %s'):format(describe(current.gang)))
    print(('[P_hud] statebag gang: %s'):format(describe(LocalPlayer.state.gang)))
    print(('[P_hud] event gang: %s'):format(tostring(externalGang)))
    print(('[P_hud] server gang: %s'):format(tostring(serverGang)))
    print(('[P_hud] source: %s | shown: %s'):format(gangSource, tostring(readGang(playerData))))
end, false)

CreateThread(function()
    if ESX.IsPlayerLoaded() then read(ESX.GetPlayerData()) end

    local tick = 0

    while true do
        local wait = 500
        if HUD.loaded and HUD.visible then
            tick = tick + 1
            if tick == 1 or tick % 4 == 0 then
                if ESX.IsPlayerLoaded() then read(ESX.GetPlayerData()) end
            end
            HUD.push('info', {
                cash = data.cash, bank = data.bank, job = data.job, grade = data.grade,
                gang = readGang(playerData),
            })
            local weapon = readWeapon(PlayerPedId())
            HUD.push('weapon', weapon or { show = false })
            if weapon then wait = 120 end
        end
        Wait(wait)
    end
end)
