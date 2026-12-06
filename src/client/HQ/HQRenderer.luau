--!nonstrict
--[[
    HQRenderer - draws every office of the HQ Park (six plots, Shared/PlotLayout).

      * "mine": the office this player builds in (own plot, or the party owner's plot for a
        co-owner), drawn from ClientState HQ / HQView / Company - instant updates, and the
        one build mode works with (getModel, setRoofVisible).
      * every other occupied plot: drawn from the plot's attributes, which the server
        (PlotService) keeps up to date. Empty plots stay empty lots.

    The drawing itself is HQRendererCore (one instance per office).

    Level of detail: every half second each office is told how much to draw (setDetail).
    Furniture, particles and animation only within NEAR_RADIUS of the camera; lamps only
    there too, and on a phone / Performance graphics only in the nearest office. From the
    city every office is just its shell and outside.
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
local Graphics = require(Client:WaitForChild("Util"):WaitForChild("Graphics"))
local Core = require(script.Parent:WaitForChild("HQRendererCore"))

local HQRenderer = {}

local NEAR_RADIUS = 260 -- studs from the camera to an office's middle: drawn in full
local FAR_RADIUS = 300 -- ... and back to the light version only past this (no flicker at the edge)
local DETAIL_EVERY = 0.5 -- seconds between detail checks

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
    for _, key in { "HQ", "HQView", "Level", "Upgrades", "Tutorial" } do
        ClientState.observe(key, function()
            if mine then
                mine.render()
            end
        end)
    end
    -- Company changes with every ticket and every company hour; the office only shows its name
    local companyName = nil
    ClientState.observe("Company", function(company)
        local name = company and company.Name
        if name ~= companyName then
            companyName = name
            if mine then
                mine.render()
            end
        end
    end)
    task.spawn(function()
        local nearBy = {} -- [renderer] = true while drawn in full
        while true do
            local camera = Workspace.CurrentCamera
            if camera then
                local eye = camera.CFrame.Position
                -- the character counts too: build mode lifts the camera high over the office
                local character = Players.LocalPlayer.Character
                local body = character and character:FindFirstChild("HumanoidRootPart")
                local light = Graphics.light()
                local list = { mine }
                for _, renderer in others do
                    table.insert(list, renderer)
                end
                local nearest, nearestDistance = nil, math.huge
                for _, renderer in list do
                    local centre = renderer.center()
                    local distance = (centre - eye).Magnitude
                    if body then
                        distance = math.min(distance, (centre - body.Position).Magnitude)
                    end
                    if distance < nearestDistance then
                        nearest, nearestDistance = renderer, distance
                    end
                    if distance < NEAR_RADIUS then
                        nearBy[renderer] = true
                    elseif distance > FAR_RADIUS then
                        nearBy[renderer] = nil
                    end
                end
                for _, renderer in list do
                    local isNear = nearBy[renderer] == true
                    renderer.setDetail(isNear, not light or renderer == nearest)
                end
                for renderer in nearBy do
                    if not table.find(list, renderer) then
                        nearBy[renderer] = nil -- destroyed (plot left, party changed)
                    end
                end
            end
            task.wait(DETAIL_EVERY)
        end
    end)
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
