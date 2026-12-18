dofile("setupTests.lua")

describe("SecretUnitTooltip", function()
    local SecretUnitTooltip, SecretUnitTooltipCache, QuestieTooltips, QuestiePlayer, Forever
    local saved, callbacks, nativeQuestFallback, scripts

    local function hover(data)
        callbacks[2](GameTooltip, data or {type = 2, guid = "Secret GUID"})
    end

    before_each(function()
        QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        Forever = QuestieLoader:ImportModule("Forever")
        SecretUnitTooltipCache = QuestieLoader:ImportModule("SecretUnitTooltipCache")
        saved = {
            GameTooltip = _G.GameTooltip, Enum = _G.Enum, TooltipDataProcessor = _G.TooltipDataProcessor,
            TooltipUtil = _G.TooltipUtil, issecretvalue = _G.issecretvalue, IsInInstance = _G.IsInInstance,
            UnitIsPlayer = _G.UnitIsPlayer, UnitName = _G.UnitName, IsForever = Questie.IsForever, profile = Questie.db.profile,
            private = QuestieTooltips.private, numberOfGroupMembers = QuestiePlayer.numberOfGroupMembers,
            SelectUnitText = Forever.SelectUnitText, Get = SecretUnitTooltipCache.Get,
            Initialize = SecretUnitTooltipCache.Initialize,
        }

        callbacks, scripts = {}, {}
        _G.Enum = {TooltipDataType = {Item = 0, Unit = 2, Object = 4}}
        _G.TooltipDataProcessor = {AddTooltipPostCall = function(kind, callback) callbacks[kind] = callback end}
        _G.GameTooltip = {
            IsForbidden = function() return false end,
            AddLine = spy.new(function() end),
            HookScript = function(_, name, callback) scripts[name] = callback end,
            GetPrimaryTooltipData = function() return {} end,
        }
        _G.TooltipUtil = {GetDisplayedUnit = function() return "Secret name" end}
        _G.issecretvalue = function(value) return value == "Secret name" or value == "Secret GUID" end
        _G.IsInInstance = function() return true end
        _G.UnitIsPlayer = function() return false end
        Questie.IsForever = true
        Questie.db.profile = WithIdSettings({enableTooltips = true})
        QuestiePlayer.numberOfGroupMembers = 0

        nativeQuestFallback = false
        QuestieTooltips.private = {
            IsNativeQuestFallback = function() return nativeQuestFallback end,
        }
        Forever.SelectUnitText = spy.new(function() return "Selected text" end)
        SecretUnitTooltipCache.Get = function() return {{name = "Hogger", text = "Hogger quest"}} end
        SecretUnitTooltipCache.Initialize = spy.new(function() end)

        dofile("Modules/Tooltips/SecretUnitTooltip.lua")
        SecretUnitTooltip = QuestieLoader:ImportModule("SecretUnitTooltip")
        SecretUnitTooltip.Initialize()
    end)

    after_each(function()
        _G.GameTooltip, _G.Enum, _G.TooltipDataProcessor = saved.GameTooltip, saved.Enum, saved.TooltipDataProcessor
        _G.TooltipUtil, _G.issecretvalue, _G.IsInInstance = saved.TooltipUtil, saved.issecretvalue, saved.IsInInstance
        _G.UnitIsPlayer, _G.UnitName = saved.UnitIsPlayer, saved.UnitName
        Questie.IsForever, Questie.db.profile = saved.IsForever, saved.profile
        QuestieTooltips.private, QuestiePlayer.numberOfGroupMembers = saved.private, saved.numberOfGroupMembers
        Forever.SelectUnitText, SecretUnitTooltipCache.Get = saved.SelectUnitText, saved.Get
        SecretUnitTooltipCache.Initialize = saved.Initialize
    end)

    it("should hand the cache how its candidates are built once initialized", function()
        assert.spy(SecretUnitTooltipCache.Initialize).was.called(1)
        local initialize = SecretUnitTooltipCache.Initialize.calls[1]
        assert.is_function(initialize.vals[1])
        assert.is_function(initialize.vals[2])
    end)

    it("should add exactly one line selected by the secret unit name inside instances", function()
        hover({type = 2, guid = "Creature-0-0-0-0-1125-0"})

        assert.spy(GameTooltip.AddLine).was.called(1)
        assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Selected text", 1, 1, 1, false)
        assert.spy(Forever.SelectUnitText).was.called_with("Secret name", {{name = "Hogger", text = "Hogger quest"}})
    end)

    it("should add the line only once until the tooltip is cleared", function()
        hover()
        hover()

        assert.spy(GameTooltip.AddLine).was.called(1)

        scripts.OnTooltipCleared(GameTooltip)
        hover()

        assert.spy(GameTooltip.AddLine).was.called(2)
    end)

    it("should select by unit name when the GUID is secret outside instances", function()
        _G.IsInInstance = function() return false end
        hover()

        assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Selected text", 1, 1, 1, false)
    end)

    it("should leave readable units outside instances to Questie's normal lines", function()
        _G.IsInInstance = function() return false end
        hover({type = 2, guid = "Creature-0-0-0-0-1125-0"})

        assert.spy(GameTooltip.AddLine).was.not_called()
    end)

    it("should add nothing while Blizzard's quest rows are styled", function()
        nativeQuestFallback = true
        hover()

        assert.spy(GameTooltip.AddLine).was.not_called()
    end)

    it("should add nothing when no NPC has Questie lines", function()
        SecretUnitTooltipCache.Get = function() return {} end
        hover()

        assert.spy(GameTooltip.AddLine).was.not_called()
    end)

    it("should add nothing when the unit name cannot be read", function()
        _G.TooltipUtil.GetDisplayedUnit = function() error("Restricted") end
        _G.UnitName = function() return nil end
        hover()

        assert.spy(GameTooltip.AddLine).was.not_called()
    end)

    it("should fall back to the mouseover name when the displayed unit cannot be read", function()
        _G.TooltipUtil.GetDisplayedUnit = function() error("Restricted") end
        _G.UnitName = function(unit) return unit == "mouseover" and "Secret name" or nil end
        hover()

        assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Selected text", 1, 1, 1, false)
    end)

    it("should add nothing when tooltips are disabled", function()
        Questie.db.profile.enableTooltips = false
        hover()

        assert.spy(GameTooltip.AddLine).was.not_called()
    end)

    it("should add nothing in a raid", function()
        QuestiePlayer.numberOfGroupMembers = 7
        hover()

        assert.spy(GameTooltip.AddLine).was.not_called()
    end)

    it("should add nothing for players such as party members", function()
        _G.UnitIsPlayer = function(unit) return unit == "mouseover" end
        hover()

        assert.spy(GameTooltip.AddLine).was.not_called()
    end)

    it("should not register on other clients", function()
        Questie.IsForever = false
        callbacks = {}
        dofile("Modules/Tooltips/SecretUnitTooltip.lua")
        QuestieLoader:ImportModule("SecretUnitTooltip").Initialize()

        assert.is_nil(callbacks[2])
    end)

    describe("candidates", function()
        local QuestieComms, QuestieDB, ZoneDB
        local buildCandidates, getState, savedData, level

        before_each(function()
            QuestieComms = QuestieLoader:ImportModule("QuestieComms")
            QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            savedData = {
                GetTooltip = QuestieTooltips.GetTooltip, lookupByKey = QuestieTooltips.lookupByKey, data = QuestieComms.data,
                GetCurrentZoneId = QuestiePlayer.GetCurrentZoneId, GetPlayerLevel = QuestiePlayer.GetPlayerLevel,
                QueryNPCSingle = QuestieDB.QueryNPCSingle, GetParentZoneId = ZoneDB.GetParentZoneId,
            }
            QuestieTooltips.GetTooltip = function(key)
                return ({m_1 = {"Hogger quest"}, m_2 = {"Kill quest", "   3/10 Pillager"}, m_3 = {"Other quest"},
                    m_5 = {"Far quest"}})[key]
            end
            QuestieTooltips.lookupByKey = {m_1 = {}, m_2 = {}, m_3 = {}, o_4 = {}, m_5 = {}}
            QuestieComms.data = {GetKeys = function() return {} end}
            QuestiePlayer.GetCurrentZoneId = function() return 440 end
            level = 10
            QuestiePlayer.GetPlayerLevel = function() return level end
            -- NPC 5 has quest lines but spawns in another zone.
            QuestieDB.QueryNPCSingle = function(id, field)
                if field == "spawns" then return id == 5 and {[12] = {}} or {[440] = {}} end
                return ({"Hogger", "Defias Pillager", "Defias Pillager", nil, "Far away"})[id]
            end
            ZoneDB.GetParentZoneId = function() return nil end

            local initialize = SecretUnitTooltipCache.Initialize
            buildCandidates, getState = initialize.calls[1].vals[1], initialize.calls[1].vals[2]
        end)

        after_each(function()
            QuestieTooltips.GetTooltip, QuestieTooltips.lookupByKey = savedData.GetTooltip, savedData.lookupByKey
            QuestieComms.data = savedData.data
            QuestiePlayer.GetCurrentZoneId, QuestiePlayer.GetPlayerLevel = savedData.GetCurrentZoneId, savedData.GetPlayerLevel
            QuestieDB.QueryNPCSingle, ZoneDB.GetParentZoneId = savedData.QueryNPCSingle, savedData.GetParentZoneId
        end)

        local function sortedCandidates()
            local candidates = buildCandidates()
            table.sort(candidates, function(a, b) return a.name < b.name end)
            return candidates
        end

        ---@return boolean
        local function stateChanged(before)
            local after = getState()
            for index = 1, after.n do
                if before[index] ~= after[index] then
                    return true
                end
            end
            return false
        end

        it("should merge the tooltip text of NPCs in the current zone by name", function()
            local candidates = sortedCandidates()

            assert.are.equal(2, #candidates)
            assert.are.equal("Defias Pillager", candidates[1].name)
            assert.is_truthy(candidates[1].text:find("Kill quest\n   3/10 Pillager", 1, true))
            assert.is_truthy(candidates[1].text:find("Other quest", 1, true))
            assert.are.same({name = "Hogger", text = "Hogger quest"}, candidates[2])
        end)

        it("should include NPCs that only party members have quest lines for", function()
            QuestieTooltips.lookupByKey = {}
            QuestieComms.data.GetKeys = function() return {"m_1", "i_9"} end

            assert.are.same({{name = "Hogger", text = "Hogger quest"}}, buildCandidates())
        end)

        it("should count NPCs listed under the parent zone of a dungeon floor", function()
            QuestiePlayer.GetCurrentZoneId = function() return 999 end
            ZoneDB.GetParentZoneId = function(_, zoneId) return zoneId == 999 and 440 or nil end

            assert.are.equal(2, #buildCandidates())
        end)

        it("should only build the candidates of the current zone", function()
            QuestiePlayer.GetCurrentZoneId = function() return 12 end

            assert.are.same({{name = "Far away", text = "Far quest"}}, buildCandidates())
        end)

        it("should change its state with the zone, tooltip settings, the profile and the player level", function()
            local state = getState()
            assert.is_false(stateChanged(state))

            QuestiePlayer.GetCurrentZoneId = function() return 12 end
            assert.is_true(stateChanged(state))

            state = getState()
            Questie.db.profile.showQuestsInNpcTooltip = true
            assert.is_true(stateChanged(state))

            state = getState()
            level = 11
            assert.is_true(stateChanged(state))

            state = getState()
            Questie.db.profile = WithIdSettings({enableTooltips = true, showQuestsInNpcTooltip = true})
            assert.is_true(stateChanged(state))
        end)
    end)
end)
