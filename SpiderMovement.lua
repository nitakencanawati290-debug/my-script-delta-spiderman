--[[
	SpiderMovement  (LocalScript)
	Location: StarterPlayer > StarterPlayerScripts
	Single script, no ModuleScripts. R6 + R15.

	PC KEYS
	  E (hold)  swing web      F  web zip        G  web (current mode)
	  Q  release web           C  crawl on/off   R  switch web mode
	  V (hold, release)  charge super jump (quick tap = flip hop)
	  Space  release web / wall jump / air flip (back + Space = backflip)
	MOBILE: on-screen buttons WEB, SWING, ZIP, RELEASE, CRAWL, JUMP
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local V3 = Vector3.new

----------------------------------------------------------------------
-- CONFIG (tune these)
----------------------------------------------------------------------
local CFG = {
	EnableSounds = true,
	WebRange = 300,
	WebCooldown = 0.15,
	WebTravelSpeed = 900,
	MinWebDistance = 12,
	MinSwingHeight = 8,
	RopeSlack = 0.97,
	MinRope = 10,
	GroundHop = 42,
	SwingAccel = 80,
	SwingDrag = 0.10,
	SwingMaxSpeed = 150,
	SwingLean = 1.0,
	ReelSpeed = 14,
	ReelMinFraction = 0.55,
	HangSpeed = 9,
	HangDamping = 0.9,
	ZipMaxSpeed = 140,
	ZipAccel = 280,
	ZipArriveDistance = 4,
	CrawlSpeed = 17,
	WallRunSpeed = 40,
	WallRunTime = 1.8,
	WallRunFade = 0.8,
	WallRunMinSpeed = 24,
	WallCheckDistance = 3.8,
	WallGrabRange = 7,
	WallLossTime = 0.4,
	AutoWallRun = true,
	WallJumpOut = 48,
	WallJumpUp = 38,
	ChargeTime = 1.1,
	JumpMinUp = 62,
	JumpMaxUp = 155,
	JumpMinFwd = 18,
	JumpMaxFwd = 85,
	HopUp = 52,
	AirAccel = 45,
	FlipTime = 0.62,
	FovBoost = 16,
	LandTime = 0.4,
}

-- Built-in client sounds. If one is missing the script just stays silent.
local SOUND_IDS = {
	shoot = "rbxasset://sounds/swordslash.wav",
	hit = "rbxasset://sounds/electronicpingshort.wav",
	jump = "rbxasset://sounds/action_jump.mp3",
	land = "rbxasset://sounds/action_jump_land.mp3",
}

----------------------------------------------------------------------
-- POSES (Euler offsets in the parent part's frame, applied on Motor6D.C0)
----------------------------------------------------------------------
local POSES = {
	Swing = {
		RightShoulder = V3(2.55, 0, 0.12), LeftShoulder = V3(0.75, 0, -0.55),
		RightElbow = V3(0.2, 0, 0), LeftElbow = V3(0.9, 0, 0),
		RightHip = V3(0.55, 0, 0.06), LeftHip = V3(-0.45, 0, -0.06),
		RightKnee = V3(-0.95, 0, 0), LeftKnee = V3(-0.35, 0, 0),
		Neck = V3(0.4, 0, 0), Waist = V3(0.1, 0, 0),
	},
	Hang = {
		RightShoulder = V3(2.95, 0, 0.1), LeftShoulder = V3(0.35, 0, -0.45),
		RightElbow = V3(0.1, 0, 0), LeftElbow = V3(0.5, 0, 0),
		RightHip = V3(0.12, 0, 0.1), LeftHip = V3(-0.08, 0, -0.1),
		RightKnee = V3(-0.3, 0, 0), LeftKnee = V3(-0.55, 0, 0),
		Neck = V3(0.15, 0, 0),
	},
	Zip = {
		RightShoulder = V3(2.85, 0, 0.18), LeftShoulder = V3(2.85, 0, -0.18),
		RightElbow = V3(0.1, 0, 0), LeftElbow = V3(0.1, 0, 0),
		RightHip = V3(-0.25, 0, 0.05), LeftHip = V3(-0.35, 0, -0.05),
		RightKnee = V3(-0.35, 0, 0), LeftKnee = V3(-0.5, 0, 0),
		Neck = V3(0.3, 0, 0),
	},
	Fly = {
		RightShoulder = V3(0.2, 0, 1.45), LeftShoulder = V3(0.2, 0, -1.45),
		RightHip = V3(0.15, 0, 0.4), LeftHip = V3(-0.15, 0, -0.4),
		RightKnee = V3(-0.4, 0, 0), LeftKnee = V3(-0.25, 0, 0),
		Neck = V3(0.2, 0, 0),
	},
	Tuck = {
		RightShoulder = V3(1.2, 0, 0.35), LeftShoulder = V3(1.2, 0, -0.35),
		RightElbow = V3(1.4, 0, 0), LeftElbow = V3(1.4, 0, 0),
		RightHip = V3(1.6, 0, 0.1), LeftHip = V3(1.6, 0, -0.1),
		RightKnee = V3(-1.9, 0, 0), LeftKnee = V3(-1.9, 0, 0),
		Neck = V3(-0.3, 0, 0),
	},
	Crouch = {
		RightShoulder = V3(-0.9, 0, 0.3), LeftShoulder = V3(-0.9, 0, -0.3),
		RightElbow = V3(0.3, 0, 0), LeftElbow = V3(0.3, 0, 0),
		RightHip = V3(1.15, 0, 0.12), LeftHip = V3(1.15, 0, -0.12),
		RightKnee = V3(-1.95, 0, 0), LeftKnee = V3(-1.95, 0, 0),
		Waist = V3(-0.45, 0, 0), Neck = V3(0.35, 0, 0),
	},
	Land = {
		RightShoulder = V3(0.8, 0, 0.5), LeftShoulder = V3(0.8, 0, -0.5),
		RightElbow = V3(0.5, 0, 0), LeftElbow = V3(0.5, 0, 0),
		RightHip = V3(1.0, 0, 0.2), LeftHip = V3(0.8, 0, -0.2),
		RightKnee = V3(-1.6, 0, 0), LeftKnee = V3(-1.4, 0, 0),
		Waist = V3(-0.35, 0, 0), Neck = V3(0.3, 0, 0),
	},
	Crawl = {
		RightShoulder = V3(2.3, 0, 0.35), LeftShoulder = V3(1.6, 0, -0.35),
		RightElbow = V3(0.5, 0, 0), LeftElbow = V3(0.9, 0, 0),
		RightHip = V3(0.4, 0, 0.2), LeftHip = V3(-0.1, 0, -0.2),
		RightKnee = V3(-0.8, 0, 0), LeftKnee = V3(-0.5, 0, 0),
		Neck = V3(0.45, 0, 0),
	},
}
local CRAWL_SWING = {
	RightShoulder = V3(0.55, 0, 0), LeftShoulder = V3(-0.55, 0, 0),
	RightHip = V3(0.65, 0, 0), LeftHip = V3(-0.65, 0, 0),
}
local ROLES = {
	Root = true, Waist = true, Neck = true,
	RightShoulder = true, LeftShoulder = true, RightElbow = true, LeftElbow = true,
	RightHip = true, LeftHip = true, RightKnee = true, LeftKnee = true,
}

local RED = Color3.fromRGB(214, 28, 49)
local BLUE = Color3.fromRGB(34, 84, 196)
local NAVY = Color3.fromRGB(10, 14, 32)
local WHITE = Color3.new(1, 1, 1)
local DIM = Color3.fromRGB(150, 160, 185)

----------------------------------------------------------------------
-- STATE
----------------------------------------------------------------------
local S = nil              -- current character session
local webMode = "Swing"    -- "Swing" or "Zip"
local act = {}             -- actions (used by GUI buttons and keys)
local hud = {}
local controls = nil
local keySwingHeld = false

-- forward declarations
local setControlled, leaveMode, enterWall, exitWall, startFlip, setAir
local releaseWeb, cleanupSession

task.spawn(function()
	local ok, result = pcall(function()
		local ps = player:WaitForChild("PlayerScripts")
		local pm = ps:WaitForChild("PlayerModule", 10)
		if not pm then return nil end
		return require(pm):GetControls()
	end)
	if ok then controls = result end
end)

----------------------------------------------------------------------
-- HELPERS
----------------------------------------------------------------------
local function expAlpha(k, dt) return 1 - math.exp(-k * dt) end

local function safeUnit(v, fallback)
	if v.Magnitude > 1e-4 then return v.Unit end
	return fallback
end

local function flat(v)
	local f = V3(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then return nil end
	return f.Unit
end

-- rotation-only CFrame whose UpVector = up and LookVector ~ look
local function orientation(up, look)
	up = safeUnit(up, Vector3.yAxis)
	local l = look - up * look:Dot(up)
	if l.Magnitude < 1e-3 then
		local alt = (math.abs(up.Y) < 0.95) and Vector3.yAxis or Vector3.xAxis
		l = alt - up * alt:Dot(up)
	end
	l = l.Unit
	local back = -l
	local right = up:Cross(back)
	return CFrame.fromMatrix(Vector3.zero, right, up, back)
end

local function camFlatBasis()
	local c = Workspace.CurrentCamera
	local cf = c and c.CFrame or CFrame.new()
	local f = flat(cf.LookVector) or flat(cf.UpVector) or V3(0, 0, -1)
	local r = V3(-f.Z, 0, f.X)
	return f, r
end

-- Vector2(x = right, y = forward), magnitude <= 1
local function getMoveInput()
	local x, y = 0, 0
	if controls then
		local ok, mv = pcall(function() return controls:GetMoveVector() end)
		if ok and typeof(mv) == "Vector3" then x, y = mv.X, -mv.Z end
	elseif not UserInputService:GetFocusedTextBox() then
		local UIS = UserInputService
		if UIS:IsKeyDown(Enum.KeyCode.W) then y = y + 1 end
		if UIS:IsKeyDown(Enum.KeyCode.S) then y = y - 1 end
		if UIS:IsKeyDown(Enum.KeyCode.D) then x = x + 1 end
		if UIS:IsKeyDown(Enum.KeyCode.A) then x = x - 1 end
	end
	local m = math.sqrt(x * x + y * y)
	if m > 1 then x, y = x / m, y / m end
	return Vector2.new(x, y)
end

local function surfaceDirection(n, wish)
	if math.abs(n.Y) >= 0.7 then
		return wish - n * wish:Dot(n)
	end
	local upW = Vector3.yAxis - n * n.Y
	local tangent = Vector3.yAxis:Cross(n)
	if upW.Magnitude < 1e-3 or tangent.Magnitude < 1e-3 then return wish end
	return tangent.Unit * wish:Dot(tangent.Unit) + upW.Unit * (-wish:Dot(n))
end

local function toast(text)
	if not hud.toast then return end
	hud.toast.Text = text
	hud.toast.Visible = true
	hud.toastUntil = os.clock() + 1.1
end

local function playSound(name, pitch)
	if not CFG.EnableSounds or not S then return end
	local snd = S.sounds[name]
	if snd then
		snd.PlaybackSpeed = pitch or 1
		snd.TimePosition = 0
		snd:Play()
	end
end

local function kill(inst)
	if inst then pcall(function() inst:Destroy() end) end
end

----------------------------------------------------------------------
-- WEB SLOTS (reused Beam + anchored invisible part; nothing created per frame)
----------------------------------------------------------------------
local function makeEmitter(parent, size, smin, smax)
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.Lifetime = NumberRange.new(0.25, 0.5)
	pe.Speed = NumberRange.new(smin, smax)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	pe.Color = ColorSequence.new(WHITE)
	pe.LightEmission = 1
	pe.Drag = 3
	pe.Parent = parent
	return pe
end

local function makeSlot(s, name)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = V3(0.4, 0.4, 0.4)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = s.webFolder
	local att = Instance.new("Attachment")
	att.Parent = part
	local beam = Instance.new("Beam")
	beam.Attachment0 = s.handAtt
	beam.Attachment1 = att
	beam.Color = ColorSequence.new(WHITE)
	beam.Width0 = 0.16
	beam.Width1 = 0.16
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Transparency = NumberSequence.new(0.05)
	beam.Enabled = false
	beam.Parent = part
	local pe = makeEmitter(att, 0.7, 8, 22)
	return {
		part = part, att = att, beam = beam, pe = pe,
		active = false, arrived = false, t = 0, travel = 0.1,
		pos = Vector3.zero, hitPart = nil, localPos = nil,
	}
end

local function slotStart(slot, pos, hitPart, travel)
	if hitPart and hitPart:IsA("Terrain") then hitPart = nil end
	slot.active = true
	slot.arrived = false
	slot.t = 0
	slot.travel = travel
	slot.pos = pos
	slot.hitPart = hitPart
	slot.localPos = hitPart and hitPart.CFrame:PointToObjectSpace(pos) or nil
	slot.part.CFrame = CFrame.new(S.handAtt.WorldPosition)
	slot.beam.Enabled = true
	playSound("shoot", 1.4 + math.random() * 0.3)
	S.muzzle:Emit(6)
end

local function slotStop(slot)
	slot.active = false
	slot.arrived = false
	slot.hitPart = nil
	slot.beam.Enabled = false
end

-- returns false if the attached part disappeared
local function slotUpdate(slot, dt)
	if not slot.active then return true end
	local hp = slot.hitPart
	if hp then
		if not hp.Parent then return false end
		slot.pos = hp.CFrame:PointToWorldSpace(slot.localPos)
	end
	if not slot.arrived then
		slot.t = math.min(1, slot.t + dt / slot.travel)
		local e = 1 - (1 - slot.t) ^ 2
		slot.part.CFrame = CFrame.new(S.handAtt.WorldPosition:Lerp(slot.pos, e))
		if slot.t >= 1 then
			slot.arrived = true
			slot.pe:Emit(10)
			playSound("hit", 1.3)
		end
	else
		slot.part.CFrame = CFrame.new(slot.pos)
	end
	return true
end

----------------------------------------------------------------------
-- TARGET FINDING
----------------------------------------------------------------------
local function findTarget(kind)
	local s = S
	local hrpPos = s.hrp.Position
	local cam = Workspace.CurrentCamera
	local rp = s.rayParams
	local best = nil

	local function consider(origin, dir, score)
		local r = Workspace:Raycast(origin, dir * CFG.WebRange, rp)
		if not r then return end
		local d = (r.Position - hrpPos).Magnitude
		if d < CFG.MinWebDistance then return end
		if kind == "Swing" and r.Position.Y < hrpPos.Y + CFG.MinSwingHeight then return end
		if not best or score > best.score then
			best = { pos = r.Position, normal = r.Normal, part = r.Instance, score = score, dist = d }
		end
	end

	-- 1) exact crosshair (screen centre)
	local vp = cam.ViewportSize
	local ray = cam:ViewportPointToRay(vp.X / 2, vp.Y / 2)
	consider(ray.Origin, ray.Direction, 100)
	if best then return best end

	-- 2) auto-aim fan in front of the player
	local look = flat(cam.CFrame.LookVector) or flat(s.hrp.CFrame.LookVector) or V3(0, 0, -1)
	local origin = hrpPos + V3(0, 2, 0)
	local base = CFrame.lookAt(origin, origin + look)
	local pitches = (kind == "Swing") and { 40, 55, 70, 25 } or { 20, 35, 50, 5 }
	local yaws = { 0, 18, -18, 36, -36 }
	for pi, p in ipairs(pitches) do
		for yi, y in ipairs(yaws) do
			local dir = (base * CFrame.Angles(math.rad(p), math.rad(y), 0)).LookVector
			consider(origin, dir, 50 - pi * 6 - yi * 2)
		end
	end
	return best
end

----------------------------------------------------------------------
-- MODE CONTROL
----------------------------------------------------------------------
setControlled = function(on)
	local s = S
	if s.controlled == on then return end
	s.controlled = on
	local hrp, hum = s.hrp, s.hum
	if on then
		s.flip = nil
		s.charging = false
		s.charge = 0
		hum.WalkSpeed = s.baseWalkSpeed
		hum.PlatformStand = true
		hum.AutoRotate = false
		s.align.CFrame = hrp.CFrame.Rotation
		s.align.Enabled = true
	else
		s.align.Enabled = false
		s.antiG.Enabled = false
		s.antiG.Force = Vector3.zero
		local v = hrp.AssemblyLinearVelocity
		local hv = V3(v.X, 0, v.Z)
		local look = (hv.Magnitude > 8) and hv.Unit or flat(hrp.CFrame.LookVector) or (camFlatBasis())
		hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + look)
		hrp.AssemblyAngularVelocity = Vector3.zero
		hum.AutoRotate = true
		hum.PlatformStand = false
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

leaveMode = function(keepControlled)
	local s = S
	local m = s.mode
	if m == "Swing" then
		slotStop(s.slots.Swing)
		s.swing = nil
	elseif m == "Zip" then
		slotStop(s.slots.Zip)
		s.zip = nil
	elseif m == "Wall" then
		s.wall = nil
	end
	s.mode = "Normal"
	if not keepControlled then setControlled(false) end
end

setAir = function(cap)
	local s = S
	s.airborne = true
	s.airSince = os.clock()
	s.airControl = true
	s.airCap = cap or 40
	s.airJump = true
end

startFlip = function(dir)
	local s = S
	if not s or s.flip or s.mode ~= "Normal" then return end
	s.flip = { t = 0, dur = CFG.FlipTime, dir = dir }
	s.hum.AutoRotate = false
end

----------------------------------------------------------------------
-- WEB SWING / HANG
----------------------------------------------------------------------
local function beginSwing(hit)
	local s = S
	local hrp = s.hrp
	if s.mode ~= "Normal" then leaveMode(true) end
	local grounded = s.hum.FloorMaterial ~= Enum.Material.Air
	s.mode = "Swing"
	setControlled(true)
	s.antiG.Enabled = false
	s.antiG.Force = Vector3.zero
	if grounded then
		local v = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = V3(v.X, math.max(v.Y, CFG.GroundHop), v.Z)
	end
	local dist = (hit.pos - hrp.Position).Magnitude
	local len = math.clamp(dist * CFG.RopeSlack, CFG.MinRope, CFG.WebRange)
	s.swing = {
		len = len, maxLen = len * 1.1, minLen = math.max(CFG.MinRope, len * CFG.ReelMinFraction),
		armed = false, hanging = false,
	}
	slotStart(s.slots.Swing, hit.pos, hit.part, math.clamp(dist / CFG.WebTravelSpeed, 0.04, 0.25))
end

local function swingOrient(v, n, sp, hanging)
	local up0 = -n
	local look = v - up0 * v:Dot(up0)
	if look.Magnitude < 3 then
		local f = camFlatBasis()
		look = f - up0 * f:Dot(up0)
	end
	look = safeUnit(look, V3(0, 0, -1))
	local lean = hanging and 0 or math.clamp(sp / 90, 0, 1) * CFG.SwingLean
	local up = (up0 * math.cos(lean) + look * math.sin(lean))
	return orientation(up, look)
end

local function stepSwing(dt)
	local s = S
	local sw = s.swing
	local hrp = s.hrp
	local slot = s.slots.Swing
	local pos = hrp.Position
	local v = hrp.AssemblyLinearVelocity

	if not sw.armed and slot.arrived then sw.armed = true end

	local rel = pos - slot.pos
	local dist = rel.Magnitude
	if dist < 0.5 then rel = V3(0, -1, 0); dist = 0.5 end
	local n = rel / dist

	if sw.armed then
		local inp = getMoveInput()
		local fwdC, rightC = camFlatBasis()
		local wish = fwdC * inp.Y + rightC * inp.X
		local hasInput = wish.Magnitude > 0.05
		if hasInput then
			local tangent = wish - n * wish:Dot(n)
			v = v + tangent * CFG.SwingAccel * dt
		elseif sw.hanging then
			v = v * math.max(0, 1 - CFG.HangDamping * dt)
		end
		v = v * math.max(0, 1 - CFG.SwingDrag * dt)

		-- automatic rope length: reel in / let out
		if inp.Y > 0.3 then
			sw.len = math.max(sw.minLen, sw.len - CFG.ReelSpeed * dt)
		elseif inp.Y < -0.3 then
			sw.len = math.min(sw.maxLen, sw.len + CFG.ReelSpeed * dt)
		end

		-- inextensible rope
		if dist > sw.len then
			local radial = v:Dot(n)
			if radial > 0 then v = v - n * radial end
			v = v - n * math.min((dist - sw.len) * 10, 45)
		end

		local sp = v.Magnitude
		if sp > CFG.SwingMaxSpeed then
			v = v.Unit * CFG.SwingMaxSpeed
			sp = CFG.SwingMaxSpeed
		end

		local below = (slot.pos.Y - pos.Y) > dist * 0.7
		if sw.hanging then
			sw.hanging = below and sp < CFG.HangSpeed * 1.8
		else
			sw.hanging = below and sp < CFG.HangSpeed
		end

		hrp.AssemblyLinearVelocity = v
		if dist > sw.len * 2.5 + 50 then
			releaseWeb(false)
			return
		end
	end

	hrp.AssemblyAngularVelocity = Vector3.zero
	s.align.CFrame = swingOrient(v, n, v.Magnitude, sw.hanging)
end

----------------------------------------------------------------------
-- WEB ZIP
----------------------------------------------------------------------
local function beginZip(hit)
	local s = S
	local hrp = s.hrp
	local target = hit.pos + hit.normal * s.standOff
	local to = target - hrp.Position
	if to.Magnitude < 3 then return end
	if s.mode ~= "Normal" then leaveMode(true) end
	local v = hrp.AssemblyLinearVelocity
	s.mode = "Zip"
	setControlled(true)
	s.antiG.Enabled = true
	s.zip = {
		target = target, normal = hit.normal,
		speed = math.max(25, v:Dot(to.Unit)),
		lastDist = to.Magnitude, checkT = 0, t0 = os.clock(),
		maxT = to.Magnitude / 30 + 1.5,
	}
	slotStart(s.slots.Zip, hit.pos, hit.part, math.clamp(to.Magnitude / CFG.WebTravelSpeed, 0.04, 0.25))
end

local function finishZip()
	local s = S
	local z = s.zip
	local hrp = s.hrp
	local n = z.normal
	local v = hrp.AssemblyLinearVelocity
	local part = s.slots.Zip.hitPart
	if math.abs(n.Y) < 0.35 then
		leaveMode(true)
		enterWall(n, part, v, true)
		return
	end
	leaveMode(false)
	local keep = v * 0.7
	if n.Y > 0.5 then keep = keep + V3(0, 24, 0) end
	hrp.AssemblyLinearVelocity = keep
	s.launchVel = keep
	s.launchFrames = 2
	setAir(math.max(40, V3(keep.X, 0, keep.Z).Magnitude))
end

local function stepZip(dt)
	local s = S
	local z = s.zip
	local hrp = s.hrp
	local slot = s.slots.Zip
	local pos = hrp.Position
	z.target = slot.pos + z.normal * s.standOff
	local to = z.target - pos
	local dist = to.Magnitude
	local dir = (dist > 1e-3) and (to / dist) or V3(0, 1, 0)

	if slot.arrived then
		if dist <= CFG.ZipArriveDistance then
			finishZip()
			return
		end
		z.speed = math.min(CFG.ZipMaxSpeed, z.speed + CFG.ZipAccel * dt)
		local sp = math.min(z.speed, math.max(28, dist * 7))
		local cur = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = cur:Lerp(dir * sp, expAlpha(12, dt))

		z.checkT = z.checkT + dt
		if z.checkT >= 0.5 then
			if z.lastDist - dist < 4 then
				releaseWeb(false)
				return
			end
			z.lastDist = dist
			z.checkT = 0
		end
		if os.clock() - z.t0 > z.maxT then
			releaseWeb(false)
			return
		end
	end

	hrp.AssemblyAngularVelocity = Vector3.zero
	local up = dir * 1.0 + Vector3.yAxis * 0.25
	local look
	if math.abs(dir.Y) > 0.85 then
		look = camFlatBasis()
	else
		look = -Vector3.yAxis
	end
	s.align.CFrame = orientation(up, look)
end

----------------------------------------------------------------------
-- WALL CRAWL / WALL RUN
----------------------------------------------------------------------
enterWall = function(normal, part, vel, boost)
	local s = S
	if s.mode ~= "Normal" then leaveMode(true) end
	s.mode = "Wall"
	setControlled(true)
	s.antiG.Enabled = true
	local tv = vel - normal * vel:Dot(normal)
	if math.abs(normal.Y) < 0.7 then
		local upW = Vector3.yAxis - normal * normal.Y
		if upW.Magnitude > 1e-3 then
			tv = tv + upW.Unit * math.max(0, -vel:Dot(normal)) * 0.8
		end
	end
	if tv.Magnitude > CFG.WallRunSpeed then tv = tv.Unit * CFG.WallRunSpeed end
	local look
	if tv.Magnitude > 1 then
		look = tv.Unit
	else
		local f = camFlatBasis()
		look = safeUnit(f - normal * f:Dot(normal), Vector3.yAxis)
	end
	s.wall = {
		n = normal, vel = tv, noHit = 0,
		runLeft = boost and CFG.WallRunTime or 0,
		lastLook = look, lastDir = look,
		wrap = nil, wrapT = 0, part = part,
	}
	s.airControl = false
	playSound("hit", 0.9)
end

exitWall = function(vel, flipDir)
	local s = S
	local w = s.wall
	local n = w and w.n or Vector3.yAxis
	local v = vel or (s.hrp.AssemblyLinearVelocity * 0.4 + n * 6)
	leaveMode(false)
	s.hrp.AssemblyLinearVelocity = v
	s.launchVel = v
	s.launchFrames = 2
	setAir(math.max(40, V3(v.X, 0, v.Z).Magnitude))
	s.wallCooldown = os.clock() + 0.45
	if flipDir then startFlip(flipDir) end
end

local function wallJump()
	local s = S
	local w = s.wall
	if not w then return end
	local n = w.n
	local inp = getMoveInput()
	local fwdC, rightC = camFlatBasis()
	local wish = fwdC * inp.Y + rightC * inp.X
	local vel = n * CFG.WallJumpOut + V3(0, CFG.WallJumpUp, 0)
	if wish.Magnitude > 0.1 then
		local w2 = wish - n * math.min(0, wish:Dot(n))
		vel = vel + w2 * 12
	end
	exitWall(vel, 1)
	playSound("jump", 1.1)
end

local function stepWall(dt)
	local s = S
	local w = s.wall
	local hrp = s.hrp
	local rp = s.rayParams
	local pos = hrp.Position
	local off = s.standOff
	local n = w.n

	local inp = getMoveInput()
	local fwdC, rightC = camFlatBasis()
	local wish = fwdC * inp.Y + rightC * inp.X
	local dir = surfaceDirection(n, wish)
	local dmag = math.min(dir.Magnitude, 1)

	-- speed: run boost fades smoothly into crawl speed
	local speed = CFG.CrawlSpeed
	if w.runLeft > 0 then
		w.runLeft = w.runLeft - dt
		speed = CFG.CrawlSpeed + (CFG.WallRunSpeed - CFG.CrawlSpeed)
			* math.clamp(w.runLeft / CFG.WallRunFade, 0, 1)
	end
	local desired = Vector3.zero
	if dmag > 0.05 then desired = dir.Unit * speed * dmag end
	w.vel = w.vel:Lerp(desired, expAlpha(8, dt))
	w.vel = w.vel - n * w.vel:Dot(n)

	local vel = w.vel
	local moving = w.vel.Magnitude > 1

	if w.wrap then
		-- going around a convex edge
		w.wrapT = w.wrapT - dt
		local toT = w.wrap - pos
		if toT.Magnitude < 1.2 or w.wrapT <= 0 then
			w.wrap = nil
		else
			vel = toT.Unit * math.max(16, w.vel.Magnitude)
		end
	end

	if not w.wrap then
		-- concave corner: something ahead of us
		if moving then
			local d = w.vel.Unit
			local r = Workspace:Raycast(pos, d * (off + 1.3), rp)
			if r and r.Normal:Dot(n) < 0.85 then
				n = r.Normal
				w.n = n
				w.noHit = 0
				w.part = r.Instance
			end
		end
		-- stay stuck to the surface
		local hit = Workspace:Raycast(pos, -n * (off + 2.5), rp)
		if hit then
			w.noHit = 0
			w.part = hit.Instance
			local blended = n:Lerp(hit.Normal, expAlpha(14, dt))
			n = safeUnit(blended, hit.Normal)
			w.n = n
			local err = off - hit.Distance
			vel = vel + n * math.clamp(err * 14, -35, 35)
		else
			w.noHit = w.noHit + dt
			local d = moving and w.vel.Unit or w.lastDir
			if d then
				local origin = pos + d * (off + 0.5) - n * (off + 0.4)
				local r2 = Workspace:Raycast(origin, -d * (off + 3), rp)
				if r2 and r2.Normal:Dot(n) < 0.95 then
					w.wrap = r2.Position + r2.Normal * off
					w.wrapT = 0.6
					w.n = r2.Normal
					w.noHit = 0
				end
			end
			if w.noHit > CFG.WallLossTime then
				exitWall(nil, nil)
				return
			end
		end
	end

	-- reaching the floor ends the crawl and restores normal gravity
	if w.n.Y > 0.9 then
		exitWall(nil, nil)
		return
	end

	if moving then
		w.lastLook = w.vel.Unit
		w.lastDir = w.vel.Unit
	end
	hrp.AssemblyLinearVelocity = vel
	hrp.AssemblyAngularVelocity = Vector3.zero
	s.align.CFrame = orientation(w.n, w.lastLook)
end

local function checkAutoWall(v, grounded)
	local s = S
	if not CFG.AutoWallRun or os.clock() < s.wallCooldown then return end
	local hv = V3(v.X, 0, v.Z)
	if hv.Magnitude < CFG.WallRunMinSpeed then return end
	local inp = getMoveInput()
	if inp.Magnitude < 0.1 then return end
	local pos = s.hrp.Position
	local d = hv.Unit
	local dirs = { d }
	if not grounded then
		local rgt = d:Cross(Vector3.yAxis)
		dirs[2] = rgt
		dirs[3] = -rgt
	end
	for _, dir in ipairs(dirs) do
		local r = Workspace:Raycast(pos, dir * CFG.WallCheckDistance, s.rayParams)
		if r and math.abs(r.Normal.Y) < 0.3 then
			enterWall(r.Normal, r.Instance, v, true)
			return
		end
	end
end

local function toggleCrawl()
	local s = S
	if not s or s.dead then return end
	if s.mode == "Wall" then
		exitWall(nil, nil)
		return
	end
	local hrp = s.hrp
	local pos = hrp.Position
	local fwdC = camFlatBasis()
	local look = flat(hrp.CFrame.LookVector) or fwdC
	local lookRight = V3(-look.Z, 0, look.X)
	local dirs = {
		fwdC, look, lookRight, -lookRight, -look, Vector3.yAxis,
		(look + Vector3.yAxis).Unit, (fwdC + Vector3.yAxis).Unit,
	}
	local best = nil
	for _, d in ipairs(dirs) do
		local r = Workspace:Raycast(pos, d * CFG.WallGrabRange, s.rayParams)
		if r and r.Normal.Y < 0.9 and (not best or r.Distance < best.Distance) then
			best = r
		end
	end
	if not best then
		toast("NO SURFACE TO CRAWL")
		return
	end
	enterWall(best.Normal, best.Instance, hrp.AssemblyLinearVelocity * 0.3, false)
end

----------------------------------------------------------------------
-- RELEASE / FLIPS / SUPER JUMP
----------------------------------------------------------------------
releaseWeb = function(user)
	local s = S
	if not s or s.dead then return end
	if s.mode == "Swing" or s.mode == "Zip" then
		local hrp = s.hrp
		local v = hrp.AssemblyLinearVelocity
		local hs = V3(v.X, 0, v.Z).Magnitude
		leaveMode(false)
		if user then v = v * 1.05 end
		hrp.AssemblyLinearVelocity = v
		s.launchVel = v
		s.launchFrames = 2
		setAir(math.max(50, hs))
		if user and hs > 25 and v.Y > 0 then startFlip(1) end
	elseif s.mode == "Wall" then
		exitWall(nil, nil)
	end
end

local function airFlip()
	local s = S
	if not s.airJump or s.mode ~= "Normal" or not s.airborne then return end
	s.airJump = false
	local hrp = s.hrp
	local inp = getMoveInput()
	local fwdC, rightC = camFlatBasis()
	local wish = fwdC * inp.Y + rightC * inp.X
	local dir = (inp.Y < -0.3) and -1 or 1
	local v = hrp.AssemblyLinearVelocity
	local push = (wish.Magnitude > 0.1) and (wish.Unit * 20) or Vector3.zero
	local nv = V3(v.X + push.X, math.max(v.Y, 0) + 42, v.Z + push.Z)
	hrp.AssemblyLinearVelocity = nv
	s.launchVel = nv
	s.launchFrames = 2
	s.airControl = true
	s.airCap = math.max(s.airCap, 40)
	startFlip(dir)
	playSound("jump", 1.2)
end

local function launch(vel, flipDir)
	local s = S
	s.hum:ChangeState(Enum.HumanoidStateType.Freefall)
	s.hrp.AssemblyLinearVelocity = vel
	s.launchVel = vel
	s.launchFrames = 3
	setAir(math.max(40, V3(vel.X, 0, vel.Z).Magnitude))
	if flipDir then startFlip(flipDir) end
	playSound("jump", 0.9)
end

local function beginCharge()
	local s = S
	if not s or s.dead then return end
	if s.mode == "Swing" or s.mode == "Zip" then
		releaseWeb(true)
		return
	elseif s.mode == "Wall" then
		wallJump()
		return
	end
	if s.hum.FloorMaterial == Enum.Material.Air then
		airFlip()
		return
	end
	s.charging = true
	s.charge = 0
	s.hum.WalkSpeed = 5
end

local function launchCharged()
	local s = S
	if not s or not s.charging then return end
	local hrp = s.hrp
	local c = s.charge
	s.charging = false
	s.charge = 0
	s.hum.WalkSpeed = s.baseWalkSpeed

	local inp = getMoveInput()
	local fwdC, rightC = camFlatBasis()
	local wish = fwdC * inp.Y + rightC * inp.X
	if c < 0.12 then
		-- quick tap = acrobatic hop: forward flip / backflip depending on stick
		local flipDir = nil
		local push = Vector3.zero
		if inp.Y > 0.3 then
			flipDir = 1
			push = wish.Unit * 24
		elseif inp.Y < -0.3 then
			flipDir = -1
			push = wish.Unit * 18
		end
		launch(V3(push.X, CFG.HopUp, push.Z), flipDir)
		return
	end
	local dir = (wish.Magnitude > 0.1) and wish.Unit or (flat(hrp.CFrame.LookVector) or fwdC)
	local up = CFG.JumpMinUp + (CFG.JumpMaxUp - CFG.JumpMinUp) * c
	local fwd = CFG.JumpMinFwd + (CFG.JumpMaxFwd - CFG.JumpMinFwd) * c
	launch(dir * fwd + V3(0, up, 0), (c > 0.55) and 1 or nil)
end

----------------------------------------------------------------------
-- FIRE WEB + ACTIONS
----------------------------------------------------------------------
local function fireWeb(kind)
	local s = S
	if not s or s.dead then return end
	local now = os.clock()
	if now < s.nextShot then return end
	local hit = findTarget(kind)
	if not hit then
		toast(kind == "Swing" and "NO ANCHOR POINT" or "NO ZIP TARGET")
		s.nextShot = now + 0.2
		return
	end
	s.nextShot = now + CFG.WebCooldown
	if s.charging then
		s.charging = false
		s.charge = 0
		s.hum.WalkSpeed = s.baseWalkSpeed
	end
	if kind == "Swing" then beginSwing(hit) else beginZip(hit) end
end

act.web = function() fireWeb(webMode) end
act.swing = function() webMode = "Swing"; fireWeb("Swing") end
act.zip = function() webMode = "Zip"; fireWeb("Zip") end
act.release = function() releaseWeb(true) end
act.crawl = function() toggleCrawl() end
act.toggleMode = function() webMode = (webMode == "Swing") and "Zip" or "Swing" end
act.jumpDown = function() beginCharge() end
act.jumpUp = function() launchCharged() end
act.jumpRequest = function()
	local s = S
	if not s or s.dead then return end
	if s.mode == "Swing" or s.mode == "Zip" then
		releaseWeb(true)
	elseif s.mode == "Wall" then
		wallJump()
	elseif s.mode == "Normal" and s.airborne then
		airFlip()
	end
end

----------------------------------------------------------------------
-- STEP: NORMAL (ground / air)
----------------------------------------------------------------------
local function stepNormal(dt)
	local s = S
	local hrp, hum = s.hrp, s.hum
	local v = hrp.AssemblyLinearVelocity

	if s.launchFrames > 0 then
		s.launchFrames = s.launchFrames - 1
		hrp.AssemblyLinearVelocity = s.launchVel
		v = s.launchVel
	end

	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	local now = os.clock()
	if grounded then
		if s.airborne and now - s.airSince > 0.15 then
			s.airborne = false
			s.airControl = false
			s.airJump = true
			local fall = -math.min(s.lastVy, 0)
			if fall > 25 then
				s.landT = CFG.LandTime
				s.landPower = math.clamp(fall / 90, 0.3, 1)
				playSound("land", 1)
			end
		end
	else
		if not s.airborne then
			s.airborne = true
			s.airSince = now
			s.airJump = true
		end
		s.lastVy = v.Y
	end

	if s.charging then
		if not grounded then
			s.charging = false
			s.charge = 0
			hum.WalkSpeed = s.baseWalkSpeed
		else
			s.charge = math.min(1, s.charge + dt / CFG.ChargeTime)
		end
	end

	-- directional control while airborne (super jump, after web release, etc.)
	if not grounded and s.airControl then
		local inp = getMoveInput()
		if inp.Magnitude > 0.05 then
			local fwdC, rightC = camFlatBasis()
			local wish = fwdC * inp.Y + rightC * inp.X
			local hv = V3(v.X, 0, v.Z)
			local nv = hv + wish * CFG.AirAccel * dt
			local cap = math.max(s.airCap, hv.Magnitude)
			if nv.Magnitude > cap then nv = nv.Unit * cap end
			hrp.AssemblyLinearVelocity = V3(nv.X, v.Y, nv.Z)
			v = hrp.AssemblyLinearVelocity
		end
	end

	if not s.charging then checkAutoWall(v, grounded) end
end

----------------------------------------------------------------------
-- HEARTBEAT (physics side)
----------------------------------------------------------------------
RunService.Heartbeat:Connect(function(dt)
	local s = S
	if not s or s.dead then return end
	if not s.hrp.Parent or s.hum.Health <= 0 then return end
	dt = math.min(dt, 0.05)

	local ok, err = pcall(function()
		local swingOk = slotUpdate(s.slots.Swing, dt)
		local zipOk = slotUpdate(s.slots.Zip, dt)
		if not swingOk then
			if s.mode == "Swing" then releaseWeb(false) else slotStop(s.slots.Swing) end
		end
		if not zipOk then
			if s.mode == "Zip" then releaseWeb(false) else slotStop(s.slots.Zip) end
		end

		local m = s.mode
		if m == "Swing" then stepSwing(dt)
		elseif m == "Zip" then stepZip(dt)
		elseif m == "Wall" then stepWall(dt)
		else stepNormal(dt) end

		if S and s.antiG.Enabled then
			s.antiG.Force = V3(0, s.hrp.AssemblyMass * Workspace.Gravity, 0)
		end
	end)
	if not ok then
		warn("[SpiderMovement] " .. tostring(err))
		pcall(function()
			-- never leave the character locked
			slotStop(s.slots.Swing)
			slotStop(s.slots.Zip)
			s.swing, s.zip, s.wall = nil, nil, nil
			s.mode = "Normal"
			s.controlled = true
			setControlled(false)
			s.charging = false
			s.hum.WalkSpeed = s.baseWalkSpeed
		end)
	end
end)

----------------------------------------------------------------------
-- HUD / MOBILE GUI
----------------------------------------------------------------------
local function addCorner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local function addStroke(parent, color, thickness)
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = thickness
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = parent
end

local function bindButton(btn, onDown, onUp)
	local active = nil
	local scale = btn:FindFirstChildOfClass("UIScale")
	btn.InputBegan:Connect(function(input)
		if active then return end
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
			active = input
			if scale then scale.Scale = 0.9 end
			if onDown then onDown() end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if active and input == active then
			active = nil
			if scale then scale.Scale = 1 end
			if onUp then onUp() end
		end
	end)
end

local function buildGui()
	local sg = Instance.new("ScreenGui")
	sg.Name = "SpiderHUD"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 10
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.Parent = playerGui
	hud.gui = sg

	-- active ability indicators (small, top centre)
	local bar = Instance.new("Frame")
	bar.Name = "Indicators"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 6)
	bar.Size = UDim2.fromOffset(10, 22)
	bar.AutomaticSize = Enum.AutomaticSize.X
	bar.BackgroundTransparency = 1
	bar.Parent = sg
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 4)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = bar

	hud.pills = {}
	local names = { "MODE", "SWING", "HANG", "ZIP", "RUN", "CRAWL", "CHARGE" }
	for i, name in ipairs(names) do
		local p = Instance.new("TextLabel")
		p.Name = name
		p.LayoutOrder = i
		p.Size = UDim2.fromOffset(name == "MODE" and 92 or 52, 22)
		p.BackgroundColor3 = NAVY
		p.BackgroundTransparency = 0.35
		p.Font = Enum.Font.GothamBold
		p.TextSize = 11
		p.TextColor3 = (name == "MODE") and WHITE or RED
		p.Text = name
		p.Visible = (name == "MODE")
		p.Parent = bar
		addCorner(p, UDim.new(0, 6))
		addStroke(p, (name == "MODE") and BLUE or RED, 1.5)
		hud.pills[name] = p
	end

	-- toast message
	local t = Instance.new("TextLabel")
	t.Name = "Toast"
	t.AnchorPoint = Vector2.new(0.5, 0)
	t.Position = UDim2.new(0.5, 0, 0, 36)
	t.Size = UDim2.fromOffset(190, 22)
	t.BackgroundColor3 = NAVY
	t.BackgroundTransparency = 0.3
	t.Font = Enum.Font.GothamBold
	t.TextSize = 12
	t.TextColor3 = WHITE
	t.Text = ""
	t.Visible = false
	t.Parent = sg
	addCorner(t, UDim.new(0, 6))
	addStroke(t, RED, 1.5)
	hud.toast = t
	hud.toastUntil = 0

	-- charge bar (only visible while charging)
	local cb = Instance.new("Frame")
	cb.Name = "ChargeBar"
	cb.AnchorPoint = Vector2.new(0.5, 1)
	cb.Position = UDim2.new(0.5, 0, 1, -70)
	cb.Size = UDim2.fromOffset(180, 8)
	cb.BackgroundColor3 = NAVY
	cb.BackgroundTransparency = 0.3
	cb.Visible = false
	cb.Parent = sg
	addCorner(cb, UDim.new(1, 0))
	addStroke(cb, RED, 1.5)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = RED
	fill.BorderSizePixel = 0
	fill.Parent = cb
	addCorner(fill, UDim.new(1, 0))
	hud.chargeBar = cb
	hud.chargeFill = fill

	-- button panel (bottom right, above Roblox's own jump button; joystick side is free)
	local panel = Instance.new("Frame")
	panel.Name = "ButtonPanel"
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, 0, 1, 0)
	panel.Size = UDim2.fromOffset(260, 300)
	panel.BackgroundTransparency = 1
	panel.Active = false
	panel.Parent = sg
	hud.panel = panel

	local BTN = 66
	local function makeButton(label, xFromRight, yFromBottom)
		local b = Instance.new("TextButton")
		b.Name = label
		b.AnchorPoint = Vector2.new(1, 1)
		b.Position = UDim2.new(1, -xFromRight, 1, -yFromBottom)
		b.Size = UDim2.fromOffset(BTN, BTN)
		b.BackgroundColor3 = NAVY
		b.BackgroundTransparency = 0.25
		b.AutoButtonColor = false
		b.Text = label
		b.Font = Enum.Font.GothamBlack
		b.TextSize = 12
		b.TextColor3 = WHITE
		b.Parent = panel
		addCorner(b, UDim.new(1, 0))
		addStroke(b, RED, 2)
		local sc = Instance.new("UIScale")
		sc.Parent = b
		return b
	end

	hud.btn = {}
	hud.btn.WEB = makeButton("WEB", 14, 200)
	hud.btn.SWING = makeButton("SWING", 90, 200)
	hud.btn.ZIP = makeButton("ZIP", 166, 200)
	hud.btn.RELEASE = makeButton("RELEASE", 14, 276)
	hud.btn.CRAWL = makeButton("CRAWL", 90, 276)
	hud.btn.JUMP = makeButton("JUMP", 166, 276)

	bindButton(hud.btn.WEB, function() act.web() end)
	bindButton(hud.btn.SWING, function() act.swing() end)
	bindButton(hud.btn.ZIP, function() act.zip() end)
	bindButton(hud.btn.RELEASE, function() act.release() end)
	bindButton(hud.btn.CRAWL, function() act.crawl() end)
	bindButton(hud.btn.JUMP, function() act.jumpDown() end, function() act.jumpUp() end)

	-- keyboard hint (PC only)
	local hint = Instance.new("TextLabel")
	hint.Name = "KeyHint"
	hint.AnchorPoint = Vector2.new(0, 1)
	hint.Position = UDim2.new(0, 8, 1, -8)
	hint.Size = UDim2.fromOffset(420, 18)
	hint.BackgroundTransparency = 1
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 11
	hint.TextColor3 = DIM
	hint.Text = "E swing (hold) | F zip | G web | Q release | C crawl | V charge jump | R mode"
	hint.Parent = sg
	hud.hint = hint

	local function refresh()
		local last = UserInputService:GetLastInputType()
		local touch = (last == Enum.UserInputType.Touch)
			or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
		panel.Visible = touch
		hint.Visible = not touch
	end
	refresh()
	UserInputService.LastInputTypeChanged:Connect(refresh)
end

local function setLit(btn, lit, color)
	if btn:GetAttribute("lit") == lit then return end
	btn:SetAttribute("lit", lit)
	btn.BackgroundColor3 = lit and (color or RED) or NAVY
	btn.BackgroundTransparency = lit and 0.1 or 0.25
end

local function setPill(name, on)
	local p = hud.pills and hud.pills[name]
	if p and p.Visible ~= on then p.Visible = on end
end

local function updateHud()
	if not hud.gui then return end
	local s = S
	local mode = s and s.mode or "Normal"
	local w = s and s.wall
	local sw = s and s.swing
	local hanging = (mode == "Swing" and sw ~= nil and sw.hanging) or false
	local charging = (s ~= nil and s.charging) or false

	local txt = "WEB: " .. string.upper(webMode)
	if hud.pills.MODE.Text ~= txt then hud.pills.MODE.Text = txt end
	setPill("SWING", mode == "Swing" and not hanging)
	setPill("HANG", hanging)
	setPill("ZIP", mode == "Zip")
	setPill("RUN", mode == "Wall" and w ~= nil and w.runLeft > 0)
	setPill("CRAWL", mode == "Wall" and w ~= nil and w.runLeft <= 0)
	setPill("CHARGE", charging)

	hud.chargeBar.Visible = charging
	if charging then hud.chargeFill.Size = UDim2.new(s.charge, 0, 1, 0) end

	setLit(hud.btn.SWING, webMode == "Swing", BLUE)
	setLit(hud.btn.ZIP, webMode == "Zip", BLUE)
	setLit(hud.btn.CRAWL, mode == "Wall", RED)
	setLit(hud.btn.JUMP, charging, RED)
	setLit(hud.btn.WEB, mode == "Swing" or mode == "Zip", RED)

	if hud.toast.Visible and os.clock() > (hud.toastUntil or 0) then
		hud.toast.Visible = false
	end
end

buildGui()

----------------------------------------------------------------------
-- RENDER (visual side: poses, flips, FOV, trail)
----------------------------------------------------------------------
local function applyJoint(j, euler)
	if (euler - j.last).Magnitude < 0.0005 then return end
	j.last = euler
	if euler.Magnitude < 0.001 then
		j.motor.C0 = j.c0
	else
		j.motor.C0 = CFrame.new(j.pos) * CFrame.Angles(euler.X, euler.Y, euler.Z) * j.rot0
	end
end

local function choosePose(s)
	if s.landT > 0 and s.mode == "Normal" then return "Land", s.landPower end
	if s.charging then return "Crouch", 0.35 + 0.65 * s.charge end
	if s.mode == "Wall" then return "Crawl", 1 end
	if s.mode == "Zip" then return "Zip", 1 end
	if s.mode == "Swing" then
		return (s.swing and s.swing.hanging) and "Hang" or "Swing", 1
	end
	if s.airborne then
		if s.flip then return "Tuck", 1 end
		if s.hrp.AssemblyLinearVelocity.Magnitude > 38 then return "Fly", 1 end
	end
	return nil, 0
end

RunService.RenderStepped:Connect(function(dt)
	updateHud()
	local s = S
	if not s or s.dead or not s.hrp.Parent or s.hum.Health <= 0 then return end
	dt = math.min(dt, 0.05)

	pcall(function()
		local hrp = s.hrp
		local hrpRot = hrp.CFrame.Rotation

		-- visual body orientation (flips / un-rotating after web release)
		if s.controlled then
			s.visualRot = hrpRot
		elseif s.flip then
			local f = s.flip
			f.t = f.t + dt
			local a = math.clamp(f.t / f.dur, 0, 1)
			local e = a * a * (3 - 2 * a)
			local ang = f.dir * 2 * math.pi * e
			s.visualRot = hrpRot * CFrame.Angles(-ang, 0, 0)
			if f.t >= f.dur then
				s.flip = nil
				if not s.controlled then s.hum.AutoRotate = true end
			end
		else
			s.visualRot = s.visualRot:Lerp(hrpRot, expAlpha(10, dt))
		end

		local root = s.joints.Root
		if root then
			local R = hrpRot:Inverse() * s.visualRot
			local identity = R.RightVector.X > 0.99995 and R.UpVector.Y > 0.99995
			if identity then
				if not root.idle then
					root.motor.C0 = root.c0
					root.idle = true
				end
			else
				root.idle = false
				root.motor.C0 = CFrame.new(root.pos) * R * root.rot0
			end
		end

		-- limb poses
		if s.landT > 0 then s.landT = math.max(0, s.landT - dt) end
		local name, scale = choosePose(s)
		local pose = name and POSES[name] or nil
		local a = expAlpha(14, dt)
		local sinv = 0
		if name == "Crawl" then
			local sp = hrp.AssemblyLinearVelocity.Magnitude
			s.crawlPhase = s.crawlPhase + dt * math.clamp(sp, 0, 40) * 0.55
			sinv = math.sin(s.crawlPhase) * math.clamp(sp / 10, 0, 1)
		end
		for role, j in pairs(s.joints) do
			if role ~= "Root" then
				local tgt = Vector3.zero
				if pose then
					local t = pose[role]
					if t then tgt = t * scale end
					if sinv ~= 0 then
						local swing = CRAWL_SWING[role]
						if swing then tgt = tgt + swing * sinv end
					end
				end
				j.cur = j.cur:Lerp(tgt, a)
				applyJoint(j, j.cur)
			end
		end

		-- speed effects
		local speed = hrp.AssemblyLinearVelocity.Magnitude
		local cam = Workspace.CurrentCamera
		if cam then
			local target = s.baseFov + math.clamp((speed - 35) / 100, 0, 1) * CFG.FovBoost
			cam.FieldOfView = cam.FieldOfView + (target - cam.FieldOfView) * expAlpha(4, dt)
		end
		s.trail.Enabled = speed > 48
	end)
end)

----------------------------------------------------------------------
-- CHARACTER SESSION
----------------------------------------------------------------------
cleanupSession = function()
	local s = S
	if not s then return end
	S = nil
	s.dead = true
	for _, c in ipairs(s.conns) do
		pcall(function() c:Disconnect() end)
	end
	pcall(function()
		if s.hum and s.hum.Parent then
			s.hum.PlatformStand = false
			s.hum.AutoRotate = true
			s.hum.WalkSpeed = s.baseWalkSpeed
		end
		for _, j in pairs(s.joints) do
			if j.motor and j.motor.Parent then j.motor.C0 = j.c0 end
		end
		local cam = Workspace.CurrentCamera
		if cam then cam.FieldOfView = s.baseFov end
	end)
	kill(s.webFolder)
	kill(s.align)
	kill(s.antiG)
	kill(s.trail)
	kill(s.trailA0)
	kill(s.trailA1)
	kill(s.handAtt)
	kill(s.alignAtt)
	for _, snd in pairs(s.sounds) do kill(snd) end
end

local function collectJoints(char)
	local joints = {}
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("Motor6D") then
			local name = (d.Name:gsub(" ", ""))
			if name == "RootJoint" then name = "Root" end
			if ROLES[name] and not joints[name] then
				local c0 = d.C0
				joints[name] = {
					motor = d, c0 = c0, pos = c0.Position, rot0 = c0 - c0.Position,
					cur = Vector3.zero, last = Vector3.zero, idle = false,
				}
			end
		end
	end
	return joints
end

local function setupCharacter(char)
	cleanupSession()
	local hum = char:WaitForChild("Humanoid", 10)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	if not hum or not hrp then return end
	local r15 = hum.RigType == Enum.HumanoidRigType.R15
	local names = r15
		and { "LowerTorso", "UpperTorso", "Head", "RightUpperArm", "LeftUpperArm", "RightLowerArm",
			"LeftLowerArm", "RightHand", "RightUpperLeg", "LeftUpperLeg", "RightLowerLeg",
			"LeftLowerLeg", "LeftFoot", "RightFoot" }
		or { "Torso", "Head", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }
	for _, n in ipairs(names) do char:WaitForChild(n, 8) end
	local hand = char:FindFirstChild(r15 and "RightHand" or "Right Arm")
	if not hand or player.Character ~= char then return end

	local s = {
		char = char, hum = hum, hrp = hrp, dead = false, conns = {}, sounds = {},
		mode = "Normal", controlled = false,
		baseWalkSpeed = hum.WalkSpeed,
		baseFov = (Workspace.CurrentCamera and Workspace.CurrentCamera.FieldOfView) or 70,
		standOff = (r15 and (hum.HipHeight + hrp.Size.Y / 2) or (hrp.Size.Y / 2 + 2)) + 0.15,
		nextShot = 0, wallCooldown = 0,
		launchFrames = 0, launchVel = Vector3.zero,
		airborne = false, airSince = 0, airControl = false, airCap = 40, airJump = true, lastVy = 0,
		charging = false, charge = 0, flip = nil,
		landT = 0, landPower = 0.5, crawlPhase = 0,
		visualRot = hrp.CFrame.Rotation,
	}
	s.joints = collectJoints(char)

	s.webFolder = Instance.new("Folder")
	s.webFolder.Name = "SpiderWebs_" .. player.UserId
	s.webFolder.Parent = Workspace

	s.rayParams = RaycastParams.new()
	s.rayParams.FilterType = Enum.RaycastFilterType.Exclude
	s.rayParams.FilterDescendantsInstances = { char, s.webFolder }
	s.rayParams.IgnoreWater = true
	s.rayParams.RespectCanCollide = true

	-- web-shooter hand attachment + muzzle burst
	s.handAtt = Instance.new("Attachment")
	s.handAtt.Name = "WebHand"
	s.handAtt.Position = r15 and V3(0, -0.3, 0) or V3(0, -0.9, 0)
	s.handAtt.Parent = hand
	s.muzzle = makeEmitter(s.handAtt, 0.5, 6, 14)

	-- physics helpers (only enabled while a mode needs them)
	s.alignAtt = Instance.new("Attachment")
	s.alignAtt.Name = "SpiderAlignAttachment"
	s.alignAtt.Parent = hrp

	s.align = Instance.new("AlignOrientation")
	s.align.Name = "SpiderAlign"
	s.align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	s.align.Attachment0 = s.alignAtt
	s.align.RigidityEnabled = false
	s.align.MaxTorque = math.huge
	s.align.Responsiveness = 25
	s.align.CFrame = hrp.CFrame.Rotation
	s.align.Enabled = false
	s.align.Parent = hrp

	s.antiG = Instance.new("VectorForce")
	s.antiG.Name = "SpiderAntiGravity"
	s.antiG.Attachment0 = s.alignAtt
	s.antiG.RelativeTo = Enum.ActuatorRelativeTo.World
	s.antiG.ApplyAtCenterOfMass = true
	s.antiG.Force = Vector3.zero
	s.antiG.Enabled = false
	s.antiG.Parent = hrp

	-- speed trail
	s.trailA0 = Instance.new("Attachment")
	s.trailA0.Position = V3(0, 1, 0.5)
	s.trailA0.Parent = hrp
	s.trailA1 = Instance.new("Attachment")
	s.trailA1.Position = V3(0, -1, 0.5)
	s.trailA1.Parent = hrp
	s.trail = Instance.new("Trail")
	s.trail.Attachment0 = s.trailA0
	s.trail.Attachment1 = s.trailA1
	s.trail.Lifetime = 0.25
	s.trail.Color = ColorSequence.new(WHITE)
	s.trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	s.trail.LightEmission = 1
	s.trail.Enabled = false
	s.trail.Parent = hrp

	-- sounds
	for name, id in pairs(SOUND_IDS) do
		local snd = Instance.new("Sound")
		snd.Name = "Spider_" .. name
		snd.SoundId = id
		snd.Volume = 0.5
		snd.RollOffMaxDistance = 120
		snd.Parent = hrp
		s.sounds[name] = snd
	end

	s.slots = { Swing = makeSlot(s, "SwingWeb"), Zip = makeSlot(s, "ZipWeb") }

	table.insert(s.conns, hum.Died:Connect(function()
		if S == s then cleanupSession() end
	end))
	table.insert(s.conns, char.AncestryChanged:Connect(function()
		if not char:IsDescendantOf(game) and S == s then cleanupSession() end
	end))

	S = s
end

----------------------------------------------------------------------
-- INPUT
----------------------------------------------------------------------
UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.E then
		keySwingHeld = true
		act.swing()
	elseif k == Enum.KeyCode.F then act.zip()
	elseif k == Enum.KeyCode.G then act.web()
	elseif k == Enum.KeyCode.Q then act.release()
	elseif k == Enum.KeyCode.C then act.crawl()
	elseif k == Enum.KeyCode.R then act.toggleMode()
	elseif k == Enum.KeyCode.V then act.jumpDown()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.E then
		if keySwingHeld and S and S.mode == "Swing" then releaseWeb(true) end
		keySwingHeld = false
	elseif k == Enum.KeyCode.V then
		act.jumpUp()
	end
end)

UserInputService.JumpRequest:Connect(function()
	act.jumpRequest()
end)

----------------------------------------------------------------------
-- RESPAWN HANDLING
----------------------------------------------------------------------
player.CharacterAdded:Connect(function(char)
	task.spawn(setupCharacter, char)
end)
player.CharacterRemoving:Connect(function()
	cleanupSession()
end)
if player.Character then
	task.spawn(setupCharacter, player.Character)
end
