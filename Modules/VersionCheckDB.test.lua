dofile("setupTests.lua")

describe("VersionCheckDB", function()
    local originalAddOns
    local tocContract, questieDBLoaded
    ---@type {[1]: any, [2]: any}[] Every GetLibQuestieDB call, as {contract, addonName}
    local requests

    ---Enough of QuestieDB for Check to accept it.
    local function _Library()
        return {Enum = {raceMaskById = {}, factionRaceMasks = {Alliance = 1, Horde = 2}, iconTypes = {}}}
    end

    ---@param answer table? What GetLibQuestieDB returns
    ---@param refusal string? Its message when `answer` is nil
    local function _InstallGetLibQuestieDB(answer, refusal)
        _G.GetLibQuestieDB = function(contract, addonName)
            table.insert(requests, {contract, addonName})
            return answer, refusal
        end
    end

    ---VersionCheckDB asks QuestieDB while it loads, so each test loads it after setting QuestieDB up.
    ---@return VersionCheckDB
    local function _Load()
        dofile("Modules/VersionCheckDB.lua")
        return QuestieLoader:ImportModule("VersionCheckDB")
    end

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        originalAddOns = _G.C_AddOns
        tocContract, questieDBLoaded, requests = "6", true, {}
        _G.C_AddOns = {
            GetAddOnMetadata = function(addon, field)
                if addon == "Questie" and field == "X-QuestieDB-Contract" then return tocContract end
                if addon == "QuestieDB" and field == "Version" then return "1.1.1" end
            end,
            IsAddOnLoaded = function(addon) return addon == "QuestieDB" and questieDBLoaded end,
        }
        _G.LibQuestieDB, _G.GetLibQuestieDB = nil, nil
    end)

    after_each(function()
        _G.C_AddOns = originalAddOns
        _G.LibQuestieDB, _G.GetLibQuestieDB = nil, nil
    end)

    it("asks QuestieDB for the TOC's contract as Questie, and provides that library rather than the global", function()
        local library = _Library()
        _InstallGetLibQuestieDB(library)
        _G.LibQuestieDB = _Library()

        _Load()

        assert.are_same({{6, "Questie"}}, requests)
        assert.are_equal(library, QuestieLoader:ImportModule("LibQuestieDB"))
    end)

    it("checks the library it provided instead of asking again", function()
        _InstallGetLibQuestieDB(_Library())
        local VersionCheckDB = _Load()

        assert.is_true(VersionCheckDB.Check())
        assert.are_equal(1, #requests)
    end)

    it("provides the global when QuestieDB refuses the contract, so every file loads, and Check reports why", function()
        local global = _Library()
        _G.LibQuestieDB = global
        _InstallGetLibQuestieDB(nil, "QuestieDB contract mismatch.")

        local VersionCheckDB = _Load()

        assert.are_equal(global, QuestieLoader:ImportModule("LibQuestieDB"))
        assert.are_same({false, "Questie requires QuestieDB contract 6; installed QuestieDB version: 1.1.1. QuestieDB contract mismatch."},
            {VersionCheckDB.Check()})
    end)

    it("rejects the library given for Questie's contract without icon types, whatever the global has", function()
        local given = _Library()
        given.Enum.iconTypes = nil
        _InstallGetLibQuestieDB(given)
        _G.LibQuestieDB = _Library()

        local VersionCheckDB = _Load()

        assert.are_same({false, "Questie requires QuestieDB contract 6; installed QuestieDB version: 1.1.1. " ..
            "The provider icon types are unavailable. Update QuestieDB and reload."},
            {VersionCheckDB.Check()})
    end)

    it("doesn't ask QuestieDB without a valid TOC requirement", function()
        tocContract = "6.5"
        _InstallGetLibQuestieDB(_Library())

        local VersionCheckDB = _Load()

        assert.are_same({}, requests)
        assert.are_same({false, "Questie's TOC has a missing or invalid X-QuestieDB-Contract. Reinstall Questie."},
            {VersionCheckDB.Check()})
    end)

    it("still has Check report when QuestieDB raises while answering", function()
        _G.GetLibQuestieDB = function() error("QuestieDB broke", 0) end

        assert.has_error(_Load, "QuestieDB broke")

        assert.are_same({false, "Questie requires QuestieDB contract 6; installed QuestieDB version: 1.1.1. " ..
            "The installed provider does not support this contract. Update Questie or QuestieDB."},
            {QuestieLoader:ImportModule("VersionCheckDB").Check()})
    end)

    -- Unit tests load files one at a time, so only the TOCs show whether QuestieDB is provided before it is imported.
    it("loads before every file importing LibQuestieDB, in every flavor's TOC", function()
        local tocCount = 0
        for tocFile in require("lfs").dir(".") do
            if tocFile:match("^Questie_.+%.toc$") then
                tocCount = tocCount + 1
                local versionCheckLoaded, importerCount = false, 0
                for line in io.lines(tocFile) do
                    local path = line:match("^%s*([^#%s].-%.lua)%s*$")
                    if path then
                        path = path:gsub("\\", "/")
                        versionCheckLoaded = versionCheckLoaded or path == "Modules/VersionCheckDB.lua"
                        local handle = assert(io.open(path), tocFile .. " lists a missing file: " .. path)
                        local source = handle:read("*a")
                        handle:close()
                        if source:find('ImportModule("LibQuestieDB")', 1, true) then
                            importerCount = importerCount + 1
                            assert.is_true(versionCheckLoaded, tocFile .. " loads " .. path .. " before Modules/VersionCheckDB.lua")
                        end
                    end
                end
                assert.is_true(importerCount > 0, tocFile .. " lists no file importing LibQuestieDB; the check found nothing to check")
            end
        end
        assert.is_true(tocCount > 0)
    end)

    it("loads without QuestieDB, so Check can say it is missing", function()
        questieDBLoaded = false

        local VersionCheckDB = _Load()

        assert.are_same({false, "QuestieDB installed but not active. Please enable QuestieDB in your addon list!"},
            {VersionCheckDB.Check()})
    end)
end)
