# Taint and debugging on Forever

[Forever security guide](README.md) · [Restrictions and events](restrictions-and-events.md) · [Protected frames](protected-frames.md)

A blocked action tells you where the client refused an operation. A taint
capture tells you who the client associated with a field when it was sampled.
The write, the later read and the refusal can be minutes apart. Save the stack
before trying to reproduce the symptom.

## Collecting a report

1. On Forever, turn on **Advanced → Enable Debug** in Questie's options
   **before** the action. [The setting](../../Modules/Options/NativeOptions/NativeOptionsAdvanced.lua)
   initializes [TaintWatch](../../Modules/TaintWatch/TaintWatch.lua) immediately.
   [Startup](../../Modules/QuestieInit.lua) also initializes it if already enabled.
   For a clean comparison, enable debug first and reload outside combat.
2. Record client build, Questie version, group category, instance type, input
   method, relevant options and a short sequence of actions. Include earlier
   map opens, hovers and combat transitions. Do not reload after the error
   until you have copied the report and stack.
3. Look for **Questie TaintWatch** in the error handler, for example BugSack.
   Copy the matching native error too. A report contains the addon list,
   watched fields, the first observed Questie calls and the last 40 notes.
   A given action event and function label produces one report per session.
   Later refusals still enter the timeline and can appear in the next report.
4. A skipped send is intentional and may produce no error. To inspect the
   current timeline locally on a development checkout, use this diagnostic
   after the action, while debug is enabled. It calls a private formatter
   used by the [report tests](../../Modules/TaintWatch/TaintWatch.test.lua).
   It does not send chat or deliberately raise an error.

   ```text
   /run print(QuestieLoader:ImportModule("TaintWatch").private.BuildReport("manual snapshot"))
   ```

5. Remove names, recipient details, private chat, raw locals and identifiers
   before sharing. TaintWatch's chat notes omit the message text. The separate
   developer debug log can include it. Turn off debug when finished. Installed
   hooks stay idle until reload.

### What the report can tell you

- A frame heading gives seconds since addon load. The offset is measured from
  TaintWatch's first precise clock reading for that frame. Keep displayed order
  when timestamps tie. A missing precise clock gives zero offsets.
- `(combat)` is the UI lockdown reading. The context line shows restriction
  states, instance, group category and realm policy. Later entries in the same
  frame can show only the fields that changed. `At +…` means the first sample
  came after the frame's first note.
- `[func]` records a Questie action, including a labelled skip. `[hook]` observes
  a call that could have come from elsewhere. `[event]` is a client notification.
  The first-action list keeps the first actual send attempt, excluding skips.
- The watcher records encounter start and end and both restriction arguments
  when supported. It samples again via a zero-delay timer. Its regen notes
  provide context. The more detailed player-combat and encounter-state events
  in the [live timelines](restrictions-and-events.md#boss-encounter) came from
  separate probes. TaintWatch does not record every quest refresh.
- The watcher polls selected map, pin, tracker and panel fields once a second
  and checks some writes with post-hooks. A polled transition may lack the
  writer's stack. It retains up to five captures for Questie and five separately
  for other addons. `Taint captures: none` means no Questie capture was stored.
  An unwatched field, a brief change or a direct blocked call can still matter.

## Reading a chat report

This excerpt comes from a **simulated** encounter in
[PR #8809](https://github.com/Questie/Questie/pull/8809). The test intentionally
injected a refusal. The [live delivery test](restrictions-and-events.md#delivery-test)
used different messages and measured actual receipt.

```text
Frame 12.345s (combat)
  Chat=2 Map=2 Encounter=2 Combat=2 instance=party group=home realmRestricted=true locked=true
  +0.000 ms [event] ENCOUNTER_END
  +0.312 ms [event] ADDON_RESTRICTION_STATE_CHANGED(1,0) Encounter=0
  +0.438 ms [func]  SendChatMessage PARTY objective (skipped, locked)
  +4.300 ms [event] ADDON_RESTRICTION_STATE_CHANGED(5,0) Chat=0 locked=false
  +4.438 ms [func]  SendChatMessage PARTY objective (unlocked)
  +4.451 ms [event] ADDON_ACTION_BLOCKED UNKNOWN()
```

At +0.438 ms the guard suppressed the first objective. At +4.438 ms a
different objective reached the attempt path despite UI combat. The last
line alone cannot identify the refused function. Read the corresponding
stack. `lockdown unavailable` means the helper lacked the chat query.
`context unavailable` means a diagnostic read failed. Neither confirms delivery.

The original Questie 12.18.0 report on build 71309 retained this call path
beneath the synchronous event handler, shortened here in caller order.

```text
QUEST_LOG_UPDATE → quest refresh → ObjectiveChanged
→ AnnounceObjectiveToChannel → AnnounceToChannel
→ SendChatMessage → C_ChatInfo.SendChatMessage
→ ADDON_ACTION_BLOCKED ("Questie", "UNKNOWN()")
```

That identifies the native send. The reporter's channel and chat lockdown
reading were missing. All six controlled chat blocks on 71427 named
`SendChatMessage()`. We have no evidence identifying the reason for the
different label. If a chat block recurs with the guard in place, compare
the stack, channel, trigger, send-time predicate and input context before
broadening the guard. If the stack points elsewhere, investigate that operation.

## Reading a blocked action

Blizzard declares [`ADDON_ACTION_BLOCKED` and `ADDON_ACTION_FORBIDDEN`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua#L74-L107)
as synchronous events. Preserve the actual event and both arguments. Save
the stack while the call is active. For controlled tests, set an attempt
number immediately before the call, record any event inside it, clear the
number on return or error, and compare the property before and after.

In Experiment 4 we paired `Hide` and `SetAttribute` on named and anonymous
protected buttons. All 24 combat calls in the following comparison were
blocked. Changing the call syntax changed the reported label.

| Call syntax for `Hide` | Anonymous button | Named button |
|---|---|---|
| `pcall(button.Hide, button)` | `UNKNOWN()` | `UNKNOWN()` |
| `pcall(function() button:Hide() end)` | `Button:Hide()` | Button name followed by `:Hide()` |
| `button:Hide()` | `Button:Hide()` | Button name followed by `:Hide()` |

The full run had 108 attempts, 36 during lockdown. Of 35 denials, 17
requested an existing value, including hiding an already hidden button.
All 108 returned normally with zero Lua results. A separate alpha control
demonstrated a real change. These label results apply to the tested widget
calls. They do not explain why a particular chat call was labelled `UNKNOWN()`.

## Following a tainted field

Use [`issecurevariable`](https://warcraft.wiki.gg/wiki/API_issecurevariable)
on the **table and key**. Use `rawget` separately to check whether the field
exists directly on the object. If a value can be secret, classify it before
comparing it. This example inspects one known method on an ordinary test
button without invoking, replacing or printing the method.

```lua
local function InspectMethod(button)
    local clean, owner = issecurevariable(button, "GetAttribute")
    local field = rawget(button, "GetAttribute")
    if issecretvalue(field) then
        return clean, owner, "secret"
    end
    return clean, owner, field == nil and "inherited or absent" or "stored"
end
```

Two ordinary addons, A and B, shared a private table. We measured ownership
on the specific fields each expression touched.

| Operation | Reported owner |
|---|---|
| B copied A's 17 into a new field, including with `rawset` | A |
| B calculated `A.value + 0` for a new field | B |
| B replaced A's 17 with 18 | B |
| B changed a field inside A's nested table | B on the changed field, A on the reference to the table |
| B called A's writer directly, with `pcall` or with `securecallfunction` | A on the written field |
| B added a secure post-hook to A's function | A on the original write, B on the hook's write, A after return |
| B read a key inherited through a table-valued `__index` | A despite no raw field on the receiving table |
| B removed a field | B immediately after removal, clean at login in this run |

A second deletion test found no raw fields but still reported owners. Later
reads were clean. Neither insertion nor elapsed time was isolated as the
cause. Equality, absence and ownership answer different questions.

In the crossed-callback control, two addons varied the frame creator, script
installer, callback author and target. Of 112 protected writes, all 72 outside
lockdown succeeded. All 40 during lockdown were refused and named A, including
20 from B's callbacks. A computed marker followed the callback author in all
56 callbacks. An equal literal always reported A. Both addons used a shared
registry and log and tried A's target first. The experiment cannot determine
why A was selected. Avoid assigning blame from the event's addon name alone.

### Example from a later tracker error

On Forever **71542**, a Blizzard scenario tracker update failed inside
[`ShouldShowMawBuffs`](https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_MawBuffs/Blizzard_MawBuffs.lua#L3-L7)
when the aura query refused access. A later read in the same session found
clean function slots but addon ownership on `ObjectiveTrackerFrame.topModulePadding`
and the `state` fields of all 11 modules. The
[container](https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_ObjectiveTracker/Blizzard_ObjectiveTrackerContainer.lua#L53-L82)
reads the old padding before recomputing it. That is a plausible route for
taint to persist. The snapshot cannot identify the first write.

The tracker also had `dirty == true` in two samples 82 seconds apart.
[DirtiableMixin](https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_SharedXML/MixinUtil.lua#L337-L352)
clears that flag after its callback returns. An exception can interrupt the
cleanup. Two samples alone cannot establish that the tracker stayed stuck.
This was a separate aura error with another addon named, outside the chat study.

## When the same function breaks a click

A private button inherited `GetAttribute`. Assigning
`button.GetAttribute = button.GetAttribute` created an addon-owned field
even though the resulting function still compared equal. In six physical
clicks, all buttons received mouse-down and PostClick. Only the restricted
snippet could advance a separate counter. Both reassigned buttons failed
to advance it. The two controls, a copy on an unrelated key and a secure
post-hook all succeeded.

Three rounds with the same buttons gave these **cumulative** counts.
The addon removed both test fields after click two.

| Button history | Click 1 | Click 2 | Click 3 |
|---|---|---|---|
| Inherited throughout | 1 | 2 | 3 |
| Assigned before first click | 0, invalid handle | 0, invalid handle | 1 |
| Assigned after first success | 1 | 1, insecure closure | 2 |

Blizzard's [click handler](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua#L86-L91)
reads the method. The [frame handle lookup](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/RestrictedInfrastructure.lua#L106-L135)
caches successful handles. A previous success could let a later click reach
the [restricted closure check](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua#L463-L472)
instead of failing on handle creation. This could explain the different failure
sites without assuming access to the private cache.

For observation, prefer `HookScript` or `hooksecurefunc` where supported.
On a secure attribute template, reinstalling even the original script with
`SetScript` lost the snippet result. Forwarding through an addon wrapper or
`securecallfunction` also failed. `HookScript` preserved the result. A hook's
own writes can still carry taint. Test the final effect of a **physical click**
as well as whether the handler ran.

## What crosses a secure call

In Experiment 7 a restricted snippet wrote a before marker, invoked an addon
and wrote an after marker. The addon saw the new before value and the previous
after value. Its protected write failed. The after marker advanced once control
returned to the snippet. Blizzard's [`CallMethod` implementation](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/RestrictedFrames.lua#L805-L835)
forces insecure execution and discards results. The [state template](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/SecureHandlerTemplates.xml#L13-L19)
installs the handler that runs the snippet.

Across 60 callback visits all plain writes succeeded. Protected writes succeeded
on all 42 visits outside lockdown and failed on all 18 during it. Wrapping a
protected setter in `securecallfunction` did not grant permission.

- Direct calls and the three secure call variants preserved the five test
  values, including a nil hole, false, the same table and a trailing nil.
  `pcall` prepended its success flag.
- A thrown test error escaped an ordinary call. `pcall` returned false and
  the error. The secure calls reported the error to the handler and returned
  zero values. [`securecallmethod`](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameScriptDocumentation.lua#L443-L460)
  missed an inherited method that worked through ordinary lookup.
- A secure post-hook ran after a successful original. A throwing original
  skipped the hook. An error in the hook was reported once and left the five
  original results intact.

### Reproducing a suspected taint path

Use a fresh session for each control. Vary one writer or hook at a time,
including a run without the suspected addon. Compare the same action before,
during and after actual combat. Capture the first change in ownership and
the action that later consumed the field. For a delayed failure, the client's
[taint log](https://warcraft.wiki.gg/wiki/CVar_taintLog) can help if enabled
before reproduction. Record and restore the original setting. Share only the
redacted lines needed to show the chain.

Collect results from ordinary addon callbacks. In the development bridge a
private marker reported `ForceTaint_Strong`. A bridge-disabled repeat agreed
on the 108 method trials, ownership comparisons and nine repeated clicks.
That control covers those observations only. Avoid injected calls during a
sensitive test. For a secret value, retain only the type of exposure and the
policy at the time, never its contents.
