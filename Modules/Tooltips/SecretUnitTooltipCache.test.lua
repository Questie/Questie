dofile("setupTests.lua")

describe("SecretUnitTooltipCache", function()
    local SecretUnitTooltipCache
    local build, state

    before_each(function()
        state = {n = 2, 440, "profile"}
        build = spy.new(function() return {{name = "Hogger", text = "Hogger quest"}} end)
        dofile("Modules/Tooltips/SecretUnitTooltipCache.lua")
        SecretUnitTooltipCache = QuestieLoader:ImportModule("SecretUnitTooltipCache")
        SecretUnitTooltipCache.Initialize(function() return build() end, function() return state end)
    end)

    it("should return no candidates and ignore invalidation before it is initialized", function()
        dofile("Modules/Tooltips/SecretUnitTooltipCache.lua")
        local uninitialized = QuestieLoader:ImportModule("SecretUnitTooltipCache")

        uninitialized.Invalidate()
        assert.are.same({}, uninitialized.Get())
    end)

    it("should build the candidates once and reuse them while nothing changes", function()
        local candidates = SecretUnitTooltipCache.Get()

        assert.are.same({{name = "Hogger", text = "Hogger quest"}}, candidates)
        assert.are.equal(candidates, SecretUnitTooltipCache.Get())
        assert.spy(build).was.called(1)
    end)

    it("should rebuild the candidates after they are invalidated", function()
        SecretUnitTooltipCache.Get()
        SecretUnitTooltipCache.Invalidate()
        SecretUnitTooltipCache.Get()

        assert.spy(build).was.called(2)
    end)

    it("should rebuild the candidates when any part of their state changes", function()
        SecretUnitTooltipCache.Get()

        state = {n = 2, 12, "profile"}
        SecretUnitTooltipCache.Get()
        assert.spy(build).was.called(2)

        state = {n = 2, 12, nil}
        SecretUnitTooltipCache.Get()
        assert.spy(build).was.called(3)

        state = {n = 2, 12, nil}
        SecretUnitTooltipCache.Get()
        assert.spy(build).was.called(3)
    end)
end)
