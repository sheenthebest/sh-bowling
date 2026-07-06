# sh-bowling

A standalone, physics-based bowling minigame for FiveM with a full 10-frame scoring system, a skill-based throw mechanic, and a clean custom UI. No framework required - the only dependency is [ox_lib](https://github.com/overextended/ox_lib).

> [!IMPORTANT]
> **This is the script only - no interior/map is included.**

## Description

Players walk up to a bowling lane, press a key, and play a complete game of ten-pin bowling. Each throw is skill-based: line up your position, time a power bar, then time an accuracy needle to curve the ball left or right. Pins are real physics objects, so knock-downs, deflections and split leaves all happen naturally. Scoring follows proper bowling rules, including strikes, spares and bonus balls.

Lanes are defined in the config and can be placed anywhere on the map. An in-game visual lane builder lets you position the throw spot and pin deck by eye and copy a ready-made config entry to your clipboard - no manual coordinate hunting.

## Installation

1. **Install the dependency.** Make sure [ox_lib](https://github.com/overextended/ox_lib) is installed and started **before** this resource.
2. **Add the resource.** Drop the `sh-bowling` folder into your server's `resources` directory.
3. **Start it in your `server.cfg`** (after ox_lib):
   ```cfg
   ensure ox_lib
   ensure sh-bowling
   ```
4. **Restart your server** (or `ensure sh-bowling`).

