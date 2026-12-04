---@class QuestieTooltips
local QuestieTooltips = QuestieLoader:CreateModule("QuestieTooltips");
local _QuestieTooltips = QuestieTooltips.private
-------------------------
--Import modules.
-------------------------
---@type QuestieComms
local QuestieComms = QuestieLoader:ImportModule("QuestieComms");
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib");
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer");
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB");
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestieEvent
local QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type Forever
local Forever = QuestieLoader:ImportModule("Forever")

local tinsert = table.insert
QuestieTooltips.lastGametooltip = ""
QuestieTooltips.lastGametooltipCount = -1;
QuestieTooltips.lastGametooltipType = "";
QuestieTooltips.lastFrameName = "";

QuestieTooltips.lookupByKey = {
    --["u_Grell"] = {questid, {"Line 1", "Line 2"}}
}
QuestieTooltips.lookupKeysByQuestId = {
    --["questId"] = {"u_Grell", ... }
}

local MAX_GROUP_MEMBER_COUNT = 6

-- Reset on every native rebuild, even when the tooltip reuses its dataInstanceID.
local nativeQuestFallback = false
local nativeTooltipHooksInitialized = false
---@type ForeverFormatter?
local nativeQuestFormatter
-- The party member of the styled objective rows that follow, possibly secret.
local nativeQuestPlayerName
local nativeQuestTooltipStates = {}
-- Blizzard's party progress of the tooltip being rendered, only set while its Questie lines are built.
---@type table<number, table<string, NativePartyObjective[]>>?
local nativePartyProgress

local _InitObjectiveTexts

--[[
IMPORTANT!
If you change the way the tooltip keys are structured and/or the return value of GetTooltip,
we need to let the Plater addon devs know about it.
--]]

---@param questId number
---@param key string monster: m_, items: i_, objects: o_ + string name of the objective
---@param objective table
function QuestieTooltips:RegisterObjectiveTooltip(questId, key, objective)
    if not QuestieTooltips.lookupByKey[key] then
        QuestieTooltips.lookupByKey[key] = {};
    end
    if not QuestieTooltips.lookupKeysByQuestId[questId] then
        QuestieTooltips.lookupKeysByQuestId[questId] = {}
    end
    local tooltip = {
        questId = questId,
        objective = objective,
    };
    QuestieTooltips.lookupByKey[key][tostring(questId) .. " " .. objective.Index] = tooltip
    tinsert(QuestieTooltips.lookupKeysByQuestId[questId], key)
    QuestieTooltips.InvalidateSecretUnitCandidates()
end

---@param questId number
---@param name string|nil The name of the object or NPC the tooltip should show on
---@param starterId number The ID of the object or NPC the tooltip should show on
---@param key string @Either m_<npcId> or o_<objectId>
---@param type "NPC"|StarterType|"Finisher" What starts or ends the quest here. Finishers show the complete icon, starts the "!".
---@return string name The given name or, if it is missing, a placeholder
function QuestieTooltips:RegisterQuestStartTooltip(questId, name, starterId, key, type)
    -- The name is only used as a flag and registry key, a missing one must not hide the quest in the tooltip
    name = name or ("MissingName (" .. key .. ")")

    if not QuestieTooltips.lookupByKey[key] then
        QuestieTooltips.lookupByKey[key] = {};
    end
    if not QuestieTooltips.lookupKeysByQuestId[questId] then
        QuestieTooltips.lookupKeysByQuestId[questId] = {}
    end
    local tooltip = {
        questId = questId,
        name = name,
        starterId = starterId,
        type = type,
    };
    QuestieTooltips.lookupByKey[key][tostring(questId) .. " " .. name .. " " .. starterId] = tooltip
    tinsert(QuestieTooltips.lookupKeysByQuestId[questId], key)
    QuestieTooltips.InvalidateSecretUnitCandidates()
    return name
end

---@param questId number
function QuestieTooltips:RemoveQuest(questId)
    if (not QuestieTooltips.lookupKeysByQuestId[questId]) then
        -- Tooltip has already been removed
        return
    end

    -- Remove tooltip related keys from quest table so that
    -- it can be readded/registered by other quest functions.
    local quest = QuestieDB.GetQuest(questId)

    if quest then
        for _, objective in pairs(quest.Objectives) do
            objective.hasRegisteredTooltips = false
            objective.registeredItemTooltips = false
        end

        for _, objective in pairs(quest.SpecialObjectives) do
            objective.hasRegisteredTooltips = false
            objective.registeredItemTooltips = false
        end
    end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieTooltips:RemoveQuest]", questId)

    for _, key in pairs(QuestieTooltips.lookupKeysByQuestId[questId] or {}) do
        --Count to see if we should remove the main object
        local totalCount = 0
        local totalRemoved = 0
        for _, tooltipData in pairs(QuestieTooltips.lookupByKey[key] or {}) do
            --Remove specific quest
            if (tooltipData.questId == questId and tooltipData.objective) then
                QuestieTooltips.lookupByKey[key][tostring(tooltipData.questId) .. " " .. tooltipData.objective.Index] = nil
                totalRemoved = totalRemoved + 1
            elseif (tooltipData.questId == questId and tooltipData.name) then
                QuestieTooltips.lookupByKey[key][tostring(tooltipData.questId) .. " " .. tooltipData.name .. " " .. tooltipData.starterId] = nil
                totalRemoved = totalRemoved + 1
            end
            totalCount = totalCount + 1
        end
        if (totalCount == totalRemoved) then
            QuestieTooltips.lookupByKey[key] = nil
        end
    end

    QuestieTooltips.lookupKeysByQuestId[questId] = nil
    QuestieTooltips.InvalidateSecretUnitCandidates()
end

-- This function contains the rules for formatting text for drop rate tooltips.
---@param rate number
---@return string
local function FormatDropText(rate)
    if rate >= 10 then
        return string.format("%.0f", rate)
    elseif rate >= 2 then
        return string.format("%.1f", rate)
    elseif rate >= 0.01 then
        return string.format("%.2f", rate)
    else
        return string.format("%.3f", rate)
    end
end

-- This code is related to QuestieComms, here we fetch all the tooltip data that exist in QuestieCommsData
-- It uses a similar system like here with i_ID etc as keys.
local function _FetchTooltipsForGroupMembers(key, tooltipData)
    local anotherPlayer = false;
    if QuestieComms.data:KeyExists(key) then
        ---@tooltipData @tooltipData[questId][playerName][objectiveIndex].text
        local tooltipDataExternal = QuestieComms.data:GetTooltip(key);
        for questId, playerList in pairs(tooltipDataExternal) do
            if (not tooltipData[questId]) then
                tooltipData[questId] = {
                    title = QuestieLib:GetColoredQuestName(questId, Questie.db.profile.enableTooltipsQuestLevel, true)
                }
            end
            for playerName, _ in pairs(playerList) do
                local playerInfo = QuestiePlayer:GetPartyMemberByName(playerName);
                if playerInfo or QuestieComms.remotePlayerEnabled[playerName] then
                    anotherPlayer = true
                    break
                end
            end
            if anotherPlayer then
                break
            end
        end
    end

    if QuestieComms.data:KeyExists(key) and anotherPlayer then
        ---@tooltipData @tooltipData[questId][playerName][objectiveIndex].text
        local tooltipDataExternal = QuestieComms.data:GetTooltip(key);
        for questId, playerList in pairs(tooltipDataExternal) do
            if (not tooltipData[questId]) then
                tooltipData[questId] = {
                    title = QuestieLib:GetColoredQuestName(questId, Questie.db.profile.enableTooltipsQuestLevel, true)
                }
            end
            for playerName, objectives in pairs(playerList) do
                local playerInfo = QuestiePlayer:GetPartyMemberByName(playerName);
                if playerInfo or QuestieComms.remotePlayerEnabled[playerName] then
                    anotherPlayer = true;
                    for objectiveIndex, objective in pairs(objectives) do
                        if (not objective) then
                            objective = {}
                        end

                        tooltipData[questId].objectivesText = _InitObjectiveTexts(tooltipData[questId].objectivesText, objectiveIndex, playerName)

                        local text;
                        local color = QuestieLib:GetRGBForObjective(objective)

                        -- Native counters describe this client; replace them before displaying remote progress.
                        local nativeText = QuestieLib.ReplaceObjectiveTextProgress(objective.nativeText, objective.fulfilled, objective.required)
                        if nativeText then
                            text = "   " .. color .. nativeText
                        elseif objective.required then
                            text = "   " .. color .. tostring(objective.fulfilled) .. "/" .. tostring(objective.required) .. " " .. objective.text;
                        else
                            text = "   " .. color .. objective.text;
                        end

                        tooltipData[questId].objectivesText[objectiveIndex][playerName] = { ["color"] = color, ["text"] = text };
                    end
                end
            end
        end
    end
    return anotherPlayer
end

---Adds the progress Blizzard shows for party members, so those without Questie are listed too.
---Members whose progress already arrived through Comms keep that richer data.
---@param tooltipData table
---@param finishedAndUnacceptedQuests table<number, boolean> Quests listed as available or completable, shown without objectives
---@return boolean anotherPlayer
local function _AddNativePartyProgress(tooltipData, finishedAndUnacceptedQuests)
    local anotherPlayer = false
    for questId, members in pairs(nativePartyProgress) do
        for memberName, objectives in pairs(members) do
            local hasCommsData = false
            for _, playerList in pairs(tooltipData[questId] and tooltipData[questId].objectivesText or {}) do
                hasCommsData = hasCommsData or playerList[memberName] ~= nil
            end

            if (not hasCommsData) and (not finishedAndUnacceptedQuests[questId]) and objectives[1] then
                if (not tooltipData[questId]) then
                    tooltipData[questId] = {
                        title = QuestieLib:GetColoredQuestName(questId, Questie.db.profile.enableTooltipsQuestLevel, true)
                    }
                end
                for objectiveIndex, objective in ipairs(objectives) do
                    tooltipData[questId].objectivesText = _InitObjectiveTexts(tooltipData[questId].objectivesText, objectiveIndex, memberName)
                    local color = QuestieLib:GetRGBForObjective({fulfilled = objective.fulfilled, required = objective.required})
                    tooltipData[questId].objectivesText[objectiveIndex][memberName] = { ["color"] = color, ["text"] = "   " .. color .. objective.text, ["isNative"] = true }
                end
                anotherPlayer = true
            end
        end
    end
    return anotherPlayer
end

---Runs a tooltip augmentation with Blizzard's party progress available to GetTooltip, and always drops it afterwards.
---@param progress table<number, table<string, NativePartyObjective[]>>?
---@param augment function
---@return nil
local function _WithNativePartyProgress(progress, augment, ...)
    nativePartyProgress = progress
    local ok, err = pcall(augment, ...)
    nativePartyProgress = nil
    if not ok then
        error(err, 0)
    end
end

---@param key string
---@param playerZone AreaId|nil @Only needed for object tooltips, otherwise it can be nil. 0 disables the zone filter
---@return table<number, string>|nil tooltipLines
function QuestieTooltips.GetTooltip(key, playerZone)
    Questie.Debug(Questie.DEBUG_SPAM, "[QuestieTooltips.GetTooltip]", key)
    if (not key) then
        return nil
    end

    if QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
        return nil -- temporary disable tooltips in raids, we should make a proper fix
    end

    -- Something calls this method with table, perhaps a bad interaction with Plater? /tanoh 2024-08-29
    if type(key) ~= "string" then
        return nil
    end

    -- Most provider name matches have no quest lines. Avoid reading their spawn tables just to
    -- discover that neither the local registry nor Comms has anything to show.
    if not QuestieTooltips.lookupByKey[key] and not (IsInGroup() and QuestieComms.data:KeyExists(key))
        and not (nativePartyProgress and next(nativePartyProgress)) then
        return nil
    end

    local isObjectTooltip = key:sub(1, 2) == "o_"
    if isObjectTooltip then
        -- We want to only show object tooltips for objects that are in the current player zone.
        -- Otherwise quests from Wanted! posters and Midsummer Bonfires will show up incorrectly.
        local objectIsInCurrentZone = false
        if playerZone == 0 then
            objectIsInCurrentZone = true
        elseif (not playerZone) then
            Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieTooltips.GetTooltip] was called without a playerZone for objects")
            objectIsInCurrentZone = true
        else
            local objectId = tonumber(key:sub(3))
            local spawns = QuestieDB.QueryObjectSingle(objectId, "spawns")
            if spawns and next(spawns) then
                -- Dungeon floors and sub areas report their own AreaId while objects are usually
                -- listed under the dungeon or zone itself, so the parent zone counts as a match too.
                local parentZone = ZoneDB:GetParentZoneId(playerZone)
                for zoneId in pairs(spawns) do
                    if zoneId == playerZone or zoneId == parentZone then
                        objectIsInCurrentZone = true
                        break
                    end
                end
            else
                -- No spawn data at all, so there is nothing to compare the zone against
                objectIsInCurrentZone = true
            end
        end

        if (not objectIsInCurrentZone) then
            return nil
        end
    end

    --Do not remove! This is the datastrucutre for tooltipData!
    --[[tooltipdata[questId] = {
        title = coloredTitle,
        objectivesText = {
            [objectiveIndex] = {
                [playerName] = {
                    [color] = color,
                    [text] = text
                }
            }
        }
    }]]
    --
    local tooltipData = {}
    local tooltipLines

    local finishedAndUnacceptedQuests = {}
    if QuestieTooltips.lookupByKey[key] then
        tooltipLines = {}
        local playerName = GetUnitName("player", true)

        if Questie.db.profile.showQuestsInNpcTooltip then
            -- We built a table of all quests in the tooltip that can be accepted or turned in, to not show the objectives for those
            -- and also don't add the quest title twice.
            for _, tooltip in pairs(QuestieTooltips.lookupByKey[key]) do
                if tooltip.name then
                    finishedAndUnacceptedQuests[tooltip.questId] = true
                end
            end
        end

        -- The lines of the quests this starts or finishes are kept by quest, as a quest can have both, and
        -- listed by level once all are collected: pairs walks the tooltips in no particular order.
        local questLines = {}
        for k, tooltip in pairs(QuestieTooltips.lookupByKey[key]) do
            local questId = tooltip.questId

            if tooltip.name then
                if Questie.db.profile.showQuestsInNpcTooltip then
                    local questString = QuestieLib:GetColoredQuestName(questId, Questie.db.profile.enableTooltipsQuestLevel, true)
                    if tooltip.type then
                        local level, _ = QuestieLib.GetEffectiveQuestLevel(questId)
                        local colorText
                        if QuestieEvent.IsEventQuest(questId) then
                            colorText = ":108:227:20"
                        elseif QuestieDB.IsPvPQuest(questId) then
                            colorText = ":227:86:57"
                        elseif QuestieDB.IsRepeatable(questId) then
                            colorText = ":33:204:231"
                        else -- normal quest, use leveled colors
                            local r, g, b = QuestieLib:GetDifficultyColorPercent(level, questId)
                            colorText = ":" .. tostring(math.floor(r * 255)) .. ":" .. tostring(math.floor(g * 255)) .. ":" .. tostring(math.floor(b * 255))
                        end
                        if tooltip.type == "Finisher" then
                            questString = "|TInterface\\Addons\\Questie\\Icons\\tooltip_complete.png:14:14:0:0:32:32:0:32:0:32" .. colorText .. "|t" .. questString
                        else
                            -- The quest starts here, from this NPC or object or an item it drops. What starts it shows
                            -- on the map; the tooltip keeps the "!" in the quest's color.
                            questString = "|TInterface\\Addons\\Questie\\Icons\\tooltip_available.png:14:14:0:0:32:32:0:32:0:32" .. colorText .. "|t" .. questString
                        end
                    end
                    questLines[questId] = questLines[questId] or {}
                    tinsert(questLines[questId], questString)
                end
            elseif (not finishedAndUnacceptedQuests[questId]) then
                local objective = tooltip.objective
                -- The objective CheckQuestSourceItem makes for a missing source item has no Update
                if objective.Update and not (objective.IsSourceItem or objective.IsRequiredSourceItem) then
                    -- Tooltip was registered for a real "objective" and not for a sourceItem or requiredSourceItem
                    objective:Update()
                end
                local objectiveIndex = objective.Index;
                if (not tooltipData[questId]) then
                    tooltipData[questId] = {
                        title = QuestieLib:GetColoredQuestName(questId, Questie.db.profile.enableTooltipsQuestLevel, true)
                    }
                end
                if not ActiveQuests.Get(questId) then
                    -- A quest log rebuild logs the quest again without registering its tooltips anew
                    if (not QuestLogCache.TryGetQuest(questId)) then
                        QuestieTooltips.lookupByKey[key][k] = nil
                    end
                else
                    tooltipData[questId].objectivesText = _InitObjectiveTexts(tooltipData[questId].objectivesText, objectiveIndex, playerName)
                    local text;
                    local color = QuestieLib:GetRGBForObjective(objective)

                    -- Read only accepted cache text. Synthetic source items can reuse a native index,
                    -- but describe a different step and must keep their own wording and counters.
                    local cached = QuestLogCache.TryGetQuest(questId)
                    local native = cached and not objective.IsSourceItem and not objective.IsRequiredSourceItem
                        and cached.objectives[objectiveIndex]
                    local npcId = tonumber(key:sub(3))
                    local objectiveId = objective.Id
                    if not native and objective.Type == "spell" and objective.spawnList[npcId].ItemId then
                        text = "   " .. color .. tostring(QuestieDB.QueryItemSingle(objective.spawnList[npcId].ItemId, "name"));
                        tooltipData[questId].objectivesText[objectiveIndex][playerName] = { ["color"] = color, ["text"] = text };
                    else
                        local dropIcon, dropRateText = "", ""
                        local dropRateData = QuestieDB.GetItemDroprate(objectiveId, npcId)
                        if dropRateData and dropRateData[1] and Questie.db.profile.enableTooltipDroprates then
                            if Questie.db.profile.debugEnabled and dropRateData and dropRateData[2] then
                                if dropRateData[2] == "cmangos" then
                                    dropIcon = "|TInterface\\Addons\\Questie\\Icons\\cmangos.png:10|t "
                                elseif dropRateData[2] == "mangos3" then
                                    dropIcon = "|TInterface\\Addons\\Questie\\Icons\\mangos3.png:12|t "
                                elseif dropRateData[2] == "wowhead" then
                                    dropIcon = "|TInterface\\Addons\\Questie\\Icons\\wowhead.png:12|t "
                                elseif dropRateData[2] == "questie" then
                                    dropIcon = "|TInterface\\Addons\\Questie\\Icons\\questie_flat.png:12|t "
                                end
                            end
                            dropRateText = "  |cFF999999" .. dropIcon .. "[" .. FormatDropText(dropRateData[1]) .. "%]|r";
                        end
                        if native then
                            text = "   " .. color .. native.text .. dropRateText
                            tooltipData[questId].objectivesText[objectiveIndex][playerName] = { ["color"] = color, ["text"] = text }
                        elseif objective.Needed and ((not finishedAndUnacceptedQuests[questId]) or objective.Collected ~= objective.Needed) then
                            text = "   " .. color .. tostring(objective.Collected) .. "/" .. tostring(objective.Needed) .. " " .. (objective.Description or "") .. dropRateText;
                            tooltipData[questId].objectivesText[objectiveIndex][playerName] = { ["color"] = color, ["text"] = text };
                        else
                            text = "   " .. color .. (objective.Description or "") .. dropRateText;
                            tooltipData[questId].objectivesText[objectiveIndex][playerName] = { ["color"] = color, ["text"] = text };
                        end
                    end
                end
            end
        end
        -- The quests this starts or finishes, by level.
        for _, questId in ipairs(QuestieLib:SortQuestIDsByLevel(questLines, true)) do
            for _, questString in ipairs(questLines[questId]) do
                tinsert(tooltipLines, questString)
            end
        end
    end

    local anotherPlayer = false
    if IsInGroup() then
        anotherPlayer = _FetchTooltipsForGroupMembers(key, tooltipData)
        if nativePartyProgress and _AddNativePartyProgress(tooltipData, finishedAndUnacceptedQuests) then
            anotherPlayer = true
        end
    end

    local playerName = GetUnitName("player", true)

    -- Objectives of active quests, the player's and the party's, by quest level.
    for _, questId in ipairs(QuestieLib:SortQuestIDsByLevel(tooltipData, true)) do
        local questData = tooltipData[questId]
        local hasObjective = false
        local tempObjectives = {}
        for _, playerList in pairs(questData.objectivesText or {}) do
            for objectivePlayerName, objectiveInfo in pairs(playerList) do
                local playerInfo = QuestiePlayer:GetPartyMemberByName(objectivePlayerName)
                local playerColor
                local playerType = ""
                if playerInfo then
                    playerColor = "|c" .. playerInfo.colorHex
                elseif QuestieComms.remotePlayerEnabled[objectivePlayerName] and QuestieComms.remoteQuestLogs[questId] and QuestieComms.remoteQuestLogs[questId][objectivePlayerName] and (not Questie.db.profile.onlyPartyShared or UnitInParty(objectivePlayerName)) then
                    playerColor = QuestieComms.remotePlayerClasses[objectivePlayerName]
                    if playerColor then
                        playerColor = Questie:GetClassColor(playerColor)
                        playerType = " (" .. l10n("Nearby") .. ")"
                    end
                end
                if objectiveInfo.isNative and Questie.db.profile.debugEnabled then
                    playerType = " |cFF999999[Blizzard]|r"
                end
                if objectivePlayerName == playerName and anotherPlayer then -- Add current player name to own objective
                    local playerClass = UnitClassBase("player")
                    local _, _, _, argbHex = GetClassColor(playerClass)
                    local dropIndex = string.find(objectiveInfo.text, "  |cFF999999")
                    local playerString = " (|c" .. argbHex .. objectivePlayerName .. "|r" .. objectiveInfo.color .. ")|r"
                    if dropIndex then
                        objectiveInfo.text = objectiveInfo.text:sub(1,dropIndex-1)..playerString.." "..objectiveInfo.text:sub(dropIndex+1) -- Ensures drop data is shown after player name
                    else
                        objectiveInfo.text = objectiveInfo.text .. playerString
                    end
                elseif playerColor and objectivePlayerName ~= playerName then -- Add other player name to their objective
                    objectiveInfo.text = objectiveInfo.text .. " (" .. playerColor .. objectivePlayerName .. "|r" .. objectiveInfo.color .. ")|r" .. playerType
                end
                -- We want the player to be on top.
                if objectivePlayerName == playerName then
                    tinsert(tempObjectives, 1, objectiveInfo.text);
                    hasObjective = true
                elseif playerColor then
                    tinsert(tempObjectives, objectiveInfo.text);
                    hasObjective = true
                end
            end
        end
        if hasObjective then
            if (not tooltipLines) then
                -- We only have tooltips from other players
                tooltipLines = {}
            end

            tinsert(tooltipLines, questData.title);
            for _, text in pairs(tempObjectives) do
                tinsert(tooltipLines, text);
            end
        end
    end
    return tooltipLines
end

_InitObjectiveTexts = function(objectivesText, objectiveIndex, playerName)
    if (not objectivesText) then
        objectivesText = {}
    end
    if (not objectivesText[objectiveIndex]) then
        objectivesText[objectiveIndex] = {}
    end
    if (not objectivesText[objectiveIndex][playerName]) then
        objectivesText[objectiveIndex][playerName] = {}
    end
    return objectivesText
end

---Object lookup only accepts public data, even when the client can render restricted tooltip content.
---@param value any
---@return boolean
local function _IsPublicTooltipTable(value)
    if issecretvalue and issecretvalue(value) then return false end
    return type(value) == "table" and (not issecrettable or not issecrettable(value))
end

---@return nil
local function _RegisterObjectTooltipCallback()
    local objectAugmented = false
    GameTooltip:HookScript("OnTooltipCleared", function()
        -- A rebuild can reuse the same name and dataInstanceID. The rendered content, not identity, resets our work.
        objectAugmented = false
    end)

    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object,
        ---@param tooltip GameTooltip
        ---@param data table
        ---@return nil
        function(tooltip, data)
            if tooltip ~= GameTooltip or nativeQuestFallback or objectAugmented or tooltip:IsForbidden() or tooltip.ShownAsMapIcon
                or not Questie.db.profile.enableTooltips or QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
                return
            end

            -- Appended blocks and scanning frames do not describe the hovered world object.
            if not _IsPublicTooltipTable(data) then return end
            local primaryData = tooltip:GetPrimaryTooltipData()
            if not _IsPublicTooltipTable(primaryData) or data ~= primaryData then return end
            if not _IsPublicTooltipTable(data.lines) then return end
            local titleLine = data.lines[1]
            if not _IsPublicTooltipTable(titleLine) then return end
            local name = titleLine.leftText
            if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then return end

            -- Object payloads also include location captions and do not reliably supply an ID.
            -- Keep provider name/zone resolution; unmatched captions simply add no quest lines.
            local playerZone = QuestiePlayer:GetCurrentZoneId()
            objectAugmented = true
            _WithNativePartyProgress(Forever.GetNativePartyProgress(data.lines), _QuestieTooltips.AddObjectDataToTooltip, name, playerZone)
            -- Blizzard calls Show after post-calls. Calling it here would run OnShow in the middle of its rebuild.
        end)
end

local initialized = false

-- Built on the next hover after anything changes Questie's NPC tooltip lines, see InvalidateSecretUnitCandidates.
local secretUnitCandidates, secretUnitCandidatesZone, secretUnitCandidatesRendering
-- Spawns do not change, so whether an NPC spawns in the current zone is kept until the zone changes.
local spawnsInZone, spawnsInZoneId = {}, nil

---@param npcId NpcId
---@param playerZone AreaId
---@return boolean
local function _SpawnsInZone(npcId, playerZone)
    if spawnsInZoneId ~= playerZone then
        spawnsInZone, spawnsInZoneId = {}, playerZone
    end
    local cached = spawnsInZone[npcId]
    if cached ~= nil then return cached end
    local found = false
    local spawns = QuestieDB.QueryNPCSingle(npcId, "spawns")
    if spawns then
        -- Dungeon floors report their own AreaId while NPCs are listed under the dungeon, like objects in GetTooltip.
        local parentZone = ZoneDB:GetParentZoneId(playerZone)
        for zoneId in pairs(spawns) do
            if zoneId == playerZone or zoneId == parentZone then
                found = true
                break
            end
        end
    end
    spawnsInZone[npcId] = found
    return found
end

---Questie's tooltip text for every NPC with quest lines in the current zone, merged by NPC name, which is all a
---secret unit can match on.
---@param playerZone AreaId
---@return {name: string, text: string}[]
local function _BuildSecretUnitCandidates(playerZone)
    local candidates, byName = {}, {}
    -- Party members' quests are registered by Comms, apart from the player's own.
    local keys = {}
    for key in pairs(QuestieTooltips.lookupByKey) do
        keys[key] = true
    end
    for _, key in ipairs(QuestieComms.data:GetKeys()) do
        keys[key] = true
    end
    for key in pairs(keys) do
        local npcId = key:sub(1, 2) == "m_" and tonumber(key:sub(3))
        local name = npcId and _SpawnsInZone(npcId, playerZone) and QuestieDB.QueryNPCSingle(npcId, "name")
        local tooltipLines = name and QuestieTooltips.GetTooltip(key)
        if tooltipLines then
            local lines = {}
            for _, line in pairs(tooltipLines) do
                lines[#lines + 1] = line
            end
            if #lines > 0 then
                local text = table.concat(lines, "\n")
                local candidate = byName[name]
                if candidate then
                    candidate.text = candidate.text .. "\n" .. text
                else
                    candidate = {name = name, text = text}
                    byName[name] = candidate
                    candidates[#candidates + 1] = candidate
                end
            end
        end
    end
    return candidates
end

---Drops the prepared secret unit text. Call it whenever Questie's NPC tooltip lines or their progress change.
---@return nil
function QuestieTooltips.InvalidateSecretUnitCandidates()
    secretUnitCandidates = nil
end

---Everything besides quest data that changes GetTooltip's text. Profile switches swap the profile table itself.
---@return table
local function _GetSecretUnitRendering()
    local profile = Questie.db.profile
    return {
        n = 9,
        profile, profile.showQuestsInNpcTooltip, profile.enableTooltipsQuestLevel, profile.enableTooltipsQuestID,
        profile.enableTooltipDroprates, profile.trackerColorObjectives, profile.onlyPartyShared, profile.debugEnabled,
        QuestiePlayer.GetPlayerLevel(),
    }
end

---@param rendering table
---@return boolean
local function _IsSecretUnitRenderingCurrent(rendering)
    local current = _GetSecretUnitRendering()
    for index = 1, current.n do
        if rendering[index] ~= current[index] then
            return false
        end
    end
    return true
end

---@return {name: string, text: string}[]
local function _GetSecretUnitCandidates()
    local playerZone = QuestiePlayer:GetCurrentZoneId()
    if not secretUnitCandidates or secretUnitCandidatesZone ~= playerZone
        or not _IsSecretUnitRenderingCurrent(secretUnitCandidatesRendering) then
        secretUnitCandidates = _BuildSecretUnitCandidates(playerZone)
        secretUnitCandidatesZone = playerZone
        secretUnitCandidatesRendering = _GetSecretUnitRendering()
    end
    return secretUnitCandidates
end

---@return boolean
local function _IsReadablePlayer()
    local isPlayer = UnitIsPlayer("mouseover")
    return not (issecretvalue and issecretvalue(isPlayer)) and isPlayer == true
end

---Adds Questie's NPC lines to a unit whose GUID is secret. The native helpers pick the candidate named like the
---unit, so Lua never learns which NPC it is. The added line count must not depend on the secret: always one line.
---@param tooltip GameTooltip
---@return nil
local function _AddSecretUnitData(tooltip)
    if tooltip ~= GameTooltip or nativeQuestFallback or tooltip:IsForbidden() or not Questie.db.profile.enableTooltips
        or QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
        return
    end
    -- Mythic+ keeps tooltips light; every hover would compare against all candidates.
    if C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive() then return end
    if not (TooltipUtil and TooltipUtil.GetDisplayedUnit) then return end
    -- Players, e.g. party members, never carry Questie's NPC lines.
    if _IsReadablePlayer() then return end

    -- ATT reads secret units the same way. Should it fail, the hovered unit's name still is the tooltip's unit.
    local ok, unitName = pcall(TooltipUtil.GetDisplayedUnit, tooltip)
    if not ok then
        ok, unitName = pcall(UnitName, "mouseover")
    end
    if not ok or (not (issecretvalue and issecretvalue(unitName)) and type(unitName) ~= "string") then return end

    local built, candidates = pcall(_GetSecretUnitCandidates)
    if not built or #candidates == 0 then return end
    local text = Forever.SelectUnitText(unitName, candidates)
    if text then
        tooltip:AddLine(text, 1, 1, 1, false)
    end
end

---@return nil
function QuestieTooltips:Initialize()
    -- Processor callbacks cannot be unregistered; settings are checked when each callback runs.
    if initialized then return end
    initialized = true

    ---@param tooltip GameTooltip
    ---@param data table? The unit's readable tooltip data. Legacy scripts have none.
    ---@return nil
    local function AddUnitData(tooltip, data)
        if tooltip ~= GameTooltip or nativeQuestFallback or QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
            -- The processor also runs for other tooltip frames; unit rendering below owns GameTooltip only.
            return
        end
        _WithNativePartyProgress(data and Forever.GetNativePartyProgress(data.lines), _QuestieTooltips.AddUnitDataToTooltip, tooltip)
    end

    -- Classic exposes the processor but its native tooltips only fire legacy scripts. Check the frame's data pipeline too.
    local usesTooltipData = type(GameTooltip.GetPrimaryTooltipData) == "function"
        and TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType
    if usesTooltipData then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,
            ---@param tooltip GameTooltip
            ---@return nil
            function(tooltip)
                if tooltip == GameTooltip or tooltip == ItemRefTooltip then
                    _QuestieTooltips.AddItemDataToTooltip(tooltip)
                end
            end)
        if Enum.TooltipDataType.Spell then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell,
                ---@param tooltip GameTooltip
                ---@param data table
                ---@return nil
                function(tooltip, data)
                    -- data.id can be secret; it is passed on untouched for display only.
                    if (tooltip == GameTooltip or tooltip == ItemRefTooltip) and _IsPublicTooltipTable(data) then
                        _QuestieTooltips.AddSpellIdToTooltip(tooltip, data.id)
                    end
                end)
        end
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit,
            ---@param tooltip GameTooltip
            ---@param data table
            ---@return nil
            function(tooltip, data)
                -- Inside Forever instances tooltip data is restricted, effectively all secret: Blizzard's quest
                -- rows are styled and Questie's other NPC lines are selected by the secret unit name.
                if Questie.IsForever and IsInInstance() then
                    _AddSecretUnitData(tooltip)
                    return
                end
                -- Outside instances NPC data is mostly readable. When Forever still hides the GUID (e.g. in combat),
                -- Questie's lookup cannot run and Blizzard's GetUnit would test it in our context, so the lines are
                -- selected by the secret unit name instead.
                if _IsPublicTooltipTable(data) and not (issecretvalue and issecretvalue(data.guid)) then
                    AddUnitData(tooltip, data)
                elseif Questie.IsForever then
                    _AddSecretUnitData(tooltip)
                end
            end)
        if Enum.TooltipDataType.Object then
            _RegisterObjectTooltipCallback()
        end
    else
        -- Classic native tooltips still own these scripts. Never install a removed script on an unfamiliar client.
        if ItemRefTooltip:HasScript("OnTooltipSetItem") then
            ItemRefTooltip:HookScript("OnTooltipSetItem", _QuestieTooltips.AddItemDataToTooltip)
        end
        if GameTooltip:HasScript("OnTooltipSetItem") then
            GameTooltip:HookScript("OnTooltipSetItem", _QuestieTooltips.AddItemDataToTooltip)
        end
        if GameTooltip:HasScript("OnTooltipSetUnit") then
            GameTooltip:HookScript("OnTooltipSetUnit", AddUnitData)
        end
        ---@param tooltip GameTooltip
        ---@return nil
        local function AddSpellId(tooltip)
            local _, spellId = tooltip:GetSpell()
            _QuestieTooltips.AddSpellIdToTooltip(tooltip, spellId)
        end
        if ItemRefTooltip:HasScript("OnTooltipSetSpell") then
            ItemRefTooltip:HookScript("OnTooltipSetSpell", AddSpellId)
        end
        if GameTooltip:HasScript("OnTooltipSetSpell") then
            GameTooltip:HookScript("OnTooltipSetSpell", AddSpellId)
        end
    end

    -- For the clicked item frame.
    ItemRefTooltip:HookScript("OnHide", function(self)
        if (not self.IsForbidden) or (not self:IsForbidden()) then -- do we need this here also
            QuestieTooltips.lastGametooltip = ""
            QuestieTooltips.lastItemRefTooltip = ""
            QuestieTooltips.lastGametooltipItem = nil
            QuestieTooltips.lastGametooltipUnit = nil
            QuestieTooltips.lastGametooltipCount = 0
            QuestieTooltips.lastFrameName = "";
        end
    end)

    -- For the hover frame.
    GameTooltip:HookScript("OnShow", function(self)
        if QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
            -- When in a raid, we want as little code running as possible
            return
        end

        if (not self.IsForbidden) or (not self:IsForbidden()) then -- do we need this here also
            QuestieTooltips.lastGametooltipItem = nil
            QuestieTooltips.lastGametooltipUnit = nil
            QuestieTooltips.lastGametooltipCount = 0
            QuestieTooltips.lastFrameName = "";
        end
    end)
    GameTooltip:HookScript("OnHide", function(self)
        if QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
            -- When in a raid, we want as little code running as possible
            return
        end

        if (not self.IsForbidden) or (not self:IsForbidden()) then -- do we need this here also
            QuestieTooltips.lastGametooltip = ""
            QuestieTooltips.lastItemRefTooltip = ""
            QuestieTooltips.lastGametooltipItem = nil
            QuestieTooltips.lastGametooltipUnit = nil
            QuestieTooltips.lastGametooltipCount = 0
        end
    end)

    -- Forever receives Object post-calls on rebuild. Only Classic still needs per-frame object discovery.
    if not usesTooltipData then
        GameTooltip:HookScript("OnUpdate", function(self)
            if not Questie.db.profile.enableTooltips then return end

            if QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
                -- When in a raid, we want as little code running as possible
                return
            end

            if (not self.IsForbidden) or (not self:IsForbidden()) then
                --Because this is an OnUpdate we need to check that it is actually not a Unit or Item to think its a
                local uName, unit = self:GetUnit()
                local iName, link = self:GetItem()
                local sName, spell = self:GetSpell()
                local objectName = GameTooltipTextLeft1:GetText()
                if objectName
                    and (uName == nil and unit == nil and iName == nil and link == nil and sName == nil and spell == nil) and (
                        QuestieTooltips.lastGametooltip ~= objectName or
                        (not QuestieTooltips.lastGametooltipCount) or
                        _QuestieTooltips:CountTooltip() < QuestieTooltips.lastGametooltipCount
                        or QuestieTooltips.lastGametooltipType ~= "object"
                    ) and (not self.ShownAsMapIcon) then -- We are hovering over a Questie map icon which adds its own tooltip
                    local playerZone = QuestiePlayer:GetCurrentZoneId()
                    _QuestieTooltips.AddObjectDataToTooltip(objectName, playerZone)
                    GameTooltip:Show() -- Classic must resize after appending lines outside the native render pass.
                    QuestieTooltips.lastGametooltipCount = _QuestieTooltips:CountTooltip()
                end
                QuestieTooltips.lastGametooltip = objectName
            end
        end)
    end

    QuestieTooltips:InitBlizzardTooltips()
end

local function _HasSecretFields(data)
    if not _IsPublicTooltipTable(data) then return true end
    if not issecretvalue then return false end
    for key, value in pairs(data) do
        if issecretvalue(key) or issecretvalue(value) then return true end
    end
    return false
end

local function _NeedsNativeQuestFallback(data, lineData)
    if _HasSecretFields(data) or _HasSecretFields(lineData) or not _IsPublicTooltipTable(data.lines) then return true end
    -- Inspect the whole payload before hiding its first title: a later objective can be secret
    -- while its title is public. Object captions and Unit GUIDs also matter to legacy lookup.
    for _, line in ipairs(data.lines) do
        if _HasSecretFields(line) then return true end
    end
    return false
end

---The class colored names of the player and the party members that are readable.
---@return {name: string, text: string}[]
local function _GetGroupMemberNames()
    local members = {}
    for _, unit in ipairs({"player", "party1", "party2", "party3", "party4"}) do
        -- Native rows show the full name, like GetUnitName; on Forever UnitName returns the surname separately.
        local name, class = GetUnitName(unit, true), UnitClassBase(unit)
        if not (issecretvalue and (issecretvalue(name) or issecretvalue(class)))
            and type(name) == "string" and type(class) == "string" then
            local color = Questie:GetClassColor(class)
            if color then
                members[#members + 1] = {name = name, text = color .. name .. "|r"}
            end
        end
    end
    return members
end

-- Display-only replacement for one native quest row: no Lua inspection, measurements or secret-ID lookups.
-- Native helpers may select display text; AddLine owns layout. The styled block owns the tooltip's quest rows,
-- so legacy Questie rows and their FontString readers stay away from this possibly secret payload.
---@param lineType "QuestTitle"|"QuestObjective"|"QuestPlayer"
---@return true? consumed
local function _StyleNativeQuestLine(tooltip, lineData, lineType)
    nativeQuestFallback = true
    if not _IsPublicTooltipTable(lineData) then return end

    -- Preserve unfamiliar two-column rows rather than silently discarding native right-hand text.
    local rightText = lineData.rightText
    if (issecretvalue and issecretvalue(rightText)) or rightText ~= nil then return end
    local text = lineData.leftText
    if not (issecretvalue and issecretvalue(text)) and type(text) ~= "string" then return end
    if lineType == "QuestPlayer" then
        -- Like Questie's own tooltips, the member's name follows each of their objectives instead of its own row.
        local guid, color = lineData.guid, nil
        if not (issecretvalue and issecretvalue(guid)) and type(guid) == "string" then
            local _, class = GetPlayerInfoByGUID(guid)
            color = class and Questie:GetClassColor(class)
        end
        local name
        if color then
            name = string.format("%s%s|r", color, text)
        else
            -- Inside instances the GUID is secret: the native helpers pick the class colored group member by name.
            name = Forever.SelectUnitText(text, _GetGroupMemberNames(), text) or text
        end
        -- The name may be secret, so whether a member is set is tracked separately from it.
        nativeQuestPlayerName = {name = name}
        return true
    end
    nativeQuestFormatter = nativeQuestFormatter or Forever.CreateFormatter()
    if lineType == "QuestTitle" then
        nativeQuestPlayerName = nil
        -- Let native sizing include the full title and optional ID, like the objective rows.
        tooltip:AddLine(nativeQuestFormatter.Title(lineData.id, text), 1, 0.82, 0, false)
    else
        -- A matched objective carries its own progress color; unmatched text keeps the near-white default.
        local objective = nativeQuestFormatter.Objective(text)
        if nativeQuestPlayerName then
            objective = string.format("%s (%s)", objective, nativeQuestPlayerName.name)
        end
        tooltip:AddLine(string.format("   %s", objective), 238 / 255, 238 / 255, 238 / 255, false)
    end
    return true -- The replacement row is already added; do not draw Blizzard's original row as well.
end

---@param lineType "QuestTitle"|"QuestObjective"|"QuestPlayer"
---@return true? consumed
local function _ProcessNativeQuestLine(tooltip, lineData, lineType)
    if tooltip ~= GameTooltip or tooltip:IsForbidden() or tooltip.ShownAsMapIcon
        or not Questie.db.profile.enableTooltips then
        return
    end
    local info = tooltip.processingInfo
    if not _IsPublicTooltipTable(info) or not _IsPublicTooltipTable(info.tooltipData) then
        nativeQuestFallback = true
        return
    end
    local data = info.tooltipData
    local kind = data.type
    if issecretvalue and issecretvalue(kind) then
        nativeQuestFallback = true
        return
    end
    if kind ~= Enum.TooltipDataType.Unit and kind ~= Enum.TooltipDataType.Object then return end

    -- Large groups keep native rows for readable and secret data alike, so combat does not switch them.
    if QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
        nativeQuestFallback = true
        return
    end

    -- Inside instances: tooltip data is restricted even out of combat and the legacy Unit lookup skips it,
    -- so NPC rows are always treated as secret.
    if kind == Enum.TooltipDataType.Unit and IsInInstance() then
        return _StyleNativeQuestLine(tooltip, lineData, lineType)
    end

    -- Outside instances, and Objects everywhere: readable data gets Questie's normal replacement, secret
    -- data is styled. In the open world, Object payloads are the ones that turn secret in combat. The whole
    -- payload decides, because a later objective can be secret while its title is not.
    if not _NeedsNativeQuestFallback(data, lineData) then
        return true -- Hide Blizzard's public quest lines; the normal Questie post-call replaces them.
    end
    return _StyleNativeQuestLine(tooltip, lineData, lineType)
end

-- Hides a native party member row and keeps the class colored name for the objective rows that follow it.
-- Unreadable rows stay native.
---@return true? consumed
local function _HideNativePlayerRow(state, lineData)
    state.playerName = nil
    if (not Questie.db.profile.enableTooltips) or (not _IsPublicTooltipTable(lineData)) then return end

    local name, rightText, guid = lineData.leftText, lineData.rightText, lineData.guid
    if (issecretvalue and (issecretvalue(name) or issecretvalue(rightText))) or type(name) ~= "string" or rightText ~= nil then
        return
    end

    local color = ""
    if (not (issecretvalue and issecretvalue(guid))) and type(guid) == "string" then
        local _, class = GetPlayerInfoByGUID(guid)
        if class then
            color = Questie:GetClassColor(class) or ""
        end
    end
    state.playerName = color .. name .. "|r"
    return true
end

-- Adds an open objective with its party member's name as one unwrapped row, so the tooltip is sized for the whole text.
-- Completed objectives keep Blizzard's own row, which draws its completion mark.
---@return true? consumed
local function _AddNativeObjectiveWithPlayer(tooltip, state, lineData)
    if (not state.playerName) or (not Questie.db.profile.enableTooltips) or (not _IsPublicTooltipTable(lineData)) then return end

    local text, rightText, completed = lineData.leftText, lineData.rightText, lineData.completed
    local fulfilled, required = lineData.numFulfilled, lineData.numRequired
    if issecretvalue and (issecretvalue(text) or issecretvalue(rightText) or issecretvalue(completed)
        or issecretvalue(fulfilled) or issecretvalue(required)) then
        return
    end
    if type(text) ~= "string" or rightText ~= nil or completed then return end

    -- The same progress color the target tooltips use for party members
    local counters = {}
    if type(fulfilled) == "number" and type(required) == "number" and required > 0 then
        counters = {fulfilled = fulfilled, required = required}
    end
    local color = QuestieLib:GetRGBForObjective(counters)
    tooltip:AddLine("   " .. color .. text .. "|r (" .. state.playerName .. ")", 238 / 255, 238 / 255, 238 / 255, false)
    state.consumed = lineData
    return true
end

---Applies Questie's quest formatting without replacing native rows or their completion decorations.
---Party member rows are replaced by a class colored name behind each of their objectives.
---@param tooltip GameTooltip
function QuestieTooltips.RegisterNativeQuestTooltip(tooltip)
    if nativeQuestTooltipStates[tooltip] then return end
    local state = {}
    nativeQuestTooltipStates[tooltip] = state
    QuestieTooltips:InitBlizzardTooltips()
    if not (TooltipDataProcessor and type(TooltipDataProcessor.AddLinePostCall) == "function"
        and type(tooltip.GetLeftLine) == "function" and Enum and Enum.TooltipDataLineType) then
        return
    end

    tooltip:HookScript("OnTooltipCleared", function()
        state.formatter = nil
        state.playerName = nil
        state.consumed = nil
    end)
    for _, name in ipairs({"QuestTitle", "QuestObjective"}) do
        local lineType = Enum.TooltipDataLineType[name]
        if lineType then
            TooltipDataProcessor.AddLinePostCall(lineType, function(frame, lineData)
                if frame ~= tooltip or frame:IsForbidden() or not Questie.db.profile.enableTooltips
                    or not _IsPublicTooltipTable(lineData) or state.consumed == lineData then
                    return
                end
                local text, index = lineData.leftText, lineData.lineIndex
                if (issecretvalue and issecretvalue(index)) or type(index) ~= "number"
                    or (not (issecretvalue and issecretvalue(text)) and type(text) ~= "string") then
                    return
                end
                local fontString = tooltip:GetLeftLine(index)
                if not fontString then return end
                state.formatter = state.formatter or Forever.CreateFormatter()
                -- Display-only writes: do not read FontStrings, mutate tooltip data or inspect completion.
                if name == "QuestTitle" then
                    state.playerName = nil
                    fontString:SetText(state.formatter.Title(lineData.id, text))
                else
                    local objective = state.formatter.Objective(text)
                    if state.playerName then
                        objective = objective .. " (" .. state.playerName .. ")"
                    end
                    fontString:SetText(objective)
                end
            end)
        end
    end
end

function QuestieTooltips:InitBlizzardTooltips()
    if nativeTooltipHooksInitialized or not (TooltipDataProcessor
        and type(TooltipDataProcessor.AddLinePreCall) == "function"
        and Enum and Enum.TooltipDataLineType and Enum.TooltipDataType) then
        return
    end
    nativeTooltipHooksInitialized = true
    if Questie.IsForever then
        GameTooltip:HookScript("OnTooltipCleared", function()
            nativeQuestFallback = false
            nativeQuestFormatter = nil
            nativeQuestPlayerName = nil
        end)
    end
    for _, name in ipairs({"QuestTitle", "QuestObjective", "QuestPlayer"}) do
        local lineType = Enum.TooltipDataLineType[name]
        if lineType then
            TooltipDataProcessor.AddLinePreCall(lineType, function(tooltip, lineData)
                local state = nativeQuestTooltipStates[tooltip]
                if state then
                    if name == "QuestPlayer" then
                        return _HideNativePlayerRow(state, lineData)
                    elseif name == "QuestObjective" then
                        return _AddNativeObjectiveWithPlayer(tooltip, state, lineData)
                    end
                    return
                end
                if Questie.IsForever then
                    return _ProcessNativeQuestLine(tooltip, lineData, name)
                end
                -- Keep the existing native-line suppression on MoP; this styling experiment is Forever-only.
                if not Questie.db.profile.enableTooltips then return end
                local info = tooltip.processingInfo
                local data = info and info.tooltipData
                local kind = data and data.type
                return kind == nil or kind == Enum.TooltipDataType.Unit or kind == Enum.TooltipDataType.Object
            end)
        end
    end
end
