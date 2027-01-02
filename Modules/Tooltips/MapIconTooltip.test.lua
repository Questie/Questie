dofile("setupTests.lua")

describe("MapIconTooltip objective wording", function()
    local MapIconTooltip, QuestieComms, ActiveQuests, cached, objective, icon, now, pins
    local savedGlobals

    before_each(function()
        savedGlobals = {
            GetTime = _G.GetTime, GameTooltip = _G.GameTooltip,
            WorldMapFrame = _G.WorldMapFrame, C_Map = _G.C_Map, IsShiftKeyDown = _G.IsShiftKeyDown,
            GetUnitName = _G.GetUnitName, UnitClassBase = _G.UnitClassBase, GetClassColor = _G.GetClassColor,
            C_CurrencyInfo = _G.C_CurrencyInfo, OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION,
            QUEST_MONSTERS_KILLED = _G.QUEST_MONSTERS_KILLED, Minimap = _G.Minimap, GetCVar = _G.GetCVar,
        }
        now = 0
        _G.GetTime = function() return now end
        _G.IsShiftKeyDown = function() return false end
        _G.GetUnitName = function(unit, fullName)
            if unit == "player" and fullName then
                return "Local Fullname"
            end
            return "Local"
        end
        _G.UnitClassBase = function() return "MAGE" end
        _G.GetClassColor = function() return 1, 1, 1, "FFFFFFFF" end
        _G.C_CurrencyInfo = {GetCoinTextureString = function() return "" end}
        _G.C_Map = {GetMapInfo = function() return nil end}
        _G.WorldMapFrame = {GetMapID = function() return 1 end}
        _G.GameTooltip = {
            IsShown = function() return false end, IsOwned = function() return false end,
            SetOwner = function() end, SetFrameStrata = function() end, Show = function() end,
        }
        Questie.db.profile = WithIdSettings({trackerColorObjectives = "minimal"})
        dofile("Localization/l10n.lua")
        dofile("Modules/Libs/QuestieLib.lua")
        local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetColoredQuestName = function() return "Quest Name" end
        QuestieLib.GetEffectiveQuestLevel = function() return 1, 0 end
        QuestieLoader:ImportModule("QuestieDB").GetQuest = function() return {} end
        QuestieLoader:ImportModule("QuestieDB").QueryItemSingle = function() return "Spell item" end
        QuestieLoader:ImportModule("QuestieDB").GetQuestTagInfo = function() end
        QuestieLoader:ImportModule("QuestXP").GetQuestLogRewardXP = function() return 0 end
        local player = QuestieLoader:ImportModule("QuestiePlayer")
        player.GetPartyMemberByName = function(_, name)
            if name == "Bob" then return {colorHex = "FFFFFFFF"} end
        end
        QuestieComms = QuestieLoader:ImportModule("QuestieComms")
        QuestieComms.GetQuest = function() return nil end
        QuestieComms.remotePlayerClasses = {}
        cached = {}
        QuestieLoader:ImportModule("QuestLogCache").TryGetQuest = function(id) return cached[id] end
        dofile("Modules/Quest/ActiveQuests.lua")
        ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
        ActiveQuests.Add(1, {})
        ActiveQuests.Add(2, {})
        local layout = QuestieLoader:ImportModule("TooltipLayout")
        layout.CreateIndentUI = function() return "", 0 end
        layout.CreateRows = function()
            return {AddLine = function() end, AddDoubleLine = function() end}
        end
        layout.Render = function() end

        objective = {Index = 3, Type = "item", Description = "Windstone Cluster", Collected = 9, Needed = 15,
            Update = function() end}
        icon = {
            x = 50, y = 50, AreaID = 1,
            texture = {GetVertexColor = function() return 1, 1, 1, 1 end, SetVertexColor = function() end},
            data = {Id = 1, Type = "item", ObjectiveIndex = 3, ObjectiveData = objective, Name = "Windstone"},
        }
        -- These renderer tests place one world map icon.
        pins = QuestieLoader:ImportModule("HBDPins")
        pins.activeMinimapPins = nil
        pins.EnumerateWorldMapIcons = function()
            return pairs({[icon] = true})
        end
        -- Outside blob mode, objective lines start with no area colour, and no areas lie beneath icons.
        local QuestiePolygon = QuestieLoader:ImportModule("QuestiePolygon")
        QuestiePolygon.ObjectiveSwatch = function() end
        QuestiePolygon.AreaIconsAt = function() return {} end
        QuestiePolygon.ClickHint = function() end
        dofile("Modules/Tooltips/MapIconTooltip.lua")
        MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
        now = 1
    end)

    after_each(function()
        _G.QUEST_MONSTERS_KILLED = savedGlobals.QUEST_MONSTERS_KILLED
        _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = savedGlobals.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION
        _G.C_CurrencyInfo = savedGlobals.C_CurrencyInfo
        _G.GetTime, _G.GameTooltip = savedGlobals.GetTime, savedGlobals.GameTooltip
        _G.WorldMapFrame, _G.C_Map, _G.IsShiftKeyDown = savedGlobals.WorldMapFrame, savedGlobals.C_Map, savedGlobals.IsShiftKeyDown
        _G.GetUnitName, _G.UnitClassBase, _G.GetClassColor = savedGlobals.GetUnitName, savedGlobals.UnitClassBase, savedGlobals.GetClassColor
        _G.Minimap, _G.GetCVar = savedGlobals.Minimap, savedGlobals.GetCVar
    end)

    local function ObjectiveLines()
        local lines = {}
        for _, row in ipairs(GameTooltip.questOrder[1]) do
            for text in pairs(row) do
                lines[text] = true
            end
        end
        return lines
    end

    local function RenderObjectiveLines()
        MapIconTooltip.ShowOnTooltip(icon, GameTooltip)
        return ObjectiveLines()
    end

    it("shows nothing for an icon faded out to nothing", function()
        icon.texture.GetVertexColor = function() return 1, 1, 1, 0 end
        GameTooltip.Show = spy.new(function() end)

        MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

        assert.spy(GameTooltip.Show).was.not_called()
    end)

    it("replaces another owner's tooltip at once, such as a quest area's", function()
        now = 0.01
        GameTooltip.IsShown = function() return true end
        GameTooltip.SetOwner = spy.new(function() end)

        MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

        assert.spy(GameTooltip.SetOwner).was.called(1)
        assert.are.equal(icon, GameTooltip.SetOwner.calls[1].refs[2])
    end)

    it("uses accepted native text without appending counts or stripping punctuation", function()
        cached[1] = {objectives = {[3] = {text = "9/15 Windstone Cluster."}}}

        assert.are.same({["|cFFEEEEEE9/15 Windstone Cluster."] = true}, RenderObjectiveLines())
        assert.are.equal("9/15 Windstone Cluster.", cached[1].objectives[3].text)
    end)

    it("does not invent a counter for a native action objective", function()
        objective.Type, objective.Collected, objective.Needed = "object", 1, 1
        cached[1] = {objectives = {[3] = {text = "Use Walk on Air"}}}

        assert.are.same({["|cFFEEEEEEUse Walk on Air"] = true}, RenderObjectiveLines())
    end)

    it("keeps fallback wording and punctuation with one progress counter", function()
        objective.Description = "Collect Windstone Clusters."

        assert.are.same({["|cFFEEEEEE9/15 Collect Windstone Clusters."] = true}, RenderObjectiveLines())
    end)

    it("does not borrow native text for synthetic source items", function()
        objective.IsRequiredSourceItem = true
        cached[1] = {objectives = {[3] = {text = "Unrelated native instruction"}}}

        assert.are.same({["|cFFEEEEEE9/15 Windstone Cluster"] = true}, RenderObjectiveLines())
    end)

    it("retains spell-item fallback when there is no native row", function()
        objective.Type = "spell"
        objective.spawnList = {[10] = {ItemId = 25}}
        icon.data.ObjectiveTargetId = 10

        assert.are.same({["|cFFEEEEEESpell item"] = true}, RenderObjectiveLines())
    end)

    it("replaces remote counters without changing the local row", function()
        cached[1] = {objectives = {[3] = {text = "Windstone Cluster: 9/15"}}}
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 3, required = 15}}} end

        assert.are.same({
            ["|cFFEEEEEEWindstone Cluster: 9/15 (|cFFFFFFFFLocal Fullname|r|cFFEEEEEE)|r"] = true,
            ["|cFFEEEEEEWindstone Cluster: 3/15 (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true,
        }, RenderObjectiveLines())
        assert.are.equal("Windstone Cluster: 9/15", cached[1].objectives[3].text)
    end)

    it("keeps local and remote optional counters separate without duplicating progress", function()
        _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (Optional)"
        cached[1] = {objectives = {[3] = {text = "Wolf slain: 2/5 (Optional)"}}}
        objective.Description = QuestieLoader:ImportModule("QuestieLib").GetFullObjectiveText(cached[1].objectives[3].text)
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 3, required = 5}}} end

        assert.are.same({
            ["|cFFEEEEEEWolf slain: 2/5 (Optional) (|cFFFFFFFFLocal Fullname|r|cFFEEEEEE)|r"] = true,
            ["|cFFEEEEEEWolf slain: 3/5 (Optional) (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true,
        }, RenderObjectiveLines())
        assert.are.equal("Wolf slain (Optional)", objective.Description)
        assert.are.equal("Wolf slain: 2/5 (Optional)", cached[1].objectives[3].text)
    end)

    it("replaces French party progress without duplicating the local counter or dropping the suffix", function()
        _G.QUEST_MONSTERS_KILLED = "%1$s\194\160: %2$d/%3$d |4personnage tué:personnages tués;"
        _G.OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (optionnel)"
        local nativeText = "Vide-gousset défias\194\160: 2/5 personnages tués (optionnel)"
        cached[1] = {objectives = {[3] = {text = nativeText}}}
        objective.Type, objective.Collected, objective.Needed = "monster", 2, 5
        objective.Description = QuestieLoader:ImportModule("QuestieLib").GetFullObjectiveText(nativeText)
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 3, required = 5}}} end

        assert.are.same({
            ["|cFFEEEEEEVide-gousset défias\194\160: 2/5 personnages tués (optionnel) (|cFFFFFFFFLocal Fullname|r|cFFEEEEEE)|r"] = true,
            ["|cFFEEEEEEVide-gousset défias\194\160: 3/5 personnages tués (optionnel) (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true,
        }, RenderObjectiveLines())
        assert.are.equal(nativeText, cached[1].objectives[3].text)
    end)

    it("does not show local counters as remote progress when party counts are missing", function()
        cached[1] = {objectives = {[3] = {text = "Windstone Cluster: 9/15"}}}
        QuestieComms.GetQuest = function() return {Bob = {[3] = {}}} end

        assert.are.same({
            ["|cFFEEEEEEWindstone Cluster: 9/15 (|cFFFFFFFFLocal Fullname|r|cFFEEEEEE)|r"] = true,
            ["|cFFedededWindstone Cluster (|cFFFFFFFFBob|r|cFFededed)|r"] = true,
        }, RenderObjectiveLines())
    end)

    it("should not list the objectives of a quest that left the quest log before its icon was removed", function()
        local update = spy.new(function() end)
        objective.Update = update
        ActiveQuests.Remove(1)

        MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

        assert.is_nil(GameTooltip.questOrder[1])
        assert.spy(update).was.not_called()
    end)

    it("should not list the objectives of a quest that left the quest log for the icons it is given", function()
        local update = spy.new(function() end)
        objective.Update = update
        ActiveQuests.Remove(1)

        -- A minimap path, a quest area and a refresh list their icons without looking around them.
        MapIconTooltip.ShowForIcons(icon, {icon}, GameTooltip)

        assert.is_nil(GameTooltip.questOrder[1])
        assert.spy(update).was.not_called()
    end)

    it("should list the objectives of a party member's quest the player does not have", function()
        objective.IsPartyObjective = true
        objective.NativeText = "9/15 Windstone Cluster"
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 0, required = 15}}} end
        ActiveQuests.Remove(1)

        assert.is_not_nil(next(RenderObjectiveLines()))
    end)

    it("uses loaded party-only native wording with remote progress and no local row", function()
        objective.IsPartyObjective = true
        objective.NativeText = "9/15 Windstone Cluster"
        objective.Needed, objective.Collected = nil, nil
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 0, required = 15}}} end

        assert.are.same({["|cFFEEEEEE0/15 Windstone Cluster (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true}, RenderObjectiveLines())
        assert.are.equal("9/15 Windstone Cluster", objective.NativeText)
    end)

    it("ignores a local cached row at the same index for a party-only objective", function()
        -- The local player has the same quest ID cached with a different objective at index 3.
        cached[1] = {objectives = {[3] = {text = "1/1 Local objective"}}}
        objective.IsPartyObjective = true
        objective.NativeText = "9/15 Windstone Cluster"
        objective.Needed, objective.Collected = nil, nil
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 0, required = 15}}} end

        assert.are.same({["|cFFEEEEEE0/15 Windstone Cluster (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true}, RenderObjectiveLines())
    end)

    it("keeps remote fallback for an instruction without a recognized counter", function()
        objective.IsPartyObjective = true
        objective.NativeText = "Use Walk on Air"
        objective.Description = "Use Walk on Air"
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 0, required = 1}}} end

        assert.are.same({["|cFFEEEEEE0/1 Use Walk on Air (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true}, RenderObjectiveLines())
    end)
    it("should show a party member's event objective without a counter", function()
        objective.IsPartyObjective = true
        objective.Type = "event"
        objective.NativeText = nil
        objective.Description = "Question Reethe with Ogron"
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 0, required = 1}}} end

        assert.are.same({["|cFFEEEEEEQuestion Reethe with Ogron (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true}, RenderObjectiveLines())
    end)

    it("should mark a party member's fulfilled event objective as complete without a counter", function()
        objective.IsPartyObjective = true
        objective.Type = "event"
        objective.NativeText = nil
        objective.Description = "Question Reethe with Ogron"
        QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 1, required = 1}}} end

        assert.are.same({["|cFFEEEEEEQuestion Reethe with Ogron (Complete) (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true}, RenderObjectiveLines())
    end)

    describe("RefreshQuest", function()
        local QuestieFrame, originalReset, owner

        local function ListedText()
            local text = {}
            for _, row in ipairs(GameTooltip.questOrder[1]) do
                for line in pairs(row) do
                    text[#text + 1] = line
                end
            end
            return table.concat(text, "\n")
        end

        before_each(function()
            QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
            originalReset = QuestieFrame.ResetHoverHighlights
            QuestieFrame.ResetHoverHighlights = spy.new(function() end)
            owner = nil
            GameTooltip.IsShown = function() return true end
            GameTooltip.SetOwner = spy.new(function(_, frame) owner = frame end)
            GameTooltip.IsOwned = function(_, frame) return owner == frame end
            GameTooltip.GetAnchorType = function() return "ANCHOR_CURSOR" end
            objective.IsPartyObjective = true
            QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 3, required = 15}}} end
            MapIconTooltip.ShowOnTooltip(icon, GameTooltip)
        end)

        after_each(function()
            QuestieFrame.ResetHoverHighlights = originalReset
        end)

        it("should show the open tooltip again with the changed progress of a listed quest", function()
            assert.is_truthy(ListedText():find("3/15", 1, true))
            QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 4, required = 15}}} end

            -- Within the throttle of the tooltip's own show
            MapIconTooltip.RefreshQuest(1)

            assert.is_truthy(ListedText():find("4/15", 1, true))
            assert.spy(GameTooltip.SetOwner).was.called(2)
            assert.are.equal(icon, owner)
        end)

        it("drops a nearby party instruction while its buttons are still queued for removal", function()
            local extra = {IsPartyObjective = true, Description = "Use the trap", Update = function() end}
            local nearby = {
                x = icon.x, y = icon.y, AreaID = icon.AreaID, texture = icon.texture,
                data = {Id = 1, Type = "object", ObjectiveIndex = 65, ObjectiveData = extra},
            }
            pins.EnumerateWorldMapIcons = function() return pairs({[icon] = true, [nearby] = true}) end
            -- RefreshQuest reuses the icons listed when the tooltip opened.
            now = now + 1
            MapIconTooltip.ShowOnTooltip(icon, GameTooltip)
            assert.matches("Use the trap", ListedText(), 1, true)

            extra.PendingRemoval = true
            MapIconTooltip.RefreshQuest(1)

            assert.is_nil(ListedText():find("Use the trap", 1, true))
            assert.matches("Windstone Cluster", ListedText(), 1, true)
            assert.are.equal(icon, owner)
        end)

        it("should keep the hover's highlights when showing again", function()
            MapIconTooltip.RefreshQuest(1)

            assert.spy(GameTooltip.SetOwner).was.called(2)
            assert.spy(QuestieFrame.ResetHoverHighlights).was.not_called()
        end)

        it("should show the tooltip again where it was anchored, such as beside the gamepad cursor", function()
            local anchor = "ANCHOR_RIGHT"
            GameTooltip.GetAnchorType = function() return anchor end
            GameTooltip.SetOwner = function(_, frame, newAnchor) owner, anchor = frame, newAnchor end
            GameTooltip.SetAnchorType = function(_, newAnchor) anchor = newAnchor end
            QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 4, required = 15}}} end

            MapIconTooltip.RefreshQuest(1)

            assert.is_truthy(ListedText():find("4/15", 1, true))
            assert.are.equal("ANCHOR_RIGHT", anchor)
        end)

        it("should leave a tooltip alone that does not list the quest", function()
            MapIconTooltip.RefreshQuest(2)

            assert.spy(GameTooltip.SetOwner).was.called(1)
            assert.spy(QuestieFrame.ResetHoverHighlights).was.not_called()
        end)

        describe("for a hovered patrol path", function()
            local pathTooltip, minimap, pathOwner

            before_each(function()
                minimap = {}
                pathOwner = nil
                pathTooltip = {
                    IsShown = function() return true end,
                    SetOwner = spy.new(function(_, frame) pathOwner = frame end),
                    IsOwned = function(_, frame) return pathOwner == frame end,
                    GetAnchorType = function() return "ANCHOR_CURSOR" end,
                    SetFrameStrata = function() end,
                    Show = function() end,
                }
                MapIconTooltip.ShowForIcons(minimap, {icon}, pathTooltip)
            end)

            it("should show the tooltip again with its own owner, icons and the changed progress", function()
                QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 4, required = 15}}} end

                MapIconTooltip.RefreshQuest(1)

                assert.spy(pathTooltip.SetOwner).was.called(2)
                assert.are.equal(minimap, pathOwner)
                local text = {}
                for _, row in ipairs(pathTooltip.questOrder[1]) do
                    for line in pairs(row) do
                        text[#text + 1] = line
                    end
                end
                assert.is_truthy(table.concat(text, "\n"):find("4/15", 1, true))
            end)

            it("should leave the tooltip alone when it was closed", function()
                pathTooltip.IsShown = function() return false end

                MapIconTooltip.RefreshQuest(1)

                assert.spy(pathTooltip.SetOwner).was.called(1)
            end)

            it("should not list an icon again that was reused for another quest since", function()
                local other = {
                    x = 90, y = 10, AreaID = 2,
                    texture = {GetVertexColor = function() return 1, 1, 1, 1 end, SetVertexColor = function() end},
                    data = {Id = 2, Type = "item", ObjectiveIndex = 3, ObjectiveData = objective, Name = "Windstone"},
                }
                MapIconTooltip.ShowForIcons(minimap, {icon, other}, pathTooltip)
                assert.is_not_nil(pathTooltip.questOrder[2])
                other.data = {Id = 3, Type = "item", ObjectiveIndex = 3, ObjectiveData = objective, Name = "Windstone"}

                MapIconTooltip.RefreshQuest(1)

                assert.is_not_nil(pathTooltip.questOrder[1])
                assert.is_nil(pathTooltip.questOrder[2])
                assert.is_nil(pathTooltip.questOrder[3])
            end)

            it("should leave the tooltip alone when its icon was reused for another quest", function()
                icon.data = {Id = 2, Type = "item", ObjectiveIndex = 3, ObjectiveData = objective, Name = "Windstone"}

                MapIconTooltip.RefreshQuest(1)

                assert.spy(pathTooltip.SetOwner).was.called(1)
                assert.spy(QuestieFrame.ResetHoverHighlights).was.not_called()
            end)

            it("should leave the tooltip alone when another frame took it over", function()
                pathOwner = {}

                MapIconTooltip.RefreshQuest(1)

                assert.spy(pathTooltip.SetOwner).was.called(1)
            end)

            it("should leave the tooltip alone when it does not list the quest", function()
                MapIconTooltip.RefreshQuest(2)

                assert.spy(pathTooltip.SetOwner).was.called(1)
            end)

            it("should keep showing an icon that is faded out, which a hovered path shows whatever its fade", function()
                icon.texture.GetVertexColor = function() return 1, 1, 1, 0 end

                MapIconTooltip.RefreshQuest(1)

                assert.spy(pathTooltip.SetOwner).was.called(2)
            end)
        end)

        it("should show the tooltip again when the icon faded out meanwhile, which still holds it", function()
            icon.texture.GetVertexColor = function() return 1, 1, 1, 0 end

            MapIconTooltip.RefreshQuest(1)

            assert.spy(GameTooltip.SetOwner).was.called(2)
            assert.spy(QuestieFrame.ResetHoverHighlights).was.not_called()
        end)

        it("should leave the tooltip alone when the icon was reused for another quest", function()
            icon.data = {Id = 2, Type = "item", ObjectiveIndex = 3, ObjectiveData = objective, Name = "Windstone"}

            MapIconTooltip.RefreshQuest(1)

            assert.spy(GameTooltip.SetOwner).was.called(1)
            assert.spy(QuestieFrame.ResetHoverHighlights).was.not_called()
        end)

        it("should leave the tooltip alone when the icon was unloaded", function()
            icon.data = nil

            MapIconTooltip.RefreshQuest(1)

            assert.spy(GameTooltip.SetOwner).was.called(1)
        end)

        it("should leave the tooltip alone when it was closed", function()
            GameTooltip.IsShown = function() return false end

            MapIconTooltip.RefreshQuest(1)

            assert.spy(GameTooltip.SetOwner).was.called(1)
        end)
    end)

    describe("around a spot", function()
        local shown

        before_each(function()
            shown = {}
            pins.EnumerateWorldMapIcons = function()
                local i = 0
                return function()
                    i = i + 1
                    return shown[i]
                end
            end
        end)

        local function Icon(name, x, y, areaId, alpha)
            return {name = name, x = x, y = y, AreaID = areaId, texture = {a = alpha or 1}, data = {}}
        end

        local function Names(icons)
            local names = {}
            for i, listed in ipairs(icons) do names[i] = listed.name end
            return names
        end

        it("names everything an icon stands for under its objective line, such as each NPC of a quest area", function()
            icon.data.Names = {"Windstone", "Boulder"}
            MapIconTooltip.ShowForIcons({}, {icon}, GameTooltip)
            local names
            for _, row in ipairs(GameTooltip.questOrder[1]) do
                for _, rowNames in pairs(row) do names = rowNames end
            end
            assert.are.same({Windstone = true, Boulder = true}, names)
        end)

        it("lists the visible icons of the spot's zone within the shown map's cluster distance", function()
            local hovered = Icon("hovered", 50, 50, 1, 0)
            local hidden = Icon("hidden", 50, 50, 1)
            hidden.hidden = true
            shown = {Icon("near", 50.5, 50.9, 1), Icon("far", 52, 50, 1), Icon("other zone", 50, 50, 2), hidden,
                Icon("faded", 50, 50, 1, 0), hovered}
            assert.are.same({"near", "hovered"}, Names(MapIconTooltip.IconsNear(false, 1, 50, 50, hovered)))

            _G.C_Map = {GetMapInfo = function() return {mapType = 2} end} -- A continent clusters wider.
            assert.are.same({"near", "far"}, Names(MapIconTooltip.IconsNear(false, 1, 50, 50)))
        end)

        it("reports a shown icon without data once, as hovering areas looks on every move", function()
            local savedError, reported = Questie.Error, spy.new(function() end)
            Questie.Error = reported
            shown = {{x = 50, y = 50, AreaID = 1, texture = {a = 1}}}
            MapIconTooltip.IconsNear(false, 1, 50, 50)
            MapIconTooltip.IconsNear(false, 1, 50, 50)
            Questie.Error = savedError
            assert.spy(reported).was.called(1)
        end)

        it("lists minimap icons within a distance shrinking as the minimap zooms in", function()
            _G.GetCVar = function(name) return name == "minimapInsideZoom" and "3" or "0" end
            local zoom = 0
            _G.Minimap = {GetZoom = function() return zoom end, SetZoom = function() end}
            local near, far = Icon("near", 50.4, 50, 1), Icon("far", 50.6, 50, 1)
            pins.activeMinimapPins = {[near] = true, [far] = true}
            assert.are.same({"near"}, Names(MapIconTooltip.IconsNear(true, 1, 50, 50)))
            zoom = 1
            assert.are.same({}, Names(MapIconTooltip.IconsNear(true, 1, 50, 50)))
        end)

        it("lists the areas beneath a hovered icon after the icons around it, each once", function()
            local beneath = Icon("beneath", 70, 70, 1)
            shown = {icon}
            local QuestiePolygon = QuestieLoader:ImportModule("QuestiePolygon")
            QuestiePolygon.AreaIconsAt = function(hovered)
                assert.are.equal(icon, hovered)
                return {icon, beneath}
            end
            MapIconTooltip.ShowForIcons = spy.new(function() end)

            MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

            local listed = MapIconTooltip.ShowForIcons.calls[1].refs[2]
            assert.are.equal(2, #listed)
            assert.are.equal(icon, listed[1])
            assert.are.equal(beneath, listed[2])
        end)
    end)

    describe("order", function()
        local rendered, questLevels

        before_each(function()
            rendered, questLevels = {}, {}
            local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
            QuestieLib.GetEffectiveQuestLevel = function(questId) return questLevels[questId], 0 end
            QuestieLib.GetColoredQuestName = function(_, questId) return "Quest " .. questId end
            QuestieLoader:ImportModule("QuestieReputation").GetReputationReward = function() return {} end
            QuestieLoader:ImportModule("TooltipLayout").CreateRows = function()
                local function Add(_, text) rendered[#rendered + 1] = text end
                return {AddLine = Add, AddDoubleLine = Add}
            end
        end)

        ---@return number? row Where the first row containing text was rendered.
        local function RowOf(text)
            for row, line in ipairs(rendered) do
                if line:find(text, 1, true) then return row end
            end
        end

        -- An icon of another quest, where the hovered icon is.
        local function QuestIcon(questId, type)
            return {x = 50, y = 50, AreaID = 1, texture = icon.texture,
                data = {Id = questId, Type = type, ObjectiveIndex = 3, ObjectiveData = objective, Name = "Windstone", QuestData = {}}}
        end

        it("ends a quest area marker's own tooltip with what clicking it does", function()
            local QuestiePolygon = QuestieLoader:ImportModule("QuestiePolygon")
            QuestiePolygon.ClickHint = function(owner) return owner == icon and "Click to hide areas" or nil end
            local savedColorize = Questie.Colorize
            Questie.Colorize = function(_, text, color) return color .. ":" .. text end

            MapIconTooltip.ShowForIcons(icon, {icon}, GameTooltip)
            assert.are.equal("gray:Click to hide areas", rendered[#rendered])
            rendered = {}
            MapIconTooltip.ShowForIcons({}, {icon}, GameTooltip)
            Questie.Colorize = savedColorize
            assert.is_nil(RowOf("Click to hide areas"))
        end)

        it("lists a giver's quests by level, low to high", function()
            questLevels = {[1] = 1, [10] = 30, [11] = 5, [12] = 18}

            local hovered = QuestIcon(10, "complete")

            MapIconTooltip.ShowForIcons({}, {hovered, QuestIcon(11, "complete"), QuestIcon(12, "complete")}, GameTooltip)

            assert.is_true(RowOf("Quest 11") < RowOf("Quest 12"))
            assert.is_true(RowOf("Quest 12") < RowOf("Quest 10"))
        end)

        it("lists active quests' objectives by level, low to high", function()
            questLevels = {[1] = 20, [2] = 5}

            MapIconTooltip.ShowForIcons({}, {icon, QuestIcon(2, "item")}, GameTooltip)

            assert.is_true(RowOf("Quest 2") < RowOf("Quest 1"))
        end)
    end)

    describe("for given icons", function()
        -- A tooltip frame acting like GameTooltip: the last SetOwner holds it until it hides.
        local function HoldingTooltip()
            local tooltip = {}
            function tooltip:SetOwner(frame, anchor, x, y) self.holder, self.anchor, self.offset = frame, anchor, {x, y} end
            function tooltip:IsOwned(frame) return self.holder == frame end
            function tooltip:IsShown() return self.holder ~= nil end
            function tooltip:GetAnchorType() return self.anchor end
            function tooltip:ClearLines() end
            function tooltip:SetFrameStrata() end
            function tooltip:Show() end
            tooltip.Hide = spy.new(function(self) self.holder = nil end)
            return tooltip
        end

        it("starts the icons' own objective lines with their area colour, not party lines", function()
            cached[1] = {objectives = {[3] = {text = "Windstone Cluster: 9/15"}}}
            QuestieComms.GetQuest = function() return {Bob = {[3] = {fulfilled = 3, required = 15}}} end
            QuestieLoader:ImportModule("QuestiePolygon").ObjectiveSwatch = function(swatched)
                assert.are.equal(icon, swatched)
                return "[area] "
            end

            MapIconTooltip.ShowForIcons({}, {icon}, GameTooltip)

            assert.are.same({
                ["[area] |cFFEEEEEEWindstone Cluster: 9/15 (|cFFFFFFFFLocal Fullname|r|cFFEEEEEE)|r"] = true,
                ["|cFFEEEEEEWindstone Cluster: 3/15 (|cFFFFFFFFBob|r|cFFEEEEEE)|r"] = true,
            }, ObjectiveLines())
        end)

        it("lists them wherever they are and however faded, for the frame given", function()
            local tooltip = HoldingTooltip()
            _G.Minimap = {}
            -- HereBeDragons shows neither minimap icon, and the second is faded out, in another zone.
            local faraway = {
                x = 90, y = 10, AreaID = 2, miniMapIcon = true,
                texture = {a = 0, GetVertexColor = function() return 1, 1, 1, 0 end},
                data = {Id = 2, Type = "item", ObjectiveIndex = 3, ObjectiveData = objective, Name = "Windstone"},
            }

            MapIconTooltip.ShowForIcons(_G.Minimap, {icon, faraway}, tooltip)

            assert.are.equal(_G.Minimap, MapIconTooltip.GetOwner(tooltip))
            assert.is_not_nil(tooltip.questOrder[1])
            assert.is_not_nil(tooltip.questOrder[2])
        end)

        it("releases only the tooltip shown for its owner", function()
            local tooltip = HoldingTooltip()
            local area, other = {}, {}

            -- A map icon tooltip shown since for another frame stays.
            MapIconTooltip.ShowForIcons(area, {icon}, tooltip)
            MapIconTooltip.ShowForIcons(other, {icon}, tooltip)
            MapIconTooltip.Release(area, tooltip)
            assert.spy(tooltip.Hide).was.not_called()
            assert.are.equal(other, MapIconTooltip.GetOwner(tooltip))

            MapIconTooltip.Release(other, tooltip)
            assert.spy(tooltip.Hide).was.called(1)
            assert.is_nil(MapIconTooltip.GetOwner(tooltip))

            -- Another addon's tooltip for the same frame is not a map icon tooltip.
            tooltip:SetOwner(area, "ANCHOR_CURSOR")
            MapIconTooltip.Release(area, tooltip)
            assert.spy(tooltip.Hide).was.called(1)
            assert.are.equal(area, tooltip.holder)
        end)

        it("stops counting a tooltip another frame took, and leaves that frame's tooltip alone", function()
            local tooltip = HoldingTooltip()
            local area, pin = {}, {}
            MapIconTooltip.ShowForIcons(area, {icon}, tooltip)

            -- A Blizzard pin takes the tooltip. The tracker's own `_owner` field means nothing here.
            tooltip:SetOwner(pin, "ANCHOR_RIGHT")
            tooltip._owner = area
            assert.is_nil(MapIconTooltip.GetOwner(tooltip))
            MapIconTooltip.Redraw()
            MapIconTooltip.Release(area, tooltip)

            assert.spy(tooltip.Hide).was.not_called()
            assert.are.equal(pin, tooltip.holder)
        end)

        it("redraws every tooltip its owner still holds, at the same anchor and offset", function()
            local mapTooltip, gamepadTooltip, endedTooltip = HoldingTooltip(), HoldingTooltip(), HoldingTooltip()
            local ended = {}
            MapIconTooltip.ShowForIcons(icon, {icon}, mapTooltip)
            MapIconTooltip.ShowForIcons(icon, {icon}, gamepadTooltip)
            -- The gamepad's tooltip sits beside its cursor.
            gamepadTooltip:SetOwner(icon, "ANCHOR_RIGHT")
            MapIconTooltip.ShowForIcons(ended, {icon}, endedTooltip)
            MapIconTooltip.Release(ended, endedTooltip)
            local rendered = {}
            QuestieLoader:ImportModule("TooltipLayout").Render = function(_, tooltip) rendered[tooltip] = true end

            MapIconTooltip.Redraw()

            assert.are.same({[mapTooltip] = true, [gamepadTooltip] = true}, rendered)
            assert.are.equal("ANCHOR_CURSOR_RIGHT", mapTooltip.anchor)
            assert.are.same({5, 2}, mapTooltip.offset)
            assert.are.equal("ANCHOR_RIGHT", gamepadTooltip.anchor)
            assert.are.same({}, gamepadTooltip.offset)
            assert.are.equal(icon, gamepadTooltip.holder)
        end)
    end)

    describe("manual icons", function()
        local rendered

        before_each(function()
            rendered = {}
            QuestieLoader:ImportModule("TooltipLayout").CreateRows = function()
                local function Add(_, text) rendered[#rendered + 1] = text end
                return {AddLine = Add, AddDoubleLine = Add}
            end
        end)

        local function ManualIcon(id, title)
            return {x = 50, y = 50, AreaID = 1, texture = icon.texture,
                data = {Id = id, id = id, Type = "manual", Name = title, ManualTooltipData = {Title = title, Body = {}}}}
        end

        it("should list every manual icon at the hovered location", function()
            local hovered = ManualIcon(1, "Anvil")

            MapIconTooltip.ShowForIcons(hovered, {hovered, ManualIcon(2, "Forge"), ManualIcon(3, "Innkeeper")}, GameTooltip)

            local titles = {}
            for _, line in ipairs(rendered) do
                if line == "Anvil" or line == "Forge" or line == "Innkeeper" then titles[#titles + 1] = line end
            end
            assert.are_same({"Anvil", "Forge", "Innkeeper"}, titles)
        end)

        it("should list manual icons with the same title separately", function()
            local hovered = ManualIcon(1, "Copper Vein (Object)")

            MapIconTooltip.ShowForIcons(hovered, {hovered, ManualIcon(2, "Copper Vein (Object)")}, GameTooltip)

            local titles = 0
            for _, line in ipairs(rendered) do
                if line == "Copper Vein (Object)" then titles = titles + 1 end
            end
            assert.are.equal(2, titles)
        end)
    end)

    describe("giver of a starting item", function()
        local rendered

        before_each(function()
            rendered = {}
            local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
            QuestieLib.GetColoredQuestName = function(_, questId) return "Quest " .. questId end
            QuestieLoader:ImportModule("QuestieReputation").GetReputationReward = function() return {} end
            QuestieLoader:ImportModule("TooltipLayout").CreateRows = function()
                local function Add(_, text) rendered[#rendered + 1] = text end
                return {AddLine = Add, AddDoubleLine = Add}
            end
            -- An available quest's tag asks what kind of quest it is
            QuestieLoader:ImportModule("QuestieEvent").activeQuests = {}
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            QuestieDB.IsWeeklyQuest = function() return false end
            QuestieDB.IsMonthlyQuest = function() return false end
            QuestieDB.IsDailyQuest = function() return false end
            QuestieDB.IsRepeatable = function() return false end
        end)

        ---Shows the tooltip of one giver's icons, one icon per quest.
        ---@param ... table The icon data fields of each icon besides the giver and quest, like DropperRank
        local function ShowGiver(...)
            local icons = {}
            for i, fields in ipairs({...}) do
                local data = {Id = 10 + i, Type = "available", Name = "Blackmoss the Fetid", QuestData = {}}
                for key, value in pairs(fields) do data[key] = value end
                icons[i] = {x = 50, y = 50, AreaID = 1, texture = icon.texture, data = data}
            end
            MapIconTooltip.ShowForIcons({}, icons, GameTooltip)
        end

        ---@return string? line The rendered line naming the giver.
        local function GiverLine()
            for _, line in ipairs(rendered) do
                if line:find("Blackmoss the Fetid", 1, true) then return line end
            end
        end

        it("should mark a rare or a rare elite killed for the item with a silver dragon", function()
            for _, rank in ipairs({4, 2}) do
                rendered = {}
                ShowGiver({DropperRank = rank})

                assert.is_truthy(GiverLine():find("nameplates-icon-elite-silver", 1, true), "rank " .. rank)
            end
        end)

        it("should mark an elite or a boss killed for the item with a gold dragon", function()
            for _, rank in ipairs({1, 3}) do
                rendered = {}
                ShowGiver({DropperRank = rank})

                assert.is_truthy(GiverLine():find("nameplates-icon-elite-gold", 1, true), "rank " .. rank)
            end
        end)

        it("should leave a normal monster killed for the item unmarked", function()
            ShowGiver({DropperRank = 0})

            assert.are.equal("Blackmoss the Fetid", GiverLine())
        end)

        it("should leave a giver without a dropper rank unmarked", function()
            ShowGiver({})

            assert.are.equal("Blackmoss the Fetid", GiverLine())
        end)

        it("should mark a giver when only one of its quests comes from killing it, whichever icon comes first", function()
            ShowGiver({DropperRank = 4}, {})
            assert.is_truthy(GiverLine():find("nameplates-icon-elite-silver", 1, true))

            rendered = {}
            ShowGiver({}, {DropperRank = 4})
            assert.is_truthy(GiverLine():find("nameplates-icon-elite-silver", 1, true))
        end)

        it("should leave a monster inside a dungeon unmarked, as nearly all of them are elite", function()
            ShowGiver({DropperRank = 1, StarterInDungeon = true})

            assert.are.equal("Blackmoss the Fetid", GiverLine())
        end)
    end)
      
    describe("next in chain", function()
        local rendered

        before_each(function()
            rendered = {}
            _G.IsShiftKeyDown = function() return true end
            Questie.db.profile.enableTooltipsNextInChain = true
            Questie.db.profile.enableTooltipsNextInChainOnActiveQuests = true
            QuestieLoader:ImportModule("QuestieLib").GetColoredQuestName = function(_, questId) return "Quest " .. questId end
            QuestieLoader:ImportModule("QuestXP").GetQuestRewardMoney = function() return 0 end
            QuestieLoader:ImportModule("QuestieReputation").GetReputationReward = function() return {} end
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = {}
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            QuestieDB.GetCreatureLevels = function() return {} end
            -- Quest 1 is followed by quest 5, the end of its chain
            QuestieDB.QueryQuestSingle = function(questId, key)
                if key == "nextQuestInChain" then
                    return questId == 1 and 5 or 0
                end
            end
            -- The player's next quest is the one nextQuestInChain names
            QuestieDB.GetNextQuestInChain = function(questId) return QuestieDB.QueryQuestSingle(questId, "nextQuestInChain") end
            QuestieDB.DoableStates = {AVAILABLE = 0, WRONG_RACE = 6, WRONG_CLASS = 8, PROFESSION_SPECIALIZATION = 17, PROFESSION_MISSING = 29}
            QuestieDB.IsDoableVerbose = function() return "", true, QuestieDB.DoableStates.AVAILABLE end
            -- A row added with AddLine is its text, one added with AddDoubleLine is its left and right text.
            QuestieLoader:ImportModule("TooltipLayout").CreateRows = function()
                return {
                    AddLine = function(_, text) rendered[#rendered + 1] = text end,
                    AddDoubleLine = function(_, left, right) rendered[#rendered + 1] = {left, right} end,
                }
            end
        end)

        it("should list the next quests of an active quest below its objectives with Shift", function()
            MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

            assert.are_same({
                "Quest 1",
                "|cFFDDDDDDWindstone",
                "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
                "|TInterface\\Addons\\Questie\\Icons\\nextquest.blp:16:16:2:0|tNext in chain: ",
                {"Quest 5", ""},
            }, rendered)
        end)

        it("should not list the next quests of an active quest without Shift", function()
            _G.IsShiftKeyDown = function() return false end

            MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

            assert.are_same({
                {"Quest 1", "(Hold Shift)"},
                "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
            }, rendered)
        end)

        it("should not list the next quests of an active quest when the option is off", function()
            Questie.db.profile.enableTooltipsNextInChainOnActiveQuests = false

            MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

            assert.are_same({
                "Quest 1",
                "|cFFDDDDDDWindstone",
                "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
            }, rendered)
        end)

        it("should not list the next quests of an active quest when next in chain is off", function()
            Questie.db.profile.enableTooltipsNextInChain = false

            MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

            assert.are_same({
                "Quest 1",
                "|cFFDDDDDDWindstone",
                "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
            }, rendered)
        end)

        it("should keep listing the next quests of a giver's quest when the option for active quests is off", function()
            Questie.db.profile.enableTooltipsNextInChainOnActiveQuests = false
            local giver = {x = 50, y = 50, AreaID = 1, texture = icon.texture,
                data = {Id = 1, Type = "complete", ObjectiveIndex = 0, Name = "Giver", QuestData = {}}}

            -- The objective icon of quest 1 is at the same spot, so its objectives follow the giver.
            MapIconTooltip.ShowForIcons({}, {giver, icon}, GameTooltip)

            assert.are_same({
                "Giver",
                {"Quest 1", "(Complete)"},
                "|TInterface\\Addons\\Questie\\Icons\\nextquest.blp:16:16:2:0|tNext in chain: ",
                {"Quest 5", ""},
                " ",
                {"Quest 1", "(Active)"},
                "|cFFDDDDDDWindstone",
                "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
            }, rendered)
        end)

        describe("with a next quest the player cannot take", function()
            local DoableStates

            ---Mocks the quest data the chain is walked through.
            ---@param quests table<QuestId, table> Quest fields by quest ID, and `reason`, what IsDoableVerbose returns for it,
            ---and `alternative`, the player's quest QuestieDB.GetNextQuestInChain gives in its place
            local function GivenQuests(quests)
                local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
                QuestieDB.QueryQuestSingle = function(questId, key)
                    local quest = quests[questId] or {}
                    if key == "nextQuestInChain" then return quest.nextQuestInChain or 0 end
                    return quest[key]
                end
                QuestieDB.GetNextQuestInChain = function(questId)
                    local nextQuestId = (quests[questId] or {}).nextQuestInChain or 0
                    return (quests[nextQuestId] or {}).alternative or nextQuestId
                end
                QuestieDB.IsDoableVerbose = function(questId)
                    return "", true, (quests[questId] or {}).reason or DoableStates.AVAILABLE
                end
            end

            before_each(function()
                DoableStates = QuestieLoader:ImportModule("QuestieDB").DoableStates
            end)

            it("should continue the chain with the player's alternative", function()
                GivenQuests({
                    [1] = {nextQuestInChain = 5},
                    [5] = {alternative = 8, reason = DoableStates.WRONG_CLASS},
                    [8] = {nextQuestInChain = 9},
                })

                MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

                assert.are_same({
                    "Quest 1",
                    "|cFFDDDDDDWindstone",
                    "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
                    "|TInterface\\Addons\\Questie\\Icons\\nextquest.blp:16:16:2:0|tNext in chain: ",
                    {"Quest 8", ""},
                    {"Quest 9", ""},
                }, rendered)
            end)

            it("should follow the player's alternative at a later step of the chain", function()
                GivenQuests({
                    [1] = {nextQuestInChain = 5},
                    [5] = {nextQuestInChain = 6},
                    [6] = {alternative = 7, reason = DoableStates.WRONG_RACE},
                })

                MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

                assert.are_same({
                    "Quest 1",
                    "|cFFDDDDDDWindstone",
                    "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
                    "|TInterface\\Addons\\Questie\\Icons\\nextquest.blp:16:16:2:0|tNext in chain: ",
                    {"Quest 5", ""},
                    {"Quest 7", ""},
                }, rendered)
            end)

            it("should stop at it when it has no alternative for the player", function()
                GivenQuests({
                    [1] = {nextQuestInChain = 5},
                    [5] = {nextQuestInChain = 8, reason = DoableStates.WRONG_CLASS},
                })

                MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

                assert.are_same({
                    "Quest 1",
                    "|cFFDDDDDDWindstone",
                    "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
                }, rendered)
            end)

            it("should keep stopping at a missing profession", function()
                GivenQuests({
                    [1] = {nextQuestInChain = 5},
                    [5] = {nextQuestInChain = 8, reason = DoableStates.PROFESSION_MISSING},
                })

                MapIconTooltip.ShowOnTooltip(icon, GameTooltip)

                assert.are_same({
                    "Quest 1",
                    "|cFFDDDDDDWindstone",
                    "|cFFededed|cFFEEEEEE9/15 Windstone Cluster",
                }, rendered)
            end)
        end)
    end)
end)
