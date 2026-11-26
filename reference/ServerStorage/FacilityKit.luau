local GC = require(game.ServerStorage.GridCity:Clone())
local G = require(game.ServerStorage.CityGen:Clone())
G.KIT = game.ServerStorage.CityKit
local T = GC.T
local F = {GC=GC, G=G, T=T, Y0=GC.SWY}
local C, SP = G.C, G.SP
F.C, F.SP = C, SP
function F.block(i, j, name)
  local x1,x2,z1,z2 = GC.blockRect(i, j)
  local m = Instance.new("Model") m.Name = name
  GC.slab(m, x1, x2, z1, z2)
  return m, x1, x2, z1, z2
end
function F.streetTrees(par, x1, x2, z1, z2)
  local Y0 = F.Y0
  local qp = OverlapParams.new() qp.FilterType = Enum.RaycastFilterType.Include
  qp.FilterDescendantsInstances = {workspace.Map.Districts, workspace.Map.Landmarks, par}
  local function free(x, z) for _,p in ipairs(workspace:GetPartBoundsInBox(CFrame.new(x, Y0+5, z), Vector3.new(3, 8, 3), qp)) do if p.Name ~= "Sidewalk" and p.Name ~= "Grass" then return false end end return true end
  for _,sd in ipairs({{x1,z1,x2,z1,0,-1},{x1,z2,x2,z2,0,1},{x1,z1,x1,z2,-1,0},{x2,z1,x2,z2,1,0}}) do
    local horiz = sd[5] == 0
    local L = horiz and (x2-x1) or (z2-z1)
    for t = 16, L-16, 40 do
      local lx = horiz and (x1+t) or (sd[1] - sd[5]*1.4)
      local lz = horiz and (sd[2] - sd[6]*1.4) or (z1+t)
      if free(lx, lz) then G.lamp(par, lx, lz, sd[5], sd[6]) end
      local tx = horiz and (x1+t+20) or (sd[1] - sd[5]*1.9)
      local tz = horiz and (sd[2] - sd[6]*1.9) or (z1+t+20)
      if t+20 < L-14 and free(tx, tz) then G.streetTree(par, tx, tz, Y0) end
    end
  end
end
function F.lot(par, x1, x2, z1, z2, alongX, fill)
  local Y0 = F.Y0
  G.part(par, Vector3.new(x2-x1, 0.32, z2-z1), CFrame.new((x1+x2)/2, Y0+0.16, (z1+z2)/2), C(62,64,72), Enum.Material.Asphalt, {name="ParkingLot"})
  local spots = {}
  if alongX then
    local x = x1 + 3
    while x + 9 <= x2 - 3 do
      for _,zz in ipairs({z1 + 8, z2 - 8}) do
        if z2 - z1 >= 30 or zz == z1 + 8 then
          G.part(par, Vector3.new(0.35, 0.06, 15), CFrame.new(x, Y0+0.34, zz), C(245,245,240), SP, {nc=true,ns=true})
          table.insert(spots, Vector3.new(x+4.5, Y0+0.32, zz))
        end
      end
      x += 9
    end
  else
    local z = z1 + 3
    while z + 9 <= z2 - 3 do
      for _,xx in ipairs({x1 + 8, x2 - 8}) do
        if x2 - x1 >= 30 or xx == x1 + 8 then
          G.part(par, Vector3.new(15, 0.06, 0.35), CFrame.new(xx, Y0+0.34, z), C(245,245,240), SP, {nc=true,ns=true})
          table.insert(spots, Vector3.new(xx, Y0+0.32, z+4.5))
        end
      end
      z += 9
    end
  end
  for _,s in ipairs(spots) do
    if math.random() < (fill or 0.5) then T.car(par, s.X, s.Z, (alongX and 0 or math.pi/2) + (math.random() < 0.5 and math.pi or 0), s.Y) end
  end
  return spots
end
function F.windows(par, cf, w, h, floors, fh, y0, col, frame)
  -- window band rows on the -Z face of cf (local), width w
  for f=0,floors-1 do
    local n = math.floor(w/5)
    for k=0,n-1 do
      local x = -w/2 + (k+0.5)*w/n
      G.part(par, Vector3.new(w/n - 1.4, fh*0.5, 0.25), cf*CFrame.new(x, y0 + f*fh + fh*0.55, -0.1), col or C(70,105,140), SP, {nc=true,ns=true,refl=0.2})
    end
  end
end
function F.box(par, size, cf, col, mat, opts) return G.part(par, size, cf, col, mat or SP, opts) end
function F.sign(par, size, cf, text, bg, fg) return G.sign(par, size, cf, text, bg, fg) end
function F.flag(par, x, z, col1, col2)
  local Y0 = F.Y0
  G.cyl(par, Vector3.new(x, Y0+12, z), 24, 0.35, C(220,220,225), Enum.Material.Metal)
  G.part(par, Vector3.new(0.1, 3, 5), CFrame.new(x, Y0+21.6, z+2.6), col1, SP, {nc=true,ns=true})
  if col2 then G.part(par, Vector3.new(0.12, 1, 5), CFrame.new(x, Y0+21.6, z+2.6), col2, SP, {nc=true,ns=true}) end
end
-- simple custom vehicles
function F.truck(par, cf, bodyCol, cabCol, label, extra)
  local m = Instance.new("Model") m.Name = label or "Truck"
  local L = 24
  G.part(m, Vector3.new(8, 8, 15), cf*CFrame.new(0, 6, 3.5), bodyCol, SP)
  G.part(m, Vector3.new(7.6, 6.5, 6.5), cf*CFrame.new(0, 5, -8.5), cabCol or bodyCol, SP)
  G.part(m, Vector3.new(7, 2.6, 0.3), cf*CFrame.new(0, 6.6, -11.8), C(40,52,66), SP, {nc=true,refl=0.3})
  G.part(m, Vector3.new(8.2, 1, 24), cf*CFrame.new(0, 1.8, -1), C(60,60,66), SP)
  for _,z in ipairs({-8, 4, 8.5}) do for _,s in ipairs({-1,1}) do G.part(m, Vector3.new(1.2, 3.2, 3.2), cf*CFrame.new(s*3.7, 1.6, z), C(25,25,28), SP, {nc=true, shape=Enum.PartType.Cylinder}) end end
  for _,x in ipairs({-2.8, 2.8}) do G.part(m, Vector3.new(1.2, 0.8, 0.2), cf*CFrame.new(x, 3.6, -11.8), C(255,246,220), Enum.Material.Neon, {nc=true,ns=true}) end
  if label then for _,s in ipairs({-1,1}) do G.sign(m, Vector3.new(12, 2.6, 0.2), cf*CFrame.new(s*4.05, 7, 3.5)*CFrame.Angles(0, s*math.pi/2, 0), label, bodyCol, (extra and extra.text) or C(255,255,255)) end end
  m.Parent = par
  return m
end
function F.lightbar(par, carPart, c1, c2)
  local cf = carPart.CFrame
  local top = cf * CFrame.new(0, carPart.Size.Y/2 - 0.2, 0)
  G.part(par, Vector3.new(4, 0.5, 0.9), top, C(40,40,44), SP, {nc=true,ns=true})
  G.part(par, Vector3.new(1.8, 0.5, 0.8), top*CFrame.new(-1, 0.4, 0), c1, Enum.Material.Neon, {nc=true,ns=true})
  G.part(par, Vector3.new(1.8, 0.5, 0.8), top*CFrame.new(1, 0.4, 0), c2, Enum.Material.Neon, {nc=true,ns=true})
end
return F
