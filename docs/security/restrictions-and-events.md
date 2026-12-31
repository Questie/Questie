# Combat, encounters and chat lockdown

[Forever security guide](README.md) · [Protected frames](protected-frames.md) · [Reading TaintWatch](taint-and-debugging.md)

**Check the operation at the point of use.** A boss can be dead, the encounter
restriction inactive, chat still locked and the player still fighting. We saw all
four conditions together on Forever build 71427. In the next sample, chat had
unlocked and UI combat lockdown was still active.

## Restriction types and states

Read a type with `C_RestrictedActions.GetAddOnRestrictionState(kind)`.
Use the named constants from [Blizzard's enums](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/RestrictedActionsConstantsDocumentation.lua#L6-L31)
in code. The numbers below decode EventTrace and TaintWatch output.

| `Enum.AddOnRestrictionType` | ID | What it describes | Separate question to ask |
|---|---:|---|---|
| `Combat` | 0 | Addon restrictions while affecting combat | Is the player fighting? Is the UI locked? Can this method change this particular frame? |
| `Encounter` | 1 | Participation in an instance encounter | Does `C_InstanceEncounter.IsEncounterInProgress()` report a boss? Is chat locked? |
| `ChallengeMode` | 2 | An active, incomplete challenge or Mythic+ run | Does `C_ChallengeMode.IsChallengeModeActive()` report a real run? |
| `PvPMatch` | 3 | Active PvP match restrictions | What do `C_PvP.IsMatchActive()` and `C_PvP.GetActiveMatchState()` report? |
| `Map` | 4 | Restrictions applied by the map | Is this particular return value secret? Is the player in a group? |
| `Chat` | 5 | Chat communication restrictions | Does `C_ChatInfo.InChatMessagingLockdown()` report lockdown at the send? |

`Enum.AddOnRestrictionState` has three values. **Inactive (0)** means that
restriction is off. **Activating (1)** warns that enforcement is about to start.
**Active (2)** means it is in effect. An absent API or failed read is unknown.
In Lua, numeric zero is truthy. Compare the state explicitly.

```lua
local kind = Enum.AddOnRestrictionType.Chat
local state = C_RestrictedActions.GetAddOnRestrictionState(kind)
local active = state == Enum.AddOnRestrictionState.Active
```

This is a diagnostic example for clients with those APIs. Questie uses the
operation-specific predicate for [sending player chat](#sending-player-chat).

### Reading a transition

[`ADDON_RESTRICTION_STATE_CHANGED(type, state)`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua#L97-L107)
is synchronous. Blizzard schedules it before activation or after deactivation.
Preserve **both** arguments. On this build we observed `(5, 1)` and `(5, 0)`
for Chat. Waiting for `(5, 2)` would have missed activation.

1. Record the payload and take an immediate sample. During `(5, 1)` the Chat
   state was Activating. Both the chat predicate and the Chat active query were false.
2. Sample again on the next update. In the boss run both queries were then true.
   A zero-delay timer is useful for a second observation. Another transition can
   occur before it runs.
3. Recheck at the actual operation. Even two calls sharing a frame timestamp
   can require different decisions.

The [active query documentation](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua#L55-L68)
says `C_RestrictedActions.IsAddOnRestrictionActive` always returns false
during change dispatch. **We observed an exception on 71427.** Querying Chat
during Combat activation and Encounter deactivation returned true in the boss run.
Do not reset unrelated types when one restriction changes.

### Choosing a listener

| Purpose | Listen for | Check before acting |
|---|---|---|
| Park an attached secure overlay | `PLAYER_REGEN_DISABLED`, with cleanup on `PLAYER_REGEN_ENABLED` | Can the button still move? Recheck `InCombatLockdown()` inside the handler. |
| Finish a deferred UI update | `PLAYER_REGEN_ENABLED` or the existing combat queue | Is the UI still unlocked? Does the pooled widget still represent the intended quest? |
| Record player combat or encounter progress | `PLAYER_IN_COMBAT_CHANGED`, `ENCOUNTER_STATE_CHANGED`, `ENCOUNTER_START`, `ENCOUNTER_END` | Use each event's own payload. A boss kill alone gives no chat permission. |
| Diagnose a missing announcement | `ADDON_RESTRICTION_STATE_CHANGED` and the quest update that requested the send | Read chat lockdown immediately before the send. Questie does not send from the unlock event. |

## Combat entry and exit

Two signals describe the player. `UnitAffectingCombat("player")` and the
`[combat]` macro condition switched together in this outdoor test.
[`PLAYER_IN_COMBAT_CHANGED(inCombat)`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/PlayerScriptDocumentation.lua#L1861-L1869)
carries a boolean. The [regen events](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L3884-L3897)
are useful points to check eligibility for a UI change.

We registered a private secure button with a `[combat] hide; show` visibility
driver. A second button tested detachment independently. The following rows
show what the observer saw in order, even when `GetTime()` was identical.

| Observation | Player and macro | Combat restriction | `InCombatLockdown()` | Driver button |
|---|---|---|---|---|
| Before combat | Out | Inactive | False | Shown |
| `PLAYER_REGEN_DISABLED` | In | Inactive | False | Shown |
| Combat `(0, 1)` | In | Activating | False | Shown |
| `PLAYER_IN_COMBAT_CHANGED(true)` | In | Active | False | Shown |
| First observer `OnUpdate` | In | Active | True | Shown |
| Zero-delay timer | In | Active | True | Hidden |
| `PLAYER_IN_COMBAT_CHANGED(false)` | Out | Active | False | Hidden |
| Combat `(0, 0)` | Out | Inactive | False | Hidden |
| `PLAYER_REGEN_ENABLED` | Out | Inactive | False | Hidden |
| First observer `OnUpdate` after exit | Out | Inactive | False | Hidden |
| Zero-delay timer after exit | Out | Inactive | False | Shown |

Inside `PLAYER_REGEN_DISABLED` the second button successfully cleared both
anchors. Its row lost protection immediately. On the first update the UI was
already locked. In a separate write test the first update and both entry timers
refused protected writes. Waiting one frame to detach would have been too late.

[Blizzard's state driver](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/SecureStateDriver.lua#L95-L145)
updates visibility separately. Its order relative to any particular observer
can vary. [Questie's title overlay](../../Modules/Tracker/LinePool/TrackerQuestLogButton.lua)
checks lockdown before detaching, tries again on exit and lets the driver handle
visibility. Recheck permission when queued work actually runs.

## Dungeons and secret values

On entry, Map began activating after `PLAYER_LEAVING_WORLD`. By
`PLAYER_ENTERING_WORLD`, Map was Active and `IsInInstance()` reported a
`party` instance. On exit Map was already inactive while the instance still read `party`.
During loading the player token was briefly absent. Missing data tells us
nothing about secrecy.

| Non-player mouseover | Outdoors | Inside, out of combat | Outdoors again |
|---|---|---|---|
| `UnitName` and `UnitGUID`, first result | Public | Secret | Public |
| `UnitHealth`, `UnitHealthMax` and `UnitPower` | Secret | Secret | Secret |
| `C_Secrets.ShouldUnitIdentityBeSecret` | False | True | False |

The observer sampled different creatures on one route, including two hovers
inside. All nine private attribute writes across three objects and three
locations succeeded. This establishes that identity secrecy can coexist with
an unlocked UI. The route did not isolate the effect of map type on the same creature.
For the player, current health and power were secret even when the general
stats, aura and cooldown secrecy predicates returned false.

For a getter that may return a secret, check `issecretvalue(value)` before
comparing, formatting, concatenating or using that result as a key. Inspect
each return separately. A call that refuses access before it returns needs
its own guard. See [display versus inspection](../forever-tooltip-secrets.md)
and the [object tooltip API audit](../forever-object-tooltip-api-audit.md).

In a separate 51-sample dungeon pass, Map and Combat were both Active during
a 5.77-second ordinary fight. Player combat and UI lockdown were true.
Encounter stayed inactive and **chat lockdown was false in all 51 samples**.
The instance type was `party`, yet all group flags were false. The character
was solo. The recording did not include a separate ordinary outdoor chat test.

## Boss encounter

The [encounter start and end events](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/EncounterInfoDocumentation.lua#L37-L64)
identify the encounter, difficulty and group size. `ENCOUNTER_END` also carries
the outcome and unit status. [`ENCOUNTER_STATE_CHANGED(isInProgress)`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/InstanceEncounterDocumentation.lua#L51-L61)
reports a boolean change. The [boss query](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/InstanceEncounterDocumentation.lua#L10-L17),
the Encounter restriction and Chat can change at different points.

### A solo boss on build 71427

Selected observations from a 27-sample, 49.59-second run. Map stayed Active.
Times are seconds since recording began, from `GetTimePreciseSec()`. The type
and state pairs in the event column are restriction change notifications.
The three state columns use 0 for Inactive, 1 for Activating and 2 for Active.
The last two columns are direct predicate readings.

| Row | Seconds | Event or sample | Combat | Encounter | Chat | Chat locked | UI locked |
|---:|---:|---|---:|---:|---:|---|---|
| 4 | 0.998 | Before pull | 0 | 0 | 0 | No | No |
| 5 | 3.456 | `ENCOUNTER_START`, boss query false | 0 | 0 | 0 | No | No |
| 6 | 3.458 | Encounter `(1, 1)`, boss query true | 0 | 1 | 0 | No | No |
| 7 | 3.459 | Chat `(5, 1)` | 0 | 2 | 1 | No | No |
| 8 | 3.480 | First update, player out of combat | 0 | 2 | 2 | **Yes** | No |
| 9 | 3.494 | `PLAYER_REGEN_DISABLED` | 0 | 2 | 2 | Yes | No |
| 10 | 3.495 | Combat `(0, 1)` | 1 | 2 | 2 | Yes | No |
| 11 | 3.498 | `PLAYER_IN_COMBAT_CHANGED(true)` | 2 | 2 | 2 | Yes | No |
| 12 | 3.511 | First update after combat entry | 2 | 2 | 2 | Yes | Yes |
| 15 | 13.600 | `ENCOUNTER_END` | 2 | 2 | 2 | **Yes** | Yes |
| 16 | 13.603 | Encounter `(1, 0)`, boss query false | 2 | 0 | 2 | **Yes** | Yes |
| 17 | 13.604 | Chat `(5, 0)` | 2 | 0 | 0 | **No** | Yes |
| 20 | 14.620 | Settled after the kill | 2 | 0 | 0 | No | Yes |
| 21 | 41.066 | `PLAYER_IN_COMBAT_CHANGED(false)` | 2 | 0 | 0 | No | No |
| 22 | 41.067 | Combat `(0, 0)` | 0 | 0 | 0 | No | No |
| 23 | 41.073 | `PLAYER_REGEN_ENABLED` | 0 | 0 | 0 | No | No |

The first positive chat reading preceded `PLAYER_REGEN_DISABLED` by **14 ms**.
The first clear reading after the kill came **4.3 ms** after the sample inside
`ENCOUNTER_END` and **27.462 seconds** before the player combat exit event.
These differences use the unrounded times. Rows 15–18 shared a single
`GetTime()` value. These are intervals between observations on one pull.
Neither an exact switch time nor a reliable delay follows from them.

### A separate EventTrace capture

A different pull, encounter 3493, put **Combat first**. The first run above
put **Encounter first**. The EventTrace filter showed the following order
within each timestamp. It did not sample the chat predicate.

| EventTrace time | Recorded order |
|---|---|
| 01:39.780 | Combat `(0, 1)` → `ENCOUNTER_START` → `ENCOUNTER_STATE_CHANGED(true)` → Encounter `(1, 1)` → Chat `(5, 1)` |
| 01:52.672 | `ENCOUNTER_END` → Encounter `(1, 0)` → Chat `(5, 0)` → `ENCOUNTER_STATE_CHANGED(false)` |
| 01:53.169 | Combat `(0, 0)`, 497 ms after Chat became inactive |

Both pulls released Encounter, Chat and Combat in that order. Keep listeners
independent. The ordinary addon did not subscribe to `ENCOUNTER_STATE_CHANGED`,
so its position comes only from EventTrace. Neither capture establishes when
a grouped objective credited the kill. The retained EventTrace search had no
quest entries and its history was finite.

## Sending player chat

[PR #8809](https://github.com/Questie/Questie/pull/8809) introduced
[`QuestieCompat.SendPlayerChat`](../../Modules/QuestieCompat.lua). Use it for
Questie player-chat sends. The caller chooses the intended audience. The helper
checks [`C_ChatInfo.InChatMessagingLockdown()`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua#L293-L301)
for each call, records the decision and skips a locked send. It prefers
`C_ChatInfo.SendChatMessage` and can fall back to the
[legacy wrapper](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_DeprecatedChatInfo/Deprecated_ChatInfo.lua#L4-L10).
If the predicate is missing it retains the existing attempt behavior.
`false` means skipped. `true` means attempted. **Only a recipient can confirm delivery.**

- [QuestieAnnounce](../../Modules/QuestieAnnounce.lua) checks eligibility and
  duplicate suppression. It marks a message handled and prints the configured
  local output before the outgoing guard. A skipped send stays handled. A new
  distinct eligible update can go out immediately after unlock. Preserve
  local quest-item sounds and fallback behavior independently of network success.
- [`/questie flex`](../../Modules/QuestieSlash.lua) prints a local explanation
  if its emote is suppressed. Automatic announcements add no such warning.
- `QuestieCompat.InsertChatLink` puts a link into the player's chat box. Text from an
  addon taints the box, so during lockdown the client blocks the whole message
  when the player presses Enter. The helper leaves the box alone and prints the same explanation.
- [QuestieCombatQueue](../../Modules/Libs/QuestieCombatQueue.lua) waits for UI
  lockdown to clear. It could have delayed eligible chat by another 27 seconds
  in this fight. Questie drops restricted chat without a retry. By the time a
  retry runs, the group, quest or settings may have changed.
- [`AreOutgoingAddonChatMessagesRestricted()`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua#L11-L19)
  describes a realm policy. It was true in all 78 passive samples and during
  successful party delivery. Keep it as diagnostic context. Neither
  `C_ChatInfo.SendAddonMessage` nor AceComm was tested here.

### Delivery test

Two ordinary addons ran outside combat and instances, with Questie and the
bridge disabled. Timers called the global `SendChatMessage` wrapper with
plain text after the slash command's input event. The probe recorded the CVars,
current restriction states and chat predicate at each call. A denial counted
only when the matching action event arrived inside the call. Both overrides
were restored to zero. A consenting second player reported **1, 3 and 5**
independently of the sender's log.

| PARTY message | Forced | Chat locked | Inside the call | Sender echo | Partner saw it |
|---|---|---|---|---|---|
| 1/5 | Neither, baseline | No | No block | Yes | Yes |
| 2/5 | Chat | Yes | Blocked | No | No |
| 3/5 | Encounter | No | No block | Yes | Yes |
| 4/5 | Chat and Encounter | Yes | Blocked | No | No |
| 5/5 | Neither, recovery | No | No block | Yes | Yes |

For 3/5 the Encounter restriction was Active but the boss query was false.
Treating any active restriction as a veto would have lost this message.
The three local echoes were `CHAT_MSG_PARTY_LEADER` events.

The solo control attempted one self-whisper and one ungrouped PARTY call per
phase. The two Chat phases blocked both calls. In each other phase a whisper
arrived and a no-group notice followed the PARTY attempt. Across both runs,
**all 15 calls returned normally through `pcall`**. All six denials raised
`ADDON_ACTION_BLOCKED` with `SendChatMessage()`. None raised the original
`UNKNOWN()` label. The [diagnostic guide](taint-and-debugging.md#reading-a-chat-report)
explains what can be inferred from that difference.

These were unguarded client calls. [QuestieCompat tests](../../Modules/QuestieCompat.test.lua)
and [announcement tests](../../Modules/QuestieAnnounce.test.lua) exercise the
guard with simulated inputs. A real quest link, grouped boss credit, RAID,
INSTANCE_CHAT and EMOTE delivery were outside the live test.

## Forcing one restriction at a time

The [simulation CVars](https://warcraft.wiki.gg/wiki/Secret_Values#Console_variables)
let you separate conditions that often occur together. The following is a
**bridge observation** on build 71427. The character was stationary, solo and
outside an instance. A temporary field reported `ForceTaint_Strong`. These
readings describe that caller. The ordinary-addon delivery test above separately
confirmed the Chat and Encounter results for sending messages.

| CVar set to 1 alone | What changed | What stayed the same |
|---|---|---|
| `addonChatRestrictionsForced` | Chat Active, chat predicate true | UI unlocked, boss query false, sampled spell timing public |
| `addonCombatRestrictionsForced` | Combat Active, sampled cooldown times secret | Player outside combat, `InCombatLockdown()` false |
| `addonEncounterRestrictionsForced` | Encounter Active, sampled cooldown times secret | Both boss queries false, chat unlocked |
| `addonChallengeModeRestrictionsForced` | ChallengeMode Active, sampled cooldown times secret | Challenge query false, chat unlocked |
| `addonPvPMatchRestrictionsForced` | PvPMatch Active, sampled cooldown times secret | Match query false, match state 0, chat unlocked |
| `addonMapRestrictionsForced` | Map Active | Best player map ID and sampled instance name, type and ID public, chat unlocked |

The 14 trials included Map and Encounter in both orders. We also forced
Map, Encounter and Combat together. Chat stayed off in all three cases.
Adding the Chat override to the last combination locked chat. Every tested
override emitted change notifications. We checked one
spell's start time and duration and one action slot's start time. A second
Combat trial also verified that a hidden private secure button accepted and
returned a changed attribute. **Use real combat to test frame lockdown.**
The CVars do not recreate a dungeon, boss pull, rated match or live timer.

### Repeating the checks

1. On a test character, start outside combat and instances. Record the build,
   active restrictions and original CVar values. Use
   [`C_CVar.GetCVarInfo`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/CVarDocumentation.lua#L82-L101)
   to check availability and write restrictions. Start with all overrides off.
2. For a Chat-only check, read `/dump C_CVar.GetCVar("addonChatRestrictionsForced")`.
   With an initial value of `0`, use `/console addonChatRestrictionsForced 1`.
   Observe `ADDON_RESTRICTION_STATE_CHANGED` in EventTrace and sample
   `/dump C_ChatInfo.InChatMessagingLockdown()` after the event.
3. Restore with `/console addonChatRestrictionsForced 0`. Verify both the CVar
   and the predicate. Restore the original values even if a test stops early.
   For comparison, repeat with Encounter alone, then both, then neither.
4. For a delivery test, use a private party with consent. Number each test,
   issue one timer-driven attempt per condition and record what the partner
   actually saw. A slash-command send has a different input context.
5. For Questie's own behavior, enable [debugging](taint-and-debugging.md#collecting-a-report)
   before a pull. Use distinct eligible objectives, compare **Channels to announce in**
   enabled and disabled with **Announce quest updates to yourself** on, and record
   the local output and remote receipt separately. Keep the guard enabled. A skipped
   announcement establishes when Questie suppressed it. It cannot prove how the
   client would have handled that specific message.
