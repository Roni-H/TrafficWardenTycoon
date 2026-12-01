-- Client-side pedestrians walking around the city blocks. Only people near the camera are
-- shown and animated, so the cost stays small.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local D = require(script.Parent:WaitForChild("CityData"))
local NUM = 30 -- was 90: a few people, less work (2026-12-01)
local SHOW_R = 170
local INSET = 7.2
local Y = D.SWY
local folder = Instance.new("Folder") folder.Name = "Pedestrians" folder.Parent = workspace
local SKIN = {Color3.fromRGB(255,204,153),Color3.fromRGB(234,184,146),Color3.fromRGB(204,142,105),Color3.fromRGB(160,110,80),Color3.fromRGB(110,74,52),Color3.fromRGB(245,205,48)}
local SHIRT = {Color3.fromRGB(200,50,50),Color3.fromRGB(40,90,180),Color3.fromRGB(40,140,80),Color3.fromRGB(240,240,240),Color3.fromRGB(30,30,34),Color3.fromRGB(250,190,40),Color3.fromRGB(150,80,170),Color3.fromRGB(240,130,60),Color3.fromRGB(110,180,220)}
local PANTS = {Color3.fromRGB(40,50,90),Color3.fromRGB(30,30,34),Color3.fromRGB(90,90,96),Color3.fromRGB(170,140,100),Color3.fromRGB(60,80,140)}
local function part(m, size, col, name)
  local p = Instance.new("Part") p.Name = name p.Size = size p.Color = col p.Anchored = true p.CanCollide = false p.CanQuery = false p.CanTouch = false p.CastShadow = false
  p.TopSurface = Enum.SurfaceType.Smooth p.BottomSurface = Enum.SurfaceType.Smooth p.Parent = m return p
end
local function makePed()
  local m = Instance.new("Model") m.Name = "Pedestrian"
  local skin, shirt, pants = SKIN[math.random(#SKIN)], SHIRT[math.random(#SHIRT)], PANTS[math.random(#PANTS)]
  local s = 0.9 + math.random() * 0.15
  local P = {}
  P.torso = part(m, Vector3.new(2, 2, 1) * s, shirt, "Torso")
  P.head = part(m, Vector3.new(1.2, 1.2, 1.2) * s, skin, "Head")
  local hm = Instance.new("SpecialMesh") hm.MeshType = Enum.MeshType.Head hm.Scale = Vector3.new(1.25, 1.25, 1.25) hm.Parent = P.head
  local face = Instance.new("Decal") face.Texture = "rbxasset://textures/face.png" face.Face = Enum.NormalId.Front face.Parent = P.head
  P.la = part(m, Vector3.new(1, 2, 1) * s, (math.random() < 0.5) and shirt or skin, "LArm")
  P.ra = part(m, Vector3.new(1, 2, 1) * s, P.la.Color, "RArm")
  P.ll = part(m, Vector3.new(1, 2, 1) * s, pants, "LLeg")
  P.rl = part(m, Vector3.new(1, 2, 1) * s, pants, "RLeg")
  if math.random() < 0.55 then P.hair = part(m, Vector3.new(1.3, 0.5, 1.3) * s, ({Color3.fromRGB(40,30,25),Color3.fromRGB(110,70,40),Color3.fromRGB(220,190,120),Color3.fromRGB(20,20,20)})[math.random(4)], "Hair") end
  return m, P, s
end
local peds = {}
for i = 1, NUM do
  local b = D.BLOCKS[math.random(#D.BLOCKS)]
  local x1, x2, z1, z2 = b[1] + INSET, b[2] - INSET, b[3] + INSET, b[4] - INSET
  local per = 2 * ((x2 - x1) + (z2 - z1))
  local m, P, s = makePed()
  table.insert(peds, {rect = {x1, x2, z1, z2}, per = per, t = math.random() * per, dir = (math.random() < 0.5) and 1 or -1,
    speed = 4 + math.random() * 2.5, model = m, P = P, s = s, phase = math.random() * 6, shown = false, pause = 0})
end
local function posOn(p)
  local x1, x2, z1, z2 = p.rect[1], p.rect[2], p.rect[3], p.rect[4]
  local w, h = x2 - x1, z2 - z1
  local t = p.t % p.per
  if t < w then return Vector3.new(x1 + t, Y, z1), Vector3.new(1, 0, 0) end
  t -= w if t < h then return Vector3.new(x2, Y, z1 + t), Vector3.new(0, 0, 1) end
  t -= h if t < w then return Vector3.new(x2 - t, Y, z2), Vector3.new(-1, 0, 0) end
  t -= w return Vector3.new(x1, Y, z2 - t), Vector3.new(0, 0, -1)
end
-- Names the per-frame loop in the MicroProfiler. Uses the game's FrameBudget (Client.Util in
-- PlayerScripts) so its FB_ measurements include this loop; falls back to a plain label.
local function frameBudget(label, fn)
  local ps = Players.LocalPlayer and Players.LocalPlayer:WaitForChild("PlayerScripts", 10)
  local client = ps and ps:WaitForChild("Client", 10)
  local util = client and client:WaitForChild("Util", 10)
  local mod = util and util:WaitForChild("FrameBudget", 10)
  local ok, FB = pcall(function() return mod and require(mod) end)
  if ok and FB then return FB.wrap(label, fn) end
  return function(...)
    debug.profilebegin(label)
    local okRun, err = pcall(fn, ...)
    debug.profileend()
    if not okRun then error(err, 0) end
  end
end
local parts, cfs = {}, {}
local acc = 0
RunService.Heartbeat:Connect(frameBudget("Pedestrians", function(dt)
  dt = math.min(dt, 0.1)
  local cam = workspace.CurrentCamera
  local cp = cam and cam.CFrame.Position or Vector3.zero
  acc += dt
  local check = acc > 0.5
  if check then acc = 0 end
  table.clear(parts) table.clear(cfs)
  local now = os.clock()
  for _,p in ipairs(peds) do
    if p.pause > 0 then p.pause -= dt else
      p.t += p.speed * dt * p.dir
      if math.random() < dt * 0.02 then p.pause = 2 + math.random() * 4 end
    end
    local pos, d = posOn(p)
    if p.dir < 0 then d = -d end
    if check then
      local near = (pos - cp).Magnitude < SHOW_R
      if near ~= p.shown then p.shown = near p.model.Parent = near and folder or nil end
    end
    if p.shown then
      local s = p.s
      local walking = p.pause <= 0
      local sw = walking and math.sin(now * p.speed * 1.6 + p.phase) * 0.6 or 0
      local base = CFrame.lookAt(pos, pos + d)
      local hip = base * CFrame.new(0, 2 * s, 0)
      local P = p.P
      local function add(pt, cf) table.insert(parts, pt) table.insert(cfs, cf) end
      add(P.torso, hip * CFrame.new(0, 1 * s, 0))
      add(P.head, hip * CFrame.new(0, 2.6 * s, 0))
      if P.hair then add(P.hair, hip * CFrame.new(0, 3.25 * s, 0.05)) end
      add(P.ll, hip * CFrame.new(-0.5 * s, 0, 0) * CFrame.Angles(sw, 0, 0) * CFrame.new(0, -1 * s, 0))
      add(P.rl, hip * CFrame.new(0.5 * s, 0, 0) * CFrame.Angles(-sw, 0, 0) * CFrame.new(0, -1 * s, 0))
      add(P.la, hip * CFrame.new(-1.5 * s, 2 * s, 0) * CFrame.Angles(-sw * 0.8, 0, 0) * CFrame.new(0, -1 * s, 0))
      add(P.ra, hip * CFrame.new(1.5 * s, 2 * s, 0) * CFrame.Angles(sw * 0.8, 0, 0) * CFrame.new(0, -1 * s, 0))
    end
  end
  if #parts > 0 then workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged) end
end))
