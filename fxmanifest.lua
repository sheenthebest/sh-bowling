fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'sh-bowling'
version '1.0.0'
author 'sheen'

shared_scripts {
    '@ox_lib/init.lua',
    'shared/locale.lua',
}

client_scripts {
    'client/utils.lua',
    'client/scoring.lua',
    'client/pins.lua',
    'client/game.lua',
    'client/builder.lua',
    'client/main.lua',
}

server_scripts {
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'config/config.lua',
    'locales/*.lua',

    'html/index.html',
    'html/styles.css',
    'html/script.js',
}