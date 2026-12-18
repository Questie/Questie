# AGENTS.md - Questie WoW Addon

Questie is a World of Warcraft Classic addon written in Lua 5.1 that displays quest objectives on the map/minimap. It supports Classic Era, TBC, WotLK, Cata, and MoP.

## Build & Test Commands

### Prerequisites

- Lua 5.1, luarocks, luacheck
- Luarocks packages: `bit32`, `busted`, `luafilesystem`

### Tests (Busted framework)

```bash
# Run all tests
busted -p ".test.lua" .

# Run a single test file
busted Modules/QuestiePlayer.test.lua

# Run tests matching a description pattern
busted -p ".test.lua" --filter "GetPartyMemberByName" .

# Run localization lookup loadstring checks
busted -p ".test.lua" Localization/lookups
```

### Linting (Luacheck)

```bash
luacheck -q -- Database Localization Modules Public Questie.lua
```

### Loader usage validation

Entity database validation is owned by QuestieDB. Validate Questie's loader usage with:

```bash
lua cli/validate-loader-usage.lua
```

### Build (release packaging)

```bash
python3 build.py --standalone  # -s; Questie only (default); install QuestieDB separately
python3 build.py --bundled     # -b; Questie + QuestieDB + QuestieTrace
python3 build.py --all         # all expansions
python3 build.py --classic     # era only
python3 build.py --release     # omit commit hash from name
```

### Commit messages and changelog inclusion

**Default to Conventional Commits without brackets:** `feat:`, `fix:`, `refactor:`, `docs:`, `test:`, `chore:`, etc. Optional scopes are welcome, for example `refactor(polygon): clarify marker ownership`.

Bracketed prefixes explicitly opt a commit into the end-user changelog. Use them only when a feature, fix, quest/database correction, or localization change is complete and worth announcing to players. Do not use them for intermediate implementation steps, experiments, refactoring, comments, documentation, tests, tooling, or other internal work. A commit being a `feat` or `fix` does not by itself make it a changelog entry.

For completed, player-relevant changes, start the commit subject with one of these lowercase prefixes to select the changelog category.

- `[feature]` - New features → "## New Features"
- `[fix]` - General bug fixes → "## General Fixes"
- `[quest]` - Quest-related fixes → "## Quest Fixes"
- `[db]` - Database fixes → "## Database Fixes"
- `[locale]` - Localization fixes → "## Localization Fixes"

Examples:
- `feat(polygon): add cached outline rendering` - an implementation step, not a player announcement.
- `docs: clarify polygon cache ownership` - internal documentation.
- `[fix] Fix journey keybind not working` - a completed fix worth announcing to players.

These are commit-format defaults, not a requirement that every commit appear in the changelog. If the user requests a specific title, an unbracketed prefix, or exclusion from the changelog, follow that choice. Do not insist on brackets or require an instruction-file change or session reload. When changelog inclusion is unclear, use Conventional Commits without brackets.

## Project Structure

```
Questie.lua          - Main addon entry point (OnInitialize, OnEnable, OnDisable)
Modules/             - Core addon modules (quest tracking, map, tooltips, etc.)
Modules/Libs/        - Internal utility libraries (QuestieLoader, QuestieLib, etc.)
Database/            - Quest/NPC/item/object database and corrections
Database/Corrections/- Per-expansion data fixes applied at runtime
Localization/        - Translation files
Public/              - Public API for other addons
Icons/               - Map/tracker icon assets
Libs/                - Third-party libraries (Ace3, LibStub, etc.)
cli/                 - CLI validation scripts and integration tests
cli/integrationTests/- Integration tests named by GitHub issue number
setupTests.lua       - Test environment setup (mocks WoW API globals)
*.toc                - These expansion specific files contain a list of all files relevant to the Addon. On startup the files are run from top to bottom
```

## Code Style

### Module System

Every addon file that uses the loader binds it from WoW's private addon namespace as shown below.
Keep the namespace local. In particular, `{ ... }` at file scope captures it as the second element.

`Questie.API` is the supported integration surface. The global `QuestieLoader` only supports legacy
imports from a snapshot taken in `Questie.lua`. Internal code must never depend on that global.
The exclusion table in `Public/Legacy.lua` also applies to debug globals.

Keep helpers used only by external APIs or compatibility shims file-local in `Public/`. Put
argument validation, snapshot copying and external access checks there so internal callers
avoid that work. When both sides need the same operation, implement it in the owning module
and call it from the public wrapper.

**Creating a module** (owning file):

```lua
---@class QuestieTooltips
local QuestieTooltips = QuestieLoader:CreateModule("QuestieTooltips")
local _QuestieTooltips = QuestieTooltips.private
```

**Importing a module** (consumer file):

```lua
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
```

### Standard File Boilerplate

```lua
local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class MyModule
local MyModule = QuestieLoader:CreateModule("MyModule")
local _MyModule = MyModule.private

---@type OtherModule
local OtherModule = QuestieLoader:ImportModule("OtherModule")

-- Performance: alias frequently used functions
local tinsert = table.insert
local band = bit.band
```

Creating new modules to split concerns and logic in general is preferred over adding more functions to existing modules. This keeps the codebase maintainable and testable. Always
make sure new modules are added to the TOC files. Test files must never be added to the TOC files.

Never introduce cyclic imports between modules, neither directly nor through other modules. Keep dependencies pointing one way: the module owning a feature hands
callbacks into the `Initialize` function of the lower-level module it uses (see `TrackerLayout.Initialize`), instead of that module importing it back. Don't break
cycles with `Questie:SendMessage`: AceEvent messages are visible to every addon.

### Formatting

- Indent: 4 spaces (no tabs)
- Line endings: LF
- Quote style: double quotes
- Max line length: 140 (luacheck) / 160 (lua formatter)
- No trailing whitespace (ignored by luacheck but avoid it)

### Type Annotations (LuaCATS / EmmyLua)

Use annotations compatible with the sumneko.lua language server:

```lua
---@class ClassName
---@type ModuleName          -- above every ImportModule call
---@param name type @Description
---@return type @Description
---@field [public|private] fieldName type
```

Custom type aliases: `QuestId`, `NpcId`, `ObjectId`, `ItemId`, `AreaId`, `CoordPair`, etc.

### Naming Conventions

| Category             | Convention         | Example                                    |
|----------------------|--------------------|--------------------------------------------|
| Module names         | PascalCase         | `QuestieTooltips`, `BlacklistFilter`       |
| Local variables      | camelCase          | `tooltipData`, `playerName`                |
| Local functions      | `_` + PascalCase   | `_HelperFunction`, `_CompareSomething`     |
| Module methods       | PascalCase         | `QuestieTooltips:RemoveQuest()`            |
| Private tables       | `_` + PascalCase   | `_QuestieTooltips`, `_EventHandler`        |
| Constants            | UPPER_SNAKE_CASE   | `Questie.DEBUG_CRITICAL`, `MAX_GROUP_SIZE` |
| File names (modules) | PascalCase.lua     | `BlacklistFilter.lua`, `Tooltip.lua`       |
| Test files           | Source + .test.lua | `Tooltip.test.lua`                         |
| Correction files     | camelCase.lua      | `classicQuestFixes.lua`                    |

- Prefixing a function parameter name with `_` means that parameter is unused. Using that parameter anyway will fail `luacheck`

### Error Handling

- `Questie.Error(...)` - red `[ERROR]` prefix, always printed
- `Questie.Warning(...)` - yellow `[WARNING]`, only when debug enabled
- `Questie.Debug(level, ...)` - bitmask levels: `DEBUG_CRITICAL`, `DEBUG_ELEVATED`, `DEBUG_INFO`, `DEBUG_DEVELOP`, `DEBUG_SPAM`
- `xpcall(callback, CallErrorHandler)` for external/public API callbacks
- `pcall` for CLI validation scripts and risky operations
- `error()` for hard input validation failures

### Private vs Public Members

- Public: directly on the module table (`MyModule.field`, `function MyModule:Method()`)
- Private: via `.private` table (`local _MyModule = MyModule.private`)
    - Only use the private table, when the functionality also needs to be available outside the current file. Otherwise, prefer file-local functions/variables.
- File-local: plain `local function helper()` for truly internal code

### Expansion-Specific Code

Use numeric comparison with the `Expansions` module:

```lua
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")

if Expansions.Current >= Expansions.Wotlk then
    -- WotLK+ only code
end
```

Constants: `Era=1, Tbc=2, Wotlk=3, Cata=4, MoP=5`. Forever uses Era content, so `Expansions.Current == Expansions.Era` is true there.

Boolean flags on `Questie` identify the client, not the content. None of them include Forever:
- Client flags: `IsClassic` (Era client incl. its seasons), `IsTBC`, `IsWotlk`, `IsCata`, `IsMoP`, `IsForever`
- Realm flags narrowing down a client: `IsEra` (non-seasonal), `IsSoD`, `IsSoM`, `IsAnniversaryEra`, `IsAnniversaryHardcore`, `IsAnniversaryTBC`, `IsTitanReforged`, `IsHardcore`

Use `Expansions` for content checks (quests, NPCs, data). Use the flags only when the specific client or realm matters (e.g. client-specific translations).

### Settings

Questie comes with a lot of settings a user can adjust to their liking. All the default values are stored in `Modules/Options/QuestieOptionsDefaults.lua`.

Whenever an existing setting's default or stored value is changed, a matching change function in the `Modules/Migration.lua` is needed. This ensures that existing user
configurations are migrated and correctly updated to the new values.

A brand-new setting does not need a migration: AceDB applies the default for any unset key and keeps explicit user choices. Only add one if existing users need a value
different from the new default.

### Database Corrections

Corrections are keyed by entity ID and use `*Keys` enum tables:

```lua
return {
    [1234] = {  -- questId
        [questKeys.preQuestSingle] = {567},
        [questKeys.requiredRaces] = HORDE_ONLY,
    },
}
```

Corrections load cumulatively in expansion order (Classic -> TBC -> WotLK -> Cata -> MoP).

## Test Conventions (Busted)

```lua
dofile("setupTests.lua")

describe("ModuleToTest", function()
    ---@type ModuleToTest
    local ModuleToTest

    ---@type MockedModule
    local MockedModule

    before_each(function()
        MockedModule = QuestieLoader:ImportModule("MockedModule")
        -- Mock some default functions on the mocked module if needed
        MockedModule.SomeFunction = function() return "mocked value" end

        dofile("Modules/ModuleToTest.lua")
        ModuleToTest = QuestieLoader:ImportModule("ModuleToTest")
    end)

    describe("MethodName", function()
        it("should do something specific", function()
            -- Mock WoW globals as needed
            _G.SomeWoWAPI = function() return "value" end

            -- Override the mocked module's functions if needed for this test case
            MockedModule.SomeFunction = function() return "different mocked value" end

            local result = ModuleToTest:Method()
            assert.are_same(expected, result)
        end)
    end)
end)
```

- Tests live alongside source files as `*.test.lua`.
- Integration tests go in `cli/integrationTests/` named by issue number
- Public API tests go in `Public/tests/` as `*.test.lua`.
- Mocking: override `_G.*` globals; use `spy.new()` for call verification
- Use `dofile` to load the module under test, not `require` any file
- Use `QuestieLoader` to stub modules, then mock functions called by the module under test. Exceptions are:
    - `l10n`, which should be loaded directly using `dofile("Localization/l10n.lua")`
    - `ContentPhases`, which should be loaded directly using `dofile("Database/Corrections/ContentPhases/ContentPhases.lua")`
    - `QuestieLib`, which CAN be loaded directly, when only pure function of it are required in the test case
- Add `dofile("setupTests.lua")` on top of each unit test file. Its `dofile` passes the addon name and namespace to addon files.
  Specs use a test-only global alias for the private loader. When testing what another addon sees, load the loader with
  `assert(loadfile("Modules/Libs/QuestieLoader.lua"))("Questie", addon)` into a fresh namespace without that alias.

### Assertions

- Examples: `assert.are_same()`, `assert.is_true()`, `assert.is_nil()`, `assert.spy().was.called_with()`, `assert.has_error()`
- Do use `.was.called*` and `.was.not_called*`
- Do not use `.was_called*` or `.was_not_called*`.

## CI Pipeline

CI runs on every push/PR: Busted tests, QuestieLoader usage validation, and luacheck lint. Test files (`*.test.lua`) are excluded from release builds.

## Test Requirements

Any change to a module that already has a `*.test.lua` file **must** include corresponding test additions or adjustments. Specifically:

- Adding a new public function → add tests for it in the existing test file
- Changing the behaviour of an existing function → update the affected tests
- Adding a new module → create a matching `ModuleName.test.lua` alongside it or in `Public/tests/` for public APIs

Run the full suite before considering a change done:

```bash
busted -p ".test.lua" .
```

## Translations

Localization files are in `Localization/`.

- The `lookups` directory contains generated lookup tables for quests, NPCs, items, and objects. These are used at runtime to map IDs to localized names.
- The `Translations` directory contains the actual translation files for each supported locale
- Each translation entry is keyed by the English name and contains the localized string, e.g.:

```lua
    ["Human"] = {
        ["enUS"] = true,
        ["deDE"] = "Mensch",
        ["esES"] = "Humano",
        ["esMX"] = "Humano",
        ["frFR"] = "Humain",
        ["koKR"] = "인간",
        ["ptBR"] = "Humano",
        ["ruRU"] = "Человек",
        ["zhCN"] = "人类",
        ["zhTW"] = "人類",
    },
```

- For more complex translations, don't add the translations, but instead mark the entries as `false`. Human translators will take care of this. Example:

```lua
    ["Questie has detected the database to be corrupted. You may type \"/run ReloadUI()\" or \"/reload\" to start the recompiling process when the conditions allow it.\n\nThe process will take 1-2 minutes depending on your configuration."] = {
        ["enUS"] = true,
        ["deDE"] = false,
        ["esES"] = false,
        ["esMX"] = false,
        ["frFR"] = false,
        ["koKR"] = false,
        ["ptBR"] = false,
        ["ruRU"] = false,
        ["zhCN"] = false,
        ["zhTW"] = false,
    },
```

## Coding specifics

- Never use `coroutine.running()` to guard `coroutine.yield()` calls. If code is as expensive that it needs yielding, every caller should acknowledge that and use the ThreadLib to
  wrap the call in a coroutine.

### Functions vs Methods

Prefer plain **functions** over **methods** when `self` is not needed. This avoids unnecessary method dispatch overhead and makes the code simpler to test and mock.

**Bad** — unnecessary method syntax:

Method: `QuestieMap.utils:IsExplored` (using `:` and implicitly handing `self` aka `QuestieMap.utils` as first parameter)

```lua
function QuestieMap.utils:IsExplored(uiMapId, x, y)
    -- self is not used
    local exploredAreaIDs = C_MapExplorationInfo.GetExploredAreaIDsAtPosition(uiMapId, CreateVector2D(x / 100, y / 100))
    return exploredAreaIDs ~= nil
end

-- Caller must use colon syntax
local isExplored = QuestieMap.utils:IsExplored(123, 50, 50)
```

**Good** — plain function when `self` is unused:

Function: `QuestieMap.utils.IsExplored` (using `.` and no implicit `self`)

```lua
function QuestieMap.utils.IsExplored(uiMapId, x, y)
    local exploredAreaIDs = C_MapExplorationInfo.GetExploredAreaIDsAtPosition(uiMapId, CreateVector2D(x / 100, y / 100))
    return exploredAreaIDs ~= nil
end

-- Caller uses dot notation
local isExplored = QuestieMap.utils.IsExplored(123, 50, 50)
```

**Good** — method when `self` is actually used:

```lua
function _MinimapIcon:CreateDataBrokerObject()
    self.LDBDataObject = LDBDataObject
    -- Use self...
end
```

### Blizzard UI behaviour

When code depends on how Blizzard's own UI behaves, check its source for every client Questie supports. Don't add code that guards against a
client behaving differently until a client is known to: it costs work on every client and tells readers that some client needs it.

The source is mirrored at [Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source), with a branch or tag per client. The `version.txt`
of each one names its client version, which should match the `## Interface` of the TOC file.

| TOC file                                     | Branch or tag         |
|----------------------------------------------|-----------------------|
| `Questie_Vanilla.toc`                        | `classic_era`         |
| `Questie_TBC.toc`                            | `classic_anniversary` |
| `Questie_Wrath.toc`                          | `classic_titan`       |
| `Questie_Cata.toc`                           | `4.4.2` (tag)         |
| `Questie_Mists.toc`                          | `classic`             |
| `Questie_Forever.toc`                         | `forever`             |

```bash
gh api "repos/Gethe/wow-ui-source/contents/Interface/AddOns/Blizzard_Menu/DropdownButton.lua?ref=classic_era" --jq .content | base64 -d
```

Say in a comment what was checked, so the next reader doesn't have to check it again.
