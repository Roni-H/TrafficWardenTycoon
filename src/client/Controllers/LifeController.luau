--!nonstrict
--[[
    LifeController - life in the city, all drawn on this client only (Client/Traffic):
      TrafficCars   cars driving the streets (towards a running event's hotspot too)
      Arrivals      new parked cars driving into their bay before they can be ticketed
    Pedestrians are the map's own Studio script (Workspace.Map.Systems.ClientSystems.
    PedestriansClient, copy in reference/). Its old TrafficClient there is switched off:
    TrafficCars replaces it. Each loop has its own MicroProfiler label (Util/FrameBudget).
    The numbers are in Config.Life (the easy ones in Shared/GameSettings).
]]

local RunService = game:GetService("RunService")

local Client = script.Parent.Parent
local Traffic = Client:WaitForChild("Traffic")
local Arrivals = require(Traffic:WaitForChild("Arrivals"))
local TrafficCars = require(Traffic:WaitForChild("TrafficCars"))
local FrameBudget = require(Client:WaitForChild("Util"):WaitForChild("FrameBudget"))

local LifeController = {}

function LifeController.start()
    task.spawn(Arrivals.start)
    task.spawn(function()
        TrafficCars.start()
        RunService.Heartbeat:Connect(FrameBudget.wrap("Traffic", TrafficCars.step))
    end)
    RunService.Heartbeat:Connect(FrameBudget.wrap("Arrivals", Arrivals.step))
end

return LifeController
