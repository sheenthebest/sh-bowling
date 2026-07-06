local Config = require 'config.config'

local building = false

local C = {
    moveF = 32, moveB = 33, moveL = 34, moveR = 35, -- WASD
    up    = 22, down = 36, boost = 21,              -- SPACE / CTRL / SHIFT
    lookLR = 1, lookUD = 2,                         -- mouse
    confirm = 191, cancel = 73, back = 177,         -- Enter / X / Backspace
    rotL = 44, rotR = 38,                           -- Q / E  rotate heading
    grab = 24,                                      -- LMB    hold to drag to the aim point
}

local LOOK_SENS = 4.0    -- mouse look sensitivity
local FLY_SPEED  = 0.05   -- base freecam move step
local ROT_STEP   = 0.05   -- degrees per frame while a rotate key is held
local PED_Z      = 1.0
local PIN_Z      = 0.15
local AIM_LINE_LENGTH = 14.0 -- length (m) of the ball aim-line guide

local previewPed = nil
local previewPins = {}
local activeCam = nil 
local builderStart = nil

local function norm360(h) return (h % 360.0 + 360.0) % 360.0 end

local function rotToDir(rot)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local c = math.abs(math.cos(rx))
    return vector3(-math.sin(rz) * c, math.cos(rz) * c, math.sin(rx))
end

local function groundZ(x, y, guessZ)
    local h = StartShapeTestRay(x, y, guessZ + 10.0, x, y, guessZ - 25.0, 1, 0, 4)
    local _, hit, endc = GetShapeTestResult(h)
    if hit == 1 then return endc.z end
    return guessZ
end

local function clearPed()
    if previewPed and DoesEntityExist(previewPed) then DeleteEntity(previewPed) end
    previewPed = nil
end

local function clearPins()
    for _, p in ipairs(previewPins) do
        if DoesEntityExist(p) then DeleteEntity(p) end
    end
    previewPins = {}
end

local function teardown()
    building = false
    SendNUIMessage({ action = 'builder', visible = false })
    clearPed()
    clearPins()

    if activeCam then
        RenderScriptCams(false, false, 0, true, true)
        DestroyCam(activeCam, false)
        activeCam = nil
    end

    if builderStart then
        SetEntityCoordsNoOffset(cache.ped, builderStart.x, builderStart.y, builderStart.z, false, false, false)
        builderStart = nil
    end
    SetEntityVisible(cache.ped, true, false)
    SetEntityCollision(cache.ped, true, true)
    FreezeEntityPosition(cache.ped, false)
end

local function spawnPed(throw)
    clearPed()
    local model = GetEntityModel(cache.ped)
    Utils.loadModel(model)
    Utils.loadAnimDict(Config.Anim.dict)
    previewPed = CreatePed(4, model, throw.x, throw.y, throw.z + PED_Z, throw.w, false, false)
    SetEntityInvincible(previewPed, true)
    SetEntityCollision(previewPed, false, false)
    SetEntityAlpha(previewPed, 180, false) -- slightly see-through so the lines show
    FreezeEntityPosition(previewPed, true)
    SetBlockingOfNonTemporaryEvents(previewPed, true)
    TaskPlayAnim(previewPed, Config.Anim.dict, Config.Anim.stand, 4.0, -4.0, -1, 17, 0.0, false, false, false)
    SetModelAsNoLongerNeeded(model)
end

local function updatePed(throw)
    if not (previewPed and DoesEntityExist(previewPed)) then return end
    SetEntityCoordsNoOffset(previewPed, throw.x, throw.y, throw.z + PED_Z, false, false, false)
    SetEntityHeading(previewPed, throw.w)
    if not IsEntityPlayingAnim(previewPed, Config.Anim.dict, Config.Anim.stand, 3) then
        TaskPlayAnim(previewPed, Config.Anim.dict, Config.Anim.stand, 4.0, -4.0, -1, 17, 0.0, false, false, false)
    end
end

local function spawnPins(throw, centre, heading)
    clearPins()
    local model = Utils.loadModel(Config.Models.pin)
    local coords = Pins.layout({ throw = throw, pins = centre, pinHeading = heading })
    for _, c in ipairs(coords) do
        local pin = CreateObject(model, c.x, c.y, c.z + PIN_Z, false, false, false)
        SetEntityHeading(pin, heading)
        FreezeEntityPosition(pin, true)
        SetEntityCollision(pin, false, false)
        SetEntityAlpha(pin, 180, false) -- slightly see-through so the lines show
        previewPins[#previewPins + 1] = pin
    end
    SetModelAsNoLongerNeeded(model)
end

local function updatePins(throw, centre, heading)
    local coords = Pins.layout({ throw = throw, pins = centre, pinHeading = heading })
    for i, pin in ipairs(previewPins) do
        local c = coords[i]
        if c and DoesEntityExist(pin) then
            SetEntityCoordsNoOffset(pin, c.x, c.y, c.z + PIN_Z, false, false, false)
            SetEntityHeading(pin, heading)
        end
    end
end

local function beacon(p, r, g, b)
    DrawMarker(1, p.x, p.y, p.z + 0.03, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.5, 0.5, 0.1, r, g, b, 150, false, false, 2, false, nil, nil, false)
    DrawLine(p.x, p.y, p.z + 0.05, p.x, p.y, p.z + 1.6, r, g, b, 220)
end

local function handAimLine(throw)
    if not (previewPed and DoesEntityExist(previewPed)) then return end
    local hand = GetPedBoneCoords(previewPed, Config.Anim.bone,
        Config.Anim.offset.x, Config.Anim.offset.y, Config.Anim.offset.z)
    local gz = groundZ(hand.x, hand.y, throw.z) + 0.05
    local a  = vector3(hand.x, hand.y, gz)
    local b  = a + Utils.forwardVec(throw.w) * AIM_LINE_LENGTH
    beacon(a, 240, 200, 120)
    DrawLine(a.x, a.y, a.z, b.x, b.y, b.z, 240, 200, 120, 230)
end

local function centreLine(p, heading, r, g, b)
    local fwd = Utils.forwardVec(heading)
    local a = vector3(p.x, p.y, p.z + 0.05) - fwd * 2.5
    local d = vector3(p.x, p.y, p.z + 0.05) + fwd * 2.5
    DrawLine(a.x, a.y, a.z, d.x, d.y, d.z, r, g, b, 230)
end

-- Freecam
local function stepFreecam(cam, ped)
    local rot = GetCamRot(cam, 2)
    local newZ = rot.z - GetDisabledControlNormal(0, C.lookLR) * LOOK_SENS
    local newX = math.max(-89.0, math.min(89.0, rot.x - GetDisabledControlNormal(0, C.lookUD) * LOOK_SENS))
    SetCamRot(cam, newX, 0.0, newZ, 2)

    local dir   = rotToDir(vector3(newX, 0.0, newZ))
    local right = Utils.rightVec(newZ)
    local move  = vector3(0.0, 0.0, 0.0)
    if IsDisabledControlPressed(0, C.moveF) then move = move + dir end
    if IsDisabledControlPressed(0, C.moveB) then move = move - dir end
    if IsDisabledControlPressed(0, C.moveR) then move = move + right end
    if IsDisabledControlPressed(0, C.moveL) then move = move - right end
    if IsDisabledControlPressed(0, C.up)   then move = move + vector3(0.0, 0.0, 1.0) end
    if IsDisabledControlPressed(0, C.down) then move = move - vector3(0.0, 0.0, 1.0) end

    local speed = IsDisabledControlPressed(0, C.boost) and FLY_SPEED * 4.0 or FLY_SPEED
    local pos   = GetCamCoord(cam) + move * speed
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z - 1.0, false, false, false)
    return pos, newZ
end

--- The floor point the camera is aiming at
local function aimGroundPoint(cam)
    local pos = GetCamCoord(cam)
    local dir = rotToDir(GetCamRot(cam, 2))
    local dest = pos + dir * 150.0
    local h = StartShapeTestRay(pos.x, pos.y, pos.z, dest.x, dest.y, dest.z, 1, 0, 4)
    local _, hit, endc = GetShapeTestResult(h)
    if hit == 1 then return endc end
    return nil
end

-- Output
local function report(throw, pins, pinHeading)
    local entry = ('{ throw = vector4(%.2f, %.2f, %.2f, %.1f), pins = vector3(%.4f, %.4f, %.5f), pinHeading = %.1f },')
        :format(throw.x, throw.y, throw.z, throw.w, pins.x, pins.y, pins.z, pinHeading)
    print('Lane entry (paste into Config.Lanes):^7\n' .. entry)
    lib.setClipboard(entry)
    lib.notify({
        title = 'Bowling lane builder',
        description = 'Lane copied to clipboard and printed to the F8 console.',
        type = 'success',
    })
end

-- Control panel
local PANEL = {
    fly = { title = 'Fly camera', hints = {
        { keys = { 'W', 'A', 'S', 'D' }, label = 'Move' },
        { keys = { 'Mouse' },            label = 'Look' },
        { keys = { 'Space', 'Ctrl' },    label = 'Up / Down' },
        { keys = { 'Shift' },            label = 'Boost' },
        { keys = { 'LMB' },              label = 'Place' },
        { keys = { 'X' },                label = 'Cancel' },
    } },
    throw = { title = 'Adjust throw', hints = {
        { keys = { 'LMB' },       label = 'Drag' },
        { keys = { 'Q', 'E' },    label = 'Rotate' },
        { keys = { 'Enter' },     label = 'Confirm' },
        { keys = { 'Backspace' }, label = 'Back' },
        { keys = { 'X' },         label = 'Cancel' },
    } },
    pinsPlace = { title = 'Place pin deck', hints = {
        { keys = { 'LMB' },       label = 'Place' },
        { keys = { 'Backspace' }, label = 'Back' },
        { keys = { 'X' },         label = 'Cancel' },
    } },
    pins = { title = 'Adjust pin deck', hints = {
        { keys = { 'LMB' },       label = 'Drag' },
        { keys = { 'Q', 'E' },    label = 'Rotate' },
        { keys = { 'Enter' },     label = 'Finish' },
        { keys = { 'Backspace' }, label = 'Back' },
        { keys = { 'X' },         label = 'Cancel' },
    } },
}

local function sendPanel(state)
    if not state then
        SendNUIMessage({ action = 'builder', visible = false })
        return
    end
    local p = PANEL[state]
    SendNUIMessage({ action = 'builder', visible = true, title = p.title, hints = p.hints })
end

local function runBuilder()
    building = true
    SetEntityVisible(cache.ped, false, false)
    SetEntityCollision(cache.ped, false, false)
    FreezeEntityPosition(cache.ped, true)

    local start = GetEntityCoords(cache.ped)
    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, start.x, start.y, start.z + 1.0)
    SetCamRot(cam, -15.0, 0.0, GetEntityHeading(cache.ped), 2)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    activeCam, builderStart = cam, start

    local state  = 'fly'
    local shown  = nil
    local throw  = nil -- vector4
    local centre = nil -- vector3 (pin deck centre)
    local pinYaw = 0.0 -- rack orientation (deg), rotated about the deck centre

    while building do
        Wait(0)
        DisableAllControlActions(0)
        stepFreecam(cam, cache.ped)

        if state ~= shown then sendPanel(state); shown = state end

        -- Cancel from anywhere.
        if IsDisabledControlJustPressed(0, C.cancel) then break end

        local place   = IsDisabledControlJustPressed(0, C.grab)    -- LMB click: create
        local confirm = IsDisabledControlJustPressed(0, C.confirm) -- Enter: advance
        local back    = IsDisabledControlJustPressed(0, C.back)

        if state == 'fly' then
            local cursor = aimGroundPoint(cam)
            if cursor then
                beacon(cursor, 100, 200, 120)
                if place then
                    local yaw = norm360(GetCamRot(cam, 2).z)
                    throw = vector4(cursor.x, cursor.y, cursor.z, yaw)
                    spawnPed(throw)
                    state = 'throw'
                end
            end

        elseif state == 'throw' then
            local pos = vector3(throw.x, throw.y, throw.z)
            if IsDisabledControlPressed(0, C.grab) then
                local a = aimGroundPoint(cam)
                if a then pos = a end
            end
            local yaw = throw.w
            if IsDisabledControlPressed(0, C.rotL) then yaw = norm360(yaw + ROT_STEP) end
            if IsDisabledControlPressed(0, C.rotR) then yaw = norm360(yaw - ROT_STEP) end
            throw = vector4(pos.x, pos.y, pos.z, yaw)
            updatePed(throw)
            beacon(pos, 100, 200, 120)
            handAimLine(throw)

            if back then
                clearPed()
                state = 'fly'
            elseif confirm then
                state = 'pinsPlace'
            end

        elseif state == 'pinsPlace' then
            local throwPos = vector3(throw.x, throw.y, throw.z)
            beacon(throwPos, 100, 200, 120)
            handAimLine(throw)
            local a = aimGroundPoint(cam)
            if a then
                beacon(a, 240, 200, 120)
                if place then
                    centre = vector3(a.x, a.y, a.z)
                    pinYaw = Utils.headingFromVec(centre.x - throw.x, centre.y - throw.y)
                    spawnPins(throw, centre, pinYaw)
                    state = 'pins'
                end
            end
            if back then state = 'throw' end

        elseif state == 'pins' then
            local pos = centre
            if IsDisabledControlPressed(0, C.grab) then
                local a = aimGroundPoint(cam)
                if a then pos = a end
            end
            centre = vector3(pos.x, pos.y, groundZ(pos.x, pos.y, throw.z))
            if IsDisabledControlPressed(0, C.rotL) then pinYaw = norm360(pinYaw + ROT_STEP) end
            if IsDisabledControlPressed(0, C.rotR) then pinYaw = norm360(pinYaw - ROT_STEP) end
            updatePins(throw, centre, pinYaw)
            beacon(vector3(throw.x, throw.y, throw.z), 100, 200, 120)
            handAimLine(throw)
            centreLine(centre, pinYaw, 100, 200, 120)

            if back then
                clearPins()
                state = 'pinsPlace'
            elseif confirm then
                report(vector4(throw.x, throw.y, throw.z + PED_Z, throw.w), centre, pinYaw)
                break
            end
        end
    end

    teardown()
end

-- Command
RegisterCommand(Config.BuilderCommand, function()
    if not Config.Debug then return end
    if building then
        building = false
        return
    end
    CreateThread(runBuilder)
end, false)

-- Cleanup
AddEventHandler('onResourceStop', function(resource)
    if cache.resource ~= resource then return end
    teardown()
end)
