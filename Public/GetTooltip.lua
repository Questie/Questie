local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")

-- Legacy addons can replace the module's renderer after load. Keep the public lookup independent.
local GetTooltip = QuestieTooltips.GetTooltip

---Returns Questie's formatted quest lines for an NPC, item or world object.
---@param key string @m_<npcId>, i_<itemId> or o_<objectId>
---@param areaId AreaId? @Filter world objects by area. Omit or pass 0 for all areas.
---@return string[]? lines @Nil before initialization or when no tooltip is available.
function Questie.API.GetTooltip(key, areaId)
    if not Questie.API.isReady then
        return nil
    end
    if type(key) ~= "string" then
        error("Questie.API.GetTooltip: key must be a string", 2)
    end
    if areaId ~= nil and type(areaId) ~= "number" then
        error("Questie.API.GetTooltip: areaId must be a number", 2)
    end

    return GetTooltip(key, areaId)
end
