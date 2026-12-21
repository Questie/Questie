dofile("setupTests.lua")
local match = require("luassert.match")

describe("GamepadTrackerItem", function()
    local globals = {"CreateFrame", "SetOverrideBindingClick", "ClearOverrideBindings", "RegisterStateDriver", "GetBindingAction",
        "InCombatLockdown", "GamepadActionBarEditFrame", "GetTime", "UnitExists", "C_Item", "ERR_OUT_OF_RANGE"}
    local previous, Item, row, button, bindings, owner, utils, delay, inRange, combat, current, onButton
    local function IsCurrent(selected)
        return current and selected == row
    end

    before_each(function()
        previous = {}
        for _, name in ipairs(globals) do previous[name] = _G[name] end
        delay, inRange, combat, current = 0, true, false, true
        row = {quest = {IsComplete = function() return 0 end}, item = {charges = 2}, itemId = 211272}
        onButton = spy.new(function() return false end)
        button = {attr = {}}
        function button:SetSize() end
        function button:SetPoint() end
        function button:EnableMouse() end
        function button:RegisterForClicks(edge) self.edge = edge end
        function button:SetScript(name, fn) self[name] = fn end
        function button:SetAttribute(key, value)
            assert.is_false(combat)
            self.attr[key] = value
        end
        _G.CreateFrame = function(_, name, _, templates)
            assert.matches("SecureActionButtonTemplate", templates)
            assert.matches("SecureHandlerStateTemplate", templates)
            button.name = name
            return button
        end
        bindings = {}
        _G.RegisterStateDriver = spy.new(function() end)
        _G.SetOverrideBindingClick = function(frame, priority, key, name, mouse)
            assert.is_false(combat)
            assert.is_true(priority)
            owner, bindings[key] = frame, "CLICK " .. name .. ":" .. mouse
        end
        _G.ClearOverrideBindings = function(frame)
            assert.is_false(combat)
            assert.are.equal(owner, frame)
            bindings = {}
        end
        _G.GetBindingAction = function(key, effective) return effective and bindings[key] end
        _G.InCombatLockdown = function() return combat end
        _G.GetTime = function() return 500 end
        _G.UnitExists = function(unit) return unit == "target" end
        _G.C_Item = {IsItemInRange = function() return inRange end}
        _G.ERR_OUT_OF_RANGE = "Too far"
        _G.GamepadActionBarEditFrame = nil
        local compat = QuestieLoader:ImportModule("QuestieCompat")
        compat.GetItemCooldown = function() return 500, delay end
        compat.GetItemInfo = function() return "Quest tool" end
        utils = QuestieLoader:ImportModule("TrackerUtils")
        utils.GetQuestItemIds = function() return {211272} end
        dofile("Localization/l10n.lua")
        dofile("Modules/Tracker/GamepadTrackerItem.lua")
        Item = QuestieLoader:ImportModule("GamepadTrackerItem")
    end)

    after_each(function()
        for _, name in ipairs(globals) do _G[name] = previous[name] end
    end)

    it("arms only the selected item on the down edge and leaves player bindings intact on exit", function()
        assert.is_true(Item.Capture(row, IsCurrent, onButton))
        assert.are.equal("AnyDown", button.edge)
        assert.are.equal("CLICK " .. button.name .. ":LeftButton", bindings.PAD1)
        assert.is_true(button.attr.useOnKeyDown)
        button:PreClick("LeftButton", true)
        assert.are.equal("item:211272", button.attr.item1)
        assert.are.equal("item", button.attr.type1)
        button:PostClick("LeftButton", true)
        assert.spy(onButton).was.called_with(nil, "ITEM_USED")
        assert.is_nil(button.attr.type1)
        button:PreClick("LeftButton", false)
        assert.is_nil(button.attr.type1)
        Item.Release()
        assert.is_nil(next(bindings))
    end)

    it("routes Back without using an item and never uses a recycled or missing item", function()
        Item.Capture(row, IsCurrent, onButton)
        button:PreClick("PAD2", true)
        assert.is_nil(button.attr.type1)
        button:PostClick("PAD2", true)
        assert.spy(onButton).was.called_with(nil, "PAD2")
        current = false
        button:PreClick("LeftButton", true)
        assert.is_nil(button.attr.type1)
        current = true
        utils.GetQuestItemIds = function() return {11} end
        button:PreClick("LeftButton", true)
        assert.is_nil(button.attr.type1)
    end)

    it("rechecks cooldown and range on press and only advertises an available editor", function()
        Item.Capture(row, IsCurrent, onButton)
        delay = 2.4
        local name, reason = Item.Describe(row)
        assert.are.equal("Quest tool ×2", name)
        assert.are.equal("Ready in 3s", reason)
        button:PreClick("LeftButton", true)
        assert.is_nil(button.attr.type1)
        delay, inRange = 0, false
        assert.are.equal("Too far", select(2, Item.Describe(row)))
        button:PreClick("LeftButton", true)
        assert.is_nil(button.attr.type1)
        assert.is_false(Item.CanBind())
        _G.GamepadActionBarEditFrame = {BindItem = function() end}
        assert.is_true(Item.CanBind())
    end)

    it("drops a contested binding and releases during lockdown without insecure writes", function()
        _G.GetBindingAction = function() return "JUMP" end
        assert.is_false(Item.Capture(row, IsCurrent, onButton))
        assert.is_nil(next(bindings))
        assert.spy(RegisterStateDriver).was.called_with(match.is_ref(button), "combat", "[combat] combat; idle")
        _G.GetBindingAction = function(key) return bindings[key] end
        assert.is_true(Item.Capture(row, IsCurrent, onButton))
        combat = true
        assert.is_false(Item.Capture(row, IsCurrent, onButton))
        Item.Release()
    end)
end)
