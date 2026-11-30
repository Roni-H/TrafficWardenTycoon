--!nonstrict
--[[
    HQRenderer - draws every office of the HQ Park (six plots, Shared/PlotLayout).

      * "mine": the office this player builds in (own plot, or the party owner's plot for a
        co-owner), drawn from ClientState HQ / HQView / Company - instant updates, and the
        one build mode works with (getModel, setRoofVisible).
      * every other occupied plot: drawn from the plot's attributes, which the server
        (PlotService) keeps up to date. Empty plots stay empty lots.

    The drawing itself is HQRendererCore (one instance per office).
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Onboarding = require(Shared:WaitForChild("Onboarding"))
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))

local Client = script.Parent.Parent
local ClientState = require(Client:WaitForChild("Util"):WaitForChild("ClientState"))
local Core = require(script.Parent:WaitForChild("HQRendererCore"))

local HQRenderer = {}

local mine, minePlot = nil, nil
local others = {} -- [plotIndex] = renderer

local function decode(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local ok, value = pcall(HttpService.JSONDecode, HttpService, text)
    return if ok then value else nil
end

local function plotModel(index)
    local map = Workspace:FindFirstChild("Map")
    local park = map and map:FindFirstChild("HQPark")
    return park and park:FindFirstChild("Plot_" .. index)
end

local function mineSource()
    local view = ClientState.get("HQView")
    local company = ClientState.get("Company")
    local name = (view and view.CompanyName ~= "" and view.CompanyName) or (company and company.Name) or ""
    -- a new player's own office is the uncle's run-down one until the first repair
    -- (a party co-owner works in someone else's office: that one is never run-down)
    local tutorial = ClientState.get("Tutorial")
    local rundown = PlotLayout.myPlot() == PlotLayout.ownPlot() and Onboarding.isRundown(tutorial and tutorial.Step)
    return ClientState.get("HQ"), (view and view.Level) or ClientState.get("Level"), { Name = name, Rundown = rundown }, (view and view.Upgrades) or ClientState.get("Upgrades")
end

local function startMine()
    local plot = PlotLayout.myPlot()
    if plot == minePlot and mine then
        return
    end
    if mine then
        mine.destroy()
        mine = nil
    end
    minePlot = plot
    if others[plot] then
        others[plot].destroy()
        others[plot] = nil
    end
    mine = Core.create(PlotLayout.transform(plot), mineSource)
    mine.start("LocalHQ")
    mine.render()
end

local function syncOther(index)
    local model = plotModel(index)
    local occupied = model and model:GetAttribute("Owner") and model:GetAttribute("HQ")
    if index == minePlot or not occupied then
        if others[index] then
            others[index].destroy()
            others[index] = nil
        end
        return
    end
    local renderer = others[index]
    if not renderer then
        renderer = Core.create(PlotLayout.transform(index), function()
            local hq = decode(model:GetAttribute("HQ"))
            return hq, model:GetAttribute("Level") or 1, { Name = model:GetAttribute("CompanyName") or "" }, decode(model:GetAttribute("Upgrades")) or {}
        end)
        renderer.start("HQ_Plot" .. index)
        others[index] = renderer
    end
    renderer.render()
end

function HQRenderer.getModel(id)
    return mine and mine.getModel(id)
end

function HQRenderer.setRoofVisible(visible)
    if mine then
        mine.setRoofVisible(visible)
    end
end

-- Build mode: show the building up to this storey (nil = all of it).
function HQRenderer.setViewFloor(floor)
    if mine then
        mine.setViewFloor(floor)
    end
end

function HQRenderer.floors()
    return if mine then mine.floors() else 1
end

function HQRenderer.start()
    local player = Players.LocalPlayer
    PlotLayout.waitOwnPlot()
    startMine()
    for _, key in { "HQ", "HQView", "Level", "Company", "Upgrades", "Tutorial" } do
        ClientState.observe(key, function()
            if mine then
                mine.render()
            end
        end)
    end
    -- party: a co-owner builds in the owner's office
    player:GetAttributeChangedSignal("HQPlot"):Connect(function()
        startMine()
        for index = 1, PlotLayout.Count do
            syncOther(index)
        end
    end)

    -- the other offices
    task.spawn(function()
        local map = Workspace:WaitForChild("Map")
        local park = map:WaitForChild("HQPark")
        for index = 1, PlotLayout.Count do
            local model = park:WaitForChild("Plot_" .. index, 10)
            if model then
                local pending = false
                model.AttributeChanged:Connect(function()
                    if pending then
                        return
                    end
                    pending = true
                    task.delay(0.2, function()
                        pending = false
                        syncOther(index)
                    end)
                end)
                syncOther(index)
            end
        end
    end)
end

return HQRenderer
