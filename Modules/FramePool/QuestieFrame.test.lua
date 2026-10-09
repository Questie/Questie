dofile("setupTests.lua")

describe("QuestieFrame", function()
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieMap
    local QuestieMap
    ---@type QuestieQuest
    local QuestieQuest
    ---@type QuestieFrame
    local QuestieFrame
    ---@type QuestieWaypoints
    local QuestieWaypoints

    ---@type IconFrame
    local QuestieFrameInstance

    before_each(function()
        Questie.db.profile = WithIdSettings({
            enabled = true,
            enableMapIcons = true,
            enableMiniMapIcons = true,
            enableTurnins = true,
            enableObjectives = true,
            enableAvailable = true,
            showAvailableQuests = true,
            showRepeatableQuests = true,
            showEventQuests = true,
            showDungeonQuests = true,
            showRaidQuests = true,
            showPvPQuests = true,
            enableAvailableItems = true,
            hideUnexploredMapIcons = false,
            hideUntrackedQuestsMapIcons = false,
            showUntrackedTurnInIcons = true,
            alwaysGlowMap = true,
            alwaysGlowMinimap = true,
        })

        Questie.db.char = {hidden = {}}

        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.IsRepeatable = function() return false end
        QuestieDB.IsActiveEventQuest = function() return false end
        QuestieDB.IsDungeonQuest = function() return false end
        QuestieDB.IsRaidQuest = function() return false end
        QuestieDB.IsPvPQuest = function() return false end
        QuestieDB.IsRuneAndShouldBeHidden = function() return false end

        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        QuestieMap.utils = {IsExplored = function() return true end}

        QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
        QuestieQuest.ShouldShowQuestNotes = function() return true end

        QuestieLoader:ImportModule("DailyQuests")

        QuestieWaypoints = QuestieLoader:ImportModule("QuestieWaypoints")
        QuestieWaypoints.SetHighlighted = spy.new(function() end)
        QuestieWaypoints.OwnerChanged = spy.new(function() end)
        QuestieWaypoints.RemoveOwner = spy.new(function() end)

        dofile("Localization/l10n.lua")
        dofile("Modules/FramePool/QuestieFrame.lua")
        QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
        QuestieFrameInstance = {
            data = {
                Type = "monster",
                Id = 123,
            }
        }
    end)

    it("passes the clicked quest name and ID to the hide confirmation", function()
        local Popup = QuestieLoader:ImportModule("QuestiePopup")
        Popup.Show = spy.new(function() end)
        local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetColoredQuestName = function(_, id)
            return "Quest " .. id
        end
        _G.WorldMapFrame = {IsShown = function() return false end}
        _G.ChatEdit_GetActiveWindow = function() return nil end
        _G.IsShiftKeyDown = function() return true end
        _G.IsControlKeyDown = function() return false end
        QuestieFrameInstance.UiMapID = 1
        QuestieFrameInstance.data.Type = "available"

        QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")

        assert.spy(Popup.Show).was.called_with("QUESTIE_CONFIRMHIDE",
            "Are you sure you want to hide the quest 'Quest 123'?\nIf this quest isn't actually available, please report it to us!", nil, 123)
    end)

    it("should not change the world map on right click", function()
        local originalWorldMapFrame, originalIsModifierKeyDown, originalIsControlKeyDown = _G.WorldMapFrame, _G.IsModifierKeyDown, _G.IsControlKeyDown
        _G.WorldMapFrame = {
            IsShown = function() return true end,
            GetMapID = function() return 2 end,
            SetMapID = spy.new(function() end),
        }
        _G.IsModifierKeyDown = function() return false end
        _G.IsControlKeyDown = function() return false end
        QuestieFrameInstance.UiMapID = 1

        QuestieFrame.private.OnClick(QuestieFrameInstance, "RightButton")

        assert.spy(WorldMapFrame.SetMapID).was_not.called()
        _G.WorldMapFrame, _G.IsModifierKeyDown, _G.IsControlKeyDown = originalWorldMapFrame, originalIsModifierKeyDown, originalIsControlKeyDown
    end)

    it("should let the client switch the world map to the icon's zone on left click", function()
        local originalWorldMapFrame, originalIsModifierKeyDown, originalIsControlKeyDown = _G.WorldMapFrame, _G.IsModifierKeyDown, _G.IsControlKeyDown
        local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        local originalOpenWorldMap = QuestieCompat.OpenWorldMap
        QuestieCompat.OpenWorldMap = spy.new(function() end)
        _G.WorldMapFrame = {
            IsShown = function() return true end,
            GetMapID = function() return 2 end,
            SetMapID = spy.new(function() end),
        }
        _G.IsModifierKeyDown = function() return false end
        _G.IsControlKeyDown = function() return false end
        QuestieFrameInstance.UiMapID = 1

        QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")

        assert.spy(QuestieCompat.OpenWorldMap).was.called_with(1)
        assert.spy(WorldMapFrame.SetMapID).was_not.called()
        QuestieCompat.OpenWorldMap = originalOpenWorldMap
        _G.WorldMapFrame, _G.IsModifierKeyDown, _G.IsControlKeyDown = originalWorldMapFrame, originalIsModifierKeyDown, originalIsControlKeyDown
    end)

    describe("EnsureRightClickPassThrough", function()
        local match = require("luassert.match")
        local stub = require("luassert.stub")
        local originalInCombatLockdown, queueMock, queued

        before_each(function()
            originalInCombatLockdown = _G.InCombatLockdown
            local passThroughButtons = {}
            QuestieFrameInstance.SetPassThroughButtons = spy.new(function(_, ...)
                passThroughButtons = {}
                for _, button in ipairs({...}) do
                    passThroughButtons[button] = true
                end
            end)
            QuestieFrameInstance.ShouldButtonPassThrough = function(_, button)
                return passThroughButtons[button] == true
            end
            queued = {}
            queueMock = stub(QuestieLoader:ImportModule("QuestieCombatQueue"), "Queue", function(_, func, ...)
                queued[#queued + 1] = {func = func, args = {...}}
                return true
            end)
        end)

        after_each(function()
            _G.InCombatLockdown = originalInCombatLockdown
            queueMock:revert()
        end)

        local function runQueued()
            local entries = queued
            queued = {}
            for _, entry in ipairs(entries) do
                entry.func(unpack(entry.args))
            end
        end

        it("should pass right clicks through out of combat only once", function()
            _G.InCombatLockdown = function() return false end

            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)

            assert.spy(QuestieFrameInstance.SetPassThroughButtons).was.called(1)
            assert.spy(QuestieFrameInstance.SetPassThroughButtons).was.called_with(match.is_ref(QuestieFrameInstance), "RightButton")
            assert.are.equal(0, #queued)
        end)

        it("should defer passing right clicks through while in combat and queue a retry once", function()
            _G.InCombatLockdown = function() return true end

            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)

            assert.spy(QuestieFrameInstance.SetPassThroughButtons).was_not.called()
            assert.are.equal(1, #queued)
        end)

        it("should pass right clicks through when the queued retry runs after combat", function()
            _G.InCombatLockdown = function() return true end
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            _G.InCombatLockdown = function() return false end

            runQueued()

            assert.spy(QuestieFrameInstance.SetPassThroughButtons).was.called_with(match.is_ref(QuestieFrameInstance), "RightButton")
        end)

        it("should queue again when combat starts before the retry runs", function()
            _G.InCombatLockdown = function() return true end
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)

            runQueued()

            assert.spy(QuestieFrameInstance.SetPassThroughButtons).was_not.called()
            assert.are.equal(1, #queued)
        end)

        it("should queue a retry on a later call when the queue was not started yet", function()
            _G.InCombatLockdown = function() return true end
            local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
            queueMock:revert()
            queueMock = stub(QuestieCombatQueue, "Queue", function() return false end)
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            queueMock:revert()
            queueMock = stub(QuestieCombatQueue, "Queue", function() return true end)

            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)

            assert.stub(queueMock).was.called(1)
        end)
    end)

    describe("polygon marker interaction", function()
        local Polygon, QuestieCompat, saved
        before_each(function()
            Polygon = QuestieLoader:ImportModule("QuestiePolygon")
            Polygon.ToggleMarker = spy.new(function() end)
            Polygon.LeaveMarker = spy.new(function() end)
            Polygon.MarkerRemoved = spy.new(function(frame) frame.polygonMarker = nil end)
            Polygon.MinimapMarkerRemoved = spy.new(function(frame) frame.polygonMinimapMarker = nil end)
            Polygon.MarkerChanged = spy.new(function() end)
            Polygon.ScheduleRefresh = spy.new(function() end)
            QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            saved = {OpenWorldMap = QuestieCompat.OpenWorldMap, WorldMapFrame = _G.WorldMapFrame, IsModifierKeyDown = _G.IsModifierKeyDown,
                IsControlKeyDown = _G.IsControlKeyDown, C_Map = _G.C_Map,
                ChatEdit_GetActiveWindow = _G.ChatEdit_GetActiveWindow, IsShiftKeyDown = _G.IsShiftKeyDown,
                GameTooltip = _G.GameTooltip, WorldMapTooltip = _G.WorldMapTooltip}
            QuestieCompat.OpenWorldMap = spy.new(function() end)
            _G.IsModifierKeyDown = function() return false end
            _G.IsControlKeyDown = function() return false end
            _G.GameTooltip = {Hide = function() end}
            _G.WorldMapTooltip = nil
            _G.WorldMapFrame = {IsShown = function() return true end, GetMapID = function() return 10 end,
                SetMapID = spy.new(function() end)}
            _G.C_Map = {GetMapInfo = function() return {parentMapID = 20} end}
            QuestieFrameInstance.UiMapID = 10
            QuestieFrameInstance.polygonMarker = {}
        end)
        after_each(function()
            QuestieCompat.OpenWorldMap = saved.OpenWorldMap
            _G.WorldMapFrame, _G.C_Map = saved.WorldMapFrame, saved.C_Map
            _G.IsModifierKeyDown, _G.IsControlKeyDown = saved.IsModifierKeyDown, saved.IsControlKeyDown
            _G.ChatEdit_GetActiveWindow, _G.IsShiftKeyDown = saved.ChatEdit_GetActiveWindow, saved.IsShiftKeyDown
            _G.GameTooltip, _G.WorldMapTooltip = saved.GameTooltip, saved.WorldMapTooltip
        end)

        it("toggles the blob only for a plain left-click on its own map", function()
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")
            assert.spy(Polygon.ToggleMarker).was.called_with(QuestieFrameInstance)
        end)

        it("opens another map instead of toggling a blob", function()
            QuestieFrameInstance.UiMapID = 11
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")
            assert.spy(QuestieCompat.OpenWorldMap).was.called_with(11)
            assert.spy(Polygon.ToggleMarker).was.not_called()
        end)

        it("leaves right clicks to the client without toggling a blob", function()
            QuestieFrame.private.OnClick(QuestieFrameInstance, "RightButton")
            assert.spy(WorldMapFrame.SetMapID).was.not_called()
            assert.spy(Polygon.ToggleMarker).was.not_called()
        end)

        it("does not toggle a blob for modifier clicks", function()
            _G.IsModifierKeyDown = function() return true end
            _G.ChatEdit_GetActiveWindow = function() return nil end
            _G.IsShiftKeyDown = function() return false end
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")
            assert.spy(Polygon.ToggleMarker).was.not_called()
        end)

        it("clears temporary polygon preview on marker leave", function()
            QuestieFrame.private.OnLeave(QuestieFrameInstance)
            assert.spy(Polygon.LeaveMarker).was.called_with(QuestieFrameInstance)
        end)

        it("releases polygon ownership before a queued icon defers its unload", function()
            QuestieFrame.private.Unload(QuestieFrameInstance)
            assert.spy(Polygon.MarkerRemoved).was.called(1)
            assert.is_nil(QuestieFrameInstance.polygonMarker)
            assert.is_true(QuestieFrameInstance._needsUnload)
        end)

        it("releases a polygon minimap icon's ownership before a queued icon defers its unload", function()
            QuestieFrameInstance.polygonMarker, QuestieFrameInstance.polygonMinimapMarker = nil, {}
            QuestieFrame.private.Unload(QuestieFrameInstance)
            assert.spy(Polygon.MinimapMarkerRemoved).was.called(1)
            assert.spy(Polygon.MarkerRemoved).was.not_called()
            assert.is_nil(QuestieFrameInstance.polygonMinimapMarker)
            assert.is_true(QuestieFrameInstance._needsUnload)
        end)

        it("schedules polygon drawing after native marker show and hide without changing ownership", function()
            local marker = QuestieFrameInstance.polygonMarker
            QuestieFrameInstance.glowTexture = {Hide = spy.new(function() end)}
            QuestieFrame.private.BaseOnShow(QuestieFrameInstance)
            QuestieFrame.private.BaseOnHide(QuestieFrameInstance)

            assert.spy(Polygon.ScheduleRefresh).was.called(2)
            assert.are.equal(marker, QuestieFrameInstance.polygonMarker)
            assert.spy(Polygon.MarkerChanged).was.not_called() -- No redundant nudging work.
            assert.spy(Polygon.ToggleMarker).was.not_called()
            assert.spy(QuestieFrameInstance.glowTexture.Hide).was.called(1)
        end)

        it("does not schedule polygon refreshes for ordinary icon show and hide", function()
            QuestieFrameInstance.polygonMarker = nil
            QuestieFrameInstance.glowTexture = {Hide = function() end}
            QuestieFrame.private.BaseOnShow(QuestieFrameInstance)
            QuestieFrame.private.BaseOnHide(QuestieFrameInstance)
            assert.spy(Polygon.ScheduleRefresh).was.not_called()
        end)

        it("notifies the adapter when logical visibility changes", function()
            QuestieFrameInstance.Show = function() end
            QuestieFrameInstance.Hide = function() end
            QuestieFrameInstance.IsShown = function() return true end
            QuestieFrame.private.FakeHide(QuestieFrameInstance)
            QuestieFrame.private.FakeShow(QuestieFrameInstance)
            assert.spy(Polygon.MarkerChanged).was.called(2)
            assert.is_false(QuestieFrameInstance.hidden)

            -- A polygon minimap icon's hiding decides whether minimap areas show.
            QuestieFrameInstance.polygonMarker, QuestieFrameInstance.polygonMinimapMarker = nil, {}
            QuestieFrame.private.FakeHide(QuestieFrameInstance)
            QuestieFrame.private.FakeShow(QuestieFrameInstance)
            assert.spy(Polygon.MarkerChanged).was.called(4)
        end)
    end)

    describe("ResetHoverHighlights", function()
        it("should end the highlight of the NPC's waypoint paths", function()
            QuestieFrame.ResetHoverHighlights(QuestieFrameInstance)

            assert.spy(QuestieWaypoints.SetHighlighted).was.called_with(QuestieFrameInstance.data, false)
        end)

        it("should restore touched pins in reverse order and clear them", function()
            local restored = {}
            local function CreateTouchedPin(name, color)
                return {
                    icon = {texture = {SetVertexColor = function() table.insert(restored, name) end}},
                    color = color,
                }
            end
            QuestieFrameInstance.data.touchedPins = {CreateTouchedPin("first", {1, 1, 1, 1}), CreateTouchedPin("second", {1, 1, 1, 1})}

            QuestieFrame.ResetHoverHighlights(QuestieFrameInstance)

            assert.are_same({"second", "first"}, restored)
            assert.is_nil(QuestieFrameInstance.data.touchedPins)
        end)

        it("should leave pins alone that were recycled for another occupant, and restore the others", function()
            local restored = {}
            local function CreateTouchedPin(name, occupant, currentOccupant)
                return {
                    icon = {data = currentOccupant, texture = {SetVertexColor = function() table.insert(restored, name) end}},
                    data = occupant,
                    color = {1, 1, 1, 1},
                }
            end
            local sameOccupant, otherOccupant = {}, {}
            QuestieFrameInstance.data.touchedPins = {
                CreateTouchedPin("recycled", sameOccupant, otherOccupant),
                CreateTouchedPin("unloaded", sameOccupant, nil),
                CreateTouchedPin("kept", sameOccupant, sameOccupant),
            }

            QuestieFrame.ResetHoverHighlights(QuestieFrameInstance)

            assert.are_same({"kept"}, restored)
            assert.is_nil(QuestieFrameInstance.data.touchedPins)
        end)

        it("should do nothing without highlights", function()
            QuestieFrame.ResetHoverHighlights(QuestieFrameInstance)

            assert.is_nil(QuestieFrameInstance.data.touchedPins)
        end)
    end)

    describe("waypoint paths", function()
        before_each(function()
            QuestieWaypoints.OwnerChanged = spy.new(function() end)
        end)

        it("should redraw the icon's paths when it is fake hidden or shown", function()
            local shown = true
            QuestieFrameInstance.IsShown = function() return shown end
            QuestieFrameInstance.Hide = function() shown = false end
            QuestieFrameInstance.Show = function() shown = true end

            QuestieFrame.private.FakeHide(QuestieFrameInstance)
            assert.spy(QuestieWaypoints.OwnerChanged).was.called_with(QuestieFrameInstance)
            assert.is_true(QuestieFrameInstance.hidden)

            QuestieFrame.private.FakeShow(QuestieFrameInstance)
            assert.spy(QuestieWaypoints.OwnerChanged).was.called(2)
            assert.is_false(QuestieFrameInstance.hidden)
        end)

        it("should release the icon's paths and minimap twin when it unloads", function()
            local HBDPins = QuestieLoader:ImportModule("HBDPins")
            HBDPins.RemoveMinimapIcon = function() end
            HBDPins.RemoveWorldMapIcon = function() end
            dofile("Modules/FramePool/QuestieFrame.lua")
            QuestieLoader:ImportModule("QuestieDBMIntegration").UnregisterHudQuestIcon = function() end
            QuestieMap.questIdFrames = {}
            QuestieWaypoints.RemoveOwner = spy.new(function() end)
            local function Region() return {Hide = function() end, SetVertexColor = function() end} end
            local icon = {_loaded = true, poolGeneration = 2, data = {Id = 123}, minimapTwin = {}, texture = Region(), glowTexture = Region(),
                overlayTexture = Region(), SetScript = function() end, GetName = function() return "QuestieFrame1" end,
                Hide = function() end, SetFlattensRenderLayers = function() end}

            QuestieFrame.private.Unload(icon)

            -- Spies copy their arguments, and Unload clears the icon afterwards; compare the reference.
            assert.spy(QuestieWaypoints.RemoveOwner).was.called(1)
            assert.are.equal(icon, QuestieWaypoints.RemoveOwner.calls[1].refs[1])
            assert.is_nil(icon.minimapTwin)
            assert.are.equal(2, icon.poolGeneration)
        end)

        it("forgets both hidden state and flash size when an icon unloads", function()
            local HBDPins = QuestieLoader:ImportModule("HBDPins")
            HBDPins.RemoveMinimapIcon = function() end
            HBDPins.RemoveWorldMapIcon = function() end
            dofile("Modules/FramePool/QuestieFrame.lua")
            QuestieLoader:ImportModule("QuestieDBMIntegration").UnregisterHudQuestIcon = function() end
            QuestieMap.questIdFrames = {}
            QuestieWaypoints.RemoveOwner = function() end
            local function Region() return {Hide = function() end, SetVertexColor = function() end} end
            local icon = {_loaded = true, _hidden_by_flash = true, _size = 16, data = {Id = 123}, texture = Region(), glowTexture = Region(),
                overlayTexture = Region(), SetScript = function() end, GetName = function() return "QuestieFrame1" end,
                Hide = function() end, SetFlattensRenderLayers = function() end}

            QuestieFrame.private.Unload(icon)

            assert.is_nil(icon._hidden_by_flash)
            assert.is_nil(icon._size)
        end)

        it("should release the icon's paths when it unloads while still waiting in the draw queue", function()
            QuestieWaypoints.RemoveOwner = spy.new(function() end)
            local icon = {data = {Id = 123}}

            QuestieFrame.private.Unload(icon)

            assert.spy(QuestieWaypoints.RemoveOwner).was.called(1)
            assert.are.equal(icon, QuestieWaypoints.RemoveOwner.calls[1].refs[1])
            assert.is_true(icon._needsUnload)
        end)

        it("should redraw the icon's paths when it fades", function()
            local function Texture()
                return {GetVertexColor = function() return 1, 1, 1, 1 end, SetVertexColor = function() end}
            end
            QuestieFrameInstance.texture, QuestieFrameInstance.glowTexture = Texture(), Texture()

            QuestieFrame.private.FadeOut(QuestieFrameInstance)
            QuestieFrame.private.FadeIn(QuestieFrameInstance)

            assert.spy(QuestieWaypoints.OwnerChanged).was.called(2)
        end)
    end)

    describe("UpdateTexture", function()
        local QUEST_ICON = "available.blp"
        local LOOT_ICON = "loot.blp"
        local OBJECT_ICON = "object.blp"
        local savedIcons, savedCreateFrame

        ---A texture that remembers what it draws.
        local function FakeTexture()
            local texture = {}
            function texture:SetTexture(file, wrapHorizontal, wrapVertical)
                self.file, self.wrapHorizontal, self.wrapVertical = file, wrapHorizontal, wrapVertical
            end
            function texture:SetTexCoord(...) self.texCoords = {...} end
            function texture:SetVertexColor(r, g, b, a) self.color = {r, g, b, a} end
            function texture:GetVertexColor() return unpack(self.color) end
            function texture:SetAlpha(alpha) self.alpha = alpha end
            function texture:Show() self.shown = true end
            function texture:Hide() self.shown = false end
            texture.SetAllPoints, texture.SetPoint, texture.SetSize = function() end, function() end, function() end
            texture.SetTexelSnappingBias, texture.SetSnapToPixelGrid = function() end, function() end
            return texture
        end

        ---@return IconFrame
        local function IconFrame()
            local noop = function() end
            _G.CreateFrame = function()
                return {CreateTexture = function() return FakeTexture() end, ShouldButtonPassThrough = function() return true end,
                    SetSize = noop, SetAlpha = noop, SetScript = noop, RegisterForClicks = noop, Hide = noop,
                    GetName = function() return "QuestieFrame1" end,
                    SetFlattensRenderLayers = function(self, flatten) self.flattensRenderLayers = flatten end}
            end
            return QuestieFrame.CreateIconFrame(1, noop)
        end

        ---@param starterType StarterType?
        local function Draw(frame, starterType)
            frame.data = {Type = "available", Id = 123, StarterType = starterType}
            frame:UpdateTexture(QUEST_ICON)
        end

        ---Where the overlay's texture coordinates put the whole badge, as shares of the icon from its top-left.
        local function BadgeEdges(overlay)
            local left, right, top, bottom = unpack(overlay.texCoords)
            return {left = -left / (right - left), right = (1 - left) / (right - left), top = -top / (bottom - top), bottom = (1 - top) / (bottom - top)}
        end

        before_each(function()
            savedIcons, savedCreateFrame = Questie.icons, _G.CreateFrame
            Questie.icons = {loot = LOOT_ICON, object = OBJECT_ICON}
            QuestieWaypoints.OwnerChanged = function() end
        end)

        after_each(function()
            Questie.icons, _G.CreateFrame = savedIcons, savedCreateFrame
        end)

        it("should draw a quest starter as one piece, so a starter below does not show its badge on the picture above it", function()
            -- Icons of one type share a frame level, where the client draws sublayer by sublayer across them
            local starter, giver = IconFrame(), IconFrame()

            Draw(starter, "itemFromMonster")
            Draw(giver, nil)

            assert.is_true(starter.flattensRenderLayers)
            -- Other icons keep drawing across each other, which leaves an objective's glow behind its neighbours
            assert.is_false(giver.flattensRenderLayers)
        end)

        it("should draw a quest started by an NPC as its own icon without a badge", function()
            local frame = IconFrame()

            Draw(frame, nil)

            assert.are.equal(QUEST_ICON, frame.texture.file)
            assert.is_false(frame.overlayTexture.shown)
        end)

        it("should draw a quest started by an item a monster or an object drops as a loot bag with the quest's icon in its top-right corner", function()
            for _, starterType in ipairs({"itemFromMonster", "itemFromObject"}) do
                local frame = IconFrame()

                Draw(frame, starterType)

                assert.are.equal(LOOT_ICON, frame.texture.file, starterType)
                assert.are.equal(QUEST_ICON, frame.overlayTexture.file, starterType)
                assert.is_true(frame.overlayTexture.shown, starterType)
                -- 62% of the icon, set in from the corner by 7%: the loot bag leaves its corner empty
                local badge = BadgeEdges(frame.overlayTexture)
                assert.near(0.31, badge.left, 1e-9)
                assert.near(0.93, badge.right, 1e-9)
                assert.near(0.07, badge.top, 1e-9)
                assert.near(0.69, badge.bottom, 1e-9)
            end
        end)

        it("should draw a quest started by an object as a cogwheel with the quest's icon in its very corner", function()
            local frame = IconFrame()

            Draw(frame, "Object")

            assert.are.equal(OBJECT_ICON, frame.texture.file)
            assert.are.equal(QUEST_ICON, frame.overlayTexture.file)
            local badge = BadgeEdges(frame.overlayTexture)
            assert.near(0.38, badge.left, 1e-9)
            assert.near(1, badge.right, 1e-9)
            assert.near(0, badge.top, 1e-9)
            assert.near(0.62, badge.bottom, 1e-9)
        end)

        it("should draw a starter's frame reused from the pool for an NPC's quest without the starter's picture or badge", function()
            local HBDPins = QuestieLoader:ImportModule("HBDPins")
            HBDPins.RemoveMinimapIcon, HBDPins.RemoveWorldMapIcon = function() end, function() end
            QuestieLoader:ImportModule("QuestieDBMIntegration").UnregisterHudQuestIcon = function() end
            QuestieWaypoints.RemoveOwner = function() end
            QuestieMap.questIdFrames = {}
            local frame = IconFrame()
            Draw(frame, "Object")
            frame._loaded = true -- drawn on the map

            frame:Unload()
            Draw(frame, nil)

            assert.are.equal(QUEST_ICON, frame.texture.file)
            assert.is_false(frame.overlayTexture.shown)
        end)

        it("should stop drawing a starter's frame as one piece before the pool hands it out again", function()
            -- Townsfolk icons drawn on a pooled frame set only its image
            local HBDPins = QuestieLoader:ImportModule("HBDPins")
            HBDPins.RemoveMinimapIcon, HBDPins.RemoveWorldMapIcon = function() end, function() end
            QuestieLoader:ImportModule("QuestieDBMIntegration").UnregisterHudQuestIcon = function() end
            QuestieWaypoints.RemoveOwner = function() end
            QuestieMap.questIdFrames = {}
            local frame = IconFrame()
            Draw(frame, "Object")
            frame._loaded = true -- drawn on the map

            frame:Unload()

            assert.is_false(frame.flattensRenderLayers)
        end)

        it("should keep the rest of the badge's texture clear instead of repeating its edges across the icon", function()
            local frame = IconFrame()

            Draw(frame, "itemFromMonster")

            assert.are.equal("CLAMPTOBLACKADDITIVE", frame.overlayTexture.wrapHorizontal)
            assert.are.equal("CLAMPTOBLACKADDITIVE", frame.overlayTexture.wrapVertical)
        end)

        it("should fade the badge with the starter's picture", function()
            Questie.db.profile.iconFadeLevel = 0.3
            local frame = IconFrame()
            Draw(frame, "Object")

            frame:FadeOut()
            assert.are.equal(0.3, frame.overlayTexture.alpha)

            frame:FadeIn()
            assert.are.equal(1, frame.overlayTexture.alpha)
        end)
    end)

    describe("ShouldBeHidden", function()
        describe("quest category lookups", function()
            before_each(function()
                spy.on(QuestieDB, "IsRepeatable")
                spy.on(QuestieDB, "IsActiveEventQuest")
                spy.on(QuestieDB, "IsDungeonQuest")
                spy.on(QuestieDB, "IsRaidQuest")
                spy.on(QuestieDB, "IsPvPQuest")
            end)

            for _, iconType in ipairs({"monster", "object", "item", "event", "complete"}) do
                it("skips category lookups for " .. iconType .. " icons", function()
                    QuestieFrameInstance.data.Type = iconType
                    Questie.db.profile.enableAvailable = false
                    Questie.db.profile.showRepeatableQuests = false
                    Questie.db.profile.showEventQuests = false
                    Questie.db.profile.showDungeonQuests = false
                    Questie.db.profile.showRaidQuests = false
                    Questie.db.profile.showPvPQuests = false

                    assert.is_false(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))

                    assert.spy(QuestieDB.IsRepeatable).was.not_called()
                    assert.spy(QuestieDB.IsActiveEventQuest).was.not_called()
                    assert.spy(QuestieDB.IsDungeonQuest).was.not_called()
                    assert.spy(QuestieDB.IsRaidQuest).was.not_called()
                    assert.spy(QuestieDB.IsPvPQuest).was.not_called()
                end)
            end

            it("skips category lookups for available icons already hidden by map settings", function()
                QuestieFrameInstance.data.Type = "available"
                Questie.db.profile.enableMapIcons = false

                assert.is_true(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))

                assert.spy(QuestieDB.IsRepeatable).was.not_called()
                assert.spy(QuestieDB.IsActiveEventQuest).was.not_called()
                assert.spy(QuestieDB.IsDungeonQuest).was.not_called()
                assert.spy(QuestieDB.IsRaidQuest).was.not_called()
                assert.spy(QuestieDB.IsPvPQuest).was.not_called()
            end)
        end)

        it("should return true when all icons are disabled", function()
            Questie.db.profile.enabled = false

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true when frame is map icon and map icons are disabled", function()
            Questie.db.profile.enableMapIcons = false
            QuestieFrameInstance.miniMapIcon = false

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true when frame is minimap icon and minimap icons are disabled", function()
            Questie.db.profile.enableMiniMapIcons = false
            QuestieFrameInstance.miniMapIcon = true

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true when icon type is complete and turn in icons are disabled", function()
            Questie.db.profile.enableTurnins = false
            QuestieFrameInstance.data.Type = "complete"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true when icon type is monster and objective icons are disabled", function()
            Questie.db.profile.enableObjectives = false
            QuestieFrameInstance.data.Type = "monster"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        describe("hideUnfocusedQuestObjectiveIcons", function()
            local savedFocus

            before_each(function()
                savedFocus = Questie.db.char.TrackerFocus
                Questie.db.profile.hideUnfocusedQuestObjectiveIcons = true
                QuestieFrameInstance.data.Type = "monster"
            end)

            after_each(function()
                Questie.db.char.TrackerFocus = savedFocus
            end)

            it("should hide objective icons of a quest that is not focused", function()
                Questie.db.char.TrackerFocus = 456

                assert.is_true(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))
            end)

            it("should show objective icons of the focused quest", function()
                Questie.db.char.TrackerFocus = 123

                assert.is_false(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))
            end)

            it("should show all objective icons when no quest is focused", function()
                Questie.db.char.TrackerFocus = nil

                assert.is_false(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))
            end)

            it("should show objective icons of other quests when the setting is off", function()
                Questie.db.char.TrackerFocus = 456
                Questie.db.profile.hideUnfocusedQuestObjectiveIcons = false

                assert.is_false(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))
            end)

            it("should not hide turn-in icons of other quests", function()
                Questie.db.char.TrackerFocus = 456
                QuestieFrameInstance.data.Type = "complete"

                assert.is_false(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))
            end)
        end)

        it("should return true when icon type is object and objective icons are disabled", function()
            Questie.db.profile.enableObjectives = false
            QuestieFrameInstance.data.Type = "object"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true when icon type is event and objective icons are disabled", function()
            Questie.db.profile.enableObjectives = false
            QuestieFrameInstance.data.Type = "event"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true when icon type is item and objective icons are disabled", function()
            Questie.db.profile.enableObjectives = false
            QuestieFrameInstance.data.Type = "item"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true when frame coords are unexplored and unexplored icons should be hidden", function()
            QuestieMap.utils.IsExplored = spy.new(function() return false end)
            Questie.db.profile.hideUnexploredMapIcons = true
            QuestieFrameInstance.UiMapID = 1
            QuestieFrameInstance.x = 50
            QuestieFrameInstance.y = 60

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
            assert.spy(QuestieMap.utils.IsExplored).was.called_with(1, 50, 60)
        end)

        it("should return false when frame coords are explored and unexplored icons should be hidden", function()
            QuestieMap.utils.IsExplored = spy.new(function() return true end)
            Questie.db.profile.hideUnexploredMapIcons = true
            QuestieFrameInstance.UiMapID = 1
            QuestieFrameInstance.x = 50
            QuestieFrameInstance.y = 60

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
            assert.spy(QuestieMap.utils.IsExplored).was.called_with(1, 50, 60)
        end)

        it("should return true when quest notes should not be shown and untracked icons should be hidden", function()
            QuestieQuest.ShouldShowQuestNotes = spy.new(function() return false end)
            Questie.db.profile.hideUntrackedQuestsMapIcons = true
            QuestieFrameInstance.data.Id = 123

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
            assert.spy(QuestieQuest.ShouldShowQuestNotes).was.called_with(QuestieQuest, 123)
        end)

        it("should return false when quest notes should be shown and untracked icons should be hidden", function()
            QuestieQuest.ShouldShowQuestNotes = spy.new(function() return true end)
            Questie.db.profile.hideUntrackedQuestsMapIcons = true
            QuestieFrameInstance.data.Id = 123

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
            assert.spy(QuestieQuest.ShouldShowQuestNotes).was.called_with(QuestieQuest, 123)
        end)

        it("should keep a completed turn-in pin when untracked icons are hidden", function()
            QuestieQuest.ShouldShowQuestNotes = spy.new(function() return false end)
            Questie.db.profile.hideUntrackedQuestsMapIcons = true
            Questie.db.profile.showUntrackedTurnInIcons = true
            QuestieFrameInstance.data.Type = "complete"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should hide a completed turn-in pin when untracked turn-ins are turned off", function()
            QuestieQuest.ShouldShowQuestNotes = spy.new(function() return false end)
            Questie.db.profile.hideUntrackedQuestsMapIcons = true
            Questie.db.profile.showUntrackedTurnInIcons = false
            QuestieFrameInstance.data.Type = "complete"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when untracked icons should be hidden", function()
            QuestieQuest.ShouldShowQuestNotes = spy.new(function() return false end)
            Questie.db.profile.hideUntrackedQuestsMapIcons = true
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
            assert.spy(QuestieQuest.ShouldShowQuestNotes).was.not_called()
        end)

        for _, iconType in ipairs({"available", "complete", "monster", "object", "event", "item"}) do
            it("should return true for " .. iconType .. " icons of a quest the player hid, and only of that one", function()
                QuestieFrameInstance.data.Type = iconType
                Questie.db.char.hidden[456] = true
                assert.is_false(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))

                Questie.db.char.hidden[123] = true
                assert.is_true(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))
            end)
        end

        it("should return true for a party member's icons of a quest the player hid", function()
            QuestieFrameInstance.data.ObjectiveData = {IsPartyObjective = true}
            assert.is_false(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))

            Questie.db.char.hidden[123] = true
            assert.is_true(QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance))
        end)

        it("should return true when ObjectiveData is set and icons should be hidden", function()
            QuestieFrameInstance.data.ObjectiveData = {HideIcons = true}

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true when QuestData is set and icons should be hidden for icons that are not complete", function()
            QuestieFrameInstance.data.Type = "monster"
            QuestieFrameInstance.data.QuestData = {HideIcons = true}

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false when QuestData is set and icons should be hidden for complete icons", function()
            QuestieFrameInstance.data.Type = "complete"
            QuestieFrameInstance.data.QuestData = {HideIcons = true}

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should return true for available repeatable icons when all available quests are hidden", function()
            QuestieDB.IsRepeatable = function() return true end
            Questie.db.profile.showAvailableQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return true for available icons when available icons should be hidden", function()
            Questie.db.profile.enableAvailable = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when available icons should be hidden but quest is repeatable", function()
            QuestieDB.IsRepeatable = function() return true end
            Questie.db.profile.enableAvailable = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should return true for available icons when repeatable icons should be hidden", function()
            QuestieDB.IsRepeatable = function() return true end
            Questie.db.profile.showRepeatableQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when repeatable icons should be hidden but quest is normal", function()
            Questie.db.profile.showRepeatableQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should return true for available icons when event icons should be hidden", function()
            QuestieDB.IsActiveEventQuest = function() return true end
            Questie.db.profile.showEventQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when event icons should be hidden but quest is normal", function()
            Questie.db.profile.showEventQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should return true for available icons when dungeon icons should be hidden", function()
            QuestieDB.IsDungeonQuest = function() return true end
            Questie.db.profile.showDungeonQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when dungeon icons should be hidden but quest is normal", function()
            Questie.db.profile.showDungeonQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should return true for available icons when raid icons should be hidden", function()
            QuestieDB.IsRaidQuest = function() return true end
            Questie.db.profile.showRaidQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when raid icons should be hidden but quest is normal", function()
            Questie.db.profile.showRaidQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should return true for available icons when PvP icons should be hidden", function()
            QuestieDB.IsPvPQuest = function() return true end
            Questie.db.profile.showPvPQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when PvP icons should be hidden but quest is normal", function()
            Questie.db.profile.showPvPQuests = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should return true for available icons when item drop icons should be hidden", function()
            Questie.db.profile.enableAvailableItems = false
            QuestieFrameInstance.data.Type = "available"
            QuestieFrameInstance.data.StarterType = "itemFromMonster"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when item drop icons should be hidden but quest is not started by a drop", function()
            Questie.db.profile.enableAvailableItems = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)

        it("should return true for available icons when quest is rune quest and should be hidden", function()
            Questie.IsSoD = true
            QuestieDB.IsRuneAndShouldBeHidden = function() return true end
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_true(result)
        end)

        it("should return false for available icons when not SoD", function()
            Questie.IsSoD = false
            QuestieFrameInstance.data.Type = "available"

            local result = QuestieFrame.private.ShouldBeHidden(QuestieFrameInstance)

            assert.is_false(result)
        end)
    end)

    describe("SetHoverHighlight", function()
        ---@return Texture
        local function CreateIconTexture()
            return {
                width = 16,
                height = 16,
                fillsFrame = true,
                ClearAllPoints = function(self) self.fillsFrame = false end,
                SetPoint = function() end,
                SetSize = function(self, width, height) self.width, self.height = width, height end,
                SetAllPoints = function(self) self.fillsFrame = true; self.width, self.height = 16, 16 end,
                GetWidth = function(self) return self.width end,
                GetHeight = function(self) return self.height end,
                SetVertexColor = function() end,
                GetVertexColor = function() return 1, 1, 1, 1 end,
            }
        end

        ---@return IconFrame
        local function CreateHoverIcon()
            return {
                data = {Type = "monster", ObjectiveData = {Color = {0.5, 0.25, 0.75}}},
                texture = CreateIconTexture(),
                overlayTexture = CreateIconTexture(),
                glowTexture = {
                    shown = false,
                    width = 16,
                    height = 16,
                    SetSize = function(self, width, height) self.width, self.height = width, height end,
                    GetWidth = function(self) return self.width end,
                    GetHeight = function(self) return self.height end,
                    SetVertexColor = function(self, r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end,
                    Show = function(self) self.shown = true end,
                    Hide = function(self) self.shown = false end,
                    IsShown = function(self) return self.shown end,
                },
                GetWidth = function() return 16 end,
                GetHeight = function() return 16 end,
                miniMapIcon = false,
            }
        end

        it("should grow the icon textures and show a white glow while highlighted", function()
            local icon = CreateHoverIcon()

            QuestieFrame.private.SetHoverHighlight(icon, true)

            assert.are.equal(16 * 1.2, icon.texture:GetWidth())
            assert.are.equal(16 * 1.2, icon.overlayTexture:GetWidth())
            assert.is_false(icon.texture.fillsFrame)
            assert.is_true(icon.glowTexture:IsShown())
            assert.are.equal(16 * 1.2 * 1.5, icon.glowTexture:GetWidth())
            assert.are.equal(1, icon.glowTexture.r)
            assert.are.equal(1, icon.glowTexture.g)
            assert.are.equal(1, icon.glowTexture.b)
        end)

        it("should fill the frame again and hide the glow when the highlight ends", function()
            Questie.db.profile.alwaysGlowMap = false
            local icon = CreateHoverIcon()

            QuestieFrame.private.SetHoverHighlight(icon, true)
            QuestieFrame.private.SetHoverHighlight(icon, false)

            assert.are.equal(16, icon.texture:GetWidth())
            assert.are.equal(16, icon.overlayTexture:GetWidth())
            assert.is_true(icon.texture.fillsFrame)
            assert.is_false(icon.glowTexture:IsShown())
        end)

        it("should restore the colored always-glow behind the icon", function()
            local icon = CreateHoverIcon()

            QuestieFrame.private.SetHoverHighlight(icon, true)
            QuestieFrame.private.SetHoverHighlight(icon, false)

            assert.are.equal(16 * 1.13, icon.glowTexture:GetWidth())
            assert.are.equal(0.5, icon.glowTexture.r)
            assert.are.equal(0.25, icon.glowTexture.g)
            assert.are.equal(0.75, icon.glowTexture.b)
        end)

        it("should highlight minimap icons without scaling the frame", function()
            local icon = CreateHoverIcon()
            icon.miniMapIcon = true
            icon.SetScale = spy.new(function() end)

            QuestieFrame.private.SetHoverHighlight(icon, true)

            assert.are.equal(16 * 1.2, icon.texture:GetWidth())
            assert.is_true(icon.glowTexture:IsShown())
            assert.spy(icon.SetScale).was.not_called()
        end)

        it("should restore the minimap always-glow behind a minimap icon", function()
            local icon = CreateHoverIcon()
            icon.miniMapIcon = true
            Questie.db.profile.alwaysGlowMap = false

            QuestieFrame.private.SetHoverHighlight(icon, true)
            QuestieFrame.private.SetHoverHighlight(icon, false)

            assert.are.equal(16, icon.texture:GetWidth())
            assert.is_true(icon.glowTexture:IsShown())
            assert.are.equal(0.5, icon.glowTexture.r)
        end)

        it("should follow a frame resize while highlighted", function()
            local icon = CreateHoverIcon()
            QuestieFrame.private.SetHoverHighlight(icon, true)
            icon.GetWidth = function() return 20 end
            icon.GetHeight = function() return 20 end

            QuestieFrame.private.OnSizeChanged(icon)

            assert.are.equal(20 * 1.2, icon.texture:GetWidth())
            assert.are.equal(20 * 1.2 * 1.5, icon.glowTexture:GetWidth())
        end)

        it("should ignore size changes while not highlighted", function()
            local icon = CreateHoverIcon()

            QuestieFrame.private.OnSizeChanged(icon)

            assert.is_true(icon.texture.fillsFrame)
            assert.are.equal(16, icon.texture:GetWidth())
        end)

        it("should keep the hover textures in step when the icon is rescaled", function()
            local icon = CreateHoverIcon()
            QuestieFrame.private.SetHoverHighlight(icon, true)
            icon.GetWidth = function() return 20 end
            icon.GetHeight = function() return 20 end

            QuestieFrame.private.GlowUpdate(icon)

            assert.are.equal(20 * 1.2, icon.texture:GetWidth())
            assert.are.equal(20 * 1.2 * 1.5, icon.glowTexture:GetWidth())
            assert.are.equal(1, icon.glowTexture.r)
        end)

        it("should apply the hover glow when the icon is shown while highlighted", function()
            local icon = CreateHoverIcon()
            QuestieFrame.private.SetHoverHighlight(icon, true)
            icon.glowTexture:Hide()

            QuestieFrame.private.BaseOnShow(icon)

            assert.is_true(icon.glowTexture:IsShown())
            assert.are.equal(16 * 1.2, icon.texture:GetWidth())
            assert.are.equal(16 * 1.2 * 1.5, icon.glowTexture:GetWidth())
        end)

        it("should forget the highlight and restore the textures when the icon unloads", function()
            local HBDPins = QuestieLoader:ImportModule("HBDPins")
            HBDPins.RemoveMinimapIcon = function() end
            HBDPins.RemoveWorldMapIcon = function() end
            dofile("Modules/FramePool/QuestieFrame.lua")
            QuestieLoader:ImportModule("QuestieDBMIntegration").UnregisterHudQuestIcon = function() end
            QuestieMap.questIdFrames = {}
            QuestieWaypoints.RemoveOwner = function() end
            local function Texture()
                return {
                    Hide = function() end,
                    SetVertexColor = function() end,
                    ClearAllPoints = function() end,
                    SetAllPoints = function(self) self.fillsFrame = true end,
                }
            end
            local icon = {_loaded = true, data = {Id = 123}, texture = Texture(), glowTexture = Texture(),
                overlayTexture = Texture(), SetScript = function() end, GetName = function() return "QuestieFrame1" end,
                Hide = function() end, SetFlattensRenderLayers = function() end, questLogHovered = true}

            QuestieFrame.private.Unload(icon)

            assert.is_nil(icon.questLogHovered)
            assert.is_true(icon.texture.fillsFrame)
            assert.is_true(icon.overlayTexture.fillsFrame)
        end)
    end)
end)
