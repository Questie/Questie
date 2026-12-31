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
        local ids, active, dispatch, inCombat, onReady, nextFrame
        local arrow, iconScale, rotation
        local oldAPI, oldFilters, oldMinimap, oldFrame, oldCombat, oldTimer
        local oldMap, oldCluster, oldSetting, oldHook, oldCVar, oldFacing

        after_each(function()
            Questie.API, Enum.MinimapTrackingFilter, _G.C_Minimap = oldAPI, oldFilters, oldMinimap
            _G.CreateFrame, _G.InCombatLockdown, _G.C_Timer = oldFrame, oldCombat, oldTimer
            _G.Minimap, _G.MinimapCluster, Enum.EditModeMinimapSetting = oldMap, oldCluster, oldSetting
            _G.hooksecurefunc, _G.GetCVar, _G.GetPlayerFacing = oldHook, oldCVar, oldFacing
        end)

        before_each(function()
            oldAPI, oldFilters, oldMinimap = Questie.API, Enum.MinimapTrackingFilter, C_Minimap
            oldFrame, oldCombat, oldTimer = CreateFrame, InCombatLockdown, C_Timer
            oldMap, oldCluster, oldSetting = Minimap, MinimapCluster, Enum.EditModeMinimapSetting
            oldHook, oldCVar, oldFacing = hooksecurefunc, GetCVar, GetPlayerFacing
            ids = {65536, 64, 2097152}
            active = {[65536] = true, [64] = true, [2097152] = true}
            Enum.MinimapTrackingFilter = {QuestPOIs = 65536, AccountCompletedQuests = 2097152}
            _G.C_Minimap = {
                GetNumTrackingTypes = function() return #ids end,
                GetTrackingFilter = function(i) return {filterID = ids[i]} end,
                GetTrackingInfo = function(i) return {active = active[ids[i]]} end,
                SetTracking = spy.new(function(i, value) active[ids[i]] = value end),
            }
            arrow, iconScale, rotation, nextFrame = nil, 1.25, nil, nil
            Enum.EditModeMinimapSetting = {IconScale = 3}
            _G.MinimapCluster = {GetSettingValue = function(_, setting)
                if setting == Enum.EditModeMinimapSetting.IconScale then return 125 end
            end}
            _G.Minimap = {SetIconScale = function(_, scale) iconScale = scale end}
            _G.hooksecurefunc = function(object, method, hook)
                local original = object[method]
                object[method] = function(...)
                    original(...)
                    hook(...)
                end
            end
            _G.GetCVar = function() return "0" end
            _G.GetPlayerFacing = function() return 1.5 end
            inCombat = false
            _G.InCombatLockdown = function() return inCombat end
            _G.CreateFrame = function(frameType, name, parent)
                if parent == Minimap then
                    arrow = oldFrame(frameType, name, parent)
                    arrow.SetPoint = function(self, ...) self.point = {...} end
                    arrow.EnableMouse = function(self, enabled) self.mouseEnabled = enabled end
                    arrow.CreateTexture = function()
                        return {
                            SetTexture = function() end,
                            SetAllPoints = function() end,
                            SetRotation = function(_, angle) rotation = angle end,
                        }
                    end
                    return arrow
                end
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
            _G.C_Timer = {After = function(_, callback) nextFrame = callback end}
            Questie.db.profile.hideBlizzardMinimapQuests = true
            MapIconVisibility.SetMinimapTrackingEnabled(true)
        end)

        local function finishLogin()
            Questie.API.isReady = true
            onReady()
            nextFrame()
        end

        it("waits for login, then hides both quest filters without touching other tracking", function()
            MapIconVisibility.SyncBlizzardMinimap()
            assert.spy(C_Minimap.SetTracking).was.not_called()
            assert.same(1.25, iconScale)
            finishLogin()
            assert.same({[65536] = false, [64] = true, [2097152] = false}, active)
            MapIconVisibility.SyncBlizzardMinimap()
            assert.spy(C_Minimap.SetTracking).was.called(2)
            assert.same(0, iconScale)
            dispatch("PLAYER_LOGOUT")
            assert.same(1.25, iconScale)
            assert.is_false(arrow:IsVisible())
            assert.is_true(active[65536])
            assert.is_true(active[2097152])
        end)

        it("replaces the native icons with a centered, mouse-transparent direction arrow", function()
            finishLogin()
            assert.same(0, iconScale)
            assert.is_true(arrow:IsVisible())
            assert.same({"CENTER", Minimap, "CENTER"}, arrow.point)
            assert.is_false(arrow.mouseEnabled)
            arrow.scripts.OnShow(arrow)
            assert.same(1.5, rotation)
            _G.GetCVar = function() return "1" end
            arrow.scripts.OnUpdate(arrow, 0.1)
            assert.same(0, rotation)

            Questie.db.profile.hideBlizzardMinimapQuests = false
            MapIconVisibility.SyncBlizzardMinimap()
            assert.same(1.25, iconScale)
            assert.is_false(arrow:IsVisible())
        end)

        it("keeps the filters active if the widget cannot hide the native layer", function()
            Minimap.SetIconScale = nil
            finishLogin()
            assert.is_false(active[65536])
            assert.is_false(active[2097152])
            assert.is_nil(arrow)
            assert.same(1.25, iconScale)
        end)

        it("does not replace the player arrow again when visibility refreshes", function()
            finishLogin()
            local firstArrow = arrow
            MapIconVisibility.SyncBlizzardMinimap()
            assert.are_equal(firstArrow, arrow)
            Minimap:SetIconScale(1.2)
            Minimap:SetIconScale(0)
            nextFrame()
            assert.is_false(arrow:IsVisible())
            Minimap:SetIconScale(1.1)
            nextFrame()
            assert.are_equal(firstArrow, arrow)
            assert.is_true(arrow:IsVisible())
            dispatch("PLAYER_LOGOUT")
            assert.same(1.1, iconScale)
        end)

        it("reapplies suppression next frame and restores the latest external scale despite redundant zero writes", function()
            finishLogin()
            nextFrame = nil
            Minimap:SetIconScale(1.4)
            assert.same(1.4, iconScale)
            assert.is_function(nextFrame)
            nextFrame()
            assert.same(0, iconScale)
            Minimap:SetIconScale(0)
            MapIconVisibility.SetMinimapTrackingEnabled(false)
            assert.same(1.4, iconScale)
            assert.is_false(arrow:IsVisible())
        end)

        it("restores 100% when Edit Mode has no icon scale", function()
            MinimapCluster.GetSettingValue = function() return nil end
            finishLogin()
            assert.same(0, iconScale)
            MapIconVisibility.SetMinimapTrackingEnabled(false)
            assert.same(1, iconScale)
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
            assert.same(1.25, iconScale)
            Questie.db.profile.hideBlizzardMinimapQuests = true
            MapIconVisibility.SyncBlizzardMinimap()
            assert.is_false(active[65536])
            assert.same(0, iconScale)
            Questie.db.profile.enableMiniMapIcons = false
            MapIconVisibility.SyncBlizzardMinimap()
            assert.same(1.25, iconScale)
            assert.is_true(active[65536])
            assert.is_true(active[2097152])
        end)

        it("defers until combat ends and ignores late callbacks after disable", function()
            inCombat = true
            finishLogin()
            assert.spy(C_Minimap.SetTracking).was.not_called()
            assert.same(1.25, iconScale)
            inCombat = false
            dispatch("PLAYER_REGEN_ENABLED")
            assert.is_false(active[65536])
            MapIconVisibility.SetMinimapTrackingEnabled(false)
            nextFrame()
            assert.same(1.25, iconScale)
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
