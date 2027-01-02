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
    ---@type MapIconTooltip
    local MapIconTooltip
    ---@type IconHighlight
    local IconHighlight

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
        MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
        MapIconTooltip.Release = spy.new(function() end)
        IconHighlight = QuestieLoader:ImportModule("IconHighlight")
        IconHighlight.StartHover = spy.new(function() end)
        IconHighlight.EndHover = spy.new(function() end)
        IconHighlight.Forget = spy.new(function() end)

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

    describe("quest diagram shortcut", function()
        local open, link, waypoint, alt, ctrl, shift, chat, globals, queueMock

        before_each(function()
            globals = {
                InCombatLockdown = _G.InCombatLockdown,
                WorldMapFrame = _G.WorldMapFrame, TomTom = _G.TomTom,
                IsAltKeyDown = _G.IsAltKeyDown, IsControlKeyDown = _G.IsControlKeyDown, IsShiftKeyDown = _G.IsShiftKeyDown,
                ChatEdit_GetActiveWindow = _G.ChatEdit_GetActiveWindow, ChatEdit_InsertLink = _G.ChatEdit_InsertLink,
            }
            dofile("Modules/Tracker/TrackerShortcuts.lua")
            open = spy.new(function() end)
            link = spy.new(function() end)
            waypoint = spy.new(function() end)
            alt, ctrl, shift, chat = false, false, false, nil
            _G.IsAltKeyDown = function() return alt end
            _G.IsControlKeyDown = function() return ctrl end
            _G.IsShiftKeyDown = function() return shift end
            _G.ChatEdit_GetActiveWindow = function() return chat end
            _G.ChatEdit_InsertLink = link
            _G.WorldMapFrame = {IsShown = function() return false end}
            _G.TomTom = {AddWaypoint = waypoint}
            QuestieLoader:ImportModule("QuestieLink").GetQuestLinkStringById = function() return "quest link" end
            QuestieFrame.Initialize(open)
            QuestieFrameInstance.UiMapID = 1
            QuestieFrameInstance.x, QuestieFrameInstance.y = 25, 75
            QuestieFrameInstance.data.QuestData = {Id = 123}
            Questie.db.profile.trackerEnabled = true
            Questie.db.profile.trackerbindShowChainDiagram = "altleft"
        end)

        after_each(function()
            if queueMock then queueMock:revert() end
            queueMock = nil
            _G.InCombatLockdown = globals.InCombatLockdown
            _G.WorldMapFrame, _G.TomTom = globals.WorldMapFrame, globals.TomTom
            _G.IsAltKeyDown, _G.IsControlKeyDown, _G.IsShiftKeyDown = globals.IsAltKeyDown, globals.IsControlKeyDown, globals.IsShiftKeyDown
            _G.ChatEdit_GetActiveWindow, _G.ChatEdit_InsertLink = globals.ChatEdit_GetActiveWindow, globals.ChatEdit_InsertLink
        end)

        it("opens the diagram from world map and minimap quest pins", function()
            alt = true
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")
            QuestieFrameInstance.miniMapIcon = true
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")

            assert.spy(open).was.called(2)
            assert.spy(open).was.called_with(123)
        end)

        it("uses the current binding and runs only the matching map action", function()
            ctrl = true
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")
            assert.spy(waypoint).was.called(1)
            assert.spy(open).was.not_called()

            Questie.db.profile.trackerbindShowChainDiagram = "ctrlleft"
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")
            assert.spy(waypoint).was.called(1)
            assert.spy(open).was.called_with(123)
        end)

        it("keeps Shift-click linking to chat and leaves non-quest pins alone", function()
            Questie.db.profile.trackerbindShowChainDiagram = "shiftleft"
            shift, chat = true, {}
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")
            assert.spy(link).was.called_with("quest link")

            QuestieFrameInstance.data.QuestData = nil
            QuestieFrameInstance.data.Type = "townsfolk"
            QuestieFrame.private.OnClick(QuestieFrameInstance, "LeftButton")
            assert.spy(open).was.not_called()
        end)

        it("ignores an unmatched captured right click while pass-through waits for combat to end", function()
            local passes, locked = true, false
            local remove = spy.new(function() end)
            local retry
            queueMock = require("luassert.stub")(QuestieLoader:ImportModule("QuestieCombatQueue"), "Queue", function(_, callback, frame)
                retry = function() callback(frame) end
                return true
            end)
            _G.InCombatLockdown = function() return locked end
            _G.TomTom.RemoveWaypoint = remove
            local saved = {1, 0.5, 0.5}
            Questie.db.char._tom_waypoint = saved
            QuestieFrameInstance.watchingRightShortcut = true
            QuestieFrameInstance.ShouldButtonPassThrough = function() return passes end
            QuestieFrameInstance.SetPassThroughButtons = function(_, button) passes = button == "RightButton" end
            Questie.db.profile.trackerbindShowChainDiagram = "altright"
            alt = true
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)

            locked, alt, ctrl = true, false, true
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            assert.is_false(passes)
            QuestieFrame.private.OnClick(QuestieFrameInstance, "RightButton")
            assert.spy(open).was.not_called()
            assert.spy(remove).was.not_called()
            assert.spy(waypoint).was.not_called()
            assert.are.equal(saved, Questie.db.char._tom_waypoint)
            locked = false
            retry()
            assert.is_true(passes)
        end)

        it("restores ordinary right-click pass-through when the Questie tracker is disabled", function()
            local passes = true
            QuestieFrameInstance.watchingRightShortcut = true
            QuestieFrameInstance.ShouldButtonPassThrough = function() return passes end
            QuestieFrameInstance.SetPassThroughButtons = function(_, button) passes = button == "RightButton" end
            Questie.db.profile.trackerbindShowChainDiagram = "right"

            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            assert.is_false(passes)
            Questie.db.profile.trackerEnabled = false
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            assert.is_true(passes)
            QuestieFrame.private.OnClick(QuestieFrameInstance, "RightButton")
            assert.spy(open).was.not_called()

            Questie.db.profile.trackerEnabled = true
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            assert.is_false(passes)
            QuestieFrame.private.OnClick(QuestieFrameInstance, "RightButton")
            assert.spy(open).was.called_with(123)
        end)

        it("passes unmatched right clicks to Blizzard when the modifier changes or the pin hides", function()
            local passes = true
            QuestieFrameInstance.watchingRightShortcut = true
            QuestieFrameInstance.ShouldButtonPassThrough = function() return passes end
            QuestieFrameInstance.SetPassThroughButtons = function(_, button) passes = button == "RightButton" end
            QuestieFrameInstance.UnregisterEvent = spy.new(function() end)
            QuestieFrameInstance.glowTexture = {Hide = function() end}
            Questie.db.profile.trackerbindShowChainDiagram = "altright"

            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            assert.is_true(passes)
            alt = true
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            assert.is_false(passes)
            QuestieFrame.private.OnClick(QuestieFrameInstance, "RightButton")
            assert.spy(open).was.called_with(123)
            alt = false
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            assert.is_true(passes)
            alt = true
            QuestieFrame.EnsureRightClickPassThrough(QuestieFrameInstance)
            QuestieFrame.private.BaseOnHide(QuestieFrameInstance)
            assert.is_true(passes)
            assert.spy(QuestieFrameInstance.UnregisterEvent).was.called_with(QuestieFrameInstance, "MODIFIER_STATE_CHANGED")
        end)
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

    it("ends only its own tooltip when the cursor leaves the icon, and leaves another holder's", function()
        local savedGameTooltip = _G.GameTooltip
        local tooltip = {Hide = spy.new(function() end)}
        _G.GameTooltip = tooltip

        QuestieFrame.private.OnLeave(QuestieFrameInstance)
        _G.GameTooltip = savedGameTooltip

        assert.spy(MapIconTooltip.Release).was.called(1)
        assert.are.equal(QuestieFrameInstance, MapIconTooltip.Release.calls[1].refs[1])
        assert.are.equal(tooltip, MapIconTooltip.Release.calls[1].refs[2])
        assert.spy(tooltip.Hide).was.not_called()
    end)

    describe("icon events", function()
        local heard, saved, reportError, QuestieCompat, originalOpenWorldMap

        -- An icon complete enough to unload.
        local function Icon(data)
            local function Region() return {Hide = function() end, SetVertexColor = function() end} end
            return {data = data, minimapTwin = {}, texture = Region(), glowTexture = Region(), overlayTexture = Region(),
                SetScript = function() end, GetName = function() return "QuestieFrame1" end, Hide = function() end,
                SetFlattensRenderLayers = function() end}
        end

        -- Records each event with what the icon showed at that moment.
        local function Listen(event)
            QuestieFrame.Subscribe(event, function(icon, data)
                heard[#heard + 1] = {event = event, icon = icon, data = data, iconData = icon.data, twin = icon.minimapTwin}
            end)
        end

        before_each(function()
            heard = {}
            saved = {WorldMapFrame = _G.WorldMapFrame, error = Questie.Error,
                IsModifierKeyDown = _G.IsModifierKeyDown, IsControlKeyDown = _G.IsControlKeyDown,
                ChatEdit_GetActiveWindow = _G.ChatEdit_GetActiveWindow, IsShiftKeyDown = _G.IsShiftKeyDown,
                ChatEdit_InsertLink = _G.ChatEdit_InsertLink}
            QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            originalOpenWorldMap = QuestieCompat.OpenWorldMap
            QuestieCompat.OpenWorldMap = spy.new(function() end)
            reportError = spy.new(function() end)
            Questie.Error = reportError
            local HBDPins = QuestieLoader:ImportModule("HBDPins")
            HBDPins.RemoveMinimapIcon = function() end
            HBDPins.RemoveWorldMapIcon = function() end
            dofile("Modules/FramePool/QuestieFrame.lua")
            QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
            QuestieLoader:ImportModule("QuestieDBMIntegration").UnregisterHudQuestIcon = function() end
            QuestieMap.questIdFrames = {}
        end)

        after_each(function()
            QuestieCompat.OpenWorldMap = originalOpenWorldMap
            for name, value in pairs(saved) do _G[name] = value end
            Questie.Error = saved.error
        end)

        it("tells features when an icon shows, hides or fades, by Questie's own hiding apart from natively", function()
            Listen("VisibilityChanged")
            Listen("NativeVisibilityChanged")
            local icon, shown = QuestieFrameInstance, true
            icon.IsShown = function() return shown end
            icon.Hide = function() shown = false end
            icon.Show = function() shown = true end
            local function Texture()
                return {Hide = function() end, GetVertexColor = function() return 1, 1, 1, 1 end, SetVertexColor = function() end}
            end
            icon.texture, icon.glowTexture = Texture(), Texture()

            QuestieFrame.private.BaseOnShow(icon)
            QuestieFrame.private.BaseOnHide(icon)
            QuestieFrame.private.FakeHide(icon)
            QuestieFrame.private.FakeShow(icon)
            QuestieFrame.private.FadeOut(icon)
            QuestieFrame.private.FadeIn(icon)

            local events = {}
            for i, event in ipairs(heard) do
                assert.are.equal(icon, event.icon)
                events[i] = event.event
            end
            assert.are.same({"NativeVisibilityChanged", "NativeVisibilityChanged", "VisibilityChanged", "VisibilityChanged",
                "VisibilityChanged", "VisibilityChanged"}, events)
        end)

        it("tells features an icon unloads, also at once while queued and again as the queue finishes, while it shows its data", function()
            Listen("Unload")
            local data = {Id = 123}
            local queued = Icon(data)
            local twin = queued.minimapTwin

            QuestieFrame.private.Unload(queued)
            assert.is_true(queued._needsUnload)
            -- Its highlight goes at once too: the pool may hand it out again before the hover ends.
            assert.spy(IconHighlight.Forget).was.called(1)
            assert.are.equal(queued, IconHighlight.Forget.calls[1].refs[1])
            -- The draw queue reaches it and finishes the unload.
            queued._loaded = true
            QuestieFrame.private.Unload(queued)

            assert.are.equal(2, #heard)
            for _, event in ipairs(heard) do
                assert.are.equal(queued, event.icon)
                assert.are.equal(data, event.iconData)
                assert.are.equal(twin, event.twin)
            end
            assert.is_nil(queued.data)
            assert.is_nil(queued.minimapTwin)

            local drawn = Icon(data)
            drawn._loaded, drawn.poolGeneration = true, 2
            QuestieFrame.private.Unload(drawn)
            assert.are.equal(3, #heard)
            assert.are.equal(data, heard[3].iconData)
            assert.is_nil(drawn.data)
            assert.are.equal(2, drawn.poolGeneration)
        end)

        it("finishes an unload whatever a listener does, and reports a failing listener once", function()
            local failures = 0
            QuestieFrame.Subscribe("Unload", function()
                failures = failures + 1
                error("broken feature")
            end)
            Listen("Unload")
            local first, second = Icon({Id = 1}), Icon({Id = 2})
            first._loaded, second._loaded = true, true

            QuestieFrame.private.Unload(first)
            QuestieFrame.private.Unload(second)

            assert.are.equal(2, #heard)
            -- The failing listener still hears every unload: skipping one would leak what it owns.
            assert.are.equal(2, failures)
            assert.spy(reportError).was.called(1)
            assert.is_nil(first.data)
            assert.is_nil(second.data)
        end)

        it("forgets the flash size and hidden state when the icon unloads", function()
            local icon = Icon({Id = 123})
            icon._loaded, icon._hidden_by_flash, icon._size = true, true, 16

            QuestieFrame.private.Unload(icon)

            assert.is_nil(icon._hidden_by_flash)
            assert.is_nil(icon._size)
        end)

        it("leaves a plain left-click on an icon on its own map to features", function()
            Listen("Click")
            _G.IsModifierKeyDown = function() return false end
            _G.IsControlKeyDown = function() return false end
            _G.WorldMapFrame = {IsShown = function() return true end, GetMapID = function() return 10 end,
                SetMapID = spy.new(function() end)}
            local icon = QuestieFrameInstance
            icon.UiMapID = 10

            QuestieFrame.private.OnClick(icon, "LeftButton")
            assert.are.equal(1, #heard)
            assert.are.equal(icon, heard[1].icon)

            -- Right clicks stay with the client, and a click on another map's icon opens that map.
            QuestieFrame.private.OnClick(icon, "RightButton")
            assert.spy(WorldMapFrame.SetMapID).was.not_called()
            assert.are.equal(1, #heard)
            icon.UiMapID = 11
            QuestieFrame.private.OnClick(icon, "LeftButton")
            assert.spy(QuestieCompat.OpenWorldMap).was.called_with(11)
            assert.are.equal(1, #heard)
            -- Modifier clicks keep their own actions.
            icon.UiMapID = 10
            _G.IsModifierKeyDown = function() return true end
            _G.ChatEdit_GetActiveWindow = function() return nil end
            _G.IsShiftKeyDown = function() return false end
            QuestieFrame.private.OnClick(icon, "LeftButton")
            assert.are.equal(1, #heard)
        end)

        it("leaves a plain left-click on a minimap icon to features, unless chat takes the quest's link", function()
            Listen("Click")
            _G.IsModifierKeyDown = function() return false end
            _G.IsControlKeyDown = function() return false end
            _G.IsShiftKeyDown = function() return false end
            _G.ChatEdit_GetActiveWindow = function() return nil end
            -- An open world map changes nothing for minimap icons.
            _G.WorldMapFrame = {IsShown = function() return true end}
            local icon = QuestieFrameInstance
            icon.UiMapID, icon.miniMapIcon, icon.data.QuestData = 10, true, {}

            QuestieFrame.private.OnClick(icon, "LeftButton")
            assert.are.equal(1, #heard)
            assert.are.equal(icon, heard[1].icon)

            _G.ChatEdit_GetActiveWindow = function() return {} end
            _G.ChatEdit_InsertLink = spy.new(function() end)
            QuestieLoader:ImportModule("QuestieLink").GetQuestLinkStringById = function(id) return "link " .. id end
            QuestieFrame.private.OnClick(icon, "LeftButton")
            assert.spy(ChatEdit_InsertLink).was.called_with("link 123")
            _G.ChatEdit_GetActiveWindow = function() return nil end
            _G.IsModifierKeyDown = function() return true end
            QuestieFrame.private.OnClick(icon, "LeftButton")
            assert.are.equal(1, #heard)
        end)
    end)

    it("keeps the glow ring as large as IconHighlight grew it through every glow update", function()
        local glow = {IsShown = function() return true end, GetWidth = function(self) return self.width end,
            SetSize = function(self, width, height) self.width, self.height = width, height end, SetVertexColor = function() end}
        local icon = {glowTexture = glow, texture = {a = 1}, GetWidth = function() return 10 end, GetHeight = function() return 20 end}

        icon.glowScale = 2
        QuestieFrame.private.GlowUpdate(icon)
        assert.are.near(22.6, glow.width, 1e-9)
        assert.are.near(45.2, glow.height, 1e-9)
        icon.glowScale = nil
        QuestieFrame.private.GlowUpdate(icon)
        assert.are.near(11.3, glow.width, 1e-9)
        assert.are.near(22.6, glow.height, 1e-9)
    end)

    it("fits the picture and its overlay to the frame, centred and larger while grown, through every resize", function()
        local function Picture()
            local picture = {}
            function picture:ClearAllPoints() self.points = {} end
            function picture:SetPoint(point, frame, relativePoint) self.points[#self.points + 1] = {point, frame, relativePoint} end
            function picture:SetAllPoints(frame) self.points = {{"all", frame}} end
            function picture:SetSize(width, height) self.size = {width, height} end
            return picture
        end
        local size = 10
        local icon = {texture = Picture(), overlayTexture = Picture(), glowTexture = {IsShown = function() return false end},
            GetWidth = function() return size end, GetHeight = function() return size end}

        icon.pictureScale = 1.5
        QuestieFrame.private.GlowUpdate(icon)
        for _, picture in ipairs({icon.texture, icon.overlayTexture}) do
            assert.are.same({{"CENTER", icon, "CENTER"}}, picture.points)
            assert.are.same({15, 15}, picture.size)
        end
        -- Another map type sizes the icon anew while it is grown; HereBeDragons shows it again.
        size = 20
        QuestieFrame.private.GlowUpdate(icon)
        assert.are.same({30, 30}, icon.overlayTexture.size)
        size = 12
        QuestieFrame.private.BaseOnShow(icon)
        assert.are.same({18, 18}, icon.texture.size)
        -- A quest giver's icon is drawn anew, at its plain size, while it is hovered.
        icon.data = {}
        icon.texture.SetTexture, icon.texture.SetVertexColor, icon.overlayTexture.Hide = function() end, function() end, function() end
        icon.overlayTexture.SetTexture, icon.SetAlpha = function() end, function() end
        icon.SetSize = function(_, width) size = width end
        icon.SetFlattensRenderLayers = function() end
        QuestieFrame.private.UpdateTexture(icon, "texture")
        assert.are.same({24, 24}, icon.texture.size)

        icon.pictureScale = nil
        QuestieFrame.private.GlowUpdate(icon)
        assert.are.same({{"all", icon}}, icon.texture.points)
        assert.are.same({{"all", icon}}, icon.overlayTexture.points)
    end)

    it("refits a grown picture whenever its frame is resized, such as by a flash's pulse", function()
        local noop = function() end
        local function Picture()
            local picture = {ClearAllPoints = noop, SetPoint = noop, SetAllPoints = noop, SetTexture = noop, Hide = noop, SetAlpha = noop,
                SetVertexColor = noop, SetTexelSnappingBias = noop, SetSnapToPixelGrid = noop}
            function picture:SetSize(width, height) self.size = {width, height} end
            return picture
        end
        local scripts, size, height = {}, 10, 10
        local savedCreateFrame = _G.CreateFrame
        _G.CreateFrame = function()
            return {CreateTexture = function() return Picture() end, ShouldButtonPassThrough = function() return true end,
                GetWidth = function() return size end, GetHeight = function() return height end,
                GetName = function() return "QuestieFrame1" end, SetScript = function(_, name, script) scripts[name] = script end,
                SetSize = noop, RegisterForClicks = noop, Hide = noop}
        end
        local icon = QuestieFrame.CreateIconFrame(1, function() end)
        _G.CreateFrame = savedCreateFrame
        icon.glowTexture.IsShown = function() return false end
        icon.pictureScale = 1.5

        size, height = 16, 16
        scripts.OnSizeChanged(icon, size, height)
        assert.are.same({24, 24}, icon.texture.size)
        assert.are.same({24, 24}, icon.overlayTexture.size)

        -- A flash sets the width and the height one at a time.
        height = 20
        scripts.OnSizeChanged(icon, size, height)
        assert.are.same({24, 30}, icon.texture.size)
        assert.are.same({24, 30}, icon.overlayTexture.size)
    end)

    describe("hovering", function()
        local order

        local function MapIcon(data)
            return {data = data, texture = {GetVertexColor = function(self) return 1, 1, 1, self.a end, a = 1}}
        end

        before_each(function()
            order = {}
            IconHighlight.StartHover = function(icon) order[#order + 1] = {"highlight", icon} end
            IconHighlight.EndHover = function(icon, data) order[#order + 1] = {"end highlight", icon, data} end
            MapIconTooltip.ShowOnTooltip = function(icon, tooltip) order[#order + 1] = {"tooltip", icon, tooltip} end
            QuestieFrame.Subscribe("HoverStart", function(icon) order[#order + 1] = {"hover start", icon} end)
            QuestieFrame.Subscribe("HoverEnd", function(icon, data) order[#order + 1] = {"hover end", icon, data} end)
        end)

        local function Steps()
            local steps = {}
            for i, step in ipairs(order) do steps[i] = step[1] end
            return steps
        end

        it("starts the hover, then its highlight, then the tooltip, and none for an icon faded out to nothing", function()
            local icon = MapIcon({Id = 123, Type = "monster"})

            QuestieFrame.private.OnEnter(icon)
            assert.are.same({"hover start", "highlight", "tooltip"}, Steps())
            assert.are.equal(icon, order[2][2])
            assert.are.equal(GameTooltip, order[3][3])

            order = {}
            icon.texture.a = 0
            QuestieFrame.private.OnEnter(icon)
            assert.are.same({}, order)
        end)

        it("ends the cursor's hover with the data it started with, though the pool handed the icon out since", function()
            local data = {Id = 123, Type = "monster"}
            local icon = MapIcon(data)
            QuestieFrame.private.OnEnter(icon)
            order = {}

            icon.data = {Id = 7, Type = "complete"}
            QuestieFrame.private.OnLeave(icon)

            -- The highlight ends first, so HoverEnd listeners see the quest's icons put back.
            assert.are.same({"end highlight", "hover end"}, Steps())
            assert.are.same({icon, data}, {order[1][2], order[1][3]})
            assert.are.equal(icon, order[2][2])
            assert.are.equal(data, order[2][3])
        end)

        it("ends a hover with the icon's data when given none", function()
            QuestieFrame.ResetHoverHighlights(QuestieFrameInstance)

            assert.are.same({"end highlight", "hover end"}, Steps())
            assert.are.equal(QuestieFrameInstance.data, order[1][3])
            assert.are.equal(QuestieFrameInstance, order[2][2])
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
end)
