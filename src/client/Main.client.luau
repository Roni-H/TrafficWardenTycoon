--!nonstrict
--[[
    Client entry point. Only starts controllers - UI/input logic lives in Controllers/.
]]

local Controllers = script.Parent.Controllers

local BuildController = require(Controllers.BuildController)
local HQRenderer = require(script.Parent.HQ.HQRenderer)
local LocaleController = require(Controllers.LocaleController)
local HudController = require(Controllers.HudController)
local PhoneController = require(Controllers.PhoneController)
local ComputerController = require(Controllers.ComputerController)
local MapController = require(Controllers.MapController)

LocaleController.start()
HQRenderer.start()
BuildController.start()
PhoneController.start()
ComputerController.start()
MapController.start()
HudController.start()
