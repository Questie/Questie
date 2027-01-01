dofile("setupTests.lua")

describe("MapWaypoint", function()
    local Waypoint, originalMap, originalRules, originalPoint, originalEnum, originalCombat
    local current, icon, allowed, disabled, combat

    local function Point(map, x, y)
        return {uiMapID = map, position = {x = x, y = y}}
    end

    before_each(function()
        originalMap, originalRules, originalPoint, originalEnum, originalCombat = C_Map, C_GameRules, UiMapPoint, Enum, InCombatLockdown
        icon = {UiMapID = 1433, x = 26, y = 55.5}
        current, allowed, disabled, combat = nil, true, false, false
        _G.Enum = {GameRule = {WorldMapTrackingPinDisabled = 12}}
        _G.C_GameRules = {IsGameRuleActive = function(rule) return rule == 12 and disabled end}
        _G.InCombatLockdown = function() return combat end
        _G.UiMapPoint = {CreateFromCoordinates = Point}
        _G.C_Map = {
            CanSetUserWaypointOnMap = function(map) return allowed and map == 1433 end,
            GetUserWaypoint = function() return current end,
            SetUserWaypoint = spy.new(function(point) current = point return true end),
            ClearUserWaypoint = spy.new(function() current = nil end),
        }
        dofile("Modules/Map/MapWaypoint.lua")
        Waypoint = QuestieLoader:ImportModule("MapWaypoint")
    end)

    after_each(function()
        _G.C_Map, _G.C_GameRules, _G.UiMapPoint, _G.Enum, _G.InCombatLockdown =
            originalMap, originalRules, originalPoint, originalEnum, originalCombat
    end)

    it("places the selected spawn on the source map and clears only its own marker", function()
        local choice = Waypoint.Offer(icon)
        assert.are.equal("set", choice.action)
        assert.is_true(Waypoint.Apply(choice, icon))
        assert.are.same(Point(1433, 0.26, 0.555), current)
        assert.are.equal("clear", Waypoint.Offer(icon).action)
        local clear = Waypoint.Offer(icon)
        current = Point(1433, 0.27, 0.555)
        assert.is_false(Waypoint.Apply(clear, icon))
        assert.spy(C_Map.ClearUserWaypoint).was.not_called()
        current = Point(1433, 0.26, 0.555)
        assert.is_nil(Waypoint.Offer(icon))
    end)

    it("requires a fresh decision if an external point or spawn moved during replacement", function()
        current = Point(1, 0.42, 0.5)
        local choice = Waypoint.Offer(icon)
        assert.are.equal("replace", choice.action)
        current = Point(1, 0.42, 0.6)
        assert.is_false(Waypoint.Apply(choice, icon))
        choice = Waypoint.Offer(icon)
        icon.x = 52
        assert.is_false(Waypoint.Apply(choice, icon))
        assert.spy(C_Map.SetUserWaypoint).was.not_called()
        assert.is_true(Waypoint.Apply(Waypoint.Offer(icon), icon))
        assert.is_true(Waypoint.Apply(Waypoint.Offer(icon), icon))
        assert.is_nil(current)
    end)

    it("respects map restrictions, combat and rejected placement", function()
        local choice = Waypoint.Offer(icon)
        allowed = false
        assert.is_false(Waypoint.CanPlace(icon))
        allowed, disabled = true, true
        assert.is_nil(Waypoint.Offer(icon))
        disabled, combat = false, true
        assert.is_false(Waypoint.Apply(choice, icon))
        assert.spy(C_Map.SetUserWaypoint).was.not_called()
        combat = false
        C_Map.SetUserWaypoint = function() return false end
        assert.is_false(Waypoint.Apply(choice, icon))
        icon.x = 101
        assert.is_nil(Waypoint.Offer(icon))
    end)
end)
