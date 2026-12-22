--Create Team Dev Karimi
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'P_hud'
description 'HUD for ESX Legacy: status, live microphone, gang row, half circle speedometer with turn signals, hunger and thirst, map, player info, notifications and progress bar'
version '1.6.0'

shared_scripts {
    'config.lua',
    'locales/*.lua',
}

client_scripts {
    'client/main.lua',
    'client/notify.lua',
    'client/minimap.lua',
    'client/vehicle.lua',
    'client/vehmenu.lua',
    'client/info.lua',
    'client/needs.lua',
}

server_scripts {
    'server/needs.lua',
    'server/gang.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/icons.js',
    'html/app.js',
    'html/fonts/Vazirmatn.woff2',
    'html/img/*',
    'html/img/icons/*.png',
    'assets/minimap_mask.png',
}

dependencies {
    'es_extended',
}
