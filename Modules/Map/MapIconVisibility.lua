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
local enteredWorld = false
local nativeGroup = false

-- On Forever an ordinary offer (e.g. Guard Jameson, quest 98233) can survive both
-- filters. Only Forever's MinimapFrameAPIDocumentation lists SetIconScale (checked
-- Era, Anniversary, Titan, Cata 4.4.2 and MoP). Zero also hides the player arrow.
local playerArrow, nativeScale, externalScale, scaleHooked
local ownsScale, writingScale, syncPending = false, false, false

local function _GetIconScale()
    -- Forever's EditModeMinimapSystemMixin:UpdateSystemSettingIconScale uses a percentage.
    local setting = Enum.EditModeMinimapSetting and Enum.EditModeMinimapSetting.IconScale
    if not (setting and MinimapCluster and MinimapCluster.GetSettingValue) then return end
    if MinimapCluster.HasSetting and not MinimapCluster:HasSetting(setting) then
        return
    end
    local percent = MinimapCluster:GetSettingValue(setting)
    if percent and percent > 0 then return percent / 100 end
end

local function _Number(n)
    if (not issecretvalue or not issecretvalue(n)) and type(n) == "number" and n == n and math.abs(n) < math.huge then
        return n
    end
end

-- OpenMap leaves nearby units to the widget. Anchor these to the arrow so
-- they follow its visibility when the widget is moved aside for a panned view.
local function _SetupGroupDisplay(owner)
    if not (C_Minimap and C_Minimap.GetViewRadius) then return end
    local dots, visible, elapsed = {}, 0, 0

    local function _Trim(count)
        for i = count + 1, visible do
            dots[i].border:Hide()
            dots[i].fill:Hide()
        end
        visible = count
    end

    local function _Place(i, unit, x, y, size)
        local dot = dots[i]
        if not dot then
            dot = {border = owner:CreateTexture(nil, "BACKGROUND"), fill = owner:CreateTexture(nil, "ARTWORK")}
            dots[i] = dot
            dot.border:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
            dot.border:SetVertexColor(0.05, 0.05, 0.05)
            dot.fill:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
            dot.fill:SetPoint("CENTER", dot.border, "CENTER")
        end
        if dot.size ~= size then
            dot.border:SetSize(size + 2, size + 2)
            dot.fill:SetSize(size, size)
            dot.size = size
        end
        if dot.x ~= x or dot.y ~= y then
            dot.border:ClearAllPoints()
            dot.border:SetPoint("CENTER", Minimap, "CENTER", x, y)
            dot.x, dot.y = x, y
        end
        local _, class = UnitClass(unit)
        local color = (not issecretvalue or not issecretvalue(class)) and RAID_CLASS_COLORS[class]
        if dot.color ~= color or not dot.colored then
            if color then dot.fill:SetVertexColor(color.r, color.g, color.b)
            else dot.fill:SetVertexColor(0.35, 0.8, 1) end
            dot.color, dot.colored = color, true
        end
        if i > visible then
            dot.border:Show()
            dot.fill:Show()
        end
    end

    local function _DrawMembers()
        if not IsInGroup() or IsInInstance() then return 0 end
        local radius = _Number(C_Minimap.GetViewRadius())
        local north, west, _, instance = UnitPosition("player")
        if not (radius and radius > 0 and _Number(north) and _Number(west) and _Number(instance)) then return 0 end
        local halfW, halfH = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
        if halfW < 5 or halfH < 5 then return 0 end
        local square = _G.GetMinimapShape and _G.GetMinimapShape() == "SQUARE"
        local angle = 0
        if GetCVar("rotateMinimap") == "1" then
            angle = _Number(GetPlayerFacing())
            if not angle then return 0 end
        end
        local cos, sin = math.cos(angle), math.sin(angle)
        local raid, members = IsInRaid(), GetNumGroupMembers()
        local count = 0
        local size = (raid and 7 or 9) * owner:GetWidth() / 26
        for i = 1, raid and members or members - 1 do
            local unit = (raid and "raid" or "party") .. i
            if UnitExists(unit) and UnitIsConnected(unit) and not UnitIsUnit(unit, "player") then
                local n, w, _, zone = UnitPosition(unit)
                if _Number(zone) == instance and _Number(n) and _Number(w) then
                    -- UnitPosition reports north, west. Match HereBeDragons' rotating minimap axes.
                    local east, up = west - w, n - north
                    local x, y = (east * cos + up * sin) / radius, (up * cos - east * sin) / radius
                    if math.abs(x) <= 1 and math.abs(y) <= 1 and (square or x * x + y * y <= 1) then
                        count = count + 1
                        _Place(count, unit, x * halfW, y * halfH, size)
                    end
                end
            end
        end
        return count
    end

    local function _Update(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.1 then return end
        elapsed = 0
        _Trim(_DrawMembers())
    end
    owner:HookScript("OnUpdate", _Update)
    owner:HookScript("OnShow", function() _Update(owner, 0.1) end)
    owner:HookScript("OnHide", function() _Trim(0) end)
end

-- Forever hides the ping along with the other native icons. Its event isn't
-- available to addons. Observe only the public position while our arrow is shown.
local function _SetupPingDisplay(owner)
    if not (Minimap.GetPingPosition and C_Minimap and C_Minimap.GetViewRadius) then return end
    local ping, ring, age
    local lastX, lastY, lastRadius, lastFacing, lastA, lastB, lastInstance, lastSpeed
    local interval = 0

    local function _Reset()
        lastX, age, interval = nil, nil, 0
        if ping then ping:Hide() end
    end

    local function _Draw(x, y)
        if not ping then
            ping = CreateFrame("Frame", nil, owner)
            ping:EnableMouse(false)
            ping:SetSize(7, 7)
            local dot = ping:CreateTexture(nil, "OVERLAY")
            dot:SetAllPoints(ping)
            dot:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
            dot:SetVertexColor(1, 0.2, 0.08)
            ring = ping:CreateTexture(nil, "OVERLAY")
            ring:SetTexture("Interface\\Minimap\\UI-Minimap-Ping-Expand")
            ring:SetPoint("CENTER", ping, "CENTER")
            ring:SetBlendMode("ADD")
        end
        ping:ClearAllPoints()
        ping:SetPoint("CENTER", Minimap, "CENTER", x * Minimap:GetWidth(), y * Minimap:GetHeight())
        local phase = age % 1
        local size = 16 + phase * 36
        ring:SetSize(size, size)
        ring:SetAlpha(1 - phase)
        ping:SetAlpha(math.min(1, (5.5 - age) * 2))
        ping:Show()
    end

    local function _Sample(_, dt)
        interval = interval + dt
        if interval < (age and 1 / 30 or 0.1) then return end
        local elapsed = interval
        interval = 0
        local x, y = Minimap:GetPingPosition()
        local radius = _Number(C_Minimap.GetViewRadius())
        if not (_Number(x) and _Number(y) and radius and radius > 0) then
            _Reset()
            return
        end
        local a, b, _, instance = UnitPosition("player")
        a, b, instance = _Number(a), _Number(b), _Number(instance)
        local speed = (not a or not b) and _Number(GetUnitSpeed("player")) or 0
        local facing = GetCVar("rotateMinimap") == "1" and _Number(GetPlayerFacing()) or 0

        -- The game retains the last point. Seed silently on show and after
        -- a gap, zoom or instance change, even if the point is on the map.
        if not lastX or elapsed > 0.5 or radius ~= lastRadius or instance ~= lastInstance then
            _Reset()
        else
            local dx, dy = x - lastX, y - lastY
            local jump = math.sqrt(dx * dx + dy * dy)
            if facing ~= lastFacing then
                -- Turning can move a stationary point around the player.
                jump = math.abs(math.sqrt(x * x + y * y) - math.sqrt(lastX * lastX + lastY * lastY))
            end
            local moved = math.max(speed, lastSpeed) * elapsed
            if a and b and lastA and lastB then
                moved = math.sqrt((a - lastA) ^ 2 + (b - lastB) ^ 2)
            end
            -- Map offsets are fractions of the diameter. Allow for movement
            -- and a small amount of sampling jitter before starting a new ring.
            if jump * 2 * radius > moved * 1.25 + 0.5 then
                age = 0
            elseif age then
                age = age + elapsed
            end
        end
        lastX, lastY, lastRadius, lastFacing = x, y, radius, facing
        lastA, lastB, lastInstance, lastSpeed = a, b, instance, speed
        if not age then return end
        if age >= 5.5 or x * x + y * y > 0.25 then
            age = nil
            if ping then ping:Hide() end
            return
        end
        _Draw(x, y)
    end

    owner:HookScript("OnHide", _Reset)
    owner:HookScript("OnShow", function() _Sample(owner, 0.1) end)
    owner:HookScript("OnUpdate", _Sample)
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
        -- QuestieInit sets started to false only if startup failed. Its ready
        -- callback will never run in that case, so release the early handoff.
        if trackingEnabled and not Questie.API.isReady and Questie.started == false then
            MapIconVisibility.SetMinimapTrackingEnabled(false)
            return
        end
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
    _SetupGroupDisplay(frame)
    _SetupPingDisplay(frame)
    return frame
end

local function _ShouldHide()
    return trackingEnabled and (enteredWorld or Questie.API.isReady) and Questie.started ~= false
        and Questie.db.profile.hideBlizzardMinimapQuests and MapIconVisibility.IsMinimapShown() or false
end

-- Forever can withhold unit positions in instances. Restore the native layer
-- for grouped players there, keeping the two quest tracking filters suppressed.
local function _NeedsNativeGroup()
    return IsInGroup() and IsInInstance() or false
end

-- Remember changes made by Edit Mode or other addons. Never change the scale
-- from inside the hook, and let the normal sync recheck the profile and combat.
local function _OnIconScaleChanged(_, scale)
    if writingScale or (issecretvalue and issecretvalue(scale)) or type(scale) ~= "number" then return end
    if ownsScale and scale == 0 then return end
    nativeScale, externalScale, ownsScale = scale, true, false
    -- Keep the arrow and its active ping through a positive scale refresh.
    -- A subsequent zero belongs to the other writer and cancels our handoff.
    if scale == 0 or nativeGroup or not _ShouldHide() then
        if playerArrow then playerArrow:Hide() end
        return
    end
    if not syncPending then
        syncPending = true
        C_Timer.After(0, function()
            syncPending = false
            MapIconVisibility.SyncBlizzardMinimap()
        end)
    end
end

local function _PreparePlayerArrow()
    if playerArrow or not Questie.IsForever or not (Minimap and Minimap.SetIconScale) then return end
    -- Remember other writers even if lockdown delays creating the arrow.
    if not scaleHooked then
        hooksecurefunc(Minimap, "SetIconScale", _OnIconScaleChanged)
        scaleHooked = true
    end
    if not InCombatLockdown() then playerArrow = _CreatePlayerArrow() end
end

-- OpenMap_MiniMap scans Minimap's children when it loads after Questie.
-- Make the hidden arrow discoverable before then, without touching the layer.
_PreparePlayerArrow()

local function _SetNativeIconsHidden(hide)
    if not (Minimap and Minimap.SetIconScale) then return end
    if hide then
        if nativeScale == 0 then return end -- Another addon already hid the native layer.
        _PreparePlayerArrow()
        nativeScale = nativeScale or _GetIconScale() or 1
        playerArrow:SetSize(26 * nativeScale, 26 * nativeScale)
    elseif playerArrow and not ownsScale then
        playerArrow:Hide()
    end
    if hide == ownsScale then return end
    writingScale = true
    local ok = pcall(Minimap.SetIconScale, Minimap, hide and 0 or nativeScale)
    writingScale = false
    if ok then
        ownsScale = hide
        if hide then playerArrow:Show() else playerArrow:Hide() end
    elseif hide then
        playerArrow:Hide()
    end
end

---@param hide boolean
local function _SetQuestFiltersHidden(hide)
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

local function _Sync()
    if InCombatLockdown() then
        trackingFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        if playerArrow and not ownsScale then playerArrow:Hide() end
        return
    end
    local hide = _ShouldHide()
    nativeGroup = _NeedsNativeGroup()
    _SetNativeIconsHidden(hide and not nativeGroup)
    if Questie.API.isReady or next(suppressed) then _SetQuestFiltersHidden(hide) end
end

function MapIconVisibility.SyncBlizzardMinimap()
    if trackingEnabled and (enteredWorld or Questie.API.isReady) then _Sync() end
end

local function _SyncStartup()
    if not trackingEnabled then return end
    -- Edit Mode may not have supplied its percentage at world entry. A scale
    -- observed from another writer, including zero, always takes precedence.
    if not externalScale then nativeScale = _GetIconScale() or nativeScale end
    _Sync()
end

---@param enabled boolean
function MapIconVisibility.SetMinimapTrackingEnabled(enabled)
    if not Questie.IsForever then return end
    trackingEnabled = enabled
    if not enabled then
        if trackingFrame then
            trackingFrame:UnregisterAllEvents()
            _Sync()
        end
        return
    end

    _PreparePlayerArrow()
    if not trackingFrame then
        trackingFrame = CreateFrame("Frame")
        trackingFrame:SetScript("OnEvent", function(self, event)
            if event == "PLAYER_LOGOUT" then
                MapIconVisibility.SetMinimapTrackingEnabled(false)
            elseif event == "PLAYER_ENTERING_WORLD" then
                enteredWorld = true
                _SyncStartup()
            elseif event == "GROUP_ROSTER_UPDATE" then
                if enteredWorld and nativeGroup ~= _NeedsNativeGroup() then _Sync() end
            else
                self:UnregisterEvent(event)
                _Sync()
            end
        end)
    end
    trackingFrame:RegisterEvent("PLAYER_LOGOUT")
    trackingFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    trackingFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    if enteredWorld and not Questie.API.isReady then
        _Sync()
    end
    -- Let other minimap addons finish their login-time tracking setup first.
    Questie.API.RegisterOnReady(function()
        C_Timer.After(0, _SyncStartup)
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
