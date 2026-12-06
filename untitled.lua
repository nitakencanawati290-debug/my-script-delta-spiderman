--!strict
--[[
	SYMBIOTE / VENOM ULTIMATE CONTROLLER (R15 & R6)
	Penempatan : StarterPlayer -> StarterPlayerScripts -> LocalScript
	Fitur      : Anti-Ragdoll, 4 Tentakel Doc Ock (2-Bone IK), Web Swing 1-by-1 + Frog Wall Cling,
	             Web Zip (Hold & Release), Super Jump + Hulk Ground Slam, Auto Wall Walk,
	             Upside-Down Hang, Slow Web + Ground Tether, Venom 4-Tentacle Grab & Slam,
	             Procedural Geometric HUD (Mobile & PC).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- ============================================================================
-- 1. KONFIGURASI AUDIO & VISUAL SYMBIOTE
-- ============================================================================
local SOUNDS = {
	Thwip1 = "rbxassetid://9114224731",
	Thwip2 = "rbxassetid://4612375233",
	WebHit = "rbxassetid://169380525",
	Symbiote = "rbxassetid://5852470908",
	HulkSlam = "rbxassetid://138186576",
}

local WEB_TEXTURE = "rbxassetid://446111271"

local COLORS = {
	SymbioteBlack = Color3.fromRGB(7, 7, 10),
	SymbioteCore = Color3.fromRGB(24, 26, 34),
	SymbioteVein = Color3.fromRGB(48, 52, 68),
	SymbioteHighlight = Color3.fromRGB(210, 218, 235),
	HudBg = Color3.fromRGB(11, 12, 16),
	HudBorder = Color3.fromRGB(46, 50, 64),
	HudActive = Color3.fromRGB(225, 232, 248),
	ChargeLow = Color3.fromRGB(95, 105, 130),
	ChargeReady = Color3.fromRGB(235, 240, 255),
}

-- ============================================================================
-- 2. STATE GLOBAL & VARIABEL KARAKTER
-- ============================================================================
local Character: Model? = nil
local Humanoid: Humanoid? = nil
local RootPart: BasePart? = nil
local TorsoPart: BasePart? = nil
local RightHandPart: BasePart? = nil
local LeftHandPart: BasePart? = nil
local LeftFootPart: BasePart? = nil
local RightFootPart: BasePart? = nil
local IsR15 = true
local BaseHipHeight = 2.0

local FXFolder: Folder? = nil
local SoundBank: { [string]: Sound } = {}
local ThwipToggle = false

-- Motor6D & Pose Cache
type JointInfo = {
	Motor: Motor6D,
	BaseC0: CFrame,
	CurrentRot: CFrame,
}
local Joints: { [string]: JointInfo } = {}

-- Movers untuk Wall Cling / Wall Walk / Upside Down
local WallAlignPos: AlignPosition? = nil
local WallAlignOri: AlignOrientation? = nil

-- State Mekanik
local State = {
	-- Swing & Frog Cling
	SwingHeld = false,
	SwingShooting = false,
	SwingShootAlpha = 0,
	SwingAttached = false,
	SwingAnchorPos = Vector3.zero,
	SwingAnchorPart = nil :: BasePart?,
	LastSwingPart = nil :: BasePart?,
	SwingRopeLength = 40,
	FrogWallCling = false,
	FrogWallNormal = Vector3.zAxis,
	CrouchedSwing = false,

	-- Web Zip
	WebZipHeld = false,
	WebZipAimPos = Vector3.zero,
	WebZipAimNormal = Vector3.yAxis,
	WebZipLaunching = false,
	WebZipTimer = 0,
	WebZipSpin = 0,

	-- Jump & Hulk Slam
	JumpHeld = false,
	JumpCharge = 0,
	PendingHulkSlam = false,
	SlamIntensity = 0,
	SuperheroLandingTimer = 0,
	WasAirborne = false,

	-- Wall Walk & Terbalik
	WallWalkEnabled = false,
	WallWalkingActive = false,
	WallWalkNormal = Vector3.zAxis,
	CrawlCycle = 0,

	UpsideDownEnabled = false,
	UpsideDownAnchor = Vector3.zero,
	UpsideDownLength = 14,

	-- Shoot & Grab
	RapidFireHeld = false,
	LastRapidFireTime = 0,
	GrabbedTarget = nil :: Model?,
	GrabSlamAnimTimer = 0,

	-- Camera Shake
	ShakeIntensity = 0,
}

-- Visual Web References
type SymbioteWeb = {
	BeamOuter: Beam,
	BeamInner: Beam,
	Att0: Attachment,
	Att1: Attachment,
	AnchorPart: Part?,
}
local ActiveSwingWeb: SymbioteWeb? = nil
local ActiveZipWeb: SymbioteWeb? = nil
local ActiveInvertWebL: SymbioteWeb? = nil
local ActiveInvertWebR: SymbioteWeb? = nil

-- Tentacles Data
type Tentacle = {
	Name: string,
	BackOffset: Vector3,
	IdealFootOffset: Vector3,
	PoleOffset: Vector3,
	PlantedPos: Vector3,
	StepStartPos: Vector3,
	StepTargetPos: Vector3,
	StepProgress: number,
	IsStepping: boolean,
	PhaseOffset: number,
	RootBulb: Part,
	UpperSeg: Part,
	ElbowBall: Part,
	LowerSeg: Part,
	ClawHub: Part,
	ClawProngs: { Part },
}
local Tentacles: { Tentacle } = {}
local TentacleFoldAlpha = 0

-- Slowed Targets Tracker
local SlowedTargets: { [Model]: { Expiry: number, OrigWalk: number, OrigJump: number, Cleanup: () -> () } } = {}

-- UI References
local ScreenGui: ScreenGui? = nil
local StatusLabel: TextLabel? = nil
local ChargeFill: Frame? = nil
local ChargePercentLabel: TextLabel? = nil
local CrosshairRing: Frame? = nil
local ButtonVisuals: { [string]: { Frame: Frame, Stroke: UIStroke, Active: boolean } } = {}

-- ============================================================================
-- 3. HELPER UTILITAS & AUDIO
-- ============================================================================
local function getRayParams(extraIgnore: { Instance }?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList: { Instance } = {}
	if Character then
		table.insert(ignoreList, Character)
	end
	if FXFolder then
		table.insert(ignoreList, FXFolder)
	end
	if State.GrabbedTarget then
		table.insert(ignoreList, State.GrabbedTarget)
	end
	if extraIgnore then
		for _, inst in ipairs(extraIgnore) do
			table.insert(ignoreList, inst)
		end
	end
	params.FilterDescendantsInstances = ignoreList
	params.IgnoreWater = true
	return params
end

local function setupSounds(parent: Instance)
	table.clear(SoundBank)
	local preloadList = {}
	for name, id in pairs(SOUNDS) do
		local snd = Instance.new("Sound")
		snd.Name = "SymbioteSnd_" .. name
		snd.SoundId = id
		snd.Volume = (name == "HulkSlam") and 1.0 or 0.78
		snd.RollOffMaxDistance = 120
		snd.Parent = parent
		SoundBank[name] = snd
		table.insert(preloadList, snd)
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(preloadList)
		end)
	end)
end

local function playSound(name: string, pitchMin: number?, pitchMax: number?, volumeOverride: number?)
	local snd = SoundBank[name]
	if not snd then
		return
	end
	local clone = snd:Clone()
	clone.Parent = RootPart or Workspace
	if pitchMin and pitchMax then
		clone.PlaybackSpeed = pitchMin + math.random() * (pitchMax - pitchMin)
	end
	if volumeOverride then
		clone.Volume = volumeOverride
	end
	clone:Play()
	Debris:AddItem(clone, 3.5)
end

local function playThwip()
	ThwipToggle = not ThwipToggle
	playSound(ThwipToggle and "Thwip1" or "Thwip2", 0.94, 1.08, 0.85)
end

-- ============================================================================
-- 4. SISTEM VISUAL JARING SYMBIOTE (2 LAPISAN BEAM HITAM PEKAT)
-- ============================================================================
local function createAnchorBlob(worldPos: Vector3, normal: Vector3?, sizeScale: number?): Part
	local s = sizeScale or 1
	local blob = Instance.new("Part")
	blob.Name = "SymbioteWebAnchor"
	blob.Shape = Enum.PartType.Ball
	blob.Size = Vector3.new(1.15 * s, 0.55 * s, 1.15 * s)
	blob.Color = COLORS.SymbioteBlack
	blob.Material = Enum.Material.SmoothPlastic
	blob.Anchored = true
	blob.CanCollide = false
	blob.CanQuery = false
	blob.CanTouch = false
	local n = normal or Vector3.yAxis
	local up = (math.abs(n.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
	blob.CFrame = CFrame.lookAt(worldPos, worldPos + n, up) * CFrame.Angles(math.rad(90), 0, 0)
	blob.Parent = FXFolder
	return blob
end

local function createSymbioteWeb(
	part0: BasePart,
	offset0: Vector3,
	worldTarget: Vector3,
	normal: Vector3?,
	widthScale: number?,
	spawnBlob: boolean?
): SymbioteWeb
	local scale = widthScale or 1.0

	local att0 = Instance.new("Attachment")
	att0.Position = offset0
	att0.Parent = part0

	local anchorPart: Part? = nil
	local att1 = Instance.new("Attachment")

	if spawnBlob ~= false then
		anchorPart = createAnchorBlob(worldTarget, normal, scale)
		att1.Position = Vector3.zero
		att1.Parent = anchorPart
	else
		local holder = Instance.new("Part")
		holder.Name = "WebEndpoint"
		holder.Size = Vector3.new(0.2, 0.2, 0.2)
		holder.Transparency = 1
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.CFrame = CFrame.new(worldTarget)
		holder.Parent = FXFolder
		anchorPart = holder
		att1.Position = Vector3.zero
		att1.Parent = holder
	end

	-- Lapisan 1: Layer Luar Bertekstur Tebal
	local beamOuter = Instance.new("Beam")
	beamOuter.Name = "SymbioteWebOuter"
	beamOuter.Attachment0 = att0
	beamOuter.Attachment1 = att1
	beamOuter.Color = ColorSequence.new(COLORS.SymbioteBlack)
	beamOuter.Width0 = 0.44 * scale
	beamOuter.Width1 = 0.36 * scale
	beamOuter.Texture = WEB_TEXTURE
	beamOuter.TextureMode = Enum.TextureMode.Wrap
	beamOuter.TextureLength = 4.5
	beamOuter.TextureSpeed = 1.6
	beamOuter.Transparency = NumberSequence.new(0.04)
	beamOuter.LightEmission = 0
	beamOuter.FaceCamera = true
	beamOuter.Segments = 16
	beamOuter.Parent = FXFolder

	-- Lapisan 2: Layer Inti Urat di Tengah
	local beamInner = Instance.new("Beam")
	beamInner.Name = "SymbioteWebCore"
	beamInner.Attachment0 = att0
	beamInner.Attachment1 = att1
	beamInner.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.SymbioteVein),
		ColorSequenceKeypoint.new(0.5, COLORS.SymbioteCore),
		ColorSequenceKeypoint.new(1, COLORS.SymbioteBlack),
	})
	beamInner.Width0 = 0.16 * scale
	beamInner.Width1 = 0.13 * scale
	beamInner.Texture = WEB_TEXTURE
	beamInner.TextureMode = Enum.TextureMode.Wrap
	beamInner.TextureLength = 2.8
	beamInner.TextureSpeed = -2.4
	beamInner.Transparency = NumberSequence.new(0)
	beamInner.LightEmission = 0.05
	beamInner.FaceCamera = true
	beamInner.Segments = 16
	beamInner.Parent = FXFolder

	return {
		BeamOuter = beamOuter,
		BeamInner = beamInner,
		Att0 = att0,
		Att1 = att1,
		AnchorPart = anchorPart,
	}
end

local function destroySymbioteWeb(web: SymbioteWeb?)
	if not web then
		return
	end
	if web.BeamOuter then
		web.BeamOuter:Destroy()
	end
	if web.BeamInner then
		web.BeamInner:Destroy()
	end
	if web.Att0 then
		web.Att0:Destroy()
	end
	if web.Att1 then
		web.Att1:Destroy()
	end
	if web.AnchorPart then
		web.AnchorPart:Destroy()
	end
end

-- ============================================================================
-- 5. ANTI-RAGDOLL & INISIALISASI RIG (R15 & R6)
-- ============================================================================
local function enforceAntiRagdoll(char: Model, hum: Humanoid)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)

	hum.StateChanged:Connect(function(_, newState)
		if newState == Enum.HumanoidStateType.Ragdoll or newState == Enum.HumanoidStateType.FallingDown then
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			if RootPart then
				RootPart.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end)

	-- Pastikan Motor6D tidak dinonaktifkan oleh skrip eksternal
	char.DescendantAdded:Connect(function(desc)
		if desc:IsA("BallSocketConstraint") or desc:IsA("HingeConstraint") then
			if desc.Name:lower():find("ragdoll") then
				desc:Destroy()
			end
		end
	end)
end

local function mapJoints(char: Model)
	table.clear(Joints)
	IsR15 = (char:FindFirstChild("UpperTorso") ~= nil)

	local function register(logicalName: string, motorName: string, parentPartName: string?)
		for _, desc in ipairs(char:GetDescendants()) do
			if desc:IsA("Motor6D") and desc.Name == motorName then
				if not parentPartName or (desc.Part0 and desc.Part0.Name == parentPartName) then
					Joints[logicalName] = {
						Motor = desc,
						BaseC0 = desc.C0,
						CurrentRot = CFrame.identity,
					}
					return
				end
			end
		end
	end

	if IsR15 then
		register("Root", "Root", "HumanoidRootPart")
		register("Waist", "Waist", "LowerTorso")
		register("Neck", "Neck", "UpperTorso")
		register("LeftShoulder", "LeftShoulder", "UpperTorso")
		register("LeftElbow", "LeftElbow", "LeftUpperArm")
		register("RightShoulder", "RightShoulder", "UpperTorso")
		register("RightElbow", "RightElbow", "RightUpperArm")
		register("LeftHip", "LeftHip", "LowerTorso")
		register("LeftKnee", "LeftKnee", "LeftUpperLeg")
		register("RightHip", "RightHip", "LowerTorso")
		register("RightKnee", "RightKnee", "RightUpperLeg")
	else
		register("Root", "RootJoint", "HumanoidRootPart")
		register("Neck", "Neck", "Torso")
		register("LeftShoulder", "Left Shoulder", "Torso")
		register("RightShoulder", "Right Shoulder", "Torso")
		register("LeftHip", "Left Hip", "Torso")
		register("RightHip", "Right Hip", "Torso")
	end
end

-- Menerapkan rotasi anatomi karakter (-Z depan, +Y atas, +X kanan) secara konsisten di R15 dan R6
local function applyJointRotation(logicalName: string, charSpaceRot: CFrame, alpha: number)
	local info = Joints[logicalName]
	if not info or not info.Motor or not info.Motor.Parent then
		return
	end
	info.CurrentRot = info.CurrentRot:Lerp(charSpaceRot, math.clamp(alpha, 0, 1))
	local rotC0 = info.BaseC0.Rotation
	local convertedTransform = rotC0:Inverse() * info.CurrentRot * rotC0
	info.Motor.Transform = convertedTransform
end

-- ============================================================================
-- 6. 4 TENTAKEL DOCTOR OCTOPUS (2-BONE IK + CAKAR + GAIT DIAGONAL)
-- ============================================================================
local function createTentaclePart(name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.Parent = FXFolder
	return p
end

local function buildTentacles()
	for _, t in ipairs(Tentacles) do
		t.RootBulb:Destroy()
		t.UpperSeg:Destroy()
		t.ElbowBall:Destroy()
		t.LowerSeg:Destroy()
		t.ClawHub:Destroy()
		for _, prong in ipairs(t.ClawProngs) do
			prong:Destroy()
		end
	end
	table.clear(Tentacles)

	if not RootPart or not FXFolder then
		return
	end

	local configs = {
		{
			Name = "Tentacle_FL",
			BackOffset = Vector3.new(-0.65, 0.65, 0.55),
			IdealFoot = Vector3.new(-2.9, 0, -2.5),
			Pole = Vector3.new(-4.5, 4.8, -0.8),
			Phase = 0,
		},
		{
			Name = "Tentacle_FR",
			BackOffset = Vector3.new(0.65, 0.65, 0.55),
			IdealFoot = Vector3.new(2.9, 0, -2.5),
			Pole = Vector3.new(4.5, 4.8, -0.8),
			Phase = math.pi,
		},
		{
			Name = "Tentacle_BL",
			BackOffset = Vector3.new(-0.55, 0.15, 0.6),
			IdealFoot = Vector3.new(-3.3, 0, 2.4),
			Pole = Vector3.new(-4.8, 4.6, 2.8),
			Phase = math.pi,
		},
		{
			Name = "Tentacle_BR",
			BackOffset = Vector3.new(0.55, 0.15, 0.6),
			IdealFoot = Vector3.new(3.3, 0, 2.4),
			Pole = Vector3.new(4.8, 4.6, 2.8),
			Phase = 0,
		},
	}

	local basePos = RootPart.Position
	for _, cfg in ipairs(configs) do
		local rootBulb = createTentaclePart(cfg.Name .. "_Socket", Vector3.new(0.85, 0.85, 0.85), COLORS.SymbioteBlack, Enum.PartType.Ball)
		local upperSeg = createTentaclePart(cfg.Name .. "_Upper", Vector3.new(0.46, 0.46, 3.3), COLORS.SymbioteBlack)
		local elbowBall = createTentaclePart(cfg.Name .. "_Elbow", Vector3.new(0.64, 0.64, 0.64), COLORS.SymbioteCore, Enum.PartType.Ball)
		local lowerSeg = createTentaclePart(cfg.Name .. "_Lower", Vector3.new(0.36, 0.36, 3.7), COLORS.SymbioteBlack)
		local clawHub = createTentaclePart(cfg.Name .. "_ClawHub", Vector3.new(0.48, 0.32, 0.48), COLORS.SymbioteCore, Enum.PartType.Ball)

		local prongs: { Part } = {}
		for i = 1, 3 do
			local prong = createTentaclePart(cfg.Name .. "_Prong" .. i, Vector3.new(0.14, 0.16, 0.72), COLORS.SymbioteBlack)
			table.insert(prongs, prong)
		end

		local initFoot = basePos + cfg.IdealFoot - Vector3.new(0, 3.2, 0)
		table.insert(Tentacles, {
			Name = cfg.Name,
			BackOffset = cfg.BackOffset,
			IdealFootOffset = cfg.IdealFoot,
			PoleOffset = cfg.Pole,
			PlantedPos = initFoot,
			StepStartPos = initFoot,
			StepTargetPos = initFoot,
			StepProgress = 1,
			IsStepping = false,
			PhaseOffset = cfg.Phase,
			RootBulb = rootBulb,
			UpperSeg = upperSeg,
			ElbowBall = elbowBall,
			LowerSeg = lowerSeg,
			ClawHub = clawHub,
			ClawProngs = prongs,
		})
	end
end

-- Solver 2-Bone IK Analitis Presisi
local function solveTwoBoneIK(rootPos: Vector3, targetPos: Vector3, polePos: Vector3, len1: number, len2: number): Vector3
	local diff = targetPos - rootPos
	local dist = diff.Magnitude
	if dist < 0.05 then
		return rootPos + Vector3.new(0, len1, 0)
	end

	local maxReach = len1 + len2 - 0.04
	local minReach = math.abs(len1 - len2) + 0.05
	local clampedDist = math.clamp(dist, minReach, maxReach)

	local dir = diff / dist
	local cosAngle = math.clamp((len1 * len1 + clampedDist * clampedDist - len2 * len2) / (2 * len1 * clampedDist), -1, 1)
	local sinAngle = math.sqrt(math.max(0, 1 - cosAngle * cosAngle))

	local poleVec = polePos - rootPos
	local orthoPole = poleVec - dir * poleVec:Dot(dir)
	if orthoPole.Magnitude < 1e-4 then
		orthoPole = Vector3.yAxis - dir * Vector3.yAxis:Dot(dir)
		if orthoPole.Magnitude < 1e-4 then
			orthoPole = Vector3.xAxis
		end
	end
	orthoPole = orthoPole.Unit

	return rootPos + dir * (len1 * cosAngle) + orthoPole * (len1 * sinAngle)
end

local function updateTentacles(dt: number, isGroundedWalkMode: boolean)
	if not RootPart or #Tentacles == 0 then
		return
	end

	local torsoCF = (TorsoPart and TorsoPart.CFrame) or RootPart.CFrame
	local rootCF = RootPart.CFrame
	local flatLook = Vector3.new(rootCF.LookVector.X, 0, rootCF.LookVector.Z)
	if flatLook.Magnitude < 1e-3 then
		flatLook = Vector3.zAxis
	else
		flatLook = flatLook.Unit
	end
	local flatCF = CFrame.lookAt(RootPart.Position, RootPart.Position + flatLook, Vector3.yAxis)

	local horizVel = Vector3.new(RootPart.AssemblyLinearVelocity.X, 0, RootPart.AssemblyLinearVelocity.Z)
	local speed = horizVel.Magnitude

	-- Mode terlipat ke punggung saat berayun, terbang, wall walk, terbalik, atau melompat
	local shouldFold = not isGroundedWalkMode and (State.GrabbedTarget == nil) and (State.GrabSlamAnimTimer <= 0)
	local targetFold = shouldFold and 1 or 0
	TentacleFoldAlpha = TentacleFoldAlpha + (targetFold - TentacleFoldAlpha) * math.min(1, dt * 10)

	local rayParams = getRayParams()
	local L1, L2 = 3.3, 3.7

	-- Cek apakah ada tentakel yang sedang melangkah untuk menjaga pola gait diagonal rapi
	local steppingCount = 0
	for _, t in ipairs(Tentacles) do
		if t.IsStepping then
			steppingCount += 1
		end
	end

	for idx, t in ipairs(Tentacles) do
		local shoulderPos = torsoCF:PointToWorldSpace(t.BackOffset)
		local targetTipPos: Vector3
		local poleWorld: Vector3
		local clawGroundNormal = Vector3.yAxis

		if State.GrabbedTarget and State.GrabbedTarget.PrimaryPart then
			-- Mode Venom Back Grab: 4 tentakel mencengkeram target di depan
			local targetRoot = State.GrabbedTarget:FindFirstChild("HumanoidRootPart") :: BasePart?
				or State.GrabbedTarget:FindFirstChild("Torso") :: BasePart?
				or State.GrabbedTarget.PrimaryPart
			local gripOffsets = {
				Vector3.new(-0.9, 0.7, 0.2),
				Vector3.new(0.9, 0.7, 0.2),
				Vector3.new(-0.8, -0.5, 0.2),
				Vector3.new(0.8, -0.5, 0.2),
			}
			targetTipPos = targetRoot.CFrame:PointToWorldSpace(gripOffsets[idx])
			poleWorld = torsoCF:PointToWorldSpace(Vector3.new(t.PoleOffset.X * 1.15, t.PoleOffset.Y * 0.95, -1.2))
			t.PlantedPos = targetTipPos
		elseif State.GrabSlamAnimTimer > 0 then
			-- Animasi membanting ke depan
			local slamReach = flatCF:PointToWorldSpace(Vector3.new(t.IdealFootOffset.X * 0.65, -1.2, -5.8))
			targetTipPos = slamReach
			poleWorld = torsoCF:PointToWorldSpace(Vector3.new(t.PoleOffset.X, t.PoleOffset.Y * 0.8, -2.0))
			t.PlantedPos = targetTipPos
		elseif TentacleFoldAlpha > 0.02 then
			-- Terlipat rapi di punggung
			local side = (idx % 2 == 1) and -1 or 1
			local row = (idx <= 2) and 1 or -1
			local foldedPos = torsoCF:PointToWorldSpace(Vector3.new(side * 0.72, row * 0.55 - 0.3, 1.35))
			local foldedPole = torsoCF:PointToWorldSpace(Vector3.new(side * 1.45, row * 0.85 + 0.6, 2.2))

			-- Raycast dasar jika sedang transisi
			local idealWorld = flatCF:PointToWorldSpace(t.IdealFootOffset)
			local rayResult = Workspace:Raycast(idealWorld + Vector3.new(0, 3.5, 0), Vector3.new(0, -10, 0), rayParams)
			local groundPos = rayResult and rayResult.Position or (idealWorld - Vector3.new(0, 3.3, 0))

			targetTipPos = groundPos:Lerp(foldedPos, TentacleFoldAlpha)
			poleWorld = flatCF:PointToWorldSpace(t.PoleOffset):Lerp(foldedPole, TentacleFoldAlpha)
			t.PlantedPos = targetTipPos
		else
			-- Mode Doc Ock Idle / Walk / Run: Raycast ke tanah + Langkah Diagonal
			local leadOffset = horizVel * 0.22
			local idealFlat = flatCF:PointToWorldSpace(t.IdealFootOffset) + leadOffset
			local rayResult = Workspace:Raycast(idealFlat + Vector3.new(0, 4.0, 0), Vector3.new(0, -11.0, 0), rayParams)
			local groundPos = rayResult and rayResult.Position or (idealFlat - Vector3.new(0, 3.35, 0))
			if rayResult then
				clawGroundNormal = rayResult.Normal
			end

			local distToIdeal = (Vector3.new(t.PlantedPos.X, 0, t.PlantedPos.Z) - Vector3.new(groundPos.X, 0, groundPos.Z)).Magnitude
			local stepThreshold = (speed > 1) and 1.45 or 0.95

			-- Cek giliran diagonal: partner diagonal adalah (1<->4, 2<->3)
			local partnerIdx = 5 - idx
			local partnerStepping = Tentacles[partnerIdx] and Tentacles[partnerIdx].IsStepping

			if not t.IsStepping and distToIdeal > stepThreshold and (not partnerStepping or steppingCount < 2) then
				t.IsStepping = true
				t.StepProgress = 0
				t.StepStartPos = t.PlantedPos
				t.StepTargetPos = groundPos + horizVel * 0.14
			end

			if t.IsStepping then
				local stepSpeed = math.clamp(4.5 + speed * 0.32, 4.5, 13.5)
				t.StepProgress += dt * stepSpeed
				if t.StepProgress >= 1 then
					t.StepProgress = 1
					t.IsStepping = false
					t.PlantedPos = t.StepTargetPos
					targetTipPos = t.PlantedPos
				else
					local alpha = t.StepProgress
					local smoothAlpha = alpha * alpha * (3 - 2 * alpha)
					local arcHeight = math.sin(alpha * math.pi) * (0.95 + speed * 0.03)
					local interp = t.StepStartPos:Lerp(t.StepTargetPos, smoothAlpha)
					targetTipPos = interp + Vector3.new(0, arcHeight, 0)
				end
			else
				-- Tetap menapak kokoh di lantai (sedikit menyesuaikan tinggi lantai jika bergerak)
				t.PlantedPos = Vector3.new(t.PlantedPos.X, groundPos.Y, t.PlantedPos.Z)
				targetTipPos = t.PlantedPos
			end

			poleWorld = flatCF:PointToWorldSpace(t.PoleOffset)
		end

		-- Hitung posisi siku via 2-Bone IK
		local elbowPos = solveTwoBoneIK(shoulderPos, targetTipPos, poleWorld, L1, L2)

		-- Update transform visual bagian tentakel
		t.RootBulb.CFrame = CFrame.new(shoulderPos)

		local upperDist = (elbowPos - shoulderPos).Magnitude
		t.UpperSeg.Size = Vector3.new(0.46, 0.46, math.max(0.2, upperDist))
		t.UpperSeg.CFrame = CFrame.lookAt(shoulderPos:Lerp(elbowPos, 0.5), elbowPos)

		t.ElbowBall.CFrame = CFrame.new(elbowPos)

		local lowerDist = (targetTipPos - elbowPos).Magnitude
		t.LowerSeg.Size = Vector3.new(0.36, 0.36, math.max(0.2, lowerDist))
		t.LowerSeg.CFrame = CFrame.lookAt(elbowPos:Lerp(targetTipPos, 0.5), targetTipPos)

		-- Cakar ujung (Claw)
		local forwardRef = (TentacleFoldAlpha > 0.5) and -torsoCF.LookVector or flatLook
		local rightRef = forwardRef:Cross(clawGroundNormal)
		if rightRef.Magnitude < 1e-3 then
			rightRef = flatCF.RightVector
		else
			rightRef = rightRef.Unit
		end
		local alignedForward = clawGroundNormal:Cross(rightRef).Unit
		local clawCF = CFrame.fromMatrix(targetTipPos + clawGroundNormal * 0.12, rightRef, clawGroundNormal, -alignedForward)
		t.ClawHub.CFrame = clawCF

		local prongAngles = { math.rad(-28), 0, math.rad(28) }
		for pIdx, prong in ipairs(t.ClawProngs) do
			local yaw = prongAngles[pIdx] or 0
			prong.CFrame = clawCF * CFrame.Angles(0, yaw, 0) * CFrame.new(0, -0.05, -0.32) * CFrame.Angles(math.rad(-22), 0, 0)
		end
	end
end

-- ============================================================================
-- 7. PENCARIAN TITIK KAIT BANGUNAN 1-BY-1 (SPHERECAST + RAYCAST)
-- ============================================================================
local function findNextBuildingAnchor(excludePart: BasePart?): (Vector3?, Vector3?, BasePart?)
	if not RootPart then
		return nil, nil, nil
	end

	local camCF = Camera.CFrame
	local camLook = camCF.LookVector
	local flatLook = Vector3.new(camLook.X, 0, camLook.Z)
	if flatLook.Magnitude < 1e-3 then
		flatLook = RootPart.CFrame.LookVector
	else
		flatLook = flatLook.Unit
	end

	local origin = RootPart.Position + Vector3.new(0, 2.5, 0)
	local ignoreList: { Instance } = {}
	if excludePart then
		table.insert(ignoreList, excludePart)
	end
	local rayParams = getRayParams(ignoreList)

	local bestScore = -math.huge
	local bestPos: Vector3? = nil
	local bestNormal: Vector3? = nil
	local bestPart: BasePart? = nil

	-- Multi-arah Spherecast + Raycast untuk mendeteksi atap & sisi bangunan di depan kamera
	local directions = {
		(flatLook * 0.85 + Vector3.new(0, 0.52, 0)).Unit,
		(flatLook * 0.72 + Vector3.new(0, 0.69, 0)).Unit,
		(camLook + Vector3.new(0, 0.35, 0)).Unit,
		(flatLook * 0.82 - camCF.RightVector * 0.28 + Vector3.new(0, 0.50, 0)).Unit,
		(flatLook * 0.82 + camCF.RightVector * 0.28 + Vector3.new(0, 0.50, 0)).Unit,
		(flatLook * 0.94 + Vector3.new(0, 0.34, 0)).Unit,
	}

	for _, dir in ipairs(directions) do
		local hit = Workspace:Spherecast(origin, 5.5, dir * 165, rayParams)
		if not hit then
			hit = Workspace:Raycast(origin, dir * 175, rayParams)
		end

		if hit and hit.Instance and hit.Instance:IsA("BasePart") and hit.Instance.CanCollide then
			-- Pastikan bukan karakter pemain/NPC lain
			local model = hit.Instance:FindFirstAncestorOfClass("Model")
			local isChar = model and model:FindFirstChildOfClass("Humanoid") ~= nil
			if not isChar then
				local heightGain = hit.Position.Y - RootPart.Position.Y
				local dist = (hit.Position - origin).Magnitude
				local toHit = (hit.Position - origin).Unit
				local forwardAlign = toHit:Dot(flatLook)

				if heightGain > 2.5 and dist >= 16 and dist <= 175 and forwardAlign > 0.15 then
					local score = (heightGain * 1.8) + (forwardAlign * 45) - math.abs(dist - 78) * 0.35
					if hit.Instance == State.LastSwingPart then
						score -= 60 -- Prioritaskan bangunan berikutnya (1-by-1)
					end
					if score > bestScore then
						bestScore = score
						bestPos = hit.Position
						bestNormal = hit.Normal
						bestPart = hit.Instance
					end
				end
			end
		end
	end

	-- Fallback ke bangunan yang sama jika memang hanya ada 1 bangunan di dekat pemain
	if not bestPos and excludePart then
		return findNextBuildingAnchor(nil)
	end

	-- Fallback langit/awan tinggi jika di area terbuka kosong tanpa bangunan
	if not bestPos then
		local skyAnchor = origin + flatLook * 68 + Vector3.new(0, 56, 0)
		return skyAnchor, -Vector3.yAxis, nil
	end

	return bestPos, bestNormal, bestPart
end

-- ============================================================================
-- 8. EFEK HULK GROUND SLAM (KAWAH, 2 GELOMBANG CINCIN, BONGKAHAN, GETARAN)
-- ============================================================================
local function triggerHulkGroundSlam(impactPos: Vector3, groundNormal: Vector3, intensity: number)
	if not FXFolder then
		return
	end

	playSound("HulkSlam", 0.9, 1.04, 1.0)
	State.ShakeIntensity = math.clamp(1.6 + intensity * 2.2, 1.6, 3.8)
	State.SuperheroLandingTimer = 0.72

	local up = (math.abs(groundNormal.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
	local surfaceCF = CFrame.lookAt(impactPos, impactPos + groundNormal, up) * CFrame.Angles(math.rad(-90), 0, 0)
	local scale = 0.85 + intensity * 0.75

	-- 1. Kawah gelap di titik pendaratan
	local crater = Instance.new("Part")
	crater.Name = "HulkSymbioteCrater"
	crater.Shape = Enum.PartType.Cylinder
	crater.Size = Vector3.new(0.28, 12 * scale, 12 * scale)
	crater.Color = COLORS.SymbioteBlack
	crater.Material = Enum.Material.Slate
	crater.Anchored = true
	crater.CanCollide = false
	crater.CanQuery = false
	crater.CFrame = surfaceCF * CFrame.Angles(0, 0, math.rad(90))
	crater.Parent = FXFolder

	local craterCore = Instance.new("Part")
	craterCore.Name = "HulkSymbioteCraterInner"
	craterCore.Shape = Enum.PartType.Cylinder
	craterCore.Size = Vector3.new(0.32, 6.5 * scale, 6.5 * scale)
	craterCore.Color = COLORS.SymbioteCore
	craterCore.Material = Enum.Material.SmoothPlastic
	craterCore.Anchored = true
	craterCore.CanCollide = false
	craterCore.CanQuery = false
	craterCore.CFrame = surfaceCF * CFrame.Angles(0, 0, math.rad(90))
	craterCore.Parent = FXFolder

	task.delay(5.5, function()
		if crater.Parent then
			TweenService:Create(crater, TweenInfo.new(2.0), { Transparency = 1 }):Play()
			Debris:AddItem(crater, 2.1)
		end
		if craterCore.Parent then
			TweenService:Create(craterCore, TweenInfo.new(2.0), { Transparency = 1 }):Play()
			Debris:AddItem(craterCore, 2.1)
		end
	end)

	-- 2. Dua gelombang kejut cincin melebar
	for ringIdx = 1, 2 do
		local ring = Instance.new("Part")
		ring.Name = "ShockwaveRing_" .. ringIdx
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.35, 2.5, 2.5)
		ring.Color = (ringIdx == 1) and COLORS.SymbioteHighlight or COLORS.SymbioteVein
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.2
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CFrame = surfaceCF * CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(ringIdx * 0.15, 0, 0)
		ring.Parent = FXFolder

		local maxDiameter = (ringIdx == 1 and 34 or 48) * scale
		local duration = (ringIdx == 1) and 0.48 or 0.72
		TweenService:Create(ring, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.12, maxDiameter, maxDiameter),
			Transparency = 1,
		}):Play()
		Debris:AddItem(ring, duration + 0.05)
	end

	-- 3. Bongkahan tanah & symbiote berterbangan
	local chunkCount = math.floor(14 + intensity * 10)
	for i = 1, chunkCount do
		local angle = (i / chunkCount) * math.pi * 2 + (math.random() - 0.5) * 0.4
		local radius = 1.8 + math.random() * 2.5
		local spawnOffset = Vector3.new(math.cos(angle) * radius, 0.7, math.sin(angle) * radius)

		local chunk = Instance.new("Part")
		chunk.Name = "DebrisChunk"
		local sz = 0.65 + math.random() * 1.15
		chunk.Size = Vector3.new(sz, sz * (0.6 + math.random() * 0.6), sz)
		chunk.Color = (i % 3 == 0) and COLORS.SymbioteBlack or Color3.fromRGB(48, 44, 42)
		chunk.Material = (i % 3 == 0) and Enum.Material.SmoothPlastic or Enum.Material.Slate
		chunk.CanCollide = false
		chunk.CanQuery = false
		chunk.CFrame = CFrame.new(impactPos + spawnOffset) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		chunk.Parent = FXFolder

		local outDir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local upSpeed = 26 + math.random() * 26 * scale
		local outSpeed = 16 + math.random() * 24 * scale
		chunk.AssemblyLinearVelocity = outDir * outSpeed + Vector3.new(0, upSpeed, 0)
		chunk.AssemblyAngularVelocity = Vector3.new(math.random(-12, 12), math.random(-12, 12), math.random(-12, 12))

		task.delay(0.85, function()
			if chunk.Parent then
				TweenService:Create(chunk, TweenInfo.new(0.45), { Transparency = 1 }):Play()
				Debris:AddItem(chunk, 0.5)
			end
		end)
	end
end

-- ============================================================================
-- 9. TEMBAK JARING PELAMBAT & VENOM BACK GRAB
-- ============================================================================
local function applySlowWebToTarget(targetModel: Model, isHeavy: boolean)
	local targetHum = targetModel:FindFirstChildOfClass("Humanoid")
	local targetRoot = targetModel:FindFirstChild("HumanoidRootPart") :: BasePart?
		or targetModel:FindFirstChild("Torso") :: BasePart?
		or targetModel.PrimaryPart
	if not targetHum or not targetRoot or targetHum.Health <= 0 then
		return
	end

	-- Bersihkan ikatan lama jika menembak ulang
	local existing = SlowedTargets[targetModel]
	if existing then
		existing.Cleanup()
	else
		SlowedTargets[targetModel] = {
			Expiry = 0,
			OrigWalk = targetHum.WalkSpeed,
			OrigJump = targetHum.JumpPower,
			Cleanup = function() end,
		}
	end

	local record = SlowedTargets[targetModel]
	local duration = isHeavy and 6.5 or 4.5
	record.Expiry = os.clock() + duration

	targetHum.WalkSpeed = isHeavy and 1.2 or 3.5
	targetHum.JumpPower = 0

	local createdInstances: { Instance } = {}
	local createdWebs: { SymbioteWeb } = {}

	-- Bungkus tubuh target dengan gelang jaring hitam symbiote
	local wrapOffsets = { 0.55, 0.0, -0.55 }
	for _, yOff in ipairs(wrapOffsets) do
		local wrapPart = Instance.new("Part")
		wrapPart.Name = "SymbioteWrapBand"
		wrapPart.Size = Vector3.new(targetRoot.Size.X + 0.55, 0.34, targetRoot.Size.Z + 0.55)
		wrapPart.Color = COLORS.SymbioteBlack
		wrapPart.Material = Enum.Material.SmoothPlastic
		wrapPart.CanCollide = false
		wrapPart.CanQuery = false
		wrapPart.Massless = true
		wrapPart.CFrame = targetRoot.CFrame * CFrame.new(0, yOff, 0)
		wrapPart.Parent = FXFolder

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = targetRoot
		weld.Part1 = wrapPart
		weld.Parent = wrapPart

		table.insert(createdInstances, wrapPart)
	end

	-- Ikat target ke tanah di bawahnya menggunakan 2 jaring tebal 2-lapisan
	local rayResult = Workspace:Raycast(targetRoot.Position, Vector3.new(0, -18, 0), getRayParams({ targetModel }))
	local groundPos = rayResult and rayResult.Position or (targetRoot.Position - Vector3.new(0, 3, 0))
	local groundNorm = rayResult and rayResult.Normal or Vector3.yAxis

	local tetherLeft = createSymbioteWeb(targetRoot, Vector3.new(-0.8, -0.4, 0), groundPos + Vector3.new(-1.8, 0, 0.6), groundNorm, isHeavy and 1.15 or 0.85, true)
	local tetherRight = createSymbioteWeb(targetRoot, Vector3.new(0.8, -0.4, 0), groundPos + Vector3.new(1.8, 0, -0.6), groundNorm, isHeavy and 1.15 or 0.85, true)
	table.insert(createdWebs, tetherLeft)
	table.insert(createdWebs, tetherRight)

	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		for _, web in ipairs(createdWebs) do
			destroySymbioteWeb(web)
		end
		for _, inst in ipairs(createdInstances) do
			if inst.Parent then
				inst:Destroy()
			end
		end
		if targetHum and targetHum.Parent then
			targetHum.WalkSpeed = record.OrigWalk
			targetHum.JumpPower = record.OrigJump
		end
		SlowedTargets[targetModel] = nil
	end

	record.Cleanup = cleanup
	task.delay(duration, function()
		if SlowedTargets[targetModel] == record and os.clock() >= record.Expiry then
			cleanup()
		end
	end)
end

local function spawnWebSplat(worldPos: Vector3, normal: Vector3, scale: number)
	if not FXFolder then
		return
	end
	local up = (math.abs(normal.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
	local splat = Instance.new("Part")
	splat.Name = "SymbioteWebSplat"
	splat.Shape = Enum.PartType.Cylinder
	splat.Size = Vector3.new(0.14, 3.2 * scale, 3.2 * scale)
	splat.Color = COLORS.SymbioteBlack
	splat.Material = Enum.Material.SmoothPlastic
	splat.Anchored = true
	splat.CanCollide = false
	splat.CanQuery = false
	splat.CFrame = CFrame.lookAt(worldPos + normal * 0.04, worldPos + normal * 2, up) * CFrame.Angles(0, 0, math.rad(90))
	splat.Parent = FXFolder

	task.delay(6.0, function()
		if splat.Parent then
			TweenService:Create(splat, TweenInfo.new(1.5), { Transparency = 1 }):Play()
			Debris:AddItem(splat, 1.6)
		end
	end)
end

local function fireWebProjectile(isHeavy: boolean)
	if not RootPart or not FXFolder then
		return
	end

	playThwip()
	if isHeavy then
		playSound("Symbiote", 0.95, 1.05, 0.7)
	end

	local handPart = RightHandPart or TorsoPart or RootPart
	local startPos = handPart.Position

	-- Bidik ke arah tengah layar (crosshair)
	local camCF = Camera.CFrame
	local aimRay = Workspace:Raycast(camCF.Position, camCF.LookVector * 300, getRayParams())
	local aimPoint = aimRay and aimRay.Position or (camCF.Position + camCF.LookVector * 300)
	local dir = (aimPoint - startPos).Unit

	local proj = Instance.new("Part")
	proj.Name = isHeavy and "HeavySlowWebOrb" or "RapidWebOrb"
	proj.Shape = Enum.PartType.Ball
	local orbSize = isHeavy and 1.35 or 0.72
	proj.Size = Vector3.new(orbSize, orbSize, orbSize)
	proj.Color = COLORS.SymbioteBlack
	proj.Material = Enum.Material.SmoothPlastic
	proj.Anchored = true
	proj.CanCollide = false
	proj.CanQuery = false
	proj.CFrame = CFrame.new(startPos)
	proj.Parent = FXFolder

	-- Trail hitam berjejak
	local attTop = Instance.new("Attachment")
	attTop.Position = Vector3.new(0, orbSize * 0.45, 0)
	attTop.Parent = proj

	local attBot = Instance.new("Attachment")
	attBot.Position = Vector3.new(0, -orbSize * 0.45, 0)
	attBot.Parent = proj

	local trail = Instance.new("Trail")
	trail.Attachment0 = attTop
	trail.Attachment1 = attBot
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.SymbioteBlack),
		ColorSequenceKeypoint.new(0.7, COLORS.SymbioteCore),
		ColorSequenceKeypoint.new(1, COLORS.SymbioteVein),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = isHeavy and 0.42 or 0.28
	trail.MinLength = 0.1
	trail.FaceCamera = true
	trail.Parent = proj

	local speed = isHeavy and 185 or 240
	local maxDist = 280
	local traveled = 0
	local rayParams = getRayParams()

	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function(dt)
		if not proj.Parent then
			conn:Disconnect()
			return
		end

		local step = dir * speed * dt
		local currentPos = proj.Position
		local hit = Workspace:Spherecast(currentPos, isHeavy and 1.1 or 0.55, step, rayParams)
		if not hit then
			hit = Workspace:Raycast(currentPos, step, rayParams)
		end

		if hit then
			conn:Disconnect()
			playSound("WebHit", 0.92, 1.1, 0.85)

			local hitModel = hit.Instance:FindFirstAncestorOfClass("Model")
			local hitHum = hitModel and hitModel:FindFirstChildOfClass("Humanoid")
			if hitModel and hitHum and hitHum.Health > 0 then
				applySlowWebToTarget(hitModel, isHeavy)
			else
				spawnWebSplat(hit.Position, hit.Normal, isHeavy and 1.65 or 0.95)
			end

			proj.Transparency = 1
			Debris:AddItem(proj, 0.45)
			return
		end

		traveled += step.Magnitude
		if traveled >= maxDist then
			conn:Disconnect()
			proj:Destroy()
			return
		end

		proj.CFrame = CFrame.new(currentPos + step)
	end)
end

local function handleVenomGrabToggle()
	if not RootPart then
		return
	end

	-- Tekan kedua kali: Banting / Lempar target ke depan dengan kecepatan tinggi
	if State.GrabbedTarget then
		local target = State.GrabbedTarget
		State.GrabbedTarget = nil
		State.GrabSlamAnimTimer = 0.42

		local targetRoot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
			or target:FindFirstChild("Torso") :: BasePart?
			or target.PrimaryPart
		local targetHum = target:FindFirstChildOfClass("Humanoid")

		if targetHum then
			targetHum.PlatformStand = false
		end

		if targetRoot then
			local throwDir = (Camera.CFrame.LookVector * 0.92 + Vector3.new(0, 0.24, 0)).Unit
			targetRoot.AssemblyLinearVelocity = throwDir * 135
			targetRoot.AssemblyAngularVelocity = Vector3.new(8, 4, 6)
			createAnchorBlob(targetRoot.Position, -throwDir, 1.4)
		end

		playSound("HulkSlam", 1.0, 1.15, 0.95)
		playSound("Symbiote", 0.9, 1.05, 0.85)
		State.ShakeIntensity = 1.15
		return
	end

	-- Tekan pertama kali: Cari target di depan & cengkeram dengan 4 tentakel
	local bestTarget: Model? = nil
	local bestDist = 28
	local origin = RootPart.Position
	local forward = Camera.CFrame.LookVector

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("Humanoid") and desc.Health > 0 then
			local model = desc.Parent
			if model and model:IsA("Model") and model ~= Character then
				local tRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
					or model:FindFirstChild("Torso") :: BasePart?
					or model.PrimaryPart
				if tRoot then
					local offset = tRoot.Position - origin
					local dist = offset.Magnitude
					if dist < bestDist and dist > 0.5 then
						local align = offset.Unit:Dot(forward)
						if align > 0.25 then
							bestDist = dist
							bestTarget = model
						end
					end
				end
			end
		end
	end

	if bestTarget then
		State.GrabbedTarget = bestTarget
		local tHum = bestTarget:FindFirstChildOfClass("Humanoid")
		if tHum then
			tHum.PlatformStand = true
		end
		playSound("Symbiote", 0.88, 1.02, 0.95)
		playSound("WebHit", 0.95, 1.05, 0.85)
	end
end

-- ============================================================================
-- 10. KONTROL MEKANIK UTAMA (AYUN, WEB ZIP, JUMP CHARGE, WALL WALK, TERBALIK)
-- ============================================================================
local function startSwing()
	if not RootPart then
		return
	end

	-- Jika sedang Wall Walk atau Terbalik, matikan dulu agar transisi mulus
	if State.WallWalkEnabled then
		State.WallWalkEnabled = false
		State.WallWalkingActive = false
	end
	if State.UpsideDownEnabled then
		State.UpsideDownEnabled = false
		destroySymbioteWeb(ActiveInvertWebL)
		destroySymbioteWeb(ActiveInvertWebR)
		ActiveInvertWebL = nil
		ActiveInvertWebR = nil
	end

	local fromFrogCling = State.FrogWallCling
	local excludePart = fromFrogCling and State.LastSwingPart or State.LastSwingPart

	if fromFrogCling then
		State.FrogWallCling = false
		State.CrouchedSwing = true
		-- Tolak tubuh menjauh dari dinding
		RootPart.AssemblyLinearVelocity = State.FrogWallNormal * 22 + Vector3.new(0, 16, 0)
	else
		State.CrouchedSwing = false
	end

	local anchorPos, anchorNorm, anchorPart = findNextBuildingAnchor(excludePart)
	if not anchorPos then
		return
	end

	State.SwingHeld = true
	State.SwingShooting = true
	State.SwingShootAlpha = 0
	State.SwingAttached = false
	State.SwingAnchorPos = anchorPos
	State.SwingAnchorPart = anchorPart
	if anchorPart then
		State.LastSwingPart = anchorPart
	end

	destroySymbioteWeb(ActiveSwingWeb)
	local handPart = RightHandPart or TorsoPart or RootPart
	-- Tembakkan jaring dari tangan ke titik kait (animasi memanjang sampai menempel)
	ActiveSwingWeb = createSymbioteWeb(handPart, Vector3.zero, handPart.Position, anchorNorm, 1.15, true)
	playThwip()
end

local function stopSwing(giveReleaseBoost: boolean)
	State.SwingHeld = false
	State.SwingShooting = false
	State.SwingShootAlpha = 0

	if State.SwingAttached and giveReleaseBoost and RootPart then
		local vel = RootPart.AssemblyLinearVelocity
		local camFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
		if camFlat.Magnitude > 1e-3 then
			camFlat = camFlat.Unit
		end
		RootPart.AssemblyLinearVelocity = Vector3.new(vel.X, math.max(vel.Y + 24, 34), vel.Z) + camFlat * 16
	end

	State.SwingAttached = false
	State.CrouchedSwing = false
	destroySymbioteWeb(ActiveSwingWeb)
	ActiveSwingWeb = nil
end

local function startWebZipAim()
	if not RootPart then
		return
	end
	if State.SwingHeld or State.SwingAttached then
		stopSwing(false)
	end
	State.FrogWallCling = false
	State.WebZipHeld = true
	State.WebZipLaunching = false

	local camCF = Camera.CFrame
	local hit = Workspace:Raycast(camCF.Position, camCF.LookVector * 220, getRayParams())
	if hit then
		State.WebZipAimPos = hit.Position
		State.WebZipAimNormal = hit.Normal
	else
		State.WebZipAimPos = camCF.Position + camCF.LookVector * 140
		State.WebZipAimNormal = Vector3.yAxis
	end

	destroySymbioteWeb(ActiveZipWeb)
	local handPart = RightHandPart or TorsoPart or RootPart
	ActiveZipWeb = createSymbioteWeb(handPart, Vector3.zero, State.WebZipAimPos, State.WebZipAimNormal, 1.2, true)
	playThwip()
	playSound("WebHit", 0.95, 1.05, 0.85)
end

local function releaseWebZip()
	if not State.WebZipHeld then
		return
	end
	State.WebZipHeld = false
	State.WebZipLaunching = true
	State.WebZipTimer = 0
	State.WebZipSpin = 0
	playSound("Symbiote", 1.02, 1.15, 0.85)
end

local function startJumpCharge()
	State.JumpHeld = true
	State.JumpCharge = 0
end

local function releaseJumpCharge()
	if not State.JumpHeld then
		return
	end
	State.JumpHeld = false
	local charge = State.JumpCharge
	State.JumpCharge = 0

	if not RootPart or not Humanoid then
		return
	end

	local isGrounded = (Humanoid.FloorMaterial ~= Enum.Material.Air) or State.FrogWallCling or State.WallWalkingActive
	if not isGrounded then
		return
	end

	if State.FrogWallCling then
		State.FrogWallCling = false
	end
	if State.WallWalkingActive then
		State.WallWalkingActive = false
	end

	local forward = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
	if forward.Magnitude > 1e-3 then
		forward = forward.Unit
	end

	local jumpUp = 52 + charge * 96
	local jumpForward = 16 + charge * 46
	RootPart.AssemblyLinearVelocity = forward * jumpForward + Vector3.new(0, jumpUp, 0)
	Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)

	-- Jika tenaga sedang (>= 48%) sampai penuh (100%), aktifkan Hulk Ground Slam saat mendarat
	if charge >= 0.48 then
		State.PendingHulkSlam = true
		State.SlamIntensity = charge
		playSound("Symbiote", 0.85, 0.98, 0.9)
	else
		State.PendingHulkSlam = false
	end
end

local function toggleWallWalk()
	State.WallWalkEnabled = not State.WallWalkEnabled
	if not State.WallWalkEnabled then
		State.WallWalkingActive = false
	else
		if State.UpsideDownEnabled then
			State.UpsideDownEnabled = false
			destroySymbioteWeb(ActiveInvertWebL)
			destroySymbioteWeb(ActiveInvertWebR)
			ActiveInvertWebL = nil
			ActiveInvertWebR = nil
		end
		playSound("Symbiote", 1.0, 1.12, 0.7)
	end
end

local function toggleUpsideDown()
	if not RootPart then
		return
	end

	if State.UpsideDownEnabled then
		State.UpsideDownEnabled = false
		destroySymbioteWeb(ActiveInvertWebL)
		destroySymbioteWeb(ActiveInvertWebR)
		ActiveInvertWebL = nil
		ActiveInvertWebR = nil
		return
	end

	-- Cari atap / struktur tinggi di atas pemain
	local rayParams = getRayParams()
	local upHit = Workspace:Raycast(RootPart.Position, Vector3.new(0, 145, 0), rayParams)
	if not upHit then
		local fwdUp = (RootPart.CFrame.LookVector * 0.35 + Vector3.new(0, 0.93, 0)).Unit
		upHit = Workspace:Raycast(RootPart.Position, fwdUp * 145, rayParams)
	end

	if upHit then
		if State.SwingHeld or State.SwingAttached then
			stopSwing(false)
		end
		State.WallWalkEnabled = false
		State.WallWalkingActive = false
		State.FrogWallCling = false

		State.UpsideDownEnabled = true
		State.UpsideDownAnchor = upHit.Position
		local dist = (upHit.Position - RootPart.Position).Magnitude
		State.UpsideDownLength = math.clamp(dist * 0.72, 8, 36)

		local footL = LeftFootPart or RootPart
		local footR = RightFootPart or RootPart
		destroySymbioteWeb(ActiveInvertWebL)
		destroySymbioteWeb(ActiveInvertWebR)
		ActiveInvertWebL = createSymbioteWeb(footL, Vector3.new(0, -0.3, 0), upHit.Position + Vector3.new(-0.5, 0, 0), upHit.Normal, 0.95, true)
		ActiveInvertWebR = createSymbioteWeb(footR, Vector3.new(0, -0.3, 0), upHit.Position + Vector3.new(0.5, 0, 0), upHit.Normal, 0.95, true)

		playThwip()
		playSound("WebHit", 0.95, 1.05, 0.85)
	end
end

-- ============================================================================
-- 11. ANIMASI POSE PROSEDURAL (MOTOR6D OVERRIDE)
-- ============================================================================
local function updateProceduralPoses(dt: number, t: number, isGroundedWalkMode: boolean)
	if not RootPart or not Humanoid then
		return
	end

	local speed = Vector3.new(RootPart.AssemblyLinearVelocity.X, 0, RootPart.AssemblyLinearVelocity.Z).Magnitude
	local blend = math.min(1, dt * 14)

	if State.SuperheroLandingTimer > 0 then
		-- Pose Superhero Landing (satu lutut menekuk, satu kepalan tangan menumpu ke tanah)
		applyJointRotation("Root", CFrame.new(0, -1.25, 0) * CFrame.Angles(math.rad(-26), math.rad(14), 0), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-24), math.rad(-12), 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(28), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(55), 0, math.rad(-14)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(15), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(-42), 0, math.rad(28)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(45), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(88), 0, math.rad(12)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-105), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(-48), 0, math.rad(-10)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-95), 0, 0), blend)

	elseif State.FrogWallCling then
		-- Pose Jongkok Kodok di dinding (kaki terbuka menekuk tajam, kedua tangan bertumpu di dinding)
		applyJointRotation("Root", CFrame.new(0, -0.85, 0.25) * CFrame.Angles(math.rad(-32), 0, 0), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-20), 0, 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(42), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(68), math.rad(18), math.rad(34)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(48), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(68), math.rad(-18), math.rad(-34)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(48), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(104), math.rad(-26), math.rad(46)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-128), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(104), math.rad(26), math.rad(-46)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-128), 0, 0), blend)

	elseif State.SwingAttached and State.CrouchedSwing then
		-- Berayun kembali dari posisi jongkok kodok: tetap jongkok + 1 tangan mengarah ke bangunan
		applyJointRotation("Root", CFrame.new(0, -0.55, 0) * CFrame.Angles(math.rad(-18), 0, 0), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-12), math.rad(-12), 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(24), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(148), 0, math.rad(-12)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(10), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(25), 0, math.rad(32)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(55), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(98), math.rad(-20), math.rad(40)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-122), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(98), math.rad(20), math.rad(-40)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-122), 0, 0), blend)

	elseif State.SwingAttached then
		-- Pose Berayun Dinamis (aktif HANYA setelah jaring benar-benar menempel pada bangunan!)
		applyJointRotation("Root", CFrame.Angles(math.rad(-22), 0, 0), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-10), math.rad(-14), 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(26), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(158), 0, math.rad(-10)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(12), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(-32), 0, math.rad(26)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(38), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(58), 0, math.rad(8)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-75), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(-18), 0, math.rad(-8)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-35), 0, 0), blend)

	elseif State.WebZipHeld then
		-- Pose membidik Web Zip sebelum dilepas
		applyJointRotation("Root", CFrame.Angles(math.rad(8), math.rad(18), 0), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(6), math.rad(-18), 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(-6), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(92), 0, math.rad(-8)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(8), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(-38), 0, math.rad(24)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(42), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(22), 0, math.rad(10)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-30), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(-16), 0, math.rad(-10)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-25), 0, 0), blend)

	elseif State.WebZipLaunching then
		-- Berputar di udara saat meluncur Web Zip
		applyJointRotation("Root", CFrame.Angles(-State.WebZipSpin, 0, 0), 0.65)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-28), 0, 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(20), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(45), 0, math.rad(-25)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(75), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(45), 0, math.rad(25)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(75), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(85), 0, math.rad(8)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-110), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(85), 0, math.rad(-8)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-110), 0, 0), blend)

	elseif State.WallWalkingActive then
		-- Animasi merangkak Motor6D saat Auto Wall Walk
		local c = math.sin(State.CrawlCycle)
		local s = math.cos(State.CrawlCycle)
		applyJointRotation("Root", CFrame.Angles(math.rad(-12), 0, c * math.rad(6)), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-8), c * math.rad(10), 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(38), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(75 + c * 35), 0, math.rad(22)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(45 - s * 20), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(75 - c * 35), 0, math.rad(-22)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(45 + s * 20), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(55 - c * 34), 0, math.rad(18)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-68 + s * 25), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(55 + c * 34), 0, math.rad(-18)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-68 - s * 25), 0, 0), blend)

	elseif State.UpsideDownEnabled then
		-- Pose bergelantungan terbalik
		applyJointRotation("Root", CFrame.Angles(math.rad(180), 0, 0), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-10), 0, 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(-20), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(32), math.rad(25), math.rad(-28)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(78), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(32), math.rad(-25), math.rad(28)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(78), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(8), 0, math.rad(4)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-12), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(8), 0, math.rad(-4)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-12), 0, 0), blend)

	elseif isGroundedWalkMode then
		-- Gaya Doctor Octopus Idle/Walk/Run: melayang tenang dengan kaki asli diam lurus tidak melangkah!
		local hoverBob = math.sin(t * 2.5) * 0.12
		local forwardTilt = math.clamp(speed * 0.65, 0, 14)
		local crouchOffset = State.JumpHeld and (-State.JumpCharge * 0.85) or 0

		applyJointRotation("Root", CFrame.new(0, hoverBob + crouchOffset, 0) * CFrame.Angles(math.rad(-forwardTilt), 0, 0), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-forwardTilt * 0.5), 0, 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(forwardTilt * 0.9), 0, 0), blend)

		-- Tangan siaga symbiote
		local armBreath = math.sin(t * 2.5) * math.rad(3)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(-8) + armBreath, 0, math.rad(16)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(22), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(-8) + armBreath, 0, math.rad(-16)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(22), 0, 0), blend)

		-- Kaki asli karakter DIAM LURUS tidak melangkah
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(4), 0, math.rad(4)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-6), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(4), 0, math.rad(-4)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-6), 0, 0), blend)
	else
		-- Mid-air jump / freefall pose
		applyJointRotation("Root", CFrame.Angles(math.rad(-12), 0, 0), blend)
		applyJointRotation("Waist", CFrame.Angles(math.rad(-8), 0, 0), blend)
		applyJointRotation("Neck", CFrame.Angles(math.rad(12), 0, 0), blend)
		applyJointRotation("LeftShoulder", CFrame.Angles(math.rad(18), 0, math.rad(24)), blend)
		applyJointRotation("LeftElbow", CFrame.Angles(math.rad(32), 0, 0), blend)
		applyJointRotation("RightShoulder", CFrame.Angles(math.rad(18), 0, math.rad(-24)), blend)
		applyJointRotation("RightElbow", CFrame.Angles(math.rad(32), 0, 0), blend)
		applyJointRotation("LeftHip", CFrame.Angles(math.rad(28), 0, math.rad(8)), blend)
		applyJointRotation("LeftKnee", CFrame.Angles(math.rad(-42), 0, 0), blend)
		applyJointRotation("RightHip", CFrame.Angles(math.rad(12), 0, math.rad(-8)), blend)
		applyJointRotation("RightKnee", CFrame.Angles(math.rad(-22), 0, 0), blend)
	end
end

-- ============================================================================
-- 12. HUD DARK MODERN & IKON GEOMETRIS PROSEDURAL
-- ============================================================================
local function makeBar(parent: Instance, size: UDim2, pos: UDim2, rot: number?, color: Color3?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = size
	f.Position = pos
	f.Rotation = rot or 0
	f.BackgroundColor3 = color or COLORS.SymbioteHighlight
	f.BorderSizePixel = 0
	f.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = f
	return f
end

local function makeRing(parent: Instance, size: UDim2, pos: UDim2, thickness: number, color: Color3?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = size
	f.Position = pos
	f.BackgroundTransparency = 1
	f.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or COLORS.SymbioteHighlight
	s.Parent = f
	return f
end

local function buildProceduralIcon(container: Frame, iconType: string)
	if iconType == "WALLWALK" then
		-- Dinding vertikal + titik langkah merayap
		makeBar(container, UDim2.fromScale(0.11, 0.78), UDim2.fromScale(0.72, 0.5))
		makeRing(container, UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.38, 0.72), 2)
		makeRing(container, UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.46, 0.48), 2)
		makeRing(container, UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.38, 0.24), 2)
	elseif iconType == "TERBALIK" then
		-- Langit-langit atas + garis jaring + simbol terbalik di bawah
		makeBar(container, UDim2.fromScale(0.76, 0.11), UDim2.fromScale(0.5, 0.2))
		makeBar(container, UDim2.fromScale(0.09, 0.44), UDim2.fromScale(0.5, 0.42))
		makeRing(container, UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.5, 0.7), 2.2)
	elseif iconType == "LOMPAT" then
		-- Dua panah ke atas + garis tanah
		makeBar(container, UDim2.fromScale(0.36, 0.11), UDim2.fromScale(0.38, 0.36), -40)
		makeBar(container, UDim2.fromScale(0.36, 0.11), UDim2.fromScale(0.62, 0.36), 40)
		makeBar(container, UDim2.fromScale(0.36, 0.11), UDim2.fromScale(0.38, 0.58), -40)
		makeBar(container, UDim2.fromScale(0.36, 0.11), UDim2.fromScale(0.62, 0.58), 40)
		makeBar(container, UDim2.fromScale(0.68, 0.1), UDim2.fromScale(0.5, 0.82))
	elseif iconType == "WEBZIP" then
		-- Garis diagonal cepat menuju lingkaran bidik
		makeBar(container, UDim2.fromScale(0.66, 0.11), UDim2.fromScale(0.42, 0.58), -45)
		makeRing(container, UDim2.fromScale(0.36, 0.36), UDim2.fromScale(0.72, 0.28), 2.2)
		makeBar(container, UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.72, 0.28))
	elseif iconType == "AYUN" then
		-- Garis jaring ke pojok atas + kurva ayunan
		makeBar(container, UDim2.fromScale(0.68, 0.1), UDim2.fromScale(0.55, 0.42), -52)
		makeRing(container, UDim2.fromScale(0.3, 0.3), UDim2.fromScale(0.32, 0.72), 2.2)
		makeBar(container, UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.76, 0.18))
	elseif iconType == "TEMBAK" then
		-- Tiga garis tembakan cepat
		makeBar(container, UDim2.fromScale(0.55, 0.1), UDim2.fromScale(0.5, 0.28), -22)
		makeBar(container, UDim2.fromScale(0.68, 0.11), UDim2.fromScale(0.5, 0.5), -22)
		makeBar(container, UDim2.fromScale(0.55, 0.1), UDim2.fromScale(0.5, 0.72), -22)
	elseif iconType == "SLOWWEB" then
		-- Jaring bulat berlapis (heavy trap)
		makeRing(container, UDim2.fromScale(0.72, 0.72), UDim2.fromScale(0.5, 0.5), 2)
		makeRing(container, UDim2.fromScale(0.38, 0.38), UDim2.fromScale(0.5, 0.5), 2)
		makeBar(container, UDim2.fromScale(0.76, 0.08), UDim2.fromScale(0.5, 0.5), 0)
		makeBar(container, UDim2.fromScale(0.76, 0.08), UDim2.fromScale(0.5, 0.5), 90)
	elseif iconType == "GRAB" then
		-- Empat cakar tentakel mengapit inti tengah
		makeRing(container, UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.5, 0.5), 2.2)
		makeBar(container, UDim2.fromScale(0.32, 0.1), UDim2.fromScale(0.26, 0.26), 45)
		makeBar(container, UDim2.fromScale(0.32, 0.1), UDim2.fromScale(0.74, 0.26), -45)
		makeBar(container, UDim2.fromScale(0.32, 0.1), UDim2.fromScale(0.26, 0.74), -45)
		makeBar(container, UDim2.fromScale(0.32, 0.1), UDim2.fromScale(0.74, 0.74), 45)
	end
end

local function createActionButton(
	parent: Instance,
	id: string,
	labelText: string,
	keyHint: string,
	iconType: string,
	posScale: UDim2,
	onDown: () -> (),
	onUp: (() -> ())?
)
	local btn = Instance.new("TextButton")
	btn.Name = "Btn_" .. id
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.Size = UDim2.fromScale(0.072, 0.112)
	btn.Position = posScale
	btn.BackgroundColor3 = COLORS.HudBg
	btn.BackgroundTransparency = 0.16
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = parent

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 0.92
	aspect.Parent = btn

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.22, 0)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.8
	stroke.Color = COLORS.HudBorder
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = btn

	-- Ikon geometris prosedural di bagian atas
	local iconHolder = Instance.new("Frame")
	iconHolder.Name = "IconHolder"
	iconHolder.AnchorPoint = Vector2.new(0.5, 0)
	iconHolder.Size = UDim2.fromScale(0.58, 0.54)
	iconHolder.Position = UDim2.fromScale(0.5, 0.1)
	iconHolder.BackgroundTransparency = 1
	iconHolder.Parent = btn
	buildProceduralIcon(iconHolder, iconType)

	-- Label teks kecil di bawah
	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.AnchorPoint = Vector2.new(0.5, 1)
	lbl.Size = UDim2.fromScale(0.92, 0.26)
	lbl.Position = UDim2.fromScale(0.5, 0.94)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = labelText
	lbl.TextColor3 = COLORS.SymbioteHighlight
	lbl.TextScaled = true
	lbl.Parent = btn

	-- Petunjuk tombol PC kecil di sudut atas
	local hint = Instance.new("TextLabel")
	hint.Name = "KeyHint"
	hint.AnchorPoint = Vector2.new(1, 0)
	hint.Size = UDim2.fromScale(0.28, 0.2)
	hint.Position = UDim2.fromScale(0.93, 0.06)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.Code
	hint.Text = keyHint
	hint.TextColor3 = Color3.fromRGB(145, 155, 180)
	hint.TextScaled = true
	hint.Parent = btn

	ButtonVisuals[id] = { Frame = btn, Stroke = stroke, Active = false }

	btn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			onDown()
		end
	end)

	btn.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if onUp then
				onUp()
			end
		end
	end)
end

local function buildHUD()
	if ScreenGui then
		ScreenGui:Destroy()
	end

	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "SymbioteUltimateHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	ScreenGui = gui

	-- 1. Crosshair Lingkaran di Tengah Layar
	local chRing = makeRing(gui, UDim2.fromOffset(26, 26), UDim2.fromScale(0.5, 0.5), 2, COLORS.SymbioteHighlight)
	chRing.Name = "CrosshairRing"
	CrosshairRing = chRing
	makeBar(chRing, UDim2.fromOffset(4, 4), UDim2.fromScale(0.5, 0.5), 0, COLORS.SymbioteHighlight)

	-- 2. Bar Status + Charge Bar di Atas Tengah
	local topPanel = Instance.new("Frame")
	topPanel.Name = "TopStatusPanel"
	topPanel.AnchorPoint = Vector2.new(0.5, 0)
	topPanel.Size = UDim2.fromScale(0.24, 0.068)
	topPanel.Position = UDim2.fromScale(0.5, 0.022)
	topPanel.BackgroundColor3 = COLORS.HudBg
	topPanel.BackgroundTransparency = 0.18
	topPanel.Parent = gui

	local topCorner = Instance.new("UICorner")
	topCorner.CornerRadius = UDim.new(0.28, 0)
	topCorner.Parent = topPanel

	local topStroke = Instance.new("UIStroke")
	topStroke.Thickness = 1.6
	topStroke.Color = COLORS.HudBorder
	topStroke.Parent = topPanel

	local sLabel = Instance.new("TextLabel")
	sLabel.Name = "StatusText"
	sLabel.AnchorPoint = Vector2.new(0.5, 0)
	sLabel.Size = UDim2.fromScale(0.92, 0.44)
	sLabel.Position = UDim2.fromScale(0.5, 0.08)
	sLabel.BackgroundTransparency = 1
	sLabel.Font = Enum.Font.GothamBlack
	sLabel.Text = "SYMBIOTE ACTIVE"
	sLabel.TextColor3 = COLORS.SymbioteHighlight
	sLabel.TextScaled = true
	sLabel.Parent = topPanel
	StatusLabel = sLabel

	local barTrack = Instance.new("Frame")
	barTrack.Name = "ChargeTrack"
	barTrack.AnchorPoint = Vector2.new(0.5, 0)
	barTrack.Size = UDim2.fromScale(0.86, 0.24)
	barTrack.Position = UDim2.fromScale(0.5, 0.6)
	barTrack.BackgroundColor3 = Color3.fromRGB(24, 26, 35)
	barTrack.BorderSizePixel = 0
	barTrack.Parent = topPanel

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = barTrack

	local fill = Instance.new("Frame")
	fill.Name = "ChargeFill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = COLORS.ChargeLow
	fill.BorderSizePixel = 0
	fill.Parent = barTrack
	ChargeFill = fill

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	-- Penanda garis threshold 48% Hulk Slam
	local marker = Instance.new("Frame")
	marker.Name = "SlamThresholdMarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Size = UDim2.new(0, 2, 1.35, 0)
	marker.Position = UDim2.fromScale(0.48, 0.5)
	marker.BackgroundColor3 = COLORS.SymbioteHighlight
	marker.BorderSizePixel = 0
	marker.Parent = barTrack

	local cLabel = Instance.new("TextLabel")
	cLabel.Name = "ChargeText"
	cLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	cLabel.Size = UDim2.fromScale(0.4, 0.9)
	cLabel.Position = UDim2.fromScale(0.5, 0.5)
	cLabel.BackgroundTransparency = 1
	cLabel.Font = Enum.Font.GothamBold
	cLabel.Text = "JUMP 0%"
	cLabel.TextColor3 = Color3.fromRGB(210, 215, 230)
	cLabel.TextScaled = true
	cLabel.Parent = barTrack
	ChargePercentLabel = cLabel

	-- 3. Tata Letak Tombol (Agak masuk dari pojok layar, tidak menghalangi pandangan tengah)
	-- Sisi Kiri-Tengah: WALL WALK, TERBALIK
	createActionButton(gui, "WALLWALK", "WALL WALK", "C", "WALLWALK", UDim2.fromScale(0.16, 0.44), toggleWallWalk, nil)
	createActionButton(gui, "TERBALIK", "TERBALIK", "V", "TERBALIK", UDim2.fromScale(0.16, 0.57), toggleUpsideDown, nil)

	-- Sisi Bawah-Tengah: LOMPAT, JARING ZIP, AYUN
	createActionButton(gui, "LOMPAT", "LOMPAT", "Z", "LOMPAT", UDim2.fromScale(0.38, 0.80), startJumpCharge, releaseJumpCharge)
	createActionButton(gui, "WEBZIP", "JARING ZIP", "Q", "WEBZIP", UDim2.fromScale(0.50, 0.82), startWebZipAim, releaseWebZip)
	createActionButton(gui, "AYUN", "AYUN", "E", "AYUN", UDim2.fromScale(0.62, 0.80), startSwing, function()
		stopSwing(true)
	end)

	-- Sisi Kanan-Tengah: TEMBAK, SLOW WEB, GRAB
	createActionButton(gui, "TEMBAK", "TEMBAK", "R", "TEMBAK", UDim2.fromScale(0.84, 0.40), function()
		State.RapidFireHeld = true
		State.LastRapidFireTime = 0
	end, function()
		State.RapidFireHeld = false
	end)
	createActionButton(gui, "SLOWWEB", "SLOW WEB", "X", "SLOWWEB", UDim2.fromScale(0.84, 0.53), function()
		fireWebProjectile(true)
	end, nil)
	createActionButton(gui, "GRAB", "GRAB", "G", "GRAB", UDim2.fromScale(0.84, 0.66), handleVenomGrabToggle, nil)
end

local function updateHUD(dt: number)
	-- Update status text
	if StatusLabel then
		if State.GrabbedTarget then
			StatusLabel.Text = "VENOM GRAB ACTIVE [SLAM]"
		elseif State.FrogWallCling then
			StatusLabel.Text = "WALL CLING [FROG POSE]"
		elseif State.SwingAttached then
			StatusLabel.Text = State.CrouchedSwing and "CROUCHED WEB SWING" or "SYMBIOTE WEB SWING"
		elseif State.WebZipHeld then
			StatusLabel.Text = "WEB ZIP AIMING"
		elseif State.WebZipLaunching then
			StatusLabel.Text = "WEB ZIP LAUNCH"
		elseif State.WallWalkingActive then
			StatusLabel.Text = "AUTO WALL WALK"
		elseif State.UpsideDownEnabled then
			StatusLabel.Text = "INVERTED WEB HANG"
		elseif State.SuperheroLandingTimer > 0 then
			StatusLabel.Text = "HULK GROUND SLAM"
		else
			StatusLabel.Text = "DOC OCK SYMBIOTE STANCE"
		end
	end

	-- Update Jump Charge Bar
	if ChargeFill and ChargePercentLabel then
		local displayPct = State.JumpHeld and State.JumpCharge or (State.PendingHulkSlam and State.SlamIntensity or 0)
		ChargeFill.Size = UDim2.fromScale(math.clamp(displayPct, 0, 1), 1)
		ChargeFill.BackgroundColor3 = (displayPct >= 0.48) and COLORS.ChargeReady or COLORS.ChargeLow
		if State.JumpHeld then
			ChargePercentLabel.Text = string.format("CHARGE %d%%", math.floor(displayPct * 100))
		elseif State.PendingHulkSlam then
			ChargePercentLabel.Text = "SLAM ARMED"
		else
			ChargePercentLabel.Text = "JUMP POWER"
		end
	end

	-- Update visual tombol aktif
	local activeStates: { [string]: boolean } = {
		WALLWALK = State.WallWalkEnabled,
		TERBALIK = State.UpsideDownEnabled,
		LOMPAT = State.JumpHeld,
		WEBZIP = State.WebZipHeld or State.WebZipLaunching,
		AYUN = State.SwingHeld or State.FrogWallCling,
		TEMBAK = State.RapidFireHeld,
		SLOWWEB = false,
		GRAB = State.GrabbedTarget ~= nil,
	}

	for id, vis in pairs(ButtonVisuals) do
		local isAct = activeStates[id] == true
		vis.Stroke.Color = isAct and COLORS.HudActive or COLORS.HudBorder
		vis.Stroke.Thickness = isAct and 2.5 or 1.6
		vis.Frame.BackgroundTransparency = isAct and 0.04 or 0.18
	end

	-- Crosshair subtle pulse
	if CrosshairRing then
		local targetSize = (State.RapidFireHeld or State.WebZipHeld) and 34 or 26
		local curSize = CrosshairRing.Size.X.Offset
		local nextSize = curSize + (targetSize - curSize) * math.min(1, dt * 15)
		CrosshairRing.Size = UDim2.fromOffset(nextSize, nextSize)
	end
end

-- ============================================================================
-- 13. INPUT KEYBOARD PC (E, Q, Z, C, V, R, X, G)
-- ============================================================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.E then
		startSwing()
	elseif key == Enum.KeyCode.Q then
		startWebZipAim()
	elseif key == Enum.KeyCode.Z then
		startJumpCharge()
	elseif key == Enum.KeyCode.C then
		toggleWallWalk()
	elseif key == Enum.KeyCode.V then
		toggleUpsideDown()
	elseif key == Enum.KeyCode.R then
		State.RapidFireHeld = true
		State.LastRapidFireTime = 0
	elseif key == Enum.KeyCode.X then
		fireWebProjectile(true)
	elseif key == Enum.KeyCode.G then
		handleVenomGrabToggle()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local key = input.KeyCode
	if key == Enum.KeyCode.E then
		stopSwing(true)
	elseif key == Enum.KeyCode.Q then
		releaseWebZip()
	elseif key == Enum.KeyCode.Z then
		releaseJumpCharge()
	elseif key == Enum.KeyCode.R then
		State.RapidFireHeld = false
	end
end)

-- ============================================================================
-- 14. MAIN SIMULATION LOOP (HEARTBEAT & STEPPED)
-- ============================================================================
local function setWallLock(enabled: boolean, targetPos: Vector3?, targetCF: CFrame?)
	if not WallAlignPos or not WallAlignOri then
		return
	end
	WallAlignPos.Enabled = enabled
	WallAlignOri.Enabled = enabled
	if enabled and targetPos and targetCF then
		WallAlignPos.Position = targetPos
		WallAlignOri.CFrame = targetCF
	end
end

local function onCharacterAdded(char: Model)
	Character = char
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local root = char:WaitForChild("HumanoidRootPart") :: BasePart
	Humanoid = hum
	RootPart = root
	BaseHipHeight = hum.HipHeight

	-- Reset states
	State.SwingHeld = false
	State.SwingShooting = false
	State.SwingAttached = false
	State.FrogWallCling = false
	State.CrouchedSwing = false
	State.WebZipHeld = false
	State.WebZipLaunching = false
	State.JumpHeld = false
	State.JumpCharge = 0
	State.PendingHulkSlam = false
	State.SuperheroLandingTimer = 0
	State.WallWalkEnabled = false
	State.WallWalkingActive = false
	State.UpsideDownEnabled = false
	State.RapidFireHeld = false
	State.GrabbedTarget = nil

	-- Folder efek & suara
	if FXFolder then
		FXFolder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "SymbioteFX_" .. LocalPlayer.UserId
	folder.Parent = Workspace
	FXFolder = folder

	setupSounds(folder)
	enforceAntiRagdoll(char, hum)
	mapJoints(char)

	TorsoPart = (char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) :: BasePart?
	RightHandPart = (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")) :: BasePart?
	LeftHandPart = (char:FindFirstChild("LeftHand") or char:FindFirstChild("Left Arm")) :: BasePart?
	LeftFootPart = (char:FindFirstChild("LeftFoot") or char:FindFirstChild("Left Leg")) :: BasePart?
	RightFootPart = (char:FindFirstChild("RightFoot") or char:FindFirstChild("Right Leg")) :: BasePart?

	-- Attachment & Movers untuk Wall Cling / Wall Walk / Upside Down
	local rootAtt = Instance.new("Attachment")
	rootAtt.Name = "SymbioteMoverAtt"
	rootAtt.Parent = root

	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = rootAtt
	ap.MaxForce = 180000
	ap.MaxVelocity = 160
	ap.Responsiveness = 45
	ap.Enabled = false
	ap.Parent = root
	WallAlignPos = ap

	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = rootAtt
	ao.MaxTorque = 180000
	ao.MaxAngularVelocity = 80
	ao.Responsiveness = 45
	ao.Enabled = false
	ao.Parent = root
	WallAlignOri = ao

	buildTentacles()
end

RunService.Heartbeat:Connect(function(dt: number)
	if not Character or not Humanoid or not RootPart or Humanoid.Health <= 0 then
		return
	end

	local rayParams = getRayParams()
	local isFloorGrounded = (Humanoid.FloorMaterial ~= Enum.Material.Air)

	-- 1. Deteksi pendaratan Hulk Ground Slam
	if not isFloorGrounded and not State.FrogWallCling and not State.WallWalkingActive and not State.UpsideDownEnabled then
		State.WasAirborne = true
	elseif isFloorGrounded and State.WasAirborne then
		State.WasAirborne = false
		if State.PendingHulkSlam then
			State.PendingHulkSlam = false
			local groundHit = Workspace:Raycast(RootPart.Position, Vector3.new(0, -10, 0), rayParams)
			local hitPos = groundHit and groundHit.Position or (RootPart.Position - Vector3.new(0, BaseHipHeight + 1, 0))
			local hitNorm = groundHit and groundHit.Normal or Vector3.yAxis
			triggerHulkGroundSlam(hitPos, hitNorm, State.SlamIntensity)
		end
	end

	if State.SuperheroLandingTimer > 0 then
		State.SuperheroLandingTimer = math.max(0, State.SuperheroLandingTimer - dt)
	end
	if State.GrabSlamAnimTimer > 0 then
		State.GrabSlamAnimTimer = math.max(0, State.GrabSlamAnimTimer - dt)
	end

	-- 2. Jump Charge pengisian tenaga
	if State.JumpHeld then
		State.JumpCharge = math.clamp(State.JumpCharge + dt * 0.88, 0, 1)
	end

	-- 3. Rapid Fire Web
	if State.RapidFireHeld and (os.clock() - State.LastRapidFireTime) >= 0.16 then
		State.LastRapidFireTime = os.clock()
		fireWebProjectile(false)
	end

	-- 4. Update Venom Back Grab target posisi
	if State.GrabbedTarget then
		local tHum = State.GrabbedTarget:FindFirstChildOfClass("Humanoid")
		local tRoot = State.GrabbedTarget:FindFirstChild("HumanoidRootPart") :: BasePart?
			or State.GrabbedTarget:FindFirstChild("Torso") :: BasePart?
			or State.GrabbedTarget.PrimaryPart
		if not tHum or tHum.Health <= 0 or not tRoot or not tRoot.Parent then
			State.GrabbedTarget = nil
		else
			local holdCF = RootPart.CFrame * CFrame.new(0, 2.2, -5.0)
			tRoot.CFrame = tRoot.CFrame:Lerp(holdCF, math.min(1, dt * 18))
			tRoot.AssemblyLinearVelocity = Vector3.zero
			tRoot.AssemblyAngularVelocity = Vector3.zero
		end
	end

	-- 5. Logika Ayunan Keliling Bangunan 1-by-1 & Wall Frog Cling
	if State.SwingHeld and ActiveSwingWeb then
		local handPos = (RightHandPart or RootPart).Position
		if State.SwingShooting then
			-- Jaring melesat keluar dulu sebelum pose/gaya ayunan aktif!
			State.SwingShootAlpha = math.min(1, State.SwingShootAlpha + dt * 9.5)
			local tipPos = handPos:Lerp(State.SwingAnchorPos, State.SwingShootAlpha)
			if ActiveSwingWeb.AnchorPart then
				ActiveSwingWeb.AnchorPart.CFrame = CFrame.new(tipPos)
			end
			if State.SwingShootAlpha >= 1 then
				State.SwingShooting = false
				State.SwingAttached = true
				State.SwingRopeLength = math.clamp((State.SwingAnchorPos - RootPart.Position).Magnitude * 0.92, 16, 155)
				playSound("WebHit", 0.94, 1.06, 0.88)

				-- Dorongan awal mengayun ke depan
				local camFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
				if camFlat.Magnitude > 1e-3 then
					camFlat = camFlat.Unit
				end
				RootPart.AssemblyLinearVelocity += camFlat * 34 + Vector3.new(0, 14, 0)
			end
		elseif State.SwingAttached then
			if ActiveSwingWeb.AnchorPart then
				ActiveSwingWeb.AnchorPart.CFrame = CFrame.new(State.SwingAnchorPos)
			end

			-- Cek apakah tubuh menyentuh sisi bangunan saat berayun -> Pose Jongkok Kodok!
			local vel = RootPart.AssemblyLinearVelocity
			local probeDir = (vel.Magnitude > 4) and vel.Unit or RootPart.CFrame.LookVector
			local wallHit = Workspace:Spherecast(RootPart.Position, 1.35, probeDir * 2.2, rayParams)
			if wallHit and math.abs(wallHit.Normal.Y) < 0.52 then
				stopSwing(false)
				State.FrogWallCling = true
				State.FrogWallNormal = wallHit.Normal
				State.LastSwingPart = wallHit.Instance:IsA("BasePart") and wallHit.Instance or nil
				playSound("WebHit", 0.88, 0.98, 0.75)

				local clingPos = wallHit.Position + wallHit.Normal * 1.25
				local clingCF = CFrame.lookAt(clingPos, clingPos - wallHit.Normal, Vector3.yAxis)
					* CFrame.Angles(math.rad(16), 0, 0)
				setWallLock(true, clingPos, clingCF)
				RootPart.AssemblyLinearVelocity = Vector3.zero
			else
				-- Fisika pendulum ayunan
				local toAnchor = State.SwingAnchorPos - RootPart.Position
				local dist = toAnchor.Magnitude
				local ropeDir = (dist > 1e-3) and (toAnchor / dist) or Vector3.yAxis

				local camLook = Camera.CFrame.LookVector
				local forwardDrive = Vector3.new(camLook.X, 0, camLook.Z)
				if forwardDrive.Magnitude > 1e-3 then
					forwardDrive = forwardDrive.Unit
				end

				-- Tambah akselerasi ayunan ke depan & tarik lembut ke arah titik kait
				vel += forwardDrive * (68 * dt) + ropeDir * (38 * dt)

				if dist > State.SwingRopeLength then
					local radialSpeed = vel:Dot(ropeDir)
					if radialSpeed < 0 then
						vel -= ropeDir * radialSpeed
					end
					vel += ropeDir * ((dist - State.SwingRopeLength) * 14)
				end

				if vel.Magnitude > 118 then
					vel = vel.Unit * 118
				end
				RootPart.AssemblyLinearVelocity = vel

				-- Arahkan tubuh menghadap arah luncuran
				local horizMove = Vector3.new(vel.X, 0, vel.Z)
				if horizMove.Magnitude > 2 then
					local targetLook = CFrame.lookAt(RootPart.Position, RootPart.Position + horizMove.Unit, Vector3.yAxis)
					RootPart.CFrame = RootPart.CFrame:Lerp(targetLook, math.min(1, dt * 10))
				end
			end
		end
	end

	-- 6. Frog Wall Cling Lock
	if State.FrogWallCling then
		Humanoid.AutoRotate = false
	end

	-- 7. Web Zip (Tahan & Lepas)
	if State.WebZipHeld then
		-- Tahan melayang ringan saat membidik
		local vel = RootPart.AssemblyLinearVelocity
		RootPart.AssemblyLinearVelocity = Vector3.new(vel.X * 0.88, math.max(vel.Y, -2.5), vel.Z * 0.88)
		local aimFlat = Vector3.new(State.WebZipAimPos.X - RootPart.Position.X, 0, State.WebZipAimPos.Z - RootPart.Position.Z)
		if aimFlat.Magnitude > 0.5 then
			local lookCF = CFrame.lookAt(RootPart.Position, RootPart.Position + aimFlat.Unit, Vector3.yAxis)
			RootPart.CFrame = RootPart.CFrame:Lerp(lookCF, math.min(1, dt * 14))
		end
	elseif State.WebZipLaunching then
		State.WebZipTimer += dt
		State.WebZipSpin += dt * 18 -- Berputar cepat di udara
		local targetDest = State.WebZipAimPos + State.WebZipAimNormal * 2.8
		local toDest = targetDest - RootPart.Position
		local dist = toDest.Magnitude

		if dist < 6.5 or State.WebZipTimer > 0.65 then
			State.WebZipLaunching = false
			destroySymbioteWeb(ActiveZipWeb)
			ActiveZipWeb = nil
			-- Lompatan akrobatik kecil di ujung tarikan
			local fwd = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
			if fwd.Magnitude > 1e-3 then
				fwd = fwd.Unit
			end
			RootPart.AssemblyLinearVelocity = fwd * 28 + Vector3.new(0, 26, 0)
		else
			RootPart.AssemblyLinearVelocity = toDest.Unit * 138
		end
	end

	-- 8. Auto Wall Walk
	if State.WallWalkEnabled and not State.SwingAttached and not State.WebZipLaunching then
		local moveDir = Humanoid.MoveDirection
		local checkDir = (moveDir.Magnitude > 0.1) and moveDir.Unit or RootPart.CFrame.LookVector
		local wallHit = Workspace:Raycast(RootPart.Position, checkDir * 3.6, rayParams)
		if not wallHit and State.WallWalkingActive then
			-- Cek ke arah dinding yang sedang dipanjat agar tetap menempel
			wallHit = Workspace:Raycast(RootPart.Position, -State.WallWalkNormal * 4.2, rayParams)
		end

		if wallHit and math.abs(wallHit.Normal.Y) < 0.48 then
			State.WallWalkingActive = true
			State.WallWalkNormal = wallHit.Normal
			Humanoid.AutoRotate = false

			local wallNormal = wallHit.Normal
			local wallUp = (Vector3.yAxis - wallNormal * Vector3.yAxis:Dot(wallNormal)).Unit
			local wallRight = wallUp:Cross(wallNormal).Unit

			local climbInput = 0
			local sideInput = 0
			if moveDir.Magnitude > 0.1 then
				-- Maju ke arah tembok berarti memanjat ke atas
				local intoWall = -moveDir:Dot(wallNormal)
				local alongWall = moveDir:Dot(wallRight)
				climbInput = math.clamp(intoWall + moveDir.Y, -1, 1)
				sideInput = alongWall
			end

			local moveVec = (wallUp * climbInput + wallRight * sideInput)
			if moveVec.Magnitude > 1 then
				moveVec = moveVec.Unit
			end

			local nextPos = wallHit.Position + wallNormal * 1.65 + moveVec * (24 * dt)
			local faceUp = (moveVec.Magnitude > 0.15) and moveVec.Unit or wallUp
			local targetCF = CFrame.fromMatrix(nextPos, faceUp:Cross(wallNormal).Unit, wallNormal, -faceUp)

			setWallLock(true, nextPos, targetCF)
			RootPart.AssemblyLinearVelocity = Vector3.zero
			State.CrawlCycle += dt * (moveVec.Magnitude * 11)
		else
			State.WallWalkingActive = false
		end
	end

	-- 9. Glantungan Terbalik
	if State.UpsideDownEnabled then
		Humanoid.AutoRotate = false
		local t = os.clock()
		local sway = Vector3.new(math.sin(t * 1.4) * 1.25, 0, math.cos(t * 1.1) * 1.25)
		local hangPos = State.UpsideDownAnchor - Vector3.new(0, State.UpsideDownLength, 0) + sway
		local lookFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
		if lookFlat.Magnitude < 1e-3 then
			lookFlat = Vector3.zAxis
		else
			lookFlat = lookFlat.Unit
		end
		local hangCF = CFrame.lookAt(hangPos, hangPos + lookFlat, Vector3.yAxis)
		setWallLock(true, hangPos, hangCF)
		RootPart.AssemblyLinearVelocity = Vector3.zero
	end

	-- Lepas kunci WallLock jika tidak ada mode tempel yang aktif
	if not State.FrogWallCling and not State.WallWalkingActive and not State.UpsideDownEnabled then
		setWallLock(false)
		Humanoid.AutoRotate = true
	end

	-- 10. HipHeight Gaya Doctor Octopus (HipHeight + 1.35 saat idle/walk/run di darat)
	local isGroundedWalkMode = isFloorGrounded
		and not State.SwingHeld
		and not State.SwingAttached
		and not State.FrogWallCling
		and not State.WebZipHeld
		and not State.WebZipLaunching
		and not State.WallWalkingActive
		and not State.UpsideDownEnabled
		and State.SuperheroLandingTimer <= 0

	local targetHip = isGroundedWalkMode and (BaseHipHeight + 1.35) or BaseHipHeight
	Humanoid.HipHeight = Humanoid.HipHeight + (targetHip - Humanoid.HipHeight) * math.min(1, dt * 12)

	-- 11. Update Tentakel & HUD
	updateTentacles(dt, isGroundedWalkMode)
	updateHUD(dt)
end)

-- Jalankan override Motor6D di Stepped agar selalu menimpa animasi bawaan Roblox dengan halus
RunService.Stepped:Connect(function(_, dt: number)
	if not Character or not Humanoid or not RootPart then
		return
	end
	local isFloorGrounded = (Humanoid.FloorMaterial ~= Enum.Material.Air)
	local isGroundedWalkMode = isFloorGrounded
		and not State.SwingHeld
		and not State.SwingAttached
		and not State.FrogWallCling
		and not State.WebZipHeld
		and not State.WebZipLaunching
		and not State.WallWalkingActive
		and not State.UpsideDownEnabled
		and State.SuperheroLandingTimer <= 0

	updateProceduralPoses(dt, os.clock(), isGroundedWalkMode)
end)

-- Getaran Kamera (Screen Tremor) saat Hulk Ground Slam / Banting Grab
RunService:BindToRenderStep("SymbioteCameraShake", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	if State.ShakeIntensity > 0.01 then
		local mag = State.ShakeIntensity * 0.42
		local offset = Vector3.new(
			(math.random() * 2 - 1) * mag,
			(math.random() * 2 - 1) * mag,
			(math.random() * 2 - 1) * mag
		)
		Camera.CFrame = Camera.CFrame * CFrame.new(offset)
		State.ShakeIntensity = math.max(0, State.ShakeIntensity - dt * 4.2)
	end
end)

-- ============================================================================
-- 15. STARTUP
-- ============================================================================
buildHUD()

if LocalPlayer.Character then
	onCharacterAdded(LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(onCharacterAdded)