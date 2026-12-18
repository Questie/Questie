local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class QuestieOptionsUtils
local QuestieOptionsUtils = QuestieLoader:CreateModule("QuestieOptionsUtils");

---Keeps settings art from shimmering between texels while a window is dragged at a modified UI scale.
---@param texture Texture?
function QuestieOptionsUtils.DisableSnapping(texture)
    if texture and texture.SetSnapToPixelGrid then
        texture:SetSnapToPixelGrid(false)
        texture:SetTexelSnappingBias(0)
    end
end

---Hides the tooltip of a frame when the frame is hidden. OnLeave alone leaves it showing when the settings close under the mouse.
---@param frame Frame
function QuestieOptionsUtils.HideTooltipOnHide(frame)
    frame:HookScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
end

local _optionsTimers = {}
---@param channel string? Separate debounce channel, so unrelated delayed calls don't cancel each other
function QuestieOptionsUtils:Delay(time, func, message, channel)
    channel = channel or "default"
    if(_optionsTimers[channel]) then
        Questie:CancelTimer(_optionsTimers[channel])
        _optionsTimers[channel] = nil;
    end
    _optionsTimers[channel] = Questie:ScheduleTimer(function()
        func()
        Questie.Debug(Questie.DEBUG_DEVELOP, message)
    end, time)
end
