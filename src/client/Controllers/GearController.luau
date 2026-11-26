--!nonstrict
--[[
    GearController - the patrol car button. Shown once the player owns a patrol car:
    the button on the right edge (or the V key) calls the car to the nearest free bay.
    Buying and choosing cars and uniforms happens in the Shop on the office computer.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gear = require(Shared:WaitForChild("Gear"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local UiBus = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("UiBus"))
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))

local K = Locale.token

local CALL_KEY = Enum.KeyCode.V

local GearController = {}

function GearController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local callRemote = Remotes.getFunction("GearCall")

    local gui = Ui.new("ScreenGui", {
        Name = "PatrolCar",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 7,
        IgnoreGuiInset = true,
        Parent = player:WaitForChild("PlayerGui"),
    })

    local button = Ui.new("TextButton", {
        Name = "CarButton",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 104), -- below the phone button
        Size = UDim2.fromOffset(56, 56),
        BackgroundColor3 = T.Surface,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        Parent = gui,
    })
    Ui.corner(button, 16)
    Ui.stroke(button, T.Blue, 2)
    Ui.text(button, "\u{1F693}", 24, {
        Size = UDim2.new(1, 0, 1, -14),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(Ui.text(button, K("gear.call"), 10, {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 2, 1, -5),
        Size = UDim2.new(1, -4, 0, 12),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    }))
    local keyCap = Ui.new("TextLabel", {
        Position = UDim2.fromOffset(2, 2),
        Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = T.Blue,
        Font = Enum.Font.GothamBlack,
        Text = "V",
        TextSize = 11,
        TextColor3 = T.Background,
        Parent = button,
    })
    Ui.corner(keyCap, 9)
    -- key hints only make sense with a keyboard
    keyCap.Visible = UserInputService.KeyboardEnabled

    -- Short message next to the button when the call fails.
    local tip = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(0, -10, 0.5, 0),
        Size = UDim2.fromOffset(0, 34),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = T.RedBg,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = T.Red,
        Visible = false,
        Parent = button,
    })
    Ui.corner(tip, 17)
    Ui.padding(tip, 0, 14)
    local tipId = 0
    local function showTip(reason)
        tipId += 1
        local myId = tipId
        if type(reason) == "table" then
            Locale.bind(tip, "Text", reason)
        else
            tip.Text = tostring(reason)
        end
        tip.Visible = true
        task.delay(3, function()
            if tipId == myId then
                tip.Visible = false
            end
        end)
    end

    local busy = false
    local function call()
        if busy or not UiBus.get("HasCar") then
            return
        end
        busy = true
        Anim.tween(button, 0.08, { Size = UDim2.fromOffset(50, 50) })
        local ok, result = pcall(callRemote.InvokeServer, callRemote, "callCar")
        Anim.tween(button, 0.18, { Size = UDim2.fromOffset(56, 56) }, Enum.EasingStyle.Back)
        if not ok or type(result) ~= "table" then
            UiBus.call("Toast", K("reason.connection"), "bad")
        elseif not result.ok and result.reason then
            UiBus.call("Toast", result.reason, "bad")
        end
        busy = false
    end
    button.Activated:Connect(call)
    UiBus.register("CallCar", call) -- the HUD's Car button
    button.MouseEnter:Connect(function()
        Anim.tween(button, 0.12, { BackgroundColor3 = T.Tile })
    end)
    button.MouseLeave:Connect(function()
        Anim.tween(button, 0.12, { BackgroundColor3 = T.Surface })
    end)
    UserInputService.InputBegan:Connect(function(input, processed)
        if not processed and input.KeyCode == CALL_KEY and not UserInputService:GetFocusedTextBox() then
            call()
        end
    end)

    local function refresh()
        local owned = ClientState.get("Owned") or {}
        local hasCar = false
        for _, car in Gear.Cars do
            if owned[car.Id] then
                hasCar = true
            end
        end
        button.Visible = false -- the HUD's Car button replaces the old launcher
        UiBus.set("HasCar", hasCar)
    end
    ClientState.observe("Owned", refresh)
    refresh()
end

return GearController
