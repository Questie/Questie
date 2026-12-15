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

## Bank counts

In `RegisterOnReady`, call `Questie.API.SetBankItemCountProvider(MyAddon.GetBankCount)` to supply cached bank counts.
The callback receives an item ID when the tracker draws an unfinished item objective with bank counts enabled.
Return this character's bank quantity, including zero, or `nil` for a native lookup.
Setting a provider replaces the previous one and requests a redraw. Set it again if data arrives late, or pass `nil` to restore native counts.
