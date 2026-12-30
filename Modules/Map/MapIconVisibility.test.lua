dofile("setupTests.lua")

describe("MapIconVisibility", function()
    ---@type MapIconVisibility
    local MapIconVisibility
    ---@type QuestieMap
    local QuestieMap
    ---@type ThreadLib
    local ThreadLib

    before_each(function()
        Questie.db.profile = {
            enabled = true,
            enableMapIcons = true,
            enableMiniMapIcons = true,
        }

        Questie.db.char = {}

        QuestieMap = QuestieLoader:ImportModule("QuestieMap")

        ThreadLib = QuestieLoader:ImportModule("ThreadLib")
        ThreadLib.ThreadInstant = function(callback) callback() end

        dofile("Modules/Map/MapIconVisibility.lua")
        MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
    end)

    describe("Blizzard minimap quest markers", function()
        local ids, active, dispatch, inCombat, onReady, afterLogin
        local oldAPI, oldFilters, oldMinimap, oldFrame, oldCombat, oldTimer

        after_each(function()
            Questie.API, Enum.MinimapTrackingFilter, _G.C_Minimap = oldAPI, oldFilters, oldMinimap
            _G.CreateFrame, _G.InCombatLockdown, _G.C_Timer = oldFrame, oldCombat, oldTimer
        end)

        before_each(function()
            oldAPI, oldFilters, oldMinimap = Questie.API, Enum.MinimapTrackingFilter, C_Minimap
            oldFrame, oldCombat, oldTimer = CreateFrame, InCombatLockdown, C_Timer
            ids = {65536, 64, 2097152}
            active = {[65536] = true, [64] = true, [2097152] = true}
            Enum.MinimapTrackingFilter = {QuestPOIs = 65536, AccountCompletedQuests = 2097152}
            _G.C_Minimap = {
                GetNumTrackingTypes = function() return #ids end,
                GetTrackingFilter = function(i) return {filterID = ids[i]} end,
                GetTrackingInfo = function(i) return {active = active[ids[i]]} end,
                SetTracking = spy.new(function(i, value) active[ids[i]] = value end),
            }
            inCombat = false
            _G.InCombatLockdown = function() return inCombat end
            _G.CreateFrame = function()
                local events = {}
                return {
                    RegisterEvent = function(_, event) events[event] = true end,
                    UnregisterEvent = function(_, event) events[event] = nil end,
                    UnregisterAllEvents = function() events = {} end,
                    SetScript = function(self, _, handler)
                        dispatch = function(event) if events[event] then handler(self, event) end end
                    end,
                }
            end
            Questie.API = {isReady = false, RegisterOnReady = function(callback) onReady = callback end}
            _G.C_Timer = {After = function(_, callback) afterLogin = callback end}
            Questie.db.profile.hideBlizzardMinimapQuests = true
            MapIconVisibility.SetMinimapTrackingEnabled(true)
        end)

        local function finishLogin()
            Questie.API.isReady = true
            onReady()
            afterLogin()
        end

        it("waits for login, then hides both quest filters without touching other tracking", function()
            MapIconVisibility.SyncBlizzardMinimap()
            assert.spy(C_Minimap.SetTracking).was.not_called()
            finishLogin()
            assert.same({[65536] = false, [64] = true, [2097152] = false}, active)
            MapIconVisibility.SyncBlizzardMinimap()
            assert.spy(C_Minimap.SetTracking).was.called(2)
            dispatch("PLAYER_LOGOUT")
            assert.is_true(active[65536])
            assert.is_true(active[2097152])
        end)

        it("restores only the filter Questie changed, even if the tracking order changes", function()
            active[65536] = false
            finishLogin()
            assert.is_false(active[2097152])
            ids[1], ids[3] = ids[3], ids[1]
            Questie.db.profile.hideBlizzardMinimapQuests = false
            MapIconVisibility.SyncBlizzardMinimap()
            assert.is_true(active[2097152])
            assert.is_false(active[65536])
            assert.spy(C_Minimap.SetTracking).was.called(2)
        end)

        it("leaves tracking alone until enabled and restores it when minimap icons are disabled", function()
            Questie.db.profile.hideBlizzardMinimapQuests = false
            finishLogin()
            assert.spy(C_Minimap.SetTracking).was.not_called()
            Questie.db.profile.hideBlizzardMinimapQuests = true
            MapIconVisibility.SyncBlizzardMinimap()
            assert.is_false(active[65536])
            Questie.db.profile.enableMiniMapIcons = false
            MapIconVisibility.SyncBlizzardMinimap()
            assert.is_true(active[65536])
            assert.is_true(active[2097152])
        end)

        it("defers until combat ends and ignores late callbacks after disable", function()
            inCombat = true
            finishLogin()
            assert.spy(C_Minimap.SetTracking).was.not_called()
            inCombat = false
            dispatch("PLAYER_REGEN_ENABLED")
            assert.is_false(active[65536])
            MapIconVisibility.SetMinimapTrackingEnabled(false)
            afterLogin()
            assert.is_true(active[65536])
            assert.is_true(active[2097152])
        end)
    end)

    describe("ShowQuestIcons", function()
        it("should hide icons that should be hidden and show the others", function()
            local function newIcon(hidden, shouldHide)
                return {
                    data = {Type = "monster", QuestData = {}},
                    hidden = hidden,
                    ShouldBeHidden = function() return shouldHide end,
                    FakeShow = spy.new(function(self) self.hidden = false end),
                    FakeHide = spy.new(function(self) self.hidden = true end),
                    FadeIn = function() end,
                    FadeOut = function() end,
                }
            end
            local toHide, toShow = newIcon(false, true), newIcon(true, false)
            _G.FocusTestHide, _G.FocusTestShow = toHide, toShow
            QuestieMap.questIdFrames = {[1] = {"FocusTestHide"}, [2] = {"FocusTestShow"}}
            Questie.db.char.TrackerHiddenQuests = nil
            Questie.db.char.TrackerHiddenObjectives = nil

            for _, fn in ipairs({"ShowQuestIcons", "HideQuestIcons"}) do
                toHide.hidden, toShow.hidden = false, true
                local co = coroutine.create(function() MapIconVisibility[fn]() end)
                assert.is_true(coroutine.resume(co))
                assert.is_true(toHide.hidden)
                assert.is_false(toShow.hidden)
            end
            _G.FocusTestHide, _G.FocusTestShow = nil, nil
        end)

        it("should not throw an error when called from a coroutine", function()
            QuestieMap.questIdFrames = {}

            local co = coroutine.create(function()
                MapIconVisibility.ShowQuestIcons()
            end)

            assert.is_true(coroutine.resume(co))
        end)

        it("should throw an error when not called from a coroutine", function()
            assert.has_error(function()
                MapIconVisibility.ShowQuestIcons()
            end, "ShowQuestIcons must be called from a coroutine")
        end)
    end)

    describe("HideQuestIcons", function()
        it("should not throw an error when called from a coroutine", function()
            QuestieMap.questIdFrames = {}

            local co = coroutine.create(function()
                MapIconVisibility.HideQuestIcons()
            end)

            assert.is_true(coroutine.resume(co))
        end)

        it("should throw an error when not called from a coroutine", function()
            assert.has_error(function()
                MapIconVisibility.HideQuestIcons()
            end, "HideQuestIcons must be called from a coroutine")
        end)
    end)

    describe("ToggleQuestNotes", function()
        local ThreadLib, originalThreadInstant, originalThreadCallback

        before_each(function()
            ThreadLib = QuestieLoader:ImportModule("ThreadLib")
            originalThreadInstant, originalThreadCallback = ThreadLib.ThreadInstant, ThreadLib.ThreadCallbackInstant
            ThreadLib.ThreadInstant = function(work) coroutine.wrap(work)() end
            ThreadLib.ThreadCallbackInstant = spy.new(function() end)
            MapIconVisibility.ShowQuestIcons = spy.new(function() end)
            MapIconVisibility.ShowManualIcons = spy.new(function() end)
            MapIconVisibility.HideManualIcons = spy.new(function() end)
            MapIconVisibility.HideQuestIcons = spy.new(function() end)
        end)

        after_each(function()
            ThreadLib.ThreadInstant, ThreadLib.ThreadCallbackInstant = originalThreadInstant, originalThreadCallback
        end)

        it("should show the quest icons without rebuilding the quest log", function()
            MapIconVisibility.ToggleQuestNotes(true)

            assert.spy(MapIconVisibility.ShowQuestIcons).was.called()
            assert.spy(ThreadLib.ThreadCallbackInstant).was.not_called()
        end)

        it("should hide the quest icons without rebuilding the quest log", function()
            MapIconVisibility.ToggleQuestNotes(false)

            assert.spy(MapIconVisibility.HideQuestIcons).was.called()
            assert.spy(ThreadLib.ThreadCallbackInstant).was.not_called()
        end)

        it("should keep townsfolk icons visible when hiding quest icons", function()
            local townsfolkIcon = {FakeHide = spy.new(function() end)}
            _G.QuestieTownsfolkTestIcon = townsfolkIcon
            QuestieMap.manualFrames = {Vendor = {[1] = {"QuestieTownsfolkTestIcon"}}}

            MapIconVisibility.ToggleQuestNotes(false)
            _G.QuestieTownsfolkTestIcon = nil

            assert.spy(townsfolkIcon.FakeHide).was.not_called()
        end)
    end)

    describe("manual icons", function()
        local originalManualFrames
        local originalUtils
        local mapIcon
        local minimapIcon

        ---@param miniMapIcon boolean
        ---@param hidden boolean
        local function _CreateIcon(miniMapIcon, hidden)
            return {
                miniMapIcon = miniMapIcon,
                hidden = hidden,
                manualType = "Vendor",
                FakeShow = spy.new(function(icon) icon.hidden = false end),
                FakeHide = spy.new(function(icon) icon.hidden = true end),
            }
        end

        before_each(function()
            originalManualFrames = QuestieMap.manualFrames
            originalUtils = QuestieMap.utils
            QuestieMap.utils = {IsExplored = function() return true end}

            mapIcon = _CreateIcon(false, true)
            minimapIcon = _CreateIcon(true, true)
            _G.QuestieTestManualMapIcon = mapIcon
            _G.QuestieTestManualMinimapIcon = minimapIcon
            QuestieMap.manualFrames = {
                Vendor = {[1] = {"QuestieTestManualMapIcon", "QuestieTestManualMinimapIcon", "QuestieTestMissingIcon"}},
            }
        end)

        after_each(function()
            QuestieMap.manualFrames = originalManualFrames
            QuestieMap.utils = originalUtils
            _G.QuestieTestManualMapIcon = nil
            _G.QuestieTestManualMinimapIcon = nil
        end)

        describe("ShowManualIcons", function()
            it("should show hidden icons on both surfaces when everything is enabled", function()
                MapIconVisibility.ShowManualIcons()

                assert.spy(mapIcon.FakeShow).was.called(1)
                assert.spy(minimapIcon.FakeShow).was.called(1)
            end)

            it("should not touch icons which are already visible", function()
                mapIcon.hidden = false
                minimapIcon.hidden = false

                MapIconVisibility.ShowManualIcons()

                assert.spy(mapIcon.FakeShow).was.not_called()
                assert.spy(minimapIcon.FakeShow).was.not_called()
            end)

            it("should not show anything when Questie is disabled", function()
                Questie.db.profile.enabled = false

                MapIconVisibility.ShowManualIcons()

                assert.spy(mapIcon.FakeShow).was.not_called()
                assert.spy(minimapIcon.FakeShow).was.not_called()
            end)

            it("should not show world map icons when the world map icons are disabled", function()
                Questie.db.profile.enableMapIcons = false

                MapIconVisibility.ShowManualIcons()

                assert.spy(mapIcon.FakeShow).was.not_called()
                assert.spy(minimapIcon.FakeShow).was.called(1)
            end)

            it("should not show minimap icons when the minimap icons are disabled", function()
                Questie.db.profile.enableMiniMapIcons = false

                MapIconVisibility.ShowManualIcons()

                assert.spy(mapIcon.FakeShow).was.called(1)
                assert.spy(minimapIcon.FakeShow).was.not_called()
            end)

            it("should not show icons in unexplored areas when unexplored icons are hidden", function()
                Questie.db.profile.hideUnexploredMapIcons = true
                QuestieMap.utils.IsExplored = function() return false end

                MapIconVisibility.ShowManualIcons()

                assert.spy(mapIcon.FakeShow).was.not_called()
                assert.spy(minimapIcon.FakeShow).was.not_called()
            end)

            it("should show icons in unexplored areas when unexplored icons are not hidden", function()
                QuestieMap.utils.IsExplored = function() return false end

                MapIconVisibility.ShowManualIcons()

                assert.spy(mapIcon.FakeShow).was.called(1)
                assert.spy(minimapIcon.FakeShow).was.called(1)
            end)

            it("should show icons of the manual type 'any' in unexplored areas", function()
                Questie.db.profile.hideUnexploredMapIcons = true
                QuestieMap.utils.IsExplored = function() return false end
                mapIcon.manualType = "any"
                minimapIcon.manualType = "any"

                MapIconVisibility.ShowManualIcons()

                assert.spy(mapIcon.FakeShow).was.called(1)
                assert.spy(minimapIcon.FakeShow).was.called(1)
            end)
        end)

        describe("HideManualIcons", function()
            before_each(function()
                mapIcon.hidden = false
                minimapIcon.hidden = false
            end)

            it("should not hide icons when everything is enabled", function()
                MapIconVisibility.HideManualIcons()

                assert.spy(mapIcon.FakeHide).was.not_called()
                assert.spy(minimapIcon.FakeHide).was.not_called()
            end)

            it("should hide all icons when Questie is disabled", function()
                Questie.db.profile.enabled = false

                MapIconVisibility.HideManualIcons()

                assert.spy(mapIcon.FakeHide).was.called(1)
                assert.spy(minimapIcon.FakeHide).was.called(1)
            end)

            it("should hide only world map icons when the world map icons are disabled", function()
                Questie.db.profile.enableMapIcons = false

                MapIconVisibility.HideManualIcons()

                assert.spy(mapIcon.FakeHide).was.called(1)
                assert.spy(minimapIcon.FakeHide).was.not_called()
            end)

            it("should hide only minimap icons when the minimap icons are disabled", function()
                Questie.db.profile.enableMiniMapIcons = false

                MapIconVisibility.HideManualIcons()

                assert.spy(mapIcon.FakeHide).was.not_called()
                assert.spy(minimapIcon.FakeHide).was.called(1)
            end)

            it("should hide icons in unexplored areas when unexplored icons are hidden", function()
                Questie.db.profile.hideUnexploredMapIcons = true
                QuestieMap.utils.IsExplored = function() return false end

                MapIconVisibility.HideManualIcons()

                assert.spy(mapIcon.FakeHide).was.called(1)
                assert.spy(minimapIcon.FakeHide).was.called(1)
            end)

            it("should not hide icons which are already hidden", function()
                Questie.db.profile.enabled = false
                mapIcon.hidden = true
                minimapIcon.hidden = true

                MapIconVisibility.HideManualIcons()

                assert.spy(mapIcon.FakeHide).was.not_called()
                assert.spy(minimapIcon.FakeHide).was.not_called()
            end)
        end)
    end)

    describe("IsWorldMapShown", function()
        it("should be true when Questie and the world map icons are enabled", function()
            assert.is_true(MapIconVisibility.IsWorldMapShown())
        end)

        it("should be false when the world map icons are disabled", function()
            Questie.db.profile.enableMapIcons = false

            assert.is_false(MapIconVisibility.IsWorldMapShown())
        end)

        it("should be false when Questie is disabled", function()
            Questie.db.profile.enabled = false

            assert.is_false(MapIconVisibility.IsWorldMapShown())
        end)
    end)

    describe("IsMinimapShown", function()
        it("should be true when Questie and the minimap icons are enabled", function()
            assert.is_true(MapIconVisibility.IsMinimapShown())
        end)

        it("should be false when the minimap icons are disabled", function()
            Questie.db.profile.enableMiniMapIcons = false

            assert.is_false(MapIconVisibility.IsMinimapShown())
        end)

        it("should be false when Questie is disabled", function()
            Questie.db.profile.enabled = false

            assert.is_false(MapIconVisibility.IsMinimapShown())
        end)
    end)

    describe("Refresh", function()
        before_each(function()
            MapIconVisibility.ShowQuestIcons = spy.new(function() end)
            MapIconVisibility.ShowManualIcons = spy.new(function() end)
            MapIconVisibility.HideManualIcons = spy.new(function() end)
        end)

        it("should reapply the visibility of quest and manual icons", function()
            MapIconVisibility.Refresh()

            assert.spy(MapIconVisibility.ShowQuestIcons).was.called()
            assert.spy(MapIconVisibility.ShowManualIcons).was.called()
            assert.spy(MapIconVisibility.HideManualIcons).was.called()
        end)
    end)

    describe("ToggleMinimap", function()
        before_each(function()
            MapIconVisibility.ShowQuestIcons = spy.new(function() end)
            MapIconVisibility.ShowManualIcons = spy.new(function() end)
            MapIconVisibility.HideManualIcons = spy.new(function() end)
        end)

        it("should hide only the minimap icons", function()
            MapIconVisibility.ToggleMinimap()

            assert.is_false(Questie.db.profile.enableMiniMapIcons)
            assert.is_true(Questie.db.profile.enableMapIcons)
            assert.is_true(Questie.db.profile.enabled)
            assert.spy(MapIconVisibility.ShowQuestIcons).was.called()
        end)

        it("should show only the minimap icons", function()
            Questie.db.profile.enableMiniMapIcons = false

            MapIconVisibility.ToggleMinimap()

            assert.is_true(Questie.db.profile.enableMiniMapIcons)
            assert.is_true(Questie.db.profile.enableMapIcons)
            assert.is_true(Questie.db.profile.enabled)
        end)

        it("should enable Questie and show only the minimap icons when Questie is disabled", function()
            Questie.db.profile.enabled = false

            MapIconVisibility.ToggleMinimap()

            assert.is_true(Questie.db.profile.enabled)
            assert.is_true(Questie.db.profile.enableMiniMapIcons)
            assert.is_false(Questie.db.profile.enableMapIcons)
            assert.spy(MapIconVisibility.ShowQuestIcons).was.called()
        end)
    end)

    describe("ToggleWorldMap", function()
        before_each(function()
            MapIconVisibility.ShowQuestIcons = spy.new(function() end)
            MapIconVisibility.ShowManualIcons = spy.new(function() end)
            MapIconVisibility.HideManualIcons = spy.new(function() end)
        end)

        it("should hide only the world map icons", function()
            MapIconVisibility.ToggleWorldMap()

            assert.is_false(Questie.db.profile.enableMapIcons)
            assert.is_true(Questie.db.profile.enableMiniMapIcons)
            assert.is_true(Questie.db.profile.enabled)
            assert.spy(MapIconVisibility.ShowQuestIcons).was.called()
        end)

        it("should show only the world map icons", function()
            Questie.db.profile.enableMapIcons = false

            MapIconVisibility.ToggleWorldMap()

            assert.is_true(Questie.db.profile.enableMapIcons)
            assert.is_true(Questie.db.profile.enableMiniMapIcons)
            assert.is_true(Questie.db.profile.enabled)
        end)

        it("should enable Questie and show only the world map icons when Questie is disabled", function()
            Questie.db.profile.enabled = false

            MapIconVisibility.ToggleWorldMap()

            assert.is_true(Questie.db.profile.enabled)
            assert.is_true(Questie.db.profile.enableMapIcons)
            assert.is_false(Questie.db.profile.enableMiniMapIcons)
            assert.spy(MapIconVisibility.ShowQuestIcons).was.called()
        end)
    end)
end)
