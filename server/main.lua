local Config = require 'config.config'

-- [laneId] = owner server id
local usedLanes = {}

--- Build the { [laneId] = true } set of currently locked lanes.
local function lockedSet()
    local set = {}
    for laneId in pairs(usedLanes) do set[laneId] = true end
    return set
end

--- Reserve a lane. Returns true if the caller now owns it, false if taken.
lib.callback.register('sh-bowling:reserveLane', function(source, laneId)
    if type(laneId) ~= 'number' or laneId < 1 or laneId > #Config.Lanes then
        return false
    end

    local owner = usedLanes[laneId]
    if owner and owner ~= source then
        return false -- someone else holds it
    end

    usedLanes[laneId] = source
    TriggerClientEvent('sh-bowling:laneStates', -1, lockedSet())
    return true
end)

--- Late-join / on-load sync so a client knows what's already locked.
lib.callback.register('sh-bowling:getLaneStates', function()
    return lockedSet()
end)

--- Release every lane owned by `src`. Returns true if anything changed.
local function releaseOwned(src)
    local changed = false
    for laneId, owner in pairs(usedLanes) do
        if owner == src then
            usedLanes[laneId] = nil
            changed = true
        end
    end
    return changed
end

RegisterNetEvent('sh-bowling:releaseLane', function(laneId)
    local src = source
    if usedLanes[laneId] == src then
        usedLanes[laneId] = nil
        TriggerClientEvent('sh-bowling:laneStates', -1, lockedSet())
    end
end)

AddEventHandler('playerDropped', function()
    if releaseOwned(source) then 
        TriggerClientEvent('sh-bowling:laneStates', -1, lockedSet()) 
    end
end)
