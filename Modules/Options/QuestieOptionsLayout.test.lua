dofile("setupTests.lua")

local FakeUI = dofile("cli/testData/options/FakeUI.lua")

describe("QuestieOptionsLayout", function()
    ---@type QuestieOptionsLayout
    local QuestieOptionsLayout
    local ui, parent
    local created

    local MAX_WIDTH = 585
    local ROOT_INDENT = 20
    local HALF_WIDTH = 287.5 -- Half of MAX_WIDTH, leaving room for half of the gap between neighbors

    ---@return QuestieOptionsArea
    local function Create(items, level)
        created = {}
        return QuestieOptionsLayout.Build(parent, items, MAX_WIDTH, level or 1, function(control)
            created[control.itemData.title] = control
        end)
    end

    local function Build(items, level, searchQuery, forceInclude)
        return QuestieOptionsLayout.Place(Create(items, level), searchQuery, forceInclude)
    end

    ---@return number x
    ---@return number y
    local function PositionOf(control)
        local point = control.points[#control.points]
        return point[4], point[5]
    end

    before_each(function()
        ui = FakeUI.Install()
        parent = CreateFrame("Frame", nil, UIParent)

        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Localization/l10n.lua")
        dofile("Modules/Options/QuestieOptionsUtils.lua")
        dofile("Modules/Options/QuestieOptionsControls.lua")
        dofile("Modules/Libs/utf8.lua")
        dofile("Modules/Options/QuestieOptionsLayout.lua")
        QuestieOptionsLayout = QuestieLoader:ImportModule("QuestieOptionsLayout")
    end)

    after_each(function()
        ui.Restore()
    end)

    it("should place controls in their order, not the order of the table", function()
        local items = {}
        for order = 1, 20 do
            local key = "item" .. order
            items[key] = {type = "spacer", title = key, order = order, width = "full"}
        end

        Build(items)

        for order = 1, 20 do
            -- Spacer height of 16 plus the gap of 10
            assert.are.equal(-26 * (order - 1), select(2, PositionOf(created["item" .. order])))
        end
    end)

    it("should fill a row before wrapping to the next", function()
        Build({
            left = {type = "spacer", title = "left", order = 1, width = "half"},
            right = {type = "spacer", title = "right", order = 2, width = "half"},
            next = {type = "spacer", title = "next", order = 3, width = "half"},
        })

        assert.are.equal(ROOT_INDENT, (PositionOf(created.left)))
        assert.are.equal(ROOT_INDENT + HALF_WIDTH + 10, (PositionOf(created.right)))

        local nextX, nextY = PositionOf(created.next)
        assert.are.equal(ROOT_INDENT, nextX)
        assert.are.equal(-26, nextY)
    end)

    it("should fit three controls of a third on one row", function()
        Build({
            a = {type = "spacer", title = "a", order = 1, width = "third"},
            b = {type = "spacer", title = "b", order = 2, width = "third"},
            c = {type = "spacer", title = "c", order = 3, width = "third"},
        })

        assert.are.equal(0, select(2, PositionOf(created.c)))
    end)

    it("should fit four controls of a quarter on one row", function()
        Build({
            a = {type = "spacer", title = "a", order = 1, width = "quarter"},
            b = {type = "spacer", title = "b", order = 2, width = "quarter"},
            c = {type = "spacer", title = "c", order = 3, width = "quarter"},
            d = {type = "spacer", title = "d", order = 4, width = "quarter"},
        })

        assert.are.equal(0, select(2, PositionOf(created.d)))
    end)

    it("should start a new row for a control asking for one", function()
        Build({
            left = {type = "spacer", title = "left", order = 1, width = "quarter"},
            next = {type = "spacer", title = "next", order = 2, width = "quarter", newline = true},
        })

        local nextX, nextY = PositionOf(created.next)
        assert.are.equal(ROOT_INDENT, nextX)
        assert.are.equal(-26, nextY)
    end)

    it("should give dividers a row of their own", function()
        Build({
            left = {type = "spacer", title = "left", order = 1, width = "half"},
            divider = {type = "divider", title = "divider", order = 2},
            below = {type = "spacer", title = "below", order = 3, width = "half"},
        })

        assert.are.equal(-26, select(2, PositionOf(created.divider)))
        assert.are.equal(-51, select(2, PositionOf(created.below))) -- Divider height of 15 plus the gap of 10
    end)

    it("should center controls shorter than the tallest of their row", function()
        Build({
            short = {type = "checkbox", title = "short", order = 1, width = "half"},
            tall = {type = "slider", title = "tall", order = 2, width = "half", min = 0, max = 1},
            next = {type = "spacer", title = "next", order = 3, width = "full"},
        })

        assert.are.equal(-9, select(2, PositionOf(created.short))) -- Half of the difference between 30 and 48
        assert.are.equal(0, select(2, PositionOf(created.tall)))
        assert.are.equal(-58, select(2, PositionOf(created.next)))
    end)

    it("should also center the controls of the last row", function()
        Build({
            short = {type = "checkbox", title = "short", order = 1, width = "half"},
            tall = {type = "slider", title = "tall", order = 2, width = "half", min = 0, max = 1},
        })

        assert.are.equal(-9, select(2, PositionOf(created.short)))
    end)

    it("should not move a finished row when later rows are aligned", function()
        Build({
            firstShort = {type = "checkbox", title = "firstShort", order = 1, width = "half"},
            firstTall = {type = "slider", title = "firstTall", order = 2, width = "half", min = 0, max = 1},
            secondShort = {type = "checkbox", title = "secondShort", order = 3, width = "half"},
            secondTall = {type = "slider", title = "secondTall", order = 4, width = "half", min = 0, max = 1},
        })

        assert.are.equal(-9, select(2, PositionOf(created.firstShort)))
        assert.are.equal(-67, select(2, PositionOf(created.secondShort))) -- The first row of 48, the gap of 10, then centered
    end)

    it("should skip invisible items without leaving a gap, and without even needing a valid type", function()
        Build({
            hidden = {type = "not a real type", title = "hidden", order = 1, visible = false},
            shown = {type = "spacer", title = "shown", order = 2, visible = true, width = "full"},
        })

        assert.is_nil(created.hidden)
        assert.are.equal(0, select(2, PositionOf(created.shown)))
    end)

    it("should only place options matching every search keyword", function()
        Build({
            tracker = {type = "spacer", title = "Tracker visibility", description = "Show quest objectives", order = 1, width = "full"},
            map = {type = "spacer", title = "Map icons", description = "Show quest markers", order = 2, width = "full"},
            sound = {type = "spacer", title = "Sound", description = "Play effects", order = 3, width = "full"},
        }, 1, "quest markers")

        assert.is_false(created["Tracker visibility"]:IsShown())
        assert.is_true(created["Map icons"]:IsShown())
        assert.is_false(created.Sound:IsShown())
        assert.are.equal(0, select(2, PositionOf(created["Map icons"]))) -- Hidden options leave no gap
    end)

    it("should match translated UTF-8 text case-insensitively", function()
        Build({
            russian = {type = "spacer", title = "Общее", order = 1, width = "full"},
            accented = {type = "spacer", title = "SÄUME", order = 2, width = "full"},
        }, 1, "общее")

        assert.is_true(created["Общее"]:IsShown())
        assert.is_false(created["SÄUME"]:IsShown())
    end)

    it("should tell options with the same title apart by their tooltips", function()
        Build({
            first = {type = "spacer", title = "Color", tooltip = "Color of the tracker", order = 1, width = "full"},
            group = {
                type = "container", title = "group", order = 2,
                items = {second = {type = "text", title = "Color", tooltip = "Color of the map", order = 1, width = "full"}},
            },
        }, 1, "tracker")

        assert.is_false(created.group:IsShown())
        -- Both share a title, so "created" only holds the one that was created last
        assert.are.equal("text", created.Color.itemData.type)
        assert.is_false(created.Color:IsVisible())
        local shown = ui.FindAll(parent, function(frame) return frame.itemData ~= nil and frame:IsVisible() end)
        assert.are.equal(1, #shown)
        assert.are.equal("Color of the tracker", shown[1].itemData.tooltip)
    end)

    it("should not find options that aren't shown on this client", function()
        local items = {hidden = {type = "spacer", title = "Map icons", order = 1, visible = false, width = "full"}}
        assert.is_false(QuestieOptionsLayout.MatchesSearch({title = "Other", items = items}, "map"))

        items.hidden.visible = true
        assert.is_true(QuestieOptionsLayout.MatchesSearch({title = "Other", items = items}, "map"))

        local container = {type = "container", title = "Group", order = 1, visible = false, items = items}
        assert.is_false(QuestieOptionsLayout.MatchesSearch({title = "Other", items = {group = container}}, "map"))
    end)

    it("should find buttons by what is on them", function()
        local button = {type = "button", title = "", btnLabel = "Reset settings", order = 1}

        assert.is_true(QuestieOptionsLayout.MatchesSearch(button, "reset"))
    end)

    it("should search for the text as it is typed, whatever is in it", function()
        local item = {type = "spacer", title = "Icons (all)", order = 1}

        assert.is_true(QuestieOptionsLayout.MatchesSearch(item, "(all"))
        assert.is_false(QuestieOptionsLayout.MatchesSearch(item, "i.ons"))
    end)

    it("should keep a matching container and its matching child", function()
        Build({
            tracker = {
                type = "container", title = "Tracker", order = 1,
                items = {
                    matching = {type = "spacer", title = "Quest levels", order = 1, width = "full"},
                    unrelated = {type = "spacer", title = "Map icons", order = 2, width = "full"},
                },
            },
        }, 1, "quest levels")

        assert.is_true(created.Tracker:IsShown())
        assert.is_true(created["Quest levels"]:IsShown())
        assert.is_false(created["Map icons"]:IsShown())
    end)

    it("should include all children when a container title matches", function()
        Build({
            tracker = {
                type = "container", title = "Tracker", order = 1,
                items = {
                    first = {type = "spacer", title = "Quest levels", order = 1, width = "full"},
                    second = {type = "spacer", title = "Map icons", order = 2, width = "full"},
                },
            },
        }, 1, "tracker")

        assert.is_true(created.Tracker:IsShown())
        assert.is_true(created["Quest levels"]:IsShown())
        assert.is_true(created["Map icons"]:IsShown())
    end)

    describe("placing again", function()
        it("should move the same controls up for a search and back when it is cleared", function()
            local area = Create({
                first = {type = "spacer", title = "first", order = 1, width = "full"},
                second = {type = "spacer", title = "second", order = 2, width = "full"},
                third = {type = "spacer", title = "third", order = 3, width = "full"},
            })
            QuestieOptionsLayout.Place(area)
            local createdSoFar = #ui.frames

            local searchHeight, searchCount = QuestieOptionsLayout.Place(area, "third")

            assert.are.equal(0, select(2, PositionOf(created.third)))
            assert.are.equal(1, searchCount)
            assert.are.equal(26, searchHeight) -- A full row of 16 and its gap of 10

            local height, count = QuestieOptionsLayout.Place(area)

            assert.are.equal(-52, select(2, PositionOf(created.third)))
            assert.is_true(created.first:IsShown())
            assert.are.equal(3, count)
            assert.are.equal(78, height)
            assert.are.equal(createdSoFar, #ui.frames)
        end)

        -- Aligning a row reads a control's position back, which must not be the one from an earlier search
        it("should align rows by their current neighbors", function()
            local area = Create({
                left = {type = "spacer", title = "left", order = 1, width = "half"},
                short = {type = "checkbox", title = "short option", order = 2, width = "half"},
                tall = {type = "slider", title = "tall option", order = 3, width = "half", min = 0, max = 1},
            })
            QuestieOptionsLayout.Place(area)
            assert.are.equal(ROOT_INDENT + HALF_WIDTH + 10, (PositionOf(created["short option"])))

            QuestieOptionsLayout.Place(area, "option")

            -- Next to the slider now, so it is first in its row and centered to the slider's 48
            local shortX, shortY = PositionOf(created["short option"])
            assert.are.equal(ROOT_INDENT, shortX)
            assert.are.equal(-9, shortY)

            QuestieOptionsLayout.Place(area, "short")

            assert.are.equal(0, select(2, PositionOf(created["short option"])))
        end)

        it("should shrink a container to its matching children and grow it back", function()
            local area = Create({
                group = {
                    type = "container", title = "group", order = 1,
                    items = {
                        matching = {type = "spacer", title = "matching", order = 1, width = "full"},
                        other = {type = "spacer", title = "other", order = 2, width = "full"},
                    },
                },
                below = {type = "spacer", title = "matching below", order = 2, width = "full"},
            })
            QuestieOptionsLayout.Place(area)
            assert.are.equal(72, created.group:GetHeight())
            assert.are.equal(-106, select(2, PositionOf(created["matching below"])))

            QuestieOptionsLayout.Place(area, "matching")

            assert.are.equal(46, created.group:GetHeight())
            assert.are.equal(-80, select(2, PositionOf(created["matching below"])))

            QuestieOptionsLayout.Place(area)

            assert.are.equal(72, created.group:GetHeight())
            assert.are.equal(-106, select(2, PositionOf(created["matching below"])))
        end)

        -- A part that isn't inside of its control would stay behind on top of the options that do match
        it("should hide everything a control consists of, for every type", function()
            local items = {}
            for order, controlType in ipairs({
                "checkbox", "radioButton", "slider", "dropdown", "fontDropdown", "divider", "container", "text", "button",
                "soundButton", "colorPicker", "textbox", "spacer",
            }) do
                items[controlType] = {
                    type = controlType, title = controlType, description = "Description", order = order, width = "full", btnLabel = "Press",
                    min = 0, max = 1, options = {a = "A"}, fonts = {Font = "font.ttf"}, items = {}, hasOpacity = true,
                    get = function() return 1, 1, 1, 1 end,
                }
            end
            local area = Create(items)
            QuestieOptionsLayout.Place(area)
            for controlType in pairs(items) do
                assert.is_true(created[controlType]:IsVisible(), controlType)
            end

            local _, visibleCount = QuestieOptionsLayout.Place(area, "no such option")

            assert.are.equal(0, visibleCount)
            assert.are_same({}, ui.FindAll(parent, function(frame) return frame ~= parent and frame:IsVisible() end))
        end)
    end)

    it("should report the height used by everything it placed", function()
        local height = Build({
            first = {type = "spacer", title = "first", order = 1, width = "full"},
            second = {type = "spacer", title = "second", order = 2, width = "half"},
        })

        -- A full row of 16 and its gap of 10, then a row of 16
        assert.are.equal(42, height)
    end)

    describe("containers", function()
        local function BuildContainer()
            return Build({
                group = {
                    type = "container",
                    title = "group",
                    order = 1,
                    items = {
                        inner = {type = "spacer", title = "inner", order = 1, width = "full"},
                    },
                },
                below = {type = "spacer", title = "below", order = 2, width = "full"},
            })
        end

        it("should report nested controls too", function()
            BuildContainer()

            assert.is_not_nil(created.group)
            assert.is_not_nil(created.inner)
        end)

        it("should place its children inside of it without another indent", function()
            BuildContainer()

            assert.are.equal(created.group.contentArea, created.inner.parent)
            local innerX, innerY = PositionOf(created.inner)
            assert.are.equal(0, innerX)
            assert.are.equal(-10, innerY) -- Room for the container's art
        end)

        it("should grow around its children and leave room for its title", function()
            BuildContainer()

            -- The inner row ends at -36, plus the gap of 10
            assert.are.equal(46, created.group:GetHeight())
            assert.are.equal(-24, select(2, PositionOf(created.group)))
            assert.are.equal(-80, select(2, PositionOf(created.below)))
        end)

        it("should place two containers of half width side by side, at the top of their row, and end them together", function()
            Build({
                left = {
                    type = "container", title = "left", order = 1, width = "half",
                    items = {leftInner = {type = "spacer", title = "leftInner", order = 1, width = "full"}},
                },
                right = {
                    type = "container", title = "right", order = 2, width = "half",
                    items = {
                        first = {type = "spacer", title = "first", order = 1, width = "full"},
                        second = {type = "spacer", title = "second", order = 2, width = "full"},
                    },
                },
                below = {type = "spacer", title = "below", order = 3, width = "full"},
            })

            assert.are.same({ROOT_INDENT, -24}, {PositionOf(created.left)})
            assert.are.same({ROOT_INDENT + HALF_WIDTH + 10, -24}, {PositionOf(created.right)})
            -- Two rows of 16 with their gaps and the art's 10, which the container with one row stretches to as well
            assert.are.equal(72, created.left:GetHeight())
            assert.are.equal(72, created.right:GetHeight())
            -- The title, the taller container and the gap
            assert.are.equal(-106, select(2, PositionOf(created.below)))
            -- Children fill their container, not the canvas, and keep 10 off its border on either side
            assert.are.equal(HALF_WIDTH - 2 * 10, created.leftInner:GetWidth())
            assert.are.equal(10, (PositionOf(created.leftInner)))
        end)

        it("should indent children of a canvas, but not of a nested level", function()
            Build({inner = {type = "spacer", title = "inner", order = 1, width = "full"}}, 2)

            assert.are.equal(0, (PositionOf(created.inner)))
        end)
    end)

    describe("controls shown by another setting", function()
        local isShown, area

        before_each(function()
            isShown = false
            area = Create({
                first = {type = "spacer", title = "first", order = 1, width = "full"},
                depending = {type = "spacer", title = "depending", order = 2, width = "full", shown = function() return isShown end},
                last = {type = "spacer", title = "last", order = 3, width = "full"},
            })
        end)

        it("should leave out a control while it is not shown, and place it once it is", function()
            local _, hiddenCount = QuestieOptionsLayout.Place(area)

            assert.is_false(created.depending:IsShown())
            assert.are.equal(2, hiddenCount)
            assert.are.equal(-26, select(2, PositionOf(created.last)))

            isShown = true
            local _, shownCount = QuestieOptionsLayout.Place(area)

            assert.is_true(created.depending:IsShown())
            assert.are.equal(3, shownCount)
            assert.are.equal(-52, select(2, PositionOf(created.last)))
        end)

        it("should not find a control that is not shown", function()
            local _, count = QuestieOptionsLayout.Place(area, "depending")

            assert.are.equal(0, count)
        end)

        it("should report a different shown state once a control is shown or hidden", function()
            local hiddenState = QuestieOptionsLayout.GetShownState(area)

            isShown = true

            assert.are_not.equal(hiddenState, QuestieOptionsLayout.GetShownState(area))
        end)

        -- Real tabs nest the depending control in containers, like the tracker's sort panes
        it("should report a changed shown state for a control inside of containers", function()
            local nested = Create({
                outer = {
                    type = "container", title = "outer", order = 1,
                    items = {
                        inner = {
                            type = "container", title = "inner", order = 1, width = "half",
                            items = {
                                deep = {type = "spacer", title = "deep", order = 1, width = "full", shown = function() return isShown end},
                            },
                        },
                    },
                },
            })
            QuestieOptionsLayout.Place(nested)
            local hiddenState = QuestieOptionsLayout.GetShownState(nested)
            assert.is_false(created.deep:IsShown())

            isShown = true
            QuestieOptionsLayout.Place(nested)

            assert.are_not.equal(hiddenState, QuestieOptionsLayout.GetShownState(nested))
            assert.is_true(created.deep:IsShown())
        end)

        it("should report no shown state when no control has a condition", function()
            assert.are.equal("", QuestieOptionsLayout.GetShownState(Create({
                only = {type = "spacer", title = "only", order = 1, width = "full"},
            })))
        end)
    end)

    describe("normalizing items", function()
        -- A field missing from the normalized item would silently do nothing on every control using it.
        it("should hand every field the controls read over to them", function()
            local function NoOp() end
            local raw = {
                type = "spacer", title = "Title", description = "Description", tooltip = "Tooltip", order = 3, get = NoOp, set = NoOp,
                value = "value", width = 0.25, newline = true, enabled = NoOp, min = 1, max = 2, step = 0.5, showValue = false,
                isPercent = true, minLabel = "Low", maxLabel = "High", options = {a = "A"}, sortOrder = {"a"}, titleAlign = "RIGHT",
                titleSize = 12, titleFormat = NoOp, descriptionAlign = "CENTER", descriptionSize = 11, func = NoOp, align = "CENTER",
                btnLabel = "Press", fonts = {Font = "font.ttf"}, hasOpacity = true, textBoxCharLimit = 50,
            }
            local control

            QuestieOptionsLayout.Build(parent, {item = raw}, MAX_WIDTH, 1, function(created_) control = created_ end)

            for field, value in pairs(raw) do
                assert.are_same(value, control.itemData[field], field)
            end
        end)

        it("should translate titles and pass format arguments along", function()
            local control

            QuestieOptionsLayout.Build(parent, {
                slider = {type = "slider", title = {"Limit: %s", 5}, tooltip = {"Default: %s", 10}, order = 1},
            }, MAX_WIDTH, 1, function(created_) control = created_ end)

            assert.are.equal("Limit: 5", control.itemData.title)
            assert.are.equal("Default: 10", control.itemData.tooltip)
        end)

        it("should default to half a row, enabled, and left aligned", function()
            local control

            QuestieOptionsLayout.Build(parent, {
                checkbox = {type = "checkbox", title = "Title", order = 1},
            }, MAX_WIDTH, 1, function(created_) control = created_ end)

            assert.are.equal(0.5, control.itemData.width)
            assert.is_true(control.itemData.enabled)
            assert.are.equal("LEFT", control.itemData.titleAlign)
        end)

        it("should give sliders a working range and step by default", function()
            local control

            QuestieOptionsLayout.Build(parent, {
                slider = {type = "slider", title = "Title", order = 1},
            }, MAX_WIDTH, 1, function(created_) control = created_ end)

            assert.are.equal(0, control.widget.minValue)
            assert.are.equal(10, control.widget.maxValue)
            assert.are.equal(0.1, control.widget.valueStep)
        end)

        it("should center divider titles by default", function()
            local control

            QuestieOptionsLayout.Build(parent, {
                divider = {type = "divider", title = "Title", order = 1},
            }, MAX_WIDTH, 1, function(created_) control = created_ end)

            assert.are.equal("CENTER", control.itemData.titleAlign)
        end)

        it("should keep enabled = false instead of replacing it with the default", function()
            local control

            QuestieOptionsLayout.Build(parent, {
                checkbox = {type = "checkbox", title = "Title", order = 1, enabled = false},
            }, MAX_WIDTH, 1, function(created_) control = created_ end)

            assert.is_false(control.widget:IsEnabled())
        end)
    end)
end)
