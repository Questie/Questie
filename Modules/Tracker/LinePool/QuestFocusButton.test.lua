dofile("setupTests.lua")

describe("QuestFocusButton", function()
    ---@type QuestFocusButton
    local QuestFocusButton
    ---@type TrackerUtils
    local TrackerUtils
    ---@type TrackerMapEligibility
    local TrackerMapEligibility
    ---@type MapIconVisibility
    local MapIconVisibility
    ---@type QuestieTracker
    local QuestieTracker

    local canFocusQuest
    local enrichedQuest
    local quest
    local QuestieCompat
    local superTrackingSupported
    local superTrackedQuestId

    before_each(function()
        Questie.db.profile.trackerShowQuestFocusButtons = true
        Questie.db.profile.trackerFontSizeQuest = 12
        Questie.db.profile.trackerFollowSuperTracking = true
        Questie.db.char.TrackerFocus = nil

        canFocusQuest = true
        enrichedQuest = {Id = 123}
        quest = {Id = 123, enrichment = enrichedQuest}

        TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
        TrackerUtils.FocusQuest = spy.new(function() return true end)
        TrackerUtils.UnFocus = spy.new(function() end)
        TrackerUtils.ShowQuestOnMap = spy.new(function() end)
        _G.WorldMapFrame = nil
        TrackerMapEligibility = QuestieLoader:ImportModule("TrackerMapEligibility")
        TrackerMapEligibility.GetCapabilities = function() return {canFocusQuest = canFocusQuest} end
        MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
        MapIconVisibility.ToggleQuestNotes = spy.new(function() end)
        QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
        QuestieTracker.QueueUpdate = spy.new(function() end)
        superTrackingSupported = false
        superTrackedQuestId = nil
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        QuestieCompat.IsSuperTrackingSupported = function() return superTrackingSupported end
        QuestieCompat.GetSuperTrackedQuestID = function() return superTrackedQuestId end
        QuestieCompat.GetQuestUiMapID = function() return 1436 end
        QuestieCompat.OpenWorldMap = spy.new(function() end)
        QuestieCompat.SetSuperTrackedQuestID = spy.new(function() end)
        QuestieCompat.ClearSuperTrackedQuest = spy.new(function() end)

        dofile("Modules/Tracker/LinePool/QuestFocusButton.lua")
        QuestFocusButton = QuestieLoader:ImportModule("QuestFocusButton")
    end)

    describe("New", function()
        it("should start faded when the fade setting is enabled", function()
            Questie.db.profile.trackerFadeQuestFocusButtons = true

            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            assert.are_same(0, button:GetAlpha())
        end)

        it("should start visible when the fade setting is disabled", function()
            Questie.db.profile.trackerFadeQuestFocusButtons = false

            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            assert.are_same(1, button:GetAlpha())
        end)
    end)

    describe("SetQuest", function()
        it("should show the incomplete icon for an unfocused quest in progress", function()
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.is_true(button:IsVisible())
            assert.are_same(QuestFocusButton.TEXTURES.incomplete, button:GetNormalTexture():GetTexture())
        end)

        it("should highlight the icon itself on hover", function()
            Questie.db.char.TrackerFocus = 123
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.are_same(QuestFocusButton.TEXTURES.incompleteFocused, button:GetHighlightTexture():GetTexture())
        end)

        it("should be as big as the quest focus button slot", function()
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.are_same(15, button:GetWidth())
            assert.are_same(15, button:GetHeight())
        end)

        it("should show the complete icon for a completed quest", function()
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, true)

            assert.are_same(QuestFocusButton.TEXTURES.complete, button:GetNormalTexture():GetTexture())
        end)

        it("should show the focused icon when the quest is focused", function()
            Questie.db.char.TrackerFocus = 123
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, true)

            assert.are_same(QuestFocusButton.TEXTURES.completeFocused, button:GetNormalTexture():GetTexture())
        end)

        it("should hide when the setting is disabled", function()
            Questie.db.profile.trackerShowQuestFocusButtons = false
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.is_false(button:IsVisible())
        end)

        it("should hide when the quest can not be focused", function()
            canFocusQuest = false
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.is_false(button:IsVisible())
        end)

        it("should stay visible for a focused quest that can no longer be focused, so it can be unfocused", function()
            canFocusQuest = false
            Questie.db.char.TrackerFocus = 123
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.is_true(button:IsVisible())
        end)

        it("should show for a quest Questie can not focus when the client supports super tracking", function()
            canFocusQuest = false
            superTrackingSupported = true
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.is_true(button:IsVisible())
            assert.are_same(QuestFocusButton.TEXTURES.incomplete, button:GetNormalTexture():GetTexture())
        end)

        it("should show the focused icon for the super tracked quest", function()
            canFocusQuest = false
            superTrackingSupported = true
            superTrackedQuestId = 123
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.are_same(QuestFocusButton.TEXTURES.incompleteFocused, button:GetNormalTexture():GetTexture())
        end)

        it("should not show the focused icon for the super tracked quest when following is disabled", function()
            Questie.db.profile.trackerFollowSuperTracking = false
            canFocusQuest = false
            superTrackingSupported = true
            superTrackedQuestId = 123
            local button = QuestFocusButton.New(1, CreateFrame("Button"))

            button:SetQuest(quest, false)

            assert.are_same(QuestFocusButton.TEXTURES.incomplete, button:GetNormalTexture():GetTexture())
        end)
    end)

    describe("OnEnter", function()
        it("should unfade the tracker without showing a tooltip", function()
            local TrackerFadeTicker = QuestieLoader:ImportModule("TrackerFadeTicker")
            local originalUnfade, originalTooltip = TrackerFadeTicker.Unfade, _G.GameTooltip
            local unfade = spy.new(function() end)
            local setOwner = spy.new(function() end)
            TrackerFadeTicker.Unfade = unfade
            _G.GameTooltip = {SetOwner = setOwner}
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnEnter(button)
            TrackerFadeTicker.Unfade, _G.GameTooltip = originalUnfade, originalTooltip

            assert.spy(unfade).was.called()
            assert.spy(setOwner).was.not_called()
        end)
    end)

    describe("OnClick", function()
        after_each(function()
            _G.WorldMapFrame = nil
        end)

        it("toggles focus from the controller without navigating the open map", function()
            _G.WorldMapFrame = {IsShown = function() return true end}
            TrackerUtils.FocusQuest = function(_, id, expected)
                assert.are.equal(enrichedQuest, expected)
                Questie.db.char.TrackerFocus = id
                return true
            end
            assert.is_false(QuestFocusButton.IsFocused(123))
            QuestFocusButton.ToggleFocus(123, enrichedQuest)
            assert.is_true(QuestFocusButton.IsFocused(123))
            QuestFocusButton.ToggleFocus(123, enrichedQuest)
            assert.spy(TrackerUtils.UnFocus).was.called(1)
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(false)
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(true)
            assert.spy(TrackerUtils.ShowQuestOnMap).was.not_called()
            assert.spy(QuestieCompat.OpenWorldMap).was.not_called()
        end)

        it("should not show the quest on the map when focusing fails while the world map is open", function()
            _G.WorldMapFrame = {IsShown = function() return true end}
            TrackerUtils.FocusQuest = spy.new(function() return false end)
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(TrackerUtils.ShowQuestOnMap).was.not_called()
        end)
        it("should super track a quest Questie can not focus", function()
            canFocusQuest = false
            superTrackingSupported = true
            TrackerUtils.FocusQuest = spy.new(function() return false end)
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(QuestieCompat.SetSuperTrackedQuestID).was.called_with(123)
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()
            assert.spy(QuestieTracker.QueueUpdate).was.called_with()
        end)

        it("should open the world map on Blizzard's map of a quest Questie can not focus", function()
            canFocusQuest = false
            superTrackingSupported = true
            TrackerUtils.FocusQuest = spy.new(function() return false end)
            _G.WorldMapFrame = {IsShown = function() return true end}
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(QuestieCompat.SetSuperTrackedQuestID).was.called_with(123)
            assert.spy(QuestieCompat.OpenWorldMap).was.called_with(1436)
            assert.spy(TrackerUtils.ShowQuestOnMap).was.not_called()
        end)

        it("should not open the world map for a quest Questie can not focus when the map is closed", function()
            canFocusQuest = false
            superTrackingSupported = true
            TrackerUtils.FocusQuest = spy.new(function() return false end)
            _G.WorldMapFrame = {IsShown = function() return false end}
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(QuestieCompat.OpenWorldMap).was.not_called()
        end)

        it("should keep the world map when Blizzard knows no map for a quest Questie can not focus", function()
            canFocusQuest = false
            superTrackingSupported = true
            TrackerUtils.FocusQuest = spy.new(function() return false end)
            QuestieCompat.GetQuestUiMapID = function() return nil end
            _G.WorldMapFrame = {IsShown = function() return true end}
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(QuestieCompat.SetSuperTrackedQuestID).was.called_with(123)
            assert.spy(QuestieCompat.OpenWorldMap).was.not_called()
        end)

        it("should clear super tracking of a super tracked quest Questie has not focused", function()
            canFocusQuest = false
            superTrackingSupported = true
            superTrackedQuestId = 123
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(QuestieCompat.ClearSuperTrackedQuest).was.called()
            assert.spy(TrackerUtils.UnFocus).was.not_called()
            assert.spy(TrackerUtils.FocusQuest).was.not_called()
            assert.spy(QuestieTracker.QueueUpdate).was.called_with()
        end)

        it("should not clear super tracking of a super tracked quest when following is disabled", function()
            Questie.db.profile.trackerFollowSuperTracking = false
            superTrackingSupported = true
            superTrackedQuestId = 123
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(QuestieCompat.ClearSuperTrackedQuest).was.not_called()
            assert.spy(TrackerUtils.FocusQuest).was.called_with(TrackerUtils, 123, enrichedQuest)
        end)

        it("should keep a quest selected by the button focused and clear it on the next click when following is disabled", function()
            Questie.db.profile.trackerFollowSuperTracking = false
            canFocusQuest = false
            superTrackingSupported = true
            TrackerUtils.FocusQuest = spy.new(function() return false end)
            QuestieCompat.SetSuperTrackedQuestID = spy.new(function(questId) superTrackedQuestId = questId end)
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)
            button:SetQuest(quest, false)

            assert.are_same(QuestFocusButton.TEXTURES.incompleteFocused, button:GetNormalTexture():GetTexture())

            button.scripts.OnClick(button)

            assert.spy(QuestieCompat.ClearSuperTrackedQuest).was.called()
        end)

        it("should not treat an external super tracking change as a button selection when following is disabled", function()
            Questie.db.profile.trackerFollowSuperTracking = false
            canFocusQuest = false
            superTrackingSupported = true
            TrackerUtils.FocusQuest = spy.new(function() return false end)
            QuestieCompat.SetSuperTrackedQuestID = spy.new(function(questId) superTrackedQuestId = questId end)
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)
            button.scripts.OnClick(button)

            superTrackedQuestId = 456
            button:SetQuest(quest, false)

            assert.are_same(QuestFocusButton.TEXTURES.incomplete, button:GetNormalTexture():GetTexture())

            superTrackedQuestId = 123
            button:SetQuest(quest, false)

            assert.are_same(QuestFocusButton.TEXTURES.incomplete, button:GetNormalTexture():GetTexture())
        end)

        it("should focus an unfocused quest", function()
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(TrackerUtils.FocusQuest).was.called_with(TrackerUtils, 123, enrichedQuest)
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(false)
            assert.spy(QuestieTracker.QueueUpdate).was.called_with()
        end)

        it("should show the focused quest on the open world map", function()
            _G.WorldMapFrame = {IsShown = function() return true end}
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)
            -- A synchronous tracker redraw can give the same button to a different quest.
            QuestieTracker.QueueUpdate = function() button:SetQuest({Id = 999}, false) end

            button.scripts.OnClick(button)

            assert.spy(TrackerUtils.ShowQuestOnMap).was.called_with(123, enrichedQuest)
        end)

        it("should not open the world map when it is closed", function()
            _G.WorldMapFrame = {IsShown = function() return false end}
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(TrackerUtils.ShowQuestOnMap).was.not_called()
        end)

        it("should not hide other quests when focusing fails", function()
            TrackerUtils.FocusQuest = spy.new(function() return false end)
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()
        end)

        it("should unfocus a focused quest", function()
            Questie.db.char.TrackerFocus = 123
            local button = QuestFocusButton.New(1, CreateFrame("Button"))
            button:SetQuest(quest, false)

            button.scripts.OnClick(button)

            assert.spy(TrackerUtils.UnFocus).was.called()
            assert.spy(TrackerUtils.FocusQuest).was.not_called()
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(true)
            assert.spy(QuestieTracker.QueueUpdate).was.called_with()
        end)
    end)
end)
