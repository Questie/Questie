dofile("setupTests.lua")

local screenWidth = 1920
_G.GetScreenWidth = function() return screenWidth end

---@type AutoCompleteFrame
dofile("Modules/Tracker/AutoCompleteFrame.lua")
local AutoCompleteFrame = QuestieLoader:ImportModule("AutoCompleteFrame")

describe("AutoCompleteFrame", function()
    before_each(function()
        CreateFrame.resetMockedFrames()

        Questie.db.profile.trackerBackdropColor = {r = 0, g = 0, b = 0, a = 1}
    end)

    describe("HideIfShowing", function()
        -- Runs before any Initialize call, so the module has no frame yet
        it("should not error before the frame is initialized", function()
            assert.has_no.errors(function()
                AutoCompleteFrame.HideIfShowing(1)
            end)
        end)

        it("should hide the frame if it shows the given quest", function()
            AutoCompleteFrame.Initialize({
                GetPoint = function()
                    return "BOTTOMLEFT", nil, nil, screenWidth
                end
            })
            local frame = CreateFrame.mockedFrames[1]
            AutoCompleteFrame.ShowAutoComplete(1)

            AutoCompleteFrame.HideIfShowing(1)

            assert.is_false(frame:IsVisible())
        end)

        it("should not hide the frame if it shows another quest", function()
            AutoCompleteFrame.Initialize({
                GetPoint = function()
                    return "BOTTOMLEFT", nil, nil, screenWidth
                end
            })
            local frame = CreateFrame.mockedFrames[1]
            AutoCompleteFrame.ShowAutoComplete(1)

            AutoCompleteFrame.HideIfShowing(2)

            assert.is_true(frame:IsVisible())
        end)
    end)

    describe("ShowAutoComplete", function()
        it("should set quest data and show frame", function()
            AutoCompleteFrame.Initialize({
                GetPoint = function()
                    return "BOTTOMLEFT", nil, nil, screenWidth
                end
            })
            local frame = CreateFrame.mockedFrames[1]
            frame.Show = spy.new(frame.Show)
            frame.questTitle.SetText = spy.new(frame.questTitle.SetText)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.questTitle.SetText).was.called_with(frame.questTitle, "Test Quest")
            assert.is_equal(1, frame.questId)
            assert.spy(frame.Show).was.called()
        end)

        it("should show pop up on the left if Tracker is on the right side of the screen and anchored BOTTOMLEFT", function()
            local baseFrame = {
                GetPoint = function()
                    return "BOTTOMLEFT", nil, nil, screenWidth
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPLEFT", baseFrame, -250, 0)
        end)

        it("should show pop up on the right if Tracker is on the left side of the screen and anchored BOTTOMLEFT", function()
            local baseFrame = {
                GetPoint = function()
                    return "BOTTOMLEFT", nil, nil, 0
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPRIGHT", baseFrame, 250, 0)
        end)

        it("should show pop up on the left if Tracker is on the right side of the screen and anchored TOPLEFT", function()
            local baseFrame = {
                GetPoint = function()
                    return "TOPLEFT", nil, nil, screenWidth
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPLEFT", baseFrame, -250, 0)
        end)

        it("should show pop up on the right if Tracker is on the left side of the screen and anchored TOPLEFT", function()
            local baseFrame = {
                GetPoint = function()
                    return "TOPLEFT", nil, nil, 0
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPRIGHT", baseFrame, 250, 0)
        end)

        it("should show pop up on the left if Tracker is on the right side of the screen and anchored BOTTOMRIGHT", function()
            local baseFrame = {
                GetPoint = function()
                    return "BOTTOMRIGHT", nil, nil, 0
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPLEFT", baseFrame, -250, 0)
        end)

        it("should show pop up on the right if Tracker is on the left side of the screen and anchored BOTTOMRIGHT", function()
            local baseFrame = {
                GetPoint = function()
                    return "BOTTOMRIGHT", nil, nil, -screenWidth
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPRIGHT", baseFrame, 250, 0)
        end)

        it("should show pop up on the left if Tracker is on the right side of the screen and anchored TOPRIGHT", function()
            local baseFrame = {
                GetPoint = function()
                    return "TOPRIGHT", nil, nil, 0
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPLEFT", baseFrame, -250, 0)
        end)

        it("should show pop up on the left if Tracker is on the right side of the screen and anchored TOP", function()
            local baseFrame = {
                GetPoint = function()
                    return "TOP", nil, nil, 0
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPLEFT", baseFrame, -250, 0)
        end)

        it("should show pop up on the left if Tracker is on the right side of the screen and anchored BOTTOM", function()
            local baseFrame = {
                GetPoint = function()
                    return "BOTTOM", nil, nil, 0
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPLEFT", baseFrame, -250, 0)
        end)

        it("should show pop up on the right if Tracker is on the left side of the screen and anchored TOPRIGHT", function()
            local baseFrame = {
                GetPoint = function()
                    return "TOPRIGHT", nil, nil, -screenWidth
                end
            }
            AutoCompleteFrame.Initialize(baseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPRIGHT", baseFrame, 250, 0)
        end)

        it("should show pop up on the left when tracker is right of UIParent center on ultrawide", function()
            local origGetCenter = _G.UIParent.GetCenter
            _G.UIParent.GetCenter = function() return 1600, 540 end

            local rightBaseFrame = {
                GetPoint = function() return "TOPLEFT", nil, nil, 900 end,
                GetCenter = function() return 1800, 540 end,
                GetEffectiveScale = function() return 1 end,
            }
            AutoCompleteFrame.Initialize(rightBaseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)
            _G.UIParent.GetCenter = origGetCenter

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPLEFT", rightBaseFrame, -250, 0)
        end)

        it("should show pop up on the right when tracker is left of UIParent center on ultrawide", function()
            local origGetCenter = _G.UIParent.GetCenter
            _G.UIParent.GetCenter = function() return 1600, 540 end

            local leftBaseFrame = {
                GetPoint = function() return "TOPLEFT", nil, nil, 200 end,
                GetCenter = function() return 1200, 540 end,
                GetEffectiveScale = function() return 1 end,
            }
            AutoCompleteFrame.Initialize(leftBaseFrame)
            local frame = CreateFrame.mockedFrames[1]
            frame.SetPoint = spy.new(frame.SetPoint)

            AutoCompleteFrame.ShowAutoComplete(1)
            _G.UIParent.GetCenter = origGetCenter

            assert.spy(frame.SetPoint).was.called_with(frame, "TOPRIGHT", leftBaseFrame, 250, 0)
        end)
    end)
end)
