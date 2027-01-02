dofile("setupTests.lua")
local stub = require("luassert.stub")

describe("QuestiePolygon world-map adapter", function()
    local Polygon, Geometry, QuestieMap, ActiveQuests, FramePool, renderer, renderCache, map, quest, objective, frames, timers, savedGlobals, HBD, drawnShapes
    local tickers, player, minimapLayer, minimapFrames, WorldMapLayers, layers, iconListeners, previewListener
    -- GetTime's frame. The polygon budget is shared per frame, so every resume starts a new one.
    local frameNumber

    local function Update(index)
        local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, index or 1) end)
        while coroutine.status(thread) ~= "dead" do
            frameNumber = frameNumber + 1
            local ok, err = coroutine.resume(thread)
            assert.is_true(ok, err)
        end
    end

    ---Starts an objective update and runs it up to its first yield.
    ---@return thread
    local function StartUpdate()
        local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, 1) end)
        assert.is_true(coroutine.resume(thread))
        assert.are.equal("suspended", coroutine.status(thread))
        return thread
    end

    ---Each route drawn so far: its owner icon, entity, patrols, zone and whether the NPC is fought.
    local function RouteOwners()
        local routes = {}
        for i, call in ipairs(QuestieMap.DrawWaypoints.calls) do
            routes[i] = {owner = call.refs[2], entity = call.refs[3], patrols = call.refs[4], zone = call.refs[5],
                hostile = call.refs[6]}
        end
        return routes
    end

    -- Questie replaces an objective's spawn list rather than editing it in place.
    local function ReplaceFirstSpawn(spawn)
        local old = objective.spawnList[123]
        local spawns = {spawn}
        for i = 2, #old.Spawns[1] do spawns[i] = old.Spawns[1][i] end
        objective.spawnList = {[123] = {Id = old.Id, Name = old.Name, Icon = old.Icon,
            GetIconScale = old.GetIconScale, Spawns = {[1] = spawns}}}
    end

    local function SavedVisibility(entry)
        local quests = Questie.db.char.polygon.objectiveVisibility[entry.quest.Id]
        return quests and quests[entry.index]
    end

    local function FlushRefresh()
        local pending = timers
        timers = {}
        for _, callback in ipairs(pending) do callback() end
    end

    before_each(function()
        savedGlobals = {WorldMapFrame = _G.WorldMapFrame, C_Timer = _G.C_Timer,
            CreateFromMixins = _G.CreateFromMixins, MapCanvasDataProviderMixin = _G.MapCanvasDataProviderMixin,
            CreateFrame = _G.CreateFrame,
            UIParent = _G.UIParent, hooksecurefunc = _G.hooksecurefunc, GetTimePreciseSec = _G.GetTimePreciseSec,
            GetTime = _G.GetTime}
        frameNumber = 0
        _G.GetTime = function() return frameNumber end
        _G.CreateFrame = spy.new(function() error("Nudging must not allocate an update driver") end)
        _G.UIParent = {GetEffectiveScale = function() return 1 end}
        dofile("Modules/Map/Polygon/PolygonNudging.lua")
        HBD = QuestieLoader:ImportModule("HBD")
        HBD.mapData = {[10] = {mapType = Enum.UIMapType.Zone}, [20] = {mapType = Enum.UIMapType.Zone}}
        HBD.GetWorldCoordinatesFromZone = function(_, x, y, uiMapId) return x * 1000, y * 1000, uiMapId end
        HBD.TranslateZoneCoordinates = spy.new(function(_, x, y) return x - 0.15, y + 0.3 end)
        HBD.GetPlayerWorldPosition = function() return player.x, player.y, player.instanceId end
        HBD.GetPlayerZone = function() return 10 end
        HBD.GetZoneCoordinatesFromWorld = function(_, x, y) return x / 1000, y / 1000 end
        local pins = QuestieLoader:ImportModule("HBDPins")
        pins.worldmapPinTemplate = "Questie-WorldMapLayer"
        pins.SetWorldMapIconOffset = function(frame, offset)
            if frame.worldMapOffsetX == offset then return end
            frame.worldMapOffsetX = offset
            frame:SetPoint("CENTER", frame.parent, "TOPLEFT", offset or 0, 0)
        end
        player = {}
        _G.MapCanvasDataProviderMixin = {}
        _G.CreateFromMixins = function(base, methods)
            local result = {}
            for k, v in pairs(base) do result[k] = v end
            for k, v in pairs(methods) do result[k] = v end
            return result
        end
        frames, timers, tickers = {}, {}, {}
        _G.C_Timer = {After = function(_, callback) timers[#timers + 1] = callback end,
            NewTicker = function(_, callback) tickers[#tickers + 1] = callback; return {} end}
        map = {mapId = 10, shown = true,
            GetCanvas = function() return {GetWidth = function() return 1000 end, GetHeight = function() return 500 end} end,
            GetMapID = function(self) return self.mapId end, IsShown = function(self) return self.shown end,
            AddDataProvider = function(self, provider) self.provider = provider; provider:OnAdded(self) end,
            RemoveDataProvider = function(self, provider) provider:OnRemoved(); self.provider = nil end}
        _G.WorldMapFrame = map
        -- Most cases exercise explicit choices, so automatic areas start hidden: nearby mode
        -- without a player position.
        Questie.db.profile = {enableQuestiePolygons = true, enableObjectives = true, enabled = true, globalScale = 1,
            showPolygonsOnAccept = false, enableMiniMapIcons = true, polygonConcavity = 80, polygonConnectionDistance = 80}
        Questie.db.char.polygon = {objectiveVisibility = {}}
        Questie.usedIcons = {[1] = "icon"}
        renderer = {}
        renderCache = {
            Present = spy.new(function(_, _mapId, shapes) drawnShapes = shapes; return true end),
            Hide = spy.new(function() end), Clear = spy.new(function() end), Release = spy.new(function() end),
        }
        QuestieLoader:ImportModule("PolygonRenderCache").New = spy.new(function() return renderCache end)
        QuestieLoader:ImportModule("PolygonRenderer").New = spy.new(function(_, input)
            renderer.isHighlighted = input.isHighlighted
            return renderer
        end)
        WorldMapLayers = QuestieLoader:ImportModule("WorldMapLayers")
        layers = {}
        WorldMapLayers.AddLayer = function(name, layer) layers[name] = layer end
        WorldMapLayers.Invalidate = spy.new(function() end)
        WorldMapLayers.FrameLevels = function(name) if name == "areas" then return 10, 16 end end
        iconListeners = {}
        previewListener = nil
        QuestieLoader:ImportModule("MapPreview").Subscribe = function(listener)
            assert.is_nil(previewListener, "subscribed twice to MapPreview")
            previewListener = listener
        end
        local QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
        QuestieFrame.Subscribe = function(event, listener)
            assert.is_nil(iconListeners[event], "subscribed twice to " .. event)
            iconListeners[event] = listener
        end
        -- Shown map icon tooltips redraw after a click changes what they say.
        QuestieLoader:ImportModule("MapIconTooltip").Redraw = spy.new(function() end)
        minimapLayer = {Invalidate = spy.new(function() end), Clear = spy.new(function() end), owner = {}}
        QuestieLoader:ImportModule("PolygonMinimap").New = spy.new(function(collect, onHover, isHighlighted)
            minimapLayer.collect, minimapLayer.hover, minimapLayer.isHighlighted = collect, onHover, isHighlighted
            return minimapLayer
        end)
        dofile("Modules/Map/Polygon/PolygonGeometry.lua") -- Collection uses the real shared work budget.
        Geometry = QuestieLoader:ImportModule("PolygonGeometry")
        Geometry.Build = spy.new(function(points)
            if #points == 0 then return {} end
            local point = points[1]
            return {{uiMapId = point.uiMapId, x = point.x, y = point.y, representative = point,
                outline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}}}
        end)
        local zones = QuestieLoader:ImportModule("ZoneDB")
        zones.GetUiMapIdByAreaId = function(_, areaId) return areaId * 10 end
        zones.GetDungeonLocation = function() return {{1, 5, 6}, {2, 7, 8}} end
        zones.GetAreaIdByUiMapId = function(_, uiMapId) return uiMapId / 10 end
        QuestieLoader:ImportModule("Phasing").IsSpawnVisible = function(phase) return phase ~= 2 end
        FramePool = QuestieLoader:ImportModule("QuestieFramePool")
        FramePool.UnloadFrame = spy.new(function(_, frame) frame.data = nil end)
        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        QuestieMap.GetScaleValue = function() return 1 end
        QuestieMap.RescaleIcons = function() end
        QuestieMap.utils = {RescaleIcon = function() end}
        QuestieMap.DrawWaypoints = spy.new(function() end)
        minimapFrames = {}
        QuestieMap.DrawWorldIcon = spy.new(function(_, data, areaId, x, y, _phase, _showFlag, destination)
            if destination == "minimap" then
                local icon = {data = data, AreaID = areaId, x = x, y = y, miniMapIcon = true, texture = {a = 1},
                    ShouldBeHidden = function(self) return self.policyHidden end,
                    UpdateTexture = function(self, texture) self.updatedTexture = texture end,
                    SetSize = function(self, width) self.width = width end, GlowUpdate = function() end,
                    FadeLogic = function(self) self.fadeApplied = (self.fadeApplied or 0) + 1 end}
                minimapFrames[#minimapFrames + 1] = icon
                return nil, icon
            end
            assert.are.equal("map", destination)
            local frame = {data = data, AreaID = areaId, UiMapID = areaId * 10, x = x, y = y, _loaded = true,
                texture = {r = 1, g = 1, b = 1, a = 1, SetVertexColor = function(self, r, g, b, a)
                    self.r, self.g, self.b, self.a = r, g, b, a
                end}, ShouldBeHidden = function(self) return self.policyHidden end,
                UpdateTexture = function(self) self.texture.a = 1 end,
                GlowUpdate = function() end,
                IsVisible = function(self) return map.shown and not self.notShown and self.parent and self.parent.shown end,
                GetAlpha = function() return 1 end,
                GetRect = function(self) return self.x * 10, self.y * 5, 16, 16 end,
                GetEffectiveScale = function() return 1 end}
            frame.width, frame.height, frame.effectiveScale = 16, 16, 1
            local parent = {pinTemplate = "Questie-WorldMapLayer", shown = true,
                centerX = x * 10, centerY = y * 5, effectiveScale = 1,
                GetCenter = function(self) return self.centerX, self.centerY end,
                GetRect = function(self) return self.centerX - 0.5, self.centerY - 0.5, 1, 1 end,
                GetEffectiveScale = function(self) return self.effectiveScale end}
            frame.parent, frame.point = parent, {"CENTER", parent, "CENTER", 0, 0}
            frame.GetParent = function(self) return self.parent end
            frame.GetSize = function(self) return self.width, self.height end
            frame.GetEffectiveScale = function(self) return self.effectiveScale end
            frame.GetPoint = function(self) return unpack(self.point) end
            frame.ClearAllPoints = function() end
            frame.SetPoint = function(self, ...) self.point = {...} end
            frames[#frames + 1] = frame
            return frame
        end)
        objective = {Index = 1, Type = "monster", Color = {0.2, 0.5, 1}, spawnList = {
            [123] = {Id = 123, Name = "Wolf", Icon = 1, GetIconScale = function() return 1 end,
                Spawns = {[1] = {{10, 20}, {15, 25, 2}}}},
        }}
        quest = {Id = 42, Color = {1, 1, 1}, Objectives = {objective}}
        dofile("Modules/Quest/ActiveQuests.lua")
        ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
        ActiveQuests.Add(42, quest)
        dofile("Modules/Map/Polygon/QuestiePolygon.lua")
        Polygon = QuestieLoader:ImportModule("QuestiePolygon")
    end)

    after_each(function()
        Polygon.Reset()
        for name, value in pairs(savedGlobals) do _G[name] = value end
        -- Nil values do not appear in pairs(savedGlobals).
        _G.WorldMapFrame = savedGlobals.WorldMapFrame
        _G.C_Timer = savedGlobals.C_Timer
        _G.CreateFromMixins = savedGlobals.CreateFromMixins
        _G.MapCanvasDataProviderMixin = savedGlobals.MapCanvasDataProviderMixin
        _G.CreateFrame = savedGlobals.CreateFrame
        _G.UIParent = savedGlobals.UIParent
        _G.hooksecurefunc = savedGlobals.hooksecurefunc
        _G.GetTimePreciseSec = savedGlobals.GetTimePreciseSec
        _G.GetTime = savedGlobals.GetTime
        Questie.db.char.polygon = nil
    end)

    it("stays the chosen style while Questie or its objectives are off, drawing areas only while both are on", function()
        Questie.db.profile.enableQuestiePolygons, Questie.db.profile.enableObjectives, Questie.db.profile.enabled = true, true, true
        assert.is_true(Polygon.IsChosen())
        assert.is_true(Polygon.IsEnabled())

        for _, key in ipairs({"enabled", "enableObjectives"}) do
            Questie.db.profile[key] = false
            assert.is_true(Polygon.IsChosen())
            assert.is_false(Polygon.IsEnabled())
            Questie.db.profile[key] = true
        end

        Questie.db.profile.enableQuestiePolygons = false
        assert.is_false(Polygon.IsChosen())
        assert.is_false(Polygon.IsEnabled())
    end)

    it("hovers its areas as the world map's areas layer, in canvas percent", function()
        renderer.Hover = spy.new(function(_, x) return x ~= nil end)
        Update()

        assert.is_true(layers.areas.Hover({mapId = 10, x = 250, y = 375, width = 1000, height = 500, scale = 1}))
        assert.spy(renderer.Hover).was.called_with(renderer, 25, 75)
        assert.is_false(layers.areas.Hover(nil))
        assert.spy(renderer.Hover).was.called_with(renderer, nil, nil, nil)

        -- Areas drawn anew may lie differently under a still cursor: the stack offers it again.
        Polygon.Refresh()
        assert.spy(WorldMapLayers.Invalidate).was.called_with("areas")
    end)

    it("keeps the same border lit between area and marker in either draw order", function()
        -- Use the real renderer and cache to catch a border reset even if the next draw puts it back.
        local function Noop() end
        local view
        _G.CreateFrame = function(...)
            local frame = savedGlobals.CreateFrame(...)
            frame.IsShown = frame.IsVisible
            frame.CreateTexture = function()
                view = frame
                return {SetParent = Noop, SetSnapToPixelGrid = Noop, SetTexelSnappingBias = Noop, SetTexture = Noop,
                    SetAllPoints = Noop, SetVertexOffset = Noop, SetTexCoord = Noop, SetVertexColor = Noop,
                    Show = Noop, Hide = Noop, ClearAllPoints = Noop}
            end
            return frame
        end
        dofile("Modules/Map/MapGeometry.lua")
        dofile("Modules/Map/Polygon/PolygonStacking.lua")
        dofile("Modules/Map/Polygon/PolygonRenderer.lua")
        dofile("Modules/Map/Polygon/PolygonRenderCache.lua")
        stub(QuestieLoader:ImportModule("MapIconTooltip"), "Release", Noop)
        Questie.db.profile.polygonAreaTooltips = false
        Questie.db.profile.showPolygonsOnAccept = true
        Update()
        FlushRefresh()

        local inside = {x = 120, y = 60, width = 1000, height = 500}
        assert.is_true(layers.areas.Hover(inside))
        assert.are.equal(2.25, view.polygonBorder.thickness)
        local redraw = spy.on(view.borders[1], "SetVertexOffset")
        iconListeners.HoverStart(frames[1])
        assert.is_false(layers.areas.Hover(nil, frames[1]))
        assert.are.equal(2.25, view.polygonBorder.thickness)
        FlushRefresh()
        assert.spy(redraw).was.not_called()

        -- The marker redraw runs before the map offers the cursor again.
        iconListeners.HoverEnd(frames[1], frames[1].data)
        FlushRefresh()
        assert.are.equal(2.25, view.polygonBorder.thickness)
        assert.is_true(layers.areas.Hover(inside))
        assert.spy(redraw).was.not_called()

        -- The opposite order in both directions.
        iconListeners.HoverStart(frames[1])
        FlushRefresh()
        assert.is_false(layers.areas.Hover(nil, frames[1]))
        iconListeners.HoverEnd(frames[1], frames[1].data)
        assert.is_true(layers.areas.Hover(inside))
        FlushRefresh()
        assert.spy(redraw).was.not_called()

        -- The map can see the icon under the mouse before its OnEnter fires.
        assert.is_false(layers.areas.Hover(nil, frames[1]))
        assert.are.equal(2.25, view.polygonBorder.thickness)
        iconListeners.HoverStart(frames[1])
        FlushRefresh()
        layers.areas.Hover(nil, frames[1])
        assert.spy(redraw).was.not_called()

        -- Moving away from both must clear the border even before the next redraw.
        iconListeners.HoverEnd(frames[1], frames[1].data)
        assert.is_false(layers.areas.Hover({x = 900, y = 400, width = 1000, height = 500}))
        assert.are.equal(1.5, view.polygonBorder.thickness)
        FlushRefresh()
    end)

    it("draws its world map areas again as any icon's hover starts or ends, since they fade with their markers", function()
        Update()
        Polygon.SetObjectiveAreaShown(42, 1, true)
        FlushRefresh()
        local other = {data = {Id = 456, Type = "monster"}}
        minimapLayer.Invalidate:clear()

        -- Another quest's icon is hovered, and its spotlight dims this marker.
        iconListeners.HoverStart(other)
        frames[1].texture.a = 0.5
        FlushRefresh()
        assert.are.same({0.125, 0.375}, {drawnShapes[1].color[4], drawnShapes[1].borderAlpha})

        frames[1].texture.a = 1
        iconListeners.HoverEnd(other, other.data)
        FlushRefresh()
        assert.are.same({0.25, 0.75}, {drawnShapes[1].color[4], drawnShapes[1].borderAlpha})
        -- The spotlight dims nothing on the minimap.
        assert.spy(minimapLayer.Invalidate).was.not_called()
    end)

    it("follows its markers through icon events", function()
        Update()
        FlushRefresh()
        local frame = frames[1]
        local marker = frame.polygonMarker
        local entry = marker.entry

        -- Hovering a marker previews its areas. The hover ends only for the data it started with: a
        -- recycled icon's new marker is another hover's.
        iconListeners.HoverStart(frame)
        assert.are.equal(frame, entry.hovered)
        iconListeners.HoverEnd(frame, {})
        assert.are.equal(frame, entry.hovered)
        iconListeners.HoverEnd(frame, frame.data)
        assert.is_nil(entry.hovered)

        local presents = #renderCache.Present.calls
        iconListeners.VisibilityChanged(frame)
        FlushRefresh()
        assert.spy(renderCache.Present).was.called(presents + 1)
        -- HereBeDragons showing a marker draws again; a minimap icon's native visibility decides nothing.
        iconListeners.NativeVisibilityChanged(frame)
        FlushRefresh()
        assert.spy(renderCache.Present).was.called(presents + 2)
        iconListeners.NativeVisibilityChanged(marker.minimapIcons[1].frame)
        assert.are.equal(0, #timers)

        iconListeners.Click(frame)
        assert.is_true(SavedVisibility(entry))
        -- Clicking its minimap icon toggles the same areas, back to the automatic mode here.
        local minimapFrame = marker.minimapIcons[1].frame
        iconListeners.Click(minimapFrame)
        assert.is_nil(SavedVisibility(entry))

        iconListeners.Unload(minimapFrame)
        assert.is_nil(minimapFrame.polygonMinimapMarker)
        assert.are.same({}, marker.minimapIcons)
        iconListeners.Unload(frame)
        assert.is_nil(frame.polygonMarker)
        assert.are.same({}, entry.markers)
    end)

    describe("area tooltips", function()
        local tooltip, savedTooltip, MapIconTooltip, saved, input, cursor, nearby

        before_each(function()
            dofile("Modules/Map/IconHighlight.lua")
            QuestieMap.SetIconDrawOrder = function() end
            savedTooltip = _G.GameTooltip
            tooltip = {}
            function tooltip:IsOwned(frame) return self.owner == frame end
            function tooltip:IsShown() return self.owner ~= nil end
            _G.GameTooltip = tooltip
            MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
            saved = {show = MapIconTooltip.ShowForIcons, release = MapIconTooltip.Release, error = Questie.Error,
                near = MapIconTooltip.IconsNear, minimapTooltip = MapIconTooltip.MinimapTooltip}
            -- The minimap's own tooltip, held like GameTooltip.
            local minimapTooltip = {}
            function minimapTooltip:IsOwned(frame) return self.owner == frame end
            function minimapTooltip:IsShown() return self.owner ~= nil end
            MapIconTooltip.MinimapTooltip = function() return minimapTooltip end
            -- The map icon tooltip is tested on its own; here it only records what areas ask of it.
            MapIconTooltip.ShowForIcons = spy.new(function(owner) tooltip.owner = owner end)
            MapIconTooltip.Release = spy.new(function() end)
            nearby = {}
            MapIconTooltip.IconsNear = spy.new(function() return nearby end)
            map.ScrollContainer = {}
            Questie.db.profile.polygonAreaTooltips = true
            -- Areas show from quest accept, as by default: only shown areas hover.
            Questie.db.profile.showPolygonsOnAccept = true
            Update()
            local hoverInput = QuestieLoader:ImportModule("PolygonRenderer").New.calls[1].vals[2]
            -- Each check comes with the cursor, resting on the shown map unless a case moves it.
            cursor = {x = 25, y = 75}
            input = {onHover = function(shapes) hoverInput.onHover(shapes, cursor.x, cursor.y) end}
        end)

        after_each(function()
            _G.GameTooltip = savedTooltip
            MapIconTooltip.ShowForIcons, MapIconTooltip.Release, MapIconTooltip.IconsNear = saved.show, saved.release, saved.near
            MapIconTooltip.MinimapTooltip = saved.minimapTooltip
            Questie.Error = saved.error
        end)

        ---@param frame table A marker icon.
        local function Shape(frame)
            return {owner = frame.polygonMarker.entry, key = frame.polygonMarker}
        end

        it("lists overlapping areas and nearby icons without growing either marker", function()
            local second = {Index = 2, Type = "item", Description = "Fang", Needed = 2, Collected = 1, Color = {0, 1, 0},
                spawnList = objective.spawnList}
            quest.Objectives[2] = second
            local thread = coroutine.create(function() Polygon.UpdateObjective(quest, second, 2) end)
            assert.is_true(coroutine.resume(thread))

            -- Overlapping areas: the second objective first, then the first objective's area twice. Around
            -- the cursor in zone 1, the shown map's, lie the first marker and another icon.
            local icon = {data = {}}
            nearby = {frames[1], icon}
            input.onHover({Shape(frames[2]), Shape(frames[1]), Shape(frames[1])}, true)

            assert.spy(MapIconTooltip.IconsNear).was.called_with(false, 1, 25, 75)
            local call = MapIconTooltip.ShowForIcons.calls[1]
            assert.are.equal(map.ScrollContainer, call.refs[1])
            assert.are.same({frames[2], frames[1], icon}, call.refs[2])
            assert.are.equal(tooltip, call.refs[3])
            for _, frame in ipairs(frames) do
                assert.is_nil(frame.pictureScale)
                assert.is_nil(frame.glowScale)
                assert.is_nil(frame.polygonMarker.entry.hovered)
            end
        end)

        it("steps aside for other tooltips and returns once the cursor is back on the bare map", function()
            local shapes = {Shape(frames[1])}
            input.onHover(shapes, true)
            -- Moving within the same areas, past the same icons, keeps the tooltip without rebuilding it.
            cursor.x = 26
            input.onHover(shapes, false)
            assert.spy(MapIconTooltip.ShowForIcons).was.called(1)
            -- Another icon around the cursor rebuilds it.
            nearby = {{data = {}}}
            input.onHover(shapes, false)
            assert.spy(MapIconTooltip.ShowForIcons).was.called(2)
            nearby = {}
            input.onHover(shapes, false)
            assert.spy(MapIconTooltip.ShowForIcons).was.called(3)
            -- So does a listed icon the pool handed out for other data under the still cursor.
            local data = frames[1].data
            frames[1].data = {}
            input.onHover(shapes, false)
            frames[1].data = data
            assert.spy(MapIconTooltip.ShowForIcons).was.called(4)
            input.onHover(shapes, false)

            -- An icon took the mouse. The map ends the area hover before offering the cursor again.
            tooltip.owner = {}
            input.onHover({})
            assert.spy(MapIconTooltip.Release).was.called(1)
            assert.spy(MapIconTooltip.ShowForIcons).was.called(5)
            input.onHover(shapes, false)
            assert.spy(MapIconTooltip.ShowForIcons).was.called(6)

            -- Leaving the areas ends the area tooltip.
            input.onHover({}, true)
            assert.spy(MapIconTooltip.Release).was.called(2)
            assert.are.equal(map.ScrollContainer, MapIconTooltip.Release.calls[2].refs[1])
        end)

        it("lists the icons around the cursor on the hovered marker's own map, shown on another", function()
            map.mapId = 20
            cursor.x, cursor.y = 50, 25
            input.onHover({Shape(frames[1])}, true)
            local call = MapIconTooltip.IconsNear.calls[1]
            assert.are.same({false, 1}, {call.vals[1], call.vals[2]})
            assert.are_near(35, call.vals[3], 1e-9)
            assert.are_near(55, call.vals[4], 1e-9)
            assert.spy(HBD.TranslateZoneCoordinates).was.called_with(HBD, 0.5, 0.25, 20, 10, true)
        end)

        it("shows nothing while the setting is off", function()
            Questie.db.profile.polygonAreaTooltips = false
            input.onHover({Shape(frames[1])}, true)
            assert.spy(MapIconTooltip.ShowForIcons).was.not_called()
        end)

        it("skips a marker icon since recycled for another marker", function()
            local shape = Shape(frames[1])
            frames[1].polygonMarker = {}
            input.onHover({shape}, true)
            assert.spy(MapIconTooltip.ShowForIcons).was.not_called()
            assert.spy(MapIconTooltip.Release).was.called(1)
        end)

        it("lists the minimap area and nearby icons without growing the minimap marker", function()
            local marker = frames[1].polygonMarker
            local icon, other = marker.minimapIcons[1].frame, {data = {}}
            nearby = {icon, other}
            minimapLayer.hover({marker, marker}, 500, 250)

            assert.is_nil(icon.pictureScale)
            assert.is_nil(icon.glowScale)
            assert.is_nil(marker.entry.minimapHovered)
            -- The cursor's spot on the marker's own zone, as percent of its map.
            assert.spy(MapIconTooltip.IconsNear).was.called_with(true, 1, 50, 25)
            local call = MapIconTooltip.ShowForIcons.calls[1]
            assert.are.equal(minimapLayer.owner, call.refs[1])
            assert.are.same({icon, other}, call.refs[2])
            assert.are.equal(MapIconTooltip.MinimapTooltip(), call.refs[3])

            minimapLayer.hover({})
            assert.spy(MapIconTooltip.Release).was.called_with(minimapLayer.owner, MapIconTooltip.MinimapTooltip())
        end)

        it("leaves areas drawn only as a preview alone", function()
            Polygon.SetObjectiveAreaShown(42, 1, false)
            input.onHover({Shape(frames[1])}, true)
            minimapLayer.hover({frames[1].polygonMarker}, 500, 250)
            assert.spy(MapIconTooltip.ShowForIcons).was.not_called()
        end)

        it("releases the area tooltips as any icon's hover opens its own", function()
            minimapLayer.hover({frames[1].polygonMarker}, 500, 250)
            MapIconTooltip.Release:clear()
            iconListeners.HoverStart({data = {}})
            assert.spy(MapIconTooltip.Release).was.called_with(minimapLayer.owner, MapIconTooltip.MinimapTooltip())
        end)

        it("lists the areas alone when looking around the cursor fails, reporting it once", function()
            Questie.Error = spy.new(function() end)
            MapIconTooltip.IconsNear = function() error("broken lookup") end
            assert.has_no.errors(function() input.onHover({Shape(frames[1])}, true) end)
            input.onHover({}, true)
            input.onHover({Shape(frames[1])}, true)
            assert.spy(Questie.Error).was.called(1)
            assert.are.same({frames[1]}, MapIconTooltip.ShowForIcons.calls[2].refs[2])
        end)

        it("keeps a tooltip error from the renderer and retries once the listed icons change", function()
            Questie.Error = spy.new(function() end)
            MapIconTooltip.ShowForIcons = spy.new(function() error("broken tooltip") end)
            local shapes = {Shape(frames[1])}

            assert.has_no.errors(function() input.onHover(shapes, true) end)
            assert.spy(Questie.Error).was.called(1)
            input.onHover(shapes, false)
            assert.spy(MapIconTooltip.ShowForIcons).was.called(1)
            nearby = {{data = {}}}
            input.onHover(shapes, false)
            assert.spy(MapIconTooltip.ShowForIcons).was.called(2)
        end)
    end)

    describe("areas beneath a map icon", function()
        it("are the world map's shown areas at the icon's spot on the shown map", function()
            Update()
            Polygon.SetObjectiveAreaShown(42, 1, true)
            local marker = frames[1].polygonMarker
            renderer.ShapesAt = spy.new(function() return {{key = marker, owner = marker.entry}} end)
            local found = Polygon.AreaIconsAt({UiMapID = 10, x = 30, y = 40})
            assert.are.equal(1, #found)
            assert.are.equal(frames[1], found[1])
            assert.spy(renderer.ShapesAt).was.called_with(renderer, 30, 40)
            -- An icon of another map is translated onto the shown one.
            Polygon.AreaIconsAt({UiMapID = 20, x = 50, y = 25})
            local x, y = renderer.ShapesAt.calls[2].vals[2], renderer.ShapesAt.calls[2].vals[3]
            assert.are_near(35, x, 1e-9)
            assert.are_near(55, y, 1e-9)

            -- A marker icon pooled for another marker since, an area drawn only as a preview, or a
            -- closed map lists none.
            frames[1].polygonMarker = {}
            assert.are.same({}, Polygon.AreaIconsAt({UiMapID = 10, x = 30, y = 40}))
            frames[1].polygonMarker = marker
            Polygon.SetObjectiveAreaShown(42, 1, false)
            assert.are.same({}, Polygon.AreaIconsAt({UiMapID = 10, x = 30, y = 40}))
            Polygon.SetObjectiveAreaShown(42, 1, true)
            map.shown = false
            assert.are.same({}, Polygon.AreaIconsAt({UiMapID = 10, x = 30, y = 40}))
        end)

        it("are the minimap's shown areas at a minimap icon's spot, each by its marker's minimap icon", function()
            Update()
            Polygon.SetObjectiveAreaShown(42, 1, true)
            local marker = frames[1].polygonMarker
            minimapLayer.AreasAt = spy.new(function() return {marker} end)
            local found = Polygon.AreaIconsAt({miniMapIcon = true, UiMapID = 10, x = 50, y = 25})
            assert.are.equal(1, #found)
            assert.are.equal(minimapFrames[1], found[1])
            -- The spot in world yards on its instance, as HereBeDragons places the icon.
            assert.spy(minimapLayer.AreasAt).was.called_with(500, 250, 10)
            -- An area drawn only as a preview, or a minimap icon pooled for another marker since, lists none.
            Polygon.SetObjectiveAreaShown(42, 1, false)
            assert.are.same({}, Polygon.AreaIconsAt({miniMapIcon = true, UiMapID = 10, x = 50, y = 25}))
            Polygon.SetObjectiveAreaShown(42, 1, true)
            minimapFrames[1].polygonMinimapMarker = {}
            assert.are.same({}, Polygon.AreaIconsAt({miniMapIcon = true, UiMapID = 10, x = 50, y = 25}))
        end)
    end)

    it("starts objective icons' tooltip lines with their area colour in blob mode", function()
        local data = {QuestData = quest, ObjectiveData = objective}
        -- A texture tinted in the area's RGB.
        assert.matches("^|T.*:51:128:255|t $", Polygon.ObjectiveSwatch({data = data}))
        -- Any objective icon, a marker or not, on either map; the quest's colour stands in for a missing one.
        objective.Color = nil
        assert.matches("^|T.*:255:255:255|t $", Polygon.ObjectiveSwatch({data = data, miniMapIcon = true}))

        objective.IsPartyObjective = true
        assert.is_nil(Polygon.ObjectiveSwatch({data = data}))
        objective.IsPartyObjective = nil
        assert.is_nil(Polygon.ObjectiveSwatch({data = {Type = "available", QuestData = quest}}))
        Questie.db.profile.enableQuestiePolygons = false
        assert.is_nil(Polygon.ObjectiveSwatch({data = data}))
    end)

    it("uses full phase-filtered spawns even when minimap icons were already populated", function()
        objective.AlreadySpawned = {[123] = {}}
        Update()
        assert.spy(Geometry.Build).was.called(1)
        local point = Geometry.Build.calls[1].vals[1][1]
        assert.are.same({10, 20, 100, 200, 10, 10, 123},
            {point.x, point.y, point.worldX, point.worldY, point.uiMapId, point.instanceId, point.kind})
        assert.are.equal(1, #Geometry.Build.calls[1].vals[1])
        assert.are.equal(1, #frames)
    end)

    it("shows each cluster on the minimap like the world map, except objects, shown on each listed object", function()
        Questie.usedIcons = {[1] = "wolf", [2] = "crate", [3] = "crate open"}
        objective.spawnList[456] = {Id = 456, Name = "Crate", Icon = 2, IsObject = true,
            GetIconScale = function() return 1 end, Spawns = {[1] = {{30, 40}, {31, 40}}}}
        local outline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}
        Geometry.Build = spy.new(function(points)
            local byX = {}
            for _, point in ipairs(points) do byX[point.x] = point end
            return {
                {uiMapId = 10, x = 12, y = 22, representative = byX[10], outline = outline},
                {uiMapId = 10, x = 30, y = 40, representative = byX[30], outline = outline, isObject = true,
                    locations = {byX[30], byX[31]}},
            }
        end)
        Update()

        -- Spawn lists mark their static objects for the geometry.
        local flags = {}
        for _, point in ipairs(Geometry.Build.calls[1].vals[1]) do flags[point.x] = point.isObject end
        assert.are.same({[10] = false, [30] = true, [31] = true}, flags)

        -- One world-map marker per cluster; on the minimap, the creature cluster's marker position
        -- and every listed crate, each owned by its cluster's marker.
        assert.are.equal(2, #frames)
        local placed = {}
        for i, icon in ipairs(minimapFrames) do
            placed[i] = {icon.x, icon.y, icon.data.Name, icon.polygonMinimapMarker == frames[i == 1 and 1 or 2].polygonMarker}
        end
        assert.are.same({{12, 22, "Wolf", true}, {30, 40, "Crate", true}, {31, 40, "Crate", true}}, placed)
        -- A marker's own spawn icon is its minimap twin and shares its data, so its routes show there
        -- too; the crate cluster's second icon keeps data of its own.
        assert.are.equal(minimapFrames[1], frames[1].minimapTwin)
        assert.are.equal(minimapFrames[2], frames[2].minimapTwin)
        assert.are.equal(frames[1].data, minimapFrames[1].data)
        assert.are.equal(frames[2].data, minimapFrames[2].data)
        assert.are_not.equal(frames[2].data, minimapFrames[3].data)

        -- Either crate can take the mouse from the same area before OnEnter fires.
        local crates = {key = frames[2].polygonMarker}
        assert.is_true(minimapLayer.isHighlighted(crates, minimapFrames[2]))
        assert.is_true(minimapLayer.isHighlighted(crates, minimapFrames[3]))
        assert.is_false(minimapLayer.isHighlighted(crates, minimapFrames[1]))
        minimapFrames[3].texture.a = 0
        assert.is_false(minimapLayer.isHighlighted(crates, minimapFrames[3]))

        -- Progress-only updates refresh their metadata without drawing again.
        objective.spawnList[456].Icon = 3
        objective.Collected = 3
        Update()
        assert.are.same({2, 3}, {#frames, #minimapFrames})
        assert.are.same({3, "crate open"}, {minimapFrames[3].data.Icon, minimapFrames[3].updatedTexture})
        assert.are.equal("wolf", minimapFrames[1].updatedTexture)
        -- A new texture clears the opacity; the distance fade applies again at once, without a blink.
        assert.are.same({1, 1, 1}, {minimapFrames[1].fadeApplied, minimapFrames[2].fadeApplied, minimapFrames[3].fadeApplied})
    end)

    local function TwoKindsOfNPC(secondName)
        objective.spawnList[456] = {Id = 456, Name = secondName, Icon = 1, GetIconScale = function() return 1 end,
            Spawns = {[1] = {{11, 21}}}}
        Geometry.Build = spy.new(function(points)
            local byKind = {}
            for _, point in ipairs(points) do byKind[point.kind] = point end
            return {{uiMapId = 10, x = 10, y = 20, representative = byKind[123], kinds = {byKind[123], byKind[456]},
                outline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}}}
        end)
        Update()
    end

    it("names every NPC of a cluster on its marker, the representative's first", function()
        TwoKindsOfNPC("Bear")
        assert.are.same({"Wolf", "Bear"}, frames[1].data.Names)
        assert.are.equal("Wolf", frames[1].data.Name)
    end)

    it("names two NPCs of one name once", function()
        TwoKindsOfNPC("Wolf")
        assert.are.same({"Wolf"}, frames[1].data.Names)
    end)

    it("hints what clicking a marker does to its areas, wherever a click does it", function()
        dofile("Localization/l10n.lua")
        Update()
        local frame = frames[1]
        local icon = frame.polygonMarker.minimapIcons[1].frame
        assert.are.equal("Click to show areas", Polygon.ClickHint(frame))
        iconListeners.Click(icon)
        assert.spy(QuestieLoader:ImportModule("MapIconTooltip").Redraw).was.called(1)
        assert.are.equal("Click to hide areas", Polygon.ClickHint(frame))
        assert.are.equal("Click to hide areas", Polygon.ClickHint(icon))

        -- A click on a map marker shown on another map opens that map first.
        map.mapId = 20
        assert.is_nil(Polygon.ClickHint(frame))
        assert.are.equal("Click to hide areas", Polygon.ClickHint(icon))
        -- Other icons, and objectives without areas, have nothing to hint.
        assert.is_nil(Polygon.ClickHint({data = {}}))
        local cluster = frame.polygonMarker.cluster
        local outline = cluster.outline
        cluster.outline = nil
        assert.is_nil(Polygon.ClickHint(icon))
        cluster.outline = outline
    end)

    it("reuses geometry and markers on progress-only updates", function()
        Update()
        objective.Collected = 3
        Update()
        assert.spy(Geometry.Build).was.called(1)
        assert.are.equal(1, #frames)
    end)

    describe("changing blob geometry", function()
        local jobs

        before_each(function()
            jobs = {}
            QuestieLoader:ImportModule("ThreadLib").ThreadInstant = function(run)
                jobs[#jobs + 1] = coroutine.wrap(run)
            end
            Update()
        end)

        it("rebuilds unchanged spawns and keeps the player's area choice and subsequent cache hits", function()
            Polygon.ToggleMarker(frames[1])
            Questie.db.profile.polygonConcavity = 0
            Polygon.RebuildAreas()
            jobs[1]()
            assert.is_nil(frames[1].polygonMarker)
            assert.is_true(SavedVisibility(frames[2].polygonMarker.entry))
            Update()
            assert.spy(Geometry.Build).was.called(2)
            assert.are.equal(80, Geometry.Build.calls[1].vals[2].concavity)
            assert.are.equal(0, Geometry.Build.calls[2].vals[2].concavity)
        end)

        it("discards a superseded build even if it resumes before the next one starts", function()
            local build = Geometry.Build
            Geometry.Build = function(points, options, isCancelled)
                if options.concavity == 50 then coroutine.yield() end
                return build(points, options, isCancelled)
            end
            Questie.db.profile.polygonConcavity = 50
            Polygon.RebuildAreas()
            jobs[1]()
            Questie.db.profile.polygonConcavity = 100
            Polygon.RebuildAreas()
            jobs[1]()
            assert.are.equal(1, #frames)
            jobs[2]()
            assert.are.equal(2, #frames)
            assert.are.equal(100, build.calls[#build.calls].vals[2].concavity)
        end)

        it("does not recreate objectives removed while a rebuild waits", function()
            Questie.db.profile.polygonConcavity = 100
            Polygon.RebuildAreas()
            Polygon.RemoveObjective(quest.Id, objective.Index)
            jobs[1]()
            assert.spy(Geometry.Build).was.called(1)
            assert.is_nil(frames[1].polygonMarker)
        end)

        it("uses the last connection distance for unchanged spawns and subsequent progress", function()
            Questie.db.profile.polygonConnectionDistance = 100
            Polygon.RebuildAreas()
            Questie.db.profile.polygonConnectionDistance = 0
            Polygon.RebuildAreas()
            jobs[1]()
            assert.spy(Geometry.Build).was.called(1)
            jobs[2]()
            Update()
            assert.spy(Geometry.Build).was.called(2)
            assert.are.equal(80, Geometry.Build.calls[1].vals[2].connectionDistance)
            assert.are.equal(0, Geometry.Build.calls[2].vals[2].connectionDistance)
        end)
    end)

    describe("objective routes", function()
        before_each(function()
            local wolf = objective.spawnList[123]
            wolf.TooltipKey, wolf.Hostile = "m_123", true
            wolf.Waypoints = {[1] = {{{11, 21}, {12, 22}}}}
        end)

        ---Patrols of the objective's wolf through each zone in the list.
        local function PatrolZones(first, last)
            local patrols = {}
            for zone = first, last do patrols[zone] = {{{30, 40}, {40, 50}}} end
            objective.spawnList[123].Waypoints = patrols
        end

        it("draws each patrol for a marker in its zone, adding one per NPC where none is", function()
            -- Two clusters in zone 1, neither with an extent that could hold the wolf's spawn.
            objective.spawnList[123].Spawns = {[1] = {{10, 20}, {30, 30}}}
            Geometry.Build = function(points)
                local clusters = {}
                for i, point in ipairs(points) do
                    clusters[i] = {uiMapId = point.uiMapId, instanceId = point.instanceId, x = point.x, y = point.y,
                        representative = point}
                end
                return clusters
            end
            local function Patroller(id, name, start)
                objective.spawnList[id] = {Id = id, Name = name, Icon = 1, GetIconScale = function() return 1 end,
                    Spawns = {}, TooltipKey = "m_" .. id, Waypoints = {[3] = {{start, {start[1] + 5, start[2] + 5}}}}}
            end
            Patroller(456, "Bear", {30, 40})
            Patroller(789, "Boar", {50, 60})
            Update()

            local routes = {}
            for _, route in ipairs(RouteOwners()) do routes[route.entity] = route end
            -- The zone's last marker owns the wolf's patrol.
            assert.are.equal(frames[2], routes.m_123.owner)
            assert.are.same({30, 1, true}, {frames[2].x, routes.m_123.zone, routes.m_123.hostile})
            -- Only the bear's and the boar's patrols reach zone 3: a route marker of the objective for each,
            -- showing its own NPC, with a minimap twin sharing its data.
            local bear, boar = routes.m_456.owner, routes.m_789.owner
            assert.are.same({"Bear", 3, 30, 40}, {bear.data.Name, bear.AreaID, bear.x, bear.y})
            assert.are.same({"Boar", 3, 50, 60}, {boar.data.Name, boar.AreaID, boar.x, boar.y})
            local entry = frames[1].polygonMarker.entry
            assert.are.same({entry, entry}, {bear.polygonMarker.entry, boar.polygonMarker.entry})
            local twin = bear.minimapTwin
            assert.are.equal(bear.data, twin.data)
            assert.are.equal(bear.polygonMarker, twin.polygonMinimapMarker)

            -- Route markers belong to the objective as its clusters do: Show on Map flashes them, and
            -- removing the quest releases them, their minimap icons with them.
            local flashed = {}
            for _, frame in ipairs(Polygon.GetObjectiveMarkers(objective)) do flashed[frame] = true end
            assert.is_true(flashed[bear] and flashed[boar])
            Polygon.RemoveQuest(42)
            assert.is_nil(bear.data)
            assert.is_nil(bear.polygonMarker)
            assert.is_nil(twin.data)
        end)

        it("keeps attaching routes through a progress update or a quest log rebuilt meanwhile", function()
            PatrolZones(2, 41)
            local thread = StartUpdate()

            objective.Collected = 3
            Update()
            -- QuestieQuest rebuilds the quest log across yields when Questie is toggled.
            ActiveQuests.Reset()
            assert.is_true(coroutine.resume(thread))

            assert.are.equal("dead", coroutine.status(thread))
            assert.spy(QuestieMap.DrawWaypoints).was.called(40)
            assert.spy(Geometry.Build).was.called(1)
        end)

        it("attaches a patrol to the cluster holding its NPC's spawn in the patrol's zone", function()
            -- The wolf spawns and patrols in zone 1. A bear cluster is the zone's last marker, and
            -- a zone 2 bear cluster reaches over the wolf's spawn in world coordinates.
            objective.spawnList[123].Spawns = {[1] = {{10, 20}}}
            objective.spawnList[456] = {Id = 456, Name = "Bear", Icon = 1, GetIconScale = function() return 1 end,
                Spawns = {[1] = {{70, 20}}, [2] = {{90, 20}}}}
            HBD.GetWorldCoordinatesFromZone = function(_, x, y) return x * 1000, y * 1000, 0 end -- One continent.
            local extents = {[90] = {50, 150}, [10] = {90, 110}, [70] = {650, 750}} -- x 10 is world 100.
            Geometry.Build = function(points)
                local clusters = {}
                for _, x in ipairs({90, 10, 70}) do
                    for _, point in ipairs(points) do
                        if point.x == x then
                            clusters[#clusters + 1] = {uiMapId = point.uiMapId, instanceId = point.instanceId, x = x,
                                y = point.y, representative = point,
                                worldBounds = {minX = extents[x][1], maxX = extents[x][2], minY = 150, maxY = 250}}
                        end
                    end
                end
                return clusters
            end
            Update()

            -- Not the zone's last marker (x 70), nor the neighbouring zone's (x 90).
            assert.spy(QuestieMap.DrawWaypoints).was.called(1)
            assert.are.equal(10, RouteOwners()[1].owner.x)
        end)

        it("keeps routes through progress updates and draws them again for replaced markers", function()
            Update()
            objective.Collected = 3
            Update()
            assert.spy(QuestieMap.DrawWaypoints).was.called(1)

            -- New geometry unloads the old marker, which releases its routes, and draws them for the new one.
            ReplaceFirstSpawn({30, 40})
            objective.spawnList[123].Waypoints = {[1] = {{{11, 21}, {12, 22}}}}
            Update()
            assert.spy(QuestieMap.DrawWaypoints).was.called(2)
            assert.is_nil(frames[1].data)
            assert.are.equal(frames[2], RouteOwners()[2].owner)
        end)

        it("attaches nothing to icons recycled after their objective was removed during a yield", function()
            PatrolZones(2, 41)
            local thread = StartUpdate()
            assert.spy(QuestieMap.DrawWaypoints).was.called(30)
            local drawn = #frames

            Polygon.RemoveQuest(42)
            for _, frame in ipairs(frames) do frame.data = {Id = 99} end -- Recycled for another quest.
            assert.is_true(coroutine.resume(thread))

            assert.are.equal("dead", coroutine.status(thread))
            assert.spy(QuestieMap.DrawWaypoints).was.called(30)
            assert.are.equal(drawn, #frames)
        end)

        it("skips a marker Questie removed while routes were attached", function()
            -- The cluster sits in zone 40; patrols through zones 1 to 40 reach it after the first yield.
            objective.spawnList[123].Spawns = {[40] = {{10, 20}}}
            PatrolZones(1, 40)
            local thread = StartUpdate()
            local cluster = frames[1]
            iconListeners.Unload(cluster)
            cluster.data = {Id = 99} -- Recycled for another quest.

            assert.is_true(coroutine.resume(thread))

            assert.are.equal("dead", coroutine.status(thread))
            assert.spy(QuestieMap.DrawWaypoints).was.called(39)
            for _, route in ipairs(RouteOwners()) do assert.are_not.equal(cluster, route.owner) end
        end)
    end)

    it("skips spawn collection on progress updates until the spawn list or a phase changes", function()
        local visiblePhases = {}
        QuestieLoader:ImportModule("Phasing").IsSpawnVisible = function(phase) return phase ~= 2 or visiblePhases[2] end
        HBD.GetWorldCoordinatesFromZone = spy.new(HBD.GetWorldCoordinatesFromZone)
        Update()
        HBD.GetWorldCoordinatesFromZone:clear()

        objective.Collected = 3
        Update()
        assert.spy(HBD.GetWorldCoordinatesFromZone).was.not_called()

        -- An equivalent replacement list is collected but keeps the published geometry.
        ReplaceFirstSpawn({10, 20})
        Update()
        assert.spy(HBD.GetWorldCoordinatesFromZone).was.called()
        assert.spy(Geometry.Build).was.called(1)

        -- The hidden phase-2 spawn becoming visible changes the eligible set.
        visiblePhases[2] = true
        Update()
        assert.spy(Geometry.Build).was.called(2)
        assert.are.equal(2, #Geometry.Build.calls[2].vals[1])
    end)

    describe("rare targets", function()
        ---A rare wolf beside the objective's common one, patrolling a zone of its own.
        local function AddRare()
            objective.spawnList[124] = {Id = 124, Name = "Rare Wolf", IsRare = true, Icon = 1,
                GetIconScale = function() return 1 end, Spawns = {[1] = {{60, 70}}}, TooltipKey = "m_124",
                Waypoints = {[3] = {{{30, 40}, {35, 45}}}}}
        end

        ---The targets of the spawns the areas were built from.
        local function BuiltKinds()
            local kinds = {}
            for _, point in ipairs(Geometry.Build.calls[#Geometry.Build.calls].refs[1]) do kinds[point.kind] = true end
            return kinds
        end

        it("leaves rares and their patrols out where common targets have spawns", function()
            AddRare()
            Update()

            assert.are.same({[123] = true}, BuiltKinds())
            assert.are.same({}, RouteOwners())
            for _, frame in ipairs(frames) do assert.are_not.equal("Rare Wolf", frame.data.Name) end
        end)

        it("gives an objective whose targets are all rare its areas and patrols", function()
            objective.spawnList[123] = nil
            AddRare()
            Update()

            assert.are.same({[124] = true}, BuiltKinds())
            local routes = RouteOwners()
            assert.are.same({1, "m_124"}, {#routes, routes[1].entity})
        end)

        it("counts only common spawns phasing shows", function()
            -- The common wolf's only spawn is in a phase the player can't see.
            objective.spawnList[123].Spawns = {[1] = {{15, 25, 2}}}
            AddRare()
            Update()

            assert.are.same({[124] = true}, BuiltKinds())
        end)
    end)

    describe("quest log area state", function()
        it("reads and saves objective state with the marker-click rules", function()
            Update()
            FlushRefresh()
            assert.are.same({false, objective.Color}, {Polygon.GetObjectiveAreaState(42, 1)})

            Polygon.SetObjectiveAreaShown(42, 1, true)
            FlushRefresh()
            assert.is_true(SavedVisibility(frames[1].polygonMarker.entry))
            assert.is_true((Polygon.GetObjectiveAreaState(42, 1)))
            assert.are.equal(1, #drawnShapes)

            -- Hiding matches nearby mode away from the area, so the saved choice is cleared.
            Polygon.SetObjectiveAreaShown(42, 1, false)
            FlushRefresh()
            assert.is_false((Polygon.GetObjectiveAreaState(42, 1)))
            assert.is_nil(Questie.db.char.polygon.objectiveVisibility[42])
            assert.are.same({}, drawnShapes)
        end)

        it("keeps a saved choice through a redraw and forgets it once the quest leaves the log", function()
            Update()
            Polygon.SetObjectiveAreaShown(42, 1, true)

            -- A redraw removes the quest's areas and draws them again.
            Polygon.RemoveQuest(42)
            Update()
            FlushRefresh()
            assert.are.equal(1, #drawnShapes)

            -- Turned in or abandoned, then taken again: nearby mode, away from the area.
            Polygon.ForgetQuest(42)
            Polygon.RemoveQuest(42)
            Update()
            FlushRefresh()
            assert.are.same({}, drawnShapes)
            assert.is_nil(Questie.db.char.polygon.objectiveVisibility[42])
        end)

        it("has no state for point-only objectives or while polygons are disabled", function()
            Geometry.Build = function(points)
                return {{uiMapId = 10, instanceId = 10, x = 10, y = 20, representative = points[1]}}
            end
            Update()
            assert.is_nil(Polygon.GetObjectiveAreaState(42, 1))
            Polygon.SetObjectiveAreaShown(42, 1, true)
            assert.is_nil(Questie.db.char.polygon.objectiveVisibility[42])

            Geometry.Build = function(points)
                return {{uiMapId = 10, instanceId = 10, x = 10, y = 20, representative = points[1],
                    outline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}}}
            end
            ReplaceFirstSpawn({30, 40})
            Update()
            assert.is_not_nil(Polygon.GetObjectiveAreaState(42, 1))
            Questie.db.profile.enableQuestiePolygons = false
            assert.is_nil(Polygon.GetObjectiveAreaState(42, 1))
        end)

        it("previews areas with every cluster highlighted until cleared or hidden by a click", function()
            Update()
            FlushRefresh()
            assert.are.same({}, drawnShapes) -- Nearby mode, away from the area.

            previewListener(42, 1, true)
            FlushRefresh()
            assert.are.equal(1, #drawnShapes)
            assert.is_true(renderer.isHighlighted(drawnShapes[1]))
            previewListener(42, 1, false)
            FlushRefresh()
            assert.are.same({}, drawnShapes)

            Polygon.SetObjectiveAreaShown(42, 1, true)
            previewListener(42, 1, true)
            Polygon.SetObjectiveAreaShown(42, 1, false)
            FlushRefresh()
            assert.are.same({}, drawnShapes)
            assert.are.same({}, minimapLayer.collect())

            -- Showing them again under the still-hovered control highlights them at once.
            Polygon.SetObjectiveAreaShown(42, 1, true)
            FlushRefresh()
            assert.are.equal(1, #drawnShapes)
            assert.is_true(renderer.isHighlighted(drawnShapes[1]))

            -- After a hide click, the next hover previews again.
            Polygon.SetObjectiveAreaShown(42, 1, false)
            previewListener(42, 1, false)
            previewListener(42, 1, true)
            FlushRefresh()
            assert.are.equal(1, #drawnShapes)
        end)

        it("ends every preview as the map closes, whose hidden controls may never end it, on the minimap too", function()
            Update()
            previewListener(42, 1, true)
            minimapLayer.Invalidate:clear()
            map.provider:OnHide()
            assert.spy(minimapLayer.Invalidate).was.called()
            assert.are.same({}, minimapLayer.collect())
        end)

        it("previews what each MapPreview previews: one objective, or every objective of a quest", function()
            local second = {Index = 2, Type = "item", Description = "Fang", Needed = 2, Collected = 1, Color = {0, 1, 0},
                spawnList = objective.spawnList}
            quest.Objectives[2] = second
            Update()
            local thread = coroutine.create(function() Polygon.UpdateObjective(quest, second, 2) end)
            assert.is_true(coroutine.resume(thread))

            previewListener(42, 2, true)
            FlushRefresh()
            assert.are.same({{0, 1, 0}}, {{drawnShapes[1].color[1], drawnShapes[1].color[2], drawnShapes[1].color[3]}})
            previewListener(42, 2, false)
            previewListener(42, nil, true)
            FlushRefresh()
            assert.are.equal(2, #drawnShapes)
            previewListener(42, nil, false)
            FlushRefresh()
            assert.are.same({}, drawnShapes)
        end)

        it("applies a quest-wide choice to every objective with areas", function()
            Update()
            local second = {Index = 2, Type = "monster", Color = {1, 0, 0}, spawnList = objective.spawnList}
            local first = objective
            objective = second
            Update(2)
            objective = first

            Polygon.SetQuestAreasShown(42, true)
            assert.are.same({[1] = true, [2] = true}, Questie.db.char.polygon.objectiveVisibility[42])
            Polygon.SetQuestAreasShown(42, false)
            assert.is_nil(Questie.db.char.polygon.objectiveVisibility[42]) -- Matches nearby mode away from both.
        end)

        it("notifies observers once on the next frame after visibility changes", function()
            local observer = spy.new(function() end)
            Polygon.RegisterVisibilityCallback(observer)
            Update()
            Polygon.ToggleMarker(frames[1])
            Polygon.RefreshVisibility()
            assert.spy(observer).was.not_called()
            FlushRefresh()
            assert.spy(observer).was.called(1)

            Polygon.RemoveQuest(42)
            FlushRefresh()
            assert.spy(observer).was.called(2)
        end)
    end)

    describe("automatic area visibility", function()
        it("shows areas from quest accept until a marker click hides them, across resets", function()
            Update()
            FlushRefresh()
            assert.are.same({}, drawnShapes) -- Nearby mode, away from the area.
            Questie.db.profile.showPolygonsOnAccept = true
            Polygon.RefreshVisibility()
            FlushRefresh()
            assert.are.equal(1, #drawnShapes)

            -- The click arrives while hovering; the preview must not keep the area drawn.
            Polygon.EnterMarker(frames[1])
            Polygon.ToggleMarker(frames[1])
            FlushRefresh()
            assert.are.same({}, drawnShapes)
            assert.is_false(SavedVisibility(frames[1].polygonMarker.entry))

            Polygon.Reset()
            Update()
            FlushRefresh()
            assert.are.same({}, drawnShapes)

            -- Showing it again matches the automatic mode, so the saved choice is cleared.
            Polygon.EnterMarker(frames[2])
            Polygon.ToggleMarker(frames[2])
            FlushRefresh()
            assert.are.equal(1, #drawnShapes)
            assert.is_nil(Questie.db.char.polygon.objectiveVisibility[42])
        end)

        it("shows every cluster while the player is near one and hides them on leaving", function()
            Geometry.Build = function(points)
                local function Cluster(x, minX)
                    return {uiMapId = 10, instanceId = 10, x = x, y = 20, representative = points[1],
                        worldBounds = {minX = minX, minY = 0, maxX = minX + 50, maxY = 50},
                        outline = {{x = x, y = 10}, {x = x + 5, y = 10}, {x = x, y = 15}}}
                end
                return {Cluster(10, 0), Cluster(60, 5000)}
            end
            -- Within the padding of the first cluster's spawn extent, on the same instance.
            -- A finished build checks proximity without waiting for the ticker.
            player.x, player.y, player.instanceId = 120, 25, 10
            Update()
            FlushRefresh()
            assert.are.equal(2, #drawnShapes)

            player.instanceId = 11
            tickers[1]()
            FlushRefresh()
            assert.are.same({}, drawnShapes)

            -- A saved choice wins over proximity.
            Polygon.ToggleMarker(frames[2])
            FlushRefresh()
            assert.are.equal(2, #drawnShapes)
        end)
    end)

    it("retains a marker's fade opacity while refreshing cached objective metadata", function()
        Update()
        frames[1].texture.a = 0.4
        objective.Collected = 3
        objective.spawnList[123].Name = "Updated wolf"
        Update()
        assert.are.equal(0.4, frames[1].texture.a)
        assert.are.equal("Updated wolf", frames[1].data.Name)
        assert.spy(Geometry.Build).was.called(1)
    end)

    describe("cached marker sizing", function()
        before_each(function()
            dofile("Modules/Map/QuestieMapUtils.lua")
            dofile("Modules/FramePool/QuestieFrame.lua")
            Questie.db.profile.globalScale = 1
            Update()
            local frame = frames[1]
            frame.UpdateTexture = QuestieLoader:ImportModule("QuestieFrame").private.UpdateTexture
            frame.SetSize = function(self, width, height) self.width, self.height = width, height end
            frame.SetAlpha = function() end
            frame.GlowUpdate = function() end
            frame.SetFlattensRenderLayers = function() end
            frame.texture.SetTexture = function() end
            frame.overlayTexture = {Hide = function() end, SetTexture = function() end}
            frame.texture.a = 0.4
        end)

        it("retains world-map scale and fade opacity after a progress-only update", function()
            QuestieMap.GetScaleValue = function() return 0.85 end
            frames[1]:SetSize(13.6, 13.6)
            objective.Collected = 3

            Update()

            assert.are_near(13.6, frames[1].width, 0.000001)
            assert.are_near(13.6, frames[1].height, 0.000001)
            assert.are.equal(0.4, frames[1].texture.a)
            assert.spy(Geometry.Build).was.called(1)
            assert.are.equal(1, #frames)
        end)

        it("uses the current continent scale when refreshing a cached marker", function()
            QuestieMap.GetScaleValue = function() return 0.9 end
            frames[1]:SetSize(13.6, 13.6)
            objective.Collected = 3

            Update()

            assert.are_near(14.4, frames[1].width, 0.000001)
            assert.are_near(14.4, frames[1].height, 0.000001)
            assert.are.equal(0.4, frames[1].texture.a)
            assert.spy(Geometry.Build).was.called(1)
        end)
    end)

    it("rebuilds and releases old markers when eligible spawn locations change", function()
        Update()
        ReplaceFirstSpawn({30, 40})
        Update()
        assert.spy(Geometry.Build).was.called(2)
        -- The old marker and its minimap icon.
        assert.spy(FramePool.UnloadFrame).was.called(2)
        assert.is_nil(frames[1].data)
        assert.is_nil(frames[1].polygonMarker)
        assert.is_nil(minimapFrames[1].data)
        assert.is_nil(minimapFrames[1].polygonMinimapMarker)
        assert.are.equal(30, frames[2].x)
    end)

    describe("retained view ownership", function()
        it("supplies stable objective and marker identities separately from pooled icon frames", function()
            Update()
            local frame = frames[1]
            local marker = frame.polygonMarker
            Polygon.ToggleMarker(frame)
            FlushRefresh()

            local shape = drawnShapes[1]
            assert.are.equal(marker.entry, shape.owner)
            assert.are.equal(marker, shape.key)
            assert.are_not.equal(frame, shape.key)
            assert.are.equal(marker.cluster.outline, shape.source)
            assert.are.equal(marker.cluster.outline, shape.points)
            assert.are.equal(10, shape.sourceMapId)
            assert.spy(QuestieLoader:ImportModule("PolygonRenderCache").New).was.called_with(renderer)

            objective.Collected = 3
            Update()
            FlushRefresh()
            assert.are.equal(shape.owner, drawnShapes[1].owner)
            assert.are.equal(shape.key, drawnShapes[1].key)
            assert.are.equal(shape.source, drawnShapes[1].source)
            assert.spy(renderCache.Release).was.not_called()
            assert.spy(renderCache.Clear).was.not_called()
        end)

        it("keeps source identity while presenting a destination-map projection", function()
            Update()
            local marker = frames[1].polygonMarker
            Polygon.ToggleMarker(frames[1])
            map.mapId = 20
            FlushRefresh()

            assert.spy(renderCache.Present).was.called_with(renderCache, 20, drawnShapes, 1000, 500, 10, 16)
            assert.are.equal(marker.entry, drawnShapes[1].owner)
            assert.are.equal(marker, drawnShapes[1].key)
            assert.are.equal(marker.cluster.outline, drawnShapes[1].source)
            assert.are.equal(10, drawnShapes[1].sourceMapId)
            assert.are_not.equal(drawnShapes[1].source, drawnShapes[1].points)
        end)

        it("releases objective views before replacement marker frames are recycled", function()
            Update()
            local frame, marker = frames[1], frames[1].polygonMarker
            local events, dataAtRelease, markerAtRelease, releasedOwner = {}, nil, nil, nil
            renderCache.Release = spy.new(function(_, owner)
                events[#events + 1] = "release views"
                dataAtRelease, markerAtRelease, releasedOwner = frame.data, frame.polygonMarker, owner
            end)
            FramePool.UnloadFrame = spy.new(function(_, releasedFrame)
                events[#events + 1] = releasedFrame.miniMapIcon and "recycle minimap icon" or "recycle marker"
                releasedFrame.data = nil
            end)
            ReplaceFirstSpawn({30, 40})

            Update()

            assert.are.same({"release views", "recycle marker", "recycle minimap icon"}, events)
            assert.is_not_nil(dataAtRelease)
            assert.are.equal(marker, markerAtRelease)
            assert.are.equal(marker.entry, releasedOwner)
            assert.is_nil(frame.polygonMarker)
            assert.are_not.equal(marker, frames[2].polygonMarker)
            assert.spy(renderCache.Release).was.called(1)
        end)

        it("releases objective views before removed marker frames are recycled", function()
            Update()
            local frame, marker = frames[1], frames[1].polygonMarker
            local events, dataAtRelease, markerAtRelease, releasedOwner = {}, nil, nil, nil
            renderCache.Release = spy.new(function(_, owner)
                events[#events + 1] = "release views"
                dataAtRelease, markerAtRelease, releasedOwner = frame.data, frame.polygonMarker, owner
            end)
            FramePool.UnloadFrame = spy.new(function(_, releasedFrame)
                events[#events + 1] = releasedFrame.miniMapIcon and "recycle minimap icon" or "recycle marker"
                releasedFrame.data = nil
            end)

            Polygon.RemoveObjective(42, 1)

            assert.are.same({"release views", "recycle marker", "recycle minimap icon"}, events)
            assert.is_not_nil(dataAtRelease)
            assert.are.equal(marker, markerAtRelease)
            assert.are.equal(marker.entry, releasedOwner)
            assert.spy(renderCache.Release).was.called(1)
            assert.is_nil(frame.data)
            assert.is_nil(frame.polygonMarker)
        end)

        it("releases only the removed marker's views before dropping its ownership", function()
            Update()
            local frame, marker = frames[1], frames[1].polygonMarker
            local markerAtRelease, releasedOwner, releasedKey
            renderCache.Release = spy.new(function(_, owner, key)
                markerAtRelease, releasedOwner, releasedKey = frame.polygonMarker, owner, key
            end)

            Polygon.MarkerRemoved(frame)

            assert.spy(renderCache.Release).was.called(1)
            assert.are.equal(marker.entry, releasedOwner)
            assert.are.equal(marker, releasedKey)
            assert.are.equal(marker, markerAtRelease)
            assert.is_nil(frame.polygonMarker)
            assert.are.same({}, marker.entry.markers)
            -- The caller unloads the marker itself; its minimap icon has no owner left.
            assert.spy(FramePool.UnloadFrame).was.called(1)
            assert.is_nil(minimapFrames[1].data)
            assert.is_nil(minimapFrames[1].polygonMinimapMarker)
        end)

        it("retains views through hide and navigation while rechecking live visibility on reopen", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            Polygon.EnterMarker(frames[1])
            FlushRefresh()
            local marker, presentCount = frames[1].polygonMarker, #renderCache.Present.calls
            map.shown = false
            map.provider:OnHide()
            assert.spy(renderCache.Hide).was.called(1)
            assert.is_nil(marker.entry.hovered)
            assert.is_true(SavedVisibility(marker.entry))

            map.shown = true
            frames[1].policyHidden = true
            map.provider:OnShow()
            FlushRefresh()
            assert.spy(renderCache.Present).was.called(presentCount + 1)
            assert.are.same({}, drawnShapes)
            frames[1].policyHidden = false
            map.mapId = 20
            map.provider:OnMapChanged()
            assert.spy(renderCache.Hide).was.called(2)
            FlushRefresh()
            assert.are.equal(marker, drawnShapes[1].key)
            assert.spy(renderCache.Clear).was.not_called()
            assert.spy(renderCache.Release).was.not_called()
        end)

        it("clears hidden retained views on reset and rejects old callbacks after reattachment", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            FlushRefresh()
            local marker, originalProvider = frames[1].polygonMarker, map.provider
            map.shown = false
            map.provider:OnHide()
            Polygon.ScheduleRefresh()
            local oldCallbacks = timers
            assert.are.equal(1, #oldCallbacks)
            timers = {}
            local releasedOwner
            renderCache.Release = spy.new(function(_, owner) releasedOwner = owner end)

            Polygon.Reset()

            assert.spy(renderCache.Release).was.called(1)
            assert.are.equal(marker.entry, releasedOwner)
            assert.spy(renderCache.Clear).was.called(1)
            assert.is_nil(map.provider)
            map.shown = true
            Update() -- The saved choice outlives the reset and applies to the rebuilt marker.
            local presentCount, pendingCount = #renderCache.Present.calls, #timers
            for _, callback in ipairs(oldCallbacks) do callback() end
            assert.spy(renderCache.Present).was.called(presentCount)
            Polygon.ScheduleRefresh()
            assert.are.equal(pendingCount, #timers) -- Old callbacks must not clear the new batch's pending flag.
            assert.are.equal(originalProvider, map.provider)
            assert.spy(QuestieLoader:ImportModule("PolygonRenderer").New).was.called(1)
            assert.spy(QuestieLoader:ImportModule("PolygonRenderCache").New).was.called(1)
            FlushRefresh()
            assert.spy(renderCache.Present).was.called(presentCount + 1)
            assert.are.equal(frames[2].polygonMarker, drawnShapes[1].key)
        end)
    end)

    it("keeps special objectives with passed index zero separate by their canonical indexes", function()
        objective.Index = 65
        Update(0)
        objective = {Index = 66, Type = "monster", spawnList = objective.spawnList}
        Update(0)
        Polygon.RemoveObjective(42, 65)
        assert.is_nil(frames[1].data)
        assert.is_not_nil(frames[2].data)
        assert.are.equal(66, frames[2].data.ObjectiveIndex)
    end)

    it("does not publish geometry when an objective is removed during a yield", function()
        Geometry.Build = function(points)
            coroutine.yield()
            local point = points[1]
            return {{uiMapId = point.uiMapId, x = 10, y = 20, representative = point}}
        end
        local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, 1) end)
        assert.is_true(coroutine.resume(thread))
        Polygon.RemoveQuest(42)
        assert.is_true(coroutine.resume(thread))
        assert.are.equal(0, #frames)
        assert.is_nil(map.provider)
    end)

    it("stops marker allocation when the shared slice is spent, and a reset releases the partial batch", function()
        local now = 0
        _G.GetTimePreciseSec = function() return now end
        Geometry.Build = function(points)
            now = now + 1 -- Building spent the frame's time.
            local clusters = {}
            for i = 1, 31 do
                clusters[i] = {uiMapId = 10, x = 10, y = 20, representative = points[1],
                    outline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}}
            end
            return clusters
        end
        local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, 1) end)

        assert.is_true(coroutine.resume(thread))
        assert.are.same({1, 0}, {#frames, #minimapFrames})
        -- The objective is still building: none of its areas show yet.
        Polygon.ToggleMarker(frames[1])
        Polygon.Refresh()
        assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])

        Polygon.Reset()
        frameNumber = frameNumber + 1
        assert.is_true(coroutine.resume(thread))
        assert.are.equal("dead", coroutine.status(thread))
        assert.are.same({1, 0}, {#frames, #minimapFrames})
        assert.spy(FramePool.UnloadFrame).was.called(1)
        assert.is_nil(map.provider)
    end)

    it("bounds allocation by time inside one large object cluster, and a reset stops it", function()
        local now = 0
        _G.GetTimePreciseSec = function() return now end
        local drawWorldIcon = QuestieMap.DrawWorldIcon
        QuestieMap.DrawWorldIcon = function(self, ...)
            now = now + 0.0006 -- Each icon takes 0.6 ms.
            return drawWorldIcon(self, ...)
        end
        Geometry.Build = function(points)
            local locations = {}
            for i = 1, 40 do locations[i] = points[1] end
            return {{uiMapId = 10, x = 10, y = 20, representative = points[1], isObject = true, locations = locations,
                outline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}}}
        end
        local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, 1) end)

        -- Each frame draws what fits in its 2 ms: a handful of icons, not a fixed batch nor all 41.
        for _ = 1, 3 do
            frameNumber = frameNumber + 1
            local before = #frames + #minimapFrames
            assert.is_true(coroutine.resume(thread))
            local drew = #frames + #minimapFrames - before
            assert.is_true(drew >= 1 and drew <= 5, "drew " .. drew .. " icons in one frame")
        end
        local drawn = #frames + #minimapFrames

        Polygon.Reset()
        frameNumber = frameNumber + 1
        assert.is_true(coroutine.resume(thread))
        assert.are.equal("dead", coroutine.status(thread))
        assert.are.equal(drawn, #frames + #minimapFrames)
    end)

    it("draws every marker in one frame while the slice has time", function()
        Geometry.Build = function(points)
            local clusters = {}
            for i = 1, 40 do
                clusters[i] = {uiMapId = 10, x = 10, y = 20, representative = points[1],
                    outline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}}
            end
            return clusters
        end
        local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, 1) end)

        assert.is_true(coroutine.resume(thread))

        assert.are.equal("dead", coroutine.status(thread))
        assert.are.same({40, 40}, {#frames, #minimapFrames})
    end)

    it("checks cancellation while collecting a large spawn list before building geometry", function()
        local spawns = {}
        for i = 1, 300 do spawns[i] = {10, 20} end
        objective.spawnList[123].Spawns[1] = spawns
        local now = 0
        _G.GetTimePreciseSec = function()
            now = now + 0.003 -- Every budget check finds this frame's slice spent.
            return now
        end
        local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, 1) end)
        assert.is_true(coroutine.resume(thread))
        Polygon.RemoveQuest(42)
        assert.is_true(coroutine.resume(thread))
        assert.spy(Geometry.Build).was.not_called()
        assert.are.equal(0, #frames)
    end)

    it("does not publish work after a mode reset during geometry generation", function()
        Geometry.Build = function()
            coroutine.yield()
            return {}
        end
        local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, 1) end)
        assert.is_true(coroutine.resume(thread))
        Polygon.Reset()
        Questie.db.profile.enableQuestiePolygons = false
        assert.is_true(coroutine.resume(thread))
        assert.are.equal(0, #frames)
        assert.is_nil(map.provider)
    end)

    it("preserves rare-only and single-location objectives as map markers", function()
        Geometry.Build = function(points)
            return {{uiMapId = 10, x = 10, y = 20, representative = points[1]}}
        end
        Update()
        assert.are.equal(1, #frames)
        Polygon.EnterMarker(frames[1])
        FlushRefresh()
        assert.spy(renderCache.Present).was.called_with(renderCache, 10, {}, 1000, 500, 10, 16)
    end)

    it("converts dungeon sentinel spawns to entrance locations instead of invalid hull points", function()
        objective.spawnList[123].Spawns[1] = {{-1, -1}}
        Update()
        local points = Geometry.Build.calls[1].vals[1]
        assert.are.equal(2, #points)
        assert.are.same({5, 6, 7, 8}, {points[1].x, points[1].y, points[2].x, points[2].y})
    end)

    it("shows hover geometry, keeps saved geometry on leave, and follows logical marker hiding", function()
        Update()
        Polygon.EnterMarker(frames[1])
        FlushRefresh()
        local shapes = renderCache.Present.calls[#renderCache.Present.calls].vals[3]
        assert.are.equal(1, #shapes)
        assert.are.same({0.2, 0.5, 1, 0.25}, shapes[1].color)
        assert.is_true(renderer.isHighlighted(shapes[1]))
        -- Under the still-hovered marker: show, hide without a preview, then show highlighted again.
        Polygon.ToggleMarker(frames[1])
        Polygon.ToggleMarker(frames[1])
        FlushRefresh()
        assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
        Polygon.ToggleMarker(frames[1])
        FlushRefresh()
        assert.is_true(renderer.isHighlighted(drawnShapes[1]))
        Polygon.LeaveMarker(frames[1])
        FlushRefresh()
        assert.are.equal(1, #renderCache.Present.calls[#renderCache.Present.calls].vals[3])
        assert.is_false(renderer.isHighlighted(drawnShapes[1]))
        frames[1].hidden = true
        Polygon.MarkerChanged(frames[1])
        FlushRefresh()
        assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
    end)

    it("offers the minimap only shown areas, under its minimap icons' hiding rules", function()
        Update()
        local marker = frames[1].polygonMarker
        -- Hovering a world-map marker previews on the world map only.
        Polygon.EnterMarker(frames[1])
        assert.are.same({}, minimapLayer.collect())
        Polygon.LeaveMarker(frames[1])
        -- Quest log and tracker previews reach the minimap, highlighted.
        previewListener(42, 1, true)
        local areas = minimapLayer.collect()
        assert.are.same({{key = marker, cluster = marker.cluster, color = objective.Color, alpha = 1}}, areas)
        assert.is_true(minimapLayer.isHighlighted(areas[1]))
        previewListener(42, 1, false)
        assert.are.same({}, minimapLayer.collect())

        minimapLayer.Invalidate:clear()
        Polygon.SetObjectiveAreaShown(42, 1, true)
        assert.spy(minimapLayer.Invalidate).was.called()
        areas = minimapLayer.collect()
        assert.are.same({{key = marker, cluster = marker.cluster, color = objective.Color, alpha = 1}}, areas)
        assert.is_false(minimapLayer.isHighlighted(areas[1]))
        -- The marker's fade, such as tracker focus, applies as on the world map.
        frames[1].faded, Questie.db.profile.iconFadeLevel = true, 0.4
        assert.are.equal(0.4, minimapLayer.collect()[1].alpha)
        Questie.db.profile.iconFadeLevel = 0
        assert.are.same({}, minimapLayer.collect())
        frames[1].faded = nil
        -- A world map hover's spotlight dims the marker there only.
        frames[1].texture.a = 0.5
        assert.are.equal(1, minimapLayer.collect()[1].alpha)
        frames[1].texture.a = 1

        -- A closed world map shows no markers, and queued ones load without notice. Its own
        -- hiding rules, such as the map icon switch, do not reach the minimap.
        map.shown, frames[1]._loaded, frames[1].policyHidden = false, nil, true
        assert.are.equal(1, #minimapLayer.collect())
        local icon = minimapFrames[1]
        icon.policyHidden = true
        assert.are.same({}, minimapLayer.collect())
        icon.policyHidden, icon.hidden = false, true
        assert.are.same({}, minimapLayer.collect())
        icon.hidden = false
        Polygon.MinimapMarkerRemoved(icon)
        assert.are.same({}, minimapLayer.collect())

        Polygon.Reset()
        assert.spy(minimapLayer.Clear).was.called(1)
    end)

    it("previews on the minimap while one of a marker's minimap icons is hovered, highlighting every cluster", function()
        objective.spawnList[123].Spawns[1] = {{10, 20}, {70, 80}}
        Geometry.Build = function(points)
            return {
                {uiMapId = 10, x = 10, y = 20, representative = points[1], outline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}},
                {uiMapId = 10, x = 70, y = 80, representative = points[2], outline = {{x = 70, y = 70}, {x = 80, y = 70}, {x = 70, y = 80}}},
            }
        end
        Update()
        local first, second = frames[1].polygonMarker, frames[2].polygonMarker
        local icon = first.minimapIcons[1].frame
        local function Highlights()
            local highlighted = {}
            for _, area in ipairs(minimapLayer.collect()) do
                highlighted[#highlighted + 1] = {area.key, minimapLayer.isHighlighted(area)}
            end
            return highlighted
        end

        iconListeners.HoverStart(icon)
        assert.are.same({{first, true}, {second, true}}, Highlights())
        -- The world map previews only for its own markers.
        FlushRefresh()
        assert.are.same({}, drawnShapes)
        -- The hover ends only for the data it started with.
        iconListeners.HoverEnd(icon, {})
        assert.are.equal(2, #minimapLayer.collect())
        iconListeners.HoverEnd(icon, icon.data)
        assert.are.same({}, minimapLayer.collect())

        -- A click hiding the areas under the hovered icon ends its preview until the next hover.
        Polygon.SetObjectiveAreaShown(42, 1, true)
        iconListeners.HoverStart(icon)
        iconListeners.Click(icon)
        assert.are.same({}, minimapLayer.collect())
        iconListeners.HoverEnd(icon, icon.data)
        iconListeners.HoverStart(icon)
        assert.are.equal(2, #minimapLayer.collect())

        -- Icons Questie unloads, alone or with their marker, take the hover with them.
        iconListeners.Unload(icon)
        assert.is_nil(first.entry.minimapHovered)
        iconListeners.HoverStart(second.minimapIcons[1].frame)
        iconListeners.Unload(frames[2])
        assert.is_nil(first.entry.minimapHovered)
    end)

    it("keeps drawing world-map areas when the minimap layer cannot be created", function()
        local originalError = Questie.Error
        local reported = spy.new(function() end)
        Questie.Error = reported
        QuestieLoader:ImportModule("PolygonMinimap").New = function() error("minimap setup failed") end
        Update()
        Polygon.SetObjectiveAreaShown(42, 1, true)
        FlushRefresh()
        Questie.Error = originalError
        assert.are.equal(1, #drawnShapes)
        assert.spy(reported).was.called(1)
    end)

    it("highlights every cluster of the hovered marker's objective while previewing it", function()
        local firstOutline = {{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}
        local secondOutline = {{x = 70, y = 70}, {x = 80, y = 70}, {x = 70, y = 80}}
        objective.spawnList[123].Spawns[1] = {{10, 20}, {70, 80}}
        Geometry.Build = function(points)
            return {
                {uiMapId = 10, x = 10, y = 20, representative = points[1], outline = firstOutline},
                {uiMapId = 10, x = 70, y = 80, representative = points[2], outline = secondOutline},
            }
        end
        Update()
        Polygon.EnterMarker(frames[1])
        FlushRefresh()
        local shapes = renderCache.Present.calls[#renderCache.Present.calls].vals[3]
        assert.are.equal(2, #shapes)
        assert.are.same(firstOutline, shapes[1].points)
        assert.is_true(renderer.isHighlighted(shapes[1]))
        assert.are.same(secondOutline, shapes[2].points)
        assert.is_true(renderer.isHighlighted(shapes[2]))
        Polygon.LeaveMarker(frames[1])

        Polygon.EnterMarker(frames[2])
        FlushRefresh()
        shapes = renderCache.Present.calls[#renderCache.Present.calls].vals[3]
        assert.is_true(renderer.isHighlighted(shapes[1]))
        assert.is_true(renderer.isHighlighted(shapes[2]))

        Polygon.ToggleMarker(frames[2])
        Polygon.LeaveMarker(frames[2])
        FlushRefresh()
        shapes = renderCache.Present.calls[#renderCache.Present.calls].vals[3]
        assert.are.equal(2, #shapes)
        assert.is_false(renderer.isHighlighted(shapes[1]))
        assert.is_false(renderer.isHighlighted(shapes[2]))
        -- Each cluster's map marker and minimap icon, drawn once.
        assert.spy(QuestieMap.DrawWorldIcon).was.called(4)
    end)

    it("checks live Questie visibility policy and marker fade alpha before drawing shown fills", function()
        Update()
        Polygon.ToggleMarker(frames[1])
        frames[1].texture.a = 0.4
        FlushRefresh()
        local shape = renderCache.Present.calls[#renderCache.Present.calls].vals[3][1]
        assert.are.equal(0.1, shape.color[4])
        assert.are_near(0.3, shape.borderAlpha, 0.000001)
        frames[1].policyHidden = true
        Polygon.Refresh()
        assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
    end)

    it("reuses cached geometry after changing maps but clears marker highlighting", function()
        Update()
        Polygon.ToggleMarker(frames[1])
        Polygon.EnterMarker(frames[1])
        FlushRefresh()
        assert.is_true(renderer.isHighlighted(drawnShapes[1]))
        map.mapId = 20
        frames[1].parent.shown = false -- HBD did not acquire this marker on the other map.
        map.provider:OnMapChanged()
        assert.is_nil(frames[1].polygonMarker.entry.hovered)
        FlushRefresh()
        assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
        map.mapId = 10
        frames[1].parent.shown = true
        map.provider:OnMapChanged()
        FlushRefresh()
        assert.are.equal(1, #renderCache.Present.calls[#renderCache.Present.calls].vals[3])
        assert.is_false(renderer.isHighlighted(drawnShapes[1]))
        assert.spy(Geometry.Build).was.called(1)
    end)

    describe("provider refresh coalescing", function()
        before_each(function()
            Update()
            Polygon.ToggleMarker(frames[1])
            Polygon.EnterMarker(frames[1])
            FlushRefresh()
        end)

        it("presents immediately and coalesces later notifications using the latest map and canvas", function()
            local presentCount = #renderCache.Present.calls
            Polygon.ScheduleRefresh() -- Marker OnShow can queue first, before providers run.
            map.provider:RefreshAllData()
            assert.spy(renderCache.Present).was.called(presentCount + 1)
            assert.spy(renderCache.Present).was.called_with(renderCache, 10, drawnShapes, 1000, 500, 10, 16)
            assert.is_true(renderer.isHighlighted(drawnShapes[1]))
            map.provider:OnShow()
            map.mapId = 20
            map.provider:OnMapChanged()
            assert.is_nil(frames[1].polygonMarker.entry.hovered)
            map.provider:OnCanvasSizeChanged()
            map.GetCanvas = function()
                return {GetWidth = function() return 800 end, GetHeight = function() return 400 end}
            end
            map.provider:OnCanvasSizeChanged()

            assert.are.equal(1, #timers)
            assert.spy(renderCache.Present).was.called(presentCount + 1)
            assert.spy(HBD.TranslateZoneCoordinates).was.not_called()
            FlushRefresh()

            assert.spy(renderCache.Present).was.called(presentCount + 2)
            assert.spy(renderCache.Present).was.called_with(renderCache, 20, drawnShapes, 800, 400, 10, 16)
            assert.are.equal(1, #drawnShapes)
            assert.is_false(renderer.isHighlighted(drawnShapes[1]))
            assert.spy(HBD.TranslateZoneCoordinates).was.called_with(HBD, 0.1, 0.1, 10, 20, true)
            assert.are.equal(0, #timers)
            assert.spy(Geometry.Build).was.called(1)

            map.provider:OnCanvasSizeChanged()
            assert.are.equal(1, #timers)
            FlushRefresh()
            assert.spy(renderCache.Present).was.called(presentCount + 3)
        end)

        it("hides immediately on hide and does not redraw when the pending callback runs", function()
            local presentCount, hideCount = #renderCache.Present.calls, #renderCache.Hide.calls
            map.provider:OnShow()
            map.shown = false
            map.provider:OnHide()

            assert.spy(renderCache.Hide).was.called(hideCount + 1)
            assert.is_nil(frames[1].polygonMarker.entry.hovered)
            assert.is_true(SavedVisibility(frames[1].polygonMarker.entry))
            FlushRefresh()
            assert.spy(renderCache.Present).was.called(presentCount)
            assert.spy(renderCache.Clear).was.not_called()
            assert.spy(renderCache.Release).was.not_called()
        end)

        it("hides immediately on removal and leaves pending provider work unable to redraw", function()
            local presentCount, hideCount = #renderCache.Present.calls, #renderCache.Hide.calls
            Polygon.ScheduleRefresh()
            assert.are.equal(1, #timers)
            map:RemoveDataProvider(map.provider)

            assert.spy(renderCache.Hide).was.called(hideCount + 1)
            FlushRefresh()
            Polygon.Refresh() -- A detached callback must only hide retained views.
            assert.spy(renderCache.Present).was.called(presentCount)
            assert.spy(renderCache.Clear).was.not_called()
            assert.spy(renderCache.Release).was.not_called()
        end)
    end)

    describe("polygon projection follows displayed markers", function()
        before_each(function()
            objective.spawnList[123].Spawns[1][1] = {20, 20}
            Geometry.Build = spy.new(function(points)
                local point = points[1]
                -- Keep the marker at this triangle's centroid, including replacement geometry.
                return {{uiMapId = point.uiMapId, x = point.x, y = point.y, representative = point,
                    outline = {{x = point.x - 10, y = point.y - 10}, {x = point.x + 10, y = point.y - 10},
                        {x = point.x, y = point.y + 20}}}}
            end)
        end)

        it("uses the original outline unchanged on its source map", function()
            Update()
            local outline = frames[1].polygonMarker.cluster.outline
            Polygon.ToggleMarker(frames[1])
            FlushRefresh()

            assert.are.equal(outline, drawnShapes[1].points)
            assert.spy(HBD.TranslateZoneCoordinates).was.not_called()
        end)

        it("projects a visible neighboring marker's outline without clamping or moving its source geometry", function()
            Update()
            local frame = frames[1]
            local outline = frame.polygonMarker.cluster.outline
            Polygon.ToggleMarker(frame)
            map.mapId = 20
            Polygon.EnterMarker(frame)
            frame.point = {"CENTER", frame.parent, "CENTER", 30, 0} -- Display nudging is not geographic input.
            local markerX, markerY = HBD:TranslateZoneCoordinates(frame.x / 100, frame.y / 100, frame.UiMapID, map.mapId, false)
            assert.are_near(0.05, markerX, 0.000001)
            assert.are_near(0.5, markerY, 0.000001) -- HBD can acquire this marker inside the destination map.
            Polygon.Refresh()

            local shape = renderCache.Present.calls[#renderCache.Present.calls].vals[3][1]
            assert.is_true(renderer.isHighlighted(shape))
            assert.are_near(-5, shape.points[1].x, 0.000001)
            assert.are_near(40, shape.points[1].y, 0.000001)
            assert.are_near(15, shape.points[2].x, 0.000001)
            assert.are_near(40, shape.points[2].y, 0.000001)
            assert.are_near(5, shape.points[3].x, 0.000001)
            assert.are_near(70, shape.points[3].y, 0.000001)
            assert.are.same({{x = 10, y = 10}, {x = 30, y = 10}, {x = 20, y = 40}}, outline)
            assert.are.same({20, 20, 10}, {frame.x, frame.y, frame.UiMapID})
            assert.spy(HBD.TranslateZoneCoordinates).was.called_with(HBD, 0.1, 0.1, 10, 20, true)
            assert.spy(Geometry.Build).was.called(1)
        end)

        it("reuses each destination projection across refreshes and navigation", function()
            Update()
            local mesh = {{1, 2, 3, 3}}
            frames[1].polygonMarker.cluster.mesh = mesh
            Polygon.ToggleMarker(frames[1])
            map.mapId = 20
            Polygon.Refresh()
            assert.are.equal(mesh, drawnShapes[1].mesh)
            local projected = drawnShapes[1].points
            Polygon.Refresh()
            Polygon.EnterMarker(frames[1])
            FlushRefresh()
            assert.are.equal(projected, drawnShapes[1].points)
            map.mapId = 10
            map.provider:OnMapChanged()
            FlushRefresh()
            assert.are.equal(mesh, drawnShapes[1].mesh)
            assert.are.equal(frames[1].polygonMarker.cluster.outline, drawnShapes[1].points)
            map.mapId = 20
            map.provider:OnMapChanged()
            FlushRefresh()

            assert.are.equal(projected, drawnShapes[1].points)
            assert.spy(HBD.TranslateZoneCoordinates).was.called(3)
            assert.spy(Geometry.Build).was.called(1)
        end)

        it("reprojects replacement geometry instead of retaining the old view cache", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            map.mapId = 20
            Polygon.Refresh()
            local originalProjection = drawnShapes[1].points
            ReplaceFirstSpawn({30, 40})
            Update()
            Polygon.Refresh()

            assert.is_nil(frames[1].data)
            assert.are_not.equal(originalProjection, drawnShapes[1].points)
            assert.spy(HBD.TranslateZoneCoordinates).was.called(6)
            assert.spy(Geometry.Build).was.called(2)
        end)

        local detailedMaps = {
            {name = "zone", mapType = Enum.UIMapType.Zone},
            {name = "dungeon", mapType = Enum.UIMapType.Dungeon},
            {name = "micro", mapType = Enum.UIMapType.Micro},
        }
        for _, case in ipairs(detailedMaps) do
            it("draws on a detailed " .. case.name .. " map when the owning marker is visible", function()
                HBD.mapData[20].mapType = case.mapType
                Update()
                Polygon.ToggleMarker(frames[1])
                map.mapId = 20
                Polygon.Refresh()
                assert.are.equal(1, #renderCache.Present.calls[#renderCache.Present.calls].vals[3])
            end)
        end

        local overviewMaps = {
            {name = "world", mapType = Enum.UIMapType.World},
            {name = "continent", mapType = Enum.UIMapType.Continent},
            {name = "cosmic", mapType = Enum.UIMapType.Cosmic},
            {name = "orphan", mapType = Enum.UIMapType.Orphan},
        }
        for _, case in ipairs(overviewMaps) do
            it("never draws on a " .. case.name .. " map even when the source marker is visible", function()
                Update()
                Polygon.ToggleMarker(frames[1])
                FlushRefresh()
                HBD.mapData[10].mapType = case.mapType
                Polygon.Refresh()
                assert.spy(renderCache.Hide).was.called()
                assert.is_true(SavedVisibility(frames[1].polygonMarker.entry))
                assert.spy(HBD.TranslateZoneCoordinates).was.not_called()
            end)
        end

        it("hides drawing when the displayed map has no known metadata", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            FlushRefresh()
            map.mapId = 999
            Polygon.Refresh()
            assert.spy(renderCache.Hide).was.called()
            assert.spy(HBD.TranslateZoneCoordinates).was.not_called()
        end)

        it("hides shown geometry when its native marker is hidden, without clearing its saved choice or projections", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            map.mapId = 20
            Polygon.Refresh()
            local projected = drawnShapes[1].points
            frames[1].notShown = true
            Polygon.Refresh()
            assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
            assert.is_true(SavedVisibility(frames[1].polygonMarker.entry))
            frames[1].notShown = false
            Polygon.Refresh()
            assert.are.equal(projected, drawnShapes[1].points)
            assert.spy(HBD.TranslateZoneCoordinates).was.called(3)
        end)

        it("does not draw when the marker's native parent is hidden", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            frames[1].parent.shown = false
            Polygon.Refresh()
            assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
        end)

        it("does not draw for a queued marker even if its frame has not yet been hidden", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            frames[1]._loaded = nil
            Polygon.Refresh()
            assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
        end)

        it("does not draw for a marker detached from the HBD layer", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            frames[1].parent = {shown = true} -- UIParent can be visible after the map pin is released.
            Polygon.Refresh()
            assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
        end)

        it("catches up when HBD shows a marker after the polygon provider has already refreshed", function()
            dofile("Modules/FramePool/QuestieFrame.lua")
            local handlers = QuestieLoader:ImportModule("QuestieFrame").private
            Update()
            local frame, wrapper = frames[1], frames[1].parent
            frame._loaded, frame.parent = nil, {shown = true}
            Polygon.ToggleMarker(frame)
            map.mapId = 20
            map.provider:OnMapChanged()
            FlushRefresh()
            assert.are.same({}, drawnShapes)
            assert.is_true(SavedVisibility(frame.polygonMarker.entry))

            frame.parent = wrapper
            handlers.BaseOnShow(frame) -- HBD shows the frame before ProcessQueue marks it loaded.
            frame._loaded = true
            FlushRefresh()
            assert.are.equal(1, #drawnShapes)
            assert.is_true(SavedVisibility(frame.polygonMarker.entry))
            assert.are.equal(0, #timers)

            frame.notShown = true
            frame.glowTexture = {Hide = function() end}
            handlers.BaseOnHide(frame)
            FlushRefresh()
            assert.are.same({}, drawnShapes)
            assert.is_true(SavedVisibility(frame.polygonMarker.entry))
            assert.are.equal(0, #timers)
        end)

        it("invalidates a destination cache when the source outline identity changes", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            map.mapId = 20
            Polygon.Refresh()
            frames[1].polygonMarker.cluster.outline = {{x = 30, y = 10}, {x = 40, y = 10}, {x = 30, y = 20}}
            Polygon.Refresh()
            assert.are_near(15, drawnShapes[1].points[1].x, 0.000001)
            assert.spy(HBD.TranslateZoneCoordinates).was.called(6)
            assert.spy(Geometry.Build).was.called(1)
        end)

        it("skips the entire outline when a vertex cannot be translated, then retries instead of caching a partial view", function()
            Update()
            Polygon.ToggleMarker(frames[1])
            map.mapId = 20
            HBD.TranslateZoneCoordinates = function(_, x, y)
                if x == 0.2 then return nil end
                return x, y
            end
            Polygon.Refresh()
            assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
            HBD.TranslateZoneCoordinates = spy.new(function(_, x, y) return x, y end)
            Polygon.Refresh()
            assert.are.equal(1, #renderCache.Present.calls[#renderCache.Present.calls].vals[3])
            assert.spy(HBD.TranslateZoneCoordinates).was.called(3)
        end)

        local invalidCoordinates = {
            {name = "nonnumeric", x = "restricted"},
            {name = "infinite", x = math.huge},
            {name = "NaN", x = 0 / 0},
        }
        for _, case in ipairs(invalidCoordinates) do
            it("does not draw a " .. case.name .. " projected coordinate", function()
                Update()
                Polygon.ToggleMarker(frames[1])
                map.mapId = 20
                HBD.TranslateZoneCoordinates = function() return case.x, 0.1 end
                Polygon.Refresh()
                assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
            end)
        end
    end)

    it("clears rendering and releases provider and markers on disable", function()
        Update()
        Polygon.Reset()
        FlushRefresh()
        assert.is_nil(map.provider)
        assert.is_nil(frames[1].data)
        assert.is_nil(minimapFrames[1].data)
        assert.spy(FramePool.UnloadFrame).was.called(2)
        assert.spy(renderCache.Clear).was.called()
        assert.spy(renderCache.Present).was.not_called()
    end)

    describe("render cleanup failures", function()
        local originalError

        before_each(function()
            originalError = Questie.Error
            Questie.Error = spy.new(function() end)
        end)

        after_each(function()
            -- Outer cleanup also calls Reset; do not leave injected failures active.
            renderCache.Clear = function() end
            renderCache.Release = function() end
            renderCache.Hide = function() end
            Questie.Error = originalError
        end)

        it("stops attaching routes and completes reset even when native view cleanup fails", function()
            local patrols = {}
            for zone = 2, 41 do patrols[zone] = {{{30, 40}, {40, 50}}} end
            objective.spawnList[123].Waypoints = patrols
            local thread = StartUpdate()
            Polygon.ToggleMarker(frames[1])
            FlushRefresh()
            local provider = map.provider
            local presentations = #renderCache.Present.calls
            local drawn = #frames
            Polygon.ScheduleRefresh()
            renderCache.Clear = function() error("clear failed") end
            renderCache.Release = function() error("release failed") end
            renderCache.Hide = function() error("hide failed") end

            assert.has_no.errors(function() Polygon.Reset() end)
            assert.is_true(coroutine.resume(thread))

            assert.spy(QuestieMap.DrawWaypoints).was.called(30)
            assert.are.equal(drawn, #frames)
            assert.is_nil(frames[1].data)
            assert.is_nil(frames[1].polygonMarker)
            assert.is_nil(map.provider)
            assert.is_nil(provider.owningMap)
            assert.spy(Questie.Error).was.called(3)
            FlushRefresh()
            assert.spy(renderCache.Present).was.called(presentations)
        end)

        it("drops removed marker ownership even if its retained view cannot be released yet", function()
            Update()
            local marker = frames[1].polygonMarker
            renderCache.Release = function() error("release failed") end

            assert.has_no.errors(function() Polygon.MarkerRemoved(frames[1]) end)

            assert.is_nil(frames[1].polygonMarker)
            assert.are.same({}, marker.entry.markers)
            assert.spy(Questie.Error).was.called(1)
        end)
    end)

    it("reuses renderer and provider pools after repeated mode resets", function()
        Update()
        local originalProvider = map.provider
        Polygon.ToggleMarker(frames[1])
        FlushRefresh()
        Polygon.Reset()
        assert.is_nil(map.provider)
        Polygon.Refresh() -- Detached provider callbacks are harmless.
        Update()
        assert.are.equal(originalProvider, map.provider)
        Polygon.Reset()
        Update()
        assert.are.equal(originalProvider, map.provider)
        assert.spy(QuestieLoader:ImportModule("PolygonRenderer").New).was.called(1)
        assert.spy(QuestieLoader:ImportModule("PolygonRenderCache").New).was.called_with(renderer)
        assert.spy(QuestieLoader:ImportModule("PolygonRenderCache").New).was.called(1)
    end)

    it("does not draw shown areas for markers temporarily hidden by tracker highlighting", function()
        Update()
        Polygon.ToggleMarker(frames[1])
        frames[1]._hidden_by_flash = true
        Polygon.Refresh()
        assert.are.same({}, renderCache.Present.calls[#renderCache.Present.calls].vals[3])
        frames[1]._hidden_by_flash = nil
        Polygon.Refresh()
        assert.are.equal(1, #renderCache.Present.calls[#renderCache.Present.calls].vals[3])
    end)

    it("waits for a yielding neighbor and keeps the chosen position on both maps through hover and progress", function()
        map.ScrollContainer = {GetSize = function() return 700, 465 end}
        map.GetGlobalPinScale = function() return 1 end
        QuestieMap.PlaceObjectiveMarker = spy.new(function(frame, twin, x, y)
            frame.x, frame.y = x, y
            twin.x, twin.y = x, y
        end)
        Geometry.Build = function(points)
            return {{uiMapId = 10, x = 10, y = 20, representative = points[1], outline = {}, alternate = {x = 16, y = 17}}}
        end
        Update()
        local first = objective
        objective = {Index = 2, Type = "monster", Color = {1, 0.3, 0.1}, spawnList = first.spawnList}
        Geometry.Build = function(points)
            coroutine.yield()
            return {{uiMapId = 10, x = 10, y = 21, representative = points[1]}}
        end
        local thread = StartUpdate()
        FlushRefresh()
        assert.is_nil(frames[1].polygonMarker.positionChosen)
        frameNumber = frameNumber + 1
        assert.is_true(coroutine.resume(thread))
        assert.are.equal("dead", coroutine.status(thread))
        FlushRefresh()
        Polygon.EnterMarker(frames[1])
        Polygon.LeaveMarker(frames[1])
        objective = first
        Geometry.Build = spy.new(function() error("progress should keep the existing geometry") end)
        objective.Collected = 3
        Update()
        FlushRefresh()
        assert.are.same({16, 17}, {frames[1].x, frames[1].y})
        assert.are.same({16, 17}, {minimapFrames[1].x, minimapFrames[1].y})
        assert.spy(QuestieMap.PlaceObjectiveMarker).was.called(1)
        assert.spy(Geometry.Build).was.not_called()
    end)

    describe("fixed horizontal marker stacks", function()
        local meat, ribs, meatObjective

        before_each(function()
            quest.Id = 317
            ActiveQuests.Reset()
            ActiveQuests.Add(317, quest)
            Update()
            meat, meatObjective = frames[1], objective
            objective = {Index = 1, Type = "item", Color = {1, 0.3, 0.1}, spawnList = meatObjective.spawnList}
            quest = {Id = 384, Color = {1, 1, 1}, Objectives = {objective}}
            ActiveQuests.Add(384, quest)
            Update()
            ribs = frames[2]
            FlushRefresh()
        end)

        it("separates coincident boar markers while preserving geometry and independent show/hide", function()
            assert.are_near(-5.6, meat.point[4], 0.000001)
            assert.are_near(5.6, ribs.point[4], 0.000001)
            assert.are.equal(0, meat.point[5])
            assert.are.equal(0, ribs.point[5])
            assert.are.same({10, 20, 10}, {meat.x, meat.y, meat.UiMapID})
            assert.are.same({{x = 10, y = 10}, {x = 20, y = 10}, {x = 10, y = 20}}, meat.polygonMarker.cluster.outline)
            Polygon.ToggleMarker(meat)
            Polygon.ToggleMarker(ribs)
            Polygon.ToggleMarker(meat)
            assert.is_nil(SavedVisibility(meat.polygonMarker.entry)) -- Back to automatic.
            assert.is_true(SavedVisibility(ribs.polygonMarker.entry))
            Polygon.EnterMarker(meat)
            Polygon.LeaveMarker(meat)
            FlushRefresh()
            assert.are_near(-5.6, meat.point[4], 0.000001)
            assert.are_near(5.6, ribs.point[4], 0.000001)
            assert.spy(_G.CreateFrame).was.not_called()
        end)

        it("keeps hidden, offscreen, transparent and tracker-hidden members' slots stable", function()
            ribs.hidden, ribs.notShown, ribs._hidden_by_flash, ribs.texture.a = true, true, true, 0
            Polygon.MarkerChanged(ribs)
            FlushRefresh()
            assert.are_near(-5.6, meat.point[4], 0.000001)
            assert.are_near(5.6, ribs.point[4], 0.000001)
            ribs.hidden, ribs.notShown, ribs._hidden_by_flash, ribs.texture.a = false, false, nil, 1
            Polygon.MarkerChanged(ribs)
            FlushRefresh()
            assert.are_near(-5.6, meat.point[4], 0.000001)
            assert.are_near(5.6, ribs.point[4], 0.000001)
        end)

        it("partitions original maps and excludes minimap frames rather than merging screen projections", function()
            ribs.UiMapID = 20
            Polygon.UpdateNudging()
            assert.are.equal(0, meat.point[4])
            assert.are.equal(0, ribs.point[4])
            ribs.UiMapID, ribs.miniMapIcon = 10, true
            Polygon.UpdateNudging()
            assert.are.equal(0, meat.point[4])
            assert.are.equal(0, ribs.point[4])
            assert.is_nil(ribs.worldMapOffsetX)
        end)

        it("restores the same slots on disable and re-enable without a polling callback", function()
            Questie.db.profile.enabled = false
            Polygon.UpdateNudging()
            assert.are.equal(0, meat.point[4])
            assert.are.equal(0, ribs.point[4])
            Questie.db.profile.enabled = true
            objective.Collected = 3
            Update()
            FlushRefresh()
            assert.are_near(-5.6, meat.point[4], 0.000001)
            assert.are_near(5.6, ribs.point[4], 0.000001)
            assert.spy(_G.CreateFrame).was.not_called()
            assert.spy(Geometry.Build).was.called(2)
        end)

        it("suspends on map hide, keeps slots on map changes, and cancels deferred work on reset", function()
            map.shown = false
            map.provider:OnHide()
            assert.are.equal(0, meat.point[4])
            assert.are.equal(0, ribs.point[4])
            map.shown = true
            map.provider:OnShow()
            assert.are_near(-5.6, meat.point[4], 0.000001)
            map.mapId = 20
            map.provider:OnMapChanged()
            assert.are_near(-5.6, meat.point[4], 0.000001)
            Polygon.ScheduleNudging()
            Polygon.Reset()
            FlushRefresh()
            assert.are.equal(0, meat.point[4])
            assert.are.equal(0, ribs.point[4])
            assert.is_nil(meat.polygonMarker)
            assert.is_nil(meat.worldMapOffsetX)
            assert.is_nil(ribs.worldMapOffsetX)
            assert.spy(_G.CreateFrame).was.not_called()
        end)

        it("keeps spacing proportional through HBD zoom and resize without regrouping", function()
            local nudging = QuestieLoader:ImportModule("PolygonNudging")
            local calculate = spy.on(nudging, "Calculate")
            meat.parent.effectiveScale, ribs.parent.effectiveScale = 1.2, 1.2
            meat.effectiveScale, ribs.effectiveScale = 1.2, 1.2
            local separation = ribs.point[4] * ribs.effectiveScale - meat.point[4] * meat.effectiveScale
            assert.are_near(13.44, separation, 0.000001)
            assert.are_near(19.2, meat.width * meat.effectiveScale, 0.000001)
            assert.are_near(0.7, separation / (meat.width * meat.effectiveScale), 0.000001)

            meat.width, meat.height, ribs.width, ribs.height = 48, 48, 48, 48 -- Tracker flash dimensions are not layout inputs.
            map.provider:OnCanvasSizeChanged()
            assert.are_near(-5.6, meat.point[4], 0.000001)
            assert.are_near(5.6, ribs.point[4], 0.000001)
            assert.are.equal(1, #timers) -- The layer handles scale changes. Only drawing is deferred.
            FlushRefresh()
            assert.are.equal(0, #timers)
            assert.are.same({10, 20, 10}, {meat.x, meat.y, meat.UiMapID})
            assert.spy(calculate).was.not_called()
            assert.spy(Geometry.Build).was.called(2)
        end)

        it("restores an icon and clears its offset before pooling, then recenters the survivor", function()
            Polygon.RemoveQuest(317)
            assert.are.equal(0, meat.point[4])
            assert.is_nil(meat.polygonMarker)
            assert.is_nil(meat.worldMapOffsetX)
            FlushRefresh()
            assert.are.equal(0, ribs.point[4])
        end)
    end)

    it("observes configured icon-size changes once and applies the new size on the next frame", function()
        local resizeHook
        _G.hooksecurefunc = spy.new(function(owner, name, callback)
            assert.are.equal(QuestieMap, owner)
            assert.are.equal("RescaleIcons", name)
            resizeHook = callback
        end)
        Update()
        local otherQuest = {Id = 384, Objectives = {}, Color = {1, 1, 1}}
        quest.Id = 317
        ActiveQuests.Reset()
        ActiveQuests.Add(317, quest)
        ActiveQuests.Add(384, otherQuest)
        Polygon.Reset()
        Update()
        quest = otherQuest
        Update()
        FlushRefresh()
        local meat, ribs = frames[2], frames[3]
        assert.are_near(-5.6, meat.point[4], 0.000001)
        -- The icon scale settings write the new value, then rescale.
        Questie.db.profile.globalScale = 1.5
        resizeHook()
        assert.are_near(-5.6, meat.point[4], 0.000001) -- Nudging waits for the next frame.
        FlushRefresh()
        assert.are_near(-8.4, meat.point[4], 0.000001)
        assert.are_near(8.4, ribs.point[4], 0.000001)
        assert.spy(_G.hooksecurefunc).was.called(1)
    end)

    describe("per-icon setting refresh", function()
        local engine, defaults, utils, originalOptions

        before_each(function()
            engine = QuestieLoader:ImportModule("QuestieOptionsEngine")
            defaults = QuestieLoader:ImportModule("QuestieOptionsDefaults")
            utils = QuestieLoader:ImportModule("QuestieOptionsUtils")
            originalOptions = {tabs = engine.tabs, Load = defaults.Load, DetermineTheme = utils.DetermineTheme,
                ExecuteTheme = utils.ExecuteTheme}
            engine.tabs = {}
            defaults.Load = function() return {profile = {}} end
            dofile("Localization/l10n.lua")
            dofile("Modules/Options/NativeOptions/NativeOptionsIcons.lua")
        end)

        after_each(function()
            engine.tabs = originalOptions.tabs
            defaults.Load = originalOptions.Load
            utils.DetermineTheme, utils.ExecuteTheme = originalOptions.DetermineTheme, originalOptions.ExecuteTheme
        end)

        it("applies a new loot scale from its setting on the next refresh, without refreshing cached geometry", function()
            Questie.db.profile.lootScale = 1
            objective.Type = "item"
            objective.spawnList[123].GetIconScale = function() return Questie.db.profile.lootScale end
            QuestieMap.RescaleIcons = spy.new(function() end)
            _G.hooksecurefunc = function(owner, name, callback)
                local original = owner[name]
                owner[name] = function(...)
                    original(...)
                    callback(...)
                end
            end
            quest.Id = 317
            ActiveQuests.Reset()
            ActiveQuests.Add(317, quest)
            Update()
            quest = {Id = 384, Color = {1, 1, 1}, Objectives = {objective}}
            ActiveQuests.Add(384, quest)
            Update()
            FlushRefresh()
            assert.are_near(-5.6, frames[1].point[4], 0.000001)
            assert.are_near(5.6, frames[2].point[4], 0.000001)

            local iconOptions = engine.tabs.icons:Initialize()
            iconOptions.items.icon_scales_group.items.lootScale.set(nil, 2)
            assert.are.equal(2, Questie.db.profile.lootScale)
            assert.are.equal(1, frames[1].data.IconScale) -- RescaleIcons/geometry cached the old setting.
            assert.are_near(-5.6, frames[1].point[4], 0.000001) -- Waiting for the scheduled refresh.
            FlushRefresh()

            assert.are_near(-11.2, frames[1].point[4], 0.000001)
            assert.are_near(11.2, frames[2].point[4], 0.000001)
            assert.spy(Geometry.Build).was.called(2)
            assert.are.equal(2, #frames)
        end)
    end)

    it("keeps party-only objective rendering out of the local polygon cache", function()
        objective.IsPartyObjective = true
        Update()
        assert.spy(Geometry.Build).was.not_called()
        assert.are.equal(0, #frames)
    end)
end)
