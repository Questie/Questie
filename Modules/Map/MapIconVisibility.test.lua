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
        local ping, pingX, pingY, playerNorth, radius, pingRegistrations
        local oldAPI, oldFilters, oldMinimap, oldFrame, oldCombat, oldTimer
        local oldMap, oldCluster, oldSetting, oldHook, oldCVar, oldFacing
        local oldPosition, oldSecret, oldForever, oldStarted

        after_each(function()
            Questie.API, Enum.MinimapTrackingFilter, _G.C_Minimap = oldAPI, oldFilters, oldMinimap
            _G.CreateFrame, _G.InCombatLockdown, _G.C_Timer = oldFrame, oldCombat, oldTimer
            _G.Minimap, _G.MinimapCluster, Enum.EditModeMinimapSetting = oldMap, oldCluster, oldSetting
            _G.hooksecurefunc, _G.GetCVar, _G.GetPlayerFacing = oldHook, oldCVar, oldFacing
            _G.UnitPosition, _G.issecretvalue = oldPosition, oldSecret
            Questie.IsForever, Questie.started = oldForever, oldStarted
            assert.same(0, pingRegistrations)
        end)

        before_each(function()
            oldAPI, oldFilters, oldMinimap = Questie.API, Enum.MinimapTrackingFilter, C_Minimap
            oldFrame, oldCombat, oldTimer = CreateFrame, InCombatLockdown, C_Timer
            oldMap, oldCluster, oldSetting = Minimap, MinimapCluster, Enum.EditModeMinimapSetting
            oldHook, oldCVar, oldFacing = hooksecurefunc, GetCVar, GetPlayerFacing
            oldPosition, oldSecret = UnitPosition, issecretvalue
            oldForever, oldStarted = Questie.IsForever, Questie.started
            Questie.IsForever, Questie.started = true, nil
            ping, pingX, pingY, playerNorth, radius, pingRegistrations = nil, 0.25, 0.125, 100, 50, 0
            _G.UnitPosition = function() return playerNorth, 200, 0, 1 end
            _G.issecretvalue = nil
            ids = {65536, 64, 2097152}
            active = {[65536] = true, [64] = true, [2097152] = true}
            Enum.MinimapTrackingFilter = {QuestPOIs = 65536, AccountCompletedQuests = 2097152}
            _G.C_Minimap = {
                GetViewRadius = function() return radius end,
                GetNumTrackingTypes = function() return #ids end,
                GetTrackingFilter = function(i) return {filterID = ids[i]} end,
                GetTrackingInfo = function(i) return {active = active[ids[i]]} end,
                SetTracking = spy.new(function(i, value) active[ids[i]] = value end),
            }
            arrow, iconScale, rotation, nextFrame, dispatch, onReady = nil, 1.25, nil, nil, nil, nil
            Enum.EditModeMinimapSetting = {IconScale = 3}
            _G.MinimapCluster = {GetSettingValue = function(_, setting)
                if setting == Enum.EditModeMinimapSetting.IconScale then return 125 end
            end}
            _G.Minimap = {
                SetIconScale = function(_, scale) iconScale = scale end,
                GetWidth = function() return 200 end,
                GetHeight = function() return 160 end,
                GetPingPosition = function() return pingX, pingY end,
                PingLocation = spy.new(function() end),
            }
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
                local frame = oldFrame(frameType, name, parent)
                local events = {}
                frame.RegisterEvent = function(_, event)
                    -- Count attempts even if the addon catches registration failures.
                    if event == "MINIMAP_PING" then
                        pingRegistrations = pingRegistrations + 1
                        return false
                    end
                    events[event] = true
                end
                frame.RegisterEventCallback = frame.RegisterEvent
                frame.UnregisterEvent = function(_, event) events[event] = nil end
                frame.UnregisterAllEvents = function() events = {} end
                if not parent then
                    dispatch = function(event) if events[event] then frame.scripts.OnEvent(frame, event) end end
                    return frame
                end
                if parent == Minimap then arrow = frame elseif parent == arrow then ping = frame end
                frame.SetPoint = function(self, ...) self.point = {...} end
                frame.EnableMouse = function(self, enabled) self.mouseEnabled = enabled end
                frame.HookScript = function(self, script, hook)
                    local original = self.scripts[script]
                    self:SetScript(script, function(...)
                        if original then original(...) end
                        hook(...)
                    end)
                end
                local show, hide, createTexture = frame.Show, frame.Hide, frame.CreateTexture
                frame.Show = function(self)
                    if self:IsVisible() then return end
                    show(self)
                    if self.scripts.OnShow then self.scripts.OnShow(self) end
                end
                frame.Hide = function(self)
                    if not self:IsVisible() then return end
                    hide(self)
                    if self.scripts.OnHide then self.scripts.OnHide(self) end
                end
                frame.CreateTexture = function()
                    local texture = createTexture()
                    texture.SetAllPoints = function() end
                    texture.SetBlendMode = function() end
                    texture.SetVertexColor = function() end
                    texture.SetAlpha = function() end
                    texture.SetRotation = function(_, angle) rotation = angle end
                    return texture
                end
                return frame
            end
            Questie.API = {isReady = false, RegisterOnReady = function(callback) onReady = callback end}
            _G.C_Timer = {After = function(_, callback) nextFrame = callback end}
            Questie.db.profile.hideBlizzardMinimapQuests = true
        end)

        local function finishLogin()
            if not onReady then MapIconVisibility.SetMinimapTrackingEnabled(true) end
            Questie.API.isReady = true
            onReady()
            nextFrame()
        end

        it("provides a hidden arrow for the initial minimap scan, then hands off only the visuals at world entry", function()
            dofile("Modules/Map/MapIconVisibility.lua")
            local originalArrow = arrow
            assert.is_false(arrow:IsVisible())
            assert.is_false(arrow.mouseEnabled)
            assert.same(1.25, iconScale)
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            assert.is_false(arrow:IsVisible())
            dispatch("PLAYER_ENTERING_WORLD")
            assert.are_equal(originalArrow, arrow)
            assert.is_true(arrow:IsVisible())
            assert.same(0, iconScale)
            assert.spy(C_Minimap.SetTracking).was.not_called()
            finishLogin()
            assert.spy(C_Minimap.SetTracking).was.called(2)
            assert.are_equal(originalArrow, arrow)
        end)

        it("creates the arrow at enable if the widget was unavailable and respects an unchecked profile", function()
            local scale = Minimap.SetIconScale
            Minimap.SetIconScale = nil
            dofile("Modules/Map/MapIconVisibility.lua")
            assert.is_nil(arrow)
            Minimap.SetIconScale = scale
            Questie.db.profile.hideBlizzardMinimapQuests = false
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            assert.is_false(arrow:IsVisible())
            dispatch("PLAYER_ENTERING_WORLD")
            assert.same(1.25, iconScale)
            assert.is_false(arrow:IsVisible())
            assert.spy(C_Minimap.SetTracking).was.not_called()
        end)

        it("does not create an arrow or start tracking on other clients", function()
            Questie.IsForever = false
            dofile("Modules/Map/MapIconVisibility.lua")
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            assert.is_nil(arrow)
            assert.is_nil(dispatch)
            assert.is_nil(onReady)
        end)

        it("refreshes the fallback size at readiness when Edit Mode was unavailable at world entry", function()
            local setting = MinimapCluster.GetSettingValue
            MinimapCluster.GetSettingValue = function() return nil end
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            dispatch("PLAYER_ENTERING_WORLD")
            assert.same(26, arrow:GetWidth())
            MinimapCluster.GetSettingValue = setting
            finishLogin()
            assert.same(32.5, arrow:GetWidth())
            dispatch("PLAYER_LOGOUT")
            assert.same(1.25, iconScale)
        end)

        it("keeps another addon's zero scale through world entry, readiness and disable", function()
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            Minimap:SetIconScale(0)
            dispatch("PLAYER_ENTERING_WORLD")
            assert.is_false(arrow:IsVisible())
            finishLogin()
            assert.is_false(arrow:IsVisible())
            MapIconVisibility.SetMinimapTrackingEnabled(false)
            assert.same(0, iconScale)
        end)

        it("defers arrow creation and early suppression in combat", function()
            inCombat = true
            dofile("Modules/Map/MapIconVisibility.lua")
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            dispatch("PLAYER_ENTERING_WORLD")
            assert.is_nil(arrow)
            assert.same(1.25, iconScale)
            inCombat = false
            dispatch("PLAYER_REGEN_ENABLED")
            assert.is_true(arrow:IsVisible())
            assert.same(0, iconScale)
            assert.spy(C_Minimap.SetTracking).was.not_called()
            dispatch("PLAYER_LOGOUT")
            assert.same(1.25, iconScale)
            assert.is_false(arrow:IsVisible())
        end)

        it("honors another addon's zero while combat delays creation of the arrow", function()
            inCombat = true
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            Minimap:SetIconScale(0)
            dispatch("PLAYER_ENTERING_WORLD")
            inCombat = false
            dispatch("PLAYER_REGEN_ENABLED")
            finishLogin()
            assert.is_nil(arrow)
            dispatch("PLAYER_LOGOUT")
            assert.same(0, iconScale)
        end)

        it("restores the native layer if startup fails before the ready callback", function()
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            dispatch("PLAYER_ENTERING_WORLD")
            assert.same(0, iconScale)
            Questie.started = false
            arrow.scripts.OnUpdate(arrow, 0.12)
            assert.is_false(arrow:IsVisible())
            assert.same(1.25, iconScale)
            assert.spy(C_Minimap.SetTracking).was.not_called()
        end)

        it("waits for combat to end before restoring after an early startup failure", function()
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            dispatch("PLAYER_ENTERING_WORLD")
            inCombat, Questie.started = true, false
            arrow.scripts.OnUpdate(arrow, 0.12)
            assert.same(0, iconScale)
            inCombat = false
            dispatch("PLAYER_REGEN_ENABLED")
            assert.is_false(arrow:IsVisible())
            assert.same(1.25, iconScale)
            assert.spy(C_Minimap.SetTracking).was.not_called()
        end)

        it("waits for login, then hides both quest filters without touching other tracking", function()
            MapIconVisibility.SetMinimapTrackingEnabled(true)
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
            assert.same(1.5, rotation)
            _G.GetCVar = function() return "1" end
            arrow.scripts.OnUpdate(arrow, 0.1)
            assert.same(0, rotation)

            Questie.db.profile.hideBlizzardMinimapQuests = false
            MapIconVisibility.SyncBlizzardMinimap()
            assert.same(1.25, iconScale)
            assert.is_false(arrow:IsVisible())
        end)

        local function _Tick(count)
            for _ = 1, count do
                arrow.scripts.OnUpdate(arrow, 0.12)
            end
        end

        describe("group members", function()
            local roster, raid, instance, shape, fills, borders, originals
            local globals = {
                "IsInGroup", "IsInRaid", "IsInInstance", "GetNumGroupMembers", "GetMinimapShape",
                "UnitExists", "UnitIsConnected", "UnitIsUnit", "UnitClass", "RAID_CLASS_COLORS",
            }

            before_each(function()
                originals, fills, borders = {}, {}, {}
                for _, key in ipairs(globals) do originals[key] = _G[key] end
                roster, raid, instance, shape = {{north = 110, west = 185}}, false, false, "ROUND"
                local function _Member(unit)
                    return roster[tonumber(unit:match("%d+$"))]
                end
                _G.IsInGroup = function() return #roster > 0 end
                _G.IsInRaid = function() return raid end
                _G.IsInInstance = function() return instance end
                _G.GetNumGroupMembers = function() return raid and #roster or #roster + 1 end
                _G.GetMinimapShape = function() return shape end
                _G.UnitExists = function(unit) return _Member(unit) ~= nil end
                _G.UnitIsConnected = function(unit) return not _Member(unit).offline end
                _G.UnitIsUnit = function(unit, other) return other == "player" and _Member(unit).player == true end
                _G.UnitClass = function(unit) return "Mage", _Member(unit).class or "MAGE" end
                _G.RAID_CLASS_COLORS = {MAGE = {r = 0.2, g = 0.6, b = 1}, ROGUE = {r = 1, g = 0.9, b = 0.4}}
                _G.UnitPosition = function(unit)
                    if unit == "player" then return playerNorth, 200, 0, 1 end
                    local member = _Member(unit)
                    return member.north, member.west, 0, member.map or 1
                end

                MapIconVisibility.SetMinimapTrackingEnabled(true)
                local createTexture = arrow.CreateTexture
                arrow.CreateTexture = function(self, name, layer)
                    local texture = createTexture(self, name, layer)
                    table.insert(layer == "ARTWORK" and fills or borders, texture)
                    texture.visible = true
                    texture.Show = function(t) t.visible = true end
                    texture.Hide = function(t) t.visible = false end
                    texture.SetVertexColor = function(t, r, g, b) t.color = {r, g, b} end
                    texture.ClearAllPoints = function(t) t.anchor = nil end
                    texture.SetPoint = function(t, _, anchor, _, x, y) t.anchor, t.x, t.y = anchor, x, y end
                    return texture
                end
            end)

            after_each(function()
                for _, key in ipairs(globals) do _G[key] = originals[key] end
            end)

            local function _CheckCount(expected)
                _Tick(1)
                local count = 0
                for i, fill in ipairs(fills) do
                    assert.are_equal(borders[i].visible, fill.visible)
                    if fill.visible then
                        assert.are_equal(borders[i], fill.anchor)
                        assert.are_equal(Minimap, borders[i].anchor)
                        count = count + 1
                    end
                end
                assert.are_equal(expected, count)
            end

            it("projects class dots onto the minimap as it rotates and zooms", function()
                finishLogin()
                _CheckCount(1)
                assert.are_same({0.2, 0.6, 1}, fills[1].color)
                assert.are_same({30, 16}, {borders[1].x, borders[1].y})
                _G.GetCVar = function() return "1" end
                _G.GetPlayerFacing = function() return math.pi / 2 end
                radius = 100
                _CheckCount(1)
                assert.is_true(math.abs(borders[1].x - 10) < 0.001)
                assert.is_true(math.abs(borders[1].y + 12) < 0.001)
            end)

            it("clips round corners and skips disconnected, unavailable and other-instance members", function()
                roster = {{north = 140, west = 160}, {offline = true, north = 101, west = 199},
                    {north = 101, west = 199, map = 2}, {north = 100}}
                finishLogin()
                _CheckCount(0)
                shape = "SQUARE"
                _CheckCount(1)
                local secret = {}
                _G.issecretvalue = function(value) return value == secret end
                roster[1].north = secret
                _CheckCount(0)
            end)

            it("excludes the player in a full raid and clears stale dots as members leave", function()
                raid = true
                for i = 1, 40 do roster[i] = {north = 100, west = 200 - i, player = i == 17} end
                finishLogin()
                _CheckCount(39)
                _CheckCount(39)
                assert.are_equal(39, #fills)
                roster = {roster[17], {north = 108, west = 182, class = "ROGUE"}}
                dispatch("GROUP_ROSTER_UPDATE")
                _CheckCount(1)
                assert.are_same({1, 0.9, 0.4}, fills[1].color)
                roster, raid = {}, false
                dispatch("GROUP_ROSTER_UPDATE")
                _CheckCount(0)
            end)

            it("restores native icons in grouped instances without changing the quest filters", function()
                dispatch("PLAYER_ENTERING_WORLD")
                finishLogin()
                _CheckCount(1)
                instance = true
                dispatch("PLAYER_ENTERING_WORLD")
                assert.are_equal(1.25, iconScale)
                assert.is_false(arrow:IsVisible())
                assert.are_same({[65536] = false, [64] = true, [2097152] = false}, active)
                instance = false
                dispatch("PLAYER_ENTERING_WORLD")
                assert.are_equal(0, iconScale)
                assert.is_true(arrow:IsVisible())
                _CheckCount(1)
                assert.spy(C_Minimap.SetTracking).was.called(2)
            end)

            it("defers the native handoff when joining a group in combat inside an instance", function()
                instance, roster = true, {}
                dispatch("PLAYER_ENTERING_WORLD")
                finishLogin()
                roster, inCombat = {{north = 102, west = 199}}, true
                dispatch("GROUP_ROSTER_UPDATE")
                assert.are_equal(0, iconScale)
                inCombat = false
                dispatch("PLAYER_REGEN_ENABLED")
                assert.are_equal(1.25, iconScale)
                roster = {}
                dispatch("GROUP_ROSTER_UPDATE")
                assert.are_equal(0, iconScale)
                assert.spy(C_Minimap.SetTracking).was.called(2)
            end)
        end)

        it("shows a ping received between world entry and the first update", function()
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            dispatch("PLAYER_ENTERING_WORLD")
            assert.is_nil(ping)
            pingX, pingY = 0, 0
            _Tick(1)
            assert.is_not_nil(ping)
            assert.is_true(ping:IsVisible())
        end)

        it("preserves an active ping and the external scale through next-frame suppression and readiness", function()
            MapIconVisibility.SetMinimapTrackingEnabled(true)
            dispatch("PLAYER_ENTERING_WORLD")
            _Tick(2)
            pingX, pingY = 0, 0
            _Tick(1)
            assert.is_true(ping:IsVisible())
            Minimap:SetIconScale(1.5)
            assert.is_true(ping:IsVisible())
            assert.same(1.5, iconScale)
            nextFrame()
            _Tick(1)
            assert.same(0, iconScale)
            assert.is_true(ping:IsVisible())
            assert.spy(C_Minimap.SetTracking).was.not_called()
            finishLogin()
            assert.same(39, arrow:GetWidth())
            assert.is_true(ping:IsVisible())
            dispatch("PLAYER_LOGOUT")
            assert.same(1.5, iconScale)
            assert.is_false(ping:IsVisible())
        end)

        it("ignores the initial position and shows a changed ping without sending one", function()
            finishLogin()
            _Tick(3)
            assert.is_nil(ping)
            pingX, pingY = 0, 0
            _Tick(1)
            assert.is_true(ping:IsVisible())
            assert.is_false(ping.mouseEnabled)
            assert.same({"CENTER", Minimap, "CENTER", 0, 0}, ping.point)
            _Tick(44)
            assert.is_true(ping:IsVisible())
            _Tick(3)
            assert.is_false(ping:IsVisible())
            _Tick(5)
            assert.is_false(ping:IsVisible())
            assert.spy(Minimap.PingLocation).was.not_called()
        end)

        it("reuses the marker and restarts its lifetime on a second jump", function()
            finishLogin()
            _Tick(2)
            pingX, pingY = -0.25, 0.25
            _Tick(1)
            assert.same({"CENTER", Minimap, "CENTER", -50, 40}, ping.point)
            local firstPing = ping
            _Tick(40)
            pingX, pingY = 0.25, -0.125
            _Tick(1)
            assert.are_equal(firstPing, ping)
            assert.same({"CENTER", Minimap, "CENTER", 50, -20}, ping.point)
            _Tick(10)
            assert.is_true(ping:IsVisible())
            _Tick(37)
            assert.is_false(ping:IsVisible())
            assert.spy(Minimap.PingLocation).was.not_called()
        end)

        it("does not mistake movement, a zoom change or a long frame gap for a ping", function()
            finishLogin()
            _Tick(3)
            for _ = 1, 10 do
                playerNorth = playerNorth + 2
                pingY = pingY - 2 / (2 * radius)
                _Tick(1)
            end
            assert.is_nil(ping)
            radius, pingX, pingY = radius * 2, pingX / 2, pingY / 2
            _Tick(3)
            assert.is_nil(ping)
            pingX, pingY = -0.25, 0.25
            arrow.scripts.OnUpdate(arrow, 0.6)
            _Tick(2)
            assert.is_nil(ping)
        end)

        it("clears a visible ping when disabled and does not replay it when enabled", function()
            finishLogin()
            _Tick(2)
            pingX, pingY = -0.25, 0.25
            _Tick(1)
            assert.is_true(ping:IsVisible())
            Questie.db.profile.hideBlizzardMinimapQuests = false
            MapIconVisibility.SyncBlizzardMinimap()
            assert.is_false(ping:IsVisible())

            pingX, pingY = 0.25, 0.125
            Questie.db.profile.hideBlizzardMinimapQuests = true
            MapIconVisibility.SyncBlizzardMinimap()
            _Tick(3)
            assert.is_false(ping:IsVisible())
            pingX, pingY = 0, 0
            _Tick(1)
            assert.is_true(ping:IsVisible())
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
