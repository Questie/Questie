---@class MapIconTooltip
local MapIconTooltip = QuestieLoader:CreateModule("MapIconTooltip");
local _MapIconTooltip = {}
local tinsert = table.insert;

---@type QuestieReputation
local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieEvent
local QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type TooltipLayout
local TooltipLayout = QuestieLoader:ImportModule("TooltipLayout")
---@type QuestieComms
local QuestieComms = QuestieLoader:ImportModule("QuestieComms")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type QuestXP
local QuestXP = QuestieLoader:ImportModule("QuestXP")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")

---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")
local GetCoinTextureString = C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString


local REPUTATION_ICON_PATH = QuestieLib.AddonPath .. "Icons\\reputation.blp"
local REPUTATION_ICON_TEXTURE_SIZE = 14
local REPUTATION_ICON_TEXTURE = "|T" .. REPUTATION_ICON_PATH .. ":" .. REPUTATION_ICON_TEXTURE_SIZE .. ":" .. REPUTATION_ICON_TEXTURE_SIZE .. ":2:0|t"

local NEXT_QUEST_ICON_PATH = QuestieLib.AddonPath .. "Icons\\nextquest.blp"
local NEXT_QUEST_ICON_TEXTURE_SIZE = 16
local NEXT_QUEST_ICON_TEXTURE = "|T" .. NEXT_QUEST_ICON_PATH .. ":" .. NEXT_QUEST_ICON_TEXTURE_SIZE .. ":" .. NEXT_QUEST_ICON_TEXTURE_SIZE .. ":2:0|t"

local BREADCRUMB_QUEST_ICON_PATH = QuestieLib.AddonPath .. "Icons\\breadcrumbtooltip.png"
local BREADCRUMB_QUEST_ICON_TEXTURE_SIZE = 16
local BREADCRUMB_QUEST_ICON_TEXTURE = "|T" .. BREADCRUMB_QUEST_ICON_PATH .. ":" .. BREADCRUMB_QUEST_ICON_TEXTURE_SIZE .. ":" .. BREADCRUMB_QUEST_ICON_TEXTURE_SIZE .. ":2:0|t"


local lastTooltipShowTimestamp = GetTime()

-- Shown tooltips
-- MapIconTooltip alone keeps what each tooltip frame last showed for it. That state counts only while
-- its owner still holds the tooltip, so a frame that took the tooltip since needs no cleanup and is
-- never redrawn over. Owners ask GetOwner whether theirs still shows and end it with Release; Shift
-- redraws every one through Redraw.

---What a tooltip frame last showed for MapIconTooltip.
---@class MapIconTooltipShown
---@field owner Frame The frame it was shown for, which holds and anchors it.
---@field rebuild fun(tooltip: GameTooltip) Adds its rows to the cleared tooltip, reading Shift.

---@type table<GameTooltip, MapIconTooltipShown>
local shown = {}

---What a hovered map icon or patrol path last showed on a tooltip frame, so RefreshQuest can show it again.
---@class MapIconTooltipHover
---@field icon IconFrame The hovered icon.
---@field data IconData The icon's data then: a pooled icon showing other data is not the hovered one anymore.
---@field owner Frame? The frame holding a hovered path's tooltip; the icon itself when nil.
---@field icons IconFrame[]? The path's icons, listed wherever they are.
---@field iconData table<IconFrame, IconData> The data each listed icon had then.

---@type table<GameTooltip, MapIconTooltipHover>
local hovers = {}

-- helper function to format a label with a colon, respecting localization rules
---@param label string
---@return string
local function FormatLabelWithColon(label)
    local locale = GetLocale()
    if locale == "frFR" then
        return label .. " :"
    else
        return label .. ":"
    end
end

---Shows a map icon's tooltip: the quests and notes of the icons clustered around it on its map, and of
---any icons given. ShowForIcons renders them, again on a modifier key. What hovering the icon shows
---besides its tooltip, such as tints and highlights, belongs to QuestieFrame.ApplyHoverHighlights.
---@param self IconFrame
---@param Tooltip GameTooltip The tooltip frame to render into
---@param owner Frame? Frame owning the tooltip; self when nil. A hovered minimap path passes the minimap,
---since HereBeDragons may hide its NPC's icon and distance may fade it out.
---@param icons IconFrame[]? More icons to list wherever they are, however faded: a hovered minimap path
---passes its NPC's icons, one for each of its quests.
function MapIconTooltip.ShowOnTooltip(self, Tooltip, owner, icons)
    -- An icon faded out shows nothing when hovered itself. A hovered path shows, whatever its icon's fade.
    local _, _, _, alpha = self.texture:GetVertexColor();
    if alpha == 0 and not owner then
        Questie.Debug(Questie.DEBUG_DEVELOP, "[MapIconTooltip.ShowOnTooltip] Alpha of texture is 0, nothing to show")
        return
    end
    -- Only this tooltip's own owner is throttled; another owner's, such as a quest area's, is replaced.
    if GetTime() - lastTooltipShowTimestamp < 0.05 and Tooltip:IsShown() and Tooltip:IsOwned(owner or self) then
        Questie.Debug(Questie.DEBUG_DEVELOP, "[MapIconTooltip.ShowOnTooltip] Call has been too fast, not showing again")
        return
    end
    lastTooltipShowTimestamp = GetTime()

    -- A refresh shows the tooltip the same way again
    local iconData = {}
    for _, listed in ipairs(icons or {}) do
        iconData[listed] = listed.data
    end
    hovers[Tooltip] = {icon = self, data = self.data, owner = owner, icons = icons, iconData = iconData}

    local maxDistCluster = 1
    local mapId = WorldMapFrame:GetMapID();

    if C_Map and C_Map.GetMapInfo then
        local mapInfo = C_Map.GetMapInfo(mapId)
        if mapInfo then
            if (mapInfo.mapType == 0 or mapInfo.mapType == 1) then -- Cosmic or World
                maxDistCluster = 6
            elseif mapInfo.mapType == 2 then -- Continent
                maxDistCluster = 4
            end
        end
    end

    if self.miniMapIcon then
        if _MapIconTooltip:IsMinimapInside() then
            maxDistCluster = 0.3 / (1 + Minimap:GetZoom())
        else
            maxDistCluster = 0.5 / (1 + Minimap:GetZoom())
        end
    end

    -- FIXME: `data` can be nil here which leads to an error, will have to debug:
    -- https://discordapp.com/channels/263036731165638656/263040777658171392/627808795715960842
    -- happens when a note doesn't get removed after a quest has been finished, see #1170
    -- TODO: change how the logic works, so this [ObjectiveIndex?] can be nil
    -- it is nil on some notes like starters/finishers, because its for objectives. However, it needs to be an number here for duplicate checks
    if not self.data.ObjectiveIndex then
        self.data.ObjectiveIndex = 0
    end

    --for k,v in pairs(self.data.tooltip) do
    --Tooltip:AddLine(v);
    --end

    local usedText = {}
    local npcAndObjectOrder = {};
    local giverRankIcons = {} -- Giver name -> rank icon of a monster killed for a starting item
    local questOrder = {};
    local manualOrder = {}
    local manualListed = {}

    -- Tinting again before the hover's reset would save the tinted colors as the ones to restore.
    local tint = not self.data.touchedPins
    if tint then
        self.data.touchedPins = {}
    end
    ---@param icon IconFrame
    ---@param listed boolean? One of the given icons, listed wherever it is, however faded.
    local function handleMapIcon(icon, listed)
        local iconData = icon.data

        if not iconData then
            Questie.Error("[MapIconTooltip.ShowOnTooltip] handleMapIcon - iconData is nil! self.data.Id =", self.data.Id, "- Aborting!")
            return
        end

        -- Skip icons that are hidden (FakeHide'd or faded out), unless it's the hovered icon itself
        if icon ~= self and not listed and (icon.hidden or icon.texture.a == 0) then
            return
        end

        -- Listed icons count wherever they are; others only within the cluster distance of the hovered icon.
        local near = listed
        if not near and icon.x and icon.AreaID == self.AreaID then
            near = QuestieLib:Maxdist(icon.x, icon.y, self.x, self.y) < maxDistCluster
        end
        if near then
            if iconData.Type == "available" or iconData.Type == "complete" then
                if not npcAndObjectOrder[iconData.Name] then
                    npcAndObjectOrder[iconData.Name] = {};
                end

                local tip = _MapIconTooltip:GetAvailableOrCompleteTooltip(icon)
                npcAndObjectOrder[iconData.Name][tip.title] = tip
                -- Nearly every monster in a dungeon is elite, so there the rank tells nothing
                if not iconData.StarterInDungeon then
                    -- A monster killed for a quest's starting item is marked after its name by its rank
                    giverRankIcons[iconData.Name] = giverRankIcons[iconData.Name] or QuestieLib.GetRankMarkup(iconData.DropperRank)
                end
            elseif iconData.ObjectiveData and iconData.ObjectiveData.Description then
                -- Buttons can outlive a party objective or a local quest for several unload batches.
                local objective = iconData.ObjectiveData
                if objective.PendingRemoval or (not objective.IsPartyObjective and not ActiveQuests.Get(iconData.Id)) then
                    return
                end

                local key = iconData.Id
                if not questOrder[key] then
                    questOrder[key] = {};
                end

                local orderedTooltips = {}
                iconData.ObjectiveData:Update()
                local tooltips = _MapIconTooltip:GetObjectiveTooltip(icon)
                for _, tip in pairs(tooltips) do
                    tinsert(orderedTooltips, 1, tip);
                end
                for _, tip in pairs(orderedTooltips) do
                    local quest = questOrder[key]
                    _MapIconTooltip:AddTooltipsForQuest(icon, tip, quest, usedText)
                end
            elseif iconData.ManualTooltipData then
                -- Listed once per NPC or object, however many of its icons are near, but not once per title,
                -- as different ones can share a title, like the mailboxes
                local manual = iconData.ManualTooltipData
                if not manualListed[manual] then
                    manualListed[manual] = true
                    tinsert(manualOrder, manual)
                end
            end
            tooltipIcons[#tooltipIcons + 1] = icon
        end
    end

    -- Collect the entries of the icons shown on the hovered icon's map.
    if self.miniMapIcon then
        for icon, _ in pairs(HBDPins.activeMinimapPins) do
            handleMapIcon(icon)
        end
    else
        for icon in HBDPins.EnumerateWorldMapIcons() do
            handleMapIcon(icon)
        end
    end
    -- HereBeDragons hides icons out of range, and distance fades them out; given icons count anyway.
    for _, icon in ipairs(icons or {}) do
        handleMapIcon(icon, true)
    end

    MapIconTooltip.ShowForIcons(owner or self, tooltipIcons, Tooltip)
end

---Shows the map icon tooltip for exactly these icons, wherever they are and however faded, at the
---cursor. `owner` holds it until another frame takes the tooltip or `Release` ends it; Redraw renders
---it again meanwhile.
---@param owner Frame Holds the tooltip, which hides with it. Only a world map icon owner adds Journey's shift-click hint.
---@param icons IconFrame[] At least one icon with data. Objectives repeated across icons are listed once.
---@param tooltip GameTooltip
---@param objectivePrefix (fun(icon: IconFrame): string)? Text before each icon's own objective line; party lines get none.
function MapIconTooltip.ShowForIcons(owner, icons, tooltip, objectivePrefix)
    tooltip:SetOwner(owner, "ANCHOR_CURSOR")

    local usedText = {}
    local npcAndObjectOrder = {};
    local giverRankIcons = {} -- Giver name -> rank icon of a monster killed for a starting item
    local questOrder = {};
    local manualOrder = {}
    for _, icon in ipairs(icons) do
        local iconData = icon.data
        if iconData.Type == "available" or iconData.Type == "complete" then
            if not npcAndObjectOrder[iconData.Name] then
                npcAndObjectOrder[iconData.Name] = {};
            end

            local tip = _MapIconTooltip:GetAvailableOrCompleteTooltip(icon)
            npcAndObjectOrder[iconData.Name][tip.title] = tip
            -- Nearly every monster in a dungeon is elite, so there the rank tells nothing
            if not iconData.StarterInDungeon then
                giverRankIcons[iconData.Name] = giverRankIcons[iconData.Name] or DROPPER_RANK_ICON_TEXTURES[iconData.DropperRank]
            end
        elseif iconData.ObjectiveData and iconData.ObjectiveData.Description then
            local key = iconData.Id
            if not questOrder[key] then
                questOrder[key] = {};
            end

            local orderedTooltips = {}
            iconData.ObjectiveData:Update()
            local tooltips = _MapIconTooltip:GetObjectiveTooltip(icon, objectivePrefix and objectivePrefix(icon))
            for _, tip in pairs(tooltips) do
                tinsert(orderedTooltips, 1, tip);
            end
            for _, tip in pairs(orderedTooltips) do
                local quest = questOrder[key]
                _MapIconTooltip:AddTooltipsForQuest(icon, tip, quest, usedText)
            end
        elseif iconData.ManualTooltipData then
            manualOrder[iconData.ManualTooltipData.Title] = iconData.ManualTooltipData
        end
    end

    tooltip.npcAndObjectOrder = npcAndObjectOrder
    tooltip.giverRankIcons = giverRankIcons
    tooltip.questOrder = questOrder
    tooltip.manualOrder = manualOrder
    tooltip.miniMapIcon = owner.miniMapIcon

    -- Texture indents are more robust than raw spaces in tooltip layout.
    -- Base indent is 6 UI units, then each deeper level scales by 1.5.
    local indent = 6 -- 6 UI units is around two spaces.
    local indentScale = 1.5
    local indentHalf, indentHalfWidth = TooltipLayout.CreateIndentUI(indent / 2) -- 3
    local indentTwo, indentTwoWidth = TooltipLayout.CreateIndentUI(indent * (indentScale ^ 1)) -- 9
    local indentThree = TooltipLayout.CreateIndentUI(indent * (indentScale ^ 2)) -- 13.5
    local indentSix = TooltipLayout.CreateIndentUI(indent * (indentScale ^ 3)) -- 20.25
    local indentReputation = TooltipLayout.CreateIndentUI(REPUTATION_ICON_TEXTURE_SIZE) -- 14
    local nextQuestLabelPrefix = indentTwo .. NEXT_QUEST_ICON_TEXTURE .. indentHalf -- Keep this in sync with nextQuestTitleIndent.
    local nextQuestTitleIndent = TooltipLayout.CreateIndentUI(indentTwoWidth + NEXT_QUEST_ICON_TEXTURE_SIZE + indentHalfWidth)
    local breadcrumbLabelPrefix = indentTwo .. BREADCRUMB_QUEST_ICON_TEXTURE .. indentHalf -- Keep this in sync with breadcrumbTitleIndent.
    local breadcrumbTitleIndent = TooltipLayout.CreateIndentUI(indentTwoWidth + BREADCRUMB_QUEST_ICON_TEXTURE_SIZE + indentHalfWidth)

    ---Lists the quests that follow a quest in its chain under a "Next in chain" label, up to the first one
    ---Questie hides or the player's race, class or professions rule out. A step split by class or race shows
    ---the player's quest, see QuestieDB.GetNextQuestInChain.
    ---@param tooltipRows TooltipLayoutRowBuilder
    ---@param questId QuestId
    local function _AddNextInChainRows(tooltipRows, questId)
        local DoableStates = QuestieDB.DoableStates
        local nextQuestId = QuestieDB.GetNextQuestInChain(questId)
        if nextQuestId == 0 then nextQuestId = QuestieDB.QueryQuestSingle(questId, "breadcrumbForQuestId") or 0 end
        if nextQuestId > 0 and (not QuestieCorrections.hiddenQuests[nextQuestId]) then
            local _, _, returnReason = QuestieDB.IsDoableVerbose(nextQuestId, true, true)
            local firstInChain = true;
            local visitedQuestIds = {}
            while nextQuestId > 0 and (not visitedQuestIds[nextQuestId]) and (not QuestieCorrections.hiddenQuests[nextQuestId]) and
                (returnReason ~= DoableStates.WRONG_RACE and returnReason ~= DoableStates.WRONG_CLASS and
                returnReason ~= DoableStates.PROFESSION_MISSING and returnReason ~= DoableStates.PROFESSION_SPECIALIZATION) do
                visitedQuestIds[nextQuestId] = true
                if firstInChain then
                    tooltipRows:AddLine(nextQuestLabelPrefix .. l10n("Next in chain") .. l10n(": "), 0.86, 0.86, 0.86)
                    firstInChain = false
                end
                local nextQuestLevel, _ = QuestieLib.GetEffectiveQuestLevel(nextQuestId)
                local questTitle, rewardString = _MapIconTooltip.GetNextQuestInChainLines(nextQuestId, nextQuestLevel, nextQuestTitleIndent)
                tooltipRows:AddDoubleLine(questTitle, rewardString, 1, 1, 1)

                local nextNextQuestId = QuestieDB.GetNextQuestInChain(nextQuestId)
                if nextNextQuestId == 0 then nextNextQuestId = QuestieDB.QueryQuestSingle(nextQuestId, "breadcrumbForQuestId") or 0 end
                if nextNextQuestId > 0 then
                    nextQuestId = nextNextQuestId
                    -- check availability for the next nextQuestId
                    _, _, returnReason = QuestieDB.IsDoableVerbose(nextQuestId, true, true)
                else
                    break
                end
            end
        end
    end

    ---@param self GameTooltip
    local function rebuild(self)
        -- Build rows first so description wrapping cannot change the width used to wrap itself.
        local shift = IsShiftKeyDown()
        local haveGiver = false -- hack
        local firstLine = true;
        local tooltipRows = TooltipLayout:CreateRows()

        -- tooltips for quest icons on the map
        -- Givers by name, each with its quests by level. The entries were collected into tables, which
        -- pairs walks in no particular order, so the order would otherwise change with how they were collected.
        local giverNames = {}
        for name in pairs(self.npcAndObjectOrder) do giverNames[#giverNames + 1] = name end
        table.sort(giverNames)
        for _, npcOrObjectName in ipairs(giverNames) do -- this logic really needs to be improved
            local quests = self.npcAndObjectOrder[npcOrObjectName]
            local rankIcon = self.giverRankIcons[npcOrObjectName]
            local giverLabel = rankIcon and (npcOrObjectName .. " " .. rankIcon) or npcOrObjectName
            haveGiver = true
            if shift and (not firstLine) then
                -- Spacer between NPCs
                tooltipRows:AddLine("             ")
            end
            if (firstLine and not shift) then
                tooltipRows:AddDoubleLine(giverLabel, l10n("(") .. l10n("Hold Shift") .. l10n(")"), 0.2, 1, 0.2, 0.43, 0.43, 0.43);
                firstLine = false;
            elseif (firstLine and shift) then
                tooltipRows:AddLine(giverLabel, 0.2, 1, 0.2);
                firstLine = false;
            else
                tooltipRows:AddLine(giverLabel, 0.2, 1, 0.2);
            end

            -- A giver's quests are keyed by title; sorting by level needs them by quest ID.
            local questsById = {}
            for _, questData in pairs(quests) do questsById[questData.questId] = questData end
            for _, questId in ipairs(QuestieLib:SortQuestIDsByLevel(questsById, true)) do
                local questData = questsById[questId]
                local reputationReward = QuestieReputation.GetReputationReward(questData.questId)

                if questData.title ~= nil then
                    local quest = QuestieDB.GetQuest(questData.questId)
                    local rewardString = ""
                    if (quest and shift) then
                        local xpReward = QuestXP:GetQuestLogRewardXP(questData.questId, Questie.db.profile.showQuestXpAtMaxLevel)
                        if xpReward > 0 then
                            rewardString = QuestieLib:PrintDifficultyColor(quest.level, l10n("(") .. l10n("%s xp", FormatLargeNumber(xpReward)) .. l10n(")") .. " ",
                                QuestieDB.IsRepeatable(questData.questId), QuestieEvent.IsEventQuest(questData.questId), QuestieDB.IsPvPQuest(questData.questId), questData.questId)
                        end

                        local moneyReward = QuestXP.GetQuestRewardMoney(questData.questId)
                        if moneyReward > 0 then
                            rewardString = rewardString .. Questie:Colorize(l10n("(") .. GetCoinTextureString(moneyReward) .. l10n(")") .. " ", "white")
                        end
                    end
                    rewardString = rewardString .. questData.type

                    if (not shift) and next(reputationReward) then
                        tooltipRows:AddDoubleLine(REPUTATION_ICON_TEXTURE .. " " .. questData.title, rewardString, 1, 1, 1, 1, 1, 0);
                    else
                        if shift then
                            tooltipRows:AddDoubleLine(questData.title, rewardString, 1, 1, 1, 1, 1, 0);
                        else
                            -- We indent the same width as the reputation icon
                            tooltipRows:AddDoubleLine(indentReputation .. " " .. questData.title, rewardString, 1, 1, 1, 1, 1, 0);
                        end
                    end
                    -- Add dungeon information if this is a dungeon quest
                    if shift and quest then
                        local zoneOrSort = quest.zoneOrSort
                        if zoneOrSort and zoneOrSort > 0 then
                            local localizedDungeonName = ZoneDB:GetLocalizedDungeonName(zoneOrSort)
                            if localizedDungeonName then
                                tooltipRows:AddLine(indentTwo .. FormatLabelWithColon(l10n("Instance")) .. " " .. localizedDungeonName, 0.7, 0.7, 0.7)
                            end
                        end
                    end
                end
                if questData.subData and shift then
                    local dataType = type(questData.subData)
                    if dataType == "table" then
                        for _, rawLine in pairs(questData.subData) do
                            tooltipRows:AddDescription(rawLine, indentTwo, 0.86, 0.86, 0.86);
                        end
                    elseif dataType == "string" then
                        tooltipRows:AddDescription(questData.subData, indentTwo, 0.86, 0.86, 0.86);
                    end
                end

                if shift and next(reputationReward) then
                    local rewardString = QuestieReputation.GetReputationRewardString(reputationReward)
                    -- Apply color through AddLine args so description wrapping cannot split color escape sequences.
                    tooltipRows:AddDescription(REPUTATION_ICON_TEXTURE .. " " .. rewardString, indentTwo, Questie:ColorizeRGB("reputationBlue"))
                end

                if shift and Questie.db.profile.enableTooltipsBreadcrumbQuests then
                    local breadcrumbs = QuestieDB.QueryQuestSingle(questData.questId, "breadcrumbs")
                    if breadcrumbs then
                        local firstBreadcrumb = true
                        local exclusiveQuestCompleted = false
                        for _, breadcrumbId in ipairs(breadcrumbs) do
                            local exclusiveQuests = QuestieDB.QueryQuestSingle(breadcrumbId, "exclusiveTo")
                            if exclusiveQuests then
                                for _, exclusiveQuestId in pairs(exclusiveQuests) do
                                    if Questie.db.char.complete[exclusiveQuestId] or ActiveQuests.Get(exclusiveQuestId) then
                                        exclusiveQuestCompleted = true
                                        break
                                    end
                                end
                            end
                        end
                        for _, breadcrumbId in ipairs(breadcrumbs) do
                            local requiredRaces = QuestieDB.QueryQuestSingle(breadcrumbId, "requiredRaces")
                            local requiredClasses = QuestieDB.QueryQuestSingle(breadcrumbId, "requiredClasses")
                            local availableUntilCompleted = QuestieDB.QueryQuestSingle(breadcrumbId, "availableUntilCompleted")
                            if (not QuestieCorrections.hiddenQuests[breadcrumbId]) and (not Questie.db.char.complete[breadcrumbId]) and
                                QuestiePlayer.HasRequiredRace(requiredRaces) and QuestiePlayer.HasRequiredClass(requiredClasses) and
                                (not exclusiveQuestCompleted) and (not Questie.db.char.complete[availableUntilCompleted]) then
                                if firstBreadcrumb then
                                    tooltipRows:AddLine(breadcrumbLabelPrefix .. l10n("Breadcrumb Quests") .. l10n(": "), 0.86, 0.86, 0.86)
                                    firstBreadcrumb = false
                                end
                                local breadcrumbLevel, _ = QuestieLib.GetEffectiveQuestLevel(breadcrumbId)
                                local questTitle, rewardString = _MapIconTooltip.GetNextQuestInChainLines(breadcrumbId, breadcrumbLevel, breadcrumbTitleIndent)
                                tooltipRows:AddDoubleLine(questTitle, rewardString, 1, 1, 1)
                            end
                        end
                    end
                end

                if shift and Questie.db.profile.enableTooltipsNextInChain then
                    _AddNextInChainRows(tooltipRows, questData.questId)
                end
            end
        end

        -- tooltips for objectives of active quests, by quest level
        for _, questId in ipairs(QuestieLib:SortQuestIDsByLevel(self.questOrder, true)) do -- this logic really needs to be improved
            local textList = self.questOrder[questId]
            ---@type Quest
            local quest = QuestieDB.GetQuest(questId);
            local questTitle = QuestieLib:GetColoredQuestName(questId, Questie.db.profile.enableTooltipsQuestLevel, true, Questie.db.profile.showQuestIDs.tooltip);
            local xpReward = QuestXP:GetQuestLogRewardXP(questId, Questie.db.profile.showQuestXpAtMaxLevel) or 0
            local rewardString = xpReward > 0 and
                QuestieLib:PrintDifficultyColor(quest.level, l10n("(") .. l10n("%s xp", FormatLargeNumber(xpReward)) .. l10n(")") .. " ",
                    QuestieDB.IsRepeatable(questId), QuestieEvent.IsEventQuest(questId), QuestieDB.IsPvPQuest(questId), questId) or ""
            if haveGiver then
                if shift and xpReward > 0 then
                    tooltipRows:AddLine(" ");
                    tooltipRows:AddDoubleLine(questTitle, rewardString .. l10n("(") .. l10n("Active") .. l10n(")"), 0.2, 1, 0.2, 1, 1, 0);
                    haveGiver = false -- looks better when only the first one shows (active)
                else
                    tooltipRows:AddLine(" ");
                    tooltipRows:AddDoubleLine(questTitle, l10n("(") .. l10n("Active") .. l10n(")"), 1, 1, 1, 1, 1, 0);
                    haveGiver = false -- looks better when only the first one shows (active)
                end
            else
                if (quest and shift and xpReward > 0) then
                    tooltipRows:AddDoubleLine(questTitle, rewardString, 0.2, 1, 0.2, 1, 0, 1); -- magenta to spot any missing text color
                    firstLine = false;
                elseif (firstLine and not shift) then
                    tooltipRows:AddDoubleLine(questTitle, l10n("(") .. l10n("Hold Shift") .. l10n(")"), 0.2, 1, 0.2, 0.43, 0.43, 0.43); --"(Shift+click)"
                    firstLine = false;
                else
                    tooltipRows:AddLine(questTitle);
                end
            end

            -- Used to get the white color for the quests which don't have anything to collect
            local defaultQuestColor = QuestieLib:GetRGBForObjective({})

            -- Add what dungeon this is in if this is a dungeon quest
            if shift and quest then
                local zoneOrSort = quest.zoneOrSort
                if zoneOrSort and zoneOrSort > 0 then
                    local localizedDungeonName = ZoneDB:GetLocalizedDungeonName(zoneOrSort)
                    if localizedDungeonName then
                        tooltipRows:AddLine(indentTwo .. FormatLabelWithColon(l10n("Instance")) .. " " .. localizedDungeonName, 0.7, 0.7, 0.7)
                    end
                end
            end

            if shift then
                local creatureLevels = QuestieDB:GetCreatureLevels(quest) -- Data for min and max level
                local addedCreatureNames = {}
                for _, textData in pairs(textList) do
                    for textLine, nameData in pairs(textData) do
                        local dataType = type(nameData)
                        if dataType == "table" then
                            for name in pairs(nameData) do
                                if (not addedCreatureNames[name]) then
                                    addedCreatureNames[name] = true
                                    name = _MapIconTooltip.GetLevelString(creatureLevels, name)
                                    tooltipRows:AddLine(indentThree .. "|cFFDDDDDD" .. name);
                                end
                            end
                        elseif dataType == "string" and (not addedCreatureNames[nameData]) then
                            addedCreatureNames[nameData] = true
                            nameData = _MapIconTooltip.GetLevelString(creatureLevels, nameData)
                            tooltipRows:AddLine(indentThree .. "|cFFDDDDDD" .. nameData);
                        end
                        tooltipRows:AddLine(indentSix .. defaultQuestColor .. textLine);
                    end
                end
            else
                for _, textData in pairs(textList) do
                    for textLine, _ in pairs(textData) do
                        tooltipRows:AddLine(indentThree .. defaultQuestColor .. textLine);
                    end
                end
            end

            -- Below the objectives, so they stay right under the quest they belong to.
            if shift and Questie.db.profile.enableTooltipsNextInChain and Questie.db.profile.enableTooltipsNextInChainOnActiveQuests then
                _AddNextInChainRows(tooltipRows, questId)
            end
        end

        if next(self.npcAndObjectOrder) and next(self.manualOrder) then
            -- Spacer before townsfolk
            tooltipRows:AddLine("             ")
        end

        -- Manually activated icons through Journey
        for _, data in ipairs(self.manualOrder) do
            local body = data.Body
            tooltipRows:AddLine(data.Title)
            for _, stringOrTable in ipairs(body) do
                local dataType = type(stringOrTable)
                if dataType == "string" then
                    tooltipRows:AddLine(stringOrTable)
                elseif dataType == "table" then
                    tooltipRows:AddDoubleLine(stringOrTable[1], "|cFFffffff" .. stringOrTable[2] .. "|r") --normal, white
                end
            end
            if self.miniMapIcon == false and not data.disableShiftToRemove then
                tooltipRows:AddLine(Questie:Colorize(l10n("Shift-click to hide"), "gray")) -- gray
            end
        end

        -- Measure fixed rows, expand descriptions, then render once to avoid dynamic width feedback.
        TooltipLayout:Render(self, tooltipRows)
    end
    shown[tooltip] = {owner = owner, rebuild = rebuild}
    rebuild(tooltip)
    tooltip:SetFrameStrata("TOOLTIP")
    tooltip:Show()
end

---Shows a tooltip again if it is still open for the hovered map icon or patrol path and lists the quest.
---@param tooltip GameTooltip
---@param hover MapIconTooltipHover
---@param questId QuestId
local function _RefreshTooltip(tooltip, hover, questId)
    local icon, owner = hover.icon, hover.owner
    -- Icons are pooled: one unloaded or reused since the tooltip was shown is not the hovered one anymore
    if MapIconTooltip.GetOwner(tooltip) ~= (owner or icon) or icon.data ~= hover.data
        or (not (tooltip.questOrder and tooltip.questOrder[questId])) then
        return
    end
    -- Showing a faded out icon's tooltip does nothing, so the old one would stay without its highlights
    local _, _, _, alpha = icon.texture:GetVertexColor()
    if alpha == 0 and not owner then
        return
    end

    local icons
    if hover.icons then
        -- Some may have been unloaded or reused since
        icons = {}
        for _, listed in ipairs(hover.icons) do
            if listed.data and listed.data == hover.iconData[listed] then
                icons[#icons + 1] = listed
            end
        end
    end

    -- The hover keeps its highlights: only the tooltip is shown again.
    -- Showing again within the throttle of the previous show would do nothing
    lastTooltipShowTimestamp = 0
    MapIconTooltip.ShowOnTooltip(icon, tooltip, owner, icons)
end

---Shows the open tooltip of a hovered map icon or patrol path again if it lists the quest. A tooltip collects its rows,
---the progress of party members included, when it is shown, and a still mouse keeps hovering, so it would keep the old progress.
---@param questId QuestId
function MapIconTooltip.RefreshQuest(questId)
    for tooltip, hover in pairs(hovers) do
        _RefreshTooltip(tooltip, hover, questId)
    end
end

---Ends the map icon tooltip shown for `owner`: hides the tooltip while `owner` still holds it, and
---stops Redraw from rendering it. A map icon tooltip shown since for another frame is left alone.
---@param owner Frame
---@param tooltip GameTooltip
function MapIconTooltip.Release(owner, tooltip)
    local state = shown[tooltip]
    if state and state.owner == owner then shown[tooltip] = nil end
    if tooltip:IsOwned(owner) then tooltip:Hide() end
end

---The frame a map icon tooltip shows for on `tooltip`, while that frame still holds it. Answers both
---"is a map icon tooltip showing" and, compared with a frame, "is mine still showing".
---@param tooltip GameTooltip
---@return Frame? owner nil while the tooltip is hidden, was released, or another frame took it.
function MapIconTooltip.GetOwner(tooltip)
    local state = shown[tooltip]
    if state and tooltip:IsShown() and tooltip:IsOwned(state.owner) then
        return state.owner
    end
end

---Renders every map icon tooltip still held by its owner again, at the same anchor: Shift changes
---the detail it shows.
function MapIconTooltip.Redraw()
    for tooltip, state in pairs(shown) do
        if tooltip:IsShown() and tooltip:IsOwned(state.owner) then
            -- The gamepad's tooltip sits ANCHOR_RIGHT, beside its cursor.
            local anchor = tooltip:GetAnchorType()
            tooltip:Hide()
            tooltip:ClearLines()
            tooltip:SetOwner(state.owner, anchor)
            state.rebuild(tooltip)
            tooltip:SetFrameStrata("TOOLTIP")
            tooltip:Show()
        end
    end
end

local isLastMinimapInside, lastMinimapInsideCheckTimestamp

function _MapIconTooltip:IsMinimapInside()
    if lastMinimapInsideCheckTimestamp and GetTime() - lastMinimapInsideCheckTimestamp < 1 then
        return isLastMinimapInside
    end
    local tempzoom = 0;
    if (GetCVar("minimapZoom") == GetCVar("minimapInsideZoom")) then
        if (GetCVar("minimapInsideZoom") + 0 >= 3) then
            Minimap:SetZoom(Minimap:GetZoom() - 1);
            tempzoom = 1;
        else
            Minimap:SetZoom(Minimap:GetZoom() + 1);
            tempzoom = -1;
        end
    end
    if (GetCVar("minimapInsideZoom") + 0 == Minimap:GetZoom()) then
        Minimap:SetZoom(Minimap:GetZoom() + tempzoom);
        isLastMinimapInside = true
        lastMinimapInsideCheckTimestamp = GetTime()
        return true
    else
        isLastMinimapInside = false
        lastMinimapInsideCheckTimestamp = GetTime()
        Minimap:SetZoom(Minimap:GetZoom() + tempzoom);
        return false
    end
end

--- Get the quest tag to display in the tooltip
---@param quest Quest
---@return string tag
local function _GetQuestTag(quest)
    if quest.Type == "complete" then
        return l10n("(") .. l10n("Complete") .. l10n(")");
    else
        local questTagId, questTagName = QuestieDB.GetQuestTagInfo(quest.Id)

        if (QuestieEvent and QuestieEvent.activeQuests[quest.Id]) then
            return l10n("(") .. l10n("Event") .. l10n(")");
        elseif (questTagId == 41) then
            if QuestieDB.IsDailyQuest(quest.Id) then
                return l10n("(") .. l10n("Daily PvP") .. l10n(")");
            end
            return l10n("(") .. l10n("PvP") .. l10n(")");
        elseif (questTagId == 102) then
            if QuestieDB.IsWeeklyQuest(quest.Id) then
                return l10n("(") .. l10n("Weekly Account") .. l10n(")");
            elseif QuestieDB.IsDailyQuest(quest.Id) then
                return l10n("(") .. l10n("Daily Account") .. l10n(")");
            end
            return l10n("(") .. l10n("Account") .. l10n(")");
        elseif (QuestieDB.IsWeeklyQuest(quest.Id)) then
            -- These show as "Raid"
            if questTagId == 62 then
                return l10n("(") .. (RAID or l10n("Raid")) .. l10n(")");
            end
            return l10n("(") .. (WEEKLY or l10n("Weekly")) .. l10n(")");
        elseif (QuestieDB.IsMonthlyQuest(quest.Id)) then
            return l10n("(") .. (l10n("Monthly")) .. l10n(")");
        elseif (QuestieDB.IsDailyQuest(quest.Id)) then
            if questTagId == 81 then
                return l10n("(") .. l10n("Daily Dungeon") .. l10n(")");
            elseif questTagId == 85 then
                return l10n("(") .. l10n("Daily Heroic") .. l10n(")");
            elseif questTagId == 294 then
                return l10n("(") .. l10n("Daily Celestial") .. l10n(")");
            end
            return l10n("(") .. (DAILY or l10n("Daily")) .. l10n(")");
        elseif (QuestieDB.IsRepeatable(quest.Id)) then
            return l10n("(") .. l10n("Repeatable") .. l10n(")");
            --  Group(Elite)       Class               Raid                Dungeon             World Event         Legendary           Escort              Heroic              Raid(10)            Raid(25)            Scenario            Celestial
        elseif (questTagId == 1 or questTagId == 21 or questTagId == 62 or questTagId == 81 or questTagId == 82 or questTagId == 83 or questTagId == 84 or questTagId == 85 or questTagId == 88 or questTagId == 89 or questTagId == 98 or questTagId == 294) then
            return l10n("(") .. questTagName .. l10n(")");
        elseif (Questie.IsSoD and QuestieDB.IsSoDRuneQuest(quest.Id)) then
            return l10n("(") .. l10n("Rune") .. l10n(")");
        else
            return l10n("(") .. l10n("Available") .. l10n(")");
        end
    end
end

function _MapIconTooltip:GetAvailableOrCompleteTooltip(icon)
    local tip = {};
    tip.type = _GetQuestTag(icon.data)
    tip.title = QuestieLib:GetColoredQuestName(icon.data.Id, Questie.db.profile.enableTooltipsQuestLevel, false, Questie.db.profile.showQuestIDs.tooltip)
    tip.subData = icon.data.QuestData.Description
    tip.questId = icon.data.Id;

    return tip
end

---@param icon IconFrame
---@param prefix string? Placed before the local objective line.
function _MapIconTooltip:GetObjectiveTooltip(icon, prefix)
    local tooltips = {}
    local iconData = icon.data
    -- Local wording comes from the accepted cache. Party-only objectives carry validated API wording
    -- from their loading path; it is a template for remote progress, never a local progress line.
    local objective = iconData.ObjectiveData
    local cached = QuestLogCache.TryGetQuest(iconData.Id)
    local native = cached and not objective.IsPartyObjective and not objective.IsSourceItem and not objective.IsRequiredSourceItem
        and cached.objectives[iconData.ObjectiveIndex]
    local nativeText = native and native.text or objective.NativeText
    local text = objective.Description or ""
    local color = QuestieLib:GetRGBForObjective(objective)
    if native then
        text = color .. native.text
    elseif iconData.ObjectiveData.Needed then
        if iconData.ObjectiveData.Type == "spell" and iconData.ObjectiveData.spawnList[iconData.ObjectiveTargetId].ItemId then
            text = color .. tostring(QuestieDB.QueryItemSingle(iconData.ObjectiveData.spawnList[iconData.ObjectiveTargetId].ItemId, "name"))
        else
            text = color .. tostring(iconData.ObjectiveData.Collected) .. "/" .. tostring(iconData.ObjectiveData.Needed) .. " " .. text
        end
    end
    if QuestieComms then
        local anotherPlayer = false;
        local quest = QuestieComms:GetQuest(iconData.Id)
        if quest then
            for playerName, objectiveData in pairs(quest) do
                local playerInfo = QuestiePlayer:GetPartyMemberByName(playerName)
                local playerColor
                local playerType = ""
                if playerInfo then
                    playerColor = "|c" .. playerInfo.colorHex
                else
                    playerColor = QuestieComms.remotePlayerClasses[playerName]
                    if playerColor then
                        playerColor = Questie:GetClassColor(playerColor)
                        playerType = " " .. l10n("(") .. l10n("Nearby") .. l10n(")")
                    end
                end
                if not playerColor then
                    -- We have this player's objective data but can't resolve their class;
                    -- show the name anyway instead of silently dropping the line.
                    playerColor = "|cFFCCCCCC"
                end
                if playerColor then
                    local objectiveEntry = objectiveData[iconData.ObjectiveIndex]
                    if not objectiveEntry then
                        Questie.Debug(Questie.DEBUG_DEVELOP, "[_MapIconTooltip:GetObjectiveTooltip] No objective data for quest", quest.Id)
                        objectiveEntry = {} -- This will make "GetRGBForObjective" return default color
                    end
                    local remoteColor = QuestieLib:GetRGBForObjective(objectiveEntry)
                    local colorizedPlayerName = " " .. l10n("(") .. playerColor .. playerName .. "|r" .. remoteColor .. l10n(")") .. "|r" .. playerType
                    local remoteText = objective.Description or ""

                    if objectiveEntry and objectiveEntry.fulfilled and objectiveEntry.required then
                        local fulfilled = objectiveEntry.fulfilled;
                        local required = objectiveEntry.required;
                        local replacedText = QuestieLib.ReplaceObjectiveTextProgress(nativeText, fulfilled, required)
                        local fallbackText
                        if objective.Type == "event" then
                            -- Event objectives (triggerEnd) show no counter; mark completion in text since minimal color mode can't
                            fallbackText = (fulfilled >= required) and (remoteText .. " " .. l10n("(") .. l10n("Complete") .. l10n(")")) or remoteText
                        else
                            fallbackText = tostring(fulfilled) .. "/" .. tostring(required) .. " " .. remoteText
                        end
                        remoteText = remoteColor .. (replacedText or fallbackText)
                            .. colorizedPlayerName
                    else
                        remoteText = remoteColor .. remoteText .. colorizedPlayerName;
                    end
                    local partyMemberTip = {
                        [remoteText] = {},
                    }
                    if iconData.Name then
                        partyMemberTip[remoteText][iconData.Name] = true;
                    end
                    tinsert(tooltips, partyMemberTip);
                    anotherPlayer = true;
                end
            end
            -- Don't label the objective with the local player's name when it belongs to a
            -- party member and the local player doesn't have the quest themselves.
            if anotherPlayer and (not iconData.ObjectiveData.IsPartyObjective) then
                local name = GetUnitName("player", true);
                local playerClass = UnitClassBase("player")
                local _, _, _, argbHex = GetClassColor(playerClass)
                name = " " .. l10n("(") .. "|c" .. argbHex .. name .. "|r" .. color .. l10n(")") .. "|r";
                text = text .. name;
            end
        end
    end

    -- For a party member's objective the local player doesn't have, skip the unattributed
    -- objective line; the per-player lines above already cover it. Keep it as a fallback if
    -- no party lines were added, so the tooltip is never empty.
    if (not iconData.ObjectiveData.IsPartyObjective) or (#tooltips == 0) then
        text = (prefix or "") .. text
        local t = {
            [text] = {},
        }
        if iconData.Name then
            t[text][iconData.Name] = true;
        end
        tinsert(tooltips, 1, t);
    end
    return tooltips
end

function _MapIconTooltip:AddTooltipsForQuest(icon, tip, quest, usedText)
    for text, nameTable in pairs(tip) do
        local data = {}
        data[text] = nameTable
        -- Add the data for the first time
        if not usedText[icon.data.Id] then
            usedText[icon.data.Id] = {
                [text] = true
            }
            tinsert(quest, data)
            -- add another line to an existing entry
        elseif not usedText[icon.data.Id][text] then
            tinsert(quest, data)
            usedText[icon.data.Id][text] = true
        else
            --We want to add more NPCs as possible candidates when shift is pressed.
            if icon.data.Name then
                for dataIndex, _ in pairs(quest) do
                    if quest[dataIndex][text] then
                        quest[dataIndex][text][icon.data.Name] = true;
                    end
                end
            end
        end
    end
end

---@param creatureLevels table<string, table<number, number, number>>
---@param name string
---@return string
function _MapIconTooltip.GetLevelString(creatureLevels, name)
    local levelString = name
    if creatureLevels[name] then
        local rank = creatureLevels[name][3]
        -- Handle Boss case
        if rank and rank == 3 then
            return levelString .. " " .. l10n("(") .. "??" .. l10n(")") .. l10n(" ") .. l10n("(") .. l10n("Boss") .. l10n(")")
        end
        
        -- Handle regular case
        local minLevel = creatureLevels[name][1]
        local maxLevel = creatureLevels[name][2]
        if minLevel == maxLevel then
            levelString = name .. " " .. l10n("(") .. minLevel
        else
            levelString = name .. " " .. l10n("(") .. minLevel .. "-" .. maxLevel
        end

        if rank and rank == 1 then
            levelString = levelString .. "+"
        end

        levelString = levelString .. l10n(")")
    end
    return levelString
end

---@param questId QuestId
---@param questLevel number
---@param indent string
---@return string, string
function _MapIconTooltip.GetNextQuestInChainLines(questId, questLevel, indent)
    local questTitle = QuestieLib:GetColoredQuestName(questId, Questie.db.profile.enableTooltipsQuestLevel, false, Questie.db.profile.showQuestIDs.tooltip);

    local nextQuestXpRewardString = "";
    local xpReward = QuestXP:GetQuestLogRewardXP(questId, Questie.db.profile.showQuestXpAtMaxLevel)
    if xpReward > 0 then
        nextQuestXpRewardString = QuestieLib:PrintDifficultyColor(questLevel, l10n("(") .. l10n("%s xp", FormatLargeNumber(xpReward)) .. l10n(")") .. " ",
            QuestieDB.IsRepeatable(questId), QuestieEvent.IsEventQuest(questId), QuestieDB.IsPvPQuest(questId), questId)
    end

    local nextQuestMoneyRewardString = "";
    local moneyReward = QuestXP.GetQuestRewardMoney(questId)
    if moneyReward > 0 then
        nextQuestMoneyRewardString = Questie:Colorize(l10n("(") .. GetCoinTextureString(moneyReward) .. l10n(")") .. " ", "white")
    end

    return indent .. questTitle, nextQuestXpRewardString .. nextQuestMoneyRewardString
end
