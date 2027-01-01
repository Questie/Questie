---@class GamepadButtons
local GamepadButtons = QuestieLoader:CreateModule("GamepadButtons")

-- SharedTooltipTemplates uses the normal atlas from the active device's texture set.
-- The normal-atlas helper indexes the result unconditionally, but custom keys can lack artwork.
---@param key string
---@return string
function GamepadButtons.Glyph(key)
    local textures = InputIconTextureSetUtility.GetActiveInputIconButtonTextures(key)
    local atlas = textures and textures[1]
    if type(atlas) == "string" then return CreateAtlasMarkup(atlas, 24, 24) end
    return GetBindingText(key, "KEY_")
end
