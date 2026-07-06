return {

    -- Active language. Must match a file in locales/ ('en' -> locales/en.lua)
    Locale = 'en',

    Debug = false, -- prints, commands
    DebugCommand = 'debugbowling',
    BuilderCommand = 'bowlingbuild',

    Models = {
        ball = `prop_bowling_ball`, -- the ball the player throws
        pin  = `prop_bowling_pin`,  -- one of these per pin (10 per rack)
    },

    Lane = {
        width      = 1.1,   -- how far (m) the player can strafe across the foul line
        pinSpacing = 0.305, -- distance (m) between neighbouring pin centres (default = 0.305)
    },

    -- Throw mechanics, difficulty tuning
    Throw = {
        minForce      = 4.0,   -- ball speed at 0% power
        maxForce      = 25.0,  -- ball speed at 100% power
        strafeSpeed   = 0.9,   -- lateral positioning speed along the foul line (m/s)
        settleTimeout = 15000, -- ms before a still-rolling ball is force-stopped

        -- The ball prop has heavy rolling drag, so it decays to a crawl fast (worst
        -- at low power). While rolling toward the pins we top its speed back up to
        -- counter that. rollKeep = fraction of the launch speed to sustain
        -- (1.0 = no slowdown until the pins, lower = let it bleed off more).
        rollKeep      = 0.4,

        -- Timing mechanic. Tap SPACE to: start power -> lock power -> lock accuracy.
        powerSweep    = 3.15,  -- power needle speed (full 0->1 sweep). Higher = harder
        accSweep      = 3.7,   -- accuracy needle speed (-1..1 per pass). Higher = harder
        accuracyDev   = 3.0,   -- max heading deviation (deg) at the edge of the accuracy bar
    },

    Anim = {
        dict  = 'weapons@projectile@',
        stand = 'aimlive_l',        -- stance held while aiming
        throw = 'throw_l_fb_stand', -- played on release
        bone    = 57005,                 -- hand bone the ball attaches to
        offset  = vec3(0.21, 0.04, -0.1), -- ball position offset on the bone (m)
        rot     = vec3(-69.0, -71.0, 6.0), -- ball rotation offset on the bone (deg)
    },

    InteractDistance = 1.0,

    --   Each lane has:
    --   throw = vector4(x, y, z, heading)
    --   pins  = vector3(x, y, z)
    --   pinHeading = number -- OPTIONAL. Explicit rack angle (deg). Omit to auto-face the bowler.
    Lanes = {
        { throw = vector4(-145.98, -261.20, 44.14, 160.6), pins = vector3(-152.7442, -279.5610, 43.14411), pinHeading = 160.9 },
        { throw = vector4(-148.93, -260.08, 44.14, 160.7), pins = vector3(-155.6651, -278.2864, 43.14411), pinHeading = 160.5 },

        { throw = vector4(-151.72, -259.49, 44.14, 160.7), pins = vector3(-158.3620, -277.4920, 43.14411), pinHeading = 160.8 },
    },

    -- Map blips
    Blips = {
        { coords = vector3(-156.5, -257.0, 43.16), label = 'Bowling', sprite = 106, color = 5, scale = 0.8 },
    },
}
