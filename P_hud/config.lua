--Create Team Dev Karimi
Config = {}

Config.Locale = 'en'

Config.ServerName = 'Persian Vice'
Config.Discord = ''

Config.Logo = 'img/logo.png'

Config.Currency = '$'

Config.SettingsCommand = 'hud'
Config.ToggleCommand = 'togglehud'

Config.Defaults = {
    units = 'kmh',
    card = true,
    info = true,
    weapon = true,
    location = true,
    gang = true,
    lowOnly = false,
    lowThreshold = 30,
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
    show = 'always',
    square = true,

    nudge = { x = 0.0, y = 0.0 },
}

Config.Gang = {
    enabled = true,

    jobs = {
        'ballas', 'families', 'vagos', 'grove', 'aztecas', 'marabunta',
        'lostmc', 'lost', 'cartel', 'kartel', 'mafia', 'cosa', 'yakuza',
        'triads', 'rednecks', 'gang', 'gun',
    },

    everyJob = false,

    notGangs = {
        'unemployed', 'police', 'ambulance', 'mechanic', 'taxi', 'bus',
        'cardealer', 'realestate', 'lumberjack', 'fisherman', 'miner',
        'tailor', 'courier', 'farmer', 'trucker', 'postman', 'banker',
        'reporter', 'judge', 'lawyer', 'journalist', 'diver', 'pilot',
    },

    resource = '',

    export = 'GetPlayerGang',

    event = '',

    command = 'ganginfo',
}

Config.VehicleMenu = {
    enabled = true,
    key = 'M',
    command = 'vehmenu',
}

Config.HideIdleStats = false

Config.Needs = {
    enabled = true,
    hungerMinutes = 150,
    thirstMinutes = 120,
    startPercent = 100,
    respawnPercent = 50,
    warnPercent = 15,

    damage = { interval = 5, amount = 5 },

    items = {
        bread = { hunger = 200000, prop = 'prop_sandwich_01' },
        water = { thirst = 200000 },
    },
}

Config.FuelSystem = 'auto'

Config.Seatbelt = {
    enabled = true,
    key = 'B',
    ejectSpeed = 70,
    warnSpeed = 40,
    blockExit = true,
}

Config.TurnSignals = {
    enabled = true,
    leftKey = 'MINUS',
    rightKey = 'EQUALS',
    hazardKey = 'BACK',
    blinkMs = 380,
}

Config.VoiceModes = 3
Config.HideWhenInventoryOpen = true

Config.RadioSync = true

Config.ProgressCancelKey = 'X'
