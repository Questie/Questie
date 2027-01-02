dofile("setupTests.lua")

describe("WaypointMap", function()
    ---@type WaypointMap
    local WaypointMap
    local WaypointHover
    local QuestieWaypoints
    local saved
    local driver, renderer, layers, WorldMapLayers
    local mapId, scale, focus, tooltipOwner, modifierDown
    local mouseUpHooks

    local function NewView()
        local view = {shown = false}
        function view:Show() self.shown = true end
        function view:Hide() self.shown = false end
        return view
    end

    local function Owner(data)
        return {
            data = data,
            IsVisible = function() return true end,
            ShowHoverTooltip = spy.new(function() end),
            scripts = {OnLeave = spy.new(function() end), OnClick = spy.new(function() end)},
            GetScript = function(self, name) return self.scripts[name] end,
        }
    end

    local function MouseUp(button)
        for _, hook in ipairs(mouseUpHooks) do hook(_G.WorldMapFrame.ScrollContainer, button) end
    end

    -- A horizontal patrol across map 1 at 50% height; maps are 1000x1000 yards on instance 0.
    -- Each path is its own route unless given one: copies of a patrol drawn by several icons share it.
    local function Path(uiMapId, route)
        local data = {}
        local path = {uiMapId = uiMapId or 1, instanceId = 0, points = {{x = 10, y = 50}, {x = 90, y = 50}},
            world = {{x = 100, y = 500}, {x = 900, y = 500}}, worldBounds = {100, 500, 900, 500},
            data = data, owner = Owner(data), color = {1, 0.72, 0, 0.5}, alpha = 1}
        path.route = route or tostring(path)
        QuestieWaypoints.paths[path] = true
        return path
    end

    local function Update()
        driver.scripts.OnUpdate()
    end

    -- What WorldMapLayers offers the paths layer: the cursor at normalized x, y on the 1000x500 canvas.
    local function Hover(x, y)
        return layers.paths.Hover({mapId = mapId, x = x * 1000, y = y * 500, width = 1000, height = 500, scale = scale})
    end

    before_each(function()
        saved = {WorldMapFrame = _G.WorldMapFrame, CreateFrame = _G.CreateFrame, GameTooltip = _G.GameTooltip,
            IsModifierKeyDown = _G.IsModifierKeyDown}
        mapId, scale, focus, tooltipOwner, modifierDown = 1, 1, nil, nil, false
        mouseUpHooks = {}
        _G.IsModifierKeyDown = function() return modifierDown end
        Questie.db.profile = {waypointWidth = 4}
        local canvas = {GetWidth = function() return 1000 end, GetHeight = function() return 500 end}
        local scrollContainer = {
            GetCanvasScale = function() return scale end,
            HookScript = function(_, name, hook)
                if name == "OnMouseUp" then mouseUpHooks[#mouseUpHooks + 1] = hook end
            end,
        }
        _G.WorldMapFrame = {GetMapID = function() return mapId end, GetCanvas = function() return canvas end,
            ScrollContainer = scrollContainer}
        _G.CreateFrame = function()
            driver = {scripts = {}}
            function driver:SetScript(name, script) self.scripts[name] = script end
            return driver
        end
        _G.GameTooltip = {GetOwner = function() return tooltipOwner end, Hide = spy.new(function() end)}
        QuestieLoader:ImportModule("QuestieCompat").GetMouseFocus = function() return focus end

        QuestieWaypoints = QuestieLoader:ImportModule("QuestieWaypoints")
        QuestieWaypoints.paths = {}
        QuestieWaypoints.WorldMapAlpha = function(path) return path.alpha end
        QuestieWaypoints.Color = function(path) return path.color end
        QuestieWaypoints.IsHighlighted = function(path) return path.highlighted or false end
        QuestieWaypoints.SetHighlighted = spy.new(function() end)

        layers = {}
        WorldMapLayers = QuestieLoader:ImportModule("WorldMapLayers")
        WorldMapLayers.AddLayer = function(name, layer) layers[name] = layer end
        WorldMapLayers.Invalidate = spy.new(function() end)
        WorldMapLayers.FrameLevels = function(name) if name == "paths" then return 2015, 2015 end end

        renderer = {
            Draw = spy.new(function(_, view) return view or NewView() end),
            Restyle = spy.new(function() end),
            Release = spy.new(function(_, view) view:Hide() end),
        }
        dofile("Modules/Libs/QuestieLib.lua")
        dofile("Modules/Map/Waypoints/WaypointRenderer.lua")
        QuestieLoader:ImportModule("WaypointRenderer").New = function() return renderer end

        dofile("Modules/Map/Waypoints/WaypointGeometry.lua")
        dofile("Modules/Map/Waypoints/WaypointHover.lua")
        WaypointHover = QuestieLoader:ImportModule("WaypointHover")
        dofile("Modules/Map/Waypoints/WaypointMap.lua")
        WaypointMap = QuestieLoader:ImportModule("WaypointMap")
        focus = _G.WorldMapFrame.ScrollContainer
    end)

    after_each(function()
        for name, value in pairs(saved) do _G[name] = value end
    end)

    describe("drawing", function()
        it("draws visible paths in canvas units on their own map only", function()
            Path()
            WaypointMap.Invalidate()
            Update()

            assert.spy(renderer.Draw).was.called(1)
            local runs, style = renderer.Draw.calls[1].vals[3], renderer.Draw.calls[1].vals[4]
            assert.are_same({{{x = 100, y = 250}, {x = 900, y = 250}}}, runs)
            assert.are.equal(4, style.thickness)
            assert.are.equal(2015, style.frameLevel)

            -- Any other map, a neighbouring zone or a continent alike.
            mapId = 2
            Update()
            assert.spy(renderer.Release).was.called(1)
        end)

        it("skips paths whose icons are hidden", function()
            Path().alpha = nil
            WaypointMap.Invalidate()
            Update()

            assert.spy(renderer.Draw).was.not_called()
        end)

        it("draws a route once however many icons own it, as its most visible copy", function()
            Path(1, "route").alpha = 0.3
            Path(1, "route")
            Path(1, "route").alpha = nil
            WaypointMap.Invalidate()
            Update()

            assert.spy(renderer.Draw).was.called(1)
            assert.are.equal(1, renderer.Draw.calls[1].vals[4].alpha)
        end)

        it("lets a hovered copy take its route over, and hand it back, without drawing it again", function()
            local shown = Path(1, "route")
            local hidden = Path(1, "route")
            hidden.alpha = 0.3
            WaypointMap.Invalidate()
            Update()

            hidden.highlighted, hidden.color = true, {0.93, 0.46, 0.13, 0.8}
            WaypointMap.Invalidate()
            Update()

            local style = renderer.Restyle.calls[#renderer.Restyle.calls].vals[3]
            assert.are_same({0.93, 0.46, 0.13, 0.8}, style.color)
            assert.are.equal(0.3, style.alpha)

            hidden.highlighted, hidden.color = nil, shown.color
            WaypointMap.Invalidate()
            Update()

            assert.spy(renderer.Draw).was.called(1)
            assert.are.equal(1, renderer.Restyle.calls[#renderer.Restyle.calls].vals[3].alpha)
        end)

        it("draws lines at the width setting, also after it changes", function()
            Path()
            WaypointMap.Invalidate()
            Update()
            assert.are.equal(4, renderer.Draw.calls[1].vals[4].thickness)

            Questie.db.profile.waypointWidth = 6
            WaypointMap.Invalidate()
            Update()

            assert.are.equal(6, renderer.Restyle.calls[1].vals[3].thickness)
        end)

        it("draws the hover area only with the debug setting, reaching one unit past the line", function()
            Path()
            WaypointMap.Invalidate()
            Update()
            assert.is_nil(renderer.Draw.calls[1].vals[4].hoverRadius)

            Questie.db.profile.waypointWidth, Questie.db.profile.waypointDebugHover = 6, true
            WaypointMap.Invalidate()
            Update()

            assert.are.equal(4, renderer.Restyle.calls[1].vals[3].hoverRadius)
        end)

        it("keeps lines the same width on screen once a zoom settles", function()
            Path()
            WaypointMap.Invalidate()
            Update()

            -- Mid-zoom, a small change lets the lines scale with the canvas.
            scale = 1.1
            Update()
            assert.spy(renderer.Restyle).was.not_called()

            -- The same scale on the next frame means the zoom settled.
            Update()
            assert.spy(renderer.Draw).was.called(1)
            assert.are.near(4 / 1.1, renderer.Restyle.calls[1].vals[3].thickness, 1e-9)
        end)

        it("redraws mid-zoom once lines drift far from their width", function()
            Path()
            WaypointMap.Invalidate()
            Update()

            scale = 2
            Update()

            assert.are.equal(2, renderer.Restyle.calls[1].vals[3].thickness)
        end)
    end)

    describe("hover", function()
        local path
        before_each(function()
            path = Path()
            WaypointMap.Invalidate()
            Update()
        end)

        it("opens the owner's tooltip near the line, and closes it on leaving", function()
            -- 2.5 canvas units below the line, inside the 3-unit hover reach.
            assert.is_true(Hover(0.5, 0.505))
            assert.spy(path.owner.ShowHoverTooltip).was.called_with(path.owner)

            tooltipOwner = path.owner
            assert.is_false(Hover(0.5, 0.6))
            assert.spy(path.owner.scripts.OnLeave).was.called_with(path.owner)
        end)

        it("hands the hover to the icon when the cursor moves onto it", function()
            Hover(0.5, 0.505)

            -- The icon covers the map, so the stack ends the paths' hover.
            tooltipOwner, focus = path.owner, path.owner
            layers.paths.Hover(nil)

            assert.spy(path.owner.scripts.OnLeave).was.not_called()
            assert.spy(QuestieWaypoints.SetHighlighted).was.not_called()
        end)

        it("lets the path's icon restore its tooltip changes before another icon's tooltip opens", function()
            Hover(0.5, 0.505)
            tooltipOwner = path.owner

            WaypointHover.End(path.owner)
            assert.spy(path.owner.scripts.OnLeave).was.not_called()

            WaypointHover.End(Owner({}))
            assert.spy(path.owner.scripts.OnLeave).was.called_with(path.owner)
        end)

        it("keeps the tooltip when moving to another patrol of the same NPC", function()
            local other = Path()
            other.data, other.owner = path.data, path.owner
            other.points = {{x = 10, y = 60}, {x = 90, y = 60}}
            WaypointMap.Invalidate()
            Update()

            Hover(0.5, 0.505)
            Hover(0.5, 0.605)

            assert.spy(path.owner.ShowHoverTooltip).was.called(1)
            assert.spy(path.owner.scripts.OnLeave).was.not_called()
        end)

        it("only highlights a path whose icon is not on this map", function()
            path.owner.IsVisible = function() return false end
            Hover(0.5, 0.505)

            assert.spy(path.owner.ShowHoverTooltip).was.not_called()
            assert.spy(QuestieWaypoints.SetHighlighted).was.called_with(path.data, true, "path")

            layers.paths.Hover(nil)
            assert.spy(QuestieWaypoints.SetHighlighted).was.called_with(path.data, false, "path")
        end)

        it("asks the stack to look again after drawing anew", function()
            assert.spy(WorldMapLayers.Invalidate).was.called_with("paths")
            local calls = #WorldMapLayers.Invalidate.calls

            -- Nothing changed: no new look.
            Update()
            assert.are.equal(calls, #WorldMapLayers.Invalidate.calls)

            Path()
            WaypointMap.Invalidate()
            Update()
            assert.are.equal(calls + 1, #WorldMapLayers.Invalidate.calls)
        end)

        it("hovers nothing until its paths are drawn for the cursor's map", function()
            -- The map switched, but the driver has not drawn for it yet.
            mapId = 2
            assert.is_false(Hover(0.5, 0.505))
            assert.spy(path.owner.ShowHoverTooltip).was.not_called()
        end)

        it("keeps its reach on screen while zooming", function()
            -- At twice the zoom the 3-unit reach is 1.5 canvas units: 2.5 units below the line misses.
            scale = 2
            assert.is_false(Hover(0.5, 0.505))
            assert.is_true(Hover(0.5, 0.502))
        end)

        it("hands a Shift-click on a hovered path to its icon, which hides it", function()
            Hover(0.5, 0.505)

            modifierDown = true
            MouseUp("LeftButton")

            assert.spy(path.owner.scripts.OnClick).was.called_with(path.owner, "LeftButton")
        end)

        it("leaves plain clicks and clicks beside the paths to the map", function()
            Hover(0.5, 0.505)
            MouseUp("LeftButton")

            modifierDown, tooltipOwner = true, path.owner
            Hover(0.5, 0.6)
            MouseUp("LeftButton")

            assert.spy(path.owner.scripts.OnClick).was.not_called()
        end)
    end)
end)
