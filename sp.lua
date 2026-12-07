--[[
	SPIDER-MAN & IRON SPIDER ULTIMATE MOBILE SYSTEM (SINGLE LOCALSCRIPT)
	Mencakup seluruh 7 sistem utama + 16 revisi lengkap:
	1.  Web Wings Glider di sela lengan/ketiak saat di udara
	2.  Getaran kecil (tension shake) saat menahan Slingshot
	3.  Air Dash Screen Blur (pinggiran layar blur udara, karakter di tengah tetap tajam)
	4.  Swing Dash (akselerasi bawah-ke-atas, 2 tangan pegang jaring, maks 1x putaran 360°, reset otomatis)
	5.  Super Jump (kunci gerak & tombol lain saat charge, kepala menatap depan, aura angin tubuh, kawah retakan)
	6.  Slingshot wajib menempel ke 2 objek fisik terpisah
	7.  Deteksi jaring samping (1 tangan pegang web, badan miring ke samping, dash memutar ke samping)
	8.  Shift-Lock + Crosshair persegi panjang gepeng kecil dengan titik putih di tengah
	9.  Jarak luncur Slingshot jauh lebih jauh
	10. 4 Kaki Laba-Laba Prostetik Kuning (2 atas pegang item ke-2/ke-3, 2 bawah Block Damage & Attack/Pukul)
	11. Pose Freefall merentangkan tangan & kaki + efek visual jatuh realistis
	12. Tekstur jaring berlapis + ujung jaring berbentuk sarang laba-laba simetris asli
	13. Animasi spesial lompat tinggi: keluarkan HP dari pinggang, badan terlentang main HP di udara, simpan lagi dekat tanah
	14. Kostum Advanced Suit super detail (knuckle putih, web-shooter, emblem laba-laba besar, garis jaring 3D, topeng)
	15. Wall Crawl khusus dinding (tidak aktif di tanah) + Logo khusus di setiap tombol mobile
	16. Auto-Walk & Auto-WallClimb dengan 4 kaki prostetik kuning sambil karakter diam main HP (lompat kecil saat berhenti)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- KONFIGURASI UTAMA
local CONFIG = {
	WebSoundId = "rbxassetid://132967393787479",
	MaxSwingRange = 230,
	MaxZipRange = 200,
	MaxSlingshotRange = 240,
	SwingBoost = 88,
	SwingDashSpeed = 148,
	ZipSpeed = 175,
	CrawlSpeed = 24,
	SuperJumpMinPower = 90,
	SuperJumpMaxPower = 205,
	SlingshotHorizPower = 265, -- Jauh lebih jauh
	SlingshotVertPower = 54,
	CraterRadius = 34,
}

local VFXFolder = workspace:FindFirstChild("SpiderManVFX") or Instance.new("Folder")
VFXFolder.Name = "SpiderManVFX"
VFXFolder.Parent = workspace

-- STATE LENGKAP
local State = {
	-- Web & Swing
	IsSwinging = false,
	SwingSide = "CENTER", -- "CENTER", "LEFT", "RIGHT"
	IsSwingDashing = false,
	SwingDashOrbitAngle = 0,
	IsZipping = false,

	-- Glider & Air
	GliderEnabled = true,
	IsGliding = false,
	AirSpinActive = false,
	AirSpinAngle = 0,
	IsPlayingMidAirPhone = false,
	PeakAirHeight = 0,

	-- Wall Crawl
	WallCrawlEnabled = false,
	IsCrawlingOnWall = false,

	-- Jump & Slingshot
	IsChargingJump = false,
	JumpChargeAlpha = 0,
	LastJumpChargeTier = "NONE",
	IsChargingSlingshot = false,
	SlingshotChargeAlpha = 0,
	LandingPoseTimer = 0,

	-- Prosthetic Yellow Spider Legs
	ProstheticEnabled = true,
	IsBlocking = false,
	AttackCooldown = false,
	AttackAnimTimer = 0,
	ContinuousWalkTime = 0,
	IsProstheticWalking = false,
	IsProstheticWallClimbing = false,
	ProstheticCycle = 0,

	-- Sense, Suit, ShiftLock & Camera FX
	SpiderSenseEnabled = false,
	SuitEnabled = true,
	ShiftLockEnabled = false,
	ShakeTrauma = 0,
	AirBlurAlpha = 0,
	CrawlCycle = 0,
}

local Character, Humanoid, RootPart
local Joints = {}
local DefaultC0 = {}
local ActiveConstraints = {}
local ActiveWebVisuals = {}
local HandWindEmitters = {}
local BodyAuraEmitters = {}
local WindLines = {}
local FallStreaks = {}
local WebWingParts = {}
local PhoneProp = nil
local ProstheticRig = nil
local ShieldBubble = nil

-- ============================================================================
-- 1. UTILITAS AUDIO, RAYCAST, BLUR UDARA & EFEK VISUAL
-- ============================================================================

local function GetRayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {Character, VFXFolder}
	return params
end

local function GetHeightAboveGround()
	if not RootPart then return 0 end
	local res = workspace:Raycast(RootPart.Position, Vector3.new(0, -350, 0), GetRayParams())
	if res then
		return (RootPart.Position - res.Position).Magnitude
	end
	return 350
end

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

-- Efek Blur Udara saat Dash (pinggiran layar buram + blur ringan tanpa mengaburkan karakter)
local AirBlurEffect = Lighting:FindFirstChild("SpiderAirDashBlur") or Instance.new("BlurEffect")
AirBlurEffect.Name = "SpiderAirDashBlur"
AirBlurEffect.Size = 0
AirBlurEffect.Enabled = true
AirBlurEffect.Parent = Lighting

-- Efek Pusaran Angin Tangan & Aura Angin Tubuh (Super Jump)
local function SetupParticleFX(char)
	HandWindEmitters = {}
	BodyAuraEmitters = {}
	FallStreaks = {}

	local handNames = {"LeftHand", "RightHand", "Left Arm", "Right Arm"}
	for _, name in ipairs(handNames) do
		local part = char:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local att = Instance.new("Attachment", part)
			att.Position = Vector3.new(0, -0.35, 0)

			local pe = Instance.new("ParticleEmitter")
			pe.Enabled = false
			pe.Rate = 55
			pe.Lifetime = NumberRange.new(0.22, 0.42)
			pe.Speed = NumberRange.new(6, 14)
			pe.SpreadAngle = Vector2.new(40, 40)
			pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.95)})
			pe.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1)})
			pe.Color = ColorSequence.new(Color3.fromRGB(225, 245, 255))
			pe.Texture = "rbxasset://textures/particles/smoke_main.png"
			pe.RotSpeed = NumberRange.new(-420, 420)
			pe.Parent = att
			table.insert(HandWindEmitters, pe)
		end
	end

	-- Aura angin melingkari tubuh saat ancang-ancang Super Jump
	if RootPart then
		local auraAtt = Instance.new("Attachment", RootPart)
		auraAtt.Position = Vector3.new(0, -1.2, 0)

		local ringWind = Instance.new("ParticleEmitter")
		ringWind.Enabled = false
		ringWind.Rate = 90
		ringWind.Lifetime = NumberRange.new(0.35, 0.65)
		ringWind.Speed = NumberRange.new(10, 18)
		ringWind.EmissionDirection = Enum.NormalId.Top
		ringWind.SpreadAngle = Vector2.new(75, 75)
		ringWind.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.8)})
		ringWind.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1)})
		ringWind.Color = ColorSequence.new(Color3.fromRGB(210, 238, 255), Color3.fromRGB(255, 255, 255))
		ringWind.Texture = "rbxasset://textures/particles/smoke_main.png"
		ringWind.RotSpeed = NumberRange.new(-300, 300)
		ringWind.Parent = auraAtt
		table.insert(BodyAuraEmitters, ringWind)

		-- Efek Garis Jatuh Realistis (ke atas saat terjun)
		local fallWind = Instance.new("ParticleEmitter")
		fallWind.Enabled = false
		fallWind.Rate = 85
		fallWind.Lifetime = NumberRange.new(0.25, 0.45)
		fallWind.Speed = NumberRange.new(35, 65)
		fallWind.EmissionDirection = Enum.NormalId.Top
		fallWind.SpreadAngle = Vector2.new(25, 25)
		fallWind.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.05)})
		fallWind.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1)})
		fallWind.Color = ColorSequence.new(Color3.fromRGB(240, 248, 255))
		fallWind.Texture = "rbxasset://textures/particles/sparkles_main.png"
		fallWind.Parent = auraAtt
		table.insert(FallStreaks, fallWind)
	end

	-- Wind Trails di ujung anggota tubuh
	WindLines = {}
	for _, partName in ipairs({"LeftHand", "RightHand", "LeftFoot", "RightFoot", "Left Arm", "Right Arm", "Left Leg", "Right Leg"}) do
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
			trail.Lifetime = 0.3
			trail.FaceCamera = true
			trail.Color = ColorSequence.new(Color3.fromRGB(235, 245, 255))
			trail.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1)})
			trail.Parent = part
			table.insert(WindLines, trail)
		end
	end
end

local function SetHandWindEnabled(v)
	for _, pe in ipairs(HandWindEmitters) do if pe and pe.Parent then pe.Enabled = v end end
end
local function SetBodyAuraEnabled(v)
	for _, pe in ipairs(BodyAuraEmitters) do if pe and pe.Parent then pe.Enabled = v end end
end
local function SetFallWindEnabled(v)
	for _, pe in ipairs(FallStreaks) do if pe and pe.Parent then pe.Enabled = v end end
end
local function SetAirTrailsEnabled(v)
	for _, tr in ipairs(WindLines) do if tr and tr.Parent then tr.Enabled = v end end
end

-- ============================================================================
-- 2. JARING SPIDER-MAN BERTEKSTUR & UJUNG SARANG LABA-LABA ASLI (REVISI 12)
-- ============================================================================

local function BuildSpiderWebNest(hitPos, hitNormal, parentNode)
	local normal = (hitNormal and hitNormal.Magnitude > 0.1) and hitNormal.Unit or Vector3.new(0, 1, 0)
	local upRef = math.abs(normal.Y) > 0.9 and Vector3.new(1, 0, 0) or Vector3.new(0, 1, 0)
	local right = upRef:Cross(normal).Unit
	local up = normal:Cross(right).Unit
	local baseCF = CFrame.fromMatrix(hitPos + normal * 0.04, right, up, normal)

	local maxRadius = 2.6
	local numSpokes = 8
	local ringRadii = {0.75, 1.55, 2.35}

	-- 8 Garis jari-jari sarang laba-laba
	for i = 1, numSpokes do
		local ang = (i / numSpokes) * math.pi * 2
		local spoke = Instance.new("Part")
		spoke.Size = Vector3.new(0.05, maxRadius * 2, 0.04)
		spoke.Color = Color3.fromRGB(248, 250, 255)
		spoke.Material = Enum.Material.SmoothPlastic
		spoke.Anchored = true
		spoke.CanCollide = false
		spoke.CanQuery = false
		spoke.CFrame = baseCF * CFrame.Angles(0, 0, ang)
		spoke.Parent = parentNode
	end

	-- 3 Lingkaran jaring konsentris (pola sarang laba-laba simetris)
	for _, r in ipairs(ringRadii) do
		for i = 1, numSpokes do
			local a1 = (i / numSpokes) * math.pi * 2
			local a2 = ((i + 1) / numSpokes) * math.pi * 2
			local p1 = (baseCF * CFrame.new(math.cos(a1) * r, math.sin(a1) * r, 0)).Position
			local p2 = (baseCF * CFrame.new(math.cos(a2) * r, math.sin(a2) * r, 0)).Position
			local segLen = (p2 - p1).Magnitude

			local ringSeg = Instance.new("Part")
			ringSeg.Size = Vector3.new(0.045, 0.045, segLen)
			ringSeg.Color = Color3.fromRGB(245, 248, 255)
			ringSeg.Material = Enum.Material.SmoothPlastic
			ringSeg.Anchored = true
			ringSeg.CanCollide = false
			ringSeg.CanQuery = false
			ringSeg.CFrame = CFrame.lookAt((p1 + p2) * 0.5, p2)
			ringSeg.Parent = parentNode
		end
	end
end

local function CreateRealisticWeb(startPart, worldHitPos, hitNormal, playSound)
	if not startPart or not startPart.Parent then return nil end
	if playSound then
		PlayWebSound(startPart)
	end

	local anchorPart = Instance.new("Part")
	anchorPart.Name = "WebAnchorNode"
	anchorPart.Size = Vector3.new(0.45, 0.45, 0.45)
	anchorPart.Shape = Enum.PartType.Ball
	anchorPart.Color = Color3.fromRGB(250, 250, 255)
	anchorPart.Material = Enum.Material.SmoothPlastic
	anchorPart.Anchored = true
	anchorPart.CanCollide = false
	anchorPart.CanQuery = false
	anchorPart.CFrame = CFrame.new(worldHitPos)
	anchorPart.Parent = VFXFolder

	-- Bangun Sarang Laba-Laba Asli di ujung titik tempel
	BuildSpiderWebNest(worldHitPos, hitNormal, anchorPart)

	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, -0.35, 0)
	att0.Parent = startPart

	local att1 = Instance.new("Attachment")
	att1.Parent = anchorPart

	-- Serat Inti Bertekstur Sutra Laba-Laba
	local coreBeam = Instance.new("Beam")
	coreBeam.Attachment0 = att0
	coreBeam.Attachment1 = att1
	coreBeam.Width0 = 0.16
	coreBeam.Width1 = 0.20
	coreBeam.FaceCamera = true
	coreBeam.Texture = "rbxasset://textures/particles/sparkles_main.png"
	coreBeam.TextureMode = Enum.TextureMode.Wrap
	coreBeam.TextureLength = 1.4
	coreBeam.TextureSpeed = 0
	coreBeam.Color = ColorSequence.new(Color3.fromRGB(250, 252, 255), Color3.fromRGB(215, 225, 240))
	coreBeam.Transparency = NumberSequence.new(0.02)
	coreBeam.LightEmission = 0.3
	coreBeam.Segments = 28
	coreBeam.CurveSize0 = 5.5
	coreBeam.CurveSize1 = -4.5
	coreBeam.Parent = anchorPart

	-- Serat Pilin Kiri (Helix Strand A)
	local braidA = Instance.new("Beam")
	braidA.Attachment0 = att0
	braidA.Attachment1 = att1
	braidA.Width0 = 0.24
	braidA.Width1 = 0.28
	braidA.FaceCamera = true
	braidA.Color = ColorSequence.new(Color3.fromRGB(240, 244, 252))
	braidA.Transparency = NumberSequence.new(0.32)
	braidA.Segments = 32
	braidA.CurveSize0 = -3.8
	braidA.CurveSize1 = 4.2
	braidA.Parent = anchorPart

	-- Serat Pilin Kanan (Helix Strand B)
	local braidB = Instance.new("Beam")
	braidB.Attachment0 = att0
	braidB.Attachment1 = att1
	braidB.Width0 = 0.22
	braidB.Width1 = 0.25
	braidB.FaceCamera = true
	braidB.Color = ColorSequence.new(Color3.fromRGB(220, 230, 245))
	braidB.Transparency = NumberSequence.new(0.42)
	braidB.Segments = 32
	braidB.CurveSize0 = 3.8
	braidB.CurveSize1 = -4.2
	braidB.Parent = anchorPart

	TweenService:Create(coreBeam, TweenInfo.new(0.12), {CurveSize0 = 0, CurveSize1 = 0}):Play()
	TweenService:Create(braidA, TweenInfo.new(0.16), {CurveSize0 = 0.35, CurveSize1 = -0.35}):Play()
	TweenService:Create(braidB, TweenInfo.new(0.16), {CurveSize0 = -0.35, CurveSize1 = 0.35}):Play()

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
		if w and w.Destroy then w.Destroy() end
	end
	ActiveWebVisuals = {}
end

local function ClearPhysicsConstraints()
	for _, c in ipairs(ActiveConstraints) do
		if c and c.Parent then c:Destroy() end
	end
	ActiveConstraints = {}
end

-- Kawah Retakan Tanah Bundaran Besar (Super Jump Mid/Extra)
local function SpawnGroundCrater(centerPos, radius)
	local craterModel = Instance.new("Model")
	craterModel.Name = "SuperJumpCrater"
	craterModel.Parent = VFXFolder

	local mainDisc = Instance.new("Part")
	mainDisc.Shape = Enum.PartType.Cylinder
	mainDisc.Size = Vector3.new(0.24, radius * 2, radius * 2)
	mainDisc.CFrame = CFrame.new(centerPos + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90))
	mainDisc.Anchored = true
	mainDisc.CanCollide = false
	mainDisc.CanQuery = false
	mainDisc.Material = Enum.Material.Slate
	mainDisc.Color = Color3.fromRGB(40, 40, 45)
	mainDisc.Transparency = 0.12
	mainDisc.Parent = craterModel

	local shockRing = Instance.new("Part")
	shockRing.Shape = Enum.PartType.Cylinder
	shockRing.Size = Vector3.new(0.65, 4, 4)
	shockRing.CFrame = CFrame.new(centerPos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
	shockRing.Anchored = true
	shockRing.CanCollide = false
	shockRing.CanQuery = false
	shockRing.Material = Enum.Material.Neon
	shockRing.Color = Color3.fromRGB(220, 238, 255)
	shockRing.Transparency = 0.2
	shockRing.Parent = craterModel

	TweenService:Create(shockRing, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, radius * 2.5, radius * 2.5),
		Transparency = 1
	}):Play()

	for i = 1, 20 do
		local angle = (i / 20) * math.pi * 2 + (math.random() - 0.5) * 0.2
		local crackLen = radius * (0.75 + math.random() * 0.35)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))

		local crack = Instance.new("Part")
		crack.Size = Vector3.new(math.random(7, 15) * 0.1, 0.22, crackLen)
		crack.CFrame = CFrame.lookAt(centerPos + dir * (crackLen * 0.5) + Vector3.new(0, 0.08, 0), centerPos + dir * crackLen + Vector3.new(0, 0.08, 0))
		crack.Anchored = true
		crack.CanCollide = false
		crack.CanQuery = false
		crack.Material = Enum.Material.Basalt
		crack.Color = Color3.fromRGB(20, 20, 24)
		crack.Parent = craterModel

		local rock = Instance.new("Part")
		rock.Size = Vector3.new(math.random(20, 36) * 0.1, math.random(14, 26) * 0.1, math.random(20, 36) * 0.1)
		local edgePos = centerPos + dir * (radius * (0.72 + math.random() * 0.28))
		rock.CFrame = CFrame.new(edgePos + Vector3.new(0, 0.45, 0)) * CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
		rock.Anchored = true
		rock.CanCollide = false
		rock.CanQuery = false
		rock.Material = Enum.Material.Concrete
		rock.Color = Color3.fromRGB(92, 92, 98)
		rock.Parent = craterModel
	end

	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.png"
	dust.Color = ColorSequence.new(Color3.fromRGB(145, 140, 135))
	dust.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 3.5), NumberSequenceKeypoint.new(1, 10)})
	dust.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1)})
	dust.Lifetime = NumberRange.new(0.6, 1.1)
	dust.Speed = NumberRange.new(28, 58)
	dust.SpreadAngle = Vector2.new(85, 85)
	dust.Rate = 0
	dust.Parent = mainDisc
	dust:Emit(50)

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
-- 3. KOSTUM ADVANCED SUIT SUPER DETAIL + WEB WINGS + HP PROP (REVISI 1, 13, 14)
-- ============================================================================

local function WeldPart(p0, p1, c0)
	local w = Instance.new("Weld")
	w.Part0 = p0
	w.Part1 = p1
	w.C0 = c0 or CFrame.new()
	w.Parent = p1
	return w
end

local function MakeDetailPart(size, color, material, parent)
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.Massless = true
	p.Parent = parent
	return p
end

local function ApplyAdvancedSpiderSuit(char)
	if not char then return end
	local old = char:FindFirstChild("SpiderManAdvancedSuit")
	if old then old:Destroy() end
	if not State.SuitEnabled then return end

	local folder = Instance.new("Folder")
	folder.Name = "SpiderManAdvancedSuit"
	folder.Parent = char

	local RED = Color3.fromRGB(204, 24, 30)
	local DARK_RED = Color3.fromRGB(145, 16, 22)
	local BLUE = Color3.fromRGB(20, 52, 135)
	local WHITE = Color3.fromRGB(248, 250, 255)
	local BLACK = Color3.fromRGB(18, 18, 22)
	local WEB_LINE = Color3.fromRGB(45, 12, 14)

	-- Sembunyikan aksesori luar agar topeng & kostum tampil presisi
	for _, acc in ipairs(char:GetChildren()) do
		if acc:IsA("Accessory") and acc:FindFirstChild("Handle") then
			acc.Handle.Transparency = 1
		end
	end

	-- Warna panel dasar R15 / R6
	local bodyColors = {
		Head = RED, UpperTorso = RED, LowerTorso = BLUE, Torso = RED,
		LeftUpperArm = RED, LeftLowerArm = BLUE, LeftHand = RED,
		RightUpperArm = RED, RightLowerArm = BLUE, RightHand = RED,
		LeftUpperLeg = BLUE, LeftLowerLeg = BLUE, LeftFoot = RED,
		RightUpperLeg = BLUE, RightLowerLeg = BLUE, RightFoot = RED,
		["Left Arm"] = RED, ["Right Arm"] = RED, ["Left Leg"] = BLUE, ["Right Leg"] = BLUE,
	}
	for name, col in pairs(bodyColors) do
		local p = char:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			p.Color = col
			p.Material = Enum.Material.SmoothPlastic
		end
	end

	-- 1. TOPENG & LENSA EKSPESIF DETAIL + JARING SIMETRIS KEPALA
	local head = char:FindFirstChild("Head")
	if head then
		for _, d in ipairs(head:GetChildren()) do
			if d:IsA("Decal") then d.Transparency = 1 end
		end

		for _, side in ipairs({-1, 1}) do
			local frame = MakeDetailPart(Vector3.new(0.48, 0.36, 0.14), BLACK, Enum.Material.SmoothPlastic, folder)
			WeldPart(head, frame, CFrame.new(0.24 * side, 0.11, -0.53) * CFrame.Angles(math.rad(-8), math.rad(-18 * side), math.rad(24 * side)))

			local lens = MakeDetailPart(Vector3.new(0.36, 0.24, 0.15), WHITE, Enum.Material.Neon, folder)
			WeldPart(frame, lens, CFrame.new(0, 0, -0.01))
		end

		-- Garis jaring halus di wajah & dahi topeng
		for i = -2, 2 do
			local line = MakeDetailPart(Vector3.new(0.025, 0.95, 0.03), WEB_LINE, Enum.Material.SmoothPlastic, folder)
			WeldPart(head, line, CFrame.new(i * 0.13, 0.05, -0.56) * CFrame.Angles(0, 0, math.rad(-i * 10)))
		end
		for yOff = -0.25, 0.35, 0.2 do
			local hRing = MakeDetailPart(Vector3.new(0.95, 0.025, 0.03), WEB_LINE, Enum.Material.SmoothPlastic, folder)
			WeldPart(head, hRing, CFrame.new(0, yOff, -0.56))
		end
	end

	-- 2. TORSO: PANEL BIRU PINGGANG, EMBLEM LABA-LABA PUTIH BESAR, DAN GARIS JARING DADA
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if torso then
		-- Panel biru di sisi kiri & kanan rusuk/bahu (ciri khas Advanced Suit di foto)
		for _, side in ipairs({-1, 1}) do
			local sidePanel = MakeDetailPart(Vector3.new(0.14, torso.Size.Y * 0.85, torso.Size.Z * 0.82), BLUE, Enum.Material.SmoothPlastic, folder)
			WeldPart(torso, sidePanel, CFrame.new((torso.Size.X * 0.48) * side, -0.05, 0))

			local shoulderBlue = MakeDetailPart(Vector3.new(0.28, 0.22, torso.Size.Z * 0.95), BLUE, Enum.Material.SmoothPlastic, folder)
			WeldPart(torso, shoulderBlue, CFrame.new((torso.Size.X * 0.44) * side, torso.Size.Y * 0.42, 0))
		end

		-- Sabuk merah di pinggang
		local belt = MakeDetailPart(Vector3.new(torso.Size.X + 0.08, 0.16, torso.Size.Z + 0.08), RED, Enum.Material.SmoothPlastic, folder)
		WeldPart(torso, belt, CFrame.new(0, -torso.Size.Y * 0.48, 0))

		-- Emblem Laba-Laba Putih Besar di Dada & Punggung
		local function BuildAdvancedEmblem(zPos)
			local body = MakeDetailPart(Vector3.new(0.32, 0.56, 0.08), WHITE, Enum.Material.Neon, folder)
			WeldPart(torso, body, CFrame.new(0, 0.04, zPos))

			local legSpecs = {
				{y = 0.22, ang = 42, len = 0.72},
				{y = 0.08, ang = 68, len = 0.78},
				{y = -0.08, ang = -68, len = 0.78},
				{y = -0.22, ang = -42, len = 0.72},
			}
			for _, spec in ipairs(legSpecs) do
				for _, side in ipairs({-1, 1}) do
					local leg = MakeDetailPart(Vector3.new(spec.len, 0.065, 0.07), WHITE, Enum.Material.Neon, folder)
					WeldPart(body, leg, CFrame.new(0.34 * side, spec.y, 0) * CFrame.Angles(0, 0, math.rad(spec.ang * side)))
				end
			end
		end
		BuildAdvancedEmblem(-torso.Size.Z * 0.52)
		BuildAdvancedEmblem(torso.Size.Z * 0.52)
	end

	-- 3. LENGAN & SARUNG TANGAN PUTIH (PELINDUNG BUKU JARI + WEB-SHOOTER)
	for _, sideName in ipairs({"Left", "Right"}) do
		local uArm = char:FindFirstChild(sideName .. "UpperArm") or char:FindFirstChild(sideName .. " Arm")
		local lArm = char:FindFirstChild(sideName .. "LowerArm") or uArm
		local hand = char:FindFirstChild(sideName .. "Hand") or lArm

		if uArm then
			local strip = MakeDetailPart(Vector3.new(uArm.Size.X + 0.05, 0.04, uArm.Size.Z + 0.05), WEB_LINE, Enum.Material.SmoothPlastic, folder)
			WeldPart(uArm, strip, CFrame.new(0, 0.1, 0))
		end

		if lArm then
			-- Manset putih di lengan bawah + Web-Shooter metalik
			local whiteForearm = MakeDetailPart(Vector3.new(lArm.Size.X + 0.06, 0.28, lArm.Size.Z + 0.06), WHITE, Enum.Material.SmoothPlastic, folder)
			WeldPart(lArm, whiteForearm, CFrame.new(0, -lArm.Size.Y * 0.3, 0))

			local shooter = MakeDetailPart(Vector3.new(lArm.Size.X + 0.11, 0.12, lArm.Size.Z + 0.11), BLACK, Enum.Material.Metal, folder)
			WeldPart(lArm, shooter, CFrame.new(0, -lArm.Size.Y * 0.42, 0))
		end

		if hand then
			-- Pelindung buku jari putih (White Knuckle Guard persis foto referensi!)
			local knuckle = MakeDetailPart(Vector3.new(hand.Size.X + 0.08, hand.Size.Y * 0.55, hand.Size.Z + 0.08), WHITE, Enum.Material.SmoothPlastic, folder)
			WeldPart(hand, knuckle, CFrame.new(0, 0.06, 0))
		end
	end

	-- 4. KAKI & SEPATU MERAH-BIRU DENGAN AKSEN PUTIH
	for _, sideName in ipairs({"Left", "Right"}) do
		local uLeg = char:FindFirstChild(sideName .. "UpperLeg") or char:FindFirstChild(sideName .. " Leg")
		local lLeg = char:FindFirstChild(sideName .. "LowerLeg") or uLeg
		local foot = char:FindFirstChild(sideName .. "Foot") or lLeg

		if uLeg then
			local redStripe = MakeDetailPart(Vector3.new(0.08, uLeg.Size.Y * 0.85, uLeg.Size.Z + 0.04), RED, Enum.Material.SmoothPlastic, folder)
			WeldPart(uLeg, redStripe, CFrame.new(0, 0, 0))
		end

		if lLeg then
			-- Bagian atas sepatu merah + aksen garis putih pergelangan
			local bootTop = MakeDetailPart(Vector3.new(lLeg.Size.X + 0.05, lLeg.Size.Y * 0.48, lLeg.Size.Z + 0.05), RED, Enum.Material.SmoothPlastic, folder)
			WeldPart(lLeg, bootTop, CFrame.new(0, -lLeg.Size.Y * 0.26, 0))

			local ankleWhite = MakeDetailPart(Vector3.new(lLeg.Size.X + 0.07, 0.06, lLeg.Size.Z + 0.07), WHITE, Enum.Material.SmoothPlastic, folder)
			WeldPart(lLeg, ankleWhite, CFrame.new(0, -lLeg.Size.Y * 0.02, 0))
		end

		if foot then
			local sole = MakeDetailPart(Vector3.new(foot.Size.X + 0.06, 0.1, foot.Size.Z + 0.06), DARK_RED, Enum.Material.SmoothPlastic, folder)
			WeldPart(foot, sole, CFrame.new(0, -foot.Size.Y * 0.45, 0))
		end
	end
end

-- Web Wings Glider di Sela Tangan / Ketiak (Revisi 1)
local function SetupWebWings(char)
	for _, w in ipairs(WebWingParts) do
		if w then w:Destroy() end
	end
	WebWingParts = {}

	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if not torso then return end

	for _, side in ipairs({-1, 1}) do
		local armName = (side == -1) and (char:FindFirstChild("LeftUpperArm") and "LeftUpperArm" or "Left Arm")
			or (char:FindFirstChild("RightUpperArm") and "RightUpperArm" or "Right Arm")
		local arm = char:FindFirstChild(armName)
		if arm then
			local attTorso = Instance.new("Attachment", torso)
			attTorso.Position = Vector3.new(0.55 * side, 0.35, 0.1)
			local attTorsoLow = Instance.new("Attachment", torso)
			attTorsoLow.Position = Vector3.new(0.45 * side, -0.55, 0.1)

			local attArm = Instance.new("Attachment", arm)
			attArm.Position = Vector3.new(0, -0.55, 0)

			local wingBeam = Instance.new("Beam")
			wingBeam.Name = "UnderarmWebWing"
			wingBeam.Attachment0 = attTorso
			wingBeam.Attachment1 = attArm
			wingBeam.Width0 = 1.65
			wingBeam.Width1 = 0.55
			wingBeam.FaceCamera = false
			wingBeam.Texture = "rbxasset://textures/particles/sparkles_main.png"
			wingBeam.TextureMode = Enum.TextureMode.Stretch
			wingBeam.Color = ColorSequence.new(Color3.fromRGB(245, 248, 255), Color3.fromRGB(200, 220, 245))
			wingBeam.Transparency = NumberSequence.new(0.28)
			wingBeam.Enabled = false
			wingBeam.Parent = torso

			local wingBeam2 = Instance.new("Beam")
			wingBeam2.Name = "UnderarmWebWingLower"
			wingBeam2.Attachment0 = attTorsoLow
			wingBeam2.Attachment1 = attArm
			wingBeam2.Width0 = 1.2
			wingBeam2.Width1 = 0.35
			wingBeam2.FaceCamera = false
			wingBeam2.Color = ColorSequence.new(Color3.fromRGB(240, 245, 255))
			wingBeam2.Transparency = NumberSequence.new(0.35)
			wingBeam2.Enabled = false
			wingBeam2.Parent = torso

			table.insert(WebWingParts, wingBeam)
			table.insert(WebWingParts, wingBeam2)
		end
	end
end

local function SetWebWingsVisible(visible)
	for _, b in ipairs(WebWingParts) do
		if b and b.Parent then b.Enabled = visible end
	end
end

-- Properti HP 3D di Pinggang / Tangan (Revisi 13 & 16)
local function SetupPhoneProp(char)
	if PhoneProp and PhoneProp.Part then PhoneProp.Part:Destroy() end
	local lTorso = char:FindFirstChild("LowerTorso") or char:FindFirstChild("Torso")
	local rHand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
	if not lTorso or not rHand then return end

	local phone = Instance.new("Part")
	phone.Name = "SpiderSmartphone"
	phone.Size = Vector3.new(0.42, 0.78, 0.06)
	phone.Color = Color3.fromRGB(22, 24, 30)
	phone.Material = Enum.Material.SmoothPlastic
	phone.CanCollide = false
	phone.CanQuery = false
	phone.Massless = true
	phone.Parent = char

	local screen = Instance.new("Part")
	screen.Size = Vector3.new(0.36, 0.70, 0.065)
	screen.Color = Color3.fromRGB(70, 175, 255)
	screen.Material = Enum.Material.Neon
	screen.CanCollide = false
	screen.CanQuery = false
	screen.Massless = true
	screen.Parent = phone
	WeldPart(phone, screen, CFrame.new(0, 0, -0.005))

	local weld = Instance.new("Weld")
	weld.Part0 = lTorso
	weld.Part1 = phone
	weld.C0 = CFrame.new(0.65, 0.05, 0) * CFrame.Angles(0, math.rad(90), 0)
	weld.Parent = phone

	PhoneProp = {
		Part = phone,
		Weld = weld,
		WaistPart = lTorso,
		HandPart = rHand,
		InHand = false
	}
end

local function SetPhoneInHand(inHand)
	if not PhoneProp or not PhoneProp.Weld then return end
	if PhoneProp.InHand == inHand then return end
	PhoneProp.InHand = inHand
	if inHand then
		PhoneProp.Weld.Part0 = PhoneProp.HandPart
		PhoneProp.Weld.C0 = CFrame.new(0, -0.25, -0.22) * CFrame.Angles(math.rad(-75), math.rad(180), 0)
	else
		PhoneProp.Weld.Part0 = PhoneProp.WaistPart
		PhoneProp.Weld.C0 = CFrame.new(0.65, 0.05, 0) * CFrame.Angles(0, math.rad(90), 0)
	end
end

-- ============================================================================
-- 4. 4 KAKI LABA-LABA PROSTETIK KUNING (REVISI 10 & 16)
-- ============================================================================

local function BuildYellowProstheticLegs(char)
	if ProstheticRig and ProstheticRig.Model then
		ProstheticRig.Model:Destroy()
	end
	ProstheticRig = nil
	if not State.ProstheticEnabled then return end

	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if not torso then return end

	local model = Instance.new("Model")
	model.Name = "IronSpiderProstheticLegs"
	model.Parent = char

	local GOLD = Color3.fromRGB(245, 195, 28)
	local DARK_GOLD = Color3.fromRGB(185, 132, 12)
	local GLOW = Color3.fromRGB(255, 235, 120)

	-- Pod Punggung Kuning
	local pod = MakeDetailPart(Vector3.new(0.95, 1.05, 0.35), GOLD, Enum.Material.Metal, model)
	WeldPart(torso, pod, CFrame.new(0, 0.05, torso.Size.Z * 0.55))

	local legs = {}
	-- 1 & 2 = Kaki Atas (Pegang Item ke-2 dan ke-3)
	-- 3 & 4 = Kaki Bawah (Jalan/Manjat Otomatis + Block Damage + Attack)
	local configs = {
		{id = 1, side = -1, yOff = 0.35, isUpper = true},
		{id = 2, side = 1,  yOff = 0.35, isUpper = true},
		{id = 3, side = -1, yOff = -0.25, isUpper = false},
		{id = 4, side = 1,  yOff = -0.25, isUpper = false},
	}

	for _, cfg in ipairs(configs) do
		local baseJoint = MakeDetailPart(Vector3.new(0.24, 0.24, 0.24), DARK_GOLD, Enum.Material.Metal, model)
		local baseWeld = WeldPart(pod, baseJoint, CFrame.new(0.32 * cfg.side, cfg.yOff, 0.12))

		local seg1 = MakeDetailPart(Vector3.new(0.22, 0.22, 2.2), GOLD, Enum.Material.Metal, model)
		local w1 = WeldPart(baseJoint, seg1, CFrame.new(0, 0, 1.1))

		local knee = MakeDetailPart(Vector3.new(0.24, 0.24, 0.24), DARK_GOLD, Enum.Material.Metal, model)
		local wKnee = WeldPart(seg1, knee, CFrame.new(0, 0, 1.1))

		local seg2 = MakeDetailPart(Vector3.new(0.18, 0.18, 2.4), GOLD, Enum.Material.Metal, model)
		local w2 = WeldPart(knee, seg2, CFrame.new(0, 0, 1.2))

		local claw = MakeDetailPart(Vector3.new(0.14, 0.14, 0.65), GLOW, Enum.Material.Neon, model)
		WeldPart(seg2, claw, CFrame.new(0, 0, 1.45))

		legs[cfg.id] = {
			Cfg = cfg,
			BaseWeld = baseWeld,
			KneeWeld = wKnee,
			Claw = claw,
			HeldTool = nil
		}
	end

	-- Perisai Energi Kuning saat Block Damage
	local shield = MakeDetailPart(Vector3.new(4.8, 5.2, 0.25), Color3.fromRGB(255, 215, 55), Enum.Material.ForceField, model)
	shield.Transparency = 1
	WeldPart(torso, shield, CFrame.new(0, 0, -2.2))
	ShieldBubble = shield

	ProstheticRig = {Model = model, Legs = legs, Pod = pod}
end

-- Memegang Item ke-2 dan ke-3 dari Backpack di 2 kaki prostetik atas (Revisi 10)
local function UpdateProstheticHeldTools()
	if not ProstheticRig or not LocalPlayer then return end
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if not backpack then return end

	local tools = {}
	for _, item in ipairs(backpack:GetChildren()) do
		if item:IsA("Tool") then
			table.insert(tools, item)
		end
	end

	local targetItems = {tools[2], tools[3]} -- Item urutan ke-2 dan ke-3
	for idx = 1, 2 do
		local leg = ProstheticRig.Legs[idx]
		local tool = targetItems[idx]
		if leg then
			if tool and tool:FindFirstChild("Handle") then
				if leg.HeldTool ~= tool then
					if leg.Claw:FindFirstChild("ClonedToolVisual") then
						leg.Claw.ClonedToolVisual:Destroy()
					end
					local clone = tool.Handle:Clone()
					clone.Name = "ClonedToolVisual"
					clone.CanCollide = false
					clone.CanQuery = false
					clone.Massless = true
					clone.Parent = leg.Claw
					WeldPart(leg.Claw, clone, CFrame.new(0, 0, 0.35))
					leg.HeldTool = tool
				end
			else
				if leg.Claw:FindFirstChild("ClonedToolVisual") then
					leg.Claw.ClonedToolVisual:Destroy()
				end
				leg.HeldTool = nil
			end
		end
	end
end

local function AnimateProstheticLegs(dt)
	if not ProstheticRig then return end
	UpdateProstheticHeldTools()

	for id, leg in pairs(ProstheticRig.Legs) do
		local side = leg.Cfg.side
		local isUpper = leg.Cfg.isUpper

		if isUpper then
			-- 2 Kaki Atas: Siaga memamerkan & memegang item ke-2 dan ke-3 di atas bahu
			local sway = math.sin(tick() * 2.5 + id) * 0.08
			local baseRot = CFrame.Angles(math.rad(-48) + sway, math.rad(28 * side), math.rad(-22 * side))
			local kneeRot = CFrame.Angles(math.rad(-75), 0, 0)
			leg.BaseWeld.C0 = leg.BaseWeld.C0:Lerp(CFrame.new(0.32 * side, 0.35, 0.12) * baseRot, 0.2)
			leg.KneeWeld.C0 = leg.KneeWeld.C0:Lerp(CFrame.new(0, 0, 1.1) * kneeRot, 0.2)
		else
			-- 2 Kaki Bawah (dan koordinasi gerak): Block, Attack, Jalan/Manjat otomatis, atau Siaga
			if State.IsBlocking then
				-- Menyilang membentuk tameng pertahanan di depan karakter
				local baseRot = CFrame.Angles(math.rad(-105), math.rad(-32 * side), math.rad(18 * side))
				local kneeRot = CFrame.Angles(math.rad(-55), math.rad(25 * side), 0)
				leg.BaseWeld.C0 = leg.BaseWeld.C0:Lerp(CFrame.new(0.32 * side, -0.2, 0.12) * baseRot, 0.3)
				leg.KneeWeld.C0 = leg.KneeWeld.C0:Lerp(CFrame.new(0, 0, 1.1) * kneeRot, 0.3)
			elseif State.AttackAnimTimer > 0 then
				-- Menyerang / menusuk ke depan dengan cepat!
				local thrust = math.sin((1 - State.AttackAnimTimer / 0.35) * math.pi)
				local baseRot = CFrame.Angles(math.rad(-95 - thrust * 25), math.rad(-12 * side), 0)
				local kneeRot = CFrame.Angles(math.rad(-15 + thrust * 15), 0, 0)
				leg.BaseWeld.C0 = leg.BaseWeld.C0:Lerp(CFrame.new(0.32 * side, -0.25, 0.12) * baseRot, 0.45)
				leg.KneeWeld.C0 = leg.KneeWeld.C0:Lerp(CFrame.new(0, 0, 1.1) * kneeRot, 0.45)
			elseif State.IsProstheticWalking or State.IsProstheticWallClimbing then
				-- Gerakan melangkah menopang tanah / memanjat dinding sementara karakter diam main HP!
				local phase = State.ProstheticCycle + (side == 1 and 0 or math.pi)
				local stepSwing = math.sin(phase) * 0.48
				local stepLift = math.max(0, math.cos(phase)) * 0.32
				local baseRot = CFrame.Angles(math.rad(42) + stepSwing, math.rad(38 * side), math.rad(-18 * side))
				local kneeRot = CFrame.Angles(math.rad(-68) - stepLift, 0, 0)
				leg.BaseWeld.C0 = leg.BaseWeld.C0:Lerp(CFrame.new(0.32 * side, -0.25, 0.12) * baseRot, 0.28)
				leg.KneeWeld.C0 = leg.KneeWeld.C0:Lerp(CFrame.new(0, 0, 1.1) * kneeRot, 0.28)
			else
				-- Pose siaga di belakang pinggang
				local idleWave = math.cos(tick() * 2.2 + id) * 0.08
				local baseRot = CFrame.Angles(math.rad(18) + idleWave, math.rad(36 * side), math.rad(-15 * side))
				local kneeRot = CFrame.Angles(math.rad(-65), 0, 0)
				leg.BaseWeld.C0 = leg.BaseWeld.C0:Lerp(CFrame.new(0.32 * side, -0.25, 0.12) * baseRot, 0.2)
				leg.KneeWeld.C0 = leg.KneeWeld.C0:Lerp(CFrame.new(0, 0, 1.1) * kneeRot, 0.2)
			end
		end
	end

	-- Update visual Shield Block Damage
	if ShieldBubble then
		ShieldBubble.Transparency = State.IsBlocking and 0.45 or 1
	end
end

-- ============================================================================
-- 5. SISTEM POSE & ANIMASI PROSEDURAL LENGKAP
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
		motor.C0 = motor.C0:Lerp(baseC0 * targetOffsetCFrame, alpha)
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

-- Pose Spider-Man Crouch / Idle / Landing (Persis Foto Referensi ke-2)
local function ApplySpiderCrouchPose(alpha)
	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.new(0, -1.25, 0) * CFrame.Angles(math.rad(-22), math.rad(18), 0), alpha)
		ApplyJointOffset("Waist", CFrame.Angles(math.rad(-14), math.rad(-10), 0), alpha)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(30), math.rad(-12), 0), alpha)
		ApplyJointOffset("LeftShoulder", CFrame.new(0, -0.1, -0.15) * CFrame.Angles(math.rad(68), math.rad(-10), math.rad(-12)), alpha)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(12), 0, 0), alpha)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(-48), math.rad(15), math.rad(28)), alpha)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(72), 0, 0), alpha)
		ApplyJointOffset("LeftHip", CFrame.new(0, 0.35, -0.2) * CFrame.Angles(math.rad(82), math.rad(15), math.rad(-18)), alpha)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-118), 0, 0), alpha)
		ApplyJointOffset("LeftAnkle", CFrame.Angles(math.rad(32), 0, 0), alpha)
		ApplyJointOffset("RightHip", CFrame.new(0.25, 0.35, 0) * CFrame.Angles(math.rad(12), math.rad(-25), math.rad(64)), alpha)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-14), 0, 0), alpha)
		ApplyJointOffset("RightAnkle", CFrame.Angles(math.rad(10), 0, math.rad(-35)), alpha)
	elseif Joints["RootJoint"] then
		ApplyJointOffset("RootJoint", CFrame.new(0, 0, -1.2) * CFrame.Angles(math.rad(22), 0, math.rad(18)), alpha)
		ApplyJointOffset("Left Shoulder", CFrame.Angles(math.rad(65), 0, math.rad(-15)), alpha)
		ApplyJointOffset("Right Shoulder", CFrame.Angles(math.rad(-45), 0, math.rad(30)), alpha)
		ApplyJointOffset("Left Hip", CFrame.Angles(math.rad(75), 0, math.rad(-25)), alpha)
		ApplyJointOffset("Right Hip", CFrame.Angles(math.rad(-10), 0, math.rad(65)), alpha)
	end
end

-- Pose Ancang-Ancang Super Jump (Lutut menekuk, tangan di bawah, KEPALA MELIHAT KE DEPAN - Revisi 5)
local function ApplySuperJumpChargePose(chargeAlpha, blend)
	local depth = 0.72 + chargeAlpha * 0.62
	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.new(0, -depth, 0) * CFrame.Angles(math.rad(-26), 0, 0), blend)
		ApplyJointOffset("Waist", CFrame.Angles(math.rad(-14), 0, 0), blend)
		-- Kepala mendongak ke atas mengimbangi kemiringan badan agar tetap menatap lurus ke depan!
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(40), 0, 0), blend)
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(55), math.rad(15), math.rad(-15)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(35), 0, 0), blend)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(55), math.rad(-15), math.rad(15)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(35), 0, 0), blend)
		ApplyJointOffset("LeftHip", CFrame.new(0, 0.3, -0.15) * CFrame.Angles(math.rad(75), 0, math.rad(-12)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-115), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.new(0, 0.3, -0.15) * CFrame.Angles(math.rad(75), 0, math.rad(12)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-115), 0, 0), blend)
	elseif Joints["RootJoint"] then
		ApplyJointOffset("RootJoint", CFrame.new(0, 0, -depth) * CFrame.Angles(math.rad(26), 0, 0), blend)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(-26), 0, 0), blend)
	end
end

-- Pose Web Swinging & Swing Dash (Tengah vs Samping Kiri/Kanan - Revisi 4 & 7)
local function ApplyWebSwingAndDashPose(blend)
	if Joints["Root"] then
		if State.IsSwingDashing then
			if State.SwingSide == "LEFT" or State.SwingSide == "RIGHT" then
				-- Dash samping: 1 tangan pegang web, badan miring & berputar menyamping
				local s = (State.SwingSide == "RIGHT") and 1 or -1
				ApplyJointOffset("Root", CFrame.Angles(math.rad(12), math.rad(25 * s), math.rad(-52 * s)), blend)
				if s == 1 then
					ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(145), 0, math.rad(45)), blend)
					ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(-25), 0, math.rad(-45)), blend)
				else
					ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(145), 0, math.rad(-45)), blend)
					ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(-25), 0, math.rad(45)), blend)
				end
				ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(55), 0, math.rad(-12)), blend)
				ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-85), 0, 0), blend)
				ApplyJointOffset("RightHip", CFrame.Angles(math.rad(35), 0, math.rad(12)), blend)
				ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-65), 0, 0), blend)
			else
				-- Dash atas/depan: KEDUA tangan memegang jaring & menarik dorongan ke depan (Revisi 4)
				ApplyJointOffset("Root", CFrame.Angles(math.rad(34), 0, 0), blend)
				ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(162), math.rad(18), math.rad(-14)), blend)
				ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(18), 0, 0), blend)
				ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(162), math.rad(-18), math.rad(14)), blend)
				ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(18), 0, 0), blend)
				ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(72), 0, math.rad(-8)), blend)
				ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-105), 0, 0), blend)
				ApplyJointOffset("RightHip", CFrame.Angles(math.rad(48), 0, math.rad(8)), blend)
				ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-80), 0, 0), blend)
			end
		else
			-- Ayunan normal: jika kena sisi samping, 1 tangan pegang web & badan miring ke samping (Revisi 7)
			if State.SwingSide == "LEFT" or State.SwingSide == "RIGHT" then
				local s = (State.SwingSide == "RIGHT") and 1 or -1
				ApplyJointOffset("Root", CFrame.Angles(math.rad(16), math.rad(18 * s), math.rad(-34 * s)), blend)
				if s == 1 then
					ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(152), 0, math.rad(38)), blend)
					ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(-20), 0, math.rad(-40)), blend)
				else
					ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(152), 0, math.rad(-38)), blend)
					ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(-20), 0, math.rad(40)), blend)
				end
				ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(62), 0, math.rad(-12)), blend)
				ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-90), 0, 0), blend)
				ApplyJointOffset("RightHip", CFrame.Angles(math.rad(20), 0, math.rad(12)), blend)
				ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-45), 0, 0), blend)
			else
				ApplyJointOffset("Root", CFrame.Angles(math.rad(22), math.rad(-12), math.rad(-8)), blend)
				ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(158), math.rad(-10), math.rad(12)), blend)
				ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(-25), 0, math.rad(-35)), blend)
				ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(68), 0, math.rad(-10)), blend)
				ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-95), 0, 0), blend)
				ApplyJointOffset("RightHip", CFrame.Angles(math.rad(15), 0, math.rad(10)), blend)
				ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-42), 0, 0), blend)
			end
		end
	end
end

-- Pose Main HP di Udara (Terlentang/Terbalik di atas, HP di atas badan - Revisi 13)
local function ApplyMidAirPhonePose(blend)
	local tap = math.sin(tick() * 11) * 0.12
	if Joints["Root"] then
		-- Badan terlentang menghadap langit di udara!
		ApplyJointOffset("Root", CFrame.Angles(math.rad(-115), math.rad(12), math.rad(8)), blend)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(38), 0, 0), blend)
		-- Tangan kanan memegang HP di atas badan, tangan kiri menyentuh layar HP
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(108), math.rad(-18), math.rad(-15)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(42), 0, 0), blend)
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(102) + tap, math.rad(22), math.rad(18)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(52) + tap, 0, 0), blend)
		-- Kaki santai menyilang di udara
		ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(45), 0, math.rad(-12)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-65), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.Angles(math.rad(65), math.rad(-18), math.rad(14)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-95), 0, 0), blend)
	end
end

-- Pose Jalan/Manjat Prostetik Sambil Karakter Diam Main HP (Revisi 16)
local function ApplyProstheticPhoneWalkPose(blend)
	local tap = math.sin(tick() * 10) * 0.1
	if Joints["Root"] then
		-- Badan diam tegak santai (tidak berjalan), kepala menunduk melihat HP
		ApplyJointOffset("Root", CFrame.new(0, 0.25, 0) * CFrame.Angles(math.rad(-4), 0, 0), blend)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(-26), 0, 0), blend)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(68), math.rad(-20), math.rad(-12)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(65), 0, 0), blend)
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(64) + tap, math.rad(22), math.rad(16)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(72) + tap, 0, 0), blend)
		ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(8), 0, math.rad(-6)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-14), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.Angles(math.rad(12), 0, math.rad(6)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-18), 0, 0), blend)
	end
end

-- Pose Web Wings Gliding (Tangan terentang membuka sayap ketiak - Revisi 1)
local function ApplyWebWingsGlidePose(blend)
	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.Angles(math.rad(-68), 0, 0), blend)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(55), 0, 0), blend)
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(15), 0, math.rad(-88)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(10), 0, 0), blend)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(15), 0, math.rad(88)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(10), 0, 0), blend)
		ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(-8), 0, math.rad(-14)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-12), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.Angles(math.rad(-8), 0, math.rad(14)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-12), 0, 0), blend)
	end
end

-- Pose Freefall Merentangkan Tangan & Kaki + Jump/Fall Biasa (Revisi 11)
local function ApplyAirSpreadEagleOrJumpPose(velY, blend)
	if Joints["Root"] then
		if velY < -20 then
			-- Merentangkan kedua kaki dan tangan lebar-lebar saat jatuh bebas!
			ApplyJointOffset("Root", CFrame.Angles(math.rad(-58), 0, 0), blend)
			ApplyJointOffset("Neck", CFrame.Angles(math.rad(48), 0, 0), blend)
			ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(35), 0, math.rad(-78)), blend)
			ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(22), 0, 0), blend)
			ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(35), 0, math.rad(78)), blend)
			ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(22), 0, 0), blend)
			ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(15), 0, math.rad(-38)), blend)
			ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-25), 0, 0), blend)
			ApplyJointOffset("RightHip", CFrame.Angles(math.rad(15), 0, math.rad(38)), blend)
			ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-25), 0, 0), blend)
		elseif velY < -3 then
			ApplyJointOffset("Root", CFrame.Angles(math.rad(-32), 0, 0), blend)
			ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(35), 0, math.rad(-55)), blend)
			ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(35), 0, math.rad(55)), blend)
			ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(48), 0, math.rad(-22)), blend)
			ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-75), 0, 0), blend)
			ApplyJointOffset("RightHip", CFrame.Angles(math.rad(28), 0, math.rad(25)), blend)
			ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-55), 0, 0), blend)
		else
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
	end
end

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

local function ApplySpiderWallCrawlPose(cycle, speedFactor, blend)
	local swing = math.sin(cycle) * 0.85 * speedFactor
	local oppSwing = math.sin(cycle + math.pi) * 0.85 * speedFactor
	if Joints["Root"] then
		ApplyJointOffset("Root", CFrame.new(0, -1.25, 0) * CFrame.Angles(math.rad(-76), 0, math.sin(cycle) * 0.08 * speedFactor), blend)
		ApplyJointOffset("Neck", CFrame.Angles(math.rad(68), 0, 0), blend)
		ApplyJointOffset("LeftShoulder", CFrame.Angles(math.rad(85) + swing, math.rad(12), math.rad(-24)), blend)
		ApplyJointOffset("LeftElbow", CFrame.Angles(math.rad(35), 0, 0), blend)
		ApplyJointOffset("RightShoulder", CFrame.Angles(math.rad(85) + oppSwing, math.rad(-12), math.rad(24)), blend)
		ApplyJointOffset("RightElbow", CFrame.Angles(math.rad(35), 0, 0), blend)
		ApplyJointOffset("LeftHip", CFrame.Angles(math.rad(75) + oppSwing * 0.9, 0, math.rad(-22)), blend)
		ApplyJointOffset("LeftKnee", CFrame.Angles(math.rad(-105), 0, 0), blend)
		ApplyJointOffset("RightHip", CFrame.Angles(math.rad(75) + swing * 0.9, 0, math.rad(22)), blend)
		ApplyJointOffset("RightKnee", CFrame.Angles(math.rad(-105), 0, 0), blend)
	end
end

-- ============================================================================
-- 6. MEKANIK SKILL UTAMA & REVISI FISIKA
-- ============================================================================

local SwingData = {AnchorPos = nil, RopeLength = 0, DashCenter = nil, DashRadius = 0, DashAxis = Vector3.new(1,0,0), DashForward = Vector3.new(0,0,-1)}

local function StartWebSwing()
	if not RootPart or not Humanoid or State.IsSwinging or State.IsChargingJump then return end
	if State.IsZipping then return end

	local camLook = Camera.CFrame.LookVector
	local forwardFlat = Vector3.new(camLook.X, 0, camLook.Z).Unit
	if forwardFlat.Magnitude ~= forwardFlat.Magnitude then forwardFlat = RootPart.CFrame.LookVector end
	local camRight = Camera.CFrame.RightVector

	local params = GetRayParams()
	local candidateRays = {
		{dir = (forwardFlat * 0.65 + Vector3.new(0, 0.95, 0)).Unit, side = "CENTER"},
		{dir = (forwardFlat * 0.45 + Vector3.new(0, 0.65, 0) + camRight * 0.72).Unit, side = "RIGHT"},
		{dir = (forwardFlat * 0.45 + Vector3.new(0, 0.65, 0) - camRight * 0.72).Unit, side = "LEFT"},
	}

	local hitPos, hitNorm, chosenSide = nil, Vector3.new(0, -1, 0), "CENTER"
	for _, item in ipairs(candidateRays) do
		local res = workspace:Raycast(RootPart.Position + Vector3.new(0, 2, 0), item.dir * CONFIG.MaxSwingRange, params)
		if res and res.Position.Y > RootPart.Position.Y + 4 then
			hitPos = res.Position
			hitNorm = res.Normal
			chosenSide = item.side
			break
		end
	end

	if not hitPos then
		hitPos = RootPart.Position + forwardFlat * 65 + Vector3.new(0, 75, 0)
		chosenSide = "CENTER"
	end

	-- Tentukan posisi relatif jaring terhadap badan (Kiri / Kanan / Tengah - Revisi 7)
	local relToChar = RootPart.CFrame:PointToObjectSpace(hitPos)
	if relToChar.X > 14 then
		chosenSide = "RIGHT"
	elseif relToChar.X < -14 then
		chosenSide = "LEFT"
	end

	State.IsSwinging = true
	State.SwingSide = chosenSide
	State.IsSwingDashing = false
	State.SwingDashOrbitAngle = 0 -- Reset putaran 1x setiap kali mulai mengayun lagi (Revisi 4)
	State.AirSpinActive = false
	State.IsPlayingMidAirPhone = false
	State.LandingPoseTimer = 0
	Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	-- Pilih tangan yang memegang jaring sesuai posisi sisi
	local handPart
	if chosenSide == "LEFT" then
		handPart = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm") or RootPart
	else
		handPart = Character:FindFirstChild("RightHand") or Character:FindFirstChild("Right Arm") or RootPart
	end

	ClearAllWebs()
	CreateRealisticWeb(handPart, hitPos, hitNorm, true)

	SwingData.AnchorPos = hitPos
	SwingData.RopeLength = math.clamp((hitPos - RootPart.Position).Magnitude * 0.92, 20, 135)

	local currentVel = RootPart.AssemblyLinearVelocity
	RootPart.AssemblyLinearVelocity = Vector3.new(currentVel.X, math.max(currentVel.Y, 34), currentVel.Z) + forwardFlat * 36
	SetAirTrailsEnabled(true)
end

-- Revisi 4 & 7: Dash tambahan lebih kencang saat sedang ngayun (maks muterin benda 1x)
local function TriggerSwingDash()
	if not State.IsSwinging or not SwingData.AnchorPos or not RootPart then return end
	if State.IsSwingDashing then return end
	if State.SwingDashOrbitAngle >= math.pi * 2 then return end -- Maksimal 1x putaran (360°)

	State.IsSwingDashing = true
	State.AirBlurAlpha = 1.0
	SetHandWindEnabled(true)

	-- Jika dash tengah, tambahkan jaring kedua agar kedua tangan memegang jaring (Revisi 4)
	if State.SwingSide == "CENTER" then
		local lHand = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm")
		if lHand then
			CreateRealisticWeb(lHand, SwingData.AnchorPos, Vector3.new(0, -1, 0), false)
		end
	end

	SwingData.DashCenter = SwingData.AnchorPos
	SwingData.DashRadius = math.clamp((RootPart.Position - SwingData.AnchorPos).Magnitude, 16, 85)
	local fwd = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z).Unit
	if fwd.Magnitude ~= fwd.Magnitude then fwd = RootPart.CFrame.LookVector end
	SwingData.DashForward = fwd
end

local function StopWebSwing()
	if not State.IsSwinging then return end
	State.IsSwinging = false
	State.IsSwingDashing = false
	SwingData.AnchorPos = nil
	ClearAllWebs()
	SetHandWindEnabled(false)

	if RootPart then
		local camLook = Camera.CFrame.LookVector
		local flatDir = Vector3.new(camLook.X, 0, camLook.Z).Unit
		if flatDir.Magnitude ~= flatDir.Magnitude then flatDir = RootPart.CFrame.LookVector end
		RootPart.AssemblyLinearVelocity = RootPart.AssemblyLinearVelocity * 0.95 + Vector3.new(0, 38, 0) + flatDir * 25
		State.AirSpinActive = true
		State.AirSpinAngle = 0
	end
end

-- Web Zip
local function TriggerWebZip()
	if not RootPart or not Humanoid or State.IsZipping or State.IsChargingJump then return end
	if State.IsSwinging then StopWebSwing() end

	local params = GetRayParams()
	local res = workspace:Raycast(Camera.CFrame.Position, Camera.CFrame.LookVector * CONFIG.MaxZipRange, params)
	local targetPos = res and (res.Position + res.Normal * 2.5) or (RootPart.Position + Camera.CFrame.LookVector * 100 + Vector3.new(0, 12, 0))

	State.IsZipping = true
	State.AirSpinActive = false
	State.IsPlayingMidAirPhone = false
	State.AirBlurAlpha = 1.0
	ClearAllWebs()
	ClearPhysicsConstraints()

	local hand = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm") or RootPart
	CreateRealisticWeb(hand, res and res.Position or targetPos, res and res.Normal or Vector3.new(0, 1, 0), true)

	SetAirTrailsEnabled(true)
	SetHandWindEnabled(true)

	local att = Instance.new("Attachment", RootPart)
	local alignPos = Instance.new("AlignPosition")
	alignPos.Attachment0 = att
	alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPos.Position = targetPos
	alignPos.MaxForce = 200000
	alignPos.MaxVelocity = CONFIG.ZipSpeed
	alignPos.Responsiveness = 40
	alignPos.Parent = RootPart

	table.insert(ActiveConstraints, att)
	table.insert(ActiveConstraints, alignPos)

	task.spawn(function()
		local start = tick()
		while State.IsZipping and RootPart and (tick() - start) < 1.1 do
			State.AirBlurAlpha = 1.0
			if (RootPart.Position - targetPos).Magnitude < 6.5 then break end
			RunService.Heartbeat:Wait()
		end
		State.IsZipping = false
		ClearPhysicsConstraints()
		ClearAllWebs()
		SetHandWindEnabled(false)

		if RootPart then
			local forward = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z).Unit
			if forward.Magnitude ~= forward.Magnitude then forward = RootPart.CFrame.LookVector end
			RootPart.AssemblyLinearVelocity = forward * 48 + Vector3.new(0, 35, 0)
			State.AirSpinActive = true
			State.AirSpinAngle = 0
		end
	end)
end

-- Super Jump (Revisi 5: Kunci gerak & tombol lain selama charge)
local SetAllButtonsLocked -- Dideklarasikan di UI builder

local function StartSuperJumpCharge()
	if not RootPart or not Humanoid or State.IsChargingJump then return end
	if Humanoid.FloorMaterial == Enum.Material.Air then return end

	State.IsChargingJump = true
	State.JumpChargeAlpha = 0
	Humanoid.WalkSpeed = 0
	Humanoid.JumpPower = 0
	if SetAllButtonsLocked then SetAllButtonsLocked(true, "BtnSuperJump") end
	SetBodyAuraEnabled(true)
	SetHandWindEnabled(true)
end

local function ReleaseSuperJump()
	if not State.IsChargingJump then return end
	State.IsChargingJump = false
	Humanoid.WalkSpeed = 16
	Humanoid.JumpPower = 50
	if SetAllButtonsLocked then SetAllButtonsLocked(false) end
	SetBodyAuraEnabled(false)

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

	State.PeakAirHeight = 0
	State.AirBlurAlpha = 0.85
	Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	RootPart.AssemblyLinearVelocity = forward * (38 + alpha * 48) + Vector3.new(0, power, 0)

	SetAirTrailsEnabled(true)
	task.delay(1.4, function()
		if not State.IsChargingJump and not State.IsChargingSlingshot then
			SetHandWindEnabled(false)
		end
	end)
end

-- Slingshot (Revisi 2, 6, 9: Wajib kena 2 benda fisik terpisah, getaran kecil saat nahan, meluncur sangat jauh)
local function StartSlingshotCharge()
	if not RootPart or not Humanoid or State.IsChargingSlingshot or State.IsChargingJump then return end
	if Humanoid.FloorMaterial == Enum.Material.Air then return end

	local params = GetRayParams()
	local origin = Camera.CFrame.Position
	local look = Camera.CFrame.LookVector
	local right = Camera.CFrame.RightVector

	local leftDir = (look + Vector3.new(0, 0.18, 0) - right * 0.34).Unit
	local rightDir = (look + Vector3.new(0, 0.18, 0) + right * 0.34).Unit

	local resL = workspace:Raycast(origin, leftDir * CONFIG.MaxSlingshotRange, params)
	local resR = workspace:Raycast(origin, rightDir * CONFIG.MaxSlingshotRange, params)

	-- Revisi 6: Wajib kena 2 benda terpisah! Jika salah satu tidak kena objek, batalkan.
	if not resL or not resR then return end
	if resL.Instance == resR.Instance and (resL.Position - resR.Position).Magnitude < 6 then
		return
	end

	State.IsChargingSlingshot = true
	State.SlingshotChargeAlpha = 0
	SetHandWindEnabled(true)

	ClearAllWebs()
	local lHand = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm") or RootPart
	local rHand = Character:FindFirstChild("RightHand") or Character:FindFirstChild("Right Arm") or RootPart
	CreateRealisticWeb(lHand, resL.Position, resL.Normal, true)
	CreateRealisticWeb(rHand, resR.Position, resR.Normal, false)
end

local function ReleaseSlingshot()
	if not State.IsChargingSlingshot then return end
	State.IsChargingSlingshot = false
	ClearAllWebs()

	local alpha = math.clamp(State.SlingshotChargeAlpha, 0.3, 1)
	local forward = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z).Unit
	if forward.Magnitude ~= forward.Magnitude then forward = RootPart.CFrame.LookVector end

	State.LastJumpChargeTier = "SLINGSHOT"
	State.PeakAirHeight = 0
	State.AirBlurAlpha = 1.0
	Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)

	-- Revisi 9: Jauh lebih jauh secara horizontal dengan ketinggian rendah
	local horizSpeed = CONFIG.SlingshotHorizPower * (0.75 + alpha * 0.65)
	RootPart.AssemblyLinearVelocity = forward * horizSpeed + Vector3.new(0, CONFIG.SlingshotVertPower + alpha * 20, 0)

	SetAirTrailsEnabled(true)
	SetHandWindEnabled(true)
	task.delay(1.8, function()
		if not State.IsChargingJump and not State.IsChargingSlingshot then
			SetHandWindEnabled(false)
		end
	end)
end

-- Wall Crawl (Revisi 15: HANYA di dinding vertikal, tidak aktif di tanah)
local WallAlignOri, WallVel

local function CleanupWallCrawlConstraints()
	State.IsCrawlingOnWall = false
	if WallAlignOri and WallAlignOri.Parent then WallAlignOri.Parent:Destroy() end
	WallAlignOri = nil
	if WallVel then WallVel:Destroy() end
	WallVel = nil
	if Humanoid then Humanoid.AutoRotate = true end
end

local function SetWallCrawl(enabled)
	State.WallCrawlEnabled = enabled
	if not enabled then
		CleanupWallCrawlConstraints()
	end
end

-- Attack dengan 2 Kaki Prostetik Bawah (Revisi 10)
local function TriggerProstheticAttack()
	if not State.ProstheticEnabled or State.AttackCooldown or not RootPart then return end
	State.AttackCooldown = true
	State.AttackAnimTimer = 0.35
	State.ShakeTrauma = math.max(State.ShakeTrauma, 0.25)

	-- Efek tebasan energi kuning di depan karakter
	local slash = Instance.new("Part")
	slash.Size = Vector3.new(5.5, 0.25, 3.2)
	slash.Color = Color3.fromRGB(255, 225, 65)
	slash.Material = Enum.Material.Neon
	slash.Transparency = 0.25
	slash.Anchored = true
	slash.CanCollide = false
	slash.CanQuery = false
	slash.CFrame = RootPart.CFrame * CFrame.new(0, 0.2, -3.5) * CFrame.Angles(0, 0, math.rad(15))
	slash.Parent = VFXFolder

	TweenService:Create(slash, TweenInfo.new(0.22), {
		Size = Vector3.new(7.5, 0.05, 4.5),
		Transparency = 1
	}):Play()
	Debris:AddItem(slash, 0.25)

	task.delay(0.42, function()
		State.AttackCooldown = false
	end)
end

-- Spider-Sense ESP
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
					hl.Adornee = pChar
					hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					hl.FillColor = Color3.fromRGB(235, 35, 50)
					hl.OutlineColor = Color3.fromRGB(255, 220, 90)
					hl.FillTransparency = 0.55
					hl.OutlineTransparency = 0.1
					hl.Parent = pChar

					local bb = Instance.new("BillboardGui")
					bb.Adornee = pHead
					bb.Size = UDim2.new(0, 135, 0, 36)
					bb.StudsOffset = Vector3.new(0, 2.5, 0)
					bb.AlwaysOnTop = true
					bb.Parent = pHead

					local txt = Instance.new("TextLabel")
					txt.Size = UDim2.fromScale(1, 1)
					txt.BackgroundTransparency = 1
					txt.Font = Enum.Font.GothamBold
					txt.TextSize = 11
					txt.TextColor3 = Color3.fromRGB(255, 255, 255)
					txt.TextStrokeTransparency = 0.25
					txt.Parent = bb

					ESPObjects[plr] = {Highlight = hl, Billboard = bb, Label = txt}
				end

				local entry = ESPObjects[plr]
				if entry and entry.Label and RootPart then
					local hpPct = math.floor((pHum.Health / math.max(pHum.MaxHealth, 1)) * 100)
					local dist = math.floor((RootPart.Position - pRoot.Position).Magnitude)
					entry.Label.Text = string.format("%s\nHP: %d%% | %d studs", plr.DisplayName, hpPct, dist)
				end
			elseif ESPObjects[plr] then
				if ESPObjects[plr].Highlight then ESPObjects[plr].Highlight:Destroy() end
				if ESPObjects[plr].Billboard then ESPObjects[plr].Billboard:Destroy() end
				ESPObjects[plr] = nil
			end
		end
	end
end

-- ============================================================================
-- 7. LOOP FISIKA & ANIMASI REAL-TIME
-- ============================================================================

local WasInAir = false
local ProstheticWallAlign, ProstheticWallVel

local function CleanupProstheticWall()
	State.IsProstheticWallClimbing = false
	if ProstheticWallAlign and ProstheticWallAlign.Parent then ProstheticWallAlign.Parent:Destroy() end
	ProstheticWallAlign = nil
	if ProstheticWallVel then ProstheticWallVel:Destroy() end
	ProstheticWallVel = nil
end

RunService.Heartbeat:Connect(function(dt)
	if not Character or not RootPart or not Humanoid then return end

	if State.AttackAnimTimer > 0 then
		State.AttackAnimTimer = math.max(0, State.AttackAnimTimer - dt)
	end

	-- Charge updates
	if State.IsChargingJump then
		State.JumpChargeAlpha = math.clamp(State.JumpChargeAlpha + dt * 0.95, 0, 1)
		-- Kunci posisi agar benar-benar diam saat charge Super Jump (Revisi 5)
		RootPart.AssemblyLinearVelocity = Vector3.new(0, RootPart.AssemblyLinearVelocity.Y, 0)
	end
	if State.IsChargingSlingshot then
		State.SlingshotChargeAlpha = math.clamp(State.SlingshotChargeAlpha + dt * 1.15, 0, 1)
		-- Getaran kecil saat menahan Slingshot (Revisi 2)
		State.ShakeTrauma = math.max(State.ShakeTrauma, 0.22 + State.SlingshotChargeAlpha * 0.18)
	end

	-- Fisika Web Swinging & Swing Dash (Revisi 4 & 7)
	if State.IsSwinging and SwingData.AnchorPos then
		local toAnchor = SwingData.AnchorPos - RootPart.Position
		local dist = toAnchor.Magnitude
		local dir = toAnchor.Unit

		local camLook = Camera.CFrame.LookVector
		local forward = Vector3.new(camLook.X, 0, camLook.Z).Unit
		if forward.Magnitude ~= forward.Magnitude then forward = RootPart.CFrame.LookVector end

		if State.IsSwingDashing then
			-- Berputar mengelilingi titik jaring maksimal 1x (360° / 2*pi rad)
			local angularSpeed = 6.8
			State.SwingDashOrbitAngle = State.SwingDashOrbitAngle + angularSpeed * dt
			State.AirBlurAlpha = 1.0

			if State.SwingDashOrbitAngle >= math.pi * 2 then
				-- Sudah mencapai batas 1x putaran penuh -> lepas otomatis ke momentum depan!
				State.IsSwingDashing = false
				StopWebSwing()
				return
			end

			local tangentDir
			if State.SwingSide == "LEFT" or State.SwingSide == "RIGHT" then
				-- Putaran menyamping mengikuti sisi jaring (Revisi 7)
				local sideSign = (State.SwingSide == "RIGHT") and 1 or -1
				tangentDir = (dir:Cross(Vector3.new(0, sideSign, 0)) + forward * 0.65).Unit
			else
				-- Putaran menanjak dari bawah ke atas lalu melesat ke depan (Revisi 4)
				local rightAxis = forward:Cross(Vector3.new(0, 1, 0)).Unit
				tangentDir = dir:Cross(rightAxis).Unit
			end

			RootPart.AssemblyLinearVelocity = tangentDir * CONFIG.SwingDashSpeed
			if tangentDir.Magnitude > 0.1 then
				RootPart.CFrame = RootPart.CFrame:Lerp(CFrame.lookAt(RootPart.Position, RootPart.Position + tangentDir), 0.28)
			end
		else
			local vel = RootPart.AssemblyLinearVelocity
			if dist > SwingData.RopeLength then
				local radialSpeed = vel:Dot(dir)
				if radialSpeed < 0 then vel = vel - dir * radialSpeed end
				vel = vel + dir * ((dist - SwingData.RopeLength) * 14 * dt)
			end
			vel = vel + forward * (CONFIG.SwingBoost * dt) + Vector3.new(0, 28 * dt, 0)
			RootPart.AssemblyLinearVelocity = vel

			local flatVel = Vector3.new(vel.X, 0, vel.Z)
			if flatVel.Magnitude > 2 then
				RootPart.CFrame = RootPart.CFrame:Lerp(CFrame.lookAt(RootPart.Position, RootPart.Position + flatVel), 0.18)
			end
		end
	end

	-- Revisi 15: Wall Crawl KHUSUS DINDING (tidak aktif di tanah datar)
	if State.WallCrawlEnabled then
		local params = GetRayParams()
		local rayForward = workspace:Raycast(RootPart.Position, RootPart.CFrame.LookVector * 3.5, params)
		local rayWall = workspace:Raycast(RootPart.Position, -RootPart.CFrame.UpVector * 3.6, params)
		local hit = rayForward or (State.IsCrawlingOnWall and rayWall)

		-- Cek apakah permukaan benar-benar dinding/miring (Normal.Y < 0.65), bukan lantai tanah!
		if hit and hit.Normal.Y < 0.65 then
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

			local wallNormal = hit.Normal
			local upOnWall = (Vector3.new(0, 1, 0) - wallNormal * Vector3.new(0, 1, 0):Dot(wallNormal))
			upOnWall = (upOnWall.Magnitude < 0.05) and RootPart.CFrame.LookVector or upOnWall.Unit
			local rightOnWall = upOnWall:Cross(wallNormal).Unit
			WallAlignOri.CFrame = CFrame.fromMatrix(RootPart.Position, rightOnWall, wallNormal, -upOnWall)

			local moveDir = Humanoid.MoveDirection
			if moveDir.Magnitude > 0.05 then
				local camRight = Camera.CFrame.RightVector
				local camFwd = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z).Unit
				local inputRight = moveDir:Dot(camRight)
				local inputUp = moveDir:Dot(camFwd)
				WallVel.VectorVelocity = (upOnWall * inputUp + rightOnWall * inputRight) * CONFIG.CrawlSpeed - wallNormal * 4
			else
				WallVel.VectorVelocity = -wallNormal * 2
			end
		else
			if State.IsCrawlingOnWall then
				CleanupWallCrawlConstraints()
			end
		end
	else
		if State.IsCrawlingOnWall then
			CleanupWallCrawlConstraints()
		end
	end

	-- Revisi 16: Prosthetic Legs Auto-Walk & Auto-WallClimb (tanpa menyentuh tembok) sambil karakter diam main HP!
	local inAir = (Humanoid.FloorMaterial == Enum.Material.Air) and not State.IsCrawlingOnWall and not State.IsProstheticWallClimbing
	if State.ProstheticEnabled and not State.WallCrawlEnabled and not State.IsSwinging and not State.IsZipping and not State.IsChargingJump then
		local params = GetRayParams()
		local wallAhead = workspace:Raycast(RootPart.Position, RootPart.CFrame.LookVector * 4.2, params)

		-- Memanjat tembok menggunakan 4 kaki prostetik tanpa menyentuh dinding
		if wallAhead and wallAhead.Normal.Y < 0.55 and Humanoid.MoveDirection.Magnitude > 0.1 then
			State.IsProstheticWallClimbing = true
			State.IsProstheticWalking = false
			Humanoid.AutoRotate = false

			if not ProstheticWallAlign then
				local att = Instance.new("Attachment", RootPart)
				ProstheticWallAlign = Instance.new("AlignOrientation")
				ProstheticWallAlign.Attachment0 = att
				ProstheticWallAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
				ProstheticWallAlign.MaxTorque = 200000
				ProstheticWallAlign.Responsiveness = 25
				ProstheticWallAlign.Parent = RootPart

				ProstheticWallVel = Instance.new("LinearVelocity")
				ProstheticWallVel.Attachment0 = att
				ProstheticWallVel.MaxForce = 120000
				ProstheticWallVel.Parent = RootPart
			end

			local n = wallAhead.Normal
			local faceWall = CFrame.lookAt(RootPart.Position, RootPart.Position - n)
			ProstheticWallAlign.CFrame = faceWall
			-- Jaga jarak ~2.4 studs dari tembok (karakter tidak menyentuh tembok!) & naik ke atas
			local distToWall = (RootPart.Position - wallAhead.Position).Magnitude
			local pushOut = (2.4 - distToWall) * 14
			ProstheticWallVel.VectorVelocity = Vector3.new(0, 22, 0) + n * pushOut
			State.ProstheticCycle = State.ProstheticCycle + dt * 11
		else
			if State.IsProstheticWallClimbing then
				CleanupProstheticWall()
				Humanoid.AutoRotate = true
			end

			-- Berjalan terus menerus di tanah dengan kaki prostetik
			if not inAir and Humanoid.MoveDirection.Magnitude > 0.15 then
				State.ContinuousWalkTime = State.ContinuousWalkTime + dt
				if State.ContinuousWalkTime >= 0.75 then
					State.IsProstheticWalking = true
					State.ProstheticCycle = State.ProstheticCycle + dt * 11
				end
			else
				if State.IsProstheticWalking then
					-- Ketika berhenti -> karakter melompat kecil & menyimpan HP kembali!
					State.IsProstheticWalking = false
					Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
					RootPart.AssemblyLinearVelocity = Vector3.new(0, 38, 0)
				end
				State.ContinuousWalkTime = 0
			end
		end
	else
		if State.IsProstheticWallClimbing then
			CleanupProstheticWall()
		end
		State.IsProstheticWalking = false
		State.ContinuousWalkTime = 0
	end

	-- Cek Lompatan Panjang / Tinggi untuk Animasi Main HP di Udara (Revisi 13) & Web Wings Glider (Revisi 1)
	local heightAboveGround = GetHeightAboveGround()
	if inAir then
		State.PeakAirHeight = math.max(State.PeakAirHeight, heightAboveGround)

		-- Main HP di udara jika lompatan tinggi (> 26 studs) dan masih cukup jauh dari tanah (> 16 studs)
		if State.PeakAirHeight > 26 and heightAboveGround > 16 and not State.IsSwinging and not State.IsZipping and not State.AirSpinActive then
			State.IsPlayingMidAirPhone = true
		else
			State.IsPlayingMidAirPhone = false
		end

		-- Web Wings Glider aktif saat meluncur di udara (ketika tidak spin & tidak main HP)
		State.IsGliding = State.GliderEnabled and not State.IsSwinging and not State.IsZipping and not State.AirSpinActive and not State.IsPlayingMidAirPhone and (RootPart.AssemblyLinearVelocity.Y < -4)
	else
		State.PeakAirHeight = 0
		State.IsPlayingMidAirPhone = false
		State.IsGliding = false
	end

	SetWebWingsVisible(State.IsGliding)

	-- Kelola Visibilitas HP di Tangan vs Pinggang (Revisi 13 & 16)
	local shouldHoldPhone = State.IsPlayingMidAirPhone or State.IsProstheticWalking or State.IsProstheticWallClimbing
	SetPhoneInHand(shouldHoldPhone)

	-- Deteksi Pendaratan
	if WasInAir and not inAir then
		State.AirSpinActive = false
		State.IsPlayingMidAirPhone = false
		SetAirTrailsEnabled(false)
		SetHandWindEnabled(false)
		SetFallWindEnabled(false)

		if State.LastJumpChargeTier == "MID" or State.LastJumpChargeTier == "EXTRA" then
			State.ShakeTrauma = (State.LastJumpChargeTier == "EXTRA") and 1.0 or 0.65
			local groundPos = RootPart.Position - Vector3.new(0, Humanoid.HipHeight + 1.2, 0)
			SpawnGroundCrater(groundPos, CONFIG.CraterRadius)
			State.LandingPoseTimer = 1.15
		elseif State.LastJumpChargeTier == "SLINGSHOT" then
			State.LandingPoseTimer = 1.05
		end
		State.LastJumpChargeTier = "NONE"
	end
	WasInAir = inAir

	if State.LandingPoseTimer > 0 then
		State.LandingPoseTimer = math.max(0, State.LandingPoseTimer - dt)
		if Humanoid.MoveDirection.Magnitude > 0.15 and State.LandingPoseTimer < 0.75 then
			State.LandingPoseTimer = 0
		end
	end

	if State.AirSpinActive then
		State.AirSpinAngle = State.AirSpinAngle + dt * 4.4
	end

	local speed = RootPart.AssemblyLinearVelocity.Magnitude
	if speed > 1.2 then
		State.CrawlCycle = State.CrawlCycle + dt * (speed * 0.55)
	end

	-- Update Blur Udara saat Dash (Revisi 3)
	if State.IsZipping or State.IsSwingDashing or (inAir and speed > 115) then
		State.AirBlurAlpha = math.min(1, State.AirBlurAlpha + dt * 6)
	else
		State.AirBlurAlpha = math.max(0, State.AirBlurAlpha - dt * 4.5)
	end
	AirBlurEffect.Size = State.AirBlurAlpha * 11

	-- Update Efek Jatuh Realistis (Revisi 11)
	SetFallWindEnabled(inAir and RootPart.AssemblyLinearVelocity.Y < -18)

	AnimateProstheticLegs(dt)
	UpdateSpiderSenseESP()
end)

-- Override Animasi Karakter setiap Frame
RunService.Stepped:Connect(function(_, dt)
	if not Character or not RootPart or not Humanoid then return end
	local speed = Vector3.new(RootPart.AssemblyLinearVelocity.X, 0, RootPart.AssemblyLinearVelocity.Z).Magnitude
	local inAir = (Humanoid.FloorMaterial == Enum.Material.Air)

	if State.IsSwinging then
		ApplyWebSwingAndDashPose(0.28)
	elseif State.IsChargingJump then
		ApplySuperJumpChargePose(State.JumpChargeAlpha, 0.25)
	elseif State.IsChargingSlingshot then
		ApplySlingshotPullPose(0.25)
	elseif State.IsCrawlingOnWall then
		ApplySpiderWallCrawlPose(State.CrawlCycle, math.clamp(speed / 12, 0, 1.3), 0.25)
	elseif State.IsProstheticWalking or State.IsProstheticWallClimbing then
		ApplyProstheticPhoneWalkPose(0.25)
	elseif State.IsPlayingMidAirPhone and inAir then
		ApplyMidAirPhonePose(0.22)
	elseif State.AirSpinActive and inAir then
		ApplyAerialSpinPose(State.AirSpinAngle, 0.25)
	elseif State.IsGliding and inAir then
		ApplyWebWingsGlidePose(0.22)
	elseif inAir then
		ApplyAirSpreadEagleOrJumpPose(RootPart.AssemblyLinearVelocity.Y, 0.2)
	elseif State.LandingPoseTimer > 0 then
		ApplySpiderCrouchPose(0.32)
	elseif speed < 1.2 then
		ApplySpiderCrouchPose(0.18)
	else
		ResetAllJoints(0.22)
	end
end)

-- Screen Shake + Shift-Lock Camera (Revisi 2 & 8)
RunService.RenderStepped:Connect(function(dt)
	if not Camera or not RootPart then return end

	if State.ShiftLockEnabled then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		local _, yRot, _ = Camera.CFrame:ToEulerAnglesYXZ()
		RootPart.CFrame = CFrame.new(RootPart.Position) * CFrame.Angles(0, yRot, 0)
	else
		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end

	if State.ShakeTrauma > 0 then
		local shake = (State.ShakeTrauma ^ 2) * 1.35
		local offset = Vector3.new(
			(math.random() * 2 - 1) * shake,
			(math.random() * 2 - 1) * shake,
			(math.random() * 2 - 1) * shake * 0.5
		)
		Camera.CFrame = Camera.CFrame * CFrame.new(offset)
		State.ShakeTrauma = math.max(0, State.ShakeTrauma - dt * 1.9)
	end
end)

-- ============================================================================
-- 8. MOBILE HUD GUI DENGAN LOGO KHUSUS & CROSSHAIR GEPENG (REVISI 3, 8, 15)
-- ============================================================================

local function BuildCustomButtonLogo(parent, logoType)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(0, 26, 0, 26)
	holder.Position = UDim2.new(0.5, -13, 0.14, 0)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local function AddBar(w, h, x, y, rot, col)
		local f = Instance.new("Frame")
		f.Size = UDim2.new(0, w, 0, h)
		f.Position = UDim2.new(0.5, x - w/2, 0.5, y - h/2)
		f.Rotation = rot or 0
		f.BackgroundColor3 = col or Color3.fromRGB(255, 255, 255)
		f.BorderSizePixel = 0
		f.Parent = holder
		Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		return f
	end

	if logoType == "SWING" then
		-- Logo Jaring Laba-Laba (3 garis bersilang)
		AddBar(2, 22, 0, 0, 0)
		AddBar(2, 22, 0, 0, 60)
		AddBar(2, 22, 0, 0, -60)
	elseif logoType == "SWINGDASH" then
		-- Logo Panah Putar Cepat (Double Chevron)
		AddBar(12, 3, -2, -4, 35)
		AddBar(12, 3, -2, 4, -35)
		AddBar(12, 3, 5, -4, 35)
		AddBar(12, 3, 5, 4, -35)
	elseif logoType == "ZIP" then
		-- Logo Petir / Dash Lurus
		AddBar(14, 3, -2, -4, -35)
		AddBar(16, 3, 0, 0, 25)
		AddBar(14, 3, 2, 4, -35)
	elseif logoType == "JUMP" then
		-- Logo Panah Kejut ke Atas
		AddBar(13, 3, -4, -3, -40)
		AddBar(13, 3, 4, -3, 40)
		AddBar(13, 3, -4, 4, -40)
		AddBar(13, 3, 4, 4, 40)
	elseif logoType == "SLING" then
		-- Logo Ketapel Y-Fork
		AddBar(3, 12, 0, 6, 0)
		AddBar(3, 13, -5, -4, -32)
		AddBar(3, 13, 5, -4, 32)
	elseif logoType == "GLIDE" then
		-- Logo Sayap Web Wings
		AddBar(13, 3, -6, 0, -25)
		AddBar(13, 3, 6, 0, 25)
		AddBar(4, 10, 0, 1, 0)
	elseif logoType == "CRAWL" then
		-- Logo Kaki Laba-Laba Dinding
		AddBar(8, 10, 0, 0, 0)
		AddBar(18, 2, 0, -3, 20)
		AddBar(18, 2, 0, 3, -20)
	elseif logoType == "SENSE" then
		-- Logo Radar Spider-Sense
		local ring = AddBar(18, 18, 0, 0, 0, Color3.fromRGB(255, 255, 255))
		ring.BackgroundTransparency = 1
		local st = Instance.new("UIStroke", ring)
		st.Color = Color3.fromRGB(255, 255, 255)
		st.Thickness = 2
		AddBar(6, 6, 0, 0, 0)
	elseif logoType == "ARMS" then
		-- Logo 4 Kaki Laba-Laba Kuning
		local gold = Color3.fromRGB(255, 220, 65)
		AddBar(3, 18, -7, 0, -25, gold)
		AddBar(3, 18, -3, -2, -10, gold)
		AddBar(3, 18, 3, -2, 10, gold)
		AddBar(3, 18, 7, 0, 25, gold)
	elseif logoType == "BLOCK" then
		-- Logo Perisai Pertahanan
		local sh = AddBar(16, 18, 0, 0, 0, Color3.fromRGB(255, 220, 75))
		sh.BackgroundTransparency = 0.25
		local st = Instance.new("UIStroke", sh)
		st.Color = Color3.fromRGB(255, 255, 255)
		st.Thickness = 2
	elseif logoType == "ATTACK" then
		-- Logo Cakar Serangan Silang
		AddBar(20, 3, 0, 0, 45, Color3.fromRGB(255, 225, 75))
		AddBar(20, 3, 0, 0, -45, Color3.fromRGB(255, 225, 75))
	elseif logoType == "SHIFTLOCK" then
		-- Logo Persegi Panjang Gepeng + Titik Putih
		local box = AddBar(20, 11, 0, 0, 0)
		box.BackgroundTransparency = 1
		local st = Instance.new("UIStroke", box)
		st.Color = Color3.fromRGB(255, 255, 255)
		st.Thickness = 2
		AddBar(4, 4, 0, 0, 0)
	elseif logoType == "SUIT" then
		-- Logo Mata Topeng Spider-Man
		AddBar(8, 5, -5, 0, 22)
		AddBar(8, 5, 5, 0, -22)
	end
end

local function BuildMobileSkillGUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("SpiderManMobileHUD")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SpiderManMobileHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	-- Revisi 3: Efek Blur Pinggiran Udara di Layar saat Dash (area tengah tetap bersih untuk karakter)
	local speedVignette = Instance.new("Frame")
	speedVignette.Name = "AirSpeedEdgeOverlay"
	speedVignette.Size = UDim2.fromScale(1, 1)
	speedVignette.BackgroundTransparency = 1
	speedVignette.Parent = gui
	local edgeStroke = Instance.new("UIStroke", speedVignette)
	edgeStroke.Color = Color3.fromRGB(225, 242, 255)
	edgeStroke.Thickness = 28
	edgeStroke.Transparency = 1

	-- Revisi 8: Crosshair Shift-Lock Persegi Panjang Gepeng Kecil + Titik Putih di Tengah
	local crosshairBox = Instance.new("Frame")
	crosshairBox.Name = "SlimRectCrosshair"
	crosshairBox.Size = UDim2.new(0, 32, 0, 15) -- Persegi panjang kecil & gepeng
	crosshairBox.Position = UDim2.new(0.5, -16, 0.5, -7.5)
	crosshairBox.BackgroundTransparency = 1
	crosshairBox.Visible = false
	crosshairBox.Parent = gui

	local chStroke = Instance.new("UIStroke", crosshairBox)
	chStroke.Color = Color3.fromRGB(255, 255, 255)
	chStroke.Thickness = 1.6
	chStroke.Transparency = 0.15

	local chCorner = Instance.new("UICorner", crosshairBox)
	chCorner.CornerRadius = UDim.new(0, 3)

	local centerDot = Instance.new("Frame")
	centerDot.Name = "WhiteCenterDot"
	centerDot.Size = UDim2.new(0, 4, 0, 4)
	centerDot.Position = UDim2.new(0.5, -2, 0.5, -2)
	centerDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	centerDot.BorderSizePixel = 0
	centerDot.Parent = crosshairBox
	Instance.new("UICorner", centerDot).CornerRadius = UDim.new(1, 0)

	-- Charge Bar Super Jump & Slingshot
	local chargeContainer = Instance.new("Frame")
	chargeContainer.Size = UDim2.new(0, 220, 0, 24)
	chargeContainer.Position = UDim2.new(0.5, -110, 0.78, 0)
	chargeContainer.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
	chargeContainer.BackgroundTransparency = 0.2
	chargeContainer.Visible = false
	chargeContainer.Parent = gui
	Instance.new("UICorner", chargeContainer).CornerRadius = UDim.new(0, 8)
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
	chargeLabel.TextSize = 11
	chargeLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	chargeLabel.Parent = chargeContainer

	-- Pembuat Tombol Mobile dengan Logo Khusus (Revisi 15)
	local AllButtons = {}
	local function CreateLogoButton(name, labelText, logoType, posScale, sizePx, bgColor)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Size = UDim2.new(0, sizePx, 0, sizePx)
		btn.Position = posScale
		btn.BackgroundColor3 = bgColor
		btn.BackgroundTransparency = 0.14
		btn.Text = ""
		btn.AutoButtonColor = true
		btn.Parent = gui

		Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
		local st = Instance.new("UIStroke", btn)
		st.Color = Color3.fromRGB(255, 255, 255)
		st.Thickness = 2
		st.Transparency = 0.3

		BuildCustomButtonLogo(btn, logoType)

		local lbl = Instance.new("TextLabel")
		lbl.Name = "SubLabel"
		lbl.Size = UDim2.new(1, -6, 0, 16)
		lbl.Position = UDim2.new(0, 3, 1, -20)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = labelText
		lbl.TextSize = 9
		lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		lbl.Parent = btn

		AllButtons[name] = {Button = btn, Label = lbl, Stroke = st}
		return btn, lbl, st
	end

	-- Fungsi Pengunci Tombol saat Super Jump Charge (Revisi 5)
	SetAllButtonsLocked = function(locked, exceptName)
		for bName, data in pairs(AllButtons) do
			if bName ~= exceptName then
				data.Button.Active = not locked
				data.Button.BackgroundTransparency = locked and 0.65 or 0.14
			end
		end
	end

	-- Tata Letak Tombol Kanan (Aksi Utama & Gerak Udara)
	local btnSwing, _, stSwing = CreateLogoButton("BtnWebSwing", "SWING", "SWING", UDim2.new(1, -98, 0.44, 0), 74, Color3.fromRGB(205, 28, 38))
	local btnSwingDash, _, _ = CreateLogoButton("BtnSwingDash", "DASH", "SWINGDASH", UDim2.new(1, -98, 0.28, 0), 62, Color3.fromRGB(240, 145, 25))
	local btnZip, _, _ = CreateLogoButton("BtnWebZip", "ZIP", "ZIP", UDim2.new(1, -178, 0.52, 0), 64, Color3.fromRGB(24, 68, 165))
	local btnSuperJump, _, _ = CreateLogoButton("BtnSuperJump", "S.JUMP", "JUMP", UDim2.new(1, -178, 0.37, 0), 64, Color3.fromRGB(215, 55, 45))
	local btnSlingshot, _, _ = CreateLogoButton("BtnSlingshot", "SLING", "SLING", UDim2.new(1, -178, 0.22, 0), 62, Color3.fromRGB(32, 95, 195))

	-- Tombol Prostetik Kaki Laba-Laba (Block & Attack - Revisi 10)
	local btnAttack, _, _ = CreateLogoButton("BtnAttack", "HIT", "ATTACK", UDim2.new(1, -252, 0.52, 0), 60, Color3.fromRGB(210, 155, 18))
	local btnBlock, _, stBlock = CreateLogoButton("BtnBlock", "BLOCK", "BLOCK", UDim2.new(1, -252, 0.37, 0), 60, Color3.fromRGB(165, 120, 15))

	-- Tata Letak Tombol Utility Kiri Atas/Tengah (Toggle Mode & ShiftLock)
	local btnShiftLock, lblShift, stShift = CreateLogoButton("BtnShiftLock", "LOCK", "SHIFTLOCK", UDim2.new(0, 18, 0.32, 0), 54, Color3.fromRGB(45, 48, 60))
	local btnGlide, lblGlide, _ = CreateLogoButton("BtnGlide", "WING ON", "GLIDE", UDim2.new(0, 18, 0.44, 0), 54, Color3.fromRGB(28, 85, 175))
	local btnCrawl, lblCrawl, _ = CreateLogoButton("BtnWallCrawl", "CRAWL", "CRAWL", UDim2.new(0, 18, 0.56, 0), 54, Color3.fromRGB(45, 48, 60))
	local btnSense, lblSense, _ = CreateLogoButton("BtnSpiderSense", "SENSE", "SENSE", UDim2.new(0, 80, 0.32, 0), 54, Color3.fromRGB(45, 48, 60))
	local btnArms, lblArms, _ = CreateLogoButton("BtnArms", "LEGS ON", "ARMS", UDim2.new(0, 80, 0.44, 0), 54, Color3.fromRGB(205, 150, 20))
	local btnSuit, lblSuit, _ = CreateLogoButton("BtnSuit", "SUIT ON", "SUIT", UDim2.new(0, 80, 0.56, 0), 54, Color3.fromRGB(195, 28, 38))

	-- KONEKSI EVENT TOMBOL
	btnSwing.InputBegan:Connect(function(inp)
		if not btnSwing.Active then return end
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			stSwing.Color = Color3.fromRGB(255, 220, 80)
			StartWebSwing()
		end
	end)
	btnSwing.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			stSwing.Color = Color3.fromRGB(255, 255, 255)
			StopWebSwing()
		end
	end)

	btnSwingDash.Activated:Connect(function()
		if btnSwingDash.Active then TriggerSwingDash() end
	end)

	btnZip.Activated:Connect(function()
		if btnZip.Active then TriggerWebZip() end
	end)

	btnSuperJump.InputBegan:Connect(function(inp)
		if not btnSuperJump.Active then return end
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			StartSuperJumpCharge()
		end
	end)
	btnSuperJump.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			ReleaseSuperJump()
		end
	end)

	btnSlingshot.InputBegan:Connect(function(inp)
		if not btnSlingshot.Active then return end
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			StartSlingshotCharge()
		end
	end)
	btnSlingshot.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			ReleaseSlingshot()
		end
	end)

	btnAttack.Activated:Connect(function()
		if btnAttack.Active then TriggerProstheticAttack() end
	end)

	btnBlock.InputBegan:Connect(function(inp)
		if not btnBlock.Active or not State.ProstheticEnabled then return end
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			State.IsBlocking = true
			stBlock.Color = Color3.fromRGB(255, 235, 90)
		end
	end)
	btnBlock.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			State.IsBlocking = false
			stBlock.Color = Color3.fromRGB(255, 255, 255)
		end
	end)

	btnShiftLock.Activated:Connect(function()
		if not btnShiftLock.Active then return end
		State.ShiftLockEnabled = not State.ShiftLockEnabled
		crosshairBox.Visible = State.ShiftLockEnabled
		btnShiftLock.BackgroundColor3 = State.ShiftLockEnabled and Color3.fromRGB(205, 28, 38) or Color3.fromRGB(45, 48, 60)
		stShift.Color = State.ShiftLockEnabled and Color3.fromRGB(255, 220, 80) or Color3.fromRGB(255, 255, 255)
		lblShift.Text = State.ShiftLockEnabled and "LOCK ON" or "LOCK"
	end)

	btnGlide.Activated:Connect(function()
		if not btnGlide.Active then return end
		State.GliderEnabled = not State.GliderEnabled
		lblGlide.Text = State.GliderEnabled and "WING ON" or "WING OFF"
		btnGlide.BackgroundColor3 = State.GliderEnabled and Color3.fromRGB(28, 85, 175) or Color3.fromRGB(45, 48, 60)
	end)

	btnCrawl.Activated:Connect(function()
		if not btnCrawl.Active then return end
		SetWallCrawl(not State.WallCrawlEnabled)
		lblCrawl.Text = State.WallCrawlEnabled and "CRAWL ON" or "CRAWL"
		btnCrawl.BackgroundColor3 = State.WallCrawlEnabled and Color3.fromRGB(205, 28, 38) or Color3.fromRGB(45, 48, 60)
	end)

	btnSense.Activated:Connect(function()
		if not btnSense.Active then return end
		State.SpiderSenseEnabled = not State.SpiderSenseEnabled
		lblSense.Text = State.SpiderSenseEnabled and "SENSE ON" or "SENSE"
		btnSense.BackgroundColor3 = State.SpiderSenseEnabled and Color3.fromRGB(215, 35, 50) or Color3.fromRGB(45, 48, 60)
		if not State.SpiderSenseEnabled then ClearSpiderSenseESP() end
	end)

	btnArms.Activated:Connect(function()
		if not btnArms.Active then return end
		State.ProstheticEnabled = not State.ProstheticEnabled
		lblArms.Text = State.ProstheticEnabled and "LEGS ON" or "LEGS OFF"
		btnArms.BackgroundColor3 = State.ProstheticEnabled and Color3.fromRGB(205, 150, 20) or Color3.fromRGB(45, 48, 60)
		btnAttack.Visible = State.ProstheticEnabled
		btnBlock.Visible = State.ProstheticEnabled
		if Character then BuildYellowProstheticLegs(Character) end
	end)

	btnSuit.Activated:Connect(function()
		if not btnSuit.Active then return end
		State.SuitEnabled = not State.SuitEnabled
		lblSuit.Text = State.SuitEnabled and "SUIT ON" or "SUIT OFF"
		btnSuit.BackgroundColor3 = State.SuitEnabled and Color3.fromRGB(195, 28, 38) or Color3.fromRGB(45, 48, 60)
		if Character then ApplyAdvancedSpiderSuit(Character) end
	end)

	-- Update HUD Visuals Real-Time
	RunService.RenderStepped:Connect(function()
		edgeStroke.Transparency = 1 - (State.AirBlurAlpha * 0.65)
		btnSwingDash.Visible = State.IsSwinging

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
-- 9. INISIALISASI KARAKTER & RESPAWN
-- ============================================================================

local function OnCharacterAdded(char)
	Character = char
	Humanoid = char:WaitForChild("Humanoid")
	RootPart = char:WaitForChild("HumanoidRootPart")

	State.IsSwinging = false
	State.IsSwingDashing = false
	State.IsZipping = false
	State.IsChargingJump = false
	State.IsChargingSlingshot = false
	State.AirSpinActive = false
	State.IsPlayingMidAirPhone = false
	State.LandingPoseTimer = 0
	State.IsBlocking = false
	SetWallCrawl(false)
	CleanupProstheticWall()
	ClearAllWebs()
	ClearPhysicsConstraints()

	task.wait(0.25)
	CacheJoints(char)
	SetupParticleFX(char)
	SetupWebWings(char)
	SetupPhoneProp(char)
	ApplyAdvancedSpiderSuit(char)
	BuildYellowProstheticLegs(char)
end

if LocalPlayer.Character then
	OnCharacterAdded(LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(OnCharacterAdded)

BuildMobileSkillGUI()