# Taint, protected frames and restrictions on Forever

When an objective completes during a boss fight, Questie may need to print progress,
announce it to a group and redraw a tracker row. Each operation has its own rules.
On Forever we saw chat lock **before** combat lockdown and unlock while the player
kept fighting. We also saw a hidden item button keep 16 extra tracker rows protected.

## Which decision are you making?

| I need to… | Start here | In Questie |
|---|---|---|
| Announce something to a group | [Check chat lockdown at the send](restrictions-and-events.md#sending-player-chat). A local print and a network send have separate outcomes. | [QuestieCompat.SendPlayerChat](../../Modules/QuestieCompat.lua) |
| React to combat or a boss kill | [Compare the timelines](restrictions-and-events.md#boss-encounter). Record the event arguments and recheck the relevant query before acting. | [TaintWatch](../../Modules/TaintWatch/TaintWatch.lua) |
| Move, hide or reuse a tracker row | [Follow the parents and anchor targets](protected-frames.md#which-objects-become-protected) of every attached secure button, including hidden ones. | [TrackerQuestLogButton](../../Modules/Tracker/LinePool/TrackerQuestLogButton.lua) |
| Configure a map pin during combat | [Check the method on that widget type](protected-frames.md#method-reference). Three mouse setters were blocked even on plain frames. | [QuestieFrame.EnsureRightClickPassThrough](../../Modules/FramePool/QuestieFrame.lua) |
| Read an identity, aura or tooltip | [Check each result before using it](restrictions-and-events.md#dungeons-and-secret-values). The client may allow display while preventing inspection. | [Tooltip secrets](../forever-tooltip-secrets.md) |
| Diagnose `ADDON_ACTION_BLOCKED` or a secure click that stopped working | [Read the stack and inspect the field](taint-and-debugging.md). A successful Lua call can still leave the operation undone. | [TaintWatch tests](../../Modules/TaintWatch/TaintWatch.test.lua) |

## What the terms mean

- **Taint** describes the origin of a value or the execution context using it.
  An addon can write a field now and affect a Blizzard callback much later.
  `issecure()` describes the caller. `issecurevariable(object, key)` inspects a particular field.
- **Protection** is a property of a UI object. It can come from its own template or
  from another object that depends on its position. A protected frame can exist
  long before combat starts.
- **Restrictions** govern particular operations. The restriction type, method,
  receiver and caller can all matter. `InCombatLockdown()` answers the UI combat
  question. `C_ChatInfo.InChatMessagingLockdown()` answers the player chat question.
- **Secret values** restrict what addon Lua can do with data. Some APIs return a
  secret. Others can fail before returning anything. A public result from one
  getter says nothing about the next getter.

## Where the evidence comes from

The live measurements below used **WoW Forever 1.60.1, build 71427, interface 16001**
on 16–17 December 2026. Links to Blizzard code use the [matching UI source](https://github.com/Gethe/wow-ui-source/commit/28a0b3411eda620d36866662e04400b8d27cdd2f).
Links to Questie code follow this checkout. We distinguish API declarations, observations
on this build and explanations inferred from the observations. Repeat sensitive checks
on the target client before relying on timing, a particular label or a permission.

| Study | What was tested |
|---|---|
| 1–3 | An offline rehearsal, then live [dungeon and combat transitions](restrictions-and-events.md#combat-entry-and-exit) and [72 controlled writes](protected-frames.md#what-a-block-looks-like). |
| 4 | [Call syntax, two addons writing the same fields, and physical clicks](taint-and-debugging.md#when-the-same-function-breaks-a-click). |
| 5 | [116 steps testing frame relationships](protected-frames.md#which-objects-become-protected), including reversed construction order. |
| 6 | [91 widget and method combinations](protected-frames.md#method-reference) before, during and after combat. |
| 7 | [Secure handlers, hooks, callback attribution and errors](taint-and-debugging.md#what-crosses-a-secure-call). |
| 8 | [Questie's own tracker](protected-frames.md#questies-tracker), including item buttons, the hover overlay and in-combat options. |
| 9 | Passive recording of [ordinary dungeon combat](restrictions-and-events.md#dungeons-and-secret-values) and [a boss fight](restrictions-and-events.md#boss-encounter). |
| 10 | [Forced restrictions and actual chat delivery](restrictions-and-events.md#delivery-test), including an independent recipient. |

Most measurements came from ordinary test addons using private widgets. The tracker
runs observed Questie itself. A separate [CVar survey](restrictions-and-events.md#forcing-one-restriction-at-a-time)
used a development bridge. Its injected Lua ran with a different taint owner.
The guide includes the controls and outcomes needed to interpret the results without
the test addons. [How to collect a useful report](taint-and-debugging.md#collecting-a-report)
covers follow-up work on a live client.
