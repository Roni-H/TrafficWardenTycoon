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
local HQService = require(Services.HQService)
local ProgressionService = require(Services.ProgressionService)
local ShiftService = require(Services.ShiftService)
local StateService = require(Services.StateService)
local UpgradeService = require(Services.UpgradeService)
local ViolationService = require(Services.ViolationService)

-- Order matters for GameEvents: money is paid before the company books the ticket.
DataService.init()
ClockService.start()
EconomyService.start()
UpgradeService.init()
ViolationService.start()
CompanyService.start()
SettingsService.start()
ProgressionService.start()
HQService.start()
ShiftService.start()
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
