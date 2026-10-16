---@type QuestiePopup
local Popup = QuestieLoader:ImportModule("QuestiePopup")

---@class QuestieFrame
local QuestieFrame = QuestieLoader:CreateModule("QuestieFrame")
local _QuestieFrame = QuestieFrame.private

---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type QuestieDBMIntegration
local QuestieDBMIntegration = QuestieLoader:ImportModule("QuestieDBMIntegration")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLink
local QuestieLink = QuestieLoader:ImportModule("QuestieLink")
---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type MapIconTooltip
local MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")

---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")

---@alias StarterType "itemFromMonster"|"itemFromObject"|"Object"

---@class IconData
---@field Id QuestId
---@field Type string
---@field Icon number
---@field GetIconScale fun(): number
---@field IconScale number
---@field QuestData Quest
---@field Name string
---@field Names string[]? Everything the icon stands for, such as each NPC of a quest area its marker shows, starting with Name.
---@field IsObjectiveNote boolean
---@field StarterType StarterType? What starts an available quest when it is not an NPC handing it out.
---@field waypointPaths WaypointPath[]? Patrol paths of the NPC, shared by all icons with this data.
---@field DropperRank number? The cmangos rank of a monster killed for the item starting the quest: 0 normal, 1 elite, 2 rare elite, 3 boss, 4 rare.
---@field StarterInDungeon true? The starter is inside a dungeon. On the world map, its icons stand at the dungeon's entrance.

---@class IconTexture : Texture
---@field r number
---@field g number
---@field b number
---@field a number
---@field overlay Texture? Drawn over this texture as part of the same picture, so it fades with it.
---@field OLDSetVertexColor function

-- Icon events
-- Drawing features follow icons through these events; QuestieFrame never names a feature. Each
-- listener runs in a pcall: an error is reported once per listener, and never stops the other
-- listeners or the icon's own work, such as an unload that must finish whatever a feature does.

---@alias IconEvent
---| "Unload" # The icon unloads: at once, and again as the draw queue finishes unloading an icon it still held. Listeners do nothing the second time unless something was added in between. Afterwards the pool may hand the icon out for other data.
---| "VisibilityChanged" # Questie hid or showed it with FakeHide/FakeShow, or faded it out or in: its `hidden` or `faded` changed.
---| "NativeVisibilityChanged" # The frame itself was shown or hidden, as HereBeDragons places icons for the shown maps, and also by FakeHide/FakeShow.
---| "HoverStart" # The cursor or the gamepad cursor started hovering it, or a feature hovers it for the player, such as for a tracker preview.
---| "HoverEnd" # Its hover ended; the listener also gets the data the hover started with. It may come without a HoverStart, such as when the cursor leaves an icon faded out to nothing.
---| "Click" # A plain left-click on a world map icon on its own map, or on a minimap icon while chat takes no link, which Questie leaves to features.

---@type table<IconEvent, fun(icon: IconFrame, data: IconData?)[]>
local listeners = {Unload = {}, VisibilityChanged = {}, NativeVisibilityChanged = {}, HoverStart = {}, HoverEnd = {}, Click = {}}
---@type table<function, true>
local reported = {}

---@param event IconEvent
---@param icon IconFrame
---@param data IconData?
local function _Emit(event, icon, data)
    local list = listeners[event]
    for i = 1, #list do
        local listener = list[i]
        local ok, err = pcall(listener, icon, data)
        if not ok and not reported[listener] then
            reported[listener] = true
            Questie.Error("Icon " .. event .. " listener failed:", err)
        end
    end
end

---Calls listener whenever `event` happens to any icon, after the listeners subscribed before it. A
---listener must not rely on that order, and must be cheap: NativeVisibilityChanged comes for every
---icon the maps show or hide.
---@param event IconEvent
---@param listener fun(icon: IconFrame, data: IconData?)
function QuestieFrame.Subscribe(event, listener)
    local list = listeners[event]
    if not list then error("QuestieFrame: unknown icon event " .. tostring(event)) end
    list[#list + 1] = listener
end

---@param frameId number
---@return IconFrame
function QuestieFrame.CreateIconFrame(frameId)
    ---A pooled map icon on the world map or the minimap: a quest giver, objective, finisher, manual
    ---note or a drawing feature's marker. Drawing features read the fields below, never write them,
    ---and follow the icon through QuestieFrame's icon events.
    --- - One icon at a time: from QuestieFramePool:GetFrame until its Unload event the frame shows
    ---   one icon; afterwards the pool may hand it out for other data. Anything a feature keys by the
    ---   frame it forgets on Unload.
    --- - Data refreshed in place: `data` is set when the icon is drawn and then changes only field by
    ---   field until Unload, never for another table. A frame whose data is another table shows
    ---   another icon, which is how patrol paths tell a recycled owner (`path.owner.data == path.data`).
    --- - A feature's own fields on an icon or its data carry the feature's name (`polygonMarker`,
    ---   `waypointPaths`), are declared in the feature's files, and are cleared when it lets the icon
    ---   go. Core and other features never read them.
    ---@class IconFrame : Button
    ---@field poolGeneration number? @Assigned on first checkout and incremented on every reuse, even for the same quest.
    ---@field isManualIcon boolean
    ---@field data IconData
    ---@field minimapTwin IconFrame? A world map icon's minimap icon; its waypoint paths follow it on the minimap.
    ---@field _size number? @Width saved by MapIconFlash until the animation ends or the button unloads.
    ---@field _hidden_by_flash boolean? @Only the solo flash that hid this button should reveal it.
    local newFrame = CreateFrame("Button", "QuestieFrame" .. frameId)
    newFrame.frameId = frameId

    -- Add the frames to the ignore list of the Minimap Button Bag (MBB) addon
    -- This is quite ugly but the only thing we can do currently from our side
    -- Check #1504
    if MBB_Ignore then
        tinsert(MBB_Ignore, newFrame:GetName())
    end

    newFrame:SetSize(16, 16) -- irrelevant as gets resized when used

    -- IconFrame has 3 textures:
    --     .texture is the main texture
    --     .overlayTexture infront of the main one
    --     .glowTexture behind the main one
    --   All these textures are always in the "OVERLAY" drawlayer and each texture has sublayer set to define ordering within the IconFrame.
    -- IconFrames itself are ordered behind/infront of each other by FrameLevel.
    -- Icons of one type share a FrameLevel (QuestieMap.utils.SetDrawOrder). The client draws the textures of frames on one
    -- level sublayer by sublayer across all of them, so overlapping icons mix their layers. A quest starter draws as one
    -- piece instead (UpdateTexture).
    --! Do not :SetDrawLayer() for these textures. Use parent frame FrameLevel for z-ordering as needed elsewhere in code.

    ---@type IconTexture
    local texture = newFrame:CreateTexture(nil, "OVERLAY", nil, 0)
    texture:SetAllPoints(newFrame) -- Always same size and location as newFrame
    texture:SetTexelSnappingBias(0)
    texture:SetSnapToPixelGrid(false)
    -- .texture is shown always when newFrame is shown. No :Hide() or :Show()

    local overlayTexture = newFrame:CreateTexture(nil, "OVERLAY", nil, 1)
    overlayTexture:SetAllPoints(newFrame) -- Always same size and location as newFrame
    overlayTexture:SetTexelSnappingBias(0)
    overlayTexture:SetSnapToPixelGrid(false)
    overlayTexture:Hide()

    ---@type IconTexture
    local glowTexture = newFrame:CreateTexture(nil, "OVERLAY", nil, -1)
    glowTexture:SetPoint("CENTER", 0, 0) -- Center of the newFrame
    glowTexture:SetTexelSnappingBias(0)
    glowTexture:SetSnapToPixelGrid(false)
    glowTexture:SetSize(18, 18) -- irrelevant as gets resized when used
    glowTexture:SetTexture(Questie.icons["glow"]) -- Always same texture
    glowTexture:Hide()

    -- Replace SetVertexColor method
    texture.OLDSetVertexColor = texture.SetVertexColor
    texture.SetVertexColor = _QuestieFrame.SetVertexColor
    texture.overlay = overlayTexture
    texture:SetVertexColor(1, 1, 1, 1)

    -- Replace SetVertexColor method
    glowTexture.OLDSetVertexColor = glowTexture.SetVertexColor
    glowTexture.SetVertexColor = _QuestieFrame.SetVertexColor
    glowTexture:SetVertexColor(1, 1, 1, 1)

    newFrame.texture = texture
    newFrame.glowTexture = glowTexture
    newFrame.overlayTexture = overlayTexture

    newFrame:SetScript("OnEnter", _QuestieFrame.OnEnter)
    newFrame:SetScript("OnLeave", _QuestieFrame.OnLeave) --Script Exit Tooltip
    newFrame:SetScript("OnSizeChanged", _QuestieFrame.OnSizeChanged) --Keeps hover textures sized to the icon
    newFrame:RegisterForClicks("LeftButtonUp")
    QuestieFrame.EnsureRightClickPassThrough(newFrame)
    newFrame:SetScript("OnClick", _QuestieFrame.OnClick);

    newFrame.GlowUpdate = _QuestieFrame.GlowUpdate
    newFrame.SetHoverHighlight = _QuestieFrame.SetHoverHighlight
    newFrame.BaseOnShow = _QuestieFrame.BaseOnShow
    newFrame.BaseOnHide = _QuestieFrame.BaseOnHide

    newFrame.UpdateTexture = _QuestieFrame.UpdateTexture
    newFrame.SetQuestIcon = _QuestieFrame.SetQuestIcon
    newFrame.Unload = _QuestieFrame.Unload

    -- functions for fake hide/unhide
    newFrame.FadeOut = _QuestieFrame.FadeOut
    newFrame.FadeIn = _QuestieFrame.FadeIn
    newFrame.FakeHide = _QuestieFrame.FakeHide
    newFrame.FakeShow = _QuestieFrame.FakeShow
    newFrame.OnShow = _QuestieFrame.OnShow
    newFrame.OnHide = _QuestieFrame.OnHide
    newFrame.ShouldBeHidden = _QuestieFrame.ShouldBeHidden

    newFrame.data = nil
    newFrame:Hide()

    return newFrame
end

-- Tints
-- An icon can be tinted for more than one reason at once, such as its quest's hover and the hover of
-- a quest area it marks. Each tinted icon keeps its color from before the first tint and the tints
-- holding it; the last to end restores that color.
---@class IconTint
---@field data IconData What the icon showed when first tinted.
---@field faded boolean? Whether it was faded then.
---@field color number[] Its color before.
---@field tint number[] The tint's color.
---@field opaque boolean? A tint holding it shows it fully opaque, as its quest's hover does.
---@field holders table<table, true> The tints holding it.
---@type table<IconFrame, IconTint>
local iconTints = {}

---@param icon IconFrame
---@param holder table
---@param icon IconFrame
---@param holder table
---@param opaque boolean? Shows the icon fully opaque, as its quest's hover does; otherwise its opacity, such as a minimap icon's distance fade, stays its own.
local function _Tint(icon, holder, opaque)
    local entry = iconTints[icon]
    local texture = icon.texture
    -- The pool handed the icon out for other data since: its color is now that data's.
    if entry and entry.data ~= icon.data then entry = nil end
    if not entry then
        -- With objective colors, the plain icon color stands out; without them, blueish.
        local profile = Questie.db.profile
        local plain = profile.questObjectiveColors
        if icon.miniMapIcon then plain = profile.questMinimapObjectiveColors end
        entry = {data = icon.data, faded = icon.faded, color = {texture.r, texture.g, texture.b, texture.a},
            tint = plain and {1, 1, 1} or {0.6, 1, 1}, holders = {}}
        iconTints[icon] = entry
    end
    entry.holders[holder] = true
    entry.opaque = entry.opaque or opaque
    -- Tinting again also puts back a tint a redraw undid meanwhile.
    local tint = entry.tint
    texture:SetVertexColor(tint[1], tint[2], tint[3], entry.opaque and 1 or texture.a)
end

---Ends one tint of the icon; the last restores its color. An icon the pool handed out for other data
---since keeps its own, and a fade or redraw during the tint keeps what it set.
---@param icon IconFrame
---@param holder table
local function _Untint(icon, holder)
    local entry = iconTints[icon]
    if not entry or not entry.holders[holder] then return end
    entry.holders[holder] = nil
    if next(entry.holders) then return end
    iconTints[icon] = nil
    if icon.data ~= entry.data then return end
    local texture, saved, tint = icon.texture, entry.color, entry.tint
    local r, g, b, a = texture.r, texture.g, texture.b, texture.a
    if r == tint[1] and g == tint[2] and b == tint[3] then r, g, b = saved[1], saved[2], saved[3] end
    if entry.opaque and icon.faded == entry.faded then a = saved[4] end
    texture:SetVertexColor(r, g, b, a)
end

-- One quest's icons are tinted at a time, for as long as any hover of its icons lasts: hovers of one
-- quest overlap, such as a path's and then its icon's, the gamepad's for a moment after the mouse
-- moves, or a tracker preview of all of an objective's markers.
---@class QuestTint
---@field questId QuestId
---@field hovers table<IconData, true> The data of each hover the tint lasts for.
---@field icons IconFrame[] The icons it tinted.
---@type QuestTint?
local questTint

local function _EndQuestTint()
    local current = questTint
    if not current then return end
    questTint = nil
    for i = #current.icons, 1, -1 do _Untint(current.icons[i], current) end
end

---Tints the world map icons of the hovered icon's quest until ResetHoverHighlights. Available and
---turn-in icons keep their color, and other hidden or faded-out icons are left alone.
---@param icon IconFrame
local function _TintQuestIcons(icon)
    local data = icon.data
    if icon.miniMapIcon or not data then return end
    if questTint and questTint.questId == data.Id then
        questTint.hovers[data] = true
        return
    end
    -- Another quest's tint, such as from a hover that has not ended yet, goes first.
    _EndQuestTint()
    local current = {questId = data.Id, hovers = {[data] = true}, icons = {}}
    questTint = current
    for pin in HBDPins.worldmapProvider:GetMap():EnumeratePinsByTemplate("HereBeDragonsPinsTemplateQuestie") do
        local other = pin.icon
        local otherData = other.data
        if otherData and otherData.Id == data.Id and otherData.Type ~= "available" and otherData.Type ~= "complete"
            and (other == icon or not (other.hidden or other.texture.a == 0)) then
            current.icons[#current.icons + 1] = other
            _Tint(other, current, true)
        end
    end
end

---Tints one icon as a hover of its quest tints them, but keeping its opacity, for as long as `holder`
---holds it, such as a quest area's hover tinting the marker it is attached to. Other tints of the icon
---may hold it too. Tinting it again puts back a tint a redraw undid.
---@param icon IconFrame
---@param holder table Identifies this tint; UntintIcon with it ends the tint.
function QuestieFrame.TintIcon(icon, holder)
    if icon.data then _Tint(icon, holder) end
end

---@param icon IconFrame
---@param holder table
function QuestieFrame.UntintIcon(icon, holder)
    _Untint(icon, holder)
end

---Starts what hovering an icon shows besides its tooltip: each feature's HoverStart listeners, such
---as its NPC's path highlight or a polygon marker's area preview, then the tint on its quest's other
---world map icons. Listeners run first, so a path hover they end restores its tints before these
---colors are saved. ResetHoverHighlights undoes it all.
---@param icon IconFrame
function QuestieFrame.ApplyHoverHighlights(icon)
    _Emit("HoverStart", icon)
    _TintQuestIcons(icon)
end

---The icon's OnEnter. An icon faded out to nothing is not there to hover: it starts no hover and
---shows no tooltip.
---@param self IconFrame
function _QuestieFrame.OnEnter(self)
    if select(4, self.texture:GetVertexColor()) == 0 then return end
    self.hoverData = self.data
    QuestieFrame.ApplyHoverHighlights(self)
    MapIconTooltip.ShowOnTooltip(self, GameTooltip)
end

---@param self IconFrame
function _QuestieFrame.OnLeave(self)
    if WorldMapTooltip then
        WorldMapTooltip:Hide()
        WorldMapTooltip._rebuild = nil
    end
    -- Another frame that took GameTooltip since keeps it.
    MapIconTooltip.Release(self, GameTooltip)
    local data = self.hoverData
    self.hoverData = nil
    QuestieFrame.ResetHoverHighlights(self, data)
end

---Undoes what hovering an icon changed: the tint on its quest's icons, then each feature's HoverEnd
---listeners, such as its NPC's path highlight or a polygon marker's area preview. Every way an icon
---hover ends calls it: the icon's OnLeave, a path hover ending (WaypointHover), a tracker or quest log
---preview ending (QuestiePolygon), and the gamepad cursor moving on (GamepadMapHover).
---@param icon IconFrame The hovered icon. It is pooled, so it may show other data by now.
---@param data IconData? The data it was hovered with; icon.data when nil.
function QuestieFrame.ResetHoverHighlights(icon, data)
    data = data or icon.data
    if data and questTint and questTint.hovers[data] then
        questTint.hovers[data] = nil
        if not next(questTint.hovers) then _EndQuestTint() end
    end
    _Emit("HoverEnd", icon, data)
end

---@param self IconTexture
---@param r number
---@param g number
---@param b number
---@param a number
function _QuestieFrame.SetVertexColor(self, r, g, b, a)
    self:OLDSetVertexColor(r, g, b, a)
    --We save the colors to the texture object, this way we don't need to use GetVertexColor
    self.r = r or 1
    self.g = g or 1
    self.b = b or 1
    self.a = a or 1
    -- Icons fade through the alpha set here, such as on the minimap by distance
    if self.overlay then
        self.overlay:SetAlpha(self.a)
    end
end

-- Right clicks fall through to the map, so Blizzard zooms out/pings securely without causing taints.
-- SetPassThroughButtons is blocked in combat, so frames acquired then retry once combat ends.
---@param frame IconFrame
function QuestieFrame.EnsureRightClickPassThrough(frame)
    if frame:ShouldButtonPassThrough("RightButton") then
        return
    end
    if InCombatLockdown() then
        if (not frame.rightClickPassThroughQueued) then
            frame.rightClickPassThroughQueued = QuestieCombatQueue:Queue(_QuestieFrame.RetryRightClickPassThrough, frame)
        end
        return
    end
    frame:SetPassThroughButtons("RightButton")
end

---@param frame IconFrame
function _QuestieFrame.RetryRightClickPassThrough(frame)
    frame.rightClickPassThroughQueued = nil
    QuestieFrame.EnsureRightClickPassThrough(frame)
end

---@param self IconFrame
function _QuestieFrame.OnClick(self, button)
    local uiMapId = self.UiMapID

    if uiMapId and WorldMapFrame:IsShown() and (not IsModifierKeyDown()) and (not self.miniMapIcon) then
        if button == "LeftButton" then
            if uiMapId ~= WorldMapFrame:GetMapID() then
                QuestieCompat.OpenWorldMap(uiMapId)
            else
                _Emit("Click", self)
            end
        end
    else
        -- This will work in either the WorldMapFrame or the MiniMapFrame as long as there is an icon
        if uiMapId and button == "LeftButton" then
            local frameData = self.data
            if ChatEdit_GetActiveWindow() and frameData.QuestData then
                ChatEdit_InsertLink(QuestieLink.GetQuestLinkStringById(frameData.Id))
            else
                if frameData.Type == "available" and IsShiftKeyDown() then
                    local questName = QuestieLib:GetColoredQuestName(frameData.Id, Questie.db.profile.enableTooltipsQuestLevel, false, Questie.db.profile.showQuestIDs.tooltip)
                    local confirmText = l10n("Are you sure you want to hide the quest '%s'?\nIf this quest isn't actually available, please report it to us!", questName)
                    Popup.Show("QUESTIE_CONFIRMHIDE", confirmText, nil, frameData.Id)
                elseif frameData.Type == "manual" and IsShiftKeyDown() and (not frameData.ManualTooltipData.disableShiftToRemove) then
                    QuestieMap:UnloadManualFrames(frameData.id)
                elseif self.miniMapIcon and not IsModifierKeyDown() then
                    _Emit("Click", self)
                end
            end
        end
    end

    -- TomTom integration
    if uiMapId and IsControlKeyDown() and TomTom and TomTom.AddWaypoint then
        local x = self.x / 100
        local y = self.y / 100
        local title = self.data.Name
        local add = true

        -- Remove old waypoint if set
        if Questie.db.char._tom_waypoint and TomTom.RemoveWaypoint then
            local waypoint = Questie.db.char._tom_waypoint
            TomTom:RemoveWaypoint(waypoint)
            add = (waypoint[1] ~= uiMapId or waypoint[2] ~= x or waypoint[3] ~= y or waypoint.title ~= title or waypoint.from ~= "Questie")
        end

        -- Add waypoint
        Questie.db.char._tom_waypoint = add and TomTom:AddWaypoint(uiMapId, x, y, {title = title, crazy = true, from = "Questie"})
    end
end

-- A quest log hover grows its map icons and shows a larger white glow than the always-glow one.
local HOVER_ICON_SCALE = 1.2
local HOVER_GLOW_SCALE = 1.5

---Shows the glow an icon has when no quest log hover highlights it.
---@param self IconFrame
local function _ApplyBaseGlow(self)
    local profile = Questie.db.profile
    local data = self.data

    if ((self.miniMapIcon and profile.alwaysGlowMinimap) or ((not self.miniMapIcon) and profile.alwaysGlowMap)) and
        data and data.ObjectiveData and
        data.ObjectiveData.Color and
        (data.Type and (data.Type ~= "available" and data.Type ~= "complete")
        ) then
        self.glowTexture:SetSize(self:GetWidth() * 1.13, self:GetHeight() * 1.13)
        local _, _, _, alpha = self.texture:GetVertexColor()
        self.glowTexture:SetVertexColor(data.ObjectiveData.Color[1], data.ObjectiveData.Color[2], data.ObjectiveData.Color[3], alpha or 1)
        self.glowTexture:Show()
    else
        self.glowTexture:Hide()
    end
end

---Grows the icon's textures and shows a larger white glow.
---
---The frame itself keeps its size: an anchor's offset is scaled by the frame's scale, so scaling a
---minimap icon would also push it away from the minimap's center.
---@param self IconFrame
local function _ShowHoverGlow(self)
    local width, height = self:GetWidth(), self:GetHeight()

    for _, iconTexture in ipairs({self.texture, self.overlayTexture}) do
        iconTexture:ClearAllPoints()
        iconTexture:SetPoint("CENTER", self, "CENTER")
        iconTexture:SetSize(width * HOVER_ICON_SCALE, height * HOVER_ICON_SCALE)
    end

    self.glowTexture:SetSize(width * HOVER_ICON_SCALE * HOVER_GLOW_SCALE, height * HOVER_ICON_SCALE * HOVER_GLOW_SCALE)
    local _, _, _, alpha = self.texture:GetVertexColor()
    self.glowTexture:SetVertexColor(1, 1, 1, alpha or 1)
    self.glowTexture:Show()
end

---Lets the icon textures fill the frame again after a quest log hover.
---@param self IconFrame
local function _RestoreIconTextures(self)
    self.texture:ClearAllPoints()
    self.texture:SetAllPoints(self)
    self.overlayTexture:ClearAllPoints()
    self.overlayTexture:SetAllPoints(self)
end

---Keeps the hover textures sized to the frame when it is resized, such as when a queued icon is drawn.
---@param self IconFrame
function _QuestieFrame.OnSizeChanged(self)
    if self.questLogHovered then
        _ShowHoverGlow(self)
    end
end

---@param self IconFrame
function _QuestieFrame.GlowUpdate(self)
    if self.questLogHovered then
        -- The hover glow keeps its own size and color, but must follow the icon when it is rescaled.
        if (self.glowTexture:GetWidth() ~= self:GetWidth() * HOVER_ICON_SCALE * HOVER_GLOW_SCALE) then
            _ShowHoverGlow(self)
        end
        return
    end
    if self.glowTexture:IsShown() then
        --Due to this always being 1:1 we can assume that if one isn't correct, the other isn't either
        --We can also assume that both change at the same time so we only check one.
        if (self.glowTexture:GetWidth() ~= self:GetWidth() * 1.13) then ---self.glowTexture:GetHeight() ~= self:GetHeight() * 1.13
            self.glowTexture:SetSize(self:GetWidth() * 1.13, self:GetHeight() * 1.13)
        end
        if self.data and self.data.ObjectiveData and self.data.ObjectiveData.Color then
            --Due to us now saving the alpha inside of the texture we don't need to check the main texture anymore.
            --The question is is it faster to get and compare or just set straight up?
            if (self.glowTexture.r ~= self.data.ObjectiveData.Color[1] or self.glowTexture.g ~= self.data.ObjectiveData.Color[2] or self.glowTexture.b ~= self.data.ObjectiveData.Color[3] or self.texture.a ~= self.glowTexture.a) then
                self.glowTexture:SetVertexColor(self.data.ObjectiveData.Color[1], self.data.ObjectiveData.Color[2], self.data.ObjectiveData.Color[3],
                    self.texture.a or 1)
            end
        end
    end
end

---@param self IconFrame
function _QuestieFrame.BaseOnShow(self)
    if self.questLogHovered then
        _ShowHoverGlow(self)
    else
        _ApplyBaseGlow(self)
    end
    -- HereBeDragons shows and hides icons as maps change, also after features drew for them.
    _Emit("NativeVisibilityChanged", self)
end

---@param self IconFrame
function _QuestieFrame.BaseOnHide(self)
    self.glowTexture:Hide()
    _Emit("NativeVisibilityChanged", self)
end

---Highlights the icon while its quest is hovered in the map's quest log or the tracker, or restores it.
---Both the world map icon and its minimap twin are highlighted.
---@param self IconFrame
---@param highlighted boolean
function _QuestieFrame.SetHoverHighlight(self, highlighted)
    if highlighted then
        if self.questLogHovered then
            return
        end
        self.questLogHovered = true
        _ShowHoverGlow(self)
    elseif self.questLogHovered then
        self.questLogHovered = nil
        _RestoreIconTextures(self)
        _ApplyBaseGlow(self)
    end
end

-- A quest started by an item or an object shows what starts it, a loot bag or a cogwheel, with the quest's icon as
-- a badge in the top-right corner.
local STARTER_BADGE_SIZE = 0.62 -- of the icon

---@param starterType StarterType
---@return string picture The icon of what starts the quest. Questie's own art, as icon themes may make the objective
---icons look alike, and the badge's inset is fitted to it.
---@return number badgeInset How far the badge sits in from the corner, down and left, as a share of the icon.
local function _GetStarterLook(starterType)
    if starterType == "Object" then
        return Questie.icons["object"], 0 -- the cogwheel fills its corner, so the badge sits in it
    end
    return Questie.icons["loot"], 0.07 -- the loot bag leaves its corner empty, about a pixel on the map
end

---Draws the quest's icon on the overlay as a badge in the icon's top-right corner. The texture coordinates shrink it
---into place and the clamp mode leaves the rest of the overlay clear, so the badge follows the icon's size by itself.
---Every supported client has the CLAMPTOBLACKADDITIVE wrap mode: Blizzard's own UI uses it in
---Blizzard_Channels/VoiceActivityNotification.xml on classic_era, classic_anniversary, classic_titan, 4.4.2 and classic,
---and in Blizzard_CommunitiesSecure/CommunitiesAddDialog.xml on forever.
---@param overlay Texture
---@param questIcon string
---@param inset number
local function _ShowStarterBadge(overlay, questIcon, inset)
    local left = 1 - STARTER_BADGE_SIZE - inset -- the badge's edges, as shares of the icon
    local top = inset
    overlay:SetTexture(questIcon, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    overlay:SetTexCoord(-left / STARTER_BADGE_SIZE, (1 - left) / STARTER_BADGE_SIZE, -top / STARTER_BADGE_SIZE, (1 - top) / STARTER_BADGE_SIZE)
    overlay:Show()
end

---Shows the quest's icon on the frame: as the picture, or as the badge of a starter whose picture is what starts the
---quest. Only the image changes, so a drawn icon keeps its size and the alpha its fade code gave it, such as when its
---quest turns from gray to yellow.
---@param self IconFrame
---@param questIcon string
function _QuestieFrame.SetQuestIcon(self, questIcon)
    if self.data.StarterType then
        local _, badgeInset = _GetStarterLook(self.data.StarterType)
        _ShowStarterBadge(self.overlayTexture, questIcon, badgeInset)
    else
        self.texture:SetTexture(questIcon)
    end
end

---@param self IconFrame
---@param texture string The quest's icon.
function _QuestieFrame.UpdateTexture(self, texture)
    --Different settings depending on noteType
    local globalScale
    local objectiveColor
    local alpha

    if (self.miniMapIcon) then
        globalScale = Questie.db.profile.globalMiniMapScale;
        objectiveColor = Questie.db.profile.questMinimapObjectiveColors;
        alpha = 0;
    else
        globalScale = Questie.db.profile.globalScale;
        objectiveColor = Questie.db.profile.questObjectiveColors;
        alpha = 1;
    end

    local colors = {1, 1, 1}

    -- A quest starter's picture and badge are one icon: where starters overlap, the badge of the one below would otherwise
    -- show on the picture above it, as frames on one level draw sublayer by sublayer across all of them. Other icons keep
    -- drawing that way, so an objective's glow stays behind its neighbours' pictures.
    -- Every supported client has SetFlattensRenderLayers: SimpleFrameAPIDocumentation.lua lists it on classic_era,
    -- classic_anniversary, classic_titan, 4.4.2, classic and forever.
    self:SetFlattensRenderLayers(self.data.StarterType ~= nil)

    if self.data.StarterType then
        local picture = _GetStarterLook(self.data.StarterType)
        self.texture:SetTexture(picture)
    else
        self.overlayTexture:Hide()
        self.overlayTexture:SetTexture() -- clear the texture
    end
    _QuestieFrame.SetQuestIcon(self, texture)

    if self.data.IconColor ~= nil and objectiveColor then
        colors = self.data.IconColor
    end
    self.texture:SetVertexColor(colors[1], colors[2], colors[3], alpha);

    if self.data.IconScale then
        local scale = 16 * ((self.data:GetIconScale() or 1) * (globalScale or 0.7));
        self:SetSize(scale, scale)
    else
        self:SetSize(16, 16)
    end

    -- Party member objectives (ones the local player does not need) are dimmed so they are
    -- visually distinct from the player's own quest icons. Frame alpha composes with the
    -- texture/minimap fade alpha. Runs on every draw, so recycled frames reset to 1.
    if self.data.ObjectiveData and self.data.ObjectiveData.IsPartyObjective then
        self:SetAlpha(0.5)
    else
        self:SetAlpha(1)
    end
end

---@param self IconFrame
function _QuestieFrame.Unload(self)
    -- Features let the icon go at once, also while it is queued: what they draw for it shows without
    -- it. The draw queue's later call tells them again, for anything added to the icon meanwhile.
    _Emit("Unload", self)
    if not self._loaded then
        self._needsUnload = true
        return -- icon is still in the draw queue
    end
    self._needsUnload = nil
    self._loaded = nil

    self:SetScript("OnShow", nil)
    self:SetScript("OnHide", nil)
    self.isManualIcon = false

    -- Reset questIdFrames so they won't be toggled again
    local frameName = self:GetName()
    if frameName and self.data.Id and QuestieMap.questIdFrames[self.data.Id] and QuestieMap.questIdFrames[self.data.Id][frameName] then
        QuestieMap.questIdFrames[self.data.Id][frameName] = nil
    end

    --We are reseting the frames, making sure that no data is wrong.
    if self ~= nil and self.hidden and self._show ~= nil and self._hide ~= nil then -- restore state to normal (toggle questie)
        self.hidden = false
        self.Show = self._show;
        self.Hide = self._hide;
        self._show = nil
        self._hide = nil
    end
    self.shouldBeShowing = nil
    self.faded = nil
    self._hidden_by_flash = nil
    self._size = nil -- Stop any running flash from resizing this button after reuse.
    if self.questLogHovered then
        self.questLogHovered = nil
        _RestoreIconTextures(self)
    end
    HBDPins:RemoveMinimapIcon(Questie, self)
    HBDPins:RemoveWorldMapIcon(Questie, self)
    QuestieDBMIntegration:UnregisterHudQuestIcon(tostring(self))

    self.texture:SetVertexColor(1, 1, 1, 1)
    self.miniMapIcon = nil;
    self.minimapTwin = nil

    if self.OnHide then self:OnHide() end -- the event might trigger after OnHide=nil even if its set after self:Hide()
    self:Hide()
    self.glowTexture:Hide()
    self.overlayTexture:Hide()
    self:SetFlattensRenderLayers(false) -- a starter draws as one piece; townsfolk icons drawn on it next keep the default
    self.data = nil -- Just to be safe
    self.x = nil
    self.y = nil
    self.AreaID = nil
    self.UiMapID = nil
    self.lastGlowFade = nil
    self.worldX = nil
    self.worldY = nil
end

---@param self IconFrame
function _QuestieFrame.FadeOut(self)
    if not self.faded then
        self.faded = true
        local r, g, b = self.texture:GetVertexColor()
        self.texture:SetVertexColor(r, g, b, Questie.db.profile.iconFadeLevel)
        r, g, b = self.glowTexture:GetVertexColor()
        self.glowTexture:SetVertexColor(r, g, b, Questie.db.profile.iconFadeLevel)
        _Emit("VisibilityChanged", self)
    end
end

---@param self IconFrame
function _QuestieFrame.FadeIn(self)
    if self.faded then
        self.faded = nil
        local r, g, b = self.texture:GetVertexColor()
        self.texture:SetVertexColor(r, g, b, 1)
        r, g, b = self.glowTexture:GetVertexColor()
        self.glowTexture:SetVertexColor(r, g, b, 1)
        _Emit("VisibilityChanged", self)
    end
end

--- This is needed because HBD will show the icons again after switching zones and stuff like that
---@param self IconFrame
function _QuestieFrame.FakeHide(self)
    if not self.hidden then
        self.shouldBeShowing = self:IsShown();
        self._show = self.Show;
        self.Show = function()
            self.shouldBeShowing = true;
        end
        self:Hide();
        self._hide = self.Hide;
        self.Hide = function()
            self.shouldBeShowing = false;
        end
        self.hidden = true
        _Emit("VisibilityChanged", self)
    end
end

--- This is needed because HBD will show the icons again after switching zones and stuff like that
---@param self IconFrame
function _QuestieFrame.FakeShow(self)
    if self.hidden then
        self.hidden = false
        self.Show = self._show;
        self.Hide = self._hide;
        self._show = nil
        self._hide = nil
        if self.shouldBeShowing then
            self:Show();
        end
        _Emit("VisibilityChanged", self)
    end
end

---Checks wheather the frame/icon should be hidden or not. Only for quest icons/frames.
---@param self IconFrame
---@return boolean @True if the frame/icon should be hidden and :FakeHide() should be called, false otherwise
function _QuestieFrame.ShouldBeHidden(self)
    local profile = Questie.db.profile
    local data = self.data
    local iconType = data.Type -- v6.5.1 values: available, complete, manual, monster, object, item, event. This function is not called with manual.
    local questId = data.Id

    if (not profile.enabled) -- all quest icons disabled
        or Questie.db.char.hidden[questId] -- Hidden by the player, whether it is in the quest log or not
        or ((not profile.enableMapIcons) and (not self.miniMapIcon))
        or ((not profile.enableMiniMapIcons) and (self.miniMapIcon))
        or ((not profile.enableTurnins) and iconType == "complete")
        or ((not profile.enableObjectives) and (iconType == "monster" or iconType == "object" or iconType == "event" or iconType == "item"))
        or (profile.hideUnexploredMapIcons and not QuestieMap.utils.IsExplored(self.UiMapID, self.x, self.y)) -- Hides unexplored map icons
        -- Untracked objective icons can be hidden. Available icons and, unless the player turns it off,
        -- completed turn-in pins stay visible. Turn-in icons still follow enableTurnins above.
        or (profile.hideUntrackedQuestsMapIcons and iconType ~= "available"
            and not (iconType == "complete" and profile.showUntrackedTurnInIcons)
            and not QuestieQuest:ShouldShowQuestNotes(questId))
        or (profile.hideUnfocusedQuestObjectiveIcons and Questie.db.char.TrackerFocus and questId ~= Questie.db.char.TrackerFocus
            and (iconType == "monster" or iconType == "object" or iconType == "event" or iconType == "item"))
        or (data.ObjectiveData and data.ObjectiveData.HideIcons)
        or (data.QuestData and data.QuestData.HideIcons and iconType ~= "complete")
    then
        return true
    end

    -- Category filters apply only to available quests. Objective/turn-in icons and
    -- icons already hidden above need no classification lookups.
    if iconType == "available" then
        local repeatable = QuestieDB.IsRepeatable(questId)
        local event = QuestieDB.IsActiveEventQuest(questId)
        local dungeon = QuestieDB.IsDungeonQuest(questId)
        local raid = QuestieDB.IsRaidQuest(questId)
        local pvp = QuestieDB.IsPvPQuest(questId)
        local normal = not (repeatable or event or dungeon or raid or pvp)
        local itemStart = (data.StarterType ~= nil)

        if (not profile.showAvailableQuests)
            or ((not profile.enableAvailable) and normal)
            or ((not profile.showRepeatableQuests) and repeatable)
            or ((not profile.showEventQuests) and event)
            or ((not profile.showDungeonQuests) and dungeon)
            or ((not profile.showRaidQuests) and raid)
            or ((not profile.showPvPQuests) and pvp)
            or ((not profile.enableAvailableItems) and itemStart)
            or (Questie.IsSoD and QuestieDB.IsRuneAndShouldBeHidden(questId)) then
            return true
        end
    end

    return false
end
