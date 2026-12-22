-- Cash, bank and job for the panel under the server card, and the weapon in your hands
-- for the weapon card.

local ESX = exports['es_extended']:getSharedObject()

local UNARMED = GetHashKey('WEAPON_UNARMED')

local data = {} -- cash, bank, job, grade, gang
local shownKey, shownImage -- picture of the weapon in your hands

---------------------------------------------------------------------------
-- Gang: the job names listed in Config.Gang count as a gang, and a resource
-- with its own gang table can call TriggerClientEvent('rs-hud:setGang', ...)
---------------------------------------------------------------------------

local gangConfig = Config.Gang or {}
local gangJobs, notGangs = {}, {}
for _, name in ipairs(gangConfig.jobs or {}) do gangJobs[string.lower(name)] = true end
for _, name in ipairs(gangConfig.notGangs or {}) do notGangs[string.lower(name)] = true end
local everyJob = gangConfig.everyJob == true
local externalGang -- set by rs-hud:setGang, wins over the job

-- label and grade label, without repeating the grade when it says the same thing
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

-- a gang that is not the job itself: the gang table of the server, or rs-hud:setGang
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
        -- when the job itself is a gang the HUD puts the mask on the job row
        data.jobGang = gangFromJob(playerData.job) ~= nil
    end
    if playerData.gang ~= nil or externalGang then
        data.gang = separateGang(playerData)
    end
end

-- The same picture ox_inventory shows for the item (see getItemUrl in its web UI).
local function itemImage(item)
    local metadata = item.metadata or {}
    if metadata.imageurl then return tostring(metadata.imageurl) end
    local folder = GetConvar('inventory:imagepath', 'nui://ox_inventory/web/images')
    if metadata.image then return ('%s/%s.png'):format(folder, metadata.image) end
    -- items.lua / weapons.lua can set their own picture with client.image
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
        -- look the picture up once per weapon, not on every tick
        local metadata = item.metadata or {}
        local key = ('%s|%s|%s|%s'):format(item.name, item.slot, metadata.image, metadata.imageurl)
        if key ~= shownKey then shownKey, shownImage = key, itemImage(item) end
        local weapon = { show = true, name = metadata.label or item.label, image = shownImage }
        if item.ammo then
            -- ox keeps the loaded rounds in the weapon, spare rounds are ammo items
            weapon.clip = GetAmmoInPedWeapon(ped, hash)
            weapon.reserve = exports.ox_inventory:GetItemCount(item.ammo)
        elseif item.throwable then
            weapon.clip = exports.ox_inventory:GetItemCount(item.name)
        end
        return weapon
    end

    -- default ESX loadout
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

-- money, bank and job changes all pass through this es_extended event
AddEventHandler('esx:setPlayerData', function(key, value)
    if key == 'accounts' or key == 'job' then
        read({ [key] = value })
    elseif key == 'gang' and not externalGang then
        -- only ESX builds that keep the gang next to the job send this
        data.gang = gangFromTable(value)
    end
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    data = {}
end)

-- A gang resource of your own can show its gang in the HUD:
--   TriggerClientEvent('rs-hud:setGang', playerId, 'Ballas')
--   TriggerClientEvent('rs-hud:setGang', playerId)          -- no gang any more
RegisterNetEvent('rs-hud:setGang', function(label)
    externalGang = type(label) == 'string' and label ~= '' and label or nil
    local playerData = ESX.GetPlayerData()
    data.gang = separateGang(type(playerData) == 'table' and playerData or {})
end)

CreateThread(function()
    if ESX.IsPlayerLoaded() then read(ESX.GetPlayerData()) end -- resource restarted mid-session

    while true do
        local wait = 500
        if HUD.loaded and HUD.visible then
            HUD.push('info', {
                cash = data.cash, bank = data.bank, job = data.job, grade = data.grade,
                gang = data.gang, jobGang = data.jobGang,
            })
            local weapon = readWeapon(PlayerPedId())
            HUD.push('weapon', weapon or { show = false })
            if weapon then wait = 120 end -- keeps the ammo count live while shooting
        end
        Wait(wait)
    end
end)
