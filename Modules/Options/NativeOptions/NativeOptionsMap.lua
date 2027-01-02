-------------------------
--Import modules.
-------------------------
---@type QuestieOptionsEngine
local QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
---@type QuestieOptionsDefaults
local QuestieOptionsDefaults = QuestieLoader:ImportModule("QuestieOptionsDefaults")
---@type QuestieWaypoints
local QuestieWaypoints = QuestieLoader:ImportModule("QuestieWaypoints")
---@type QuestiePolygon
local QuestiePolygon = QuestieLoader:ImportModule("QuestiePolygon")

QuestieOptionsEngine.tabs.map = { ... }
local optionsDefaults = QuestieOptionsDefaults:Load()

local function _Get(key)
    return function()
        return Questie.db.profile[key]
    end
end

local function _SetAndRefresh(key)
    return function(_, value)
        Questie.db.profile[key] = value
        QuestieWaypoints.Refresh()
    end
end

-- Colors are stored as {r, g, b, a}.
local function _GetColor(key)
    return function()
        return unpack(Questie.db.profile[key])
    end
end

local function _SetColor(key)
    return function(r, g, b, a)
        Questie.db.profile[key] = {r, g, b, a}
        QuestieWaypoints.Refresh()
    end
end

local function _WaypointsEnabled()
    local profile = Questie.db.profile
    return (profile.waypointMapEnabled or profile.waypointMinimapEnabled) and true or false
end

-- The quest area settings only matter with icons on and the Questie blobs style chosen.
local function _BlobSettingsEnabled()
    local profile = Questie.db.profile
    return (profile.enabled and profile.enableQuestiePolygons) and true or false
end

local function _SetBlobGeometry(key)
    return function(_, value, userInput)
        -- The slider sends one final value on release, or when hidden during a drag.
        if userInput or value == Questie.db.profile[key] then return end
        Questie.db.profile[key] = value
        QuestiePolygon.RebuildAreas()
    end
end

function QuestieOptionsEngine.tabs.map:Initialize()
    return {
        title = "Map",
        subtitle = "Map Options",
        order = 1.5,
        icon = 134269,
        items = {
            blobs_header = {
                type = "divider",
                order = 0.1,
                title = "Blobs",
            },
            -- Clicked markers override it per objective.
            showPolygonsOnAcceptToggle = {
                type = "checkbox",
                order = 0.2,
                title = "Show quest areas when accepted",
                tooltip = "When unchecked, quest areas only show while you are near them. Click a map marker to always show or hide its areas.",
                width = "half",
                enabled = _BlobSettingsEnabled,
                get = _Get("showPolygonsOnAccept"),
                set = function(_, value)
                    Questie.db.profile.showPolygonsOnAccept = value
                    QuestiePolygon.RefreshVisibility()
                end,
            },
            -- Read on the next hover.
            polygonAreaTooltipsToggle = {
                type = "checkbox",
                order = 0.3,
                title = "Show quest area tooltips",
                tooltip = "Hovering a quest area on the world map lists its quest and objectives.",
                width = "half",
                enabled = _BlobSettingsEnabled,
                get = _Get("polygonAreaTooltips"),
                set = function(_, value)
                    Questie.db.profile.polygonAreaTooltips = value
                end,
            },
            polygonConcavity = {
                type = "slider",
                order = 0.35,
                title = "Blob concavity",
                tooltip = "Higher values follow spawns more closely. Use 0 for convex blobs without connections. Release to redraw.",
                width = "half",
                min = 0,
                max = 100,
                step = 5,
                enabled = _BlobSettingsEnabled,
                get = _Get("polygonConcavity"),
                set = _SetBlobGeometry("polygonConcavity"),
            },
            polygonConnectionDistance = {
                type = "slider",
                order = 0.36,
                title = "Blob connection distance (yards)",
                tooltip = "Maximum gap between consecutive spawns. Use 0 to keep blobs separate. Release to redraw.",
                width = "half",
                min = 0,
                max = 160,
                step = 5,
                enabled = function() return _BlobSettingsEnabled() and Questie.db.profile.polygonConcavity ~= 0 end,
                get = _Get("polygonConnectionDistance"),
                set = _SetBlobGeometry("polygonConnectionDistance"),
            },
            minimap_header = {
                type = "divider",
                order = 0.8,
                title = "Minimap",
            },
            -- PROTOTYPE: see MinimapCanvas' party dots, which read these every frame. Patrol paths cover
            -- party blips too, so blob settings don't grey them out.
            minimapPartyDotsToggle = {
                type = "checkbox",
                order = 0.81,
                title = "Show party members above minimap drawings",
                tooltip = "Draws each party member's dot on the minimap, in their class color, above quest areas and patrol paths, which can hide Blizzard's own.",
                width = "half",
                get = _Get("minimapPartyDots"),
                set = function(_, value)
                    Questie.db.profile.minimapPartyDots = value
                end,
            },
            minimapPartyDotSize = {
                type = "slider",
                order = 0.82,
                title = "Party dot size",
                tooltip = {"How large party members' dots are drawn: the smallest just covers Blizzard's own dot, the largest is twice its size. (Default: %s)", optionsDefaults.profile.minimapPartyDotSize * 100 .. "%"},
                width = "half",
                min = 1,
                max = 2,
                step = 0.05,
                isPercent = true,
                enabled = function() return Questie.db.profile.minimapPartyDots == true end,
                get = _Get("minimapPartyDotSize"),
                set = function(_, value)
                    Questie.db.profile.minimapPartyDotSize = value
                end,
            },
            waypoint_header = {
                type = "divider",
                order = 1,
                title = "Waypoints",
            },
            waypointMapEnabled = {
                type = "checkbox",
                order = 1.1,
                title = "Enable Map Waypoints",
                tooltip = "Draws the patrol paths of the NPCs Questie shows on the world map.",
                width = "half",
                get = _Get("waypointMapEnabled"),
                set = _SetAndRefresh("waypointMapEnabled"),
            },
            waypointMinimapEnabled = {
                type = "checkbox",
                order = 1.2,
                title = "Enable Minimap Waypoints",
                tooltip = "Draws the patrol paths of the NPCs Questie marks on the minimap, by their icons or their quest areas' markers. Minimap icons must be enabled too.",
                width = "half",
                get = _Get("waypointMinimapEnabled"),
                set = _SetAndRefresh("waypointMinimapEnabled"),
            },
            waypoint_appearance_group = {
                type = "container",
                order = 2,
                title = "Appearance",
                enabled = _WaypointsEnabled,
                items = {
                    waypointWidth = {
                        type = "slider",
                        order = 2.1,
                        title = "Line width",
                        tooltip = {"How wide patrol paths are drawn. (Default: %s)", optionsDefaults.profile.waypointWidth},
                        width = "half",
                        min = 1,
                        max = 10,
                        step = 0.5,
                        get = _Get("waypointWidth"),
                        set = _SetAndRefresh("waypointWidth"),
                        enabled = _WaypointsEnabled,
                    },
                    waypointOpacity = {
                        type = "slider",
                        order = 2.2,
                        title = "Line opacity",
                        tooltip = {"Scales the opacity of every patrol path, on top of the opacity of its color. (Default: %s)", optionsDefaults.profile.waypointOpacity * 100 .. "%"},
                        width = "half",
                        min = 0.1,
                        max = 2,
                        step = 0.05,
                        get = _Get("waypointOpacity"),
                        set = _SetAndRefresh("waypointOpacity"),
                        enabled = _WaypointsEnabled,
                        isPercent = true,
                    },
                    waypointHighlight = {
                        type = "checkbox",
                        order = 2.3,
                        title = "Highlight patrol paths on hover",
                        tooltip = "Hovering an NPC's icon or one of its patrol paths draws all of its paths in the highlight color.",
                        width = "full",
                        get = _Get("waypointHighlight"),
                        set = _SetAndRefresh("waypointHighlight"),
                        enabled = _WaypointsEnabled,
                    },
                    waypointColor = {
                        type = "colorPicker",
                        order = 2.4,
                        title = "Patrol color",
                        tooltip = "Color of patrol paths.",
                        width = "third",
                        hasOpacity = true,
                        get = _GetColor("waypointColor"),
                        set = _SetColor("waypointColor"),
                        enabled = _WaypointsEnabled,
                    },
                    waypointHostileColor = {
                        type = "colorPicker",
                        order = 2.5,
                        title = "Hostile patrol color",
                        tooltip = "Color of the patrol paths of NPCs you fight, such as quest objectives.",
                        width = "third",
                        hasOpacity = true,
                        get = _GetColor("waypointHostileColor"),
                        set = _SetColor("waypointHostileColor"),
                        enabled = _WaypointsEnabled,
                    },
                    waypointHighlightColor = {
                        type = "colorPicker",
                        order = 2.6,
                        title = "Highlight color",
                        tooltip = "Color of an NPC's patrol paths while its icon or one of its paths is hovered.",
                        width = "third",
                        hasOpacity = true,
                        enabled = function()
                            return _WaypointsEnabled() and (Questie.db.profile.waypointHighlight == true)
                        end,
                        get = _GetColor("waypointHighlightColor"),
                        set = _SetColor("waypointHighlightColor"),
                    },
                },
            },
            waypoint_advanced_group = {
                type = "container",
                order = 3,
                title = "Advanced Options",
                enabled = _WaypointsEnabled,
                items = {
                    waypointSmoothing = {
                        type = "slider",
                        order = 3.1,
                        title = "Waypoint smoothing",
                        tooltip = {"Rounds the corners of NPC patrol paths. Higher values round them more; 0 draws sharp corners. (Default: %s)", optionsDefaults.profile.waypointSmoothing},
                        width = "half",
                        min = 0,
                        max = 2,
                        step = 0.05,
                        get = _Get("waypointSmoothing"),
                        set = function(_, value)
                            Questie.db.profile.waypointSmoothing = value
                            QuestieWaypoints.Redraw()
                        end,
                        enabled = _WaypointsEnabled,
                    },
                },
            },
        },
    }
end
