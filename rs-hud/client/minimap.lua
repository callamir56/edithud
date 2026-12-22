-- The map: radar visibility, the rounded square shape, where it sits on screen,
-- the street name bar above it, and hiding GTA's own HUD bits.

local truthy = HUD.truthy

-- { posX, posY, sizeX, sizeY } for components aligned left / bottom
local DEFAULT_LAYOUT = {
    minimap      = { -0.0045, 0.002, 0.150, 0.188888 },
    minimap_mask = { 0.020, 0.032, 0.111, 0.159 },
    minimap_blur = { -0.03, 0.022, 0.266, 0.237 },
}

-- square map positions that are widely used in the FiveM community (credit: Dalrae)
local SQUARE_LAYOUT = {
    minimap      = { 0.0, -0.047, 0.1638, 0.183 },
    minimap_mask = { 0.0, 0.0, 0.128, 0.20 },
    minimap_blur = { -0.01, 0.025, 0.262, 0.300 },
}

-- how far the map is lifted to leave room for the status rings (screen height),
-- and how far the square map sits from the screen edge (screen width)
local LIFT_SQUARE, LIFT_DEFAULT = 0.01, 0.055
local INSET_SQUARE = 0.006

-- assets/minimap_mask.png cuts out the square map; the game stretches it over
-- minimap_blur. These are the edges of its rounded rectangle inside that image.
local MASK = { width = 512, height = 396, left = 20, top = 63, right = 335, bottom = 300 }

local DIRECTIONS = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }

local maskTxd = nil
local applied = false
local squareApplied = false

local function applyLayout(layout, offsetX, lift)
    for name, p in pairs(layout) do
        SetMinimapComponentPosition(name, 'L', 'B', p[1] + offsetX, p[2] - lift, p[3], p[4])
    end
end

local function wideScreenOffset()
    local width, height = GetActiveScreenResolution()
    local reference, aspect = 16 / 9, width / height
    if aspect > reference then return (reference - aspect) / 3.6 - 0.008 end
    return 0.0
end

-- the game only re-reads the positions after the big map was opened
local function refreshMinimap()
    SetBigmapActive(true, false)
    Wait(50)
    SetBigmapActive(false, false)
end

function HUD.loadMinimap()
    if Config.Minimap.show == 'never' then return end

    if Config.Minimap.square then
        if not maskTxd then
            maskTxd = ('rshud_map_%d'):format(GetGameTimer())
            CreateRuntimeTextureFromImage(CreateRuntimeTxd(maskTxd), 'mask', 'assets/minimap_mask.png')
        end
        AddReplaceTexture('platform:/textures/graphics', 'radarmasksm', maskTxd, 'mask')
        AddReplaceTexture('platform:/textures/graphics', 'radarmask1g', maskTxd, 'mask')
        SetMinimapClipType(0)
        applyLayout(SQUARE_LAYOUT, wideScreenOffset() + INSET_SQUARE, LIFT_SQUARE)
        SetBlipAlpha(GetNorthRadarBlip(), 0)
        squareApplied = true
    else
        applyLayout(DEFAULT_LAYOUT, wideScreenOffset(), LIFT_DEFAULT)
    end
    applied = true
    refreshMinimap()
end

function HUD.restoreMinimap()
    if not applied then return end
    if squareApplied then
        RemoveReplaceTexture('platform:/textures/graphics', 'radarmasksm')
        RemoveReplaceTexture('platform:/textures/graphics', 'radarmask1g')
        SetBlipAlpha(GetNorthRadarBlip(), 255)
        squareApplied = false
    end
    applyLayout(DEFAULT_LAYOUT, 0.0, 0.0)
    SetBigmapActive(true, false)
    SetBigmapActive(false, false)
    applied = false
end

local function round(value)
    return math.floor(value * 10000 + 0.5) / 10000
end

-- Screen position of a point given in minimap component coordinates (left / bottom),
-- safe zone included.
local function screenPosition(x, y)
    SetScriptGfxAlign(76, 66) -- 'L', 'B'
    SetScriptGfxAlignParams(0.0, 0.0, 0.0, 0.0)
    local screenX, screenY = GetScriptGfxPosition(x, y)
    ResetScriptGfxAlign()
    return screenX, screenY
end

-- Where the visible map is, as fractions of the screen. The page puts the street
-- bar above this rectangle and the status rings below it.
function HUD.mapRect()
    local square = Config.Minimap.square
    local component = square and SQUARE_LAYOUT.minimap_blur or DEFAULT_LAYOUT.minimap
    local x = component[1] + wideScreenOffset() + (square and INSET_SQUARE or 0.0)
    local bottom = component[2] - (square and LIFT_SQUARE or LIFT_DEFAULT)

    local left, top = screenPosition(x, bottom - component[4]) -- posY is the bottom edge
    local right, low = screenPosition(x + component[3], bottom)
    local width, height = right - left, low - top

    if square then -- only the mask's rounded rectangle is visible
        left = left + width * MASK.left / MASK.width
        top = top + height * MASK.top / MASK.height
        width = width * (MASK.right - MASK.left) / MASK.width
        height = height * (MASK.bottom - MASK.top) / MASK.height
    end

    local nudge = Config.Minimap.nudge or {}
    return {
        mapX = round(left + (nudge.x or 0.0)),
        mapY = round(top + (nudge.y or 0.0)),
        mapW = round(width),
        mapH = round(height),
    }
end

function HUD.updateRadar()
    if not HUD.loaded then return end
    -- vi_radio hides the radar while its wheel is open and this loop runs
    -- every 200 ms; without this check the map would blink back on screen.
    if HUD.radio.wheelOpen then
        DisplayRadar(false)
        return
    end
    local mode = Config.Minimap.show
    local show = HUD.visible and (mode == 'always' or (mode == 'vehicle' and HUD.inVehicle))
    -- handcuff scripts (esx_policejob, ...) hide the map; don't bring it back
    if show and truthy(IsPedCuffed(PlayerPedId())) then show = false end
    DisplayRadar(show)
end

---------------------------------------------------------------------------
-- Street name and direction
---------------------------------------------------------------------------

local function readLocation(ped)
    local coords = GetEntityCoords(ped)
    local streetHash, crossingHash = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local street = GetStreetNameFromHashKey(streetHash)
    if crossingHash and crossingHash ~= 0 then
        street = ('%s / %s'):format(street, GetStreetNameFromHashKey(crossingHash))
    end

    local zone = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z))
    if zone == 'NULL' then zone = '' end

    -- GTA headings turn counter-clockwise: 0 = north, 90 = west
    local bearing = (360.0 - GetEntityHeading(ped)) % 360.0

    return {
        show = true,
        street = street,
        zone = zone,
        dir = DIRECTIONS[math.floor((bearing + 22.5) / 45.0) % 8 + 1],
    }
end

CreateThread(function()
    while true do
        if HUD.loaded and HUD.visible then
            HUD.push('location', readLocation(PlayerPedId()))
            Wait(300)
        else
            Wait(500)
        end
    end
end)

---------------------------------------------------------------------------
-- GTA's own HUD
---------------------------------------------------------------------------

CreateThread(function()
    local scaleform = RequestScaleformMovie('minimap')
    while not truthy(HasScaleformMovieLoaded(scaleform)) do Wait(100) end

    while true do
        if HUD.loaded and HUD.visible then
            -- GTA's vehicle, area, vehicle class and street name popups
            HideHudComponentThisFrame(6)
            HideHudComponentThisFrame(7)
            HideHudComponentThisFrame(8)
            HideHudComponentThisFrame(9)
            -- health and armour bars under the minimap (the HUD shows them itself)
            BeginScaleformMovieMethod(scaleform, 'SETUP_HEALTH_ARMOUR')
            ScaleformMovieMethodAddParamInt(3)
            EndScaleformMovieMethod()
            Wait(0)
        else
            Wait(500)
        end
    end
end)
