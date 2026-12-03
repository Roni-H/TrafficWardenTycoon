--!nonstrict
--[[
    SafeArea - how much screen there is outside a normal ScreenGui. A phone held sideways
    keeps ~60 px free at both ends for the notch and the rounded corners, and a normal
    ScreenGui stays inside that. The phone HUD puts its right-hand buttons out there:
    rightExtra() is how many pixels right of a normal gui's right edge the real screen ends,
    rightGap(gap) where to put something next to that edge without going under the notch
    (notchRight(): it moves to the other side when the phone is turned round).

    Two empty probe ScreenGuis (one with ScreenInsets None) measure it; Changed fires when
    the numbers move (rotation, window size).
]]

local Players = game:GetService("Players")

local SafeArea = {}

local changed = Instance.new("BindableEvent")
SafeArea.Changed = changed.Event

local full, inner = nil, nil

local function probe(name, insets)
    local gui = Instance.new("ScreenGui")
    gui.Name = name
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.ScreenInsets = insets
    gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        changed:Fire()
    end)
    gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
        changed:Fire()
    end)
    return gui
end

local function ensure()
    if not full then
        full = probe("SafeAreaFull", Enum.ScreenInsets.None)
        inner = probe("SafeAreaInner", Enum.ScreenInsets.CoreUISafeInsets)
    end
end

-- Pixels between a normal ScreenGui's right edge and the screen's real right edge.
function SafeArea.rightExtra()
    ensure()
    if full.AbsoluteSize.X <= 0 or inner.AbsoluteSize.X <= 0 then
        return 0
    end
    local fullRight = full.AbsolutePosition.X + full.AbsoluteSize.X
    local innerRight = inner.AbsolutePosition.X + inner.AbsoluteSize.X
    return math.max(math.floor(fullRight - innerRight), 0)
end

-- The same at the left edge.
function SafeArea.leftExtra()
    ensure()
    if full.AbsoluteSize.X <= 0 or inner.AbsoluteSize.X <= 0 then
        return 0
    end
    return math.max(math.floor(inner.AbsolutePosition.X - full.AbsolutePosition.X), 0)
end

-- Is the notch (camera cut-out) at the right edge? Android only keeps room on the notch's
-- side; iPhones keep the same room on both sides, so there the way the phone is turned
-- tells: LandscapeLeft has the top of the phone, with the Dynamic Island, on the right.
function SafeArea.notchRight()
    local left, right = SafeArea.leftExtra(), SafeArea.rightExtra()
    if right <= 0 then
        return false
    elseif right > left + 4 then
        return true
    elseif left > right + 4 then
        return false
    end
    local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
    return playerGui ~= nil and playerGui.CurrentScreenOrientation == Enum.ScreenOrientation.LandscapeLeft
end

-- The notch reaches this far in from the screen's real edge (an iPhone's Dynamic Island in
-- landscape ends ~48 px in); things at that edge stay clear of it.
local NOTCH_CLEAR = 54

-- Where to put something `gap` px from the screen's real right edge, as a gap from a normal
-- ScreenGui's right edge (negative = past that edge, out in the safe area's spare room).
-- When the notch is on the right it stays clear of the notch instead.
function SafeArea.rightGap(gap)
    local extra = SafeArea.rightExtra()
    local fromEdge = if SafeArea.notchRight() then math.max(gap, NOTCH_CLEAR) else gap
    return fromEdge - extra
end

-- turning the phone round moves the notch to the other side
task.defer(function()
    local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
    playerGui:GetPropertyChangedSignal("CurrentScreenOrientation"):Connect(function()
        changed:Fire()
    end)
end)

return SafeArea
