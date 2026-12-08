dofile("setupTests.lua")

describe("QuestieJourneyUtils", function()
    ---@type QuestieJourneyUtils
    local QuestieJourneyUtils
    ---@type l10n
    local l10n
    local originalCMap

    before_each(function()
        originalCMap = _G.C_Map
        _G.C_Map = {GetAreaInfo = function() return nil end}

        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Localization/l10n.lua")
        l10n = QuestieLoader:ImportModule("l10n")
        l10n.zoneLookup = {[0] = {[1637] = "Orgrimmar", [2917] = "Hall of Legends"}}
        l10n.zoneCategoryLookup = {[9] = {}}
        l10n.translations = {["Orgrimmar"] = {enUS = true}}
        dofile("Modules/Journey/Details/QuestieJourneyUtils.lua")
        QuestieJourneyUtils = QuestieLoader:ImportModule("QuestieJourneyUtils")
    end)

    after_each(function()
        _G.C_Map = originalCMap
    end)

    describe("GetZoneName", function()
        it("should return the client area name when the client knows the area", function()
            _G.C_Map.GetAreaInfo = function(id)
                return id == 2917 and "Halle der Legenden" or nil
            end

            assert.are_equal("Halle der Legenden", QuestieJourneyUtils:GetZoneName(2917))
        end)

        it("should fall back to the Questie translation when the client does not know the area", function()
            assert.are_equal("Orgrimmar", QuestieJourneyUtils:GetZoneName(1637))
        end)
    end)
end)
