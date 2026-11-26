--!nonstrict
--[[
    PlotLayout - the six company plots of the HQ Park (one per player on a 6-player server).

    Every plot is the same office lot as the original HQ block, moved on the city's
    180-stud block grid. The office code works in the original ("canonical") position
    (HQCatalog.Origin); a plot is just that position plus PlotLayout.offset(index).

    The server gives each player a plot (player attribute "Plot"); party members use the
    owner's plot (player attribute "HQPlot" = the plot whose company they work for).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local HQCatalog = require(script.Parent.HQCatalog)

local PlotLayout = {}

PlotLayout.CanonicalCentre = Vector3.new(1260, 284.3, -1450) -- centre of the original HQ block
PlotLayout.BlockSize = Vector2.new(146, 126)
PlotLayout.Count = 6

-- Block centres, 3 side by side in two rows, in line with the city's last three block
-- columns (x 1260..1620). Row 1 faces the street at z -1850, row 2 the street at z -2010
-- (like the original block, the office's front is on the -Z side).
PlotLayout.Centres = {
    Vector3.new(1260, 284.3, -1770),
    Vector3.new(1440, 284.3, -1770),
    Vector3.new(1620, 284.3, -1770),
    Vector3.new(1260, 284.3, -1930),
    Vector3.new(1440, 284.3, -1930),
    Vector3.new(1620, 284.3, -1930),
}

function PlotLayout.offset(index)
    local centre = PlotLayout.Centres[index]
    if not centre then
        return Vector3.zero
    end
    local d = centre - PlotLayout.CanonicalCentre
    return Vector3.new(d.X, 0, d.Z)
end

-- The office origin (middle of the back wall at floor level) of a plot.
function PlotLayout.origin(index)
    return HQCatalog.Origin + PlotLayout.offset(index)
end

-- Where a player appears: the pavement in front of the office door.
function PlotLayout.spawnCFrame(index)
    local origin = PlotLayout.origin(index)
    local position = origin + Vector3.new(0, 3.2, -108.5)
    return CFrame.lookAt(position, position + Vector3.new(0, 0, 1))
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

function PlotLayout.myOrigin()
    local plot = PlotLayout.myPlot()
    return if plot then PlotLayout.origin(plot) else HQCatalog.Origin
end

function PlotLayout.myOffset()
    local plot = PlotLayout.myPlot()
    return if plot then PlotLayout.offset(plot) else Vector3.zero
end

-- Server helper: a player's plot index (own) or nil.
function PlotLayout.plotOf(player)
    return player:GetAttribute("Plot")
end

-- The plot a player builds in (own, or the party owner's when they are a co-owner).
function PlotLayout.hqPlotOf(player)
    return player:GetAttribute("HQPlot") or player:GetAttribute("Plot")
end

local _ = RunService
return PlotLayout
