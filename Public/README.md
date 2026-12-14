# Questie API

The files in this directory provide an API for interacting with Questie. Everything that is exposed via `Questie.API` should be considered stable and safe to use.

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

## World map zone transforms

A map addon can place all Questie icons from one zone in a rectangle on a particular destination map.
Use UI map IDs. Coordinates start at the top left and increase rightwards and downwards.
A width or height of 1 spans the full destination on that axis.

```lua
-- Example layout only. Place Westfall in the upper-right quarter of Eastern Kingdoms.
Questie.API.RegisterOnReady(function()
    if Questie.API.SetWorldMapZoneTransform then
        Questie.API.SetWorldMapZoneTransform(1436, 1415, 0.5, 0, 0.5, 0.5)
    end
end)
```

With this rectangle, a Westfall icon at (20%, 60%) appears at (60%, 30%) on Eastern Kingdoms.
The source coordinates stay unchanged. Questie still applies its visibility rules and skips icon
centers outside the destination's 0–1 range. Minimap icons and world-coordinate registrations are unaffected.

- `SetWorldMapZoneTransform(sourceMapId, destinationMapId, left, top, width, height)` returns true
  when accepted. All four rectangle values must be finite and both dimensions must be positive.
- `ClearWorldMapZoneTransform(sourceMapId, destinationMapId)` restores normal placement and returns
  true if there was a transform to remove. For the example, call `Questie.API.ClearWorldMapZoneTransform(1436, 1415)`
  when leaving the custom layout.

The last call from any addon wins for that pair, including a clear. Other pairs are independent.
Changes apply to new icons immediately. Questie batches updates to existing icons on the next frame.
Transforms survive map changes until cleared or the UI reloads. Both calls return false before
Questie is ready or when Questie does not know the requested maps.
