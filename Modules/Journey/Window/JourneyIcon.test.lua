dofile("setupTests.lua")

local FakeUI = dofile("cli/testData/options/FakeUI.lua")

describe("JourneyIcon", function()
    ---@type JourneyIcon
    local JourneyIcon
    local ui
    local texture
    local globals

    local CHECKMARK = "Interface\\RaidFrame\\ReadyCheck-Ready"
    local AVAILABLE = "Interface\\Addons\\Questie\\Icons\\available.blp"
    local REPEATABLE = "Interface\\Addons\\Questie\\Icons\\repeatable.blp"
    local COLORFUL = {1, 1, 1}

    before_each(function()
        globals = {}
        for _, key in ipairs({"C_GameRules", "C_CharacterCreation", "C_CreatureInfo", "GetRaceAtlas"}) do
            globals[#globals + 1] = {key, _G[key]}
            _G[key] = nil
        end
        ui = FakeUI.Install()
        dofile("Modules/Libs/QuestieLoader.lua")
        QuestieLoader:ImportModule("LibQuestieDB").Enum = {raceMaskById = {[4] = 8, [6] = 32, [95] = 2^32, [96] = 2^33}}
        QuestieLoader:ImportModule("QuestieDB").raceKeys = {ALL_ALLIANCE = 8 + 2^32, ALL_HORDE = 32 + 2^33}
        dofile("Modules/Journey/Window/JourneyIcon.lua")
        JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
        Questie.icons = {available = AVAILABLE, repeatable = REPEATABLE}

        texture = JourneyIcon.Create(CreateFrame("Frame", nil, UIParent))
    end)

    after_each(function()
        ui.Restore()
        for _, entry in ipairs(globals) do _G[entry[1]] = entry[2] end
    end)

    local function AssertShowsCheckmark()
        assert.is_true(texture:IsShown())
        assert.are.equal(CHECKMARK, texture:GetTexture())
        assert.is_nil(texture.atlas)
        assert.is_false(texture.isDesaturated)
        assert.are_same(COLORFUL, texture.vertexColor)
    end

    local function AssertShowsHidden()
        assert.is_true(texture:IsShown())
        assert.are.equal("transmog-icon-hidden", texture.atlas)
        assert.is_true(texture.isDesaturated)
        assert.are_not_same(COLORFUL, texture.vertexColor)
    end

    ---@param expected number[] As given to SetTexCoord
    local function AssertShowsPart(expected)
        assert.are.equal(#expected, #texture.texCoord)
        for index, value in ipairs(expected) do assert.is_near(value, texture.texCoord[index], 0.001) end
    end

    it("should show a texture in its own colors", function()
        JourneyIcon.Set(texture, CHECKMARK)

        AssertShowsCheckmark()
    end)

    it("uses the character creation portrait selected by the SD or HD setting", function()
        local useSD = false
        _G.C_CreatureInfo = {GetRaceInfo = function(id)
            if id == 95 or id == 96 then return {clientFileString = "Skyborne"} end
        end}
        _G.C_GameRules = {AccountHasSDEnabled = function() return useSD end}
        _G.C_Texture = {GetAtlasInfo = function(atlas)
            return atlas:match("^raceicon%-skyborne%-[sh]d%-")
        end}
        _G.C_CharacterCreation = {
            GetRaceDataByID = function(id)
                return {createScreenIconAtlas = (useSD and "raceicon-skyborne-sd-" or "raceicon-skyborne-hd-") .. id}
            end,
        }

        local picture = JourneyIcon.GetRacePicture(95, "Skyborne")
        assert.are.equal("raceicon-skyborne-hd-95", picture.atlas)
        picture = JourneyIcon.GetRacePicture(96, "Skyborne")
        assert.are.equal("raceicon-skyborne-hd-96", picture.atlas)

        useSD = true
        assert.are.equal("raceicon-skyborne-sd-96", JourneyIcon.GetRacePicture(96, "Skyborne").atlas)
        Questie.icons.faction_alliance = "Alliance crest"
        picture = JourneyIcon.GetRacePicture(4, "NightElf")
        assert.are.equal("Interface\\Icons\\Achievement_Character_nightelf_Male", picture)
    end)

    it("uses the client's SD or HD race atlas when available", function()
        local useSD = true
        _G.C_GameRules = {AccountHasSDEnabled = function() return useSD end}
        _G.GetRaceAtlas = function(race, gender, useHD)
            return "raceicon-api-" .. race:lower() .. "-" .. (useHD and "hd" or "sd")
        end
        _G.C_Texture = {GetAtlasInfo = function(atlas)
            return atlas:match("^raceicon%-api%-") and atlas
        end}

        local picture = JourneyIcon.GetRacePicture(6, "Tauren")
        assert.are.equal("raceicon-api-tauren-sd", picture.atlas)
        assert.is_true(picture.flip)
        ui.atlases = {[picture.atlas] = {texCoord = {0.1, 0.2, 0.1, 0.5, 0.4, 0.2, 0.4, 0.5}}}
        JourneyIcon.Set(texture, picture)
        assert.are_same({0.4, 0.2, 0.4, 0.5, 0.1, 0.2, 0.1, 0.5}, texture.texCoord)

        JourneyIcon.SetPicture(texture, {atlas = picture.atlas})
        assert.are.same(ui.atlases[picture.atlas].texCoord, {texture:GetTexCoord()})

        useSD = false
        picture = JourneyIcon.GetRacePicture(4, "NightElf")
        assert.are.equal("raceicon-api-nightelf-hd", picture.atlas)
        assert.is_nil(picture.flip)
        JourneyIcon.Set(texture, picture)
        assert.are.equal("the part that is the atlas", texture.texCoord)
    end)

    it("mirrors a standalone Horde portrait in SD and clears the flip when the texture is reused", function()
        _G.C_GameRules = {AccountHasSDEnabled = function() return true end}
        JourneyIcon.SetPicture(texture, JourneyIcon.GetRacePicture(6, "Tauren"))
        assert.are.equal("Interface\\Icons\\Achievement_Character_tauren_Male", texture:GetTexture())
        AssertShowsPart({0.93, 0.07, 0.93, 0.93, 0.07, 0.07, 0.07, 0.93})
        JourneyIcon.SetPicture(texture, JourneyIcon.GetRacePicture(4, "NightElf"))
        AssertShowsPart({0.07, 0.93, 0.07, 0.93})
    end)

    it("prefers an explicit SD race atlas over the default HD atlas", function()
        _G.C_GameRules = {AccountHasSDEnabled = function() return true end}
        _G.GetRaceAtlas = function() return "raceicon-tauren-male" end
        _G.C_Texture = {GetAtlasInfo = function(atlas)
            return atlas == "raceicon-tauren-male-sd" or atlas == "raceicon-tauren-male"
        end}

        local picture = JourneyIcon.GetRacePicture(6, "Tauren")
        assert.are.equal("raceicon-tauren-male-sd", picture.atlas)
    end)

    it("keeps Skyborne portraits instead of replacing them with faction crests", function()
        _G.C_CharacterCreation = nil
        _G.C_Texture = {GetAtlasInfo = function(atlas)
            return atlas == "raceicon-skyborne-male-alliance" or atlas == "raceicon-skyborne-male-horde"
        end}
        Questie.icons.faction_alliance = "Alliance crest"
        Questie.icons.faction_horde = "Horde crest"

        assert.are.equal("raceicon-skyborne-male-alliance", JourneyIcon.GetRacePicture(95, "Skyborne").atlas)
        assert.are.equal("raceicon-skyborne-male-horde", JourneyIcon.GetRacePicture(96, "Skyborne").atlas)
    end)

    it("uses the active flavor's faction masks for unfamiliar race IDs and shared portraits", function()
        _G.C_GameRules = {AccountHasSDEnabled = function() return true end}
        _G.C_Texture = {GetAtlasInfo = function(atlas)
            return atlas == "raceicon-example-male-alliance" or atlas == "raceicon-example-male-horde"
        end}
        local masks = QuestieLoader:ImportModule("LibQuestieDB").Enum.raceMaskById
        masks[201], masks[202] = 2^33, 2^32
        local first = JourneyIcon.GetRacePicture(201, "Example")
        local second = JourneyIcon.GetRacePicture(202, "ExampleAlliance")
        assert.are.equal("raceicon-example-male-horde", first.atlas)
        assert.is_true(first.flip)
        assert.are.equal("raceicon-example-male-alliance", second.atlas)
        assert.is_nil(second.flip)
        _G.C_CharacterCreation = {GetFactionForRace = function() return "Alianza", "Alliance" end}
        assert.are.equal("raceicon-example-male-alliance", JourneyIcon.GetRacePicture(201, "Example").atlas)
    end)

    it("uses shared art when the client has no faction-specific portrait and leaves unknown factions unflipped", function()
        _G.C_GameRules = {AccountHasSDEnabled = function() return true end}
        _G.C_Texture = {GetAtlasInfo = function(atlas) return atlas == "raceicon-pandaren-male" end}
        local picture = JourneyIcon.GetRacePicture(205, "PandarenHorde")
        assert.are.equal("raceicon-pandaren-male", picture.atlas)
        assert.is_nil(picture.flip)
    end)

    it("should show that something is hidden in gray", function()
        JourneyIcon.Set(texture, JourneyIcon.HIDDEN)

        AssertShowsHidden()
    end)

    it("should show the icon of a low-level quest darker", function()
        JourneyIcon.Set(texture, JourneyIcon.GetLowLevel("available"))

        assert.is_true(texture:IsShown())
        assert.are.equal(AVAILABLE, texture:GetTexture())
        assert.is_false(texture.isDesaturated)
        assert.are_same({0.6, 0.6, 0.6}, texture.vertexColor)
    end)

    it("should show a texture in its own colors again after a darker one, and after a gray one", function()
        JourneyIcon.Set(texture, JourneyIcon.GetLowLevel("available"))
        JourneyIcon.Set(texture, CHECKMARK)
        AssertShowsCheckmark()

        JourneyIcon.Set(texture, JourneyIcon.HIDDEN)
        JourneyIcon.Set(texture, JourneyIcon.GetLowLevel("available"))
        assert.are_same({0, 1, 0, 1}, texture.texCoord)
        assert.is_false(texture.isDesaturated)
    end)

    it("should be the same in a text", function()
        assert.are.equal("|T" .. CHECKMARK .. ":14|t ", JourneyIcon.GetMarkup(CHECKMARK))
        assert.are.equal("|T" .. AVAILABLE .. ":14:14:0:0:64:64:0:64:0:64:153:153:153|t ", JourneyIcon.GetMarkup(JourneyIcon.GetLowLevel("available")))
    end)

    it("should have a darker icon for every kind of quest, and not look like another one when it is asked for again", function()
        local repeatable = JourneyIcon.GetLowLevel("repeatable")

        JourneyIcon.Set(texture, repeatable)
        assert.are.equal(REPEATABLE, texture:GetTexture())
        assert.are_same({0.6, 0.6, 0.6}, texture.vertexColor)

        assert.are.equal(repeatable, JourneyIcon.GetLowLevel("repeatable"))
        assert.are_not.equal(repeatable, JourneyIcon.GetLowLevel("available"))
    end)

    it("should not keep anything of the icon it showed before", function()
        JourneyIcon.Set(texture, JourneyIcon.HIDDEN)
        JourneyIcon.Set(texture, CHECKMARK)
        AssertShowsCheckmark()

        JourneyIcon.Set(texture, JourneyIcon.HIDDEN)
        AssertShowsHidden()
    end)

    it("should not be stretched, whatever was shown before", function()
        for _ = 1, 2 do
            JourneyIcon.Set(texture, JourneyIcon.HIDDEN)
            -- The eye is 36 by 30 in one atlas, and 29 by 24 in the other
            assert.is_true(math.abs(texture:GetWidth() / texture:GetHeight() - 1.2) < 0.05)

            JourneyIcon.Set(texture, CHECKMARK)
            assert.are.equal(texture:GetHeight(), texture:GetWidth())
        end
    end)

    it("should show the whole image after a part of another one", function()
        JourneyIcon.Set(texture, JourneyIcon.HIDDEN)

        JourneyIcon.Set(texture, CHECKMARK)

        assert.are_same({0, 1, 0, 1}, texture.texCoord)
    end)

    it("should cut off the frame that is part of Blizzard's icons, but nothing of other images", function()
        JourneyIcon.SetPicture(texture, "Interface\\Icons\\trade_engineering")
        AssertShowsPart({0.07, 0.93, 0.07, 0.93})

        for _, file in ipairs({AVAILABLE, "Interface\\AddOns\\Questie\\Icons\\Journey\\dungeon.png", 136243}) do
            JourneyIcon.SetPicture(texture, file)
            AssertShowsPart({0, 1, 0, 1})
        end
    end)

    it("should show Blizzard's plus and minus where the client has them, and those of the tracker elsewhere", function()
        local previousTexture = _G.C_Texture
        _G.C_Texture = {GetAtlasInfo = function(atlas) return atlas:match("^common%-button%-dropdown%-") and {} end}
        JourneyIcon.SetToggle(texture, true)
        local collapsedAtlas = texture.atlas
        JourneyIcon.SetToggle(texture, false)
        local expandedAtlas = texture.atlas

        _G.C_Texture = {GetAtlasInfo = function() end}
        JourneyIcon.SetToggle(texture, true)
        local collapsedTexture = texture:GetTexture()
        JourneyIcon.SetToggle(texture, false)
        local expandedTexture = texture:GetTexture()
        _G.C_Texture = previousTexture

        assert.are.equal("common-button-dropdown-closed", collapsedAtlas)
        assert.are.equal("common-button-dropdown-open", expandedAtlas)
        assert.are.equal("Interface\\Buttons\\UI-PlusButton-Up", collapsedTexture)
        assert.are.equal("Interface\\Buttons\\UI-MinusButton-Up", expandedTexture)
    end)

    it("should show nothing without an icon, and something again with one", function()
        JourneyIcon.Set(texture, JourneyIcon.HIDDEN)

        JourneyIcon.Set(texture, nil)
        assert.is_false(texture:IsShown())

        JourneyIcon.Set(texture, CHECKMARK)
        AssertShowsCheckmark()
    end)
end)
