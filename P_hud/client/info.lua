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
local externalGang

local function withGrade(label, grade)
    if type(grade) ~= 'string' or grade == '' or grade == label then return label end
    return ('%s · %s'):format(label, grade)
end

local function gangFromTable(gang)
    if gangConfig.enabled == false or type(gang) ~= 'table' or not gang.name then return nil end
    return withGrade(gang.label or gang.name, gang.grade_label or gang.grade_name)
end

local function gangFromJob(job)
    if gangConfig.enabled == false or type(job) ~= 'table' or not job.name then return nil end
    local name = string.lower(job.name)
    local isGang = gangJobs[name] == true or (everyJob and notGangs[name] ~= true)
    if not isGang then return nil end
    return withGrade(job.label or job.name, job.grade_label)
end

local function separateGang(playerData)
    if externalGang then return externalGang end
    return gangFromTable(playerData.gang)
end

local function read(playerData)
    if type(playerData) ~= 'table' then return end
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

        data.jobGang = gangFromJob(playerData.job) ~= nil
    end
    if playerData.gang ~= nil or externalGang then
        data.gang = separateGang(playerData)
    end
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

RegisterNetEvent('esx:playerLoaded', function(playerData)
    data = {}
    read(playerData)
end)

AddEventHandler('esx:setPlayerData', function(key, value)
    if key == 'accounts' or key == 'job' then
        read({ [key] = value })
    elseif key == 'gang' and not externalGang then
        data.gang = gangFromTable(value)
    end
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    data = {}
end)

local function onSetGang(label)
    externalGang = type(label) == 'string' and label ~= '' and label or nil
    local playerData = ESX.GetPlayerData()
    data.gang = separateGang(type(playerData) == 'table' and playerData or {})
end

RegisterNetEvent('P_hud:setGang', onSetGang)
RegisterNetEvent('rs-hud:setGang', onSetGang)

CreateThread(function()
    if ESX.IsPlayerLoaded() then read(ESX.GetPlayerData()) end

    while true do
        local wait = 500
        if HUD.loaded and HUD.visible then
            HUD.push('info', {
                cash = data.cash, bank = data.bank, job = data.job, grade = data.grade,
                gang = data.gang, jobGang = data.jobGang,
            })
            local weapon = readWeapon(PlayerPedId())
            HUD.push('weapon', weapon or { show = false })
            if weapon then wait = 120 end
        end
        Wait(wait)
    end
end)
