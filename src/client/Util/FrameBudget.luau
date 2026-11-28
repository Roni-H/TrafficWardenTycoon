--!nonstrict
--[[
    FrameBudget - names the per-frame loops for the MicroProfiler and can measure them.

    Every controller runs inside the one Client.Main script, so the MicroProfiler (Ctrl+F6)
    would show them as a single block. Wrapping a per-frame callback gives it its own label:

        RunService.Heartbeat:Connect(FrameBudget.wrap("Minimap", function(dt) ... end))

    Live game: open the MicroProfiler (Ctrl+F6, or Settings > MicroProfiler on a phone) and
    look for these labels.
    Studio: during Play, switch the command bar to the Client and run
        game.Players.LocalPlayer:SetAttribute("FrameBudget", true)
    Every 2 s the average milliseconds per frame of each label are written to the player's
    attributes FB_<label> (and FB_Total); set it back to false to stop.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FrameBudget = {}

local player = Players.LocalPlayer
local measuring = false
local totals = {} -- [label] = seconds this window
local frames = 0
local windowStart = os.clock()

local function flush()
    local seconds = 0
    for label, used in totals do
        -- attribute names allow letters, digits and _ only
        pcall(player.SetAttribute, player, "FB_" .. string.gsub(label, "[^%w_]", "_"), math.floor(used / math.max(frames, 1) * 1e5 + 0.5) / 100)
        seconds += used
    end
    player:SetAttribute("FB_Total", math.floor(seconds / math.max(frames, 1) * 1e5 + 0.5) / 100)
    player:SetAttribute("FB_Frames", frames)
    table.clear(totals)
    frames = 0
    windowStart = os.clock()
end

if player then
    player:GetAttributeChangedSignal("FrameBudget"):Connect(function()
        measuring = player:GetAttribute("FrameBudget") == true
        table.clear(totals)
        frames = 0
        windowStart = os.clock()
    end)
    RunService.Heartbeat:Connect(function()
        if measuring then
            frames += 1
            if os.clock() - windowStart >= 2 then
                flush()
            end
        end
    end)
end

function FrameBudget.wrap(label, fn)
    return function(...)
        debug.profilebegin(label)
        local started = if measuring then os.clock() else nil
        local ok, err = pcall(fn, ...)
        if started then
            totals[label] = (totals[label] or 0) + os.clock() - started
        end
        debug.profileend()
        if not ok then
            error(err, 0)
        end
    end
end

return FrameBudget
