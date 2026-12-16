# Questie API

The files in this directory provide an API for interacting with Questie. Everything that is exposed via `Questie.API` should be considered stable and safe to use.

For quest, NPC, item and object data, use [QuestieDB](https://github.com/Questie/QuestieDB) directly.

## How to use it

To use the Questie API, you first need to ensure that Questie is loaded, e.g. by using the `IsAddOnLoaded` API.

Afterward you need to wait for Questie to be fully initialized. Once `Questie.API.isReady` is true, you can be sure the APIs return valid data. If you don't want to poll for it,
you can register a callback via `Questie.API.RegisterOnReady`, which will be called once Questie is ready.

For details on the individual API functions, please check the other files in this directory or hit us up [on Discord](https://discord.gg/s33MAYKeZd)!

## Conventions

All functions in `Questie.API` follow the same rules:

| Case                                                  | Behavior                                                                                      |
|-------------------------------------------------------|-----------------------------------------------------------------------------------------------|
| Wrong argument type                                   | Raises an `error`, attributed to the calling addon when a Lua caller frame is available       |
| Questie is not ready yet (`Questie.API.isReady`)      | Returns a neutral value (`nil`, `false` or nothing) before the arguments are validated        |
| Valid input, but the request can't be fulfilled       | Returns a value, never raises an error                                                        |
| Callbacks passed to Questie                           | Called via `xpcall`, so an error in a callback doesn't affect Questie or other callbacks      |

`Questie.API.RegisterOnReady` and `Questie.API.RegisterForQuestUpdates` are exempt from the "not ready" rule. They can be called at any time.

## Legacy module access

The global `QuestieLoader` is an **unsupported compatibility loader** for existing addons. Detect
features on `Questie.API` directly. The loader's presence says nothing about API readiness.

When Questie's files finish loading, `QuestieLoader:ImportModule(name)` can look up a fixed set of
module names. It returns the actual module table, so changes to it affect Questie and other addons.
These internals can change or disappear without notice. There is no module registry or registration
interface on the global loader.

Unknown names and the following restricted modules return `nil`, even when profiling is active.
Debug globals follow the same restrictions.

- Map rendering includes `HBD`, `HBDPins`, `QuestieFrame`, `QuestieFramePool` and `QuestieMap`.
- Profiling includes `Profiler`, `ProfilerPreHook`, `ProfilerReport` and `ProfilerUI`.

For map integrations, use the [world map API](#world-map-icons). Leave Questie's pooled buttons
and their parent frames under Questie's control.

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
