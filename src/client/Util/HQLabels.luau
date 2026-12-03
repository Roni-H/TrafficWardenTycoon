--!nonstrict
--[[
    HQLabels - floating labels of the own office (pads, garage slots, uncle's secrets) show
    only while the player stands on their own HQ plot. From the street and from other plots
    they were clutter (and the pad labels are AlwaysOnTop, so they showed through walls).

        HQLabels.add(gui, wanted?)   register a BillboardGui (wanted defaults to true)
        HQLabels.want(gui, wanted)   the owner's own reason to show it (e.g. "only on this slot")

    A gui shows when it is wanted AND the player is on their plot. Owners never set
    gui.Enabled themselves once it is registered.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlotLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlotLayout"))

local CHECK_SECONDS = 0.25

local HQLabels = {}

-- [gui] = bool. Not a weak table: an Instance's Lua handle can be collected while the
-- Instance lives, so entries are dropped on Destroying instead.
local wanted = {}
local inside = false
local running = false

local function apply(gui)
    if gui.Parent then
        gui.Enabled = wanted[gui] == true and inside
    end
end

local function onOwnPlot()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local plot = PlotLayout.myPlot()
    return root ~= nil and plot ~= nil and PlotLayout.plotAt(root.Position) == plot
end

local function loop()
    while true do
        local now = onOwnPlot()
        if now ~= inside then
            inside = now
            for gui in wanted do
                apply(gui)
            end
        end
        task.wait(CHECK_SECONDS)
    end
end

function HQLabels.add(gui, isWanted)
    if not running then
        running = true
        inside = onOwnPlot()
        task.spawn(loop)
    end
    if wanted[gui] == nil then
        gui.Destroying:Once(function()
            wanted[gui] = nil
        end)
    end
    wanted[gui] = if isWanted == nil then true else isWanted
    apply(gui)
end

function HQLabels.want(gui, isWanted)
    if wanted[gui] == nil then
        HQLabels.add(gui, isWanted)
        return
    end
    wanted[gui] = isWanted
    apply(gui)
end

return HQLabels
