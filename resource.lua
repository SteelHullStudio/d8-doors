name 'd8-doors'
version '0.1.1'
author 'Steel Hull Studio'
description 'Auto-closing doors with owner awareness and a skill-based Minimal Dark lockpicking minigame.'
min_core_version '0.7.156'
game_version '3.5'

config 'config.lua'
ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

server_scripts {
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
}
