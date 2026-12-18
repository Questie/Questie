dofile("setupTests.lua")
dofile("Localization/l10n.lua")

describe("QuestieDBMIntegration", function()
    local originalCreateFrame, originalUIParent, originalDBM, originalGetInstanceInfo, originalIsInInstance
    local originalProfile, originalIcons, originalObjectIcon, originalWorldCoordinates
    local integration, eventFrame, delayed, enabledChanged, marker

    before_each(function()
        originalCreateFrame, originalUIParent, originalDBM = _G.CreateFrame, _G.UIParent, _G.DBM
        originalGetInstanceInfo, originalIsInInstance = _G.GetInstanceInfo, _G.IsInInstance
        originalProfile, originalIcons, originalObjectIcon = Questie.db.profile, Questie.usedIcons, Questie.ICON_TYPE_OBJECT
        originalWorldCoordinates = QuestieLoader:ImportModule("HBD").GetWorldCoordinatesFromZone
        eventFrame = {
            RegisterEvent = spy.new(function() end),
            UnregisterEvent = spy.new(function() end),
            SetScript = function() end,
        }
        _G.CreateFrame = function() return eventFrame end
        _G.UIParent = {HookScript = function() end, IsShown = function() return true end}
        _G.GetInstanceInfo = spy.new(function() return nil, nil, nil, nil, nil, nil, nil, 0 end)
        _G.IsInInstance = function() return false end
        marker = {Appear = spy.new(function() end), RegisterCallback = function() end}
        _G.DBM = {
            HudMap = {
                Version = 3,
                SetFixedZoom = function() end,
                SetFixedUpdateRate = function() end,
                ---@param _owner QuestieDBMIntegration
                ---@param _event string
                ---@param callback fun(event: string?, enabled: boolean)
                RegisterCallback = function(_owner, _event, callback) enabledChanged = callback end,
                UnregisterCallback = function() end,
                RegisterPositionMarker = spy.new(function() return marker end),
                FreeEncounterMarkerByTarget = spy.new(function() end),
            },
            ---@param _self table
            ---@param _delay number
            ---@param callback fun()
            Schedule = function(_self, _delay, callback) delayed = callback end,
            Unschedule = spy.new(function() end),
            AddMsg = function() end,
        }
        Questie.db.profile = {dbmHUDShowInteract = true}
        Questie.ICON_TYPE_OBJECT = 123
        Questie.usedIcons = {[123] = "texture"}
        QuestieLoader:ImportModule("HBD").GetWorldCoordinatesFromZone = function() return 0, 0, 0 end
        dofile("Modules/QuestieDBMIntegration.lua")
        integration = QuestieLoader:ImportModule("QuestieDBMIntegration")
    end)

    after_each(function()
        integration:ClearAll(true)
        _G.CreateFrame, _G.UIParent, _G.DBM = originalCreateFrame, originalUIParent, originalDBM
        _G.GetInstanceInfo, _G.IsInInstance = originalGetInstanceInfo, originalIsInInstance
        Questie.db.profile, Questie.usedIcons, Questie.ICON_TYPE_OBJECT = originalProfile, originalIcons, originalObjectIcon
        QuestieLoader:ImportModule("HBD").GetWorldCoordinatesFromZone = originalWorldCoordinates
    end)

    it("tracks actual enable, disable, and re-enable without activating stale callbacks", function()
        assert.is_false(integration.private.hudEnabled)
        integration:RegisterHudQuestIcon("first", 123, 1, 10, 20, 1, 1, 1)
        assert.spy(DBM.HudMap.RegisterPositionMarker).was.not_called()

        integration:EnableHUD()
        assert.is_true(integration.private.hudEnabled)
        integration:RegisterHudQuestIcon("first", 123, 1, 10, 20, 1, 1, 1)
        assert.spy(DBM.HudMap.RegisterPositionMarker).was.called(1)
        assert.spy(eventFrame.RegisterEvent).was.called(1)
        local staleDelayed, staleEnabledChanged = delayed, enabledChanged

        integration:ClearAll(true)
        assert.is_false(integration.private.hudEnabled)
        assert.spy(eventFrame.UnregisterEvent).was.called(1)
        assert.spy(DBM.HudMap.FreeEncounterMarkerByTarget).was.called(1)
        local checks = #GetInstanceInfo.calls
        staleDelayed()
        staleEnabledChanged(nil, true)
        integration:RegisterHudQuestIcon("second", 123, 1, 10, 20, 1, 1, 1)
        assert.are.equal(checks, #GetInstanceInfo.calls)
        assert.spy(DBM.HudMap.RegisterPositionMarker).was.called(1)

        integration:EnableHUD()
        assert.is_true(integration.private.hudEnabled)
        integration:RegisterHudQuestIcon("second", 123, 1, 10, 20, 1, 1, 1)
        assert.spy(DBM.HudMap.RegisterPositionMarker).was.called(2)
        assert.spy(eventFrame.RegisterEvent).was.called(2)
    end)

    it("passes the map position unchanged and uses the minimap tint", function()
        local map = {data = {Icon = 123}, UiMapID = 1429, x = 25, y = 60}
        local mini = {texture = {GetVertexColor = function() return 0.1, 0.2, 0.3 end}}
        integration:EnableHUD()
        integration.RegisterMapIcon(map, mini)

        assert.spy(DBM.HudMap.RegisterPositionMarker).was.called_with(DBM.HudMap,
            tostring(map), "Questie", "texture", 25, 60, 3, nil, 0.1, 0.2, 0.3, 1, nil, true, 1429)
    end)

    it("does not activate without HudMap", function()
        DBM.HudMap = nil
        integration:EnableHUD()
        assert.is_false(integration.private.hudEnabled)
        assert.spy(eventFrame.RegisterEvent).was.not_called()
    end)
end)
