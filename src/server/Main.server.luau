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
local PlotService = require(Services.PlotService)
local PartyService = require(Services.PartyService)
local DailyService = require(Services.DailyService)
local StarterPackService = require(Services.StarterPackService)
local LeaderboardService = require(Services.LeaderboardService)
local AreaGateService = require(Services.AreaGateService)
local TaskService = require(Services.TaskService)
local MonetizationService = require(Services.MonetizationService)

-- Order matters for GameEvents: money is paid before the company books the ticket.
DataService.init()
PlotService.start() -- plots first: clients wait for their plot
ClockService.start()
EconomyService.start()
UpgradeService.init()
GearService.init()
MonetizationService.init()
ViolationService.start()
CompanyService.start()
SettingsService.start()
ProgressionService.start()
HQService.start()
GearService.start()
TutorialService.start()
EventService.start()
GoalService.start()
ShiftService.start()
PartyService.start()
DailyService.start()
StarterPackService.start()
LeaderboardService.start()
AreaGateService.start()
TaskService.start()
MonetizationService.start()
StateService.start()
AdminService.start()

local function onPlayerAdded(player)
    local data = DataService.load(player)
    if not data then
        return -- player left while loading
    end

    EconomyService.setup(player, data)
    CompanyService.setup(player)
    SettingsService.setup(player)
    ShiftService.setup(player)
    GearService.setup(player)
    TutorialService.setup(player)
    PlotService.setup(player)
    DailyService.setup(player)
    StarterPackService.setup(player)
    MonetizationService.setup(player)
    StateService.setup(player)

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
