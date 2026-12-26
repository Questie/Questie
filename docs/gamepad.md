# Gamepad support

Keep Questie recognisable on a controller. Follow Blizzard's conventions where players already know what to expect.
Where Questie can make a task easier, design around the task. Can players discover it, complete it and get back to
what they were doing without reaching for a mouse?

See the [controller interaction design](gamepad-interactions.md) for controls, examples and regression checks.

## What Questie should provide

Keep familiar Blizzard controls where they work. Make Questie-specific actions accessible and preserve shortcuts lost
when Questie replaces a Blizzard frame. For example, Forever's quest log still offers
[chat links and abandonment][quest-menu] with Questie's tracker enabled. Hiding Blizzard's tracker also hides its
[shortcut from a quest to its usable item][tracker-items], even though the item remains accessible in the bags.

Check the [Blizzard UI guidance](../AGENTS.md#blizzard-ui-behaviour) before relying on native behaviour. Trace the
button press through the UI that actually loads on the target client. A function Blizzard calls from its own UI
may be restricted when an addon calls it.

## Where the code belongs

Keep input handling, temporary selection and button prompts in sibling files beside the feature. The feature owns
its state, eligibility checks and actions. For example, the [map's controller shortcut](../Modules/Map/GamepadMapHover.lua)
and the [tracker's focus button](../Modules/Tracker/LinePool/QuestFocusButton.lua) both use
[QuestFocus](../Modules/Tracker/QuestFocus.lua).
Moving the cursor previews a quest. Only a deliberate action changes focus. Mouse controls and shared feature logic
must keep working with gamepad support disabled.

## Handling input

- Build [map prompts](../Modules/Map/GamepadMapActions.lua) from the player's configured modifier and the active
  device's button glyphs.
- Capture input only while Questie owns the interaction. A visible map can sit behind chat or a submenu. Hovering a
  Questie pin alone must leave Back available to Blizzard.
- Recheck the target and action on each press. Questie reuses pins and tracker rows. If a redraw replaces the target
  or changes the pending command, cancel the action. Back must still cancel during a redraw.
- Release input and clear temporary highlights when the interaction ends, including on combat entry, controller
  disconnect or another window taking focus.

## Verifying a change

Use Busted for selection and action rules. In the WoW Lua emulator, exercise the complete interaction through
press, release, redraw and cancellation. Start separate sessions for controller and mouse UI.

Verify binding conflicts and protected actions in Forever with a physical controller. Check what happens on the
next press after Questie releases control. For example, cycle overlapping map markers, release the modifier and
press Back without moving the crosshair. Blizzard should handle Back just as it does over empty space.
An injected click cannot establish that the hardware binding works or that the UI remains free of taint.

[quest-menu]: https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestMapFrame.lua#L2367-L2425
[tracker-items]: https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_ObjectiveTracker/Blizzard_ObjectiveTracker.lua#L117-L148
