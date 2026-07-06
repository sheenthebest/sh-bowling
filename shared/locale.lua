local Config = require 'config.config'

local function LoadLanguage()
    local file = LoadResourceFile(cache.resource, ('locales/%s.lua'):format(Config.Locale))

    if not file then
        print(('Language "%s" not found, falling back to "en"'):format(Config.Locale))
        file = LoadResourceFile(cache.resource, 'locales/en.lua')
    end

    if not file then
        print('Locale file "en.lua" missing! Check your locales folder.')
        return {}
    end

    local chunk = load(file)
    return chunk and chunk() or {}
end

Lang = LoadLanguage()