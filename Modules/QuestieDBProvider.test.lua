dofile("setupTests.lua")

describe("QuestieDBProvider", function()
    ---@type QuestieDBProvider
    local QuestieDBProvider
    local originalGetMetadata, tocContract

    before_each(function()
        originalGetMetadata = C_AddOns.GetAddOnMetadata
        tocContract = "6"
        C_AddOns.GetAddOnMetadata = function(addon, field)
            if addon == "Questie" and field == "X-QuestieDB-Contract" then return tocContract end
        end
        _G.LibQuestieDB, _G.GetLibQuestieDB = nil, nil
        dofile("Modules/QuestieDBProvider.lua")
        QuestieDBProvider = QuestieLoader:ImportModule("QuestieDBProvider")
    end)

    after_each(function()
        C_AddOns.GetAddOnMetadata = originalGetMetadata
        _G.LibQuestieDB, _G.GetLibQuestieDB = nil, nil
    end)

    describe("Request", function()
        it("asks GetLibQuestieDB for the contract in Questie's TOC, as Questie", function()
            local library, asked = {}, nil
            _G.GetLibQuestieDB = function(contract, addonName)
                asked = {contract, addonName}
                return library
            end

            assert.are_equal(library, QuestieDBProvider.Request())
            assert.are_same({6, "Questie"}, asked)
        end)

        it("passes QuestieDB's refusal on", function()
            _G.GetLibQuestieDB = function() return nil, "mismatch" end

            assert.are_same({nil, "mismatch"}, {QuestieDBProvider.Request()})
        end)

        it("names an outdated QuestieDB without GetLibQuestieDB", function()
            assert.are_same({nil, "The installed QuestieDB is too old to provide GetLibQuestieDB. Update QuestieDB and reload."},
                {QuestieDBProvider.Request()})
        end)

        it("doesn't ask QuestieDB without a valid TOC requirement", function()
            tocContract = "6.5"
            local asked = false
            _G.GetLibQuestieDB = function() asked = true return {} end

            assert.are_same({nil, "Questie's TOC has a missing or invalid X-QuestieDB-Contract. Reinstall Questie."},
                {QuestieDBProvider.Request()})
            assert.is_false(asked)
        end)
    end)

    describe("library", function()
        it("reads the library GetLibQuestieDB handed out, never the global", function()
            local requested = {Quest = {}}
            _G.GetLibQuestieDB = function() return requested end
            _G.LibQuestieDB = {Quest = {}}

            assert.are_equal(requested.Quest, QuestieDBProvider.library.Quest)
        end)

        it("asks once per GetLibQuestieDB, and again when another one is installed", function()
            local first, second, asked = {readMode = "source"}, {readMode = "baked"}, 0
            _G.GetLibQuestieDB = function() asked = asked + 1 return first end

            assert.are_equal("source", QuestieDBProvider.library.readMode)
            assert.are_equal("source", QuestieDBProvider.library.readMode)
            assert.are_equal(1, asked)

            _G.GetLibQuestieDB = function() return second end
            assert.are_equal("baked", QuestieDBProvider.library.readMode)
        end)

        it("falls back to the global when QuestieDB refuses or is too old, so files still load", function()
            _G.LibQuestieDB = {readMode = "global"}
            assert.are_equal("global", QuestieDBProvider.library.readMode)

            _G.GetLibQuestieDB = function() return nil, "mismatch" end
            assert.are_equal("global", QuestieDBProvider.library.readMode)
        end)

        it("writes into the library", function()
            local requested = {}
            _G.GetLibQuestieDB = function() return requested end

            QuestieDBProvider.library.written = true

            assert.is_true(requested.written)
        end)
    end)
end)
