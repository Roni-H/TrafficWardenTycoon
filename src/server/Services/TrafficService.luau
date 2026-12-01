--!nonstrict
--[[
    TrafficService - gives the clients what they need to bring the city to life: the car
    bodies of ServerStorage.CityKit (the same ones the parked cars use), copied once into
    ReplicatedStorage.TrafficKit. The traffic, the pedestrians and the cars driving into
    their bay are all drawn on each client (Client/Traffic/*), so they cost the server
    nothing and no network traffic.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local TrafficService = {}

function TrafficService.start()
    if ReplicatedStorage:FindFirstChild("TrafficKit") then
        return
    end
    local folder = Instance.new("Folder")
    folder.Name = "TrafficKit"
    local kit = ServerStorage:FindFirstChild("CityKit")
    for name in Config.Violations.ModelColors do
        local source = kit and kit:FindFirstChild(name)
        if source and source:IsA("BasePart") then
            local body = source:Clone()
            body.Anchored = true
            body.CanCollide = false
            body.CanTouch = false
            body.CanQuery = false
            -- the client turns Var_* bodies around (front at +Z), like ViolationService
            body:SetAttribute("FacesPlusZ", string.match(name, "^Var_") ~= nil or source:GetAttribute("FacesPlusZ") == true)
            body.Parent = folder
        end
    end
    folder.Parent = ReplicatedStorage
end

return TrafficService
