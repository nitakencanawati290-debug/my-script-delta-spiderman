--[[
	SPIDER-MAN ALL-IN-ONE MOBILE SKILL SYSTEM (SINGLE LOCALSCRIPT)
	Fitur:
	1. Web Swinging + Realistic Braided Web + Sound (132967393787479) + Smooth Slow-Mo Air Spin + Wind FX
	2. Web Zip (Dash cepat ke titik jaring + Air Spin + Sound 1x)
	3. Wall Crawling (Manjat dinding/langit-langit + Animasi merangkak 4 kaki/bayi)
	4. Super Jump (Charge ancang-ancang lutut menekuk + Getaran layar + Retakan tanah bundaran besar + Pose mendarat)
	5. Slingshot (Tarik 2 jaring jauh & rendah + Efek angin di tangan + Pose mendarat)
	6. Spider-Sense (Body ESP Highlight + Nama kecil + % Darah + Jarak Studs)
	7. Idle/Jump/Fall Changer + Kostum & Topeng Mata Spider-Man Detail
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- KONFIGURASI UTAMA
local CONFIG = {
	WebSoundId = "rbxassetid://132967393787479",
	MaxSwingRange = 220,
	MaxZipRange = 190,
	SwingBoost = 85,
	ZipSpeed = 165,
	CrawlSpeed = 24,
	SuperJumpMinPower = 85,
	SuperJumpMaxPower = 195,
	SlingshotPower = 175,
	CraterRadius = 32, -- Luas bundaran retakan tanah
}

-- FOLDER EFEK VISUAL
local VFXFolder = workspace:FindFirstChild("SpiderManVFX") or Instance.new("Folder")
VFXFolder.Name = "SpiderManVFX"
VFXFolder.Parent = workspace

-- STATE KARAKTER & SKILL
local State = {
	IsSwinging = false,
	IsZipping = false,
	WallCrawlEnabled = false,
	IsCrawlingOnWall = false,
	IsChargingJump = false,
	JumpChargeAlpha = 0,
	LastJumpChargeTier = "NONE", -- "LOW", "MID", "EXTRA"
	IsChargingSlingshot = false,
	SlingshotChargeAlpha = 0,
	AirSpinActive = false,
	AirSpinAngle = 0,
	LandingPoseTimer = 0,
	SpiderSenseEnabled = false,
	SuitEnabled = true,
	ShakeTrauma = 0,
	CrawlCycle = 0,
}

local Character, Humanoid, RootPart
local Joints = {}
local DefaultC0 = {}
local ActiveConnections = {}
local ActiveConstraints = {}
local ActiveWebVisuals = {}
local HandWindEmitters = {}
local WindLines = {}

-- ============================================================================
-- 1. UTILITAS AUDIO & EFEK VISUAL (WEB REALISTIS + ANGIN + GETARAN LAYAR)
-- ============================================================================

local function PlayWebSound(parentPart)
	local target = parentPart or RootPart
	if not target then return end
	local sound = Instance.new("Sound")
	sound.SoundId = CONFIG.WebSoundId
	sound.Volume = 1.15
	sound.PlaybackSpeed = 1
	sound.Looped = false
	sound.Parent = target
	sound:Play()
	Debris:AddItem(sound, 3)
end

local function CreateHandWindFX(char)
	HandWindEmitters = {}
	local handNames = {"LeftHand", "RightHand", "Left Arm", "Right Arm"}
	for _, name in ipairs(handNames) do
		local part = char:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local att = Instance.new("Attachment")
			att.Name = "SpiderWindAtt"
			att.Position = Vector3.new(0, -0.4, 0)
			att.Parent = part

			local pe = Instance.new("ParticleEmitter")
			pe.Name = "HandAirSwirl"
			pe.Enabled = false
			pe.Rate = 45
			pe.Lifetime = NumberRange.new(0.25, 0.45)
			pe.Speed = NumberRange.new(4, 10)
			pe.SpreadAngle = Vector2.new(35, 35)
			pe.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(0.6, 0.8),
				NumberSequenceKeypoint.new(1, 0)
			})
			pe.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.45),
				NumberSequenceKeypoint.new(1, 1)
			})
			pe.Color = ColorSequence.new(Color3.fromRGB(220, 240, 255), Color3.fromRGB(255, 255, 255))
			pe.Texture = "rbxasset://textures/particles/smoke_main.png"
			pe.RotSpeed = NumberRange.new(-360, 360)
			pe.Parent = att

			table.insert(HandWindEmitters, pe)
		end
	end
end

local function SetHandWindEnabled(enabled)
	for _, pe in ipairs(HandWindEmitters) do
		if pe and pe.Parent then
			pe.Enabled = enabled
		end
	end
end

local function CreateAirWindTrails(char)
	for _, item in ipairs(WindLines) do
		if item then item:Destroy() end
	end
	WindLines = {}

	local attachPoints = {"LeftHand", "RightHand", "LeftFoot", "RightFoot", "Left Arm", "Right Arm", "Left Leg", "Right Leg"}
	for _, partName in ipairs(attachPoints) do
		local part = char:FindFirstChild(partName)
		if part and part:IsA("BasePart") then
			local a0 = Instance.new("Attachment", part)
			a0.Position = Vector3.new(0, 0.15, 0)
			local a1 = Instance.new("Attachment", part)
			a1.Position = Vector3.new(0, -0.15, 0)

			local trail = Instance.new("Trail")
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Enabled = false
			trail.Lifetime = 0.32
			trail.MinLength = 0.1
			trail.FaceCamera = true
			trail.Color = ColorSequence.new(Color3.fromRGB(235, 245, 255))
			trail.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.55),
				NumberSequenceKeypoint.new(1, 1)
			})
			trail.WidthScale = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 0)
			})
			trail.Parent = part
			table.insert(WindLines, trail)
		end
	end
end

local function SetAirTrailsEnabled(enabled)
	for _, tr in ipairs(WindLines) do
		if tr and tr.Parent then
			tr.Enabled = enabled
		end
	end
end

-- Membuat Web Realistis (Core Strand + Helix Spiral + Splatter Anchor)
local function CreateRealisticWeb(startPart, worldHitPos, playSound)
	if not startPart or not startPart.Parent then return nil end
	if playSound then
		PlayWebSound(startPart)
	end

	local anchorPart = Instance.new("Part")
	anchorPart.Name = "WebAnchorNode"
	anchorPart.Size = Vector3.new(0.6, 0.6, 0.6)
	anchorPart.Shape = Enum.PartType.Ball
	anchorPart.Color = Color3.fromRGB(245, 245, 250)
	anchorPart.Material = Enum.Material.SmoothPlastic
	anchorPart.Anchored = true
	anchorPart.CanCollide = false
	anchorPart.CanQuery = false
	anchorPart.CFrame = CFrame.new(worldHitPos)
	anchorPart.Parent = VFXFolder

	-- Jaring splatter di titik tempel
	local splat = Instance.new("Part")
	splat.Size = Vector3.new(2.2, 0.08, 2.2)
	splat.Color = Color3.fromRGB(250, 250, 255)
	splat.Material = Enum.Material.Neon
	splat.Transparency = 0.25
	splat.Anchored = true
	splat.CanCollide = false
	splat.CanQuery = false
	splat.CFrame = CFrame.new(worldHitPos) * CFrame.Angles(math.random(), math.random(), math.random())
	splat.Parent = anchorPart

	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, -0.35, 0)
	att0.Parent = startPart

	local att1 = Instance.new("Attachment")
	att1.Parent = anchorPart

	-- Beam Utama (Tebal & Elastis)
	local coreBeam = Instance.new("Beam")
	coreBeam.Attachment0 = att0
	coreBeam.Attachment1 = att1
	coreBeam.Width0 = 0.14
	coreBeam.Width1 = 0.18
	coreBeam.FaceCamera = true
	coreBeam.Color = ColorSequence.new(Color3.fromRGB(245, 247, 255), Color3.fromRGB(215, 225, 240))
	coreBeam.Transparency = NumberSequence.new(0.05)
	coreBeam.LightEmission = 0.35
	coreBeam.Segments = 24
	coreBeam.CurveSize0 = 6
	coreBeam.CurveSize1 = -4
	coreBeam.Parent = anchorPart

	-- Beam Lilitan Sekunder (Efek serat jaring Spider-Man)
	local helixBeam = Instance.new("Beam")
	helixBeam.Attachment0 = att0
	helixBeam.Attachment1 = att1
	helixBeam.Width0 = 0.24
	helixBeam.Width1 = 0.26
	helixBeam.FaceCamera = true
	helixBeam.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	helixBeam.Transparency = NumberSequence.new(0.45)
	helixBeam.LightEmission = 0.5
	helixBeam.Segments = 28
	helixBeam.CurveSize0 = -4
	helixBeam.CurveSize1 = 5
	helixBeam.Parent = anchorPart

	-- Animasi jaring menegang cepat saat ditembakkan
	TweenService:Create(coreBeam, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CurveSize0 = 0,
		CurveSize1 = 0
	}):Play()
	TweenService:Create(helixBeam, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CurveSize0 = 0.4,
		CurveSize1 = -0.4
	}):Play()

	local webObj = {
		Anchor = anchorPart,
		Att0 = att0,
		Destroy = function()
			if att0 then att0:Destroy() end
			if anchorPart then anchorPart:Destroy() end
		end
	}
	table.insert(ActiveWebVisuals, webObj)
	return webObj
end

local function ClearAllWebs()
	for _, w in ipairs(ActiveWebVisuals) do
		if w and w.Destroy then
			w.Destroy()
		end
	end
	ActiveWebVisuals = {}
end

local function ClearPhysicsConstraints()
	for _, c in ipairs(ActiveConstraints) do
		if c and c.Parent then
			c:Destroy()
		end
	end
	ActiveConstraints = {}
end

-- Efek Retakan Tanah Bundaran Besar saat mendarat dari Super Jump Mid/Extra
local function SpawnGroundCrater(centerPos, radius)
	local craterModel = Instance.new("Model")
	craterModel.Name = "SuperJumpCrater"
	craterModel.Parent = VFXFolder

	-- Lingkaran utama kawah retakan
	local mainDisc = Instance.new("Part")
	mainDisc.Shape = Enum.PartType.Cylinder
	mainDisc.Size = Vector3.new(0.25, radius * 2, radius * 2)
	mainDisc.CFrame = CFrame.new(centerPos + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90))
	mainDisc.Anchored = true
	mainDisc.CanCollide = false
	mainDisc.CanQuery = false
	mainDisc.Material = Enum.Material.Slate
	mainDisc.Color = Color3.fromRGB(45, 45, 48)
	mainDisc.Transparency = 0.15
	mainDisc.Parent = craterModel

	-- Gelombang kejut meluas (Shockwave Ring)
	local shockRing = Instance.new("Part")
	shockRing.Shape = Enum.PartType.Cylinder
	shockRing.Size = Vector3.new(0.6, 4, 4)
	shockRing.CFrame = CFrame.new(centerPos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
	shockRing.Anchored = true
	shockRing.CanCollide = false
	shockRing.CanQuery = false
	shockRing.Material = Enum.Material.Neon
	shockRing.Color = Color3.fromRGB(220, 235, 255)
	shockRing.Transparency = 0.25
	shockRing.Parent = craterModel

	TweenService:Create(shockRing, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, radius * 2.4, radius * 2.4),
		Transparency = 1
	}):Play()

	-- Garis-garis retakan radial & bongkahan batu melingkar
	local numCracks = 18
	for i = 1, numCracks do
		local angle = (i / numCracks) * math.pi * 2 + (math.random() - 0.5) * 0.2
		local crackLen = radius * (0.75 + math.random() * 0.35)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))

		local crack = Instance.new("Part")
		crack.Size = Vector3.new(math.random(6, 14) * 0.1, 0.22, crackLen)
		crack.CFrame = CFrame.lookAt(centerPos + dir * (crackLen * 0.5) + Vector3.new(0, 0.08, 0), centerPos + dir * crackLen + Vector3.new(0, 0.08, 0))
		crack.Anchored = true
		crack.CanCollide = false
		crack.CanQuery = false
		crack.Material = Enum.Material.Basalt
		crack.Color = Color3.fromRGB(22, 22, 25)
		crack.Parent = craterModel

		-- Bongkahan batu di tepi bundaran retakan
		local rock = Instance.new("Part")
		rock.Size = Vector3.new(math.random(18, 34) * 0.1, math.random(12, 24) * 0.1, math.random(18, 34) * 0.1)
		local edgePos = centerPos + dir * (radius * (0.7 + math.random() * 0.3))
		rock.CFrame = CFrame.new(edgePos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
		rock.Anchored = true
		rock.CanCollide = false
		rock.CanQuery = false
		rock.Material = Enum.Material.Concrete
		rock.Color = Color3.fromRGB(95, 95, 100)
		rock.Parent = craterModel
	end

	-- Partikel debu ledakan tanah
	local dustEmitter = Instance.new("ParticleEmitter")
	dustEmitter.Texture = "rbxasset://textures/particles/smoke_main.png"
	dustEmitter.Color = ColorSequence.new(Color3.fromRGB(140, 135, 130))
	dustEmitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 9)})
	dustEmitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1)})
	dustEmitter.Lifetime = NumberRange.new(0.6, 1.1)
	dustEmitter.Speed = NumberRange.new(25, 55)
	dustEmitter.SpreadAngle = Vector2.new(85, 85)
	dustEmitter.Rate = 0
	dustEmitter.Parent = mainDisc
	dustEmitter:Emit(45)

	-- Hilangkan perlahan setelah beberapa detik
	task.delay(4.5, function()
		for _, obj in ipairs(craterModel:GetDescendants()) do
			if obj:IsA("BasePart") then
				TweenService:Create(obj, TweenInfo.new(1.2), {Transparency = 1}):Play()
			end
		end
		Debris:AddItem(craterModel, 1.3)
	end)
end

-- ============================================================================
-- 2. KOSTUM & TOPENG SPIDER-MAN DETAIL (AUTO-APPLY)
-- ============================================================================

local function ApplySpiderManSuit(char)
	if not char then return end
	local oldSuit = char:FindFirstChild("SpiderManCustomSuit")
	if oldSuit then oldSuit:Destroy() end

	if not State.SuitEnabled then return end

	local suitFolder = Instance.new("Folder")
	suitFolder.Name = "SpiderManCustomSuit"
	suitFolder.Parent = char

	-- Hapus aksesori rambut/topi agar topeng Spider-Man terlihat bersih & detail
	for _, acc in ipairs(char:GetChildren()) do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			if handle then
				handle.Transparency = 1
			end
		end
	end

	-- Warna dasar bagian tubuh merah & biru khas Spider-Man
	local colorMap = {
		Head = Color3.fromRGB(196, 28, 34),
		UpperTorso = Color3.fromRGB(196, 28, 34),
		LowerTorso = Color3.fromRGB(22, 54, 132),
		Torso = Color3.fromRGB(196, 28, 34),
		LeftUpperArm = Color3.fromRGB(196, 28, 34),
		LeftLowerArm = Color3.fromRGB(22, 54, 132),
		LeftHand = Color3.fromRGB(196, 28, 34),
		RightUpperArm = Color3.fromRGB(196, 28, 34),
		RightLowerArm = Color3.fromRGB(22, 54, 132),
		RightHand = Color3.fromRGB(196, 28, 34),
		LeftUpperLeg = Color3.fromRGB(22, 54, 132),
		LeftLowerLeg = Color3.fromRGB(22, 54, 132),
		LeftFoot = Color3.fromRGB(196, 28, 34),
		RightUpperLeg = Color3.fromRGB(22, 54, 132),
		RightLowerLeg = Color3.fromRGB(22, 54, 132),
		RightFoot = Color3.fromRGB(196, 28, 34),
		["Left Arm"] = Color3.fromRGB(196, 28, 34),
		["Right Arm"] = Color3.fromRGB(196, 28, 34),
		["Left Leg"] = Color3.fromRGB(22, 54, 132),
		["Right Leg"] = Color3.fromRGB(22, 54, 132),
	}

	for partName, col in pairs(colorMap) do
		local part = char:FindFirstChild(partName)
		if part and part:IsA("BasePart") then
			part.Color = col
			part.Material = Enum.Material.SmoothPlastic
		end
	end

	-- Sembunyikan wajah asli agar tertutup topeng Spider-Man
	local head = char:FindFirstChild("Head")
	if head then
		for _, d in ipairs(head:GetChildren()) do
			if d:IsA("Decal") then
				d.Transparency = 1
			end
		end

		-- Fungsi pembuat mata lensa Spider-Man (Bingkai hitam + Lensa putih menyipit)
		local function CreateSpiderEye(sideMultiplier)
			local frame = Instance.new("Part")
			frame.Name = "SpiderEyeFrame"
			frame.Size = Vector3.new(0.46, 0.34, 0.14)
			frame.Color = Color3.fromRGB(18, 18, 22)
			frame.Material = Enum.Material.SmoothPlastic
			frame.CanCollide = false
			frame.CanQuery = false
			frame.Massless = true
			frame.Parent = suitFolder

			local weldF = Instance.new("Weld")
			weldF.Part0 = head
			weldF.Part1 = frame
			weldF.C0 = CFrame.new(0.24 * sideMultiplier, 0.12, -0.53)
				* CFrame.Angles(math.rad(-8), math.rad(-18 * sideMultiplier), math.rad(22 * sideMultiplier))
			weldF.Parent = frame

			local lens = Instance.new("Part")
			lens.Name = "SpiderEyeLens"
			lens.Size = Vector3.new(0.35, 0.23, 0.15)
			lens.Color = Color3.fromRGB(248, 250, 255)
			lens.Material = Enum.Material.Neon
			lens.CanCollide = false
			lens.CanQuery = false
			lens.Massless = true
			lens.Parent = suitFolder

			local weldL = Instance.new("Weld")
			weldL.Part0 = frame
			weldL.Part1 = lens
			weldL.C0 = CFrame.new(0, 0, -0.01)
			weldL.Parent = lens
		end

		CreateSpiderEye(-1) -- Mata Kiri
		CreateSpiderEye(1)  -- Mata Kanan

		-- Garis jaring halus di atas dahi topeng
		for i = -1, 1 do
			local webLine = Instance.new("Part")
			webLine.Size = Vector3.new(0.03, 0.45, 0.04)
			webLine.Color = Color3.fromRGB(35, 10, 12)
			webLine.Material = Enum.Material.SmoothPlastic
			webLine.CanCollide = false
			webLine.CanQuery = false
			webLine.Massless = true
			webLine.Parent = suitFolder

			local w = Instance.new("Weld")
			w.Part0 = head
			w.Part1 = webLine
			w.C0 = CFrame.new(i * 0.14, 0.34, -0.52) * CFrame.Angles(math.rad(-15), 0, math.rad(-i * 12))
			w.Parent = webLine
		end
	end

	-- Emblem Laba-Laba Putih di Dada & Punggung (Advanced Suit PS4 Style)
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if torso then
		local function BuildSpiderEmblem(zOffset, isBack)
			local core = Instance.new("Part")
			core.Size = Vector3.new(0.32, 0.52, 0.08)
			core.Color = isBack and Color3.fromRGB(245, 245, 250) or Color3.fromRGB(250, 250, 255)
			core.Material = Enum.Material.Neon
			core.CanCollide = false
			core.CanQuery = false
			core.Massless = true
			core.Parent = suitFolder

			local wCore = Instance.new("Weld")
			wCore.Part0 = torso
			wCore.Part1 = core
			wCore.C0 = CFrame.new(0, 0.05, zOffset)
			wCore.Parent = core

			-- 8 Kaki Laba-Laba di dada/punggung
			local legAngles = {35, 65, -35, -65}
			for _, deg in ipairs(legAngles) do
				for _, side in ipairs({-1, 1}) do
					local leg = Instance.new("Part")
					leg.Size = Vector3.new(0.55, 0.06, 0.07)
					leg.Color = Color3.fromRGB(250, 250, 255)
					leg.Material = Enum.Material.Neon
					leg.CanCollide = false
					leg.CanQuery = false
					leg.Massless = true
					leg.Parent = suitFolder

					local wl = Instance.new("Weld")
					wl.Part0 = core
					wl.Part1 = leg
					wl.C0 = CFrame.new(0.28 * side, (deg > 0 and 0.12 or -0.12), 0) * CFrame.Angles(0, 0, math.rad(deg * side))
					wl.Parent = leg
				end
			end
		end

		BuildSpiderEmblem(-0.56, false) -- Dada
		BuildSpiderEmblem(0.56, true)   -- Punggung
	end

	-- Web-Shooters (Pelontar Jaring di kedua pergelangan tangan)
	for _, armName in ipairs({"LeftLowerArm", "RightLowerArm", "Left Arm", "Right Arm"}) do
		local arm = char:FindFirstChild(armName)
		if arm and arm:IsA("BasePart") then
			local cuff = Instance.new("Part")
			cuff.Size = Vector3.new(arm.Size.X + 0.08, 0.22, arm.Size.Z + 0.08)
			cuff.Color = Color3.fromRGB(235, 238, 245)
			cuff.Material = Enum.Material.Metal
			cuff.CanCollide = false
			cuff.CanQuery = false
			cuff.Massless = true
			cuff.Parent = suitFolder

			local wc = Instance.new("Weld")
			wc.Part0 = arm
			wc.Part1 = cuff
			wc.C0 = CFrame.new(0, -arm.Size.Y * 0.32, 0)
			wc.Parent = cuff
		end
	end
end

-- ============================================================================
-- 3. SISTEM POSE & ANIMASI PROSEDURAL (SESUAI FOTO KE-1 & FOTO KE-2)
-- ============================================================================

local function CacheJoints(char)
	Joints = {}
	DefaultC0 = {}
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("Motor6D") then
			Joints[desc.Name] = desc
			DefaultC0[desc.Name] = desc.C0
		end
	end
end

local function ApplyJointOffset(jointName, targetOffsetCFrame, alpha)
	local motor = Joints[jointName]
	local baseC0 = DefaultC0[jointName]
	if motor and baseC0 then
		local desired = baseC0 * targetOffsetCFrame
		motor.C0 = motor.C0:Lerp(desired, alpha)
	end
end

local function ResetAllJoints(alpha)
	for name, motor in pairs(Joints) do
		local baseC0 = DefaultC0[name]
		if motor and baseC0 then
			motor.C0 = motor.C0:Lerp(baseC0, alpha)
		end
	end
end

-- Pose Spider-Man Crouch / Landing Ikonik (Persis Foto Referensi)
local function ApplySpiderCrouchPose(alpha)
	if Joints["Root"] then
		-- R15 Rig
		ApplyJointOffset("Root", CFrame.new(0, -1.25, 0) * CFrame.Angles(math.rad(-22), math.rad(18), 0), alpha)
		ApplyJointOffset("Waist", CFrame.Angles(math.rad(-14), math.rad(-10), 0), alpha)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(30), math.rad(-12), 0), alpha)

		-- Tangan kiri menyentuh tanah di depan
		ApplyJointOffset("LeftShoulder", CFrame.new(0, -0.1, -0.15) * CFrame.Angles(math.rad(68), math.rad(-10), math.rad(-12)), alpha)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(12), 0, 0), alpha)

		-- Tangan kanan ditarik ke belakang mengepal
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(-48), math.rad(15), math.rad(28)), alpha)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(72), 0, 0), alpha)

		-- Kaki kiri menekuk tajam ke depan
		ApplyJointOffset("LeftHip", CFrame.new(0, 0.35, -0.2) * CFrame.Angles(math.rad(82), math.rad(15), math.rad(-18)), alpha)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-118), 0, 0), alpha)
		ApplyJointOffset("LeftAnkle", CFrame.Angles(math.rad(32), 0, 0), alpha)

		-- Kaki kanan menjulur panjang ke samping
		ApplyJointOffset("RightHip", CFrame.new(0.25, 0.35, 0) * CFrame.Angles(math.rad(12), math.rad(-25), math.rad(64)), alpha)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-14), 0, 0), alpha)
		ApplyJointOffset("RightAnkle", CFrame.Angles(math.rad(10), 0, math.rad(-35)), alpha)
	elseif Joints["RootJoint"] then
		-- R6 Rig Fallback
		ApplyJointOffset("RootJoint", CFrame.new(0, 0, -1.2) * CFrame.Angles(math.rad(22), 0, math.rad(18)), alpha)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(-25), 0, math.rad(-15)), alpha)
		ApplyJointOffset("Left Shoulder", CFrame.Angles(math.rad(65), 0, math.rad(-15)), alpha)
		ApplyJointOffset("Right Shoulder", CFrame.Angles(math.rad(-45), 0, math.rad(30)), alpha)
		ApplyJointOffset("Left Hip", CFrame.Angles(math.rad(75), 0, math.rad(-25)), alpha)
		ApplyJointOffset("Right Hip", CFrame.Angles(math.rad(-10), 0, math.rad(65)), alpha)
	end
end

-- Pose Ancang-Ancang Super Jump (Lutut menekuk dalam + Kedua tangan di bawah)
local function ApplySuperJumpChargePose(chargeAlpha, blend)
	local depth = 0.7 + chargeAlpha * 0.65
	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.new(0, -depth, 0) * CFrame.Angles(math.rad(-28), 0, 0), blend)
		ApplyJointOffset("Waist", CFrame.Angles(math.rad(-18), 0, 0), blend)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(38), 0, 0), blend)

		-- Kedua tangan di bawah dekat lutut/tanah
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(55), math.rad(15), math.rad(-15)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(35), 0, 0), blend)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(55), math.rad(-15), math.rad(15)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(35), 0, 0), blend)

		-- Lutut menekuk dalam
		ApplyJointOffset("LeftHip", CFrame.new(0, 0.3, -0.15) * CFrame.Angles(math.rad(75), 0, math.rad(-12)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-115), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.new(0, 0.3, -0.15) * CFrame.Angles(math.rad(75), 0, math.rad(12)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-115), 0, 0), blend)
	elseif Joints["RootJoint"] then
		ApplyJointOffset("RootJoint", CFrame.new(0, 0, -depth) * CFrame.Angles(math.rad(28), 0, 0), blend)
		ApplyJointOffset("Left Shoulder", CFrame.Angles(math.rad(55), 0, math.rad(-15)), blend)
		ApplyJointOffset("Right Shoulder", CFrame.Angles(math.rad(55), 0, math.rad(15)), blend)
		ApplyJointOffset("Left Hip", CFrame.Angles(math.rad(70), 0, math.rad(-15)), blend)
		ApplyJointOffset("Right Hip", CFrame.Angles(math.rad(70), 0, math.rad(15)), blend)
	end
end

-- Pose Slingshot (Menarik 2 jaring ke depan sambil condong ke belakang)
local function ApplySlingshotPullPose(blend)
	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.new(0, -0.55, 0.35) * CFrame.Angles(math.rad(24), 0, 0), blend)
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(105), math.rad(10), math.rad(-8)), blend)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(105), math.rad(-10), math.rad(8)), blend)
		ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(35), 0, math.rad(-10)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-45), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.Angles(math.rad(-25), 0, math.rad(10)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-35), 0, 0), blend)
	end
end

-- Pose Web Swinging (Mengayun ke atas dengan satu tangan memegang jaring)
local function ApplyWebSwingPose(blend)
	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.Angles(math.rad(22), math.rad(-12), math.rad(-8)), blend)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(158), math.rad(-10), math.rad(12)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(14), 0, 0), blend)
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(-25), 0, math.rad(-35)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(45), 0, 0), blend)
		ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(68), 0, math.rad(-10)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-95), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.Angles(math.rad(15), 0, math.rad(10)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-42), 0, 0), blend)
	elseif Joints["RootJoint"] then
		ApplyJointOffset("RootJoint", CFrame.Angles(math.rad(-20), 0, 0), blend)
		ApplyJointOffset("Right Shoulder", CFrame.Angles(math.rad(160), 0, 0), blend)
		ApplyJointOffset("Left Hip", CFrame.Angles(math.rad(60), 0, 0), blend)
	end
end

-- Pose Berputar Halus & Agak Lambat di Udara (Slow-Mo Aerial Spin)
local function ApplyAerialSpinPose(spinRad, blend)
	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.Angles(spinRad, math.sin(spinRad) * 0.25, math.cos(spinRad) * 0.15), blend)
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(45), 0, math.rad(-35)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(55), 0, 0), blend)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(45), 0, math.rad(35)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(55), 0, 0), blend)
		ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(65), 0, math.rad(-8)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-95), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.Angles(math.rad(65), 0, math.rad(8)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-95), 0, 0), blend)
	elseif Joints["RootJoint"] then
		ApplyJointOffset("RootJoint", CFrame.Angles(-spinRad, 0, 0), blend)
	end
end

-- Pose Spider-Man Jump & Freefall
local function ApplySpiderJumpFallPose(isFalling, blend)
	if Joints["Root"] then
		if isFalling then
			-- Pose jatuh / meluncur khas Spider-Man
			ApplyJointOffset("Root", CFrame.Angles(math.rad(-32), 0, 0), blend)
			ApplyJointOffset("Neck", CFrame.Angles(math.rad(35), 0, 0), blend)
			ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(35), 0, math.rad(-55)), blend)
			ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(35), 0, math.rad(55)), blend)
			ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(48), 0, math.rad(-22)), blend)
			ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-75), 0, 0), blend)
			ApplyJointOffset("RightHip", CFrame.Angles(math.rad(28), 0, math.rad(25)), blend)
			ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-55), 0, 0), blend)
		else
			-- Pose melompat naik
			ApplyJointOffset("Root", CFrame.Angles(math.rad(16), 0, 0), blend)
			ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(115), 0, math.rad(-15)), blend)
			ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(-20), 0, math.rad(25)), blend)
			ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(72), 0, math.rad(-10)), blend)
			ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-98), 0, 0), blend)
			ApplyJointOffset("RightHip", CFrame.Angles(math.rad(10), 0, math.rad(10)), blend)
			ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-35), 0, 0), blend)
		end
	end
end

-- Pose Wall Crawling & Merangkak seperti Bayi / Laba-Laba (4 Kaki)
local function ApplySpiderCrawlPose(cycle, speedFactor, blend)
	local swing = math.sin(cycle) * 0.85 * speedFactor
	local oppSwing = math.sin(cycle + math.pi) * 0.85 * speedFactor

	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.new(0, -1.25, 0) * CFrame.Angles(math.rad(-76), 0, math.sin(cycle) * 0.08 * speedFactor), blend)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(68), 0, 0), blend)

		-- Gerakan merangkak bergantian tangan & kaki berlawanan
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(85) + swing, math.rad(12), math.rad(-24)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(35) - math.abs(swing) * 0.3, 0, 0), blend)

		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(85) + oppSwing, math.rad(-12), math.rad(24)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(35) - math.abs(oppSwing) * 0.3, 0, 0), blend)

		ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(75) + oppSwing * 0.9, 0, math.rad(-22)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-105), 0, 0), blend)

		ApplyJointOffset("RightHip", CFrame.Angles(math.rad(75) + swing * 0.9, 0, math.rad(22)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-105), 0, 0), blend)
	elseif Joints["RootJoint"] then
		ApplyJointOffset("RootJoint", CFrame.new(0, 0, -1.3) * CFrame.Angles(math.rad(75), 0, 0), blend)
		ApplyJointOffset("Left Shoulder", CFrame.Angles(math.rad(85) + swing, 0, math.rad(-20)), blend)
		ApplyJointOffset("Right Shoulder", CFrame.Angles(math.rad(85) + oppSwing, 0, math.rad(20)), blend)
		ApplyJointOffset("Left Hip", CFrame.Angles(math.rad(70) + oppSwing, 0, math.rad(-20)), blend)
		ApplyJointOffset("Right Hip", CFrame.Angles(math.rad(70) + swing, 0, math.rad(20)), blend)
	end
end

-- ============================================================================
-- 4. MEKANIK SKILL (WEB SWING, WEB ZIP, WALL CRAWL, SUPER JUMP, SLINGSHOT, ESP)
-- ============================================================================

local function GetRayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {Character, VFXFolder}
	return params
end

-- 1. WEB SWINGING
local SwingData = {AnchorPos = nil, RopeLength = 0}

local function StartWebSwing()
	if not RootPart or not Humanoid or State.IsSwinging then return end
	if State.IsZipping then return end

	local camLook = Camera.CFrame.LookVector
	local forwardFlat = Vector3.new(camLook.X, 0, camLook.Z).Unit
	if forwardFlat.Magnitude ~= forwardFlat.Magnitude then
		forwardFlat = RootPart.CFrame.LookVector
	end

	-- Cari titik ayunan ke atas-depan (bangunan atau langit tinggi agar selalu bisa mengayun)
	local searchDirs = {
		(forwardFlat * 0.75 + Vector3.new(0, 0.9, 0)).Unit,
		(forwardFlat * 0.55 + Vector3.new(0, 1.1, 0) + Camera.CFrame.RightVector * 0.35).Unit,
		(forwardFlat * 0.55 + Vector3.new(0, 1.1, 0) - Camera.CFrame.RightVector * 0.35).Unit,
	}

	local hitPos = nil
	local params = GetRayParams()
	for _, dir in ipairs(searchDirs) do
		local res = workspace:Raycast(RootPart.Position + Vector3.new(0, 2, 0), dir * CONFIG.MaxSwingRange, params)
		if res and res.Position.Y > RootPart.Position.Y + 8 then
			hitPos = res.Position
			break
		end
	end

	-- Jika di area terbuka tanpa gedung tinggi, buat titik ayunan tinggi di udara
	if not hitPos then
		hitPos = RootPart.Position + forwardFlat * 65 + Vector3.new(0, 75, 0)
	end

	State.IsSwinging = true
	State.AirSpinActive = false
	State.LandingPoseTimer = 0
	Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	local rightHand = Character:FindFirstChild("RightHand") or Character:FindFirstChild("Right Arm") or RootPart
	ClearAllWebs()
	CreateRealisticWeb(rightHand, hitPos, true) -- Suara 1x saat jaring keluar

	SwingData.AnchorPos = hitPos
	SwingData.RopeLength = math.clamp((hitPos - RootPart.Position).Magnitude * 0.92, 22, 135)

	-- Dorongan awal mengayun ke atas & depan
	local currentVel = RootPart.AssemblyLinearVelocity
	RootPart.AssemblyLinearVelocity = Vector3.new(currentVel.X, math.max(currentVel.Y, 32), currentVel.Z) + forwardFlat * 35
	SetAirTrailsEnabled(true)
end

local function StopWebSwing()
	if not State.IsSwinging then return end
	State.IsSwinging = false
	SwingData.AnchorPos = nil
	ClearAllWebs()

	-- Lepas ayunan -> lompatan lepas + animasi berputar halus & agak lambat di udara
	if RootPart then
		local camLook = Camera.CFrame.LookVector
		local flatDir = Vector3.new(camLook.X, 0, camLook.Z).Unit
		if flatDir.Magnitude ~= flatDir.Magnitude then
			flatDir = RootPart.CFrame.LookVector
		end
		RootPart.AssemblyLinearVelocity = RootPart.AssemblyLinearVelocity * 0.95 + Vector3.new(0, 38, 0) + flatDir * 24
		State.AirSpinActive = true
		State.AirSpinAngle = 0
	end
end

-- 2. WEB ZIP (Dash langsung ke tujuan jaring)
local function TriggerWebZip()
	if not RootPart or not Humanoid or State.IsZipping then return end
	if State.IsSwinging then StopWebSwing() end

	local params = GetRayParams()
	local origin = Camera.CFrame.Position
	local dir = Camera.CFrame.LookVector
	local res = workspace:Raycast(origin, dir * CONFIG.MaxZipRange, params)

	local targetPos
	if res then
		targetPos = res.Position + res.Normal * 2.5
	else
		targetPos = RootPart.Position + dir * 95 + Vector3.new(0, 12, 0)
	end

	State.IsZipping = true
	State.AirSpinActive = false
	State.LandingPoseTimer = 0
	ClearAllWebs()
	ClearPhysicsConstraints()

	local hand = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm") or RootPart
	CreateRealisticWeb(hand, res and res.Position or targetPos, true) -- Suara 1x

	SetAirTrailsEnabled(true)
	SetHandWindEnabled(true)

	local att = Instance.new("Attachment", RootPart)
	local alignPos = Instance.new("AlignPosition")
	alignPos.Attachment0 = att
	alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPos.Position = targetPos
	alignPos.MaxForce = 180000
	alignPos.MaxVelocity = CONFIG.ZipSpeed
	alignPos.Responsiveness = 38
	alignPos.Parent = RootPart

	table.insert(ActiveConstraints, att)
	table.insert(ActiveConstraints, alignPos)

	-- Pantau hingga mendekati tujuan web zip
	task.spawn(function()
		local startTime = tick()
		while State.IsZipping and RootPart and (tick() - startTime) < 1.1 do
			if (RootPart.Position - targetPos).Magnitude < 6.5 then
				break
			end
			RunService.Heartbeat:Wait()
		end

		State.IsZipping = false
		ClearPhysicsConstraints()
		ClearAllWebs()
		SetHandWindEnabled(false)

		if RootPart then
			-- Pop halus ke atas dan masuk ke putaran udara slow-mo
			local forward = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z).Unit
			if forward.Magnitude ~= forward.Magnitude then forward = RootPart.CFrame.LookVector end
			RootPart.AssemblyLinearVelocity = forward * 45 + Vector3.new(0, 34, 0)
			State.AirSpinActive = true
			State.AirSpinAngle = 0
		end
	end)
end

-- 3. WALL CRAWLING (Manjat & Merangkak)
local WallAlignOri, WallVel

local function SetWallCrawl(enabled)
	State.WallCrawlEnabled = enabled
	if not enabled then
		State.IsCrawlingOnWall = false
		if WallAlignOri then WallAlignOri:Destroy() WallAlignOri = nil end
		if WallVel then WallVel:Destroy() WallVel = nil end
		if Humanoid then
			Humanoid.AutoRotate = true
			Humanoid.PlatformStand = false
		end
	end
end

-- 4. SUPER JUMP
local function StartSuperJumpCharge()
	if not RootPart or not Humanoid then return end
	if Humanoid.FloorMaterial == Enum.Material.Air then return end
	State.IsChargingJump = true
	State.JumpChargeAlpha = 0
	SetHandWindEnabled(true)
end

local function ReleaseSuperJump()
	if not State.IsChargingJump then return end
	State.IsChargingJump = false

	local alpha = State.JumpChargeAlpha
	if alpha >= 0.72 then
		State.LastJumpChargeTier = "EXTRA"
	elseif alpha >= 0.35 then
		State.LastJumpChargeTier = "MID"
	else
		State.LastJumpChargeTier = "LOW"
	end

	local power = CONFIG.SuperJumpMinPower + (CONFIG.SuperJumpMaxPower - CONFIG.SuperJumpMinPower) * alpha
	local forward = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z).Unit
	if forward.Magnitude ~= forward.Magnitude then forward = RootPart.CFrame.LookVector end

	Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	RootPart.AssemblyLinearVelocity = forward * (35 + alpha * 45) + Vector3.new(0, power, 0)

	SetAirTrailsEnabled(true)
	SetHandWindEnabled(true)
	task.delay(1.4, function()
		if not State.IsChargingJump and not State.IsChargingSlingshot then
			SetHandWindEnabled(false)
		end
	end)
end

-- 5. SLINGSHOT (Lebih jauh & agak pendek, tanpa partikel retakan, efek angin di tangan)
local function StartSlingshotCharge()
	if not RootPart or not Humanoid then return end
	if Humanoid.FloorMaterial == Enum.Material.Air then return end
	State.IsChargingSlingshot = true
	State.SlingshotChargeAlpha = 0
	SetHandWindEnabled(true)

	-- Tembakkan 2 jaring ke depan kiri & kanan sebagai titik ketapel
	ClearAllWebs()
	local camCF = Camera.CFrame
	local leftAnchor = RootPart.Position + camCF.LookVector * 55 - camCF.RightVector * 16 + Vector3.new(0, 12, 0)
	local rightAnchor = RootPart.Position + camCF.LookVector * 55 + camCF.RightVector * 16 + Vector3.new(0, 12, 0)

	local lHand = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm") or RootPart
	local rHand = Character:FindFirstChild("RightHand") or Character:FindFirstChild("Right Arm") or RootPart
	CreateRealisticWeb(lHand, leftAnchor, true)
	CreateRealisticWeb(rHand, rightAnchor, false)
end

local function ReleaseSlingshot()
	if not State.IsChargingSlingshot then return end
	State.IsChargingSlingshot = false
	ClearAllWebs()

	local alpha = math.clamp(State.SlingshotChargeAlpha, 0.25, 1)
	local forward = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z).Unit
	if forward.Magnitude ~= forward.Magnitude then forward = RootPart.CFrame.LookVector end

	State.LastJumpChargeTier = "SLINGSHOT" -- Tidak memicu partikel retakan tanah, tapi mendarat pose foto ke-2
	Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)

	-- Trajectory lebih jauh secara horizontal dan lebih rendah (agak pendek tingginya)
	local horizSpeed = CONFIG.SlingshotPower * (0.7 + alpha * 0.65)
	local vertSpeed = 48 + alpha * 24
	RootPart.AssemblyLinearVelocity = forward * horizSpeed + Vector3.new(0, vertSpeed, 0)

	SetAirTrailsEnabled(true)
	SetHandWindEnabled(true)
	task.delay(1.6, function()
		if not State.IsChargingJump and not State.IsChargingSlingshot then
			SetHandWindEnabled(false)
		end
	end)
end

-- 6. SPIDER-SENSE (Body ESP + Nama Kecil + % Darah + Studs)
local ESPObjects = {}

local function ClearSpiderSenseESP()
	for _, objs in pairs(ESPObjects) do
		if objs.Highlight then objs.Highlight:Destroy() end
		if objs.Billboard then objs.Billboard:Destroy() end
	end
	ESPObjects = {}
end

local function UpdateSpiderSenseESP()
	if not State.SpiderSenseEnabled then
		ClearSpiderSenseESP()
		return
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character then
			local pChar = plr.Character
			local pRoot = pChar:FindFirstChild("HumanoidRootPart")
			local pHum = pChar:FindFirstChildOfClass("Humanoid")
			local pHead = pChar:FindFirstChild("Head") or pRoot

			if pRoot and pHum and pHum.Health > 0 then
				if not ESPObjects[plr] or not ESPObjects[plr].Highlight or not ESPObjects[plr].Highlight.Parent then
					local hl = Instance.new("Highlight")
					hl.Name = "SpiderSenseHighlight"
					hl.Adornee = pChar
					hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					hl.FillColor = Color3.fromRGB(235, 35, 50)
					hl.OutlineColor = Color3.fromRGB(255, 220, 90)
					hl.FillTransparency = 0.55
					hl.OutlineTransparency = 0.1
					hl.Parent = pChar

					local bb = Instance.new("BillboardGui")
					bb.Name = "SpiderSenseTag"
					bb.Adornee = pHead
					bb.Size = UDim2.new(0, 140, 0, 38)
					bb.StudsOffset = Vector3.new(0, 2.6, 0)
					bb.AlwaysOnTop = true
					bb.Parent = pHead

					local txt = Instance.new("TextLabel")
					txt.Name = "InfoLabel"
					txt.Size = UDim2.fromScale(1, 1)
					txt.BackgroundTransparency = 1
					txt.Font = Enum.Font.GothamBold
					txt.TextSize = 11 -- Ukuran nama & info agak kecil dan rapi
					txt.TextColor3 = Color3.fromRGB(255, 255, 255)
					txt.TextStrokeTransparency = 0.25
					txt.TextStrokeColor3 = Color3.fromRGB(15, 15, 20)
					txt.Parent = bb

					ESPObjects[plr] = {Highlight = hl, Billboard = bb, Label = txt}
				end

				local entry = ESPObjects[plr]
				if entry and entry.Label and RootPart then
					local hpPct = math.floor((pHum.Health / math.max(pHum.MaxHealth, 1)) * 100)
					local dist = math.floor((RootPart.Position - pRoot.Position).Magnitude)
					entry.Label.Text = string.format("%s\nHP: %d%% | %d studs", plr.DisplayName, hpPct, dist)
					if hpPct > 60 then
						entry.Label.TextColor3 = Color3.fromRGB(120, 255, 150)
					elseif hpPct > 30 then
						entry.Label.TextColor3 = Color3.fromRGB(255, 225, 100)
					else
						entry.Label.TextColor3 = Color3.fromRGB(255, 95, 95)
					end
				end
			else
				if ESPObjects[plr] then
					if ESPObjects[plr].Highlight then ESPObjects[plr].Highlight:Destroy() end
					if ESPObjects[plr].Billboard then ESPObjects[plr].Billboard:Destroy() end
					ESPObjects[plr] = nil
				end
			end
		end
	end
end

-- ============================================================================
-- 5. LOOP FISIKA & ANIMASI REAL-TIME (HEARTBEAT / STEPPED / RENDERSTEPPED)
-- ============================================================================

local WasInAir = false

RunService.Heartbeat:Connect(function(dt)
	if not Character or not RootPart or not Humanoid then return end

	-- Update Charge Gauge
	if State.IsChargingJump then
		State.JumpChargeAlpha = math.clamp(State.JumpChargeAlpha + dt * 0.95, 0, 1)
	end
	if State.IsChargingSlingshot then
		State.SlingshotChargeAlpha = math.clamp(State.SlingshotChargeAlpha + dt * 1.15, 0, 1)
	end

	-- Fisika Web Swinging (Ayunan Pendulum Halus ke Atas)
	if State.IsSwinging and SwingData.AnchorPos then
		local toAnchor = SwingData.AnchorPos - RootPart.Position
		local dist = toAnchor.Magnitude
		local dir = toAnchor.Unit

		local camLook = Camera.CFrame.LookVector
		local forward = Vector3.new(camLook.X, 0, camLook.Z).Unit
		if forward.Magnitude ~= forward.Magnitude then forward = RootPart.CFrame.LookVector end

		local vel = RootPart.AssemblyLinearVelocity
		-- Tarik jika melebihi panjang tali jaring
		if dist > SwingData.RopeLength then
			local radialSpeed = vel:Dot(dir)
			if radialSpeed < 0 then
				vel = vel - dir * radialSpeed
			end
			vel = vel + dir * ((dist - SwingData.RopeLength) * 14 * dt)
		end

		-- Dorongan maju + lengkungan naik ke atas saat mengayun
		vel = vel + forward * (CONFIG.SwingBoost * dt) + Vector3.new(0, 28 * dt, 0)
		RootPart.AssemblyLinearVelocity = vel

		-- Arahkan badan ke arah ayunan
		local flatVel = Vector3.new(vel.X, 0, vel.Z)
		if flatVel.Magnitude > 2 then
			RootPart.CFrame = RootPart.CFrame:Lerp(CFrame.lookAt(RootPart.Position, RootPart.Position + flatVel), 0.18)
		end
	end

	-- Fisika Wall Crawling
	if State.WallCrawlEnabled then
		local params = GetRayParams()
		local rayForward = workspace:Raycast(RootPart.Position, RootPart.CFrame.LookVector * 3.4, params)
		local rayDown = workspace:Raycast(RootPart.Position, -RootPart.CFrame.UpVector * 3.6, params)
		local surfaceHit = rayForward or (State.IsCrawlingOnWall and rayDown)

		if surfaceHit and surfaceHit.Normal.Y < 0.75 then
			State.IsCrawlingOnWall = true
			Humanoid.AutoRotate = false

			if not WallAlignOri then
				local att = Instance.new("Attachment", RootPart)
				WallAlignOri = Instance.new("AlignOrientation")
				WallAlignOri.Attachment0 = att
				WallAlignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
				WallAlignOri.MaxTorque = 200000
				WallAlignOri.Responsiveness = 30
				WallAlignOri.Parent = RootPart

				WallVel = Instance.new("LinearVelocity")
				WallVel.Attachment0 = att
				WallVel.MaxForce = 120000
				WallVel.Parent = RootPart
			end

			local wallNormal = surfaceHit.Normal
			local upOnWall = (Vector3.new(0, 1, 0) - wallNormal * Vector3.new(0, 1, 0):Dot(wallNormal))
			if upOnWall.Magnitude < 0.05 then
				upOnWall = RootPart.CFrame.LookVector
			else
				upOnWall = upOnWall.Unit
			end
			local rightOnWall = upOnWall:Cross(wallNormal).Unit
			local wallCFrame = CFrame.fromMatrix(RootPart.Position, rightOnWall, wallNormal, -upOnWall)
			WallAlignOri.CFrame = wallCFrame

			-- Kontrol pergerakan menggunakan Joystick/WASD
			local moveDir = Humanoid.MoveDirection
			if moveDir.Magnitude > 0.05 then
				local camRight = Camera.CFrame.RightVector
				local inputRight = moveDir:Dot(camRight)
				local inputUp = -moveDir:Dot(Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z).Unit)
				local climbVel = (upOnWall * inputUp + rightOnWall * inputRight) * CONFIG.CrawlSpeed - wallNormal * 4
				WallVel.VectorVelocity = climbVel
			else
				WallVel.VectorVelocity = -wallNormal * 2
			end
		else
			if State.IsCrawlingOnWall then
				State.IsCrawlingOnWall = false
				if WallAlignOri then WallAlignOri.Parent:Destroy() WallAlignOri = nil end
				if WallVel then WallVel:Destroy() WallVel = nil end
				Humanoid.AutoRotate = true
			end
		end
	end

	-- Deteksi Pendaratan dari Udara
	local inAir = (Humanoid.FloorMaterial == Enum.Material.Air) and not State.IsCrawlingOnWall
	if WasInAir and not inAir then
		-- Baru saja menyentuh tanah!
		State.AirSpinActive = false
		SetAirTrailsEnabled(false)
		SetHandWindEnabled(false)

		if State.LastJumpChargeTier == "MID" or State.LastJumpChargeTier == "EXTRA" then
			-- Getaran layar HP + Retakan tanah bundaran besar + Pose mendarat foto ke-2
			State.ShakeTrauma = (State.LastJumpChargeTier == "EXTRA") and 1.0 or 0.65
			local groundPos = RootPart.Position - Vector3.new(0, Humanoid.HipHeight + 1.2, 0)
			SpawnGroundCrater(groundPos, CONFIG.CraterRadius)
			State.LandingPoseTimer = 1.15
		elseif State.LastJumpChargeTier == "SLINGSHOT" then
			-- Slingshot mendarat dengan pose foto ke-2 tanpa partikel kawah
			State.LandingPoseTimer = 1.05
		end
		State.LastJumpChargeTier = "NONE"
	end
	WasInAir = inAir

	if State.LandingPoseTimer > 0 then
		State.LandingPoseTimer = math.max(0, State.LandingPoseTimer - dt)
		-- Batalkan pose mendarat jika pemain mulai berjalan
		if Humanoid.MoveDirection.Magnitude > 0.15 and State.LandingPoseTimer < 0.75 then
			State.LandingPoseTimer = 0
		end
	end

	-- Update Putaran Udara Halus & Agak Lambat (Slow-Mo Smooth Spin)
	if State.AirSpinActive then
		State.AirSpinAngle = State.AirSpinAngle + dt * 4.4 -- Kecepatan halus & agak lambat
	end

	-- Update Siklus Merangkak
	local speed = RootPart.AssemblyLinearVelocity.Magnitude
	if speed > 1.2 then
		State.CrawlCycle = State.CrawlCycle + dt * (speed * 0.55)
	end

	-- Update Spider-Sense ESP
	UpdateSpiderSenseESP()
end)

-- Override Animasi & Getaran Layar setiap Frame
RunService.Stepped:Connect(function(_, dt)
	if not Character or not RootPart or not Humanoid then return end
	local speed = Vector3.new(RootPart.AssemblyLinearVelocity.X, 0, RootPart.AssemblyLinearVelocity.Z).Magnitude
	local inAir = (Humanoid.FloorMaterial == Enum.Material.Air)

	if State.IsSwinging then
		ApplyWebSwingPose(0.25)
	elseif State.IsChargingJump then
		ApplySuperJumpChargePose(State.JumpChargeAlpha, 0.25)
	elseif State.IsChargingSlingshot then
		ApplySlingshotPullPose(0.25)
	elseif State.IsCrawlingOnWall or (State.WallCrawlEnabled and not inAir) then
		ApplySpiderCrawlPose(State.CrawlCycle, math.clamp(speed / 12, 0, 1.3), 0.25)
	elseif State.AirSpinActive and inAir then
		ApplyAerialSpinPose(State.AirSpinAngle, 0.25)
	elseif inAir then
		local isFalling = RootPart.AssemblyLinearVelocity.Y < -4
		ApplySpiderJumpFallPose(isFalling, 0.2)
	elseif State.LandingPoseTimer > 0 then
		ApplySpiderCrouchPose(0.32)
	elseif speed < 1.2 then
		-- IDLE CHANGER: Otomatis pose Spider-Man ikonik seperti foto ke-2 saat diam!
		ApplySpiderCrouchPose(0.18)
	else
		ResetAllJoints(0.22)
	end
end)

-- Efek Screen Shake (Getaran Layar HP) saat menghantam tanah
RunService.RenderStepped:Connect(function(dt)
	if State.ShakeTrauma > 0 and Camera then
		local shakeAmount = (State.ShakeTrauma ^ 2) * 1.45
		local offset = Vector3.new(
			(math.random() * 2 - 1) * shakeAmount,
			(math.random() * 2 - 1) * shakeAmount,
			(math.random() * 2 - 1) * shakeAmount * 0.5
		)
		Camera.CFrame = Camera.CFrame * CFrame.new(offset)
		State.ShakeTrauma = math.max(0, State.ShakeTrauma - dt * 1.8)
	end
end)

-- ============================================================================
-- 6. MOBILE TOUCH HUD GUI (TOMBOL SKILL RESPONSIF UNTUK HP)
-- ============================================================================

local function BuildMobileSkillGUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local oldGui = playerGui:FindFirstChild("SpiderManMobileHUD")
	if oldGui then oldGui:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SpiderManMobileHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	-- Charge Bar untuk Super Jump & Slingshot (Tengah Bawah)
	local chargeContainer = Instance.new("Frame")
	chargeContainer.Name = "ChargeBarContainer"
	chargeContainer.Size = UDim2.new(0, 220, 0, 26)
	chargeContainer.Position = UDim2.new(0.5, -110, 0.78, 0)
	chargeContainer.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
	chargeContainer.BackgroundTransparency = 0.2
	chargeContainer.Visible = false
	chargeContainer.Parent = gui

	local cornerC = Instance.new("UICorner", chargeContainer)
	cornerC.CornerRadius = UDim.new(0, 8)
	local strokeC = Instance.new("UIStroke", chargeContainer)
	strokeC.Color = Color3.fromRGB(235, 45, 55)
	strokeC.Thickness = 2

	local chargeFill = Instance.new("Frame")
	chargeFill.Size = UDim2.new(0, 0, 1, 0)
	chargeFill.BackgroundColor3 = Color3.fromRGB(235, 45, 55)
	chargeFill.BorderSizePixel = 0
	chargeFill.Parent = chargeContainer
	Instance.new("UICorner", chargeFill).CornerRadius = UDim.new(0, 8)

	local chargeLabel = Instance.new("TextLabel")
	chargeLabel.Size = UDim2.fromScale(1, 1)
	chargeLabel.BackgroundTransparency = 1
	chargeLabel.Font = Enum.Font.GothamBlack
	chargeLabel.TextSize = 12
	chargeLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	chargeLabel.Text = "CHARGE: LOW"
	chargeLabel.Parent = chargeContainer

	-- Helper pembuat tombol bulat/kapsul mobile
	local function CreateSkillButton(name, text, posScale, sizePx, bgColor)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Size = UDim2.new(0, sizePx, 0, sizePx)
		btn.Position = posScale
		btn.BackgroundColor3 = bgColor
		btn.BackgroundTransparency = 0.15
		btn.Font = Enum.Font.GothamBlack
		btn.Text = text
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 12
		btn.TextWrapped = true
		btn.AutoButtonColor = true
		btn.Parent = gui

		local corner = Instance.new("UICorner", btn)
		corner.CornerRadius = UDim.new(1, 0)

		local stroke = Instance.new("UIStroke", btn)
		stroke.Color = Color3.fromRGB(255, 255, 255)
		stroke.Thickness = 2
		stroke.Transparency = 0.35

		return btn, stroke
	end

	-- Posisi tombol di sisi kanan layar (nyaman untuk jempol mobile & tidak menabrak tombol Jump)
	local btnSwing, strokeSwing = CreateSkillButton("BtnWebSwing", "WEB\nSWING", UDim2.new(1, -105, 0.44, 0), 76, Color3.fromRGB(205, 28, 38))
	local btnZip, _ = CreateSkillButton("BtnWebZip", "WEB\nZIP", UDim2.new(1, -188, 0.52, 0), 66, Color3.fromRGB(24, 68, 165))
	local btnSuperJump, _ = CreateSkillButton("BtnSuperJump", "SUPER\nJUMP", UDim2.new(1, -188, 0.36, 0), 66, Color3.fromRGB(215, 55, 45))
	local btnSlingshot, _ = CreateSkillButton("BtnSlingshot", "SLING\nSHOT", UDim2.new(1, -105, 0.28, 0), 64, Color3.fromRGB(32, 95, 195))
	local btnCrawl, strokeCrawl = CreateSkillButton("BtnWallCrawl", "CRAWL\nOFF", UDim2.new(1, -262, 0.56, 0), 58, Color3.fromRGB(45, 48, 60))
	local btnSense, strokeSense = CreateSkillButton("BtnSpiderSense", "SENSE\nOFF", UDim2.new(1, -262, 0.41, 0), 58, Color3.fromRGB(45, 48, 60))
	local btnSuit, strokeSuit = CreateSkillButton("BtnSuit", "SUIT\nON", UDim2.new(1, -262, 0.26, 0), 58, Color3.fromRGB(185, 28, 38))

	-- Event 1: WEB SWING (Tahan untuk mengayun, lepas untuk aerial spin)
	btnSwing.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			strokeSwing.Color = Color3.fromRGB(255, 220, 80)
			StartWebSwing()
		end
	end)
	btnSwing.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			strokeSwing.Color = Color3.fromRGB(255, 255, 255)
			StopWebSwing()
		end
	end)

	-- Event 2: WEB ZIP (Tap untuk dash langsung)
	btnZip.Activated:Connect(function()
		TriggerWebZip()
	end)

	-- Event 3: WALL CRAWL (Toggle)
	btnCrawl.Activated:Connect(function()
		SetWallCrawl(not State.WallCrawlEnabled)
		btnCrawl.Text = State.WallCrawlEnabled and "CRAWL\nON" or "CRAWL\nOFF"
		btnCrawl.BackgroundColor3 = State.WallCrawlEnabled and Color3.fromRGB(205, 28, 38) or Color3.fromRGB(45, 48, 60)
		strokeCrawl.Color = State.WallCrawlEnabled and Color3.fromRGB(255, 220, 90) or Color3.fromRGB(255, 255, 255)
	end)

	-- Event 4: SUPER JUMP (Tahan untuk charge, lepas untuk lompat + kawah retakan)
	btnSuperJump.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			StartSuperJumpCharge()
		end
	end)
	btnSuperJump.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			ReleaseSuperJump()
		end
	end)

	-- Event 5: SLINGSHOT (Tahan untuk tarik 2 jaring, lepas untuk meluncur jauh)
	btnSlingshot.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			StartSlingshotCharge()
		end
	end)
	btnSlingshot.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			ReleaseSlingshot()
		end
	end)

	-- Event 6: SPIDER-SENSE (Toggle ESP)
	btnSense.Activated:Connect(function()
		State.SpiderSenseEnabled = not State.SpiderSenseEnabled
		btnSense.Text = State.SpiderSenseEnabled and "SENSE\nON" or "SENSE\nOFF"
		btnSense.BackgroundColor3 = State.SpiderSenseEnabled and Color3.fromRGB(215, 35, 50) or Color3.fromRGB(45, 48, 60)
		strokeSense.Color = State.SpiderSenseEnabled and Color3.fromRGB(255, 220, 90) or Color3.fromRGB(255, 255, 255)
		if not State.SpiderSenseEnabled then
			ClearSpiderSenseESP()
		end
	end)

	-- Event 7: SPIDER SUIT TOGGLE
	btnSuit.Activated:Connect(function()
		State.SuitEnabled = not State.SuitEnabled
		btnSuit.Text = State.SuitEnabled and "SUIT\nON" or "SUIT\nOFF"
		btnSuit.BackgroundColor3 = State.SuitEnabled and Color3.fromRGB(185, 28, 38) or Color3.fromRGB(45, 48, 60)
		if Character then
			ApplySpiderManSuit(Character)
		end
	end)

	-- Update UI Charge Bar secara real-time
	RunService.RenderStepped:Connect(function()
		if State.IsChargingJump then
			chargeContainer.Visible = true
			local a = State.JumpChargeAlpha
			chargeFill.Size = UDim2.new(a, 0, 1, 0)
			if a >= 0.72 then
				chargeFill.BackgroundColor3 = Color3.fromRGB(255, 65, 50)
				chargeLabel.Text = "SUPER JUMP: EXTRA! (CRATER)"
			elseif a >= 0.35 then
				chargeFill.BackgroundColor3 = Color3.fromRGB(255, 195, 45)
				chargeLabel.Text = "SUPER JUMP: MID (CRATER)"
			else
				chargeFill.BackgroundColor3 = Color3.fromRGB(65, 165, 255)
				chargeLabel.Text = "SUPER JUMP: LOW"
			end
		elseif State.IsChargingSlingshot then
			chargeContainer.Visible = true
			local a = State.SlingshotChargeAlpha
			chargeFill.Size = UDim2.new(a, 0, 1, 0)
			chargeFill.BackgroundColor3 = Color3.fromRGB(45, 135, 255)
			chargeLabel.Text = string.format("SLINGSHOT: %d%%", math.floor(a * 100))
		else
			chargeContainer.Visible = false
		end
	end)
end

-- ============================================================================
-- 7. INISIALISASI KARAKTER & RESPAWN HANDLER
-- ============================================================================

local function OnCharacterAdded(char)
	Character = char
	Humanoid = char:WaitForChild("Humanoid")
	RootPart = char:WaitForChild("HumanoidRootPart")

	-- Reset state
	State.IsSwinging = false
	State.IsZipping = false
	State.IsChargingJump = false
	State.IsChargingSlingshot = false
	State.AirSpinActive = false
	State.LandingPoseTimer = 0
	SetWallCrawl(false)
	ClearAllWebs()
	ClearPhysicsConstraints()

	task.wait(0.25)
	CacheJoints(char)
	CreateHandWindFX(char)
	CreateAirWindTrails(char)
	ApplySpiderManSuit(char)
end

if LocalPlayer.Character then
	OnCharacterAdded(LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(OnCharacterAdded)

BuildMobileSkillGUI()