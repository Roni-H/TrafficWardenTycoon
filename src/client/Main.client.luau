--!nonstrict
--[[
    Client entry point. Only starts controllers - UI/input logic lives in Controllers/.
]]

-- The HUD, phone and computer are laid out for a wide screen: phones stay in landscape
-- (either way up). The place's StarterGui allows any orientation, so set it here first.
local Players = game:GetService("Players")
Players.LocalPlayer:WaitForChild("PlayerGui").ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

local Controllers = script.Parent.Controllers

local BuildController = require(Controllers.BuildController)
local HQRenderer = require(script.Parent.HQ.HQRenderer)
local LocaleController = require(Controllers.LocaleController)
local HudController = require(Controllers.HudController)
local PhoneController = require(Controllers.PhoneController)
local ComputerController = require(Controllers.ComputerController)
local MapController = require(Controllers.MapController)
local TabletController = require(Controllers.TabletController)
local GearController = require(Controllers.GearController)
local TutorialController = require(Controllers.TutorialController)
local StaffController = require(Controllers.StaffController)
local EventController = require(Controllers.EventController)
local InspectController = require(Controllers.InspectController)
local AudioController = require(Controllers.AudioController)
local OfficePadController = require(Controllers.OfficePadController)
local PartyController = require(Controllers.PartyController)
local TopBarController = require(Controllers.TopBarController)
local DailyController = require(Controllers.DailyController)
local StarterPackController = require(Controllers.StarterPackController)
local LeaderboardController = require(Controllers.LeaderboardController)
local AreaGateController = require(Controllers.AreaGateController)
local NotificationController = require(Controllers.NotificationController)
local IntroController = require(Controllers.IntroController)
local SignController = require(Controllers.SignController)
local CosmeticsController = require(Controllers.CosmeticsController)
local MenuController = require(Controllers.MenuController)
local TasksController = require(Controllers.TasksController)
local StoreController = require(Controllers.StoreController)
local ProximityController = require(Controllers.ProximityController)

-- The intro covers the screen first; it runs in its own thread while the rest starts.
IntroController.start()
LocaleController.start()
NotificationController.start()
SignController.start()
task.spawn(HQRenderer.start) -- waits for the player's plot
BuildController.start()
PhoneController.start()
ComputerController.start()
MapController.start()
TabletController.start()
GearController.start()
TutorialController.start()
StaffController.start()
EventController.start()
InspectController.start()
AudioController.start()
OfficePadController.start()
PartyController.start()
TopBarController.start()
DailyController.start()
StarterPackController.start()
LeaderboardController.start()
AreaGateController.start()
HudController.start()
CosmeticsController.start()
MenuController.start()
TasksController.start()
StoreController.start()
ProximityController.start()
