dofile("setupTests.lua")

describe("Sounds", function()
    ---@type Sounds
    local Sounds

    before_each(function()
        _G.PlaySoundFile = spy.new(function() end)
        Questie.db.profile = {
            soundOnQuestItemLooted = true,
            questItemLootedSoundChoiceName = "ObjectiveProgress",
            soundChannel = "Master",
        }
        dofile("Modules/Sounds.lua")
        Sounds = QuestieLoader:ImportModule("Sounds")
    end)

    it("should play the selected sound when a quest starting item is looted", function()
        Sounds.PlayQuestItemLooted()

        assert.spy(_G.PlaySoundFile).was.called_with(567482, "Master")
    end)

    it("should not play a sound when the option is disabled", function()
        Questie.db.profile.soundOnQuestItemLooted = false

        Sounds.PlayQuestItemLooted()

        assert.spy(_G.PlaySoundFile).was_not.called()
    end)
end)
