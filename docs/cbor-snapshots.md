# Detached Lua snapshots with selected methods

**Design note · 17 December 2026.** This is a candidate for future addon APIs. The example
below does not add a new public function.

When an addon needs a quest object with a few useful methods, **copy the data first, then
attach only the methods we want to support**. A CBOR round trip can do the copying in the
WoW client. The caller owns a mutable snapshot. Editing it or replacing one of its methods
leaves Questie's original data and other callers' snapshots alone.

## Example

Suppose Questie already has a table of progress rows suitable for sharing. Give the
caller a helper that reads those rows and an action that can highlight the quest.

```lua
local function _Remaining(self, index)
    local row = self.objectives[index]
    if not row or not row.required or not row.fulfilled then return nil end
    return math.max(0, row.required - row.fulfilled)
end

local function _QuestSnapshot(questId, objectives)
    local bytes = C_EncodingUtil.SerializeCBOR(objectives)
    local snapshot = {
        questId = questId,
        objectives = C_EncodingUtil.DeserializeCBOR(bytes),
        Remaining = _Remaining,
    }

    -- Keep only the original numeric ID. Never capture the quest or its frames.
    function snapshot.HighlightOnMap()
        return Questie.API.HighlightQuestOnMap(questId)
    end
    return snapshot
end

local rows = { [3] = { fulfilled = 4, required = 10, finished = false } }
local quest = _QuestSnapshot(42, rows)
assert(quest:Remaining(3) == 6)
quest.objectives[3].fulfilled = 10
assert(quest:Remaining(3) == 0 and rows[3].fulfilled == 4)
```

The two methods have different lifetimes. `quest:Remaining(3)` reads the caller's copy.
`quest.HighlightOnMap()` asks Questie to act on the current map through its existing
[public API](../Public/README.md#highlight-a-quest-on-the-world-map). Changing
`quest.questId` cannot redirect the action. A recycled frame is never retained.

Attach methods directly to each result. Reusing an original metatable or forwarding
`__index` to a live object can bring back the very references the copy removed. Check
method return values too. Returning a live objective or frame would reopen that path.

## What happens to a frame?

By default, serializing a WoW frame raises `attempted to serialize a userdata value`.
The frame's native handle is at key `0`. A function stored directly in a table also
raises an error. When losing unsupported values is intentional, use the
[optional CBOR setting](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/EncodingUtilDocumentation.lua#L220-L225).

```lua
local bytes = C_EncodingUtil.SerializeCBOR(frame, { ignoreSerializationErrors = true })
local data = C_EncodingUtil.DeserializeCBOR(bytes)
```

Observed through the Lua bridge on **WoW Forever 1.60.1, build 71427**.

| Input | Decoded result |
|---|---|
| Bare frame, errors ignored | Empty Lua table. No native handle, metatable or `Show` method. |
| Frame with a custom `data` table, errors ignored | Independent copy of `data`, even when the frame was nested inside another table. |
| Function stored as a field, errors ignored | Function field absent. Other serializable fields survived. |
| Method inherited from a metatable | Metatable and method absent even in strict mode. |
| Two fields pointing at the same child table | Two independent children. Editing one left the other and the original unchanged. |
| Sparse objective indices, empty tables, zero and `false` | Preserved. |

Use strict encoding by default so an unexpected value is visible during development.
Ignoring errors can silently drop data. It also **keeps every serializable field**,
including fields added later. Choose what to share before encoding. For a frame, prefer
a small record containing its quest ID and display data over walking the frame itself.

## When is this worth using?

For [party progress](../Public/GetPartyQuestProgress.lua), keep the explicit copy. It
checks current group membership, preserves objective indices and selects three typed
fields from peer reports. Copying the raw cache would also expose internal IDs and types.
The single-quest and whole-party queries share this selection logic. A CBOR copy becomes
worth measuring when the source already matches the public contract.

Median microseconds per copy on the same Forever build, measured with `debugprofilestop()`
through the bridge. Synthetic input used four peers and three objectives per peer per quest.
Each case had ten samples, with ten copies per single-quest sample and one per bulk sample.
Roster checks, input preparation and bridge transport were outside the timed interval.

| Operation | 1 quest | 20 quests |
|---|---:|---:|
| Lua selecting the three public fields from raw rows | 18.1 | 419.0 |
| Blizzard `CopyTable` on already selected fields | 25.6 | 532.2 |
| CBOR round trip on already selected fields | 16.2 | 309.3 |
| CBOR round trip on raw rows, retaining all fields | 29.4 | 439.9 |

Only the two middle rows measure identical work. The measurements exclude attaching
methods. Before applying this to a real quest graph, check for cycles, repeated references
that could expand the copy, and client support. Verify the proposed payload from ordinary
addon code on each supported client. The bridge tests covered small synthetic tables and
an anonymous frame on one build.
