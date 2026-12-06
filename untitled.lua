-- =========================================================================
-- SPIDER-MAN SINGLE SCRIPT (ALL-IN-ONE CLIENT SCRIPT)
-- - 100% Single Script (Tidak perlu ServerScript / RemoteEvent terpisah)
-- - Tidak menghapus / mengubah tombol GUI yang sudah ada sebelumnya
-- =========================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local mouse = player:GetMouse()

-- ==========================================
-- PENGATURAN FISIKA, VISUAL & SUARA LENGKAP
-- ==========================================
local CONFIG = {
	MaxWebDistance = 280,
	SwingForce = 120,
	SwingBoost = 85,
	ZipSpeed = 150,
	WallClimbSpeed = 24,
	GravityCompensation = 0.68,

	-- ID Suara Jaring Lengkap (Persis saat menembak, menempel, angin & lepas)
	Sounds = {
		Thwip   = "rbxassetid://9114224721", -- Suara tembakan jaring tajam (Thwip)
		Whoosh  = "rbxassetid://9114122647", -- Suara desingan angin saat meluncur
		Attach  = "rbxassetid://9114373452", -- Suara jaring menempel ke tembok/pohon
		Release = "rbxassetid://9113876432"  -- Suara lepas jaring
	}
}

-- State Global
local character, humanoid, hrp
local alignOrient, vectorForce, attRoot, windSound
local activeVisuals = {}
local hookedButtons = setmetatable({}, {__mode = "k"})

local isSwinging = false
local isZipping = false
local isWallClimbing = false
local isHanging = false
local anchorPoint = nil
local ropeLength = 0

-- ==========================================
-- UTILITAS VEKTOR AMAN (ANTI ERROR .Unit)
-- ==========================================
local function safeUnit(vec, fallback)
	if vec and vec.Magnitude > 0.001 then
		return vec.Unit
	end
	return fallback or Vector3.new(0, 0, -1)
end

-- ==========================================
-- SISTEM SUARA LENGKAP (INSTAN 0ms DELAY)
-- ==========================================
local function playWebSound(soundId, volume, pitch)
	local parentObj = hrp or workspace
	local sound = Instance.new("Sound")
	sound.Name = "SpiderWebSFX"
	sound.SoundId = soundId
	sound.Volume = volume or 1.2
	sound.PlaybackSpeed = pitch or 1
	sound.Parent = parentObj
	sound:Play()
	Debris:AddItem(sound, 3)
end

local function triggerFullWebShotSounds()
	local pitchVar = math.random(96, 106) / 100
	-- 1. Suara tembakan utama (Thwip)
	playWebSound(CONFIG.Sounds.Thwip, 1.5, pitchVar)
	-- 2. Suara hentakan udara awal (Whoosh)
	playWebSound(CONFIG.Sounds.Whoosh, 1.0, pitchVar * 0.95)
	-- 3. Suara jaring menempel sepersekian detik kemudian (Attach)
	task.delay(0.06, function()
		if isSwinging or isZipping or isHanging then
			playWebSound(CONFIG.Sounds.Attach, 0.95, 1.05)
		end
	end)
end

-- ==========================================
-- VISUAL JARING PUTIH TIPIS (GAYA VIDEO)
-- ==========================================
local function clearWebVisuals()
	for _, item in ipairs(activeVisuals) do
		if item and item.Parent then
			item:Destroy()
		end
	end
	table.clear(activeVisuals)
end

local function createWebVisual(targetPos)
	clearWebVisuals()
	if not character or not hrp then return end

	local rightHand = character:FindFirstChild("RightHand")
		or character:FindFirstChild("Right Arm")
		or hrp

	local attStart = Instance.new("Attachment")
	attStart.Name = "SpiderWebStart"
	attStart.Position = Vector3.new(0, -0.45, 0)
	attStart.Parent = rightHand

	local anchorPart = Instance.new("Part")
	anchorPart.Name = "SpiderSingleWeb_Anchor"
	anchorPart.Anchored = true
	anchorPart.CanCollide = false
	anchorPart.CanQuery = false
	anchorPart.Transparency = 1
	anchorPart.Size = Vector3.new(0.2, 0.2, 0.2)
	anchorPart.Position = targetPos
	anchorPart.Parent = workspace

	local attEnd = Instance.new("Attachment")
	attEnd.Name = "SpiderWebEnd"
	attEnd.Parent = anchorPart

	-- Beam jaring putih dengan sedikit lengkungan alami seperti di video
	local beam = Instance.new("Beam")
	beam.Name = "SpiderWebLine"
	beam.Attachment0 = attStart
	beam.Attachment1 = attEnd
	beam.Color = ColorSequence.new(Color3.fromRGB(245, 245, 245))
	beam.Transparency = NumberSequence.new(0)
	beam.Width0 = 0.14
	beam.Width1 = 0.09
	beam.FaceCamera = true
	beam.LightEmission = 0.35 -- Tetap jelas saat malam/berkabut seperti di video
	beam.Segments = 12
	beam.CurveSize0 = math.random(-2, 2)
	beam.CurveSize1 = math.random(-2, 2)
	beam.Parent = anchorPart

	-- Luruskan tali perlahan setelah menempel
	task.spawn(function()
		for i = 1, 8 do
			if not beam or not beam.Parent then break end
			beam.CurveSize0 = beam.CurveSize0 * 0.65
			beam.CurveSize1 = beam.CurveSize1 * 0.65
			task.wait(0.02)
		end
	end)

	-- Kilau jaring singkat di pergelangan tangan
	local attTrailTop = Instance.new("Attachment")
	attTrailTop.Position = Vector3.new(0, 0.4, 0)
	attTrailTop.Parent = rightHand

	local trail = Instance.new("Trail")
	trail.Attachment0 = attStart
	trail.Attachment1 = attTrailTop
	trail.Lifetime = 0.2
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1)
	})
	trail.Parent = rightHand

	table.insert(activeVisuals, attStart)
	table.insert(activeVisuals, anchorPart)
	table.insert(activeVisuals, attEnd)
	table.insert(activeVisuals, beam)
	table.insert(activeVisuals, attTrailTop)
	table.insert(activeVisuals, trail)
end

-- ==========================================
-- PENCARI TITIK TEMPEL JARING PINTAR
-- ==========================================
local function getRayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {character}
	return params
end

local function findWebAnchor(aimDirection, allowSkyFallback)
	if not hrp then return nil end
	local origin = hrp.Position + Vector3.new(0, 1.5, 0)
	local params = getRayParams()

	local result = workspace:Raycast(origin, safeUnit(aimDirection) * CONFIG.MaxWebDistance, params)
	if result and result.Instance and result.Instance.CanCollide then
		return result.Position
	end

	-- Cari bangunan/pohon terdekat di arah atas kamera
	if allowSkyFallback then
		local offsets = {
			Vector3.new(0, 0.45, 0),
			Vector3.new(0.28, 0.55, 0),
			Vector3.new(-0.28, 0.55, 0),
			Vector3.new(0, 0.8, 0)
		}
		for _, off in ipairs(offsets) do
			local searchDir = safeUnit(camera.CFrame.LookVector + off) * CONFIG.MaxWebDistance
			local fallback = workspace:Raycast(origin, searchDir, params)
			if fallback and fallback.Instance and fallback.Instance.CanCollide then
				return fallback.Position
			end
		end

		-- Jika berayun tinggi di atas atap/langit kosong (seperti di video),
		-- buat titik ayunan tinggi otomatis agar tidak pernah gagal berayun
		local skyDir = safeUnit(Vector3.new(camera.CFrame.LookVector.X, 0.85, camera.CFrame.LookVector.Z))
		return origin + (skyDir * 135)
	end

	return nil
end

-- ==========================================
-- AKSI UTAMA (SWING, ZIP, HANG, RELEASE)
-- ==========================================
local function stopAllWebActions(jumpBoost)
	if not hrp or not humanoid then return end

	if isSwinging or isZipping or isHanging then
		playWebSound(CONFIG.Sounds.Release, 0.75, 1.1)
	end

	isSwinging = false
	isZipping = false
	isHanging = false
	anchorPoint = nil

	clearWebVisuals()

	if vectorForce then vectorForce.Enabled = false end
	if alignOrient then alignOrient.Enabled = false end
	humanoid.PlatformStand = false

	if jumpBoost then
		local forward = safeUnit(camera.CFrame.LookVector)
		local curVel = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = Vector3.new(
			curVel.X + forward.X * 36,
			math.max(curVel.Y + 42, 50),
			curVel.Z + forward.Z * 36
		)
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

local function startSwing()
	if not hrp or not humanoid then return end
	if isHanging then stopAllWebActions(false) end
	isWallClimbing = false

	local aimDir
	if UserInputService.TouchEnabled then
		aimDir = safeUnit(camera.CFrame.LookVector + Vector3.new(0, 0.25, 0))
	else
		aimDir = safeUnit(mouse.Hit.Position - hrp.Position, camera.CFrame.LookVector)
	end

	local hitPos = findWebAnchor(aimDir, true)
	if not hitPos then return end

	anchorPoint = hitPos
	ropeLength = math.max((anchorPoint - hrp.Position).Magnitude, 12)
	isSwinging = true
	isZipping = false

	humanoid.PlatformStand = true
	vectorForce.Enabled = true
	alignOrient.Enabled = true

	local toAnchor = safeUnit(anchorPoint - hrp.Position)
	hrp.AssemblyLinearVelocity = hrp.AssemblyLinearVelocity + (toAnchor * 32) + Vector3.new(0, 18, 0)

	createWebVisual(anchorPoint)
	triggerFullWebShotSounds()
end

local function startWebZip()
	if not hrp or not humanoid then return end
	isWallClimbing = false

	local hitPos = findWebAnchor(camera.CFrame.LookVector, false)
	if not hitPos then return end

	anchorPoint = hitPos
	isZipping = true
	isSwinging = false
	isHanging = false

	humanoid.PlatformStand = true
	alignOrient.Enabled = true
	vectorForce.Enabled = false

	createWebVisual(anchorPoint)
	triggerFullWebShotSounds()
end

local function toggleUpsideDownHang()
	if not hrp or not humanoid then return end
	if isHanging then
		stopAllWebActions(false)
		return
	end

	-- Tembak lurus ke atas ke cabang pohon atau atap (seperti awal video 2)
	local upResult = workspace:Raycast(hrp.Position, Vector3.new(0, 95, 0), getRayParams())
	if not upResult then return end

	stopAllWebActions(false)
	anchorPoint = upResult.Position
	ropeLength = math.clamp((anchorPoint - hrp.Position).Magnitude, 6, 45)
	isHanging = true

	humanoid.PlatformStand = true
	alignOrient.Enabled = true
	vectorForce.Enabled = true

	createWebVisual(anchorPoint)
	triggerFullWebShotSounds()
end

-- ==========================================
-- INISIALISASI KARAKTER (AMAN SAAT RESPAWN)
-- ==========================================
local function setupCharacter(char)
	character = char
	humanoid = char:WaitForChild("Humanoid")
	hrp = char:WaitForChild("HumanoidRootPart")

	isSwinging = false
	isZipping = false
	isWallClimbing = false
	isHanging = false
	anchorPoint = nil
	clearWebVisuals()

	attRoot = Instance.new("Attachment")
	attRoot.Name = "SpiderSingleAtt"
	attRoot.Parent = hrp

	alignOrient = Instance.new("AlignOrientation")
	alignOrient.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOrient.Attachment0 = attRoot
	alignOrient.MaxTorque = 38000
	alignOrient.Responsiveness = 18
	alignOrient.Enabled = false
	alignOrient.Parent = hrp

	vectorForce = Instance.new("VectorForce")
	vectorForce.Attachment0 = attRoot
	vectorForce.RelativeTo = Enum.ActuatorRelativeTo.World
	vectorForce.Enabled = false
	vectorForce.Parent = hrp

	windSound = Instance.new("Sound")
	windSound.Name = "SpiderWindLoop"
	windSound.SoundId = CONFIG.Sounds.Whoosh
	windSound.Volume = 0
	windSound.Looped = true
	windSound.PlaybackSpeed = 0.85
	windSound.Parent = hrp
	windSound:Play()

	humanoid.Died:Connect(function()
		clearWebVisuals()
	end)
end

if player.Character then
	setupCharacter(player.Character)
end
player.CharacterAdded:Connect(setupCharacter)

-- ==========================================
-- LOOP FISIKA REAL-TIME
-- ==========================================
RunService.Heartbeat:Connect(function(dt)
	if not character or not hrp or not humanoid or humanoid.Health <= 0 then return end

	local vel = hrp.AssemblyLinearVelocity
	local speed = vel.Magnitude

	-- Suara desingan angin dinamis sesuai kecepatan ayunan
	if windSound then
		if (isSwinging or isZipping) and speed > 24 then
			windSound.Volume = math.clamp((speed - 24) / 85, 0, 0.9)
			windSound.PlaybackSpeed = math.clamp(0.85 + (speed / 155), 0.85, 1.5)
		else
			windSound.Volume = math.max(0, windSound.Volume - dt * 4)
		end
	end

	-- 1. WEB SWINGING
	if isSwinging and anchorPoint then
		local offset = hrp.Position - anchorPoint
		local dist = offset.Magnitude
		local dirFromAnchor = safeUnit(offset, Vector3.new(0, -1, 0))

		if dist > ropeLength then
			hrp.Position = anchorPoint + dirFromAnchor * ropeLength
			local radialVel = vel:Dot(dirFromAnchor)
			if radialVel > 0 then
				vel = vel - (dirFromAnchor * radialVel)
				hrp.AssemblyLinearVelocity = vel
			end
		end

		local moveDir = humanoid.MoveDirection
		local camFlat = safeUnit(Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z))
		local swingDrive = (camFlat * CONFIG.SwingForce) + (moveDir * CONFIG.SwingBoost)
		local antiGrav = Vector3.new(0, workspace.Gravity * hrp.AssemblyMass * CONFIG.GravityCompensation, 0)

		vectorForce.Force = (swingDrive * hrp.AssemblyMass * 0.36) + antiGrav

		if vel.Magnitude > 5 then
			local lookTarget = hrp.Position + safeUnit(vel)
			alignOrient.CFrame = CFrame.lookAt(hrp.Position, lookTarget) * CFrame.Angles(math.rad(-25), 0, 0)
		end

	-- 2. WEB ZIP
	elseif isZipping and anchorPoint then
		local toAnchor = anchorPoint - hrp.Position
		if toAnchor.Magnitude < 8 then
			stopAllWebActions(true)
			return
		end
		hrp.AssemblyLinearVelocity = safeUnit(toAnchor) * CONFIG.ZipSpeed
		alignOrient.CFrame = CFrame.lookAt(hrp.Position, anchorPoint) * CFrame.Angles(math.rad(-35), 0, 0)

	-- 3. GANTUNG TERBALIK (UPSIDE-DOWN HANG)
	elseif isHanging and anchorPoint then
		local targetPos = anchorPoint - Vector3.new(0, ropeLength, 0)
		local pull = (targetPos - hrp.Position) * 18
		local antiGrav = Vector3.new(0, workspace.Gravity * hrp.AssemblyMass, 0)
		vectorForce.Force = (pull * hrp.AssemblyMass) + antiGrav
		hrp.AssemblyLinearVelocity = hrp.AssemblyLinearVelocity * 0.9

		local flatLook = safeUnit(Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z))
		alignOrient.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flatLook) * CFrame.Angles(math.rad(180), 0, 0)

	-- 4. MERAYAP DI DINDING (WALL CLIMB)
	else
		local wallCheck = workspace:Raycast(hrp.Position, hrp.CFrame.LookVector * 2.6, getRayParams())
		if wallCheck and wallCheck.Instance and wallCheck.Instance.CanCollide and math.abs(wallCheck.Normal.Y) < 0.35 then
			if humanoid.MoveDirection.Magnitude > 0.1 or UserInputService:IsKeyDown(Enum.KeyCode.W) then
				isWallClimbing = true
				humanoid.PlatformStand = true
				alignOrient.Enabled = true

				local wallNormal = wallCheck.Normal
				local upDir = Vector3.new(0, 1, 0)
				local rightDir = safeUnit(upDir:Cross(wallNormal), Vector3.new(1, 0, 0))

				local verticalInput = 0
				if UserInputService:IsKeyDown(Enum.KeyCode.W) or humanoid.MoveDirection:Dot(-wallNormal) > 0.2 then
					verticalInput = 1
				elseif UserInputService:IsKeyDown(Enum.KeyCode.S) or humanoid.MoveDirection:Dot(wallNormal) > 0.2 then
					verticalInput = -1
				end

				local sideInput = humanoid.MoveDirection:Dot(rightDir)
				hrp.AssemblyLinearVelocity = (upDir * verticalInput * CONFIG.WallClimbSpeed)
					+ (rightDir * sideInput * CONFIG.WallClimbSpeed)
					+ (-wallNormal * 8)

				alignOrient.CFrame = CFrame.lookAt(hrp.Position, hrp.Position - wallNormal) * CFrame.Angles(math.rad(75), 0, 0)
			elseif isWallClimbing then
				isWallClimbing = false
				humanoid.PlatformStand = false
				alignOrient.Enabled = false
			end
		elseif isWallClimbing then
			isWallClimbing = false
			humanoid.PlatformStand = false
			alignOrient.Enabled = false
		end
	end
end)

-- ==========================================
-- KONTROL KEYBOARD PC
-- ==========================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end

	if input.KeyCode == Enum.KeyCode.E then
		startSwing()
	elseif input.KeyCode == Enum.KeyCode.Q then
		startWebZip()
	elseif input.KeyCode == Enum.KeyCode.C then
		toggleUpsideDownHang()
	elseif input.KeyCode == Enum.KeyCode.Space then
		if isSwinging or isZipping or isHanging or isWallClimbing then
			isWallClimbing = false
			stopAllWebActions(true)
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.E and isSwinging then
		stopAllWebActions(true)
	end
end)

-- ==========================================
-- DETEKSI & SAMBUNGKAN TOMBOL SEBELUMNYA
-- (100% AMAN: TIDAK MENGHAPUS / MENGUBAH UI)
-- ==========================================
local function bindExistingButton(btn)
	if not btn or not btn:IsA("GuiButton") or hookedButtons[btn] then return end

	local label = (btn.Name .. " " .. (btn:IsA("TextButton") and btn.Text or "")):lower()

	if label:find("swing") or label:find("web") or label:find("ayun") or label:find("jaring") then
		hookedButtons[btn] = true
		btn.MouseButton1Down:Connect(startSwing)
		btn.MouseButton1Up:Connect(function()
			if isSwinging then stopAllWebActions(true) end
		end)
	elseif label:find("zip") or label:find("pull") or label:find("tarik") or label:find("dash") then
		hookedButtons[btn] = true
		btn.MouseButton1Click:Connect(startWebZip)
	elseif label:find("hang") or label:find("gantung") or label:find("upside") then
		hookedButtons[btn] = true
		btn.MouseButton1Click:Connect(toggleUpsideDownHang)
	end
end

local function scanExistingButtons(container)
	if not container then return end
	for _, obj in ipairs(container:GetDescendants()) do
		bindExistingButton(obj)
	end
	container.DescendantAdded:Connect(bindExistingButton)
end

-- Pindai tombol yang sudah ada di PlayerGui (tanpa menghapus apa pun)
task.spawn(function()
	local playerGui = player:WaitForChild("PlayerGui")
	scanExistingButtons(playerGui)
end)