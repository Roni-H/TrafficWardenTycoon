local G = require(game.ServerStorage.CityGen:Clone())
local T = require(game.ServerStorage.TownGen:Clone())
G.KIT = game.ServerStorage.CityKit
T.G.KIT = G.KIT
G.randomCar = function(parent, x, z, rot, gy) return T.car(parent, x, z, rot, gy) end
local C, SP = G.C, G.SP
local GC = {G=G, T=T}
GC.W, GC.SW = 34, 8
GC.ROADY, GC.SWY = 284.05, 284.15
G.Y0 = GC.SWY
GC.XL, GC.ZL = {}, {}
for k=0,11 do GC.XL[#GC.XL+1] = -270 + 180*k end
for k=0,10 do GC.ZL[#GC.ZL+1] = -2170 + 160*k end
GC.NI, GC.NJ = #GC.XL-1, #GC.ZL-1
GC.CX, GC.CZ = 760, -1450
GC.SPECIAL = {
  ["9,5"]="hq", ["6,5"]="skytower", ["4,5"]="park", ["4,6"]="park",
  ["8,7"]="clockplaza", ["3,3"]="wheel", ["6,2"]="stadium", ["7,2"]="stadium", ["6,3"]="stadium", ["7,3"]="stadium",
  ["5,7"]="parking", ["9,3"]="parking", ["2,6"]="parking", ["7,8"]="market",
}
GC.ROUNDABOUT = {i=7, j=6}
function GC.blockRect(i, j) local W = GC.W return GC.XL[i]+W/2, GC.XL[i+1]-W/2, GC.ZL[j]+W/2, GC.ZL[j+1]-W/2 end
function GC.peak(x, z)
  local cl = {{720,-1450,420,1.0},{1350,-1050,230,0.78},{180,-1950,200,0.55},{1500,-1900,180,0.5},{60,-900,170,0.42}}
  local m = 0
  for _,c in ipairs(cl) do local d = math.sqrt((x-c[1])^2+(z-c[2])^2) m = math.max(m, c[4]*math.exp(-(d/c[3])^2)) end
  return m
end
function GC.layout()
  if GC._L then return GC._L end
  local rng = Random.new(4711)
  local L = {}
  for i=1,GC.NI do L[i] = {} for j=1,GC.NJ do
    local x1,x2,z1,z2 = GC.blockRect(i,j)
    local cx, cz = (x1+x2)/2, (z1+z2)/2
    local sp = GC.SPECIAL[i..","..j]
    local kind = sp or "city"
    if not sp then
      local dx, dz = (cx-GC.CX)/860, (cz-GC.CZ)/720
      local r = math.sqrt(dx*dx+dz*dz)
      local th = math.atan2(dz, dx)
      local thr = 0.98 + 0.17*math.sin(3*th+0.7) + 0.09*math.sin(5*th+2.1) + rng:NextNumber(-0.07,0.07)
      if r > thr then kind = "out" end
    end
    L[i][j] = kind
  end end
  GC._L = L
  return L
end
function GC.kept(i, j) local L = GC.layout() if i < 1 or j < 1 or i > GC.NI or j > GC.NJ then return false end return L[i][j] ~= "out" end
function GC.kind(i, j) local L = GC.layout() if i < 1 or j < 1 or i > GC.NI or j > GC.NJ then return "out" end return L[i][j] end
local MERGE = {park=true, stadium=true}
-- road between intersections (i,j)-(i+1,j) [horizontal, along X] or (i,j)-(i,j+1) [vertical, along Z]
function GC.segInfo(i, j, horiz)
  local a, b
  if horiz then a, b = GC.kind(i, j-1), GC.kind(i, j) else a, b = GC.kind(i-1, j), GC.kind(i, j) end
  local ka, kb = a ~= "out", b ~= "out"
  if not ka and not kb then return nil end
  if MERGE[a] and a == b then return nil end
  return {sideA=ka, sideB=kb}
end
local function tex(p, id, s)
  local t = Instance.new("Texture") t.Texture = id t.Face = Enum.NormalId.Top t.StudsPerTileU = s t.StudsPerTileV = s t.Parent = p
end
function GC.slab(parent, x1, x2, z1, z2)
  local p = G.part(parent, Vector3.new(x2-x1, 0.8, z2-z1), CFrame.new((x1+x2)/2, GC.SWY-0.4, (z1+z2)/2), C(190,188,182), Enum.Material.Concrete, {name="Sidewalk"})
  tex(p, "rbxassetid://319942978", 8)
  return p
end
function GC.asphalt(parent, cf, sx, sz)
  local p = G.part(parent, Vector3.new(sx, 1.2, sz), cf * CFrame.new(0, -0.6, 0), C(70,72,80), Enum.Material.Asphalt, {name="Road"})
  tex(p, "rbxassetid://2161235767", 2)
  return p
end
GC.CARGY = GC.ROADY
function GC.segment(parent, i, j, horiz, info, dense)
  local W = GC.W
  local x1, z1 = GC.XL[i], GC.ZL[j]
  local x2, z2 = horiz and GC.XL[i+1] or x1, horiz and z1 or GC.ZL[j+1]
  local L = (horiz and (x2-x1) or (z2-z1)) - W
  local mid = Vector3.new((x1+x2)/2, GC.ROADY, (z1+z2)/2)
  -- local frame: X across road, Z along road
  local cf = horiz and (CFrame.new(mid) * CFrame.Angles(0, math.pi/2, 0)) or CFrame.new(mid)
  local m = Instance.new("Model") m.Name = "Street"
  GC.asphalt(m, cf, W, L)
  local Y = 0.04
  local yel, wht = C(250,200,40), C(240,240,235)
  for _,o in ipairs({-0.4, 0.4}) do G.part(m, Vector3.new(0.35, 0.08, L-16), cf*CFrame.new(o, Y, 0), yel, SP, {nc=true,ns=true}) end
  for _,s in ipairs({-1, 1}) do
    G.part(m, Vector3.new(0.3, 0.08, L-16), cf*CFrame.new(s*(W/2-7.5), Y, 0), wht, SP, {nc=true,ns=true})
    -- curb
    G.part(m, Vector3.new(0.8, 0.5, L), cf*CFrame.new(s*(W/2+0.4), 0.1, 0), C(205,205,200), SP, {name="Curb"})
  end
  -- crosswalks
  for _,e in ipairs({-1, 1}) do
    for k=0,7 do G.part(m, Vector3.new(2.6, 0.08, 5), cf*CFrame.new(-W/2+3 + k*4, Y, e*(L/2-3)), wht, SP, {nc=true,ns=true}) end
    G.part(m, Vector3.new(W/2-1, 0.08, 0.6), cf*CFrame.new(e*(W/4), Y, e*(L/2-6.5)), wht, SP, {nc=true,ns=true})
  end
  -- parking bays + cars + meters
  local bay = 15
  local nb = math.floor((L - 20) / bay)
  local start = -nb*bay/2
  for _,s in ipairs({-1, 1}) do
    local hasBlock = (s < 0) and info.sideA or info.sideB
    if horiz then hasBlock = (s < 0) and info.sideB or info.sideA end
    for k=0,nb do
      local zz = start + k*bay
      G.part(m, Vector3.new(7.2, 0.08, 0.3), cf*CFrame.new(s*(W/2-3.75), Y, zz), wht, SP, {nc=true,ns=true})
    end
    for k=0,nb-1 do
      local zz = start + (k+0.5)*bay
      if T.G.chance(hasBlock and 0.55 or 0.25) then
        local p = (cf*CFrame.new(s*(W/2-3.8), 0, zz)).Position
        local look = cf.LookVector
        T.car(m, p.X, p.Z, math.atan2(look.X, look.Z) + (T.G.chance(0.5) and math.pi or 0), GC.CARGY)
      end
      if dense and hasBlock and k % 2 == 0 then
        local p = (cf*CFrame.new(s*(W/2+1.6), 0, zz - bay/2 + 1)).Position
        G.meter(m, p.X, p.Z)
      end
    end
    -- sidewalk strip on a side without a block
    if not hasBlock then
      local p = G.part(m, Vector3.new(GC.SW, 0.8, L), cf*CFrame.new(s*(W/2+GC.SW/2), GC.SWY-GC.ROADY-0.4, 0), C(190,188,182), Enum.Material.Concrete, {name="Sidewalk"})
      tex(p, "rbxassetid://319942978", 8)
    end
  end
  m.Parent = parent
  return m
end
function GC.trafficLight(parent, pos, face)
  local base = CFrame.lookAt(pos, pos + face)
  G.part(parent, Vector3.new(0.6, 13, 0.6), base*CFrame.new(0, 6.5, 0), C(50,52,58), SP)
  G.part(parent, Vector3.new(0.4, 0.4, 10), base*CFrame.new(0, 12.6, -5), C(50,52,58), SP, {nc=true})
  local box = base*CFrame.new(0, 11, -9.5)
  G.part(parent, Vector3.new(1.4, 3.8, 1.2), box, C(30,30,34), SP, {nc=true})
  local cols = {C(255,60,50), C(255,190,40), C(60,230,90)}
  local on = T.G.ri(1,3)
  for k=1,3 do
    G.part(parent, Vector3.new(0.9, 0.9, 0.2), box*CFrame.new(0, 1.2-(k-1)*1.2, -0.62), (k==on) and cols[k] or cols[k]:Lerp(C(20,20,20),0.75), (k==on) and Enum.Material.Neon or SP, {nc=true,ns=true})
  end
end
function GC.intersection(parent, i, j, lights)
  local x, z = GC.XL[i], GC.ZL[j]
  local W = GC.W
  local m = Instance.new("Model") m.Name = "Intersection"
  GC.asphalt(m, CFrame.new(x, GC.ROADY, z), W+0.2, W+0.2)
  if lights then
    for _,q in ipairs({{-1,-1},{1,-1},{1,1},{-1,1}}) do
      local p = Vector3.new(x + q[1]*(W/2+1.5), GC.SWY, z + q[2]*(W/2+1.5))
      -- arm reaches over the road it faces (alternate axes)
      local face = (q[1]*q[2] > 0) and Vector3.new(0,0,-q[2]) or Vector3.new(-q[1],0,0)
      GC.trafficLight(m, p, -face)
    end
  end
  m.Parent = parent
  return m
end
return GC
