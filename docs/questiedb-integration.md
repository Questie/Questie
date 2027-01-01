# QuestieDB integration

Questie uses the QuestieDB addon as its only entity database. This guide describes the consumer
boundary, the code paths that depend on it, and how to validate changes. Historical branch work,
measurements, and migration findings live in [the cutover history](tdb-history.md).

## Ownership

The addon named **QuestieDB** exposes `LibQuestieDB`. The module named **QuestieDB** inside this
repository is Questie's consumer interface, not a second database backend.

| Owner | Responsibilities |
| --- | --- |
| QuestieDB addon | Quest, NPC, Item, and Object facts; provider corrections; entity localization; Objective Order; support payloads; composed reads and name indexes. |
| Questie's `QuestieDB` module | Rich entity projections, semantic caches, pointer bindings, and consumer refresh after corrections. |
| Questie runtime modules | Player-state and availability rules, blacklists, quest tags, support-data calculations, and overrides selected from Questie settings or runtime state. |
| Questie's `l10n` module | UI strings and compatibility with external translation addons. Entity names are read from the provider. |

There is no local entity compiler, compiler fallback, or dual backend. Provider-owned raw entity
and support payloads are not retained in this repository. The decisions and rejected alternatives
are recorded in [ADR 0001](adr/0001-questietdb-is-the-only-entity-database.md),
[ADR 0002](adr/0002-questie-policy-corrections.md), and
[ADR 0003](adr/0003-external-locale-addons-through-provider-corrections.md).

## Initialization and compatibility

Each flavor TOC declares `OptionalDeps: QuestieDB` and `X-QuestieDB-Contract: 8`. Build preflight
checks that contract declarations are valid and consistent.

No file reads the `LibQuestieDB` global except as the fallback below. While files load,
[`VersionCheckDB`](../Modules/VersionCheckDB.lua) asks `GetLibQuestieDB(required, "Questie")` for
the active TOC's requirement and hands the answer to `QuestieLoader:ProvideModule`. Every file then
imports it like any module, `QuestieLoader:ImportModule("LibQuestieDB")`, and gets QuestieDB's own
table. There is no `Modules/LibQuestieDB.lua`. Asking by name lets QuestieDB warn the player when
Questie's contract is going away and serve Questie a view that keeps working through the change
(QuestieDB ADR 0017).

A provided module is kept apart from Questie's own, so the debug globals and the profiler never
replace or wrap a table other addons share. It has to be provided before any file imports it, so
`VersionCheckDB` loads ahead of every file using QuestieDB, and a test installs its QuestieDB
(`LoadQuestieDBMock`, or `ProvideModule` with a fake) before loading the module under test.

When QuestieDB refuses the contract or is too old to have `GetLibQuestieDB`, `VersionCheckDB`
provides the global instead, so every file still loads and `VersionCheckDB.Check` stops startup
with its message.

The relevant ordering in [`QuestieInit`](../Modules/QuestieInit.lua) is:

```text
TOC file loading
  -> bind provider APIs, metadata, Objective Order, and static support references
ADDON_LOADED
  -> run migrations, initialize and validate Zones and Quest XP
Login Stage 1
  -> select UI locale, check provider contract, race-ID mapping, and localization-correction capability
  -> forward entity locale and publish external entity translations
  -> initialize Questie policy, validate faction templates, bind composed ID maps
  -> build Townsfolk, then initialize calendar events
Login Stage 2
  -> warm the provider Object name index after locale and policy setup
Login Stage 3
  -> initialize and validate drop tables before completing quest/UI initialization
  -> advertise Questie readiness only after initialization succeeds
```

The Stage 1 check gates login work, **not earlier TOC-file bindings**. A provider that lacks an
API used during file loading can still fail before the compatibility message. Moving that gate
earlier is unfinished work.

Player race encoding comes from the provider's read-only `LibQuestieDB.Enum.raceMaskById`.
Faction-wide masks come from `LibQuestieDB.Enum.factionRaceMasks.Alliance` and `.Horde`.
The provider calculates them once from explicit flavor-specific race membership; Questie binds
those values to `QuestieDB.raceKeys.ALL_ALLIANCE` and `.ALL_HORDE` without selecting a flavor again.
Actual race IDs are not bit positions: Skyborne IDs 95/96 use bits 32/33. `VersionCheckDB.Check()`
requires both tables before login work proceeds; unknown player IDs stop player initialization
rather than guessing an encoding. Contract 3 guarantees both the mapping and the active faction masks.
Contract 4 adds the shared `Enum.factionIDs` and the active-flavor `Enum.classKeys`, which
`QuestieDB.factionIDs` and `QuestieDB.classKeys` alias directly. Update both projects
together; contract-2 providers fail the version check, while the updated provider still supports
older contract-1 and contract-2 consumers. Provider conversion supplies extended Forever faction masks,
so Questie's membership check no longer widens legacy `77`/`178` subsets.

**Select UI Locale** controls Questie's own strings. Questie passes the game client's
locale to `LibQuestieDB.l10n.SetLocale` so hovered object names match the provider's
name index. For example, a French UI on a German client still looks up `Alte Löwenstatue`.

If the active UI locale matches a non-English external translation addon, Questie selects
that locale for entities too. The addon can supply names under `QuestieLocalesOverride`.
Missing custom translations fall back to corrected English. See
[ADR 0003](adr/0003-external-locale-addons-through-provider-corrections.md).

## Questie-owned corrections

Use [`QuestieCorrections.SetCorrection`](../Database/Corrections/QuestieCorrections.lua) when
Questie-owned state must change a composed provider entity row. Rules that only decide whether
Questie displays an entity stay local. Do not copy provider-owned faction, class, race, expansion,
SoD, or Titan corrections into Questie.

| Slot | State owner | Input |
| --- | --- | --- |
| `Npc:DarkmoonFaire` | `QuestieEvent` | Calendar-selected location. |
| `Object:GatheringNodeDisplayPolicy` | `QuestieCorrections.Initialize` | Suppression of gathering-node spawns that Questie does not display. |
| `Quest:ContentPhasePolicy` | `QuestieCorrections.Initialize` and the TBC policy producer | Attunement prerequisites for the active Content Phase. Published from TBC onward, not on Era/SoD. |
| `Item:RuntimeItemRepair` | `QuestieLib` | Names loaded asynchronously from the client for missing objective Items. |

```text
State owner builds the slot's complete replacement rows
  -> QuestieCorrections.SetCorrection(datatype, name, rows)
  -> provider publishes under owner "Questie"
  -> Questie refreshes the union of the slot's previous and new entity IDs
```

Writes replace a named slot; they do not append rows. Passing `nil` withdraws it. Questie's wrapper
also treats an empty top-level table as withdrawal. This differs from an empty **field value**,
which can clear that field in a composed row. Withdrawal restores underlying provider values.
Keep the slot name consistent between writes and withdrawal; a typo addresses a different slot.
Within an owner, slots take effect in creation order; replacing a slot does not raise its priority.
Current Questie slots avoid overlapping fields. Check precedence explicitly before adding
another slot that writes the same field.

Refresh rebinds affected composed ID maps and evicts touched projections, not the entire Quest
cache. Other modules hold references to those projections, so unrelated identities must survive.

Missing-item repair preserves the previous client-name fallback and batches publication once per
frame. Uncached Items can still arrive across separate frames. Whether the fallback is still
needed with current provider data, and whether it should move into the provider, remain review
questions; do not remove it without evidence.

## Object-hover name resolution

QuestieDB owns name uniqueness and the reverse name index. Questie owns local tooltip registrations
in `QuestieTooltips.lookupByKey` and party registrations in `QuestieComms.data`, keyed by `o_<id>`.
There is no second Questie-owned Object-name index.

```text
Hovered name
  -> LibQuestieDB.Object.IdsByName(name), once
  -> provider-wide uniqueness selects the zone filter
  -> matching IDs with local or eligible party registrations
  -> spawn filtering, tooltip rendering, and duplicate-line removal
```

`IdsByName` returns all IDs with that exact composed name in ascending order, or nil for no match.
Treat the returned bucket as read-only. Provider
[ADR 0008](https://github.com/Questie/QuestieDB/blob/82a2d1088631c724ae8cebd936be221b7d92af41/docs/adr/0008-name-index.md)
defines this interface.

- A globally unique name uses zone filter `0`, even when the Object ID setting is disabled.
  Shared names use the player's area or its parent. Missing spawn data does not disprove a match.
- If Object IDs are enabled, the same bucket supplies the first ID and count. Counts above ten
  display as `10+` unless debug mode is enabled.
- `GetTooltip` rejects candidates with neither local nor eligible party data before reading spawns.
  Party-only entries can render, and party lines can remain after local registration is removed.
- Registrations use IDs, so a provider rename changes the hover name without re-registering the
  objective. For example, renaming an Object leaves its `o_<id>` quest registration intact.
- Lines shared by several same-name Objects are added once. Only nonempty tooltip results count
  toward the ten-Object cap; an empty result cannot hide a later candidate with visible lines.

Stage 2 warms `LibQuestieDB.Object.BuildNameIndex()`. Enabling Object IDs also warms it; disabling
that setting does not clear it. The provider owns invalidation after Object corrections, locale
changes, and explicit Object-cache invalidation. A later hover may rebuild an invalidated index
synchronously; Questie does not add a parallel cache or invalidation callback.

The relevant code and consumer tests are in
[`TooltipHandler`](../Modules/Tooltips/TooltipHandler.lua) and
[`Tooltip`](../Modules/Tooltips/Tooltip.lua), with adjacent `.test.lua` files. Provider tests and
conformance cases cover the provider's index behavior.

## Support data and retained caches

Zones, Quest XP, drop data, faction templates, and pet food come from `LibQuestieDB.Support.Get`. Questie
keeps the wrappers and calculations. Shared provider tables are read-only; decoded maps and
merged correction maps are consumer-owned. MoP deliberately uses MoP Wowhead drops and Cata
private-server drops. Contract 5 adds pet food, which Vanilla, TBC, Wrath and Forever have; it is `nil` on Cata
and MoP, where pets no longer have to be fed.

Contract 8 adds `LibQuestieDB.GetStartingReputation`. When [QuestieReputation](../Modules/QuestieReputation.lua)
has no tracked standing for a faction, it uses the starting value for the player's race and class to check
quest requirements. A tracked value, including zero, takes precedence.

[Runtime support-data validation](support-validation.md) describes the bounded controls, protected
decoding, initialization checkpoints, and failure reports. These checks are compatibility controls,
not a full provider-data audit or a replacement for the early contract gate.

Townsfolk rebuilds from composed reads on every login into module tables. Migration 39 removes
obsolete compiler state and the Townsfolk version marker; migration 40 removes the former persisted
Townsfolk tables. Cross-session caching needs a stable provider data revision before it can safely
be reintroduced.

## Tests and provider dependency

From the repository root, with Lua 5.1, Busted, bit32, LuaFileSystem, and luacheck installed:

```bash
busted -p ".test.lua" .
luacheck -q -- Database Localization Modules Public Questie.lua
lua cli/validate-loader-usage.lua
git diff --check

# Run the existing cases against the actual provider as well as the test double.
QUESTIE_DB_PATH=../QuestieDB busted test/QuestieDBMock.conformance.test.lua
```

The conformance suite loads a real provider checkout headlessly in Source mode. It compares the
same operations against that provider and Questie's double. With no explicit path, a missing
`../QuestieDB` produces a pending test; an explicitly configured missing `QUESTIE_DB_PATH` fails.

[The provider-conformance workflow](../.github/workflows/provider-conformance.yml) checks out
QuestieDB `master`, sets that path explicitly, and logs the resolved SHA. The job fails on test
errors; it is not currently an advisory job. Provider changes can alter the result for an unchanged
Questie revision. Branch-protection settings are managed separately from the workflow.

The conformance file also loads Forever in Source mode to check real quest masks through
Questie's player eligibility and faction display. It compares the double's literal race-ID
mapping with the provider's mapping. Provider storage tests cover high-bit Source/Baked reads;
these consumer tests do not generate or validate a released Baked artifact.

Conformance proves only the covered behavior. The double intentionally rejects some invalid
inputs more strictly and omits provider write-time normalization, encoding, and storage/cache
behavior. Its ownership is tracked in
[QuestieDB #22](https://github.com/Questie/QuestieDB/issues/22): move reusable test support and its
contract checks to the provider, while Questie retains its consumer tests and setup adapter.

`.types/QuestieDB/` contains the LuaLS declarations from [QuestieDB contract 8 at `d8dd2c9`](https://github.com/Questie/QuestieDB/tree/d8dd2c9cb875c4c96b56d99d2966ac69e323a780/src/types).
Refresh these files together from the provider's `src/types/*.t.lua` when the consumed schema changes.
Keep them out of the TOCs. Both projects intentionally share the ID aliases.

## Planned release compatibility checks

This section is a proposal, **not coverage provided by the current master conformance job**.

| Target | Purpose | Intended merge policy |
| --- | --- | --- |
| Deliberately selected supported release | Prove compatibility with the provider users can install. | Required. |
| Provider `master` | Detect upcoming integration changes. | Advisory, with visible failures. |

Run both independently. Testing a release only when master fails misses consumer changes that
work exclusively with unreleased APIs. A failing release check must block compatibility approval
even if master passes; an advisory master failure must not be hidden in a successful log.

Select a published, non-prerelease reference deliberately and record the resolved SHA. A provider
is eligible only when `minSupportedContract <= required <= contractVersion`; that range is not
proof that every consumed API works. Update the declared requirement, selected CI target, and
vendored types together when requirements change. Do not silently drop an older supported baseline
by moving the test target.

Both jobs should run committed integration checks for entity reads, corrections, translation-slot
precedence/withdrawal, support-wrapper initialization, and contract/initialization ordering. In
particular, promote the offline support-wrapper checks to a committed entry point, covering all
flavors, both factions, and MoP's mixed drop sources. Missing providers or skipped intended
integration coverage must fail the required check.

Source-mode checks do not establish Baked artifact contents or generated localization. Add
released-artifact coverage where behavior depends on packaging, preserving intentional
Source/Baked differences. Report tested references and distinguish checkout failures from test
failures. Build/test jobs must not have publishing credentials or access live installations.

For a contract change, develop against the proposed provider revision, publish the supporting
provider release, then update the consumer's required target before merging. A temporary PR/commit
check does not replace released-provider validation. Distribution and release selection are covered
by the [release guide](release-guide.md). The
[release metadata structure](release-format.md) describes component ownership and bundling.

## Outstanding integration validation

These are unfinished checks, not guarantees established by the historical smoke runs:

- Reconcile provider-owned data changes from Questie master before merge. The last recorded sync
  covered Questie `215b0c757` via provider `be3e7f6`; verify later changes rather than assuming parity.
- Recheck provider issue evidence and acceptance, particularly
  [#13](https://github.com/Questie/QuestieDB/issues/13),
  [#14](https://github.com/Questie/QuestieDB/issues/14),
  [#15](https://github.com/Questie/QuestieDB/issues/15),
  [#17](https://github.com/Questie/QuestieDB/issues/17), and
  [#19](https://github.com/Questie/QuestieDB/issues/19). Recorded implementation evidence is in the
  [history](tdb-history.md#provider-handoff-evidence), not a claim that those issues are closed.
- Complete the early file-load compatibility gate and the release compatibility checks above.
- Complete the current Contract Version 3 live matrix below. Historical Contract Version 1/2
  results do not satisfy it. Record both addon revisions, client build, flavor/season, locale, provider
  mode, and observations for each run. Coordinate client changes with the user; do not repoint a
  daily-driver installation without permission.

| Scenario | What to verify |
| --- | --- |
| Era and SoD | Fresh login, composed pointers/projections, gathering suppression, SoD provider ownership and required-race behavior. |
| TBC before and after phase 3 | Prerequisites for quests 10944 and 11007 match the active Content Phase. Re-publishing changed phase rows replaces the slot. Check Isle of Quel'Danas visibility separately. |
| WotLK and Titan season 109 | Provider-owned Titan corrections, no Questie Titan slot, and retained Titan quest tags. |
| Cata and MoP | Login, Townsfolk, tracker/map rendering, and the correct flavor TOC; MoP's mixed drop sources. |
| Darkmoon week and its end | Calendar-driven `Npc:DarkmoonFaire` publication and withdrawal, not only a manual producer probe. |
| Built-in non-English locale | Entity names, Object name lookup, and Special Objective text. |
| External locale addon | `QuestieLocalesOverride` translation provenance, replacement/withdrawal, and unchanged UI-string ownership. |

Across the matrix, check Available Quests, Objective Order, missing-item repair when encountered,
and correction replacement/withdrawal through normal UI flows. Accept or correct consumer handling
of the provider's raw coordinates; do not reintroduce legacy quantization without revisiting the
provider decision. Run a mock/provider conformance check alongside consumer tests, not just the fake.

Other recorded follow-ups:

- [QuestieDB #20](https://github.com/Questie/QuestieDB/issues/20) tracks the cost of recomposing a
  datatype for a small slot write. Re-measure on current code before changing repair batching.
- Confirm the current need and ownership of missing-item repair before removing or moving it.
- Surface provider Source/Baked mode in debug output; retain the support-validation report's mode.
- Pre-existing review notes: Isle of Quel'Danas profile/global setting disagreement, and shared-state
  leaks involving `Expansions.Current` and `C_Calendar` in the Event/QuestieLib test suites.

## Building standalone or bundled packages

`python3 build.py --standalone` (or `-s`) builds only Questie and makes no provider
download. QuestieDB remains a required dependency and must be installed separately.
Standalone is the default when neither mode is specified.
`python3 build.py --bundled` (or `-b`) includes QuestieDB.
Existing flavor switches and `--release` still apply.

Each mode writes one ZIP and a matching `release.json`. Standalone metadata contains
`releases` and `questie`; bundled metadata also copies the selected `questiedb` section
unchanged, including its upstream artifacts and extensions. There are no separate
build-result or provider metadata files. The bundled downloader requires QuestieDB's
wrapped manifest format; older flat manifests are not supported.

Use `python3 changelog.py --release-manifest releases/<build>/release.json --previous-manifest <previous>/release.json`
to render the retained Questie changes first and database changes second, without Git
or network access. See the [release metadata](release-format.md#release-notes-and-announcements)
for the QuestieTrace line.
