Pins = {}

local Config = require 'config.config'
local pinList = {}
local DEBUG_LANE_LENGTH = 12.0

--- Heading the pin triangle is oriented along. An explicit lane.pinHeading wins
--- (lets a lane angle its rack independently), otherwise it faces the bowler
--- (throw point -> pins), falling back to the throw heading in debug mode.
---@param lane table
---@return number
local function pinHeading(lane)
    if lane.pinHeading then return lane.pinHeading end
    if lane.pins then
        return Utils.headingFromVec(lane.pins.x - lane.throw.x, lane.pins.y - lane.throw.y)
    end
    return lane.throw.w
end

--- World position of the pin deck centre (centroid of the rack) for a lane.
---@param lane table
---@return vector3
local function deckCentre(lane)
    if lane.pins then
        return vector3(lane.pins.x, lane.pins.y, lane.pins.z)
    end
    local t = lane.throw
    local fwd = Utils.forwardVec(t.w)
    return vector3(t.x, t.y, t.z) + fwd * DEBUG_LANE_LENGTH
end

--- Build the ten standard pin coordinates, as a triangle centred on the deck
--- centre with its apex (head pin) pointing at the bowler.
---@param lane table
---@return vector3[], number heading
local function pinCoords(lane)
    local spacing  = Config.Lane.pinSpacing
    local rowDepth = spacing * math.sin(math.rad(60.0))
    local meanY    = 2.0 * rowDepth -- depth of the rack's centroid from the head pin
    local heading  = pinHeading(lane)
    local fwd      = Utils.forwardVec(heading)
    local right    = Utils.rightVec(heading)
    local centre   = deckCentre(lane)

    local coords = {}
    for row = 1, 4 do
        for pin = 1, row do
            local localX = (pin - (row + 1) * 0.5) * spacing   -- lateral, centred
            local localY = (row - 1) * rowDepth - meanY        -- depth, centred on the deck
            coords[#coords + 1] = centre + right * localX + fwd * localY
        end
    end
    return coords, heading
end

--- The ten pin coordinates + rack heading for a lane, without spawning
--- anything. Used by the lane builder to draw a live preview.
---@param lane table
---@return vector3[], number heading
function Pins.layout(lane)
    return pinCoords(lane)
end

--- Spawn a fresh rack of ten pins for the lane. Removes any existing pins first.
---@param lane table
function Pins.reset(lane)
    Pins.removeAll()
    local model = Utils.loadModel(Config.Models.pin)
    local coords, heading = pinCoords(lane)

    for _, coord in ipairs(coords) do
        -- Place slightly above ground and let it settle so pins never spawn inside geometry.
        local pin = CreateObject(model, coord.x, coord.y, coord.z + 0.05, true, true, false)
        SetEntityHeading(pin, heading)
        PlaceObjectOnGroundProperly(pin)
        FreezeEntityPosition(pin, false)
        pinList[#pinList + 1] = { ent = pin, spot = GetEntityCoords(pin) }
    end

    SetModelAsNoLongerNeeded(model)
    Utils.dbg(('spawned %d pins'):format(#pinList))
end

-- A standing pin's local up axis points at world up (0,0,1), its z-component is
-- the cosine of the tilt from vertical. Past this we treat the pin as knocked down. cos(~44°) ≈ 0.72.
local PIN_DOWN_COS = 0.72

-- Horizontal distance (m) a pin can be shoved off its spot before it counts as knocked down, even while still upright
local PIN_MOVE_DIST = 0.12

--- Is a single pin considered knocked down?
---@param entry table { ent = number, spot = vector3 }
---@return boolean
local function isDown(entry)
    local pin = entry.ent
    if not DoesEntityExist(pin) then return true end

    local _, _, up = GetEntityMatrix(pin)
    if up.z < PIN_DOWN_COS then return true end

    local pos = GetEntityCoords(pin)
    local dx, dy = pos.x - entry.spot.x, pos.y - entry.spot.y
    return (dx * dx + dy * dy) > (PIN_MOVE_DIST * PIN_MOVE_DIST)
end

--- Count pins currently knocked down among the standing rack.
---@return number
function Pins.countDowned()
    local n = 0
    for _, entry in ipairs(pinList) do
        if isDown(entry) then n = n + 1 end
    end
    return n
end

--- Delete pins that have been knocked down, leaving the standing ones in place.
--- Used between the two balls of a frame.
function Pins.removeDowned()
    for i = #pinList, 1, -1 do
        local entry = pinList[i]
        if isDown(entry) then
            if DoesEntityExist(entry.ent) then DeleteEntity(entry.ent) end
            table.remove(pinList, i)
        end
    end
end

--- Delete every pin.
function Pins.removeAll()
    for _, entry in ipairs(pinList) do
        if DoesEntityExist(entry.ent) then DeleteEntity(entry.ent) end
    end
    pinList = {}
end

return Pins
