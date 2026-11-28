--!nonstrict
--[[
    PlotLayout - the six company plots of the HQ Park (one per player on a 6-player server).

    Every plot is the same office lot as the original HQ block, moved on the city's
    180-stud block grid. The office code works in the original ("canonical") position
    (HQCatalog.Origin, front door towards -Z); PlotLayout.transform(index) carries that onto
    a plot: a move, and for the second row also half a turn, so the two rows face each other
    across the middle street (z -1850).

        PlotLayout.toWorld(index, cframeOrPoint)   canonical -> on the plot
        PlotLayout.point(index, fromOrigin)        HQCatalog.Origin + fromOrigin, on the plot
        PlotLayout.my...                           the same for this client's office

    The server gives each player a plot (player attribute "Plot"); party members use the
    owner's plot (player attribute "HQPlot" = the plot whose company they work for).
]]

local Players = game:GetService("Players")

local HQCatalog = require(script.Parent.HQCatalog)

local PlotLayout = {}

PlotLayout.CanonicalCentre = Vector3.new(1260, 284.3, -1450) -- centre of the original HQ block
PlotLayout.BlockSize = Vector2.new(146, 126)
-- Raising this (and the server's max players) also raises DataStore writes: per player about
-- 1/min autosave (Config.Data.AutosaveSeconds) + 0.5/min leaderboard (LeaderboardService
-- WRITE_SECONDS) + one save on leave. Roblox's write budget grows per player too (check the
-- current limits in the DataStore docs), so this scales, but recheck the numbers whenever
-- either interval is shortened or a new per-player write is added.
-- It also raises the parked-car count: Config.Violations.MaxCount caps it (sized for 6).
PlotLayout.Count = 6

-- Block centres, 3 side by side in two rows, in line with the city's last three block
-- columns (x 1260..1620). Both rows face the street between them (z -1850): row 1 like
-- the original block (front on -Z), row 2 turned half a turn (front on +Z).
PlotLayout.Centres = {
    Vector3.new(1260, 284.3, -1770),
    Vector3.new(1440, 284.3, -1770),
    Vector3.new(1620, 284.3, -1770),
    Vector3.new(1260, 284.3, -1930),
    Vector3.new(1440, 284.3, -1930),
    Vector3.new(1620, 284.3, -1930),
}
PlotLayout.Yaw = { 0, 0, 0, math.pi, math.pi, math.pi }

local CANONICAL_INVERSE = CFrame.new(PlotLayout.CanonicalCentre):Inverse()

-- Canonical world space -> the plot's world space.
function PlotLayout.transform(index): CFrame
    local centre = PlotLayout.Centres[index]
    if not centre then
        return CFrame.identity
    end
    return CFrame.new(centre) * CFrame.Angles(0, PlotLayout.Yaw[index] or 0, 0) * CANONICAL_INVERSE
end

-- A canonical CFrame or point (Vector3) on the plot.
function PlotLayout.toWorld(index, value)
    return PlotLayout.transform(index) * value
end

-- HQCatalog.Origin + fromOrigin (canonical directions), on the plot.
function PlotLayout.point(index, fromOrigin)
    return PlotLayout.toWorld(index, HQCatalog.Origin + (fromOrigin or Vector3.zero))
end

-- The office origin (middle of the back wall at floor level) of a plot.
function PlotLayout.origin(index)
    return PlotLayout.point(index)
end

-- Where a player appears: the pavement in front of the office door, facing the door.
function PlotLayout.spawnCFrame(index)
    local position = HQCatalog.Origin + Vector3.new(0, 3.2, -108.5)
    return PlotLayout.toWorld(index, CFrame.lookAt(position, position + Vector3.new(0, 0, 1)))
end

-- Which plot a world position is on (nil when outside every plot).
function PlotLayout.plotAt(position)
    for index, centre in PlotLayout.Centres do
        local dx, dz = math.abs(position.X - centre.X), math.abs(position.Z - centre.Z)
        if dx <= PlotLayout.BlockSize.X / 2 + 4 and dz <= PlotLayout.BlockSize.Y / 2 + 4 then
            return index
        end
    end
    return nil
end

-- Client helpers ---------------------------------------------------------------------------

-- The plot whose office this client builds in / sees as "mine" (own plot, or the party
-- owner's plot while working in someone's company).
function PlotLayout.myPlot()
    local player = Players.LocalPlayer
    if not player then
        return nil
    end
    return player:GetAttribute("HQPlot") or player:GetAttribute("Plot")
end

function PlotLayout.ownPlot()
    local player = Players.LocalPlayer
    return player and player:GetAttribute("Plot")
end

function PlotLayout.waitOwnPlot(timeout)
    local player = Players.LocalPlayer
    local started = os.clock()
    while not player:GetAttribute("Plot") and os.clock() - started < (timeout or 20) do
        task.wait(0.1)
    end
    return player:GetAttribute("Plot")
end

-- Without a plot (yet) these stay in the canonical place.
function PlotLayout.myTransform(): CFrame
    local plot = PlotLayout.myPlot()
    return if plot then PlotLayout.transform(plot) else CFrame.identity
end

function PlotLayout.myToWorld(value)
    return PlotLayout.myTransform() * value
end

function PlotLayout.myPoint(fromOrigin)
    return PlotLayout.myToWorld(HQCatalog.Origin + (fromOrigin or Vector3.zero))
end

function PlotLayout.myOrigin()
    return PlotLayout.myPoint()
end

-- Server helper: a player's plot index (own) or nil.
function PlotLayout.plotOf(player)
    return player:GetAttribute("Plot")
end

-- The plot a player builds in (own, or the party owner's when they are a co-owner).
function PlotLayout.hqPlotOf(player)
    return player:GetAttribute("HQPlot") or player:GetAttribute("Plot")
end

return PlotLayout
