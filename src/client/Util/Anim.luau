--!nonstrict
--[[
    Anim - small UI animation helpers. With the Animations setting off, every tween jumps
    straight to its end state.

        Anim.tween(object, 0.25, { Position = ... }, Enum.EasingStyle.Quint)
        Anim.press(button, "Click")   -- squish on press + optional sound (once per button)
        Anim.pop(frame, delay)        -- scale in with a little overshoot
        Anim.countTo(label, 1500, formatter) -- animated number
]]

local TweenService = game:GetService("TweenService")

local Settings = require(script.Parent:WaitForChild("Settings"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Anim = {}

function Anim.enabled()
    return Settings.get("Animations") ~= false
end

function Anim.tween(object, duration, goal, style, direction)
    if not Anim.enabled() or duration <= 0 then
        for key, value in goal do
            object[key] = value
        end
        return nil
    end
    local tween = TweenService:Create(
        object,
        TweenInfo.new(duration, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
        goal
    )
    tween:Play()
    return tween
end

local function scaleOf(guiObject)
    local scale = guiObject:FindFirstChild("AnimScale")
    if not scale then
        scale = Instance.new("UIScale")
        scale.Name = "AnimScale"
        scale.Parent = guiObject
    end
    return scale
end
Anim.scaleOf = scaleOf

-- Press feedback for a button: shrinks while held, springs back, plays a sound on click.
function Anim.press(button, soundName)
    if button:GetAttribute("AnimPress") then
        return
    end
    button:SetAttribute("AnimPress", true)
    local scale = scaleOf(button)
    button.MouseButton1Down:Connect(function()
        Anim.tween(scale, 0.08, { Scale = 0.94 }, Enum.EasingStyle.Quad)
    end)
    local function release()
        Anim.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
    end
    button.MouseButton1Up:Connect(release)
    button.MouseLeave:Connect(release)
    if soundName ~= false then
        button.Activated:Connect(function()
            Sfx.play(soundName or "Click")
        end)
    end
end

function Anim.pop(guiObject, delay)
    local scale = scaleOf(guiObject)
    if not Anim.enabled() then
        scale.Scale = 1
        return
    end
    scale.Scale = 0.6
    task.delay(delay or 0, function()
        Anim.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
    end)
end

-- Count a number label up/down to `target`. formatter(number) -> string.
function Anim.countTo(label, target, formatter, duration)
    formatter = formatter or tostring
    local current = label:GetAttribute("CountValue")
    label:SetAttribute("CountValue", target)
    if current == nil or current == target or not Anim.enabled() then
        label.Text = formatter(target)
        return
    end
    local value = Instance.new("NumberValue")
    value.Value = current
    value.Changed:Connect(function(number)
        label.Text = formatter(math.floor(number + 0.5))
    end)
    local tween = TweenService:Create(value, TweenInfo.new(duration or 0.6, Enum.EasingStyle.Quart), { Value = target })
    tween.Completed:Once(function()
        label.Text = formatter(target)
        value:Destroy()
    end)
    tween:Play()
end

return Anim
