dofile("setupTests.lua")

local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")
local lfs = require("lfs")

describe("QuestieDBMock", function()
    ---@type QuestieDBMock
    local mock
    local LibQuestieDB
    local questKeys, npcKeys, itemKeys, objectKeys

    before_each(function()
        mock = LoadQuestieDBMock()
        LibQuestieDB = mock.lib
        questKeys = LibQuestieDB.Meta.QuestMeta.questKeys
        npcKeys = LibQuestieDB.Meta.NpcMeta.npcKeys
        itemKeys = LibQuestieDB.Meta.ItemMeta.itemKeys
        objectKeys = LibQuestieDB.Meta.ObjectMeta.objectKeys
    end)

    describe("RequireContract", function()
        -- VersionCheckDB reads X-QuestieDB-Contract from whichever flavor TOC the client loaded, so every
        -- flavor must require the same contract, and the mock must provide it. build.test.py checks that the
        -- TOCs agree in CI; this checks it while developing.
        it("accepts the contract every flavor TOC requires", function()
            local contracts = {}
            for file in lfs.dir(".") do
                if file:match("^Questie_.+%.toc$") then
                    local handle = assert(io.open(file, "r"))
                    local toc = "\n" .. handle:read("*a")
                    handle:close()
                    contracts[file] = toc:match("\n##%s*X%-QuestieDB%-Contract:%s*(%d+)") or "missing"
                end
            end

            local required = contracts["Questie_Vanilla.toc"]
            assert.is_truthy(tonumber(required), "Questie_Vanilla.toc requires no X-QuestieDB-Contract")
            local expected = {}
            for file in pairs(contracts) do
                expected[file] = required
            end
            assert.are_same(expected, contracts)
            assert.is_true((LibQuestieDB.RequireContract(tonumber(required))))
        end)

        it("accepts Contract Version 6 and retains older consumer support", function()
            local ok, message = LibQuestieDB.RequireContract(6)

            assert.is_true(ok)
            assert.is_nil(message)
            for contract = 1, 5 do
                assert.is_true((LibQuestieDB.RequireContract(contract)))
            end
            assert.is_false((LibQuestieDB.RequireContract(7)))
        end)

        it("hands out the library through GetLibQuestieDB like the provider", function()
            assert.are_equal(LibQuestieDB, GetLibQuestieDB(6, "Questie"))
            assert.are_same({nil, select(2, LibQuestieDB.RequireContract(7))}, {GetLibQuestieDB(7, "Questie")})
            assert.has_error(function() GetLibQuestieDB(6) end,
                "GetLibQuestieDB: pass your addon's name, the first value of `...` in your files, as the second argument")
        end)

        it("rejects a consumer version below the provider floor with a specific message", function()
            mock.minSupportedContract = 2
            mock.contractVersion = 2

            local ok, message = LibQuestieDB.RequireContract(1)

            assert.is_false(ok)
            assert.are_same(
                "QuestieDB contract mismatch: this consumer needs version 1, the installed QuestieDB provides 2 " ..
                "(supporting consumers back to 2). Update whichever is older.",
                message)
        end)

        it("rejects a non-numeric version", function()
            assert.is_false((LibQuestieDB.RequireContract("1")))
        end)

        it("rejects a fractional version inside the supported range", function()
            assert.is_false((LibQuestieDB.RequireContract(1.5)))
        end)
    end)

    describe("entity reads", function()
        before_each(function()
            mock.SetBaseRow("Npc", 30, {
                [npcKeys.name] = "Forest Spider",
                [npcKeys.spawns] = {[12] = {{36.43, 55.89}}},
                [npcKeys.zoneID] = 12,
            })
        end)

        it("reads one field by name, by index, and through the named getter", function()
            assert.are_same("Forest Spider", LibQuestieDB.Npc.Get(30, "name"))
            assert.are_same("Forest Spider", LibQuestieDB.Npc.Get(30, npcKeys.name))
            assert.are_same("Forest Spider", LibQuestieDB.Npc.name(30))
            assert.are_same(12, LibQuestieDB.Npc.zoneID(30))
        end)

        it("returns nil for every field of an unknown entity, whose provenance is still the provider", function()
            assert.is_nil(LibQuestieDB.Npc.Get(31, "name"))
            assert.is_nil(LibQuestieDB.Npc.GetAll(31, {"name", "zoneID"}))
            assert.is_false(LibQuestieDB.Npc.Exists(31))
            assert.is_nil(LibQuestieDB.Npc.Get(nil, "name"))
            assert.are_same("QuestieDB", LibQuestieDB.Corrections.GetProvenance("Npc", 31, "name"))
        end)

        it("packs bulk reads with n so nil slots survive unpack", function()
            local values = LibQuestieDB.Npc.GetAll(30, {"name", "subName", "zoneID"})

            assert.are_same({"Forest Spider", nil, 12, n = 3}, values)
            local name, subName, zoneID = unpack(values, 1, values.n)
            assert.are_same("Forest Spider", name)
            assert.is_nil(subName)
            assert.are_same(12, zoneID)
        end)

        it("enumerates composed IDs ascending as a list and as a map", function()
            mock.SetBaseRow("Npc", 7, {[npcKeys.name] = "Kobold Vermin"})

            assert.are_same({7, 30}, LibQuestieDB.Npc.GetAllIds())
            assert.are_same({[7] = true, [30] = true}, LibQuestieDB.Npc.GetAllIds(true))
            assert.is_true(LibQuestieDB.Npc.Exists(7))
        end)

        it("returns a fresh copy of a table value on every read", function()
            local spawns = LibQuestieDB.Npc.Get(30, "spawns")
            spawns[12] = nil

            assert.are_same({[12] = {{36.43, 55.89}}}, LibQuestieDB.Npc.Get(30, "spawns"))
            assert.are_not_equal(LibQuestieDB.Npc.Get(30, "spawns"), LibQuestieDB.Npc.Get(30, "spawns"))
            assert.are_not_equal(LibQuestieDB.Npc.GetRaw(30, "spawns"), LibQuestieDB.Npc.GetRaw(30, "spawns"))
        end)

        it("reads 0 for a number field an existing entity does not store, and nil for a string field", function()
            assert.are_same(0, LibQuestieDB.Npc.Get(30, "rank"))
            assert.are_same(0, LibQuestieDB.Npc.npcFlags(30))
            assert.is_nil(LibQuestieDB.Npc.Get(30, "subName"))
            assert.is_nil(LibQuestieDB.Npc.Get(31, "rank"))
            assert.are_same({0, nil, n = 2}, LibQuestieDB.Npc.GetAll(30, {"rank", "subName"}))
        end)

        it("reads the never-nil Quest structures as empty tables for an existing Quest", function()
            mock.SetBaseRow("Quest", 2, {[questKeys.name] = "Sharptalon's Claw"})

            assert.are_same({}, LibQuestieDB.Quest.Get(2, "startedBy"))
            assert.are_same({}, LibQuestieDB.Quest.Get(2, "finishedBy"))
            assert.are_same({}, LibQuestieDB.Quest.Get(2, "objectives"))
            assert.is_nil(LibQuestieDB.Quest.Get(2, "preQuestSingle"))
            assert.is_nil(LibQuestieDB.Quest.Get(3, "startedBy"))
        end)

        it("fails fast on an unknown field name instead of returning nil", function()
            assert.has_error(function()
                LibQuestieDB.Npc.Get(30, "healthPool")
            end, "QuestieDBMock: unknown Npc field \"healthPool\"")
        end)
    end)

    describe("schema", function()
        it("binds the provider Database Key Enums onto QuestieDB, as QuestieDB.lua does at Addon Load", function()
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")

            assert.are_equal(questKeys, QuestieDB.questKeys)
            assert.are_equal(npcKeys, QuestieDB.npcKeys)
            assert.are_equal(itemKeys, QuestieDB.itemKeys)
            assert.are_equal(objectKeys, QuestieDB.objectKeys)
        end)
    end)

    describe("Correction registrar", function()
        local registrar
        local darkmoonRows

        before_each(function()
            mock.SetBaseRow("Npc", 14828, {
                [npcKeys.name] = "Gelvas Grimegate",
                [npcKeys.spawns] = {[1] = {{10, 10}}},
                [npcKeys.zoneID] = 1,
            })
            mock.SetBaseRow("Object", 1617, {
                [objectKeys.name] = "Silverleaf",
                [objectKeys.spawns] = {[1] = {{20, 20}}},
            })
            darkmoonRows = {}
            registrar = LibQuestieDB.GetRegistrar("Questie")
            registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function() return darkmoonRows end, 100)
        end)

        it("keeps registrations append-only, so registering one name twice yields two entries", function()
            registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function() return {} end, 100)

            assert.are_same(2, #mock.registrations.Questie)
        end)

        it("invokes every provider again on each apply", function()
            local providerCalls = 0
            registrar.RegisterRuntimeCorrection("Object", "GatheringNodeDisplayPolicy", function()
                providerCalls = providerCalls + 1
                return {}
            end, 200)

            registrar.Apply()
            registrar.Apply()

            assert.are_same(2, providerCalls)
            assert.are_same(2, mock.applyCount.Questie)
        end)

        it("composes the corrected field over base data and leaves GetRaw untouched", function()
            darkmoonRows[14828] = {[npcKeys.spawns] = {[12] = {{37.24, 37.67}}}, [npcKeys.zoneID] = 12}

            registrar.Apply()

            assert.are_same({[12] = {{37.24, 37.67}}}, LibQuestieDB.Npc.Get(14828, "spawns"))
            assert.are_same(12, LibQuestieDB.Npc.Get(14828, "zoneID"))
            assert.are_same("Gelvas Grimegate", LibQuestieDB.Npc.Get(14828, "name"))
            assert.are_same({[1] = {{10, 10}}}, LibQuestieDB.Npc.GetRaw(14828, "spawns"))
        end)

        it("rebuilds the owner layer on reapply instead of accumulating", function()
            darkmoonRows[14828] = {[npcKeys.zoneID] = 12}
            registrar.Apply()

            darkmoonRows = {[14829] = {[npcKeys.name] = "Yebb Neblegear"}}
            registrar.Apply()

            assert.are_same(1, LibQuestieDB.Npc.Get(14828, "zoneID"))
            assert.are_same("Yebb Neblegear", LibQuestieDB.Npc.Get(14829, "name"))
        end)

        it("withdraws every earlier row when a provider returns an empty top-level table", function()
            darkmoonRows[14828] = {[npcKeys.zoneID] = 12}
            registrar.Apply()

            darkmoonRows = {}
            registrar.Apply()

            assert.are_same(1, LibQuestieDB.Npc.Get(14828, "zoneID"))
            assert.are_same("QuestieDB", LibQuestieDB.Corrections.GetProvenance("Npc", 14828, "zoneID"))
        end)

        it("clears a field with {} while GetRaw still returns base data", function()
            registrar.RegisterRuntimeCorrection("Object", "GatheringNodeDisplayPolicy", function()
                return {[1617] = {[objectKeys.spawns] = {}}}
            end, 200)

            registrar.Apply()

            assert.is_nil(LibQuestieDB.Object.Get(1617, "spawns"))
            assert.are_same("Silverleaf", LibQuestieDB.Object.Get(1617, "name"))
            assert.are_same({[1] = {{20, 20}}}, LibQuestieDB.Object.GetRaw(1617, "spawns"))
            assert.are_same("Questie", LibQuestieDB.Corrections.GetProvenance("Object", 1617, "spawns"))
        end)

        it("creates an entity absent from base data and removes it again on withdrawal", function()
            local repairedItems = {[999] = {[itemKeys.name] = "Repaired Item"}}
            registrar.RegisterRuntimeCorrection("Item", "RuntimeItemRepair", function() return repairedItems end, 400)

            registrar.Apply()

            assert.is_true(LibQuestieDB.Item.Exists(999))
            assert.are_same("Repaired Item", LibQuestieDB.Item.Get(999, "name"))
            assert.is_true(LibQuestieDB.Item.GetAllIds(true)[999])
            assert.are_same({999}, LibQuestieDB.Item.GetAllIds())
            assert.is_nil(LibQuestieDB.Item.GetRaw(999, "name"))
            assert.are_same("Questie", LibQuestieDB.Corrections.GetProvenance("Item", 999, "name"))

            repairedItems = {}
            registrar.Apply()

            assert.is_false(LibQuestieDB.Item.Exists(999))
            assert.is_nil(LibQuestieDB.Item.GetAllIds(true)[999])
        end)

        it("does not invent an entity from an empty row", function()
            darkmoonRows[14830] = {}
            local beforeApply = LibQuestieDB.Npc.GetAllIds(true)

            registrar.Apply()

            assert.is_false(LibQuestieDB.Npc.Exists(14830))
            assert.are_equal(beforeApply, LibQuestieDB.Npc.GetAllIds(true))
        end)

        for _, fieldIndex in ipairs({999, 1.5}) do
            it("rejects invalid field key " .. fieldIndex .. " on apply without publishing", function()
                darkmoonRows[14830] = {[fieldIndex] = "invalid"}

                assert.has_error(registrar.Apply,
                    "QuestieDBMock: unknown field key " .. fieldIndex .. " for Npc correction")

                assert.is_false(LibQuestieDB.Npc.Exists(14830))
                assert.are_same(0, mock.publishCounts.Npc)
            end)
        end

        it("keeps the ID map identity while an apply adds no entity, and swaps it when one is added", function()
            local beforeApply = LibQuestieDB.Npc.GetAllIds(true)
            assert.are_equal(beforeApply, LibQuestieDB.Npc.GetAllIds(true))

            darkmoonRows[14828] = {[npcKeys.zoneID] = 12}
            registrar.Apply()
            assert.are_equal(beforeApply, LibQuestieDB.Npc.GetAllIds(true))

            darkmoonRows[14829] = {[npcKeys.name] = "Yebb Neblegear"}
            registrar.Apply()
            local afterAdd = LibQuestieDB.Npc.GetAllIds(true)
            assert.are_not_equal(beforeApply, afterAdd)
            assert.are_same({[14828] = true, [14829] = true}, afterAdd)

            darkmoonRows[14829] = nil
            registrar.Apply()
            assert.are_equal(beforeApply, LibQuestieDB.Npc.GetAllIds(true))
        end)

        it("lets the later loadOrder win within one owner", function()
            registrar.RegisterRuntimeCorrection("Npc", "ExternalLocaleNpc", function()
                return {[14828] = {[npcKeys.name] = "Gelvas Grimegate (external)"}}
            end, 502)
            darkmoonRows[14828] = {[npcKeys.name] = "Darkmoon name"}

            registrar.Apply()

            assert.are_same("Gelvas Grimegate (external)", LibQuestieDB.Npc.Get(14828, "name"))
        end)

        it("fixes owner precedence at first apply and lists owners in that order", function()
            darkmoonRows[14828] = {[npcKeys.zoneID] = 12}
            registrar.Apply()
            local thirdParty = LibQuestieDB.GetRegistrar("ThirdParty")
            thirdParty.RegisterRuntimeCorrection("Npc", "override", function()
                return {[14828] = {[npcKeys.zoneID] = 99}}
            end, 1)
            thirdParty.Apply()

            -- Refreshing the earlier owner must not hoist it above the later one.
            registrar.Apply()

            assert.are_same(99, LibQuestieDB.Npc.Get(14828, "zoneID"))
            assert.are_same("ThirdParty", LibQuestieDB.GetProvenance("Npc", 14828, "zoneID"))
            assert.are_same({"QuestieDB", "Questie", "ThirdParty"}, LibQuestieDB.GetOwners())
        end)

        it("rejects datatypes outside Quest, Npc, Item, and Object", function()
            assert.has_error(function()
                registrar.RegisterRuntimeCorrection("npc", "lowercase", function() return {} end, 1)
            end, "QuestieDBMock: unknown datatype \"npc\"; use Quest, Npc, Item, or Object")
        end)

        it("republishes only the datatypes the owner has entries in", function()
            local objectMapBefore = LibQuestieDB.Object.GetAllIds(true)

            registrar.Apply()

            assert.are_equal(objectMapBefore, LibQuestieDB.Object.GetAllIds(true))
            assert.are_same(0, mock.publishCounts.Object)
            assert.are_same(1, mock.publishCounts.Npc)
        end)
    end)

    describe("Corrections.Set", function()
        before_each(function()
            mock.SetBaseRow("Npc", 14828, {
                [npcKeys.name] = "Gelvas Grimegate",
                [npcKeys.zoneID] = 1,
            })
            mock.SetBaseRow("Object", 1617, {
                [objectKeys.name] = "Silverleaf",
                [objectKeys.spawns] = {[1] = {{20, 20}}},
            })
        end)

        it("publishes a data slot immediately and composes it over base data", function()
            local changed = LibQuestieDB.Corrections.Set("Questie", "Npc", "DarkmoonFaire", {[14828] = {[npcKeys.zoneID] = 215}})

            assert.is_true(changed)
            assert.are_same(215, LibQuestieDB.Npc.Get(14828, "zoneID"))
            assert.are_same(1, LibQuestieDB.Npc.GetRaw(14828, "zoneID"))
            assert.are_same("Questie", LibQuestieDB.Corrections.GetProvenance("Npc", 14828, "zoneID"))
            assert.are_same({"QuestieDB", "Questie"}, LibQuestieDB.GetOwners())
        end)

        it("replaces a slot in place and removes it with nil", function()
            local registrar = LibQuestieDB.GetRegistrar("Questie")
            registrar.Set("Npc", "DarkmoonFaire", {[14828] = {[npcKeys.zoneID] = 215}})

            registrar.Set("Npc", "DarkmoonFaire", {[14828] = {[npcKeys.zoneID] = 12}})
            assert.are_same(12, LibQuestieDB.Npc.Get(14828, "zoneID"))

            assert.is_true(registrar.Set("Npc", "DarkmoonFaire", nil))
            assert.are_same(1, LibQuestieDB.Npc.Get(14828, "zoneID"))
            assert.is_false(registrar.Set("Npc", "DarkmoonFaire", nil))
        end)

        for _, fieldIndex in ipairs({999, 1.5}) do
            it("rejects invalid field key " .. fieldIndex .. " without replacing the stored slot", function()
                local registrar = LibQuestieDB.GetRegistrar("Questie")
                registrar.Set("Npc", "DarkmoonFaire", {[14828] = {[npcKeys.zoneID] = 215}})

                assert.has_error(function()
                    registrar.Set("Npc", "DarkmoonFaire", {[14828] = {[fieldIndex] = "invalid"}})
                end, "QuestieDBMock: unknown field key " .. fieldIndex .. " for Npc correction")

                assert.are_same(215, LibQuestieDB.Npc.zoneID(14828))
                assert.are_same(1, mock.publishCounts.Npc)
                registrar.Apply()
                assert.are_same(215, LibQuestieDB.Npc.zoneID(14828))
            end)
        end

        it("restores the last successful rows after rejecting an in-place mutation", function()
            local registrar = LibQuestieDB.GetRegistrar("Questie")
            local rows = {[14828] = {[npcKeys.zoneID] = 215}}
            registrar.Set("Npc", "DarkmoonFaire", rows)
            rows[14828][999] = "invalid"

            assert.has_error(function()
                registrar.Set("Npc", "DarkmoonFaire", rows)
            end, "QuestieDBMock: unknown field key 999 for Npc correction")

            rows[14828][npcKeys.zoneID] = 99
            registrar.Apply()
            assert.are_same(215, LibQuestieDB.Npc.zoneID(14828))
        end)

        it("republishes only the written datatype", function()
            LibQuestieDB.Corrections.Set("Questie", "Npc", "DarkmoonFaire", {[14828] = {[npcKeys.zoneID] = 215}})
            local npcMapBefore = LibQuestieDB.Npc.GetAllIds(true)
            local objectMapBefore = LibQuestieDB.Object.GetAllIds(true)

            LibQuestieDB.Corrections.Set("Questie", "Object", "AddedObject", {[1618] = {[objectKeys.name] = "Peacebloom"}})

            assert.are_equal(npcMapBefore, LibQuestieDB.Npc.GetAllIds(true))
            assert.are_not_equal(objectMapBefore, LibQuestieDB.Object.GetAllIds(true))
            assert.are_same(1, mock.publishCounts.Npc)
            assert.are_same(1, mock.publishCounts.Object)
        end)

        it("refuses a data write into a function-shaped correction name", function()
            local registrar = LibQuestieDB.GetRegistrar("Questie")
            registrar.RegisterRuntimeCorrection("Npc", "DarkmoonFaire", function() return {} end)

            assert.has_error(function()
                registrar.Set("Npc", "DarkmoonFaire", {})
            end, "QuestieDBMock: \"DarkmoonFaire\" is a function-shaped correction; update its captured state and Apply instead")
        end)

        it("fixes owner precedence at the first write", function()
            LibQuestieDB.Corrections.Set("Questie", "Npc", "slotA", {[14828] = {[npcKeys.zoneID] = 215}})
            LibQuestieDB.Corrections.Set("ThirdParty", "Npc", "slotB", {[14828] = {[npcKeys.zoneID] = 99}})

            LibQuestieDB.Corrections.Set("Questie", "Npc", "slotA", {[14828] = {[npcKeys.zoneID] = 300}})

            assert.are_same(99, LibQuestieDB.Npc.Get(14828, "zoneID"))
            assert.are_same({"QuestieDB", "Questie", "ThirdParty"}, LibQuestieDB.GetOwners())
        end)
    end)

    describe("translation slots", function()
        it("keeps translation owner precedence through replacement, locale switches, and withdrawal", function()
            mock.SetBaseRow("Npc", 30, {[npcKeys.name] = "Spider", [npcKeys.zoneID] = 12})
            LibQuestieDB.Corrections.Set("Policy", "Npc", "normal", {[30] = {[npcKeys.name] = "Corrected", [npcKeys.zoneID] = 99}})
            local rows = {[30] = {[npcKeys.name] = "First"}}
            LibQuestieDB.l10n.SetCorrection("FirstOwner", "ukUA", "Npc", "names", rows)
            rows[30][npcKeys.name] = "Mutated"
            assert.are_same("Corrected", LibQuestieDB.Npc.name(30))
            LibQuestieDB.l10n.SetLocale("ukUA")
            assert.are_same("First", LibQuestieDB.Npc.name(30))
            LibQuestieDB.l10n.SetCorrection("SecondOwner", "ukUA", "Npc", "names", {[30] = {[npcKeys.name] = "Second"}})
            LibQuestieDB.l10n.SetCorrection("FirstOwner", "ukUA", "Npc", "names", {[30] = {[npcKeys.name] = "Replacement"}})
            assert.are_same("Second", LibQuestieDB.Npc.name(30))
            assert.are_same("SecondOwner", LibQuestieDB.GetProvenance("Npc", 30, "name"))
            assert.are_same(99, LibQuestieDB.Npc.zoneID(30))
            LibQuestieDB.l10n.SetCorrection("SecondOwner", "ukUA", "Npc", "names", nil)
            assert.are_same("Replacement", LibQuestieDB.Npc.name(30))
            LibQuestieDB.l10n.SetLocale("enUS")
            assert.are_same("Corrected", LibQuestieDB.Npc.name(30))
            assert.are_same("Policy", LibQuestieDB.GetProvenance("Npc", 30, "name"))
        end)
    end)

    describe("l10n.SetLocale", function()
        it("records every forwarded locale and exposes the current one", function()
            LibQuestieDB.l10n.SetLocale("deDE")
            LibQuestieDB.l10n.SetLocale("enUS")

            assert.are_same({"deDE", "enUS"}, mock.setLocaleCalls)
            assert.are_same("enUS", LibQuestieDB.l10n.currentLocale)
        end)
    end)

    describe("Object name index", function()
        before_each(function()
            mock.SetBaseRow("Object", 2849, {[objectKeys.name] = "Battered Chest"})
            mock.SetBaseRow("Object", 2843, {[objectKeys.name] = "Battered Chest"})
            mock.SetBaseRow("Object", 31, {[objectKeys.name] = "Old Lion Statue"})
        end)

        it("returns ascending IDs sharing the current name, or nil when no Object has it", function()
            assert.are_same({2843, 2849}, LibQuestieDB.Object.IdsByName("Battered Chest"))
            assert.are_same({31}, LibQuestieDB.Object.IdsByName("Old Lion Statue"))
            assert.is_nil(LibQuestieDB.Object.IdsByName("No Such Name"))
        end)

        it("builds once on first use and treats BuildNameIndex as a no-op afterwards", function()
            assert.are_same(0, mock.nameIndexBuilds.Object)

            LibQuestieDB.Object.IdsByName("Battered Chest")
            LibQuestieDB.Object.IdsByName("Old Lion Statue")
            LibQuestieDB.Object.BuildNameIndex()

            assert.are_same(1, mock.nameIndexBuilds.Object)
        end)

        it("warms the index through BuildNameIndex so the first lookup does not build", function()
            LibQuestieDB.Object.BuildNameIndex()
            LibQuestieDB.Object.IdsByName("Battered Chest")

            assert.are_same(1, mock.nameIndexBuilds.Object)
        end)

        it("follows a Correction rename after the next apply", function()
            LibQuestieDB.Object.BuildNameIndex()
            local registrar = LibQuestieDB.GetRegistrar("Questie")
            registrar.RegisterRuntimeCorrection("Object", "ExternalLocaleObject", function()
                return {[31] = {[objectKeys.name] = "Alte Löwenstatue"}}
            end, 503)

            registrar.Apply()

            assert.is_nil(LibQuestieDB.Object.IdsByName("Old Lion Statue"))
            assert.are_same({31}, LibQuestieDB.Object.IdsByName("Alte Löwenstatue"))
            assert.are_same(2, mock.nameIndexBuilds.Object)
        end)

        it("drops the index on a locale change and rebuilds on the next lookup", function()
            LibQuestieDB.Object.BuildNameIndex()

            LibQuestieDB.l10n.SetLocale("deDE")
            LibQuestieDB.Object.IdsByName("Battered Chest")

            assert.are_same(2, mock.nameIndexBuilds.Object)
        end)
    end)
end)
