Config = {}

-- HUD language: 'en' or 'fa'
Config.Locale = 'en'

-- Server card (top right corner)
Config.ServerName = 'Persian Vice'
Config.Discord = '' -- shown under the name, e.g. 'discord.gg/abc'. Empty = not shown.
-- Image URL, or a file you put in html/img/ (e.g. 'img/logo.png'). Empty = star emblem.
Config.Logo = 'img/logo.png'

-- Printed in front of the cash and bank amounts
Config.Currency = '$'

Config.SettingsCommand = 'hud'     -- opens the settings panel
Config.ToggleCommand = 'togglehud' -- hides / shows the whole HUD

-- Starting values of the settings panel. Players can change them in game.
Config.Defaults = {
    units = 'kmh',      -- 'kmh' or 'mph'
    card = true,        -- server card
    info = true,        -- cash, bank and job under the server card
    weapon = true,      -- small weapon box under the job row
    location = true,    -- compass and street name above the map
    gang = true,        -- the gang you are in, bottom right corner
    lowOnly = false,    -- show health / hunger / thirst only when low
    lowThreshold = 30,  -- what "low" means, in percent
}

Config.Colors = {
    accent  = '#ff3b4e',
    health  = '#ff4d5e',
    armor   = '#5b8cff',
    hunger  = '#ffb020',
    thirst  = '#3b9dff',
    stamina = '#00e5ff',
    oxygen  = '#7dd3fc',
    drunk   = '#c084fc',
    voice   = '#f4f4f5',
}

Config.Minimap = {
    show = 'always',    -- 'always', 'vehicle' or 'never'
    square = true,      -- square map with rounded corners; false keeps the default GTA shape
    -- Moves the location bar and the status rings if they don't line up with the map
    -- on your screen. Fractions of the screen, e.g. x = 0.005 moves them right.
    nudge = { x = 0.0, y = 0.0 },
}

-- The gang bar in the bottom right corner: the mask picture and the gang you
-- are in. Gangs are usually jobs on ESX, so list the job names that count as a
-- gang. A server with its own gang table (esx_gangs and friends) can just send
-- TriggerClientEvent('rs-hud:setGang', playerId, 'Ballas') instead, and set
-- enabled = false here if the job names are not gangs at all.
Config.Gang = {
    enabled = true,
    -- matched against the job name, upper/lower case does not matter
    jobs = {
        'ballas', 'families', 'vagos', 'grove', 'aztecas', 'marabunta',
        'lostmc', 'lost', 'cartel', 'kartel', 'mafia', 'cosa', 'yakuza',
        'triads', 'rednecks', 'gang', 'gun',
    },
    -- empty list = every job that is not listed in `notGangs` counts as a gang
    -- (handy when your gang names are custom; off by default)
    everyJob = false,
    -- jobs that are never a gang when everyJob is on
    notGangs = {
        'unemployed', 'police', 'ambulance', 'mechanic', 'taxi', 'bus',
        'cardealer', 'realestate', 'lumberjack', 'fisherman', 'miner',
        'tailor', 'courier', 'farmer', 'trucker', 'postman', 'banker',
        'reporter', 'judge', 'lawyer', 'journalist', 'diver', 'pilot',
    },
}

-- Hide the armour ring at 0% and the stamina ring at 100%
Config.HideIdleStats = false

-- Built-in hunger and thirst, in place of esx_status and esx_basicneeds (remove both
-- from server.cfg). While esx_status runs, this stays off and the HUD shows
-- esx_status' values instead.
Config.Needs = {
    enabled = true,
    hungerMinutes = 150,   -- from 100% to 0% while playing
    thirstMinutes = 120,
    startPercent = 100,    -- new characters
    respawnPercent = 50,   -- after dying you get at least this much
    warnPercent = 15,      -- "you are hungry / thirsty" below this
    -- health lost every `interval` seconds while hunger or thirst is at 0%
    -- (a full health bar is 100 points)
    damage = { interval = 5, amount = 5 },
    -- Food and drinks that rs-hud handles itself. Items with `client.status` in
    -- ox_inventory's data/items.lua (water, burger...) are handled by ox_inventory,
    -- so they work with or without a line here.
    -- Same scale as items.lua: 1000000 = 100%, so 200000 = 20%.
    -- Optional per item: prop = 'model name', usetime = milliseconds
    items = {
        bread = { hunger = 200000, prop = 'prop_sandwich_01' },
        water = { thirst = 200000 },
    },
}

-- 'auto' uses ox_fuel, LegacyFuel, cdn-fuel or okokGasStation if one is running,
-- otherwise the GTA fuel level. You can also name one of them, or 'native' / 'none'.
Config.FuelSystem = 'auto'

Config.Seatbelt = {
    enabled = true,     -- false if another resource (e.g. esx_cruisecontrol) handles seatbelts
    key = 'B',
    ejectSpeed = 70,    -- km/h: above this an unbuckled player can fly through the windscreen
    warnSpeed = 40,     -- km/h: the belt icon blinks above this while unbuckled
    blockExit = true,   -- a buckled player has to unbuckle before getting out
}

-- Turn signals: while you are driving, `[` blinks left and `]` blinks right.
-- Press the same key again to switch them off; the car lights and the arrows in
-- the speedometer blink together. Keys can be changed in GTA's key bindings
-- (FiveM section) or here.
Config.TurnSignals = {
    enabled = true,
    leftKey = '[',
    rightKey = ']',
    blinkMs = 380,      -- how fast the car indicators blink
}

Config.VoiceModes = 3                 -- number of pma-voice proximity modes
Config.HideWhenInventoryOpen = true   -- ox_inventory

-- Sync with the vi_radio resource (GTA VI style radio wheel). When it is
-- running, rs-hud receives its state and: keeps the minimap hidden while the
-- radio wheel is open (both resources call DisplayRadar, so without this they
-- fight every 200 ms), hides the HUD while the On Demand panel is open, and
-- closes the HUD settings panel if the radio panel needs the mouse.
-- vi_radio also sends its messages through this HUD's notification style.
-- Set false only if vi_radio is not installed or you want them fully separate.
Config.RadioSync = true

Config.ProgressCancelKey = 'X'
