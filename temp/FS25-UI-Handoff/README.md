# FS25 mod UI development handoff

## Start here in a new Codex chat

> Download the [FS25 UI handoff package](https://raw.githubusercontent.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/ui-handoff/temp/FS25-UI-Handoff/FS25-UI-Handoff.zip) from the [temporary GitHub folder](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/tree/ui-handoff/temp/FS25-UI-Handoff). Extract it and read `FS25-UI-Handoff.md`. Review the five images in `examples/` and the results in `test-results.txt`. If you cannot download the ZIP, read this folder's README and identify any files you could not inspect.
>
> I am developing a separate Farming Simulator 25 mod. Use this document as a reference for its interface and controls. First inspect the new repository, its instructions, its existing input bindings and the FS25 GUI code available to you. Identify the screens, states, fields, actions and existing callbacks. Show how each action maps to controller, keyboard and mouse. Reuse the interaction rules below where applicable. Use the new mod's own names, assets, translations, screen IDs and gameplay logic. Do not add a dependency on UsedPlus.
>
> Show a representative screen with controller and keyboard prompts before making broad visual changes. Include the narrowest supported layout and a state with a disabled action. Provide inline PNG images for phone viewing. Label mockups and in-game captures separately. Keep the implementation local to this mod. Report what you tested and what still needs an in-game check.

**Scope assumption.** The new mod has forms, selectable options and action buttons similar to UsedPlus Enhanced UI. Its actual gameplay and screen list are unspecified. Apply only the relevant examples. The new project's instructions take precedence. This handoff gives no authority to change another repository, publish a build or modify gameplay.

**Reference baseline.** [UsedPlus Enhanced UI v0.6.3.4](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/tree/v0.6.3.4), commit `1cb5fd9ada845b86d0a01411ca079cd96de9e600`. The original [UsedPlus project](https://github.com/Seamforge/FS25_UsedPlus) supplies the underlying systems. The examples below describe the tagged implementation, player feedback and recommendations for the new project. Verify engine behavior against the target FS25 version. The sizes and key assignments below are project choices, not a GIANTS standard.

## 1. Decisions to carry forward

- Use one common layout, focus system, caption style, footer and numeric keypad across the mod. Give each screen its own content, actions and validation.
- Preserve the information, meaning, colors and hierarchy of an existing interface. Ask before removing information. Prefer a single view for related operations that the player must compare. Keep unrelated tasks separate.
- Use the available space. Keep native navigation and the bottom action bar clear. Avoid a second title when the page is already identified. Put a dialog's controls at its own lower edge.
- Make it clear which items are labels, editable fields, selectors and buttons. Display arrows only when a field has discrete choices. A number shown in a report is not an input field.
- Keep button text the same size everywhere at a given resolution and UI scale. Enlarge the available area or wrap groups before reducing legibility.
- Use the left stick for focus in both axes. Use the D-pad within a field. The keypad uses the D-pad alone for movement. Do not require triggers.
- Distinguish focus, selection and execution. Give a reason for an unavailable action. Opening a screen or moving focus must never purchase, sell, repair or charge anything.
- Retain native keyboard entry, mouse clicks, controller symbols and user bindings. Do not add a new UI scale setting or a permanent HUD message.

## 2. Input contract

The examples use Xbox labels and the reference keyboard layout. Physical bindings can change. Resolve the active FS25 action for each device and show its actual symbol. Keep the handler and its prompt in agreement.

| Intent | Controller | Keyboard | Required result |
|---|---|---|---|
| Move focus | Left stick in four directions | Tab or Shift+Tab, up or down arrow | Move to the next eligible control. Skip unavailable targets. |
| Adjust a selector | D-pad left or right | Left or right arrow | Move through the available values within the field. |
| Select or edit | A | Enter | Activate the focused control. A button executes its own labeled action. |
| Primary dialog action | Y | Ctrl+Enter | Run the enabled main action shown in the footer. |
| Secondary dialog action | X | Space | Run the enabled alternative shown in the footer. |
| Back or cancel | B | Esc | Close the topmost window or cancel the current edit. Restore focus. |
| Previous or next page | LB or RB | Q or E | Change pages only where paging is available. |
| Mouse | — | Point and click | Use the same command and validation as keyboard or controller. |

**Exceptions matter.** On the reference dashboard, Y or keyboard X opens the loan form. Controller X or Space opens the credit report. Those are page shortcuts. Do not copy them as universal commands. The Dealer reused the UsedPlus Tires binding, normally T, with RB as a conditional fallback. The new mod should choose a free, appropriate binding and check conflicts. A read-only report may need only Back or Close. A map context list uses native FS25 list navigation after focus moves to the list.

### Native action mapping and dispatch

- In the reference, `MENU_AXIS_LEFT_RIGHT` and `MENU_AXIS_UP_DOWN` carry both analog and digital input. The analog flag in `Gui:onMenuInput` distinguishes stick movement from D-pad actions in gamepad mode. Check whether the target's local screen callbacks preserve this distinction before adding any global hook.
- The reference uses `MENU_ACCEPT` for selection, `MENU_ACTIVATE` for a secondary action, `MENU_BACK` for Back, and `MENU_PAGE_PREV` and `MENU_PAGE_NEXT` for paging. The name `MENU_CANCEL` is misleading here. The addon maps it to the controller's primary Y action in selected dialogs. B remains Back. Keyboard Ctrl+Enter checks Ctrl plus `MENU_ACCEPT`. An ordinary Enter must not also trigger that shortcut.
- Keep a list of eligible controls for the active screen. Treat a selector and its internal arrows as one focus target. Exclude static labels, hidden children, inactive fields, disabled buttons and controls behind a modal window.
- On open, focus the first useful, safe control. On return, restore the previous control if it is still valid. If an option vanishes after a refresh, move to the nearest eligible option. Do not reset focus on each frame.
- Give a vertical move preference to the next row in the same column. Give a horizontal move preference to a control in the same row. For asymmetric layouts, specify the neighbor explicitly. Remember the last option when returning from a side panel. Use a deterministic Tab order and reverse it for Shift+Tab.
- The reference starts with a 0.45 axis threshold, a 360 ms delay before the first repeat and a 160 ms repeat interval. Clear held input on release, dialog close or device change. Test analog drift and a held key across consecutive windows.
- Handle one action once. Check the active listener, active page, input ownership and whether the frame has already consumed the event. Pass unrelated events through unchanged. A modal window owns input while it is open. An unhandled mouse release may need a fallback only if the original control did not already handle it.

## 3. Footer and button callouts

A callout is a key or controller symbol followed by a short action label. A **navigation hint** explains a gesture. An **action button** performs a command and has a real click target. Draw them differently enough that the player can tell which is clickable.

### Placement

1. Put a flat, dark strip inside the bottom edge of the owning window. Reserve its full height before placing the body. Include any frame, button bar and bottom padding in the bounds.
2. Put navigation hints on the left. Put action buttons on the right. A common action order is primary, secondary, Back. Keep Back at the right edge. Keep each symbol with its own label.
3. If the two groups do not fit, use a hint row above the action row. Keep both inside the window. Center the keypad hints above its own action row. Omit redundant navigation hints on a close-only window.
4. For a full menu page, measure the actual native bottom bar and the leftmost visible native button. Use the free area to its left. If insufficient, place the hint strip immediately above the bar. Do not draw on top of native controls.
5. Measure every possible hint set when the window opens. Reserve the tallest set so that changing focus does not move controls. Recalculate when device, bindings, language, available actions, display size or UI scale change. Measure the actual strings, including translated labels and modifier keys.
6. If extra rows change the available dialog size, check wrapping again. Stop once the layout fits or a defined fallback is required. Protect against a loop. Keep the footer reachable even when the body must scroll.

**Example rows.** Brackets represent keycaps in these diagrams. Use native controller symbols in the game.

```text
[LS] Move focus   [D-pad L/R] Change choice   [A] Select       [Y] Pay now   [X] Finance   [B] Back

[Tab / Shift+Tab] Focus   [Up/Down] Move   [Left/Right] Change choice   [Enter] Select
                                                      [Ctrl+Enter] Pay now   [Space] Finance   [Esc] Back

                     [D-pad] Choose key   [A] Enter digit
                     [X] Erase   [Y] Apply   [B] Cancel
```

### Reference dimensions

Keep two measurement systems separate. XML dimensions are design units scaled with the layout. Caption and hint metrics use the display height and native UI scale. Multiplying text by the dialog scale a second time produces inconsistent labels.

- Let `H` be the display height in pixels and `S` be the FS25 UI scale multiplier, where 100% is 1.
- Use `T = 18 × S × max(1, H / 1080)` for the nominal caption size in display pixels. This is the engine text-size input. Actual visible letter height depends on the font.
- Use `G = T / 0.74` for the navigation symbol height. For normalized screen coordinates, use `G / screenWidth` horizontally and `G / H` vertically. Keep icons square in physical pixels. Measure a named keycap by its actual width.
- These ratios describe the custom navigation legend. Native action buttons use their own measured key or icon widths. Include the full glyph and its offset before fitting the caption.

| Item | Rule | At 1080p and 100% UI scale |
|---|---|---|
| Bold caption and hint label | T | 18 px |
| Navigation symbol height | G | Approximately 24.3 px |
| Space between symbol and label | 0.22 × G | Approximately 5.4 px |
| Space between complete hints | 0.65 × G | Approximately 15.8 px |
| Row-to-row pitch | 1.12 × G | Approximately 27.2 px |
| Space between symbols in one combination | 0.10 × G | Approximately 2.4 px |

At 100% scale, the calculated caption sizes are 18 px at 1280 × 800, 18 px at 1920 × 1080, 24 px at 3440 × 1440 and 36 px at 3840 × 2160. Confirm actual appearance with the in-game font.

| Reference layout | Design dimensions from v0.6.3.4 |
|---|---|
| Standard two-row dialog | Extend the panel by 76 units. Inset both sides by 12. Use 27 for the hint slot, 42 for the action row and 4 between action buttons. Limit each regular action to 220 or its available share. |
| Wide workshop | A 1360-unit panel has a 53-unit footer. The hint area starts at 16 and is 708 × 43. The action group starts at 735 and is 620 × 38. Primary, secondary and Back slots are 272, 189 and 154 units wide. |
| Custom single-row dialogs | Some use 44 units for the strip and 42 for the action row. The fluid dialog uses 53 units. Reserve more height when hints wrap. |

Use these as starting dimensions. Do not copy absolute coordinates into a window of another size. Keep a minimum gap between the groups. If an essential action still clips, widen its slot or move the group to another row. For an unusually long caption, the reference can reveal the full localized text on focus or hover. Avoid relying on this fallback for prices, warnings or essential commands.

### Symbols, typography and color

- Use the native FS25 font. Use bold white sentence-case action labels such as “Pay now” and “Change value”. Preserve acronyms, model numbers, proper names, user text, prices and translations. Use uppercase for conventional short key names where appropriate.
- Resolve logical actions through the active input display. The reference uses `g_inputBinding:getInputHelpMode()`, `g_inputDisplayManager:getControllerSymbolOverlays` and `getKeyboardInputActionKey`. Use the device's symbols for bound actions. Use a named keycap such as LS or D-pad L/R for gestures that share one logical axis. Use a plus for simultaneous inputs and an alternative separator for equivalent choices.
- Use a native `ButtonOverlay` for named keys. Center the symbol inside the keycap. Center the **complete symbol and caption group** horizontally and vertically inside each action button. Center the hint label vertically on its symbol. Remove inherited indentation and stale offsets. Account for native icon offsets once. Recheck shadow placement, pressed and focused states, multi-key chords and separate text overlays.
- Render hints only for available gestures. For example, show “Change value” on a selector, “Toggle” on a checkbox and “Edit amount” on an editable amount. Remove LS on the keypad. Keep a relevant but unavailable action visible and dimmed when the player needs to understand why it is blocked. Disable the matching shortcut and click handler.
- The following values are engine RGBA inputs. Preserve the engine's color handling. A direct CSS conversion can look different.

| Element | RGBA from the reference |
|---|---|
| Dialog background | `0.020, 0.025, 0.021, 1` |
| Footer background | `0.013, 0.017, 0.014, 1` |
| Hint keycap background | `0.012, 0.025, 0.009, 1` |
| Hint symbol | `0.68, 0.92, 0, 1` |
| Hint label | `1, 1, 1, 1` |
| Focus outline | `0.66, 0.91, 0.02, 1` at 2 display pixels |
| Selected workshop option outline | `0.48, 1, 0.74, 1` at 2 display pixels |

The bright outline identifies the control that will receive input. A persistent selection mark identifies the chosen option. Use text or a distinct mark as well as color. Draw the outline around the actual hit area. Avoid raised borders, decorative rules and the extra teal line below a window.

## 4. Forms, comparisons and error states

### One keypad for manual numeric entry

1. Identify the field type from its definition. Keep selectors for finite lists and plain editable boxes for free numbers. Do not infer a numeric field from digits in a name.
2. With keyboard and mouse, let the player type in the field or the existing text editor. Keep caret movement, delete, backspace and Enter behavior. Do not display the controller keypad merely because a controller is connected.
3. In controller mode, activate an editable numeric field with A. Open one reusable modal with the caption, current value, units or limit, decimal permission, maximum length, validation function and commit callback supplied by the field.
4. Use a 1–9 grid with 0 below the middle. Show a decimal key only when allowed. Focus 1 on open. D-pad in four directions moves between keys. Ignore the stick. A enters a digit, X erases, Y applies a valid value and B cancels.
5. The first digit replaces the original value. Erase before any typing clears the original value. Subsequent presses erase one character. Apply edits only this field. It must not also submit the parent form. Cancel restores the original data.
6. Revalidate the target and permitted range before commit. An object or listing can change while a modal is open. Recalculate dependent totals through the original callback. Restore focus to the original field and clear all prior keypad state before reuse.

The reference loan uses whole currency units with a minimum of 1,000 and a calculated ceiling. A listing-price editor can allow decimals. These are field-specific examples. Do not transfer the loan rules to another type of number.

### A single comparison screen

A practical arrangement for a new service or configuration screen is a top status strip, choices on the left, current and projected effects on the right, then the selected choice, total and actions at the bottom. Keep corresponding values aligned. Show units and use the same status colors everywhere. Use short explanations next to decisions that could be misunderstood.

The reference workshop combines repair, paint, tires and inspection. The player can see which values describe wear, which describe system reliability and which indicate a repair limit. Some values require an inspection. Keep them hidden until the original system permits access. Clearly identify estimates. Never change authoritative data to calculate a preview.

**Worked interaction.** Move the stick down to the repair row. Use D-pad right to highlight 50%. Press A to select it. The summary now shows the selected percentage, projected condition and total. Move focus to another option. The previous selection remains identifiable and payment for the stale choice is disabled. Select the new option or return to the selected one. Y starts the payment flow. X starts financing only if available. Keep any original confirmation dialog. A mouse click on the same option must produce the same summary.

**Eligibility.** Let the player inspect an unavailable choice if the underlying rules allow a preview. Show the actual reason for the disabled action beside the choice, including the current and required values when known. Refresh when inputs change. Avoid a repeated popup. For example, a zero loan limit can result from collateral and debt. Do not blame a credit score until the underlying calculation confirms it.

## 5. Implementation order and failure prevention

1. **Inventory the new mod.** For each screen, list entry points, parent, first focus, fields, value types, visible and disabled states, keyboard and gamepad actions, existing click callbacks, confirmation rules, localization keys and return focus. Include empty lists, error states, nested dialogs and optional integrations.
2. **Build one representative screen.** Use local GUI XML, native buttons and the existing FS25 focus manager where possible. Separate screen content, active actions, input routing, layout and presentation. Derive click handlers, keyboard shortcuts and callouts from the same action definition. Use unique mod-prefixed identifiers.
3. **Measure the safe area.** For a full page, measure the actual navigation rail, parent and native button bar. The reference uses a 10-unit page gutter and 16-unit rail clearance. It allows different horizontal and vertical layout factors for the page. Keep icons proportional. A centered dialog uses one scale factor constrained by both width and height.
4. **Retain a base layout.** Capture unscaled positions, sizes, margins, icon dimensions, text offsets, clipping areas and hitboxes once per GUI tree. Recompute from that base. Never multiply the previous result on each open. The reference enlarges small legacy dialogs by a target factor of 1.35 against a 1080-height design and caps the result at 96% of the available width and height. A new mod can author the correct dimensions directly.
5. **Load safely.** During XML preload use fixed action button dimensions, `textLayoutMode="overflow"`, `textMaxNumLines="1"`, `fitToContent="false"`, `textAutoWidth="false"` and `textAutoHeight="false"` for the reference footer pattern. Defer final text fitting until controls and fonts are ready. Do not trigger a resize while the engine is still constructing the button. Fit visible text only after the action glyph is known.
6. **Scope the work.** Prefer controllers registered to the new mod's own screens. The reference had to adapt another mod at runtime. Its global wrappers are not a template for a standalone mod. If a wrapper is necessary, match the exact owner, view and active listener. Preserve original arguments, callbacks, return values and event-consumption rules. Leave unfamiliar UI structures unchanged.
7. **Refresh only when needed.** Recompute layout on open or a relevant change. Refresh prompts on focus, device, binding or action changes. Restore shared menu settings after drawing. Release overlays, registered input events and subscriptions on teardown. Do not perform UI work on a dedicated server.
8. **Extend after review.** Reuse the validated controls across all relevant screens. Test each screen separately. One shared helper does not prove that every screen calls it.

### Problems seen during development

| Symptom | Prevention or diagnostic |
|---|---|
| Map opened with blank lists, overlapping messages and missing values | A footer initialization regression affected native startup. The correction deferred caption fitting and isolated native GUI loading. Test a cold start and the map before opening the new UI. Check the first Lua error. The separate mouse complaint was not established as the same defect. |
| A teal line remained below the dialog | The inherited dialog frame could draw after the replacement footer. Suppress the frame only on the owned panel and any relevant footer container. Do not hide it by painting outside the panel. |
| Button labels shrank, escaped the window or became ellipses | Size the footer before placing the body. Include glyph width, action gaps, wrapping and actual translated strings. Use the common caption height. |
| Text looked off-center | A profile offset or an independent text overlay shifted the caption. Align to the actual clickable bounds and account for the icon once. |
| A button showed no key or shared another command's key | A cloned button retained the source binding or hid a glyph. Bind the visible instance, refresh on device changes and check sibling conflicts. |
| Keypad keys appeared blank | Check the active profile, glyph contrast and draw order for every state. Verify that the face does not cover its digit. |
| A label contained “Missing … in l10n_en.xml” | Check the translation key and mod environment. Define the new mod's own strings. Test another language and preserve proper names. |
| The stick changed values or the D-pad moved between fields | The engine can combine both into one menu axis. Preserve the physical input distinction before routing it. |
| The wrong item received an action | Restore focus only to an enabled member of the active view. Store selection separately and recheck identity on confirmation. |
| A report or warning exposed unrelated player information | Route by requester, driver or affected farm. Do not assume the host performed the action. |

## 6. Multiplayer boundary

For a display-only mod, keep the interface client-side. If the new project includes transactions, delegate them to the existing authoritative system. Keep payment, delivery, ownership and notification code separate from visual controls.

- Recheck the requester, permissions, target, availability, price and balance on the server. A disabled button is a usability feature, not an authorization check.
- Use a single confirmation path. Block duplicate submissions while a result is pending. Confirm the outcome before displaying success. If a transaction has multiple steps, define how to recover from a failed step without leaving a charge or duplicate item.
- Send personal results to the initiating player, driving warnings to the current operator, and shared notices to the correct farm. Check for an existing result event before sending another notice. Test host, remote player, same farm, other farm and dedicated server separately.
- The reference purchase and notification scripts contain UsedPlus-specific compatibility work. Do not copy their hooks into a new UI. They do not establish the cause of every base-game or third-party notification.

## 7. Verification plan for the new mod

Before implementation, fill one row per meaningful screen state. Repeat the check after each change to a shared component.

| Screen and state | First focus | Move and adjust | Select | Primary | Secondary | Back returns to | Disabled reason |
|---|---|---|---|---|---|---|---|
| Example service window, no choice | First enabled service | Stick moves between rows, D-pad browses choices | Set service and price | Unavailable | Unavailable | Dealer | No selection |
| Example service window, valid repair | Selected preset | Same | Update selection | Pay now | Finance if eligible | Dealer | Show any funds or credit constraint |
| Example numeric editor | Digit 1 | D-pad only | Enter digit | Apply field | Erase | Original field | Invalid amount |
| Example read-only report | Close | No extra hint needed | Close if focused | — | — | Previous screen | — |

### Acceptance checks

- [ ] Test 1280 × 800, 1920 × 1080, 3440 × 1440 and 3840 × 2160. In layout tests exercise UI multipliers 0.75, 1.00, 1.10 and 1.25. In FS25 use the actual available settings and record them.
- [ ] Test empty, populated, maximum-length, unavailable and pending states. Include large currency values, long machine names, multiline warnings and a language with longer labels.
- [ ] Check all four window edges, hitboxes, icon proportions, text baselines, glyphs, button centering, row wrapping and disabled-state contrast. There must be no action outside the window, no stray frame and no overlap with native menu buttons.
- [ ] Complete every task with the controller alone, keyboard alone and mouse alone. Check Tab order in both directions. Confirm the D-pad cannot move between normal form fields. Check every visible shortcut against the action it executes.
- [ ] Change device while a selector, number editor and confirmation are open. Change one binding. Verify its symbol and behavior. Verify that the same press cannot reach the parent screen.
- [ ] Repeat open, close, cancel, reopen and return from a child window. Hold an input while closing. Verify no stuck focus, duplicate listeners or unintended action.
- [ ] Start a fresh game process. Open the map first, then the mod, then the map again. Check filters, balance, context actions, other native menus and mouse input. Load another save in the same process.
- [ ] If multiplayer is relevant, test host and client transactions, rejection, stale targets, double clicks and disconnects. Check final balances, ownership, inventory, notification recipient and save persistence.
- [ ] Record actual device, resolution, UI scale, mod versions and any first Lua error. Keep screenshots of narrow, wide and disabled states. Report untested cases explicitly.

### What was checked for this handoff

The reference checkout matched the tag above. All 12 Lua test files completed successfully under a local Lua 5.4 runner. The optional source-based checks used an extracted UsedPlus 2.14.2.5 tree through `USEDPLUS_ROOT`. The footer and keypad tests exercised the four display sizes and four scale multipliers above with simulated GUI behavior. The purchase footer test uses estimated text measurements. The original engine, physical devices, actual game fonts and a live multiplayer session were not run for this handoff. These results apply only to the reference project.

The companion archive includes `test-results.txt` and five illustrative PNG files. They are design references with sample data, not captures from the running release. Use the tagged code for exact behavior.

| File in the archive | What to inspect |
|---|---|
| `examples/dashboard-controller.png` | Native menu rail, three columns, guide, controller hints and page actions |
| `examples/dashboard-keyboard.png` | Same dashboard with keyboard prompts and wider keycaps |
| `examples/workshop-before-inspection.png` | Visibility of actions before the player has a report |
| `examples/workshop.png` | Side-by-side choices and effects, selection, total and local footer |
| `examples/keypad.png` | Earlier keypad prototype. Use the grid, focus and D-pad behavior. Its uppercase action labels predate the sentence-case rule. |

## 8. Source guide for Codex

Inspect the tagged files before adapting a behavior. Some scripts assume that another mod owns the GUI. A standalone mod can usually implement the same behavior with less code.

| Subject | Reference |
|---|---|
| Input routing, context hints, wrapping and rebinding | [Navigation.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/Navigation.lua) |
| Caption metrics, centering and overflow | [ButtonTypography.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/ButtonTypography.lua) |
| Casing and focus rendering | [InterfaceStyle.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/InterfaceStyle.lua) |
| Safe bounds, scaling, mouse handling and initialization | [EnhancedUI.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/EnhancedUI.lua) |
| Dialog footer dimensions and action bindings | [ReviewedLayouts.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/ReviewedLayouts.lua) |
| Native page bar and dashboard layout | [Dashboard.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/Dashboard.lua) |
| Shared number editor and eligibility | [FormControls.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/FormControls.lua) and [AmountEntry.xml](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/gui/AmountEntry.xml) |
| Single-screen workflow and action gating | [VehicleWorkshop.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/VehicleWorkshop.lua) and [VehicleWorkshop.xml](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/gui/VehicleWorkshop.xml) |
| Shortcut collisions and optional controller fallback | [DealerTires.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/DealerTires.lua) |
| Multiplayer case studies | [NotificationRouting.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/NotificationRouting.lua) and [PurchaseCompatibility.lua](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/scripts/PurchaseCompatibility.lua) |
| Regression tests | [Tagged test directory](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/tree/v0.6.3.4/tests) and [map startup test](https://github.com/Lemmiwinkzzzz/FS25_UsedPlus-EnhancedUI/blob/v0.6.3.4/tests/mapStartup.lua) |
| Engine documentation entry point | [GIANTS Developer Network](https://gdn.giants-software.com/) |

**Suggested first deliverable in the new chat.** Produce the screen inventory, a controller and keyboard mockup of the most crowded screen, and a list of unresolved binding or engine questions. Explain any deviation from these reference controls. Implement only the authorized scope. Keep release and publication separate from design review.
