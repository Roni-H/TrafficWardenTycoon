-- DISABLED in Studio (Enabled = false) since 2026-12-01: replaced by src/client/Traffic/TrafficCars
-- (in the repo, steers cars to city events). Kept for reference only.
-- Client-side ambient traffic: cars follow the right-hand lanes, turn at junctions,
-- use the roundabout, keep distance and stop for players and drivable cars.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local D = require(script.Parent:WaitForChild("CityData"))
local KIT = script.Parent:WaitForChild("TrafficKit")
local NUM_CARS = 34
local SPEED, TURN_SPEED = 30, 16
local LANE = 4.75
local W = D.W
local Y = D.ROADY
local folder = Instance.new("Folder") folder.Name = "AmbientTraffic" folder.Parent = workspace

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

local function nodePos(i, j) return Vector3.new(D.XL[i], Y, D.ZL[j]) end
local adj = {}
local function key(i, j) return i..","..j end
for _,s in ipairs(D.SEGS) do
  local a, b = key(s[1], s[2]), key(s[3], s[4])
  adj[a] = adj[a] or {} adj[b] = adj[b] or {}
  table.insert(adj[a], {s[3], s[4]}) table.insert(adj[b], {s[1], s[2]})
end
local RBK = key(D.RB[1], D.RB[2])
local RB_R = D.RB[3]
local function right(d) return Vector3.new(-d.Z, 0, d.X) end
local function addLine(pts, a, b, step)
  local L = (b - a).Magnitude
  local n = math.max(1, math.ceil(L / step))
  for k = 1, n do table.insert(pts, a:Lerp(b, k / n)) end
end
local function addBezier(pts, a, c, b, n)
  for k = 1, n do local t = k / n local p = a:Lerp(c, t):Lerp(c:Lerp(b, t), t) table.insert(pts, p) end
end
-- build the path through node B arriving with direction d and leaving with e, then along to next node
local function junction(pts, B, d, e, isRB)
  if isRB then
    local inP = B - d * (RB_R + 21) + right(d) * LANE
    addLine(pts, pts[#pts], inP, 4)
    local s = -d
    local th = math.atan2(s.Z, s.X) - 0.18
    local th2 = math.atan2(e.Z, e.X) + 0.18
    while th2 > th - 0.3 do th2 -= 2 * math.pi end
    local n = math.max(4, math.floor((th - th2) * RB_R / 4))
    for k = 0, n do
      local a = th + (th2 - th) * k / n
      table.insert(pts, B + Vector3.new(math.cos(a) * RB_R, 0, math.sin(a) * RB_R))
    end
    table.insert(pts, B + e * (RB_R + 21) + right(e) * LANE)
    return
  end
  local p1 = B - d * (W / 2 + 1) + right(d) * LANE
  local p2 = B + e * (W / 2 + 1) + right(e) * LANE
  addLine(pts, pts[#pts], p1, 4)
  local c
  if math.abs(d:Dot(e)) > 0.9 then c = (p1 + p2) / 2
  elseif math.abs(d.X) > 0.5 then c = Vector3.new(p2.X, Y, p1.Z)
  else c = Vector3.new(p1.X, Y, p2.Z) end
  addBezier(pts, p1, c, p2, 8)
end

local cars = {}
local function chooseNext(car)
  local opts = adj[key(car.ni, car.nj)] or {}
  local cand = {}
  for _,o in ipairs(opts) do if not (o[1] == car.pi and o[2] == car.pj) then table.insert(cand, o) end end
  if #cand == 0 then cand = opts end
  return cand[math.random(1, #cand)]
end
local function extend(car)
  -- car is heading from (pi,pj) to (ni,nj); append the junction at (ni,nj) and the next straight
  local A, B = nodePos(car.pi, car.pj), nodePos(car.ni, car.nj)
  local d = (B - A).Unit
  local nx = chooseNext(car)
  local C = nodePos(nx[1], nx[2])
  local e = (C - B).Unit
  junction(car.pts, B, d, e, key(car.ni, car.nj) == RBK)
  car.pi, car.pj, car.ni, car.nj = car.ni, car.nj, nx[1], nx[2]
  local isRBnext = key(nx[1], nx[2]) == RBK
  local endP = C - e * ((isRBnext and (RB_R + 21)) or (W / 2 + 1)) + right(e) * LANE
  addLine(car.pts, car.pts[#car.pts], endP, 6)
end
local kitCars = KIT:GetChildren()
local function spawnCar()
  local s = D.SEGS[math.random(1, #D.SEGS)]
  local car = {pi = s[1], pj = s[2], ni = s[3], nj = s[4]}
  if math.random() < 0.5 then car.pi, car.pj, car.ni, car.nj = s[3], s[4], s[1], s[2] end
  if key(car.pi, car.pj) == RBK or key(car.ni, car.nj) == RBK then return nil end
  local A, B = nodePos(car.pi, car.pj), nodePos(car.ni, car.nj)
  local d = (B - A).Unit
  local start = A + d * (W / 2 + 1 + math.random() * ((B - A).Magnitude - W - 4)) + right(d) * LANE
  car.pts = {start}
  addLine(car.pts, start, B - d * (W / 2 + 1) + right(d) * LANE, 6)
  car.idx = 1 car.t = 0 car.speed = 0 car.stuck = 0 car.ghost = 0
  local m = kitCars[math.random(1, #kitCars)]:Clone()
  m.Parent = folder
  car.part = m car.h = m.Size.Y / 2
  -- colour variants (Var_*) have their front at +Z, the base meshes at -Z
  car.turn = if string.match(m.Name, "^Var_") then CFrame.Angles(0, math.pi, 0) else CFrame.identity
  car.pos = start car.dir = d
  return car
end
for i = 1, NUM_CARS do local c = spawnCar() if c then table.insert(cars, c) end end

local parts, cfs = {}, {}
-- The roundabout and bridges are not at road level: follow the real surface.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
do
  local list = {}
  local map = workspace:WaitForChild("Map")
  local roads = map:FindFirstChild("Roads")
  if roads then table.insert(list, roads) end
  local landmarks = map:FindFirstChild("Landmarks")
  local rb = landmarks and landmarks:FindFirstChild("Roundabout")
  if rb then table.insert(list, rb) end
  groundParams.FilterDescendantsInstances = list
end
RunService.Heartbeat:Connect(frameBudget("AmbientTraffic", function(dt)
  dt = math.min(dt, 0.1)
  local obstacles = {}
  for _,pl in ipairs(Players:GetPlayers()) do
    local ch = pl.Character
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    if hrp then table.insert(obstacles, hrp.Position) end
  end
  local dc = workspace.Map.Systems:FindFirstChild("DrivableCars")
  if dc then for _,c in ipairs(dc:GetChildren()) do local p = c.PrimaryPart if p then table.insert(obstacles, p.Position) end end end
  table.clear(parts) table.clear(cfs)
  for _,car in ipairs(cars) do
    -- look ahead for blockers
    local fwd = car.dir
    local blocked = false
    if car.ghost <= 0 then
      for _,o in ipairs(cars) do
        if o ~= car then
          local rel = o.pos - car.pos
          local ahead = rel:Dot(fwd)
          if ahead > 0 and ahead < 13 and math.abs(rel:Dot(right(fwd))) < 3.2 then blocked = true break end
        end
      end
      if not blocked then
        for _,p in ipairs(obstacles) do
          local rel = p - car.pos
          local ahead = rel:Dot(fwd)
          if ahead > -2 and ahead < 15 and math.abs(rel:Dot(right(fwd))) < 4.5 and math.abs(rel.Y) < 12 then blocked = true break end
        end
      end
    else car.ghost -= dt end
    -- turning? look at curvature ahead
    local target = SPEED
    local a, b = car.pts[car.idx], car.pts[math.min(car.idx + 4, #car.pts)]
    if a and b and (b - a).Magnitude > 0.1 and (b - a).Unit:Dot(fwd) < 0.92 then target = TURN_SPEED end
    if blocked then target = 0 car.stuck += dt else car.stuck = 0 end
    if car.stuck > 7 then car.ghost = 1.5 car.stuck = 0 end
    car.speed = car.speed + math.clamp(target - car.speed, -40 * dt, 14 * dt)
    local move = car.speed * dt
    while move > 0 do
      local nxt = car.pts[car.idx + 1]
      if not nxt then extend(car) nxt = car.pts[car.idx + 1] end
      local seg = nxt - car.pos
      local L = seg.Magnitude
      if L <= move then car.pos = nxt car.idx += 1 move -= L
        if L > 0.01 then car.dir = car.dir:Lerp(seg.Unit, 0.6).Unit end
      else
        car.pos = car.pos + seg.Unit * move
        car.dir = car.dir:Lerp(seg.Unit, math.clamp(dt * 8, 0, 1)).Unit
        move = 0
      end
    end
    if car.idx > 40 then for _ = 1, car.idx - 1 do table.remove(car.pts, 1) end car.idx = 1 end
    table.insert(parts, car.part)
    car.groundTimer = (car.groundTimer or 0) - dt
    if car.groundTimer <= 0 then
      car.groundTimer = 0.15 + math.random() * 0.1
      local hit = workspace:Raycast(Vector3.new(car.pos.X, Y + 4, car.pos.Z), Vector3.new(0, -8, 0), groundParams)
      car.lift = if hit then hit.Position.Y - Y else 0
    end
    car.liftNow = (car.liftNow or 0) + ((car.lift or 0) - (car.liftNow or 0)) * math.clamp(dt * 10, 0, 1)
    local h = car.h + car.liftNow
    table.insert(cfs, CFrame.lookAt(car.pos + Vector3.new(0, h, 0), car.pos + Vector3.new(car.dir.X, h, car.dir.Z)) * car.turn)
  end
  workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end))
