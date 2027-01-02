dofile("setupTests.lua")

describe("ZoneHistory", function()
    ---@type ZoneHistory
    local ZoneHistory
    local ELWYNN, WESTFALL, DUSKWOOD = 12, 40, 10
    local playerZoneId, isOnTaxi, isDead, now
    local evaluatedZoneId, evaluatedRecent
    local enteredZone, historyChanged
    local HBD, player, zones, original

    local function _Reload()
        dofile("Modules/Tracker/Relevance/ZoneHistory.lua")
        ZoneHistory = QuestieLoader:ImportModule("ZoneHistory")
        ZoneHistory.Initialize(enteredZone, historyChanged)
    end

    local function _ReadRoute()
        evaluatedZoneId, evaluatedRecent = ZoneHistory.GetForSort()
    end

    ---@param zoneId AreaId
    local function _EnterZone(zoneId)
        playerZoneId = zoneId
        ZoneHistory.UpdatePlayerZone()
    end

    before_each(function()
        HBD = QuestieLoader:ImportModule("HBD")
        player = QuestieLoader:ImportModule("QuestiePlayer")
        zones = QuestieLoader:ImportModule("ZoneDB")
        original = {
            char = Questie.db.char, GetServerTime = _G.GetServerTime, UnitOnTaxi = _G.UnitOnTaxi, UnitIsDeadOrGhost = _G.UnitIsDeadOrGhost,
            position = HBD.GetPlayerWorldPosition, zone = player.GetCurrentZoneId, parent = zones.GetParentZoneId, dungeon = zones.IsDungeonZone,
        }
        Questie.db.char = {trackerLazyZones = {}}
        playerZoneId, isOnTaxi, isDead, now = ELWYNN, false, false, 0
        _G.GetServerTime = function() return now end
        _G.UnitOnTaxi = function() return isOnTaxi end
        _G.UnitIsDeadOrGhost = function() return isDead end
        HBD.GetPlayerWorldPosition = function() return 0, 0, 0 end
        player.GetCurrentZoneId = function() return playerZoneId end
        zones.GetParentZoneId = function() end
        zones.IsDungeonZone = function() return false end
        enteredZone, historyChanged = spy.new(function() end), spy.new(function() end)
        _Reload()
    end)

    after_each(function()
        Questie.db.char, _G.GetServerTime = original.char, original.GetServerTime
        _G.UnitOnTaxi, _G.UnitIsDeadOrGhost = original.UnitOnTaxi, original.UnitIsDeadOrGhost
        HBD.GetPlayerWorldPosition, player.GetCurrentZoneId = original.position, original.zone
        zones.GetParentZoneId, zones.IsDungeonZone = original.parent, original.dungeon
    end)

    describe("current zone", function()
        before_each(function()
            _ReadRoute()
        end)

        it("keeps the parent zone when entering a named sub-area", function()
            local NORTHSHIRE = 9
            ---@param _ ZoneDB
            ---@param areaId AreaId
            zones.GetParentZoneId = function(_, areaId) return areaId == NORTHSHIRE and ELWYNN or nil end

            _EnterZone(NORTHSHIRE)
            _ReadRoute()

            assert.are.equal(ELWYNN, evaluatedZoneId)
            assert.spy(historyChanged).was.not_called()
        end)

        it("reuses the last known zone between travel events", function()
            player.GetCurrentZoneId = spy.new(function() return WESTFALL end)

            _ReadRoute()

            assert.are.equal(ELWYNN, evaluatedZoneId)
            assert.spy(player.GetCurrentZoneId).was.not_called()
        end)

        it("keeps the departure zone until the flight lands", function()
            isOnTaxi = true
            _EnterZone(WESTFALL)
            _ReadRoute()
            assert.are.equal(ELWYNN, evaluatedZoneId)
            assert.spy(historyChanged).was.not_called()

            isOnTaxi = false
            ZoneHistory.UpdatePlayerZone()
            _ReadRoute()
            assert.are.equal(WESTFALL, evaluatedZoneId)
            assert.spy(historyChanged).was.called(1)
        end)

        it("keeps the zone of death during a corpse run until resurrection", function()
            isDead = true
            _EnterZone(DUSKWOOD)
            _ReadRoute()
            assert.are.equal(ELWYNN, evaluatedZoneId)
            assert.spy(historyChanged).was.not_called()

            isDead = false
            ZoneHistory.UpdatePlayerZone()
            _ReadRoute()
            assert.are.equal(DUSKWOOD, evaluatedZoneId)
            assert.spy(historyChanged).was.called(1)
        end)

        it("catches up on a missed landing during layout without requesting another layout", function()
            isOnTaxi = true
            _EnterZone(WESTFALL)
            isOnTaxi = false

            _ReadRoute()

            assert.are.equal(WESTFALL, evaluatedZoneId)
            assert.spy(enteredZone).was.called(2)
            assert.spy(historyChanged).was.not_called()
        end)

        it("keeps the last zone on a failed lookup and retries on the next layout", function()
            player.GetCurrentZoneId = function() error("No AreaId found for UiMapId: 999") end
            ZoneHistory.UpdatePlayerZone()
            _ReadRoute()
            assert.are.equal(ELWYNN, evaluatedZoneId)

            player.GetCurrentZoneId = function() return WESTFALL end
            _ReadRoute()

            assert.are.equal(WESTFALL, evaluatedZoneId)
            assert.spy(historyChanged).was.not_called()
        end)
    end)

    describe("recent zones", function()
        before_each(function()
            _ReadRoute()
        end)

        it("hold the zones the player stayed in before, most recent first", function()
            now = 100
            _EnterZone(WESTFALL)
            now = 300
            _EnterZone(DUSKWOOD)
            _ReadRoute()

            assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
        end)

        it("leave out a zone the player only passed through", function()
            now = 100
            _EnterZone(WESTFALL)
            now = 130
            _EnterZone(DUSKWOOD)
            _ReadRoute()

            assert.are.same({ELWYNN}, evaluatedRecent)
        end)

        it("drop the zone the player is in again", function()
            now = 100
            _EnterZone(WESTFALL)
            now = 300
            _EnterZone(ELWYNN)
            _ReadRoute()

            assert.are.same({WESTFALL}, evaluatedRecent)
        end)

        describe("after a trip", function()
            local originalGetPlayerWorldPosition, originalIsInInstance
            local worldX, worldY, inInstance

            ---A loading screen that ends with the player at the given place.
            ---@param x number
            ---@param y number
            ---@param zoneId AreaId
            local function _LoadingScreen(x, y, zoneId)
                ZoneHistory.OnLoadingScreenStarted()
                worldX, worldY, playerZoneId = x, y, zoneId
                ZoneHistory.OnLoadingScreenEnded()
            end

            before_each(function()
                originalGetPlayerWorldPosition, originalIsInInstance = HBD.GetPlayerWorldPosition, _G.IsInInstance
                worldX, worldY, inInstance = 0, 0, false
                HBD.GetPlayerWorldPosition = function() return worldX, worldY, 0 end
                _G.IsInInstance = function() return inInstance end
                -- In Westfall now, after a stay in Elwynn Forest
                now = 100
                _EnterZone(WESTFALL)
                now = 300
            end)

            after_each(function()
                HBD.GetPlayerWorldPosition, _G.IsInInstance = originalGetPlayerWorldPosition, originalIsInInstance
            end)

            it("forget the zones before a flight when the player lands", function()
                isOnTaxi = true
                _EnterZone(DUSKWOOD)
                isOnTaxi = false
                ZoneHistory.UpdatePlayerZone()
                _ReadRoute()

                assert.are.same({}, evaluatedRecent)
                assert.are.equal(DUSKWOOD, evaluatedZoneId)
            end)

            it("forget them also after a flight that crosses no zone border", function()
                -- Taking off: the player loses control on the taxi
                isOnTaxi = true
                ZoneHistory.UpdatePlayerZone()
                isOnTaxi = false
                ZoneHistory.UpdatePlayerZone()
                _ReadRoute()

                assert.are.same({}, evaluatedRecent)
                assert.are.equal(WESTFALL, evaluatedZoneId)
            end)

            it("forget them after a loading screen that moves the player, as a hearthstone does", function()
                _LoadingScreen(2000, 0, DUSKWOOD)
                _ReadRoute()

                assert.are.same({}, evaluatedRecent)
                assert.are.equal(DUSKWOOD, evaluatedZoneId)
            end)

            it("forget them also after a trip within the zone, and save that", function()
                _LoadingScreen(1000, 0, WESTFALL)
                _ReadRoute()

                assert.are.same({}, evaluatedRecent)
                assert.are.same({}, Questie.db.char.trackerLazyZones.recentZoneIds)
                -- First Elwynn and then Westfall trigger zone entry. Only the border crossing and trip request redraws.
                assert.spy(enteredZone).was.called(2)
                assert.spy(historyChanged).was.called(2)
            end)

            it("do not bring back the zone before the trip when the client reports the new zone a moment late", function()
                _LoadingScreen(5000, 0, WESTFALL)
                now = 310
                _EnterZone(DUSKWOOD)
                _ReadRoute()

                assert.are.same({}, evaluatedRecent)
            end)

            it("count again from the zone of arrival: a trip forgets once", function()
                _LoadingScreen(2000, 0, DUSKWOOD)
                now = 500
                _EnterZone(ELWYNN)
                _ReadRoute()

                assert.are.same({DUSKWOOD}, evaluatedRecent)
            end)

            it("forget them after a loading screen to another continent, however near the coordinates", function()
                ZoneHistory.OnLoadingScreenStarted()
                HBD.GetPlayerWorldPosition = function() return 0, 50, 1 end
                playerZoneId = DUSKWOOD
                ZoneHistory.OnLoadingScreenEnded()
                _ReadRoute()

                assert.are.same({}, evaluatedRecent)
            end)

            it("measure how far the player moved in both directions", function()
                _LoadingScreen(0, 2000, DUSKWOOD)
                _ReadRoute()

                assert.are.same({}, evaluatedRecent)
            end)

            it("are kept when the position cannot be read after the loading screen", function()
                ZoneHistory.OnLoadingScreenStarted()
                HBD.GetPlayerWorldPosition = function() return nil, nil, nil end
                ZoneHistory.OnLoadingScreenEnded()
                _ReadRoute()

                assert.are.same({ELWYNN}, evaluatedRecent)
            end)

            it("are kept after a loading screen that leaves the player where they stood", function()
                _LoadingScreen(100, 0, WESTFALL)
                _ReadRoute()

                assert.are.same({ELWYNN}, evaluatedRecent)
            end)

            it("are kept when the player releases the spirit to a graveyard", function()
                isDead = true
                _LoadingScreen(2000, 0, DUSKWOOD)
                isDead = false
                ZoneHistory.UpdatePlayerZone()
                _ReadRoute()

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
            end)

            it("are kept when the loading screen leads into or out of a dungeon", function()
                ZoneHistory.OnLoadingScreenStarted()
                worldX, inInstance = 2000, true
                ZoneHistory.OnLoadingScreenEnded()
                ZoneHistory.OnLoadingScreenStarted()
                worldX, inInstance = 0, false
                ZoneHistory.OnLoadingScreenEnded()
                _ReadRoute()

                assert.are.same({ELWYNN}, evaluatedRecent)
            end)

            it("are kept when only the end of a loading screen is seen, as after a reload", function()
                worldX, playerZoneId = 2000, DUSKWOOD
                ZoneHistory.OnLoadingScreenEnded()
                ZoneHistory.UpdatePlayerZone()
                _ReadRoute()

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
            end)
        end)

        describe("over a reload", function()
            it("fills a missing entry point in an older save once, even if the player keeps moving", function()
                Questie.db.char.trackerLazyZones = {zoneId = ELWYNN, takenAt = 0, recentZoneIds = {}, seenAt = now}
                _Reload()

                HBD.GetPlayerWorldPosition = function() return 100, 20, 0 end
                _ReadRoute()
                HBD.GetPlayerWorldPosition = function() return 900, 20, 0 end
                local _, _, entry = ZoneHistory.GetForSort()

                assert.are.same({x = 100, y = 20, instance = 0}, entry)
                assert.are.same(entry, Questie.db.char.trackerLazyZones.enteredAt)
            end)

            it("are kept, with the zone the player is in", function()
                now = 100
                _EnterZone(WESTFALL)
                now = 300
                _EnterZone(DUSKWOOD)

                _Reload()
                _ReadRoute()

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
                assert.are.equal(DUSKWOOD, evaluatedZoneId)
            end)

            it("keep counting the stay in the zone the player is in", function()
                now = 100
                _EnterZone(WESTFALL)
                now = 160
                _Reload()
                _ReadRoute()

                now = 200
                _EnterZone(DUSKWOOD)
                _ReadRoute()

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
            end)

            it("are kept after a long stay in one zone while the tracker was in use", function()
                now = 100
                _EnterZone(WESTFALL)
                now = 300
                _EnterZone(DUSKWOOD)
                now = 300 + 60 * 60
                _ReadRoute()

                _Reload()
                _ReadRoute()

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
            end)

            it("are forgotten after a break of more than half an hour", function()
                now = 100
                _EnterZone(WESTFALL)
                now = 300
                _EnterZone(DUSKWOOD)
                _ReadRoute()

                now = 300 + 31 * 60
                _Reload()
                _ReadRoute()

                assert.are.same({}, evaluatedRecent)
            end)

            it("keep the zone the player was in before a reload during a flight", function()
                now = 100
                _EnterZone(WESTFALL)
                isOnTaxi, playerZoneId = true, DUSKWOOD

                _Reload()
                _ReadRoute()

                assert.are.equal(WESTFALL, evaluatedZoneId)
            end)
        end)
    end)
end)
