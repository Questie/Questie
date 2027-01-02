---Which part of a quest chain is in the window, and how large it is. Works like an online map: zooming keeps what is under the mouse
---where it is. It only calculates: JourneyChainView moves the chain there. Prototype, see docs/journey-chain-design.md.
---@class JourneyChainCamera
---@field zoom number 1 is the full size
---@field x number Where the top left of the chain is in the window, to the right
---@field y number Downwards
local JourneyChainCamera = QuestieLoader:CreateModule("JourneyChainCamera")

local max, min, log, exp = math.max, math.min, math.log, math.exp

local ZOOM_SECONDS = 0.2
-- How much one step of the mouse wheel changes the size
local WHEEL_FACTOR = 1.25

JourneyChainCamera.zoom, JourneyChainCamera.x, JourneyChainCamera.y = 1, 0, 0

local viewWidth, viewHeight, chainWidth, chainHeight = 1, 1, 1, 1
-- Empty space around the cards of the chain
local padding = 0

---A zoom on its way: a point of the chain goes from one place in the window to another.
---@type {seconds: number, from: number, to: number, chainX: number, chainY: number, fromX: number, fromY: number, toX: number, toY: number}?
local move

---@param offset number
---@param size number
---@param viewSize number
---@param space number
---@return number offset The player can move the outermost cards to the middle of the window, but not past it
local function _Limit(offset, size, viewSize, space)
    return max(viewSize / 2 - size + space, min(viewSize / 2 - space, offset))
end

---Where the chain is without the player moving it: in the middle if it fits, or else without empty space at the sides.
---@param offset number
---@param size number
---@param viewSize number
---@return number offset
local function _GetRestingPlace(offset, size, viewSize)
    if size <= viewSize then return (viewSize - size) / 2 end
    return max(viewSize - size, min(0, offset))
end

local function _LimitBoth(x, y, zoom)
    return _Limit(x, chainWidth * zoom, viewWidth, padding * zoom), _Limit(y, chainHeight * zoom, viewHeight, padding * zoom)
end

---@param x number
---@param y number
function JourneyChainCamera.MoveTo(x, y)
    JourneyChainCamera.x, JourneyChainCamera.y = _LimitBoth(x, y, JourneyChainCamera.zoom)
end

---@param width number Of the window
---@param height number
function JourneyChainCamera.SetView(width, height)
    viewWidth, viewHeight = width, height
end

---@param width number Of the chain in its full size
---@param height number
---@param space number How much of that is empty on each side
function JourneyChainCamera.SetChain(width, height, space)
    chainWidth, chainHeight, padding = width, height, space
end

---@return number zoom Where the whole chain is in the window
function JourneyChainCamera.GetSmallestZoom()
    return min(1, viewWidth / chainWidth, viewHeight / chainHeight)
end

---Starts over with a new chain.
function JourneyChainCamera.Reset()
    JourneyChainCamera.zoom, move = 1, nil
end

---@param zoom number
---@param chainX number
---@param chainY number
---@return number x Where the chain is when that point of it is in the middle of the window, as far as possible
---@return number y
local function _GetRestingPlaceAt(zoom, chainX, chainY)
    return _GetRestingPlace(viewWidth / 2 - chainX * zoom, chainWidth * zoom, viewWidth),
        _GetRestingPlace(viewHeight / 2 - chainY * zoom, chainHeight * zoom, viewHeight)
end

---Shows a point of the chain, in the middle of the window if the chain doesn't fit.
---@param chainX number
---@param chainY number
function JourneyChainCamera.CenterOn(chainX, chainY)
    JourneyChainCamera.x, JourneyChainCamera.y = _GetRestingPlaceAt(JourneyChainCamera.zoom, chainX, chainY)
end

---@param zoom number
---@param chainX number A point of the chain that goes straight to its new place
---@param chainY number
---@param x number Where the top left of the chain ends up in the window
---@param y number
local function _Start(zoom, chainX, chainY, x, y)
    local current = JourneyChainCamera.zoom
    move = {
        seconds = 0, from = current, to = zoom, chainX = chainX, chainY = chainY,
        fromX = JourneyChainCamera.x + chainX * current, fromY = JourneyChainCamera.y + chainY * current,
        toX = x + chainX * zoom, toY = y + chainY * zoom,
    }
end

---@param steps number Of the mouse wheel, above 0 to zoom in
---@param viewX number Where the mouse is in the window
---@param viewY number
function JourneyChainCamera.ZoomBy(steps, viewX, viewY)
    local zoom = (move and move.to or JourneyChainCamera.zoom) * WHEEL_FACTOR ^ steps
    local smallest, current = JourneyChainCamera.GetSmallestZoom(), JourneyChainCamera.zoom
    zoom = max(smallest, min(1, zoom))
    if zoom / WHEEL_FACTOR ^ 0.3 < smallest then zoom = smallest end -- Not one more tiny step
    local chainX, chainY = (viewX - JourneyChainCamera.x) / current, (viewY - JourneyChainCamera.y) / current
    if zoom == smallest then
        _Start(zoom, chainX, chainY, _GetRestingPlaceAt(zoom, chainX, chainY))
    else
        _Start(zoom, chainX, chainY, _LimitBoth(viewX - chainX * zoom, viewY - chainY * zoom, zoom))
    end
end

---Shows the whole chain.
function JourneyChainCamera.ZoomToFit()
    local zoom = JourneyChainCamera.GetSmallestZoom()
    _Start(zoom, chainWidth / 2, chainHeight / 2, _GetRestingPlaceAt(zoom, chainWidth / 2, chainHeight / 2))
end

---Shows a point of the chain in full size, like CenterOn.
---@param chainX number
---@param chainY number
function JourneyChainCamera.ZoomTo(chainX, chainY)
    _Start(1, chainX, chainY, _GetRestingPlaceAt(1, chainX, chainY))
end

---Shows the whole chain right away, without zooming there.
---@param minimum number
---@return boolean isShown False if it would have to be smaller than the minimum
function JourneyChainCamera.Fit(minimum)
    local zoom = JourneyChainCamera.GetSmallestZoom()
    if zoom < minimum then return false end
    JourneyChainCamera.zoom, move = zoom, nil
    JourneyChainCamera.CenterOn(chainWidth / 2, chainHeight / 2)
    return true
end

---@return boolean isFitting Whether the whole chain is in the window, or will be
function JourneyChainCamera.IsFitting()
    return (move and move.to or JourneyChainCamera.zoom) <= JourneyChainCamera.GetSmallestZoom() + 0.001
end

---@param seconds number
---@return boolean isMoving Whether the chain moved
function JourneyChainCamera.Update(seconds)
    if not move then return false end
    move.seconds = move.seconds + seconds
    local part = 1 - (1 - min(1, move.seconds / ZOOM_SECONDS)) ^ 3 -- Fast at first, and then slower
    local zoom = part == 1 and move.to or exp(log(move.from) + (log(move.to) - log(move.from)) * part)
    JourneyChainCamera.zoom = zoom
    JourneyChainCamera.x = move.fromX + (move.toX - move.fromX) * part - move.chainX * zoom
    JourneyChainCamera.y = move.fromY + (move.toY - move.fromY) * part - move.chainY * zoom
    if part == 1 then move = nil end
    return true
end

---Ends a zoom right away, like when the player takes hold of the chain.
function JourneyChainCamera.Stop()
    move = nil
end

return JourneyChainCamera
