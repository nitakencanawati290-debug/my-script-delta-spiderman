--!strict
--[[
	SpiderManMovementSystem (Single-Script Complete Edition)
	Installation: StarterPlayer > StarterPlayerScripts (LocalScript)
	Supports: R6 & R15 Rigs | PC (Keyboard/Mouse) & Mobile (Touch GUI)
	Features:
	  1. Physics Web Swinging (Dual-hand alternation, momentum pumping, L/R carving, mid-air anchor switching)
	  2. Web Hanging (Vertical suspension, rope length climbing/lowering, upright & inverted poses, pendulum sway)
	  3. Wall & Ceiling Crawling (360-degree surface adhesion, convex/concave edge wrapping, procedural 4-limb gait)
	  4. Wall Running (Horizontal skyscraper sprints, wall-jump launches, seamless transition into wall crawling)
	  5. Web Zip (High-speed point-to-point pull with rooftop ledge vault preservation)
	  6. Acrobatics (360° front flips, backflips, airborne dive pose, 3-point superhero landing crouch)
	  7. Charged Super Jump (Crouch charge buildup, high/far directional launch, mid-air steering)
	  8. Switchable Web Shooter Modes (Web Swing Mode & Web Zip Mode) + White Web Beam/Particle/Sound FX
	  9. Responsive Non-Obstructive Mobile Touch GUI + Status HUD
]]

--------------------------------------------------------------------------------
-- SERVICES
--------------------------------------------------------------------------------
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundService = game:GetService("SoundService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Camera = Workspace.CurrentCamera

--------------------------------------------------------------------------------
-- CONFIGURATION
--------------------------------------------------------------------------------
local CONFIG = {
	-- Web Targeting
	MaxSwingRange = 250,
	MinSwingRange = 18,
	MaxZipRange = 220,
	MinZipRange = 12,
	TargetConeRays = 18,

	-- Web Swinging Physics
	SwingForwardForce = 2600,
	SwingTurnForce = 2100,
	SwingReelSpeed = 34,
	SwingReleaseBoostUp = 28,
	SwingReleaseBoostForward = 24,
	MaxAirSpeed = 165,

	-- Web Hanging Physics
	HangClimbSpeed = 24,
	HangSwayForce = 950,
	MinHangLength = 5,
	MaxHangLength = 130,

	-- Web Zip Physics
	ZipPullSpeed = 145,
	ZipArrivalDistance = 8,
	ZipVaultUpBoost = 38,
	ZipVaultForwardBoost = 42,

	-- Wall Crawling & Ceiling Crawling
	CrawlSpeed = 22,
	CrawlProbeDistance = 5.5,
	WallStandoff = 2.65,
	CrawlAlignResponsiveness = 38,

	-- Wall Running
	WallRunSpeed = 48,
	WallRunMinEntrySpeed = 14,
	WallRunUpwardLift = 11,
	WallRunGravityScale = 0.28,
	WallJumpOutForce = 54,
	WallJumpUpForce = 46,
	WallJumpForwardForce = 36,

	-- Super Jump
	SuperJumpMaxChargeTime = 1.15,
	SuperJumpMinUp = 58,
	SuperJumpMaxUp = 138,
	SuperJumpMinForward = 32,
	SuperJumpMaxForward = 115,
	AirControlForce = 1400,

	-- Acrobatics
	FlipDuration = 0.58,
	HeavyLandingSpeed = 52,
	LandingRecoveryTime = 0.42,
}

--------------------------------------------------------------------------------
-- STATE & RUNTIME STORAGE
--------------------------------------------------------------------------------
type MovementState =
	"FreeRoam"
	| "Swinging"
	| "Hanging"
	| "WallCrawling"
	| "WallRunning"
	| "WebZipping"
	| "ChargingJump"

local State: {
	Current: MovementState,
	ShooterMode: "Swing" | "Zip",
	InvertedHang: boolean,
	ActiveHand: "Right" | "Left",
	SwingAnchorPos: Vector3?,
	SwingLength: number,
	ZipTargetPos: Vector3?,
	ZipStartTime: number,
	WallNormal: Vector3,
	WallRunSide: number, -- -1 = wall on left, 1 = wall on right
	WallRunTimer: number,
	ChargeAmount: number,
	IsChargingJump: boolean,
	FlipActive: boolean,
	FlipDirection: number, -- 1 = frontflip, -1 = backflip
	FlipElapsed: number,
	LandingTimer: number,
	LastVerticalSpeed: number,
	WebWaveTimer: number,
	CrawlCycle: number,
	RunCycle: number,
	CandidateTarget: Vector3?,
	CandidateNormal: Vector3?,
	CandidateDistance: number,
} = {
	Current = "FreeRoam",
	ShooterMode = "Swing",
	InvertedHang = false,
	ActiveHand = "Right",
	SwingAnchorPos = nil,
	SwingLength = 60,
	ZipTargetPos = nil,
	ZipStartTime = 0,
	WallNormal = Vector3.yAxis,
	WallRunSide = 1,
	WallRunTimer = 0,
	ChargeAmount = 0,
	IsChargingJump = false,
	FlipActive = false,
	FlipDirection = 1,
	FlipElapsed = 0,
	LandingTimer = 0,
	LastVerticalSpeed = 0,
	WebWaveTimer = 0,
	CrawlCycle = 0,
	RunCycle = 0,
	CandidateTarget = nil,
	CandidateNormal = nil,
	CandidateDistance = 0,
}

-- Character references (refreshed on every spawn)
local CharRefs: {
	Character: Model?,
	Humanoid: Humanoid?,
	RootPart: BasePart?,
	IsR15: boolean,
	RightHand: BasePart?,
	LeftHand: BasePart?,
	RightHandAtt: Attachment?,
	LeftHandAtt: Attachment?,
	RootAtt: Attachment?,
	Motors: { [string]: Motor6D },
	OriginalC0: { [string]: CFrame },
	-- Pooled Physics Constraints
	AnchorPartA: BasePart?,
	AnchorAttA: Attachment?,
	AnchorPartB: BasePart?,
	AnchorAttB: Attachment?,
	RopeConstraint: RopeConstraint?,
	VectorForce: VectorForce?,
	AlignOrientation: AlignOrientation?,
	LinearVelocity: LinearVelocity?,
	-- Pooled Visuals & Audio
	BeamCoreA: Beam?,
	BeamGlowA: Beam?,
	BeamCoreB: Beam?,
	BeamGlowB: Beam?,
	MuzzleEmitterR: ParticleEmitter?,
	MuzzleEmitterL: ParticleEmitter?,
	SpeedTrail: Trail?,
	ReticlePart: BasePart?,
	ReticleGui: BillboardGui?,
	Sounds: { [string]: Sound },
	Connections: { RBXScriptConnection },
} = {
	Character = nil,
	Humanoid = nil,
	RootPart = nil,
	IsR15 = true,
	RightHand = nil,
	LeftHand = nil,
	RightHandAtt = nil,
	LeftHandAtt = nil,
	RootAtt = nil,
	Motors = {},
	OriginalC0 = {},
	AnchorPartA = nil,
	AnchorAttA = nil,
	AnchorPartB = nil,
	AnchorAttB = nil,
	RopeConstraint = nil,
	VectorForce = nil,
	AlignOrientation = nil,
	LinearVelocity = nil,
	BeamCoreA = nil,
	BeamGlowA = nil,
	BeamCoreB = nil,
	BeamGlowB = nil,
	MuzzleEmitterR = nil,
	MuzzleEmitterL = nil,
	SpeedTrail = nil,
	ReticlePart = nil,
	ReticleGui = nil,
	Sounds = {},
	Connections = {},
}

-- HUD References
local HudRefs: {
	Gui: ScreenGui?,
	StateLabel: TextLabel?,
	ModeButton: TextButton?,
	SpeedLabel: TextLabel?,
	ChargeBarFill: Frame?,
	ChargeBarBg: Frame?,
	Buttons: { [string]: TextButton },
} = {
	Gui = nil,
	StateLabel = nil,
	ModeButton = nil,
	SpeedLabel = nil,
	ChargeBarFill = nil,
	ChargeBarBg = nil,
	Buttons = {},
}

--------------------------------------------------------------------------------
-- UTILITY FUNCTIONS
--------------------------------------------------------------------------------
local function SafePlaySound(soundName: string, pitchMin: number?, pitchMax: number?)
	local snd = CharRefs.Sounds[soundName]
	if not snd then
		return
	end
	local pMin = pitchMin or 0.95
	local pMax = pitchMax or 1.05
	snd.PlaybackSpeed = pMin + math.random() * (pMax - pMin)
	snd.TimePosition = 0
	pcall(function()
		snd:Play()
	end)
end

local function GetCharacterMass(): number
	local char = CharRefs.Character
	if not char then
		return 15
	end
	local total = 0
	for _, obj in ipairs(char:GetDescendants()) do
		if obj:IsA("BasePart") and not obj.Massless then
			total += obj:GetMass()
		end
	end
	return math.max(total, 5)
end

local function BuildRaycastParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList: { Instance } = {}
	if CharRefs.Character then
		table.insert(ignoreList, CharRefs.Character)
	end
	if CharRefs.AnchorPartA then
		table.insert(ignoreList, CharRefs.AnchorPartA)
	end
	if CharRefs.AnchorPartB then
		table.insert(ignoreList, CharRefs.AnchorPartB)
	end
	if CharRefs.ReticlePart then
		table.insert(ignoreList, CharRefs.ReticlePart)
	end
	params.FilterDescendantsInstances = ignoreList
	params.IgnoreWater = true
	return params
end

local function IsValidSurfaceHit(result: RaycastResult?): boolean
	if not result or not result.Instance then
		return false
	end
	local hitPart = result.Instance
	if not hitPart:IsA("BasePart") then
		return false
	end
	if not hitPart.CanCollide or hitPart.Transparency >= 0.95 then
		return false
	end
	return true
end

local function UpdateVisualWebs(activeA: boolean, activeB: boolean)
	if CharRefs.BeamCoreA then
		CharRefs.BeamCoreA.Enabled = activeA
	end
	if CharRefs.BeamGlowA then
		CharRefs.BeamGlowA.Enabled = activeA
	end
	if CharRefs.BeamCoreB then
		CharRefs.BeamCoreB.Enabled = activeB
	end
	if CharRefs.BeamGlowB then
		CharRefs.BeamGlowB.Enabled = activeB
	end
end

local function TriggerMuzzleBurst(hand: "Right" | "Left" | "Both")
	if (hand == "Right" or hand == "Both") and CharRefs.MuzzleEmitterR then
		CharRefs.MuzzleEmitterR:Emit(10)
	end
	if (hand == "Left" or hand == "Both") and CharRefs.MuzzleEmitterL then
		CharRefs.MuzzleEmitterL:Emit(10)
	end
end

local function SpawnImpactRing(position: Vector3, normal: Vector3, color: Color3, maxScale: number)
	local ring = Instance.new("Part")
	ring.Name = "SpiderVFXRing"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.15, 1.5, 1.5)
	ring.Transparency = 0.25

	local right = math.abs(normal.Y) < 0.9 and normal:Cross(Vector3.yAxis).Unit or normal:Cross(Vector3.xAxis).Unit
	local forward = right:Cross(normal).Unit
	ring.CFrame = CFrame.fromMatrix(position + normal * 0.1, normal, right, forward)
	ring.Parent = Workspace

	local tween = TweenService:Create(
		ring,
		TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(0.05, maxScale, maxScale),
			Transparency = 1,
		}
	)
	tween.Completed:Connect(function()
		ring:Destroy()
	end)
	tween:Play()
end

--------------------------------------------------------------------------------
-- TARGETING SYSTEM (SMART CONE + DIRECT RAYCAST)
--------------------------------------------------------------------------------
local function FindBestWebAnchor(mode: "Swing" | "Zip"): (Vector3?, Vector3?, number)
	local root = CharRefs.RootPart
	if not root or not Camera then
		return nil, nil, 0
	end

	local rayParams = BuildRaycastParams()
	local camCF = Camera.CFrame
	local camPos = camCF.Position
	local camLook = camCF.LookVector
	local rootPos = root.Position
	local maxDist = (mode == "Swing") and CONFIG.MaxSwingRange or CONFIG.MaxZipRange
	local minDist = (mode == "Swing") and CONFIG.MinSwingRange or CONFIG.MinZipRange

	-- 1. Direct center screen raycast first
	local directRes = Workspace:Raycast(camPos, camLook * (maxDist + 40), rayParams)
	if IsValidSurfaceHit(directRes) and directRes then
		local distFromPlayer = (directRes.Position - rootPos).Magnitude
		if distFromPlayer >= minDist and distFromPlayer <= maxDist then
			if mode == "Zip" then
				return directRes.Position, directRes.Normal, distFromPlayer
			elseif directRes.Position.Y > rootPos.Y + 4 then
				return directRes.Position, directRes.Normal, distFromPlayer
			end
		end
	end

	-- 2. Fan / cone scan for swing anchors overhead or zip surfaces near aim
	local bestScore = -math.huge
	local bestPos: Vector3? = nil
	local bestNormal: Vector3? = nil
	local bestDist = 0

	local flatForward = Vector3.new(camLook.X, 0, camLook.Z)
	if flatForward.Magnitude < 0.05 then
		flatForward = root.CFrame.LookVector
	else
		flatForward = flatForward.Unit
	end
	local rightVec = flatForward:Cross(Vector3.yAxis).Unit

	local pitchAngles = (mode == "Swing")
			and { 18, 28, 38, 48, 58, 68 }
		or { -8, 0, 8, 16, 24 }
	local yawAngles = { -24, -12, 0, 12, 24 }

	for _, pitchDeg in ipairs(pitchAngles) do
		local pitchRad = math.rad(pitchDeg)
		for _, yawDeg in ipairs(yawAngles) do
			local yawRad = math.rad(yawDeg)
			local dir = (
				flatForward * math.cos(pitchRad) * math.cos(yawRad)
				+ rightVec * math.cos(pitchRad) * math.sin(yawRad)
				+ Vector3.yAxis * math.sin(pitchRad)
			).Unit

			local res = Workspace:Raycast(rootPos + Vector3.new(0, 2, 0), dir * maxDist, rayParams)
			if IsValidSurfaceHit(res) and res then
				local hitPos = res.Position
				local dist = (hitPos - rootPos).Magnitude
				if dist >= minDist and dist <= maxDist then
					local heightGain = hitPos.Y - rootPos.Y
					if mode == "Swing" and heightGain < 6 then
						continue
					end
					local forwardDot = dir:Dot(flatForward)
					local optimalDistScore = 1 - math.abs(dist - (maxDist * 0.48)) / maxDist
					local score = (forwardDot * 55) + (optimalDistScore * 35) + (math.clamp(heightGain, 0, 120) * 0.35)
					if score > bestScore then
						bestScore = score
						bestPos = hitPos
						bestNormal = res.Normal
						bestDist = dist
					end
				end
			end
		end
	end

	return bestPos, bestNormal, bestDist
end

local function FindOverheadHangPoint(): (Vector3?, Vector3?, number)
	local root = CharRefs.RootPart
	if not root then
		return nil, nil, 0
	end
	local rayParams = BuildRaycastParams()
	local origin = root.Position + Vector3.new(0, 1.5, 0)

	-- Straight up first, then slight cone overhead
	local directions = {
		Vector3.yAxis,
		(Vector3.yAxis + root.CFrame.LookVector * 0.25).Unit,
		(Vector3.yAxis - root.CFrame.LookVector * 0.25).Unit,
		(Vector3.yAxis + root.CFrame.RightVector * 0.25).Unit,
		(Vector3.yAxis - root.CFrame.RightVector * 0.25).Unit,
	}

	for _, dir in ipairs(directions) do
		local res = Workspace:Raycast(origin, dir * CONFIG.MaxHangLength, rayParams)
		if IsValidSurfaceHit(res) and res then
			local dist = (res.Position - root.Position).Magnitude
			if dist >= CONFIG.MinHangLength then
				return res.Position, res.Normal, dist
			end
		end
	end

	return nil, nil, 0
end

--------------------------------------------------------------------------------
-- STATE TRANSITIONS & PHYSICS RESET
--------------------------------------------------------------------------------
local function ClearActiveConstraints()
	if CharRefs.RopeConstraint then
		CharRefs.RopeConstraint.Enabled = false
	end
	if CharRefs.VectorForce then
		CharRefs.VectorForce.Enabled = false
		CharRefs.VectorForce.Force = Vector3.zero
	end
	if CharRefs.AlignOrientation then
		CharRefs.AlignOrientation.Enabled = false
	end
	if CharRefs.LinearVelocity then
		CharRefs.LinearVelocity.Enabled = false
		CharRefs.LinearVelocity.VectorVelocity = Vector3.zero
	end
	UpdateVisualWebs(false, false)
end

local function EnterFreeRoam(preserveMomentum: boolean?)
	local hum = CharRefs.Humanoid
	local root = CharRefs.RootPart
	local prevVel = root and root.AssemblyLinearVelocity or Vector3.zero

	State.Current = "FreeRoam"
	State.SwingAnchorPos = nil
	State.ZipTargetPos = nil
	State.IsChargingJump = false
	State.ChargeAmount = 0

	ClearActiveConstraints()

	if hum then
		hum.PlatformStand = false
		hum.AutoRotate = true
		if hum:GetState() == Enum.HumanoidStateType.Physics then
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end

	if root and preserveMomentum and prevVel.Magnitude > 5 then
		root.AssemblyLinearVelocity = prevVel
	end
end

local function TriggerFlip(direction: number)
	if State.FlipActive then
		return
	end
	State.FlipActive = true
	State.FlipDirection = direction
	State.FlipElapsed = 0
end

--------------------------------------------------------------------------------
-- ABILITY 1: WEB SWINGING
--------------------------------------------------------------------------------
local function StartWebSwing(): boolean
	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	if not root or not hum or hum.Health <= 0 then
		return false
	end

	local anchorPos, anchorNormal, dist = FindBestWebAnchor("Swing")
	if not anchorPos then
		return false
	end

	-- Alternate hands each shot for authentic Spider-Man feel
	State.ActiveHand = (State.ActiveHand == "Right") and "Left" or "Right"
	local handAtt = (State.ActiveHand == "Right") and CharRefs.RightHandAtt or CharRefs.LeftHandAtt
	if not handAtt or not CharRefs.AnchorPartA or not CharRefs.AnchorAttA or not CharRefs.RopeConstraint then
		return false
	end

	-- Reset conflicting constraints without losing existing momentum
	local currentVel = root.AssemblyLinearVelocity
	ClearActiveConstraints()

	State.Current = "Swinging"
	State.SwingAnchorPos = anchorPos
	State.SwingLength = math.clamp(dist * 0.94, CONFIG.MinSwingRange, CONFIG.MaxSwingRange)
	State.WebWaveTimer = 0.22
	State.IsChargingJump = false
	State.ChargeAmount = 0

	CharRefs.AnchorPartA.Position = anchorPos
	CharRefs.RopeConstraint.Attachment0 = handAtt
	CharRefs.RopeConstraint.Attachment1 = CharRefs.AnchorAttA
	CharRefs.RopeConstraint.Length = State.SwingLength
	CharRefs.RopeConstraint.Enabled = true

	if CharRefs.VectorForce then
		CharRefs.VectorForce.Enabled = true
	end

	hum.PlatformStand = false
	hum.AutoRotate = true
	if hum:GetState() ~= Enum.HumanoidStateType.Freefall then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end

	-- Initial forward tug to initiate pendulum arc smoothly
	local toAnchor = (anchorPos - root.Position).Unit
	local camFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
	if camFlat.Magnitude > 0.05 then
		camFlat = camFlat.Unit
	else
		camFlat = root.CFrame.LookVector
	end
	local initialBoost = camFlat * 18 + Vector3.yAxis * 8 + toAnchor * 8
	root.AssemblyLinearVelocity = currentVel + initialBoost

	-- Configure Beam A to follow active hand
	if CharRefs.BeamCoreA and CharRefs.BeamGlowA then
		CharRefs.BeamCoreA.Attachment0 = handAtt
		CharRefs.BeamCoreA.Attachment1 = CharRefs.AnchorAttA
		CharRefs.BeamGlowA.Attachment0 = handAtt
		CharRefs.BeamGlowA.Attachment1 = CharRefs.AnchorAttA
	end
	UpdateVisualWebs(true, false)
	TriggerMuzzleBurst(State.ActiveHand)
	SafePlaySound("WebShoot", 0.94, 1.08)

	if anchorNormal then
		SpawnImpactRing(anchorPos, anchorNormal, Color3.fromRGB(255, 255, 255), 4.5)
	end

	return true
end

local function ReleaseWebSwing(withJumpBoost: boolean)
	local root = CharRefs.RootPart
	if State.Current ~= "Swinging" then
		return
	end

	local vel = root and root.AssemblyLinearVelocity or Vector3.zero
	EnterFreeRoam(true)

	if root and withJumpBoost then
		local camFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
		camFlat = (camFlat.Magnitude > 0.05) and camFlat.Unit or root.CFrame.LookVector
		local boosted = vel + Vector3.new(0, CONFIG.SwingReleaseBoostUp, 0) + camFlat * CONFIG.SwingReleaseBoostForward
		if boosted.Magnitude > CONFIG.MaxAirSpeed then
			boosted = boosted.Unit * CONFIG.MaxAirSpeed
		end
		root.AssemblyLinearVelocity = boosted
		TriggerFlip(1)
		SafePlaySound("JumpBoost", 1.0, 1.15)
	end
end

--------------------------------------------------------------------------------
-- ABILITY 2: WEB HANGING
--------------------------------------------------------------------------------
local function StartWebHang(): boolean
	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	if not root or not hum or hum.Health <= 0 then
		return false
	end

	local hangPos: Vector3? = nil
	local hangNormal: Vector3? = nil
	local dist = 0

	-- If already swinging, convert current overhead anchor to hang if above player
	if State.Current == "Swinging" and State.SwingAnchorPos and State.SwingAnchorPos.Y > root.Position.Y + 5 then
		hangPos = State.SwingAnchorPos
		dist = (hangPos - root.Position).Magnitude
	else
		hangPos, hangNormal, dist = FindOverheadHangPoint()
	end

	if not hangPos then
		return false
	end

	ClearActiveConstraints()

	State.Current = "Hanging"
	State.SwingAnchorPos = hangPos
	State.SwingLength = math.clamp(dist, CONFIG.MinHangLength, CONFIG.MaxHangLength)
	State.WebWaveTimer = 0.2

	if CharRefs.AnchorPartA and CharRefs.AnchorAttA and CharRefs.RopeConstraint and CharRefs.RootAtt then
		CharRefs.AnchorPartA.Position = hangPos
		CharRefs.RopeConstraint.Attachment0 = CharRefs.RootAtt
		CharRefs.RopeConstraint.Attachment1 = CharRefs.AnchorAttA
		CharRefs.RopeConstraint.Length = State.SwingLength
		CharRefs.RopeConstraint.Enabled = true
	end

	if CharRefs.VectorForce then
		CharRefs.VectorForce.Enabled = true
	end

	if CharRefs.AlignOrientation then
		CharRefs.AlignOrientation.Responsiveness = 14
		CharRefs.AlignOrientation.MaxTorque = 18000
		CharRefs.AlignOrientation.Enabled = true
	end

	-- Connect dual hand webs to the overhead anchor point
	if CharRefs.BeamCoreA and CharRefs.BeamGlowA and CharRefs.RightHandAtt and CharRefs.AnchorAttA then
		CharRefs.BeamCoreA.Attachment0 = CharRefs.RightHandAtt
		CharRefs.BeamCoreA.Attachment1 = CharRefs.AnchorAttA
		CharRefs.BeamGlowA.Attachment0 = CharRefs.RightHandAtt
		CharRefs.BeamGlowA.Attachment1 = CharRefs.AnchorAttA
	end
	if CharRefs.BeamCoreB and CharRefs.BeamGlowB and CharRefs.LeftHandAtt and CharRefs.AnchorAttA then
		CharRefs.BeamCoreB.Attachment0 = CharRefs.LeftHandAtt
		CharRefs.BeamCoreB.Attachment1 = CharRefs.AnchorAttA
		CharRefs.BeamGlowB.Attachment0 = CharRefs.LeftHandAtt
		CharRefs.BeamGlowB.Attachment1 = CharRefs.AnchorAttA
	end

	UpdateVisualWebs(true, true)
	TriggerMuzzleBurst("Both")
	SafePlaySound("WebShoot", 0.88, 0.98)

	if hangNormal then
		SpawnImpactRing(hangPos, hangNormal, Color3.fromRGB(240, 248, 255), 3.5)
	end

	-- Dampen excessive lateral velocity for smooth hanging suspension
	root.AssemblyLinearVelocity = root.AssemblyLinearVelocity * 0.35
	return true
end

--------------------------------------------------------------------------------
-- ABILITY 3: WEB ZIP (POINT LAUNCH)
--------------------------------------------------------------------------------
local function StartWebZip(): boolean
	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	if not root or not hum or hum.Health <= 0 then
		return false
	end

	local targetPos, targetNormal, dist = FindBestWebAnchor("Zip")
	if not targetPos then
		return false
	end

	ClearActiveConstraints()

	State.Current = "WebZipping"
	State.ZipTargetPos = targetPos
	State.ZipStartTime = os.clock()
	State.WebWaveTimer = 0.16
	State.IsChargingJump = false
	State.ChargeAmount = 0

	if CharRefs.AnchorPartA and CharRefs.AnchorAttA then
		CharRefs.AnchorPartA.Position = targetPos
	end

	if CharRefs.LinearVelocity then
		CharRefs.LinearVelocity.MaxForce = 55000
		CharRefs.LinearVelocity.Enabled = true
	end

	if CharRefs.AlignOrientation then
		CharRefs.AlignOrientation.Responsiveness = 28
		CharRefs.AlignOrientation.MaxTorque = 35000
		CharRefs.AlignOrientation.Enabled = true
	end

	-- Dual web lines from both wrists to the zip target
	if CharRefs.BeamCoreA and CharRefs.BeamGlowA and CharRefs.RightHandAtt and CharRefs.AnchorAttA then
		CharRefs.BeamCoreA.Attachment0 = CharRefs.RightHandAtt
		CharRefs.BeamCoreA.Attachment1 = CharRefs.AnchorAttA
		CharRefs.BeamGlowA.Attachment0 = CharRefs.RightHandAtt
		CharRefs.BeamGlowA.Attachment1 = CharRefs.AnchorAttA
	end
	if CharRefs.BeamCoreB and CharRefs.BeamGlowB and CharRefs.LeftHandAtt and CharRefs.AnchorAttA then
		CharRefs.BeamCoreB.Attachment0 = CharRefs.LeftHandAtt
		CharRefs.BeamCoreB.Attachment1 = CharRefs.AnchorAttA
		CharRefs.BeamGlowB.Attachment0 = CharRefs.LeftHandAtt
		CharRefs.BeamGlowB.Attachment1 = CharRefs.AnchorAttA
	end

	UpdateVisualWebs(true, true)
	TriggerMuzzleBurst("Both")
	SafePlaySound("WebZip", 1.02, 1.16)

	if targetNormal then
		SpawnImpactRing(targetPos, targetNormal, Color3.fromRGB(255, 255, 255), 5.0)
	end

	hum.AutoRotate = false
	if hum:GetState() ~= Enum.HumanoidStateType.Freefall then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end

	return true
end

--------------------------------------------------------------------------------
-- ABILITY 4: WALL & CEILING CRAWLING
--------------------------------------------------------------------------------
local function ProbeCrawlSurface(): RaycastResult?
	local root = CharRefs.RootPart
	if not root then
		return nil
	end
	local rayParams = BuildRaycastParams()
	local pos = root.Position
	local cf = root.CFrame

	-- Priority probe directions: current attached normal, forward, downward, diagonal-forward-down
	local dirs = {
		-State.WallNormal,
		cf.LookVector,
		-cf.UpVector,
		(cf.LookVector - cf.UpVector).Unit,
		(cf.LookVector + cf.UpVector * 0.5).Unit,
		cf.RightVector,
		-cf.RightVector,
		Vector3.yAxis,
	}

	local closestHit: RaycastResult? = nil
	local closestDist = math.huge

	for _, dir in ipairs(dirs) do
		local res = Workspace:Raycast(pos, dir * CONFIG.CrawlProbeDistance, rayParams)
		if IsValidSurfaceHit(res) and res then
			if res.Distance < closestDist then
				closestDist = res.Distance
				closestHit = res
			end
		end
	end

	return closestHit
end

local function StartWallCrawl(initialHit: RaycastResult?): boolean
	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	if not root or not hum or hum.Health <= 0 then
		return false
	end

	local hit = initialHit or ProbeCrawlSurface()
	if not hit then
		return false
	end

	ClearActiveConstraints()

	State.Current = "WallCrawling"
	State.WallNormal = hit.Normal
	State.IsChargingJump = false
	State.ChargeAmount = 0

	-- Snap safely to standoff distance outside wall so character never clips inside
	local safePos = hit.Position + hit.Normal * CONFIG.WallStandoff
	root.CFrame = CFrame.new(safePos) * root.CFrame.Rotation

	hum.AutoRotate = false
	hum.PlatformStand = false

	if CharRefs.VectorForce then
		CharRefs.VectorForce.Enabled = true
	end
	if CharRefs.LinearVelocity then
		CharRefs.LinearVelocity.MaxForce = 45000
		CharRefs.LinearVelocity.VectorVelocity = Vector3.zero
		CharRefs.LinearVelocity.Enabled = true
	end
	if CharRefs.AlignOrientation then
		CharRefs.AlignOrientation.Responsiveness = CONFIG.CrawlAlignResponsiveness
		CharRefs.AlignOrientation.MaxTorque = 45000
		CharRefs.AlignOrientation.Enabled = true
	end

	SafePlaySound("WallStick", 0.95, 1.05)
	return true
end

local function DetachWallCrawl(jumpOff: boolean)
	local root = CharRefs.RootPart
	local normal = State.WallNormal
	EnterFreeRoam(false)

	if root then
		-- Restore upright orientation immediately
		local flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		if flatLook.Magnitude < 0.05 then
			flatLook = Vector3.new(normal.X, 0, normal.Z)
		end
		if flatLook.Magnitude < 0.05 then
			flatLook = Vector3.new(0, 0, -1)
		end
		root.CFrame = CFrame.lookAt(root.Position + normal * 0.6, root.Position + normal * 0.6 + flatLook.Unit)

		if jumpOff then
			local launchVel = normal * 40 + Vector3.yAxis * 44
			root.AssemblyLinearVelocity = launchVel
			TriggerFlip(-1)
			SafePlaySound("JumpBoost", 0.98, 1.12)
		end
	end
end

--------------------------------------------------------------------------------
-- ABILITY 5: WALL RUNNING
--------------------------------------------------------------------------------
local function CheckWallRunCandidate(): (RaycastResult?, number)
	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	if not root or not hum then
		return nil, 0
	end

	local flatVel = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
	if flatVel.Magnitude < CONFIG.WallRunMinEntrySpeed and hum.MoveDirection.Magnitude < 0.1 then
		return nil, 0
	end

	local rayParams = BuildRaycastParams()
	local pos = root.Position
	local right = root.CFrame.RightVector
	local forward = root.CFrame.LookVector

	local probes = {
		{ dir = right, side = 1 },
		{ dir = -right, side = -1 },
		{ dir = (forward + right * 0.65).Unit, side = 1 },
		{ dir = (forward - right * 0.65).Unit, side = -1 },
	}

	for _, probe in ipairs(probes) do
		local res = Workspace:Raycast(pos, probe.dir * 4.4, rayParams)
		if IsValidSurfaceHit(res) and res then
			-- Must be a vertical or near-vertical wall
			if math.abs(res.Normal.Y) < 0.28 then
				return res, probe.side
			end
		end
	end

	return nil, 0
end

local function StartWallRun(hit: RaycastResult, side: number)
	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	if not root or not hum then
		return
	end

	ClearActiveConstraints()

	State.Current = "WallRunning"
	State.WallNormal = hit.Normal
	State.WallRunSide = side
	State.WallRunTimer = 0

	local safePos = hit.Position + hit.Normal * CONFIG.WallStandoff
	root.CFrame = CFrame.new(safePos) * root.CFrame.Rotation

	hum.AutoRotate = false
	if CharRefs.VectorForce then
		CharRefs.VectorForce.Enabled = true
	end
	if CharRefs.LinearVelocity then
		CharRefs.LinearVelocity.MaxForce = 42000
		CharRefs.LinearVelocity.Enabled = true
	end
	if CharRefs.AlignOrientation then
		CharRefs.AlignOrientation.Responsiveness = 30
		CharRefs.AlignOrientation.MaxTorque = 40000
		CharRefs.AlignOrientation.Enabled = true
	end
end

local function PerformWallJump()
	local root = CharRefs.RootPart
	if not root then
		return
	end

	local normal = State.WallNormal
	local tangent = normal:Cross(Vector3.yAxis).Unit
	if tangent:Dot(root.CFrame.LookVector) < 0 then
		tangent = -tangent
	end

	EnterFreeRoam(false)

	local jumpVel = normal * CONFIG.WallJumpOutForce
		+ tangent * CONFIG.WallJumpForwardForce
		+ Vector3.yAxis * CONFIG.WallJumpUpForce
	root.AssemblyLinearVelocity = jumpVel

	local lookDir = Vector3.new(jumpVel.X, 0, jumpVel.Z)
	if lookDir.Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + lookDir.Unit)
	end

	TriggerFlip(1)
	SpawnImpactRing(root.Position - normal * 1.5, normal, Color3.fromRGB(235, 240, 255), 5.5)
	SafePlaySound("JumpBoost", 1.05, 1.18)
end

--------------------------------------------------------------------------------
-- ABILITY 6: CHARGED SUPER JUMP
--------------------------------------------------------------------------------
local function BeginSuperJumpCharge()
	local hum = CharRefs.Humanoid
	local root = CharRefs.RootPart
	if not hum or not root or hum.Health <= 0 then
		return
	end

	-- Allow charging on ground OR while wall-crawling!
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	if not grounded and State.Current ~= "WallCrawling" then
		return
	end

	if State.Current == "FreeRoam" then
		State.Current = "ChargingJump"
	end
	State.IsChargingJump = true
	State.ChargeAmount = 0.12
end

local function ReleaseSuperJump()
	if not State.IsChargingJump then
		return
	end

	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	local charge = math.clamp(State.ChargeAmount, 0.1, 1.0)
	local wasCrawling = (State.Current == "WallCrawling")
	local wallNormal = State.WallNormal

	State.IsChargingJump = false
	State.ChargeAmount = 0

	if not root or not hum then
		EnterFreeRoam(false)
		return
	end

	EnterFreeRoam(false)

	local upPower = CONFIG.SuperJumpMinUp + (CONFIG.SuperJumpMaxUp - CONFIG.SuperJumpMinUp) * charge
	local fwdPower = CONFIG.SuperJumpMinForward + (CONFIG.SuperJumpMaxForward - CONFIG.SuperJumpMinForward) * charge

	local moveDir = hum.MoveDirection
	if moveDir.Magnitude < 0.1 then
		local camFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
		moveDir = (camFlat.Magnitude > 0.05) and camFlat.Unit or root.CFrame.LookVector
	else
		moveDir = moveDir.Unit
	end

	local launchVel: Vector3
	if wasCrawling then
		launchVel = wallNormal * (fwdPower * 0.85) + moveDir * (fwdPower * 0.45) + Vector3.yAxis * upPower
	else
		launchVel = moveDir * fwdPower + Vector3.yAxis * upPower
	end

	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	root.AssemblyLinearVelocity = launchVel

	if charge > 0.45 then
		TriggerFlip(1)
	end

	SpawnImpactRing(
		root.Position - Vector3.new(0, 2.8, 0),
		wasCrawling and wallNormal or Vector3.yAxis,
		Color3.fromRGB(255, 255, 255),
		6 + charge * 8
	)
	SafePlaySound("JumpBoost", 0.85 + charge * 0.25, 0.95 + charge * 0.25)
end

--------------------------------------------------------------------------------
-- PROCEDURAL RIG & MOTOR6D ANIMATION ENGINE (R6 & R15)
--------------------------------------------------------------------------------
local function CacheCharacterMotors(character: Model)
	table.clear(CharRefs.Motors)
	table.clear(CharRefs.OriginalC0)

	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("Motor6D") then
			CharRefs.Motors[desc.Name] = desc
			CharRefs.OriginalC0[desc.Name] = desc.C0
		end
	end
end

local function SetMotorOffset(motorName: string, offsetCFrame: CFrame, alpha: number)
	local motor = CharRefs.Motors[motorName]
	local orig = CharRefs.OriginalC0[motorName]
	if not motor or not orig then
		return
	end
	motor.Transform = CFrame.identity
	motor.C0 = motor.C0:Lerp(orig * offsetCFrame, alpha)
end

local function RestoreMotor(motorName: string, alpha: number)
	local motor = CharRefs.Motors[motorName]
	local orig = CharRefs.OriginalC0[motorName]
	if not motor or not orig then
		return
	end
	motor.C0 = motor.C0:Lerp(orig, alpha)
end

local function UpdateProceduralAnimations(dt: number)
	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	if not root or not hum then
		return
	end

	local lerpAlpha = math.clamp(dt * 15, 0, 1)
	local vel = root.AssemblyLinearVelocity
	local speed = vel.Magnitude
	local grounded = hum.FloorMaterial ~= Enum.Material.Air

	-- Update landing recovery timer
	if State.LandingTimer > 0 then
		State.LandingTimer = math.max(0, State.LandingTimer - dt)
	end

	-- Update flip rotation timer
	local flipPitch = 0
	if State.FlipActive then
		State.FlipElapsed += dt
		local progress = math.clamp(State.FlipElapsed / CONFIG.FlipDuration, 0, 1)
		-- Smooth ease-in-out 360 degree spin
		local eased = progress < 0.5 and 2 * progress * progress or 1 - math.pow(-2 * progress + 2, 2) / 2
		flipPitch = -State.FlipDirection * (math.pi * 2 * eased)
		if progress >= 1 then
			State.FlipActive = false
			flipPitch = 0
		end
	end

	-- Determine active procedural pose
	local state = State.Current
	local useCustomPose = (state ~= "FreeRoam")
		or State.FlipActive
		or State.LandingTimer > 0
		or (not grounded and vel.Y < -28)

	if not useCustomPose then
		for name, _ in pairs(CharRefs.Motors) do
			RestoreMotor(name, lerpAlpha)
		end
		return
	end

	if CharRefs.IsR15 then
		-- R15 PROCEDURAL POSES
		if State.FlipActive then
			-- Tucked frontflip or backflip
			SetMotorOffset("Root", CFrame.Angles(flipPitch, 0, 0), 0.65)
			SetMotorOffset("Waist", CFrame.Angles(math.rad(28 * State.FlipDirection), 0, 0), lerpAlpha)
			SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(110), 0, math.rad(-15)), lerpAlpha)
			SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(110), 0, math.rad(15)), lerpAlpha)
			SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(95), 0, 0), lerpAlpha)
			SetMotorOffset("RightElbow", CFrame.Angles(math.rad(95), 0, 0), lerpAlpha)
			SetMotorOffset("LeftHip", CFrame.Angles(math.rad(115), 0, 0), lerpAlpha)
			SetMotorOffset("RightHip", CFrame.Angles(math.rad(115), 0, 0), lerpAlpha)
			SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-120), 0, 0), lerpAlpha)
			SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-120), 0, 0), lerpAlpha)

		elseif state == "Swinging" then
			local bank = math.clamp(-root.CFrame:VectorToObjectSpace(vel).X * 0.012, -0.45, 0.45)
			local pitch = math.clamp(vel.Y * 0.008, -0.4, 0.45)
			SetMotorOffset("Root", CFrame.Angles(pitch, 0, bank), lerpAlpha)
			SetMotorOffset("Waist", CFrame.Angles(math.rad(14), 0, bank * 0.4), lerpAlpha)
			SetMotorOffset("Neck", CFrame.Angles(math.rad(16), 0, 0), lerpAlpha)

			if State.ActiveHand == "Right" then
				SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(162), 0, math.rad(12)), lerpAlpha)
				SetMotorOffset("RightElbow", CFrame.Angles(math.rad(14), 0, 0), lerpAlpha)
				SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(-35), 0, math.rad(-38)), lerpAlpha)
				SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(42), 0, 0), lerpAlpha)
			else
				SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(162), 0, math.rad(-12)), lerpAlpha)
				SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(14), 0, 0), lerpAlpha)
				SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(-35), 0, math.rad(38)), lerpAlpha)
				SetMotorOffset("RightElbow", CFrame.Angles(math.rad(42), 0, 0), lerpAlpha)
			end

			-- Asymmetric Spider-Man knee tuck while swinging
			SetMotorOffset("RightHip", CFrame.Angles(math.rad(68), 0, math.rad(10)), lerpAlpha)
			SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-92), 0, 0), lerpAlpha)
			SetMotorOffset("LeftHip", CFrame.Angles(math.rad(26), 0, math.rad(-8)), lerpAlpha)
			SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-48), 0, 0), lerpAlpha)

		elseif state == "Hanging" then
			local sway = math.sin(os.clock() * 2.2) * 0.06
			if State.InvertedHang then
				-- Upside-down Spider-Man hang pose
				SetMotorOffset("Root", CFrame.new(0, 0.6, 0) * CFrame.Angles(math.pi, 0, sway), lerpAlpha)
				SetMotorOffset("Waist", CFrame.Angles(math.rad(12), 0, 0), lerpAlpha)
				SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(45), 0, math.rad(35)), lerpAlpha)
				SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(45), 0, math.rad(-35)), lerpAlpha)
				SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(85), 0, 0), lerpAlpha)
				SetMotorOffset("RightElbow", CFrame.Angles(math.rad(85), 0, 0), lerpAlpha)
				SetMotorOffset("LeftHip", CFrame.Angles(math.rad(145), 0, math.rad(-10)), lerpAlpha)
				SetMotorOffset("RightHip", CFrame.Angles(math.rad(155), 0, math.rad(10)), lerpAlpha)
				SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-65), 0, 0), lerpAlpha)
				SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-55), 0, 0), lerpAlpha)
			else
				-- Upright web suspension holding overhead web
				SetMotorOffset("Root", CFrame.Angles(0, 0, sway), lerpAlpha)
				SetMotorOffset("Waist", CFrame.Angles(math.rad(8), 0, 0), lerpAlpha)
				SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(165), 0, math.rad(-14)), lerpAlpha)
				SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(165), 0, math.rad(14)), lerpAlpha)
				SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(25), 0, 0), lerpAlpha)
				SetMotorOffset("RightElbow", CFrame.Angles(math.rad(25), 0, 0), lerpAlpha)
				SetMotorOffset("LeftHip", CFrame.Angles(math.rad(34), 0, math.rad(-8)), lerpAlpha)
				SetMotorOffset("RightHip", CFrame.Angles(math.rad(55), 0, math.rad(10)), lerpAlpha)
				SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-55), 0, 0), lerpAlpha)
				SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-85), 0, 0), lerpAlpha)
			end

		elseif state == "WebZipping" then
			-- Aerodynamic torpedo dive pose
			SetMotorOffset("Root", CFrame.Angles(math.rad(-58), 0, 0), lerpAlpha)
			SetMotorOffset("Waist", CFrame.Angles(math.rad(-12), 0, 0), lerpAlpha)
			SetMotorOffset("Neck", CFrame.Angles(math.rad(52), 0, 0), lerpAlpha)
			SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(168), 0, math.rad(-8)), lerpAlpha)
			SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(168), 0, math.rad(8)), lerpAlpha)
			SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(10), 0, 0), lerpAlpha)
			SetMotorOffset("RightElbow", CFrame.Angles(math.rad(10), 0, 0), lerpAlpha)
			SetMotorOffset("LeftHip", CFrame.Angles(math.rad(-12), 0, math.rad(-5)), lerpAlpha)
			SetMotorOffset("RightHip", CFrame.Angles(math.rad(-12), 0, math.rad(5)), lerpAlpha)
			SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-15), 0, 0), lerpAlpha)
			SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-15), 0, 0), lerpAlpha)

		elseif state == "WallCrawling" then
			-- Low four-point arachnid crouch + alternating crawl gait
			State.CrawlCycle += dt * (speed * 0.55)
			local swingA = math.sin(State.CrawlCycle) * 0.48
			local swingB = -swingA
			SetMotorOffset("Root", CFrame.new(0, -0.75, -0.35) * CFrame.Angles(math.rad(-68), 0, swingA * 0.15), lerpAlpha)
			SetMotorOffset("Waist", CFrame.Angles(math.rad(15), 0, 0), lerpAlpha)
			SetMotorOffset("Neck", CFrame.Angles(math.rad(48), 0, 0), lerpAlpha)
			SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(115) + swingA, 0, math.rad(-42)), lerpAlpha)
			SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(115) + swingB, 0, math.rad(42)), lerpAlpha)
			SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(55), 0, 0), lerpAlpha)
			SetMotorOffset("RightElbow", CFrame.Angles(math.rad(55), 0, 0), lerpAlpha)
			SetMotorOffset("LeftHip", CFrame.Angles(math.rad(88) + swingB, 0, math.rad(-35)), lerpAlpha)
			SetMotorOffset("RightHip", CFrame.Angles(math.rad(88) + swingA, 0, math.rad(35)), lerpAlpha)
			SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-95), 0, 0), lerpAlpha)
			SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-95), 0, 0), lerpAlpha)

		elseif state == "WallRunning" then
			-- Dynamic horizontal wall sprint stride
			State.RunCycle += dt * 16
			local stride = math.sin(State.RunCycle) * 0.85
			local wallLean = -State.WallRunSide * math.rad(28)
			SetMotorOffset("Root", CFrame.Angles(math.rad(-18), 0, wallLean), lerpAlpha)
			SetMotorOffset("Waist", CFrame.Angles(math.rad(12), stride * 0.25, 0), lerpAlpha)
			SetMotorOffset("LeftShoulder", CFrame.Angles(-stride * 0.9, 0, math.rad(-18)), lerpAlpha)
			SetMotorOffset("RightShoulder", CFrame.Angles(stride * 0.9, 0, math.rad(18)), lerpAlpha)
			SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(65), 0, 0), lerpAlpha)
			SetMotorOffset("RightElbow", CFrame.Angles(math.rad(65), 0, 0), lerpAlpha)
			SetMotorOffset("LeftHip", CFrame.Angles(stride, 0, 0), lerpAlpha)
			SetMotorOffset("RightHip", CFrame.Angles(-stride, 0, 0), lerpAlpha)
			SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-45) - math.max(0, stride) * 0.5, 0, 0), lerpAlpha)
			SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-45) - math.max(0, -stride) * 0.5, 0, 0), lerpAlpha)

		elseif state == "ChargingJump" or State.IsChargingJump then
			-- Deep Spider-Man crouch preparation
			local c = State.ChargeAmount
			SetMotorOffset("Root", CFrame.new(0, -1.15 * c, 0) * CFrame.Angles(math.rad(-26 * c), 0, 0), lerpAlpha)
			SetMotorOffset("Waist", CFrame.Angles(math.rad(-18 * c), 0, 0), lerpAlpha)
			SetMotorOffset("Neck", CFrame.Angles(math.rad(32 * c), 0, 0), lerpAlpha)
			SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(-42 * c), 0, math.rad(-24 * c)), lerpAlpha)
			SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(-42 * c), 0, math.rad(24 * c)), lerpAlpha)
			SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(35 * c), 0, 0), lerpAlpha)
			SetMotorOffset("RightElbow", CFrame.Angles(math.rad(35 * c), 0, 0), lerpAlpha)
			SetMotorOffset("LeftHip", CFrame.Angles(math.rad(82 * c), 0, math.rad(-16 * c)), lerpAlpha)
			SetMotorOffset("RightHip", CFrame.Angles(math.rad(82 * c), 0, math.rad(16 * c)), lerpAlpha)
			SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-115 * c), 0, 0), lerpAlpha)
			SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-115 * c), 0, 0), lerpAlpha)

		elseif State.LandingTimer > 0 then
			-- Superhero three-point landing crouch
			local t = State.LandingTimer / CONFIG.LandingRecoveryTime
			SetMotorOffset("Root", CFrame.new(0, -1.25 * t, 0) * CFrame.Angles(math.rad(-32 * t), 0, 0), lerpAlpha)
			SetMotorOffset("Waist", CFrame.Angles(math.rad(-20 * t), math.rad(18 * t), 0), lerpAlpha)
			SetMotorOffset("Neck", CFrame.Angles(math.rad(36 * t), 0, 0), lerpAlpha)
			SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(72 * t), 0, math.rad(12 * t)), lerpAlpha)
			SetMotorOffset("RightElbow", CFrame.Angles(math.rad(15 * t), 0, 0), lerpAlpha)
			SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(-48 * t), 0, math.rad(-34 * t)), lerpAlpha)
			SetMotorOffset("LeftHip", CFrame.Angles(math.rad(85 * t), 0, math.rad(-18 * t)), lerpAlpha)
			SetMotorOffset("RightHip", CFrame.Angles(math.rad(65 * t), 0, math.rad(18 * t)), lerpAlpha)
			SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-110 * t), 0, 0), lerpAlpha)
			SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-95 * t), 0, 0), lerpAlpha)

		else
			-- Airborne skydive / flying pose when falling fast
			SetMotorOffset("Root", CFrame.Angles(math.rad(-48), 0, 0), lerpAlpha)
			SetMotorOffset("Waist", CFrame.Angles(math.rad(16), 0, 0), lerpAlpha)
			SetMotorOffset("Neck", CFrame.Angles(math.rad(42), 0, 0), lerpAlpha)
			SetMotorOffset("LeftShoulder", CFrame.Angles(math.rad(-25), 0, math.rad(-55)), lerpAlpha)
			SetMotorOffset("RightShoulder", CFrame.Angles(math.rad(-25), 0, math.rad(55)), lerpAlpha)
			SetMotorOffset("LeftElbow", CFrame.Angles(math.rad(35), 0, 0), lerpAlpha)
			SetMotorOffset("RightElbow", CFrame.Angles(math.rad(35), 0, 0), lerpAlpha)
			SetMotorOffset("LeftHip", CFrame.Angles(math.rad(-18), 0, math.rad(-16)), lerpAlpha)
			SetMotorOffset("RightHip", CFrame.Angles(math.rad(-18), 0, math.rad(16)), lerpAlpha)
			SetMotorOffset("LeftKnee", CFrame.Angles(math.rad(-32), 0, 0), lerpAlpha)
			SetMotorOffset("RightKnee", CFrame.Angles(math.rad(-32), 0, 0), lerpAlpha)
		end
	else
		-- R6 PROCEDURAL POSES (RootJoint, Neck, Left Shoulder, Right Shoulder, Left Hip, Right Hip)
		if State.FlipActive then
			SetMotorOffset("RootJoint", CFrame.Angles(-flipPitch, 0, 0), 0.65)
			SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, math.rad(-110)), lerpAlpha)
			SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, math.rad(110)), lerpAlpha)
			SetMotorOffset("Left Hip", CFrame.Angles(0, 0, math.rad(-85)), lerpAlpha)
			SetMotorOffset("Right Hip", CFrame.Angles(0, 0, math.rad(85)), lerpAlpha)

		elseif state == "Swinging" then
			SetMotorOffset("RootJoint", CFrame.Angles(math.rad(-18), 0, 0), lerpAlpha)
			if State.ActiveHand == "Right" then
				SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, math.rad(155)), lerpAlpha)
				SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, math.rad(35)), lerpAlpha)
			else
				SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, math.rad(-155)), lerpAlpha)
				SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, math.rad(-35)), lerpAlpha)
			end
			SetMotorOffset("Right Hip", CFrame.Angles(0, 0, math.rad(55)), lerpAlpha)
			SetMotorOffset("Left Hip", CFrame.Angles(0, 0, math.rad(-25)), lerpAlpha)

		elseif state == "Hanging" then
			local inv = State.InvertedHang and math.pi or 0
			SetMotorOffset("RootJoint", CFrame.Angles(inv, 0, 0), lerpAlpha)
			SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, math.rad(-155)), lerpAlpha)
			SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, math.rad(155)), lerpAlpha)
			SetMotorOffset("Left Hip", CFrame.Angles(0, 0, math.rad(-30)), lerpAlpha)
			SetMotorOffset("Right Hip", CFrame.Angles(0, 0, math.rad(30)), lerpAlpha)

		elseif state == "WebZipping" then
			SetMotorOffset("RootJoint", CFrame.Angles(math.rad(55), 0, 0), lerpAlpha)
			SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, math.rad(-165)), lerpAlpha)
			SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, math.rad(165)), lerpAlpha)
			SetMotorOffset("Left Hip", CFrame.Angles(0, 0, math.rad(12)), lerpAlpha)
			SetMotorOffset("Right Hip", CFrame.Angles(0, 0, math.rad(-12)), lerpAlpha)

		elseif state == "WallCrawling" then
			State.CrawlCycle += dt * (speed * 0.55)
			local swing = math.sin(State.CrawlCycle) * 0.45
			SetMotorOffset("RootJoint", CFrame.new(0, 0, -0.6) * CFrame.Angles(math.rad(65), 0, 0), lerpAlpha)
			SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, math.rad(-110) + swing), lerpAlpha)
			SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, math.rad(110) + swing), lerpAlpha)
			SetMotorOffset("Left Hip", CFrame.Angles(0, 0, math.rad(-75) - swing), lerpAlpha)
			SetMotorOffset("Right Hip", CFrame.Angles(0, 0, math.rad(75) - swing), lerpAlpha)

		elseif state == "WallRunning" then
			State.RunCycle += dt * 16
			local stride = math.sin(State.RunCycle) * 0.8
			SetMotorOffset("RootJoint", CFrame.Angles(math.rad(16), -State.WallRunSide * math.rad(22), 0), lerpAlpha)
			SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, stride), lerpAlpha)
			SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, stride), lerpAlpha)
			SetMotorOffset("Left Hip", CFrame.Angles(0, 0, -stride), lerpAlpha)
			SetMotorOffset("Right Hip", CFrame.Angles(0, 0, -stride), lerpAlpha)

		elseif state == "ChargingJump" or State.IsChargingJump or State.LandingTimer > 0 then
			local c = State.IsChargingJump and State.ChargeAmount or (State.LandingTimer / CONFIG.LandingRecoveryTime)
			SetMotorOffset("RootJoint", CFrame.new(0, 0, -0.9 * c) * CFrame.Angles(math.rad(25 * c), 0, 0), lerpAlpha)
			SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, math.rad(45 * c)), lerpAlpha)
			SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, math.rad(-45 * c)), lerpAlpha)
			SetMotorOffset("Left Hip", CFrame.Angles(0, 0, math.rad(-68 * c)), lerpAlpha)
			SetMotorOffset("Right Hip", CFrame.Angles(0, 0, math.rad(68 * c)), lerpAlpha)

		else
			SetMotorOffset("RootJoint", CFrame.Angles(math.rad(45), 0, 0), lerpAlpha)
			SetMotorOffset("Left Shoulder", CFrame.Angles(0, 0, math.rad(45)), lerpAlpha)
			SetMotorOffset("Right Shoulder", CFrame.Angles(0, 0, math.rad(-45)), lerpAlpha)
			SetMotorOffset("Left Hip", CFrame.Angles(0, 0, math.rad(20)), lerpAlpha)
			SetMotorOffset("Right Hip", CFrame.Angles(0, 0, math.rad(-20)), lerpAlpha)
		end
	end
end

--------------------------------------------------------------------------------
-- MAIN PHYSICS & STATE LOOP (HEARTBEAT)
--------------------------------------------------------------------------------
local function OnPhysicsStep(dt: number)
	local root = CharRefs.RootPart
	local hum = CharRefs.Humanoid
	if not root or not hum or hum.Health <= 0 then
		return
	end

	local mass = GetCharacterMass()
	local gravity = Workspace.Gravity
	local vel = root.AssemblyLinearVelocity
	local grounded = hum.FloorMaterial ~= Enum.Material.Air

	-- Update target reticle continuously
	local candPos, candNorm, candDist = FindBestWebAnchor(State.ShooterMode)
	State.CandidateTarget = candPos
	State.CandidateNormal = candNorm
	State.CandidateDistance = candDist
	if CharRefs.ReticlePart and CharRefs.ReticleGui then
		if candPos and State.Current ~= "WebZipping" then
			CharRefs.ReticlePart.Position = candPos
			CharRefs.ReticleGui.Enabled = true
		else
			CharRefs.ReticleGui.Enabled = false
		end
	end

	-- Speed trail activation at high velocity
	if CharRefs.SpeedTrail then
		CharRefs.SpeedTrail.Enabled = (vel.Magnitude > 58)
	end

	-- Animate initial web wave oscillation
	if State.WebWaveTimer > 0 then
		State.WebWaveTimer = math.max(0, State.WebWaveTimer - dt)
		local wave = math.sin(State.WebWaveTimer * 45) * (State.WebWaveTimer * 18)
		if CharRefs.BeamCoreA then
			CharRefs.BeamCoreA.CurveSize0 = wave
			CharRefs.BeamCoreA.CurveSize1 = -wave
		end
		if CharRefs.BeamCoreB then
			CharRefs.BeamCoreB.CurveSize0 = -wave
			CharRefs.BeamCoreB.CurveSize1 = wave
		end
	else
		if CharRefs.BeamCoreA then
			CharRefs.BeamCoreA.CurveSize0 = 0
			CharRefs.BeamCoreA.CurveSize1 = 0
		end
		if CharRefs.BeamCoreB then
			CharRefs.BeamCoreB.CurveSize0 = 0
			CharRefs.BeamCoreB.CurveSize1 = 0
		end
	end

	-- Charge Jump accumulator
	if State.IsChargingJump then
		State.ChargeAmount = math.clamp(State.ChargeAmount + dt / CONFIG.SuperJumpMaxChargeTime, 0, 1)
	end

	----------------------------------------------------------------------------
	-- STATE 1: SWINGING
	----------------------------------------------------------------------------
	if State.Current == "Swinging" then
		local anchorPos = State.SwingAnchorPos
		if not anchorPos or not CharRefs.RopeConstraint or not CharRefs.VectorForce then
			EnterFreeRoam(true)
			return
		end

		local toAnchor = anchorPos - root.Position
		local dist = toAnchor.Magnitude
		local ropeDir = (dist > 0.01) and (toAnchor / dist) or Vector3.yAxis

		-- Automatically reel up slightly if very close to ground while swinging fast
		local rayParams = BuildRaycastParams()
		local groundCheck = Workspace:Raycast(root.Position, Vector3.new(0, -7, 0), rayParams)
		if IsValidSurfaceHit(groundCheck) and State.SwingLength > CONFIG.MinSwingRange + 4 then
			State.SwingLength = math.max(CONFIG.MinSwingRange, State.SwingLength - CONFIG.SwingReelSpeed * 1.4 * dt)
		end

		-- Manual reel in / out with Space (climb web) or LeftCtrl (lower web)
		if UserInputService:IsKeyDown(Enum.KeyCode.R) then
			State.SwingLength = math.max(CONFIG.MinSwingRange, State.SwingLength - CONFIG.SwingReelSpeed * dt)
		elseif UserInputService:IsKeyDown(Enum.KeyCode.F) then
			State.SwingLength = math.min(CONFIG.MaxSwingRange, State.SwingLength + CONFIG.SwingReelSpeed * dt)
		end
		CharRefs.RopeConstraint.Length = State.SwingLength

		-- Directional swing pumping (Forward momentum + Left/Right carving)
		local moveInput = hum.MoveDirection
		local thrust = Vector3.zero
		if moveInput.Magnitude > 0.05 then
			-- Project movement onto plane perpendicular to rope so player pumps the pendulum
			local tangentMove = moveInput - ropeDir * moveInput:Dot(ropeDir)
			if tangentMove.Magnitude > 0.01 then
				tangentMove = tangentMove.Unit
				thrust += tangentMove * CONFIG.SwingForwardForce
			end
		end

		-- Extra gentle assist when descending into the bottom of the arc
		if vel.Y < 0 and vel.Magnitude < 95 then
			local camFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
			if camFlat.Magnitude > 0.05 then
				thrust += camFlat.Unit * (CONFIG.SwingForwardForce * 0.45)
			end
		end

		CharRefs.VectorForce.Force = thrust

		-- Clamp extreme velocity
		if vel.Magnitude > CONFIG.MaxAirSpeed then
			root.AssemblyLinearVelocity = vel.Unit * CONFIG.MaxAirSpeed
		end

	----------------------------------------------------------------------------
	-- STATE 2: WEB HANGING
	----------------------------------------------------------------------------
	elseif State.Current == "Hanging" then
		local anchorPos = State.SwingAnchorPos
		if not anchorPos or not CharRefs.RopeConstraint or not CharRefs.VectorForce then
			EnterFreeRoam(true)
			return
		end

		-- Climb up or lower down the web using W/S or thumbstick forward/back
		local camLook = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
		camLook = (camLook.Magnitude > 0.05) and camLook.Unit or root.CFrame.LookVector
		local camRight = camLook:Cross(Vector3.yAxis).Unit

		local forwardInput = hum.MoveDirection:Dot(camLook)
		local sideInput = hum.MoveDirection:Dot(camRight)

		if math.abs(forwardInput) > 0.15 then
			State.SwingLength = math.clamp(
				State.SwingLength - forwardInput * CONFIG.HangClimbSpeed * dt,
				CONFIG.MinHangLength,
				CONFIG.MaxHangLength
			)
			CharRefs.RopeConstraint.Length = State.SwingLength
		end

		-- Gentle pendulum sway + air damping
		local swayForce = camRight * (sideInput * CONFIG.HangSwayForce) - vel * (mass * 1.4)
		CharRefs.VectorForce.Force = swayForce

		if CharRefs.AlignOrientation then
			CharRefs.AlignOrientation.CFrame = CFrame.lookAt(root.Position, root.Position + camLook)
		end

	----------------------------------------------------------------------------
	-- STATE 3: WEB ZIPPING
	----------------------------------------------------------------------------
	elseif State.Current == "WebZipping" then
		local targetPos = State.ZipTargetPos
		if not targetPos or not CharRefs.LinearVelocity or not CharRefs.AlignOrientation then
			EnterFreeRoam(true)
			return
		end

		local toTarget = targetPos - root.Position
		local dist = toTarget.Magnitude
		local elapsed = os.clock() - State.ZipStartTime

		if dist <= CONFIG.ZipArrivalDistance or elapsed > 2.2 then
			-- Vault smoothly over the ledge/target preserving momentum!
			local dir = (dist > 0.01) and (toTarget / dist) or root.CFrame.LookVector
			local flatDir = Vector3.new(dir.X, 0, dir.Z)
			flatDir = (flatDir.Magnitude > 0.05) and flatDir.Unit or root.CFrame.LookVector

			EnterFreeRoam(false)
			root.AssemblyLinearVelocity = flatDir * CONFIG.ZipVaultForwardBoost + Vector3.yAxis * CONFIG.ZipVaultUpBoost
			TriggerFlip(1)
			SafePlaySound("JumpBoost", 1.05, 1.18)
			return
		end

		local dir = toTarget / dist
		-- Smooth ease-in acceleration
		local accelFactor = math.clamp(elapsed / 0.16, 0.45, 1.0)
		CharRefs.LinearVelocity.VectorVelocity = dir * (CONFIG.ZipPullSpeed * accelFactor)
		CharRefs.AlignOrientation.CFrame = CFrame.lookAt(root.Position, targetPos)

	----------------------------------------------------------------------------
	-- STATE 4: WALL & CEILING CRAWLING
	----------------------------------------------------------------------------
	elseif State.Current == "WallCrawling" then
		if not CharRefs.VectorForce or not CharRefs.LinearVelocity or not CharRefs.AlignOrientation then
			EnterFreeRoam(false)
			return
		end

		-- Cancel gravity completely while adhering to walls/ceilings
		CharRefs.VectorForce.Force = Vector3.new(0, mass * gravity, 0)

		-- Probe surface underneath/ahead of character for 360° wrapping (walls <-> ceilings <-> floors)
		local rayParams = BuildRaycastParams()
		local camCF = Camera.CFrame
		local camLook = camCF.LookVector
		local camRight = camCF.RightVector

		-- Project camera directions onto the current crawl surface tangent plane
		local surfNormal = State.WallNormal
		local tangentForward = camLook - surfNormal * camLook:Dot(surfNormal)
		if tangentForward.Magnitude < 0.05 then
			tangentForward = root.CFrame.LookVector - surfNormal * root.CFrame.LookVector:Dot(surfNormal)
		end
		if tangentForward.Magnitude < 0.05 then
			tangentForward = surfNormal:Cross(Vector3.xAxis)
			if tangentForward.Magnitude < 0.05 then
				tangentForward = surfNormal:Cross(Vector3.zAxis)
			end
		end
		tangentForward = tangentForward.Unit
		local tangentRight = tangentForward:Cross(surfNormal).Unit

		-- Convert Roblox MoveDirection (which is in world XZ) into surface-relative movement
		local rawMove = hum.MoveDirection
		local forwardAmt = rawMove:Dot(Vector3.new(camLook.X, 0, camLook.Z).Unit)
		local rightAmt = rawMove:Dot(Vector3.new(camRight.X, 0, camRight.Z).Unit)
		if rawMove.Magnitude < 0.05 then
			forwardAmt = 0
			rightAmt = 0
		end

		local crawlDir = tangentForward * forwardAmt + tangentRight * rightAmt
		if crawlDir.Magnitude > 1 then
			crawlDir = crawlDir.Unit
		end

		-- Probe ahead (concave corner: floor->wall or wall->ceiling) and down-wrap (convex edge: wall->roof)
		local probeHit: RaycastResult? = nil
		if crawlDir.Magnitude > 0.1 then
			local aheadHit = Workspace:Raycast(root.Position, crawlDir * 3.8, rayParams)
			if IsValidSurfaceHit(aheadHit) then
				probeHit = aheadHit
			end
		end

		if not probeHit then
			local downHit = Workspace:Raycast(root.Position, -surfNormal * CONFIG.CrawlProbeDistance, rayParams)
			if IsValidSurfaceHit(downHit) then
				probeHit = downHit
			elseif crawlDir.Magnitude > 0.1 then
				-- Convex edge wrap probe around corners/rooftops
				local wrapOrigin = root.Position + crawlDir * 2.2 - surfNormal * 2.2
				local wrapHit = Workspace:Raycast(wrapOrigin, -crawlDir * 4.5, rayParams)
				if IsValidSurfaceHit(wrapHit) then
					probeHit = wrapHit
				end
			end
		end

		if not probeHit then
			-- Lost contact with surface -> detach smoothly
			DetachWallCrawl(false)
			return
		end

		-- Smoothly update surface normal and maintain exact standoff distance
		State.WallNormal = State.WallNormal:Lerp(probeHit.Normal, math.clamp(dt * 18, 0, 1)).Unit
		local targetPos = probeHit.Position + State.WallNormal * CONFIG.WallStandoff
		local posCorrection = (targetPos - root.Position) * 14

		local desiredSpeed = State.IsChargingJump and 0 or CONFIG.CrawlSpeed
		CharRefs.LinearVelocity.VectorVelocity = crawlDir * desiredSpeed + posCorrection

		-- Align character body so UpVector = WallNormal and LookVector = crawl direction
		local faceDir = (crawlDir.Magnitude > 0.1) and crawlDir.Unit or tangentForward
		-- Orthonormalize faceDir against WallNormal
		local orthoRight = faceDir:Cross(State.WallNormal)
		if orthoRight.Magnitude > 0.01 then
			orthoRight = orthoRight.Unit
			local orthoLook = State.WallNormal:Cross(orthoRight).Unit
			CharRefs.AlignOrientation.CFrame = CFrame.fromMatrix(root.Position, orthoRight, State.WallNormal, -orthoLook)
		end

	----------------------------------------------------------------------------
	-- STATE 5: WALL RUNNING
	----------------------------------------------------------------------------
	elseif State.Current == "WallRunning" then
		if not CharRefs.VectorForce or not CharRefs.LinearVelocity or not CharRefs.AlignOrientation then
			EnterFreeRoam(true)
			return
		end

		State.WallRunTimer += dt
		local rayParams = BuildRaycastParams()
		local wallProbe = Workspace:Raycast(root.Position, -State.WallNormal * 5.0, rayParams)

		if not IsValidSurfaceHit(wallProbe) or not wallProbe or math.abs(wallProbe.Normal.Y) >= 0.32 then
			-- Reached end of wall -> smooth vault off edge
			EnterFreeRoam(true)
			return
		end

		State.WallNormal = wallProbe.Normal
		local tangent = State.WallNormal:Cross(Vector3.yAxis).Unit
		if tangent:Dot(root.CFrame.LookVector) < 0 then
			tangent = -tangent
		end

		-- If player slows down or stops pressing forward, transition seamlessly into Wall Crawling!
		if hum.MoveDirection.Magnitude < 0.12 then
			StartWallCrawl(wallProbe)
			return
		end

		-- Partial anti-gravity lift with slight upward arc at start, gentle descent later
		CharRefs.VectorForce.Force = Vector3.new(0, mass * gravity * (1 - CONFIG.WallRunGravityScale), 0)

		local targetPos = wallProbe.Position + State.WallNormal * CONFIG.WallStandoff
		local standoffCorrection = (targetPos - root.Position) * 14
		local verticalArc = math.max(-14, CONFIG.WallRunUpwardLift - State.WallRunTimer * 9.5)

		CharRefs.LinearVelocity.VectorVelocity = tangent * CONFIG.WallRunSpeed
			+ Vector3.new(0, verticalArc, 0)
			+ standoffCorrection

		CharRefs.AlignOrientation.CFrame = CFrame.lookAt(root.Position, root.Position + tangent, Vector3.yAxis)

	----------------------------------------------------------------------------
	-- STATE 6: FREE ROAM & CHARGING JUMP
	----------------------------------------------------------------------------
	else
		-- Check automatic entry into Wall Running when airborne near a vertical wall
		if not grounded and vel.Y > -38 then
			local wallHit, side = CheckWallRunCandidate()
			if wallHit then
				StartWallRun(wallHit, side)
				return
			end
		end

		-- Airborne directional steering (Super Jump & high-altitude control)
		if not grounded and hum.MoveDirection.Magnitude > 0.1 then
			if CharRefs.VectorForce then
				CharRefs.VectorForce.Enabled = true
				CharRefs.VectorForce.Force = hum.MoveDirection.Unit * CONFIG.AirControlForce
			end
		else
			if CharRefs.VectorForce then
				CharRefs.VectorForce.Enabled = false
				CharRefs.VectorForce.Force = Vector3.zero
			end
		end

		-- Heavy landing detection -> Superhero 3-point landing crouch
		if grounded and State.LastVerticalSpeed < -CONFIG.HeavyLandingSpeed then
			State.LandingTimer = CONFIG.LandingRecoveryTime
			State.FlipActive = false
			SpawnImpactRing(root.Position - Vector3.new(0, 2.8, 0), Vector3.yAxis, Color3.fromRGB(230, 235, 245), 7.5)
			SafePlaySound("LandHeavy", 0.92, 1.05)
		end
	end

	State.LastVerticalSpeed = vel.Y
end

--------------------------------------------------------------------------------
-- UI / HUD & MOBILE CONTROLS (SPIDER-MAN THEME, NON-OBSTRUCTIVE)
--------------------------------------------------------------------------------
local function UpdateHudDisplay()
	if not HudRefs.Gui then
		return
	end

	local stateLabels: { [MovementState]: string } = {
		FreeRoam = "FREE ROAM",
		Swinging = "WEB SWINGING",
		Hanging = "WEB HANGING",
		WallCrawling = "WALL CRAWLING",
		WallRunning = "WALL RUNNING",
		WebZipping = "WEB ZIPPING",
		ChargingJump = "CHARGING SUPER JUMP",
	}

	if HudRefs.StateLabel then
		HudRefs.StateLabel.Text = stateLabels[State.Current] or "ACTIVE"
	end

	if HudRefs.ModeButton then
		local isSwing = (State.ShooterMode == "Swing")
		HudRefs.ModeButton.Text = isSwing and "SHOOTER: SWING" or "SHOOTER: ZIP"
		HudRefs.ModeButton.BackgroundColor3 = isSwing
			and Color3.fromRGB(196, 24, 38)
			or Color3.fromRGB(22, 112, 214)
	end

	if HudRefs.SpeedLabel and CharRefs.RootPart then
		local spd = math.floor(CharRefs.RootPart.AssemblyLinearVelocity.Magnitude)
		HudRefs.SpeedLabel.Text = tostring(spd) .. " STUDS/S"
	end

	if HudRefs.ChargeBarBg and HudRefs.ChargeBarFill then
		HudRefs.ChargeBarBg.Visible = State.IsChargingJump
		HudRefs.ChargeBarFill.Size = UDim2.fromScale(math.clamp(State.ChargeAmount, 0.02, 1), 1)
	end

	-- Highlight active state buttons
	local crawlBtn = HudRefs.Buttons["CRAWL"]
	if crawlBtn then
		crawlBtn.BackgroundColor3 = (State.Current == "WallCrawling")
			and Color3.fromRGB(24, 158, 92)
			or Color3.fromRGB(18, 28, 48)
	end

	local swingBtn = HudRefs.Buttons["SWING"]
	if swingBtn then
		swingBtn.BackgroundColor3 = (State.Current == "Swinging")
			and Color3.fromRGB(220, 32, 46)
			or Color3.fromRGB(18, 28, 48)
	end
end

local function CreateSpiderHud()
	if HudRefs.Gui then
		HudRefs.Gui:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SpiderManMovementHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = PlayerGui
	HudRefs.Gui = gui

	-- Top Status Bar (Compact, non-intrusive)
	local topFrame = Instance.new("Frame")
	topFrame.Name = "TopStatus"
	topFrame.AnchorPoint = Vector2.new(0.5, 0)
	topFrame.Position = UDim2.new(0.5, 0, 0, 12)
	topFrame.Size = UDim2.fromOffset(330, 44)
	topFrame.BackgroundColor3 = Color3.fromRGB(13, 20, 36)
	topFrame.BackgroundTransparency = 0.22
	topFrame.BorderSizePixel = 0
	topFrame.Parent = gui

	local topCorner = Instance.new("UICorner")
	topCorner.CornerRadius = UDim.new(0, 12)
	topCorner.Parent = topFrame

	local topStroke = Instance.new("UIStroke")
	topStroke.Color = Color3.fromRGB(215, 32, 47)
	topStroke.Thickness = 1.6
	topStroke.Parent = topFrame

	local stateLabel = Instance.new("TextLabel")
	stateLabel.Name = "StateLabel"
	stateLabel.Position = UDim2.fromOffset(12, 4)
	stateLabel.Size = UDim2.fromOffset(175, 20)
	stateLabel.BackgroundTransparency = 1
	stateLabel.Font = Enum.Font.GothamBlack
	stateLabel.TextSize = 13
	stateLabel.TextXAlignment = Enum.TextXAlignment.Left
	stateLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	stateLabel.Text = "FREE ROAM"
	stateLabel.Parent = topFrame
	HudRefs.StateLabel = stateLabel

	local speedLabel = Instance.new("TextLabel")
	speedLabel.Name = "SpeedLabel"
	speedLabel.Position = UDim2.fromOffset(12, 23)
	speedLabel.Size = UDim2.fromOffset(175, 16)
	speedLabel.BackgroundTransparency = 1
	speedLabel.Font = Enum.Font.GothamMedium
	speedLabel.TextSize = 11
	speedLabel.TextXAlignment = Enum.TextXAlignment.Left
	speedLabel.TextColor3 = Color3.fromRGB(165, 195, 235)
	speedLabel.Text = "0 STUDS/S"
	speedLabel.Parent = topFrame
	HudRefs.SpeedLabel = speedLabel

	local modeBtn = Instance.new("TextButton")
	modeBtn.Name = "ModeToggle"
	modeBtn.AnchorPoint = Vector2.new(1, 0.5)
	modeBtn.Position = UDim2.new(1, -8, 0.5, 0)
	modeBtn.Size = UDim2.fromOffset(126, 30)
	modeBtn.BackgroundColor3 = Color3.fromRGB(196, 24, 38)
	modeBtn.Font = Enum.Font.GothamBold
	modeBtn.TextSize = 11
	modeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	modeBtn.Text = "SHOOTER: SWING"
	modeBtn.AutoButtonColor = true
	modeBtn.Parent = topFrame
	HudRefs.ModeButton = modeBtn

	local modeCorner = Instance.new("UICorner")
	modeCorner.CornerRadius = UDim.new(0, 8)
	modeCorner.Parent = modeBtn

	modeBtn.Activated:Connect(function()
		State.ShooterMode = (State.ShooterMode == "Swing") and "Zip" or "Swing"
		SafePlaySound("WebShoot", 1.2, 1.3)
	end)

	-- Super Jump Charge Bar (Center-bottom above thumbstick zone)
	local chargeBg = Instance.new("Frame")
	chargeBg.Name = "SuperJumpCharge"
	chargeBg.AnchorPoint = Vector2.new(0.5, 1)
	chargeBg.Position = UDim2.new(0.5, 0, 1, -24)
	chargeBg.Size = UDim2.fromOffset(210, 12)
	chargeBg.BackgroundColor3 = Color3.fromRGB(15, 22, 38)
	chargeBg.BackgroundTransparency = 0.2
	chargeBg.Visible = false
	chargeBg.Parent = gui
	HudRefs.ChargeBarBg = chargeBg

	local chargeCorner = Instance.new("UICorner")
	chargeCorner.CornerRadius = UDim.new(1, 0)
	chargeCorner.Parent = chargeBg

	local chargeFill = Instance.new("Frame")
	chargeFill.Name = "Fill"
	chargeFill.Size = UDim2.fromScale(0.1, 1)
	chargeFill.BackgroundColor3 = Color3.fromRGB(235, 38, 52)
	chargeFill.BorderSizePixel = 0
	chargeFill.Parent = chargeBg
	HudRefs.ChargeBarFill = chargeFill

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = chargeFill

	-- Mobile Action Cluster (Bottom-Right ONLY — leaves Bottom-Left joystick 100% clear)
	local controlContainer = Instance.new("Frame")
	controlContainer.Name = "MobileActionCluster"
	controlContainer.AnchorPoint = Vector2.new(1, 1)
	controlContainer.Position = UDim2.new(1, -18, 1, -18)
	controlContainer.Size = UDim2.fromOffset(235, 215)
	controlContainer.BackgroundTransparency = 1
	controlContainer.Parent = gui

	local function MakeActionButton(
		name: string,
		labelText: string,
		pos: UDim2,
		size: UDim2,
		bgColor: Color3,
		strokeColor: Color3
	): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Position = pos
		btn.Size = size
		btn.BackgroundColor3 = bgColor
		btn.BackgroundTransparency = 0.16
		btn.Font = Enum.Font.GothamBlack
		btn.TextSize = 13
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Text = labelText
		btn.AutoButtonColor = false
		btn.Parent = controlContainer

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = btn

		local stroke = Instance.new("UIStroke")
		stroke.Color = strokeColor
		stroke.Thickness = 2
		stroke.Parent = btn

		-- Touch visual press feedback
		btn.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				btn.BackgroundTransparency = 0.02
			end
		end)
		btn.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				btn.BackgroundTransparency = 0.16
			end
		end)

		HudRefs.Buttons[name] = btn
		return btn
	end

	local redPrimary = Color3.fromRGB(204, 24, 38)
	local navyDark = Color3.fromRGB(18, 28, 48)
	local blueAccent = Color3.fromRGB(24, 108, 206)
	local whiteStroke = Color3.fromRGB(235, 242, 255)
	local redStroke = Color3.fromRGB(235, 45, 62)

	-- Primary WEB button (uses active ShooterMode: Swing or Zip)
	local webBtn = MakeActionButton(
		"WEB",
		"WEB",
		UDim2.fromOffset(155, 135),
		UDim2.fromOffset(74, 74),
		redPrimary,
		whiteStroke
	)

	-- SWING button (dedicated Web Swing / switch anchor)
	local swingBtn = MakeActionButton(
		"SWING",
		"SWING",
		UDim2.fromOffset(162, 62),
		UDim2.fromOffset(64, 64),
		navyDark,
		redStroke
	)

	-- ZIP button (dedicated Web Zip)
	local zipBtn = MakeActionButton(
		"ZIP",
		"ZIP",
		UDim2.fromOffset(86, 78),
		UDim2.fromOffset(62, 62),
		blueAccent,
		whiteStroke
	)

	-- RELEASE button (release swing / hang / zip / crawl)
	local releaseBtn = MakeActionButton(
		"RELEASE",
		"RELEASE",
		UDim2.fromOffset(82, 148),
		UDim2.fromOffset(64, 60),
		navyDark,
		whiteStroke
	)

	-- CRAWL button (toggle wall & ceiling crawling)
	local crawlBtn = MakeActionButton(
		"CRAWL",
		"CRAWL",
		UDim2.fromOffset(12, 148),
		UDim2.fromOffset(62, 60),
		navyDark,
		redStroke
	)

	-- JUMP button (tap = acrobatic/wall jump, hold = Super Jump charge!)
	local jumpBtn = MakeActionButton(
		"JUMP",
		"JUMP",
		UDim2.fromOffset(14, 78),
		UDim2.fromOffset(62, 62),
		navyDark,
		whiteStroke
	)

	-- Wire Touch & Click Actions
	webBtn.Activated:Connect(function()
		if State.ShooterMode == "Swing" then
			StartWebSwing()
		else
			StartWebZip()
		end
	end)

	swingBtn.Activated:Connect(function()
		StartWebSwing()
	end)

	zipBtn.Activated:Connect(function()
		StartWebZip()
	end)

	releaseBtn.Activated:Connect(function()
		if State.Current == "Swinging" then
			ReleaseWebSwing(false)
		elseif State.Current == "WallCrawling" then
			DetachWallCrawl(false)
		elseif State.Current ~= "FreeRoam" then
			EnterFreeRoam(true)
		end
	end)

	crawlBtn.Activated:Connect(function()
		if State.Current == "WallCrawling" then
			DetachWallCrawl(false)
		else
			StartWallCrawl(nil)
		end
	end)

	jumpBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if State.Current == "Swinging" then
				ReleaseWebSwing(true)
			elseif State.Current == "Hanging" then
				EnterFreeRoam(true)
				if CharRefs.RootPart then
					CharRefs.RootPart.AssemblyLinearVelocity += Vector3.new(0, 34, 0)
				end
				TriggerFlip(1)
			elseif State.Current == "WallRunning" then
				PerformWallJump()
			else
				BeginSuperJumpCharge()
			end
		end
	end)

	jumpBtn.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if State.IsChargingJump then
				ReleaseSuperJump()
			end
		end
	end)
end

--------------------------------------------------------------------------------
-- PC KEYBOARD & MOUSE INPUT BINDINGS
--------------------------------------------------------------------------------
local function BindDesktopInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end

		local key = input.KeyCode
		local uType = input.UserInputType

		-- Left Click or E: Active Web Shooter Mode (Swing or Zip)
		if uType == Enum.UserInputType.MouseButton1 or key == Enum.KeyCode.E then
			if State.ShooterMode == "Swing" then
				StartWebSwing()
			else
				StartWebZip()
			end

		-- Right Click or Q: Dedicated Web Zip
		elseif uType == Enum.UserInputType.MouseButton2 or key == Enum.KeyCode.Q then
			StartWebZip()

		-- H: Web Hang (or toggle Inverted Hang if already hanging)
		elseif key == Enum.KeyCode.H then
			if State.Current == "Hanging" then
				State.InvertedHang = not State.InvertedHang
			else
				StartWebHang()
			end

		-- C: Toggle Wall / Ceiling Crawling
		elseif key == Enum.KeyCode.C then
			if State.Current == "WallCrawling" then
				DetachWallCrawl(false)
			else
				StartWallCrawl(nil)
			end

		-- X: Release current web / state immediately
		elseif key == Enum.KeyCode.X then
			if State.Current == "Swinging" then
				ReleaseWebSwing(false)
			elseif State.Current == "WallCrawling" then
				DetachWallCrawl(false)
			elseif State.Current ~= "FreeRoam" then
				EnterFreeRoam(true)
			end

		-- LeftControl or Z: Charge Super Jump
		elseif key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.Z then
			BeginSuperJumpCharge()

		-- Space: Context-sensitive Jump / Swing Release Boost / Wall Jump / Flip
		elseif key == Enum.KeyCode.Space then
			if State.Current == "Swinging" then
				ReleaseWebSwing(true)
			elseif State.Current == "Hanging" then
				EnterFreeRoam(true)
				if CharRefs.RootPart then
					CharRefs.RootPart.AssemblyLinearVelocity += Vector3.new(0, 35, 0)
				end
				TriggerFlip(1)
			elseif State.Current == "WallRunning" then
				PerformWallJump()
			elseif State.Current == "WallCrawling" then
				DetachWallCrawl(true)
			else
				local hum = CharRefs.Humanoid
				if hum and hum.FloorMaterial == Enum.Material.Air and not State.FlipActive then
					-- Mid-air acrobatic flip (S held = backflip, otherwise frontflip)
					local backflip = UserInputService:IsKeyDown(Enum.KeyCode.S)
					TriggerFlip(backflip and -1 or 1)
				end
			end

		-- 1 / 2: Switch Web Shooter Modes
		elseif key == Enum.KeyCode.One then
			State.ShooterMode = "Swing"
		elseif key == Enum.KeyCode.Two then
			State.ShooterMode = "Zip"
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		local key = input.KeyCode
		if key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.Z then
			if State.IsChargingJump then
				ReleaseSuperJump()
			end
		end
	end)
end

--------------------------------------------------------------------------------
-- CHARACTER SETUP & CLEANUP (RESPAWN SAFE)
--------------------------------------------------------------------------------
local function CleanupCharacter()
	for _, conn in ipairs(CharRefs.Connections) do
		conn:Disconnect()
	end
	table.clear(CharRefs.Connections)

	if CharRefs.AnchorPartA then
		CharRefs.AnchorPartA:Destroy()
		CharRefs.AnchorPartA = nil
	end
	if CharRefs.AnchorPartB then
		CharRefs.AnchorPartB:Destroy()
		CharRefs.AnchorPartB = nil
	end
	if CharRefs.ReticlePart then
		CharRefs.ReticlePart:Destroy()
		CharRefs.ReticlePart = nil
	end

	table.clear(CharRefs.Sounds)
	table.clear(CharRefs.Motors)
	table.clear(CharRefs.OriginalC0)

	State.Current = "FreeRoam"
	State.SwingAnchorPos = nil
	State.ZipTargetPos = nil
	State.IsChargingJump = false
	State.ChargeAmount = 0
	State.FlipActive = false
end

local function SetupCharacter(character: Model)
	CleanupCharacter()

	local hum = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart

	CharRefs.Character = character
	CharRefs.Humanoid = hum
	CharRefs.RootPart = root
	CharRefs.IsR15 = (hum.RigType == Enum.HumanoidRigType.R15)

	CacheCharacterMotors(character)

	-- Locate Left & Right Hands (supports both R15 and R6)
	local rightHand: BasePart?
	local leftHand: BasePart?
	local handOffset = Vector3.zero

	if CharRefs.IsR15 then
		rightHand = (character:FindFirstChild("RightHand") or character:FindFirstChild("RightLowerArm") or character:FindFirstChild("RightUpperArm")) :: BasePart?
		leftHand = (character:FindFirstChild("LeftHand") or character:FindFirstChild("LeftLowerArm") or character:FindFirstChild("LeftUpperArm")) :: BasePart?
	else
		rightHand = character:FindFirstChild("Right Arm") :: BasePart?
		leftHand = character:FindFirstChild("Left Arm") :: BasePart?
		handOffset = Vector3.new(0, -0.9, 0)
	end

	CharRefs.RightHand = rightHand or root
	CharRefs.LeftHand = leftHand or root

	local rAtt = Instance.new("Attachment")
	rAtt.Name = "SpiderWebHandR"
	rAtt.Position = handOffset
	rAtt.Parent = CharRefs.RightHand
	CharRefs.RightHandAtt = rAtt

	local lAtt = Instance.new("Attachment")
	lAtt.Name = "SpiderWebHandL"
	lAtt.Position = handOffset
	lAtt.Parent = CharRefs.LeftHand
	CharRefs.LeftHandAtt = lAtt

	local rootAtt = Instance.new("Attachment")
	rootAtt.Name = "SpiderRootAtt"
	rootAtt.Parent = root
	CharRefs.RootAtt = rootAtt

	-- Wrist web-shooter burst particles
	local function CreateWristEmitter(parentAtt: Attachment): ParticleEmitter
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(0.18, 0.3)
		emitter.Speed = NumberRange.new(6, 14)
		emitter.SpreadAngle = Vector2.new(35, 35)
		emitter.Rate = 0
		emitter.Parent = parentAtt
		return emitter
	end

	CharRefs.MuzzleEmitterR = CreateWristEmitter(rAtt)
	CharRefs.MuzzleEmitterL = CreateWristEmitter(lAtt)

	-- High-speed acrobatic trail
	local trailTop = Instance.new("Attachment")
	trailTop.Position = Vector3.new(0, 1.5, 0)
	trailTop.Parent = root
	local trailBot = Instance.new("Attachment")
	trailBot.Position = Vector3.new(0, -1.5, 0)
	trailBot.Parent = root

	local trail = Instance.new("Trail")
	trail.Attachment0 = trailTop
	trail.Attachment1 = trailBot
	trail.Lifetime = 0.24
	trail.MinLength = 0.1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(185, 215, 255))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Enabled = false
	trail.Parent = root
	CharRefs.SpeedTrail = trail

	-- Pooled World Anchor Parts for Web Constraints & Beams
	local function CreateAnchor(name: string): (BasePart, Attachment)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(0.2, 0.2, 0.2)
		part.Parent = Workspace

		local att = Instance.new("Attachment")
		att.Name = name .. "Att"
		att.Parent = part
		return part, att
	end

	CharRefs.AnchorPartA, CharRefs.AnchorAttA = CreateAnchor("SpiderWebAnchorA")
	CharRefs.AnchorPartB, CharRefs.AnchorAttB = CreateAnchor("SpiderWebAnchorB")

	-- Pooled Physics Constraints
	local rope = Instance.new("RopeConstraint")
	rope.Name = "SpiderWebRope"
	rope.Visible = false
	rope.Restitution = 0.15
	rope.Enabled = false
	rope.Parent = root
	CharRefs.RopeConstraint = rope

	local vecForce = Instance.new("VectorForce")
	vecForce.Name = "SpiderVectorForce"
	vecForce.Attachment0 = rootAtt
	vecForce.RelativeTo = Enum.ActuatorRelativeTo.World
	vecForce.ApplyAtCenterOfMass = true
	vecForce.Force = Vector3.zero
	vecForce.Enabled = false
	vecForce.Parent = root
	CharRefs.VectorForce = vecForce

	local alignOri = Instance.new("AlignOrientation")
	alignOri.Name = "SpiderAlignOrientation"
	alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOri.Attachment0 = rootAtt
	alignOri.RigidityEnabled = false
	alignOri.MaxTorque = 40000
	alignOri.Responsiveness = 30
	alignOri.Enabled = false
	alignOri.Parent = root
	CharRefs.AlignOrientation = alignOri

	local linVel = Instance.new("LinearVelocity")
	linVel.Name = "SpiderLinearVelocity"
	linVel.Attachment0 = rootAtt
	linVel.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	linVel.RelativeTo = Enum.ActuatorRelativeTo.World
	linVel.MaxForce = 45000
	linVel.VectorVelocity = Vector3.zero
	linVel.Enabled = false
	linVel.Parent = root
	CharRefs.LinearVelocity = linVel

	-- Pooled White Web Beams (Core + Outer Glow)
	local function CreateWebBeams(namePrefix: string): (Beam, Beam)
		local core = Instance.new("Beam")
		core.Name = namePrefix .. "Core"
		core.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		core.Width0 = 0.14
		core.Width1 = 0.16
		core.FaceCamera = true
		core.LightEmission = 0.35
		core.Segments = 16
		core.Transparency = NumberSequence.new(0.05)
		core.Enabled = false
		core.Parent = root

		local glow = Instance.new("Beam")
		glow.Name = namePrefix .. "Glow"
		glow.Color = ColorSequence.new(Color3.fromRGB(215, 232, 255))
		glow.Width0 = 0.34
		glow.Width1 = 0.38
		glow.FaceCamera = true
		glow.LightEmission = 0.5
		glow.Segments = 16
		glow.Transparency = NumberSequence.new(0.68)
		glow.Enabled = false
		glow.Parent = root

		return core, glow
	end

	CharRefs.BeamCoreA, CharRefs.BeamGlowA = CreateWebBeams("SpiderBeamA")
	CharRefs.BeamCoreB, CharRefs.BeamGlowB = CreateWebBeams("SpiderBeamB")

	-- Pooled 3D Target Reticle
	local retPart = Instance.new("Part")
	retPart.Name = "SpiderTargetReticle"
	retPart.Anchored = true
	retPart.CanCollide = false
	retPart.CanQuery = false
	retPart.CanTouch = false
	retPart.Transparency = 1
	retPart.Size = Vector3.new(0.2, 0.2, 0.2)
	retPart.Parent = Workspace
	CharRefs.ReticlePart = retPart

	local retGui = Instance.new("BillboardGui")
	retGui.Size = UDim2.fromOffset(26, 26)
	retGui.AlwaysOnTop = true
	retGui.Enabled = false
	retGui.Parent = retPart
	CharRefs.ReticleGui = retGui

	local retRing = Instance.new("Frame")
	retRing.Size = UDim2.fromScale(1, 1)
	retRing.BackgroundTransparency = 1
	retRing.Parent = retGui

	local retCorner = Instance.new("UICorner")
	retCorner.CornerRadius = UDim.new(1, 0)
	retCorner.Parent = retRing

	local retStroke = Instance.new("UIStroke")
	retStroke.Color = Color3.fromRGB(255, 255, 255)
	retStroke.Thickness = 2.2
	retStroke.Parent = retRing

	-- Pooled Sound Effects
	local soundDefs: { [string]: { id: string, vol: number } } = {
		WebShoot = { id = "rbxassetid://9114488653", vol = 0.55 },
		WebZip = { id = "rbxassetid://9114487369", vol = 0.6 },
		JumpBoost = { id = "rbxassetid://9114222045", vol = 0.5 },
		LandHeavy = { id = "rbxassetid://9114221890", vol = 0.55 },
		WallStick = { id = "rbxassetid://9114221588", vol = 0.4 },
	}
	for sName, info in pairs(soundDefs) do
		local snd = Instance.new("Sound")
		snd.Name = "Spider_" .. sName
		snd.SoundId = info.id
		snd.Volume = info.vol
		snd.Parent = root
		CharRefs.Sounds[sName] = snd
	end

	-- Cleanup on Death / Seated
	table.insert(
		CharRefs.Connections,
		hum.Died:Connect(function()
			ClearActiveConstraints()
			State.Current = "FreeRoam"
		end)
	)

	table.insert(
		CharRefs.Connections,
		hum.Seated:Connect(function(active: boolean)
			if active then
				EnterFreeRoam(false)
			end
		end)
	)
end

--------------------------------------------------------------------------------
-- INITIALIZATION
--------------------------------------------------------------------------------
CreateSpiderHud()
BindDesktopInputs()

if LocalPlayer.Character then
	SetupCharacter(LocalPlayer.Character)
end

LocalPlayer.CharacterAdded:Connect(SetupCharacter)
LocalPlayer.CharacterRemoving:Connect(CleanupCharacter)

RunService.Heartbeat:Connect(function(dt: number)
	OnPhysicsStep(dt)
	UpdateHudDisplay()
end)

RunService.RenderStepped:Connect(function(dt: number)
	UpdateProceduralAnimations(dt)
end)