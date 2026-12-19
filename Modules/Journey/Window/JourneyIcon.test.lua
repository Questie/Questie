dofile("setupTests.lua")

local FakeUI = dofile("cli/testData/options/FakeUI.lua")

describe("JourneyIcon", function()
    ---@type JourneyIcon
    local JourneyIcon
    local ui
    local texture

    local CHECKMARK = "Interface\\RaidFrame\\ReadyCheck-Ready"
    local AVAILABLE = "Interface\\Addons\\Questie\\Icons\\available.blp"
    local REPEATABLE = "Interface\\Addons\\Questie\\Icons\\repeatable.blp"
    local COLORFUL = {1, 1, 1}

    before_each(function()
        ui = FakeUI.Install()
        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Modules/Journey/Window/JourneyIcon.lua")
        JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
        Questie.icons = {available = AVAILABLE, repeatable = REPEATABLE}

        texture = JourneyIcon.Create(CreateFrame("Frame", nil, UIParent))
    end)

    after_each(function()
        ui.Restore()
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

    it("should show a texture in its own colors", function()
        JourneyIcon.Set(texture, CHECKMARK)

        AssertShowsCheckmark()
    end)

    it("uses the character creation portrait selected by the SD or HD setting", function()
        local useSD = true
        _G.C_Texture = {GetAtlasInfo = function(atlas) return atlas end}
        _G.C_CharacterCreation = {
            GetRaceDataByID = function(id)
                return {createScreenIconAtlas = (useSD and "raceicon-skyborne-sd-" or "raceicon-skyborne-hd-") .. id}
            end,
        }

        local picture = JourneyIcon.GetRacePicture(95, "Skyborne")
        assert.are.equal("raceicon-skyborne-sd-95", picture.atlas)
        picture = JourneyIcon.GetRacePicture(96, "Skyborne")
        assert.are.equal("raceicon-skyborne-sd-96", picture.atlas)

        useSD = false
        picture = JourneyIcon.GetRacePicture(95, "Skyborne")
        assert.are.equal("raceicon-skyborne-hd-95", picture.atlas)
        picture = JourneyIcon.GetRacePicture(96, "Skyborne")
        assert.are.equal("raceicon-skyborne-hd-96", picture.atlas)
    end)

    it("keeps the two Skyborne races distinct when character portraits are unavailable", function()
        _G.C_CharacterCreation = nil
        _G.C_Texture = nil
        Questie.icons.faction_alliance = "Alliance crest"
        Questie.icons.faction_horde = "Horde crest"

        assert.are.equal("Alliance crest", JourneyIcon.GetRacePicture(95, "Skyborne"))
        assert.are.equal("Horde crest", JourneyIcon.GetRacePicture(96, "Skyborne"))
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

    it("should show nothing without an icon, and something again with one", function()
        JourneyIcon.Set(texture, JourneyIcon.HIDDEN)

        JourneyIcon.Set(texture, nil)
        assert.is_false(texture:IsShown())

        JourneyIcon.Set(texture, CHECKMARK)
        AssertShowsCheckmark()
    end)
end)
