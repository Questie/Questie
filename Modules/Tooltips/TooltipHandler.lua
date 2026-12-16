local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips");
local _QuestieTooltips = QuestieTooltips.private

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type DistanceUtils
local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")

local lastGuid

-- Forever can hide unit and tooltip values, inside instances and for some tooltips in combat. The lookups
-- below test, compare and split them, so a secret value must be checked before any of that.
local function _IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

function _QuestieTooltips:AddUnitDataToTooltip()
    if (self.IsForbidden and self:IsForbidden()) or (not Questie.db.profile.enableTooltips) then
        return
    end

    local name, unitToken = self:GetUnit();
    if _IsSecret(name) or _IsSecret(unitToken) or not unitToken then return end
    local guid = UnitGUID(unitToken);
    if _IsSecret(guid) then return end
    if (not guid) then
        guid = UnitGUID("mouseover");
        if _IsSecret(guid) then return end
    end

    local type, _, _, _, _, npcId, _ = strsplit("-", guid or "");

    if name and (type == "Creature" or type == "Vehicle") and (
        name ~= QuestieTooltips.lastGametooltipUnit or
        (not QuestieTooltips.lastGametooltipCount) or
        _QuestieTooltips:CountTooltip() < QuestieTooltips.lastGametooltipCount or
        QuestieTooltips.lastGametooltipType ~= "monster" or
        lastGuid ~= guid
    ) then
        QuestieTooltips.lastGametooltipUnit = name
        if Questie.db.profile.showNPCIDs.tooltip then
            GameTooltip:AddDoubleLine(l10n("NPC ID"), "|cFFFFFFFF" .. npcId .. "|r")
        end

        local tooltipData = QuestieTooltips.GetTooltip("m_" .. npcId);
        if tooltipData then
            for _, v in pairs (tooltipData) do
                GameTooltip:AddLine(v)
            end
        end
        QuestieTooltips.lastGametooltipCount = _QuestieTooltips:CountTooltip()
    elseif (type == "Player") then
        local _, serverid, playerid = strsplit("-", guid or "");
        QuestieTooltips.lastGametooltipUnit = name
        if Questie.devChars[serverid] and tContains(Questie.devChars[serverid], playerid) then
            GameTooltip:AddLine("|T" .. "Interface\\AddOns\\Questie\\Icons\\questie.png" .. ":0|t |cnIQ5:" .. l10n("Questie Developer") .. "|r")
        end
    end
    lastGuid = guid;
    QuestieTooltips.lastGametooltipType = "monster";
end

local checkedQuestStartItems = {} -- cache item IDs that were already checked if they start a quest
local lastItemId = 0;
function _QuestieTooltips:AddItemDataToTooltip()
    if (self.IsForbidden and self:IsForbidden()) or (not Questie.db.profile.enableTooltips) then
        return
    end

    local name, link = self:GetItem()
    if _IsSecret(name) or _IsSecret(link) then return end
    local itemId
    if link then
        -- Read the payload independently of legacy hex colors or modern named colors such as |cnIQ1:.
        itemId = string.match(link, "item:(%d+)")
    end
    if name and itemId and (
        name ~= QuestieTooltips.lastGametooltipItem or
        (not QuestieTooltips.lastGametooltipCount) or
        _QuestieTooltips:CountTooltip() < QuestieTooltips.lastGametooltipCount or
        QuestieTooltips.lastGametooltipType ~= "item" or
        lastItemId ~= itemId or
        QuestieTooltips.lastFrameName ~= self:GetName()
    ) then
        QuestieTooltips.lastGametooltipItem = name
        if Questie.db.profile.showItemIDs.tooltip then
            -- A clicked item link shows in ItemRefTooltip; its ID belongs there, not on the hover tooltip.
            self:AddDoubleLine(l10n("Item ID"), "|cFFFFFFFF" .. itemId .. "|r")
        end

        if (not checkedQuestStartItems[itemId]) then
            checkedQuestStartItems[itemId] = true
            local itemIdAsNumber = tonumber(itemId)
            if itemIdAsNumber then
                local startQuestId = QuestieDB.QueryItemSingle(itemIdAsNumber, "startQuest")
                local itemName = QuestieDB.QueryItemSingle(itemIdAsNumber, "name")
                if startQuestId and startQuestId ~= 0 and itemName then
                    QuestieTooltips:RegisterQuestStartTooltip(startQuestId, itemName, itemIdAsNumber, "i_"..itemId, "itemFromMonster")
                end
            end
        end

        local tooltipData = QuestieTooltips.GetTooltip("i_" .. (itemId or 0));
        if tooltipData then
            for _, v in pairs (tooltipData) do
                self:AddLine(v)
            end
        end
        QuestieTooltips.lastGametooltipCount = _QuestieTooltips:CountTooltip()
    end
    lastItemId = itemId;
    QuestieTooltips.lastGametooltipType = "item";
    QuestieTooltips.lastFrameName = self:GetName();
end

---Adds the Spell ID line. The ID goes to the tooltip exactly as received: a secret ID from Forever is never
---read, compared, converted or concatenated, so only the native renderer sees its value.
---@param tooltip GameTooltip
---@param spellId any @Possibly secret on Forever
---@return nil
function _QuestieTooltips.AddSpellIdToTooltip(tooltip, spellId)
    if (tooltip.IsForbidden and tooltip:IsForbidden()) or (not Questie.db.profile.enableTooltips)
        or (not Questie.db.profile.showSpellIDs.tooltip) then
        return
    end

    -- Colors are arguments rather than markup around the ID: gold label, white value, like the other ID lines.
    if _IsSecret(spellId) then
        -- Rendering is the only use of a secret. If the client refuses it, the tooltip simply has no ID line.
        pcall(tooltip.AddDoubleLine, tooltip, l10n("Spell ID"), spellId, 1, 0.82, 0, 1, 1, 1)
    elseif type(spellId) == "number" then
        tooltip:AddDoubleLine(l10n("Spell ID"), spellId, 1, 0.82, 0, 1, 1, 1)
    end
end

---Dungeon markers ({-1, -1}) only resolve to the entrance, which says nothing about which object is closest.
local function _HasDungeonMarker(spawns)
    for _, zoneSpawns in pairs(spawns) do
        for _, spawn in pairs(zoneSpawns) do
            if spawn[1] == -1 or spawn[2] == -1 then
                return true
            end
        end
    end
    return false
end

---Resolves a hovered name through the provider, then adds local and party quest lines for matching Objects.
---The caller owns showing/resizing the tooltip after its native render pass.
---@param name string
---@param playerZone AreaId
---@return nil
function _QuestieTooltips.AddObjectDataToTooltip(name, playerZone)
    if (not Questie.db.profile.enableTooltips) or (not name) then
        return
    end

    -- Name ambiguity depends on all provider Objects, even when the Object ID line is disabled.
    -- Login Initialization warms the provider index.
    local ids = LibQuestieDB.Object.IdsByName(name)
    local count = ids and #ids or 0
    if Questie.db.profile.showObjectIDs.tooltip then
        if count == 1 then
            GameTooltip:AddDoubleLine(l10n("Object ID"), "|cFFFFFFFF" .. ids[1] .. "|r")
        elseif count > 10 and (not Questie.db.profile.debugEnabled) then
            GameTooltip:AddDoubleLine(l10n("Object ID"), "|cFFFFFFFF" .. ids[1] .. " (10+)|r")
        elseif count > 1 then
            GameTooltip:AddDoubleLine(l10n("Object ID"), "|cFFFFFFFF" .. ids[1] .. " (" .. count .. ")|r")
        end
    end

    -- Only a provider-wide unique name can bypass zone disambiguation (0 = any zone).
    local zoneFilter = count == 1 and 0 or playerZone

    local candidates = {}
    -- GetTooltip checks local and Comms registrations; party-only Objects need no local registration.
    for _, gameObjectId in ipairs(ids or {}) do
        if #candidates >= 10 then
            break
        end

        local tooltipData = QuestieTooltips.GetTooltip("o_" .. gameObjectId, zoneFilter)
        if tooltipData and next(tooltipData) then
            candidates[#candidates + 1] = {id = gameObjectId, lines = tooltipData}
        end
    end

    -- Several quest related Objects with the same name in the zone: only the one closest to the player is meant.
    if #candidates > 1 and zoneFilter ~= 0 then
        local closest, closestDistance = {}, nil
        local unresolved = {}
        for _, candidate in ipairs(candidates) do
            local spawns = QuestieDB.QueryObjectSingle(candidate.id, "spawns")
            local spawn, _, distance
            if spawns and next(spawns) and (not _HasDungeonMarker(spawns)) then
                spawn, _, distance = DistanceUtils.GetNearestSpawn(spawns)
            end
            if spawn and distance then
                if (not closestDistance) or distance < closestDistance then
                    closest, closestDistance = {candidate}, distance
                elseif distance == closestDistance then
                    closest[#closest + 1] = candidate
                end
            else
                unresolved[#unresolved + 1] = candidate
            end
        end
        if closestDistance then
            for _, candidate in ipairs(closest) do
                unresolved[#unresolved + 1] = candidate
            end
            candidates = unresolved
        end
    end

    local alreadyAddedObjectiveLines = {}
    for _, candidate in ipairs(candidates) do
        for _, line in pairs(candidate.lines) do
            if not alreadyAddedObjectiveLines[line] then
                alreadyAddedObjectiveLines[line] = true
                GameTooltip:AddLine(line)
            end
        end
    end

    QuestieTooltips.lastGametooltipType = "object"
end

function _QuestieTooltips:CountTooltip()
    local tooltipCount = 0
    for i = 1, GameTooltip:NumLines() do
        local frame = _G["GameTooltipTextLeft"..i]
        local text = frame and frame:GetText()
        -- A secret native row still occupies a line; count it without testing its text.
        if _IsSecret(text) or text then
            tooltipCount = tooltipCount + 1
        else
            return tooltipCount
        end
    end
    return tooltipCount
end