# d8-doors

<!-- links -->
**Page:** [d8-doors on day8.steelhullstudio.nl](https://day8.steelhullstudio.nl/resources/r/10-d8-doors) · **Download:** [Nexus Mods, in the Day8 Addons pack](https://www.nexusmods.com/7daystodie/mods/14618) · [GitHub releases](https://github.com/SteelHullStudio/d8-doors/releases)

A free resource for servers of 7 Days to Die 3.5 that run [Day8](https://day8.steelhullstudio.nl/). Players install nothing by hand: the Day8 Launcher brings it. Questions, bugs and ideas: [issues](https://github.com/SteelHullStudio/d8-doors/issues).
<!-- links -->

![The lockpicking screen at a locked door](https://raw.githubusercontent.com/SteelHullStudio/d8-addons/main/docs/pictures/d8-doors.jpg)

Doors that close by themselves and know their owner, and a lockpicking minigame where skill counts.

## What you get

- Doors close by themselves after 5 seconds; locked doors, drawbridges, garage and vault doors are left alone.
- `/autoclose` switches that off or on for you.
- Press **H** at a locked door with a lock pick to pick it, pin by pin. Miss too often and the pick breaks.
- Server owners can change the times and keys, or forbid picking a door that another player owns.

## Install

1. Download the Day8 Addons pack from [Nexus Mods](https://www.nexusmods.com/7daystodie/mods/14618), or only `d8-doors-<version>.zip` from the [releases](https://github.com/SteelHullStudio/d8-doors/releases).
2. Unzip into the server folder (with the pack, you only need `resources/d8-doors`).
3. Add `ensure d8-doors` to `day8.cfg` and restart the server.

Needs Day8Core 0.7.156 or newer. To change settings, copy `config.default.lua` to `config.lua`.

## For developers: SetSpotlight (films and showcases)

Client export, the same in every d8 screen the showcase film shows (d8-minimap, d8-radar, d8-weight, d8-crops, d8-map,
d8-buildassist, d8-autosort, d8-doors):

```lua
local e = exports['d8-doors']
e.SetSpotlight(e, { place = 'frame', scale = 2, safe = { top = 0.12, bottom = 0.12, side = 0.04 },
    by = GetCurrentResourceName() })
-- ... film the screen ...
e.SetSpotlight(e, nil)   -- back to the player's own place and size
```

- `place`: `center` (the middle of the safe frame, at most `scale` times larger, never past it), `lift` (where it is,
  raised above the frame's bottom edge) or `frame` (a full-screen page inside the frame). Without `place`, this
  resource uses `frame`.
- `safe`: the part of the screen kept free at the top, the bottom and the sides (the film's bars are 9.5% high).
- Nothing is saved: the player's own position and size stay as they set them. When the resource named in `by` stops
  or restarts, the screen goes back by itself.
- d8-tour uses it for every stop whose subject is a screen (`spotlight = { resource = 'd8-doors' }`); see its README.
