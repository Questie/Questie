local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---Keeps Questie's tooltip text for NPCs whose unit is secret on Forever across hovers.
---Imports nothing: its owner hands in how the text is built, so every data source can invalidate it directly.
---@class SecretUnitTooltipCache
local SecretUnitTooltipCache = QuestieLoader:CreateModule("SecretUnitTooltipCache")

---@alias SecretUnitCandidate {name: string, text: string}

---@type (fun(): SecretUnitCandidate[])?
local build
---@type (fun(): table)?
local getState
---@type SecretUnitCandidate[]?
local candidates
-- The state the candidates were built in, an array with its length in n
local candidatesState

---@param state table
---@return boolean
local function _IsStateCurrent(state)
    local current = getState()
    for index = 1, current.n do
        if state[index] ~= current[index] then
            return false
        end
    end
    return true
end

---@param buildCallback fun(): SecretUnitCandidate[] Builds the candidates from the current data
---@param getStateCallback fun(): table Everything besides the data the candidates depend on, as an array with its length in n
---@return nil
function SecretUnitTooltipCache.Initialize(buildCallback, getStateCallback)
    build, getState = buildCallback, getStateCallback
    candidates = nil
end

---Drops the candidates. Call it whenever Questie's NPC tooltip lines or their progress change.
---@return nil
function SecretUnitTooltipCache.Invalidate()
    candidates = nil
end

---@return SecretUnitCandidate[] candidates Public NPC names with their prepared tooltip text. Empty before Initialize.
function SecretUnitTooltipCache.Get()
    if (not build) or (not getState) then
        return {}
    end
    if (not candidates) or (not _IsStateCurrent(candidatesState)) then
        candidates = build()
        candidatesState = getState()
    end
    return candidates
end
