-- d8-doors default configuration.
-- Copy to config.lua in this folder to customize without editing defaults.

Config = {
    -- Enable automatic closing of doors opened by players.
    AutoCloseEnabled = true,

    -- Default per-player auto-close preference (players can toggle with /autoclose).
    AutoCloseDefault = true,

    -- Delay in seconds before an opened door closes automatically.
    AutoCloseSeconds = 5,

    -- Ignore doors that are locked when auto-closing.
    IgnoreLockedDoors = true,

    -- Substrings of door block names that never close by themselves (drawbridges, garage and vault doors).
    ExcludeDoorKeywords = {
        'drawbridge',
        'garage',
        'vault',
    },

    -- Lockpicking settings
    Lockpick = {
        Enabled = true,
        DefaultKey = 'H',
        MaxDistance = 3.0,
        MaxServerDistance = 4.2,

        -- Item consumed when a lockpick breaks.
        ItemName = 'resourceLockPick',

        -- Whether to consume a lockpick on a successful unlock as well.
        ConsumeOnSuccess = false,

        -- Allow picking doors owned by another player (via land claim / door owner).
        AllowPickOwnedDoors = true,

        -- Cooldown in seconds between lockpick attempts per player.
        CooldownSeconds = 12,

        -- Number of tumbler pins to align in the minigame (2 to 5).
        Pins = 3,

        -- Sweet-spot width as a fraction of the tension bar (0.08 = hard, 0.22 = easy).
        SweetSpotWidth = 0.16,

        -- Needle sweep speed (cycles per second).
        NeedleSpeed = 0.78,

        -- Maximum failed strikes before the pick breaks and the attempt ends.
        MaxBreaks = 2,

        -- One-time unlock: automatically re-lock the door after it closes or after RelockSeconds.
        OneTimeUnlock = true,
        RelockSeconds = 20,
    },
}
