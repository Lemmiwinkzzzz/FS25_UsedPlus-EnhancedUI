# UsedPlus Enhanced UI for Farming Simulator 25

A companion mod for the UsedPlus tab in the ESC menu. The tab keeps the layout and controls supplied by UsedPlus, follows the game's UI Scale setting, and fits the available menu area on different displays. The mod uses FS25's standard navigation and accept bindings for buttons and rows. Your existing keyboard and mouse controls still work.

## Install

1. Enable a copy of [UsedPlus](https://github.com/Seamforge/FS25_UsedPlus/releases) installed as `FS25_UsedPlus.zip`.
2. Put `FS25_UsedPlusEnhancedUI.zip` in the FS25 mods folder alongside UsedPlus and enable it for the save. The ZIP name uses the FS25 mod identifier format.
3. Open the UsedPlus tab in the ESC menu. Move with your standard menu controls and use the normal accept button. Page, back, and shortcut bindings follow the game's controls.

For multiplayer, use matching copies of both mods in the session's mod set. The companion runs its UI code on clients.

## Compatibility

The patch was built against UsedPlus release source tags `v2.14.2` and `v2.15.4.98-pre1`, and upstream commit `c16fd64`. For high UI Scale settings, the tab uses the largest proportional scale that fits under its native header. Pre-existing long labels can still truncate within their original columns.

This is a preview build. Lua and simulated menu checks cover the two current layouts and the stable layout. Live FS25 controller, display, and multiplayer checks are pending.

## Build the mod ZIP

From the repository root, run:

```sh
zip -X FS25_UsedPlusEnhancedUI.zip modDesc.xml icon.dds scripts/EnhancedUI.lua
```

The mod ZIP must have `modDesc.xml` at its root.
