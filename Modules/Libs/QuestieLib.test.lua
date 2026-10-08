dofile("setupTests.lua")
local stub = require("luassert.stub")
local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("QuestieLib", function()
    ---@type QuestieDB
    local QuestieDB
    ---@type l10n
    local l10n
    ---@type QuestieLib
    local QuestieLib

    local QUEST_ID = 12345

    before_each(function()
        -- QuestieDB binds the provider schema and queries at file load.
        LoadQuestieDBMock()
        dofile("Database/QuestieDB.lua")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.GetQuestTagInfo = function() end
        dofile("Localization/l10n.lua")
        l10n = QuestieLoader:ImportModule("l10n")
        l10n.GetUILocale = function() return "enUS" end

        dofile("Modules/Libs/QuestieLib.lua")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
    end)

    describe("difficulty colors", function()
        local QuestieCompat, originalEnum
        local getDifficultyMock, getGreenRangeMock, getPlayerLevelMock
        local nativeDifficulty

        before_each(function()
            originalEnum = _G.Enum
            _G.Enum = {RelativeContentDifficulty = {Trivial = 0, Easy = 1, Fair = 2, Difficult = 3, Impossible = 4}}
            QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            nativeDifficulty = nil
            getDifficultyMock = stub(QuestieCompat, "GetQuestDifficulty", function() return nativeDifficulty end)
            getGreenRangeMock = stub(QuestieCompat, "GetQuestGreenRange", function() return 5 end)
            getPlayerLevelMock = stub(QuestieLoader:ImportModule("QuestiePlayer"), "GetPlayerLevel", function() return 7 end)
            dofile("Modules/Libs/QuestieLib.lua")
        end)

        after_each(function()
            getDifficultyMock:revert()
            getGreenRangeMock:revert()
            getPlayerLevelMock:revert()
            _G.Enum = originalEnum
        end)

        it("colors the Forever boundary gray without making the quest trivial", function()
            -- Forever 1.60.1 (70205): quest 94414 is level 2 for a level-7 player.
            nativeDifficulty = 0

            assert.are.equal("|cFFC0C0C0Anchors|r", QuestieLib:PrintDifficultyColor(2, "Anchors", false, false, false, 94414))
            assert.are.same({0.753, 0.753, 0.753}, {QuestieLib:GetDifficultyColorPercent(2, 94414)})
            assert.spy(getDifficultyMock).was.called_with(94414)
            assert.is_false(QuestieDB.IsTrivial(2))
        end)

        local nativeColors = {
            {name = "Easy", difficulty = 1, text = "|cFF40C040Quest|r", rgb = {0.251, 0.753, 0.251}},
            {name = "Fair", difficulty = 2, text = "|cFFFFFF00Quest|r", rgb = {1, 1, 0}},
            {name = "Difficult", difficulty = 3, text = "|cFFFF8040Quest|r", rgb = {1, 0.502, 0.251}},
            {name = "Impossible", difficulty = 4, text = "|cFFFF1A1AQuest|r", rgb = {1, 0.102, 0.102}},
        }
        for _, case in ipairs(nativeColors) do
            it("uses native " .. case.name .. " difficulty instead of the database level", function()
                nativeDifficulty = case.difficulty

                assert.are.equal(case.text, QuestieLib:PrintDifficultyColor(1, "Quest", false, false, false, QUEST_ID))
                assert.are.same(case.rgb, {QuestieLib:GetDifficultyColorPercent(1, QUEST_ID)})
                assert.spy(getGreenRangeMock).was.not_called()
            end)
        end

        local fallbackColors = {
            {name = "gray below the green range", level = 1, text = "|cFFC0C0C0Quest|r", rgb = {0.753, 0.753, 0.753}},
            {name = "green at the inclusive boundary", level = 2, text = "|cFF40C040Quest|r", rgb = {0.251, 0.753, 0.251}},
            {name = "green three levels below", level = 4, text = "|cFF40C040Quest|r", rgb = {0.251, 0.753, 0.251}},
            {name = "yellow two levels below", level = 5, text = "|cFFFFFF00Quest|r", rgb = {1, 1, 0}},
            {name = "yellow two levels above", level = 9, text = "|cFFFFFF00Quest|r", rgb = {1, 1, 0}},
            {name = "orange three levels above", level = 10, text = "|cFFFF8040Quest|r", rgb = {1, 0.502, 0.251}},
            {name = "red five levels above", level = 12, text = "|cFFFF1A1AQuest|r", rgb = {1, 0.102, 0.102}},
            {name = "yellow for player-level quests", level = -1, text = "|cFFFFFF00Quest|r", rgb = {1, 1, 0}},
        }
        for _, case in ipairs(fallbackColors) do
            it("falls back to " .. case.name .. " without native difficulty", function()
                assert.are.equal(case.text, QuestieLib:PrintDifficultyColor(case.level, "Quest", false, false, false, QUEST_ID))
                assert.are.same(case.rgb, {QuestieLib:GetDifficultyColorPercent(case.level, QUEST_ID)})
            end)
        end

        it("keeps level-only callers working on clients without difficulty enums", function()
            _G.Enum = nil
            dofile("Modules/Libs/QuestieLib.lua")

            assert.are.equal("|cFF40C040Quest|r", QuestieLib:PrintDifficultyColor(2, "Quest"))
            assert.are.same({0.251, 0.753, 0.251}, {QuestieLib:GetDifficultyColorPercent(2)})
        end)

        it("keeps event, PvP and repeatable colors ahead of native difficulty", function()
            nativeDifficulty = 0

            assert.are.equal("|cFF6ce314Quest|r", QuestieLib:PrintDifficultyColor(2, "Quest", true, true, true, QUEST_ID))
            assert.are.equal("|cFFE35639Quest|r", QuestieLib:PrintDifficultyColor(2, "Quest", true, false, true, QUEST_ID))
            assert.are.equal("|cFF21CCE7Quest|r", QuestieLib:PrintDifficultyColor(2, "Quest", true, false, false, QUEST_ID))
            assert.spy(getDifficultyMock).was.not_called()
        end)

        describe("GetColoredQuestName", function()
            local queryMock, repeatableMock, pvpMock, eventMock

            before_each(function()
                queryMock = stub(QuestieDB, "QueryQuestSingle", function(_, key)
                    return ({name = "Anchors", questLevel = 2, requiredLevel = 1, requiredMaxLevel = 0})[key]
                end)
                repeatableMock = stub(QuestieDB, "IsRepeatable", function() return false end)
                pvpMock = stub(QuestieDB, "IsPvPQuest", function() return false end)
                eventMock = stub(QuestieLoader:ImportModule("QuestieEvent"), "IsEventQuest", function() return false end)
            end)

            after_each(function()
                queryMock:revert()
                repeatableMock:revert()
                pvpMock:revert()
                eventMock:revert()
            end)

            it("uses the quest ID when formatting a colored quest name", function()
                nativeDifficulty = 0

                local result = QuestieLib:GetColoredQuestName(94414, false, false)

                assert.are.equal("|cFFC0C0C0Anchors|r", result)
                assert.spy(getDifficultyMock).was.called_with(94414)
            end)

            it("should add the quest ID only when asked to", function()
                nativeDifficulty = 0

                assert.are.equal("|cFFC0C0C0Anchors (94414)|r", QuestieLib:GetColoredQuestName(94414, false, false, true))
                assert.are.equal("|cFFC0C0C0Anchors|r", QuestieLib:GetColoredQuestName(94414, false, false, false))
            end)
        end)
    end)

    describe("GetQuestIcon", function()
        local mocks

        before_each(function()
            Questie.ICON_TYPE_EVENTQUEST, Questie.ICON_TYPE_DUNGEONQUEST, Questie.ICON_TYPE_AVAILABLE_GRAY = 13, 25, 7
            mocks = {
                stub(QuestieDB, "IsSoDRuneQuest", function() return false end),
                stub(QuestieDB, "IsActiveEventQuest", function() return false end),
                stub(QuestieDB, "IsPvPQuest", function() return false end),
                stub(QuestieDB, "IsDungeonQuest", function() return true end),
                stub(QuestieDB, "IsTrivial", function() return false end),
                stub(QuestieLoader:ImportModule("QuestiePlayer"), "GetPlayerLevel", function() return 60 end),
            }
        end)

        after_each(function()
            for _, mock in ipairs(mocks) do
                mock:revert()
            end
        end)

        it("should show the event icon for an active event quest inside a dungeon", function()
            QuestieDB.IsActiveEventQuest = function() return true end

            assert.are.equal(Questie.ICON_TYPE_EVENTQUEST, QuestieLib.GetQuestIcon({Id = 1, level = 60, requiredLevel = 1}))
        end)

        it("should show the dungeon icon for a dungeon quest", function()
            assert.are.equal(Questie.ICON_TYPE_DUNGEONQUEST, QuestieLib.GetQuestIcon({Id = 1, level = 60, requiredLevel = 1}))
        end)

        it("should show the gray icon for a trivial dungeon quest", function()
            QuestieDB.IsTrivial = function() return true end

            assert.are.equal(Questie.ICON_TYPE_AVAILABLE_GRAY, QuestieLib.GetQuestIcon({Id = 1, level = 10, requiredLevel = 1}))
        end)

        it("should show the gray icon for a dungeon quest the player is too low level for", function()
            assert.are.equal(Questie.ICON_TYPE_AVAILABLE_GRAY, QuestieLib.GetQuestIcon({Id = 1, level = 65, requiredLevel = 61}))
        end)

        it("should show the repeatable icon for a repeatable dungeon quest", function()
            Questie.ICON_TYPE_REPEATABLE = 10

            assert.are.equal(Questie.ICON_TYPE_REPEATABLE, QuestieLib.GetQuestIcon({Id = 1, level = 60, requiredLevel = 1, IsRepeatable = true}))
        end)
    end)

    describe("objective colors", function()
        -- The legacy QuestieDev-Master sequence in 0-255 RGB. Saved indexes refer to this order.
        local LEGACY_PALETTE = {
            {80, 113, 255}, {128, 120, 217}, {149, 229, 14}, {117, 218, 200}, {255, 144, 160},
            {0, 166, 152}, {0, 250, 140}, {181, 28, 122}, {149, 55, 255}, {185, 94, 0},
            {218, 55, 147}, {223, 224, 145}, {255, 167, 0}, {208, 182, 255}, {0, 65, 151},
            {255, 64, 255}, {254, 251, 0}, {255, 255, 255}, {41, 167, 0}, {0, 169, 255},
            {0, 150, 0}, {1, 74, 255}, {0, 249, 0}, {0, 252, 255}, {255, 38, 0},
        }
        local originalSaved

        local function Rgb255(color)
            return {math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5)}
        end

        before_each(function()
            originalSaved = Questie.db.char.objectiveColors
            Questie.db.char.objectiveColors = {}
        end)

        after_each(function()
            Questie.db.char.objectiveColors = originalSaved
        end)

        it("reuses an objective's color without consuming another palette slot", function()
            local first = QuestieLib:GetObjectiveColor(QUEST_ID, 1)
            assert.are.equal(first, QuestieLib:GetObjectiveColor(QUEST_ID, 1))
            assert.are.same(LEGACY_PALETTE[2], Rgb255(QuestieLib:GetObjectiveColor(QUEST_ID, 2)))
            assert.are.same({[QUEST_ID] = {[1] = 1, [2] = 2}}, Questie.db.char.objectiveColors)
        end)

        it("assigns the exact legacy palette in order to separate objectives, then wraps", function()
            -- Special objectives keep their own canonical indexes instead of sharing 0.
            local identities = {{QUEST_ID, 1}, {QUEST_ID, 65}, {QUEST_ID, 66}}
            for questId = 2, 23 do identities[#identities + 1] = {questId, 1} end
            local assigned = {}
            for i, identity in ipairs(identities) do
                assigned[i] = Rgb255(QuestieLib:GetObjectiveColor(identity[1], identity[2]))
            end

            assert.are.same(LEGACY_PALETTE, assigned)
            assert.are.same({[1] = 1, [65] = 2, [66] = 3}, Questie.db.char.objectiveColors[QUEST_ID])
            -- The 26th objective wraps from Scarlet back to Blizzard Polygon-blue.
            assert.are.same(LEGACY_PALETTE[1], Rgb255(QuestieLib:GetObjectiveColor(99, 1)))
        end)

        it("keeps saved assignments across a reload, whatever the lookup order", function()
            Questie.db.char.objectiveColors = {[QUEST_ID] = {[1] = 7}}
            dofile("Modules/Libs/QuestieLib.lua")

            -- The cursor restarts with the session, but saved objectives keep their entries.
            assert.are.same(LEGACY_PALETTE[1], Rgb255(QuestieLib:GetObjectiveColor(500, 1)))
            assert.are.same(LEGACY_PALETTE[7], Rgb255(QuestieLib:GetObjectiveColor(QUEST_ID, 1)))
            assert.are.same(LEGACY_PALETTE[2], Rgb255(QuestieLib:GetObjectiveColor(QUEST_ID, 2)))
        end)

        it("initializes missing storage and reassigns invalid saved indexes", function()
            Questie.db.char.objectiveColors = nil
            assert.are.same(LEGACY_PALETTE[1], Rgb255(QuestieLib:GetObjectiveColor(QUEST_ID, 1)))
            assert.are.same({[QUEST_ID] = {[1] = 1}}, Questie.db.char.objectiveColors)

            Questie.db.char.objectiveColors[500] = {[1] = 0, [2] = 26, [3] = 2.5, [4] = "3"}
            for index = 1, 4 do QuestieLib:GetObjectiveColor(500, index) end
            assert.are.same({[1] = 2, [2] = 3, [3] = 4, [4] = 5}, Questie.db.char.objectiveColors[500])
        end)
    end)

    describe("addon version", function()
        local getMetadataMock

        before_each(function()
            getMetadataMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "GetAddOnMetadata",
                function() return "11.2.3" end)
            dofile("Modules/Libs/QuestieLib.lua")
        end)

        after_each(function()
            getMetadataMock:revert()
        end)

        it("shares cached metadata between the displayed version and numeric version", function()
            assert.are.equal("v11.2.3", QuestieLib:GetAddonVersionString())
            assert.are.same({11, 2, 3}, {QuestieLib:GetAddonVersionInfo()})
            assert.spy(getMetadataMock).was.called_with("Questie", "Version")
            assert.spy(getMetadataMock).was.called(1)
        end)
    end)

    describe("SortQuestIDsByLevel", function()
        -- Quest 1 is level 20 and elite, 2 is level 20, 3 has no level and 4 is level 5.
        before_each(function()
            local levels = {[1] = 20, [2] = 20, [4] = 5}
            QuestieLib.GetEffectiveQuestLevel = function(questId) return levels[questId], 0 end
            QuestieDB.GetQuestTagInfo = function(questId)
                if questId == 1 then return 1, "Elite" end
            end
        end)

        it("sorts by level, then normal before elite, with a quest without a level as level 0", function()
            local sorted = QuestieLib:SortQuestIDsByLevel({[1] = true, [2] = true, [3] = true, [4] = true})

            assert.are_same({{0, 3, ""}, {5, 4, ""}, {20, 2, ""}, {20, 1, "+"}}, sorted)
        end)

        it("returns only the quest IDs in the same order when asked", function()
            local questIds = QuestieLib:SortQuestIDsByLevel({[1] = true, [2] = true, [3] = true, [4] = true}, true)

            assert.are_same({3, 4, 2, 1}, questIds)
        end)

        it("returns zero or one quest ID without looking up a level", function()
            QuestieLib.GetEffectiveQuestLevel = spy.new(function() return 1, 0 end)

            assert.are_same({}, QuestieLib:SortQuestIDsByLevel({}, true))
            assert.are_same({4}, QuestieLib:SortQuestIDsByLevel({[4] = true}, true))
            assert.spy(QuestieLib.GetEffectiveQuestLevel).was.not_called()
        end)

        it("should let the caller pause after each quest", function()
            local lookups = 0
            local thread = coroutine.create(function()
                return QuestieLib:SortQuestIDsByLevel({[1] = true, [2] = true, [3] = true, [4] = true}, false, function()
                    lookups = lookups + 1
                    coroutine.yield()
                end)
            end)

            local sorted
            repeat
                local _, result = coroutine.resume(thread)
                sorted = result
            until coroutine.status(thread) == "dead"

            assert.are.equal(4, lookups)
            assert.are_same(QuestieLib:SortQuestIDsByLevel({[1] = true, [2] = true, [3] = true, [4] = true}), sorted)
        end)
    end)

    describe("GetLevelString", function()
        it("should handle regular quests", function()
            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60] ", levelString)
        end)

        it("should handle Elite quests", function()
            QuestieDB.GetQuestTagInfo = function() return 1, "Elite" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60+] ", levelString)
        end)

        it("should handle Dungeon quests", function()
            QuestieDB.GetQuestTagInfo = function() return 81, "Dungeon" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60D] ", levelString)
        end)

        it("should handle Dungeon quests for zhCN", function()
            l10n.GetUILocale = function() return "zhCN" end
            QuestieDB.GetQuestTagInfo = function() return 81, "地下城" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60D] ", levelString)
        end)

        it("should handle Dungeon quests for zhTW", function()
            l10n.GetUILocale = function() return "zhTW" end
            QuestieDB.GetQuestTagInfo = function() return 81, "地城" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60D] ", levelString)
        end)

        it("should handle Dungeon quests for koKR", function()
            l10n.GetUILocale = function() return "koKR" end
            QuestieDB.GetQuestTagInfo = function() return 81, "던전" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60D] ", levelString)
        end)

        it("should handle Dungeon quests for ruRU", function()
            l10n.GetUILocale = function() return "ruRU" end
            QuestieDB.GetQuestTagInfo = function() return 81, "Подземелье" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60D] ", levelString)
        end)

        it("should handle Raid quests", function()
            QuestieDB.GetQuestTagInfo = function() return 62, "Raid" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60R] ", levelString)
        end)

        it("should handle Raid quests for zhCN", function()
            l10n.GetUILocale = function() return "zhCN" end
            QuestieDB.GetQuestTagInfo = function() return 62, "团队" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60R] ", levelString)
        end)

        it("should handle Raid quests for zhTW", function()
            l10n.GetUILocale = function() return "zhTW" end
            QuestieDB.GetQuestTagInfo = function() return 62, "團隊" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60R] ", levelString)
        end)

        it("should handle Raid quests for koKR", function()
            l10n.GetUILocale = function() return "koKR" end
            QuestieDB.GetQuestTagInfo = function() return 62, "레이드" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60R] ", levelString)
        end)

        it("should handle Raid quests for ruRU", function()
            l10n.GetUILocale = function() return "ruRU" end
            QuestieDB.GetQuestTagInfo = function() return 62, "Рейд" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60R] ", levelString)
        end)

        it("should handle PvP quests", function()
            QuestieDB.GetQuestTagInfo = function() return 41, "PvP" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60] ", levelString)
        end)

        it("should handle Legendary quests", function()
            QuestieDB.GetQuestTagInfo = function() return 83, "Legendary" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60++] ", levelString)
        end)

        it("should handle Scenario quests", function()
            QuestieDB.GetQuestTagInfo = function() return 98, "Scenario" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60S] ", levelString)
        end)

        it("should handle Scenario quests for zhCN", function()
            l10n.GetUILocale = function() return "zhCN" end
            QuestieDB.GetQuestTagInfo = function() return 98, "场景战役" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60S] ", levelString)
        end)

        it("should handle Scenario quests for zhTW", function()
            l10n.GetUILocale = function() return "zhTW" end
            QuestieDB.GetQuestTagInfo = function() return 98, "事件" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60S] ", levelString)
        end)

        it("should handle Scenario quests for koKR", function()
            l10n.GetUILocale = function() return "koKR" end
            QuestieDB.GetQuestTagInfo = function() return 98, "시나리오" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60S] ", levelString)
        end)

        it("should handle Scenario quests for ruRU", function()
            l10n.GetUILocale = function() return "ruRU" end
            QuestieDB.GetQuestTagInfo = function() return 98, "Сценарий" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60S] ", levelString)
        end)

        it("should handle Account quests", function()
            QuestieDB.GetQuestTagInfo = function() return 102, "Account" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60A] ", levelString)
        end)

        it("should handle Account quests for zhCN", function()
            l10n.GetUILocale = function() return "zhCN" end
            QuestieDB.GetQuestTagInfo = function() return 102, "账号" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60A] ", levelString)
        end)

        it("should handle Account quests for zhTW", function()
            l10n.GetUILocale = function() return "zhTW" end
            QuestieDB.GetQuestTagInfo = function() return 102, "帳號" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60A] ", levelString)
        end)

        it("should handle Account quests for koKR", function()
            l10n.GetUILocale = function() return "koKR" end
            QuestieDB.GetQuestTagInfo = function() return 102, "레이드" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60A] ", levelString)
        end)

        it("should handle Account quests for ruRU", function()
            l10n.GetUILocale = function() return "ruRU" end
            QuestieDB.GetQuestTagInfo = function() return 102, "Аккаунт" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60A] ", levelString)
        end)

        it("should handle Celestial quests", function()
            QuestieDB.GetQuestTagInfo = function() return 294, "Celestial" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60C] ", levelString)
        end)

        it("should handle Celestial quests for zhCN", function()
            l10n.GetUILocale = function() return "zhCN" end
            QuestieDB.GetQuestTagInfo = function() return 294, "天神" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60C] ", levelString)
        end)

        it("should handle Celestial quests for zhTW", function()
            l10n.GetUILocale = function() return "zhTW" end
            QuestieDB.GetQuestTagInfo = function() return 294, "天尊" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60C] ", levelString)
        end)

        it("should handle Celestial quests for koKR", function()
            l10n.GetUILocale = function() return "koKR" end
            QuestieDB.GetQuestTagInfo = function() return 294, "천신" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60C] ", levelString)
        end)

        it("should handle Celestial quests for ruRU", function()
            l10n.GetUILocale = function() return "ruRU" end
            QuestieDB.GetQuestTagInfo = function() return 294, "Небожители" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60C] ", levelString)
        end)

        it("should handle unknown quests", function()
            QuestieDB.GetQuestTagInfo = function() return 999, "Unknown" end

            local levelString = QuestieLib:GetLevelString(QUEST_ID, 60)

            assert.are_same("[60U] ", levelString)
        end)
    end)

    describe("IsObjectiveDataLoaded", function()
        local originalMonstersKilled, originalOptionalTemplate
        local debugMock

        before_each(function()
            originalMonstersKilled = _G.QUEST_MONSTERS_KILLED
            originalOptionalTemplate = _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s（可选）"
            _G.QUEST_MONSTERS_KILLED = "%2$d/%3$d %1$s slain"
            debugMock = stub(Questie, "Debug")
            dofile("Modules/Libs/QuestieLib.lua")
        end)

        after_each(function()
            debugMock:revert()
            _G.QUEST_MONSTERS_KILLED = originalMonstersKilled
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = originalOptionalTemplate
        end)

        it("diagnoses a trailing-space heuristic rejection with the quoted original optional row", function()
            local objective = {text = "Read the book. （可选）", type = "event"}

            assert.is_false(QuestieLib.IsObjectiveDataLoaded(objective))
            assert.spy(debugMock).was.called_with(Questie.DEBUG_DEVELOP,
                "[QuestieLib.IsObjectiveDataLoaded] Rejected trailing ASCII space:", '"Read the book. （可选）"')
            assert.spy(debugMock).was.called(1)
        end)

        it("diagnoses a triple-space heuristic rejection with the quoted original row", function()
            local objective = {text = "Destroy   objects", type = "event"}

            assert.is_false(QuestieLib.IsObjectiveDataLoaded(objective))
            assert.spy(debugMock).was.called_with(Questie.DEBUG_DEVELOP,
                "[QuestieLib.IsObjectiveDataLoaded] Rejected triple ASCII spaces:", '"Destroy   objects"')
            assert.spy(debugMock).was.called(1)
        end)

        it("keeps ordinary leading-space missing names quiet even with trailing spaces", function()
            assert.is_false(QuestieLib.IsObjectiveDataLoaded({text = " : 0/1 ", type = "item"}))
            assert.spy(debugMock).was.not_called()
        end)

        it("keeps empty parsed names quiet even with triple and trailing spaces", function()
            assert.is_false(QuestieLib.IsObjectiveDataLoaded({text = "0/6   slain ", type = "monster"}))
            assert.spy(debugMock).was.not_called()
        end)

        it("keeps accepted rows quiet", function()
            assert.is_true(QuestieLib.IsObjectiveDataLoaded({text = "4/6 Roiling  Winds destroyed", type = "monster"}))
            assert.spy(debugMock).was.not_called()
        end)

        local cases = {
            {name = "missing text", type = "monster", loaded = false},
            {name = "missing type", text = "Read the book.", loaded = false},
            {name = "empty placeholder without a type", text = "", loaded = true},
            {name = "optional label without an instruction", text = "（可选）", type = "event", loaded = false},
            {name = "loaded optional instruction", text = "Read the book.（可选）", type = "event", loaded = true},
            {name = "leading-space placeholder", text = " : 0/1", type = "item", loaded = false},
            {name = "trailing-space placeholder", text = "0/1  ", type = "item", loaded = false},
            {name = "log instruction with a leading space", text = " Return the book.", type = "log", loaded = true},
            {name = "log instruction with a trailing space", text = "Return the book. ", type = "log", loaded = true},
            {name = "whitespace-only log instruction", text = " ", type = "log", loaded = false},
            {name = "triple spaces in a log instruction", text = "Bring   to Smith Mathiel.", type = "log", loaded = false},
            {name = "empty parsed name without triple spaces", text = "0/6 \t slain", type = "monster", loaded = false},
            {name = "unknown English suffix", text = "0/6   destroyed", type = "monster", loaded = false},
            {name = "unknown UTF-8 suffix", text = "0/6   已摧毁", type = "monster", loaded = false},
            {name = "triple spaces without a counter", text = "Destroy   objects", type = "event", loaded = false},
            {name = "loaded English wording", text = "4/6 Roiling Winds destroyed", type = "monster", loaded = true},
            {name = "loaded UTF-8 wording", text = "4/6 烈风已摧毁", type = "monster", loaded = true},
            {name = "double interior spaces", text = "4/6 Roiling  Winds destroyed", type = "monster", loaded = true},
            {name = "unknown objective type", text = "Read the book.", type = "futureType", loaded = true},
        }
        for _, case in ipairs(cases) do
            it("validates " .. case.name .. " without modifying the row", function()
                local objective = {text = case.text, type = case.type}

                assert.are.equal(case.loaded, QuestieLib.IsObjectiveDataLoaded(objective))
                assert.are.same({text = case.text, type = case.type}, objective)
            end)
        end
    end)

    describe("GetLoadedQuestObjectives", function()
        local originalHaveQuestData
        local originalGetQuestObjectives
        local objectives

        before_each(function()
            originalHaveQuestData = _G.HaveQuestData
            originalGetQuestObjectives = C_QuestLog.GetQuestObjectives
            objectives = {{text = "Wolf slain: 0/1", type = "monster"}}
            _G.HaveQuestData = function() return true end
            C_QuestLog.GetQuestObjectives = spy.new(function() return objectives end)
        end)

        after_each(function()
            _G.HaveQuestData = originalHaveQuestData
            C_QuestLog.GetQuestObjectives = originalGetQuestObjectives
        end)

        it("should return loaded rows in a new table without modifying Blizzard's table", function()
            local result = QuestieLib.GetLoadedQuestObjectives(QUEST_ID)

            assert.are_not.equal(objectives, result)
            assert.equals(objectives[1], result[1])
            assert.same({{text = "Wolf slain: 0/1", type = "monster"}}, objectives)
            assert.spy(C_QuestLog.GetQuestObjectives).was.called_with(QUEST_ID)
        end)

        it("skips empty text regardless of type or counts and preserves the remaining indices", function()
            objectives = {
                {text = "", type = "event", numFulfilled = 0, numRequired = 0, finished = false},
                {text = "Wolf slain: 0/1", type = "monster"},
                {text = "", type = "item", numFulfilled = 3, numRequired = 5, finished = false},
                {text = "Follow the apparition.", type = "futureType"},
            }

            local result = QuestieLib.GetLoadedQuestObjectives(QUEST_ID)

            assert.same({
                [2] = {text = "Wolf slain: 0/1", type = "monster"},
                [4] = {text = "Follow the apparition.", type = "futureType"},
            }, result)
            assert.equals(objectives[2], result[2])
            assert.equals(objectives[4], result[4])
            assert.same({text = "", type = "event", numFulfilled = 0, numRequired = 0, finished = false}, objectives[1])
            assert.same({text = "", type = "item", numFulfilled = 3, numRequired = 5, finished = false}, objectives[3])
        end)

        it("returns a loaded empty result when every row has empty text, even without a type", function()
            objectives = {{text = "", type = "event", finished = false}, {text = ""}}

            assert.same({}, QuestieLib.GetLoadedQuestObjectives(QUEST_ID))
        end)

        it("should prime missing quest data and return nil", function()
            _G.HaveQuestData = function() return false end

            assert.is_nil(QuestieLib.GetLoadedQuestObjectives(QUEST_ID))
            assert.spy(C_QuestLog.GetQuestObjectives).was.called_with(QUEST_ID)
        end)

        it("should return nil when the objective array is unavailable", function()
            objectives = nil

            assert.is_nil(QuestieLib.GetLoadedQuestObjectives(QUEST_ID))
        end)

        it("should return nil rather than a partially loaded array", function()
            objectives[2] = {text = " : 0/1", type = "item"}

            assert.is_nil(QuestieLib.GetLoadedQuestObjectives(QUEST_ID))
        end)

        it("should reject a Forever objective with a missing name after the counter", function()
            objectives[2] = {text = "0/8  ", type = "item", objectiveType = 1}

            assert.is_nil(QuestieLib.GetLoadedQuestObjectives(QUEST_ID))
        end)

        local unknownSuffixes = {
            {name = "English", missing = "0/6   destroyed", loaded = "4/6 Roiling Winds destroyed"},
            {name = "UTF-8", missing = "0/6   已摧毁", loaded = "4/6 烈风已摧毁"},
        }
        for _, case in ipairs(unknownSuffixes) do
            it("rejects triple-space placeholders with an unknown " .. case.name .. " suffix until the name loads", function()
                objectives = {{text = case.missing, type = "monster"}}

                assert.is_nil(QuestieLib.GetLoadedQuestObjectives(QUEST_ID))
                assert.are.equal(case.missing, objectives[1].text)

                objectives[1].text = case.loaded
                local result = QuestieLib.GetLoadedQuestObjectives(QUEST_ID)

                assert.are.equal(objectives[1], result[1])
                assert.are.equal(case.loaded, result[1].text)
            end)
        end

        it("preserves single and double spaces in loaded text", function()
            objectives = {{text = "4/6 Roiling  Winds destroyed", type = "monster"}}

            local result = QuestieLib.GetLoadedQuestObjectives(QUEST_ID)

            assert.are.equal("4/6 Roiling  Winds destroyed", result[1].text)
        end)

        it("should preserve loaded Forever text and numeric objective types", function()
            objectives = {
                {text = "0/10 Kobold Vermin slain", type = "monster", objectiveType = 0},
                {text = "0/1 Garrick's Head", type = "item", objectiveType = 1},
                {text = "0/1 Shut off Main Control Valve", type = "object", objectiveType = 2},
                {text = "Scout through the Jasperlode Mine", type = "event", objectiveType = 10},
                {text = "Return the book to Brother Paxton.", type = "log"},
            }

            local result = QuestieLib.GetLoadedQuestObjectives(QUEST_ID)

            assert.are_not.equal(objectives, result)
            assert.same({
                {text = "0/10 Kobold Vermin slain", type = "monster", objectiveType = 0},
                {text = "0/1 Garrick's Head", type = "item", objectiveType = 1},
                {text = "0/1 Shut off Main Control Valve", type = "object", objectiveType = 2},
                {text = "Scout through the Jasperlode Mine", type = "event", objectiveType = 10},
                {text = "Return the book to Brother Paxton.", type = "log"},
            }, result)
        end)

        it("should accept a loaded quest with no objectives", function()
            objectives = {}

            assert.same({}, QuestieLib.GetLoadedQuestObjectives(QUEST_ID))
        end)
    end)

    describe("IsObjectiveOptional", function()
        local originalOptionalDescription

        before_each(function()
            originalOptionalDescription = _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (Optional)"
        end)

        after_each(function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = originalOptionalDescription
        end)

        -- Templates: https://www.townlong-yak.com/framexml/live/Helix/GlobalStrings.lua/EN
        -- Other locale endpoints: CN, BR, DE, ES, FR, IT, KR, MX, RU, TW.
        -- Counted fixtures use their QUEST_MONSTERS_KILLED formats and the sourced NPC names
        -- documented in docs/tracker-objective-text.md. These are constructed strings, not live captures.
        -- French uses a non-breaking space (\194\160) and the expanded plural form of |4...;.
        local localizedCases = {
            {locale = "enUS", template = "%s (Optional)",
                counted = "2/5 Mangy Wolf slain (Optional)", uncounted = "Mangy Wolf slain (Optional)",
                unlabelled = "2/5 Mangy Wolf slain", misplaced = "(Optional) Mangy Wolf slain"},
            {locale = "zhCN", template = "%s（可选）",
                counted = "2/5 消灭长鼻野猪（可选）", uncounted = "消灭长鼻野猪（可选）",
                unlabelled = "2/5 消灭长鼻野猪", misplaced = "（可选）消灭长鼻野猪"},
            {locale = "ptBR", template = "%s (Opcional)",
                counted = "2/5 Fuçalonga (Opcional)", uncounted = "Fuçalonga (Opcional)",
                unlabelled = "2/5 Fuçalonga", misplaced = "(Opcional) Fuçalonga"},
            {locale = "deDE", template = "(Optional) %s",
                counted = "(Optional) Räudiger Wolf getötet: 2/5", uncounted = "(Optional) Räudiger Wolf getötet",
                unlabelled = "Räudiger Wolf getötet: 2/5", misplaced = "Räudiger Wolf getötet (Optional)"},
            {locale = "esES", template = "(Opcional) %s",
                counted = "(Opcional) Jabalí colmillopétreo: 2/5", uncounted = "(Opcional) Jabalí colmillopétreo",
                unlabelled = "Jabalí colmillopétreo: 2/5", misplaced = "Jabalí colmillopétreo (Opcional)"},
            {locale = "frFR", template = "%s (optionnel)",
                counted = "Vide-gousset défias\194\160: 2/5 personnages tués (optionnel)",
                uncounted = "Vide-gousset défias personnages tués (optionnel)",
                unlabelled = "Vide-gousset défias\194\160: 2/5 personnages tués", misplaced = "(optionnel) Vide-gousset défias"},
            {locale = "itIT", template = "%s (Facoltativo)",
                counted = "2/5 Boccalarga (Facoltativo)", uncounted = "Boccalarga (Facoltativo)",
                unlabelled = "2/5 Boccalarga", misplaced = "(Facoltativo) Boccalarga"},
            {locale = "koKR", template = "%s (선택)",
                counted = "2/5 데피아즈단 소매치기 처치 (선택)", uncounted = "데피아즈단 소매치기 처치 (선택)",
                unlabelled = "2/5 데피아즈단 소매치기 처치", misplaced = "(선택) 데피아즈단 소매치기 처치"},
            {locale = "esMX", template = "%s (Opcional)",
                counted = "2/5 Jabalí Colmipétreo (Opcional)", uncounted = "Jabalí Colmipétreo (Opcional)",
                unlabelled = "2/5 Jabalí Colmipétreo", misplaced = "(Opcional) Jabalí Colmipétreo"},
            {locale = "ruRU", template = "%s (необязательно)",
                counted = "Вепрь-камнеклык – убито: 2/5 (необязательно)", uncounted = "Вепрь-камнеклык – убито (необязательно)",
                unlabelled = "Вепрь-камнеклык – убито: 2/5", misplaced = "(необязательно) Вепрь-камнеклык – убито"},
            {locale = "zhTW", template = "%s（非必要）",
                counted = "2/5 殺死長鼻野豬（非必要）", uncounted = "殺死長鼻野豬（非必要）",
                unlabelled = "2/5 殺死長鼻野豬", misplaced = "（非必要）殺死長鼻野豬"},
        }
        for _, case in ipairs(localizedCases) do
            it("recognizes the " .. case.locale .. " GlobalStrings label only in its native position", function()
                _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = case.template

                assert.is_true(QuestieLib.IsObjectiveOptional(case.counted))
                assert.is_true(QuestieLib.IsObjectiveOptional(case.uncounted))
                assert.is_false(QuestieLib.IsObjectiveOptional(case.unlabelled))
                assert.is_false(QuestieLib.IsObjectiveOptional(case.misplaced))
            end)
        end

        it("matches nothing on clients without the optional label", function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = nil

            assert.is_false(QuestieLib.IsObjectiveOptional("Mangy Wolf slain (Optional)"))
        end)

        it("recognizes the optional label with or without progress counts", function()
            assert.is_true(QuestieLib.IsObjectiveOptional("0/1 Listen to Alvarion Windfield's Story (Optional)"))
            assert.is_true(QuestieLib.IsObjectiveOptional("Listen to Alvarion Windfield's Story (Optional)"))
        end)

        it("rejects unlabelled text and a label that does not end the objective", function()
            assert.is_false(QuestieLib.IsObjectiveOptional("0/1 Listen to Alvarion Windfield's Story"))
            assert.is_false(QuestieLib.IsObjectiveOptional("Listen to the Optional Story"))
            assert.is_false(QuestieLib.IsObjectiveOptional("Listen (Optional) to the story"))
            assert.is_false(QuestieLib.IsObjectiveOptional(""))
        end)

        it("matches localized prefix labels only at the start", function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "(Optional) %s"

            assert.is_true(QuestieLib.IsObjectiveOptional("(Optional) Listen to the story"))
            assert.is_false(QuestieLib.IsObjectiveOptional("Listen (Optional) to the story"))
        end)

        it("preserves UTF-8 text and full-width punctuation", function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s（可选）"

            assert.is_true(QuestieLib.IsObjectiveOptional("聆听故事（可选）"))
            assert.is_false(QuestieLib.IsObjectiveOptional("聆听故事(可选)"))
        end)

        it("treats Lua pattern characters in the label literally", function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s [Optional].()+-*?^$%"

            assert.is_true(QuestieLib.IsObjectiveOptional("Listen [Optional].()+-*?^$%"))
            assert.is_false(QuestieLib.IsObjectiveOptional("Listen [Optional]X()+-*?^$%"))
        end)

        it("replaces every string placeholder with an arbitrary-text match", function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (Optional) %s"

            assert.is_true(QuestieLib.IsObjectiveOptional("Listen (Optional) to the story"))
            assert.is_true(QuestieLib.IsObjectiveOptional(" (Optional) "))
            assert.is_false(QuestieLib.IsObjectiveOptional("Listen to the story"))
        end)
    end)

    describe("client objective wording", function()
        local originalHaveQuestData, originalGetQuestObjectives, originalItemsNeeded, originalMonstersKilled
        local objectives
        local cases = {
            {name = "Classic item", itemFormat = "%s: %d/%d", monsterFormat = "%s slain: %d/%d",
                type = "item", missing = " : 0/8", loaded = "item: 0/8", expected = "item"},
            {name = "Forever item", itemFormat = "%2$d/%3$d %1$s", monsterFormat = "%2$d/%3$d %1$s slain",
                type = "item", missing = "0/8  ", loaded = "0/8 item", expected = "item"},
            {name = "Forever monster", itemFormat = "%2$d/%3$d %1$s", monsterFormat = "%2$d/%3$d %1$s slain",
                type = "monster", missing = "0/8   slain", loaded = "0/8 Wolf slain", expected = "Wolf"},
        }

        before_each(function()
            originalHaveQuestData = _G.HaveQuestData
            originalGetQuestObjectives = C_QuestLog.GetQuestObjectives
            originalItemsNeeded, originalMonstersKilled = _G.QUEST_ITEMS_NEEDED, _G.QUEST_MONSTERS_KILLED
            _G.HaveQuestData = function() return true end
            C_QuestLog.GetQuestObjectives = function() return objectives end
        end)

        after_each(function()
            _G.HaveQuestData = originalHaveQuestData
            C_QuestLog.GetQuestObjectives = originalGetQuestObjectives
            _G.QUEST_ITEMS_NEEDED, _G.QUEST_MONSTERS_KILLED = originalItemsNeeded, originalMonstersKilled
        end)

        for _, case in ipairs(cases) do
            it("waits for the missing name in " .. case.name .. " wording and extracts it once loaded", function()
                _G.QUEST_ITEMS_NEEDED, _G.QUEST_MONSTERS_KILLED = case.itemFormat, case.monsterFormat
                dofile("Modules/Libs/QuestieLib.lua")
                -- These are literal client responses. Do not trim the placeholder whitespace in the fixture.
                objectives = {{text = case.missing, type = case.type, numFulfilled = 0, numRequired = 8, finished = false}}
                assert.are.equal("", QuestieLib.TrimObjectiveText(case.missing, case.type))
                assert.is_nil(QuestieLib.GetLoadedQuestObjectives(QUEST_ID))

                objectives[1].text = case.loaded
                assert.are.same(objectives, QuestieLib.GetLoadedQuestObjectives(QUEST_ID))
                assert.are.equal(case.expected, QuestieLib.TrimObjectiveText(case.loaded, case.type))
            end)
        end
    end)

    describe("ContinueOnQuestObjectivesLoad", function()
        local ThreadLib
        local originalThread
        local originalHaveQuestData
        local originalGetQuestObjectives
        local originalQuestMonstersKilled
        local thread
        local timer
        local callback
        local objectives

        local function Tick()
            local success, err = coroutine.resume(thread)
            assert.is_true(success, err)
        end

        before_each(function()
            ThreadLib = QuestieLoader:ImportModule("ThreadLib")
            originalThread = ThreadLib.Thread
            originalHaveQuestData = _G.HaveQuestData
            originalGetQuestObjectives = _G.C_QuestLog.GetQuestObjectives
            originalQuestMonstersKilled = _G.QUEST_MONSTERS_KILLED
            timer = {}
            ThreadLib.Thread = spy.new(function(body, delay)
                assert.are_same(0.2, delay)
                thread = coroutine.create(body)
                return timer, thread
            end)
            objectives = {{text = "Wolf slain: 0/1", type = "monster"}}
            _G.HaveQuestData = function() return true end
            _G.C_QuestLog.GetQuestObjectives = spy.new(function() return objectives end)
            callback = spy.new(function() end)
        end)

        after_each(function()
            ThreadLib.Thread = originalThread
            _G.HaveQuestData = originalHaveQuestData
            _G.C_QuestLog.GetQuestObjectives = originalGetQuestObjectives
            _G.QUEST_MONSTERS_KILLED = originalQuestMonstersKilled
        end)

        it("should deliver ready data on the first tick, not synchronously", function()
            local returnedTimer, returnedThread = QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)

            assert.equals(timer, returnedTimer)
            assert.equals(thread, returnedThread)
            assert.spy(callback).was.not_called()
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.not_called()

            Tick()

            assert.spy(callback).was.called(1)
            assert.spy(callback).was.called_with(objectives)
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called_with(QUEST_ID)
            assert.equals("dead", coroutine.status(thread))
        end)

        it("reports a polling exception through ThreadLib without invoking the timeout fallback", function()
            local onTimeout, onError = spy.new(function() end), spy.new(function() end)
            _G.C_QuestLog.GetQuestObjectives = function() error("read failed", 0) end
            ---@param body fun()
            ---@param _delay number
            ---@param _message string?
            ---@param _done function?
            ---@param reportError fun(err: any)
            ThreadLib.Thread = function(body, _delay, _message, _done, reportError)
                local ok, err = coroutine.resume(coroutine.create(body))
                if not ok then reportError(err) end
            end

            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback, onTimeout, nil, onError)

            assert.spy(onError).was.called_with("read failed")
            assert.spy(onTimeout).was.not_called()
            assert.spy(callback).was.not_called()
        end)

        it("should return cancellation handles while loading and deliver the result once ready", function()
            objectives = nil
            local returnedTimer, returnedThread = QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)

            assert.are.equal(timer, returnedTimer)
            assert.are.equal(thread, returnedThread)
            Tick()
            assert.spy(callback).was.not_called()

            objectives = {{text = "Wolf slain: 0/1", type = "monster"}}
            Tick()

            assert.spy(callback).was.called(1)
            assert.spy(callback).was.called_with(objectives)
            assert.are_same("dead", coroutine.status(thread))
        end)

        local incompleteObjectives = {
            {name = "missing text", objective = {type = "item"}},
            {name = "leading-space text", objective = {text = " : 0/1", type = "item"}},
            {name = "missing type", objective = {text = "Item: 0/1"}},
            {name = "triple-space text with an unknown suffix", objective = {text = "0/6   destroyed", type = "monster"}},
        }
        for _, case in ipairs(incompleteObjectives) do
            it("should refetch all objectives when a later objective has " .. case.name, function()
                objectives[2] = {text = "", type = "event", finished = false}
                objectives[3] = case.objective
                QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)
                Tick()
                assert.spy(callback).was.not_called()

                objectives = {
                    {text = "Wolf slain: 1/1", type = "monster"},
                    {text = "Item: 0/1", type = "item"},
                }
                Tick()

                assert.spy(callback).was.called(1)
                assert.spy(callback).was.called_with(objectives)
                assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called(2)
                assert.are_same("dead", coroutine.status(thread))
            end)
        end

        it("should wait for a Forever objective name before calling back", function()
            objectives = {{text = "0/1  ", type = "item", objectiveType = 1}}
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)
            Tick()
            assert.spy(callback).was.not_called()

            objectives = {{text = "0/1 Garrick's Head", type = "item", objectiveType = 1}}
            Tick()

            assert.spy(callback).was.called(1)
            assert.spy(callback).was.called_with({{text = "0/1 Garrick's Head", type = "item", objectiveType = 1}})
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called(2)
            assert.are_same("dead", coroutine.status(thread))
        end)

        it("should wait for a Forever monster name even when the slain suffix is loaded", function()
            _G.QUEST_MONSTERS_KILLED = "%2$d/%3$d %1$s slain"
            dofile("Modules/Libs/QuestieLib.lua")
            objectives = {{text = "0/15   slain", type = "monster", objectiveType = 0}}
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)
            Tick()
            assert.spy(callback).was.not_called()

            objectives = {{text = "0/15 Defias Trapper slain", type = "monster", objectiveType = 0}}
            Tick()

            assert.spy(callback).was.called(1)
            assert.spy(callback).was.called_with({{text = "0/15 Defias Trapper slain", type = "monster", objectiveType = 0}})
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called(2)
            assert.are_same("dead", coroutine.status(thread))
        end)

        it("succeeds on the first tick with empty rows filtered out and original indices intact", function()
            objectives = {
                {text = "", type = "event", numFulfilled = 0, numRequired = 0, finished = false},
                {text = "Wolf slain: 0/1", type = "monster"},
            }
            local onFailure = spy.new(function() end)
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback, onFailure)
            assert.spy(callback).was.not_called()

            Tick()

            assert.spy(callback).was.called(1)
            assert.spy(callback).was.called_with({[2] = {text = "Wolf slain: 0/1", type = "monster"}})
            assert.spy(onFailure).was.not_called()
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called(1)
            assert.equals("dead", coroutine.status(thread))
        end)

        it("calls onSuccess with an empty result rather than timing out on permanently empty rows", function()
            objectives = {{text = "", type = "event", numFulfilled = 0, numRequired = 0, finished = false}}
            local onFailure = spy.new(function() end)
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback, onFailure)

            Tick()

            assert.spy(callback).was.called_with({})
            assert.spy(onFailure).was.not_called()
            assert.equals("dead", coroutine.status(thread))
        end)

        it("should retry nil API results", function()
            objectives = nil
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)
            Tick()
            assert.spy(callback).was.not_called()

            objectives = {{text = "Wolf slain: 0/1", type = "monster"}}
            Tick()
            assert.spy(callback).was.called_with(objectives)
        end)

        it("should prime objectives while quest data is missing and accept a loaded quest with no objectives", function()
            objectives = {}
            _G.HaveQuestData = function() return false end
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)
            Tick()
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called_with(QUEST_ID)
            assert.spy(callback).was.not_called()

            _G.HaveQuestData = function() return true end
            Tick()
            assert.spy(callback).was.called_with({})
            assert.are_same("dead", coroutine.status(thread))
        end)

        it("should stop after 20 unsuccessful attempts without calling back", function()
            objectives = {{type = "event"}}
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)
            for _ = 1, 20 do
                Tick()
            end

            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called(20)
            assert.spy(callback).was.not_called()
            assert.are_same("dead", coroutine.status(thread))
        end)

        it("should call onFailure when a non-empty row stays unloaded even alongside ignored empty rows", function()
            objectives = {{text = "", type = "event"}, {type = "event"}}
            local onFailure = spy.new(function() end)
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback, onFailure)
            for _ = 1, 20 do
                Tick()
            end

            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called(20)
            assert.spy(callback).was.not_called()
            assert.spy(onFailure).was.called(1)
            assert.are_same("dead", coroutine.status(thread))
        end)

        it("should still call back if objectives load on the twentieth attempt", function()
            objectives = nil
            QuestieLib.ContinueOnQuestObjectivesLoad(QUEST_ID, callback)
            for _ = 1, 19 do
                Tick()
            end
            assert.spy(callback).was.not_called()

            objectives = {{text = "Wolf slain: 0/1", type = "monster"}}
            Tick()

            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.called(20)
            assert.spy(callback).was.called_with(objectives)
            assert.are_same("dead", coroutine.status(thread))
        end)
    end)

    describe("RepairMissingItemNames", function()
        ---@type QuestieCorrections
        local QuestieCorrections
        local loadCallbacks
        -- Deferred publishes captured from C_Timer.After; the test decides when the frame ends.
        local scheduledPublishes
        -- Rows of each SetCorrection call, copied at call time: the module publishes one live
        -- table, so a reference would show the final content for every call.
        local publishedRows

        ---Runs and clears every captured deferred publish, as the next frame would.
        local function _NextFrame()
            local publishes = scheduledPublishes
            scheduledPublishes = {}
            for _, publish in ipairs(publishes) do
                publish()
            end
        end

        before_each(function()
            loadCallbacks = {}
            scheduledPublishes = {}
            publishedRows = {}
            _G.C_Timer = {
                After = function(_, callback)
                    table.insert(scheduledPublishes, callback)
                end,
            }
            QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
            QuestieCorrections.SetCorrection = spy.new(function(_, _, rows)
                local snapshot = {}
                for itemId, row in pairs(rows) do
                    snapshot[itemId] = {[1] = row[1]}
                end
                table.insert(publishedRows, snapshot)
            end)
            QuestieDB.itemKeys = {name = 1}
            QuestieDB.ItemPointers = {[5] = true}
            QuestieDB.GetQuest = function()
                return {
                    ObjectiveData = {
                        {Type = "item", Id = 5},
                        {Type = "item", Id = 999},
                        {Type = "monster", Id = 30},
                    },
                }
            end
            _G.Item = {
                CreateFromItemID = spy.new(function(_, itemId)
                    return {
                        ContinueOnItemLoad = function(_, callback)
                            loadCallbacks[itemId] = callback
                        end,
                        GetItemName = function()
                            return "Loaded " .. itemId
                        end,
                    }
                end),
            }
        end)

        after_each(function()
            _G.Item = nil
            _G.C_Timer = nil
        end)

        it("requests only the objective Items missing from the composed database", function()
            QuestieLib.RepairMissingItemNames(QUEST_ID)

            assert.spy(Item.CreateFromItemID).was.called(1)
            assert.spy(Item.CreateFromItemID).was.called_with(Item, 999)
            assert.spy(QuestieCorrections.SetCorrection).was.not_called()
        end)

        it("publishes the RuntimeItemRepair slot with a name-only row on the frame after the client load completes", function()
            QuestieLib.RepairMissingItemNames(QUEST_ID)

            loadCallbacks[999]()
            assert.spy(QuestieCorrections.SetCorrection).was.not_called()

            _NextFrame()

            assert.spy(QuestieCorrections.SetCorrection).was.called_with("Item", "RuntimeItemRepair", {[999] = {[1] = "Loaded 999"}})
        end)

        it("coalesces every Item loaded in one frame into a single publish of the whole slot", function()
            QuestieDB.GetQuest = function()
                return {
                    ObjectiveData = {
                        {Type = "item", Id = 999},
                        {Type = "item", Id = 1000},
                        {Type = "item", Id = 1001},
                    },
                }
            end

            QuestieLib.RepairMissingItemNames(QUEST_ID)
            loadCallbacks[999]()
            loadCallbacks[1000]()
            loadCallbacks[1001]()
            _NextFrame()

            assert.spy(QuestieCorrections.SetCorrection).was.called(1)
            assert.spy(QuestieCorrections.SetCorrection).was.called_with("Item", "RuntimeItemRepair",
                {[999] = {[1] = "Loaded 999"}, [1000] = {[1] = "Loaded 1000"}, [1001] = {[1] = "Loaded 1001"}})
        end)

        it("publishes again, with every repair so far, for an Item loaded after the frame ended", function()
            QuestieDB.GetQuest = function()
                return {
                    ObjectiveData = {
                        {Type = "item", Id = 999},
                        {Type = "item", Id = 1000},
                    },
                }
            end

            QuestieLib.RepairMissingItemNames(QUEST_ID)
            loadCallbacks[999]()
            _NextFrame()
            loadCallbacks[1000]()
            _NextFrame()

            assert.are_same({
                {[999] = {[1] = "Loaded 999"}},
                {[999] = {[1] = "Loaded 999"}, [1000] = {[1] = "Loaded 1000"}},
            }, publishedRows)
        end)

        it("treats a repeated client callback with an unchanged name as a no-op and schedules nothing", function()
            QuestieLib.RepairMissingItemNames(QUEST_ID)
            loadCallbacks[999]()
            _NextFrame()

            QuestieLib.RepairMissingItemNames(QUEST_ID)
            loadCallbacks[999]()

            assert.are_same(0, #scheduledPublishes)
            assert.spy(QuestieCorrections.SetCorrection).was.called(1)
        end)

        it("ignores a nil Item name from the client", function()
            _G.Item.CreateFromItemID = spy.new(function(_, itemId)
                return {
                    ContinueOnItemLoad = function(_, callback)
                        loadCallbacks[itemId] = callback
                    end,
                    GetItemName = function()
                        return nil
                    end,
                }
            end)

            QuestieLib.RepairMissingItemNames(QUEST_ID)
            loadCallbacks[999]()
            _NextFrame()

            assert.spy(QuestieCorrections.SetCorrection).was.not_called()
        end)

        it("does nothing for a quest without objective data", function()
            QuestieDB.GetQuest = function() return nil end

            QuestieLib.RepairMissingItemNames(QUEST_ID)

            assert.spy(Item.CreateFromItemID).was.not_called()
        end)
    end)

    describe("DidDailyResetHappenSinceLastLogin", function()
        it("should return true when last login is not set", function()
            _G.GetRealmName = function() return "Ook Ook" end
            Questie.db.global.lastKnownDailyReset = {}

            local result = QuestieLib.DidDailyResetHappenSinceLastLogin()

            assert.is_true(result)
        end)

        it("should return true when the server time exceeds the last know daily reset", function()
            _G.GetRealmName = function() return "Ook Ook" end
            Questie.db.global.lastKnownDailyReset = {["Ook Ook"] = 1765833265}

            _G.GetServerTime = function() return 2000000000 end

            local result = QuestieLib.DidDailyResetHappenSinceLastLogin()

            assert.is_true(result)
        end)

        it("should return false when the server time did not exceed the last know daily reset", function()
            _G.GetRealmName = function() return "Ook Ook" end
            Questie.db.global.lastKnownDailyReset = {["Ook Ook"] = 1765833265}

            _G.GetServerTime = function() return 1500000000 end

            local result = QuestieLib.DidDailyResetHappenSinceLastLogin()

            assert.is_false(result)
        end)
    end)

    describe("GetRankMarkup", function()
        it("should give the silver dragon to rares, the gold one to elites and bosses, and nothing to others", function()
            local SILVER, GOLD = "|A:nameplates-icon-elite-silver:14:14:0:0|a", "|A:nameplates-icon-elite-gold:14:14:0:0|a"

            assert.are_same({GOLD, SILVER, GOLD, SILVER}, {
                QuestieLib.GetRankMarkup(1), QuestieLib.GetRankMarkup(2), QuestieLib.GetRankMarkup(3), QuestieLib.GetRankMarkup(4),
            })
            assert.are_same({}, {QuestieLib.GetRankMarkup(0), QuestieLib.GetRankMarkup(5), QuestieLib.GetRankMarkup(6), QuestieLib.GetRankMarkup(nil)})
        end)
    end)

    describe("FormatDropRate", function()
        it("should show fewer decimals the more common a drop is, and never round a rare one to 0", function()
            assert.are_same({"47", "10", "9.5", "2.0", "1.25", "0.01", "0.005"}, {
                QuestieLib.FormatDropRate(47.254), QuestieLib.FormatDropRate(10), QuestieLib.FormatDropRate(9.54),
                QuestieLib.FormatDropRate(2), QuestieLib.FormatDropRate(1.254), QuestieLib.FormatDropRate(0.01),
                QuestieLib.FormatDropRate(0.005),
            })
        end)
    end)

    describe("FormatDate", function()
        local originalDate, utcOffset

        before_each(function()
            -- The expected strings are Central European time (UTC+1), whatever timezone the machine runs in.
            originalDate = _G.date
            utcOffset = 3600
            _G.date = function(format, timestamp) return os.date("!" .. format, timestamp + utcOffset) end
        end)

        after_each(function()
            _G.date = originalDate
        end)

        it("should format date for enUS", function()
            l10n.GetUILocale = function() return "enUS" end
            _G.CALENDAR_WEEKDAY_NAMES = {"Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"January","February","March","April","May","June","July","August","September","October","November","December"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("Wednesday, February 18, 2026 at 19:35", formattedDate)
        end)

        it("should use the local timezone offset", function()
            utcOffset = -5 * 3600 -- UTC-5, 6 hours behind the Central European expectation in the other tests
            l10n.GetUILocale = function() return "enUS" end
            _G.CALENDAR_WEEKDAY_NAMES = {"Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"January","February","March","April","May","June","July","August","September","October","November","December"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("Wednesday, February 18, 2026 at 13:35", formattedDate)
        end)

        it("should format date for deDE", function()
            l10n.GetUILocale = function() return "deDE" end
            _G.CALENDAR_WEEKDAY_NAMES = {"Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("Mittwoch, 18. Februar 2026 um 19:35", formattedDate)
        end)

        it("should format date for esES", function()
            l10n.GetUILocale = function() return "esES" end
            _G.CALENDAR_WEEKDAY_NAMES = {"Domingo","Lunes","Martes","Miércoles","Jueves","Viernes","Sábado"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"Enero","Febrero","Marzo","Abril","Mayo","Junio","Julio","Agosto","Septiembre","Octubre","Noviembre","Diciembre"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("Miércoles, 18 de Febrero de 2026 a las 19:35", formattedDate)
        end)

        it("should format date for esMX", function()
            l10n.GetUILocale = function() return "esMX" end
            _G.CALENDAR_WEEKDAY_NAMES = {"Domingo","Lunes","Martes","Miércoles","Jueves","Viernes","Sábado"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"Enero","Febrero","Marzo","Abril","Mayo","Junio","Julio","Agosto","Septiembre","Octubre","Noviembre","Diciembre"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("Miércoles, 18 de Febrero de 2026 a las 19:35", formattedDate)
        end)

        it("should format date for frFR", function()
            l10n.GetUILocale = function() return "frFR" end
            _G.CALENDAR_WEEKDAY_NAMES = {"Dimanche","Lundi","Mardi","Mercredi","Jeudi","Vendredi","Samedi"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"Janvier","Février","Mars","Avril","Mai","Juin","Juillet","Août","Septembre","Octobre","Novembre","Décembre"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("Mercredi 18 Février 2026 à 19:35", formattedDate)
        end)

        it("should format date for koKR", function()
            l10n.GetUILocale = function() return "koKR" end
            _G.CALENDAR_WEEKDAY_NAMES = {"일요일","월요일","화요일","수요일","목요일","금요일","토요일"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"1월","2월","3월","4월","5월","6월","7월","8월","9월","10월","11월","12월"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("2026년 2월 18일 수요일 19:35", formattedDate)
        end)

        it("should format date for ptBR", function()
            l10n.GetUILocale = function() return "ptBR" end
            _G.CALENDAR_WEEKDAY_NAMES = {"Domingo","Segunda-feira","Terça-feira","Quarta-feira","Quinta-feira","Sexta-feira","Sábado"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"Janeiro","Fevereiro","Março","Abril","Maio","Junho","Julho","Agosto","Setembro","Outubro","Novembro","Dezembro"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            -- Match the exact output produced by the current formatter (keeps same assert style as other locale tests)
            assert.are_same("Quarta-feira, 18 de Fevereiro de 2026 às 19:35", formattedDate)
        end)

        it("should format date for ruRU", function()
            l10n.GetUILocale = function() return "ruRU" end
            _G.CALENDAR_WEEKDAY_NAMES = {"Воскресенье","Понедельник","Вторник","Среда","Четверг","Пятница","Суббота"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"января","февраля","марта","апреля","мая","июня","июля","августа","сентября","октября","ноября","декабря"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("Среда, 18 февраля 2026, 19:35", formattedDate)
        end)

        it("should format date for zhCN", function()
            l10n.GetUILocale = function() return "zhCN" end
            _G.CALENDAR_WEEKDAY_NAMES = {"星期日","星期一","星期二","星期三","星期四","星期五","星期六"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"1月","2月","3月","4月","5月","6月","7月","8月","9月","10月","11月","12月"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("2026年2月18日 星期三 19:35", formattedDate)
        end)

        it("should format date for zhTW", function()
            l10n.GetUILocale = function() return "zhTW" end
            _G.CALENDAR_WEEKDAY_NAMES = {"星期日","星期一","星期二","星期三","星期四","星期五","星期六"}
            _G.CALENDAR_FULLDATE_MONTH_NAMES = {"1月","2月","3月","4月","5月","6月","7月","8月","9月","10月","11月","12月"}

            local formattedDate = QuestieLib.FormatDate(1771439740)

            assert.are_same("2026年2月18日 星期三 19:35", formattedDate)
        end)
    end)

    describe("ReplaceObjectiveTextProgress", function()
        local cases = {
            {name = "leading Forever counter", text = "9/15 Windstone Cluster", expected = "3/12 Windstone Cluster"},
            {name = "trailing Classic counter", text = "Wolf slain: 9/15", expected = "Wolf slain: 3/12"},
            {name = "localized wording and spacing", text = "Wölfe besiegt :  9/15", expected = "Wölfe besiegt :  3/12"},
            {name = "full-width colon", text = "击败霍格：9/15", expected = "击败霍格：3/12"},
            {name = "UTF-8 leading wording", text = "9/15 击败霍格", expected = "3/12 击败霍格"},
            {name = "fraction inside Classic instruction", text = "Mix 1/2 potion: 9/15", expected = "Mix 1/2 potion: 3/12"},
            {name = "fraction inside Forever instruction", text = "9/15 Mix 1/2 potion.", expected = "3/12 Mix 1/2 potion."},
        }
        for _, case in ipairs(cases) do
            it("replaces only the " .. case.name, function()
                assert.equals(case.expected, QuestieLib.ReplaceObjectiveTextProgress(case.text, 3, 12))
            end)
        end

        it("supports zero progress without removing the instruction", function()
            assert.equals("0/1 Use the beacon", QuestieLib.ReplaceObjectiveTextProgress("1/1 Use the beacon", 0, 1))
        end)

        it("does not guess counters from instruction fractions or unrecognized layouts", function()
            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress("Use 1/2 of the potion", 3, 12))
            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress("Potion 1/2", 3, 12))
            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress("Use Walk on Air", 3, 12))
            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress("1/2", 3, 12))
        end)

        it("requires native text and numeric remote progress", function()
            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress(nil, 3, 12))
            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress("9/15 Cluster", nil, 12))
            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress("9/15 Cluster", 3, nil))
            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress("9/15 Cluster", "3", 12))
        end)
    end)

    describe("GetFullObjectiveText", function()
        it("extracts fallback wording without the Classic trailing counter", function()
            local rawObjectiveText = "Defeat Hogger: 0/1"

            local result = QuestieLib.GetFullObjectiveText(rawObjectiveText)

            assert.are_same("Defeat Hogger", result)
        end)

        it("extracts fallback wording with a full-width colon", function()
            local rawObjectiveText = "击败霍格：0/1"

            local result = QuestieLib.GetFullObjectiveText(rawObjectiveText)

            assert.are_same("击败霍格", result)
        end)

        it("extracts fallback wording without the Forever leading counter", function()
            assert.equals("Wolf slain", QuestieLib.GetFullObjectiveText("0/1 Wolf slain"))
        end)

        it("returns nil when the text has no recognized progress counter", function()
            assert.is_nil(QuestieLib.GetFullObjectiveText("Speak to: Thrall"))
        end)
    end)

    describe("optional objective progress wording", function()
        local originalOptionalTemplate

        before_each(function()
            originalOptionalTemplate = _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION
        end)

        after_each(function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = originalOptionalTemplate
        end)

        local cases = {
            {name = "Classic suffix", template = "%s (Optional)", text = "Wolf slain: 2/5 (Optional)",
                remote = "Wolf slain: 3/5 (Optional)", description = "Wolf slain (Optional)"},
            {name = "Forever suffix", template = "%s (Optional)", text = "2/5 Wolf slain (Optional)",
                remote = "3/5 Wolf slain (Optional)", description = "Wolf slain (Optional)"},

            {name = "literal pattern characters", template = "[%s]?", text = "[Wolf slain :  2/5]?",
                remote = "[Wolf slain :  3/5]?", description = "[Wolf slain ]?"},
        }
        for _, case in ipairs(cases) do
            it("preserves the " .. case.name .. " while replacing or removing only progress", function()
                _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = case.template

                assert.are.equal(case.remote, QuestieLib.ReplaceObjectiveTextProgress(case.text, 3, 5))
                assert.are.equal(case.description, QuestieLib.GetFullObjectiveText(case.text))
            end)
        end

        it("does not mistake an instruction fraction for optional objective progress", function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (Optional)"

            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress("Use 1/2 of the potion (Optional)", 3, 5))
            assert.is_nil(QuestieLib.GetFullObjectiveText("Use 1/2 of the potion (Optional)"))
        end)

        it("still handles ordinary counters on clients without an optional template", function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = nil

            assert.are.equal("Wolf slain: 3/5", QuestieLib.ReplaceObjectiveTextProgress("Wolf slain: 2/5", 3, 5))
            assert.are.equal("Wolf slain", QuestieLib.GetFullObjectiveText("Wolf slain: 2/5"))
        end)
    end)

    describe("French monster progress suffixes", function()
        local originalMonsterTemplate, originalOptionalTemplate

        before_each(function()
            originalMonsterTemplate = _G.QUEST_MONSTERS_KILLED
            originalOptionalTemplate = _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION
            -- https://www.townlong-yak.com/framexml/live/Helix/GlobalStrings.lua/FR
            -- Exact format, including the non-breaking space before the colon.
            _G.QUEST_MONSTERS_KILLED = "%1$s\194\160: %2$d/%3$d |4personnage tué:personnages tués;"
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (optionnel)"
        end)

        after_each(function()
            _G.QUEST_MONSTERS_KILLED = originalMonsterTemplate
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = originalOptionalTemplate
        end)

        it("supports the Classic and Era French format with and without an optional label", function()
            _G.QUEST_MONSTERS_KILLED = "%s tué\194\160: %d/%d"
            local text = "Vide-gousset défias tué\194\160: 2/5"
            local optionalText = "Vide-gousset défias tué\194\160: 2/5 (optionnel)"

            assert.are.equal("Vide-gousset défias tué\194\160: 3/5", QuestieLib.ReplaceObjectiveTextProgress(text, 3, 5))
            assert.are.equal("Vide-gousset défias tué\194\160", QuestieLib.GetFullObjectiveText(text))
            assert.are.equal("Vide-gousset défias tué\194\160: 3/5 (optionnel)",
                QuestieLib.ReplaceObjectiveTextProgress(optionalText, 3, 5))
            assert.are.equal("Vide-gousset défias tué\194\160 (optionnel)", QuestieLib.GetFullObjectiveText(optionalText))
        end)

        it("preserves plural wording and optional labels while replacing or removing progress", function()
            local text = "Vide-gousset défias\194\160: 2/5 personnages tués (optionnel)"

            assert.are.equal("Vide-gousset défias\194\160: 3/5 personnages tués (optionnel)",
                QuestieLib.ReplaceObjectiveTextProgress(text, 3, 5))
            assert.are.equal("Vide-gousset défias\194\160 personnages tués (optionnel)", QuestieLib.GetFullObjectiveText(text))
        end)

        it("recognizes the singular expansion without an optional label", function()
            local text = "Vide-gousset défias\194\160: 0/1 personnage tué"

            assert.are.equal("Vide-gousset défias\194\160: 1/1 personnage tué", QuestieLib.ReplaceObjectiveTextProgress(text, 1, 1))
            assert.are.equal("Vide-gousset défias\194\160 personnage tué", QuestieLib.GetFullObjectiveText(text))
        end)

        it("preserves unexpanded plural markup for the client to render", function()
            local text = "Vide-gousset défias\194\160: 2/5 |4personnage tué:personnages tués; (optionnel)"

            assert.are.equal("Vide-gousset défias\194\160: 3/5 |4personnage tué:personnages tués; (optionnel)",
                QuestieLib.ReplaceObjectiveTextProgress(text, 3, 5))
            assert.are.equal("Vide-gousset défias\194\160 |4personnage tué:personnages tués; (optionnel)",
                QuestieLib.GetFullObjectiveText(text))
        end)

        it("only recognizes suffixes declared by the client format", function()
            local text = "Vide-gousset défias\194\160: 2/5 créatures vaincues (optionnel)"

            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress(text, 3, 5))
            assert.is_nil(QuestieLib.GetFullObjectiveText(text))
        end)

        it("does not turn an instruction fraction into progress when the suffix matches", function()
            local text = "Utiliser 1/2 de la potion personnages tués (optionnel)"

            assert.is_nil(QuestieLib.ReplaceObjectiveTextProgress(text, 3, 5))
            assert.is_nil(QuestieLib.GetFullObjectiveText(text))
        end)

        it("does not strip the whole description when a leading-counter row overlaps the suffix", function()
            assert.are.equal("3/5 personnages tués", QuestieLib.ReplaceObjectiveTextProgress("2/5 personnages tués", 3, 5))
            assert.are.equal("personnages tués", QuestieLib.GetFullObjectiveText("2/5 personnages tués"))
        end)

        it("does not change ordinary French item counters", function()
            assert.are.equal("Étoffe de laine\194\160: 3/5",
                QuestieLib.ReplaceObjectiveTextProgress("Étoffe de laine\194\160: 2/5", 3, 5))
            assert.are.equal("Étoffe de laine\194\160", QuestieLib.GetFullObjectiveText("Étoffe de laine\194\160: 2/5"))
        end)
    end)

    describe("localized NPC objective text", function()
        local originalOptionalTemplate

        before_each(function()
            originalOptionalTemplate = _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION
        end)

        after_each(function()
            _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = originalOptionalTemplate
        end)

        -- Real NPC names, with constructed counters and the supplied client optional templates.
        -- Sources and NPC IDs: docs/tracker-objective-text.md, "Localized fixture sources".
        -- Expected strings stay literal so tests cannot reproduce a formatting bug in their expectations.
        local cases = {
            {locale = "zhCN", template = "%s（可选）",
                classic = "长鼻野猪：2/5（可选）", classicRemote = "长鼻野猪：3/5（可选）",
                forever = "2/5 长鼻野猪（可选）", foreverRemote = "3/5 长鼻野猪（可选）",
                description = "长鼻野猪（可选）"},
            {locale = "ptBR", template = "%s (Opcional)",
                classic = "Fuçalonga: 2/5 (Opcional)", classicRemote = "Fuçalonga: 3/5 (Opcional)",
                forever = "2/5 Fuçalonga (Opcional)", foreverRemote = "3/5 Fuçalonga (Opcional)",
                description = "Fuçalonga (Opcional)"},
            {locale = "deDE", template = "(Optional) %s",
                classic = "(Optional) Räudiger Wolf: 2/5", classicRemote = "(Optional) Räudiger Wolf: 3/5",
                forever = "(Optional) 2/5 Räudiger Wolf", foreverRemote = "(Optional) 3/5 Räudiger Wolf",
                description = "(Optional) Räudiger Wolf"},
            {locale = "esES", template = "(Opcional) %s",
                classic = "(Opcional) Jabalí colmillopétreo: 2/5", classicRemote = "(Opcional) Jabalí colmillopétreo: 3/5",
                forever = "(Opcional) 2/5 Jabalí colmillopétreo", foreverRemote = "(Opcional) 3/5 Jabalí colmillopétreo",
                description = "(Opcional) Jabalí colmillopétreo"},
            {locale = "frFR", template = "%s (optionnel)",
                classic = "Vide-gousset défias: 2/5 (optionnel)", classicRemote = "Vide-gousset défias: 3/5 (optionnel)",
                forever = "2/5 Vide-gousset défias (optionnel)", foreverRemote = "3/5 Vide-gousset défias (optionnel)",
                description = "Vide-gousset défias (optionnel)"},
            {locale = "itIT", template = "%s (Facoltativo)",
                classic = "Boccalarga: 2/5 (Facoltativo)", classicRemote = "Boccalarga: 3/5 (Facoltativo)",
                forever = "2/5 Boccalarga (Facoltativo)", foreverRemote = "3/5 Boccalarga (Facoltativo)",
                description = "Boccalarga (Facoltativo)"},
            {locale = "koKR", template = "%s (선택)",
                classic = "데피아즈단 소매치기: 2/5 (선택)", classicRemote = "데피아즈단 소매치기: 3/5 (선택)",
                forever = "2/5 데피아즈단 소매치기 (선택)", foreverRemote = "3/5 데피아즈단 소매치기 (선택)",
                description = "데피아즈단 소매치기 (선택)"},
            {locale = "esMX", template = "%s (Opcional)",
                classic = "Jabalí Colmipétreo: 2/5 (Opcional)", classicRemote = "Jabalí Colmipétreo: 3/5 (Opcional)",
                forever = "2/5 Jabalí Colmipétreo (Opcional)", foreverRemote = "3/5 Jabalí Colmipétreo (Opcional)",
                description = "Jabalí Colmipétreo (Opcional)"},
            {locale = "ruRU", template = "%s (необязательно)",
                classic = "Вепрь-камнеклык: 2/5 (необязательно)", classicRemote = "Вепрь-камнеклык: 3/5 (необязательно)",
                forever = "2/5 Вепрь-камнеклык (необязательно)", foreverRemote = "3/5 Вепрь-камнеклык (необязательно)",
                description = "Вепрь-камнеклык (необязательно)"},
            {locale = "zhTW", template = "%s（非必要）",
                classic = "長鼻野豬：2/5（非必要）", classicRemote = "長鼻野豬：3/5（非必要）",
                forever = "2/5 長鼻野豬（非必要）", foreverRemote = "3/5 長鼻野豬（非必要）",
                description = "長鼻野豬（非必要）"},
        }
        for _, case in ipairs(cases) do
            it("preserves " .. case.locale .. " names and labels in both counter layouts", function()
                _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = case.template

                assert.are.equal(case.classicRemote, QuestieLib.ReplaceObjectiveTextProgress(case.classic, 3, 5))
                assert.are.equal(case.foreverRemote, QuestieLib.ReplaceObjectiveTextProgress(case.forever, 3, 5))
                assert.are.equal(case.description, QuestieLib.GetFullObjectiveText(case.classic))
                assert.are.equal(case.description, QuestieLib.GetFullObjectiveText(case.forever))
            end)
        end
    end)

    describe("GetClassString", function()
        local originalRaidClassColors

        local function stubColor(colorStr)
            return {colorStr = colorStr}
        end

        before_each(function()
            originalRaidClassColors = _G.RAID_CLASS_COLORS
            _G.RAID_CLASS_COLORS = {
                WARRIOR = stubColor("ffff7d0a"),
                PALADIN = stubColor("fff58cba"),
                HUNTER = stubColor("ffaad372"),
                ROGUE = stubColor("fffff468"),
                PRIEST = stubColor("ffffffff"),
                DEATHKNIGHT = stubColor("ffc41e3a"),
                SHAMAN = stubColor("ff0070dd"),
                MAGE = stubColor("ff3fc7eb"),
                WARLOCK = stubColor("ff8788ee"),
                MONK = stubColor("ff00ff98"),
                DRUID = stubColor("ffff7c0a"),
            }
        end)

        after_each(function()
            _G.RAID_CLASS_COLORS = originalRaidClassColors
        end)

        it("should return an empty string for a nil classMask", function()
            assert.are_same("", QuestieLib:GetClassString(nil))
        end)

        it("should return an empty string for classKeys.NONE", function()
            assert.are_same("", QuestieLib:GetClassString(QuestieDB.classKeys.NONE))
        end)

        it("should return an empty string for classKeys.ALL_CLASSES", function()
            assert.are_same("", QuestieLib:GetClassString(QuestieDB.classKeys.ALL_CLASSES))
        end)

        it("should return a colored string for Death Knight", function()
            local result = QuestieLib:GetClassString(QuestieDB.classKeys.DEATH_KNIGHT)

            assert.are_same("|cffc41e3aDeath Knight|r", result)
        end)

        it("should return a colored string for Monk", function()
            local result = QuestieLib:GetClassString(QuestieDB.classKeys.MONK)

            assert.are_same("|cff00ff98Monk|r", result)
        end)

        it("should combine multiple classes including Death Knight and Monk", function()
            local classMask = QuestieDB.classKeys.WARRIOR + QuestieDB.classKeys.DEATH_KNIGHT + QuestieDB.classKeys.MONK

            local result = QuestieLib:GetClassString(classMask)

            assert.are_same("|cffff7d0aWarrior|r, |cffc41e3aDeath Knight|r, |cff00ff98Monk|r", result)
        end)

        -- WoW Forever's RAID_CLASS_COLORS is missing DEATHKNIGHT and MONK entries.
        -- These document the fallback GetClassString should have instead of erroring.
        it("should return an empty string for Death Knight when RAID_CLASS_COLORS has no DEATHKNIGHT entry", function()
            _G.RAID_CLASS_COLORS.DEATHKNIGHT = nil

            local result = QuestieLib:GetClassString(QuestieDB.classKeys.DEATH_KNIGHT)

            assert.are_same("", result)
        end)

        it("should return an empty string for Monk when RAID_CLASS_COLORS has no MONK entry", function()
            _G.RAID_CLASS_COLORS.MONK = nil

            local result = QuestieLib:GetClassString(QuestieDB.classKeys.MONK)

            assert.are_same("", result)
        end)
    end)

end)
