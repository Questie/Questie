# Questie API

> [!WARNING]
> **Do not build integrations on the global `QuestieLoader`.** We will continue to restrict
> external access to Questie's internals. Assume that any module, field, compatibility shim,
> or the entire global loader can disappear in the next release **without warning or a
> deprecation period**. This applies even to read-only access and fallback code.

**`Questie.API` is the stable, supported interface for other addons.** For quest, NPC,
item and object data, use [QuestieDB](https://github.com/Questie/QuestieDB) directly.

If a feature is missing, describe what your addon needs to do for the player in
[issue #8463](https://github.com/Questie/Questie/issues/8463) or on
[Discord](https://discord.gg/s33MAYKeZd). Until a supported API exists, use a game API
or skip the affected feature.

## How to use it

After Questie loads, check for the specific function you need on `Questie.API`.
Wait for `Questie.API.isReady` or use `RegisterOnReady`, which calls your callback
immediately if Questie is already ready.

```lua
local api = Questie and Questie.API
if api and api.RegisterOnReady and api.GetActiveQuestIds then
    api.RegisterOnReady(function()
        local questIds = api.GetActiveQuestIds()
        -- Update your addon's quest list.
    end)
end
```

## Conventions

These conventions apply across `Questie.API`.

| Case                                                  | Behavior                                                                                      |
|-------------------------------------------------------|-----------------------------------------------------------------------------------------------|
| Wrong argument type                                   | Raises an `error`, attributed to the calling addon when a Lua caller frame is available       |
| Questie is not ready yet (`Questie.API.isReady`)      | Returns a neutral value (`nil`, `false` or nothing) before the arguments are validated        |
| Valid input, but the request can't be fulfilled       | Returns a value, never raises an error                                                        |
| Callbacks passed to Questie                           | Called via `xpcall`, so an error in a callback doesn't affect Questie or other callbacks      |

`Questie.API.RegisterOnReady` and `Questie.API.RegisterForQuestUpdates` are exempt from the "not ready" rule. They can be called at any time.

## Active quests

`Questie.API.GetActiveQuestIds()` returns a fresh array of the player's logged quest IDs in
ascending order, including untracked quests and quests missing from QuestieDB. It returns
`nil` before Questie is ready and an empty array when the log is empty. Call it again after
the log changes to get a new snapshot.

## Party quest progress

Both queries return fresh snapshots of cached reports from other current party or raid
members. Neither sends a network request. The reports can include quests absent from
your own log.

- Use `Questie.API.GetPartyQuestProgress(questId)` for a single quest, such as a tooltip.
- Use `Questie.API.GetPartyQuestLog()` to discover all reported quests. Each key is a quest
  ID and its value has the same shape as the single-quest result. Only quests with at
  least one current member's report appear.

Each quest's progress is keyed by player name (including the realm when supplied), then by objective index.
Indices can have gaps. Each objective can include `fulfilled` and `required` counts and a
`finished` flag. Missing fields mean the peer did not supply that information.

```lua
local progress = Questie.API.GetPartyQuestProgress(questId)
for name, objectives in pairs(progress or {}) do
    for index, objective in pairs(objectives) do
        if objective.fulfilled and objective.required then
            print(name, index, objective.fulfilled, objective.required)
        end
    end
end
```

```lua
local log = Questie.API.GetPartyQuestLog()
for questId, progress in pairs(log or {}) do
    for name in pairs(progress) do
        print(name, questId)
    end
end
```

Both queries return `nil` before Questie is ready and an empty table when there are no reports.
A member can report a quest without reporting any objectives. A missing member means their
progress is unknown. Reports can be stale, especially while a member is offline.

## Nameplate objectives

`Questie.API.GetQuestObjectiveForUnit(guid)` returns the icon and progress of the same
unfinished objective Questie selects for a creature or vehicle. If several objectives match,
the result describes only the one selected for the marker.

```lua
local icon, collected, needed = Questie.API.GetQuestObjectiveForUnit(guid)
if icon and needed then
    local progress = collected .. "/" .. needed
    local remaining = needed - collected
end
```

`needed` is the total required. Both counts are `nil` when the objective has no counter.
The icon is `nil` before Questie is ready or when no marker applies.
`Questie.API.GetQuestObjectiveIconForUnit(guid)` still returns just the icon.

## Available quests by starter

Use `Questie.API.GetAvailableQuestsForNpc(npcId)` or `Questie.API.GetAvailableQuestsForObject(objectId)`
with a positive integer ID. Both return the quests Questie currently shows as available from that
source, including those started by an item it drops. Turn-ins and objectives are excluded.
These queries work even when Questie's tooltip display is disabled.

Each call returns a fresh array of unique quest IDs in ascending order, an empty array for no
matches, or `nil` before Questie is ready. Questie updates availability over several frames,
including just after startup. Query again when showing a tooltip instead of caching the first result.

```lua
local questIds = Questie.API.GetAvailableQuestsForNpc(npcId)
for _, questId in ipairs(questIds or {}) do
    -- Add a pickup line for this quest.
end
```

## Quest tooltip lines

`Questie.API.GetTooltip(key, areaId)` returns Questie's formatted quest lines in display order.
Use `m_<npcId>` for NPCs, `i_<itemId>` for items and `o_<objectId>` for world objects.
For objects, pass an area ID to limit matches to that area and its parent. Omit it or pass `0`
to search all areas. The result can be `nil` or empty when there are no lines to show.

Addons that read `QuestieLoader._modules.QuestieTooltips.GetTooltip` can keep their existing keys
and switch to the public function directly.

```lua
local api = Questie and Questie.API
local lines = api and api.GetTooltip and api.GetTooltip("m_" .. npcId)
for _, line in ipairs(lines or {}) do
    tooltip:AddLine(line)
end
```

Lines may contain WoW color codes, icons and localized text. Their wording and formatting depend
on the player's settings and locale.

## Highlight a quest on the world map

`Questie.API.HighlightQuestOnMap(questId)` briefly pulses a quest's visible world map icons
and hides other Questie world map icons during the animation. It leaves the map selection,
minimap and tracker focus unchanged.

Call it after opening the desired map and allowing the icons to appear. It returns `true`
when the animation starts and `false` before Questie is ready, while the map is closed or
when there are no matching visible icons. A successful call replaces any running flash.

## World map icons

Map addons can change where Questie places icons, which icon centers it draws and how high the
icons sit above the artwork. Questie keeps ownership of the buttons. The minimap is unaffected.

Use UI map IDs and normalized destination coordinates. X increases to the right and Y increases
downwards from the top left. The latest call from any addon wins within each scope, including a
clear. Overrides last until cleared or the UI reloads. Changing maps alone leaves them in place.

| Call on `Questie.API` | Scope | Effect |
|---|---|---|
| `SetWorldMapZoneTransform(sourceMapId, destinationMapId, left, top, width, height)` | One source and destination pair | Project the source zone into a rectangle with positive width and height. |
| `SetWorldMapViewport(mapId, minX, minY, maxX, maxY)` | One destination | Include icon centers within these bounds, including the edges. Each minimum must be below its maximum. |
| `SetWorldMapIconBaseFrameLevel(level, manualLevel)` | All world maps | Use an integer base from 0 to 8992. The optional manual base defaults to `level` and accepts integers from 0 to `level`. Passing `nil` alone restores both to 2016. |

A transform preserves the original coordinates. For example, a rectangle of `0.5, 0, 0.5, 0.5`
maps a source position of (20%, 60%) to (60%, 30%). Icons registered only by world coordinates
keep their native projection. All projections use the same viewport, which defaults to 0–1 on both
axes. The viewport can include parts of neighbouring zones on a stitched map. It doesn't resize
Blizzard's canvas, change scroll limits or override the player's visibility settings.

New icons use the current settings immediately. Questie batches changes to the viewport and
transforms for existing icons into one scan on the next frame. An unchanged request skips the scan.
Changing either base updates all registered world map icons immediately, including off-map icons.

To draw your own icons above Questie's townsfolk and below its quests, call
`Questie.API.SetWorldMapIconBaseFrameLevel(2100, 2050)`. Manual icons use levels 2050–2053,
quests use 2104–2107 and finishers use 2108. Your icons can use 2054–2103 in the same frame stratum.
A later call with just `2100` moves the manual range back to 2100–2103.

Setters return true on success and false before Questie is ready or for unknown maps. Clear calls
return true only when they remove an override. Invalid arguments raise an error after initialization.
All coordinates and dimensions must be finite.

### Stitched map example

After Questie is ready, use the source zone's top-left and bottom-right corners projected onto
the destination map. The following example uses illustrative coordinates for Westfall on Elwynn.
Westfall extends left of Elwynn and below it. The viewport includes both zones in full.

```lua
local api = Questie.API
api.RegisterOnReady(function()
    if not api.SetWorldMapViewport then return end
    api.SetWorldMapZoneTransform(1436, 1429, -0.75, 0.4, 1, 1)
    api.SetWorldMapViewport(1429, -0.75, -0.2, 1.3, 1.4)
    api.SetWorldMapIconBaseFrameLevel(2100)
end)
```

### Panning and zooming

Each change to the active viewport scans all registered world map icons on the next frame.
Changes within a frame share a scan, but sending different bounds on every frame of a pan still
costs one scan per frame.

For a fixed layout, set the viewport once. For a moving view, include a small margin around the
visible area. For example, if the visible horizontal range is 0.2–0.6, request 0.1–0.7 and keep
those bounds as the view pans. When a visible edge approaches the margin's outer edge, recenter the
padded bounds. Apply the same rule vertically. Recalculate for a new destination map or a zoom
that changes the visible area substantially. Larger margins keep more icons active during zoom.

### Leaving a custom layout

Reset the overrides you set. Clearing also removes any later override from another addon in the same scope.

```lua
Questie.API.ClearWorldMapZoneTransform(1436, 1429)
Questie.API.ClearWorldMapViewport(1429)
Questie.API.ClearWorldMapIconBaseFrameLevel()
```

## Legacy module access

> [!WARNING]
> **Migration notes for existing addons only.** Every global `QuestieLoader` lookup is
> unsupported. Even a lookup that works today may disappear without notice.

When migrating, replace each use of `QuestieLoader:ImportModule` or `QuestieLoader._modules`
with a supported query for the information you need. Do not hook or replace Questie's
functions, write to its internal tables or manipulate its frames. Keep your addon's
rendering and state in your own addon.

| Integration task | Supported API |
|---|---|
| List the player's quests | [Active quest IDs](#active-quests) |
| Show group progress or discover party quests | [Party quest snapshots](#party-quest-progress) |
| Show a unit's quest icon and count | [Nameplate objectives](#nameplate-objectives) |
| List quests offered by an NPC or object | [Available quests by starter](#available-quests-by-starter) |
| Add formatted quest lines to your own tooltip | [Quest tooltip lines](#quest-tooltip-lines) |
| Flash a quest's visible icons | [Highlight a quest on the world map](#highlight-a-quest-on-the-world-map) |
| Adjust placement on a custom map | [World map icons](#world-map-icons) |

### What existing addons may still see

The global loader exposes a filtered set of modules. Unknown imports return `nil`.
Some imports still return live Questie tables, so writing to them can affect other
addons and Questie itself.

Questie keeps the following modules private, including when debugging or profiling is active.

- Quest processing and logs — `ActiveQuests`, `QuestieQuest`, `QuestLogCache` and `QuestieComms`.
- Tooltip generation and rendering — `QuestieTooltips`, `MapIconTooltip` and `TooltipLayout`.
- Map rendering — `HBD`, `HBDPins`, `MapDrawQueue`, `QuestieFrame`, `QuestieFramePool` and `QuestieMap`.
- Profiling — `Profiler`, `ProfilerPreHook`, `ProfilerReport` and `ProfilerUI`.

Existing integrations retain the following limited lookups.

- `_modules.QuestieTooltips` contains only the [public tooltip getter](#quest-tooltip-lines).
  Importing `QuestieTooltips` returns `nil`.
- Both lookups for `HBDPins` retain the world map provider, pin template and the two world map
  icon enumerators. They return live frames and indexes. Treat the indexes as read-only and
  never keep a frame after Questie removes it. New integrations should use the [world map API](#world-map-icons).

Four legacy imports return a fresh table on every call. They have no entries in `_modules`.
Replacing a function on one of these tables affects only that copy.

| Import | Available behavior |
|---|---|
| `QuestieQuest` | `:IsQuestTracked(questId)` checks whether the player tracks the quest. |
| `QuestLogCache` | `.TryGetQuest(questId)` returns a copy of the title, completion state and objective rows, or `nil` for a cache miss. Objective indices can have gaps. |
| `MapIconTooltip` | `.ShowOnTooltip(icon, tooltip, nil, icons)` lets alternate maps request a tooltip for registered Questie world map icons. Only the game tooltip and Questie's controller tooltip are accepted. |
| `TooltipLayout` | An empty table lets older integrations check for `Render` safely. |
