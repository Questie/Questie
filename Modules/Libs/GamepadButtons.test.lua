dofile("setupTests.lua")

describe("GamepadButtons", function()
    it("renders the active controller's button atlas and falls back to a binding name for unknown buttons", function()
        local icons, markup, binding = InputIconTextureSetUtility, CreateAtlasMarkup, GetBindingText
        _G.InputIconTextureSetUtility = {GetActiveInputIconButtonTextures = function(key)
            if key == "PAD1" then return {"cross", "hover"} end
        end}
        ---@param name string
        ---@param width number
        ---@param height number
        _G.CreateAtlasMarkup = function(name, width, height) return name .. width .. "x" .. height end
        _G.GetBindingText = function(key, prefix) return prefix .. key end

        dofile("Modules/Libs/GamepadButtons.lua")
        local buttons = QuestieLoader:ImportModule("GamepadButtons")
        local cross, custom = buttons.Glyph("PAD1"), buttons.Glyph("EXTRA")
        local compact = buttons.Glyph("PAD1", 18)
        _G.InputIconTextureSetUtility, _G.CreateAtlasMarkup, _G.GetBindingText = icons, markup, binding
        assert.are.equal("cross24x24", cross)
        assert.are.equal("cross18x18", compact)
        assert.are.equal("KEY_EXTRA", custom)
    end)
end)
