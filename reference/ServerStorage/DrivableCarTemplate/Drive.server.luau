-- Arcade car controller: the chassis is pushed by a LinearVelocity (only sideways, gravity
-- stays free) and turned by an AngularVelocity (which also keeps the car upright). The
-- wheels roll freely and steer for the looks. Top speed / torque come from attributes
-- (MaxSpeed, Torque) - set per patrol car tier, lower on the shared lot cars.
local car = script.Parent
local seat = car:WaitForChild("DriveSeat")
local chassis = car:WaitForChild("Chassis")

local MAX_SPEED = car:GetAttribute("MaxSpeed") or 75
local TORQUE = car:GetAttribute("Torque") or 9000
local ACCEL = MAX_SPEED / math.clamp(3.2 - TORQUE / 7000, 1.2, 3) -- studs/s^2
local BRAKE = 70
local REVERSE = 22
local MAX_YAW = 1.9 -- rad/s at low speed

local steers = {}
for _, d in ipairs(car:GetDescendants()) do
  if d:IsA("HingeConstraint") then
    if d.Name:sub(1, 5) == "Motor" then
      d.ActuatorType = Enum.ActuatorType.None -- free rolling
    else
      table.insert(steers, d)
    end
  end
end

local att = chassis:FindFirstChild("DriveAttachment") or Instance.new("Attachment")
att.Name = "DriveAttachment"
att.Parent = chassis
local mass = 0
for _, p in ipairs(car:GetDescendants()) do
  if p:IsA("BasePart") and not p.Massless then mass += p:GetMass() end
end
local push = chassis:FindFirstChild("DrivePush") or Instance.new("LinearVelocity")
push.Name = "DrivePush"
push.Attachment0 = att
push.RelativeTo = Enum.ActuatorRelativeTo.World
push.ForceLimitMode = Enum.ForceLimitMode.PerAxis
push.MaxAxesForce = Vector3.new(mass * 120, 0, mass * 120)
push.VectorVelocity = Vector3.zero
push.Parent = chassis
local turn = chassis:FindFirstChild("DriveTurn") or Instance.new("AngularVelocity")
turn.Name = "DriveTurn"
turn.Attachment0 = att
turn.RelativeTo = Enum.ActuatorRelativeTo.World
turn.MaxTorque = mass * 400
turn.AngularVelocity = Vector3.zero
turn.Parent = chassis

-- Engine sound (3D, everyone nearby hears it).
local engine = chassis:FindFirstChild("Engine") or Instance.new("Sound")
engine.Name = "Engine"
engine.SoundId = "rbxassetid://80317022777602"
engine.Looped = true
engine.Volume = 0
engine.RollOffMinDistance = 12
engine.RollOffMaxDistance = 140
engine.Parent = chassis
engine:Play()

local speed = 0
local home = car:GetPivot()
while true do
  local dt = task.wait()
  local thr, str = seat.ThrottleFloat, seat.SteerFloat
  local look = chassis.CFrame.LookVector
  local flat = Vector3.new(look.X, 0, look.Z)
  if flat.Magnitude < 0.1 then flat = Vector3.new(0, 0, -1) end
  flat = flat.Unit
  local occupied = seat.Occupant ~= nil
  if not occupied then thr, str = 0, 0 end

  local target = if thr > 0.05 then MAX_SPEED elseif thr < -0.05 then -REVERSE else 0
  local rate = if (target == 0) or (math.sign(target) ~= math.sign(speed) and speed ~= 0) then BRAKE else ACCEL
  if speed < target then speed = math.min(speed + rate * dt, target) else speed = math.max(speed - rate * dt, target) end
  -- don't keep pushing into a wall: follow what the car really does
  local actual = chassis.AssemblyLinearVelocity
  local real = Vector3.new(actual.X, 0, actual.Z):Dot(flat)
  if math.abs(real) + 6 < math.abs(speed) then speed = real + math.sign(speed) * 6 end
  push.VectorVelocity = flat * speed

  local grip = math.clamp(math.abs(speed) / 12, 0, 1) * (1 - math.clamp(math.abs(speed) / MAX_SPEED, 0, 1) * 0.45)
  local yaw = -str * MAX_YAW * grip * (if speed < 0 then -1 else 1)
  turn.AngularVelocity = Vector3.new(0, yaw, 0)
  for _, st in ipairs(steers) do st.TargetAngle = -str * 28 end

  engine.Volume = if occupied then 0.35 + math.abs(speed) / MAX_SPEED * 0.4 else 0
  engine.PlaybackSpeed = 0.75 + math.abs(speed) / MAX_SPEED * 0.9

  if chassis.Position.Y < 200 then car:PivotTo(home) chassis.AssemblyLinearVelocity = Vector3.zero speed = 0 end
end
