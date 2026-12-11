# UsedPlus Enhanced UI for Farming Simulator 25

A companion mod that makes UsedPlus screens and dialogs easier to read at the game's UI Scale setting. Finance & Searches fills the space beside the tab rail and above the bottom bar, with a larger three-column layout and room for descriptions to wrap. Custom dialogs scale proportionally within the safe area. Controller selection on the map hands focus directly to the native action list when it becomes available.

## Install

1. Enable [UsedPlus](https://github.com/Seamforge/FS25_UsedPlus/releases) installed as `FS25_UsedPlus.zip`.
2. Download `FS25_UsedPlusEnhancedUI.zip` from the [releases page](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/releases). Replace the previous ZIP if installed and enable the companion for the save.
3. Open a UsedPlus screen and use your normal FS25 controls. UI Scale is in the game's settings.

In [Silo](https://github.com/HLLMR-VENTURES/silo), open the installed mod's details. Silo reads the repository URL from the ZIP and fills the **GitHub repo** field. Select **Link** once to confirm the source for update checks.

For multiplayer, use matching copies of both mods in the session's mod set. The companion runs its UI code on clients.

## Coverage

The companion adapts UsedPlus's custom dialog layouts, including vehicle and land purchases, loans, finance, listings, searches, repairs, service tools, and administration. Controls that UsedPlus inserts into stock FS25 menus continue to use the native menu layout. The existing UsedPlus actions, settings, and gameplay are used throughout.

The preview was checked against the shipped UsedPlus v2.14.2.5 ZIP and the upstream layouts at `c16fd64`. Simulations cover the Finance & Searches page and 37 dialogs at 1280 × 800, 1920 × 1080, 3440 × 1440, and 3840 × 2160, plus the map focus handoff and native text entry. Live FS25 checks are pending. Successful layout applications and map focus are recorded in `log.txt` with the prefix `[UsedPlus Enhanced UI]`.

## Build the mod ZIP

From the repository root, run:

```sh
zip -X FS25_UsedPlusEnhancedUI.zip modDesc.xml icon.dds scripts/EnhancedUI.lua scripts/FarmlandFocus.lua
```

The mod ZIP must have `modDesc.xml` at its root.
