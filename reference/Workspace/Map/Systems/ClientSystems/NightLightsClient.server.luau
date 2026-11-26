-- Runs on each client: turns on street lights near the camera and lights windows at night.
local CS = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RANGE = 160 -- studs from the camera; every other lamp has a light, the rest glow with Neon only
local nightOn = nil
local function isNight() local t = Lighting.ClockTime return t >= 18.3 or t < 6.2 end
local function setWindows(on)
  for _,p in ipairs(CS:GetTagged("NightWindow")) do
    p.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
  end
end
CS:GetInstanceAddedSignal("NightWindow"):Connect(function(p)
  if nightOn then p.Material = Enum.Material.Neon end
end)
while true do
  local night = isNight()
  if night ~= nightOn then nightOn = night setWindows(night) end
  local cam = workspace.CurrentCamera
  local cp = cam and cam.CFrame.Position or Vector3.zero
  local i = 0
  for _,l in ipairs(CS:GetTagged("CityLight")) do
    local p = l.Parent
    if p and p:IsA("BasePart") then
      local want = night and (p.Position - cp).Magnitude < RANGE
      if l.Enabled ~= want then l.Enabled = want end
    end
    i += 1
    if i % 400 == 0 then task.wait() end
  end
  task.wait(1.5)
end
