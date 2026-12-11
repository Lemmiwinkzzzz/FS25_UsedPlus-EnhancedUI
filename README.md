# UsedPlus Enhanced UI for Farming Simulator 25

A companion mod that makes UsedPlus screens and dialogs easier to read at the game's UI Scale setting. Finance & Searches fills the space beside the tab rail and above the bottom bar, with a larger three-column layout and room for descriptions to wrap. Custom dialogs scale proportionally within the safe area. Controller selection on the map hands focus directly to the native action list when it becomes available.

## Install

1. Enable [UsedPlus](https://github.com/Seamforge/FS25_UsedPlus/releases) installed as `FS25_UsedPlus.zip`.
2. Download `FS25_UsedPlusEnhancedUI.zip` from the [releases page](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/releases). Replace the previous ZIP if installed and enable the companion for the save.
3. Open a UsedPlus screen and use your normal FS25 controls. UI Scale is in the game's settings.

In [Silo](https://github.com/HLLMR-VENTURES/silo), open the installed mod's details. Silo reads the repository URL from the ZIP and fills the **GitHub repo** field. Select **Link** once to confirm the source for update checks.

For multiplayer, put matching copies of both mods on the host or dedicated server and on each player’s computer. The host runs the purchase compatibility checks. Players’ computers handle layout and controller focus.

## Coverage

The companion adapts UsedPlus's custom dialog layouts, including vehicle and land purchases, loans, finance, listings, searches, repairs, service tools, and administration. Controls that UsedPlus inserts into stock FS25 menus use the native menu layout.

The preview was checked against the shipped UsedPlus v2.14.2.5 ZIP and the upstream layouts at `c16fd64`. Simulations cover the Finance & Searches page and 37 dialogs at 1280 × 800, 1920 × 1080, 3440 × 1440, and 3840 × 2160, plus the map focus handoff and native text entry. Live FS25 checks are pending. Successful layout applications and map focus are recorded in `log.txt` with the prefix `[UsedPlus Enhanced UI]`.

## Multiplayer purchase preview

The host can resolve a store item by its installed mod package and XML path when another player uses a different mods folder. This runs through the shared store registry for vehicles, equipment, placeables, and other items that use that registry, regardless of which menu or mod requested the lookup. The host also sends authoritative farmland ownership changes to players when the normal ownership event has yet to carry the update.

With UsedPlus 2.14.2.5, the addon also checks vehicle financing, leases, used searches, lease buyouts, and land acquisitions against the host’s available assets before the applicable UsedPlus charge. The host log reports which checks activated. UsedPlus 2.14.2.5 requires a local shop connection to dispatch some vehicle deliveries. When that connection is unavailable, those purchases can be declined before charging.

Live multiplayer validation is pending. On a copy of a save, test a non-host purchase with different mods folders and verify both the farm balance and the ownership or delivery on the host and client. The checks cover store lookup and immediate ownership failures. An asset that fails later during loading can require a fix in its purchase handler.

## Build the mod ZIP

From the repository root, run:

```sh
zip -X FS25_UsedPlusEnhancedUI.zip modDesc.xml icon.dds scripts/*.lua
```

The mod ZIP must have `modDesc.xml` at its root.
