---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class TrackerMenu
local TrackerMenu = QuestieLoader:CreateModule("TrackerMenu")
---@type TaintWatch
local TaintWatch = QuestieLoader:ImportModule("TaintWatch")
-------------------------
--Import QuestieTracker modules.
-------------------------
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type TrackerBaseFrame
local TrackerBaseFrame = QuestieLoader:ImportModule("TrackerBaseFrame")
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
-------------------------
--Import Questie modules.
-------------------------
---@type MapIconVisibility
local MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
---@type TrackerData
local TrackerData = QuestieLoader:ImportModule("TrackerData")
---@type TrackerMapEligibility
local TrackerMapEligibility = QuestieLoader:ImportModule("TrackerMapEligibility")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
---@type DistanceUtils
local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
---@type QuestiePopup
local Popup = QuestieLoader:ImportModule("QuestiePopup")

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type AchievementTracking
local AchievementTracking = QuestieLoader:ImportModule("AchievementTracking")

local tinsert = table.insert

-- Commands recheck the snapshot and original-object identity before any map mutation. A menu can
-- stay open across quest removal, objective replacement or a change in verified enrichment.
---@param expectedQuest Quest?
---@param expectedObjective? QuestObjective
---@return TrackerQuest? current
---@return TrackerMapCapabilities? capabilities Both results are absent for a stale target.
local function _GetCurrentMapCapabilities(expectedQuest, expectedObjective)
    if not expectedQuest then
        return
    end
    local current, capabilities = TrackerMapEligibility.RefreshAndGetCapabilities(expectedQuest.Id, expectedQuest)
    if not capabilities or (expectedObjective and not capabilities.objectives[expectedObjective]) then
        return
    end
    return current, capabilities
end

-- Recovery actions: Unfocus and quest Show Icons. They only clear state the quest already has, so they skip
-- the map checks above. Otherwise a quest that loses eligibility while focused or hidden, e.g. by completing
-- with no finisher in the database, would stay that way.

---@param menu table
---@param isStillFocused fun(): boolean Rechecked on click; an open menu can outlive the focus it showed.
local function _AddUnfocusEntry(menu, isStillFocused)
    tinsert(menu, {
        text = l10n('Unfocus'),
        func = function()
            if not isStillFocused() then
                return
            end
            TrackerUtils:UnFocus()
            MapIconVisibility.ToggleQuestNotes(true)
        end
    })
end

-- A controller menu survives redraws. Keep opposite commands distinct even when they occupy
-- the same slot. Localized labels and callback closures can both change on a rebuild.
---@alias TrackerActionId "questWaypoint"|"objectiveWaypoint"|"maximize"|"minimize"|"showIcons"|"hideIcons"|"share"|"track"|"untrack"
---| "showObjective"|"showQuestObjectives"|"showFinisher"|"showAll"|"showTracked"|"play"|"stop"

---@class TrackerMenuAction : MenuBuilderEntry
---@field actionId TrackerActionId
---@field text string
---@field func fun()

-- Create local Quest Menu functions
---@param menu MenuBuilderEntry[]
---@param quest TrackerQuest
TrackerMenu.addTomTomOptionForQuest = function(menu, quest)
    local expectedQuest = quest.enrichment
    tinsert(menu, {
        actionId = "questWaypoint", text = l10n('Set |cFF54e33bTomTom|r Target'),
        func = function()
            TrackerUtils.SetQuestTomTomTarget(quest.Id, expectedQuest)
        end
    })
end

---@param menu table
---@param quest Quest Original enriched quest.
---@param objective QuestObjective
TrackerMenu.addTomTomOptionForObjective = function(menu, quest, objective)
    tinsert(menu, {
        actionId = "objectiveWaypoint", text = l10n('Set |cFF54e33bTomTom|r Target'),
        func = function()
            if not _GetCurrentMapCapabilities(quest, objective) then
                return
            end
            local spawn, zone, name = DistanceUtils.GetNearestObjective(objective.spawnList)
            if spawn then
                TrackerUtils:SetTomTomTarget(name, zone, spawn[1], spawn[2])
            end
        end
    })
end

---@param menu MenuBuilderEntry[]
---@param quest TrackerQuest
TrackerMenu.minMaxQuestOption = function(menu, quest)
    if Questie.db.char.collapsedQuests[quest.Id] then
        tinsert(menu, {
            actionId = "maximize", text = l10n('Maximize Quest'),
            func = function()
                Questie.db.char.collapsedQuests[quest.Id] = false

                QuestieTracker.QueueUpdate()
            end
        })
    else
        tinsert(menu, {
            actionId = "minimize", text = l10n('Minimize Quest'),
            func = function()
                Questie.db.char.collapsedQuests[quest.Id] = true

                QuestieTracker.QueueUpdate()
            end
        })
    end
end

---@param menu MenuBuilderEntry[]
---@param quest Quest
---@param objective QuestObjective
TrackerMenu.addShowHideObjectivesOption = function(menu, quest, objective)
    if objective.HideIcons then
        tinsert(menu, {
            actionId = "showIcons", text = l10n('Show Icons'),
            func = function()
                -- Unlike quest Show Icons, keep the identity check. The saved key is the original index, which
                -- a replacement objective can reuse; a stale menu must not clear the replacement's state.
                local _, capabilities = _GetCurrentMapCapabilities(quest, objective)
                if not capabilities or capabilities.focusObjectives[objective.Index] ~= objective then
                    return
                end
                objective.HideIcons = nil
                Questie.db.char.TrackerHiddenObjectives[tostring(quest.Id) .. " " .. tostring(objective.Index)] = nil
                MapIconVisibility.ToggleQuestNotes(true)
            end
        })
    else
        tinsert(menu, {
            actionId = "hideIcons", text = l10n('Hide Icons'),
            func = function()
                local _, capabilities = _GetCurrentMapCapabilities(quest, objective)
                if not capabilities or capabilities.focusObjectives[objective.Index] ~= objective then
                    return
                end
                objective.HideIcons = true
                Questie.db.char.TrackerHiddenObjectives[tostring(quest.Id) .. " " .. tostring(objective.Index)] = true
                MapIconVisibility.ToggleQuestNotes(false)
            end
        })
    end
end

---@param menu MenuBuilderEntry[]
---@param quest Quest
TrackerMenu.addShowHideQuestsOption = function(menu, quest)
    if quest.HideIcons then
        tinsert(menu, {
            actionId = "showIcons", text = l10n('Show Icons'),
            func = function()
                -- Recovery action: clearing hidden state needs no eligibility check.
                quest.HideIcons = nil
                Questie.db.char.TrackerHiddenQuests[quest.Id] = nil
                MapIconVisibility.ToggleQuestNotes(true)
            end
        })
    else
        tinsert(menu, {
            actionId = "hideIcons", text = l10n('Hide Icons'),
            func = function()
                local _, capabilities = _GetCurrentMapCapabilities(quest)
                if not capabilities or not capabilities.canFocusQuest then
                    return
                end
                quest.HideIcons = true
                Questie.db.char.TrackerHiddenQuests[quest.Id] = true
                MapIconVisibility.ToggleQuestNotes(false)
            end
        })
    end
end

---@param menu MenuBuilderEntry[]
---@param quest Quest
---@param objective QuestObjective
TrackerMenu.addShowObjectivesOnMapOption = function(menu, quest, objective)
    tinsert(menu, {
        actionId = "showObjective", text = l10n('Show on Map'),
        func = function()
            if not _GetCurrentMapCapabilities(quest, objective) then
                return
            end
            local needHiddenUpdate = false
            if Questie.db.char.TrackerFocus and Questie.db.char.TrackerFocus ~= quest.Id then
                TrackerUtils:UnFocus()
                needHiddenUpdate = true
            end

            -- Like "Show Icons": also forget the saved hidden state, so the icons stay visible after a reload.
            if objective.HideIcons then
                objective.HideIcons = nil
                Questie.db.char.TrackerHiddenObjectives[tostring(quest.Id) .. " " .. tostring(objective.Index)] = nil
                needHiddenUpdate = true
            end

            if quest.HideIcons then
                quest.HideIcons = nil
                Questie.db.char.TrackerHiddenQuests[quest.Id] = nil
                needHiddenUpdate = true
            end

            if needHiddenUpdate then
                MapIconVisibility.ToggleQuestNotes(true)
            end

            TrackerUtils:ShowObjectiveOnMap(objective)
        end
    })
end

---@param menu table
---@param quest Quest Original enriched quest.
TrackerMenu.addShowQuestObjectivesOnMapOption = function(menu, quest)
    tinsert(menu, {
        actionId = "showQuestObjectives", text = l10n('Show on Map'),
        func = function()
            local _, capabilities = _GetCurrentMapCapabilities(quest)
            -- A quest completed since the menu opened has no objective locations left.
            if not capabilities or not next(capabilities.objectives) then
                return
            end
            local needHiddenUpdate = false
            -- Any other focus, including one of this quest's own objectives, would hide objectives being flashed.
            if Questie.db.char.TrackerFocus and Questie.db.char.TrackerFocus ~= quest.Id then
                TrackerUtils:UnFocus()
                needHiddenUpdate = true
            end

            if quest.HideIcons then
                quest.HideIcons = nil
                needHiddenUpdate = true
            end

            local objectives = {}
            for objective in pairs(capabilities.objectives) do
                if objective.HideIcons then
                    objective.HideIcons = nil
                    needHiddenUpdate = true
                end
                tinsert(objectives, objective)
            end

            if needHiddenUpdate then
                MapIconVisibility.ToggleQuestNotes(true)
            end

            TrackerUtils:ShowQuestObjectivesOnMap(objectives)
        end
    })
end

---@param menu MenuBuilderEntry[]
---@param quest Quest
TrackerMenu.addShowFinisherOnMapOption = function(menu, quest)
    tinsert(menu, {
        actionId = "showFinisher", text = l10n('Show on Map'),
        func = function()
            local _, capabilities = _GetCurrentMapCapabilities(quest)
            if capabilities and capabilities.canShowFinisher then
                TrackerUtils:ShowFinisherOnMap(quest)
            end
        end
    })
end

TrackerMenu.addObjectiveOption = function(menu, subMenu, quest)
    if quest:IsComplete() == 0 and not quest.isComplete and #subMenu > 0 then
        tinsert(menu, { text = l10n('Objectives'), menuList = subMenu })
    end
end

TrackerMenu.addLinkToChatOption = function(menu, quest)
    tinsert(menu, {
        text = l10n('Link Quest to chat'),
        func = function()
            if ChatEdit_GetActiveWindow() then
                ChatEdit_InsertLink(TrackerData.GetQuestLink(quest))
            else
                ChatFrame_OpenChat(TrackerData.GetQuestLink(quest))
            end
        end
    })
end

---@param menu MenuBuilderEntry[]
---@param quest TrackerQuest
TrackerMenu.addShareQuestOption = function(menu, quest)
    tinsert(menu, {
        actionId = "share", text = l10n('Share Quest'),
        func = function()
            TrackerUtils.ShareQuest(quest.Id)
        end
    })
end

TrackerMenu.addShowInQuestLogOption = function(menu, quest)
    tinsert(menu, {
        text = l10n('Show in Quest Log'),
        func = function()
            TrackerUtils:ShowQuestLog(quest)
        end
    })
end

TrackerMenu.addAbandonedQuest = function(menu, quest)
    tinsert(menu, {
        text = l10n('Abandon Quest'),
        func = function()
            local lastQuest = QuestieCompat.GetQuestLogSelection()
            QuestieCompat.SelectQuestLogEntry(QuestieCompat.GetQuestLogIndexByID(quest.Id))
            QuestieCompat.SetAbandonQuest()

            local items = QuestieCompat.GetAbandonQuestItems()
            TaintWatch.Note("StaticPopup_Show ABANDON_QUEST", quest.Id)
            if items then
                StaticPopup_Hide("ABANDON_QUEST")
                StaticPopup_Show("ABANDON_QUEST_WITH_ITEMS", QuestieCompat.GetAbandonQuestName(), items)
            else
                StaticPopup_Hide("ABANDON_QUEST_WITH_ITEMS")
                StaticPopup_Show("ABANDON_QUEST", QuestieCompat.GetAbandonQuestName())
            end

            QuestieCompat.SelectQuestLogEntry(lastQuest)
            local questLogFrame = QuestLogExFrame or ClassicQuestLog or QuestLogFrame

            if questLogFrame and questLogFrame:IsShown() then
                QuestieCompat.QuestLog_Update()
            end
        end
    })
end

---@param menu MenuBuilderEntry[]
---@param quest TrackerQuest
TrackerMenu.addUntrackOption = function(menu, quest)
    tinsert(menu, {
        actionId = "untrack", text = l10n('Untrack Quest'),
        func = function()
            QuestieTracker:UntrackQuestId(quest.Id)
            local questLogFrame = QuestLogExFrame or ClassicQuestLog or QuestLogFrame

            if questLogFrame and questLogFrame:IsShown() then
                QuestieCompat.QuestLog_Update()
            end
        end
    })
end

TrackerMenu.addFocusUnfocusOption = function(menu, quest)
    if Questie.db.char.TrackerFocus == quest.Id then
        _AddUnfocusEntry(menu, function() return Questie.db.char.TrackerFocus == quest.Id end)
    else
        tinsert(menu, {
            text = l10n('Focus Quest'),
            func = function()
                if TrackerUtils:FocusQuest(quest.Id, quest) then
                    MapIconVisibility.ToggleQuestNotes(false)
                end
            end
        })
    end
end

TrackerMenu.addLockUnlockOption = function(menu)
    if Questie.db.profile.trackerLocked then
        tinsert(menu, {
            text = l10n('Unlock Tracker'),
            func = function()
                Questie.db.profile.trackerLocked = false
                TrackerBaseFrame:Update()
            end
        })
    else
        tinsert(menu, {
            text = l10n('Lock Tracker'),
            func = function()
                Questie.db.profile.trackerLocked = true
                TrackerBaseFrame:Update()
            end
        })
    end
end

local function _GetWowheadLinkForLanguage()
    local langShort = string.sub(GetLocale(), 1, 2) .. "/"
    if langShort == "en/" then
        langShort = ""
    elseif langShort == "zh/" then
        langShort = "cn/"
    end

    local xpac
    if Questie.IsForever then
        xpac = "forever/"
    elseif Questie.IsMoP then
        xpac = "mop-classic/"
    elseif Questie.IsCata then
        xpac = "cata/"
    elseif Questie.IsWotlk then
        xpac = "wotlk/"
    elseif Questie.IsTBC then
        xpac = "tbc/"
    else
        xpac = "classic/" -- era/sod/hardcore are all on this URL
    end

    return "https://www.wowhead.com/".. xpac .. langShort
end

-- The generation check stops an old Ctrl+C timer from closing a reopened dialog (#7867)
---@param dialog DialogFrame
---@param name string?
---@param link string
local function _ShowWowheadLink(dialog, name, link)
    if name then
        dialog.Text:SetText(dialog.Text:GetText() .. Questie:Colorize("\n\n" .. name, "gold"))
    end

    local editBox = dialog:GetEditBox()
    editBox:SetText(link)
    -- Focusing from addon code while SmartNavigation is shown taints Blizzard's controller bindings
    if Questie.IsForever and SmartNavigation and SmartNavigation:IsShown() then
        editBox:SetScript("OnEditFocusGained", editBox.HighlightText)
    else
        editBox:SetScript("OnEditFocusGained", nil)
        editBox:SetFocus()
        editBox:HighlightText()
    end

    editBox:SetScript("OnKeyDown", function(_, key)
        if key == "C" and IsControlKeyDown() then
            local generation = dialog.generation
            C_Timer.After(0.1, function()
                if dialog.generation == generation and dialog.active and dialog:IsShown() then
                    dialog:Hide()
                    QuestieCompat.ActionStatus_DisplayMessage(l10n("Copied URL to clipboard"), true)
                end
            end)
        end
    end)
end

-- Showing the dialog in combat is blocked (SetPropagateKeyboardInput), so it opens after combat
---@param key string
---@param id number
local function _ShowWowheadDialog(key, id)
    if InCombatLockdown() then
        QuestieCombatQueue:Queue(Popup.Show, key, id)
    else
        Popup.Show(key, id)
    end
end

-- Register the WoWHead Quest popup dialog
Popup.Dialogs["QUESTIE_WOWHEAD_URL"] = {
    text = "WoWHead URL",
    button2 = CLOSE,
    hasEditBox = true,
    editBoxWidth = 280,
    EditBoxOnEnterPressed = function(editBox)
        editBox:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = function(editBox)
        editBox:GetParent():Hide()
    end,
    OnShow = function(dialog)
        local questId = dialog.Text.text_arg1
        local quest = TrackerData.GetQuest(tonumber(questId))
        -- all expansions follow this system as of 2024 start of Cata
        _ShowWowheadLink(dialog, quest and quest.name, _GetWowheadLinkForLanguage() .. "quest=" .. questId)
    end,
    whileDead = true,
    hideOnEscape = true
}

---Append actions only for the verified original objective. Display rows use a dense index
---that can differ from the index stored with hidden icons.
---@param menu MenuBuilderEntry[]
---@param capabilities TrackerMapCapabilities
---@param objective QuestObjective? Nil when Questie has no verified match for the native row.
function TrackerMenu.AddObjectiveMapActions(menu, capabilities, objective)
    if not capabilities.objectives[objective] then return end
    local quest = capabilities.quest
    if TrackerUtils.IsTomTomAvailable() then
        TrackerMenu.addTomTomOptionForObjective(menu, quest, objective)
    end
    if capabilities.focusObjectives[objective.Index] == objective then
        TrackerMenu.addShowHideObjectivesOption(menu, quest, objective)
    end
    TrackerMenu.addShowObjectivesOnMapOption(menu, quest, objective)
end

---Append the map commands the current quest can perform. A hidden quest can still recover
---its icons after losing eligibility for new map actions.
---@param menu MenuBuilderEntry[]
---@param quest TrackerQuest
---@param capabilities TrackerMapCapabilities
function TrackerMenu.AddQuestMapActions(menu, quest, capabilities)
    local original = capabilities.quest
    if capabilities.canNavigateQuest and TrackerUtils.IsTomTomAvailable() then
        TrackerMenu.addTomTomOptionForQuest(menu, quest)
    end
    if capabilities.canShowFinisher then
        TrackerMenu.addShowFinisherOnMapOption(menu, original)
    elseif next(capabilities.objectives) then
        TrackerMenu.addShowQuestObjectivesOnMapOption(menu, original)
    end
    if capabilities.canFocusQuest or (original and original.HideIcons) then
        TrackerMenu.addShowHideQuestsOption(menu, original)
    end
end

---Build the mouse menu from the same map commands available on each controller row.
---@param quest TrackerQuest
---@return MenuBuilderEntry[]
function TrackerMenu:GetMenuForQuest(quest)
    ---@type MenuBuilderEntry[]
    local menu = {}
    ---@type MenuBuilderEntry[]
    local subMenu = {}
    local capabilities = TrackerMapEligibility.GetCapabilities(quest)
    local enrichedQuest = capabilities.quest

    ---@param description string
    ---@param original QuestObjective?
    local function _AddObjective(description, original)
        ---@type MenuBuilderEntry[]
        local actions = {}
        TrackerMenu.AddObjectiveMapActions(actions, capabilities, original)
        if #actions > 0 then
            tinsert(subMenu, {text = description, menuList = actions})
        end
    end

    for _, objective in pairs(quest.Objectives) do
        _AddObjective(objective.Description, objective.enrichment)
    end
    -- Special objectives are already original Questie objects.
    for _, objective in pairs(quest.SpecialObjectives or {}) do
        _AddObjective(objective.Description, objective)
    end

    local coloredQuestName = TrackerData.GetColoredQuestName(quest, Questie.db.profile.enableTooltipsQuestLevel, true, Questie.db.profile.showQuestIDs.tooltip)

    tinsert(menu, { text = coloredQuestName, isTitle = true })

    TrackerMenu.addObjectiveOption(menu, subMenu, quest)
    if TrackerUtils.CanShareQuest(quest.Id) then
        TrackerMenu.addShareQuestOption(menu, quest)
    end
    if capabilities.canFocusQuest then
        TrackerMenu.addFocusUnfocusOption(menu, enrichedQuest)
    elseif Questie.db.char.TrackerFocus == quest.Id then
        -- Lost eligibility while focused.
        _AddUnfocusEntry(menu, function() return Questie.db.char.TrackerFocus == quest.Id end)
    end
    TrackerMenu.AddQuestMapActions(menu, quest, capabilities)
    TrackerMenu.minMaxQuestOption(menu, quest)
    TrackerMenu.addShowInQuestLogOption(menu, quest)
    TrackerMenu.addLinkToChatOption(menu, quest)
    TrackerMenu.addUntrackOption(menu, quest)
    TrackerMenu.addAbandonedQuest(menu, quest)

    tinsert(menu, {
        text = "|cFF39c0edWoWHead URL|r",
        func = function()
            _ShowWowheadDialog("QUESTIE_WOWHEAD_URL", quest.Id)
        end
    })

    TrackerMenu.addLockUnlockOption(menu)

    tinsert(menu, {
        text = CANCEL,
        func = function()
        end
    })

    return menu
end

-- Create local Achievement Menu functions
TrackerMenu.addAchieveLinkToChatOption = function(menu, achieve)
    tinsert(menu, {
        text = l10n('Link Achievement to chat'),
        func = function()
            if ChatEdit_GetActiveWindow() then
                ChatEdit_InsertLink(GetAchievementLink(achieve.Id))
            else
                ChatFrame_OpenChat(GetAchievementLink(achieve.Id))
            end
        end
    })
end

TrackerMenu.addShowInAchievementsOption = function(menu, achieve)
    tinsert(menu, {
        text = l10n('Show in Achievements Log'),
        func = function()
            if (not AchievementFrame) then
                AchievementFrame_LoadUI()
            end

            if (not AchievementFrame:IsShown()) then
                QuestieCompat.AchievementFrame_ToggleAchievementFrame()
                QuestieCompat.AchievementFrame_SelectAchievement(achieve.Id)
            else
                if (AchievementFrameAchievements.selection ~= achieve.Id) then
                    QuestieCompat.AchievementFrame_SelectAchievement(achieve.Id)
                end
            end
        end
    })
end

TrackerMenu.addUntrackAchieveOption = function(menu, achieve)
    tinsert(menu, {
        text = l10n('Untrack Achievement'),
        func = function()
            AchievementTracking.Untrack(achieve.Id)

            if (not AchievementFrame) then
                AchievementFrame_LoadUI()
            end

            QuestieCompat.AchievementFrameAchievements_ForceUpdate()

            QuestieTracker.QueueUpdate()
        end
    })
end

-- Register the WoWHead Achievement popup dialog
Popup.Dialogs["QUESTIE_WOWHEAD_AURL"] = {
    text = "WoWHead URL",
    button2 = CLOSE,
    hasEditBox = true,
    editBoxWidth = 280,
    EditBoxOnEnterPressed = function(editBox)
        editBox:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = function(editBox)
        editBox:GetParent():Hide()
    end,
    OnShow = function(dialog)
        local achieveId = dialog.Text.text_arg1
        local name = select(2, GetAchievementInfo(achieveId))
        _ShowWowheadLink(dialog, name, _GetWowheadLinkForLanguage() .. "achievement=" .. achieveId)
    end,
    whileDead = true,
    hideOnEscape = true
}

-- Create Achievement Menu
function TrackerMenu:GetMenuForAchievement(achieve)
    local menu = {}
    tinsert(menu, { text = "|cFFFFFF00" .. select(2, GetAchievementInfo(achieve.Id)) .. "|r", isTitle = true })

    TrackerMenu.addAchieveLinkToChatOption(menu, achieve)
    TrackerMenu.addShowInAchievementsOption(menu, achieve)

    if AchievementTracking.IsTracked(achieve.Id) then
        TrackerMenu.addUntrackAchieveOption(menu, achieve)
    end

    tinsert(menu, {
        text = "|cFF39c0edWoWHead URL|r",
        func = function()
            _ShowWowheadDialog("QUESTIE_WOWHEAD_AURL", achieve.Id)
        end
    })

    TrackerMenu.addLockUnlockOption(menu)

    tinsert(menu, {
        text = CANCEL,
        func = function()
        end
    })

    return menu
end
