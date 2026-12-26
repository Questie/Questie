# Forever controller interaction design

Xbox button names below refer to positions on the active controller. Prompts use the connected controller's
glyphs and the configured Shift modifier. The [gamepad guide](gamepad.md) covers the design principles.

The player should be able to find a quest, inspect a particular objective, use its item and return to play
without opening another quest journal. Keep the existing tracker rows, item icons, map pins and Questie tooltips.
The selection highlight and prompts disappear when the player leaves controller navigation.

For example, a player gathering planks for a repair quest can press Right to select the objective and X to see
where the planks are. After closing the map and walking to the site, they reopen the tracker on that objective.
B returns to the title, Left selects the hammer and A uses it. The player can do this while another quest stays focused.

## What a selection means

| Player intent | What changes | How it ends |
|---|---|---|
| Browse | Highlight one row, item or pin and preview its details. | Move or leave the view. |
| Show on map | Open the relevant zone and briefly highlight the requested locations. | The highlight fades. Blizzard keeps map control. |
| Focus quest | Emphasise one accepted quest through Questie's existing focus rules. | Unfocus or choose another quest. |
| Track quest | Include it in the tracked list. | Untrack it. Switching views never edits this list. |
| Set waypoint | Mark one explicitly chosen location. | Use the native marker controls or clear that same point. |

Use the verb that describes the result. A waypoint alone does not guarantee a navigation arrow. Never report
success based on a button press alone. Reflect the resulting state in the highlight, label or marker.

## Tracker

Enter through Blizzard's tracker shortcut (default LB + RB + D-pad Up). Wait for the opening buttons to release.
Return to the last visible quest title in this UI session, otherwise start at the first visible title.
Open All Quests if there are logged quests but no tracked rows. If the log is empty, leave control with Blizzard.
Never resume on Use, a menu or a confirmation.

### Moving around

| From a quest title | Result |
|---|---|
| Up / Down | Previous / next visible quest title in display order. Stop at the ends. |
| Left | Select the adjacent visible quest item. A second Left reaches a second item if present. |
| Right | Select the first visible unfinished objective. Continue Right through the remaining objectives. |
| LB / RB | Jump to the first quest in the previous / next visible group. With only one group, move by a page. |

Blizzard puts items on the [right of a quest][native-items]. [Questie's item column][item-layout] is on the left.
Follow the visible layout. A player can reach either an item or the first objective in one press, regardless of how
many of the other kind there are. Outline the exact icon when an item is selected.

Reverse direction to retrace the same steps. Stop at the outer edges. B from any child returns directly to its title.
Up, Down and shoulder jumps from a child land on a title. Skip hidden buttons, completed objectives, headers and timers.
Allow held Up / Down to repeat after a delay on the quest list only. Stop repeat on a redraw or change of view.
Horizontal presses never repeat or wrap into an item.

### Acting on the selection

| Selection | A / Cross | X / Square | Y / Triangle | B / Circle |
|---|---|---|---|---|
| Quest title | Focus / Unfocus | Show on map | Actions | Exit |
| Objective | Focus quest | Show objective | Actions | Return to title |
| Ready to turn in | Focus / Unfocus | Show turn-in | Actions | Exit |
| Item | Use item | — | Quest actions | Return to title |
| Actions | Choose | — | Close menu | Cancel |

The [native tracker][native-tracker] already teaches X for the quest map and Y for options. A direct map shortcut
saves a menu visit on each lookup. On an objective, A explicitly names the parent quest. X is how a player finds
that objective without changing focus or guessing which spawn they want.

**Actions.** The first row switches between **All Quests** and **Tracked Quests**. This makes Y then A a shortcut
that works from any selection. Below it, show applicable actions
for tracking, icon visibility, collapse, group sharing, narration and TomTom. Name the scope, such as **Hide objective
icons**. Only offer actions the selected row supports. B returns to the same selection. Retain the quest across a
filter change when visible, otherwise select the nearest title. If there are no tracked quests, keep All open and
explain how to track one. Restore the normal view and saved folds on exit.

**Items.** Show the item's name, charges and any known cooldown or range restriction. Keep unavailable actions in
their normal positions with a short reason. Use requires a fresh physical press on the selected item. Let Blizzard
handle targeting and return to the title after use if Questie still has control. Never queue use after combat.

To bind a quest item, select it in Blizzard's [bags][bags] and choose **More → Bind to Action Bar**. On Forever
build 71542, calling `GamepadActionBarEditFrame:BindItem` from the tracker opened the editor with Questie taint
and raised `ADDON_ACTION_FORBIDDEN`. X stays inactive while an item is selected.

**Opening the map.** Transfer control once. On success, remember the quest and, for an objective lookup, its identity
for the next explicit tracker shortcut. Restore that objective only if it still exists and is visible. Closing the map
alone never reopens the tracker. If the map cannot open, keep the selection and explain why.

The existing [mouse menu][show-on-map] can clear another focus and unhide saved icons. A direct X press must preserve
both. Use a temporary preview where possible. If the target cannot be shown without changing a preference, explain
the conflict and offer the explicit action separately. Keep the eligibility rules shared with the mouse.

## World map

Without a modifier, leave Blizzard's [map controls][native-map] intact, including Back, the quest panel, pan, zoom
and L3. A compact tooltip names the marker and hints at more details. Use the configured Shift modifier (LT / L2
by default). Holding it expands the same tooltip without requiring cursor movement.

| While looking at an actionable marker | Result |
|---|---|
| Modifier + A | Focus or unfocus an accepted quest. Leave the crosshair still. |
| Modifier + X | Next overlapping quest or objective. Show the selected name and position, e.g. **2 of 3**. |
| Modifier + Y | Open actions for the displayed marker. The modifier can now be released. |
| Modifier + B | Dismiss Questie's expanded controls. Keep them dismissed until the modifier is released. |
| Release modifier while browsing | Return to the compact tooltip and release input immediately. |

**Back always leaves one layer.** B cancels a confirmation, closes the actions menu, or dismisses expanded controls.
Closing the menu returns to the compact tooltip. Never let the same press also close the map. If Questie has no
action to offer, leave the listener hidden and let Blizzard handle Back. After release, ordinary B must work over
the same marker just as it does over empty space.

**Marker actions.** Offer **Set waypoint here** for a verified location and **Hide quest…** for an available quest.
Where applicable, offer **Track quest** or **Untrack quest** for an accepted quest. Hide is deliberately behind
Y instead of Back. Name the quest in the confirmation. B cancels without changing anything. When hiding succeeds,
close the menu and require a new press before acting on another marker. The menu owns the selection until the player
cancels or chooses an action. Cancel if the underlying marker disappears or the map changes.

**Exact location.** Keep cycling distinct quests and objectives. Repeated spawns of the same objective count once.
Show the location of the closest matching spawn under the crosshair. Capture the selected quest, objective, source
map and coordinates when opening actions. Revalidate them before placement. Never substitute the spawn nearest
the player or another spawn that moved under the cursor. Ask before replacing an existing point. Offer Clear only
while the active point still matches the one Questie placed. Keep native L3 available even if placement from addon
code is unavailable. Do not silently change the player's focus or watch list.

**Why dismiss on B?** On Forever build 71542 a visible listener can swallow Back even when its handler returns true.
Dismiss the active controls and hide the listener so Blizzard handles the next press through its own binding.

## What the player sees

- Use the same tracker list, quest colours and fonts in both input modes. In the controller UI,
  underline each heading across the list, one physical pixel below the text. Give quest items room inside their
  rows, even while navigation is idle.
- While navigating the tracker, show a dark, 70% opaque backdrop with a gold border behind the list and header.
  Remove it with the controls on exit, leaving the player's normal backdrop and fade settings intact.
- Mark the selection with a gold diamond. On a title, highlight the quest and its objectives together. On an
  objective or item, mark just that target. The focus icon still identifies the focused quest.
- Open the shortcuts at the bottom of the tracker. Actions expands into the list above it. Keep the outer frame
  and saved dimensions stable. If the controls would cover the selected quest, put them just outside the tracker.
  Hide the controls on exit. When a secure item locks the list in combat, restore its full height after combat.
- Lead with the target and progress. Add one useful fact, such as a questgiver, a known distance, party progress or
  an item constraint. Leave longer descriptions and reward comparisons to the native log.
- Keep A/X and Y/B prompts in stable positions. Use the active device's glyphs and localised verbs. Wrap long
  names before dropping essential prompts. Never convey selection or an unavailable action by colour alone.
- Show the current filter and position. Only show directional hints for reachable neighbours. Follow the tracker's
  displayed headings, skipping collapsed groups. Keep the list still if the whole destination group is visible.
  Otherwise scroll just enough to show it from its heading through its last objective. If the group is taller
  than the viewport, start at its heading. With one group, page by the visible height, including wrapped rows.

## Checks before shipping

Use the [gamepad verification guide](gamepad.md#verifying-a-change). Exercise these cases through normal input.

| Start | Try | Expected result |
|---|---|---|
| Controller UI, navigation idle | Open the tracker, Y, B, B | The list makes room for controls, then returns to its original height. The tracker stays put. |
| Middle of a group | RB, then LB | Land on the first quest of the next group, then the first quest of the original group. |
| Next group has a visible title and a clipped objective | RB | Scroll until the last objective is visible. Leave the first title selected. |
| Single long group | RB, then LB | Move by a screenful in each direction without wrapping. |
| Title with two items and two objectives | Left twice, B, Right twice, B | Each visible item and unfinished objective is reachable. Both B presses return to the same title. |
| Item or menu selected | Remove the item or replace Track with Untrack just before A | Cancel the stale command. Never use another item, focus the parent or run the opposite command. |
| Untracked quest in All | Track it, switch views, exit | The same title stays selected if visible. Saved filters and folds survive. |
| Different quest focused | Preview an objective with X, close map, reopen tracker | Focus and hidden icons are unchanged. Resume the same visible objective. |
| Overlapping markers | Cycle, open Actions, release LT, choose Hide, cancel | The named quest stays visible. Neither the neighbouring pin nor the map receives the decision. |
| Two spawns of one objective | Select the farther one on the map, then replace its pin before confirmation | Place only at the displayed location if still valid. Otherwise cancel. |
| Active quest under crosshair | Hold LT, press B, release LT, press B again | Expanded controls dismiss once. Native Back then behaves as it does over empty space. |
| Combat, disconnect, chat or another window | Interrupt a menu or pending action, then return | Clear temporary input and selection. No delayed action fires. Read-only map details can remain available in combat. |
| Remapped or unassigned modifier | Inspect a pin and try ordinary map controls | Match the configured glyph, suppress conflicting shortcuts and leave buttons to Blizzard when unassigned. |
| Narrow screen or long translation | Browse a long title, objective and item | Selection, target identity, action and Back remain legible without covering the crosshair. |

[native-items]: https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_ObjectiveTracker/Blizzard_ObjectiveTracker.lua#L117-L148
[native-tracker]: https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_ObjectiveTracker/Blizzard_ObjectiveTracker.lua#L277-L325
[native-map]: https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_WorldMap/Blizzard_WorldMap.lua#L1191-L1228
[bags]: https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua#L3478-L3528
[item-layout]: ../Modules/Tracker/TrackerLayout.lua
[show-on-map]: ../Modules/Tracker/LinePool/TrackerMenu.lua
