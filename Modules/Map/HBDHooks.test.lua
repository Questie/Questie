dofile("setupTests.lua")

describe("HBDHooks", function()
    ---@type HBDHooks
    local HBDHooks

    ---@type HBDPins
    local HBDPins
    local activePins

    before_each(function()
        activePins = {{}, {}}
        HBDPins = QuestieLoader:ImportModule("HBDPins")
        HBDPins.worldmapProviderPin = {}
        HBDPins.worldmapProvider = {
            OnMapChanged = function() end,
        }
        HBDPins.usesPrivateWorldMapPins = false
        HBDPins.EnumerateWorldMapPins = function()
            local i = 0
            return function()
                i = i + 1
                return activePins[i]
            end
        end

        dofile("Modules/Map/HBDHooks.lua")
        HBDHooks = QuestieLoader:ImportModule("HBDHooks")
    end)

    after_each(function()
        Questie.IsForever = nil
    end)

    describe("Init", function()
        it("should hide Questie world map pins from the gamepad cursor on Forever", function()
            Questie.IsForever = true

            HBDHooks:Init()

            assert.is_nil(HBDPins.worldmapProviderPin.GetCenter())
            assert.is_nil(activePins[1].GetCenter())
            assert.is_nil(activePins[2].GetCenter())
        end)

        it("should hide world map pins created after Init from the gamepad cursor on Forever", function()
            Questie.IsForever = true

            HBDHooks:Init()

            -- HereBeDragons-Pins-2.0 creates new pins via Mixin(frame, worldmapProviderPin)
            local newPin = {GetCenter = function() return 1, 1 end}
            for key, value in pairs(HBDPins.worldmapProviderPin) do
                newPin[key] = value
            end
            assert.is_nil(newPin:GetCenter())
        end)

        it("should not touch the world map pins on other flavors", function()
            Questie.IsForever = false

            HBDHooks:Init()

            assert.is_nil(HBDPins.worldmapProviderPin.GetCenter)
            assert.is_nil(activePins[1].GetCenter)
            assert.is_nil(activePins[2].GetCenter)
        end)

        it("should give the private pin worker the new scale without enumerating every pin", function()
            local map = QuestieLoader:ImportModule("QuestieMap")
            map.GetScaleValue = function() return 2 end
            map.utils = {RescaleIcon = spy.new(function() end)}
            HBDPins.usesPrivateWorldMapPins = true
            HBDHooks:Init()
            HBDPins.EnumerateWorldMapPins = function() error("unexpected synchronous pin scan") end
            HBDPins.worldmapProvider:OnMapChanged()
            assert.are.equal(2, HBDPins.worldmapProvider.questieIconScale)
            assert.are.equal(map.utils.RescaleIcon, HBDPins.worldmapProvider.rescaleQuestieIcon)
        end)

        it("should keep hooking OnMapChanged", function()
            local originalOnMapChanged = HBDPins.worldmapProvider.OnMapChanged

            HBDHooks:Init()

            assert.are_not.equal(originalOnMapChanged, HBDPins.worldmapProvider.OnMapChanged)
        end)
    end)
end)
