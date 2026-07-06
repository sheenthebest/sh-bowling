Game = {}

local Config = require 'config.config'
local ballObject = nil
local anchorObject = nil
local throwing = false
local cancelRequested = false

--- Ask the current throw to abort
function Game.requestCancel()
    cancelRequested = true
end

--- Controls to disable so aiming/charging never triggers normal player actions
local DISABLE = { 24, 25, 30, 31, 21, 22, 44, 38, 140, 141, 142, 257, 263, 264, 45, 75 }

-- How far (m) past the pins the ball must travel before we call the throw done
local PIN_OVERSHOOT = 0.7

--- Detach the player from the movement anchor and delete the anchor.
local function destroyAnchor()
    if IsEntityAttached(cache.ped) then DetachEntity(cache.ped, true, true) end
    if anchorObject and DoesEntityExist(anchorObject) then DeleteEntity(anchorObject) end
    anchorObject = nil
end

--- Clean up the ball entity (and the movement anchor / ped attachment)
function Game.removeBall()
    if ballObject and DoesEntityExist(ballObject) then
        DeleteEntity(ballObject)
    end
    ballObject = nil
    destroyAnchor()
    throwing = false
end

--- Run one throw. Blocks until the ball settles or the player cancels
---@param lane table lane definition ({ throw = vec4, pins = vec3|nil })
---@param frameNum number current frame number
---@return boolean thrown
function Game.doThrow(lane, frameNum)
    if throwing then return false end
    cancelRequested = false
    Game.removeBall()

    local model = Utils.loadModel(Config.Models.ball)
    Utils.loadAnimDict(Config.Anim.dict)

    local throw       = lane.throw
    local baseHeading = throw.w
    local rightBase   = Utils.rightVec(baseHeading)
    local basePos     = vector3(throw.x, throw.y, throw.z)

    -- How far the aim line reaches: the real distance to the pins for fixed
    -- lanes, or default for the debug lane
    local reach       = lane.pins
        and #(vector3(lane.pins.x, lane.pins.y, lane.pins.z) - basePos)
        or 12.0

    -- Aiming state
    local strafe    = 0.0   -- lateral offset along the foul line (m)
    local power     = 0.0   -- 0..1 (locked by the power timing sweep)
    local powerDir  = 1.0   -- power sweep direction
    local accuracy  = -1.0  -- accuracy needle position (-1..1)
    local accDir    = 1.0   -- accuracy sweep direction
    local accOffset = 0.0   -- locked accuracy offset (-1..1)
    local phase     = 'aim' -- 'aim' -> 'power' -> 'accuracy'

    -- Create an invisible "anchor" object and attach the player to it. Moving or
    -- rotating the anchor slides/turns the player WITHOUT cancelling their
    -- animation (teleporting the ped directly would reset the stance anim)
    anchorObject = CreateObjectNoOffset(model, basePos.x, basePos.y, basePos.z, false, false, false)
    SetEntityCollision(anchorObject, false, false)
    SetEntityVisible(anchorObject, false, false)
    SetEntityAlpha(anchorObject, 0, false)
    FreezeEntityPosition(anchorObject, true)
    SetEntityHeading(anchorObject, baseHeading)

    -- Release any between-frames freeze so the anchor can position the ped
    FreezeEntityPosition(cache.ped, false)
    AttachEntityToEntity(cache.ped, anchorObject, 0,
        0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        false, false, false, false, 2, true)

    -- Spawn and attach the ball to the hand
    ballObject = CreateObject(model, basePos.x, basePos.y, basePos.z, true, true, false)
    SetEntityAsMissionEntity(ballObject, true, true)
    local bone = GetPedBoneIndex(cache.ped, Config.Anim.bone)
    AttachEntityToEntity(ballObject, cache.ped, bone,
        Config.Anim.offset.x, Config.Anim.offset.y, Config.Anim.offset.z,
        Config.Anim.rot.x, Config.Anim.rot.y, Config.Anim.rot.z,
        false, true, true, true, 0, true)

    throwing = true
    UI.send('hud', { visible = true, frame = frameNum, phase = 'aim', power = 0, accuracy = 0 })

    local cfg = Config.Throw
    local halfW = Config.Lane.width * 0.5
    local lastTick = GetGameTimer()
    local thrown = false

    local lastStrafe = nil
    local lastPhase, lastPower, lastAcc = nil, nil, nil

    -- Start the stance animation
    TaskPlayAnim(cache.ped, Config.Anim.dict, Config.Anim.stand, 4.0, -4.0, -1, 17, 0.0, false, false, false)

    while throwing do
        Wait(0)
        local now = GetGameTimer()
        local dt = (now - lastTick) / 1000.0
        lastTick = now

        for _, c in ipairs(DISABLE) do DisableControlAction(0, c, true) end

        -- Cancel
        if cancelRequested or IsControlJustPressed(0, 73) then
            Game.removeBall()
            UI.send('hud', { visible = false })
            ClearPedTasks(cache.ped)
            return false
        end

        if phase == 'aim' then
            -- Strafe along the line to aim left/right
            if IsDisabledControlPressed(0, 34) then
                strafe = Utils.clamp(strafe - cfg.strafeSpeed * dt, -halfW, halfW)
            elseif IsDisabledControlPressed(0, 35) then
                strafe = Utils.clamp(strafe + cfg.strafeSpeed * dt, -halfW, halfW)
            end

            -- Commit: start the power sweep
            if IsDisabledControlJustPressed(0, 22) then
                phase, power, powerDir = 'power', 0.0, 1.0
            end

        elseif phase == 'power' then
            power = power + powerDir * cfg.powerSweep * dt
            if power >= 1.0 then power, powerDir = 1.0, -1.0
            elseif power <= 0.0 then power, powerDir = 0.0, 1.0 end

            if IsDisabledControlJustPressed(0, 22) then
                phase, accuracy, accDir = 'accuracy', -1.0, 1.0
            end

        elseif phase == 'accuracy' then
            accuracy = accuracy + accDir * cfg.accSweep * dt
            if accuracy >= 1.0 then accuracy, accDir = 1.0, -1.0
            elseif accuracy <= -1.0 then accuracy, accDir = -1.0, 1.0 end

            if IsDisabledControlJustPressed(0, 22) then
                accOffset = accuracy
                thrown = true
                break
            end
        end

        if strafe ~= lastStrafe then
            local pos = basePos + rightBase * strafe
            SetEntityCoordsNoOffset(anchorObject, pos.x, pos.y, pos.z, false, false, false)
            lastStrafe = strafe
        end

        -- re-assert the stance animation if something clears it
        if not IsEntityPlayingAnim(cache.ped, Config.Anim.dict, Config.Anim.stand, 3) then
            TaskPlayAnim(cache.ped, Config.Anim.dict, Config.Anim.stand, 4.0, -4.0, -1, 17, 0.0, false, false, false)
        end

        local powerPct = math.floor(power * 100)
        local accPct   = math.floor(accuracy * 100)
        if phase ~= lastPhase or powerPct ~= lastPower or accPct ~= lastAcc then
            UI.send('hud', {
                visible  = true,
                frame    = frameNum,
                phase    = phase,
                power    = powerPct,
                accuracy = accPct,
            })
            lastPhase, lastPower, lastAcc = phase, powerPct, accPct
        end
    end

    if not thrown then
        Game.removeBall()
        return false
    end

    -- Release: throw the ball straight down the lane. Accuracy adds a small
    -- deviation - needle left sends the ball left, needle right sends it right.
    local throwHeading = baseHeading - accOffset * cfg.accuracyDev
    local dir = Utils.forwardVec(throwHeading)
    local speed = cfg.minForce + power * (cfg.maxForce - cfg.minForce)

    -- Free the player from the anchor so the throw animation plays naturally,
    -- but keep them locked in place (frozen) so they can't walk off during the
    -- throw + settle.
    destroyAnchor()
    FreezeEntityPosition(cache.ped, true)
    TaskPlayAnim(cache.ped, Config.Anim.dict, Config.Anim.throw, 8.0, 1.0, -1, 0, 0.0, false, false, false)

    DetachEntity(ballObject, true, true)
    SetEntityNoCollisionEntity(ballObject, cache.ped, false)
    SetEntityHeading(ballObject, throwHeading)
    ActivatePhysics(ballObject)
    SetEntityVelocity(ballObject, dir.x * speed, dir.y * speed, 0.0)

    Utils.dbg(('throw: power=%.2f speed=%.1f acc=%.2f'):format(power, speed, accOffset))

    -- Settle loop: keep the ball rolling toward the pins, then wait for it to
    -- stop. The ball prop has heavy rolling drag, so without help it decays to a
    -- crawl almost immediately (worst at low power). While it hasn't reached the
    -- pins yet we top its horizontal speed back up to `sustain`, preserving the
    -- current direction so deflections off pins still happen naturally
    local sustain = speed * cfg.rollKeep
    local start = GetGameTimer()
    while true do
        Wait(0)
        -- Keep the player rooted (frozen above) and stop any walk input.
        for _, c in ipairs(DISABLE) do DisableControlAction(0, c, true) end
        local elapsed = GetGameTimer() - start
        local pos = GetEntityCoords(ballObject)
        local vel = GetEntityVelocity(ballObject)
        local sp2d = math.sqrt(vel.x * vel.x + vel.y * vel.y)
        local travelled = #(vector3(pos.x, pos.y, basePos.z) - basePos)

        if travelled < reach then
            if sp2d >= 1.0 and sp2d < sustain then
                local scale = sustain / sp2d
                SetEntityVelocity(ballObject, vel.x * scale, vel.y * scale, vel.z)
            elseif sp2d < 1.0 then
                -- Stalled early by drag or a light clip: shove it forward again.
                SetEntityVelocity(ballObject, dir.x * sustain, dir.y * sustain, vel.z)
            end
        end

        if elapsed > cfg.settleTimeout then break end
        if travelled >= reach + PIN_OVERSHOOT then break end
        if elapsed > 800 and travelled >= reach and (sp2d < 0.2 or IsEntityStatic(ballObject)) then break end
    end

    Wait(1500) -- let pins finish falling before we count
    
    ClearPedTasks(cache.ped)
    Game.removeBall()
    SetModelAsNoLongerNeeded(model)
    return true
end

return Game
