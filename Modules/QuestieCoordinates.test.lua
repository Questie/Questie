dofile("setupTests.lua")

describe("QuestieCoords", function()
    ---@type QuestieCoords
    local QuestieCoords
    local savedGlobals
    local globalNames = {
        "C_Map",
        "GetCursorPosition",
        "GetMinimapZoneText",
        "IsInInstance",
        "format",
        "WorldMapFrame",
        "Minimap",
        "MinimapZoneText",
        "WORLD_MAP",
        "MAP_AND_QUEST_LOG",
    }
    local worldMapVisible, minimapVisible, worldMapMaximized
    local playerPos, cursorX, cursorY
    local titleRegion, miniTitleRegion, borderGetRegions, miniGetRegions

    before_each(function()
        savedGlobals = {}
        for _, name in ipairs(globalNames) do
            savedGlobals[name] = _G[name]
        end

        worldMapVisible = false
        minimapVisible = true
        worldMapMaximized = true
        playerPos = {x = 0.425, y = 0.618}
        cursorX, cursorY = 500, 400

        titleRegion = {SetText = spy.new(function() end)}
        miniTitleRegion = {SetText = spy.new(function() end)}
        local textureRegion = {}
        borderGetRegions = spy.new(function() return textureRegion, titleRegion end)
        miniGetRegions = spy.new(function() return textureRegion, miniTitleRegion end)

        _G.format = string.format
        _G.IsInInstance = function() return false, "none" end
        _G.GetMinimapZoneText = function() return "Elwynn Forest" end
        _G.GetCursorPosition = function() return cursorX, cursorY end
        _G.WORLD_MAP = "World Map"
        _G.MAP_AND_QUEST_LOG = "Map & Quest Log"
        _G.C_Map = {
            GetBestMapForUnit = function() return 1429 end,
            GetPlayerMapPosition = function() return playerPos end,
            GetMapInfo = function() return {name = "Elwynn Forest"} end,
        }
        _G.Minimap = {IsVisible = function() return minimapVisible end}
        _G.MinimapZoneText = {SetText = spy.new(function() end)}
        _G.WorldMapFrame = {
            IsVisible = function() return worldMapVisible end,
            IsMaximized = function() return worldMapMaximized end,
            GetMapID = function() return 1429 end,
            GetCanvas = function()
                return {
                    GetEffectiveScale = function() return 1 end,
                    GetWidth = function() return 1000 end,
                    GetHeight = function() return 668 end,
                    GetLeft = function() return 100 end,
                    GetTop = function() return 800 end,
                }
            end,
            BorderFrame = {GetRegions = borderGetRegions},
            MiniBorderFrame = {GetRegions = miniGetRegions},
        }

        Questie.db.profile.mapCoordinatesEnabled = true
        Questie.db.profile.minimapCoordinatesEnabled = true
        Questie.db.profile.mapCoordinatePrecision = 1

        dofile("Modules/QuestieCoordinates.lua")
        QuestieCoords = QuestieLoader:ImportModule("QuestieCoords")
        QuestieCoords._lastX = nil
        QuestieCoords._lastY = nil
    end)

    after_each(function()
        for _, name in ipairs(globalNames) do
            _G[name] = savedGlobals[name]
        end
    end)

    it("does not scan WorldMapFrame regions while the WorldMap is closed", function()
        worldMapVisible = false

        QuestieCoords:WriteCoords()
        QuestieCoords:WriteCoords()

        assert.spy(borderGetRegions).was.not_called()
        assert.spy(miniGetRegions).was.not_called()
        assert.spy(_G.MinimapZoneText.SetText).was.called_with(_G.MinimapZoneText, "(42, 61) Elwynn Forest")
    end)

    it("caches BorderFrame and MiniBorderFrame title regions across updates", function()
        worldMapVisible = true

        QuestieCoords:WriteCoords()
        QuestieCoords:WriteCoords()
        QuestieCoords:WriteCoords()

        local expected = "Cursor: 40.0 X, 59.9 Y  |  Player: 42.5 X , 61.8 Y"
        assert.spy(borderGetRegions).was.called(1)
        assert.spy(miniGetRegions).was.called(1)
        assert.spy(titleRegion.SetText).was.called(3)
        assert.spy(titleRegion.SetText).was.called_with(titleRegion, expected)
        assert.spy(miniTitleRegion.SetText).was.called(3)
        assert.spy(miniTitleRegion.SetText).was.called_with(miniTitleRegion, expected)
    end)

    it("updates formatting when precision changes and re-resolves if BorderFrame is replaced", function()
        worldMapVisible = true
        QuestieCoords:WriteCoords()

        Questie.db.profile.mapCoordinatePrecision = 2
        local replacementTitle = {SetText = spy.new(function() end)}
        local replacementGetRegions = spy.new(function() return replacementTitle end)
        _G.WorldMapFrame.BorderFrame = {GetRegions = replacementGetRegions}

        QuestieCoords:WriteCoords()

        local expected = "Cursor: 40.00 X, 59.88 Y  |  Player: 42.50 X , 61.80 Y"
        assert.spy(replacementGetRegions).was.called(1)
        assert.spy(replacementTitle.SetText).was.called_with(replacementTitle, expected)
    end)

    it("uses SetTitle on PortraitFrameTemplate BorderFrame without calling GetRegions", function()
        worldMapVisible = true
        worldMapMaximized = false
        local setTitle = spy.new(function() end)
        _G.WorldMapFrame.BorderFrame = {SetTitle = setTitle, GetRegions = borderGetRegions}

        QuestieCoords:WriteCoords()
        QuestieCoords:ResetMapText()

        assert.spy(borderGetRegions).was.not_called()
        assert.spy(setTitle).was.called_with(_G.WorldMapFrame.BorderFrame, "Cursor: 40.0 X, 59.9 Y  |  Player: 42.5 X , 61.8 Y")
        assert.spy(setTitle).was.called_with(_G.WorldMapFrame.BorderFrame, "Map & Quest Log")
    end)

    it("retries MiniBorderFrame region lookup until a title region is present, then caches it", function()
        worldMapVisible = true
        local hasMiniTitle = false
        local textureRegion = {}
        local delayedGetRegions = spy.new(function()
            if hasMiniTitle then
                return textureRegion, miniTitleRegion
            end
            return textureRegion
        end)
        _G.WorldMapFrame.MiniBorderFrame = {GetRegions = delayedGetRegions}

        -- First tick: title region not yet initialized -> nil is not permanently cached.
        QuestieCoords:WriteCoords()
        assert.spy(delayedGetRegions).was.called(1)
        assert.spy(miniTitleRegion.SetText).was.not_called()

        -- Second tick: title region is now available -> discovered and cached.
        hasMiniTitle = true
        QuestieCoords:WriteCoords()
        assert.spy(delayedGetRegions).was.called(2)
        assert.spy(miniTitleRegion.SetText).was.called(1)

        -- Third tick: uses cached title region without scanning regions again.
        QuestieCoords:WriteCoords()
        assert.spy(delayedGetRegions).was.called(2)
        assert.spy(miniTitleRegion.SetText).was.called(2)
    end)
end)
