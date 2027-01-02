dofile("setupTests.lua")

local FakeUI = dofile("cli/testData/options/FakeUI.lua")
local ALLIANCE, HORDE = 4294967373, 8589934770

describe("JourneyChainCard", function()
    ---@type JourneyChainCard
    local JourneyChainCard
    local ui, card, savedCreatureInfo, savedIcons
    local fields, kinds, dungeonQuests, statuses, reasons

    before_each(function()
        ui = FakeUI.Install()
        savedCreatureInfo, savedIcons = _G.C_CreatureInfo, Questie.icons
        Questie.icons = {available = "available", repeatable = "repeatable", dungeonquest = "dungeonquest", checkmark = "check", cross = "cross"}
        _G.C_CreatureInfo = {
            GetClassInfo = function(id) return {classFile = "CLASS" .. id} end,
            GetRaceInfo = function(id) return {clientFileString = "Race" .. id} end,
        }
        dofile("Modules/Libs/QuestieLoader.lua")
        fields, kinds, dungeonQuests, statuses, reasons = {}, {}, {}, {}, {}
        local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.raceKeys = {ALL_ALLIANCE = ALLIANCE, ALL_HORDE = HORDE}
        QuestieDB.classKeys = {ALL_CLASSES = 1503}
        QuestieDB.QueryQuestSingle = function(id, field) return fields[id] and fields[id][field] end
        QuestieDB.IsDungeonQuest = function(id) return dungeonQuests[id] == true end
        QuestieDB.IsRaidQuest = function() return false end
        QuestieLoader:ImportModule("LibQuestieDB").Enum = {raceMaskById = {1, 2, 4, 8, 16, 32, 64, 128, 4294967296, 8589934592}}
        QuestieLoader:ImportModule("QuestieEvent").IsEventQuest = function() return false end
        QuestieLoader:ImportModule("QuestieOptionsUtils").DisableSnapping = function() end
        QuestieLoader:ImportModule("QuestieOptionsUtils").HideTooltipOnHide = function() end
        QuestieLoader:ImportModule("QuestieProfessions").GetProfessionIcon = function(id) return "profession " .. id end
        local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
        JourneyQuestCategories.GetStartIcon = function(id) return Questie.icons[kinds[id] or "available"] end
        JourneyQuestCategories.GetCompleteIcon = function() return "turn-in" end
        local JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
        JourneyIcon.DUNGEON = "dungeon"
        JourneyIcon.GetClassPicture = function(classFile) return classFile end
        JourneyIcon.GetRacePicture = function(_, raceFile) return raceFile end
        JourneyIcon.SetPicture = function(texture, picture) texture:SetTexture(picture) end
        JourneyIcon.SetToggle = function() end
        local JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
        JourneyChainStatus.Get = function(id) return statuses[id] or "locked", unpack(reasons[id] or {}) end
        JourneyChainStatus.GetName = function(status) return status end

        dofile("Modules/Journey/Details/JourneyChainLine.lua")
        dofile("Modules/Journey/Details/JourneyChainCard.lua")
        JourneyChainCard = QuestieLoader:ImportModule("JourneyChainCard")
        card = JourneyChainCard.Create(UIParent)
    end)

    after_each(function()
        _G.C_CreatureInfo, Questie.icons = savedCreatureInfo, savedIcons
        ui.Restore()
    end)

    ---@return string[] pictures From right to left
    local function GetPictures()
        local pictures = {}
        for _, texture in ipairs(card.pictures) do
            if texture:IsShown() then table.insert(pictures, texture:GetTexture()) end
        end
        return pictures
    end

    ---@param questId QuestId
    ---@param settings {width: number?, ids: QuestId[]?, rowIndex: number?, isCompact: boolean?, versionName: string?}?
    ---@return string[] pictures
    ---@return number height
    local function Fill(questId, settings)
        settings = settings or {}
        local ids = settings.ids or {questId}
        local unit = {ids = ids, lead = ids[1], width = settings.width or 400}
        local height = JourneyChainCard.Fill(card, unit, questId, "The Title", settings.rowIndex, settings.isCompact or false, settings.versionName)
        return GetPictures(), height
    end

    describe("the icons at the right", function()
        it("should show which class can do the quest, also one that only some clients have", function()
            fields[1] = {requiredClasses = 1}
            fields[2] = {requiredClasses = 2 ^ 9}

            assert.are_same({"CLASS1"}, (Fill(1)))
            assert.are_same({"CLASS10"}, (Fill(2)))
        end)

        it("should show which race can do the quest, also those with a mask above 32 bits", function()
            fields[1] = {requiredRaces = 32}
            fields[2] = {requiredRaces = 4294967296}

            assert.are_same({"Race6"}, (Fill(1)))
            assert.are_same({"Race9"}, (Fill(2)))
        end)

        it("should show the class and not the race if only one class can do it, as that already says enough", function()
            fields[1] = {requiredClasses = 1024, requiredRaces = 8}

            assert.are_same({"CLASS11"}, (Fill(1)))
        end)

        it("should not show who can do it if that is a whole faction, every class, or more than two", function()
            fields[1] = {requiredRaces = HORDE, requiredClasses = 1503}
            fields[2] = {requiredRaces = ALLIANCE}
            fields[3] = {requiredClasses = 1 + 2 + 4}
            fields[4] = {requiredRaces = 0, requiredClasses = 0}

            for questId = 1, 4 do assert.are_same({}, (Fill(questId)), tostring(questId)) end
        end)

        it("should show the profession, and that it is in a dungeon", function()
            fields[1] = {requiredSkill = {202, 200}}
            dungeonQuests[1] = true

            assert.are_same({"dungeon", "profession 202"}, (Fill(1)))
        end)

        it("should show what kind of quest it is, unless the icon at the left already does", function()
            kinds[1] = "repeatable"

            assert.are_same({"repeatable"}, (Fill(1)))

            statuses[1] = "available"
            assert.are_same({}, (Fill(1)))
            assert.are.equal("repeatable", card.icon:GetTexture())
        end)

        it("should not keep those of the quest that the card showed before", function()
            fields[1] = {requiredClasses = 1 + 2}

            assert.are_same({"CLASS1", "CLASS2"}, (Fill(1)))
            assert.are_same({}, (Fill(2)))
        end)
    end)

    describe("a requirement that is too long for the card", function()
        -- One character is 7 units wide, and the icon at the left and the space at the right need 36
        local REASON, SHORT_REASON = "Alterac Valley: Honored", "Honored"

        before_each(function()
            statuses[1], reasons[1] = "missing", {REASON, SHORT_REASON}
            fields[1] = {requiredClasses = 1}
            kinds[1] = "repeatable"
        end)

        it("should be whole with all icons if there is room", function()
            assert.are_same({"repeatable", "CLASS1"}, (Fill(1, {width = 36 + 2 * 21 + #REASON * 7})))
            assert.are.equal(REASON, card.state:GetText())
        end)

        it("should first take the place of the icon for the kind of quest, but not of who can do it", function()
            assert.are_same({"CLASS1"}, (Fill(1, {width = 36 + 21 + #REASON * 7})))
            assert.are.equal(REASON, card.state:GetText())
        end)

        it("should be without its label if that isn't enough", function()
            assert.are_same({"CLASS1"}, (Fill(1, {width = 36 + 21 + #REASON * 7 - 1})))
            assert.are.equal(SHORT_REASON, card.state:GetText())
        end)
    end)

    describe("the height", function()
        it("should be one line for a finished quest in the compact view, which still has its name", function()
            statuses[1] = "completed"

            local _, height = Fill(1, {isCompact = true})

            assert.are.equal(JourneyChainCard.LINE_HEIGHT, height)
            assert.is_false(card.state:IsShown())
            assert.are.equal("The Title", card.title:GetText())
        end)

        it("should stay the same for a quest that isn't finished", function()
            local _, normal = Fill(1)
            local _, compact = Fill(1, {isCompact = true})

            assert.are.equal(normal, compact)
            assert.is_true(card.state:IsShown())
        end)
    end)

    describe("the versions of a quest", function()
        it("should have the check only at the one that was done", function()
            statuses[1], statuses[2] = "completed", "unobtainable"

            Fill(1, {ids = {1, 2}, versionName = "Teldrassil"})
            assert.are.equal("check", card.versionIcon:GetTexture())
            assert.is_true(card.versionIcon:IsShown())

            Fill(2, {ids = {1, 2}, rowIndex = 1, versionName = "Durotar"})
            assert.are.equal("cross", card.icon:GetTexture())
            assert.is_truthy(card.title:GetText():find("Durotar", 1, true))
        end)

        it("should not repeat a status that all of them have", function()
            Fill(2, {ids = {1, 2}, rowIndex = 1, versionName = "Durotar"})

            assert.is_false(card.icon:IsShown())
        end)

        it("should show who can do each of them if that differs", function()
            fields[1], fields[2], fields[3] = {requiredClasses = 1}, {requiredClasses = 2}, {requiredClasses = 1}

            assert.are_same({"CLASS2"}, (Fill(2, {ids = {1, 2}, rowIndex = 1, versionName = "Durotar"})))
            assert.are_same({}, (Fill(3, {ids = {1, 3}, rowIndex = 1, versionName = "Mulgore"})))
        end)
    end)
end)
