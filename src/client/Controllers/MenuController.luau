--!nonstrict
--[[
    MenuController - the Upgrades and Cars menus, each in a window of its own (Util/Window).
    The content is the section modules Computer/Sections/Shop (Upgrades) and Cars; they get
    the same ctx as on the computer, and render() gets a small snapshot made from ClientState
    (Level, XP, Balance, Upgrades), so the menus work anywhere without the computer.

    UiBus: "ToggleUpgrades" / "ToggleCars" (the HUD's buttons, keys B and G),
    "OpenUpgrades" (optional tab id), state "UpgradesOpen" / "CarsOpen".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Computer = Client:WaitForChild("Computer")
local Ui = require(Computer:WaitForChild("ComputerUi"))
local Sections = Computer:WaitForChild("Sections")
local Util = Client:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local UiBus = require(Util:WaitForChild("UiBus"))
local Window = require(Util:WaitForChild("Window"))

local K = Locale.token

local MenuController = {}

local function snapshot()
    return {
        Level = ClientState.get("Level") or 1,
        XP = ClientState.get("XP") or 0,
        Balance = ClientState.get("Money") or 0,
        Upgrades = ClientState.get("Upgrades") or {},
    }
end

local function host(window, module)
    local actionRemote = Remotes.getFunction("CompanyAction")
    local handle
    local ctx = {
        Ui = Ui,
        Config = Config,
        Format = Format,
        Player = Players.LocalPlayer,
        toast = window.toast,
        close = window.close,
        open = function() end,
        clockText = function()
            return ""
        end,
        getSnapshot = snapshot,
        rerender = function()
            if handle and handle.render then
                handle.render(snapshot())
            end
        end,
    }
    function ctx.action(name, args)
        local ok, result = pcall(actionRemote.InvokeServer, actionRemote, name, args or {})
        if not ok or type(result) ~= "table" then
            window.toast(K("reason.connection"), "bad")
            return { ok = false }
        end
        if result.reason then
            window.toast(result.reason, if result.ok then "good" else "bad")
        end
        return result
    end
    local page = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = window.Content })
    local ok, result = pcall(require(module).build, page, ctx)
    if not ok then
        warn("[Menu] " .. module.Name .. " failed to build: " .. tostring(result))
        return nil
    end
    handle = result
    local queued = false
    local function refresh()
        if queued or not window.isOpen() then
            return
        end
        queued = true
        task.defer(function()
            queued = false
            if handle and handle.render then
                local renderOk, err = pcall(handle.render, snapshot())
                if not renderOk then
                    warn("[Menu] " .. module.Name .. " render failed: " .. tostring(err))
                end
            end
        end)
    end
    for _, key in { "Level", "XP", "Money", "Upgrades", "Owned", "Equipped" } do
        ClientState.observe(key, refresh)
    end
    Locale.Changed:Connect(refresh)
    window.Opened:Connect(refresh)
    return handle
end

function MenuController.start()
    local upgrades = Window.new({
        Name = "UpgradesMenu",
        Title = K("section.Shop"),
        Subtitle = K("shop.subtitle"),
        Icon = "\u{2B06}\u{FE0F}",
        Art = "arrow",
        Accent = Color3.fromRGB(62, 218, 134),
        Header = Color3.fromRGB(120, 220, 60),
        Size = Vector2.new(1040, 720),
        OpenKey = "UpgradesOpen",
    })
    local cars = Window.new({
        Name = "CarsMenu",
        Title = K("section.Cars"),
        Subtitle = K("cars.subtitle"),
        Icon = "\u{1F3CE}\u{FE0F}",
        Art = "car",
        Accent = Color3.fromRGB(255, 110, 200),
        Header = Color3.fromRGB(255, 110, 200),
        Size = Vector2.new(1040, 720),
        OpenKey = "CarsOpen",
    })
    local upgradesHandle = host(upgrades, Sections:WaitForChild("Shop"))
    host(cars, Sections:WaitForChild("Cars"))

    UiBus.register("ToggleUpgrades", upgrades.toggle)
    UiBus.register("ToggleCars", cars.toggle)
    UiBus.register("OpenUpgrades", function(tab)
        upgrades.open()
        if upgradesHandle and upgradesHandle.onShow then
            upgradesHandle.onShow(tab)
        end
    end)
    UiBus.register("OpenCars", cars.open)
    -- the guide closes the window once its step is bought (TutorialController)
    UiBus.register("CloseUpgrades", upgrades.close)
    UiBus.register("CloseCars", cars.close)
end

return MenuController
