# Protected frames in the tracker and on the map

[Forever security guide](README.md) · [Combat timing](restrictions-and-events.md#combat-entry-and-exit) · [Taint and debugging](taint-and-debugging.md)

A tracker row can become protected without inheriting a secure template. Start
with the secure buttons that depend on the row. A hidden button can still hold
an anchor, and the anchor can keep the row and its ancestors protected.

## Which objects become protected?

[`frame:IsProtected()`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleScriptRegionAPIDocumentation.lua#L539-L553)
returns two flags. The first is effective protection and the second is
explicit protection. In the measured cases, `true, true` meant explicit
protection, `true, false` meant the object inherited protection through a
dependency and `false, false` meant neither. The
[base template](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_FrameXML/SecureTemplatesBase.xml#L3-L4)
declares protection and [`SecureActionButtonTemplate`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_FrameXML/SecureTemplates.xml#L3-L18)
inherits it.

**Working rule from Experiment 5.** Start at every explicitly protected object.
Follow its parent and the relative target of **every** anchor. Repeat from
each reached object, visiting it once. Every object reached this way reported
effective protection in the test. The arrows below point from the dependent
widget to the object it uses.

```text
Secure item button ──parent──> UIParent
                   └─anchor──> row 3 ──anchor──> row 2 ──anchor──> row 1
                                 └─────parent──> tracker base

Ordinary sibling ────parent──> tracker base
```

The item protects the rows and base. Sharing the base does not protect the
sibling. The same applies to a plain object anchored *to* the secure button.
UIParent itself reported explicit protection. Its children were not all protected.

- Hiding the button leaves the links intact. Reparenting changes one link.
  A point made with an omitted target still referenced the parent at the time
  of the call, even after reparenting.
- Replacing `TOPLEFT` moves that point's dependency. A second point, another
  protected button or an independent chain can keep the old target protected.
  Check the last remaining path before concluding that cleanup worked.
- For a button leaving a row, plan the detach while allowed. Clear obsolete
  points, set the intended parent and park or reanchor the button. Recheck
  both old and new targets after the redraw. Do not edit unrelated frames
  just to see if protection disappears.

The first 81 steps repeated in a 116-step run with reversed operations.
The rule predicted **479/479** object readings in the longer run. We inferred
it from observed links. The native implementation remains unknown.

### Why the order of two calls matters

On fresh objects outside combat, we tried the same relationships in both
orders with a texture and then a font string.

| First | Then | Observed result |
|---|---|---|
| Parent the secure button to a plain frame | Anchor the frame to the region | Lua error. The frame was already protected. |
| Anchor the plain frame to the region | Parent the secure button to that frame | Accepted. The frame, region and region owner became protected. |
| Anchor a plain target to the region | Anchor a protected button to the target | Rejected even though the direct target was a frame. |
| Anchor the target's parent to the region, leaving the target unanchored | Anchor a protected button to the target | Accepted. Protection propagated through the parent. |

The distinction is useful when diagnosing `Cannot anchor protected frames to regions`.
The rejection followed the proposed target's **anchor chain** in these examples.
Protection itself followed both parents and anchors. All 12 refused calls among
44 `SetPoint` and `SetAllPoints` attempts preserved the previous points. They
raised Lua errors without blocked or forbidden action events. Prefer anchoring a
secure overlay to the row frame and taking offsets from its text label.

## Questie's tracker

Experiment 8 observed Questie 12.20.0 with QuestieDB 1.1.15 on Forever 71427.
The observer used a pool of 40 Questie item buttons, tracked the last hovered
row across combat entry and left the bridge disabled. A fourth non-Blizzard
addon was present in the first two runs and was not identified. The following
results describe that tracker and layout. Row numbers can change on reuse.

### Hovering a title at the pull

[TrackerQuestLogButton](../../Modules/Tracker/LinePool/TrackerQuestLogButton.lua)
parks `Questie_QuestLogButton` under UIParent. While attached, the button
covers a title using two points on its line. It tries to move away on the
regen events and uses a separate visibility driver.

| Observation | Overlay | Row 20 | Tracker base |
|---|---|---|---|
| Hover and early `PLAYER_REGEN_DISABLED` listener | Shown, two points on row 20 | Protected | Protected |
| Later listener in the same event | Shown, one point on UIParent | Released | Protected |
| `PLAYER_IN_COMBAT_CHANGED(true)` | Still shown on UIParent | Released | Protected |
| Entry timers during lockdown | Hidden on UIParent | Released | Protected |

The move freed rows 15–20. Item buttons on rows 11 and 14 still protected
rows 1–14 and the base. Checking only the title overlay would have missed
the remaining restriction. The two listeners and player event shared a
frame time. Hiding happened later.

### Minimizing a quest versus collapsing the tracker

The control minimized the lower of two item quests and moved the pointer off
the tracker. A redraw changed the lower button's row. The positions below
identify pooled rows. A redraw can assign a different quest to the same row.

| Layout | Item anchors | Protected rows |
|---|---|---|
| Both expanded | 11 and 14 | 1–14 |
| Lower quest minimized | 11 and **27**, second button hidden under UIParent | 1–27 |
| Quest expanded again | 11 and 14 | 1–14 |
| Entire tracker collapsed | Neither retained | None, base and header released too |

Removing only the hidden button from the calculation would miss rows 12–27.
The client reported all 16 protected. Across the two runs the link rule agreed
with all 2,511 tracker readings in 103 snapshots. These runs recorded no
blocked or forbidden actions. The live settings checks below tested the
effect on actual user actions.

Compare both item branches in [`TrackerUtils.AddQuestItemButtons`](../../Modules/Tracker/TrackerUtils.lua)
with [`TrackerLinePool.HideUnusedButtons`](../../Modules/Tracker/LinePool/TrackerLinePool.lua).
The minimized branches reparent and hide a button after anchoring it.
Pool cleanup also clears its points. Exercise minimize, expand, full collapse
and reuse, including a second item. Check for remaining anchors on both paths.

### Settings and map controls

Two later live checks on the same build demonstrated actual refusals.

- **Hide In Combat.** Turning the option on during lockdown blocked
  `Questie_BaseFrame:Hide()`. Entering the next fight with it already enabled
  hid the base before lockdown. Turning it off mid-fight blocked `Show()`.
  The base became visible again after combat.
- **Hide Tracker Sizer.** One click triggered 70 blocked calls on 32 implicitly
  protected widgets in one frame. The first tried to show an already visible
  base. There were 58 width writes, five height writes, three shows, two
  point clears and two point assignments. Follow the shared formatting path
  from [tracker options](../../Modules/Options/NativeOptions/NativeOptionsTracker.lua)
  through [QuestieTracker](../../Modules/Tracker/QuestieTracker.lua).
  Repeated refusals can come from a single redraw. The probe counted five
  non-Blizzard addons in this run and left the fifth unidentified.

In the original map check, opening quest details from a title worked. Two
unprotected Questie pins passed right clicks through and had public tooltip
titles. The check covered the pass-through setting only. The
[frame pool](../../Modules/FramePool/QuestieFrame.lua) checks whether pass-through
is already configured and queues a retry in combat. This matters even for
a plain map icon.

## What a block looks like

In Experiment 3, 72 calls across three phases returned normally with zero Lua
results. During stable lockdown the client blocked `Hide`, `Show`,
`ClearAllPoints`, `SetPoint`, `SetSize`, `SetParent` and `SetAttribute` on
both explicit and implicit receivers. The same writes changed plain buttons.
`SetAlpha` changed all three. Every denial left the property unchanged and
emitted one synchronous `ADDON_ACTION_BLOCKED`.

When testing, record the specific widget type, both protection flags,
`InCombatLockdown()`, the call, any action event and a readback after the call.
Use a real change in a control outside combat. Even an already satisfied
request can emit a block. See [how invocation affects the reported name](taint-and-debugging.md#reading-a-blocked-action).

[`C_RestrictedActions.CheckAllowProtectedFunctions(frame, true)`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua#L10-L26)
requests a silent general permission check. Like `CanChangeProtectedState()`,
it cannot predict every method. A false result coexisted with successful alpha
changes. A true `CanChangeProtectedState()` coexisted with blocked mouse setters.
Blizzard marks the [permission query](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleScriptRegionAPIDocumentation.lua#L10-L22)
and both protection flags as potentially secret under `ObjectSecurity`.
Use only public readings in diagnostic comparisons.

## Method reference

Experiment 6 ran **801 calls** per pass. Each phase tested 85 frame, button,
scroll frame and cooldown cases on all three kinds of receiver, plus six
texture and line cases on plain and implicitly protected receivers. The
isolated repeat agreed with the 22-addon pass on blocks and observed changes.
Absolute raised frame levels differed on 16 trials. Each phase used fresh
objects. We checked before combat, 350 ms after entry and 350 ms after exit,
verifying lockdown at the call and on a later update.

| Receiver during lockdown | Calls | Blocked | Change seen | Query | Unverified |
|---|---:|---:|---:|---:|---:|
| Plain | 91 | 3 | 78 | 4 | 6 |
| Implicit | 91 | 75 | 12 | 4 | 0 |
| Explicit | 85 | 72 | 9 | 4 | 0 |
| **Total** | **267** | **150** | **99** | **12** | **6** |

All 534 calls outside lockdown had no action events. During lockdown the
150 denials each produced a synchronous block and no observed change. Of
those, 137 had a visible change in both unlocked controls. The other 13 still
had explicit block events. An unverified call had no block and no observable
effect. Never infer success solely from silence.

### Lookup by widget and method

Each row groups methods with the same observed outcome. **Changed** includes
a callback counter. **Read** shows the first result. **—** means that receiver
was not tested. All 91 widget/method combinations are included.

| Widget | Methods | Plain | Implicit | Explicit |
|---|---|---|---|---|
| Frame | `SetPassThroughButtons`, `SetPropagateMouseClicks`, `SetPropagateMouseMotion` | Blocked | Blocked | Blocked |
| Frame | `Show`, `Hide`, `SetShown`, `SetParent` | Changed | Blocked | Blocked |
| Frame | `ClearAllPoints`, `ClearPoint`, `SetPoint`, `SetAllPoints`, `AdjustPointsOffset`, `ClearPointsOffset`, `SetPointsOffset` | Changed | Blocked | Blocked |
| Frame | `SetHeight`, `SetWidth`, `SetSize`, `ResizeToBoundsRect`, `SetScale`, `SetIgnoreParentScale` | Changed | Blocked | Blocked |
| Frame | `SetAttribute`, `SetAttributeNoHandler`, `ClearAttribute`, `ClearAttributes` | Changed | Blocked | Blocked |
| Frame | `SetFrameLevel`, `SetFrameStrata`, `SetFixedFrameLevel`, `SetFixedFrameStrata`, `SetUsingParentLevel`, `SetToplevel`, `Lower`, `Raise` | Changed | Blocked | Blocked |
| Frame | `SetClampRectInsets`, `SetClampedToScreen`, `SetHitRectInsets`, `SetCollapsesLayout`, `SetRoundLayoutToNearestPixel` | Changed | Blocked | Blocked |
| Frame | `EnableMouse`, `EnableMouseMotion`, `EnableMouseWheel`, `SetMouseClickEnabled`, `SetMouseMotionEnabled`, `FocusEnter`, `FocusExit`, `MouseDown` | Changed | Blocked | Blocked |
| Frame | `EnableGamePadButton`, `EnableGamePadStick`, `EnableKeyboard`, `SetHyperlinksEnabled`, `SetID`, `SetToDefaults`, `AddRoleset`, `RemoveRoleset`, `SetRolesets` | Changed | Blocked | Blocked |
| Frame | `StartMoving`, `StartSizing`, `StopMovingOrSizing`, `MouseUp` | Unverified | Blocked | Blocked |
| Frame | `SetAlpha`, `SetIgnoreParentAlpha`, `SetMovable`, `SetResizable`, `SetClipsChildren`, `SetScript`, `HookScript` | Changed | Changed | Changed |
| Frame | `GetAttribute` | Read 1 | Read 1 | Read 1 |
| Frame | `CanChangeAttribute`, `CanChangeProtectedState` | Read true | Read false | Read false |
| Frame | `IsProtected` | Read false | Read true | Read true |
| Button | `Enable`, `Disable`, `SetEnabled` | Changed | Blocked | Blocked |
| Button | `RegisterForClicks`, `RegisterForMouse` | Unverified | Blocked | Blocked |
| Button | `Click`, `SetText` | Changed | Changed | Changed |
| ScrollFrame | `SetHorizontalScroll`, `SetVerticalScroll`, `SetScrollChild` | Changed | Blocked | Blocked |
| Cooldown | `Clear`, `SetCooldown`, `SetCooldownDuration`, `SetCooldownFromDurationObject`, `SetCooldownFromExpirationTime`, `SetCooldownUNIX` | Changed | Blocked | Blocked |
| Texture | `SetIgnoreParentScale`, `SetScale` | Changed | Blocked | — |
| Texture | `Hide`, `Show`, `SetShown` | Changed | Changed | — |
| Line | `ClearAllPoints` | Changed | Blocked | — |

The three [mouse setters](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleScriptRegionAPIDocumentation.lua#L665-L700)
have an extra `HasRestrictions` flag. Conversely, [two attribute setters](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleFrameAPIDocumentation.lua#L1169-L1191)
blocked on protected frames despite lacking `IsProtectedFunction`. The flags
alone cannot generate an exhaustive permission table.

Script tests installed `OnEnter` on private frames. `Click` incremented an
inert counter. Neither establishes permission to execute a real action or
preservation of a [secure script](taint-and-debugging.md#when-the-same-function-breaks-a-click).
The drag tests used hidden frames, standalone `MouseUp` had no matching down
and registration had no readback. The explicit frame's click propagation
getter also stayed false in unlocked controls. Forbidden objects and other
argument combinations are outside this table.
