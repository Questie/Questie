dofile("setupTests.lua")

describe("JourneyChainCamera", function()
    ---@type JourneyChainCamera
    local Camera

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Modules/Journey/Details/JourneyChainCamera.lua")
        Camera = QuestieLoader:ImportModule("JourneyChainCamera")
        Camera.SetView(1000, 600)
        Camera.SetChain(4000, 1200, 30) -- Fits at 25%, where it is 300 high
    end)

    ---Lets a zoom finish, in frames like in the game.
    local function Finish()
        for _ = 1, 60 do Camera.Update(1 / 60) end
        assert.is_false(Camera.Update(1 / 60))
    end

    ---@return number x The point of the chain that is at a place in the window
    ---@return number y
    local function GetPointAt(viewX, viewY)
        return (viewX - Camera.x) / Camera.zoom, (viewY - Camera.y) / Camera.zoom
    end

    local function AssertNear(expected, actual)
        for index, value in ipairs(expected) do assert.is_near(value, actual[index], 0.01) end
    end

    it("should keep what is under the mouse where it is, also on the way", function()
        Camera.MoveTo(-1500, -300)
        local x, y = GetPointAt(700, 200)

        Camera.ZoomBy(-1, 700, 200)
        Camera.Update(0.05)
        assert.is_true(Camera.zoom < 1 and Camera.zoom > 0.8)
        AssertNear({x, y}, {GetPointAt(700, 200)})
        Finish()

        assert.is_near(0.8, Camera.zoom, 0.001)
        AssertNear({x, y}, {GetPointAt(700, 200)})
    end)

    it("should lead to another part of the chain by zooming out, and in again somewhere else", function()
        Camera.MoveTo(0, 0)
        Camera.ZoomBy(-20, 100, 300)
        Finish()
        local x, y = GetPointAt(900, 300)

        Camera.ZoomBy(20, 900, 300)
        Finish()

        assert.are.equal(1, Camera.zoom)
        AssertNear({x, y}, {GetPointAt(900, 300)})
        assert.is_true(x > 3000)
    end)

    it("should not get larger than the full size, or smaller than the window", function()
        Camera.ZoomBy(3, 500, 300)
        Finish()
        assert.are.equal(1, Camera.zoom)

        Camera.ZoomBy(-100, 500, 300)
        Finish()
        assert.are.equal(0.25, Camera.zoom)
        assert.is_true(Camera.IsFitting())
    end)

    it("should count every step of a fast mouse wheel", function()
        Camera.ZoomBy(-1, 500, 300)
        Camera.Update(0.01)
        Camera.ZoomBy(-1, 500, 300)
        Finish()

        assert.is_near(0.64, Camera.zoom, 0.001)
    end)

    it("should go all the way instead of leaving a tiny step", function()
        Camera.SetChain(1600, 600, 30) -- Fits at 62.5%, and two steps are 64%

        Camera.ZoomBy(-2, 500, 300)
        Finish()

        assert.are.equal(0.625, Camera.zoom)
    end)

    it("should put the chain in the middle when all of it is shown", function()
        Camera.ZoomToFit()
        Finish()

        AssertNear({0, 150}, {Camera.x, Camera.y})

        Camera.ZoomBy(1, 900, 500)
        Camera.ZoomBy(-1, 900, 500)
        Finish()
        AssertNear({0, 150}, {Camera.x, Camera.y})
    end)

    it("should let the player move the outermost cards to the middle of the window, in any size", function()
        -- The cards start 30 from the edge of the chain
        Camera.MoveTo(9000, 9000)
        AssertNear({30, 30}, {GetPointAt(500, 300)})
        Camera.MoveTo(-9000, -9000)
        AssertNear({3970, 1170}, {GetPointAt(500, 300)})

        Camera.zoom = 0.5
        Camera.MoveTo(9000, 9000)
        AssertNear({30, 30}, {GetPointAt(500, 300)})
        Camera.MoveTo(-9000, -9000)
        AssertNear({3970, 1170}, {GetPointAt(500, 300)})
    end)

    it("should zoom towards the mouse at the edge of the chain too, where there is nothing beside it", function()
        Camera.MoveTo(450, 250)
        local x, y = GetPointAt(480, 280)

        Camera.ZoomBy(-1, 480, 280)
        Finish()

        AssertNear({x, y}, {GetPointAt(480, 280)})
    end)

    it("should not lose the chain by zooming out far away from it", function()
        Camera.MoveTo(-9000, -9000)
        Camera.ZoomBy(-3, 1000, 600)
        Finish()

        local x, y = GetPointAt(500, 300)
        assert.is_true(x <= 3970.01 and y <= 1170.01)
    end)

    it("should open without empty space beside a large chain, and with a small one in the middle", function()
        Camera.CenterOn(100, 1150)
        AssertNear({0, -600}, {Camera.x, Camera.y})
        Camera.CenterOn(2000, 600)
        AssertNear({2000, 600}, {GetPointAt(500, 300)})

        Camera.SetChain(400, 200, 30)
        Camera.CenterOn(50, 50)
        AssertNear({300, 200}, {Camera.x, Camera.y})
    end)

    it("should go back to a quest in full size", function()
        Camera.ZoomToFit()
        Finish()

        Camera.ZoomTo(2500, 700)
        assert.is_false(Camera.IsFitting())
        Finish()

        assert.are.equal(1, Camera.zoom)
        AssertNear({2500, 700}, {GetPointAt(500, 300)})
    end)

    it("should show the whole chain right away, unless it would be too small", function()
        assert.is_false(Camera.Fit(0.8))
        assert.are.equal(1, Camera.zoom)

        Camera.SetChain(1200, 400, 30) -- Fits at 83%, where it is 333 high
        assert.is_true(Camera.Fit(0.8))
        assert.is_near(0.833, Camera.zoom, 0.001)
        AssertNear({0, 133.33}, {Camera.x, Camera.y})
        assert.is_false(Camera.Update(0.1))
    end)

    it("should stop when the player takes hold of the chain, and start in full size with another one", function()
        Camera.ZoomToFit()
        Camera.Update(0.05)
        Camera.Stop()
        local zoom = Camera.zoom
        assert.is_false(Camera.Update(0.05))
        assert.are.equal(zoom, Camera.zoom)

        Camera.Reset()
        assert.are.equal(1, Camera.zoom)
    end)
end)
