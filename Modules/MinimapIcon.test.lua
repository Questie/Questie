dofile("setupTests.lua")

describe("MinimapIcon", function()
    ---@type MinimapIcon
    local MinimapIcon

    ---@type QuestieJourney
    local QuestieJourney
    ---@type QuestieMenu
    local QuestieMenu
    ---@type QuestieQuest
    local QuestieQuest
    ---@type QuestieOptionsEngine
    local QuestieOptionsEngine
    ---@type QuestieCombatQueue
    local QuestieCombatQueue
    ---@type QuestieStatus
    local QuestieStatus
    ---@type QuestieLib
    local QuestieLib
    ---@type MapIconVisibility
    local MapIconVisibility
    ---@type JourneyHints
    local JourneyHints

    local LibDBIconMock = {
        Hide = spy.new(function() end),
        Show = spy.new(function() end),
        AddButtonToCompartment = spy.new(function() end),
        RemoveButtonFromCompartment = spy.new(function() end),
        Refresh = spy.new(function() end),
    }
    local dataBrokerObject
    local minimapButtonMock
    local minimapOnEnter

    local match = require("luassert.match")
    local _ = match._ -- any match
    local function newMinimapFrame()
        return {GetObjectType = function() return "Button" end}
    end

    before_each(function()
        Questie.started = true
        Questie.db.profile.enabled = true
        Questie.db.profile.minimap = {hide = false, showInCompartment = false}

        LibDBIconMock.Hide:clear()
        LibDBIconMock.Show:clear()
        LibDBIconMock.AddButtonToCompartment:clear()
        LibDBIconMock.RemoveButtonFromCompartment:clear()
        LibDBIconMock.Refresh:clear()

        dataBrokerObject = nil
        minimapOnEnter = spy.new(function() end)
        minimapButtonMock = {
            IsMouseOver = function() return true end,
            GetScript = function(_, scriptName)
                if scriptName == "OnEnter" then
                    return minimapOnEnter
                end
            end,
            icon = {
                ClearAllPoints = function() end,
                SetSize = function() end,
                SetPoint = function() end,
            },
            CreateTexture = function()
                return {
                    SetSize = function() end,
                    SetPoint = function() end,
                    SetTexCoord = function() end,
                    SetAtlas = function() end,
                    SetTexture = function() return true end,
                    Show = function() end,
                    Hide = function() end,
                }
            end,
        }
        LibDBIconMock.Register = spy.new(function() end)
        LibDBIconMock.GetMinimapButton = function() return minimapButtonMock end
        LibDBIconMock.NewDataObject = function(_, _, data)
            dataBrokerObject = data
            return data
        end

        _G.IsControlKeyDown = function() return false end
        _G.IsShiftKeyDown = function() return false end

        QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
        QuestieJourney.IsShown = spy.new(function() end)
        QuestieJourney.ToggleJourneyWindow = spy.new(function() end)

        QuestieLoader:ImportModule("QuestieProfessions")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetAddonVersionString = function() return "test" end

        QuestieMenu = QuestieLoader:ImportModule("QuestieMenu")
        QuestieMenu.Show = spy.new(function() end)
        QuestieMenu.Hide = spy.new(function() end)
        _G.C_Timer = {After = function(_, callback) callback() end}

        QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
        QuestieQuest.SmoothReset = spy.new(function() end)
        QuestieQuest.ToggleNotes = spy.new(function() end)

        MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
        MapIconVisibility.ToggleMinimap = spy.new(function() end)
        MapIconVisibility.IsMinimapShown = function() return true end

        JourneyHints = QuestieLoader:ImportModule("JourneyHints")
        JourneyHints.Register = spy.new(function() end)
        JourneyHints.Acknowledge = spy.new(function() end)
        JourneyHints.Update = spy.new(function() end)

        QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
        QuestieOptionsEngine.IsShown = spy.new(function() end)
        QuestieOptionsEngine.RefreshStates = spy.new(function() end)
        QuestieOptionsEngine.ToggleConfigWindow = spy.new(function() end)

        QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
        QuestieCombatQueue.Queue = function(_, callback) callback() end

        QuestieStatus = QuestieLoader:ImportModule("QuestieStatus")
        QuestieStatus.Severity = {Error = 1, Warning = 2, Info = 3}

        _G.LibStub = function() return LibDBIconMock end
        _G.GameTooltip = {Hide = spy.new(function() end)}
        Questie.Colorize = function(_, value) return value end
        dofile("Localization/l10n.lua")

        dofile("Modules/MinimapIcon.lua")
        MinimapIcon = QuestieLoader:ImportModule("MinimapIcon")
    end)

    describe("status display", function()
        local badge, button, badgeIssue, issues, dataObject, changed
        local shown, selectedIcon, textureCoords
        local originalTextureAPI, originalColorize, originalVersion
        local originalRegister, originalGetButton, originalGetErrorHandler

        before_each(function()
            originalGetErrorHandler = _G.geterrorhandler
            originalTextureAPI = _G.C_Texture
            originalColorize = Questie.Colorize
            originalVersion = QuestieLoader:ImportModule("QuestieLib").GetAddonVersionString
            originalRegister, originalGetButton = LibDBIconMock.Register, LibDBIconMock.GetMinimapButton
            Questie.Colorize = function(_, text) return text end
            QuestieLoader:ImportModule("QuestieLib").GetAddonVersionString = function() return "vTest" end
            _G.C_Texture = {GetAtlasInfo = function(name)
                if name == "common-icon-redx" or name == "custom-atlas" then return {} end
            end}
            shown, selectedIcon, textureCoords = false, nil, nil
            badgeIssue, issues, dataObject, changed = nil, {}, nil, nil
            badge = {
                SetSize = spy.new(function() end),
                SetPoint = spy.new(function() end),
                SetTexCoord = function(_, ...) textureCoords = {...} end,
                SetAtlas = function(_, atlas)
                    selectedIcon = {atlas = atlas}
                    textureCoords = {0.2, 0.4, 0.6, 0.8}
                end,
                SetTexture = function(_, texture)
                    selectedIcon = {texture = texture}
                    return true
                end,
                Show = function() shown = true end,
                Hide = function() shown = false end,
            }
            button = {
                icon = {ClearAllPoints = function() end, SetSize = function() end, SetPoint = function() end},
                CreateTexture = spy.new(function() return badge end),
            }
            LibDBIconMock.Register = function() end
            LibDBIconMock.GetMinimapButton = function() return button end
            _G.LibStub = function(name)
                if name == "LibDBIcon-1.0" then return LibDBIconMock end
                return {NewDataObject = function(_, _, object) dataObject = object; return object end}
            end
            QuestieStatus.GetBadgeIssue = function() return badgeIssue end
            QuestieStatus.GetIssues = function() return issues end
            QuestieStatus.SetOnChange = function(callback)
                changed = callback
                callback()
                return true
            end
        end)

        after_each(function()
            _G.geterrorhandler = originalGetErrorHandler
            _G.C_Texture = originalTextureAPI
            Questie.Colorize = originalColorize
            QuestieLoader:ImportModule("QuestieLib").GetAddonVersionString = originalVersion
            LibDBIconMock.Register, LibDBIconMock.GetMinimapButton = originalRegister, originalGetButton
        end)

        it("adds an overlay and renders a failure recorded before the button existed", function()
            badgeIssue = {severity = QuestieStatus.Severity.Error}

            assert.is_true(MinimapIcon:Init())

            assert.spy(button.CreateTexture).was.called_with(button, nil, "OVERLAY", nil, 1)
            assert.spy(badge.SetSize).was.called_with(badge, 10, 10)
            assert.spy(badge.SetPoint).was.called_with(badge, "TOPRIGHT", button, "TOPRIGHT", -1, -1)
            assert.are_same({atlas = "common-icon-redx"}, selectedIcon)
            assert.is_true(shown)
            assert.are_same("Interface\\Addons\\Questie\\Icons\\questie.png", dataObject.icon)
        end)

        it("uses the warning image and yellow tooltip styling for warnings", function()
            badgeIssue = {severity = QuestieStatus.Severity.Warning, message = "Warning preview"}
            issues = {badgeIssue}

            assert.is_true(MinimapIcon:Init())

            assert.are_same({texture = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"}, selectedIcon)
            assert.is_true(shown)
            local tooltip = {AddLine = spy.new(function() end), AddDoubleLine = function() end}
            dataObject.OnTooltipShow(tooltip)
            assert.spy(tooltip.AddLine).was.called_with(tooltip, "Warning: Warning preview", 1, 0.82, 0, true)
        end)

        it("does not claim the UI is ready when the real observer fails to render its initial badge", function()
            local reportError = spy.new(function() end)
            _G.geterrorhandler = function() return function(message) reportError(message) end end
            _G.C_Texture = nil
            badge.SetTexture = function() return false end
            dofile("Modules/Status/QuestieStatus.lua")
            QuestieStatus = QuestieLoader:ImportModule("QuestieStatus")
            QuestieStatus.Set("startup", {severity = QuestieStatus.Severity.Error, message = "Startup failed"})

            assert.is_false(MinimapIcon:Init())

            assert.is_false(shown)
            assert.are_same("startup", QuestieStatus.GetBadgeIssue().id)
            assert.spy(reportError).was.called(1)
        end)

        it("resets atlas coordinates for a custom texture and hides the badge when cleared", function()
            badgeIssue = {severity = QuestieStatus.Severity.Info, icon = {atlas = "custom-atlas"}}
            MinimapIcon:Init()
            assert.are_same({atlas = "custom-atlas"}, selectedIcon)

            badgeIssue = {severity = QuestieStatus.Severity.Info, icon = {texture = "custom-texture"}}
            changed()
            assert.are_same({texture = "custom-texture"}, selectedIcon)
            assert.are_same({0, 1, 0, 1}, textureCoords)

            badgeIssue = nil
            changed()
            assert.is_false(shown)
        end)

        it("keeps the error visible when neither a custom atlas nor the modern default atlas is available", function()
            _G.C_Texture = nil
            badgeIssue = {severity = QuestieStatus.Severity.Error, icon = {atlas = "missing-atlas"}}

            assert.is_true(MinimapIcon:Init())

            assert.are_same({texture = "Interface\\RaidFrame\\ReadyCheck-NotReady"}, selectedIcon)
            assert.is_true(shown)
        end)

        it("falls back to the severity icon when a custom texture fails to load", function()
            _G.C_Texture = nil
            badgeIssue = {severity = QuestieStatus.Severity.Error, icon = {texture = "missing-texture"}}
            badge.SetTexture = function(_, texture)
                selectedIcon = {texture = texture}
                return texture ~= "missing-texture"
            end

            assert.is_true(MinimapIcon:Init())

            assert.are_same({texture = "Interface\\RaidFrame\\ReadyCheck-NotReady"}, selectedIcon)
            assert.is_true(shown)
        end)

        it("does not claim the status UI is installed when the minimap button is missing", function()
            button = nil

            assert.is_false(MinimapIcon:Init())
            assert.is_nil(changed)
        end)

        it("localizes every notice on hover and omits unusable controls before startup completes", function()
            Questie.started = false
            issues = {
                {
                    severity = QuestieStatus.Severity.Error, message = "Cannot load %s.", args = {"QuestieDB"}, action = "Try again.",
                    details = {{message = "Loaded %s (%d)", args = {"QuestieDB", 42}}, {message = "Source mode"}},
                },
                {severity = QuestieStatus.Severity.Info, message = "Source mode"},
            }
            MinimapIcon:Init()
            local l10n = QuestieLoader:ImportModule("l10n")
            l10n.translations["Error"] = {deDE = "Fehler"}
            l10n.translations["Cannot load %s."] = {deDE = "%s konnte nicht geladen werden."}
            l10n.translations["Try again."] = {deDE = "Erneut versuchen."}
            l10n.translations["Loaded %s (%d)"] = {deDE = "%s geladen (%d)"}
            l10n.translations["Source mode"] = {deDE = "Quellmodus"}
            l10n:SetUILocale("deDE")
            local lines = {}
            local tooltip = {
                AddLine = spy.new(function(_, text) lines[#lines + 1] = text end),
                AddDoubleLine = spy.new(function() end),
            }

            dataObject.OnTooltipShow(tooltip)

            assert.are_same({" ", "Fehler: QuestieDB konnte nicht geladen werden.",
                "  QuestieDB geladen (42)", "  Quellmodus", "Erneut versuchen.",
                " ", "Information: Quellmodus"}, lines)
            assert.spy(tooltip.AddLine).was.called_with(tooltip, lines[2], 1, 0.2, 0.2, true)
            assert.spy(tooltip.AddLine).was.called_with(tooltip, lines[3], 0.8, 0.8, 0.8, true)
            assert.spy(tooltip.AddLine).was.called_with(tooltip, lines[4], 0.8, 0.8, 0.8, true)
            assert.spy(tooltip.AddLine).was.called_with(tooltip, lines[5], 1, 1, 1, true)
            assert.spy(tooltip.AddDoubleLine).was.called(1)
        end)

        it("retains the normal controls after startup", function()
            MinimapIcon:Init()
            local tooltip = {AddLine = function() end, AddDoubleLine = spy.new(function() end)}

            dataObject.OnTooltipShow(tooltip)

            assert.spy(tooltip.AddDoubleLine).was.called_with(tooltip, "Left Click", "Toggle My Journey")
        end)
    end)

    it("should not do anything when Questie is not started yet", function()
        Questie.started = false
        local button = "LeftButton"

        MinimapIcon.private.OnClick(newMinimapFrame(), button)

        assert.spy(QuestieJourney.ToggleJourneyWindow).was.not_called()
        assert.spy(QuestieMenu.Show).was.not_called()
        assert.spy(QuestieQuest.SmoothReset).was.not_called()
        assert.spy(QuestieQuest.ToggleNotes).was.not_called()
        assert.spy(QuestieOptionsEngine.IsShown).was.not_called()
        assert.spy(QuestieOptionsEngine.ToggleConfigWindow).was.not_called()
    end)

    it("should open My Journey on left click", function()
        local button = "LeftButton"

        MinimapIcon.private.OnClick(newMinimapFrame(), button)

        assert.spy(QuestieJourney.ToggleJourneyWindow).was.called()
    end)

    it("should acknowledge the Journey hint on a plain left click", function()
        MinimapIcon.private.OnClick(newMinimapFrame(), "LeftButton")

        assert.spy(JourneyHints.Acknowledge).was.called_with("minimap")
    end)

    it("should not acknowledge the Journey hint on a left click with Shift key down", function()
        _G.IsShiftKeyDown = function() return true end

        MinimapIcon.private.OnClick(newMinimapFrame(), "LeftButton")

        assert.spy(JourneyHints.Acknowledge).was.not_called()
    end)

    describe("Journey hint", function()
        it("should only point at the button once Questie started", function()
            MinimapIcon:Init()
            local getAnchor = JourneyHints.Register.calls[1].vals[2]

            Questie.started = false
            assert.is_falsy(getAnchor())

            Questie.started = true
            assert.are.equal(minimapButtonMock, getAnchor())
        end)

        it("should show the hint when the minimap icon is shown", function()
            MinimapIcon:Init()

            MinimapIcon.ShowJourneyHint()

            assert.spy(JourneyHints.Update).was.called(1)
            assert.spy(JourneyHints.Acknowledge).was.not_called()
        end)

        it("should skip the hint when the minimap icon is hidden", function()
            Questie.db.profile.minimap.hide = true
            MinimapIcon:Init()

            MinimapIcon.ShowJourneyHint()

            assert.spy(JourneyHints.Acknowledge).was.called_with("minimap")
            assert.spy(JourneyHints.Update).was.not_called()
        end)
    end)

    it("should close the settings on left click only when My Journey opened, which it doesn't in combat", function()
        QuestieOptionsEngine.IsShown = function() return true end

        QuestieJourney.ToggleJourneyWindow = function() return false end
        MinimapIcon.private.OnClick(newMinimapFrame(), "LeftButton")
        assert.spy(QuestieOptionsEngine.ToggleConfigWindow).was.not_called()

        QuestieJourney.ToggleJourneyWindow = function() return true end
        MinimapIcon.private.OnClick(newMinimapFrame(), "LeftButton")
        assert.spy(QuestieOptionsEngine.ToggleConfigWindow).was.called(1)
    end)

    it("should open Questie on left click with Shift key down", function()
        local button = "LeftButton"
        _G.IsShiftKeyDown = function() return true end

        MinimapIcon.private.OnClick(newMinimapFrame(), button)

        assert.spy(QuestieOptionsEngine.ToggleConfigWindow).was.called()
    end)

    it("should open Questie on left click with Shift key down after combat", function()
        local button = "LeftButton"
        _G.IsShiftKeyDown = function() return true end
        _G.InCombatLockdown = function() return true end

        MinimapIcon.private.OnClick(newMinimapFrame(), button)

        assert.spy(QuestieOptionsEngine.ToggleConfigWindow).was.called()
    end)

    it("should reset Questie on left click with CTRL key down", function()
        local button = "LeftButton"
        _G.IsControlKeyDown = function() return true end

        MinimapIcon.private.OnClick(newMinimapFrame(), button)

        assert.spy(QuestieQuest.SmoothReset).was.called()
    end)

    it("should toggle notes on left click with CTRL and Shift key down", function()
        local button = "LeftButton"
        _G.IsControlKeyDown = function() return true end
        _G.IsShiftKeyDown = function() return true end

        MinimapIcon.private.OnClick(newMinimapFrame(), button)

        assert.is_false(Questie.db.profile.enabled)
        assert.spy(QuestieQuest.ToggleNotes).was.called_with(_, false)
        assert.spy(QuestieOptionsEngine.RefreshStates).was.called()
    end)

    it("should open drop down menu on right click", function()
        QuestieMenu.IsOpen = function() return false end
        local button = "RightButton"
        local clickedFrame = minimapButtonMock

        MinimapIcon.private.OnClick(clickedFrame, button)

        assert.spy(QuestieMenu.Show).was.called_with(_, clickedFrame)
        assert.spy(QuestieMenu.Hide).was.not_called()
    end)

    it("should open the context menu from the addon compartment on right click", function()
        QuestieMenu.IsOpen = function() return false end
        local button = "RightButton"
        local compartmentMenu = {}
        _G.Menu = {GetManager = function() return {GetOpenMenu = function() return compartmentMenu end} end}
        local shownAnchor = "unexpected anchor"
        local deferredOpen
        _G.C_Timer.After = function(_, callback)
            deferredOpen = callback
        end
        QuestieMenu.Show = spy.new(function(_, anchor)
            shownAnchor = anchor
        end)

        MinimapIcon.private.OnClick(compartmentMenu, button)

        assert.spy(QuestieMenu.Show).was.not_called()
        assert.is_function(deferredOpen)
        deferredOpen()
        assert.spy(QuestieMenu.Show).was.called()
        assert.is_nil(shownAnchor)
        assert.spy(QuestieMenu.Hide).was.not_called()
        _G.Menu = nil
    end)

    it("should open the settings from the addon compartment on left click", function()
        local compartmentMenu = {}
        _G.Menu = {GetManager = function() return {GetOpenMenu = function() return compartmentMenu end} end}
        QuestieMenu.Show = spy.new(function() end)

        MinimapIcon.private.OnClick(compartmentMenu, "LeftButton")

        assert.spy(QuestieOptionsEngine.ToggleConfigWindow).was.called()
        assert.spy(QuestieMenu.Show).was.not_called()
        _G.Menu = nil
    end)

    describe("when another LibDataBroker display passes its own frame", function()
        local otherDisplayFrame

        before_each(function()
            otherDisplayFrame = newMinimapFrame()
            LibDBIconMock.GetMinimapButton = function() return newMinimapFrame() end
            _G.Menu = {GetManager = function() return {GetOpenMenu = function() return nil end} end}
        end)

        after_each(function()
            LibDBIconMock.GetMinimapButton = nil
            _G.Menu = nil
        end)

        it("should toggle the journey on left click", function()
            MinimapIcon.private.OnClick(otherDisplayFrame, "LeftButton")

            assert.spy(QuestieJourney.ToggleJourneyWindow).was.called()
            assert.spy(QuestieMenu.Show).was.not_called()
        end)

        it("should open the menu at the cursor on right click", function()
            QuestieMenu.IsOpen = function() return false end

            MinimapIcon.private.OnClick(otherDisplayFrame, "RightButton")

            assert.spy(QuestieMenu.Show).was.called_with(_, nil)
        end)

        it("should hide the menu on right click when it is already shown", function()
            QuestieMenu.IsOpen = function() return true end

            MinimapIcon.private.OnClick(otherDisplayFrame, "RightButton")

            assert.spy(QuestieMenu.Hide).was.called()
            assert.spy(QuestieMenu.Show).was.not_called()
        end)
    end)

    it("should hide drop down menu on right click when it is already shown", function()
        QuestieMenu.IsOpen = function() return true end
        local button = "RightButton"

        MinimapIcon.private.OnClick(newMinimapFrame(), button)

        assert.spy(QuestieMenu.Hide).was.called()
        assert.spy(QuestieMenu.Show).was.not_called()
    end)

    it("should toggle the minimap icons on right click with CTRL key down", function()
        _G.IsControlKeyDown = function() return true end

        MinimapIcon.private.OnClick(newMinimapFrame(), "RightButton")

        assert.spy(MapIconVisibility.ToggleMinimap).was.called()
        assert.spy(QuestieOptionsEngine.RefreshStates).was.called()
        assert.is_false(Questie.db.profile.minimap.hide)
        assert.spy(LibDBIconMock.Hide).was.not_called()
    end)

    it("should refresh the tooltip after toggling minimap notes", function()
        MinimapIcon:Init()
        _G.IsControlKeyDown = function() return true end

        MinimapIcon.private:OnClick("RightButton")

        assert.spy(GameTooltip.Hide).was.called()
        assert.spy(minimapOnEnter).was.called_with(minimapButtonMock)
    end)

    it("should describe the effective minimap icon action in its tooltip", function()
        MinimapIcon:Init()
        local actions
        local tooltip = {
            AddLine = function() end,
            AddDoubleLine = function(_, left, right)
                actions[left] = right
            end,
        }

        actions = {}
        dataBrokerObject.OnTooltipShow(tooltip)
        assert.are_equal("Hide Minimap Icons", actions["Ctrl + Right Click"])

        MapIconVisibility.IsMinimapShown = function() return false end
        actions = {}
        dataBrokerObject.OnTooltipShow(tooltip)
        assert.are_equal("Show Minimap Icons", actions["Ctrl + Right Click"])
    end)

    it("should add the button to the compartment when toggled on", function()
        MinimapIcon.ToggleCompartment(true)

        assert.is_true(Questie.db.profile.minimap.showInCompartment)
        assert.spy(LibDBIconMock.AddButtonToCompartment).was.called_with(_, "Questie")
        assert.spy(LibDBIconMock.RemoveButtonFromCompartment).was.not_called()
    end)

    it("should remove the button from the compartment when toggled off", function()
        MinimapIcon.ToggleCompartment(false)

        assert.is_false(Questie.db.profile.minimap.showInCompartment)
        assert.spy(LibDBIconMock.RemoveButtonFromCompartment).was.called_with(_, "Questie")
        assert.spy(LibDBIconMock.AddButtonToCompartment).was.not_called()
    end)

    it("should keep the compartment setting off when the library clears it on removal", function()
        Questie.db.profile.minimap.showInCompartment = true
        LibDBIconMock.RemoveButtonFromCompartment = spy.new(function()
            Questie.db.profile.minimap.showInCompartment = nil
        end)

        MinimapIcon.ToggleCompartment(false)

        assert.is_false(Questie.db.profile.minimap.showInCompartment)
    end)

    it("should refresh LibDBIcon with the active profile and keep the compartment setting off", function()
        local profileMinimap = {hide = false, showInCompartment = false}
        Questie.db.profile.minimap = profileMinimap
        LibDBIconMock.RemoveButtonFromCompartment = spy.new(function()
            profileMinimap.showInCompartment = nil
        end)

        MinimapIcon.RefreshProfile()

        assert.spy(LibDBIconMock.Refresh).was.called_with(_, "Questie", profileMinimap)
        assert.spy(LibDBIconMock.RemoveButtonFromCompartment).was.called_with(_, "Questie")
        assert.is_false(profileMinimap.showInCompartment)
    end)

    it("should add the button to the compartment when the active profile enables it", function()
        Questie.db.profile.minimap.showInCompartment = true

        MinimapIcon.RefreshProfile()

        assert.spy(LibDBIconMock.AddButtonToCompartment).was.called_with(_, "Questie")
        assert.is_true(Questie.db.profile.minimap.showInCompartment)
    end)
end)
