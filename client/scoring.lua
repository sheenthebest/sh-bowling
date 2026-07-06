Scoring = {}

--- Symbol for a single pin count (0 shows as a dash).
local function pins(n)
    if n == 0 then return '-' end
    return tostring(n)
end

--- Compute the frame breakdown and total score from a list of rolls.
---@param rolls number[] pins knocked down on each throw, in order
---@return table frames  array of { marks = {string,...}, score = number|nil }
---@return number total  current known total score
function Scoring.compute(rolls)
    local frames = {}
    local total = 0
    local i = 1

    for f = 1, 10 do
        local frame = { marks = {}, score = nil }

        if f < 10 then
            local r1 = rolls[i]
            if r1 == nil then
                frames[f] = frame
                break
            end

            if r1 == 10 then
                -- Strike: shown in the right box by convention.
                frame.marks = { '', 'X' }
                local b1, b2 = rolls[i + 1], rolls[i + 2]
                if b1 ~= nil and b2 ~= nil then
                    total = total + 10 + b1 + b2
                    frame.score = total
                end
                i = i + 1
            else
                local r2 = rolls[i + 1]
                frame.marks[1] = pins(r1)
                if r2 == nil then
                    -- Frame still open (only the first ball thrown).
                    frames[f] = frame
                    break
                end
                if r1 + r2 == 10 then
                    frame.marks[2] = '/'
                    local b1 = rolls[i + 2]
                    if b1 ~= nil then
                        total = total + 10 + b1
                        frame.score = total
                    end
                else
                    frame.marks[2] = pins(r2)
                    total = total + r1 + r2
                    frame.score = total
                end
                i = i + 2
            end
        else
            -- Tenth frame: up to three balls.
            local a, b, c = rolls[i], rolls[i + 1], rolls[i + 2]
            if a == nil then
                frames[f] = frame
                break
            end

            -- First ball.
            frame.marks[1] = (a == 10) and 'X' or pins(a)

            -- Second ball.
            if b ~= nil then
                if a == 10 then
                    frame.marks[2] = (b == 10) and 'X' or pins(b)
                elseif a + b == 10 then
                    frame.marks[2] = '/'
                else
                    frame.marks[2] = pins(b)
                end
            end

            -- Third ball (only earned by a strike or spare).
            if c ~= nil then
                if b ~= nil and a == 10 and b ~= 10 and b + c == 10 then
                    frame.marks[3] = '/'
                else
                    frame.marks[3] = (c == 10) and 'X' or pins(c)
                end
            end

            -- Score once the frame is complete.
            local complete =
                (a == 10 and b ~= nil and c ~= nil) or                -- strike + 2 balls
                (a ~= 10 and b ~= nil and a + b == 10 and c ~= nil) or -- spare + 1 ball
                (a ~= 10 and b ~= nil and a + b < 10)                  -- open frame
            if complete then
                total = total + a + (b or 0) + (c or 0)
                frame.score = total
            end
        end

        frames[f] = frame
    end

    return frames, total
end

return Scoring
