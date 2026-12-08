--!nonstrict
--[[
    Server entry point. Only wires services together - game logic lives in Services/.

    To add a system: create Services/MyService.luau (a ModuleScript with init()/start()),
    require it below and start it here.
]]

local Players = game:GetService("Players")

local Services = script.Parent.Services
local AdminService = require(Services.AdminService)
local ClockService = require(Services.ClockService)
local CompanyService = require(Services.CompanyService)
local DataService = require(Services.DataService)
local SettingsService = require(Services.SettingsService)
local EconomyService = require(Services.EconomyService)
local GearService = require(Services.GearService)
local HQService = require(Services.HQService)
local ProgressionService = require(Services.ProgressionService)
local ShiftService = require(Services.ShiftService)
local StateService = require(Services.StateService)
local UpgradeService = require(Services.UpgradeService)
local TutorialService = require(Services.TutorialService)
local EventService = require(Services.EventService)
local GoalService = require(Services.GoalService)
local ViolationService = require(Services.ViolationService)
local TrafficService = require(Services.TrafficService)
local PlotService = require(Services.PlotService)
local PartyService = require(Services.PartyService)
local DailyService = require(Services.DailyService)
local StarterPackService = require(Services.StarterPackService)
local LeaderboardService = require(Services.LeaderboardService)
local LiveConfigService = require(Services.LiveConfigService)
local AreaGateService = require(Services.AreaGateService)
local TaskService = require(Services.TaskService)
local MonetizationService = require(Services.MonetizationService)
local CosmeticService = require(Services.CosmeticService)
local CodeService = require(Services.CodeService)
local ParkourService = require(Services.ParkourService)
local RebirthService = require(Services.RebirthService)
local VehicleService = require(Services.VehicleService)
local RideService = require(Services.RideService)
local DriverService = require(Services.DriverService)
local SecretService = require(Services.SecretService)
local MilestoneService = require(Services.MilestoneService)
local MovementGuard = require(Services.MovementGuard)

-- A single broken service must not stop the rest of the chain from starting
-- (without this, one error here used to abort every later start() call AND
-- the PlayerAdded hookup at the bottom, so nobody's data would ever load).
local function safeCall(label, fn)
    local ok, err = pcall(fn)
    if not ok then
        warn(("Main: %s failed to start: %s"):format(label, tostring(err)))
    end
end

-- Creator Hub configs first, so every service starts with the live values (waits <= 5 s).
safeCall("LiveConfigService.start", LiveConfigService.start)
-- Order matters for GameEvents: money is paid before the company books the ticket.
safeCall("DataService.init", DataService.init)
safeCall("PlotService.start", PlotService.start) -- plots first: clients wait for their plot
safeCall("ClockService.start", ClockService.start)
safeCall("EconomyService.start", EconomyService.start)
safeCall("MovementGuard.start", MovementGuard.start) -- before anything pays for being near
safeCall("UpgradeService.init", UpgradeService.init)
safeCall("GearService.init", GearService.init)
safeCall("MonetizationService.init", MonetizationService.init)
safeCall("CosmeticService.init", CosmeticService.init)
safeCall("ViolationService.start", ViolationService.start)
safeCall("DriverService.start", DriverService.start)
safeCall("TrafficService.start", TrafficService.start)
safeCall("CompanyService.start", CompanyService.start)
safeCall("SettingsService.start", SettingsService.start)
safeCall("ProgressionService.start", ProgressionService.start)
safeCall("HQService.start", HQService.start)
safeCall("VehicleService.start", VehicleService.start)
safeCall("RideService.start", RideService.start)
safeCall("GearService.start", GearService.start)
safeCall("TutorialService.start", TutorialService.start)
safeCall("EventService.start", EventService.start)
safeCall("GoalService.start", GoalService.start)
safeCall("ShiftService.start", ShiftService.start)
safeCall("PartyService.start", PartyService.start)
safeCall("DailyService.start", DailyService.start)
safeCall("StarterPackService.start", StarterPackService.start)
safeCall("LeaderboardService.start", LeaderboardService.start)
safeCall("AreaGateService.start", AreaGateService.start)
safeCall("TaskService.start", TaskService.start)
safeCall("MonetizationService.start", MonetizationService.start)
safeCall("CosmeticService.start", CosmeticService.start)
safeCall("CodeService.start", CodeService.start)
safeCall("ParkourService.start", ParkourService.start)
safeCall("RebirthService.start", RebirthService.start)
safeCall("SecretService.start", SecretService.start)
safeCall("MilestoneService.start", MilestoneService.start)
safeCall("StateService.start", StateService.start)
safeCall("AdminService.start", AdminService.start)

local function onPlayerAdded(player)
    local data = DataService.load(player)
    if not data then
        return -- player left while loading
    end

    -- Same reasoning as above: one service erroring for this player must not
    -- skip setup for the rest (e.g. a GearService bug should not cost the
    -- player their economy/tutorial/plot setup too).
    safeCall("EconomyService.setup", function()
        EconomyService.setup(player, data)
    end)
    safeCall("CompanyService.setup", function()
        CompanyService.setup(player)
    end)
    safeCall("SettingsService.setup", function()
        SettingsService.setup(player)
    end)
    safeCall("ShiftService.setup", function()
        ShiftService.setup(player)
    end)
    safeCall("GearService.setup", function()
        GearService.setup(player)
    end)
    safeCall("TutorialService.setup", function()
        TutorialService.setup(player)
    end)
    safeCall("PlotService.setup", function()
        PlotService.setup(player)
    end)
    safeCall("DailyService.setup", function()
        DailyService.setup(player)
    end)
    safeCall("StarterPackService.setup", function()
        StarterPackService.setup(player)
    end)
    safeCall("MonetizationService.setup", function()
        MonetizationService.setup(player)
    end)
    safeCall("CosmeticService.setup", function()
        CosmeticService.setup(player)
    end)
    safeCall("RebirthService.setup", function()
        RebirthService.setup(player)
    end)
    safeCall("StateService.setup", function()
        StateService.setup(player)
    end)

    local function onCharacterAdded(character)
        UpgradeService.applyToCharacter(player, character)
    end
    player.CharacterAdded:Connect(onCharacterAdded)
    if player.Character then
        task.spawn(onCharacterAdded, player.Character)
    end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
    task.spawn(onPlayerAdded, player)
end
