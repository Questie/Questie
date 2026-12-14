---Pulses map icons for focus or isolates them during map navigation.
---@class MapIconFlash
local MapIconFlash = QuestieLoader:CreateModule("MapIconFlash")

---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type QuestieWaypoints
local QuestieWaypoints = QuestieLoader:ImportModule("QuestieWaypoints")

local tinsert = table.insert

local flashTicker
local soloFlash
---@type Ticker? Waits for icons that are queued for drawing, before they are flashed
local loadTicker
-- Time between two steps of the map icon flash animation.
local FLASH_STEP_SECONDS = 0.065
-- Time between two checks whether the icons to flash are drawn.
local LOAD_CHECK_SECONDS = 0.05
---@type table<number, table> Icons of the running flash, to restore their size when a new flash starts.
local flashingIcons = {}

---Whether flashing the frame can be seen: a world map icon that isn't hidden, like by hiding its quest.
---@param frame table?
---@return boolean
function MapIconFlash.IsFlashable(frame)
    return frame ~= nil and (not frame.miniMapIcon) and (not frame.hidden)
end

---Calls the callback for every world map icon, including townsfolk icons, but skips minimap icons.
---@param callback fun(icon: table)
local function _ForEachFlashableIcon(callback)
    for _, framelist in pairs(QuestieMap.questIdFrames) do
        for _, frameName in pairs(framelist) do
            local icon = _G[frameName]
            if icon and (not icon.miniMapIcon) then
                callback(icon)
            end
        end
    end
    for _, townsfolk in pairs(QuestieMap.manualFrames or {}) do
        for _, framelist in pairs(townsfolk) do
            for _, frameName in pairs(framelist) do
                local icon = _G[frameName]
                if icon and (not icon.miniMapIcon) then
                    callback(icon)
                end
            end
        end
    end
end

---Ends a running flash right away, so a new flash starts from the icons' real sizes and visibility.
local function _StopFlash()
    if (not flashTicker) then
        return
    end
    flashTicker:Cancel()
    flashTicker = nil
    for _, frame in pairs(flashingIcons) do
        if frame._size then
            frame:SetWidth(frame._size)
            frame:SetHeight(frame._size)
            frame._size = nil
        end
    end
    flashingIcons = {}
    if not soloFlash then return end
    soloFlash = nil
    _ForEachFlashableIcon(function(icon)
        if icon._hidden_by_flash then
            icon._hidden_by_flash = nil
            icon:Show()
        end
    end)
    QuestieWaypoints.SetSolo(nil)
end

---A new request replaces the one that is waited for, also when it has nothing to flash.
local function _CancelLoadWait()
    if loadTicker then
        loadTicker:Cancel()
        loadTicker = nil
    end
end

local function _Play(frames, solo)
    _CancelLoadWait()
    local isFlashed = {}
    for _, frame in pairs(frames) do
        if MapIconFlash.IsFlashable(frame) then
            isFlashed[frame] = true
        end
    end
    -- Nothing to see, which hiding the other icons would only take away
    if next(isFlashed) == nil then
        return
    end
    _StopFlash()

    soloFlash = solo
    if solo then
        _ForEachFlashableIcon(function(icon)
            if (not isFlashed[icon]) and icon:IsShown() then
                icon._hidden_by_flash = true
                icon:Hide()
            end
        end)

        local flashedData = {}
        for frame in pairs(isFlashed) do
            if frame.data then
                flashedData[frame.data] = true
            end
        end
        QuestieWaypoints.SetSolo(flashedData)
    end

    local toFlash = {}
    for frame in pairs(isFlashed) do
        tinsert(toFlash, frame)
        -- todo: move into frame.session
        frame._size = frame:GetWidth()
    end

    local flashW = 1
    local flashB = true
    local flashDone = 0
    flashingIcons = toFlash
    local ticker
    ticker = C_Timer.NewTicker(FLASH_STEP_SECONDS, function()
        for _, frame in pairs(toFlash) do
            frame:SetWidth(frame._size + flashW)
            frame:SetHeight(frame._size + flashW)
        end
        if flashB then
            if flashW < 10 then
                flashW = flashW + (16 - flashW) / 2 + 0.06
                if flashW >= 9.5 then
                    flashB = false
                end
            end
        else
            if flashW > 0 then
                flashW = flashW - 2
                if flashW < 1 then
                    flashB = true
                    if flashDone > 0 then
                        C_Timer.After(0.1, function()
                            if flashTicker ~= ticker then
                                return
                            end
                            ticker:Cancel()
                            for _, frame in pairs(toFlash) do
                                frame:SetWidth(frame._size)
                                frame:SetHeight(frame._size)
                                frame._size = nil
                            end
                        end)
                        C_Timer.After(0.5, function()
                            if flashTicker == ticker then
                                _StopFlash()
                            end
                        end)
                    end
                    flashDone = flashDone + 1
                end
            end
        end
    end)
    flashTicker = ticker
end

---Pulses the selection without changing the other icons or patrol paths.
---@param frames IconFrame[]
function MapIconFlash.Pulse(frames)
    _Play(frames, false)
end

---Hides the other icons and paths while the selection pulses.
---@param frames IconFrame[]
function MapIconFlash.Flash(frames)
    _Play(frames, true)
end

---Flashes the world map icons of a quest. Nothing happens without any.
---@param questId QuestId
function MapIconFlash.FlashQuest(questId)
    _CancelLoadWait()
    local frames = {}
    for _, frame in pairs(QuestieMap:GetFramesForQuest(questId)) do
        if MapIconFlash.IsFlashable(frame) then
            tinsert(frames, frame)
        end
    end
    if #frames > 0 then
        MapIconFlash.Flash(frames)
    end
end

---@param spawnId number
---@return table<table, boolean> frames The frames that are registered for the note
local function _GetRegisteredNoteFrames(spawnId)
    local registered = {}
    local names = QuestieMap.manualFrames["any"] and QuestieMap.manualFrames["any"][spawnId]
    for _, name in pairs(names or {}) do
        if _G[name] then
            registered[_G[name]] = true
        end
    end
    return registered
end

---@param frames table[]
---@return boolean
local function _AreDrawn(frames)
    for _, frame in ipairs(frames) do
        if (not frame._loaded) then
            return false
        end
    end
    return true
end

---Flashes the world map icons of a manual note. Nothing happens without any.
---@param kind "npc"|"object"
---@param id number
function MapIconFlash.FlashManual(kind, id)
    _CancelLoadWait()
    local spawnId = kind == "npc" and id or -id
    local frames = {}
    for frame in pairs(_GetRegisteredNoteFrames(spawnId)) do
        if MapIconFlash.IsFlashable(frame) then
            tinsert(frames, frame)
        end
    end
    if #frames == 0 then
        return
    end

    -- A note that was just added is drawn a little later, and has no size before
    if _AreDrawn(frames) then
        MapIconFlash.Flash(frames)
        return
    end
    local ticker
    ticker = C_Timer.NewTicker(LOAD_CHECK_SECONDS, function()
        -- The note was removed while it waited, which also unloads its frames for other icons
        local registered = _GetRegisteredNoteFrames(spawnId)
        for _, frame in ipairs(frames) do
            if (not registered[frame]) then
                ticker:Cancel()
                if loadTicker == ticker then
                    loadTicker = nil
                end
                return
            end
        end
        if _AreDrawn(frames) then
            ticker:Cancel()
            if loadTicker == ticker then
                loadTicker = nil
                MapIconFlash.Flash(frames)
            end
        end
    end)
    loadTicker = ticker
end

return MapIconFlash
