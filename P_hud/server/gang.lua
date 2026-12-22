--Create Team Dev Karimi
local ESX = exports['es_extended']:getSharedObject()

local function normalize(value)
    if type(value) == 'string' then
        if value == '' then return end
        return value
    end
    if type(value) ~= 'table' then return end

    local label = value.label or value.name
    if type(label) ~= 'string' or label == '' then return end

    local grade = value.grade_label or value.grade_name
    if type(grade) == 'string' and grade ~= '' and grade ~= label then
        return ('%s · %s'):format(label, grade)
    end
    return label
end

local function fromESX(source)
    local ok, player = pcall(function() return ESX.GetPlayerFromId(source) end)
    if not ok or not player then return end

    local got, gang = pcall(function() return player.getGang() end)
    if got then return normalize(gang) end
end

local function fromResource(source)
    local cfg = Config.Gang or {}
    local resource = cfg.resource
    if type(resource) ~= 'string' or resource == '' then return end
    if GetResourceState(resource) ~= 'started' then return end

    local name = type(cfg.export) == 'string' and cfg.export ~= '' and cfg.export or 'GetPlayerGang'
    local ok, value = pcall(function() return exports[resource][name](source) end)
    if not ok then return end
    return normalize(value)
end

RegisterNetEvent('P_hud:gang:request', function()
    local source = source
    TriggerClientEvent('P_hud:gang:data', source, fromESX(source) or fromResource(source))
end)
