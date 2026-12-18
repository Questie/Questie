dofile("setupTests.lua")

describe("SKILL_LINES_CHANGED with Questie's own skill header toggling", function()
    local savedGlobals
    local savedQuestie
    local globalNames = {"C_SkillInfo", "C_Timer", "CreateFrame", "GetTime", "LibStub", "GetNumSkillLines", "GetSkillLineInfo",
        "ERR_QUEST_ACCEPTED_S", "ERR_QUEST_COMPLETE_S", "securecallfunction"}
    local questieNames = {
        "RegisterEvent", "UnregisterEvent", "UnregisterAllEvents", "RegisterMessage", "UnregisterMessage",
        "UnregisterAllMessages", "SendMessage", "RegisterBucketEvent", "RegisterBucketMessage", "UnregisterBucket",
        "UnregisterAllBuckets", "ScheduleTimer", "ScheduleRepeatingTimer", "CancelTimer", "CancelAllTimers", "TimeLeft",
    }
    local originalExpansion
    local originalFunctions

    local now, timers, eventScript
    local sections
    local Expansions, QuestieProfessions, ProfessionStations, AvailableQuests, EventHandler
    local expandCalls, collapseCalls

    local function fireEvent(event)
        eventScript(nil, event)
    end

    ---Runs the pending timers up to the given time like the client would
    local function advanceTo(time)
        while true do
            local nextIndex
            for index, timer in ipairs(timers) do
                if timer.at <= time and ((not nextIndex) or timer.at < timers[nextIndex].at) then
                    nextIndex = index
                end
            end
            if not nextIndex then break end
            local timer = table.remove(timers, nextIndex)
            now = timer.at
            timer.callback()
        end
        now = time
    end

    local function visibleLines()
        local lines = {}
        for _, section in ipairs(sections) do
            table.insert(lines, {name = section.name, isHeader = true, isCollapsed = section.isCollapsed, rank = 0, skillID = 0})
            if not section.isCollapsed then
                for _, child in ipairs(section.children) do
                    table.insert(lines, {name = child.name, isHeader = false, isCollapsed = false, rank = child.rank, skillID = child.skillID})
                end
            end
        end
        return lines
    end

    local function sectionAt(index)
        local lineIndex = 0
        for _, section in ipairs(sections) do
            lineIndex = lineIndex + 1
            if lineIndex == index then return section end
            if not section.isCollapsed then lineIndex = lineIndex + #section.children end
        end
    end

    ---The player collapsing a header in the Skills panel
    local function collapseSection(section)
        section.isCollapsed = true
        fireEvent("SKILL_LINES_CHANGED")
    end

    before_each(function()
        savedGlobals = {}
        for _, name in ipairs(globalNames) do savedGlobals[name] = _G[name] end
        savedQuestie = {}
        for _, name in ipairs(questieNames) do savedQuestie[name] = Questie[name] end

        now, timers, expandCalls, collapseCalls = 0, {}, 0, 0
        _G.ERR_QUEST_ACCEPTED_S = "Quest accepted: %s"
        _G.ERR_QUEST_COMPLETE_S = "Quest completed: %s"
        _G.securecallfunction = function(func, ...) return func(...) end
        _G.GetTime = function() return now end
        _G.C_Timer = {After = function(delay, callback) table.insert(timers, {at = now + delay, callback = callback}) end}
        _G.CreateFrame = function()
            return {
                SetScript = function(_, _, script) eventScript = script end,
                RegisterEvent = function() end,
                UnregisterEvent = function() end,
            }
        end
        _G.LibStub = nil
        dofile("Libs/LibStub/LibStub.lua")
        dofile("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua")
        dofile("Libs/AceTimer-3.0/AceTimer-3.0.lua")
        dofile("Libs/AceEvent-3.0/AceEvent-3.0.lua")
        dofile("Libs/AceBucket-3.0/AceBucket-3.0.lua")
        for _, lib in ipairs({"AceEvent-3.0", "AceTimer-3.0", "AceBucket-3.0"}) do
            _G.LibStub(lib):Embed(Questie)
        end
        Questie.RegisterEvent = function() end
        local registerBucketEvent = Questie.RegisterBucketEvent
        Questie.RegisterBucketEvent = function(self, event, ...)
            if event == "SKILL_LINES_CHANGED" then
                return registerBucketEvent(self, event, ...)
            end
        end
        Questie.RegisterBucketMessage = function() end

        sections = {
            {name = "Professions", isCollapsed = false, children = {
                {skillID = 186, name = "Mining", rank = 50},
            }},
            {name = "Secondary Skills", isCollapsed = false, children = {
                {skillID = 762, name = "Riding", rank = 75},
            }},
        }
        -- Forever fires SKILL_LINES_CHANGED synchronously from the header calls
        _G.C_SkillInfo = {
            GetNumSkillLines = function() return #visibleLines() end,
            GetSkillLineInfo = function(index) return visibleLines()[index] end,
            ExpandSkillHeader = function(index)
                expandCalls = expandCalls + 1
                sectionAt(index).isCollapsed = false
                fireEvent("SKILL_LINES_CHANGED")
            end,
            CollapseSkillHeader = function(index)
                collapseCalls = collapseCalls + 1
                sectionAt(index).isCollapsed = true
                fireEvent("SKILL_LINES_CHANGED")
            end,
        }

        dofile("Localization/l10n.lua")
        local l10n = QuestieLoader:ImportModule("l10n")
        l10n.translations = {
            ["First Aid"] = {["enUS"] = true},
            ["Blacksmithing"] = {["enUS"] = true},
            ["Leatherworking"] = {["enUS"] = true},
            ["Alchemy"] = {["enUS"] = true},
            ["Herbalism"] = {["enUS"] = true},
            ["Cooking"] = {["enUS"] = true},
            ["Mining"] = {["enUS"] = true},
            ["Tailoring"] = {["enUS"] = true},
            ["Engineering"] = {["enUS"] = true},
            ["Enchanting"] = {["enUS"] = true},
            ["Fishing"] = {["enUS"] = true},
            ["Skinning"] = {["enUS"] = true},
            ["Jewelcrafting"] = {["enUS"] = true},
            ["Archaeology"] = {["enUS"] = true},
            ["Inscription"] = {["enUS"] = true},
            ["Riding"] = {["enUS"] = true},
        }
        Expansions = QuestieLoader:ImportModule("Expansions")
        originalExpansion = Expansions.Current
        Expansions.Current = Expansions.Era
        QuestieLoader:ImportModule("QuestieQuest").ResetAutoblacklistCategory = function() end
        ProfessionStations = QuestieLoader:ImportModule("ProfessionStations")
        AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
        originalFunctions = {HideUnlearned = ProfessionStations.HideUnlearned, CalculateAndDrawAll = AvailableQuests.CalculateAndDrawAll}
        ProfessionStations.HideUnlearned = spy.new(function() end)
        AvailableQuests.CalculateAndDrawAll = spy.new(function() end)
        QuestieLoader:ImportModule("PetFood").IsNeeded = function() return false end
        QuestieLoader:ImportModule("TrackerRecipes").IsSupported = function() return false end

        dofile("Modules/QuestieCompat.lua")
        dofile("Modules/QuestieProfessions.lua")
        QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
        QuestieProfessions:Init()
        dofile("Modules/EventHandler/EventHandler.lua")
        EventHandler = QuestieLoader:ImportModule("EventHandler")
        EventHandler:RegisterLateEvents()

        now = 90
        QuestieProfessions:Update()
        expandCalls, collapseCalls = 0, 0
    end)

    after_each(function()
        Expansions.Current = originalExpansion
        ProfessionStations.HideUnlearned = originalFunctions.HideUnlearned
        AvailableQuests.CalculateAndDrawAll = originalFunctions.CalculateAndDrawAll
        for name, value in pairs(savedQuestie) do Questie[name] = value end
        for name, value in pairs(savedGlobals) do _G[name] = value end
    end)

    it("should refresh an unlearned profession after Questie restored a collapsed header, without another trigger", function()
        now = 98
        collapseSection(sections[2])
        advanceTo(100)
        assert.is_true(sections[2].isCollapsed)

        now = 101
        table.remove(sections[1].children, 1)
        fireEvent("SKILL_LINES_CHANGED")
        advanceTo(130)

        assert.is_nil(QuestieProfessions:GetPlayerProfessions()[186])
        assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
        assert.spy(ProfessionStations.HideUnlearned).was.called()
        assert.is_true(sections[2].isCollapsed)
        assert.are.equal(0, #timers)
        assert.are.equal(2, expandCalls)
        assert.are.equal(2, collapseCalls)
    end)

    it("should still clean up the stations of an unlearned profession when the townsfolk menu refreshed the professions first", function()
        now = 101
        table.remove(sections[1].children, 1)
        fireEvent("SKILL_LINES_CHANGED")

        now = 102
        collapseSection(sections[2])
        QuestieProfessions:Update()
        assert.is_nil(QuestieProfessions:GetPlayerProfessions()[186])
        assert.spy(ProfessionStations.HideUnlearned).was.not_called()
        advanceTo(130)

        assert.spy(ProfessionStations.HideUnlearned).was.called()
        assert.is_true(sections[2].isCollapsed)
        assert.are.equal(0, #timers)
    end)
end)
