local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class QuestieNameplate
local QuestieNameplate = QuestieLoader:CreateModule("QuestieNameplate")
local _QuestieNameplate = {}
-------------------------
--Import modules.
-------------------------
---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")

local activeGUIDs = {}
local npFrames = {}
local npUnusedFrames = {}
local npFramesCount = 0

local activeTargetFrame


---@param token string
function QuestieNameplate:NameplateCreated(token)
    Questie.Debug(Questie.DEBUG_SPAM, "[QuestieNameplate:NameplateCreated]")
    -- if nameplates are disabled, don't create new nameplates.
    if (not Questie.db.profile.nameplateEnabled) or (Questie.IsForever and IsInInstance()) then
        return
    end

    -- to avoid memory issues
    if npFramesCount >= 300 then
        return
    end

    local unitGUID = UnitGUID(token)
    local unitName, _ = UnitName(token)

    if (not unitGUID) or (not unitName) then
        return
    end

    local unitType, _, _, _, _, _, _ = strsplit("-", unitGUID)
    if unitType ~= "Creature" and unitType ~= "Vehicle" then
        -- We only draw name plates on NPCs/creatures and Vehicles (oddness with Chillmaw being a Vehicle?!?!) and skip players, pets, etc
        return
    end

    local icon = QuestieNameplate.GetIcon(unitGUID)

    if icon then
        activeGUIDs[unitGUID] = token

        local f = _QuestieNameplate.GetFrame(unitGUID)
        f.Icon:SetTexture(icon)
        f.lastIcon = icon -- this is used to prevent updating the texture when it's already what it needs to be
        f:Show()
    end
end

---@param token string
function QuestieNameplate:NameplateDestroyed(token)
    Questie.Debug(Questie.DEBUG_SPAM, "[QuestieNameplate:NameplateDestroyed]")

    -- The removed unit's GUID may be missing or restricted. Clean up the identity we recorded at creation.
    for guid, activeToken in pairs(activeGUIDs) do
        if activeToken == token then
            activeGUIDs[guid] = nil
            _QuestieNameplate.RemoveFrame(guid)
        end
    end
end

function QuestieNameplate:UpdateNameplate()
    Questie.Debug(Questie.DEBUG_SPAM, "[QuestieNameplate:UpdateNameplate]")

    for guid, token in pairs(activeGUIDs) do
        local unitName, _ = UnitName(token)
        if unitName then
            local icon = QuestieNameplate.GetIcon(guid)

            if icon then
                local frame = _QuestieNameplate.GetFrame(guid)
                -- check if the texture needs to be changed
                if frame.lastIcon ~= icon then
                    frame.lastIcon = icon
                    frame.Icon:SetTexture(icon)
                end
            else
                -- tooltip removed but we still have the frame active, remove it
                activeGUIDs[guid] = nil
                _QuestieNameplate.RemoveFrame(guid)
            end
        end
    end
end

---@param xPos number
---@param yPos number
---@param scale number
function QuestieNameplate.SetIconPosition(xPos, yPos, scale)
    QuestieNameplate.SetIconXPosition(xPos)
    QuestieNameplate.SetIconYPosition(yPos)
    QuestieNameplate.SetIconScale(scale)

    QuestieNameplate:RedrawIcons()
end

---@param xPos number
function QuestieNameplate.SetIconXPosition(xPos)
    if (type(xPos) ~= "number") then
        return
    end

    Questie.db.profile.nameplateX = xPos
end

---@param yPos number
function QuestieNameplate.SetIconYPosition(yPos)
    if (type(yPos) ~= "number") then
        return
    end

    Questie.db.profile.nameplateY = yPos
end

---@param scale number
function QuestieNameplate.SetIconScale(scale)
    if (type(scale) ~= "number") then
        return
    end

    Questie.db.profile.nameplateScale = scale
end

function QuestieNameplate:RedrawIcons()
    for _, frame in pairs(npFrames) do
        local iconScale = Questie.db.profile.nameplateScale

        frame:SetPoint("LEFT", Questie.db.profile.nameplateX, Questie.db.profile.nameplateY)
        frame:SetWidth(16 * iconScale)
        frame:SetHeight(16 * iconScale)
    end
end

function QuestieNameplate:HideCurrentFrames()
    for guid, _ in pairs(activeGUIDs) do
        activeGUIDs[guid] = nil
        _QuestieNameplate.RemoveFrame(guid)
    end
end

---@param guid string
---@return string? icon
---@return number? collected
---@return number? needed
function QuestieNameplate.GetObjective(guid)
    if (issecretvalue and issecretvalue(guid)) or not guid then
        return nil
    end

    local kind, _, _, _, _, npcId = strsplit("-", guid)
    if not npcId or (kind ~= "Creature" and kind ~= "Vehicle") then
        return nil
    end

    return _QuestieNameplate.GetValidIcon(QuestieTooltips.lookupByKey["m_" .. npcId])
end

---@param guid string
---@return string? icon
function QuestieNameplate.GetIcon(guid)
    local icon = QuestieNameplate.GetObjective(guid)
    return icon
end

function QuestieNameplate:DrawTargetFrame()
    Questie.Debug(Questie.DEBUG_SPAM, "[QuestieNameplate:DrawTargetFrame]")

    if (not Questie.db.profile.nameplateTargetFrameEnabled) or (Questie.IsForever and IsInInstance()) then
        return
    end

    -- always remove the previous frame if it exists
    if activeTargetFrame ~= nil then
        activeTargetFrame.Icon:SetTexture(nil)
        activeTargetFrame:Hide()
    end

    local unitGUID = UnitGUID("target")
    local unitName = UnitName("target")

    if (not unitName) or (not unitGUID) then
        -- We need the GUID and name, this should not happen
        return
    end

    local unitType, _, _, _, _, _, _ = strsplit("-", unitGUID)
    if unitType ~= "Creature" and unitType ~= "Vehicle" then
        -- We only draw name plates on NPCs/creatures and Vehicles (oddness with Chillmaw being a Vehicle?!?!) and skip players, pets, etc
        return
    end

    local icon = QuestieNameplate.GetIcon(unitGUID)
    if (not icon) then
        return
    end

    if not activeTargetFrame then
        activeTargetFrame = _QuestieNameplate.GetTargetFrameIconFrame()
    end

    activeTargetFrame.Icon:SetTexture(icon)
    activeTargetFrame:Show()
end

function QuestieNameplate:HideCurrentTargetFrame()
    if (not activeTargetFrame) then
        return
    end

    activeTargetFrame.Icon:SetTexture(nil)
    activeTargetFrame:Hide()
    activeTargetFrame = nil
end

function QuestieNameplate:RedrawFrameIcon()
    if (not Questie.db.profile.nameplateTargetFrameEnabled) or (not activeTargetFrame) then
        return
    end

    local iconScale = Questie.db.profile.nameplateTargetFrameScale
    activeTargetFrame:SetWidth(16 * iconScale)
    activeTargetFrame:SetHeight(16 * iconScale)
    activeTargetFrame:SetPoint("RIGHT", Questie.db.profile.nameplateTargetFrameX, Questie.db.profile.nameplateTargetFrameY)
end

---@param guid string
function _QuestieNameplate.GetFrame(guid)
    if npFrames[guid] then
        return npFrames[guid]
    end

    local parent = C_NamePlate.GetNamePlateForUnit(activeGUIDs[guid])

    local frame = tremove(npUnusedFrames)

    if (not frame) then
        frame = CreateFrame("Frame")
        npFramesCount = npFramesCount + 1
    end

    local iconScale = Questie.db.profile.nameplateScale

    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(10)
    frame:SetWidth(16 * iconScale)
    frame:SetHeight(16 * iconScale)
    frame:EnableMouse(false)
    frame:SetParent(parent)
    frame:SetPoint("LEFT", Questie.db.profile.nameplateX, Questie.db.profile.nameplateY)

    frame.Icon = frame:CreateTexture(nil, "ARTWORK")
    frame.Icon:ClearAllPoints()
    frame.Icon:SetAllPoints(frame)

    npFrames[guid] = frame

    return frame
end

function _QuestieNameplate.GetTargetFrameIconFrame()
    local frame = CreateFrame("Frame")

    local iconScale = Questie.db.profile.nameplateTargetFrameScale
    local strata = "MEDIUM"

    local targetFrame = TargetFrame -- Default Blizzard target frame
    if ElvUF_Target then
        targetFrame = ElvUF_Target
        strata = "LOW"
    elseif PitBull4_Frames_Target then
        targetFrame = PitBull4_Frames_Target
    elseif AzeriteUnitFrameTarget then
        targetFrame = AzeriteUnitFrameTarget
        strata = "LOW"
    elseif GwTargetUnitFrame then
        targetFrame = GwTargetUnitFrame
        strata = "LOW"
    elseif InvenUnitFrames_Target then
        targetFrame = InvenUnitFrames_Target
        strata = "LOW"
    elseif SUFUnittarget then
        targetFrame = SUFUnittarget
        frame:SetFrameLevel(SUFUnittarget:GetFrameLevel() + 1)
    elseif XPerl_Target then
        targetFrame = XPerl_Target
    elseif EllesmereUIUnitFrames_Target then
        targetFrame = EllesmereUIUnitFrames_Target
        strata = "MEDIUM"
    elseif LUFUnittarget and LUFUnittarget:IsEnabled() then
        targetFrame = LUFUnittarget
        strata = LUFUnittarget:GetFrameStrata()
    end

    frame:SetParent(targetFrame)
    frame:SetFrameStrata(strata)
    frame:SetFrameLevel(11)
    frame:SetWidth(16 * iconScale)
    frame:SetHeight(16 * iconScale)
    frame:EnableMouse(false)

    frame:SetPoint("RIGHT", Questie.db.profile.nameplateTargetFrameX, Questie.db.profile.nameplateTargetFrameY)

    frame.Icon = frame:CreateTexture(nil, "ARTWORK")
    frame.Icon:ClearAllPoints()
    frame.Icon:SetAllPoints(frame)

    return frame
end

---@param guid string
function _QuestieNameplate.RemoveFrame(guid)
    if (not npFrames[guid]) then
        return
    end

    table.insert(npUnusedFrames, npFrames[guid])
    npFrames[guid].Icon:SetTexture(nil) -- fix for overlapping icons
    npFrames[guid]:Hide()
    npFrames[guid] = nil
end

---Return the marker and counts from the same unfinished objective.
---@param tooltips table<string, table>?
---@return string? icon
---@return number? collected
---@return number? needed
function _QuestieNameplate.GetValidIcon(tooltips)
    if (not tooltips) then
        return nil
    end

    for _, tooltip in pairs(tooltips) do
        local objective = tooltip.objective
        if objective and objective.Update then
            objective:Update()
            if not objective.Completed and objective.Icon then
                -- NPC nameplates use the loot icon for objects so they never show a cogwheel.
                local iconType = objective.Icon
                local profile, icons = Questie.db.profile, Questie.icons
                local useDefault = profile.iconTheme == "pfquest"
                local icon
                if iconType == Questie.ICON_TYPE_LOOT or iconType == Questie.ICON_TYPE_OBJECT then
                    icon = useDefault and icons.loot or profile.ICON_LOOT or icons.loot
                elseif iconType == Questie.ICON_TYPE_SLAY then
                    icon = useDefault and icons.slay or profile.ICON_SLAY or icons.slay
                elseif iconType == Questie.ICON_TYPE_EVENT then
                    icon = useDefault and icons.event or profile.ICON_EVENT or icons.event
                elseif iconType == Questie.ICON_TYPE_TALK then
                    icon = useDefault and icons.talk or profile.ICON_TALK or icons.talk
                elseif iconType == Questie.ICON_TYPE_INTERACT then
                    icon = useDefault and icons.interact or profile.ICON_INTERACT or icons.interact
                elseif iconType == Questie.ICON_TYPE_MOUNT_UP then
                    icon = useDefault and icons.mount_up or profile.MOUNT_UP or icons.mount_up
                elseif iconType == Questie.ICON_TYPE_PET_BATTLE then
                    icon = useDefault and icons.petbattle or profile.ICON_TYPE_PET_BATTLE or icons.petbattle
                elseif iconType == Questie.ICON_TYPE_AVAILABLE or iconType == Questie.ICON_TYPE_AVAILABLE_GRAY then
                    icon = icons.available
                elseif iconType == Questie.ICON_TYPE_REPEATABLE then
                    icon = icons.repeatable
                elseif iconType == Questie.ICON_TYPE_COMPLETE then
                    icon = icons.complete
                end

                if icon then
                    if objective.Collected and objective.Needed and objective.Needed > 0 then
                        return icon, objective.Collected, objective.Needed
                    end
                    return icon, nil, nil
                end
            end
        end
    end
    return nil
end
