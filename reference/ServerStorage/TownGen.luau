local G = require(game.ServerStorage.CityGen:Clone())
local T = {}
T.G = G
local C = G.C
local Y0 = 284.0
T.Y0 = Y0
G.Y0 = Y0
T.O = Vector3.new(760,0,-1450)
T.A, T.B = 290, 220
T.BOUNDS = {x1=-280, x2=1780, z1=-2280, z2=-420}
local O = T.O
local Terr = workspace.Terrain
function T.E(th, s) return Vector3.new(O.X + T.A*s*math.cos(th), 0, O.Z + T.B*s*math.sin(th)) end
function T.moatS(th) local b = math.max(0, math.cos(6*th))^4 return 1.15 + 0.08*b end
T.MOATW, T.RIVERW, T.CANALW = 42, 56, 30
function T.moatPts() local p = {} for i=0,120 do local th = i/120*2*math.pi p[#p+1] = T.E(th, T.moatS(th)) end return p end
function T.riverZ(x) return -2045 + 34*math.sin(x/170) + 16*math.sin(x/61) end
function T.riverPts() local p = {} for x=-320,1820,24 do p[#p+1] = Vector3.new(x,0,T.riverZ(x)) end return p end
function T.southCanalPts()
  local th = -math.pi/2 - 0.22
  local a = T.E(th, T.moatS(th))
  local p = {}
  for k=0,12 do local t=k/12 local x = a.X - 24*t local z = a.Z + (T.riverZ(a.X-24) - a.Z)*t p[#p+1] = Vector3.new(x + 10*math.sin(t*3.1),0,z) end
  return p
end
function T.northCanalPts()
  local th = math.pi/2 + 0.26
  local a = T.E(th, T.moatS(th))
  local p = {}
  for k=0,16 do local t=k/16 p[#p+1] = Vector3.new(a.X + 40*math.sin(t*4), 0, a.Z + (-380 - a.Z)*t) end
  return p
end
local function segDist(px,pz,a,b)
  local dx,dz = b.X-a.X, b.Z-a.Z
  local L2 = dx*dx+dz*dz
  local t = (L2>0) and math.clamp(((px-a.X)*dx+(pz-a.Z)*dz)/L2,0,1) or 0
  local qx,qz = a.X+dx*t, a.Z+dz*t
  return math.sqrt((px-qx)^2+(pz-qz)^2)
end
T.segDist = segDist
function T.polyDist(px,pz,pts) local best=math.huge for i=1,#pts-1 do local d=segDist(px,pz,pts[i],pts[i+1]) if d<best then best=d end end return best end
function T.waters()
  if not T._W then T._W = {{T.moatPts(),T.MOATW/2},{T.riverPts(),T.RIVERW/2},{T.southCanalPts(),T.CANALW/2},{T.northCanalPts(),T.CANALW/2}} end
  return T._W
end
function T.inWater(x,z,m) m = m or 0 for _,w in ipairs(T.waters()) do if T.polyDist(x,z,w[1]) < w[2]+m then return true end end return false end
-- terrain helpers
function T.paintSeg(a,b,w,mat,ext)
  local d = b-a local L = d.Magnitude if L < 0.1 then return end
  local mid = (a+b)/2
  local cf = CFrame.lookAt(Vector3.new(mid.X,279.95,mid.Z), Vector3.new(b.X,279.95,b.Z))
  Terr:FillBlock(cf, Vector3.new(w,3.9,L+(ext or 0)), mat)
end
function T.paintDisk(p,r,mat) Terr:FillCylinder(CFrame.new(p.X,279.95,p.Z), 3.9, r, mat) end
function T.carveSeg(a,b,w)
  local d = b-a local L = d.Magnitude if L < 0.1 then return end
  local mid = (a+b)/2
  local cf = CFrame.lookAt(Vector3.new(mid.X,0,mid.Z), Vector3.new(b.X,0,b.Z))
  Terr:FillBlock(cf+Vector3.new(0,278,0), Vector3.new(w,24,L+1), Enum.Material.Air)
  Terr:FillBlock(cf+Vector3.new(0,272.75,0), Vector3.new(w,13.5,L+1), Enum.Material.Water)
  Terr:FillBlock(cf+Vector3.new(0,264,0), Vector3.new(w,4,L+1), Enum.Material.Mud)
end
function T.carveDisk(p,r)
  Terr:FillCylinder(CFrame.new(p.X,278,p.Z), 24, r, Enum.Material.Air)
  Terr:FillCylinder(CFrame.new(p.X,272.75,p.Z), 13.5, r, Enum.Material.Water)
  Terr:FillCylinder(CFrame.new(p.X,264,p.Z), 4, r, Enum.Material.Mud)
end
function T.carveAll()
  for _,w in ipairs(T.waters()) do
    local pts, hw = w[1], w[2]
    for i=1,#pts-1 do T.carveSeg(pts[i],pts[i+1],hw*2) T.carveDisk(pts[i],hw) end
    T.carveDisk(pts[#pts],hw)
    task.wait()
  end
end
-- ================= road network =================
local rad = math.rad
T.GATES = {rad(30),rad(90),rad(150),rad(210),rad(270),rad(330)}
T.SQ = {hx=48, hz=38}
local function inBounds(p, m) m = m or 0 local b = T.BOUNDS return p.X > b.x1+m and p.X < b.x2-m and p.Z > b.z1+m and p.Z < b.z2-m end
T.inBounds = inBounds
local function ellNorm(p) return math.sqrt(((p.X-O.X)/T.A)^2 + ((p.Z-O.Z)/T.B)^2) end
T.ellNorm = ellNorm
-- split a polyline into runs that are inside bounds and (optionally) out of water
local function clip(pts, w, allowWater)
  local runs, cur = {}, {}
  for i=1,#pts do
    local p = pts[i]
    local ok = inBounds(p, w/2+4) and (allowWater or not T.inWater(p.X,p.Z,w/2+4))
    if ok then cur[#cur+1] = p else if #cur >= 2 then runs[#runs+1] = cur end cur = {} end
  end
  if #cur >= 2 then runs[#runs+1] = cur end
  return runs
end
function T.arc(s, th1, th2, step)
  local n = math.max(2, math.ceil(math.abs(th2-th1)*T.A*s/(step or 26)))
  local p = {}
  for i=0,n do p[#p+1] = T.E(th1 + (th2-th1)*i/n, s) end
  return p
end
function T.network()
  if T._NET then return T._NET end
  local R = {}
  local function add(pts, w, mat, kind, allowWater)
    for _,run in ipairs(clip(pts, w, allowWater)) do R[#R+1] = {pts=run, w=w, mat=mat, kind=kind} end
  end
  local rng = Random.new(77)
  local COB, ASP = Enum.Material.Cobblestone, Enum.Material.Asphalt
  -- old town inner ring street
  add(T.arc(0.97, 0, 2*math.pi, 22), 12, COB, "old")
  -- gate streets, bridges, radials
  for _,g in ipairs(T.GATES) do
    local dir = Vector3.new(math.cos(g)*T.A, 0, math.sin(g)*T.B).Unit
    -- start at the square's edge
    local t = math.min(T.SQ.hx/math.max(math.abs(dir.X),1e-3), T.SQ.hz/math.max(math.abs(dir.Z),1e-3))
    local p0 = O + dir*t
    add({p0, T.E(g, 0.97)}, 15, COB, "oldmain")
    add({T.E(g, 0.97), T.E(g, 1.42)}, 16, COB, "bridge", true)
    local pts = {T.E(g,1.42)}
    local s = 1.42
    while true do s = s + 0.12 local p = T.E(g, s) if not inBounds(p, 6) then break end pts[#pts+1] = p end
    add(pts, 22, ASP, "main", true)
  end
  -- jittered medieval alleys
  local nodes = {}
  for i=-7,7 do for j=-6,6 do
    local p = Vector3.new(O.X + i*44 + rng:NextNumber(-11,11), 0, O.Z + j*40 + rng:NextNumber(-10,10))
    local inSq = math.abs(p.X-O.X) < T.SQ.hx+6 and math.abs(p.Z-O.Z) < T.SQ.hz+6
    if ellNorm(p) < 0.9 and not inSq then nodes[i..","..j] = p end
  end end
  for i=-7,7 do for j=-6,6 do
    local p = nodes[i..","..j]
    if p then
      for _,nb in ipairs({{i+1,j},{i,j+1}}) do
        local q = nodes[nb[1]..","..nb[2]]
        if q and rng:NextNumber() < 0.72 then
          local mid = (p+q)/2
          if not (math.abs(mid.X-O.X) < T.SQ.hx+4 and math.abs(mid.Z-O.Z) < T.SQ.hz+4) then add({p,q}, 10, COB, "alley") end
        end
      end
      if ellNorm(p) > 0.72 and rng:NextNumber() < 0.55 then
        local th = math.atan2((p.Z-O.Z)/T.B, (p.X-O.X)/T.A)
        add({p, T.E(th, 0.97)}, 10, COB, "alley")
      end
    end
  end end
  -- outer rings
  add(T.arc(1.42, 0, 2*math.pi, 24), 22, ASP, "main", true)
  add(T.arc(2.05, 0, 2*math.pi, 24), 20, ASP, "main", true)
  add(T.arc(2.85, 0, 2*math.pi, 24), 20, ASP, "main", true)
  -- residential arcs between gates (curved streets) + connectors
  local G6 = T.GATES
  for k=1,#G6 do
    local a1 = G6[k]
    local a2 = (k < #G6) and G6[k+1] or (G6[1] + 2*math.pi)
    local inset = 0.0
    for _,s in ipairs({1.63, 1.84, 2.3, 2.57, 3.12, 3.38, 3.64, 3.9, 4.16}) do
      add(T.arc(s, a1+inset, a2-inset, 22), 14, ASP, "street")
    end
    local mid = (a1+a2)/2
    for _,sr in ipairs({{1.42,2.05},{2.05,2.85},{2.85,4.3}}) do
      local pts = {} local s = sr[1]
      while s <= sr[2]+1e-6 do pts[#pts+1] = T.E(mid, s) s = s + 0.1 end
      add(pts, 14, ASP, "street")
    end
    for _,f in ipairs({0.27, 0.73}) do
      local th = a1 + (a2-a1)*f
      local pts = {} local s = 2.05
      while s <= 2.85+1e-6 do pts[#pts+1] = T.E(th, s) s = s + 0.1 end
      add(pts, 14, ASP, "street")
    end
  end
  T._NET = R
  return R
end
function T.paintNetwork()
  local R = T.network()
  local PAV = Enum.Material.Pavement
  -- sidewalks first
  for _,r in ipairs(R) do
    if r.kind == "main" or r.kind == "street" then
      local sw = (r.kind=="main") and 12 or 9
      for i=1,#r.pts-1 do T.paintSeg(r.pts[i], r.pts[i+1], r.w+sw, PAV, 2) T.paintDisk(r.pts[i], (r.w+sw)/2, PAV) end
      T.paintDisk(r.pts[#r.pts], (r.w+sw)/2, PAV)
    end
  end
  task.wait()
  for _,r in ipairs(R) do
    for i=1,#r.pts-1 do T.paintSeg(r.pts[i], r.pts[i+1], r.w, r.mat, 2) T.paintDisk(r.pts[i], r.w/2, r.mat) end
    T.paintDisk(r.pts[#r.pts], r.w/2, r.mat)
  end
end

-- ================= placement helpers =================
local CELL = 40
local function key(cx,cz) return cx..":"..cz end
function T.buildRoadIndex()
  local idx = {}
  for _,r in ipairs(T.network()) do
    for i=1,#r.pts-1 do
      local a,b = r.pts[i], r.pts[i+1]
      local seg = {a=a,b=b,hw=r.w/2,kind=r.kind}
      local x1,x2 = math.min(a.X,b.X)-r.w, math.max(a.X,b.X)+r.w
      local z1,z2 = math.min(a.Z,b.Z)-r.w, math.max(a.Z,b.Z)+r.w
      for cx=math.floor(x1/CELL),math.floor(x2/CELL) do for cz=math.floor(z1/CELL),math.floor(z2/CELL) do
        local k = key(cx,cz) idx[k] = idx[k] or {} table.insert(idx[k], seg)
      end end
    end
  end
  T._RI = idx
end
function T.roadClear(x,z,clear)
  local l = T._RI[key(math.floor(x/CELL),math.floor(z/CELL))]
  if not l then return true end
  for _,s in ipairs(l) do if segDist(x,z,s.a,s.b) < s.hw + clear then return false end end
  return true
end
-- oriented rectangles
T._OB = {}
local function corners(c, ux, uz, hw, hd)
  -- ux,uz: unit along width; normal = (-uz, ux)
  local nx, nz = -uz, ux
  return {
    Vector3.new(c.X + ux*hw + nx*hd, 0, c.Z + uz*hw + nz*hd),
    Vector3.new(c.X - ux*hw + nx*hd, 0, c.Z - uz*hw + nz*hd),
    Vector3.new(c.X - ux*hw - nx*hd, 0, c.Z - uz*hw - nz*hd),
    Vector3.new(c.X + ux*hw - nx*hd, 0, c.Z + uz*hw - nz*hd),
  }
end
T.corners = corners
local function proj(pts, ax, az) local mn, mx = math.huge, -math.huge for _,p in ipairs(pts) do local v = p.X*ax + p.Z*az if v<mn then mn=v end if v>mx then mx=v end end return mn, mx end
local function sat(A, B)
  for _,poly in ipairs({A,B}) do
    for i=1,4 do
      local p1, p2 = poly[i], poly[i%4+1]
      local ex, ez = p2.X-p1.X, p2.Z-p1.Z
      local ax, az = -ez, ex
      local a1,a2 = proj(A,ax,az) local b1,b2 = proj(B,ax,az)
      if a2 < b1 + 0.01 or b2 < a1 + 0.01 then return false end
    end
  end
  return true
end
function T.obFree(cs)
  local x1,x2,z1,z2 = math.huge,-math.huge,math.huge,-math.huge
  for _,p in ipairs(cs) do x1=math.min(x1,p.X) x2=math.max(x2,p.X) z1=math.min(z1,p.Z) z2=math.max(z2,p.Z) end
  for cx=math.floor(x1/CELL),math.floor(x2/CELL) do for cz=math.floor(z1/CELL),math.floor(z2/CELL) do
    local l = T._OB[key(cx,cz)]
    if l then for _,o in ipairs(l) do if sat(cs,o) then return false end end end
  end end
  return true
end
function T.obAdd(cs)
  local x1,x2,z1,z2 = math.huge,-math.huge,math.huge,-math.huge
  for _,p in ipairs(cs) do x1=math.min(x1,p.X) x2=math.max(x2,p.X) z1=math.min(z1,p.Z) z2=math.max(z2,p.Z) end
  for cx=math.floor(x1/CELL),math.floor(x2/CELL) do for cz=math.floor(z1/CELL),math.floor(z2/CELL) do
    local k = key(cx,cz) T._OB[k] = T._OB[k] or {} table.insert(T._OB[k], cs)
  end end
end
-- test a footprint: roads, water, custom predicate
function T.footOK(c, ux, uz, hw, hd, clear, pred)
  local cs = corners(c, ux, uz, hw, hd)
  local samples = {c}
  for _,p in ipairs(cs) do samples[#samples+1] = p end
  for i=1,4 do samples[#samples+1] = (cs[i]+cs[i%4+1])/2 end
  for _,p in ipairs(samples) do
    if not T.inBounds(p, 6) then return nil end
    if T.inWater(p.X,p.Z,3) then return nil end
    if not T.roadClear(p.X,p.Z,clear) then return nil end
    if pred and not pred(p) then return nil end
  end
  if not T.obFree(cs) then return nil end
  return cs
end
-- ================= buildings =================
local SP = G.SP
T.WALLS = {C(150,70,55),C(170,92,66),C(125,62,50),C(190,110,80),C(236,226,204),C(242,240,232),C(214,176,110),C(150,162,172),C(70,96,80),C(196,150,120),C(220,205,180),C(110,60,55)}
T.ROOFS = {C(92,52,42),C(160,72,46),C(72,72,78),C(124,62,42),C(140,60,40),C(60,60,66)}
local function wedge(parent, size, cf, col)
  local w = Instance.new("WedgePart") w.Anchored = true w.Size = size w.CFrame = cf w.Color = col w.Material = SP
  w.TopSurface = Enum.SurfaceType.Smooth w.BottomSurface = Enum.SurfaceType.Smooth w.Parent = parent return w
end
T.wedge = wedge
-- window on the -Z face of cf frame (local coordinates)
local function window(parent, cf, x, y, zf, ww, wh, frameCol)
  G.part(parent, Vector3.new(ww, wh, 0.3), cf*CFrame.new(x, y, zf-0.1), frameCol, SP, {nc=true,ns=true})
  G.part(parent, Vector3.new(ww-0.6, wh-0.6, 0.2), cf*CFrame.new(x, y, zf-0.22), C(48,58,74), SP, {nc=true,ns=true,refl=0.2})
end
T.window = window
-- gabled town house; cf = ground centre, -Z faces the street
function T.oldHouse(parent, cf, w, d, floors, opts)
  opts = opts or {}
  local m = Instance.new("Model") m.Name = "House"
  local fh = 9
  local H = floors*fh
  local wall = opts.wall or G.pick(T.WALLS)
  local roof = opts.roof or G.pick(T.ROOFS)
  local trim = (wall.R+wall.G+wall.B > 2.1) and C(120,110,100) or C(240,238,230)
  G.part(m, Vector3.new(w, H+2, d), cf*CFrame.new(0, H/2-1, 0), wall, SP, {name="Body"})
  local rh = w*G.r(0.5,0.75)
  -- roof ridge runs away from the street (gable faces street)
  wedge(m, Vector3.new(d+0.8, rh, w/2+0.35), cf*CFrame.new(-w/4-0.08, H+rh/2, 0)*CFrame.Angles(0, math.pi/2, 0), roof)
  wedge(m, Vector3.new(d+0.8, rh, w/2+0.35), cf*CFrame.new( w/4+0.08, H+rh/2, 0)*CFrame.Angles(0,-math.pi/2, 0), roof)
  local zf = -d/2
  if opts.stepped then
    local steps = 3
    for k=0,steps-1 do
      local sw = w*(1 - k/steps)
      G.part(m, Vector3.new(sw, rh/steps+0.4, 0.9), cf*CFrame.new(0, H + (k+0.5)*rh/steps, zf+0.15), wall, SP)
    end
    G.part(m, Vector3.new(1, 1.6, 1), cf*CFrame.new(0, H+rh+0.8, zf+0.15), trim, SP, {nc=true})
  else
    wedge(m, Vector3.new(0.8, rh-0.2, w/2-0.1), cf*CFrame.new(-w/4, H+(rh-0.2)/2, zf+0.5)*CFrame.Angles(0, math.pi/2, 0), wall)
    wedge(m, Vector3.new(0.8, rh-0.2, w/2-0.1), cf*CFrame.new( w/4, H+(rh-0.2)/2, zf+0.5)*CFrame.Angles(0,-math.pi/2, 0), wall)
  end
  -- cornice line
  G.part(m, Vector3.new(w+0.3, 0.5, 0.5), cf*CFrame.new(0, H-0.2, zf-0.1), trim, SP, {nc=true,ns=true})
  local k = (w >= 11) and 3 or 2
  local ww = math.min(2.8, w/(k+1))
  for f=0,floors-1 do
    for i=1,k do
      local x = -w/2 + i*w/(k+1)
      if f == 0 and i == math.ceil(k/2) then
        G.part(m, Vector3.new(3, 6.4, 0.3), cf*CFrame.new(x, 3.2, zf-0.12), G.pick({C(70,45,35),C(40,60,50),C(30,40,70),C(120,30,35)}), SP, {nc=true,ns=true})
        G.part(m, Vector3.new(3.6, 0.5, 0.6), cf*CFrame.new(x, 6.7, zf-0.25), trim, SP, {nc=true,ns=true})
      else
        window(m, cf, x, f*fh + 4.6, zf, ww, (f==0) and 4.4 or 4.8, trim)
      end
    end
  end
  window(m, cf, 0, H + rh*0.32, zf, math.min(2.2, w*0.2), 2.6, trim)
  if G.chance(0.35) then G.part(m, Vector3.new(1.6, rh*0.7, 1.6), cf*CFrame.new(G.r(-w/4,w/4), H + rh*0.6, G.r(0, d/3)), C(110,55,45), SP, {nc=true}) end
  m.Parent = parent
  return m
end
-- fill both sides of every road polyline of given kinds
function T.lineHouses(parent, kinds, P)
  local built = 0
  for ri,r in ipairs(T.network()) do
    if kinds[r.kind] then
      for i=1,#r.pts-1 do
        local a,b = r.pts[i], r.pts[i+1]
        local L = (b-a).Magnitude
        local u = (b-a).Unit
        local n = Vector3.new(-u.Z,0,u.X)
        for _,s in ipairs({-1,1}) do
          local t = G.r(0,3)
          while t < L - 4 do
            local w = G.r(P.wmin, P.wmax)
            local d = G.r(P.dmin, P.dmax)
            local c = a + u*(t + w/2) + n*s*(r.w/2 + P.setback + d/2)
            local cs = T.footOK(c, u.X, u.Z, w/2, d/2, P.clear or 1.2, P.pred)
            if cs then
              local face = c - n*s
              local cf = CFrame.lookAt(Vector3.new(c.X, Y0, c.Z), Vector3.new(face.X, Y0, face.Z))
              P.build(parent, cf, w, d)
              T.obAdd(cs)
              built += 1
              t = t + w + G.r(P.gapMin or 0, P.gapMax or 0.6)
            else
              t = t + 3
            end
          end
        end
      end
      if ri % 8 == 0 then task.wait() end
    end
  end
  return built
end

-- ================= suburbs =================
T.CARS = {"Car_Medium","Car_Small","Car_Muscle","Var_Medium_Red","Var_Medium_White","Var_Medium_Black","Var_Medium_Green","Var_Small_Yellow","Var_Small_White","Var_Small_Silver","Var_Small_Orange","Var_Muscle_Black","Var_Muscle_Green","Var_Muscle_Red","Var_Muscle_Purple","Var_Medium_White","Var_Small_Silver","Var_Small_White","Var_Medium_Black"}
function T.car(parent, x, z, rot, gy)
  local name = G.chance(0.04) and "Car_Taxi" or (G.chance(0.02) and "Var_Medium_Warden" or G.pick(T.CARS))
  local c = G.kit(parent, name, x, z, rot, gy)
  if c and c:IsA("BasePart") then
    local s = G.r(0.71, 0.79)
    local s2 = s*G.r(0.97, 1.03)
    local bottom = c.Position.Y - c.Size.Y/2
    c.Size = Vector3.new(c.Size.X*s2, c.Size.Y*s2, c.Size.Z*s)
    c.Position = Vector3.new(c.Position.X, bottom + c.Size.Y/2, c.Position.Z)
  end
  return c
end
function T.thetaS(p) return math.atan2((p.Z-O.Z)/T.B, (p.X-O.X)/T.A), T.ellNorm(p) end
local function angIn(th, a1, a2) th = th % (2*math.pi) a1 = a1 % (2*math.pi) a2 = a2 % (2*math.pi) if a1 <= a2 then return th >= a1 and th <= a2 end return th >= a1 or th <= a2 end
T.angIn = angIn
-- reserved zones (no housing)
T.HQ = {x1=1192, x2=1328, z1=-1540, z2=-1360}
T.ZONES = {
  {kind="sports", a1=math.rad(36), a2=math.rad(84), s1=2.08, s2=2.82},
  {kind="park",   a1=math.rad(156), a2=math.rad(204), s1=2.88, s2=3.7},
  {kind="mall",   a1=math.rad(222), a2=math.rad(256), s1=2.08, s2=2.3},
  {kind="park2",  a1=math.rad(264), a2=math.rad(276), s1=1.45, s2=2.02},
}
function T.zoneAt(p)
  if p.X > T.HQ.x1-4 and p.X < T.HQ.x2+4 and p.Z > T.HQ.z1-4 and p.Z < T.HQ.z2+4 then return "hq" end
  local th, s = T.thetaS(p)
  for _,z in ipairs(T.ZONES) do if angIn(th, z.a1, z.a2) and s >= z.s1 and s <= z.s2 then return z.kind end end
  if T.inWater(p.X,p.Z,14) then return "shore" end
  return nil
end
T.BRICKS = {C(150,72,56),C(168,96,70),C(126,64,52),C(186,120,84),C(200,160,110),C(214,196,160),C(150,120,100),C(110,70,60),C(232,224,206)}
T.SROOFS = {C(70,72,80),C(60,60,66),C(150,70,46),C(120,58,40),C(90,92,98)}
-- terraced row; cf = ground centre, -Z faces the street
function T.row(parent, cf, w, d, opts)
  opts = opts or {}
  local m = Instance.new("Model") m.Name = "Row"
  local floors = opts.floors or 2
  local fh = 8.5
  local H = floors*fh
  local wall = opts.wall or G.pick(T.BRICKS)
  local roof = opts.roof or G.pick(T.SROOFS)
  local units = math.max(1, math.floor(w/ (opts.uw or 8.5) + 0.5))
  local uw = w/units
  G.part(m, Vector3.new(w, H+1.5, d), cf*CFrame.new(0, H/2-0.75, 0), wall, SP, {name="Body"})
  local rh = d*G.r(0.32,0.45)
  T.wedge(m, Vector3.new(w+0.8, rh, d/2+0.6), cf*CFrame.new(0, H+rh/2, -d/4-0.3), roof)
  T.wedge(m, Vector3.new(w+0.8, rh, d/2+0.6), cf*CFrame.new(0, H+rh/2, d/4+0.3)*CFrame.Angles(0,math.pi,0), roof)
  local zf = -d/2
  local glass = C(46,56,72)
  local frame = (wall.R+wall.G+wall.B > 2) and C(90,80,72) or C(238,236,228)
  for i=0,units-1 do
    local x0 = -w/2 + uw*(i+0.5)
    local flip = (i%2==0) and 1 or -1
    G.part(m, Vector3.new(1.9, 6.2, 0.3), cf*CFrame.new(x0 + flip*(uw/2-1.6), 3.1, zf-0.12), G.pick({C(70,45,35),C(40,60,50),C(30,40,70),C(230,230,225),C(120,30,35)}), SP, {nc=true,ns=true})
    G.part(m, Vector3.new(uw*0.5, 3.8, 0.3), cf*CFrame.new(x0 - flip*0.9, 4.2, zf-0.12), glass, SP, {nc=true,ns=true,refl=0.2})
    for f=1,floors-1 do
      G.part(m, Vector3.new(uw*0.62, 3.6, 0.3), cf*CFrame.new(x0, f*fh+4.2, zf-0.12), glass, SP, {nc=true,ns=true,refl=0.2})
    end
    if i > 0 then G.part(m, Vector3.new(0.35, H, 0.5), cf*CFrame.new(-w/2+uw*i, H/2, zf-0.1), frame, SP, {nc=true,ns=true}) end
    if G.chance(0.25) then G.part(m, Vector3.new(uw*0.4, 2.2, 2.4), cf*CFrame.new(x0, H+rh*0.45, -d/4+0.2), roof:Lerp(C(255,255,255),0.15), SP, {nc=true}) end
  end
  -- front garden hedge
  if opts.hedge ~= false then
    G.part(m, Vector3.new(w, 1.4, 0.9), cf*CFrame.new(0, 0.7, zf - (opts.garden or 5) + 0.6), C(70,118,62), SP, {nc=true})
  end
  m.Parent = parent
  return m
end
-- flat-roof apartment block with ribbon windows
function T.apt(parent, cf, w, d, floors)
  local m = Instance.new("Model") m.Name = "Apartment"
  local fh = 9
  local H = floors*fh
  local wall = G.pick({C(214,200,176),C(190,120,90),C(230,228,220),C(160,150,140),C(170,96,72),C(205,190,165)})
  G.part(m, Vector3.new(w, H+1, d), cf*CFrame.new(0, H/2-0.5, 0), wall, SP, {name="Body"})
  G.part(m, Vector3.new(w+0.8, 1, d+0.8), cf*CFrame.new(0, H+0.5, 0), wall:Lerp(C(0,0,0),0.2), SP, {nc=true})
  local glass = C(46,56,72)
  for f=0,floors-1 do
    for _,s in ipairs({-1,1}) do
      G.part(m, Vector3.new(w-3, 4, 0.3), cf*CFrame.new(0, f*fh+4.6, s*(d/2+0.12)), glass, SP, {nc=true,ns=true,refl=0.2})
    end
    if f > 0 and G.chance(0.6) then
      G.part(m, Vector3.new(w-2, 0.5, 2.2), cf*CFrame.new(0, f*fh+2.3, -d/2-1.1), wall:Lerp(C(255,255,255),0.4), SP, {nc=true})
      G.part(m, Vector3.new(w-2, 1.6, 0.2), cf*CFrame.new(0, f*fh+3.3, -d/2-2.1), C(190,215,230), Enum.Material.Glass, {nc=true,tr=0.4,ns=true})
    end
  end
  G.part(m, Vector3.new(4, 7, 0.4), cf*CFrame.new(0, 3.5, -d/2-0.15), C(60,60,66), SP, {nc=true,ns=true})
  m.Parent = parent
  return m
end
function T.loadOB(folder)
  for _,d in ipairs(folder:GetDescendants()) do
    if d:IsA("BasePart") and d.Name == "Body" then
      local cf = d.CFrame
      local r = cf.RightVector
      T.obAdd(T.corners(Vector3.new(cf.X,0,cf.Z), r.X, r.Z, d.Size.X/2, d.Size.Z/2))
    end
  end
end

return T
