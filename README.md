# UsedPlus Enhanced UI for Farming Simulator 25

An independent companion to UsedPlus. Finance & Searches uses the available space beside the game’s tabs, with the finance, marketplace and credit columns above the reference guide. Sale and search actions have individual click targets. The loan, credit report and vehicle purchase dialogs share a layout, focus treatment and window-local command bar.

## Install

1. Install and enable [UsedPlus](https://github.com/Seamforge/FS25_UsedPlus/releases) as `FS25_UsedPlus.zip`.
2. Download **FS25_UsedPlusEnhancedUI.zip** from the [latest release](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/releases/latest). Place the ZIP directly in the FarmingSimulator2025 mods folder and enable both mods for the save. Replace an older copy of the addon.
3. In multiplayer, the host and joining players need the same two mod versions. The addon includes its GitHub repository URL for Silo’s update checks.

## Vehicle Workshop

At the dealer, Repair, Tires and Inspect open the corresponding section of one window for the selected vehicle. Use the tabs to compare a repair quote, choose tires or read the mechanic’s report. Moving between sections keeps the current repair percentage and tire grade. The footer shows the actions for the section you are viewing.

Inspection uses UsedPlus’s fee confirmation and cached reports. Pay Cash, Finance and tire replacement use the installed UsedPlus actions. The window honors the actions available at the entry point, including read-only fleet reports. Major Service keeps its own dealer action and operating-hour schedule.

## Used Vehicle Found

The used-offer window groups the asking price and availability with the vehicle, shows visible condition in two columns, and gives each inspection tier a full-size selectable button. The footer shows Buy As-Is, Cancel or Close, and View Report when a report is ready. Left stick moves focus across inspection quotes. Browsing a quote leaves the choice open until the player confirms it.

## Oil Service Tank

Open **Construction**, select your placed tank and choose **Sell**. FS25 shows the resale price and handles confirmation, payment and removal. In multiplayer, your farm must own the tank and your role must allow selling placeables. Player-placed tanks with a recorded farm owner keep that ownership across land transfers.

On foot, **Purchase Fluids** shows the current level and contents above the fluid and quantity selectors. Purchase and Cancel are in the window footer.

## Using the reviewed screens

| Control | Action |
| --- | --- |
| Left stick left / right | Move focus across fields |
| D-pad up / down | Move to the field above or below |
| D-pad left / right | Change a preset value or clear / select a collateral row |
| A | Activate the focused control or open the loan amount keypad |
| Y | Submit the loan or confirm an eligible purchase |
| B | Cancel or close |
| Dashboard | Y opens Take Loan, X opens Credit Report, and LB / RB change pages |
| Loan amount keypad | D-pad selects a digit, A enters it, X erases, Y applies, and B cancels |
| Dealer Tires | T on keyboard. On controller, use the displayed Tires binding or the right bumper when it is free in the dealer footer. |

The loan amount accepts whole currency units between 1,000 and the current collateral limit. Keyboard users can type directly, use Tab or Shift+Tab to move focus, and use Ctrl+Enter to confirm. Select Lease to inspect the terms even with insufficient credit. UsedPlus still decides eligibility and Confirm stays disabled when the farm cannot lease.

The game’s UI Scale and safe area govern layout. Farmland selection retains the addon’s controller focus handoff to the map action list.

## Multiplayer purchase compatibility

The host can resolve a store item by its installed mod package and XML path when another player uses a different mods folder. This runs through the shared store registry for vehicles, equipment, placeables, and other items that use that registry, regardless of which menu or mod requested the lookup. The host also sends authoritative farmland ownership changes to players when the normal ownership event has yet to carry the update.

With UsedPlus 2.14.2.5, the addon also checks vehicle financing, leases, used searches, lease buyouts, and land acquisitions against the host’s available assets before the applicable UsedPlus charge. The host log reports which checks activated. UsedPlus 2.14.2.5 requires a local shop connection to dispatch some vehicle deliveries. When that connection is unavailable, those purchases can be declined before charging.

Live multiplayer validation is pending. On a copy of a save, test a non-host purchase with different mods folders and verify both the farm balance and the ownership or delivery on the host and client. The checks cover store lookup and immediate ownership failures. An asset that fails later during loading can require a fix in its purchase handler.

## Build the mod ZIP

From the repository root, create a fresh archive with the following command.

```sh
zip -X FS25_UsedPlusEnhancedUI.zip modDesc.xml icon.dds scripts/*.lua gui/*.xml
```

The mod ZIP must have `modDesc.xml` at its root. GUI text, icons, account data, quotes, eligibility checks and transactions come from the installed UsedPlus and FS25. UsedPlus is by Seamforge and its contributors.
