Utils = {}

local Config = require 'config.config'

--- Print a debug messages
function Utils.dbg(...)
    if Config.Debug then
        print(...)
    end
end

--- Request a model and wait until it is loaded.
---@param model number|string
---@return number hash
function Utils.loadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelValid(hash) then
        Utils.dbg('invalid model', model)
        return hash
    end
    RequestModel(hash)
    while not HasModelLoaded(hash) do Wait(0) end
    return hash
end

--- Request an animation dictionary and wait until it is loaded.
---@param dict string
function Utils.loadAnimDict(dict)
    RequestAnimDict(dict)
    while not HasAnimDictLoaded(dict) do Wait(0) end
end

--- Forward unit vector for a GTA heading (heading 0 = +Y / north).
---@param heading number degrees
---@return vector3
function Utils.forwardVec(heading)
    local rad = math.rad(heading)
    return vector3(-math.sin(rad), math.cos(rad), 0.0)
end

--- Right-hand-side unit vector for a GTA heading (the player's right).
---@param heading number degrees
---@return vector3
function Utils.rightVec(heading)
    local rad = math.rad(heading)
    return vector3(math.cos(rad), math.sin(rad), 0.0)
end

--- GTA heading (degrees, 0-360) pointing along a 2D direction (dx, dy).
---@param dx number
---@param dy number
---@return number heading
function Utils.headingFromVec(dx, dy)
    local h = math.deg(math.atan(-dx, dy))
    if h < 0 then h = h + 360.0 end
    return h
end

--- Clamp a value to the inclusive range [min, max].
function Utils.clamp(v, min, max)
    if v < min then return min end
    if v > max then return max end
    return v
end

return Utils
