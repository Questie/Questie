---@class MapIconVisibility
local MapIconVisibility = QuestieLoader:CreateModule("MapIconVisibility")

---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")

local coYield = coroutine.yield

-- this variable defines how many operations to run (batched at a time) before yielding for a frame.
local TICKS_PER_YIELD = 60

if Questie.IsHardcore then
    -- The addon timing restrictions from the Blizzard watchdog are much higher for HC servers.
    TICKS_PER_YIELD = 30
end

---@return boolean
function MapIconVisibility.IsWorldMapShown()
    return Questie.db.profile.enabled and Questie.db.profile.enableMapIcons
end

---@return boolean
function MapIconVisibility.IsMinimapShown()
    return Questie.db.profile.enabled and Questie.db.profile.enableMiniMapIcons
end

-- Only Forever's Blizzard_Minimap/Camelot/MinimapConstants.lua lists both of these in
-- ALWAYS_ON_FILTERS (checked Era, Anniversary, Titan, Cata 4.4.2, MoP and Forever).
-- QuestPOIs alone leaves a second marker for quests already completed on an alt.
local suppressed = {}
local trackingFrame
local trackingEnabled = false

-- On Forever an ordinary offer (e.g. Guard Jameson, quest 98233) can survive both
-- filters. Only Forever's MinimapFrameAPIDocumentation lists SetIconScale (checked
-- Era, Anniversary, Titan, Cata 4.4.2 and MoP). Zero also hides the player arrow.
local playerArrow, nativeScale
local ownsScale, writingScale, syncPending = false, false, false

local function _GetIconScale()
    -- Forever's EditModeMinimapSystemMixin:UpdateSystemSettingIconScale uses a percentage.
    local setting = Enum.EditModeMinimapSetting and Enum.EditModeMinimapSetting.IconScale
    if not (setting and MinimapCluster and MinimapCluster.GetSettingValue) then return 1 end
    if MinimapCluster.HasSetting and not MinimapCluster:HasSetting(setting) then
        return 1
    end
    local percent = MinimapCluster:GetSettingValue(setting)
    return percent and percent > 0 and percent / 100 or 1
end

local function _CreatePlayerArrow()
    local frame = CreateFrame("Frame", nil, Minimap)
    frame:Hide()
    frame:EnableMouse(false)
    frame:SetPoint("CENTER", Minimap, "CENTER")
    frame:SetFrameLevel(2030) -- Above Questie's minimap pins.
    local texture = frame:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints(frame)
    texture:SetTexture("Interface\\Minimap\\MinimapArrow")

    local lastAngle, elapsed = nil, 0
    local function _UpdateFacing(_, dt)
        elapsed = elapsed + dt
        if elapsed < 1 / 30 then return end
        elapsed = 0
        local angle = GetCVar("rotateMinimap") == "1" and 0 or GetPlayerFacing()
        if angle and angle ~= lastAngle then
            texture:SetRotation(angle)
            lastAngle = angle
        end
    end
    frame:SetScript("OnUpdate", _UpdateFacing)
    frame:SetScript("OnShow", function() _UpdateFacing(frame, 1) end)
    return frame
end

local function _SetNativeIconsHidden(hide)
    if hide == ownsScale or not (Minimap and Minimap.SetIconScale) then return end
    if hide then
        nativeScale = nativeScale or _GetIconScale()
        if nativeScale == 0 then return end -- Another addon already hid the native layer.
        playerArrow = playerArrow or _CreatePlayerArrow()
        playerArrow:SetSize(26 * nativeScale, 26 * nativeScale)
    end
    writingScale = true
    local ok = pcall(Minimap.SetIconScale, Minimap, hide and 0 or nativeScale)
    writingScale = false
    if ok then
        ownsScale = hide
        if hide then playerArrow:Show() else playerArrow:Hide() end
    end
end

-- Remember changes made by Edit Mode or other addons. Never change the scale
-- from inside the hook, and let the normal sync recheck the profile and combat.
local function _OnIconScaleChanged(_, scale)
    if writingScale or (issecretvalue and issecretvalue(scale)) or type(scale) ~= "number" then return end
    if ownsScale and scale == 0 then return end
    nativeScale = scale
    if ownsScale then
        ownsScale = false
        playerArrow:Hide()
    end
    if scale > 0 and trackingEnabled and not syncPending and Questie.API.isReady
            and Questie.db.profile.hideBlizzardMinimapQuests and MapIconVisibility.IsMinimapShown() then
        syncPending = true
        C_Timer.After(0, function()
            syncPending = false
            MapIconVisibility.SyncBlizzardMinimap()
        end)
    end
end

---@param hide boolean
local function _SetBlizzardQuestMarkersHidden(hide)
    _SetNativeIconsHidden(hide)
    if not hide and not next(suppressed) then
        return
    end

    -- The tracking index can change. Remember only the filter IDs we switched off.
    local filters = Enum.MinimapTrackingFilter
    for i = 1, C_Minimap.GetNumTrackingTypes() do
        local filter = C_Minimap.GetTrackingFilter(i)
        local id = filter and filter.filterID
        if id and (id == filters.QuestPOIs or id == filters.AccountCompletedQuests) then
            local info = C_Minimap.GetTrackingInfo(i)
            if info and hide and info.active then
                C_Minimap.SetTracking(i, false)
                suppressed[id] = true
            elseif info and not hide and suppressed[id] then
                if info.active == false then
                    C_Minimap.SetTracking(i, true)
                end
                suppressed[id] = nil
            end
        end
    end
end

function MapIconVisibility.SyncBlizzardMinimap()
    if not trackingEnabled or not Questie.API.isReady then
        return
    end
    if InCombatLockdown() then
        trackingFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    _SetBlizzardQuestMarkersHidden(Questie.db.profile.hideBlizzardMinimapQuests and MapIconVisibility.IsMinimapShown() or false)
end

---@param enabled boolean
function MapIconVisibility.SetMinimapTrackingEnabled(enabled)
    trackingEnabled = enabled
    if not enabled then
        if trackingFrame then
            trackingFrame:UnregisterAllEvents()
        end
        _SetBlizzardQuestMarkersHidden(false)
        return
    end

    if not trackingFrame then
        if Minimap and Minimap.SetIconScale then
            hooksecurefunc(Minimap, "SetIconScale", _OnIconScaleChanged)
        end
        trackingFrame = CreateFrame("Frame")
        trackingFrame:SetScript("OnEvent", function(self, event)
            if event == "PLAYER_LOGOUT" then
                MapIconVisibility.SetMinimapTrackingEnabled(false)
            else
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                MapIconVisibility.SyncBlizzardMinimap()
            end
        end)
    end
    trackingFrame:RegisterEvent("PLAYER_LOGOUT")
    -- Let other minimap addons finish their login-time tracking setup first.
    Questie.API.RegisterOnReady(function()
        C_Timer.After(0, MapIconVisibility.SyncBlizzardMinimap)
    end)
end

---Updates all quest icons to ensure they are correctly shown/hidden, e.g. after a focus change. Manual icons stay as they are.
---Icons of hidden quests already exist, so the quest log is not rebuilt; that would redraw the finishers of complete quests.
---@param showIcons boolean @ Whether to show or hide the icons
function MapIconVisibility.ToggleQuestNotes(showIcons)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[MapIconVisibility.ToggleQuestNotes] showIcons:", showIcons)

    ThreadLib.ThreadInstant(function()
        if showIcons then
            MapIconVisibility.ShowQuestIcons()
        else
            MapIconVisibility.HideQuestIcons()
        end
    end)
end

---Hides or shows the icon according to ShouldBeHidden (evaluated once) and applies the quest's fade state.
---@param icon IconFrame
local function _ApplyIconVisibility(icon)
    if icon:ShouldBeHidden() then
        icon:FakeHide()
    else
        icon:FakeShow()
    end
    if icon.data.QuestData.FadeIcons and icon.data.Type ~= "complete" then
        icon:FadeOut()
    else
        icon:FadeIn()
    end
end

--- Shows all quest icons. Needs to be called from a coroutine.
function MapIconVisibility.ShowQuestIcons()
    assert(coroutine.running(), "ShowQuestIcons must be called from a coroutine")

    local trackerHiddenQuests = Questie.db.char.TrackerHiddenQuests
    local questCount = 0
    -- Snapshot the keys: we yield mid-loop and other code may add/remove quests meanwhile,
    -- which makes `next` fail with "invalid key to 'next'".
    local questIds = {}
    for questId in pairs(QuestieMap.questIdFrames) do
        questIds[#questIds + 1] = questId
    end
    for i = 1, #questIds do
        local questId = questIds[i]
        local frameList = QuestieMap.questIdFrames[questId]
        if frameList and ((not trackerHiddenQuests) or (not trackerHiddenQuests[questId])) then -- Skip quests which are completely hidden from the Tracker menu
            for _, frameName in pairs(frameList) do -- this may seem a bit expensive, but its actually really fast due to the order things are checked
                ---@type IconFrame
                local icon = _G[frameName];
                local objectiveString = tostring(questId) .. " " .. tostring(icon.data.ObjectiveIndex)
                if (not Questie.db.char.TrackerHiddenObjectives) or (not Questie.db.char.TrackerHiddenObjectives[objectiveString]) then
                    _ApplyIconVisibility(icon)
                end
            end
        end

        questCount = questCount + 1
        if questCount >= TICKS_PER_YIELD then
            questCount = 0
            coYield()
        end
    end
end

--- Hides all quest icons. Needs to be called from a coroutine
function MapIconVisibility.HideQuestIcons()
    assert(coroutine.running(), "HideQuestIcons must be called from a coroutine")

    local questCount = 0
    local questIds = {}
    for questId in pairs(QuestieMap.questIdFrames) do
        questIds[#questIds + 1] = questId
    end
    for i = 1, #questIds do
        local frameList = QuestieMap.questIdFrames[questIds[i]]
        if frameList then
            for _, frameName in pairs(frameList) do -- this may seem a bit expensive, but its actually really fast due to the order things are checked
                local icon = _G[frameName];
                _ApplyIconVisibility(icon)
            end
        end

        questCount = questCount + 1
        if questCount >= TICKS_PER_YIELD then
            questCount = 0
            coYield()
        end
    end
end

-- Manual notes follow map visibility and exploration without quest-specific filters.
---@param icon IconFrame
---@return boolean
local function _ShouldShowManualIcon(icon)
    local profile = Questie.db.profile
    if (not profile.enabled) then
        return false
    end

    if profile.hideUnexploredMapIcons and icon.manualType ~= "any" and (not QuestieMap.utils.IsExplored(icon.UiMapID, icon.x, icon.y)) then
        return false
    end

    if icon.miniMapIcon then
        return profile.enableMiniMapIcons
    end
    return profile.enableMapIcons
end

function MapIconVisibility.ShowManualIcons()
    for _, townsfolk in pairs(QuestieMap.manualFrames) do
        for _, frameList in pairs(townsfolk) do
            for _, frameName in pairs(frameList) do
                local icon = _G[frameName];
                if icon ~= nil and icon.hidden and _ShouldShowManualIcon(icon) then
                    icon:FakeShow()
                end
            end
        end
    end
end

function MapIconVisibility.HideManualIcons()
    for _, townsfolk in pairs(QuestieMap.manualFrames) do
        for _, frameList in pairs(townsfolk) do
            for _, frameName in pairs(frameList) do
                local icon = _G[frameName];
                if icon ~= nil and (not icon.hidden) and (not _ShouldShowManualIcon(icon)) then
                    icon:FakeHide()
                end
            end
        end
    end
end

--- Re-applies the icon visibility from the profile to all existing quest and manual icons.
function MapIconVisibility.Refresh()
    MapIconVisibility.SyncBlizzardMinimap()
    ThreadLib.ThreadInstant(function()
        MapIconVisibility.ShowQuestIcons()
        MapIconVisibility.ShowManualIcons()
        MapIconVisibility.HideManualIcons()
    end)
end

--- Toggles the given surface. If Questie icons are disabled globally, Questie gets enabled and only the given surface is shown.
---@param surfaceKey "enableMapIcons"|"enableMiniMapIcons" @The profile key of the surface to toggle
---@param otherSurfaceKey "enableMapIcons"|"enableMiniMapIcons" @The profile key of the other surface
local function _Toggle(surfaceKey, otherSurfaceKey)
    local profile = Questie.db.profile

    if profile.enabled and profile[surfaceKey] then
        profile[surfaceKey] = false
    else
        if (not profile.enabled) then
            profile[otherSurfaceKey] = false
        end
        profile.enabled = true
        profile[surfaceKey] = true
    end

    MapIconVisibility.Refresh()
end

function MapIconVisibility.ToggleWorldMap()
    _Toggle("enableMapIcons", "enableMiniMapIcons")
end

function MapIconVisibility.ToggleMinimap()
    _Toggle("enableMiniMapIcons", "enableMapIcons")
end
