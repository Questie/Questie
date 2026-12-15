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
        HBDPins.InitializeWorldMapIconSizing = spy.new(function() end)
        QuestieLoader:ImportModule("QuestieMap").utils = {}
        HBDPins.worldmapProviderPin = {}
        HBDPins.worldmapProvider = {
            OnMapChanged = function() end,
            GetMap = function()
                return {
                    EnumeratePinsByTemplate = function()
                        local i = 0
                        return function()
                            i = i + 1
                            return activePins[i]
                        end
                    end,
                }
            end,
        }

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

        it("should keep hooking OnMapChanged", function()
            local originalOnMapChanged = HBDPins.worldmapProvider.OnMapChanged

            HBDHooks:Init()

            assert.are_not.equal(originalOnMapChanged, HBDPins.worldmapProvider.OnMapChanged)
        end)

        it("rescales the icons placed by the new map's refresh", function()
            local icon = {}
            local icons = {}
            HBDPins.worldmapProvider.OnMapChanged = function() icons[icon] = true end
            HBDPins.EnumerateWorldMapIcons = function() return pairs(icons) end
            local map = QuestieLoader:ImportModule("QuestieMap")
            map.GetScaleValue = function() return 0.9 end
            map.utils = {RescaleIcon = spy.new(function() end)}
            HBDHooks:Init()
            assert.spy(HBDPins.InitializeWorldMapIconSizing).was.called_with(map.GetScaleValue, map.utils.RescaleIcon)

            HBDPins.worldmapProvider:OnMapChanged()

            assert.spy(map.utils.RescaleIcon).was.called_with(icon, 0.9)
        end)
    end)
end)
