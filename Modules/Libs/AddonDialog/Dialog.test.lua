local fixture = dofile("cli/testData/addonDialog/PopupUIHarness.lua")

describe("small addon dialogs", function()
  local env, errors, harness, dialogs, private
  before_each(function()
    env, errors, harness, private = fixture.NewEnvironment()
    dialogs = private.Dialog
    dialogs.Dialogs.A = { text = "Confirm %s", button1 = "Yes", button2 = "No", whileDead = true }
    dialogs.Dialogs.B = { text = "Another decision", button2 = "Close", whileDead = true }
  end)

  it("formats text and assigns data before OnShow", function()
    local seen
    dialogs.Dialogs.A.OnShow = function(frame, data)
      seen = { frame.Text:GetText(), frame.Text.text_arg1, data }
    end
    local frame = dialogs.Show("A", "this", nil, 42)
    assert.are.same({ "Confirm this", "this", 42 }, seen)
    assert.are.equal(frame, dialogs.FindVisible("A"))
    assert.are.equal(320, frame:GetWidth())
  end)

  it("keeps independent frames per definition instead of reusing another purpose's controls", function()
    local first = dialogs.Show("A", "first")
    first:SetFrameStrata("TOOLTIP")
    first.EditBox:SetScript("OnKeyDown", function() end)
    dialogs.Hide("A")
    local second = dialogs.Show("B")
    assert.are.equal(second, dialogs.GetTopDialog())
    assert.are_not.equal(first, second)
    assert.are.equal("DIALOG", second.strata)
    assert.is_nil(second.EditBox:GetScript("OnKeyDown"))
    assert.are.equal(first, dialogs.Show("A", "again"))
    assert.are.equal(first, dialogs.GetTopDialog())
    first:Hide()
    assert.are.equal(second, dialogs.GetTopDialog())
    second:Hide()
    assert.is_nil(dialogs.GetTopDialog())
  end)

  it("supports cancel-on-replacement and noCancelOnReuse", function()
    local cancelled = {}
    dialogs.Dialogs.A.OnCancel = function(_, data, reason) cancelled[#cancelled + 1] = { data, reason } end
    local frame = dialogs.Show("A", "old", nil, 1)
    assert.are.equal(frame, dialogs.Show("A", "new", nil, 2))
    assert.are.same({ { 1, "override" } }, cancelled)
    dialogs.Dialogs.A.noCancelOnReuse = true
    dialogs.Show("A", "latest", nil, 3)
    assert.are.equal(1, #cancelled)
    assert.are.equal(3, frame.data)
  end)

  it("distinguishes button decisions from programmatic dismissal", function()
    local accepted, cancelled = {}, {}
    dialogs.Dialogs.A.OnAccept = function(_, data) accepted[#accepted + 1] = data end
    dialogs.Dialogs.A.OnCancel = function(_, data, reason) cancelled[#cancelled + 1] = { data, reason } end
    local frame = dialogs.Show("A", "one", nil, 1)
    frame:Hide()
    assert.are.same({}, cancelled)
    assert.is_nil(frame.data)
    frame = dialogs.Show("A", "two", nil, 2)
    frame.Button2:Click()
    assert.are.same({ { 2, "clicked" } }, cancelled)
    frame = dialogs.Show("A", "three", nil, 3)
    frame.Button1:Click()
    assert.are.same({ 3 }, accepted)
    assert.is_false(dialogs.IsAnyDialogShown())
  end)

  it("does not dispatch cancellation when an accept button has no callback", function()
    dialogs.Dialogs.A.OnCancel = function() error("must not be called") end
    dialogs.Show("A", "this").Button1:Click()
    assert.are.same({}, errors)
    assert.is_false(dialogs.IsShown("A"))
  end)

  it("allows a callback to keep open or explicitly reopen the same definition", function()
    dialogs.Dialogs.A.OnAccept = function() return true end
    local frame = dialogs.Show("A", "first")
    frame.Button1:Click()
    assert.is_true(frame:IsShown())
    dialogs.Dialogs.A.OnCancel = function() error("An accepted decision must not also be cancelled") end
    dialogs.Dialogs.A.OnAccept = function() dialogs.Show("A", "replacement", nil, 9) end
    frame.Button1:Click()
    assert.are.same({}, errors)
    assert.are.equal(9, frame.data)
    assert.are.equal("Confirm replacement", frame.Text:GetText())
    assert.is_true(frame:IsShown())
  end)

  it("does not cancel twice when No reopens the same definition", function()
    local calls = {}
    dialogs.Dialogs.A.OnCancel = function(_, data, reason)
      calls[#calls + 1] = { data, reason }
      dialogs.Show("A", "replacement", nil, 2)
    end
    local frame = dialogs.Show("A", "original", nil, 1)
    frame.Button2:Click()
    assert.are.same({ { 1, "clicked" } }, calls)
    assert.are.equal(2, frame.data)
    assert.is_true(frame:IsShown())
  end)

  it("consumes a rebound menu key even when cancellation reopens the decision", function()
    local calls = {}
    dialogs.Dialogs.A.hideOnEscape = true
    dialogs.Dialogs.A.OnCancel = function(_, data, reason)
      calls[#calls + 1] = { data, reason }
      dialogs.Show("A", "replacement", nil, 2)
    end
    local frame = dialogs.Show("A", "original", nil, 1)
    -- Resolve the current binding at keypress time, not when the dialog was shown.
    env.GetBindingFromClick = function(key)
      if key == "F10" then return "TOGGLEGAMEMENU" end
      return ""
    end
    frame:OnKeyDown("F10")
    assert.are.same({ { 1, "clicked" } }, calls)
    assert.are.equal(2, frame.data)
    assert.is_true(frame:IsShown())
    assert.is_false(frame.propagate)
  end)

  it("should not touch keyboard propagation when shown in combat and let keys reach the game", function()
    env.InCombatLockdown = function() return true end
    local propagateCalls = 0
    local nativeCreateFrame = env.CreateFrame
    env.CreateFrame = function(...)
      local created = nativeCreateFrame(...)
      local nativePropagate = created.SetPropagateKeyboardInput
      created.SetPropagateKeyboardInput = function(...) propagateCalls = propagateCalls + 1; nativePropagate(...) end
      return created
    end
    local frame = dialogs.Show("A", "combat")
    dialogs.Hide("A")
    dialogs.Show("A", "again")

    assert.are.equal(0, propagateCalls)
    assert.is_nil(frame.propagate)
    assert.is_false(frame.keyboard)
  end)

  it("should restore keyboard handling when shown again after combat", function()
    env.InCombatLockdown = function() return true end
    local frame = dialogs.Show("A", "combat")
    dialogs.Hide("A")
    env.InCombatLockdown = function() return false end
    dialogs.Show("A", "peace")

    assert.is_true(frame.keyboard)
    assert.is_true(frame.propagate)
  end)

  it("should stop handling keys when combat starts while the dialog is open", function()
    dialogs.Dialogs.A.hideOnEscape = true
    dialogs.Dialogs.A.OnCancel = function() error("Must not cancel in combat") end
    local frame = dialogs.Show("A", "this")
    env.InCombatLockdown = function() return true end
    frame.SetPropagateKeyboardInput = function() error("Protected in combat") end

    frame:OnKeyDown("ESCAPE")

    assert.is_true(frame:IsShown())
    assert.is_false(frame.keyboard)
    assert.is_true(frame.propagate)
    assert.are.same({}, errors)
  end)

  it("should close an edit box dialog with Escape in combat", function()
    dialogs.Dialogs.A.hideOnEscape = true
    dialogs.Dialogs.A.hasEditBox = true
    local frame = dialogs.Show("A", "this")
    env.InCombatLockdown = function() return true end
    frame.SetPropagateKeyboardInput = function() error("Protected in combat") end

    frame.EditBox:GetScript("OnEscapePressed")(frame.EditBox)

    assert.is_false(frame:IsShown())
    assert.are.same({}, errors)
  end)

  it("propagates Escape when it is assigned another action or unbound", function()
    dialogs.Dialogs.A.hideOnEscape = true
    dialogs.Dialogs.A.OnCancel = function() error("Must not cancel for an unrelated key") end
    local frame = dialogs.Show("A", "this")
    env.GetBindingFromClick = function() return "JUMP" end

    frame:OnKeyDown("ESCAPE")
    assert.is_true(frame:IsShown())
    assert.is_true(frame.propagate)

    env.GetBindingFromClick = function() return "" end
    frame:OnKeyDown("ESCAPE")
    assert.is_true(frame:IsShown())
    assert.is_true(frame.propagate)
    assert.are.same({}, errors)
  end)

  it("only lets the most recently shown eligible dialog consume Escape", function()
    dialogs.Dialogs.A.hideOnEscape = true
    local first = dialogs.Show("A", "first")
    local second = dialogs.Show("B")
    first:OnKeyDown("ESCAPE")
    assert.is_true(first:IsShown())
    assert.is_true(first.propagate)
    second:OnKeyDown("ESCAPE")
    assert.is_true(second:IsShown())
    dialogs.Dialogs.B.hideOnEscape = true
    second:OnKeyDown("ESCAPE")
    assert.is_false(second:IsShown())
    assert.is_false(second.propagate)
    first:OnKeyDown("W")
    assert.is_true(first.propagate)
  end)

  it("ignores controller buttons unless the consumer opts in", function()
    local frame = dialogs.Show("A", "this")
    assert.is_nil(frame.gamePadButton)
    assert.is_nil(frame:GetScript("OnGamePadButtonDown"))

    dialogs.UseGamePadClose = function() return false end
    frame = dialogs.Show("B")
    assert.is_nil(frame.gamePadButton)
  end)

  describe("controller close", function()
    before_each(function()
      dialogs.UseGamePadClose = function() return true end
    end)

    it("closes with the controller B button through the cancel button", function()
      local calls = {}
      dialogs.Dialogs.A.OnCancel = function(_, data, reason) calls[#calls + 1] = { data, reason } end
      local frame = dialogs.Show("A", "this", nil, 1)
      assert.is_true(frame.gamePadButton)
      assert.are.equal(frame.OnGamePadButtonDown, frame:GetScript("OnGamePadButtonDown"))

      assert.is_false(frame:OnGamePadButtonDown("PAD2"))
      assert.are.same({ { 1, "clicked" } }, calls)
      assert.is_false(frame:IsShown())
      assert.are.same({}, errors)
    end)

    it("skips controller buttons on clients without the gamepad frame API", function()
      env.CreateFrame = (function(createFrame)
        return function(...)
          local frame = createFrame(...)
          frame.EnableGamePadButton = nil
          return frame
        end
      end)(env.CreateFrame)
      local frame = dialogs.Show("A", "this")
      assert.is_nil(frame:GetScript("OnGamePadButtonDown"))
      assert.are.same({}, errors)
    end)

    it("lets other controller buttons and older dialogs pass B through to the game", function()
      local first = dialogs.Show("A", "first")
      local second = dialogs.Show("B")
      assert.is_true(second:OnGamePadButtonDown("PAD1"))
      assert.is_true(second:OnGamePadButtonDown("PADDUP"))
      assert.is_true(first:OnGamePadButtonDown("PAD2"))
      assert.is_true(first:IsShown())
      assert.is_true(second:IsShown())
      assert.is_false(second:OnGamePadButtonDown("PAD2"))
      assert.is_false(second:IsShown())
      assert.is_true(first:IsShown())
    end)

    it("closes a dialog without a cancel button with B only when it allows the game-menu key", function()
      dialogs.Dialogs.C = { text = "Accept only", button1 = "OK", whileDead = true }
      local frame = dialogs.Show("C")
      assert.is_true(frame:OnGamePadButtonDown("PAD2"))
      assert.is_true(frame:IsShown())

      local reasons = {}
      dialogs.Dialogs.C.hideOnEscape = true
      dialogs.Dialogs.C.OnCancel = function(_, _, reason) reasons[#reasons + 1] = reason end
      assert.is_false(frame:OnGamePadButtonDown("PAD2"))
      assert.are.same({ "clicked" }, reasons)
      assert.is_false(frame:IsShown())
    end)

    it("uses the game-menu path when the cancel button is disabled", function()
      dialogs.Dialogs.A.hideOnEscape = true
      local frame = dialogs.Show("A", "this")
      frame.Button2:Disable()
      assert.is_false(frame:OnGamePadButtonDown("PAD2"))
      assert.is_false(frame:IsShown())

      dialogs.Dialogs.A.hideOnEscape = nil
      frame = dialogs.Show("A", "again")
      frame.Button2:Disable()
      assert.is_true(frame:OnGamePadButtonDown("PAD2"))
      assert.is_true(frame:IsShown())
    end)

    it("ignores B while a choice callback runs", function()
      local frame
      local results = {}
      dialogs.Dialogs.A.OnCancel = function() results[#results + 1] = frame:OnGamePadButtonDown("PAD2") end
      frame = dialogs.Show("A", "this")
      frame:OnGamePadButtonDown("PAD2")
      assert.are.same({ true }, results)
      assert.is_false(frame:IsShown())
    end)

    it("keeps a decision that the cancel callback reopens", function()
      dialogs.Dialogs.C = { text = "No cancel button", whileDead = true, hideOnEscape = true }
      dialogs.Dialogs.C.OnCancel = function() dialogs.Show("C", nil, nil, "replacement") end
      local frame = dialogs.Show("C", nil, nil, "original")
      assert.is_false(frame:OnGamePadButtonDown("PAD2"))
      assert.is_true(frame:IsShown())
      assert.are.equal("replacement", frame.data)
    end)

    it("does not touch keyboard propagation when B closes it, because that is blocked in combat", function()
      local frame = dialogs.Show("B")
      frame.propagate = "unchanged"
      frame:OnGamePadButtonDown("PAD2")
      assert.are.equal("unchanged", frame.propagate)
    end)
  end)

  it("supports copyable input with explicit focus and Enter/Escape handlers", function()
    dialogs.Dialogs.B.hasEditBox, dialogs.Dialogs.B.editBoxWidth = true, 280
    dialogs.Dialogs.B.OnShow = function(frame)
      frame.EditBox:SetText("https://example.test")
      frame.EditBox:SetFocus()
      frame.EditBox:HighlightText()
    end
    dialogs.Dialogs.B.EditBoxOnEnterPressed = function(editBox) editBox:GetParent():Hide() end
    dialogs.Dialogs.B.EditBoxOnEscapePressed = dialogs.Dialogs.B.EditBoxOnEnterPressed
    local frame = dialogs.Show("B")
    assert.are.equal("https://example.test", frame:GetEditBoxText())
    assert.is_nil(frame:GetName())
    assert.are.equal(frame.EditBox, frame:GetEditBox())
    assert.is_true(frame.EditBox.focused)
    assert.is_true(frame.EditBox.highlighted)
    frame.EditBox:GetScript("OnEnterPressed")(frame.EditBox)
    assert.is_false(frame:IsShown())
    assert.are.equal("", frame:GetEditBoxText())
    dialogs.Show("B")
    frame.EditBox:GetScript("OnEscapePressed")(frame.EditBox)
    assert.is_false(frame:IsShown())
  end)

  it("reports callback failures without leaking their payload and closes the decision", function()
    dialogs.Dialogs.A.OnShow = function() error("private callback payload") end
    assert.is_nil(dialogs.Show("A", "this"))
    assert.is_false(dialogs.IsAnyDialogShown())
    assert.are.same({ "AddonDialog callback failed (details withheld)." }, errors)
  end)

  it("uses modern assets when available and Classic fallback otherwise", function()
    local first = dialogs.Show("A", "fallback")
    assert.are.equal(env.BACKDROP_DIALOG_32_32, first.backdrop)
    env.C_Texture = { GetAtlasInfo = function() return {} end }
    dialogs.Dialogs.B.showAlert = true
    local second = dialogs.Show("B")
    assert.are.equal("UI-DiamondDialogBox-Border", second.Border.atlas)
    assert.is_nil(second.backdrop)
    assert.are.equal(420, second:GetWidth())
    assert.is_true(second.AlertIcon:IsShown())
  end)

  it("preserves shown decisions across parent hiding but honors explicit Hide", function()
    local frame = dialogs.Show("A", "this", nil, 42)
    env.UIParent:Hide()
    assert.are.equal(frame, dialogs.FindVisible("A"))
    assert.are.equal(42, frame.data)
    frame:Hide()
    assert.is_nil(dialogs.FindVisible("A"))
    assert.is_nil(frame.data)
    env.UIParent:Show()
    assert.is_false(frame:IsShown())
  end)

  it("keeps implementations and definitions private while sharing only frame positioning", function()
    local otherPrivate = {}
    local other = fixture.LoadDialog(env, otherPrivate)
    assert.are_not.equal(dialogs, other)
    assert.are_not.equal(dialogs.Dialogs, other.Dialogs)
    other.Dialogs.A = { text = "Other addon", button2 = "Close", whileDead = true }
    local first = dialogs.Show("A", "first")
    local second = other.Show("A")
    harness.stack.driver.OnUpdate(harness.stack.driver, 0)
    assert.are_not.equal(first, second)
    assert.are.equal("Confirm first", first.Text:GetText())
    assert.are.equal("Other addon", second.Text:GetText())
    assert.are.equal(first.points[1][5] - first:GetHeight() - 10, second.points[1][5])
    assert.is_nil(rawget(env, "AddonDialog"))
    assert.is_nil(rawget(env, "AddonDialogMixin"))
    dialogs.Hide("A")
    assert.is_true(second:IsShown())
  end)

  it("relayouts after first-show text measurements settle without rewriting stable geometry", function()
    local frame = dialogs.Show("A", "this")
    local driver = harness.lastCreatedFrame
    local setHeight, writes = frame.SetHeight, 0
    frame.SetHeight = function(self, height) writes = writes + 1; setHeight(self, height) end
    frame.Text.GetStringHeight = function() return 100 end

    driver.OnUpdate(driver, 0.01)

    assert.are.equal(-125, frame.Button1.points[1][5])
    assert.are.equal(16, frame:GetHeight() - (125 + frame.Button1:GetHeight()))
    assert.are.equal(1, writes)
    driver.OnUpdate(driver, 0.1)
    assert.are.equal(1, writes, "Unchanged font measurements must not repeat layout writes")
  end)

  it("adapts button size and frame height when visible font metrics change", function()
    local frame = dialogs.Show("A", "this")
    local driver = harness.lastCreatedFrame
    driver.OnUpdate(driver, 0.01)
    local initialHeight = frame:GetHeight()
    frame.Button1.GetTextWidth = function() return 230 end
    frame.Button1:GetFontString().GetStringHeight = function() return 30 end

    driver.OnUpdate(driver, 0.1)

    assert.are.equal(250, frame.Button1:GetWidth())
    assert.are.equal(250, frame.Button2:GetWidth())
    assert.are.equal(38, frame.Button1:GetHeight())
    assert.is_true(frame:GetHeight() > initialHeight)
    assert.are.equal(16, frame:GetHeight() + frame.Button1.points[1][5] - frame.Button1:GetHeight())
  end)

  it("repositions the shared stack after one addon's private dialog grows", function()
    local first = dialogs.Show("A", "first")
    local driver = harness.lastCreatedFrame
    local other = fixture.LoadDialog(env, {})
    other.Dialogs.B = { text = "Other addon", button2 = "Close", whileDead = true }
    local second = other.Show("B")
    harness.stack.driver.OnUpdate(harness.stack.driver, 0)
    local oldTop = second.points[1][5]
    first.Text.GetStringHeight = function() return 150 end

    driver.OnUpdate(driver, 0.01)
    harness.stack.driver.OnUpdate(harness.stack.driver, 0)

    assert.is_true(second.points[1][5] < oldTop)
    assert.are.equal(first.points[1][5] - first:GetHeight() - 10, second.points[1][5])
  end)

  it("checks layout next frame then every 0.1 seconds and stops when closed", function()
    local frame = dialogs.Show("A", "this")
    local driver = harness.lastCreatedFrame
    local resize, calls = frame.Resize, 0
    frame.Resize = function(self) calls = calls + 1; resize(self) end
    driver.OnUpdate(driver, 0.01)
    assert.are.equal(1, calls)
    driver.OnUpdate(driver, 0.05)
    assert.are.equal(1, calls)
    driver.OnUpdate(driver, 0.05)
    assert.are.equal(2, calls)
    frame:Hide()
    assert.is_false(driver:IsShown())
    harness.stack.driver.OnUpdate(harness.stack.driver, 0)
    assert.is_false(harness.stack.driver:IsShown())
  end)
end)
