local G = {}
local function C(r,g,b) return Color3.fromRGB(r,g,b) end
G.C = C
G.Y0 = 281.9
local SP = Enum.Material.SmoothPlastic
G.SP = SP
local rng = Random.new(1)
function G.seed(s) rng = Random.new(s) end
function G.r(a,b) return a + rng:NextNumber()*(b-a) end
function G.ri(a,b) return rng:NextInteger(a,b) end
function G.pick(t) return t[rng:NextInteger(1,#t)] end
function G.chance(p) return rng:NextNumber() < p end

function G.part(parent,size,cf,color,mat,o)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or SP
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if o then
		if o.shape then p.Shape = o.shape end
		if o.nc then p.CanCollide = false p.CanTouch = false p.CanQuery = false end
		if o.ns then p.CastShadow = false end
		if o.refl then p.Reflectance = o.refl end
		if o.tr then p.Transparency = o.tr end
		if o.name then p.Name = o.name end
	end
	p.Parent = parent
	return p
end
function G.cyl(parent,pos,h,dia,color,mat,o)
	o = o or {}
	o.shape = Enum.PartType.Cylinder
	return G.part(parent, Vector3.new(h,dia,dia), CFrame.new(pos)*CFrame.Angles(0,0,math.pi/2), color, mat, o)
end

G.PASTEL = {C(236,222,180),C(160,210,200),C(150,190,160),C(220,170,170),C(180,175,210),C(170,200,225),C(240,215,140),C(180,225,200),C(240,190,150),C(235,235,228),C(200,215,225),C(245,200,185)}
G.DARKS = {C(110,125,160),C(70,78,95),C(95,105,120),C(85,95,110),C(140,150,165),C(60,64,78)}
G.BRICK = {C(160,80,70),C(190,110,80),C(150,95,80),C(175,120,95),C(130,70,65),C(200,135,100)}
G.STONE = {C(205,195,175),C(185,180,170),C(220,210,190),C(170,165,160),C(230,225,215),C(240,240,236)}
G.GLASS = {C(45,62,88),C(60,105,130),C(85,125,165),C(35,42,55),C(70,90,120),C(110,150,180),C(55,80,100)}
G.LGLASS = {C(120,160,190),C(140,180,200),C(100,140,170),C(150,185,205)}
G.ROOF = C(118,120,126)
G.AWN = {{C(230,60,60),C(245,245,240)},{C(60,140,90),C(245,245,240)},{C(50,110,190),C(245,245,240)},{C(240,170,40),C(250,245,235)},{C(150,70,150),C(245,240,245)},{C(40,160,170),C(245,250,250)}}
G.SHOPS = {"PIZZA","COFFEE","BAKERY","DINER","BOOKS","FLOWERS","SUSHI","DONUTS","BURGERS","PHARMACY","MARKET","TOYS","GAMES","BARBER","ICE CREAM","DELI","TACOS","GYM","MUSIC","CAFE","NOODLES","SHOES","HOTEL","BANK","PETS","TECH"}
G.ADS = {
	{t="PARK SMART", s="Every minute counts!", c1=C(40,90,220), c2=C(150,60,200), fg=C(255,255,255), i="P"},
	{t="TOW ZONE", s="No parking 24/7", c1=C(255,205,0), c2=C(255,140,0), fg=C(25,25,25), i="!"},
	{t="BONGO COLA", s="Ice cold. Always.", c1=C(225,35,45), c2=C(110,10,25), fg=C(255,255,255), i="B"},
	{t="HARBOR BAY", s="Visit the waterfront", c1=C(255,150,80), c2=C(40,110,180), fg=C(255,255,255), i="H"},
	{t="CITY TAXI", s="Ride in style", c1=C(255,220,40), c2=C(250,175,0), fg=C(25,25,25), i="T"},
	{t="METER MAYHEM", s="Now in cinemas", c1=C(255,95,35), c2=C(90,20,120), fg=C(255,240,200), i="M"},
	{t="NEON NIGHTS", s="Music festival", c1=C(255,60,170), c2=C(55,20,140), fg=C(255,255,255), i="N"},
	{t="LATE AGAIN?", s="Feed the meter.", c1=C(35,35,45), c2=C(75,75,100), fg=C(255,210,60), i="$"},
	{t="SKY HIGH", s="Luxury apartments", c1=C(90,200,230), c2=C(20,60,120), fg=C(255,255,255), i="S"},
	{t="SUPER BURGER", s="Open late", c1=C(255,170,40), c2=C(200,60,30), fg=C(255,255,255), i="S"},
}

function G.sign(parent,size,cf,text,bg,fg)
	local p = G.part(parent,size,cf,bg,SP,{nc=true,ns=true,name="Sign"})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0.2
	sg.Parent = p
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(0.92,0.8)
	tl.Position = UDim2.fromScale(0.04,0.1)
	tl.BackgroundTransparency = 1
	tl.Text = text
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = fg
	tl.Parent = sg
	return p
end

function G.billboard(parent,cf,bw,bh,ad)
	ad = ad or G.pick(G.ADS)
	G.part(parent,Vector3.new(bw+1.2,bh+1.2,0.6),cf,C(30,30,36),SP,{nc=true})
	local panel = G.part(parent,Vector3.new(bw,bh,0.2),cf*CFrame.new(0,0,-0.4),ad.c1:Lerp(ad.c2,0.5),SP,{nc=true,ns=true,name="BillboardPanel"})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 10
	sg.LightInfluence = 0
	sg.Brightness = 1.3
	sg.Parent = panel
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1,1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = C(255,255,255)
	bg.Parent = sg
	local gr = Instance.new("UIGradient")
	gr.Color = ColorSequence.new(ad.c1, ad.c2)
	gr.Rotation = 90
	gr.Parent = bg
	local vertical = bh > bw
	local ic = Instance.new("TextLabel")
	ic.BackgroundColor3 = ad.fg
	ic.TextColor3 = ad.c1
	ic.Text = ad.i
	ic.Font = Enum.Font.GothamBlack
	ic.TextScaled = true
	ic.BorderSizePixel = 0
	local cr = Instance.new("UICorner") cr.CornerRadius = UDim.new(1,0) cr.Parent = ic
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1 t.TextScaled = true t.Font = Enum.Font.GothamBlack t.TextColor3 = ad.fg t.Text = ad.t
	local s = Instance.new("TextLabel")
	s.BackgroundTransparency = 1 s.TextScaled = true s.Font = Enum.Font.GothamMedium s.TextColor3 = ad.fg s.Text = ad.s
	if vertical then
		ic.SizeConstraint = Enum.SizeConstraint.RelativeXX
		ic.Size = UDim2.fromScale(0.5,0.5) ic.AnchorPoint = Vector2.new(0.5,0) ic.Position = UDim2.fromScale(0.5,0.06)
		t.Size = UDim2.fromScale(0.9,0.3) t.Position = UDim2.fromScale(0.05,0.45)
		s.Size = UDim2.fromScale(0.8,0.1) s.Position = UDim2.fromScale(0.1,0.8)
	else
		ic.SizeConstraint = Enum.SizeConstraint.RelativeYY
		ic.Size = UDim2.fromScale(0.7,0.7) ic.Position = UDim2.fromScale(0.04,0.15)
		t.Size = UDim2.fromScale(0.62,0.48) t.Position = UDim2.fromScale(0.34,0.12)
		s.Size = UDim2.fromScale(0.6,0.2) s.Position = UDim2.fromScale(0.35,0.64)
	end
	ic.Parent = bg t.Parent = bg s.Parent = bg
	G.part(parent,Vector3.new(bw+1.2,0.35,0.35),cf*CFrame.new(0,bh/2+0.8,-0.2),ad.c1:Lerp(C(255,255,255),0.3),Enum.Material.Neon,{nc=true,ns=true})
	G.part(parent,Vector3.new(bw+1.2,0.35,0.35),cf*CFrame.new(0,-bh/2-0.8,-0.2),ad.c1:Lerp(C(255,255,255),0.3),Enum.Material.Neon,{nc=true,ns=true})
end

function G.kit(parent,name,x,z,rot,gy)
	local src = G.KIT and G.KIT:FindFirstChild(name)
	if not src then return nil end
	local c = src:Clone()
	local pivot = c:GetPivot()
	local bb, sz
	if c:IsA("Model") then bb, sz = c:GetBoundingBox() else bb, sz = c.CFrame, c.Size end
	local offY = pivot.Position.Y - (bb.Position.Y - sz.Y/2)
	local rotOnly = pivot - pivot.Position
	c:PivotTo(CFrame.new(x,(gy or G.Y0)+offY,z)*CFrame.Angles(0,rot or 0,0)*rotOnly)
	c.Parent = parent
	return c
end

-- one box section with window grid; returns top Y
function G.section(m,cx,cz,w,d,y0,floors,st)
	local fh = st.fh or 11
	local ground = y0 <= G.Y0 + 0.1
	local gh = ground and (st.gh or fh) or fh
	local H = gh + (floors-1)*fh
	local bandH = st.bandH or 4
	local pw = st.pw or 2
	local ws = st.ws or 7
	local body = st.body
	local trim = st.trim or body
	G.part(m,Vector3.new(w-1.2,H,d-1.2),CFrame.new(cx,y0+H/2,cz),st.glass,SP,{refl=st.refl or 0.08,name="Core"})
	if ground then G.part(m,Vector3.new(w+0.3,1.2,d+0.3),CFrame.new(cx,y0+0.6,cz),trim,SP,{nc=true}) end
	local every = st.bandEvery or 1
	for i=1,floors-1,every do
		G.part(m,Vector3.new(w+0.2,bandH,d+0.2),CFrame.new(cx,y0+gh+(i-1)*fh,cz),body,SP,{nc=true})
	end
	local par = st.parapet or 2.5
	local topY = y0+H+par-0.5
	G.part(m,Vector3.new(w+0.4,par,d+0.4),CFrame.new(cx,y0+H+par/2-0.5,cz),trim,SP,{name="Top"})
	G.part(m,Vector3.new(w-2.4,0.3,d-2.4),CFrame.new(cx,topY+0.15,cz),st.roof or G.ROOF,SP,{nc=true,ns=true})
	local hx,hz = w/2,d/2
	local py = y0+H/2
	for _,sx in ipairs({-1,1}) do for _,sz in ipairs({-1,1}) do
		G.part(m,Vector3.new(pw,H,pw),CFrame.new(cx+sx*(hx-pw/2),py,cz+sz*(hz-pw/2)),trim,SP,{nc=true})
	end end
	local n = math.max(1,math.floor((w-pw)/ws+0.5))
	for k=1,n-1 do
		local x = cx-hx+pw/2+k*(w-pw)/n
		for _,sz in ipairs({-1,1}) do
			G.part(m,Vector3.new(pw*0.7,H,0.8),CFrame.new(x,py,cz+sz*(hz-0.4)),body,SP,{nc=true})
		end
	end
	local nd = math.max(1,math.floor((d-pw)/ws+0.5))
	for k=1,nd-1 do
		local z = cz-hz+pw/2+k*(d-pw)/nd
		for _,sx in ipairs({-1,1}) do
			G.part(m,Vector3.new(0.8,H,pw*0.7),CFrame.new(cx+sx*(hx-0.4),py,z),body,SP,{nc=true})
		end
	end
	-- lit / tinted windows
	local nl = st.lit or 0
	for _=1,nl do
		local fl = G.ri(1,floors-1)
		local cellH = fh-bandH-0.6
		local yc = y0+gh+(fl-1)*fh+fh/2
		local col = G.chance(0.5) and C(255,220,150) or C(250,240,200)
		local mat = SP
		if G.chance(0.5) then
			local k = G.ri(0,n-1)
			local cw = (w-pw)/n - pw*0.7 - 0.4
			local x = cx-hx+pw/2+(k+0.5)*(w-pw)/n
			local sz = G.chance(0.5) and 1 or -1
			G.part(m,Vector3.new(cw,cellH,0.1),CFrame.new(x,yc,cz+sz*(hz-0.55)),col,mat,{nc=true,ns=true})
		else
			local k = G.ri(0,nd-1)
			local cw = (d-pw)/nd - pw*0.7 - 0.4
			local z = cz-hz+pw/2+(k+0.5)*(d-pw)/nd
			local sx = G.chance(0.5) and 1 or -1
			G.part(m,Vector3.new(0.1,cellH,cw),CFrame.new(cx+sx*(hx-0.55),yc,z),col,mat,{nc=true,ns=true})
		end
	end
	if st.neon then
		G.part(m,Vector3.new(w+0.7,0.5,d+0.7),CFrame.new(cx,topY-0.6,cz),st.neon,Enum.Material.Neon,{nc=true,ns=true})
	end
	return topY, H
end

function G.roofStuff(m,cx,cz,w,d,top,st)
	for _=1,G.ri(1,3) do
		local aw,ad,ah = G.r(3,6),G.r(3,6),G.r(2,3.5)
		if aw < w-5 and ad < d-5 then
			G.part(m,Vector3.new(aw,ah,ad),CFrame.new(cx+G.r(-(w/2-aw/2-2.5),w/2-aw/2-2.5),top+0.3+ah/2,cz+G.r(-(d/2-ad/2-2.5),d/2-ad/2-2.5)),C(200,202,206),SP,{nc=true})
		end
	end
	if st.watertower and w > 16 and d > 16 and G.chance(0.35) then
		local x,z = cx+G.r(-w/4,w/4), cz+G.r(-d/4,d/4)
		for _,o in ipairs({{-1.6,-1.6},{1.6,-1.6},{-1.6,1.6},{1.6,1.6}}) do
			G.part(m,Vector3.new(0.4,4,0.4),CFrame.new(x+o[1],top+2.3,z+o[2]),C(70,60,55),SP,{nc=true})
		end
		G.cyl(m,Vector3.new(x,top+6.8,z),5,5,C(150,105,75),Enum.Material.WoodPlanks,{nc=true})
		G.part(m,Vector3.new(4,1.4,4),CFrame.new(x,top+10,z)*CFrame.Angles(0,math.rad(45),0),C(90,80,75),SP,{nc=true})
	end
	if top > G.Y0+140 and G.chance(0.6) then
		local h = G.r(15,35)
		G.cyl(m,Vector3.new(cx,top+h/2,cz),h,0.7,C(190,190,195),SP,{nc=true})
		G.part(m,Vector3.new(1.3,1.3,1.3),CFrame.new(cx,top+h+0.4,cz),C(255,40,40),Enum.Material.Neon,{nc=true,ns=true,shape=Enum.PartType.Ball})
	end
end

function G.storefront(m,cx,cz,w,d,front,gh)
	local alongX = math.abs(front.Z) > 0.5
	local half = alongX and d/2 or w/2
	local len = alongX and w or d
	local fp = Vector3.new(cx,G.Y0,cz) + front*half
	local base = CFrame.lookAt(fp, fp+front)
	local pal = G.pick(G.AWN)
	local alen = len-4
	local ns = math.max(3,math.floor(alen/3.5))
	local swd = alen/ns
	for i=0,ns-1 do
		G.part(m,Vector3.new(swd,0.3,5),base*CFrame.new(-alen/2+swd*(i+0.5),gh-3.2,-2.4)*CFrame.Angles(math.rad(-20),0,0),pal[(i%2)+1],SP,{nc=true})
	end
	G.sign(m,Vector3.new(math.min(alen*0.6,22),2.8,0.3),base*CFrame.new(0,gh,-0.45),G.pick(G.SHOPS),G.pick({C(30,32,40),C(245,240,230),pal[1]}),C(255,250,235))
	G.part(m,Vector3.new(4,7,0.3),base*CFrame.new(G.r(-alen/4,alen/4),4.7,-0.2),C(45,40,38),SP,{nc=true})
end

function G.building(parent,cx,cz,w,d,floors,st,front,kind)
	local m = Instance.new("Model")
	m.Name = st.name or "Building"
	local top, H
	if kind == "setback" and floors >= 12 then
		local f1 = math.floor(floors*0.5) local f2 = math.floor(floors*0.3) local f3 = math.max(2,floors-f1-f2)
		local y = G.section(m,cx,cz,w,d,G.Y0,f1,st)
		y = G.section(m,cx,cz,w*0.78,d*0.78,y,f2,st)
		y = G.section(m,cx,cz,w*0.56,d*0.56,y,f3,st)
		local sw = math.min(w,d)*0.4
		for i=1,4 do
			G.part(m,Vector3.new(sw*(1-i*0.2),6,sw*(1-i*0.2)),CFrame.new(cx,y+3+(i-1)*6,cz),st.trim or st.body,SP)
		end
		G.cyl(m,Vector3.new(cx,y+24+15,cz),30,0.9,C(205,205,210),SP,{nc=true})
		G.part(m,Vector3.new(1.4,1.4,1.4),CFrame.new(cx,y+54.6,cz),C(255,40,40),Enum.Material.Neon,{nc=true,ns=true,shape=Enum.PartType.Ball})
		top = y H = y-G.Y0
	else
		top, H = G.section(m,cx,cz,w,d,G.Y0,floors,st)
		G.roofStuff(m,cx,cz,w,d,top,st)
	end
	if front and st.shop then G.storefront(m,cx,cz,w,d,front,st.gh or st.fh or 11) end
	m.Parent = parent
	return m, top
end

-- district styles
G.STYLES = {}
G.STYLES.lowrise = function()
	local b = G.chance(0.35) and G.pick(G.BRICK) or G.pick(G.PASTEL)
	return {body=b, trim=b:Lerp(C(255,255,255),G.chance(0.5) and 0.35 or 0), glass=G.pick(G.GLASS), fh=10, gh=12, bandH=4.2, pw=2.2, ws=7, shop=true, watertower=true, lit=G.ri(0,4), refl=0.05}
end
G.STYLES.mid = function()
	local r = rng:NextNumber()
	local b
	if r < 0.3 then b = G.pick(G.BRICK) elseif r < 0.6 then b = G.pick(G.STONE) elseif r < 0.85 then b = G.pick(G.PASTEL) else b = G.pick(G.DARKS) end
	return {body=b, trim=b:Lerp(C(0,0,0),0.12), glass=G.pick(G.GLASS), fh=11, gh=13, bandH=3, pw=1.8, ws=6.5, shop=G.chance(0.6), watertower=true, lit=G.ri(2,8), refl=0.1, neon=G.chance(0.15) and G.pick({C(255,150,40),C(60,220,255),C(255,70,160)}) or nil}
end
G.STYLES.tower = function()
	local r = rng:NextNumber()
	local b
	if r < 0.4 then b = G.pick(G.STONE) elseif r < 0.75 then b = G.pick(G.DARKS) else b = G.pick(G.BRICK) end
	return {body=b, trim=b, glass=G.pick(G.GLASS), fh=11, gh=14, bandH=1.4, pw=1.2, ws=8, shop=false, lit=G.ri(6,16), litNeon=G.chance(0.5), refl=0.25, neon=G.chance(0.3) and G.pick({C(255,150,40),C(60,220,255),C(255,70,160),C(255,255,255)}) or nil}
end
G.STYLES.back = function()
	local b = G.pick({C(190,195,205),C(170,180,195),C(210,210,215),C(150,160,175),C(120,130,150),C(200,190,180)})
	return {body=b, trim=b, glass=G.pick(G.LGLASS):Lerp(G.pick(G.GLASS),0.4), fh=11, gh=11, bandH=1.6, pw=1.4, ws=12, bandEvery=2, refl=0.2, lit=G.ri(0,4), neon=G.chance(0.12) and G.pick({C(255,150,40),C(60,220,255),C(255,70,160)}) or nil}
end

function G.grass(parent,x1,x2,z1,z2)
	return G.part(parent,Vector3.new(x2-x1,0.4,z2-z1),CFrame.new((x1+x2)/2,G.Y0+0.2,(z1+z2)/2),C(112,168,92),Enum.Material.Grass,{name="Grass"})
end

function G.tree(parent,x,z,s,gy)
	s = (s or 1)*1.7
	local y = gy or G.Y0
	G.part(parent,Vector3.new(0.9,4*s,0.9),CFrame.new(x,y+2*s,z),C(115,82,55),SP)
	local g = G.pick({C(100,165,85),C(85,150,80),C(120,180,95),C(70,135,75),C(130,175,80)})
	G.part(parent,Vector3.new(5.5,4.5,5.5)*s,CFrame.new(x,y+6*s,z)*CFrame.Angles(0,G.r(0,6.28),0),g,SP,{nc=true})
	G.part(parent,Vector3.new(3.8,3.4,3.8)*s,CFrame.new(x+G.r(-0.8,0.8)*s,y+8.6*s,z+G.r(-0.8,0.8)*s)*CFrame.Angles(0,G.r(0,6.28),0),g:Lerp(C(255,255,140),0.1),SP,{nc=true})
end

function G.lamp(parent,x,z,dx,dz)
	local y = G.Y0
	local col = C(55,58,66)
	G.part(parent,Vector3.new(0.6,13,0.6),CFrame.new(x,y+6.5,z),col,SP)
	G.part(parent,Vector3.new(math.abs(dx)*3.4+0.4,0.4,math.abs(dz)*3.4+0.4),CFrame.new(x+dx*1.7,y+12.8,z+dz*1.7),col,SP,{nc=true,ns=true})
	local h = G.part(parent,Vector3.new(1.8,0.5,1.8),CFrame.new(x+dx*3.3,y+12.5,z+dz*3.3),C(255,238,200),Enum.Material.Neon,{nc=true,ns=true})
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Bottom l.Range = 24 l.Angle = 120 l.Brightness = 2 l.Color = C(255,214,160) l.Shadows = false
	l.Parent = h
end

function G.meter(parent,x,z)
	G.part(parent,Vector3.new(0.35,3.6,0.35),CFrame.new(x,G.Y0+1.8,z),C(60,62,70),SP)
	G.part(parent,Vector3.new(0.9,1.3,0.7),CFrame.new(x,G.Y0+4.1,z),C(170,175,185),SP,{nc=true})
	G.part(parent,Vector3.new(0.5,0.35,0.75),CFrame.new(x,G.Y0+4.4,z),G.chance(0.5) and C(255,60,60) or C(80,255,120),Enum.Material.Neon,{nc=true,ns=true})
end

-- axis aligned road segment between centers
G.ROADCOL = C(91,93,105)
function G.roadPart(parent,cx,cz,sx,sz)
	local p = G.part(parent,Vector3.new(sx,1.2,sz),CFrame.new(cx,281.5,cz),G.ROADCOL,Enum.Material.Concrete,{name="Road"})
	local t = Instance.new("Texture") t.Texture = "rbxassetid://2161235767" t.Face = Enum.NormalId.Top t.StudsPerTileU = 2 t.StudsPerTileV = 2 t.Parent = p
	return p
end
local MY = 282.13
function G.segment(parent,x1,z1,x2,z2,opts)
	opts = opts or {}
	local W = 25
	local horiz = math.abs(z2-z1) < 0.01
	local a1 = horiz and math.min(x1,x2) or math.min(z1,z2)
	local a2 = horiz and math.max(x1,x2) or math.max(z1,z2)
	local c = horiz and z1 or x1
	local s1 = a1 + (opts.trim1 == false and 0 or W/2)
	local s2 = a2 - (opts.trim2 == false and 0 or W/2)
	local len = s2-s1
	if len <= 0.5 then return end
	local mid = (s1+s2)/2
	local function P(a,b) if horiz then return a,b else return b,a end end
	local function S(la,lb) if horiz then return Vector3.new(la,0.06,lb) else return Vector3.new(lb,0.06,la) end end
	local cx,cz = P(mid,c)
	if horiz then G.roadPart(parent,cx,cz,len,W) else G.roadPart(parent,cx,cz,W,len) end
	local white, yellow = C(240,240,235), C(250,200,40)
	-- center double line (leave crosswalk zones)
	local l1, l2 = s1+8, s2-8
	if l2 > l1 then
		for _,o in ipairs({-0.45,0.45}) do
			local x,z = P((l1+l2)/2, c+o)
			G.part(parent,S(l2-l1,0.3),CFrame.new(x,MY,z),yellow,SP,{nc=true,ns=true})
		end
	end
	-- crosswalks
	if not opts.noCross then
		for _,e in ipairs({{s1,1,opts.trim1},{s2,-1,opts.trim2}}) do
			if e[3] ~= false then
				local along = e[1] + e[2]*3.2
				for k=0,5 do
					local off = -10 + k*4
					local x,z = P(along, c+off)
					G.part(parent,S(4,2),CFrame.new(x,MY,z),white,SP,{nc=true,ns=true})
				end
			end
		end
	end
	-- parking bays both sides
	if opts.parking and len > 50 then
		for _,side in ipairs({-1,1}) do
			local laneC = c + side*(W/2-3.5)
			local curbOut = c + side*(W/2+1.3)
			local a = s1 + 10
			while a + 22 < s2 - 10 do
				-- bay boundary marks
				for _,bnd in ipairs({a, a+22}) do
					local x,z = P(bnd, c+side*(W/2-3.5))
					G.part(parent,S(0.3,6),CFrame.new(x,MY,z),white,SP,{nc=true,ns=true})
				end
				local bx,bz = P(a+11, laneC)
				if G.chance(0.4) then
					local car = G.pick({"Car_Muscle","Car_Medium","Car_Small","Car_Taxi","Car_Medium","Car_Small"})
					local rot = horiz and math.pi/2 or 0
					if G.chance(0.5) then rot = rot + math.pi end
					G.randomCar(parent,bx,bz,rot,282.1)
				end
				local mx,mz = P(a+1.5, curbOut)
				G.meter(parent,mx,mz)
				a = a + 24
			end
		end
	end
end

function G.inter(parent,x,z) G.roadPart(parent,x,z,25,25) end

-- fill a block interior (curb to curb)
function G.fillBlock(parent,x1,x2,z1,z2,D,seed)
	G.seed(seed)
	local blk = Instance.new("Model")
	blk.Name = (D.name or "Block").."_"..seed
	local s = D.setback or 9
	local bx1,bx2,bz1,bz2 = x1+s,x2-s,z1+s,z2-s
	local alongX = (bx2-bx1) >= (bz2-bz1)
	local A1,A2 = alongX and bx1 or bz1, alongX and bx2 or bz2
	local B1,B2 = alongX and bz1 or bx1, alongX and bz2 or bx2
	local Bext = B2-B1
	local rows = {}
	local court
	if Bext > D.depthMax*2 + 16 then
		local d1, d2 = G.r(D.depthMin,D.depthMax), G.r(D.depthMin,D.depthMax)
		rows = {{B1,B1+d1,-1},{B2-d2,B2,1}}
		court = {B1+d1+3, B2-d2-3}
	elseif Bext > D.depthMax*1.25 then
		local mid = (B1+B2)/2
		rows = {{B1,mid-2,-1},{mid+2,B2,1}}
	else
		rows = {{B1,B2,G.chance(0.5) and -1 or 1}}
	end
	local function V(a,b) if alongX then return a,b else return b,a end end
	for ri,row in ipairs(rows) do
		local a = A1
		local idx = 0
		while a < A2 - D.lotMin*0.6 do
			idx += 1
			local lw = G.r(D.lotMin,D.lotMax)
			if A2-(a+lw) < D.lotMin then lw = A2-a end
			local gap = G.r(D.gapMin or 1,D.gapMax or 4)
			local bwid = lw - gap
			local dep = (row[2]-row[1]) - G.r(0,D.depthJitter or 0)
			local bc = (row[3] < 0) and (row[1]+dep/2) or (row[2]-dep/2)
			local cxx, czz = V(a+bwid/2, bc)
			local w, d = V(bwid, dep)
			local floors = G.floors(D.fmin,D.fmax)
			local corner = (a == A1) or (a+lw >= A2-0.01)
			if corner then floors += G.ri(0,D.cornerBoost or 2) end
			local st = D.style()
			local front = alongX and Vector3.new(0,0,row[3]) or Vector3.new(row[3],0,0)
			local kind = (D.setbackChance and floors >= 16 and G.chance(D.setbackChance)) and "setback" or nil
			if w >= 10 and d >= 10 then
				local _, top = G.building(blk,cxx,czz,w,d,floors,st,front,kind)
				local H = top - G.Y0
				if D.adChance and H > 40 and G.chance(D.adChance) then
					local faces = {front, alongX and Vector3.new(1,0,0) or Vector3.new(0,0,1), alongX and Vector3.new(-1,0,0) or Vector3.new(0,0,-1)}
					local f = G.pick(faces)
					local fl = (math.abs(f.Z) > 0.5) and w or d
					local half = (math.abs(f.Z) > 0.5) and d/2 or w/2
					local bw, bh
					if G.chance(0.5) then bw = math.min(fl*0.75, 34) bh = bw*0.56 else bh = math.min(H*0.45, 46) bw = math.min(bh*0.62, fl*0.8) end
					local yc = G.Y0 + math.min(H*0.62, H - bh/2 - 4)
					if yc - bh/2 > G.Y0 + 14 then
						local p = Vector3.new(cxx,yc,czz) + f*(half+0.8)
						G.billboard(blk,CFrame.lookAt(p,p+f),bw,bh)
					end
				end
			end
			a = a + lw
		end
	end
	if court and court[2]-court[1] > 12 then
		local cx1,cz1 = V(A1,court[1])
		local cx2,cz2 = V(A2,court[2])
		local kind = D.court and D.court() or "park"
		if kind == "parking" then
			G.parkingLot(blk,math.min(cx1,cx2),math.max(cx1,cx2),math.min(cz1,cz2),math.max(cz1,cz2))
		else
			G.grass(blk,math.min(cx1,cx2),math.max(cx1,cx2),math.min(cz1,cz2),math.max(cz1,cz2))
			local n = math.floor((A2-A1)/14)
			for i=1,n do
				local tx,tz = V(G.r(A1+4,A2-4), G.r(court[1]+3,court[2]-3))
				G.tree(blk,tx,tz,G.r(0.9,1.4))
			end
		end
	end
	if D.props ~= false then G.blockProps(blk,x1,x2,z1,z2,D) end
	blk.Parent = parent
	return blk
end

function G.parkingLot(parent,x1,x2,z1,z2)
	G.part(parent,Vector3.new(x2-x1,0.3,z2-z1),CFrame.new((x1+x2)/2,G.Y0+0.15,(z1+z2)/2),C(62,64,72),Enum.Material.Asphalt,{name="ParkingLot"})
	local alongX = (x2-x1) >= (z2-z1)
	local A1,A2 = alongX and x1 or z1, alongX and x2 or z2
	local B1,B2 = alongX and z1 or x1, alongX and z2 or x2
	local function V(a,b) if alongX then return a,b else return b,a end end
	local rowsB = {}
	if B2-B1 >= 44 then rowsB = {{B1+1,B1+20},{B2-20,B2-1}} elseif B2-B1 >= 22 then rowsB = {{B1+1,B1+20}} end
	for _,rb in ipairs(rowsB) do
		local a = A1 + 3
		while a + 11 < A2 - 3 do
			local lx,lz = V(a,(rb[1]+rb[2])/2)
			local sz = alongX and Vector3.new(0.35,0.06,19) or Vector3.new(19,0.06,0.35)
			G.part(parent,sz,CFrame.new(lx,G.Y0+0.33,lz),C(245,245,240),SP,{nc=true,ns=true})
			if G.chance(0.5) then
				local px,pz = V(a+5.5,(rb[1]+rb[2])/2)
				local rot = alongX and 0 or math.pi/2
				G.randomCar(parent,px,pz,rot + (G.chance(0.5) and math.pi or 0),G.Y0+0.3)
			end
			a = a + 11
		end
		local lx,lz = V(a,(rb[1]+rb[2])/2)
		local sz = alongX and Vector3.new(0.35,0.06,19) or Vector3.new(19,0.06,0.35)
		G.part(parent,sz,CFrame.new(lx,G.Y0+0.33,lz),C(245,245,240),SP,{nc=true,ns=true})
	end
end

function G.blockProps(parent,x1,x2,z1,z2,D)
	local sides = {
		{x1,z1,x2,z1,0,-1},{x1,z2,x2,z2,0,1},{x1,z1,x1,z2,-1,0},{x2,z1,x2,z2,1,0},
	}
	for si,sd in ipairs(sides) do
		local horiz = sd[5] == 0
		local L = horiz and (x2-x1) or (z2-z1)
		local ox, oz = sd[5], sd[6]
		local function at(t,inset)
			local x = horiz and (x1+t) or sd[1]
			local z = horiz and sd[2] or (z1+t)
			return x - ox*inset, z - oz*inset
		end
		local le = D.lampEvery or 46
		local t = 10
		local k = 0
		while t < L-8 do
			k += 1
			local x,z = at(t,1.4)
			G.lamp(parent,x,z,ox,oz)
			if D.trees ~= false then
				local tt = t + le/2
				if tt < L-8 then
					local tx,tz = at(tt,3.6)
					G.tree(parent,tx,tz,G.r(0.85,1.15))
				end
			end
			t = t + le
		end
		if G.chance(0.6) then
			local x,z = at(G.r(14,L-14),1.6)
			G.kit(parent,"Hydrant",x,z,math.atan2(-ox,-oz))
		end
		if G.chance(0.45) then
			local x,z = at(G.r(14,L-14),5.5)
			G.kit(parent,"Bench",x,z,math.atan2(ox,oz)+math.pi/2)
		end
		if G.chance(0.4) then
			local x,z = at(G.r(10,L-10),1.6)
			G.kit(parent,"Trashbin",x,z,0)
		end
		if G.chance(0.35) then
			local x,z = at(G.r(10,L-10),1.2)
			G.kit(parent,"ParkingSign",x,z,math.atan2(ox,oz))
		end
	end
end

function G.haze(parent,cx,cz,w,d,h,baseY,col)
	return G.part(parent,Vector3.new(w,h,d),CFrame.new(cx,baseY+h/2,cz),col or C(205,215,228),SP,{nc=true,ns=true,name="HazeBlock"})
end

-- ================= v2: variety =================
G.ROOFTILE = {C(150,70,55),C(95,100,110),C(120,85,65),C(70,80,95),C(160,95,70),C(60,90,80)}
local function accent() return G.pick({C(255,150,40),C(60,220,255),C(255,70,160),C(255,255,255),C(140,255,120)}) end

function G.floors(a,b)
	local r = rng:NextNumber()
	if r < 0.1 then return math.max(1, a - G.ri(1,3)) end
	if r > 0.92 then return b + G.ri(2, math.max(3, math.floor(b*0.5))) end
	return a + math.floor((b-a) * rng:NextNumber()^1.4 + 0.5)
end

function G.section(m,cx,cz,w,d,y0,floors,st)
	local fh = st.fh or 11
	local ground = y0 <= G.Y0 + 0.1
	local gh = ground and (st.gh or fh) or fh
	local H = gh + (floors-1)*fh
	local mode = st.mode or "grid"
	local bandH, pw, ws = st.bandH or 4, st.pw or 2, st.ws or 7
	if mode == "ribbon" then bandH = math.max(bandH, fh*0.5) end
	if mode == "curtain" then bandH = math.min(bandH,0.7) pw = 0.5 ws = st.ws or 9 end
	if mode == "vertical" then bandH = math.min(bandH,1.2) pw = math.max(pw,2.6) end
	local body = st.body
	local trim = st.trim or body
	local mull = st.mullion or body
	G.part(m,Vector3.new(w-1.2,H,d-1.2),CFrame.new(cx,y0+H/2,cz),st.glass,SP,{refl=st.refl or 0.08,name="Core"})
	if ground then
		G.part(m,Vector3.new(w+0.3,1.2,d+0.3),CFrame.new(cx,y0+0.6,cz),st.baseCol or trim,SP,{nc=true})
		if st.baseCol and floors > 1 then
			G.part(m,Vector3.new(w+0.5,bandH+1.4,d+0.5),CFrame.new(cx,y0+gh,cz),st.baseCol,SP,{nc=true})
		end
	end
	local every = st.bandEvery or 1
	for i=1,floors-1,every do
		if not (ground and i==1 and st.baseCol) then
			G.part(m,Vector3.new(w+0.2,bandH,d+0.2),CFrame.new(cx,y0+gh+(i-1)*fh,cz),body,SP,{nc=true})
		end
	end
	local par = st.parapet or 2.5
	local topY = y0+H+par-0.5
	G.part(m,Vector3.new(w+0.4,par,d+0.4),CFrame.new(cx,y0+H+par/2-0.5,cz),trim,SP,{name="Top"})
	if st.cornice then
		G.part(m,Vector3.new(w+2.4,1.2,d+2.4),CFrame.new(cx,topY-0.6,cz),st.cornice,SP,{nc=true})
		G.part(m,Vector3.new(w+1.4,0.8,d+1.4),CFrame.new(cx,topY-1.6,cz),st.cornice,SP,{nc=true})
	end
	if st.roofType ~= "pitched" then
		G.part(m,Vector3.new(w-2.4,0.3,d-2.4),CFrame.new(cx,topY+0.15,cz),st.roof or G.ROOF,SP,{nc=true,ns=true})
	end
	local hx,hz = w/2,d/2
	local py = y0+H/2
	local cpw = (mode=="curtain") and 1.0 or pw
	for _,sx in ipairs({-1,1}) do for _,sz in ipairs({-1,1}) do
		G.part(m,Vector3.new(cpw,H,cpw),CFrame.new(cx+sx*(hx-cpw/2),py,cz+sz*(hz-cpw/2)),trim,SP,{nc=true})
	end end
	local n = math.max(1,math.floor((w-pw)/ws+0.5))
	local nd = math.max(1,math.floor((d-pw)/ws+0.5))
	if mode ~= "ribbon" then
		local pcol = (mode=="curtain") and mull or body
		local pwi = (mode=="curtain") and 0.5 or pw*0.7
		for k=1,n-1 do
			local x = cx-hx+pw/2+k*(w-pw)/n
			for _,sz in ipairs({-1,1}) do G.part(m,Vector3.new(pwi,H,0.8),CFrame.new(x,py,cz+sz*(hz-0.4)),pcol,SP,{nc=true}) end
		end
		for k=1,nd-1 do
			local z = cz-hz+pw/2+k*(d-pw)/nd
			for _,sx in ipairs({-1,1}) do G.part(m,Vector3.new(0.8,H,pwi),CFrame.new(cx+sx*(hx-0.4),py,z),pcol,SP,{nc=true}) end
		end
	end
	local nl = st.lit or 0
	if floors >= 2 then
		for _=1,nl do
			local fl = G.ri(1,floors-1)
			local cellH = fh-bandH-0.6
			local yc = y0+gh+(fl-1)*fh+fh/2
			local col = G.chance(0.5) and C(255,220,150) or C(250,240,200)
			if G.chance(0.5) then
				local k = G.ri(0,n-1)
				local cw = math.max(1,(w-pw)/n - pw*0.7 - 0.4)
				local x = cx-hx+pw/2+(k+0.5)*(w-pw)/n
				local sz = G.chance(0.5) and 1 or -1
				G.part(m,Vector3.new(cw,cellH,0.1),CFrame.new(x,yc,cz+sz*(hz-0.55)),col,SP,{nc=true,ns=true})
			else
				local k = G.ri(0,nd-1)
				local cw = math.max(1,(d-pw)/nd - pw*0.7 - 0.4)
				local z = cz-hz+pw/2+(k+0.5)*(d-pw)/nd
				local sx = G.chance(0.5) and 1 or -1
				G.part(m,Vector3.new(0.1,cellH,cw),CFrame.new(cx+sx*(hx-0.55),yc,z),col,SP,{nc=true,ns=true})
			end
		end
	end
	if st.balc and st.front and floors >= 3 and ground then
		local f = st.front
		local alongX = math.abs(f.Z) > 0.5
		local len = (alongX and w or d) - 3
		local half = alongX and d/2 or w/2
		local p0 = Vector3.new(cx,0,cz)+f*half
		local base = CFrame.lookAt(p0, p0+f)
		for i=1,floors-1 do
			local yy = y0+gh+(i-1)*fh + bandH/2
			local cf = base + Vector3.new(0,yy,0)
			G.part(m,Vector3.new(len,0.5,2.6),cf*CFrame.new(0,-0.25,-1.3),trim,SP,{nc=true})
			G.part(m,Vector3.new(len,1.8,0.2),cf*CFrame.new(0,0.9,-2.5),C(190,220,235),Enum.Material.Glass,{nc=true,tr=0.45,ns=true})
		end
	end
	if st.neon then
		G.part(m,Vector3.new(w+0.7,0.5,d+0.7),CFrame.new(cx,topY-0.6,cz),st.neon,Enum.Material.Neon,{nc=true,ns=true})
	end
	return topY, H
end

local oldRoof = G.roofStuff
function G.roofStuff(m,cx,cz,w,d,top,st)
	local rt = st.roofType
	if rt == "pitched" then
		local h = math.min(w,d)*0.32
		local col = st.roofCol or G.pick(G.ROOFTILE)
		for _,s in ipairs({-1,1}) do
			local wp = Instance.new("WedgePart")
			wp.Anchored = true wp.Color = col wp.Material = SP wp.TopSurface = Enum.SurfaceType.Smooth wp.BottomSurface = Enum.SurfaceType.Smooth
			if w >= d then
				wp.Size = Vector3.new(w+1.2,h,d/2+0.6)
				wp.CFrame = CFrame.new(cx,top+h/2,cz+s*(d/4+0.3))*CFrame.Angles(0,(s<0) and 0 or math.pi,0)
			else
				wp.Size = Vector3.new(d+1.2,h,w/2+0.6)
				wp.CFrame = CFrame.new(cx+s*(w/4+0.3),top+h/2,cz)*CFrame.Angles(0,(s<0) and math.pi/2 or -math.pi/2,0)
			end
			wp.Parent = m
		end
		if G.chance(0.6) then
			G.part(m,Vector3.new(2,h*0.9,2),CFrame.new(cx+G.r(-w/4,w/4),top+h*0.6,cz+G.r(-d/4,d/4)),C(120,70,60),SP,{nc=true})
		end
	elseif rt == "garden" and w > 14 and d > 14 then
		G.part(m,Vector3.new(w-3,0.5,d-3),CFrame.new(cx,top+0.4,cz),C(105,160,85),Enum.Material.Grass,{nc=true})
		for _=1,G.ri(3,6) do
			local s = G.r(1.5,3)
			G.part(m,Vector3.new(s,s,s),CFrame.new(cx+G.r(-w/2+4,w/2-4),top+0.6+s/2,cz+G.r(-d/2+4,d/2-4))*CFrame.Angles(0,G.r(0,3),0),G.pick({C(90,150,75),C(120,175,90),C(75,135,70)}),SP,{nc=true})
		end
		G.part(m,Vector3.new(w-2,1.2,0.2),CFrame.new(cx,top+0.6,cz+d/2-1),C(190,220,235),Enum.Material.Glass,{nc=true,tr=0.5})
	elseif rt == "helipad" and w > 22 and d > 22 then
		local dia = math.min(w,d)-5
		G.cyl(m,Vector3.new(cx,top+0.8,cz),1,dia,C(60,62,70),SP)
		G.cyl(m,Vector3.new(cx,top+1.32,cz),0.05,dia*0.8,C(250,200,40),SP,{nc=true,ns=true})
		G.cyl(m,Vector3.new(cx,top+1.34,cz),0.05,dia*0.72,C(60,62,70),SP,{nc=true,ns=true})
		local hs = dia*0.25
		G.part(m,Vector3.new(hs*0.18,0.06,hs),CFrame.new(cx-hs*0.4,top+1.38,cz),C(255,255,255),SP,{nc=true,ns=true})
		G.part(m,Vector3.new(hs*0.18,0.06,hs),CFrame.new(cx+hs*0.4,top+1.38,cz),C(255,255,255),SP,{nc=true,ns=true})
		G.part(m,Vector3.new(hs*0.8,0.06,hs*0.18),CFrame.new(cx,top+1.38,cz),C(255,255,255),SP,{nc=true,ns=true})
		for k=0,3 do local a = k*math.pi/2+math.pi/4
			G.part(m,Vector3.new(0.8,0.8,0.8),CFrame.new(cx+math.cos(a)*dia/2,top+1.6,cz+math.sin(a)*dia/2),C(255,60,60),Enum.Material.Neon,{nc=true,ns=true}) end
	elseif rt == "crown" then
		local s = math.min(w,d)
		for i=1,3 do
			G.part(m,Vector3.new(s*(1-i*0.22),5,s*(1-i*0.22)),CFrame.new(cx,top+2.5+(i-1)*5,cz),st.trim or st.body,SP)
		end
		if st.neon then G.part(m,Vector3.new(s*0.8,0.4,s*0.8),CFrame.new(cx,top+5.2,cz),st.neon,Enum.Material.Neon,{nc=true,ns=true}) end
		local h = G.r(18,40)
		G.cyl(m,Vector3.new(cx,top+15+h/2,cz),h,0.8,C(200,200,205),SP,{nc=true})
		G.part(m,Vector3.new(1.3,1.3,1.3),CFrame.new(cx,top+15+h+0.5,cz),C(255,40,40),Enum.Material.Neon,{nc=true,ns=true,shape=Enum.PartType.Ball})
	elseif rt == "penthouse" and w > 18 and d > 18 then
		local pw2, pd2 = w*G.r(0.45,0.65), d*G.r(0.45,0.65)
		local ox, oz = G.r(-(w-pw2)/2+1,(w-pw2)/2-1), G.r(-(d-pd2)/2+1,(d-pd2)/2-1)
		G.part(m,Vector3.new(pw2,8,pd2),CFrame.new(cx+ox,top+4,cz+oz),G.pick(G.GLASS),SP,{refl=0.2})
		G.part(m,Vector3.new(pw2+1.2,0.8,pd2+1.2),CFrame.new(cx+ox,top+8.4,cz+oz),st.trim or st.body,SP)
		oldRoof(m,cx-ox*0.5,cz-oz*0.5,w*0.5,d*0.5,top,st)
	else
		oldRoof(m,cx,cz,w,d,top,st)
	end
end

function G.roundTower(m,cx,cz,dia,floors,st)
	local fh = st.fh or 11
	local H = 14 + (floors-1)*fh
	G.cyl(m,Vector3.new(cx,G.Y0+H/2,cz),H,dia-1.2,st.glass,SP,{refl=0.25,name="Core"})
	for i=0,floors-1 do
		local y = G.Y0 + ((i==0) and 0.6 or (14+(i-1)*fh))
		G.cyl(m,Vector3.new(cx,y,cz),(i==0) and 1.2 or 1.4,dia+0.3,st.body,SP,{nc=true})
	end
	for k=0,11 do
		local a = k*math.pi/6
		G.part(m,Vector3.new(1.4,H,0.7),CFrame.new(cx+math.cos(a)*(dia/2-0.2),G.Y0+H/2,cz+math.sin(a)*(dia/2-0.2))*CFrame.Angles(0,-a,0),st.body,SP,{nc=true})
	end
	G.cyl(m,Vector3.new(cx,G.Y0+H+1,cz),2,dia+0.6,st.body,SP)
	if st.neon then G.cyl(m,Vector3.new(cx,G.Y0+H-0.5,cz),0.6,dia+0.8,st.neon,Enum.Material.Neon,{nc=true,ns=true}) end
	G.cyl(m,Vector3.new(cx,G.Y0+H+4,cz),4,dia*0.5,st.trim or st.body,SP)
	return G.Y0+H+6
end

function G.building(parent,cx,cz,w,d,floors,st,front,kind)
	local m = Instance.new("Model")
	m.Name = st.name or "Building"
	st.front = front
	kind = kind or st.kind
	local top
	local shopDone = false
	if kind == "setback" and floors >= 12 then
		local f1 = math.floor(floors*0.5) local f2 = math.floor(floors*0.3) local f3 = math.max(2,floors-f1-f2)
		local y = G.section(m,cx,cz,w,d,G.Y0,f1,st)
		y = G.section(m,cx,cz,w*0.78,d*0.78,y,f2,st)
		y = G.section(m,cx,cz,w*0.56,d*0.56,y,f3,st)
		local sw = math.min(w,d)*0.4
		for i=1,4 do G.part(m,Vector3.new(sw*(1-i*0.2),6,sw*(1-i*0.2)),CFrame.new(cx,y+3+(i-1)*6,cz),st.trim or st.body,SP) end
		G.cyl(m,Vector3.new(cx,y+39,cz),30,0.9,C(205,205,210),SP,{nc=true})
		G.part(m,Vector3.new(1.4,1.4,1.4),CFrame.new(cx,y+54.6,cz),C(255,40,40),Enum.Material.Neon,{nc=true,ns=true,shape=Enum.PartType.Ball})
		top = y
	elseif kind == "podium" and front and floors >= 10 and w >= 30 and d >= 30 then
		local pst = G.STYLES.podium()
		pst.front = front
		local pf = G.ri(2,4)
		local y = G.section(m,cx,cz,w,d,G.Y0,pf,pst)
		if pst.shop then G.storefront(m,cx,cz,w,d,front,pst.gh) shopDone = true end
		local tw,td = w*G.r(0.55,0.72), d*G.r(0.55,0.72)
		local ox, oz = -front.X*(w-tw)/2*0.7, -front.Z*(d-td)/2*0.7
		G.part(m,Vector3.new(w-3,0.5,d-3),CFrame.new(cx,y+0.4,cz),C(105,160,85),Enum.Material.Grass,{nc=true})
		top = G.section(m,cx+ox,cz+oz,tw,td,y,floors-pf,st)
		G.roofStuff(m,cx+ox,cz+oz,tw,td,top,st)
		shopDone = true
	elseif kind == "round" and floors >= 10 then
		top = G.roundTower(m,cx,cz,math.min(w,d),floors,st)
		shopDone = true
	elseif kind == "stepped" and front and floors >= 4 then
		local alongX = math.abs(front.Z) > 0.5
		local D = alongX and d or w
		local df = D*0.45
		local dr = D - df - 0.4
		local ff = math.max(2, math.floor(floors*0.5))
		local fc = alongX and Vector3.new(cx,0,cz+front.Z*(D/2-df/2)) or Vector3.new(cx+front.X*(D/2-df/2),0,cz)
		local rc = alongX and Vector3.new(cx,0,cz-front.Z*(D/2-dr/2)) or Vector3.new(cx-front.X*(D/2-dr/2),0,cz)
		local fw, fd = alongX and w or df, alongX and df or d
		local rw, rd = alongX and w or dr, alongX and dr or d
		local t1 = G.section(m,fc.X,fc.Z,fw,fd,G.Y0,ff,st)
		G.roofStuff(m,fc.X,fc.Z,fw,fd,t1,{roofType="garden",body=st.body})
		local st2 = table.clone(st) st2.balc = false
		top = G.section(m,rc.X,rc.Z,rw,rd,G.Y0,floors,st2)
		G.roofStuff(m,rc.X,rc.Z,rw,rd,top,st2)
		if st.shop then G.storefront(m,fc.X,fc.Z,fw,fd,front,st.gh or st.fh or 11) end
		shopDone = true
	else
		top = G.section(m,cx,cz,w,d,G.Y0,floors,st)
		G.roofStuff(m,cx,cz,w,d,top,st)
	end
	if front and st.shop and not shopDone then G.storefront(m,cx,cz,w,d,front,st.gh or st.fh or 11) end
	m.Parent = parent
	return m, top
end

G.STYLES.podium = function()
	local b = G.pick(G.STONE)
	return {body=b, trim=b:Lerp(C(0,0,0),0.1), glass=G.pick(G.GLASS), fh=11, gh=14, bandH=3, pw=2.4, ws=9, shop=G.chance(0.7), refl=0.1, baseCol=G.chance(0.5) and G.pick(G.DARKS) or nil, roofType="none"}
end
G.STYLES.lowrise = function()
	local r = rng:NextNumber()
	local st
	if r < 0.38 then
		local b = G.pick(G.PASTEL)
		st = {body=b, trim=b:Lerp(C(255,255,255),0.35), glass=G.pick(G.GLASS), fh=10, gh=12, bandH=4.2, pw=2.2, ws=G.r(6,8.5), shop=true, watertower=true, lit=G.ri(0,3), refl=0.05}
		if G.chance(0.45) then st.roofType="pitched" st.parapet=1.2 end
	elseif r < 0.68 then
		local b = G.pick(G.BRICK)
		st = {body=b, trim=b, glass=G.pick(G.GLASS), fh=10, gh=12, bandH=4.5, pw=2.6, ws=G.r(5.5,7), shop=true, watertower=true, lit=G.ri(0,3), refl=0.05, cornice=G.pick(G.STONE), baseCol=G.chance(0.6) and G.pick(G.STONE) or nil}
	elseif r < 0.84 then
		local b = G.pick({C(240,240,236),C(225,225,220),C(70,75,90),C(200,205,210),C(185,160,130)})
		st = {mode="ribbon", body=b, trim=b, glass=G.pick(G.GLASS), fh=10, gh=12, bandH=5, pw=1.2, shop=true, lit=G.ri(0,2), refl=0.15, roofType=G.chance(0.5) and "garden" or nil}
	else
		local b = G.pick(G.PASTEL)
		st = {body=b, trim=C(245,245,240), glass=G.pick(G.GLASS), fh=10, gh=12, bandH=4, pw=2, ws=7, shop=G.chance(0.5), balc=true, lit=G.ri(0,3), refl=0.05, roofType=G.chance(0.3) and "pitched" or nil, parapet=1.2}
	end
	return st
end
G.STYLES.mid = function()
	local r = rng:NextNumber()
	local st
	if r < 0.25 then
		local b = G.pick(G.BRICK)
		st = {body=b, trim=b:Lerp(C(0,0,0),0.1), glass=G.pick(G.GLASS), fh=11, gh=13, bandH=3.4, pw=2.2, ws=G.r(5.5,7.5), shop=true, watertower=true, lit=G.ri(2,6), refl=0.08, cornice=G.chance(0.6) and G.pick(G.STONE) or nil, baseCol=G.chance(0.5) and G.pick(G.STONE) or nil}
	elseif r < 0.45 then
		local b = G.pick(G.PASTEL)
		st = {body=b, trim=C(240,240,236), glass=G.pick(G.GLASS), fh=10.5, gh=13, bandH=3.6, pw=2, ws=G.r(6,8), shop=G.chance(0.6), balc=true, lit=G.ri(2,6), refl=0.06, roofType=G.pick({"garden","penthouse","default"})}
	elseif r < 0.65 then
		local b = G.pick({C(240,240,236),C(228,226,220),C(60,64,78),C(205,210,215),C(180,170,155)})
		st = {mode="ribbon", body=b, trim=b, glass=G.pick(G.GLASS), fh=11, gh=13, bandH=5.5, pw=1.2, shop=G.chance(0.5), lit=G.ri(1,4), refl=0.2, roofType=G.pick({"garden","penthouse","default"}), neon=G.chance(0.15) and accent() or nil}
	elseif r < 0.82 then
		local b = G.pick(G.STONE)
		st = {mode="vertical", body=b, trim=b:Lerp(C(0,0,0),0.08), glass=G.pick(G.GLASS), fh=11, gh=14, bandH=1, pw=3, ws=G.r(5,6.5), shop=G.chance(0.6), lit=G.ri(2,6), refl=0.12, cornice=G.chance(0.4) and b:Lerp(C(255,255,255),0.3) or nil, roofType=G.chance(0.3) and "crown" or nil}
	else
		local g = G.pick(G.GLASS)
		st = {mode="curtain", body=g, trim=G.pick({C(200,205,212),C(60,64,75),C(230,230,230)}), mullion=g:Lerp(C(0,0,0),0.35), glass=g, fh=11, gh=14, ws=G.r(6,9), shop=false, lit=G.ri(1,4), refl=0.3, roofType=G.pick({"penthouse","default"})}
	end
	if st.mode ~= "curtain" and G.chance(0.22) then st.kind = "stepped" end
	return st
end
G.STYLES.tower = function()
	local r = rng:NextNumber()
	local st
	if r < 0.38 then
		local g = G.pick(G.GLASS)
		st = {mode="curtain", body=g, trim=G.pick({C(200,205,212),C(55,60,72),C(230,230,232)}), mullion=g:Lerp(C(0,0,0),0.35), glass=g, fh=11, gh=15, ws=G.r(6,10), lit=G.ri(4,12), refl=0.35, neon=G.chance(0.25) and accent() or nil, roofType=G.pick({"helipad","crown","penthouse"})}
	elseif r < 0.58 then
		local b = G.pick({C(60,64,78),C(85,90,105),C(205,195,175),C(150,140,130)})
		st = {mode="vertical", body=b, trim=b, glass=G.pick(G.GLASS), fh=11, gh=15, bandH=1, pw=2.8, ws=G.r(5,7), lit=G.ri(6,14), refl=0.2, neon=G.chance(0.4) and accent() or nil, roofType="crown"}
	elseif r < 0.78 then
		local b = G.pick({C(240,240,236),C(220,222,225),C(70,74,88)})
		st = {mode="ribbon", body=b, trim=b, glass=G.pick(G.GLASS), fh=11, gh=15, bandH=4.5, pw=1.2, lit=G.ri(4,10), refl=0.25, neon=G.chance(0.25) and accent() or nil, roofType=G.pick({"helipad","penthouse","default"})}
	else
		local b = G.pick(G.STONE)
		st = {body=b, trim=b, glass=G.pick(G.GLASS), fh=11, gh=14, bandH=1.4, pw=1.2, ws=G.r(6.5,9), lit=G.ri(6,14), refl=0.25, neon=G.chance(0.3) and accent() or nil, cornice=G.chance(0.3) and b:Lerp(C(255,255,255),0.3) or nil}
	end
	local k = rng:NextNumber()
	if k < 0.3 then st.kind = "podium" elseif k < 0.42 then st.kind = "setback" elseif k < 0.5 then st.kind = "round" end
	return st
end

-- ================= v3: procedural cars =================
G.CARCOLS = {C(240,240,238),C(240,240,238),C(240,240,238),C(185,188,194),C(185,188,194),C(185,188,194),C(28,30,34),C(28,30,34),C(28,30,34),
	C(110,114,122),C(110,114,122),C(35,60,120),C(60,110,180),C(190,35,40),C(120,25,35),C(40,90,60),C(205,190,160),C(140,190,220),C(230,120,40),C(245,200,40),C(40,140,140),C(110,60,140)}
G.CARTYPES = {
	sedan  = {L=17,  W=7.4, bh=2.4, bb=1.0, cl=8.5, ch=2.2, co=0.8},
	hatch  = {L=14.5,W=7.2, bh=2.6, bb=1.0, cl=7.5, ch=2.3, co=2.4},
	suv    = {L=17.5,W=8.0, bh=3.2, bb=1.3, cl=10.5,ch=2.6, co=1.6},
	van    = {L=18,  W=8.0, bh=3.0, bb=1.2, cl=14,  ch=3.6, co=1.2},
	pickup = {L=18.5,W=8.0, bh=2.8, bb=1.3, cl=6,   ch=2.6, co=-2.6, bed=true},
	sports = {L=16,  W=7.6, bh=2.0, bb=0.9, cl=6,   ch=1.6, co=0.6, spoiler=true},
	truck  = {L=20,  W=8.2, bh=3.0, bb=1.4, cl=4.5, ch=2.8, co=-7.2, box=true},
}
G.CARWEIGHTS = {"sedan","sedan","sedan","hatch","hatch","suv","suv","suv","van","pickup","sports","truck"}
function G.makeCar(parent, cf, kind, col)
	kind = kind or G.pick(G.CARWEIGHTS)
	local t = G.CARTYPES[kind]
	col = col or G.pick(G.CARCOLS)
	local m = Instance.new("Model") m.Name = "Car"
	local L, W = t.L, t.W
	-- body (forward = -Z)
	G.part(m, Vector3.new(W, t.bh, L), cf*CFrame.new(0, t.bb + t.bh/2, 0), col, SP, {refl=0.12, name="Body"})
	-- cabin glass + roof
	local cz = t.co
	local glass = C(38,48,62)
	G.part(m, Vector3.new(W-0.6, t.ch, t.cl), cf*CFrame.new(0, t.bb + t.bh + t.ch/2, cz), glass, SP, {refl=0.35, nc=true})
	G.part(m, Vector3.new(W-0.4, 0.45, t.cl-0.8), cf*CFrame.new(0, t.bb + t.bh + t.ch + 0.2, cz), col, SP, {refl=0.12, nc=true})
	if t.bed then
		G.part(m, Vector3.new(W-1.2, 0.3, L*0.42), cf*CFrame.new(0, t.bb + t.bh + 0.02, L*0.25), C(45,45,50), SP, {nc=true,ns=true})
	end
	if t.spoiler then
		G.part(m, Vector3.new(W-0.8, 0.3, 1.2), cf*CFrame.new(0, t.bb + t.bh + 1.1, L/2-0.8), col:Lerp(C(0,0,0),0.4), SP, {nc=true})
	end
	if t.box then
		local bc = G.pick({C(245,245,242),C(245,245,242),col,C(200,60,50),C(40,90,170)})
		G.part(m, Vector3.new(W+0.2, 8.5, 13.5), cf*CFrame.new(0, t.bb + t.bh + 4.0, 3.0), bc, SP, {name="Box"})
		if G.chance(0.6) then
			G.sign(m, Vector3.new(10, 3, 0.2), cf*CFrame.new(W/2+0.25, t.bb+t.bh+4.5, 3.0)*CFrame.Angles(0, -math.pi/2, 0), G.pick({"FAST DELIVERY","CITY MOVERS","FRESH FOODS","BONGO COLA","PARCEL GO"}), bc, bc:Lerp(C(0,0,0),0.75))
		end
	end
	-- wheels (axles)
	for _,z in ipairs({-L/2+3, L/2-3}) do
		G.part(m, Vector3.new(W+0.3, 2.7, 2.7), cf*CFrame.new(0, 1.35, z), C(25,25,28), SP, {nc=true, shape=Enum.PartType.Cylinder})
		G.part(m, Vector3.new(W+0.4, 1.3, 1.3), cf*CFrame.new(0, 1.35, z), C(170,172,178), SP, {nc=true, ns=true, shape=Enum.PartType.Cylinder})
	end
	-- lights
	G.part(m, Vector3.new(W-1.6, 0.6, 0.2), cf*CFrame.new(0, t.bb + t.bh*0.6, -L/2-0.05), C(255,246,220), Enum.Material.Neon, {nc=true, ns=true})
	G.part(m, Vector3.new(W-1.6, 0.5, 0.2), cf*CFrame.new(0, t.bb + t.bh*0.6, L/2+0.05), C(200,30,30), SP, {nc=true, ns=true})
	m.Parent = parent
	return m
end
function G.randomCar(parent, x, z, rot, gy)
	local r = rng:NextNumber()
	if r < 0.12 then return G.kit(parent, "Car_Taxi", x, z, rot, gy) end
	if r < 0.27 then return G.kit(parent, G.pick({"Car_Muscle","Car_Medium","Car_Small"}), x, z, rot, gy) end
	return G.makeCar(parent, CFrame.new(x, gy or G.Y0, z)*CFrame.Angles(0, rot or 0, 0))
end

-- ================= v4: nicer trees =================
G.TREE_GREENS = {C(88,150,70),C(102,164,78),C(74,136,64),C(118,172,84),C(66,122,60),C(96,156,90)}
G.TREE_AUTUMN = {C(226,130,50),C(214,92,48),C(236,184,64),C(190,70,50)}
local function ball(parent, pos, d, col) return G.part(parent, Vector3.new(d,d,d), CFrame.new(pos), col, SP, {nc=true, shape=Enum.PartType.Ball}) end
function G.tree(parent, x, z, s, gy)
	s = s or 1
	local y = gy or G.Y0
	local m = Instance.new("Model") m.Name = "Tree"
	local r = rng:NextNumber()
	local kind = r < 0.42 and "oak" or (r < 0.6 and "pine" or (r < 0.74 and "birch" or (r < 0.88 and "street" or "autumn")))
	m:SetAttribute("Kind", kind)
	if kind == "pine" then
		local h = 4*s
		G.cyl(m, Vector3.new(x, y + h/2, z), h, 1.1*s, C(96,70,50), SP)
		local g = G.pick({C(46,96,62),C(54,108,70),C(40,88,58)})
		for k=0,4 do
			local d = (9 - k*1.7)*s
			G.cyl(m, Vector3.new(x, y + h + k*2.6*s, z), 2.4*s, d, g:Lerp(C(120,170,110), k*0.05), SP, {nc=true})
		end
		G.cyl(m, Vector3.new(x, y + h + 13.4*s, z), 1.6*s, 1.4*s, g, SP, {nc=true})
	elseif kind == "birch" then
		local h = 9*s
		G.cyl(m, Vector3.new(x, y + h/2, z), h, 0.9*s, C(236,234,226), SP)
		for k=1,3 do G.part(m, Vector3.new(0.95*s, 0.3*s, 0.4*s), CFrame.new(x, y + k*2.4*s, z+0.3*s), C(40,40,40), SP, {nc=true,ns=true}) end
		local g = G.pick({C(150,190,90),C(170,200,100),C(136,180,84)})
		ball(m, Vector3.new(x, y + h + 1*s, z), 6*s, g)
		ball(m, Vector3.new(x + 1.6*s, y + h - 1*s, z + 1*s), 4.4*s, g:Lerp(C(255,255,160),0.12))
		ball(m, Vector3.new(x - 1.5*s, y + h - 0.6*s, z - 1.2*s), 4.2*s, g:Lerp(C(0,60,0),0.1))
	elseif kind == "street" then
		local h = 6*s
		G.cyl(m, Vector3.new(x, y + h/2, z), h, 0.8*s, C(110,80,56), SP)
		local g = G.pick(G.TREE_GREENS)
		ball(m, Vector3.new(x, y + h + 2.2*s, z), 6.4*s, g)
		G.cyl(m, Vector3.new(x, y + 0.25, z), 0.5, 3.6*s, C(90,70,52), SP, {nc=true,ns=true})
	else
		local h = 5*s
		G.cyl(m, Vector3.new(x, y + h/2, z), h, 1.3*s, C(104,74,52), SP)
		G.part(m, Vector3.new(0.6*s, 3*s, 0.6*s), CFrame.new(x + 0.9*s, y + h - 0.6*s, z)*CFrame.Angles(0,0,math.rad(-35)), C(104,74,52), SP, {nc=true})
		local pal = (kind == "autumn") and G.TREE_AUTUMN or G.TREE_GREENS
		local base = G.pick(pal)
		local n = G.ri(4,6)
		for k=1,n do
			local a = k/n*2*math.pi + G.r(-0.4,0.4)
			local rr = (k==1) and 0 or G.r(1.6,2.8)*s
			local d = ((k==1) and 7.6 or G.r(4.8,6.4))*s
			ball(m, Vector3.new(x + math.cos(a)*rr, y + h + G.r(1.2,3.8)*s, z + math.sin(a)*rr), d, base:Lerp(G.pick(pal), 0.35):Lerp(C(255,255,200), G.r(0,0.1)))
		end
	end
	m.Parent = parent
	return m
end
-- free spot check: no building volume around the canopy
function G.treeFits(x, z, s, gy, ignore)
	local y = gy or G.Y0
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	for _,p in ipairs(workspace:GetPartBoundsInBox(CFrame.new(x, y + 9*s, z), Vector3.new(6.5*s, 12*s, 6.5*s), params)) do
		if p.Name ~= "Road" and p.Name ~= "Sidewalk" and p.Name ~= "Grass" and p.Name ~= "Path" and p.Name ~= "Baseplate" and not p:IsA("Terrain") then
			if p.Size.Y > 7 and math.min(p.Size.X, p.Size.Z) > 1.8 then return false end
		end
	end
	return true
end

-- ================= v5: kiosks & food trucks =================
G.KIOSKTYPES = {
	{name="COFFEE", col=C(120,72,48), acc=C(240,220,190), goods={C(240,240,235),C(120,72,48)}},
	{name="NEWS", col=C(40,90,160), acc=C(250,250,250), goods={C(240,240,235),C(230,60,60),C(250,200,60)}},
	{name="ICE CREAM", col=C(240,150,190), acc=C(255,250,240), goods={C(255,200,220),C(250,240,200),C(150,220,200)}},
	{name="HOT DOGS", col=C(220,60,45), acc=C(255,210,60), goods={C(200,120,70),C(250,200,60)}},
	{name="FLOWERS", col=C(70,140,90), acc=C(250,245,235), goods={C(235,80,110),C(250,200,60),C(170,110,220),C(255,140,60)}},
	{name="TICKETS", col=C(60,64,74), acc=C(250,200,40), goods={C(250,200,40)}},
}
-- cf: ground centre, front = -Z (LookVector)
function G.kiosk(parent, cf, kt)
	kt = kt or G.pick(G.KIOSKTYPES)
	local m = Instance.new("Model") m.Name = "Kiosk"
	local W, D, H = 5.6, 4.4, 7
	G.part(m, Vector3.new(W, 0.4, D), cf*CFrame.new(0, 0.2, 0), C(90,92,98), SP)
	G.part(m, Vector3.new(W, H, D-0.6), cf*CFrame.new(0, H/2+0.4, 0.3), kt.col, SP, {name="Body"})
	G.part(m, Vector3.new(W-0.6, 2.6, 0.2), cf*CFrame.new(0, 4.6, -D/2+0.25), C(30,34,40), SP, {nc=true,ns=true})
	G.part(m, Vector3.new(W+0.2, 0.5, 1.4), cf*CFrame.new(0, 3.2, -D/2+0.1), kt.acc, SP)
	for i,gc in ipairs(kt.goods) do
		for k=0,1 do G.part(m, Vector3.new(0.7,0.7,0.7), cf*CFrame.new(-1.8 + (i-1)*1.2 + k*0.5, 3.8, -D/2+0.3), gc, SP, {nc=true,ns=true}) end
	end
	-- striped awning
	for k=0,5 do
		local w = W/6
		G.part(m, Vector3.new(w, 0.25, 2.2), cf*CFrame.new(-W/2 + w*(k+0.5), 6.4, -D/2-0.6)*CFrame.Angles(math.rad(22),0,0), (k%2==0) and kt.col or kt.acc, SP, {nc=true})
	end
	-- roof with overhang + sign board
	G.part(m, Vector3.new(W+1, 0.5, D+0.8), cf*CFrame.new(0, H+0.65, 0), kt.acc, SP)
	G.part(m, Vector3.new(W+1.1, 0.25, D+0.9), cf*CFrame.new(0, H+0.4, 0), kt.col:Lerp(C(0,0,0),0.3), SP, {nc=true})
	G.sign(m, Vector3.new(W, 1.6, 0.3), cf*CFrame.new(0, H+1.9, -D/2+0.4), kt.name, kt.acc, kt.col)
	-- side menu board + lamp
	G.sign(m, Vector3.new(0.2, 2.2, 1.8), cf*CFrame.new(W/2+0.11, 4, 0.4)*CFrame.Angles(0, math.pi/2, 0)*CFrame.Angles(0,math.pi,0), "MENU", C(30,30,34), kt.acc).Size = Vector3.new(1.8, 2.2, 0.2)
	local lp = G.part(m, Vector3.new(0.6, 0.3, 0.6), cf*CFrame.new(0, 6.2, -D/2+0.9), C(255,240,200), Enum.Material.Neon, {nc=true,ns=true})
	local pl = Instance.new("PointLight") pl.Range = 10 pl.Brightness = 1 pl.Color = C(255,225,170) pl.Parent = lp
	m.Parent = parent
	return m
end
function G.foodtruck2(parent, cf)
	local m = Instance.new("Model") m.Name = "FoodTruck"
	local col = G.pick({C(250,190,40),C(240,90,80),C(90,180,220),C(130,200,110),C(250,250,245),C(200,120,220)})
	local food = G.pick({"TACOS","HOT DOGS","ICE CREAM","COFFEE","BURGERS","WAFFLES","PIZZA","NOODLES"})
	local L = 13
	-- body (front = -Z)
	G.part(m, Vector3.new(6, 6.6, L-3.5), cf*CFrame.new(0, 4.6, 1.75), col, SP, {name="Body"})
	G.part(m, Vector3.new(6.05, 0.8, L-3.5), cf*CFrame.new(0, 2.1, 1.75), col:Lerp(C(0,0,0),0.35), SP, {nc=true})
	G.part(m, Vector3.new(6.05, 0.4, L-3.5), cf*CFrame.new(0, 7.4, 1.75), C(255,255,255), SP, {nc=true})
	-- cab
	G.part(m, Vector3.new(5.8, 4.6, 3.6), cf*CFrame.new(0, 3.6, -L/2+1.8), col, SP)
	G.part(m, Vector3.new(5.4, 2, 0.2), cf*CFrame.new(0, 4.7, -L/2-0.02)*CFrame.Angles(math.rad(-12),0,0), C(40,52,66), SP, {nc=true,refl=0.3})
	for _,x in ipairs({-2.2, 2.2}) do G.part(m, Vector3.new(1, 0.6, 0.2), cf*CFrame.new(x, 2.4, -L/2-0.05), C(255,246,220), Enum.Material.Neon, {nc=true,ns=true}) end
	G.part(m, Vector3.new(6, 0.8, 0.5), cf*CFrame.new(0, 1.6, -L/2-0.1), C(160,162,168), SP, {nc=true})
	-- serving hatch on the right side (+X)
	G.part(m, Vector3.new(0.2, 2.6, 6), cf*CFrame.new(3.05, 5, 2), C(35,35,40), SP, {nc=true,ns=true})
	G.part(m, Vector3.new(1.6, 0.25, 6.4), cf*CFrame.new(3.8, 6.6, 2)*CFrame.Angles(0,0,math.rad(-20)), C(255,255,255), SP, {nc=true})
	G.part(m, Vector3.new(1.2, 0.3, 6), cf*CFrame.new(3.6, 3.7, 2), C(200,200,205), Enum.Material.Metal, {nc=true})
	G.sign(m, Vector3.new(7, 1.6, 0.2), cf*CFrame.new(3.12, 8.4, 2)*CFrame.Angles(0, -math.pi/2, 0), food, col:Lerp(C(0,0,0),0.4), C(255,255,255))
	G.sign(m, Vector3.new(7, 1.6, 0.2), cf*CFrame.new(-3.12, 8.4, 2)*CFrame.Angles(0, math.pi/2, 0), food, col:Lerp(C(0,0,0),0.4), C(255,255,255))
	G.part(m, Vector3.new(1.6, 0.8, 1.6), cf*CFrame.new(0, 8.1, 4), C(170,172,178), Enum.Material.Metal, {nc=true})
	for _,z in ipairs({-L/2+2, L/2-2.5}) do
		for _,s in ipairs({-1,1}) do
			G.part(m, Vector3.new(0.9, 2.6, 2.6), cf*CFrame.new(s*2.75, 1.3, z)*CFrame.Angles(0,0,math.pi/2), C(25,25,28), SP, {nc=true, shape=Enum.PartType.Cylinder}).Size = Vector3.new(0.9, 2.6, 2.6)
			G.part(m, Vector3.new(0.95, 1.2, 1.2), cf*CFrame.new(s*2.8, 1.3, z), C(190,192,198), SP, {nc=true,ns=true, shape=Enum.PartType.Cylinder})
		end
	end
	-- menu A-frame + 2 bistro tables
	local mb = cf*CFrame.new(5.6, 0, -2)
	G.part(m, Vector3.new(1.6, 2.4, 0.2), mb*CFrame.new(0, 1.2, 0)*CFrame.Angles(math.rad(12),0,0), C(30,30,34), SP, {nc=true})
	for k=0,1 do
		local tcf = cf*CFrame.new(7.5, 0, 1.5 + k*4.5)
		G.cyl(m, (tcf*CFrame.new(0,1.6,0)).Position, 3.2, 0.3, C(60,62,70), SP, {nc=true})
		G.cyl(m, (tcf*CFrame.new(0,3.2,0)).Position, 0.2, 2.2, C(240,240,240), SP)
		G.cyl(m, (tcf*CFrame.new(0,6.5,0)).Position, 0.3, 5.5, col, SP, {nc=true})
		G.cyl(m, (tcf*CFrame.new(0,4.9,0)).Position, 3.4, 0.15, C(200,200,200), SP, {nc=true})
	end
	m.Parent = parent
	return m
end

-- ================= v6: street trees & bushes =================
function G.streetTree(parent, x, z, gy)
	local y = gy or G.Y0
	local m = Instance.new("Model") m.Name = "StreetTree"
	G.part(m, Vector3.new(3.2, 0.12, 3.2), CFrame.new(x, y+0.06, z), C(60,62,68), Enum.Material.DiamondPlate, {nc=true})
	G.part(m, Vector3.new(2.4, 0.14, 2.4), CFrame.new(x, y+0.08, z), C(92,70,52), SP, {nc=true,ns=true})
	G.cyl(m, Vector3.new(x, y+3.6, z), 7.2, 0.6, C(104,76,54), SP)
	local g = G.pick(G.TREE_GREENS)
	local kind = rng:NextNumber()
	if kind < 0.5 then
		G.part(m, Vector3.new(4.6,4.6,4.6), CFrame.new(x, y+9.2, z), g, SP, {nc=true, shape=Enum.PartType.Ball})
		G.part(m, Vector3.new(3,3,3), CFrame.new(x+0.6, y+11, z-0.4), g:Lerp(C(255,255,170),0.12), SP, {nc=true, shape=Enum.PartType.Ball})
	elseif kind < 0.8 then
		for k=0,2 do G.part(m, Vector3.new(3.6-k*0.7,3.2,3.6-k*0.7), CFrame.new(x, y+8.4+k*2.2, z), g:Lerp(C(0,50,0), k*0.08), SP, {nc=true, shape=Enum.PartType.Ball}) end
	else
		local a = G.pick(G.TREE_AUTUMN)
		G.part(m, Vector3.new(4.4,4.4,4.4), CFrame.new(x, y+9.2, z), a, SP, {nc=true, shape=Enum.PartType.Ball})
	end
	m.Parent = parent
	return m
end
function G.bush(parent, x, z, gy, s)
	s = s or 1
	local y = gy or G.Y0
	local m = Instance.new("Model") m.Name = "Bush"
	local g = G.pick(G.TREE_GREENS)
	for k=1,3 do
		local d = G.r(1.8,2.6)*s
		G.part(m, Vector3.new(d,d*0.85,d), CFrame.new(x + G.r(-0.8,0.8)*s, y + d*0.38, z + G.r(-0.8,0.8)*s), g:Lerp(C(0,40,0), G.r(0,0.15)), SP, {nc=true, shape=Enum.PartType.Ball})
	end
	if G.chance(0.35) then G.part(m, Vector3.new(0.6,0.6,0.6), CFrame.new(x, y + 1.9*s, z), G.pick({C(235,80,110),C(250,250,250),C(250,200,60)}), SP, {nc=true,ns=true, shape=Enum.PartType.Ball}) end
	m.Parent = parent
	return m
end

return G
