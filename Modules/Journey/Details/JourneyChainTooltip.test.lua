dofile("setupTests.lua")

describe("JourneyChainTooltip", function()
    ---@type JourneyChainTooltip
    local JourneyChainTooltip
    local lines, statuses, reasons, missing, previousTooltip, previousIcons

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        lines, statuses, reasons, missing = {}, {}, {}, {}
        previousTooltip, previousIcons = _G.GameTooltip, Questie.icons
        _G.GameTooltip = {AddLine = function(_, text) lines[#lines + 1] = text end}
        Questie.icons = {checkmark = "done", cross = "missing"}
        Questie.Colorize = function(_, text) return text end
        Questie.db.profile.showQuestIDs = {}

        local JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
        local ranks = {ready = 1, active = 2, completed = 3, available = 4, missing = 5, locked = 6, unobtainable = 7}
        JourneyChainStatus.Get = function(id) return statuses[id] or "locked", reasons[id] end
        JourneyChainStatus.GetName = function(status) return status end
        JourneyChainStatus.GetRank = function(status) return ranks[status] end
        JourneyChainStatus.CanDoNow = function(id) return ranks[statuses[id] or "locked"] < 5 and statuses[id] ~= "completed" end
        JourneyChainStatus.GetMissing = function(id) return missing[id] or {} end
        JourneyChainStatus.GetUnobtainableReason = function(id) return id == 9 and "Exclusive quest completed" or nil end
        local JourneyChainPlaces = QuestieLoader:ImportModule("JourneyChainPlaces")
        JourneyChainPlaces.GetTarget = function(id)
            if statuses[id] == "ready" then return {name = "Ajeck", isEnd = true} end
            return {name = "Hemet", isEnd = false, place = "Stranglethorn Vale"}
        end
        QuestieLoader:ImportModule("QuestieDB").GetQuest = function() return {Description = {"Kill it."}} end
        QuestieLoader:ImportModule("QuestieLib").GetColoredQuestName = function(_, id) return "Quest " .. id end
        QuestieLoader:ImportModule("WrappedText").TextWrap = function(_, line) return {line} end

        dofile("Modules/Journey/Details/JourneyChainTooltip.lua")
        JourneyChainTooltip = QuestieLoader:ImportModule("JourneyChainTooltip")
    end)

    after_each(function()
        _G.GameTooltip, Questie.icons = previousTooltip, previousIcons
    end)

    ---@param id QuestId
    ---@param inputs {[1]: table, [2]: string, need: string?}[]? Unit and kind
    ---@param choices table[]?
    local function CreateUnit(id, inputs, choices)
        local unit = {ids = {id}, lead = id, key = id, inputs = {}, choices = choices or {}}
        for index, input in ipairs(inputs or {}) do unit.inputs[index] = {unit = input[1], kind = input[2], need = input.need} end
        return unit
    end

    ---@return string[] lines Without empty ones, and with words for the icons
    local function GetLines(unit)
        lines = {}
        JourneyChainTooltip.Fill(unit.lead, unit)
        local texts = {}
        for _, line in ipairs(lines) do
            if line ~= " " then texts[#texts + 1] = (line:gsub("|T(%a+):12|t", "%1")) end
        end
        return texts
    end

    it("should say where an available quest starts, and where to turn in one in the quest log", function()
        statuses[1], statuses[2] = "available", "ready"

        assert.are_same({"Quest 1", "available", "Kill it.", "Starts at Hemet", "Stranglethorn Vale"}, GetLines(CreateUnit(1)))
        assert.are_same({"Quest 2", "ready", "Kill it.", "Turn in to Ajeck"}, GetLines(CreateUnit(2)))
    end)

    it("should only say that a quest is completed", function()
        statuses[1] = "completed"

        assert.are_same({"Quest 1", "completed"}, GetLines(CreateUnit(1, {{CreateUnit(2), "required"}})))
    end)

    it("should show which quests are done, and for the others the one that can be done now", function()
        -- Big Game Hunter: Tiger Mastery is done. The last Panther Mastery needs two more before it, of which the first is available.
        statuses[1], statuses[2], statuses[5] = "completed", "available", "available"
        local panther = CreateUnit(4, {{CreateUnit(3, {{CreateUnit(2), "required"}}), "required"}})
        local unit = CreateUnit(6, {{CreateUnit(1), "required"}, {panther, "required"}, {CreateUnit(5), "required"}})

        local texts = GetLines(unit)

        assert.are_same(
            {"Requires all 3", "done Quest 1", "missing Quest 4  after Quest 2", "missing Quest 5  available"}, {unpack(texts, 4, 7)}
        )
    end)

    it("should not lead to a quest that isn't needed", function()
        statuses[1] = "available"

        assert.are.equal("missing Quest 2", GetLines(CreateUnit(3, {{CreateUnit(2, {{CreateUnit(1), "optional"}}), "required"}}))[5])
    end)

    it("should keep a choice apart from the quests that are needed", function()
        local fragments, felhound, infernal = CreateUnit(1), CreateUnit(2), CreateUnit(3)
        local unit = CreateUnit(4, {{fragments, "required"}, {felhound, "choice"}, {infernal, "choice"}}, {{felhound, infernal}})

        assert.are_same({
            "Quest 4", "locked", "Kill it.", "Requires", "missing Quest 1", "And any of", "missing Quest 2", "missing Quest 3",
            "Starts at Hemet", "Stranglethorn Vale",
        }, GetLines(unit))
    end)

    it("should show some of many options, and only the one that is done once the choice is met", function()
        local inputs, choice = {}, {}
        for id = 1, 9 do
            choice[id] = CreateUnit(id)
            inputs[id] = {choice[id], "choice"}
        end
        local unit = CreateUnit(20, inputs, {choice})

        local texts = GetLines(unit)
        assert.are.equal("missing Quest 6", texts[10])
        assert.are.equal("and 3 more", texts[11])

        statuses[7] = "completed"
        assert.are_same({"Requires any of", "done Quest 7", "Starts at Hemet"}, {unpack(GetLines(unit), 4, 6)})
    end)

    it("should say when being in the quest log is enough", function()
        statuses[1] = "active"
        local parent = CreateUnit(1)

        assert.are.equal("done Quest 1, while in quest log", GetLines(CreateUnit(2, {{parent, "required", need = "active"}}))[5])
        assert.are.equal("done Quest 1, once accepted", GetLines(CreateUnit(2, {{parent, "required", need = "accepted"}}))[5])
    end)

    it("should count another version of a quest that the player did instead", function()
        statuses[11] = "completed"
        local versions = CreateUnit(10)
        versions.ids = {10, 11}

        assert.are.equal("done Quest 11", GetLines(CreateUnit(12, {{versions, "required"}}))[5])
    end)

    it("should say why a quest can't be done, once", function()
        statuses[9], statuses[8] = "unobtainable", "unobtainable"
        missing[8], reasons[8] = {"Class: Mage"}, "Class: Mage"

        assert.are_same({"Quest 9", "unobtainable", "Exclusive quest completed"}, {unpack(GetLines(CreateUnit(9)), 1, 3)})
        assert.are_same({"Quest 8", "unobtainable", "missing Class: Mage", "Kill it."}, {unpack(GetLines(CreateUnit(8)), 1, 4)})
    end)
end)
