fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'eugene'
name 'eugene-frames'
description 'Framed photos you hang, carry, color and light, anywhere in the world'
version '1.0.1'

ox_lib 'locale'
ui_page 'web/dist/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/*.lua',
}

client_scripts {
    'client/*.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config_sv.lua',
    'server/core/*.lua',
    'bridge/*.lua',
    'server/*.lua',
}

files {
    'locales/*.json',
    'web/dui/*',
    'web/dist/index.html',
    'web/dist/**/*',
}
