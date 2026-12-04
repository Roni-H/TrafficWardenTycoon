--!nonstrict
--[[
    CameraHandback - gives the camera back to the player after a scripted scene (the intro,
    Sgt. Max's scenes) exactly where Roblox's own camera starts: behind the warden, about
    13 studs away, a little above the head and looking down only ~5 degrees (measured in
    Studio on a returning player, who sees no scene).

    Roblox's Custom camera keeps the angle it is handed, so a scene that ends on its own
    shot (higher, steeper, closer) used to leave the player with that view for good.

        CameraHandback.restore(seconds?)   glide there (0 = jump), then CameraType Custom
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local DISTANCE = 13.2 -- horizontal, from the head
local ABOVE_HEAD = 1.3
local PITCH = math.rad(5.1)

local CameraHandback = {}

-- The start camera behind the character, or nil without one.
function CameraHandback.cframe()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local head = character and character:FindFirstChild("Head")
    if not root then
        return nil
    end
    local anchor = if head then head.Position else root.Position + Vector3.new(0, 1.5, 0)
    local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
    look = if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1)
    local position = anchor - look * DISTANCE + Vector3.new(0, ABOVE_HEAD, 0)
    local direction = look * math.cos(PITCH) - Vector3.new(0, math.sin(PITCH), 0)
    return CFrame.lookAt(position, position + direction)
end

function CameraHandback.restore(seconds, fov)
    local camera = Workspace.CurrentCamera
    local target = CameraHandback.cframe()
    if target and seconds and seconds > 0 then
        local goal = { CFrame = target }
        if fov then
            goal.FieldOfView = fov
        end
        local tween = TweenService:Create(camera, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), goal)
        tween:Play()
        tween.Completed:Wait()
    elseif target then
        camera.CFrame = target
    end
    if fov then
        camera.FieldOfView = fov
    end
    camera.CameraType = Enum.CameraType.Custom
end

return CameraHandback
