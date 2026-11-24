local T = require(game.ServerStorage.TownGen:Clone())
local G = T.G
G.KIT = game.ServerStorage.CityKit
local C = G.C
local M = {T=T, G=G}
local Y0 = 284.0
G.Y0 = Y0 T.Y0 = Y0 M.Y0 = Y0
T.A, T.B = 290, 240
T.BOUNDS = {x1=-280, x2=1780, z1=-2280, z2=-420}
T.waters = function() return {} end
local O = T.O
local rad = math.rad
function M.sOut(th) return 2.8 + 0.38*math.sin(3*th+0.7) + 0.22*math.sin(5*th+2.1) + 0.1*math.sin(7*th) end
M.ZONES = {
  {name="park",     c=T.E(rad(150),0.56), r=92, irr=true, noStreet=true},
  {name="skytower", c=T.E(rad(35),0.47),  r=40, noStreet=true},
  {name="roundabout", c=O, r=34},
  {name="hq",       rect={x1=1188,x2=1332,z1=-1542,z2=-1358}, noStreet=true, noMain=true},
  {name="westpark", c=T.E(rad(195),1.55), r=105, noStreet=true},
  {name="stadium",  c=T.E(rad(272),1.6),  r=112, noStreet=true, noMain=true},
  {name="plaza",    c=T.E(rad(100),1.45), r=46, noStreet=true},
}
function M.inZone(p, z, margin)
  margin = margin or 0
  if z.rect then local r = z.rect return p.X > r.x1-margin and p.X < r.x2+margin and p.Z > r.z1-margin and p.Z < r.z2+margin end
  local dx, dz = p.X-z.c.X, p.Z-z.c.Z
  local R = z.r
  if z.irr then local a = math.atan2(dz,dx) R = z.r*(1 + 0.22*math.sin(3*a+1) + 0.1*math.sin(5*a)) end
  return math.sqrt(dx*dx+dz*dz) < R + margin
end
function M.zoneAt(p, margin) for _,z in ipairs(M.ZONES) do if M.inZone(p,z,margin) then return z end end return nil end
function M.zone(name) for _,z in ipairs(M.ZONES) do if z.name==name then return z end end end
local function line(a,b,step) local L=(b-a).Magnitude local n=math.max(1,math.ceil(L/step)) local pts={} for i=0,n do pts[#pts+1]=a+(b-a)*(i/n) end return pts end
M.line = line
local function insideCity(p, extra) local th,s = T.thetaS(p) return s < M.sOut(th) + (extra or 0) end
M.insideCity = insideCity
M.RAD = {20,68,118,163,205,248,292,335}
function M.network()
  if M._NET then return M._NET end
  local R = {}
  local ASP = Enum.Material.Asphalt
  local function add(pts, w, kind, pred)
    local cur = {}
    local function flush() if #cur >= 2 then R[#R+1] = {pts=cur, w=w, mat=ASP, kind=kind} end cur = {} end
    for _,p in ipairs(pts) do
      local ok = T.inBounds(p, w/2+4)
      if ok and kind ~= "access" then
        for _,z in ipairs(M.ZONES) do
          if (kind=="main" and z.noMain) or (kind~="main" and z.noStreet) then
            if M.inZone(p, z, w/2+3) then ok = false break end
          end
        end
      end
      if ok and pred and not pred(p) then ok = false end
      if ok then cur[#cur+1] = p else flush() end
    end
    flush()
  end
  add(T.arc(1.0, 0, 2*math.pi, 22), 26, "main")
  do local pts = {} for i=0,220 do local th = i/220*2*math.pi pts[#pts+1] = T.E(th, 2.1 + 0.1*math.sin(4*th + math.pi/2)) end add(pts, 22, "main", function(p) return insideCity(p, 0.02) end) end
  for _,deg in ipairs(M.RAD) do
    local th0 = rad(deg) local pts = {} local s = 1.0
    while s < 3.9 do pts[#pts+1] = T.E(th0 + 0.07*math.sin(s*2.3), s) s = s + 0.06 end
    add(pts, 22, "main", function(p) return insideCity(p, 0.05) end)
  end
  do local d = Vector3.new(math.cos(rad(38)),0,math.sin(rad(38))) add(line(O-d*1100, O+d*1100, 20), 22, "main", function(p) return insideCity(p, 0) end) end
  do local d = Vector3.new(math.cos(rad(-62)),0,math.sin(rad(-62))) add(line(O, O+d*1100, 20), 22, "main", function(p) local th,s = T.thetaS(p) return s > 0.25 and insideCity(p, 0) end) end
  -- downtown grid (slightly rotated)
  local ux = Vector3.new(math.cos(rad(8)),0,math.sin(rad(8))) local vx = Vector3.new(-ux.Z,0,ux.X)
  local function dt(p) return T.ellNorm(p) < 1.02 end
  for k=-5,5 do local b = O + vx*(k*84+20) add(line(b-ux*420, b+ux*420, 16), 18, "street", dt) end
  for k=-6,6 do local b = O + ux*(k*94+30) add(line(b-vx*420, b+vx*420, 16), 18, "street", dt) end
  -- every sector between radials gets its own rotated grid
  local rng = Random.new(91)
  for k=1,#M.RAD do
    local a1 = rad(M.RAD[k]) local a2 = rad(M.RAD[k % #M.RAD + 1]) if a2 <= a1 then a2 = a2 + 2*math.pi end
    local mid = (a1+a2)/2
    local origin = T.E(mid, 1.0)
    local outward = (T.E(mid, 1.1) - origin).Unit
    local u = CFrame.Angles(0, rad(rng:NextNumber(-16,16)), 0):VectorToWorldSpace(outward)
    local v = Vector3.new(-u.Z,0,u.X)
    local su, sv = rng:NextNumber(86,112), rng:NextNumber(92,122)
    local curve = rng:NextNumber(-0.00009, 0.00009)
    local function pred(p)
      local th, s = T.thetaS(p)
      if s < 0.99 or s > M.sOut(th) - 0.03 then return false end
      return T.angIn(th, a1-0.012, a2+0.012)
    end
    for i=-12,12 do
      local b = origin + v*(i*sv + rng:NextNumber(-10,10))
      local pts = {}
      for t=-100,1300,16 do local q = b + u*t + v*(curve*t*t) pts[#pts+1] = q end
      add(pts, 16, "street", pred)
    end
    for j=1,14 do local b = origin + u*(j*su + rng:NextNumber(-8,8)) add(line(b-v*1400, b+v*1400, 16), 16, "street", pred) end
  end
  -- access drive to the Traffic Warden HQ plot
  add(line(T.E(0,1.0), Vector3.new(1190,0,-1450), 12), 20, "access")
  M._NET = R
  return R
end
T.network = M.network
-- heights: several tower clusters of different size
M.CL = {
  {c=O, sig=240, amp=1.0},
  {c=T.E(rad(55),1.8), sig=150, amp=0.78},
  {c=T.E(rad(225),1.75), sig=125, amp=0.6},
  {c=T.E(rad(325),1.55), sig=105, amp=0.5},
  {c=T.E(rad(130),2.3), sig=90, amp=0.42},
}
function M.peak(p)
  local m = 0
  for _,c in ipairs(M.CL) do local d = (Vector3.new(p.X,0,p.Z) - Vector3.new(c.c.X,0,c.c.Z)).Magnitude m = math.max(m, c.amp*math.exp(-(d/c.sig)^2)) end
  return m
end
function M.floorsAt(p)
  local pk = M.peak(p)
  local f = 3 + pk*36
  local r = G.r(0,1)
  if r < 0.2 then f = f*G.r(0.22,0.5) elseif r > 0.84 then f = f*G.r(1.2,1.5) else f = f*G.r(0.65,1.1) end
  return math.max(2, math.floor(f+0.5))
end
function M.build(parent, cf, w, d, ctx)
  local c = cf.Position
  local p = Vector3.new(c.X,0,c.Z)
  local floors = M.floorsAt(p)
  if ctx.maxFloors then floors = math.min(floors, ctx.maxFloors) end
  local m
  if floors <= 3 and ctx.rowsOK and G.chance(0.65) then
    m = T.row(parent, cf, w, math.min(d,14), {floors=math.max(1,floors-1), garden=3})
  else
    local st
    if floors >= 14 then st = G.chance(0.78) and G.STYLES.tower() or G.STYLES.mid()
    elseif floors >= 6 then st = G.chance(0.12) and G.STYLES.tower() or G.STYLES.mid()
    else st = G.STYLES.lowrise() end
    if floors < 10 and (st.kind=="round" or st.kind=="podium" or st.kind=="setback") then st.kind = nil end
    local top
    m, top = G.building(parent, c.X, c.Z, w, d, floors, st, Vector3.new(0,0,-1))
    local H = top - Y0
    if H > 50 and G.chance(ctx.ad or 0.25) then
      local bh = math.min(H*0.4, 44) local bw = math.min(bh*0.62, w*0.8)
      if G.chance(0.5) then bw = math.min(w*0.75, 34) bh = bw*0.56 end
      local yc = Y0 + math.min(H*0.6, H - bh/2 - 4)
      if yc - bh/2 > Y0 + 14 then local bp = Vector3.new(c.X, yc, c.Z - d/2 - 0.9) G.billboard(m, CFrame.lookAt(bp, bp + Vector3.new(0,0,-1)), bw, bh) end
    end
    local rot = cf - cf.Position
    m:PivotTo(CFrame.new(c.X,0,c.Z) * rot * CFrame.new(-c.X,0,-c.Z) * m:GetPivot())
  end
  local r = cf.RightVector
  m:SetAttribute("FC", p) m:SetAttribute("FU", Vector3.new(r.X,0,r.Z)) m:SetAttribute("FS", Vector3.new(w/2,0,d/2))
  if G.chance(ctx.car or 0.33) then
    local cp = (cf * CFrame.new(G.r(-w/3,w/3), 0, -(d/2 + ctx.setback + 3.4))).Position
    T.car(parent, cp.X, cp.Z, math.atan2(r.X, r.Z) + (G.chance(0.5) and math.pi or 0), Y0)
  end
  return m
end
function M.loadOB(folder)
  for _,x in ipairs(folder:GetDescendants()) do
    local c = x:GetAttribute("FC")
    if c then local u = x:GetAttribute("FU") local s = x:GetAttribute("FS") T.obAdd(T.corners(c, u.X, u.Z, s.X, s.Z)) end
  end
end
function M.reserveZones()
  for _,z in ipairs(M.ZONES) do
    if z.rect then local r = z.rect T.obAdd(T.corners(Vector3.new((r.x1+r.x2)/2,0,(r.z1+r.z2)/2), 1, 0, (r.x2-r.x1)/2, (r.z2-r.z1)/2))
    else local R = z.r*(z.irr and 1.3 or 1) T.obAdd(T.corners(z.c, 1, 0, R*0.75, R*0.75)) end
  end
end
-- continuous frontage placement along whole polylines
function M.frontage(parent, kinds, P)
  local built = 0
  for ri,r in ipairs(T.network()) do
    if kinds[r.kind] then
      local pts = r.pts
      local cum = {0}
      for i=2,#pts do cum[i] = cum[i-1] + (pts[i]-pts[i-1]).Magnitude end
      local total = cum[#pts]
      local function at(t)
        t = math.clamp(t, 0, total)
        local i = 1
        while i < #pts-1 and cum[i+1] < t do i = i + 1 end
        local a, b = pts[i], pts[i+1]
        local f = (t - cum[i]) / math.max(cum[i+1]-cum[i], 1e-3)
        return a + (b-a)*f, (b-a).Unit
      end
      for _,s in ipairs({-1,1}) do
        local t = G.r(0, 6)
        while t < total - 6 do
          local placed = false
          local w0 = G.r(P.wmin, P.wmax)
          local d = G.r(P.dmin, P.dmax)
          for _,scale in ipairs({1, 0.72, 0.5}) do
            local w = w0*scale
            if w >= (P.wabs or 10) then
              local c0, u = at(t + w/2)
              local n = Vector3.new(-u.Z,0,u.X)
              local dd = d
              for _,ds in ipairs({1, 0.75}) do
                dd = d*ds
                local c = c0 + n*s*(r.w/2 + P.setback + dd/2)
                local cs = T.footOK(c, u.X, u.Z, w/2, dd/2, P.clear or 1.0, P.pred)
                if cs then
                  local face = c - n*s
                  local cf = CFrame.lookAt(Vector3.new(c.X, Y0, c.Z), Vector3.new(face.X, Y0, face.Z))
                  P.build(parent, cf, w, dd)
                  T.obAdd(cs)
                  built = built + 1
                  t = t + w + G.r(P.gapMin or 0, P.gapMax or 1)
                  placed = true
                  break
                end
              end
            end
            if placed then break end
          end
          if not placed then t = t + 4 end
        end
      end
      if ri % 4 == 0 then task.wait() end
    end
  end
  return built
end

return M
