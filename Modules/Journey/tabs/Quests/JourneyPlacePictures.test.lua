dofile("setupTests.lua")

describe("JourneyPlacePictures", function()
    local pictures, originalGetInstance, originalGetInfo

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Database/Constants.lua")
        local zoneDB = QuestieLoader:ImportModule("ZoneDB")
        zoneDB.GetParentZoneId = function(_, id)
            if id == 87 then return 12 end
            if id == 5291 then return 5042 end -- Jagged Wastes in Deepholm
            if id == 16622 then return 16593 end
        end
        zoneDB.GetUiMapIdByAreaId = function(_, id) return id == 4950 and 293 or nil end
        originalGetInstance, originalGetInfo = _G.EJ_GetInstanceForMap, _G.EJ_GetInstanceInfo
        _G.EJ_GetInstanceForMap = function(id) return id == 293 and 71 or 0 end
        _G.EJ_GetInstanceInfo = function(id) return nil, nil, nil, id == 71 and 522349 end
        dofile("Modules/Journey/tabs/Quests/JourneyPlacePictures.lua")
        pictures = QuestieLoader:ImportModule("JourneyPlacePictures")
    end)

    after_each(function()
        _G.EJ_GetInstanceForMap, _G.EJ_GetInstanceInfo = originalGetInstance, originalGetInfo
    end)

    it("uses the parent's zone icon for a subzone", function()
        assert.are_equal([[Interface\Icons\achievement_zone_elwynnforest]], pictures.GetZone(87))
        assert.is_nil(pictures.GetZone(9999))
    end)

    it("uses Zephras Isle's native zone icon", function()
        assert.are_equal([[Interface\Icons\achievement_dungeon_skywall]], pictures.GetZone(16593))
        assert.are_equal([[Interface\Icons\achievement_dungeon_skywall]], pictures.GetZone(16622))
        assert.are_equal([[Interface\Icons\achievement_dungeon_skywall]], pictures.GetZone(2521))
    end)

    it("uses Encounter Journal art when there is no bundled dungeon icon", function()
        assert.are_same({file = 522349, texCoords = {43 / 256, 131 / 256, 4 / 128, 92 / 128}}, pictures.GetDungeon(4950))
        _G.EJ_GetInstanceForMap = nil
        assert.is_nil(pictures.GetDungeon(4950))
    end)

    it("uses bundled full-sized artwork for dungeons and raids", function()
        assert.are_equal([[Interface\AddOns\Questie\Icons\Journey\Dungeons\Gnomeregan.png]], pictures.GetDungeon(721))
        assert.are_equal([[Interface\AddOns\Questie\Icons\Journey\Dungeons\Naxxramas.png]], pictures.GetDungeon(3456))
    end)

    it("uses Blizzard's built-in icons for zones and battlegrounds", function()
        assert.are_equal([[Interface\Icons\achievement_zone_mulgore_01]], pictures.GetZone(215))
        assert.are_equal([[Interface\Icons\achievement_zone_ashenvale_01]], pictures.GetZone(331))
        assert.are_equal([[Interface\Icons\achievement_zone_darnassus]], pictures.GetZone(141))
        assert.are_equal([[Interface\Icons\spell_arcane_teleportmoonglade]], pictures.GetZone(493))
        assert.are_equal(409547, pictures.GetZone(616))
        assert.are_equal([[Interface\Icons\achievement_bg_winab]], pictures.GetZone(3358))
        assert.are_equal([[Interface\Icons\achievement_bg_winav]], pictures.GetZone(2597))
        assert.are_equal([[Interface\Icons\achievement_bg_wineos]], pictures.GetZone(3820))
        assert.are_equal([[Interface\Icons\inv_misc_rune_14]], pictures.GetZone(16606))
    end)

    it("uses Blizzard icons for the expansion zones", function()
        local expected = {
            [3483] = "achievement_zone_hellfirepeninsula_01",
            [3519] = "achievement_zone_terrokar",
            [3537] = "achievement_zone_boreantundra_01",
            [5042] = "achievement_zone_deepholm",
            [5145] = "achievement_zone_vashjir",
            [5291] = "achievement_zone_deepholm",
            [5785] = "achievement_zone_jadeforest",
            [6757] = "inv_misc_pocketwatch_01",
        }
        for areaId, icon in pairs(expected) do
            assert.are_equal([[Interface\Icons\]] .. icon, pictures.GetZone(areaId))
        end
    end)

    it("uses bundled PNG artwork for the six Classic capital cities", function()
        local capitals = {
            [1497] = "Undercity", [1519] = "Stormwind", [1537] = "Ironforge",
            [1637] = "Orgrimmar", [1638] = "ThunderBluff", [1657] = "Darnassus",
        }
        for id, name in pairs(capitals) do
            assert.are_equal([[Interface\AddOns\Questie\Icons\Journey\Zones\]] .. name .. ".png", pictures.GetZone(id))
        end
    end)

    it("uses the official calendar art for holidays with a calendar texture", function()
        local sorts = QuestieLoader:ImportModule("QuestieDB").sortKeys
        assert.are_same({file = 235485, texCoords = {11 / 128, 80 / 128, 0, 69 / 128}}, pictures.GetEvent(sorts.WINTER_VEIL))
        assert.are_same({file = 235462, texCoords = {0, 91 / 128, 0, 91 / 128}}, pictures.GetEvent(sorts.HALLOWS_END))
        assert.are_equal(235465, pictures.GetEvent(sorts.PILGRIMS_BOUNTY).file)
        assert.are_equal(235465, pictures.GetEvent(sorts.HARVEST_FESTIVAL).file)
        assert.is_nil(pictures.GetEvent(sorts.AHN_QIRAJ_WAR))
        assert.is_nil(pictures.GetEvent(sorts.SPECIALTEMP))
    end)
end)
