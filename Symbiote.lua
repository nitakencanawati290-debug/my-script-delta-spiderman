--[[
  SYMBIOTE (SINGLE SCRIPT)  -  server + client jadi satu file

  CARA PAKAI:
    Taruh SATU "Script" (BUKAN LocalScript) di ServerScriptService. Selesai.
    - Di server  : jalanin bagian SERVER (bikin RemoteEvent, jaring, damage, dll).
    - Di client  : script ini otomatis nyalin dirinya ke StarterPlayerScripts
                   (RunContext = Client) jadi tiap pemain jalanin bagian CLIENT.
    Isi kode server & client sama persis kayak file aslinya, cuma digabung.
]]

local RunService = game:GetService("RunService")

if RunService:IsServer() then
	------------------------------------------------------------ BOOTSTRAP (server)
	-- salin script ini sebagai Script ber-RunContext Client ke tiap pemain
	do
		local Players = game:GetService("Players")
		local StarterPlayer = game:GetService("StarterPlayer")
		local TAG = "SymbioteClientCopy"

		local function makeCopy()
			local c = script:Clone()
			c.Name = TAG
			c.RunContext = Enum.RunContext.Client
			c.Enabled = true
			return c
		end

		local sps = StarterPlayer:WaitForChild("StarterPlayerScripts")
		if not sps:FindFirstChild(TAG) then makeCopy().Parent = sps end

		-- pemain yang udah masuk duluan sebelum script ini jalan
		for _, plr in ipairs(Players:GetPlayers()) do
			task.spawn(function()
				local ps = plr:FindFirstChild("PlayerScripts") or plr:WaitForChild("PlayerScripts", 10)
				if ps and not ps:FindFirstChild(TAG) then makeCopy().Parent = ps end
			end)
		end
	end

	------------------------------------------------------------ KODE SERVER
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

------------------------------------------------------------------ SETTING
local CFG = {
	GrabRange = 95,          -- jarak max narik (server dikasih toleransi lag)
	StrikeRange = 75,        -- jarak max jaring serang
	HoldDist = 7,            -- jarak korban dari lo pas ditahan
	HoldTime = 7,            -- detik max nahan korban

	ThrowSpeed = 140, ThrowLift = 40,     -- kekuatan lempar
	StrikeSpeed = 125, StrikeLift = 55,   -- kekuatan mental pas diserang

	DamageStrike = 12,       -- 0 = ga ada damage
	DamageThrow = 20,

	GrabCooldown = 0.8, StrikeCooldown = 0.5, ThrowCooldown = 0.35,

	HitPlayers = true,       -- boleh nyerang pemain
	HitNPCs = true,          -- boleh nyerang NPC / dummy
	TeamCheck = true,        -- ga bisa nyerang satu tim
}

local Remote = Instance.new("RemoteEvent")
Remote.Name = "SymbioteRemote"
Remote.Parent = ReplicatedStorage

local SLOTS = { swing = true, grab = true, strike = true }
local POSES = {
	None = true, Crawl = true, March = true, Charge = true, WallCharge = true,
	Leap = true, Swing = true, Hold = true, Throw = true, Strike = true, Caught = true,
}

local Holds = {}   -- [penyerang Player] = { victim = Model, vplr = Player?, vhum = Humanoid? (NPC), untilT }
local HeldBy = {}  -- [Model korban] = penyerang Player
local cd = {}      -- [Player] = { kunci = waktu }

------------------------------------------------------------------ HELPER
local function rootOf(m) return m and m:FindFirstChild("HumanoidRootPart") end
local function humOf(m) return m and m:FindFirstChildOfClass("Humanoid") end
local function isAlive(m)
	local h = humOf(m)
	return h ~= nil and h.Health > 0
end

local function cooled(plr, key, wait)
	local t = cd[plr]
	if not t then
		t = {}
		cd[plr] = t
	end
	local now = os.clock()
	if t[key] and now < t[key] then return false end
	t[key] = now + wait
	return true
end

-- kirim ke semua pemain KECUALI pengirim
local function relay(from, ...)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= from then Remote:FireClient(p, ...) end
	end
end

-- cek korban valid; return tabel info atau nil
local function victimInfo(plr, model, range)
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not model:IsDescendantOf(workspace) then return nil end
	local achar = plr.Character
	if not achar or model == achar or not isAlive(achar) or not isAlive(model) then return nil end
	local aroot, vroot = rootOf(achar), rootOf(model)
	if not aroot or not vroot then return nil end
	if (aroot.Position - vroot.Position).Magnitude > range then return nil end
	local vplr = Players:GetPlayerFromCharacter(model)
	if vplr then
		if not CFG.HitPlayers then return nil end
		if CFG.TeamCheck and plr.Team ~= nil and vplr.Team == plr.Team then return nil end
	elseif not CFG.HitNPCs then
		return nil
	end
	if model:FindFirstChildOfClass("ForceField") then return nil end
	return { plr = vplr, aroot = aroot, vroot = vroot, hum = humOf(model), model = model }
end

local function hurt(v, amount)
	if amount > 0 and v.hum and v.hum.Health > 0 then v.hum:TakeDamage(amount) end
end

-- lepas tahanan. notify = kabarin penyerang
local function endHold(attacker, notify)
	local h = Holds[attacker]
	if not h then return end
	Holds[attacker] = nil
	HeldBy[h.victim] = nil
	if h.vplr then
		if h.vplr.Parent then Remote:FireClient(h.vplr, "Freed") end
	elseif h.vhum and h.vhum.Parent then
		h.vhum.PlatformStand = false
		local r = rootOf(h.victim)
		if r then pcall(function() r:SetNetworkOwnershipAuto() end) end
		Remote:FireAllClients("Pose", h.victim, "None")
	end
	if notify and attacker.Parent then Remote:FireClient(attacker, "HoldEnd") end
end

-- lontarin korban (pemain: client-nya yang gerak, NPC: server)
local function launch(v, vel, tumble)
	if v.plr then
		Remote:FireClient(v.plr, "Thrown", vel, tumble)
	elseif v.hum and v.vroot then
		v.hum.PlatformStand = true
		pcall(function() v.vroot:SetNetworkOwner(nil) end)
		v.vroot.AssemblyLinearVelocity = vel
		v.vroot.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6))
		task.delay(tumble, function()
			if v.hum.Parent and not HeldBy[v.model] then
				v.hum.PlatformStand = false
				pcall(function() v.vroot:SetNetworkOwnershipAuto() end)
			end
		end)
	end
end

------------------------------------------------------------------ AKSI
local function onGrab(plr, model)
	if not cooled(plr, "grab", CFG.GrabCooldown) then
		Remote:FireClient(plr, "GrabFail")
		return
	end
	endHold(plr, false)
	local v = victimInfo(plr, model, CFG.GrabRange)
	if not v or HeldBy[model] then
		Remote:FireClient(plr, "GrabFail")
		return
	end
	Holds[plr] = {
		victim = model, vplr = v.plr,
		vhum = (not v.plr) and v.hum or nil,
		untilT = os.clock() + CFG.HoldTime,
	}
	HeldBy[model] = plr
	Remote:FireClient(plr, "GrabOK", model)
	if v.plr then
		Remote:FireClient(v.plr, "Pulled", v.aroot, CFG.HoldTime, CFG.HoldDist)
	else
		pcall(function() v.vroot:SetNetworkOwner(nil) end)
		v.hum.PlatformStand = true
		Remote:FireAllClients("Pose", model, "Caught")
	end
end

local function onThrow(plr, dirArg)
	local h = Holds[plr]
	if not h then return end
	if not cooled(plr, "throw", CFG.ThrowCooldown) then return end
	local aroot = rootOf(plr.Character)
	local model = h.victim
	if not aroot or not isAlive(model) then
		endHold(plr, true)
		return
	end
	local dir = aroot.CFrame.LookVector
	if typeof(dirArg) == "Vector3" and dirArg.Magnitude > 0.1 and dirArg.Magnitude < 1e4 then
		dir = dirArg.Unit
	end
	local v = { plr = h.vplr, vroot = rootOf(model), hum = humOf(model), model = model }
	endHold(plr, true) -- korban dibebasin dulu, baru dilontarin
	launch(v, dir * CFG.ThrowSpeed + Vector3.new(0, CFG.ThrowLift, 0), 1.0)
	hurt(v, CFG.DamageThrow)
end

local function onStrike(plr, model)
	if not cooled(plr, "strike", CFG.StrikeCooldown) then return end
	local v = victimInfo(plr, model, CFG.StrikeRange)
	if not v then return end
	local away = v.vroot.Position - v.aroot.Position
	local dirAway = Vector3.new(away.X, 0, away.Z)
	dirAway = (dirAway.Magnitude > 0.1) and dirAway.Unit or v.aroot.CFrame.LookVector
	if HeldBy[model] then endHold(HeldBy[model], true) end
	launch(v, dirAway * CFG.StrikeSpeed + Vector3.new(0, CFG.StrikeLift, 0), 0.8)
	hurt(v, CFG.DamageStrike)
end

------------------------------------------------------------------ PESAN DARI CLIENT
Remote.OnServerEvent:Connect(function(plr, kind, a, b, c, d)
	if kind == "Pose" then
		if typeof(a) == "string" and POSES[a] and plr.Character then
			relay(plr, "Pose", plr.Character, a)
		end
	elseif kind == "Web" then
		if typeof(a) ~= "string" or not SLOTS[a] or typeof(b) ~= "boolean" or not plr.Character then return end
		if b then
			local okTarget = typeof(c) == "Vector3" or (typeof(c) == "Instance" and c:IsA("BasePart"))
			if not okTarget then return end
		end
		local life = (typeof(d) == "number") and math.clamp(d, 0, 5) or nil
		relay(plr, "Web", plr.Character, a, b, c, life)
	elseif kind == "Grab" then
		onGrab(plr, a)
	elseif kind == "Throw" then
		onThrow(plr, a)
	elseif kind == "Strike" then
		onStrike(plr, a)
	elseif kind == "Release" then
		endHold(plr, false)
	end
end)

------------------------------------------------------------------ LOOP: NPC KORBAN & TIMEOUT
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for attacker, h in pairs(Holds) do
		local achar = attacker.Character
		local aroot = rootOf(achar)
		if not aroot or not isAlive(achar) or not h.victim.Parent or not isAlive(h.victim) or now > h.untilT then
			endHold(attacker, true)
		elseif h.vhum then -- NPC: server yang narik ke depan penyerang
			local vroot = rootOf(h.victim)
			if vroot then
				local target = (aroot.CFrame * CFrame.new(0, 1.2, -CFG.HoldDist)).Position
				local vel = (target - vroot.Position) * 9
				if vel.Magnitude > 140 then vel = vel.Unit * 140 end
				vroot.AssemblyLinearVelocity = vel
				vroot.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	endHold(plr, false)
	cd[plr] = nil
	local c = plr.Character
	if c and HeldBy[c] then endHold(HeldBy[c], true) end
end)

else
	------------------------------------------------------------ KODE CLIENT
--[[
  VENOM SYMBIOTE  -  LocalScript
  Taruh di: StarterPlayer > StarterPlayerScripts
  Pasangannya: Script "SymbioteServer" di ServerScriptService (bikin RemoteEvent otomatis)
  Hanya R15 (avatar default Roblox).

  KONTROL (PC)  -  di HP tombol muncul otomatis
    C ............ nempel / lepas tembok
    V ............ ganti gaya tembok: CRAWL (merangkak ala Venom) <-> MARCH (jalan tegap)
    WASD ......... gerak di tembok (W = naik)
    Q (tahan) .... tembak jaring + GELANTUNGAN, lepas = terlontar
    E ............ jaring tarik: orang ditarik ke depan lo
    F ............ LEMPAR orang yang lagi ditarik (ke arah kamera)
    R ............ jaring SERANG: nyambar + mental-in target
    Space (tahan)  ANCANG-ANCANG (jongkok), lepas = lompat tinggi & jauh
                   (lepas pas di tembok = loncat dari tembok)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Remote = ReplicatedStorage:WaitForChild("SymbioteRemote")

------------------------------------------------------------------ CONFIG
local Config = {
	Keys = {
		Swing = Enum.KeyCode.Q, Grab = Enum.KeyCode.E, Throw = Enum.KeyCode.F,
		Strike = Enum.KeyCode.R, Wall = Enum.KeyCode.C, Mode = Enum.KeyCode.V,
	},
	WebColor = Color3.fromRGB(10, 10, 12), -- hitam ala Venom
	WebRange = 170,
	StrikeRange = 60,
	GrabRange = 85, GrabCooldown = 1.0, StrikeCooldown = 0.65,
	ShootTime = 0.10,        -- lama jaring "meluncur"

	-- tembok
	WallReach = 5,
	CrawlSpeed = 34, CrawlOffset = 1.55, CrawlCycle = 11,
	MarchSpeed = 15, MarchCycle = 12, MarchLift = 82, -- derajat angkat kaki pas march
	WallTurnRate = 11,

	-- lompat ancang-ancang
	ChargeTime = 0.9, ChargeWalkSpeed = 3,
	LeapV = { 52, 128 }, -- kecepatan naik (min, max)
	LeapH = { 36, 118 }, -- kecepatan maju (min, max)

	-- gelantungan
	SwingPull = 30, SwingHop = 34, SwingPump = 38, ReelSpeed = 30, MinRope = 14,
	ReleaseBoost = 1.12, ReleaseLift = 22, MaxSpeed = 210,

	FovKick = 12,
	ShowHelp = true,
}

------------------------------------------------------------------ UTIL
local rad, clamp = math.rad, math.clamp
local ID = CFrame.new()
local UP = Vector3.new(0, 1, 0)

local function lerp(a, b, t) return a + (b - a) * t end
local function A(x, y, z) return CFrame.Angles(rad(x or 0), rad(y or 0), rad(z or 0)) end
local function flat(v, fb)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then return fb or Vector3.new(0, 0, -1) end
	return f.Unit
end
local function anchorPos(a)
	if typeof(a) == "Vector3" then return a end
	if typeof(a) == "Instance" and a:IsA("BasePart") then return a.Position end
	return nil
end
local function fromTo(a, b) -- rotasi dari vektor a ke b
	local d = a:Dot(b)
	if d > 0.9999 then return ID end
	if d < -0.9999 then return CFrame.Angles(math.pi, 0, 0) end
	return CFrame.fromAxisAngle(a:Cross(b).Unit, math.acos(d))
end

------------------------------------------------------------------ STATE
local char, hum, hrp, rig
local S = {}                                   -- state kontrol (reset tiap respawn)
local localData = { state = "None", t0 = 0 }   -- pose yang lagi dimainkan (lokal)
local remoteData = {}                          -- [Player] = pose pemain lain
local rigs = setmetatable({}, { __mode = "k" })
local ui = {}
local releaseSwing, detachWall, setTimed, fovKick -- forward declare

local function alive()
	return char and hum and hrp and hum.Parent and hum.Health > 0
end

local controls
task.spawn(function()
	local ok, pm = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
	end)
	if ok and pm then controls = pm:GetControls() end
end)
local function getMove()
	if controls then return controls:GetMoveVector() end
	return Vector3.new(0, 0, 0)
end

------------------------------------------------------------------ RAYCAST
local fxFolder = Instance.new("Folder")
fxFolder.Name = "SymbioteFX"
fxFolder.Parent = workspace

local rayParams = RaycastParams.new() -- buat tembok/titik jaring (abaikan karakter)
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
rayParams.RespectCanCollide = true

local targetParams = RaycastParams.new() -- buat nyari orang
targetParams.FilterType = Enum.RaycastFilterType.Exclude
targetParams.IgnoreWater = true

local function worldCast(origin, dir)
	for _ = 1, 4 do
		local r = workspace:Raycast(origin, dir, rayParams)
		if not r then return nil end
		local m = r.Instance:FindFirstAncestorOfClass("Model")
		if m and m:FindFirstChildOfClass("Humanoid") then
			local f = rayParams.FilterDescendantsInstances
			f[#f + 1] = m
			rayParams.FilterDescendantsInstances = f
		else
			return r
		end
	end
	return nil
end

local function aimRay()
	local vp = camera.ViewportSize
	local pt
	if UserInputService.TouchEnabled then
		pt = Vector2.new(vp.X / 2, vp.Y / 2)
	else
		pt = UserInputService:GetMouseLocation()
	end
	local ray = camera:ViewportPointToRay(pt.X, pt.Y)
	return ray.Origin, ray.Direction
end

-- cari orang di arah bidikan. return model, posisi (atau nil, titik bidik)
local function findTarget(range)
	local o, d = aimRay()
	local ok, r = pcall(function() return workspace:Spherecast(o, 2.5, d * 400, targetParams) end)
	if not ok or not r then r = workspace:Raycast(o, d * 400, targetParams) end
	if not r then return nil, o + d * range end
	local m = r.Instance:FindFirstAncestorOfClass("Model")
	local h = m and m:FindFirstChildOfClass("Humanoid")
	local root = m and m:FindFirstChild("HumanoidRootPart")
	if h and root and h.Health > 0 and m ~= char and (root.Position - hrp.Position).Magnitude <= range then
		return m, root.Position
	end
	return nil, r.Position
end

------------------------------------------------------------------ FX: JARING
local FX = { slots = setmetatable({}, { __mode = "k" }), list = {} }

local function killStrand(s)
	s.dead = true
	if s.tip then s.tip:Destroy() end
	if s.a0 then s.a0:Destroy() end
end

function FX.get(model, slot)
	local t = FX.slots[model]
	local s = t and t[slot]
	if s and not s.dead then return s end
	return nil
end

FX.widths = { swing = 0.26, grab = 0.36, strike = 0.62 } -- tebel jaring per slot

-- pasang/lepas jaring. target = Vector3 atau BasePart. life = detik (opsional)
function FX.set(model, slot, active, target, life)
	if not model then return nil end
	local t = FX.slots[model]
	if not t then t = {}; FX.slots[model] = t end
	if t[slot] then killStrand(t[slot]); t[slot] = nil end
	if not active or target == nil then return nil end
	local hand = model:FindFirstChild("RightHand") or model:FindFirstChild("HumanoidRootPart")
	if not hand then return nil end

	local tip = Instance.new("Part")
	tip.Name = "WebTip"
	tip.Anchored = true; tip.CanCollide = false; tip.CanQuery = false; tip.CanTouch = false
	tip.Transparency = 1
	tip.Size = Vector3.new(0.2, 0.2, 0.2)
	tip.CFrame = hand.CFrame
	tip.Parent = fxFolder
	local a0 = Instance.new("Attachment"); a0.Name = "WebA0"; a0.Parent = hand
	local a1 = Instance.new("Attachment"); a1.Name = "WebA1"; a1.Parent = tip
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0; beam.Attachment1 = a1
	beam.Color = ColorSequence.new(Config.WebColor)
	local w = FX.widths[slot] or 0.28
	beam.Width0 = w; beam.Width1 = w * 0.6
	beam.LightEmission = 0.05
	beam.FaceCamera = true
	beam.Parent = tip

	local s = { model = model, hand = hand, tip = tip, a0 = a0, a1 = a1, target = target, t = 0, life = life }
	t[slot] = s
	FX.list[#FX.list + 1] = s
	return s
end

local function strandEnd(s)
	local t = s.target
	if typeof(t) == "Vector3" then return t end
	if typeof(t) == "Instance" and t.Parent then
		s.lastEnd = t.Position
		return s.lastEnd
	end
	return s.lastEnd
end

function FX.update(dt)
	for i = #FX.list, 1, -1 do
		local s = FX.list[i]
		local e = (not s.dead) and s.hand.Parent and s.tip.Parent and strandEnd(s)
		if not e or (s.life and s.t >= s.life) then
			killStrand(s)
			local slots = FX.slots[s.model]
			if slots then
				for k, v in pairs(slots) do
					if v == s then slots[k] = nil end
				end
			end
			table.remove(FX.list, i)
		else
			s.t = s.t + dt
			local p = clamp(s.t / Config.ShootTime, 0, 1)
			s.tip.Position = s.hand.Position:Lerp(e, p)
		end
	end
end

------------------------------------------------------------------ RIG & POSE
-- Animasi dibikin langsung lewat Motor6D.Transform (ga butuh asset animasi).
-- Pemain lain juga ngeliat: nama pose dikirim lewat server, terus tiap client
-- nge-pose karakter itu sendiri.
local JN = {
	"RootJoint", "Waist", "Neck",
	"RightShoulder", "RightElbow", "RightWrist",
	"LeftShoulder", "LeftElbow", "LeftWrist",
	"RightHip", "RightKnee", "RightAnkle",
	"LeftHip", "LeftKnee", "LeftAnkle",
}

local function buildRig(model)
	local m = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") then m[d.Name] = d end
	end
	if not (m.RootJoint and m.Waist and m.RightShoulder and m.LeftShoulder and m.RightHip and m.LeftHip) then
		return nil -- bukan R15 / belum kelar loading
	end
	local r = {
		model = model, m = m, cur = {}, goal = {},
		phase = 0, spd = 0, on = false, isLocal = (model == char),
	}
	for _, n in ipairs(JN) do r.cur[n] = ID; r.goal[n] = ID end
	return r
end

local function getRig(model)
	local r = rigs[model]
	if not r then
		r = buildRig(model)
		if r then rigs[model] = r end
	end
	return r
end

local function scriptOn(scr, on)
	local ok = pcall(function() scr.Enabled = on end)
	if not ok then pcall(function() scr.Disabled = not on end) end
end

local function stopTracks(model)
	local h = model:FindFirstChildOfClass("Humanoid")
	local an = h and h:FindFirstChildOfClass("Animator")
	if not an then return end
	for _, tr in ipairs(an:GetPlayingAnimationTracks()) do tr:Stop(0) end
end

local function engage(r)
	r.on = true
	r.exitT = nil
	for _, n in ipairs(JN) do
		local mt = r.m[n]
		r.cur[n] = mt and mt.Transform or ID
	end
	if r.isLocal then
		local ani = r.model:FindFirstChild("Animate")
		if ani then
			r.ani = ani
			scriptOn(ani, false) -- matiin animasi bawaan selama pose aktif
		end
		stopTracks(r.model)
	end
end

local function disengage(r)
	r.on = false
	r.exitT = nil
	for _, n in ipairs(JN) do
		local mt = r.m[n]
		if mt then mt.Transform = ID end
		r.cur[n] = ID
		r.goal[n] = ID
	end
	if r.ani then
		scriptOn(r.ani, true) -- nyalain lagi, script Animate restart sendiri
		r.ani = nil
	end
end

local function stepRig(r, dt, rate)
	local k = 1 - math.exp(-(rate or 14) * dt)
	for _, n in ipairs(JN) do
		local mt = r.m[n]
		if mt then
			local c = r.cur[n]:Lerp(r.goal[n], k)
			r.cur[n] = c
			mt.Transform = c
		end
	end
end

-- ukur kecepatan asli karakter (buat nentuin kecepatan gerak kaki/tangan)
local function measure(r, dt)
	local root = r.model:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local p = root.Position
	if r.lastPos and dt > 0 then
		local s = (p - r.lastPos).Magnitude / dt
		r.spd = lerp(r.spd, clamp(s, 0, 250), clamp(dt * 12, 0, 1))
	end
	r.lastPos = p
end

------------------------------------------------------------------ POSE LIST
-- Semua angka dalam DERAJAT. Sumbu sendi R15:
--   bahu/pinggul  X+ = ayun ke DEPAN, Z+ = buka ke KANAN (kebalikan buat sisi kiri)
--   siku          X+ = tekuk | lutut X- = tekuk | badan X+ = condong ke BELAKANG
-- Kalau ada pose yang kerasa aneh, ubah angka di sini aja.
local POSES = {}

-- arahin lengan ke vektor lokal d (relatif badan). return rotasi bahu.
local function armTo(d)
	if d.Magnitude < 1e-3 then return ID end
	d = d.Unit
	return CFrame.Angles(math.atan2(-d.Z, -d.Y), 0, math.asin(clamp(d.X, -1, 1)))
end

-- arah (lokal badan) ke ujung jaring di slot tertentu, atau def kalau ga ada
local function webDir(r, slot, def)
	local root = r.model:FindFirstChild("HumanoidRootPart")
	local web = FX.get(r.model, slot)
	if root and web then
		local e = anchorPos(web.target)
		if e then
			local v = root.CFrame:VectorToObjectSpace(e - root.Position)
			if v.Magnitude > 0.5 then return v end
		end
	end
	return def
end

-- Merangkak ala Venom: perut ke tembok, tangan & kaki melebar, gerak diagonal
POSES.Crawl = function(r, t, _, dt)
	local g = r.goal
	local amp = clamp(r.spd / 6, 0, 1)
	r.phase = r.phase + dt * Config.CrawlCycle * clamp(r.spd / Config.CrawlSpeed, 0, 1.3)
	local k = math.sin(r.phase) * amp
	local br = math.sin(t * 2.4) * (1 - amp) -- napas pas diem
	g.RootJoint = CFrame.new(0, 0, -0.1 * math.abs(k)) * A(0, 0, 7 * k)
	g.Waist = A(14 + br * 2, -10 * k, 0)
	g.Neck = A(40 - 8 * amp, 8 * k, 0)
	g.RightShoulder = A(104 + 30 * k, 0, 26)
	g.LeftShoulder = A(104 - 30 * k, 0, -26)
	g.RightElbow = A(58 - 22 * k, 0, 0)
	g.LeftElbow = A(58 + 22 * k, 0, 0)
	g.RightHip = A(64 - 26 * k, 0, 34)
	g.LeftHip = A(64 + 26 * k, 0, -34)
	g.RightKnee = A(-(70 - 28 * k), 0, 0)
	g.LeftKnee = A(-(70 + 28 * k), 0, 0)
	g.RightAnkle = A(25, 0, 0)
	g.LeftAnkle = A(25, 0, 0)
	return 22
end

-- Jalan tegap di tembok ala "serious march": kaki lurus diangkat tinggi,
-- lengan lurus ngayun kaku, badan tegak, kepala lurus.
POSES.March = function(r, t, _, dt)
	local g = r.goal
	local mv = clamp(r.spd / 4, 0, 1)
	r.phase = r.phase + dt * Config.MarchCycle * clamp(r.spd / Config.MarchSpeed, 0, 1.3)
	local s = math.sin(r.phase)
	local pR = math.max(s, 0) ^ 0.6   -- ^0.6 = kaki "nahan" di atas sebentar
	local pL = math.max(-s, 0) ^ 0.6
	local lift = Config.MarchLift * mv
	g.RootJoint = CFrame.new(0, 0.1 * math.abs(math.cos(r.phase)) * mv, 0) * A(-2 * mv, 7 * s * mv, 0)
	g.Waist = A(0, -7 * s * mv, 0)
	g.Neck = A(0, 3 * s * mv, 0)
	g.RightHip = A(lift * pR - 9 * pL * mv, 0, 2)
	g.LeftHip = A(lift * pL - 9 * pR * mv, 0, -2)
	g.RightKnee = A(-12 * pL * mv, 0, 0)
	g.LeftKnee = A(-12 * pR * mv, 0, 0)
	g.RightAnkle = A(-0.5 * lift * pR, 0, 0)
	g.LeftAnkle = A(-0.5 * lift * pL, 0, 0)
	g.RightShoulder = A(-64 * s * mv, 0, 5)
	g.LeftShoulder = A(64 * s * mv, 0, -5)
	g.RightElbow = A(16, 0, 0)
	g.LeftElbow = A(16, 0, 0)
	return 24
end

-- Ancang-ancang di tanah: jongkok dalam, badan condong, tangan ditarik ke belakang
POSES.Charge = function(r, t)
	local g = r.goal
	local c = clamp(t / Config.ChargeTime, 0, 1)
	local e = c * c * (3 - 2 * c)
	local sh = math.sin(t * 55) * 0.03 * c * c -- gemeteran nahan tenaga
	g.RootJoint = CFrame.new(sh, -0.9 * e, 0.2 * e) * A(-26 * e, 0, 0)
	g.Waist = A(-12 * e, 0, 0)
	g.Neck = A(36 * e, 0, 0)
	g.RightShoulder = A(-58 * e, 0, 14 * e)
	g.LeftShoulder = A(-58 * e, 0, -14 * e)
	g.RightElbow = A(26 * e, 0, 0)
	g.LeftElbow = A(26 * e, 0, 0)
	g.RightHip = A(98 * e, 0, 8 * e)
	g.LeftHip = A(98 * e, 0, -8 * e)
	g.RightKnee = A(-94 * e, 0, 0)
	g.LeftKnee = A(-94 * e, 0, 0)
	g.RightAnkle = A(22 * e, 0, 0)
	g.LeftAnkle = A(22 * e, 0, 0)
	return 18
end

-- Ancang-ancang di tembok (gaya crawl): badan nempel + kaki/tangan ngelipet kayak katak
POSES.WallCharge = function(r, t)
	local g = r.goal
	local c = clamp(t / Config.ChargeTime, 0, 1)
	local e = c * c * (3 - 2 * c)
	local sh = math.sin(t * 55) * 0.04 * c * c
	g.RootJoint = CFrame.new(sh, 0, -0.55 * e)
	g.Waist = A(10 + 12 * e, 0, 0)
	g.Neck = A(38, 0, 0)
	g.RightShoulder = A(88, 0, 30)
	g.LeftShoulder = A(88, 0, -30)
	g.RightElbow = A(40 + 55 * e, 0, 0)
	g.LeftElbow = A(40 + 55 * e, 0, 0)
	g.RightHip = A(70 + 40 * e, 0, 30 + 12 * e)
	g.LeftHip = A(70 + 40 * e, 0, -30 - 12 * e)
	g.RightKnee = A(-(60 + 62 * e), 0, 0)
	g.LeftKnee = A(-(60 + 62 * e), 0, 0)
	g.RightAnkle = A(25, 0, 0)
	g.LeftAnkle = A(25, 0, 0)
	return 18
end

-- Lagi melayang habis loncat: badan lurus condong depan, tangan ke depan
POSES.Leap = function(r)
	local g = r.goal
	g.RootJoint = A(-34, 0, 0)
	g.Waist = A(-6, 0, 0)
	g.Neck = A(34, 0, 0)
	g.RightShoulder = A(152, 0, 14)
	g.LeftShoulder = A(152, 0, -14)
	g.RightElbow = A(8, 0, 0)
	g.LeftElbow = A(8, 0, 0)
	g.RightHip = A(16, 0, 6)
	g.LeftHip = A(10, 0, -6)
	g.RightKnee = A(-38, 0, 0)
	g.LeftKnee = A(-52, 0, 0)
	g.RightAnkle = A(30, 0, 0)
	g.LeftAnkle = A(30, 0, 0)
	return 16
end

-- Gelantungan: tangan kanan nunjuk ke titik jaring, kaki ngegantung nekuk
POSES.Swing = function(r, t)
	local g = r.goal
	local aim = webDir(r, "swing", Vector3.new(0.15, 1, -0.25))
	local sw = math.sin(t * 2.6)
	g.RootJoint = A(-8, 0, 0)
	g.Waist = A(-8, 0, 0)
	g.Neck = A(16, 0, 0)
	g.RightShoulder = armTo(aim)
	g.RightElbow = A(3, 0, 0)
	g.LeftShoulder = A(-34 + 8 * sw, 0, -20)
	g.LeftElbow = A(26, 0, 0)
	g.RightHip = A(34 + 8 * sw, 0, 4)
	g.LeftHip = A(-10 - 6 * sw, 0, -6)
	g.RightKnee = A(-62, 0, 0)
	g.LeftKnee = A(-30, 0, 0)
	g.RightAnkle = A(20, 0, 0)
	return 14
end

-- Lagi narik/nahan orang: badan nyender ke belakang, tangan kanan nahan tali
POSES.Hold = function(r, t)
	local g = r.goal
	local aim = webDir(r, "grab", Vector3.new(0.1, 0.25, -1))
	local sh = math.sin(t * 15) * 1.6
	g.RootJoint = A(9 + sh, 0, 0)
	g.Waist = A(7, 0, 0)
	g.RightShoulder = armTo(aim)
	g.RightElbow = A(8, 0, 0)
	g.LeftShoulder = A(-26, 0, -26)
	g.LeftElbow = A(36, 0, 0)
	g.RightHip = A(-18, 0, 10)
	g.LeftHip = A(24, 0, -10)
	g.RightKnee = A(-28, 0, 0)
	g.LeftKnee = A(-36, 0, 0)
	return 16
end

-- Lempar: tarik ke belakang (badan muter kanan) terus lecut ke depan
POSES.Throw = function(r, t)
	local g = r.goal
	if t < 0.14 then
		g.Waist = A(0, -34, 0)
		g.RightShoulder = A(-72, 0, 20)
		g.RightElbow = A(44, 0, 0)
		g.LeftShoulder = A(40, 0, -30)
		g.RightHip = A(-12, 0, 6)
		g.LeftHip = A(26, 0, -6)
		g.LeftKnee = A(-40, 0, 0)
	else
		g.RootJoint = A(-10, 0, 0)
		g.Waist = A(-8, 38, 0)
		g.RightShoulder = A(124, 0, 8)
		g.RightElbow = A(0, 0, 0)
		g.LeftShoulder = A(-44, 0, -30)
		g.RightHip = A(48, 0, 6)
		g.RightKnee = A(-44, 0, 0)
		g.LeftHip = A(-22, 0, -6)
	end
	return 30
end

-- Serang (jaring cambuk): tangan ditarik ke samping terus nyabet ke depan
POSES.Strike = function(r, t)
	local g = r.goal
	if t < 0.12 then
		g.Waist = A(0, -30, 0)
		g.RightShoulder = A(30, 0, 96)
		g.RightElbow = A(60, 0, 0)
		g.LeftShoulder = A(30, 0, -30)
		g.RightHip = A(-14, 0, 6)
		g.LeftHip = A(22, 0, -6)
		g.RightKnee = A(-30, 0, 0)
	else
		g.RootJoint = A(-10, 0, 0)
		g.Waist = A(-8, 36, 0)
		g.RightShoulder = A(96, 0, 6)
		g.LeftShoulder = A(-40, 0, -34)
		g.LeftElbow = A(30, 0, 0)
		g.RightHip = A(52, 0, 6)
		g.RightKnee = A(-40, 0, 0)
		g.LeftHip = A(-24, 0, -6)
		g.LeftKnee = A(-16, 0, 0)
	end
	return 30
end

-- Korban yang kena jaring: tangan kaki melebar kayak X, berontak
POSES.Caught = function(r, t)
	local g = r.goal
	local w, w2 = math.sin(t * 17), math.sin(t * 13 + 1)
	g.RootJoint = A(-6 + 3 * w, 0, 4 * w2)
	g.Neck = A(-12 + 6 * w, 6 * w2, 0)
	g.RightShoulder = A(150 + 6 * w, 0, 62)
	g.LeftShoulder = A(150 - 6 * w, 0, -62)
	g.RightElbow = A(18 + 10 * w2, 0, 0)
	g.LeftElbow = A(18 - 10 * w2, 0, 0)
	g.RightHip = A(-6, 0, 22 + 4 * w)
	g.LeftHip = A(-6, 0, -22 - 4 * w)
	g.RightKnee = A(-26 + 8 * w2, 0, 0)
	g.LeftKnee = A(-26 - 8 * w2, 0, 0)
	return 18
end

------------------------------------------------------------------ UPDATE RIG
local function updateRig(r, data, dt)
	local st = data and data.state or "None"
	local fn = POSES[st]
	if not fn then -- None: pelan2 balik normal terus serahin ke animasi bawaan
		if r.on then
			r.exitT = r.exitT or os.clock()
			for _, n in ipairs(JN) do r.goal[n] = ID end
			stepRig(r, dt, 16)
			if os.clock() - r.exitT > 0.25 then disengage(r) end
		end
		return
	end
	if not r.on then engage(r) end
	r.exitT = nil
	if r.isLocal then stopTracks(r.model) end
	for _, n in ipairs(JN) do r.goal[n] = ID end
	local rate = fn(r, os.clock() - data.t0, data, dt)
	stepRig(r, dt, rate)
end

local gcT = 0
local function updatePoses(dt)
	gcT = gcT + dt
	if gcT > 10 then
		gcT = 0
		for m in pairs(rigs) do
			if not m.Parent then rigs[m] = nil end
		end
	end
	if alive() then
		if not rig then rig = getRig(char) end
		if rig then
			measure(rig, dt)
			updateRig(rig, localData, dt)
		end
	end
	for model, data in pairs(remoteData) do
		if not model.Parent then
			remoteData[model] = nil
		else
			local r = getRig(model)
			if r then
				measure(r, dt)
				updateRig(r, data, dt)
				if data.state == "None" and not r.on then remoteData[model] = nil end
			elseif data.state == "None" then
				remoteData[model] = nil
			end
		end
	end
end

local function setLocalPose(state)
	if localData.state == state then return end
	localData = { state = state, t0 = os.clock() }
	Remote:FireServer("Pose", state)
end

------------------------------------------------------------------ TEMBOK
local toast -- diisi di bagian UI

local function isFloor(n) return n.Y > 0.85 end

-- proyeksi vektor v ke bidang bernormal n (hasil unit). fb = cadangan kalau v tegak lurus bidang.
local function onPlane(v, n, fb)
	local p = v - n * v:Dot(n)
	if p.Magnitude < 0.05 then
		if fb then return onPlane(fb, n) end
		return nil
	end
	return p.Unit
end

-- jarak pusat badan (HumanoidRootPart) ke permukaan tembok
local function wallOffset()
	if S.style == "march" then return hum.HipHeight + hrp.Size.Y * 0.5 end
	return Config.CrawlOffset
end

-- cari tembok terdekat di sekitar (lantai ga dihitung, langit2 boleh)
local function findWall(reach)
	if not alive() then return nil end
	local o = hrp.Position
	local cf = hrp.CFrame
	local look = camera.CFrame.LookVector
	local dirs = {
		look, flat(look, cf.LookVector), cf.LookVector,
		cf.RightVector, -cf.RightVector, -cf.LookVector,
		(look + UP * 0.6).Unit, UP,
	}
	local best
	for _, d in ipairs(dirs) do
		local r = worldCast(o, d * reach)
		if r and not isFloor(r.Normal) and (not best or r.Distance < best.Distance) then
			best = r
		end
	end
	return best
end

-- orientasi badan di tembok
--   crawl: perut ke tembok, kepala ngarah ke arah gerak
--   march: berdiri tegak di tembok (kaki nempel), hadap arah gerak
local function wallCFrame(W)
	local n, h = W.n, W.head
	if S.style == "march" then
		return CFrame.fromMatrix(W.pos, h:Cross(n), n, -h)
	end
	return CFrame.fromMatrix(W.pos, h:Cross(n), h, n)
end

-- geser sepanjang permukaan. return normal baru, posisi baru (atau nil kalau buntu)
local function wallStep(W, dir, step)
	local n, d, pos = W.n, wallOffset(), W.pos

	-- 1) sudut dalam / penghalang di depan -> pindah ke permukaan itu
	local ahead = worldCast(pos, dir * (step + d + 0.6))
	if ahead and ahead.Normal:Dot(n) < 0.7 then
		return ahead.Normal, ahead.Position + ahead.Normal * d
	end

	-- 2) permukaan masih lanjut
	local np = pos + dir * step
	local hit = worldCast(np + n * 1.2, -n * (d + 3.2))
	if hit then
		return hit.Normal, hit.Position + hit.Normal * d
	end

	-- 3) ujung tembok -> muter ke sisi sebelahnya
	local wrap = worldCast(np - n * (d + 1.4), -dir * (step + 3.2))
	if wrap then
		return wrap.Normal, wrap.Position + wrap.Normal * d
	end
	return nil
end

-- pas diem: tetep nempel ke permukaan (ngikutin tembok yang gerak)
local function wallHold(W)
	local n, d = W.n, wallOffset()
	local hit = worldCast(W.pos + n * 1.2, -n * (d + 3.2))
	if hit then return hit.Normal, hit.Position + hit.Normal * d end
	return nil
end

local function attachWall(hit)
	if not alive() or S.wall or S.caught or S.tumble then return end
	if S.swing then releaseSwing(true) end
	if S.charging then
		S.charging = false
		hum.WalkSpeed = S.baseWalk
	end
	local n = hit.Normal
	local head = onPlane(camera.CFrame.UpVector, n, hrp.CFrame.LookVector)
		or onPlane(UP, n, Vector3.xAxis)
		or onPlane(Vector3.zAxis, n)
	S.wall = {
		n = n,
		pos = hit.Position + n * wallOffset(),
		from = hrp.Position, t = 0,
		head = head, cf = hrp.CFrame, lost = 0,
	}
	hum.PlatformStand = true
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
end

-- lepas dari tembok. vel = kecepatan lepas (default: kedorong dikit menjauh)
function detachWall(vel)
	local W = S.wall
	if not W then return end
	S.wall = nil
	if S.charging then
		S.charging = false
		if hum then hum.WalkSpeed = S.baseWalk end
	end
	if not alive() then return end
	vel = vel or (W.n * 9)
	local heading = flat(vel, flat(W.n, flat(camera.CFrame.LookVector)))
	hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + heading) -- berdiri tegak lagi
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.AssemblyLinearVelocity = vel
	hum.PlatformStand = false
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
end

local function updateWall(dt)
	local W = S.wall
	local mvv = getMove()
	local vmax = (S.style == "march") and Config.MarchSpeed or Config.CrawlSpeed

	-- "atas layar" & "kanan layar" diproyeksiin ke bidang tembok
	local n = W.n
	local fwdW = onPlane(camera.CFrame.UpVector, n, camera.CFrame.LookVector) or W.head
	local rightW = onPlane(camera.CFrame.RightVector, n) or fwdW:Cross(n)
	local wish = fwdW * (-mvv.Z) + rightW * mvv.X
	local mag = clamp(wish.Magnitude, 0, 1)
	if S.charging then mag = mag * 0.12 end -- lagi ancang2: hampir ga gerak
	local dir = (mag > 0.08) and wish.Unit or nil

	local nn, np
	if dir then
		nn, np = wallStep(W, dir, vmax * mag * dt)
	else
		nn, np = wallHold(W)
	end

	if nn then
		if nn:Dot(W.n) < 0.9 then -- pindah bidang (sudut): halusin geseran
			W.from = hrp.Position
			W.t = 0
		end
		W.n, W.pos, W.lost = nn, np, 0
		if dir and isFloor(nn) then -- sampe lantai: turun & berdiri
			detachWall(Vector3.zero)
			return
		end
	else
		W.lost = W.lost + dt
		if W.lost > 0.4 then -- permukaan ilang
			detachWall(W.n * 6)
			return
		end
	end

	W.head = onPlane(dir or W.head, W.n, fwdW) or W.head
	W.cf = W.cf:Lerp(wallCFrame(W), clamp(dt * Config.WallTurnRate, 0, 1))

	local p = W.pos
	if W.t < 0.14 then
		W.t = W.t + dt
		p = W.from:Lerp(W.pos, clamp(W.t / 0.14, 0, 1))
	end
	hrp.CFrame = CFrame.new(p) * (W.cf - W.cf.Position)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
end

local function toggleWall()
	if not alive() or S.caught or S.tumble then return end
	if S.wall then
		detachWall(S.wall.n * 9)
		return
	end
	local air = hum.FloorMaterial == Enum.Material.Air
	local hit = findWall(Config.WallReach + (air and 3 or 0))
	if hit then
		attachWall(hit)
	elseif toast then
		toast("Nggak ada tembok di deket lo")
	end
end

local function toggleStyle()
	S.style = (S.style == "crawl") and "march" or "crawl"
	if S.wall then -- jarak ke tembok beda tiap gaya, halusin transisinya
		S.wall.from = hrp.Position
		S.wall.t = 0
	end
	if ui.refresh then ui.refresh() end
	if toast then toast(S.style == "crawl" and "Gaya: CRAWL (merangkak)" or "Gaya: MARCH (jalan tegap)") end
end

------------------------------------------------------------------ HELPER AKSI
-- arah gerak yang diinginkan (input + kamera), datar
local function aimFlat()
	local mv = getMove()
	local cl = flat(camera.CFrame.LookVector)
	local cr = flat(camera.CFrame.RightVector, Vector3.xAxis)
	local w = cl * (-mv.Z) + cr * mv.X
	if w.Magnitude > 0.1 then return w.Unit end
	return cl
end

local function clipPoint(p, range)
	local v = p - hrp.Position
	if v.Magnitude > range then return hrp.Position + v.Unit * range end
	return p
end

function fovKick(amount)
	S.fovTarget = math.max(S.fovTarget, amount)
end

-- pose sementara (lempar, serang, dll) selama dur detik
function setTimed(state, dur)
	S.timed = { state = state, untilT = os.clock() + dur }
end

------------------------------------------------------------------ LONCAT (ANCANG-ANCANG)
-- tahan Space = jongkok nabung tenaga, lepas = loncat tinggi & jauh
-- tap cepet = lompat biasa. Di tembok: tahan = nekuk nempel, lepas = loncat ngejauh dari tembok.
local function doLeap(c)
	local V = lerp(Config.LeapV[1], Config.LeapV[2], c)
	local H = lerp(Config.LeapH[1], Config.LeapH[2], c)
	local dirH = aimFlat()
	local vel
	local W = S.wall
	if W then
		local n = W.n
		if n.Y < -0.6 then -- langit-langit: lepas & jatuh ke depan
			vel = dirH * H * 0.6 + n * V * 0.4
		else
			local out = flat(n, dirH) -- arah "keluar" dari tembok
			local d = dirH:Dot(out)
			if d < 0.25 then -- jangan loncat ke dalem tembok
				local along = dirH - out * d
				dirH = (along + out).Unit
			end
			vel = dirH * H + UP * V + n * 6
		end
		detachWall(vel)
	else
		vel = dirH * H + UP * V
		hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + dirH)
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.AssemblyLinearVelocity = vel
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	S.leapUntil = os.clock() + 0.7
	-- 0.16 detik pertama kecepatan datar dijaga biar ga diredam kontrol udara Humanoid
	S.carry = { v = Vector3.new(vel.X, 0, vel.Z), untilT = os.clock() + 0.16 }
	fovKick(Config.FovKick)
end

local function startCharge()
	if not alive() or S.caught or S.tumble or S.charging then return end
	if S.swing then
		releaseSwing(false) -- Space pas gelantungan = lepas + dorongan
		return
	end
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	if not (S.wall or grounded) then return end
	S.charging = true
	S.chargeT0 = os.clock()
	S.baseWalk = hum.WalkSpeed
	if not S.wall then hum.WalkSpeed = Config.ChargeWalkSpeed end
end

local function releaseCharge()
	if not S.charging then return end
	S.charging = false
	if not alive() then return end
	hum.WalkSpeed = S.baseWalk
	if not S.wall and hum.FloorMaterial == Enum.Material.Air then return end -- udah keluar dari tanah
	local held = os.clock() - S.chargeT0
	if held < 0.12 then
		if S.wall then
			doLeap(0)
		else
			hum:ChangeState(Enum.HumanoidStateType.Jumping) -- tap = lompat biasa
		end
		return
	end
	doLeap(clamp(held / Config.ChargeTime, 0, 1))
end

------------------------------------------------------------------ GELANTUNGAN
-- cari titik tempel jaring: bidikan langsung, kalau ga ada otomatis nyari titik di depan-atas
local function pickAnchor()
	local o, d = aimRay()
	local pos = hrp.Position
	local r = worldCast(o, d * (Config.WebRange + 60))
	if r and (r.Position - pos).Magnitude <= Config.WebRange and r.Position.Y > pos.Y + 3 then
		return r.Position
	end
	local fwd = flat(d, flat(camera.CFrame.LookVector))
	for _, pitch in ipairs({ 30, 40, 50, 60 }) do
		local dir = fwd * math.cos(rad(pitch)) + UP * math.sin(rad(pitch))
		local r2 = worldCast(pos + UP * 2, dir * Config.WebRange)
		if r2 and r2.Position.Y > pos.Y + 8 then return r2.Position end
	end
	return nil, (r and r.Position) or (o + d * Config.WebRange)
end

local function startSwing()
	if not alive() or S.swing or S.caught or S.tumble then return end
	if S.wall then detachWall(S.wall.n * 10) end
	if S.charging then
		S.charging = false
		hum.WalkSpeed = S.baseWalk
	end
	local a, miss = pickAnchor()
	if not a then -- jaring zonk: meluncur bentar terus ilang
		local p = clipPoint(miss, Config.WebRange * 0.8)
		FX.set(char, "swing", true, p, 0.3)
		Remote:FireServer("Web", "swing", true, p, 0.3)
		return
	end
	local pos = hrp.Position
	local toA = a - pos
	S.swing = { anchor = a, len = math.max(Config.MinRope, toA.Magnitude), t0 = os.clock() }
	FX.set(char, "swing", true, a)
	Remote:FireServer("Web", "swing", true, a)
	hum.PlatformStand = true
	local v = hrp.AssemblyLinearVelocity
	hrp.AssemblyLinearVelocity = v + UP * Config.SwingHop + toA.Unit * Config.SwingPull + aimFlat() * 6
	fovKick(Config.FovKick * 0.5)
end

-- lepas jaring. quiet = true: ga ada dorongan/efek (dipake pas pindah ke tembok dll)
function releaseSwing(quiet)
	local SW = S.swing
	if not SW then return end
	S.swing = nil
	FX.set(char, "swing", false)
	Remote:FireServer("Web", "swing", false)
	if not alive() then return end
	local vel = hrp.AssemblyLinearVelocity
	if not quiet then
		vel = vel * Config.ReleaseBoost + UP * Config.ReleaseLift
		if vel.Magnitude > Config.MaxSpeed then vel = vel.Unit * Config.MaxSpeed end
		S.leapUntil = os.clock() + 0.8
		fovKick(Config.FovKick * 0.8)
	end
	local face = flat(vel, flat(camera.CFrame.LookVector))
	hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + face) -- berdiri tegak lagi
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.AssemblyLinearVelocity = vel
	hum.PlatformStand = false
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
end

local function updateSwing(dt)
	local SW = S.swing
	local pos = hrp.Position
	local vel = hrp.AssemblyLinearVelocity
	local toA = SW.anchor - pos
	local dist = toA.Magnitude
	if dist < 1 then
		releaseSwing(false)
		return
	end
	local dir = toA / dist
	local mv = getMove()

	-- W = tarik tali (makin deket & ngebut), S = ulur tali
	if mv.Z < -0.4 then
		SW.len = math.max(Config.MinRope, SW.len - Config.ReelSpeed * dt)
	elseif mv.Z > 0.4 then
		SW.len = math.min(Config.WebRange, SW.len + Config.ReelSpeed * dt)
	end

	-- dorongan ayunan (searah gerak) + belok kiri/kanan pake A/D
	local tang = vel - dir * vel:Dot(dir)
	if tang.Magnitude > 4 then
		vel = vel + tang.Unit * Config.SwingPump * dt
	end
	if math.abs(mv.X) > 0.1 then
		local cr = flat(camera.CFrame.RightVector, Vector3.xAxis)
		vel = vel + cr * mv.X * Config.SwingPump * 0.8 * dt
	end

	-- tali: buang kecepatan yang ngejauhin anchor, tarik balik kalau kepanjangan
	if dist > SW.len then
		local radial = vel:Dot(dir)
		if radial < 0 then vel = vel - dir * radial end
		pos = pos + dir * math.min(dist - SW.len, 6)
	end
	if vel.Magnitude > Config.MaxSpeed then vel = vel.Unit * Config.MaxSpeed end

	-- badan condong ke arah jaring, hadap searah gerak
	local up = (UP * 0.62 + dir * 0.38).Unit
	local face = flat(vel, flat(camera.CFrame.LookVector))
	local z = -(face - up * face:Dot(up))
	if z.Magnitude < 0.05 then z = -flat(camera.CFrame.LookVector) end
	z = z.Unit
	local target = CFrame.fromMatrix(pos, up:Cross(z), up, z)
	SW.cf = (SW.cf or hrp.CFrame):Lerp(target, clamp(dt * 8, 0, 1))

	hrp.CFrame = CFrame.new(pos) * (SW.cf - SW.cf.Position)
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.AssemblyLinearVelocity = vel

	-- nyentuh tanah pas gelantungan rendah: lepas otomatis
	if os.clock() - SW.t0 > 0.35 and vel.Y < 8 and worldCast(pos, Vector3.new(0, -3.6, 0)) then
		releaseSwing(false)
	end
end

------------------------------------------------------------------ TARIK / LEMPAR / SERANG
-- E = jaring tarik (narik orang ke depan lo & nahan), E lagi = lepas
-- F = lempar orang yang lagi ditahan ke arah bidikan
-- R = jaring serang (cambuk): nyambar target terus mental-in
local function blocked()
	return S.caught ~= nil or S.tumble ~= nil
end

local function releaseHold(tellServer)
	S.holding = nil
	S.pendingGrab = nil
	FX.set(char, "grab", false)
	Remote:FireServer("Web", "grab", false)
	if tellServer then Remote:FireServer("Release") end
end

local function doGrab()
	if not alive() or blocked() then return end
	if S.holding or S.pendingGrab then
		releaseHold(true)
		return
	end
	local now = os.clock()
	if now < S.grabCd then return end
	S.grabCd = now + Config.GrabCooldown
	local m, p = findTarget(Config.GrabRange)
	if m then
		local root = m:FindFirstChild("HumanoidRootPart")
		FX.set(char, "grab", true, root)
		Remote:FireServer("Web", "grab", true, root)
		Remote:FireServer("Grab", m)
		S.pendingGrab = m -- nunggu konfirmasi server (GrabOK)
		S.pendingT = now
		setTimed("Hold", 0.35)
	else
		local pt = clipPoint(p, Config.GrabRange)
		FX.set(char, "grab", true, pt, 0.3)
		Remote:FireServer("Web", "grab", true, pt, 0.3)
		setTimed("Hold", 0.3)
	end
end

local function doThrow()
	if not alive() or blocked() or not S.holding then return end
	local o, d = aimRay()
	local r = worldCast(o, d * 300)
	local aimPt = r and r.Position or (o + d * 300)
	local dir = aimPt - hrp.Position
	dir = (dir.Magnitude > 1) and dir.Unit or d
	Remote:FireServer("Throw", dir)
	S.holding = nil
	setTimed("Throw", 0.5)
	fovKick(6)
	local c = char
	task.delay(0.3, function()
		if c == char then
			FX.set(c, "grab", false)
			Remote:FireServer("Web", "grab", false)
		end
	end)
end

local function doStrike()
	if not alive() or blocked() then return end
	local now = os.clock()
	if now < S.strikeCd then return end
	S.strikeCd = now + Config.StrikeCooldown
	local m, p = findTarget(Config.StrikeRange)
	setTimed("Strike", 0.42)
	if m then
		local root = m:FindFirstChild("HumanoidRootPart")
		FX.set(char, "strike", true, root, 0.35)
		Remote:FireServer("Web", "strike", true, root, 0.35)
		Remote:FireServer("Strike", m)
		fovKick(5)
	else
		local pt = clipPoint(p, Config.StrikeRange)
		FX.set(char, "strike", true, pt, 0.25)
		Remote:FireServer("Web", "strike", true, pt, 0.25)
	end
end

-- dipanggil tiap frame: bersihin kalau korban hilang/mati, atau server ga bales
local function holdUpkeep(now)
	local hm = S.holding
	if hm then
		local h = hm.Parent and hm:FindFirstChildOfClass("Humanoid")
		if not h or h.Health <= 0 then releaseHold(true) end
	end
	if S.pendingGrab and now - S.pendingT > 1.5 then releaseHold(false) end
end

------------------------------------------------------------------ JADI KORBAN (dari pemain lain)
local function endCaught()
	if not S.caught then return end
	S.caught = nil
	if not alive() then return end
	local face = flat(camera.CFrame.LookVector)
	hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + face)
	hrp.AssemblyAngularVelocity = Vector3.zero
	hum.PlatformStand = false
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
end

local function startCaught(aroot, dur, dist)
	if not alive() or typeof(aroot) ~= "Instance" then return end
	if S.swing then releaseSwing(true) end
	if S.wall then detachWall(Vector3.zero) end
	if S.charging then
		S.charging = false
		hum.WalkSpeed = S.baseWalk
	end
	if S.holding or S.pendingGrab then releaseHold(true) end
	S.tumble = nil
	S.caught = { root = aroot, untilT = os.clock() + (tonumber(dur) or 6), dist = tonumber(dist) or 7 }
	hum.PlatformStand = true
end

local function updateCaught(dt)
	local C = S.caught
	local ar = C.root
	if not ar or not ar.Parent or os.clock() > C.untilT then
		endCaught()
		return
	end
	-- ketarik ke titik di depan penyerang (pegas), badan ngadep penyerang
	local target = (ar.CFrame * CFrame.new(0, 1.2, -C.dist)).Position
	local v = (target - hrp.Position) * 9
	if v.Magnitude > 150 then v = v.Unit * 150 end
	hrp.AssemblyLinearVelocity = v
	hrp.AssemblyAngularVelocity = Vector3.zero
	local to = Vector3.new(ar.Position.X, hrp.Position.Y, ar.Position.Z)
	if (to - hrp.Position).Magnitude > 0.5 then
		hrp.CFrame = CFrame.lookAt(hrp.Position, to)
	end
end

-- dilempar / kena serangan: terlontar & muter2 sebentar
local function onThrown(vel, tumble)
	if not alive() or typeof(vel) ~= "Vector3" then return end
	if vel.Magnitude > 260 then vel = vel.Unit * 260 end
	if S.swing then releaseSwing(true) end
	if S.wall then detachWall(Vector3.zero) end
	if S.charging then
		S.charging = false
		hum.WalkSpeed = S.baseWalk
	end
	S.caught = nil
	hum.PlatformStand = true
	hrp.AssemblyLinearVelocity = vel
	hrp.AssemblyAngularVelocity = Vector3.new(math.random(-7, 7), math.random(-5, 5), math.random(-7, 7))
	S.tumble = { untilT = os.clock() + (tonumber(tumble) or 0.9) }
	fovKick(8)
end

local function updateTumble()
	if os.clock() < S.tumble.untilT then return end
	S.tumble = nil
	if not alive() then return end
	local face = flat(hrp.AssemblyLinearVelocity, flat(camera.CFrame.LookVector))
	hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + face) -- bangun tegak
	hrp.AssemblyAngularVelocity = Vector3.zero
	hum.PlatformStand = false
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
end

------------------------------------------------------------------ STATE AWAL & PILIH POSE
local function newState(style)
	return {
		wall = nil, swing = nil, charging = false, chargeT0 = 0,
		style = style or "crawl",
		holding = nil, pendingGrab = nil, pendingT = 0,
		timed = nil, leapUntil = 0, carry = nil,
		grabCd = 0, strikeCd = 0,
		caught = nil, tumble = nil,
		baseWalk = 16, baseFov = 70, fovOff = 0, fovTarget = 0, fovOn = false,
	}
end
S = newState()

-- pose mana yang lagi dimainin (urutan = prioritas)
local function desiredPose()
	local now = os.clock()
	if S.caught or S.tumble then return "Caught" end
	if S.timed then
		if now < S.timed.untilT then return S.timed.state end
		S.timed = nil
	end
	if S.swing then return "Swing" end
	if S.wall then
		if S.charging then return (S.style == "march") and "Charge" or "WallCharge" end
		return (S.style == "march") and "March" or "Crawl"
	end
	if S.charging then return "Charge" end
	if now < S.leapUntil then return "Leap" end
	if S.holding then return "Hold" end
	return "None"
end

------------------------------------------------------------------ UI
local function buildUI()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SymbioteUI"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")
	ui.gui = gui

	-- pesan singkat di atas layar
	local msg = Instance.new("TextLabel")
	msg.Name = "Toast"
	msg.AnchorPoint = Vector2.new(0.5, 0)
	msg.Position = UDim2.new(0.5, 0, 0.12, 0)
	msg.Size = UDim2.new(0, 320, 0, 34)
	msg.BackgroundColor3 = Color3.new(0, 0, 0)
	msg.BackgroundTransparency = 0.35
	msg.TextColor3 = Color3.new(1, 1, 1)
	msg.Font = Enum.Font.GothamBold
	msg.TextSize = 16
	msg.Text = ""
	msg.Visible = false
	msg.Parent = gui
	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(0, 10)
	mc.Parent = msg
	local toastId = 0
	function toast(text)
		toastId = toastId + 1
		local my = toastId
		msg.Text = text
		msg.Visible = true
		task.delay(1.8, function()
			if my == toastId then msg.Visible = false end
		end)
	end

	-- tombol layar sentuh (cuma muncul di HP/tablet)
	if UserInputService.TouchEnabled then
		-- titik putih di tengah layar = arah bidikan jaring (HP ga punya kursor)
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.new(0.5, 0, 0.5, 0)
		dot.Size = UDim2.new(0, 6, 0, 6)
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.BackgroundTransparency = 0.25
		dot.BorderSizePixel = 0
		dot.Parent = gui
		local dc = Instance.new("UICorner")
		dc.CornerRadius = UDim.new(1, 0)
		dc.Parent = dot

		local function mkBtn(text, col, row, onDown, onUp)
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(0, 56, 0, 56)
			b.AnchorPoint = Vector2.new(1, 0)
			b.Position = UDim2.new(1, -12 - col * 62, 0, 48 + row * 62)
			b.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
			b.BackgroundTransparency = 0.3
			b.TextColor3 = Color3.new(1, 1, 1)
			b.Font = Enum.Font.GothamBold
			b.TextSize = 12
			b.TextWrapped = true
			b.Text = text
			b.Parent = gui
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(1, 0)
			c.Parent = b
			local st = Instance.new("UIStroke")
			st.Color = Color3.fromRGB(190, 190, 200)
			st.Thickness = 1.5
			st.Parent = b
			b.InputBegan:Connect(function(input)
				local t = input.UserInputType
				if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
					if onDown then onDown() end
					if onUp then
						local conn
						conn = input.Changed:Connect(function()
							if input.UserInputState == Enum.UserInputState.End then
								conn:Disconnect()
								onUp()
							end
						end)
					end
				end
			end)
			return b
		end

		mkBtn("JARING\n(tahan)", 2, 0, startSwing, function() releaseSwing(false) end)
		mkBtn("TARIK", 1, 0, doGrab)
		mkBtn("LEMPAR", 0, 0, doThrow)
		mkBtn("SERANG", 2, 1, doStrike)
		mkBtn("TEMBOK", 1, 1, toggleWall)
		local modeBtn = mkBtn("CRAWL", 0, 1, toggleStyle)
		mkBtn("LONCAT\n(tahan)", 0, 2, startCharge, releaseCharge)
		ui.refresh = function()
			modeBtn.Text = (S.style == "crawl") and "GAYA:\nCRAWL" or "GAYA:\nMARCH"
		end
		ui.refresh()
	end

	-- tulisan kontrol buat PC (ilang sendiri)
	if Config.ShowHelp and not UserInputService.TouchEnabled then
		local K = Config.Keys
		local help = Instance.new("TextLabel")
		help.Size = UDim2.new(0, 330, 0, 190)
		help.Position = UDim2.new(0, 12, 0.5, -95)
		help.BackgroundColor3 = Color3.new(0, 0, 0)
		help.BackgroundTransparency = 0.4
		help.TextColor3 = Color3.new(1, 1, 1)
		help.Font = Enum.Font.Gotham
		help.TextSize = 14
		help.TextXAlignment = Enum.TextXAlignment.Left
		help.TextYAlignment = Enum.TextYAlignment.Top
		help.Text = table.concat({
			"  VENOM SYMBIOTE",
			"  " .. K.Wall.Name .. "  nempel / lepas tembok",
			"  " .. K.Mode.Name .. "  ganti gaya: crawl <-> march",
			"  WASD  gerak di tembok",
			"  " .. K.Swing.Name .. "  (tahan) jaring + gelantungan",
			"  " .. K.Grab.Name .. "  tarik orang    " .. K.Throw.Name .. "  lempar",
			"  " .. K.Strike.Name .. "  jaring serang",
			"  SPACE  (tahan) ancang2, lepas = loncat",
		}, "\n")
		help.Parent = gui
		local hc = Instance.new("UICorner")
		hc.CornerRadius = UDim.new(0, 10)
		hc.Parent = help
		task.delay(18, function()
			if help.Parent then help:Destroy() end
		end)
	end
end

------------------------------------------------------------------ INPUT
local function bindInput()
	local K = Config.Keys
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		local k = input.KeyCode
		if k == K.Wall then toggleWall()
		elseif k == K.Mode then toggleStyle()
		elseif k == K.Swing then startSwing()
		elseif k == K.Grab then doGrab()
		elseif k == K.Throw then doThrow()
		elseif k == K.Strike then doStrike()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == K.Swing then releaseSwing(false) end
	end)

	-- Space dipegang sendiri (prioritas tinggi) biar lompat bawaan ga ganggu
	ContextActionService:BindActionAtPriority("SymbioteLeap", function(_, state)
		if not alive() or hum.Sit then return Enum.ContextActionResult.Pass end
		if state == Enum.UserInputState.Begin then
			startCharge()
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			releaseCharge()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
end

------------------------------------------------------------------ PESAN DARI SERVER
local function onRemote(kind, a, b, c, d, e)
	if kind == "Pose" then -- pose pemain lain / NPC
		if typeof(a) == "Instance" and a ~= char and typeof(b) == "string" then
			remoteData[a] = { state = b, t0 = os.clock() }
		end
	elseif kind == "Web" then -- jaring pemain lain
		if typeof(a) == "Instance" and a ~= char and typeof(b) == "string" then
			FX.set(a, b, c == true, d, tonumber(e))
		end
	elseif kind == "GrabOK" then -- korban berhasil ditarik
		if alive() and S.pendingGrab == a then
			S.holding = a
			S.pendingGrab = nil
		end
	elseif kind == "GrabFail" then
		if alive() and S.pendingGrab then releaseHold(false) end
	elseif kind == "HoldEnd" then -- server nyelesein tahanan (lempar, timeout, korban mati)
		if alive() and (S.holding or S.pendingGrab) then releaseHold(false) end
	elseif kind == "Pulled" then -- GUE yang ditarik pemain lain
		startCaught(a, b, c)
	elseif kind == "Freed" then
		endCaught()
	elseif kind == "Thrown" then -- GUE yang dilempar / diserang
		onThrown(a, b)
	end
end

------------------------------------------------------------------ LOOP UTAMA
local function onStep(dt)
	dt = math.min(dt, 0.1)
	FX.update(dt)

	if alive() then
		local now = os.clock()
		if S.caught then
			updateCaught(dt)
		elseif S.tumble then
			updateTumble()
		elseif S.wall then
			updateWall(dt)
		elseif S.swing then
			updateSwing(dt)
		end

		-- 0.16 detik pertama loncat: jaga kecepatan datar biar ga diredam kontrol udara
		local cr = S.carry
		if cr then
			if now < cr.untilT and not S.wall and not S.swing then
				local v = hrp.AssemblyLinearVelocity
				hrp.AssemblyLinearVelocity = Vector3.new(cr.v.X, v.Y, cr.v.Z)
			else
				S.carry = nil
			end
		end

		holdUpkeep(now)
		setLocalPose(desiredPose())

		-- efek FOV
		S.fovOff = lerp(S.fovOff, S.fovTarget, clamp(dt * 9, 0, 1))
		S.fovTarget = lerp(S.fovTarget, 0, clamp(dt * 2.2, 0, 1))
		if S.fovOff > 0.05 then
			camera.FieldOfView = S.baseFov + S.fovOff
			S.fovOn = true
		elseif S.fovOn then
			camera.FieldOfView = S.baseFov
			S.fovOn = false
		end
	end

	updatePoses(dt)
end

------------------------------------------------------------------ SETUP KARAKTER
local function setupChar(c)
	local keepStyle = S.style
	if char then rigs[char] = nil end
	char, hum, hrp, rig = nil, nil, nil, nil -- biar loop utama diem dulu
	local h = c:WaitForChild("Humanoid")
	local r = c:WaitForChild("HumanoidRootPart")
	if not c:WaitForChild("UpperTorso", 10) then
		warn("[Symbiote] Karakter bukan R15, script ini cuma jalan di R15.")
		return
	end
	S = newState(keepStyle)
	S.baseWalk = h.WalkSpeed
	S.baseFov = camera.FieldOfView
	localData = { state = "None", t0 = os.clock() }
	rayParams.FilterDescendantsInstances = { c, fxFolder }
	targetParams.FilterDescendantsInstances = { c, fxFolder }
	h.Died:Connect(function()
		for _, slot in ipairs({ "swing", "grab", "strike" }) do
			FX.set(c, slot, false)
			Remote:FireServer("Web", slot, false)
		end
		Remote:FireServer("Pose", "None")
		camera.FieldOfView = S.baseFov
	end)
	char, hum, hrp = c, h, r
	if ui.refresh then ui.refresh() end
end

buildUI()
bindInput()
Remote.OnClientEvent:Connect(onRemote)
RunService:BindToRenderStep("SymbioteStep", Enum.RenderPriority.Input.Value + 1, onStep)
player.CharacterAdded:Connect(setupChar)
if player.Character then task.spawn(setupChar, player.Character) end

end
