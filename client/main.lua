local Config = require 'config.config'

--------------------------------------------------------------------------------
-- NUI bridge
--------------------------------------------------------------------------------
UI = {}

function UI.send(action, data)
    data = data or {}
    data.action = action
    SendNUIMessage(data)
end

function UI.setVisible(visible)
    UI.send('scoreboard', { visible = visible })
end

function UI.updateScore(rolls, currentFrame)
    local frames, total = Scoring.compute(rolls)
    UI.send('score', { frames = frames, total = total, current = currentFrame })
    return total
end

-- Move the highlighted frame without recomputing the whole scoreboard. Used at
-- the start of a frame, where only the active frame changes (no new rolls yet).
function UI.setCurrentFrame(currentFrame)
    UI.send('score', { current = currentFrame })
end

local promptKind = nil
function UI.setPrompt(kind)
    if promptKind == kind then return end
    promptKind = kind
    if kind == 'play' then
        UI.send('prompt', { visible = true, locked = false, key = 'E', label = Lang.interact })
    elseif kind == 'taken' then
        UI.send('prompt', { visible = true, locked = true, label = Lang.lane_taken })
    else
        UI.send('prompt', { visible = false })
    end
end
function UI.hidePrompt() UI.setPrompt(nil) end

RegisterNUICallback('nuiReady', function(_, cb)
    SendNUIMessage({ action = 'lang', lang = Lang })
    cb('ok')
end)

--------------------------------------------------------------------------------
-- Game state
--------------------------------------------------------------------------------
local active = false

-- Server-authoritative set of locked lanes: [laneIndex] = true. Kept in sync by
-- the server so other players see an occupied lane as taken.
local laneLocked = {}
RegisterNetEvent('sh-bowling:laneStates', function(locked)
    laneLocked = locked or {}
end)

--- Send a result banner
local function announce(kind, value)
    if kind == 'strike' then
        UI.send('banner', { kind = 'strike' })
        PlaySoundFrontend(-1, 'RACE_PLACED', 'HUD_AWARDS', true)
    elseif kind == 'spare' then
        UI.send('banner', { kind = 'spare' })
        PlaySoundFrontend(-1, 'CHECKPOINT_NORMAL', 'HUD_MINI_GAME_SOUNDSET', true)
    elseif kind == 'gutter' then
        UI.send('banner', { kind = 'gutter' })
    elseif kind == 'open' then
        UI.send('banner', { kind = 'open', downed = value })
    elseif kind == 'gameover' then
        UI.send('banner', { kind = 'gameover', total = value })
        PlaySoundFrontend(-1, 'RACE_PLACED', 'HUD_AWARDS', true)
    end
end

--- Throw one ball and return how many pins fell this roll.
---@param lane table
---@param frame number
---@return boolean thrown, number downed
local function doRoll(lane, frame)
    local thrown = Game.doThrow(lane, frame)
    if not thrown then return false, 0 end
    return true, Pins.countDowned()
end

--- Play the tenth frame (up to three balls with fresh racks on clears).
---@param lane table
---@param rolls number[]
local function playTenth(lane, rolls)
    -- Ball 1 (rack is already fresh from entering the frame).
    local ok, a = doRoll(lane, 10)
    if not ok then active = false; return end
    rolls[#rolls + 1] = a
    UI.updateScore(rolls, 10)

    if a == 10 then
        announce('strike')
        Pins.reset(lane)            -- fresh rack for ball 2
    else
        Pins.removeDowned()
    end
    Wait(1200)

    -- Ball 2.
    local ok2, b = doRoll(lane, 10)
    if not ok2 then active = false; return end
    rolls[#rolls + 1] = b
    UI.updateScore(rolls, 10)

    local third = false
    if a == 10 then
        announce(b == 10 and 'strike' or 'open', b)
        third = true
        if b == 10 then Pins.reset(lane) else Pins.removeDowned() end
    elseif a + b == 10 then
        announce('spare')
        third = true
        Pins.reset(lane)            -- fresh rack for the bonus ball
    else
        announce(a + b == 0 and 'gutter' or 'open', a + b)
    end
    Wait(1200)

    -- Ball 3 (bonus).
    if third then
        local ok3, c = doRoll(lane, 10)
        if not ok3 then active = false; return end
        rolls[#rolls + 1] = c
        UI.updateScore(rolls, 10)
        Wait(1000)
    end
end

--- Run a complete game on a lane ({ throw = vec4, pins = vec3|nil }).
---@param lane table
---@param laneIndex number|nil  fixed-lane id to release on finish (nil for debug)
local function runGame(lane, laneIndex)
    active = true
    local rolls = {}

    ClearPedTasksImmediately(cache.ped)
    
    UI.setVisible(true)
    UI.updateScore(rolls, 1)
    Pins.reset(lane)
    lib.notify({ title = Lang.title, description = Lang.started, type = 'inform' })

    local frame = 1
    while frame <= 10 and active do

        UI.setCurrentFrame(frame)

        if frame < 10 then
            -- Ball 1.
            local ok, a = doRoll(lane, frame)
            if not ok then active = false; break end
            rolls[#rolls + 1] = a
            UI.updateScore(rolls, frame)

            if a == 10 then
                announce('strike')
                Wait(1300)
            else
                Pins.removeDowned()
                Wait(900)
                -- Ball 2.
                local ok2, b = doRoll(lane, frame)
                if not ok2 then active = false; break end
                rolls[#rolls + 1] = b
                UI.updateScore(rolls, frame)

                if a + b == 10 then
                    announce('spare')
                elseif a + b == 0 then
                    announce('gutter')
                else
                    announce('open', a + b)
                end
                Wait(1300)
            end

            frame = frame + 1
            if active and frame <= 10 then Pins.reset(lane) end
        else
            playTenth(lane, rolls)
            frame = 11
        end
    end

    -- Wrap up.
    if active then
        announce('gameover', UI.updateScore(rolls, 10))
        Wait(4500)
    end

    Pins.removeAll()
    Game.removeBall()
    UI.send('hud', { visible = false })
    UI.setVisible(false)
    active = false
    if IsEntityAttached(cache.ped) then DetachEntity(cache.ped, true, true) end
    FreezeEntityPosition(cache.ped, false) -- release the between-frames lock
    if laneIndex then TriggerServerEvent('sh-bowling:releaseLane', laneIndex) end
end

--- Start a game on the given lane.
---@param lane table|nil
---@param laneIndex number|nil  fixed-lane id to reserve on the server (nil = debug)
local function startGame(lane, laneIndex)
    if active then
        return lib.notify({ description = Lang.already_playing, type = 'error' })
    end

    if cache.vehicle or IsEntityDead(cache.ped) then return end

    active = true
    UI.hidePrompt()

    if laneIndex and not lib.callback.await('sh-bowling:reserveLane', false, laneIndex) then
        active = false
        return lib.notify({ description = Lang.lane_taken, type = 'error' })
    end

    if not lane then
        local coords = GetEntityCoords(cache.ped)
        lane = { throw = vector4(coords.x, coords.y, coords.z, GetEntityHeading(cache.ped)), pins = nil }
    end

    CreateThread(function() runGame(lane, laneIndex) end)
end

--------------------------------------------------------------------------------
-- Debug command
--------------------------------------------------------------------------------
RegisterCommand(Config.DebugCommand, function()
    if not Config.Debug then return end
    if active then
        active = false
        Game.requestCancel()
        lib.notify({ description = Lang.cancelled, type = 'inform' })
        return
    end
    startGame(nil)
end, false)

--------------------------------------------------------------------------------
-- Fixed lanes
--------------------------------------------------------------------------------
CreateThread(function()
    -- Sync the current lock state in case lanes are already taken when we load.
    laneLocked = lib.callback.await('sh-bowling:getLaneStates', false) or {}

    for i, lane in ipairs(Config.Lanes) do
        local t = lane.throw
        local point = lib.points.new({
            coords = vector3(t.x, t.y, t.z),
            distance = Config.InteractDistance,
        })

        function point:onEnter()
            if active then return end
            UI.setPrompt(laneLocked[i] and 'taken' or 'play')
        end

        function point:onExit()
            UI.hidePrompt()
        end

        function point:nearby()
            if active then
                UI.hidePrompt()
                return
            end

            if laneLocked[i] then
                UI.setPrompt('taken')
                return
            end

            UI.setPrompt('play')
            if IsControlJustReleased(0, 38) then
                startGame(lane, i)
            end
        end
    end

    for _, b in ipairs(Config.Blips or {}) do
        local blip = AddBlipForCoord(b.coords.x, b.coords.y, b.coords.z)
        SetBlipSprite(blip, b.sprite)
        SetBlipAsShortRange(blip, true)
        SetBlipScale(blip, b.scale)
        SetBlipColour(blip, b.color)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(b.label)
        EndTextCommandSetBlipName(blip)
    end
end)

--------------------------------------------------------------------------------
-- Cleanup
--------------------------------------------------------------------------------
AddEventHandler('onResourceStop', function(resource)
    if cache.resource ~= resource then return end
    active = false
    Pins.removeAll()
    Game.removeBall()

    if IsEntityAttached(cache.ped) then DetachEntity(cache.ped, true, true) end
    FreezeEntityPosition(cache.ped, false)
end)
