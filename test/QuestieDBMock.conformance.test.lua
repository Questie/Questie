dofile("setupTests.lua")

-- Mock-versus-provider conformance.
--
-- Every other Questie test runs against `test/QuestieDBMock.lua`, a hand-written double of
-- `LibQuestieDB`. This file runs the double's behavioral cases a second time against the real
-- provider, loaded headless in Source mode from the QuestieDB checkout, and asserts that both
-- report the same observations for the same inputs. When they disagree, the mock is wrong.
--
-- Each case is a function of the library under test; it reads real entity IDs from `FIXTURE`,
-- writes only under the owner it is handed, and returns a table of observations. The mock is
-- fresh per case and seeded from the provider's composed rows for the fixture IDs, so a read
-- of a fixture entity has the same answer on both sides unless the semantics differ.
--
-- The provider is loaded once per file. Its Correction registry is shared across cases, so
-- every write goes through recording wrappers and is withdrawn after each case; owner ranks
-- persist in the provider, which is why `OwnersOf` filters `GetOwners` to the case's owners.
--
-- Local runs skip when the default sibling checkout is absent. An explicit `QUESTIE_DB_PATH`
-- must exist: CI sets it so a missing provider fails instead of silently skipping conformance.
--
-- Deliberately not compared: the mock raises on an unknown field name and on a lowercase
-- datatype where the provider returns nil or accepts the spelling. Both are guards that can
-- only fail a test loudly, never hide a provider behavior, so the mock keeps them. Not modeled
-- at all: the provider's write-time normalization (constant fields dropped, a table refused on
-- a scalar field, `""` and `{0, 0}` reading nil). Questie tests seed normalized values.

local PROVIDER_PATH = os.getenv("QUESTIE_DB_PATH") or "../QuestieDB"
local PROVIDER_TOC = PROVIDER_PATH .. "/QuestieDB.toc"

local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

-- Classic Era entities every case reads. Names are what the provider ships for them.
local FIXTURE = {
    Npc = {
        forestSpider = 30, -- "Forest Spider", Elwynn Forest (zone 12)
        gelvas = 14828, -- "Gelvas Grimegate", Darkmoon Faire, two spawn zones
        yebb = 14829, -- "Yebb Neblegear"
    },
    Object = {
        oldLionStatue = 31, -- "Old Lion Statue"
        silverleaf = 1617, -- "Silverleaf", shares its name with 3725
    },
    Quest = {
        sharptalonsClaw = 2, -- "Sharptalon's Claw"
        jittersGrowlingGut = 5, -- "Jitters' Growling Gut", no preQuestSingle
    },
    Item = {
        tinyIronKey = 5518, -- "Tiny Iron Key"
    },
}
-- Name-index cases enumerate every ID behind these names, so the fixture must carry them all.
local INDEXED_OBJECT_NAMES = {"Battered Chest", "Silverleaf", "Old Lion Statue"}

-- An ID no flavor ships, used for overlay-added entities.
local ABSENT_ID = 999999

local function ProviderCheckoutPresent()
    local file = io.open(PROVIDER_TOC, "r")
    if file then
        file:close()
        return true
    end
    return false
end

---The QuestieDB contract Questie's TOC requires. build.py checks that every TOC requires the same one.
---@return number
local function RequiredContract()
    local file = assert(io.open("Questie_Vanilla.toc", "r"))
    local toc = file:read("*a")
    file:close()
    local contract = toc:match("##%s*X%-QuestieDB%-Contract:%s*(%d+)")
    assert(contract, "Questie_Vanilla.toc requires no X-QuestieDB-Contract")
    return tonumber(contract)
end

---Loads the provider in Source mode the way its own suite does, then restores every global the
---emulator replaced so the rest of this file, and the mock, keep Questie's test environment.
---@param expansion string? Provider content flavor; defaults to Classic.
---@return table lib The provider's `LibQuestieDB`
---@return function? getLibQuestieDB The provider's `GetLibQuestieDB`, which the global restore below removes
local function LoadProvider(expansion)
    local snapshot = {}
    for key, value in pairs(_G) do
        snapshot[key] = value
    end
    -- The emulator writes into an existing `Enum` table in place; give it a fresh one so the
    -- restore below hands Questie's own back untouched.
    _G.Enum = nil
    _G.LibStub = nil

    -- Emulator dependencies resolve relative to the provider checkout. Restore cwd even on failure.
    local lfs = require("lfs")
    local previousDirectory = lfs.currentdir()
    assert(lfs.chdir(PROVIDER_PATH))
    local getLibQuestieDB
    local ok, lib = pcall(function()
        local client = dofile("emulator/client.lua")
        local emulator = dofile("emulator/metadata.lua")
        client.reset()
        client.install({expansion = expansion or "Classic"})
        -- Only the provider's own: one older than contract 6 sets none, and the mock's must not stand in for it.
        _G.GetLibQuestieDB = nil
        local loaded = emulator.loadAddon("QuestieDB.toc", "QuestieDB", ".")
        getLibQuestieDB = _G.GetLibQuestieDB
        return loaded
    end)
    assert(lfs.chdir(previousDirectory))

    for key in pairs(_G) do
        if snapshot[key] == nil then
            _G[key] = nil
        end
    end
    for key, value in pairs(snapshot) do
        _G[key] = value
    end
    assert(ok, lib)
    return lib, getLibQuestieDB
end

-- QuestieDB promises GetLibQuestieDB from this contract on (QuestieDB ADR 0017).
local GET_LIB_QUESTIEDB_CONTRACT = 6

---QuestieDB as Questie gets it in game, so the cases loading Questie's own files run against what VersionCheckDB
---provides: GetLibQuestieDB's answer for Questie's contract, or, from a provider that has no GetLibQuestieDB or
---refuses the contract, the raw library. (In game that fallback is the provider's global.)
---@param lib table The provider's raw `LibQuestieDB`, as LoadProvider returns it
---@param getLibQuestieDB function? The provider's `GetLibQuestieDB`, as LoadProvider returns it
---@return table library
---@return "GetLibQuestieDB"|"raw" source Which of the two it is
local function QuestieLibrary(lib, getLibQuestieDB)
    if type(getLibQuestieDB) == "function" then
        local answered = getLibQuestieDB(RequiredContract(), "Questie")
        if answered then
            return answered, "GetLibQuestieDB"
        end
    end
    return lib, "raw"
end

---Every fixture ID per datatype, plus every Object behind the indexed names.
---@param provider table
---@return table<string, number[]>
local function FixtureIds(provider)
    local ids = {}
    for datatype, entries in pairs(FIXTURE) do
        ids[datatype] = {}
        for _, id in pairs(entries) do
            table.insert(ids[datatype], id)
        end
    end
    local seen = {}
    for _, id in ipairs(ids.Object) do
        seen[id] = true
    end
    for _, name in ipairs(INDEXED_OBJECT_NAMES) do
        for _, id in ipairs(provider.Object.IdsByName(name) or {}) do
            if not seen[id] then
                seen[id] = true
                table.insert(ids.Object, id)
            end
        end
    end
    return ids
end

---Seeds the mock's base rows from the provider's composed reads of the fixture entities.
---
---Only stored values are seeded: a number that reads as the provider's 0 default and a
---structure that reads as its `{}` default are left out, so the mock answers those reads through
---its own default rule rather than through the seed. Every seeded scalar must also read the same
---raw and composed, otherwise a provider-owned Dynamic Correction on a fixture entity would make
---the mock's `GetRaw` disagree for a reason that is a fixture choice, not a mock bug.
---@param mock QuestieDBMock
---@param provider table
---@param ids table<string, number[]>
local function SeedMock(mock, provider, ids)
    local keysByDatatype = {
        Quest = provider.Meta.QuestMeta.questKeys,
        Npc = provider.Meta.NpcMeta.npcKeys,
        Item = provider.Meta.ItemMeta.itemKeys,
        Object = provider.Meta.ObjectMeta.objectKeys,
    }
    for datatype, list in pairs(ids) do
        for _, id in ipairs(list) do
            local row = {}
            for fieldName, fieldIndex in pairs(keysByDatatype[datatype]) do
                local value = provider[datatype].Get(id, fieldName)
                if type(value) ~= "table" then
                    assert(value == provider[datatype].GetRaw(id, fieldName),
                        ("fixture %s %d has a provider Correction on %s; pick another fixture entity"):format(datatype, id, fieldName))
                end
                local isDefault = value == 0 or (type(value) == "table" and next(value) == nil)
                if not isDefault then
                    row[fieldIndex] = value
                end
            end
            mock.SetBaseRow(datatype, id, row)
        end
    end
end

---Wraps the provider's write paths so every slot and function entry a case creates can be
---withdrawn afterwards. Returns the cleanup function.
---@param lib table
---@return fun() cleanup
local function RecordProviderWrites(lib)
    local slots, entries = {}, {}
    local translationSlots = {}
    local originalTranslationSet = lib.l10n.SetCorrection
    lib.l10n.SetCorrection = function(owner, locale, datatype, name, rows)
        local changed = originalTranslationSet(owner, locale, datatype, name, rows)
        translationSlots[owner .. "/" .. locale .. "/" .. datatype .. "/" .. name] = {owner, locale, datatype, name}
        return changed
    end
    local originalSet = lib.Corrections.Set
    local originalGetRegistrar = lib.GetRegistrar

    lib.Corrections.Set = function(owner, datatype, name, rows)
        local changed = originalSet(owner, datatype, name, rows)
        if rows ~= nil then
            slots[owner .. "/" .. datatype .. "/" .. name] = {owner, datatype, name}
        end
        return changed
    end
    -- Questie writes through the `SetCorrection` alias; keep it pointing at the recorder.
    assert(lib.SetCorrection == originalSet, "the provider no longer aliases SetCorrection to Corrections.Set")
    lib.SetCorrection = lib.Corrections.Set

    lib.GetRegistrar = function(owner)
        local registrar = originalGetRegistrar(owner)
        local originalRegister = registrar.RegisterRuntimeCorrection
        registrar.RegisterRuntimeCorrection = function(datatype, name, provider, loadOrder)
            entries[owner .. "/" .. datatype .. "/" .. name] = {owner, datatype, name}
            return originalRegister(datatype, name, provider, loadOrder)
        end
        registrar.Set = function(datatype, name, rows)
            return lib.Corrections.Set(owner, datatype, name, rows)
        end
        return registrar
    end

    return function()
        lib.l10n.SetLocale("enUS")
        for key, slot in pairs(translationSlots) do
            originalTranslationSet(slot[1], slot[2], slot[3], slot[4], nil)
            translationSlots[key] = nil
        end
        for key, slot in pairs(slots) do
            originalSet(slot[1], slot[2], slot[3], nil)
            slots[key] = nil
        end
        local touchedOwners = {}
        for key, entry in pairs(entries) do
            -- Registration is append-only, so a name registered twice needs two withdrawals.
            while lib.Corrections.UnregisterCorrection(entry[1], entry[2], entry[3]) do end
            touchedOwners[entry[1]] = true
            entries[key] = nil
        end
        for owner in pairs(touchedOwners) do
            lib.Corrections.ApplyRegisteredCorrections(owner)
        end
    end
end

---`GetOwners()` reduced to the base owner and the owners this case created, in rank order.
---@param lib table
---@param ownerPrefix string
---@return string[]
local function OwnersOf(lib, ownerPrefix)
    local owners = {}
    for _, owner in ipairs(lib.GetOwners()) do
        if owner == "QuestieDB" or owner:sub(1, #ownerPrefix) == ownerPrefix then
            table.insert(owners, owner)
        end
    end
    return owners
end

---@param list number[]
---@return boolean
local function IsAscending(list)
    for i = 2, #list do
        if list[i - 1] >= list[i] then
            return false
        end
    end
    return true
end

if not ProviderCheckoutPresent() then
    describe("QuestieDB provider checkout", function()
        it("finds the provider checkout", function()
            local message = "QuestieDB checkout not found at " .. PROVIDER_TOC
            if os.getenv("QUESTIE_DB_PATH") then
                error(message, 0)
            end
            pending(message .. "; set QUESTIE_DB_PATH to run the conformance cases")
        end)
    end)
    return
end

describe("QuestieDBMock conformance with LibQuestieDB", function()
    local provider, cleanupProvider, fixtureIds
    -- Each library publishes its own GetLibQuestieDB global; the mock's replaces the provider's.
    local providerGetLibQuestieDB, mockGetLibQuestieDB
    ---@type QuestieDBMock
    local mock
    local caseNumber = 0

    setup(function()
        provider, providerGetLibQuestieDB = LoadProvider()
        cleanupProvider = RecordProviderWrites(provider)
        fixtureIds = FixtureIds(provider)
    end)

    before_each(function()
        mock = LoadQuestieDBMock()
        mockGetLibQuestieDB = _G.GetLibQuestieDB
        SeedMock(mock, provider, fixtureIds)
        caseNumber = caseNumber + 1
    end)

    after_each(function()
        cleanupProvider()
    end)

    ---Runs one case against both libraries and asserts the observations agree. The provider's
    ---observations are returned so a test can pin a literal value on top and prove the case
    ---exercised what it claims.
    ---@param case fun(lib: table, owner: string): table
    ---@return table providerObservations
    local function Conform(case)
        -- The trailing colon keeps case 2 from matching case 20 in `OwnersOf`.
        local owner = ("Conformance%d:"):format(caseNumber)
        local fromMock = case(mock.lib, owner)
        local fromProvider = case(provider, owner)
        assert.are_same(fromProvider, fromMock)
        return fromProvider
    end

    describe("schema", function()
        it("carries the provider's actual race-ID encodings", function()
            assert.are_same(provider.Enum.raceMaskById, mock.lib.Enum.raceMaskById)
        end)

        it("carries the Classic provider's active faction masks", function()
            assert.are_same(provider.Enum.factionRaceMasks, mock.lib.Enum.factionRaceMasks)
        end)

        it("carries the provider's Database Key Enums and field types", function()
            for _, metaName in ipairs({"QuestMeta", "NpcMeta", "ItemMeta", "ObjectMeta"}) do
                local keysName = metaName:sub(1, 1):lower() .. metaName:sub(2, -5) .. "Keys"
                assert.are_same(provider.Meta[metaName][keysName], mock.lib.Meta[metaName][keysName])
                assert.are_same(provider.Meta[metaName].types, mock.lib.Meta[metaName].types)
            end
        end)

        -- Questie asks only for the contract its TOC requires (VersionCheckDB), so that is all this checks.
        -- QuestieDB's own suite covers the rest of its range, which grows with every additive release.
        it("accepts the contract Questie's TOC requires", function()
            local required = RequiredContract()
            local seen = Conform(function(lib)
                local ok, message = lib.RequireContract(required)
                return {ok = ok, message = message}
            end)
            assert.are_same({ok = true}, seen)
        end)

        -- Questie reaches QuestieDB only through GetLibQuestieDB (VersionCheckDB).
        it("hands out the library through GetLibQuestieDB for Questie's contract", function()
            local required = RequiredContract()
            local getters = {[mock.lib] = mockGetLibQuestieDB, [provider] = providerGetLibQuestieDB}
            ---@param lib LibQuestieDB
            local seen = Conform(function(lib)
                local GetLibQuestieDB = getters[lib]
                local handed = GetLibQuestieDB(required, "Questie")
                local nameless = pcall(GetLibQuestieDB, required)
                -- QuestieDB may hand out a view instead of the library itself once something Questie's
                -- contract may use is deprecated, so compare what the library publishes.
                local library = handed ~= nil and handed.contractVersion == lib.contractVersion
                    and handed.Quest.Get ~= nil
                return {library = library, nameless = nameless}
            end)
            assert.are_same({library = true, nameless = false}, seen)
        end)

        it("reports the requested and installed versions when refusing a newer contract", function()
            -- CI pairs this branch's mock with QuestieDB master. An additive release can change the
            -- installed version in one diagnostic while both still support Questie's required contract.
            local unsupported = math.max(mock.contractVersion, provider.contractVersion) + 1

            ---@param getLibrary fun(contract: integer, addonName: string): LibQuestieDB?, string?
            ---@param installed integer
            local function checkRefusal(getLibrary, installed)
                local refused, message = getLibrary(unsupported, "Questie")
                assert.is_nil(refused)
                assert.matches("QuestieDB contract mismatch: this consumer needs version " .. unsupported .. ",", message, 1, true)
                assert.matches("QuestieDB provides " .. installed .. " ", message, 1, true)
            end

            checkRefusal(mockGetLibQuestieDB, mock.contractVersion)
            checkRefusal(providerGetLibQuestieDB, provider.contractVersion)
        end)
    end)

    describe("entity reads", function()
        it("reads one field by name, by index, and through the named getter", function()
            local seen = Conform(function(lib)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.forestSpider
                return {
                    byName = lib.Npc.Get(id, "name"),
                    byIndex = lib.Npc.Get(id, npcKeys.name),
                    getter = lib.Npc.name(id),
                    zoneID = lib.Npc.zoneID(id),
                }
            end)
            assert.are_same("Forest Spider", seen.byName)
            assert.are_same(12, seen.zoneID)
        end)

        it("returns nil for every field of an unknown entity", function()
            Conform(function(lib)
                return {
                    name = lib.Npc.Get(ABSENT_ID, "name"),
                    all = lib.Npc.GetAll(ABSENT_ID, {"name", "zoneID"}),
                    exists = lib.Npc.Exists(ABSENT_ID),
                    nilId = lib.Npc.Get(nil, "name"),
                    stringId = lib.Npc.Exists(tostring(FIXTURE.Npc.forestSpider)),
                    rank = lib.Npc.Get(ABSENT_ID, "rank"),
                    provenance = lib.Corrections.GetProvenance("Npc", ABSENT_ID, "name"),
                }
            end)
        end)

        it("packs bulk reads with n so nil slots survive unpack", function()
            local seen = Conform(function(lib)
                return lib.Npc.GetAll(FIXTURE.Npc.forestSpider, {"name", "subName", "zoneID"})
            end)
            assert.are_same({"Forest Spider", nil, 12, n = 3}, seen)
        end)

        it("enumerates composed IDs ascending and answers Exists from the same set", function()
            Conform(function(lib)
                local list = lib.Npc.GetAllIds()
                local map = lib.Npc.GetAllIds(true)
                local seen = {ascending = IsAscending(list), listIsShared = list == lib.Npc.GetAllIds()}
                for _, id in ipairs(fixtureIds.Npc) do
                    seen[id] = {inMap = map[id], exists = lib.Npc.Exists(id)}
                end
                return seen
            end)
        end)

        it("returns a fresh copy of a table value on every read", function()
            Conform(function(lib)
                local id = FIXTURE.Npc.forestSpider
                local spawns = lib.Npc.Get(id, "spawns")
                local zone = next(spawns)
                spawns[zone] = nil
                return {
                    rereadKeepsZone = lib.Npc.Get(id, "spawns")[zone] ~= nil,
                    distinctReads = lib.Npc.Get(id, "spawns") ~= lib.Npc.Get(id, "spawns"),
                    distinctRawReads = lib.Npc.GetRaw(id, "spawns") ~= lib.Npc.GetRaw(id, "spawns"),
                }
            end)
        end)

        it("reads 0 for a number field an existing entity does not store, and nil for a string field", function()
            local seen = Conform(function(lib)
                local id = FIXTURE.Npc.forestSpider
                return {
                    rank = lib.Npc.Get(id, "rank"),
                    npcFlags = lib.Npc.npcFlags(id),
                    subName = lib.Npc.Get(id, "subName"),
                    all = lib.Npc.GetAll(id, {"rank", "subName"}),
                }
            end)
            assert.are_same(0, seen.rank)
            assert.is_nil(seen.subName)
        end)

        it("reads the never-nil Quest structures as empty tables and numbers as 0 for a Quest that exists only in a slot", function()
            local seen = Conform(function(lib, owner)
                local questKeys = lib.Meta.QuestMeta.questKeys
                lib.Corrections.Set(owner, "Quest", "AddedQuest", {[ABSENT_ID] = {[questKeys.name] = "Added Quest"}})
                return {
                    startedBy = lib.Quest.Get(ABSENT_ID, "startedBy"),
                    finishedBy = lib.Quest.Get(ABSENT_ID, "finishedBy"),
                    objectives = lib.Quest.Get(ABSENT_ID, "objectives"),
                    preQuestSingle = lib.Quest.Get(ABSENT_ID, "preQuestSingle"),
                    requiredLevel = lib.Quest.Get(ABSENT_ID, "requiredLevel"),
                    rawStartedBy = lib.Quest.GetRaw(ABSENT_ID, "startedBy"),
                    shippedPreQuestSingle = lib.Quest.Get(FIXTURE.Quest.jittersGrowlingGut, "preQuestSingle"),
                    absentStartedBy = lib.Quest.Get(ABSENT_ID + 1, "startedBy"),
                }
            end)
            assert.are_same({}, seen.startedBy)
            assert.are_same(0, seen.requiredLevel)
        end)
    end)

    describe("Correction registrar", function()
        it("composes the corrected field over base data and leaves GetRaw untouched", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.gelvas
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function()
                    return {[id] = {[npcKeys.spawns] = {[12] = {{37.24, 37.67}}}, [npcKeys.zoneID] = 12}}
                end, 100)
                registrar.Apply()
                local rawSpawns = lib.Npc.GetRaw(id, "spawns")
                return {
                    spawns = lib.Npc.Get(id, "spawns"),
                    zoneID = lib.Npc.Get(id, "zoneID"),
                    name = lib.Npc.Get(id, "name"),
                    rawKeepsBothZones = rawSpawns[12] ~= nil and rawSpawns[215] ~= nil,
                    provenance = lib.Corrections.GetProvenance("Npc", id, "zoneID"),
                }
            end)
            assert.are_same(12, seen.zoneID)
            assert.is_true(seen.rawKeepsBothZones)
        end)

        it("invokes every provider again on each apply", function()
            local seen = Conform(function(lib, owner)
                local providerCalls = 0
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Object", "GatheringNodeDisplayPolicy", function()
                    providerCalls = providerCalls + 1
                    return {}
                end, 200)
                registrar.Apply()
                registrar.Apply()
                return {providerCalls = providerCalls}
            end)
            assert.are_same(2, seen.providerCalls)
        end)

        it("rebuilds the owner layer on reapply instead of accumulating", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local rows = {[FIXTURE.Npc.gelvas] = {[npcKeys.zoneID] = 12}}
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function() return rows end, 100)
                registrar.Apply()
                rows = {[FIXTURE.Npc.yebb] = {[npcKeys.name] = "Yebb Neblegear (renamed)"}}
                registrar.Apply()
                return {
                    gelvasZone = lib.Npc.Get(FIXTURE.Npc.gelvas, "zoneID"),
                    yebbName = lib.Npc.Get(FIXTURE.Npc.yebb, "name"),
                }
            end)
            assert.are_same(215, seen.gelvasZone)
            assert.are_same("Yebb Neblegear (renamed)", seen.yebbName)
        end)

        it("withdraws every earlier row when a provider returns an empty top-level table", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local rows = {[FIXTURE.Npc.gelvas] = {[npcKeys.zoneID] = 12}}
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function() return rows end, 100)
                registrar.Apply()
                rows = {}
                registrar.Apply()
                return {
                    zoneID = lib.Npc.Get(FIXTURE.Npc.gelvas, "zoneID"),
                    provenance = lib.Corrections.GetProvenance("Npc", FIXTURE.Npc.gelvas, "zoneID"),
                }
            end)
            assert.are_same("QuestieDB", seen.provenance)
        end)

        it("clears a field with {} while GetRaw still returns base data", function()
            local seen = Conform(function(lib, owner)
                local objectKeys = lib.Meta.ObjectMeta.objectKeys
                local id = FIXTURE.Object.silverleaf
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Object", "GatheringNodeDisplayPolicy", function()
                    return {[id] = {[objectKeys.spawns] = {}}}
                end, 200)
                registrar.Apply()
                return {
                    spawns = lib.Object.Get(id, "spawns"),
                    name = lib.Object.Get(id, "name"),
                    rawSpawnsKept = type(lib.Object.GetRaw(id, "spawns")) == "table",
                    provenance = lib.Corrections.GetProvenance("Object", id, "spawns"),
                }
            end)
            assert.is_nil(seen.spawns)
            assert.is_true(seen.rawSpawnsKept)
        end)

        it("creates an entity absent from base data and removes it again on withdrawal", function()
            local seen = Conform(function(lib, owner)
                local itemKeys = lib.Meta.ItemMeta.itemKeys
                local rows = {[ABSENT_ID] = {[itemKeys.name] = "Repaired Item"}}
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Item", "RuntimeItemRepair", function() return rows end, 400)
                local mapBefore = lib.Item.GetAllIds(true)
                registrar.Apply()
                local list = lib.Item.GetAllIds()
                local seen = {
                    exists = lib.Item.Exists(ABSENT_ID),
                    name = lib.Item.Get(ABSENT_ID, "name"),
                    inMap = lib.Item.GetAllIds(true)[ABSENT_ID],
                    lastInList = list[#list],
                    listAscending = IsAscending(list),
                    raw = lib.Item.GetRaw(ABSENT_ID, "name"),
                    provenance = lib.Corrections.GetProvenance("Item", ABSENT_ID, "name"),
                    mapSwapped = mapBefore ~= lib.Item.GetAllIds(true),
                }
                rows = {}
                registrar.Apply()
                seen.existsAfter = lib.Item.Exists(ABSENT_ID)
                seen.inMapAfter = lib.Item.GetAllIds(true)[ABSENT_ID]
                return seen
            end)
            assert.is_true(seen.exists)
            assert.are_same("Repaired Item", seen.name)
            assert.is_true(seen.mapSwapped)
            assert.is_false(seen.existsAfter)
        end)

        it("does not invent an entity from an empty row", function()
            local seen = Conform(function(lib, owner)
                local mapBefore = lib.Npc.GetAllIds(true)
                lib.Corrections.Set(owner, "Npc", "EmptyRows", {
                    [ABSENT_ID] = {},
                })
                return {
                    emptyExists = lib.Npc.Exists(ABSENT_ID),
                    mapKept = mapBefore == lib.Npc.GetAllIds(true),
                }
            end)
            assert.are_same({emptyExists = false, mapKept = true}, seen)
        end)

        for _, fieldIndex in ipairs({999, 1.5}) do
            it("rejects invalid field key " .. fieldIndex .. " on apply without publishing", function()
                local seen = Conform(function(lib, owner)
                    local registrar = lib.GetRegistrar(owner)
                    registrar.RegisterRuntimeCorrection("Npc", "InvalidField", function()
                        return {[ABSENT_ID] = {[fieldIndex] = "invalid"}}
                    end)
                    local mapBefore = lib.Npc.GetAllIds(true)
                    local ok, message = pcall(registrar.Apply)
                    assert.is_false(ok)
                    assert.matches("unknown field key", message)
                    return {
                        exists = lib.Npc.Exists(ABSENT_ID),
                        mapKept = mapBefore == lib.Npc.GetAllIds(true),
                    }
                end)
                assert.are_same({exists = false, mapKept = true}, seen)
            end)
        end

        it("keeps the ID map identity while an apply adds no entity, and swaps it when one is added", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local rows = {[FIXTURE.Npc.gelvas] = {[npcKeys.zoneID] = 12}}
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function() return rows end, 100)
                local mapBefore = lib.Npc.GetAllIds(true)
                registrar.Apply()
                local mapAfterEdit = lib.Npc.GetAllIds(true)
                rows[ABSENT_ID] = {[npcKeys.name] = "Added"}
                registrar.Apply()
                local mapAfterAdd = lib.Npc.GetAllIds(true)
                rows[ABSENT_ID] = nil
                registrar.Apply()
                return {
                    keptOnEdit = mapAfterEdit == mapBefore,
                    swappedOnAdd = mapAfterAdd ~= mapBefore,
                    restoredOnWithdrawal = lib.Npc.GetAllIds(true) == mapBefore,
                }
            end)
            assert.are_same({keptOnEdit = true, swappedOnAdd = true, restoredOnWithdrawal = true}, seen)
        end)

        it("lets the later loadOrder win within one owner", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.gelvas
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Npc", "ExternalLocaleNpc", function()
                    return {[id] = {[npcKeys.name] = "Gelvas Grimegate (external)"}}
                end, 502)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function()
                    return {[id] = {[npcKeys.name] = "Darkmoon name"}}
                end, 100)
                registrar.Apply()
                return {name = lib.Npc.Get(id, "name")}
            end)
            assert.are_same("Gelvas Grimegate (external)", seen.name)
        end)

        it("applies two registrations of one name in sequence instead of replacing the first", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.gelvas
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function()
                    return {[id] = {[npcKeys.zoneID] = 99, [npcKeys.name] = "First"}}
                end)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function()
                    return {[id] = {[npcKeys.zoneID] = 12}}
                end)
                registrar.Apply()
                return {zoneID = lib.Npc.Get(id, "zoneID"), name = lib.Npc.Get(id, "name")}
            end)
            assert.are_same({zoneID = 12, name = "First"}, seen)
        end)

        it("fixes owner precedence at first apply and lists owners in that order", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.gelvas
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function()
                    return {[id] = {[npcKeys.zoneID] = 12}}
                end, 100)
                registrar.Apply()
                local thirdParty = lib.GetRegistrar(owner .. "ThirdParty")
                thirdParty.RegisterRuntimeCorrection("Npc", "override", function()
                    return {[id] = {[npcKeys.zoneID] = 99}}
                end, 1)
                thirdParty.Apply()
                registrar.Apply()
                return {
                    zoneID = lib.Npc.Get(id, "zoneID"),
                    provenance = lib.GetProvenance("Npc", id, "zoneID"),
                    owners = OwnersOf(lib, owner),
                }
            end)
            assert.are_same(99, seen.zoneID)
            assert.are_same(3, #seen.owners)
        end)

        it("republishes only the datatypes the owner has entries in", function()
            local seen = Conform(function(lib, owner)
                local objectKeys = lib.Meta.ObjectMeta.objectKeys
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Object", "AddedObject", function()
                    return {[ABSENT_ID] = {[objectKeys.name] = "Added"}}
                end, 200)
                local npcMapBefore = lib.Npc.GetAllIds(true)
                local objectMapBefore = lib.Object.GetAllIds(true)
                registrar.Apply()
                return {
                    npcMapKept = npcMapBefore == lib.Npc.GetAllIds(true),
                    objectMapSwapped = objectMapBefore ~= lib.Object.GetAllIds(true),
                }
            end)
            assert.are_same({npcMapKept = true, objectMapSwapped = true}, seen)
        end)
    end)

    describe("Corrections.Set", function()
        it("publishes a data slot immediately and composes it over base data", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.gelvas
                local changed = lib.Corrections.Set(owner, "Npc", "DarkmoonFaire", {[id] = {[npcKeys.zoneID] = 12}})
                return {
                    changed = changed,
                    zoneID = lib.Npc.Get(id, "zoneID"),
                    raw = lib.Npc.GetRaw(id, "zoneID"),
                    provenance = lib.Corrections.GetProvenance("Npc", id, "zoneID"),
                    owners = OwnersOf(lib, owner),
                }
            end)
            assert.is_true(seen.changed)
            assert.are_same(215, seen.raw)
        end)

        it("replaces a slot in place and removes it with nil", function()
            Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.gelvas
                local registrar = lib.GetRegistrar(owner)
                registrar.Set("Npc", "DarkmoonFaire", {[id] = {[npcKeys.zoneID] = 12}})
                registrar.Set("Npc", "DarkmoonFaire", {[id] = {[npcKeys.zoneID] = 1}})
                local replaced = lib.Npc.Get(id, "zoneID")
                local removed = registrar.Set("Npc", "DarkmoonFaire", nil)
                return {
                    replaced = replaced,
                    removed = removed,
                    restored = lib.Npc.Get(id, "zoneID"),
                    removedAgain = registrar.Set("Npc", "DarkmoonFaire", nil),
                    emptyRowsKeepSlot = registrar.Set("Npc", "DarkmoonFaire", {}),
                }
            end)
        end)

        for _, fieldIndex in ipairs({999, 1.5}) do
            it("rejects invalid field key " .. fieldIndex .. " without replacing the stored slot", function()
                local seen = Conform(function(lib, owner)
                    local npcKeys = lib.Meta.NpcMeta.npcKeys
                    local id = FIXTURE.Npc.gelvas
                    local registrar = lib.GetRegistrar(owner)
                    registrar.Set("Npc", "DarkmoonFaire", {[id] = {[npcKeys.zoneID] = 12}})
                    local mapBefore = lib.Npc.GetAllIds(true)
                    local ok, message = pcall(registrar.Set, "Npc", "DarkmoonFaire", {[id] = {[fieldIndex] = "invalid"}})
                    assert.is_false(ok)
                    assert.matches("unknown field key", message)
                    local seen = {
                        zoneID = lib.Npc.zoneID(id),
                        mapKept = mapBefore == lib.Npc.GetAllIds(true),
                    }
                    registrar.Apply()
                    seen.afterApply = lib.Npc.zoneID(id)
                    return seen
                end)
                assert.are_same({zoneID = 12, mapKept = true, afterApply = 12}, seen)
            end)
        end

        it("restores the last successful rows after rejecting an in-place mutation", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.gelvas
                local registrar = lib.GetRegistrar(owner)
                local rows = {[id] = {[npcKeys.zoneID] = 12}}
                registrar.Set("Npc", "DarkmoonFaire", rows)
                rows[id][999] = "invalid"
                local ok, message = pcall(registrar.Set, "Npc", "DarkmoonFaire", rows)
                assert.is_false(ok)
                assert.matches("unknown field key", message)

                rows[id][npcKeys.zoneID] = 99
                registrar.Apply()
                return {zoneID = lib.Npc.zoneID(id)}
            end)
            assert.are_same({zoneID = 12}, seen)
        end)

        it("republishes only the written datatype", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local objectKeys = lib.Meta.ObjectMeta.objectKeys
                lib.Corrections.Set(owner, "Npc", "DarkmoonFaire", {[FIXTURE.Npc.gelvas] = {[npcKeys.zoneID] = 12}})
                local npcMapBefore = lib.Npc.GetAllIds(true)
                local objectMapBefore = lib.Object.GetAllIds(true)
                lib.Corrections.Set(owner, "Object", "AddedObject", {[ABSENT_ID] = {[objectKeys.name] = "Added"}})
                return {
                    npcMapKept = npcMapBefore == lib.Npc.GetAllIds(true),
                    objectMapSwapped = objectMapBefore ~= lib.Object.GetAllIds(true),
                }
            end)
            assert.are_same({npcMapKept = true, objectMapSwapped = true}, seen)
        end)

        it("refuses a data write into a function-shaped correction name", function()
            local seen = Conform(function(lib, owner)
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function() return {} end)
                return {refused = not pcall(registrar.Set, "Npc", "DarkmoonFaire", {})}
            end)
            assert.is_true(seen.refused)
        end)

        it("fixes owner precedence at the first write", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.gelvas
                lib.Corrections.Set(owner, "Npc", "slotA", {[id] = {[npcKeys.zoneID] = 12}})
                lib.Corrections.Set(owner .. "ThirdParty", "Npc", "slotB", {[id] = {[npcKeys.zoneID] = 99}})
                lib.Corrections.Set(owner, "Npc", "slotA", {[id] = {[npcKeys.zoneID] = 300}})
                return {zoneID = lib.Npc.Get(id, "zoneID"), owners = OwnersOf(lib, owner)}
            end)
            assert.are_same(99, seen.zoneID)
        end)
    end)

    describe("translation slots", function()
        it("distinguishes entity provenance from translated provenance and retains nontranslated fields", function()
            local seen = Conform(function(lib, owner)
                local npcKeys = lib.Meta.NpcMeta.npcKeys
                local id = FIXTURE.Npc.forestSpider
                local entityOwner = owner .. "EntityOwner"
                local translationOwner = owner .. "TranslationOwner"
                lib.Corrections.Set(entityOwner, "Npc", "normal", {
                    [id] = {[npcKeys.name] = "Corrected", [npcKeys.zoneID] = 99},
                })
                lib.l10n.SetCorrection(translationOwner, "ukUA", "Npc", "names", {
                    [id] = {[npcKeys.name] = "Translated"},
                })
                lib.l10n.SetLocale("ukUA")
                return {
                    name = lib.Npc.Get(id, "name"),
                    entityOwner = lib.Corrections.GetProvenance("Npc", id, "name") == entityOwner,
                    translationOwner = lib.GetProvenance("Npc", id, "name") == translationOwner,
                    zoneID = lib.Npc.Get(id, "zoneID"),
                    entityZoneOwner = lib.Corrections.GetProvenance("Npc", id, "zoneID") == entityOwner,
                    composedZoneOwner = lib.GetProvenance("Npc", id, "zoneID") == entityOwner,
                }
            end)
            assert.are_same({
                name = "Translated", entityOwner = true, translationOwner = true,
                zoneID = 99, entityZoneOwner = true, composedZoneOwner = true,
            }, seen)
        end)

        for _, locale in ipairs({"deDE", "ukUA"}) do
            it("snapshots and withdraws all entity translations in " .. locale, function()
                local seen = Conform(function(lib, owner)
                    local observations = {}
                    for _, datatype in ipairs({"Item", "Quest", "Npc", "Object"}) do
                        local ids = {Item = 5518, Quest = 2, Npc = 30, Object = 31}
                        local id = ids[datatype]
                        local key = lib.Meta[datatype .. "Meta"][datatype:sub(1, 1):lower() .. datatype:sub(2) .. "Keys"].name
                        lib.Corrections.Set(owner, datatype, "normal", {[id] = {[key] = "Corrected"}})
                        local rows = {[id] = {[key] = "Translated"}}
                        lib.l10n.SetCorrection(owner, locale, datatype, "names", rows)
                        rows[id][key] = "Mutated"
                        local inactive = lib[datatype].Get(id, "name")
                        lib.l10n.SetLocale(locale)
                        observations[datatype] = {
                            inactive = inactive,
                            active = lib[datatype].Get(id, "name"),
                            provenance = lib.GetProvenance(datatype, id, "name"),
                        }
                        lib.l10n.SetCorrection(owner, locale, datatype, "names", nil)
                        observations[datatype].withdrawn = lib[datatype].Get(id, "name")
                        lib.l10n.SetLocale("enUS")
                    end
                    return observations
                end)
                assert.are_same("Translated", seen.Item.active)
                assert.are_same("Corrected", seen.Item.inactive)
                assert.are_same("Corrected", seen.Item.withdrawn)
            end)
        end
    end)

    -- Source mode ships no translations, so these cases cover the locale plumbing, not the translated text.
    describe("l10n.SetLocale", function()
        it("exposes the current locale and keeps reads working across a change", function()
            local seen = Conform(function(lib)
                lib.l10n.SetLocale("deDE")
                local duringGerman = lib.l10n.currentLocale
                local readsDuringGerman = lib.Npc.Get(FIXTURE.Npc.forestSpider, "zoneID")
                lib.l10n.SetLocale("enUS")
                return {
                    duringGerman = duringGerman,
                    readsDuringGerman = readsDuringGerman,
                    after = lib.l10n.currentLocale,
                    name = lib.Npc.Get(FIXTURE.Npc.forestSpider, "name"),
                }
            end)
            assert.are_same("deDE", seen.duringGerman)
        end)
    end)

    describe("Object name index", function()
        it("provides the asynchronous Object name index required by login", function()
            -- Check the real checkout directly; a method present only in the mock must not pass CI.
            assert.is_table(provider.Object)
            assert.is_function(provider.Object.BuildNameIndexAsync,
                "QuestieDB master must provide Object.BuildNameIndexAsync for login initialization.")
        end)

        it("returns ascending IDs sharing the current name, or nil when no Object has it", function()
            local seen = Conform(function(lib)
                return {
                    batteredChest = lib.Object.IdsByName("Battered Chest"),
                    oldLionStatue = lib.Object.IdsByName("Old Lion Statue"),
                    unknown = lib.Object.IdsByName("No Such Name"),
                    nonString = lib.Object.IdsByName(nil),
                }
            end)
            assert.is_true(#seen.batteredChest >= 2)
            assert.is_true(IsAscending(seen.batteredChest))
        end)

        it("answers the same after an explicit BuildNameIndex", function()
            local seen = Conform(function(lib)
                lib.Object.BuildNameIndex()
                return {
                    silverleaf = lib.Object.IdsByName("Silverleaf"),
                    sharedList = lib.Object.IdsByName("Silverleaf") == lib.Object.IdsByName("Silverleaf"),
                }
            end)
            assert.are_same({1617, 3725}, seen.silverleaf)
        end)

        it("follows a Correction rename after the next apply", function()
            local seen = Conform(function(lib, owner)
                local objectKeys = lib.Meta.ObjectMeta.objectKeys
                lib.Object.BuildNameIndex()
                local registrar = lib.GetRegistrar(owner)
                registrar.RegisterRuntimeCorrection("Object", "ExternalLocaleObject", function()
                    return {[FIXTURE.Object.oldLionStatue] = {[objectKeys.name] = "Alte Löwenstatue"}}
                end, 503)
                registrar.Apply()
                return {
                    oldName = lib.Object.IdsByName("Old Lion Statue"),
                    newName = lib.Object.IdsByName("Alte Löwenstatue"),
                }
            end)
            assert.are_same({FIXTURE.Object.oldLionStatue}, seen.newName)
        end)

        it("keeps answering after a locale change", function()
            Conform(function(lib)
                lib.Object.BuildNameIndex()
                lib.l10n.SetLocale("deDE")
                -- Looked up by the composed name so the case holds whether or not a translation ships.
                local duringGerman = lib.Object.IdsByName(lib.Object.Get(FIXTURE.Object.oldLionStatue, "name"))
                lib.l10n.SetLocale("enUS")
                return {duringGerman = duringGerman, after = lib.Object.IdsByName("Old Lion Statue")}
            end)
        end)
    end)
end)

-- The cases below load Questie's own files against QuestieLibrary. Both of its answers are covered: the one the
-- real provider gives, and the fallback, which a provider of contract 6 or later only takes when it is broken.
describe("QuestieLibrary on the real provider", function()
    local provider, getLibQuestieDB

    setup(function()
        provider, getLibQuestieDB = LoadProvider()
    end)

    it("is GetLibQuestieDB's answer when the provider supports Questie's contract, else the raw library", function()
        local required = RequiredContract()
        local library, source = QuestieLibrary(provider, getLibQuestieDB)

        if provider.contractVersion >= GET_LIB_QUESTIEDB_CONTRACT
            and required >= provider.minSupportedContract and required <= provider.contractVersion then
            assert.are_same("GetLibQuestieDB", source)
            assert.are_equal(getLibQuestieDB(required, "Questie"), library)
        else
            assert.are_same("raw", source)
            assert.are_equal(provider, library)
        end
    end)

    it("falls back to the raw library from a provider without GetLibQuestieDB", function()
        local library, source = QuestieLibrary(provider, nil)

        assert.are_same("raw", source)
        assert.are_equal(provider, library)
    end)

    it("falls back to the raw library when GetLibQuestieDB refuses Questie's contract", function()
        local library, source = QuestieLibrary(provider, function() return nil, "QuestieDB contract mismatch." end)

        assert.are_same("raw", source)
        assert.are_equal(provider, library)
    end)
end)

describe("Quest protection on the real provider", function()
    local savedLoader

    before_each(function()
        savedLoader = QuestieLoader
        dofile("Modules/Libs/QuestieLoader.lua")
    end)

    after_each(function()
        _G.QuestieLoader = savedLoader
    end)

    it("preserves both MoP variant models through correction writes and withdrawal", function()
        local provider = QuestieLibrary(LoadProvider("MoP"))
        QuestieLoader:ProvideModule("LibQuestieDB", provider)
        QuestieLoader:ImportModule("SupportValidation").ValidateFactionTemplates = function() return true end
        local player = QuestieLoader:ImportModule("QuestiePlayer")
        player.HasRequiredRace, player.HasRequiredClass = function() return true end, function() return true end
        player.GetPlayerLevel = function() return 90 end

        dofile("Modules/Libs/QuestieLib.lua")
        dofile("Modules/Quest/ActiveQuests.lua")
        dofile("Modules/Quest/DailyQuests/DailyQuests.lua")
        dofile("Database/Corrections/QuestieCorrections.lua")
        dofile("Database/QuestieDB.lua")
        dofile("Modules/Quest/BreadcrumbQuests.lua")
        local db = QuestieLoader:ImportModule("QuestieDB")
        local corrections = QuestieLoader:ImportModule("QuestieCorrections")
        local protection = QuestieLoader:ImportModule("BreadcrumbQuests")
        db.private.InitializeQuestTagInfoCorrections = function() end
        db.Initialize(protection.RefreshLinkIndexes)

        local selector, original, alternate, followup = 25951, 29611, 29612, 31853
        local providerExclusions = db.QueryQuestSingle(original, "exclusiveTo")
        local providerExpiry = db.QueryQuestSingle(original, "availableUntilCompleted")
        local providerRewardLocks = providerExpiry == selector and {[original] = true} or nil
        assert.are.same({selector}, db.QueryQuestSingle(alternate, "preQuestSingle"))
        assert.are.same({original, alternate}, db.QueryQuestSingle(followup, "preQuestSingle"))
        local before = {active = {[selector] = true}, completed = {[25860] = true}}
        assert.are.same({}, protection.GetOneWayLockedQuestIds(selector, nil, before))

        local state = {active = {}, completed = {[selector] = true}}
        assert.is_false(protection.CanProtectNow(original, state))
        assert.is_true(protection.CanProtectNow(alternate, state))
        assert.are.same(providerRewardLocks, protection.GetRewardLocks(selector))
        if providerRewardLocks then
            assert.is_true(protection.IsReplacedAtTurnIn(selector, original, before))
        end

        -- Exercise both representations regardless of which one QuestieDB ships.
        corrections.SetCorrection("Quest", "ProtectionConformance", {
            [original] = {
                [db.questKeys.exclusiveTo] = {selector, alternate},
                [db.questKeys.availableUntilCompleted] = 0,
            },
        })
        assert.are.same({selector, alternate}, db.QueryQuestSingle(original, "exclusiveTo"))
        assert.are.same({}, protection.GetOneWayLockedQuestIds(selector, nil, before))
        assert.is_nil(protection.GetRewardLocks(selector))
        assert.is_false(protection.CanProtectNow(original, state))
        assert.is_true(protection.CanProtectNow(alternate, state))

        corrections.SetCorrection("Quest", "ProtectionConformance", {
            [original] = {
                [db.questKeys.exclusiveTo] = {alternate},
                [db.questKeys.availableUntilCompleted] = selector,
            },
        })
        assert.are.same({alternate}, db.QueryQuestSingle(original, "exclusiveTo"))
        assert.are.same({[original] = true}, protection.GetRewardLocks(selector))
        assert.is_true(protection.CanProtectNow(original, before))
        assert.is_false(protection.CanProtectNow(alternate, before))
        assert.is_true(protection.IsReplacedAtTurnIn(selector, original, before))
        assert.is_false(protection.CanProtectNow(original, state))
        assert.is_true(protection.CanProtectNow(alternate, state))

        corrections.SetCorrection("Quest", "ProtectionConformance", nil)
        assert.are.same(providerExclusions, db.QueryQuestSingle(original, "exclusiveTo"))
        assert.are.equal(providerExpiry, db.QueryQuestSingle(original, "availableUntilCompleted"))
        assert.are.same(providerRewardLocks, protection.GetRewardLocks(selector))
    end)
end)

-- These integration cases use only the real provider, not the mock-conformance setup above.
describe("Forever race encoding across provider and consumer", function()
    local foreverProvider, QuestiePlayer, QuestieDB, QuestieLib
    local savedGlobals, savedFlags
    local globals = {"LibQuestieDB", "UnitRace", "UnitClass", "UnitLevel", "UnitFactionGroup"}
    local flags = {"IsForever", "IsTBC", "IsWotlk", "IsCata", "IsMoP"}

    setup(function()
        foreverProvider = QuestieLibrary(LoadProvider("Forever"))
    end)

    before_each(function()
        savedGlobals, savedFlags = {}, {}
        for _, name in ipairs(globals) do
            savedGlobals[name] = _G[name]
        end
        for _, name in ipairs(flags) do
            savedFlags[name] = Questie[name]
            Questie[name] = false
        end
        Questie.IsForever = true
        _G.LibQuestieDB = foreverProvider
        QuestieLoader:ProvideModule("LibQuestieDB", foreverProvider)
        _G.UnitRace = function() return "High Order Skyborne", "Skyborne", 95 end
        _G.UnitFactionGroup = function() return "Alliance" end
        _G.UnitClass = function() return "Mage", "MAGE", 8 end
        _G.UnitLevel = function() return 1 end

        dofile("Database/QuestieDB.lua")
        dofile("Localization/l10n.lua")
        QuestieLoader:ImportModule("l10n").GetUILocale = function() return "enUS" end
        dofile("Modules/Libs/QuestieLib.lua")
        dofile("Modules/QuestiePlayer.lua")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        QuestiePlayer:Initialize()
    end)

    after_each(function()
        for _, name in ipairs(globals) do
            _G[name] = savedGlobals[name]
        end
        for _, name in ipairs(flags) do
            Questie[name] = savedFlags[name]
        end
    end)

    it("uses the provided library for untracked reputation on a Skyborne Alliance character", function()
        _G.LibQuestieDB = nil
        dofile("Modules/QuestieReputation.lua")
        local reputation = QuestieLoader:ImportModule("QuestieReputation")
        local STORMWIND = 72

        -- Skyborne Alliance starts at 3100. Minimum reputation is inclusive and maximum is exclusive.
        assert.is_true(reputation.HasReputation({STORMWIND, 3100}, {STORMWIND, 3101}))
        assert.is_false(reputation.HasReputation(nil, {STORMWIND, 3100}))
    end)

    it("uses the same Alliance encoding for player identity, converted quests and faction display", function()
        local allianceMask = QuestieDB.QueryQuestSingle(7162, "requiredRaces")
        local hordeMask = QuestieDB.QueryQuestSingle(2, "requiredRaces")

        assert.are_same(4294967373, allianceMask)
        assert.are_same(8589934770, hordeMask)
        assert.are_same(QuestieDB.raceKeys.SKYBORNE_ALLIANCE, foreverProvider.Enum.raceMaskById[95])
        assert.are_same(QuestieDB.raceKeys.ALL_ALLIANCE, allianceMask)
        assert.are_same(foreverProvider.Enum.factionRaceMasks.Alliance, allianceMask)
        assert.is_true(QuestiePlayer.HasRequiredRace(allianceMask))
        assert.is_false(QuestiePlayer.HasRequiredRace(hordeMask))
        assert.are_same("|cFF1E90FFAlliance|r", QuestieLib:GetRaceString(allianceMask))
    end)

    it("uses the same Horde encoding for player identity, converted quests and faction display", function()
        _G.UnitRace = function() return "Windshaper Skyborne", "Skyborne", 96 end
        _G.UnitFactionGroup = function() return "Horde" end
        QuestiePlayer:Initialize()
        local allianceMask = QuestieDB.QueryQuestSingle(7162, "requiredRaces")
        local hordeMask = QuestieDB.QueryQuestSingle(2, "requiredRaces")

        assert.are_same(QuestieDB.raceKeys.SKYBORNE_HORDE, foreverProvider.Enum.raceMaskById[96])
        assert.are_same(QuestieDB.raceKeys.ALL_HORDE, hordeMask)
        assert.are_same(foreverProvider.Enum.factionRaceMasks.Horde, hordeMask)
        assert.is_true(QuestiePlayer.HasRequiredRace(hordeMask))
        assert.is_false(QuestiePlayer.HasRequiredRace(allianceMask))
        assert.are_same("|cFFDA4450Horde|r", QuestieLib:GetRaceString(hordeMask))
    end)

    it("preserves a Skyborne-only restriction through composed reads without allowing Humans", function()
        local mask = QuestieDB.QueryQuestSingle(94007, "requiredRaces")

        local skyborneBits = QuestieDB.raceKeys.SKYBORNE_ALLIANCE + QuestieDB.raceKeys.SKYBORNE_HORDE
        assert.are_same(skyborneBits, math.floor(mask / 2 ^ 32) * 2 ^ 32)
        assert.are_same(0, mask % 2)
        assert.is_true(QuestiePlayer.HasRequiredRace(mask))
        assert.matches("High Order Skyborne", QuestieLib:GetRaceString(mask), 1, true)
        assert.matches("Windshaper Skyborne", QuestieLib:GetRaceString(mask), 1, true)

        _G.UnitRace = function() return "Human", "Human", 1 end
        QuestiePlayer:Initialize()
        assert.is_false(QuestiePlayer.HasRequiredRace(mask))
    end)
end)

-- Only the real provider has load dependencies between entity types: its requiredRaces pass makes
-- a Quest load also load Npc, which the mock's independent ID maps cannot show.
describe("PreloadEntityData on the real provider", function()
    local savedProvider

    before_each(function()
        savedProvider = _G.LibQuestieDB
    end)

    after_each(function()
        _G.LibQuestieDB = savedProvider
    end)

    it("loads exactly one entity type per resume in Source mode", function()
        local provider = QuestieLibrary(LoadProvider())
        _G.LibQuestieDB = provider
        QuestieLoader:ProvideModule("LibQuestieDB", provider)
        dofile("Database/QuestieDB.lua")
        local QuestieDB = QuestieLoader:ImportModule("QuestieDB")

        local loadedTypesAfterResume = {}
        local preload = coroutine.create(QuestieDB.PreloadEntityData)
        repeat
            assert.is_true(coroutine.resume(preload))
            local loadedTypes = 0
            for _ in pairs(provider.read.source.entities) do
                loadedTypes = loadedTypes + 1
            end
            table.insert(loadedTypesAfterResume, loadedTypes)
        until coroutine.status(preload) == "dead"

        assert.are_same({1, 2, 3, 4, 4}, loadedTypesAfterResume)
    end)
end)

-- The mock has no pet food of its own, so only the real provider can show that Questie reads it by the right names.
describe("PetFood on the real provider", function()
    local WOLF, OWL = 1, 26
    local TOUGH_JERKY, SLITHERSKIN_MACKEREL, SHINY_RED_APPLE, GALESTRIDER_JERKY = 117, 787, 4536, 252022

    local originals
    local updatePet -- what PetFood queues to update the pet

    before_each(function()
        originals = {
            LibQuestieDB = _G.LibQuestieDB,
            RegisterEvent = Questie.RegisterEvent,
            Queue = QuestieLoader:ImportModule("QuestieCombatQueue").Queue,
            UnitClassBase = _G.UnitClassBase,
            UnitCreatureFamily = _G.UnitCreatureFamily,
            UnitLevel = _G.UnitLevel,
            HasPetUI = _G.HasPetUI,
            QueryItemSingle = QuestieLoader:ImportModule("QuestieDB").QueryItemSingle,
            GetPlayerLevel = QuestieLoader:ImportModule("QuestiePlayer").GetPlayerLevel,
            GetPetFoodTypes = QuestieLoader:ImportModule("QuestieCompat").GetPetFoodTypes,
            GetCurrentStablePetFoodTypes = QuestieLoader:ImportModule("QuestieCompat").GetCurrentStablePetFoodTypes,
        }
        Questie.RegisterEvent = function() end
        QuestieLoader:ImportModule("QuestieCombatQueue").Queue = function(_, callback) updatePet = callback end
        QuestieLoader:ImportModule("QuestieCompat").GetPetFoodTypes = function() return {} end
        QuestieLoader:ImportModule("QuestieCompat").GetCurrentStablePetFoodTypes = function() end
        _G.UnitClassBase = function() return "HUNTER", 3 end
        _G.UnitLevel = function() return 10 end
        _G.HasPetUI = function() return true, true end
        QuestieLoader:ImportModule("QuestiePlayer").GetPlayerLevel = function() return 10 end
    end)

    after_each(function()
        _G.LibQuestieDB = originals.LibQuestieDB
        Questie.RegisterEvent = originals.RegisterEvent
        QuestieLoader:ImportModule("QuestieCombatQueue").Queue = originals.Queue
        _G.UnitClassBase = originals.UnitClassBase
        _G.UnitCreatureFamily = originals.UnitCreatureFamily
        _G.UnitLevel = originals.UnitLevel
        _G.HasPetUI = originals.HasPetUI
        QuestieLoader:ImportModule("QuestieDB").QueryItemSingle = originals.QueryItemSingle
        QuestieLoader:ImportModule("QuestiePlayer").GetPlayerLevel = originals.GetPlayerLevel
        QuestieLoader:ImportModule("QuestieCompat").GetPetFoodTypes = originals.GetPetFoodTypes
        QuestieLoader:ImportModule("QuestieCompat").GetCurrentStablePetFoodTypes = originals.GetCurrentStablePetFoodTypes
    end)

    ---@param expansion string
    ---@return PetFood
    local function _LoadPetFood(expansion)
        _G.LibQuestieDB = QuestieLibrary(LoadProvider(expansion))
        QuestieLoader:ProvideModule("LibQuestieDB", LibQuestieDB)
        QuestieLoader:ImportModule("QuestieDB").QueryItemSingle = _G.LibQuestieDB.Item.Get
        dofile("Modules/QuestieMenu/PetFood.lua")
        local PetFood = QuestieLoader:ImportModule("PetFood")
        if PetFood.IsNeeded() then
            PetFood.RegisterEvents(function() end)
        end
        return PetFood
    end

    ---@param PetFood PetFood
    ---@param familyId number?
    ---@return table<ItemId, true>
    local function _FoodFor(PetFood, familyId)
        _G.UnitCreatureFamily = function() return "Pet", familyId end
        updatePet()
        local food = {}
        for _, itemId in ipairs(PetFood.GetItemIds()) do
            food[itemId] = true
        end
        return food
    end

    for _, expansion in ipairs({"Classic", "TBC", "Wotlk", "Forever"}) do
        it("feeds a wolf meat on " .. expansion, function()
            local PetFood = _LoadPetFood(expansion)
            assert.is_true(PetFood.IsNeeded())

            local food = _FoodFor(PetFood, WOLF)
            assert.is_true(food[TOUGH_JERKY])
            assert.is_nil(food[SLITHERSKIN_MACKEREL])
            assert.is_nil(food[SHINY_RED_APPLE])
            assert.are_equal(expansion == "Forever", food[GALESTRIDER_JERKY] == true)
        end)
    end

    it("understands a client in another language", function()
        local PetFood = _LoadPetFood("Classic")
        QuestieLoader:ImportModule("QuestieCompat").GetPetFoodTypes = function() return {"Fisch", "Fleisch"} end

        local food = _FoodFor(PetFood, nil)
        assert.is_true(food[TOUGH_JERKY])
        assert.is_true(food[SLITHERSKIN_MACKEREL])
        assert.is_nil(food[SHINY_RED_APPLE])
    end)

    it("uses the family table of the running client", function()
        assert.is_nil(_FoodFor(_LoadPetFood("Classic"), OWL)[SLITHERSKIN_MACKEREL])
        assert.is_true(_FoodFor(_LoadPetFood("Wotlk"), OWL)[SLITHERSKIN_MACKEREL])
    end)

    for _, expansion in ipairs({"Cata", "MoP"}) do
        it("is not needed on " .. expansion, function()
            assert.is_false(_LoadPetFood(expansion).IsNeeded())
        end)
    end
end)
