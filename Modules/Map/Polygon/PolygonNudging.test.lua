dofile("setupTests.lua")

describe("Polygon fixed horizontal stacks", function()
    local Nudging

    before_each(function()
        local pins = QuestieLoader:ImportModule("HBDPins")
        pins.worldmapPinTemplate = "Questie-WorldMapLayer"
        pins.SetWorldMapIconOffset = function(frame, offset)
            if frame.worldMapOffsetX == offset then return end
            frame.worldMapOffsetX = offset
            frame:SetPoint("CENTER", frame.parent, "TOPLEFT", offset or 0, 0)
        end
        dofile("Modules/Map/Polygon/PolygonNudging.lua")
        Nudging = QuestieLoader:ImportModule("PolygonNudging")
    end)

    describe("original map-coordinate grouping", function()
        it("gives two identical locations symmetric slots independent of input order", function()
            local meat = {key = "317:1", uiMapId = 1426, x = 50, y = 50, width = 16}
            local ribs = {key = "384:1", uiMapId = 1426, x = 50, y = 50, width = 16}
            local offsets = Nudging.Calculate({ribs, meat})

            assert.are_near(-5.6, offsets["317:1"], 0.000001)
            assert.are_near(5.6, offsets["384:1"], 0.000001)
            assert.are.same(offsets, Nudging.Calculate({meat, ribs}))
            assert.are.same({key = "317:1", uiMapId = 1426, x = 50, y = 50, width = 16}, meat)
        end)

        it("places three related objectives on one horizontal line", function()
            local offsets = Nudging.Calculate({
                {key = "c", uiMapId = 1426, x = 50, y = 50, width = 16},
                {key = "a", uiMapId = 1426, x = 50, y = 50, width = 16},
                {key = "b", uiMapId = 1426, x = 50, y = 50, width = 16},
            })
            assert.are_near(-11.2, offsets.a, 0.000001)
            assert.are.equal(0, offsets.b)
            assert.are_near(11.2, offsets.c, 0.000001)
        end)

        it("uses a tiny map-space radius without collecting nearby screen clutter", function()
            local offsets = Nudging.Calculate({
                {key = "a", uiMapId = 1426, x = 50, y = 50, width = 16},
                {key = "b", uiMapId = 1426, x = 50.006, y = 50.008, width = 16},
                {key = "nearby", uiMapId = 1426, x = 50.02, y = 50, width = 64},
            })
            assert.are_near(-5.6, offsets.a, 0.000001)
            assert.are_near(5.6, offsets.b, 0.000001)
            assert.are.equal(0, offsets.nearby)
        end)

        it("does not combine equal coordinates from different maps", function()
            assert.are.same({a = 0, b = 0}, Nudging.Calculate({
                {key = "a", uiMapId = 1426, x = 50, y = 50, width = 16},
                {key = "b", uiMapId = 1432, x = 50, y = 50, width = 16},
            }))
        end)

        it("does not grow a group through a chain of near locations", function()
            local offsets = Nudging.Calculate({
                {key = "c", uiMapId = 1426, x = 50.015, y = 50, width = 16},
                {key = "b", uiMapId = 1426, x = 50.0075, y = 50, width = 16},
                {key = "a", uiMapId = 1426, x = 50, y = 50, width = 16},
            })
            assert.are_near(-5.6, offsets.a, 0.000001)
            assert.are_near(5.6, offsets.b, 0.000001)
            assert.are.equal(0, offsets.c)
        end)

        it("uses configured widths for fractional and differently sized markers", function()
            local offsets = Nudging.Calculate({
                {key = "large", uiMapId = 1426, x = 50, y = 50, width = 24},
                {key = "small", uiMapId = 1426, x = 50, y = 50, width = 16},
            })
            assert.are_near(-8.4, offsets.large, 0.000001)
            assert.are_near(8.4, offsets.small, 0.000001)
        end)

        it("gives identical items one shared slot while every other member keeps its own", function()
            local offsets = Nudging.Calculate({
                {key = "d-area", uiMapId = 1426, x = 50, y = 50, width = 16},
                {key = "b-campfire", uiMapId = 1426, x = 50, y = 50, width = 16, share = "96608:object"},
                {key = "c-loot", uiMapId = 1426, x = 50, y = 50, width = 16, share = "96608:loot"},
                {key = "a-campfire", uiMapId = 1426, x = 50, y = 50, width = 16, share = "96608:object"},
            })
            -- Three slots, not four: the two campfires overlap exactly.
            assert.are_near(-11.2, offsets["a-campfire"], 0.000001)
            assert.are_near(-11.2, offsets["b-campfire"], 0.000001)
            assert.are.equal(0, offsets["c-loot"])
            assert.are_near(11.2, offsets["d-area"], 0.000001)

            -- Alone, identical items stay centered on their location.
            assert.are.same({a = 0, b = 0}, Nudging.Calculate({
                {key = "a", uiMapId = 1426, x = 50, y = 50, width = 16, share = "same"},
                {key = "b", uiMapId = 1426, x = 50, y = 50, width = 16, share = "same"},
            }))
        end)

        it("ignores invalid original coordinates without affecting valid members", function()
            assert.are.same({valid = 0}, Nudging.Calculate({
                {key = "infinite", uiMapId = 1426, x = math.huge, y = 50, width = 16},
                {key = "outside", uiMapId = 1426, x = 101, y = 50, width = 16},
                {key = "valid", uiMapId = 1426, x = 50, y = 50, width = 16},
            }))
        end)
    end)

    describe("stored display anchors", function()
        local layout, first, second

        local function Marker(id)
            local frame = {data = {ObjectiveIndex = 1, IconScale = 1}, UiMapID = 1426, x = 50, y = 50,
                effectiveScale = 1, anchors = 0, width = 16, height = 16}
            local parent = {pinTemplate = "Questie-WorldMapLayer", effectiveScale = 1,
                GetEffectiveScale = function(self) return self.effectiveScale end}
            frame.parent, frame.point = parent, {"CENTER", parent, "CENTER", 0, 0}
            frame.GetParent = function(self) return self.parent end
            frame.GetEffectiveScale = function(self) return self.effectiveScale end
            frame.GetPoint = function(self) return unpack(self.point) end
            frame.ClearAllPoints = function() end
            frame.SetPoint = function(self, ...)
                self.point = {...}
                self.anchors = self.anchors + 1
            end
            local marker = {frame = frame, entry = {quest = {Id = id}}}
            frame.polygonMarker = marker
            return marker
        end

        before_each(function()
            layout = Nudging.New()
            first, second = Marker(317), Marker(384)
        end)

        describe("choosing one position for both maps", function()
            local map, place

            before_each(function()
                map = {ScrollContainer = {GetSize = function() return 700, 465 end}, GetGlobalPinScale = function() return 1 end}
                place = spy.new(function(frame, twin, x, y)
                    frame.x, frame.y = x, y
                    if twin then twin.x, twin.y = x, y end
                end)
                layout = Nudging.New(place)
                first.frame.minimapTwin = {x = 38.84, y = 90.28}
                first.frame.x, first.frame.y = 38.84, 90.28
                second.frame.x, second.frame.y = 38.91, 88.87
                first.cluster = {x = first.frame.x, y = first.frame.y, outline = {}, alternate = {x = 32.74, y = 81.32}}
            end)

            it("keeps both icons on the chosen bend after the other marker leaves", function()
                layout:Update({first, second}, 0.6, map)
                assert.are.same({32.74, 81.32}, {first.frame.x, first.frame.y})
                assert.are.same({32.74, 81.32}, {first.cluster.x, first.cluster.y})
                assert.are.same({x = 32.74, y = 81.32}, first.frame.minimapTwin)
                assert.are.same({38.91, 88.87}, {second.frame.x, second.frame.y})
                layout:SetEnabled(false)
                layout:SetEnabled(true)
                map.ScrollContainer.GetSize = function() return 2000, 1000 end
                layout:Update({first}, 0.7, map)
                assert.are.same({32.74, 81.32}, {first.frame.x, first.frame.y})
                assert.spy(place).was.called(1)
            end)

            it("does not shift an established marker for a new neighbor", function()
                layout:Update({first}, 0.6, map)
                layout:Update({first, second}, 0.6, map)
                assert.spy(place).was.not_called()
                assert.are.same({38.84, 90.28}, {first.frame.x, first.frame.y})
            end)

            it("preserves the primary when the other bend is also occupied", function()
                local third = Marker(500)
                third.frame.x, third.frame.y = 32, 82
                layout:Update({first, second, third}, 0.6, map)
                assert.spy(place).was.not_called()
            end)

            it("gives a contested bend to one marker in stable order regardless of frame order", function()
                second.cluster = {outline = {}, alternate = first.cluster.alternate}
                layout:Update({second, first}, 0.6, map)
                assert.are.same({32.74, 81.32}, {first.frame.x, first.frame.y})
                assert.are.same({38.91, 88.87}, {second.frame.x, second.frame.y})
                assert.spy(place).was.called(1)
            end)

            it("moves only the area marker when its twin represents an actual object", function()
                first.cluster.isObject = true
                layout:Update({first, second}, 0.6, map)
                assert.are.same({32.74, 81.32}, {first.frame.x, first.frame.y})
                assert.are.same({x = 38.84, y = 90.28}, first.frame.minimapTwin)
            end)

            it("can settle before the world map opens but waits for a measurable viewport", function()
                layout:SetEnabled(false)
                map.ScrollContainer.GetSize = function() return 0, 0 end
                layout:Update({first}, 0.6, map)
                map.ScrollContainer.GetSize = function() return 700, 465 end
                layout:Update({second, first}, 0.6, map)
                assert.spy(place).was.called(1)
            end)
        end)

        it("never accumulates offsets or repeats grouping for identical input", function()
            local original = Nudging.Calculate
            Nudging.Calculate = spy.new(original)
            layout:Update({second, first}, 1)
            layout:Update({first, second}, 1)

            assert.are_near(-5.6, first.frame.point[4], 0.000001)
            assert.are_near(5.6, second.frame.point[4], 0.000001)
            assert.are.equal(0, first.frame.point[5])
            assert.are.equal(1, first.frame.anchors)
            assert.spy(Nudging.Calculate).was.called(1)
            assert.are.same({50, 50, 1426}, {first.frame.x, first.frame.y, first.frame.UiMapID})
            Nudging.Calculate = original
        end)

        it("overlaps a quest's identical markers without areas and stacks every other kind", function()
            -- The Great Outdoors: two objectives, each marking the same campfire.
            local function Objective(index, icon, area)
                local marker = Marker(96608)
                marker.frame.data.ObjectiveIndex, marker.frame.data.Icon = index, icon
                if area then marker.cluster = {outline = {}} end
                return marker
            end
            local sit, rest = Objective(1, "object"), Objective(2, "object")
            layout:Update({sit, rest}, 1)
            assert.are.same({0, 0}, {sit.frame.point[4], rest.frame.point[4]})

            -- A marker with an area needs its own slot to be hovered and clicked.
            sit.cluster = {outline = {}}
            layout:Update({sit, rest}, 1)
            assert.are_near(-5.6, sit.frame.point[4], 0.000001)
            assert.are_near(5.6, rest.frame.point[4], 0.000001)

            -- A different icon would be hidden under the other.
            sit.cluster = nil
            rest.frame.data.Icon = "loot"
            layout:Update({sit, rest}, 1)
            assert.are_near(-5.6, sit.frame.point[4], 0.000001)
            assert.are_near(5.6, rest.frame.point[4], 0.000001)
        end)

        it("keeps separation proportional to icon width through native zoom and UI scale changes without regrouping", function()
            local calculate = spy.on(Nudging, "Calculate")
            layout:Update({first, second}, 1)
            local separation = second.frame.point[4] * second.frame.effectiveScale - first.frame.point[4] * first.frame.effectiveScale
            assert.are_near(11.2, separation, 0.000001)
            assert.are_near(0.7, separation / (first.frame.width * first.frame.effectiveScale), 0.000001)

            -- HBD compensates canvas zoom, but its interpolated pin size still grows by 20%.
            first.frame.parent.effectiveScale, second.frame.parent.effectiveScale = 1.2, 1.2
            first.frame.effectiveScale, second.frame.effectiveScale = 1.2, 1.2
            separation = second.frame.point[4] * second.frame.effectiveScale - first.frame.point[4] * first.frame.effectiveScale
            assert.are_near(13.44, separation, 0.000001)
            assert.are_near(19.2, first.frame.width * first.frame.effectiveScale, 0.000001)
            assert.are_near(0.7, separation / (first.frame.width * first.frame.effectiveScale), 0.000001)

            local uiParentScale = 0.8
            first.frame.parent.effectiveScale, second.frame.parent.effectiveScale = 0.96, 0.96
            first.frame.effectiveScale, second.frame.effectiveScale = 0.96, 0.96
            layout:Reapply()
            separation = second.frame.point[4] * second.frame.effectiveScale - first.frame.point[4] * first.frame.effectiveScale
            assert.are_near(10.752, separation, 0.000001)
            assert.are_near(13.44, separation / uiParentScale, 0.000001)
            assert.are_near(0.7, separation / (first.frame.width * first.frame.effectiveScale), 0.000001)
            assert.spy(calculate).was.called(1)
        end)

        it("ignores tracker size animation while retaining the current icon scale", function()
            local calculate = spy.on(Nudging, "Calculate")
            first.frame.parent.effectiveScale, second.frame.parent.effectiveScale = 1.2, 1.2
            first.frame.effectiveScale, second.frame.effectiveScale = 1.2, 1.2
            layout:Update({first, second}, 1)
            first.frame.width, second.frame.width = 48, 48
            layout:Update({first, second}, 1)
            assert.are_near(-5.6, first.frame.point[4], 0.000001)
            assert.are_near(5.6, second.frame.point[4], 0.000001)
            assert.spy(calculate).was.called(1)
        end)

        it("keeps hidden members' slots instead of sliding the remaining icon", function()
            layout:Update({first, second}, 1)
            second.frame.hidden = true
            second.frame.texture = {a = 0}
            layout:Update({first, second}, 1)
            assert.are_near(-5.6, first.frame.point[4], 0.000001)
            assert.are_near(5.6, second.frame.point[4], 0.000001)
        end)

        it("updates configured size without relying on the native zoomed dimensions", function()
            layout:Update({first, second}, 1)
            layout:Update({first, second}, 1.5)
            assert.are_near(-8.4, first.frame.point[4], 0.000001)
            assert.are_near(8.4, second.frame.point[4], 0.000001)
            first.frame.data.IconScale = 2
            layout:Update({first, second}, 1.5)
            assert.are_near(-16.8, first.frame.point[4], 0.000001)
            assert.are_near(16.8, second.frame.point[4], 0.000001)
        end)

        it("reads current per-icon settings rather than the cached scale or animated dimensions", function()
            local configuredScale = 1
            first.frame.data.GetIconScale = function() return configuredScale end
            second.frame.data.GetIconScale = function() return configuredScale end
            layout:Update({first, second}, 1)
            assert.are_near(-5.6, first.frame.point[4], 0.000001)

            configuredScale = 2
            first.frame.width, second.frame.width = 48, 48
            layout:Update({first, second}, 1)

            assert.are_near(-11.2, first.frame.point[4], 0.000001)
            assert.are_near(11.2, second.frame.point[4], 0.000001)
            assert.are.equal(1, first.frame.data.IconScale)
        end)

        it("uses a valid cached scale when the current getter has no usable value", function()
            first.frame.data.GetIconScale = function() return 0 / 0 end
            first.frame.data.IconScale = 2
            second.frame.data.GetIconScale = function() return nil end
            layout:Update({first, second}, 1)

            assert.are_near(-11.2, first.frame.point[4], 0.000001)
            assert.are_near(11.2, second.frame.point[4], 0.000001)
        end)

        it("uses unit scale when neither current nor cached icon scales are positive finite numbers", function()
            first.frame.data.GetIconScale = function() return 0 end
            first.frame.data.IconScale = -1
            second.frame.data.GetIconScale = function() return math.huge end
            second.frame.data.IconScale = nil
            layout:Update({first, second}, 1)

            assert.are_near(-5.6, first.frame.point[4], 0.000001)
            assert.are_near(5.6, second.frame.point[4], 0.000001)
        end)

        it("clears its offset and recenters the surviving singleton after removal", function()
            layout:Update({first, second}, 1)
            layout:Remove(first.frame)
            assert.are.equal(0, first.frame.point[4])
            assert.is_nil(first.frame.worldMapOffsetX)
            first.frame.polygonMarker = nil
            layout:Update({second}, 1)
            assert.are.equal(0, second.frame.point[4])
            layout:Clear()
            assert.is_nil(second.frame.worldMapOffsetX)
            assert.are.same({}, layout.owned)
        end)

        it("suspends presentation on hide and restores the same slots on show", function()
            layout:Update({first, second}, 1)
            layout:SetEnabled(false)
            assert.are.equal(0, first.frame.point[4])
            layout:SetEnabled(true)
            assert.are_near(-5.6, first.frame.point[4], 0.000001)
        end)

        it("does not reanchor a recycled ordinary icon or erase a later offset", function()
            layout:Update({first, second}, 1)
            local replacement = 15
            first.frame.polygonMarker = nil
            first.frame.worldMapOffsetX = replacement
            first.frame.point = {"TOPLEFT", {}, "TOPLEFT", 55, 66}
            layout:Reapply()
            layout:Clear()
            assert.are.equal("TOPLEFT", first.frame.point[1])
            assert.are.equal(55, first.frame.point[4])
            assert.are.equal(replacement, first.frame.worldMapOffsetX)
        end)

        it("removes old ownership when original coordinates become invalid", function()
            layout:Update({first, second}, 1)
            first.frame.x = -1
            layout:Update({first, second}, 1)
            assert.are.equal(0, first.frame.point[4])
            assert.is_nil(first.frame.worldMapOffsetX)
            assert.are.equal(0, second.frame.point[4])
        end)
    end)
end)
