local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---Adds Questie's NPC lines to units whose GUID is secret on Forever: inside instances and, outside of them, e.g. in combat.
---@class SecretUnitTooltip
local SecretUnitTooltip = QuestieLoader:CreateModule("SecretUnitTooltip")

---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
---@type SecretUnitTooltipCache
local SecretUnitTooltipCache = QuestieLoader:ImportModule("SecretUnitTooltipCache")
---@type QuestieComms
local QuestieComms = QuestieLoader:ImportModule("QuestieComms")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type Forever
local Forever = QuestieLoader:ImportModule("Forever")

local _QuestieTooltips = QuestieTooltips.private
-- Like QuestieTooltips, raids get no Questie NPC lines.
local MAX_GROUP_MEMBER_COUNT = 6
local initialized = false
-- Blizzard can run the post-call again for the same build, e.g. when a corpse's loot info arrives.
local lineAdded = false
-- Spawns do not change, so whether an NPC spawns in the current zone is kept until the zone changes.
local spawnsInZone, spawnsInZoneId = {}, nil

---@param value any
---@return boolean
local function _IsPublicTooltipTable(value)
    if issecretvalue and issecretvalue(value) then
        return false
    end
    return type(value) == "table" and ((not issecrettable) or (not issecrettable(value)))
end

---@param npcId NpcId
---@param playerZone AreaId
---@return boolean
local function _SpawnsInZone(npcId, playerZone)
    if spawnsInZoneId ~= playerZone then
        spawnsInZone, spawnsInZoneId = {}, playerZone
    end
    local cached = spawnsInZone[npcId]
    if cached ~= nil then
        return cached
    end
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
---@return SecretUnitCandidate[]
local function _BuildCandidates()
    local playerZone = QuestiePlayer:GetCurrentZoneId()
    local built, byName = {}, {}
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
                    built[#built + 1] = candidate
                end
            end
        end
    end
    return built
end

---Everything besides quest data that changes the candidates. Profile switches swap the profile table itself.
---@return table
local function _GetCandidatesState()
    local profile = Questie.db.profile
    return {
        n = 10,
        QuestiePlayer:GetCurrentZoneId(),
        profile, profile.showQuestsInNpcTooltip, profile.enableTooltipsQuestLevel, profile.showQuestIDs.tooltip,
        profile.enableTooltipDroprates, profile.trackerColorObjectives, profile.onlyPartyShared, profile.debugEnabled,
        QuestiePlayer.GetPlayerLevel(),
    }
end

---@return boolean
local function _IsReadablePlayer()
    local isPlayer = UnitIsPlayer("mouseover")
    return not (issecretvalue and issecretvalue(isPlayer)) and isPlayer == true
end

---Readable unit data outside instances gets Questie's normal lines from QuestieTooltips.
---@param data table?
---@return boolean
local function _IsSecretUnit(data)
    if IsInInstance() then
        return true
    end
    return not (_IsPublicTooltipTable(data) and not (issecretvalue and issecretvalue(data.guid)))
end

---The native helpers pick the candidate named like the unit, so Lua never learns which NPC it is.
---The added line count must not depend on the secret: always one line.
---@param tooltip GameTooltip
---@param data table?
---@return nil
local function _AddSecretUnitData(tooltip, data)
    if tooltip ~= GameTooltip or lineAdded or (not _IsSecretUnit(data)) or _QuestieTooltips.IsNativeQuestFallback()
        or tooltip:IsForbidden() or (not Questie.db.profile.enableTooltips)
        or QuestiePlayer.numberOfGroupMembers > MAX_GROUP_MEMBER_COUNT then
        return
    end
    -- Mythic+ keeps tooltips light; every hover would compare against all candidates.
    if C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive() then
        return
    end
    if not (TooltipUtil and TooltipUtil.GetDisplayedUnit) then
        return
    end
    -- Players, e.g. party members, never carry Questie's NPC lines.
    if _IsReadablePlayer() then
        return
    end

    -- ATT reads secret units the same way. Should it fail, the hovered unit's name still is the tooltip's unit.
    local ok, unitName = pcall(TooltipUtil.GetDisplayedUnit, tooltip)
    if not ok then
        ok, unitName = pcall(UnitName, "mouseover")
    end
    if (not ok) or ((not (issecretvalue and issecretvalue(unitName))) and type(unitName) ~= "string") then
        return
    end

    local built, candidates = pcall(SecretUnitTooltipCache.Get)
    if (not built) or #candidates == 0 then
        return
    end
    local text = Forever.SelectUnitText(unitName, candidates)
    if text then
        lineAdded = true
        tooltip:AddLine(text, 1, 1, 1, false)
    end
end

---@return nil
function SecretUnitTooltip.Initialize()
    -- Processor callbacks cannot be unregistered; settings are checked when each callback runs.
    if initialized or (not Questie.IsForever) then
        return
    end
    if not (type(GameTooltip.GetPrimaryTooltipData) == "function"
        and TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType) then
        return
    end
    initialized = true
    SecretUnitTooltipCache.Initialize(_BuildCandidates, _GetCandidatesState)
    GameTooltip:HookScript("OnTooltipCleared", function()
        lineAdded = false
    end)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, _AddSecretUnitData)
end
