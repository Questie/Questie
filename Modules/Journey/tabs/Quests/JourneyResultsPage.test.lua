dofile("setupTests.lua")

describe("JourneyResultsPage", function()
    ---@type JourneyResultsPage
    local JourneyResultsPage
    local originalQuestie
    local found, names, questZones, npcZones, objectZones, itemsLoading

    local STORMWIND_CITY, ELWYNN_FOREST, WESTFALL, DARNASSUS_CITY, DUROTAR, THE_STOCKADE = 1519, 12, 40, 1657, 14, 717
    local MAGE = -161 -- A quest sort, which the class quests are listed by
    local STORMWIND, DARNASSUS, ARGENT_DAWN, STEAMWHEEDLE_CARTEL = 72, 69, 529, 169
    local ZONE_NAMES = {[ELWYNN_FOREST] = "Elwynn Forest", [WESTFALL] = "Westfall"}
    local MAP_ICON, FACTION_ICON = "Interface\\AddOns\\Questie\\Icons\\map_scroll.png", "Interface\\Icons\\INV_Shirt_GuildTabard_01"

    before_each(function()
        originalQuestie = _G.Questie
        _G.Questie = {db = {profile = WithIdSettings({})}}

        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Localization/l10n.lua")
        dofile("Modules/Journey/QuestieJourney.lua")
        local QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
        QuestieJourney.continents = {[1] = "Eastern Kingdoms", [2] = "Kalimdor", [9] = "Dungeons"}
        QuestieJourney.zones = {
            [1] = {[STORMWIND_CITY] = "Stormwind City", [ELWYNN_FOREST] = "Elwynn Forest", [WESTFALL] = "Westfall"},
            [2] = {[DARNASSUS_CITY] = "Darnassus", [DUROTAR] = "Durotar"},
            [9] = {[THE_STOCKADE] = "The Stockade"},
        }
        QuestieJourney.factionsByExpansion = {classic = {
            [STORMWIND] = "Stormwind", [DARNASSUS] = "Darnassus", [ARGENT_DAWN] = "Argent Dawn", [STEAMWHEEDLE_CARTEL] = "Steamwheedle Cartel",
        }}
        dofile("Modules/Libs/utf8.lua")
        dofile("Modules/Journey/Data/JourneyPlaces.lua")

        -- What the databases have, which QuestieSearch finds and is tested with
        found = {quest = {176, 184}, npc = {448}, object = {}, item = {2589}}
        names = {npc = {[448] = "Hogger"}, object = {[55] = "Half-eaten body"}, item = {[2589] = "Linen Cloth"}}
        dofile("Modules/Journey/Data/QuestieSearch.lua")
        local QuestieSearch = QuestieLoader:ImportModule("QuestieSearch")
        QuestieSearch.Search = function(kind, query) return query == "storm" and found[kind] or {} end
        QuestieSearch.GetName = function(kind, id) return names[kind][id] end

        questZones, npcZones, objectZones = {}, {}, {}
        local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.QueryQuestSingle = function(id, field) return field == "zoneOrSort" and questZones[id] or nil end
        QuestieDB.QueryNPCSingle = function(id, field) return field == "zoneID" and npcZones[id] or nil end
        QuestieDB.QueryObjectSingle = function(id, field) return field == "zoneID" and objectZones[id] or nil end
        -- Like the zone names, which have a name for anything
        QuestieLoader:ImportModule("ZoneDB").GetZoneName = function(zoneId) return ZONE_NAMES[zoneId] or "Unknown Zone" end
        QuestieLoader:ImportModule("ZoneDB").GetCategoryName = function(id) return id == MAGE and "Mage" or "Unknown Category" end

        -- The colors of names are tested with JourneyNameColors
        local JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
        JourneyNameColors.Npc = function(id, name) return "<hostility of " .. id .. ">" .. name end
        JourneyNameColors.Object = function(name) return "<gold>" .. name end
        itemsLoading = {}
        JourneyNameColors.Item = function(id, name, onLoaded)
            itemsLoading[id] = onLoaded
            return "<quality of " .. id .. ">" .. name
        end

        dofile("Modules/Journey/Details/JourneyLinks.lua")
        dofile("Modules/Journey/tabs/Quests/JourneyResultsPage.lua")
        JourneyResultsPage = QuestieLoader:ImportModule("JourneyResultsPage")
    end)

    after_each(function()
        _G.Questie = originalQuestie
    end)

    describe("Find", function()
        it("should list the zones and factions found first, each leading to its own tab", function()
            local groups = JourneyResultsPage.Find("storm")

            assert.are_same({value = "result zone", text = "Quests by Zone", note = "1", children = {
                {value = "zone:1519", kind = "zone", source = "zone:1519", text = "Stormwind City", note = "Eastern Kingdoms", icon = MAP_ICON},
            }}, groups[1])
            assert.are_same({value = "result faction", text = "Quests by Faction", note = "1", children = {
                {value = "faction:72", kind = "faction", source = "faction:72", text = "Stormwind", icon = FACTION_ICON},
            }}, groups[2])
        end)

        it("should only list the zones and factions of the exact name in quotes", function()
            local groups = JourneyResultsPage.Find("「Stormwind」")

            assert.are.equal("0", groups[1].note)
            assert.are_same({"faction:72"}, {groups[2].children[1].value})
        end)

        it("should list what was found in the databases after the places, by kind, with how many there are", function()
            local groups = JourneyResultsPage.Find("storm")

            assert.are_same({
                {value = "result quest", text = "Quests", note = "2", children = {{value = 176, kind = "quest"}, {value = 184, kind = "quest"}}},
                {value = "result npc", text = "NPCs", note = "1", children = {{value = 448, kind = "npc"}}},
                {value = "result object", text = "Objects", note = "0", children = {}},
                {value = "result item", text = "Items", note = "1", children = {{value = 2589, kind = "item"}}},
            }, {groups[3], groups[4], groups[5], groups[6]})
            assert.are.equal(6, #groups)
        end)
    end)

    describe("GetText", function()
        ---@return string[] texts Of an NPC, an object and an item that were found
        local function Texts()
            return {
                JourneyResultsPage.GetText({value = 448, kind = "npc"}),
                JourneyResultsPage.GetText({value = 55, kind = "object"}),
                JourneyResultsPage.GetText({value = 2589, kind = "item"}),
            }
        end

        it("should name an NPC, an object or an item in its color, like their pages do", function()
            assert.are_same({"<hostility of 448>Hogger", "<gold>Half-eaten body", "<quality of 2589>Linen Cloth"}, Texts())
        end)

        it("should show the ID of each kind only while its journey setting does", function()
            Questie.db.profile.showQuestIDs.journey = true
            assert.are_same({"<hostility of 448>Hogger", "<gold>Half-eaten body", "<quality of 2589>Linen Cloth"}, Texts())

            Questie.db.profile.showNPCIDs.tooltip, Questie.db.profile.showItemIDs.tooltip = true, true
            assert.are_same({"<hostility of 448>Hogger", "<gold>Half-eaten body", "<quality of 2589>Linen Cloth"}, Texts())

            Questie.db.profile.showNPCIDs.journey, Questie.db.profile.showItemIDs.journey = true, true
            assert.are_same({"<hostility of 448>Hogger (448)", "<gold>Half-eaten body", "<quality of 2589>Linen Cloth (2589)"}, Texts())
        end)

        it("should be drawn again with the color of an item once the client knows it", function()
            local function Redraw() end

            JourneyResultsPage.GetText({value = 2589, kind = "item"}, Redraw)

            assert.are.equal(Redraw, itemsLoading[2589])
        end)
    end)

    describe("GetTooltip", function()
        it("should show the tooltip of what was found, like its links in the details do", function()
            local shown = {}
            QuestieLoader:ImportModule("JourneyLinks").FillTooltip = function(kind, id) table.insert(shown, {kind, id}) end

            for _, node in ipairs({{value = 176, kind = "quest"}, {value = 448, kind = "npc"}, {value = 55, kind = "object"}, {value = 2589, kind = "item"}}) do
                JourneyResultsPage.GetTooltip(node)()
            end

            assert.are_same({{"quest", 176}, {"npc", 448}, {"object", 55}, {"item", 2589}}, shown)
        end)

        -- It only says what doesn't fit, like elsewhere
        it("should have none for a zone or a faction, which leads to a tab of its own", function()
            local zones = JourneyResultsPage.Find("storm")[1].children

            assert.is_nil(JourneyResultsPage.GetTooltip(zones[1]))
        end)
    end)

    describe("GetNote", function()
        it("should say in which zone a quest, an NPC or an object is", function()
            questZones[176] = WESTFALL
            npcZones[448] = ELWYNN_FOREST
            objectZones[55] = ELWYNN_FOREST

            assert.are.equal("Westfall", JourneyResultsPage.GetNote({value = 176, kind = "quest"}))
            assert.are.equal("Elwynn Forest", JourneyResultsPage.GetNote({value = 448, kind = "npc"}))
            assert.are.equal("Elwynn Forest", JourneyResultsPage.GetNote({value = 55, kind = "object"}))
        end)

        it("should say the sort of a quest that is listed by one", function()
            questZones[7] = MAGE

            assert.are.equal("Mage", JourneyResultsPage.GetNote({value = 7, kind = "quest"}))
        end)

        it("should say nothing for something without a zone", function()
            questZones[8] = 0
            npcZones[1] = 0

            assert.is_nil(JourneyResultsPage.GetNote({value = 8, kind = "quest"}))
            assert.is_nil(JourneyResultsPage.GetNote({value = 1, kind = "npc"}))
            assert.is_nil(JourneyResultsPage.GetNote({value = 2, kind = "object"}))
            assert.is_nil(JourneyResultsPage.GetNote({value = 2589, kind = "item"}))
        end)
    end)
end)
