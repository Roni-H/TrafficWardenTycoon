--!nonstrict
--[[
    Client entry point. Only starts controllers - UI/input logic lives in Controllers/.
]]

local Controllers = script.Parent.Controllers

local HudController = require(Controllers.HudController)
local PhoneController = require(Controllers.PhoneController)
local ComputerController = require(Controllers.ComputerController)
local MapController = require(Controllers.MapController)

PhoneController.start()
ComputerController.start()
MapController.start()
HudController.start() -- waits for leaderstats, so it starts last
