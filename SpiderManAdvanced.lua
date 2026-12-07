--[[
╔══════════════════════════════════════════════════════════════╗
║       SPIDER-MAN ADVANCED SUIT - SINGLE LOCALSCRIPT         ║
║   Delta Executor | R6 & R15 | Full Procedural Anim         ║
║   Web Swing | Zip | Wall Crawl | Super Jump | Slingshot     ║
║   Web Wings | Iron Spider | Spider-Sense | Advanced Suit    ║
║   by Ara                                                    ║
╚══════════════════════════════════════════════════════════════╝
]]

-- ══════════════════════════════════════════════════════════════
--                        SERVICES
-- ══════════════════════════════════════════════════════════════
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris           = game:GetService("Debris")
local SoundService     = game:GetService("SoundService")
local ContextActionService = game:GetService("ContextActionService")

local LP     = Players.LocalPlayer
local Mouse  = LP:GetMouse()
local Camera = workspace.CurrentCamera
local PGui   = LP.PlayerGui

-- ══════════════════════════════════════════════════════════════
--                    CHARACTER INIT
-- ══════════════════════════════════════════════════════════════
local Char, Hum, HumRP, Anim, IsR6

local function GetJoint(name)
    return Char and Char:FindFirstChild(name, true)
end

local function InitChar(char)
    Char  = char
    Hum   = char:WaitForChild("Humanoid")
    HumRP = char:WaitForChild("HumanoidRootPart")
    Anim  = Hum:WaitForChild("Animator")
    IsR6  = char:FindFirstChild("Torso") ~= nil
    Hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
    Hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
    Hum.BreakJointsOnDeath = false
end

InitChar(LP.Character or LP.CharacterAdded:Wait())
LP.CharacterAdded:Connect(function(c)
    task.wait(0.3)
    InitChar(c)
    task.wait(0.2)
    ApplyCostume()
    BuildIronLegs()
    RebuildESP()
end)

-- ══════════════════════════════════════════════════════════════
--                       SOUNDS
-- ══════════════════════════════════════════════════════════════
local WEB_SHOOT_ID = "rbxassetid://132967393787479"

local function PlaySFX(id, vol, parent)
    local s = Instance.new("Sound")
    s.SoundId = id
    s.Volume  = vol or 0.9
    s.RollOffMaxDistance = 80
    s.Parent  = parent or HumRP
    s:Play()
    Debris:AddItem(s, 6)
    return s
end

-- ══════════════════════════════════════════════════════════════
--                       STATE
-- ══════════════════════════════════════════════════════════════
local S = {
    Swinging       = false,
    SwingRotation  = 0,
    SwingDashed    = false,
    SidedSwing     = nil, -- "left"|"right"|nil
    Zipping        = false,
    WallCrawl      = false,
    IsOnWall       = false,
    Charging       = false,
    ChargeVal      = 0,
    ChargeLocked   = false,
    Slingshotting  = false,
    Gliding        = false,
    ShiftLock      = false,
    PlayingPhone   = false,
    IronLegsActive = true,
    ESPActive      = true,
    AirSpinDone    = false,
    Locked         = false,
}

-- ══════════════════════════════════════════════════════════════
--                   JOINT TWEENER
-- ══════════════════════════════════════════════════════════════
local function TJ(joint, target, t, ease)
    if not joint then return end
    local start = joint.C0
    local el = 0
    local c
    c = RunService.RenderStepped:Connect(function(dt)
        el = el + dt
        local a = math.min(el/t, 1)
        local e
        if ease == "back" then
            local c1=1.70158; local c3=c1+1
            e = 1+c3*(a-1)^3+c1*(a-1)^2
        elseif ease == "spring" then
            e = 1-(math.cos(a*math.pi*4)*math.exp(-a*6))
        else e = 1-(1-a)^3 end
        joint.C0 = start:Lerp(target, math.clamp(e,0,1))
        if a>=1 then c:Disconnect() end
    end)
    task.wait(t)
end

local function ResetJoints(t)
    t = t or 0.25
    local defs = {
        ["RightShoulder"]  = CFrame.new(1.5,0.5,0),
        ["Right Shoulder"] = CFrame.new(1.5,0.5,0),
        ["LeftShoulder"]   = CFrame.new(-1.5,0.5,0),
        ["Left Shoulder"]  = CFrame.new(-1.5,0.5,0),
        ["RightHip"]       = CFrame.new(0.5,-1,0),
        ["Right Hip"]      = CFrame.new(0.5,-1,0),
        ["LeftHip"]        = CFrame.new(-0.5,-1,0),
        ["Left Hip"]       = CFrame.new(-0.5,-1,0),
        ["RootJoint"]      = CFrame.new(0,0,0),
        ["Root"]           = CFrame.new(0,0,0),
        ["Neck"]           = CFrame.new(0,1,0),
        ["Waist"]          = CFrame.new(0,0,0),
    }
    for name, cf in pairs(defs) do
        local j = GetJoint(name)
        if j then TweenService:Create(j, TweenInfo.new(t), {C0=cf}):Play() end
    end
end

-- ══════════════════════════════════════════════════════════════
--                   RAYCAST HELPERS
-- ══════════════════════════════════════════════════════════════
local function RC(origin, dir, ignore)
    local p = RaycastParams.new()
    p.FilterDescendantsInstances = ignore or {Char}
    p.FilterType = Enum.RaycastFilterType.Exclude
    return workspace:Raycast(origin, dir, p)
end

-- ══════════════════════════════════════════════════════════════
--              WEB VISUAL BUILDER
-- (2-layer beam + spider web pattern at anchor)
-- ══════════════════════════════════════════════════════════════
local function MkAttach(pos, parent)
    local a = Instance.new("Attachment")
    a.WorldPosition = pos
    a.Parent = parent or workspace.Terrain
    return a
end

local function SpawnWebPattern(pos, normal)
    -- sarang laba-laba simetris di titik tempel
    local spokes = 8
    for i = 1, spokes do
        local angle = (i/spokes) * math.pi * 2
        local dir2D = Vector3.new(math.cos(angle), math.sin(angle), 0)
        -- rotate dir ke normal surface
        local rotCF = CFrame.new(Vector3.zero, normal) * CFrame.Angles(0,0,0)
        local dir3D = rotCF:VectorToWorldSpace(dir2D)

        for ring = 1, 3 do
            local startR = ring * 0.4
            local endR   = startR + 0.35
            local pa = MkAttach(pos + dir3D*startR)
            local pb = MkAttach(pos + dir3D*endR)
            local b = Instance.new("Beam")
            b.Attachment0 = pa; b.Attachment1 = pb
            b.Color = ColorSequence.new(Color3.fromRGB(220,220,230))
            b.Width0 = 0.04; b.Width1 = 0.04
            b.FaceCamera = true
            b.Segments = 2
            b.Parent = workspace.Terrain
            Debris:AddItem(pa,4); Debris:AddItem(pb,4); Debris:AddItem(b,4)
        end
    end
end

local function CreateWebBeam(a0, a1, dur)
    -- luar: serat tebal
    local outer = Instance.new("Beam")
    outer.Attachment0 = a0; outer.Attachment1 = a1
    outer.Color       = ColorSequence.new(Color3.fromRGB(230,230,240))
    outer.Width0      = 0.14; outer.Width1 = 0.14
    outer.FaceCamera  = true; outer.Segments = 14
    outer.CurveSize0  = 1.5; outer.CurveSize1 = 1.5
    outer.LightEmission = 0.1
    outer.Parent      = workspace.Terrain

    -- dalam: urat halus
    local inner = Instance.new("Beam")
    inner.Attachment0 = a0; inner.Attachment1 = a1
    inner.Color       = ColorSequence.new(Color3.fromRGB(200,205,215))
    inner.Width0      = 0.045; inner.Width1 = 0.045
    inner.FaceCamera  = true; inner.Segments = 14
    inner.CurveSize0  = 1.5; inner.CurveSize1 = 1.5
    inner.Parent      = workspace.Terrain

    if dur then
        Debris:AddItem(a0,dur); Debris:AddItem(a1,dur)
        Debris:AddItem(outer,dur); Debris:AddItem(inner,dur)
    end
    return outer, inner
end

-- ══════════════════════════════════════════════════════════════
--              WIND LINE EFFECT
-- ══════════════════════════════════════════════════════════════
local function SpawnWindLines(count, duration)
    task.spawn(function()
        for _ = 1, count do
            local lp = Instance.new("Part")
            lp.Size       = Vector3.new(0.05, 0.05, math.random(2,5))
            lp.Color      = Color3.fromRGB(200,220,255)
            lp.Material   = Enum.Material.Neon
            lp.CanCollide = false
            lp.Anchored   = false
            lp.CFrame     = HumRP.CFrame
                * CFrame.new(math.random(-3,3), math.random(-2,2), math.random(-4,4))
            lp.Parent     = workspace
            local bv = Instance.new("BodyVelocity")
            bv.Velocity   = HumRP.AssemblyLinearVelocity * 1.2 + Vector3.new(0,2,0)
            bv.MaxForce   = Vector3.new(1e4,1e4,1e4)
            bv.Parent     = lp
            TweenService:Create(lp, TweenInfo.new(duration or 0.5), {Transparency=1}):Play()
            Debris:AddItem(lp, duration or 0.5)
        end
    end)
end

-- ══════════════════════════════════════════════════════════════
--                  EDGE BLUR (SPEED)
-- ══════════════════════════════════════════════════════════════
local edgeBlurFrame
do
    local sg = Instance.new("ScreenGui")
    sg.Name="SpeedBlurGUI"; sg.ResetOnSpawn=false; sg.Parent=PGui
    edgeBlurFrame = Instance.new("Frame")
    edgeBlurFrame.Size = UDim2.new(1,0,1,0)
    edgeBlurFrame.BackgroundColor3 = Color3.new(1,1,1)
    edgeBlurFrame.BackgroundTransparency = 1
    edgeBlurFrame.BorderSizePixel = 0
    -- radial gradient via ImageLabel
    local img = Instance.new("ImageLabel")
    img.Size = UDim2.new(1,0,1,0)
    img.BackgroundTransparency = 1
    img.Image = "rbxassetid://6965958985" -- radial vignette
    img.ImageColor3 = Color3.fromRGB(180,210,255)
    img.ImageTransparency = 1
    img.Parent = edgeBlurFrame
    edgeBlurFrame.Parent = sg
end

local function SetSpeedBlur(alpha)
    local img = edgeBlurFrame:FindFirstChildOfClass("ImageLabel")
    if img then img.ImageTransparency = 1 - math.clamp(alpha,0,0.7) end
end

-- ══════════════════════════════════════════════════════════════
--                   WEB SWING
-- ══════════════════════════════════════════════════════════════
local swingA0, swingA1, anchorPos
local swingBV, swingConn
local swingVel = Vector3.zero
local swingRotation = 0
local swingReleased = false

local function FindSwingAnchor()
    local origin = HumRP.Position
    local camFwd = Camera.CFrame.LookVector

    -- check sisi kiri dan kanan
    local dirs = {
        {camFwd + Vector3.new(0,0.6,0), "forward"},
        {camFwd + Vector3.new(0,1.1,0), "forward"},
        {(camFwd + Camera.CFrame.RightVector).Unit + Vector3.new(0,0.4,0), "right"},
        {(camFwd - Camera.CFrame.RightVector).Unit + Vector3.new(0,0.4,0), "left"},
        {Vector3.new(0,1,0), "up"},
    }
    for _, data in ipairs(dirs) do
        local dir, side = data[1], data[2]
        local r = RC(origin, dir.Unit * 200)
        if r and r.Position.Y > origin.Y + 3 then
            return r.Position, r.Normal, side
        end
    end
    -- spherecast fallback
    for dist = 15, 180, 20 do
        local checkPt = origin + camFwd*dist + Vector3.new(0,18,0)
        local r2 = RC(checkPt, Vector3.new(0,-35,0))
        if r2 then return r2.Position + Vector3.new(0,2,0), r2.Normal, "forward" end
    end
    return nil
end

local function AirSpinAnim()
    -- slow-mo smooth spin
    task.spawn(function()
        local t=0
        local conn
        conn = RunService.RenderStepped:Connect(function(dt)
            t=t+dt
            local rJ = GetJoint("RootJoint") or GetJoint("Root")
            if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(0,t*4,0) end
            if t > 1.0 then
                conn:Disconnect()
                ResetJoints(0.3)
                S.AirSpinDone = true
            end
        end)
        SpawnWindLines(18, 0.7)
    end)
end

local function StartSwing()
    if S.Swinging or S.Locked then return end
    local anchor, normal, side = FindSwingAnchor()
    if not anchor then return end

    anchorPos = anchor
    S.Swinging = true
    S.SwingRotation = 0
    S.SwingDashed = false
    S.AirSpinDone = false

    -- tembak jaring (1x suara)
    PlaySFX(WEB_SHOOT_ID, 0.9)
    local origin = HumRP.Position + Vector3.new(0,1.5,0)
    swingA0 = MkAttach(origin)
    swingA1 = MkAttach(anchor)
    CreateWebBeam(swingA0, swingA1, 999)
    if normal then SpawnWebPattern(anchor, normal) end

    -- deteksi sisi
    S.SidedSwing = side == "right" and "right" or side == "left" and "left" or nil

    task.wait(0.12) -- tunggu jaring menempel

    Hum.PlatformStand = true
    swingBV = Instance.new("BodyVelocity")
    swingBV.MaxForce = Vector3.new(1e5,1e5,1e5)
    swingVel = HumRP.AssemblyLinearVelocity
    if swingVel.Magnitude < 8 then
        swingVel = Camera.CFrame.LookVector * 28
    end
    swingBV.Parent = HumRP

    swingConn = RunService.Heartbeat:Connect(function(dt)
        if not S.Swinging then return end

        local toAnchor = anchor - HumRP.Position
        local rope     = toAnchor.Unit
        local gravity  = Vector3.new(0,-82,0)
        local tension  = rope * math.max(0, (HumRP.AssemblyLinearVelocity:Dot(-rope))*10)
        swingVel       = swingVel + (gravity+tension)*dt

        -- steer
        if not S.Locked then
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                swingVel = swingVel + Camera.CFrame.RightVector*-60*dt
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                swingVel = swingVel + Camera.CFrame.RightVector*60*dt
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                swingVel = swingVel + Camera.CFrame.LookVector*35*dt
            end
        end

        -- swing dash auto (maks 1x360)
        if not S.SwingDashed and S.SwingRotation < math.pi*2 then
            local dashBoost
            if S.SidedSwing == "right" then
                dashBoost = Camera.CFrame.RightVector * 55 * dt
            elseif S.SidedSwing == "left" then
                dashBoost = Camera.CFrame.RightVector * -55 * dt
            else
                dashBoost = Camera.CFrame.LookVector * 50 * dt + Vector3.new(0,18,0)*dt
            end
            swingVel = swingVel + dashBoost
            S.SwingRotation = S.SwingRotation + dt * 2.8
            if S.SwingRotation >= math.pi*2 then S.SwingDashed = true end
        end

        swingBV.Velocity = swingVel
        SetSpeedBlur(swingVel.Magnitude / 80)

        -- update web visual
        if swingA0 then swingA0.WorldPosition = HumRP.Position+Vector3.new(0,1.5,0) end

        -- pose animasi
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
        local rH = GetJoint("RightHip")      or GetJoint("Right Hip")
        local lH = GetJoint("LeftHip")       or GetJoint("Left Hip")
        local rJ = GetJoint("RootJoint")     or GetJoint("Root")

        if S.SidedSwing == "right" then
            -- 1 tangan kanan memegang, badan miring kanan
            if rS then rS.C0 = CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(-130),0,math.rad(-25)) end
            if lS then lS.C0 = CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(20),0,math.rad(15)) end
            if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(math.rad(-10),0,math.rad(25)) end
        elseif S.SidedSwing == "left" then
            -- 1 tangan kiri
            if lS then lS.C0 = CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(-130),0,math.rad(25)) end
            if rS then rS.C0 = CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(20),0,math.rad(-15)) end
            if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(math.rad(-10),0,math.rad(-25)) end
        else
            -- kedua tangan ke atas
            if rS then rS.C0 = CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(-125),0,math.rad(-18)) end
            if lS then lS.C0 = CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(-125),0,math.rad(18)) end
            local lean = math.clamp(swingVel.X*0.014,-0.35,0.35)
            if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(math.rad(-12),lean,0) end
        end

        -- kaki tuck
        if rH then rH.C0 = CFrame.new(0.5,-1,0)*CFrame.Angles(math.rad(-55),0,0) end
        if lH then lH.C0 = CFrame.new(-0.5,-1,0)*CFrame.Angles(math.rad(-55),0,0) end
    end)
end

local function StopSwing()
    if not S.Swinging then return end
    S.Swinging = false
    Hum.PlatformStand = false
    if swingBV then swingBV:Destroy() swingBV=nil end
    if swingConn then swingConn:Disconnect() swingConn=nil end
    if swingA0 and swingA0.Parent then Debris:AddItem(swingA0,0.3) end
    if swingA1 and swingA1.Parent then Debris:AddItem(swingA1,0.3) end
    SetSpeedBlur(0)
    AirSpinAnim() -- spin slow-mo saat lepas
    S.SwingRotation = 0
    S.SwingDashed   = false
    S.SidedSwing    = nil
end

-- ══════════════════════════════════════════════════════════════
--                   WEB ZIP
-- ══════════════════════════════════════════════════════════════
local zipA0, zipA1, zipTarget
local zipHoldConn

local function StartZip()
    if S.Zipping or S.Locked then return end
    S.Zipping = true

    local unitRay = Camera:ScreenPointToRay(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
    local r = RC(unitRay.Origin, unitRay.Direction*280)
    if not r then S.Zipping=false return end
    zipTarget = r.Position

    PlaySFX(WEB_SHOOT_ID, 0.9)
    local origin = HumRP.Position + Vector3.new(0,1.5,0)
    zipA0 = MkAttach(origin); zipA1 = MkAttach(zipTarget)
    CreateWebBeam(zipA0, zipA1, 999)
    SpawnWebPattern(zipTarget, r.Normal)

    -- pose membidik
    task.spawn(function()
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        if rS then TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(-85),math.rad(22),0), 0.08, "back") end
    end)

    zipHoldConn = RunService.Heartbeat:Connect(function()
        if zipA0 then zipA0.WorldPosition = HumRP.Position+Vector3.new(0,1.5,0) end
    end)
end

local function ReleaseZip()
    if not S.Zipping then return end
    S.Zipping = false
    if zipHoldConn then zipHoldConn:Disconnect() zipHoldConn=nil end
    if not zipTarget then return end

    local dir = (zipTarget - HumRP.Position)
    local spd = math.clamp(dir.Magnitude * 3.8, 70, 240)

    Hum.PlatformStand = true
    local bv = Instance.new("BodyVelocity")
    bv.Velocity = dir.Unit * spd
    bv.MaxForce = Vector3.new(1e5,1e5,1e5)
    bv.Parent   = HumRP

    SetSpeedBlur(0.65)
    SpawnWindLines(22, 0.6)

    task.spawn(function()
        local t=0; local c2
        c2 = RunService.RenderStepped:Connect(function(dt)
            t=t+dt
            local rJ = GetJoint("RootJoint") or GetJoint("Root")
            if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(0,t*9,0) end
            if (HumRP.Position-zipTarget).Magnitude < 7 or t > 2.5 then
                c2:Disconnect()
                Hum.PlatformStand = false
                bv:Destroy()
                SetSpeedBlur(0)
                ResetJoints(0.25)
            end
        end)
    end)

    if zipA0 and zipA0.Parent then Debris:AddItem(zipA0,0.4) end
    if zipA1 and zipA1.Parent then Debris:AddItem(zipA1,0.4) end
end

-- ══════════════════════════════════════════════════════════════
--                   WALL CRAWL
-- ══════════════════════════════════════════════════════════════
local wallBV, wallBG, wallConn3
local crawlPhase = 0

local function DetectWall()
    local dirs = {
        HumRP.CFrame.LookVector,
        -HumRP.CFrame.LookVector,
        HumRP.CFrame.RightVector,
        -HumRP.CFrame.RightVector,
    }
    for _, d in ipairs(dirs) do
        local r = RC(HumRP.Position, d*3.0)
        if r and math.abs(r.Normal.Y) < 0.4 then
            return true, r
        end
    end
    -- cek apakah di atas lantai (nonaktifkan kalau di tanah)
    local floor = RC(HumRP.Position, Vector3.new(0,-3.5,0))
    if floor then return false, nil end
    return false, nil
end

local function CrawlAnim(dt, mov)
    crawlPhase = crawlPhase + dt * math.clamp(mov,0.5,1) * 5
    local s = math.sin(crawlPhase)
    local c2 = math.cos(crawlPhase)

    local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
    local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
    local rH = GetJoint("RightHip")      or GetJoint("Right Hip")
    local lH = GetJoint("LeftHip")       or GetJoint("Left Hip")
    local rJ = GetJoint("RootJoint")     or GetJoint("Root")

    -- 4 kaki (gaya laba-laba/merangkak bayi): tangan dan kaki bergantian diagonal
    if rS then rS.C0 = CFrame.new(1.5,0.5,0)*CFrame.Angles(s*math.rad(50),0,math.rad(-40)) end
    if lS then lS.C0 = CFrame.new(-1.5,0.5,0)*CFrame.Angles(-s*math.rad(50),0,math.rad(40)) end
    if rH then rH.C0 = CFrame.new(0.5,-1,0)*CFrame.Angles(-s*math.rad(45),0,math.rad(30)) end
    if lH then lH.C0 = CFrame.new(-0.5,-1,0)*CFrame.Angles(s*math.rad(45),0,math.rad(-30)) end
    if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(math.rad(-25),c2*math.rad(8),0) end
end

local function EnableWallCrawl(on)
    S.WallCrawl = on
    if on then
        Hum.PlatformStand = true
        wallBV = Instance.new("BodyVelocity")
        wallBV.MaxForce = Vector3.new(1e5,1e5,1e5)
        wallBV.Velocity = Vector3.zero
        wallBV.Parent   = HumRP
        wallBG = Instance.new("BodyGyro")
        wallBG.MaxTorque = Vector3.new(1e5,1e5,1e5)
        wallBG.P = 2.5e4
        wallBG.Parent = HumRP

        wallConn3 = RunService.Heartbeat:Connect(function(dt)
            if not S.WallCrawl then return end
            local onWall, wRes = DetectWall()
            S.IsOnWall = onWall
            if onWall and wRes then
                local wN = wRes.Normal
                local fwd = Camera.CFrame.LookVector
                fwd = (fwd - wN*fwd:Dot(wN)).Unit
                local right = fwd:Cross(wN).Unit
                wallBG.CFrame = CFrame.fromMatrix(HumRP.Position, right, wN, -fwd)

                local mv = Vector3.zero; local moving = false
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then mv=mv+fwd; moving=true end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then mv=mv-fwd; moving=true end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then mv=mv-right; moving=true end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then mv=mv+right; moving=true end

                wallBV.Velocity = moving and mv.Unit*16 or Vector3.zero
                CrawlAnim(dt, moving and 1 or 0.3)
                HumRP.CFrame = HumRP.CFrame:Lerp(
                    CFrame.new(wRes.Position+wN*2.1, wRes.Position+wN*2.1+fwd),
                    0.1
                )
            else
                wallBV.Velocity = Vector3.zero
            end
        end)
    else
        S.IsOnWall = false
        Hum.PlatformStand = false
        if wallBV  then wallBV:Destroy()  wallBV=nil end
        if wallBG  then wallBG:Destroy()  wallBG=nil end
        if wallConn3 then wallConn3:Disconnect() wallConn3=nil end
        ResetJoints()
    end
end

-- ══════════════════════════════════════════════════════════════
--              SUPER JUMP + HULK LANDING
-- ══════════════════════════════════════════════════════════════
local chargeConn2
local ChargeBar -- set dari UI

local function WindEffect(active)
    if active then
        task.spawn(function()
            while S.Charging do
                local ring = Instance.new("Part")
                ring.Size      = Vector3.new(1,0.2,1)
                ring.Shape     = Enum.PartType.Cylinder
                ring.Color     = Color3.fromRGB(180,220,255)
                ring.Material  = Enum.Material.Neon
                ring.CanCollide= false
                ring.Anchored  = true
                ring.CFrame    = HumRP.CFrame * CFrame.Angles(0,0,math.pi/2)
                ring.Parent    = workspace
                TweenService:Create(ring, TweenInfo.new(0.6), {
                    Size = Vector3.new(1,0.1,1)*S.ChargeVal*8,
                    Transparency = 1,
                }):Play()
                Debris:AddItem(ring, 0.6)
                task.wait(0.15)
            end
        end)
    end
end

local function SpiderLandPose()
    -- pose ikonik Spider-Man jongkok 1 tangan sentuh tanah
    task.spawn(function()
        local rH = GetJoint("RightHip")      or GetJoint("Right Hip")
        local lH = GetJoint("LeftHip")       or GetJoint("Left Hip")
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
        local rJ = GetJoint("RootJoint")     or GetJoint("Root")
        local nk = GetJoint("Neck")          or GetJoint("Waist")

        -- jongkok dalam, kaki terbuka
        if rH then TJ(rH, CFrame.new(0.5,-1,0)*CFrame.Angles(math.rad(-75),0,math.rad(35)), 0.1, "back") end
        if lH then TJ(lH, CFrame.new(-0.5,-1,0)*CFrame.Angles(math.rad(-75),0,math.rad(-35)), 0.1, "back") end
        -- tangan kanan menyentuh tanah
        if rS then TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(70),0,math.rad(-60)), 0.1, "back") end
        -- tangan kiri ke belakang/atas
        if lS then TJ(lS, CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(-40),0,math.rad(20)), 0.1) end
        -- badan condong ke depan
        if rJ then TJ(rJ, CFrame.new(0,-0.4,0)*CFrame.Angles(math.rad(-35),0,0), 0.1) end
        -- kepala lurus ke depan
        if nk then TJ(nk, CFrame.new(0,1,0)*CFrame.Angles(math.rad(30),0,0), 0.1) end

        task.wait(1.0)
        ResetJoints(0.3)
    end)
end

local function MakeCrater(pos)
    -- retakan tanah bundaran besar
    local crater = Instance.new("Part")
    crater.Size      = Vector3.new(10,0.5,10)
    crater.Shape     = Enum.PartType.Cylinder
    crater.Color     = Color3.fromRGB(50,40,35)
    crater.Material  = Enum.Material.SmoothPlastic
    crater.CanCollide= false; crater.Anchored=true
    crater.CFrame    = CFrame.new(pos)*CFrame.Angles(0,0,math.pi/2)
    crater.Parent    = workspace
    Debris:AddItem(crater,5)

    for i=1,2 do
        local ring = Instance.new("Part")
        ring.Size      = Vector3.new(1,0.3,1)
        ring.Shape     = Enum.PartType.Cylinder
        ring.Color     = Color3.fromRGB(80,65,55)
        ring.Material  = Enum.Material.SmoothPlastic
        ring.CanCollide= false; ring.Anchored=true
        ring.CFrame    = CFrame.new(pos+Vector3.new(0,0.3,0))*CFrame.Angles(0,0,math.pi/2)
        ring.Parent    = workspace
        TweenService:Create(ring, TweenInfo.new(0.5+i*0.2), {
            Size = Vector3.new(1,0.15,1)*(14+i*7),
            Transparency = 1,
        }):Play()
        Debris:AddItem(ring, 0.7+i*0.2)
    end

    -- kamera getar
    task.spawn(function()
        for _ = 1, 12 do
            Camera.CFrame = Camera.CFrame
                * CFrame.new(math.random(-2,2)*0.1, math.random(-2,2)*0.1, 0)
            task.wait(0.04)
        end
    end)
end

local function StartCharge()
    if S.Charging or S.Locked then return end
    S.Charging   = true
    S.ChargeLocked = true
    S.Locked     = true
    S.ChargeVal  = 0

    WindEffect(true)

    chargeConn2 = RunService.Heartbeat:Connect(function(dt)
        if not S.Charging then chargeConn2:Disconnect() return end
        S.ChargeVal = math.min(S.ChargeVal + dt/1.8, 1)
        if ChargeBar then
            ChargeBar.Size = UDim2.new(S.ChargeVal, 0, 1, 0)
            ChargeBar.BackgroundColor3 = S.ChargeVal < 0.5
                and Color3.fromRGB(50,180,50)
                or  Color3.fromRGB(220,60,60)
        end

        -- pose ancang-ancang
        local q = S.ChargeVal
        local rH = GetJoint("RightHip")      or GetJoint("Right Hip")
        local lH = GetJoint("LeftHip")       or GetJoint("Left Hip")
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
        local rJ = GetJoint("RootJoint")     or GetJoint("Root")
        local nk = GetJoint("Neck")

        -- lutut menekuk dalam
        if rH then rH.C0 = CFrame.new(0.5,-1+q*0.35,0)*CFrame.Angles(math.rad(-55)*q,0,math.rad(10)) end
        if lH then lH.C0 = CFrame.new(-0.5,-1+q*0.35,0)*CFrame.Angles(math.rad(-55)*q,0,math.rad(-10)) end
        -- tangan di bawah
        if rS then rS.C0 = CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(50)*q,0,math.rad(-15)) end
        if lS then lS.C0 = CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(50)*q,0,math.rad(15)) end
        -- badan condong sedikit ke depan
        if rJ then rJ.C0 = CFrame.new(0,-q*0.4,0)*CFrame.Angles(math.rad(-18)*q,0,0) end
        -- kepala lurus ke depan
        if nk then nk.C0 = CFrame.new(0,1,0)*CFrame.Angles(math.rad(18)*q,0,0) end
    end)
end

local function ReleaseCharge()
    if not S.Charging then return end
    S.Charging    = false
    S.ChargeLocked = false
    S.Locked      = false
    if chargeConn2 then chargeConn2:Disconnect() chargeConn2=nil end

    local cv = S.ChargeVal
    local upF = 55 + cv*230
    local fwF = cv * 85

    local bv5 = Instance.new("BodyVelocity")
    bv5.Velocity = Vector3.new(0,upF,0) + Camera.CFrame.LookVector*fwF
    bv5.MaxForce = Vector3.new(1e5,1e5,1e5)
    bv5.Parent   = HumRP
    Debris:AddItem(bv5, 0.4)

    if cv >= 0.48 then
        -- landing detection
        local lc
        lc = Hum.StateChanged:Connect(function(_, new)
            if new == Enum.HumanoidStateType.Landed then
                lc:Disconnect()
                MakeCrater(HumRP.Position - Vector3.new(0,3,0))
                SpiderLandPose()
            end
        end)
    end

    if ChargeBar then
        ChargeBar.Size = UDim2.new(0,0,1,0)
        ChargeBar.BackgroundColor3 = Color3.fromRGB(50,180,50)
    end
    S.ChargeVal = 0
    -- phone animation di udara kalau lompat tinggi
    if cv >= 0.6 then
        task.spawn(function()
            task.wait(0.4)
            if not Hum:GetState() == Enum.HumanoidStateType.Freefall then return end
            PhoneAirAnim()
        end)
    end
end

-- ══════════════════════════════════════════════════════════════
--                      SLINGSHOT
-- ══════════════════════════════════════════════════════════════
local slingSA0, slingSA1, slingSA2, slingSA3
local slingshotConn

local function StartSlingshot()
    if S.Slingshotting or S.Locked then return end

    -- cari 2 objek fisik di kiri dan kanan depan
    local origin = HumRP.Position + Vector3.new(0,1.5,0)
    local camFwd = Camera.CFrame.LookVector
    local camRgt = Camera.CFrame.RightVector

    local rL = RC(origin, (camFwd - camRgt*0.6).Unit*120)
    local rR = RC(origin, (camFwd + camRgt*0.6).Unit*120)

    if not rL or not rR then return end
    -- pastikan tidak di udara kosong
    if not rL.Instance or not rR.Instance then return end

    S.Slingshotting = true

    PlaySFX(WEB_SHOOT_ID, 0.9)
    task.wait(0.05)
    PlaySFX(WEB_SHOOT_ID, 0.9)

    local hL = rL.Position; local hR = rR.Position
    slingSA0 = MkAttach(origin)
    slingSA1 = MkAttach(hL)
    slingSA2 = MkAttach(origin)
    slingSA3 = MkAttach(hR)
    CreateWebBeam(slingSA0, slingSA1, 999)
    CreateWebBeam(slingSA2, slingSA3, 999)
    SpawnWebPattern(hL, rL.Normal)
    SpawnWebPattern(hR, rR.Normal)

    -- tension shake layar
    task.spawn(function()
        local t=0
        while S.Slingshotting do
            t=t+0.016
            Camera.CFrame = Camera.CFrame
                * CFrame.new(math.sin(t*35)*0.03, math.cos(t*35)*0.03, 0)
            task.wait(0.016)
        end
    end)

    -- efek angin di tangan
    task.spawn(function()
        while S.Slingshotting do
            SpawnWindLines(4, 0.3)
            task.wait(0.1)
        end
    end)

    -- pose slingshot: kedua tangan ke kiri-kanan
    task.spawn(function()
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
        local rJ = GetJoint("RootJoint")     or GetJoint("Root")
        if rS then TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(20),0,math.rad(-80)), 0.15, "back") end
        if lS then TJ(lS, CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(20),0,math.rad(80)), 0.15, "back") end
        if rJ then TJ(rJ, CFrame.new(0,0,0)*CFrame.Angles(math.rad(-15),0,0), 0.15) end
    end)
end

local function ReleaseSlingshot()
    if not S.Slingshotting then return end
    S.Slingshotting = false

    for _, a in pairs({slingSA0,slingSA1,slingSA2,slingSA3}) do
        if a and a.Parent then Debris:AddItem(a,0.3) end
    end

    -- lontarkan ke depan lintasan agak rendah
    local bv6 = Instance.new("BodyVelocity")
    bv6.Velocity = Camera.CFrame.LookVector * 180 + Vector3.new(0,22,0)
    bv6.MaxForce = Vector3.new(1e5,1e5,1e5)
    bv6.Parent   = HumRP
    Debris:AddItem(bv6, 0.45)

    SetSpeedBlur(0.7)
    SpawnWindLines(28, 0.8)

    -- landing → pose Spider-Man (bukan crater)
    local lc2
    lc2 = Hum.StateChanged:Connect(function(_, new)
        if new == Enum.HumanoidStateType.Landed then
            lc2:Disconnect()
            SetSpeedBlur(0)
            SpiderLandPose()
        end
    end)

    task.delay(1, function() SetSpeedBlur(0) end)
end

-- ══════════════════════════════════════════════════════════════
--              WEB WINGS GLIDER + FREEFALL
-- ══════════════════════════════════════════════════════════════
local wingParts = {}
local wingConn

local function BuildWings()
    for _, p in pairs(wingParts) do if p and p.Parent then p:Destroy() end end
    wingParts = {}
    if not Char then return end
    local torso = Char:FindFirstChild("UpperTorso") or Char:FindFirstChild("Torso")
    if not torso then return end

    -- 2 sayap (kiri kanan)
    for side = -1, 1, 2 do
        local wing = Instance.new("Part")
        wing.Name     = "WebWing"
        wing.Size     = Vector3.new(0.1, 2.5, 3.5)
        wing.Color    = Color3.fromRGB(220,225,235)
        wing.Material = Enum.Material.SmoothPlastic
        wing.Transparency = 0.35
        wing.CanCollide = false
        wing.Parent   = workspace
        local weld = Instance.new("WeldConstraint")
        weld.Part0 = wing; weld.Part1 = torso; weld.Parent = wing
        wing.CFrame = torso.CFrame * CFrame.new(side*2, 0, 0.5)
            * CFrame.Angles(0, math.rad(side*35), math.rad(side*25))

        -- beam jaring di sayap
        local wa0 = Instance.new("Attachment")
        wa0.Position = Vector3.new(-1.5, 0, 0); wa0.Parent = wing
        local wa1 = Instance.new("Attachment")
        wa1.Position = Vector3.new(1.5, 0, 0); wa1.Parent = wing
        local wb = Instance.new("Beam")
        wb.Attachment0 = wa0; wb.Attachment1 = wa1
        wb.Color = ColorSequence.new(Color3.fromRGB(200,210,225))
        wb.Width0 = 0.06; wb.Width1 = 0.06
        wb.FaceCamera = false; wb.Segments = 4
        wb.Parent = wing

        table.insert(wingParts, wing)
    end
end

local glideConn
local function EnableGlide(on)
    S.Gliding = on
    if on then
        BuildWings()
        -- tahan udara
        local glideBV = Instance.new("BodyVelocity")
        glideBV.MaxForce = Vector3.new(0, 3e4, 0)
        glideBV.Parent   = HumRP

        glideConn = RunService.Heartbeat:Connect(function(dt)
            if not S.Gliding then
                glideBV:Destroy()
                for _, p in pairs(wingParts) do if p and p.Parent then p:Destroy() end end
                wingParts = {}
                if glideConn then glideConn:Disconnect() end
                return
            end
            -- slow fall
            local vy = HumRP.AssemblyLinearVelocity.Y
            glideBV.Velocity = Vector3.new(0, math.max(vy, -8), 0)

            -- freefall pose: tangan dan kaki lebar
            local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
            local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
            local rH = GetJoint("RightHip")      or GetJoint("Right Hip")
            local lH = GetJoint("LeftHip")       or GetJoint("Left Hip")
            if rS then rS.C0 = CFrame.new(1.5,0.5,0)*CFrame.Angles(0,0,math.rad(-75)) end
            if lS then lS.C0 = CFrame.new(-1.5,0.5,0)*CFrame.Angles(0,0,math.rad(75)) end
            if rH then rH.C0 = CFrame.new(0.5,-1,0)*CFrame.Angles(0,0,math.rad(28)) end
            if lH then lH.C0 = CFrame.new(-0.5,-1,0)*CFrame.Angles(0,0,math.rad(-28)) end

            -- hembusan angin
            SpawnWindLines(2, 0.3)
        end)
    else
        S.Gliding = false
    end
end

-- ══════════════════════════════════════════════════════════════
--              PHONE AIR ANIMATION
-- ══════════════════════════════════════════════════════════════
local phonePart

local function PhoneAirAnim()
    if S.PlayingPhone then return end
    S.PlayingPhone = true

    -- spawn HP 3D
    phonePart = Instance.new("Part")
    phonePart.Size     = Vector3.new(0.4,0.8,0.08)
    phonePart.Color    = Color3.fromRGB(20,20,22)
    phonePart.Material = Enum.Material.SmoothPlastic
    phonePart.CanCollide = false
    phonePart.Parent   = workspace

    local phoneWeld = Instance.new("WeldConstraint")
    phoneWeld.Part0  = phonePart
    phoneWeld.Part1  = HumRP
    phoneWeld.Parent = phonePart
    phonePart.CFrame = HumRP.CFrame * CFrame.new(0.5, 0.2, 0.3)

    -- layar HP
    local screen = Instance.new("Part")
    screen.Size      = Vector3.new(0.34,0.68,0.01)
    screen.Color     = Color3.fromRGB(100,160,255)
    screen.Material  = Enum.Material.Neon
    screen.CanCollide= false
    screen.Parent    = workspace
    local sw = Instance.new("WeldConstraint")
    sw.Part0=screen; sw.Part1=phonePart; sw.Parent=screen
    screen.CFrame = phonePart.CFrame * CFrame.new(0,0,-0.05)

    -- pose terlentang bermain HP
    task.spawn(function()
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
        local rH = GetJoint("RightHip")      or GetJoint("Right Hip")
        local lH = GetJoint("LeftHip")       or GetJoint("Left Hip")
        local rJ = GetJoint("RootJoint")     or GetJoint("Root")

        if rS then TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(-20),0,0), 0.3) end
        if lS then TJ(lS, CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(-40),0,0), 0.3) end
        if rH then TJ(rH, CFrame.new(0.5,-1,0)*CFrame.Angles(math.rad(15),0,0), 0.3) end
        if lH then TJ(lH, CFrame.new(-0.5,-1,0)*CFrame.Angles(math.rad(15),0,0), 0.3) end
        if rJ then TJ(rJ, CFrame.new(0,0,0)*CFrame.Angles(math.rad(-45),0,0), 0.3) end
    end)

    -- cek dekat tanah → simpan HP
    local landWatcher
    landWatcher = RunService.Heartbeat:Connect(function()
        if not S.PlayingPhone then
            landWatcher:Disconnect(); return
        end
        local gr = RC(HumRP.Position, Vector3.new(0,-20,0))
        if gr and (HumRP.Position.Y - gr.Position.Y) < 18 then
            landWatcher:Disconnect()
            -- simpan HP
            if phonePart and phonePart.Parent then
                TweenService:Create(phonePart, TweenInfo.new(0.3), {Size=Vector3.new(0,0,0)}):Play()
                Debris:AddItem(phonePart, 0.3)
                Debris:AddItem(screen, 0.3)
            end
            S.PlayingPhone = false
            ResetJoints(0.3)
        end
    end)
end

-- ══════════════════════════════════════════════════════════════
--              IRON SPIDER (4 PROSTETIK KUNING)
-- ══════════════════════════════════════════════════════════════
local IronLegs = {}
local ironAutoConn
local ironPhase = 0

local function BuildIronLegs()
    for _, l in pairs(IronLegs) do
        for _, p in pairs(l) do if p and p.Parent then p:Destroy() end end
    end
    IronLegs = {}
    if not Char then return end
    local torso = Char:FindFirstChild("UpperTorso") or Char:FindFirstChild("Torso")
    if not torso then return end

    local IRON_COLOR = Color3.fromRGB(230,185,0) -- kuning metalik

    local legDefs = {
        {ox=0.6,  oy=0.3,  oz=-0.5, type="top"},
        {ox=-0.6, oy=0.3,  oz=-0.5, type="top"},
        {ox=0.6,  oy=-0.3, oz=-0.5, type="bot"},
        {ox=-0.6, oy=-0.3, oz=-0.5, type="bot"},
    }

    for i, def in ipairs(legDefs) do
        local segs = {}
        for s = 1, 4 do
            local seg = Instance.new("Part")
            seg.Size     = Vector3.new(0.14, 0.14, 0.7)
            seg.Color    = IRON_COLOR
            seg.Material = Enum.Material.Metal
            seg.CanCollide = false
            seg.Parent   = workspace
            table.insert(segs, seg)
        end
        -- joint ball
        local ball = Instance.new("Part")
        ball.Size  = Vector3.new(0.2,0.2,0.2)
        ball.Shape = Enum.PartType.Ball
        ball.Color = Color3.fromRGB(200,160,0)
        ball.Material = Enum.Material.Metal
        ball.CanCollide = false
        ball.Parent = workspace

        -- perisai energi (kaki bawah saja)
        local shield
        if def.type == "bot" then
            shield = Instance.new("Part")
            shield.Size      = Vector3.new(2.5,2.5,0.1)
            shield.Color     = Color3.fromRGB(100,180,255)
            shield.Material  = Enum.Material.Neon
            shield.CanCollide= false
            shield.Transparency = 0.75
            shield.Parent    = workspace
        end

        IronLegs[i] = {segs=segs, ball=ball, shield=shield, def=def, footPos=Vector3.zero, lerpFoot=Vector3.zero}
    end
end

local function UpdateIronLegs(dt)
    if not S.IronLegsActive then return end
    local torso = Char and (Char:FindFirstChild("UpperTorso") or Char:FindFirstChild("Torso"))
    if not torso then return end

    ironPhase = ironPhase + dt

    local vel = HumRP.AssemblyLinearVelocity
    local speed = Vector3.new(vel.X,0,vel.Z).Magnitude

    for i, leg in ipairs(IronLegs) do
        local def = leg.def
        local rootOffset = torso.CFrame * CFrame.new(def.ox, def.oy, def.oz)
        local rootPos = Vector3.new(rootOffset.X, rootOffset.Y, rootOffset.Z)

        -- target kaki
        local footIdeal = rootPos + Vector3.new(def.ox, -3, def.oz) * 0.8
        local gr = RC(footIdeal + Vector3.new(0,3,0), Vector3.new(0,-6,0))
        if gr then footIdeal = gr.Position end

        -- langkah bergantian
        local stepInt = math.max(0.3, 0.55 - speed*0.015)
        if not leg.stepTimer then leg.stepTimer = i*0.22 end
        leg.stepTimer = leg.stepTimer + dt
        if leg.stepTimer >= stepInt then
            leg.stepTimer = 0
            leg.footPos = footIdeal
        end

        leg.lerpFoot = leg.lerpFoot + (leg.footPos - leg.lerpFoot) * math.min(dt*7,1)

        -- posisikan segmen (simple chain)
        local segCount = #leg.segs
        for s = 1, segCount do
            local alpha = (s-1)/(segCount)
            local pos = rootPos:Lerp(leg.lerpFoot, alpha)
            local nxt = rootPos:Lerp(leg.lerpFoot, (s)/(segCount))
            if leg.segs[s] then
                leg.segs[s].CFrame = CFrame.new(pos, nxt)
                    * CFrame.Angles(0,math.pi/2,0)
            end
        end

        if leg.ball then leg.ball.CFrame = CFrame.new(leg.lerpFoot) end

        -- perisai shield ikut kaki bawah
        if leg.shield then
            leg.shield.CFrame = CFrame.new(leg.lerpFoot + Vector3.new(0,1.5,1.2))
        end
    end
end

-- auto-walk iron legs (phone + iron legs jalan)
local autoWalkConn
local function StartAutoWalk()
    if autoWalkConn then return end
    autoWalkConn = RunService.Heartbeat:Connect(function()
        if not Char or not HumRP then return end
        local vel = HumRP.AssemblyLinearVelocity
        local speed = Vector3.new(vel.X,0,vel.Z).Magnitude
        if speed > 2 and not S.PlayingPhone then
            -- karakter main HP, iron legs jalan
            task.spawn(function() PhoneAirAnim() end)
        elseif speed < 1 and S.PlayingPhone then
            S.PlayingPhone = false
        end
    end)
end

-- ══════════════════════════════════════════════════════════════
--              SPIDER-SENSE (ESP)
-- ══════════════════════════════════════════════════════════════
local ESPHighlights = {}
local ESPBillboards = {}

local function RebuildESP()
    -- bersihkan
    for _, h in pairs(ESPHighlights) do if h and h.Parent then h:Destroy() end end
    for _, b in pairs(ESPBillboards) do if b and b.Parent then b:Destroy() end end
    ESPHighlights = {}; ESPBillboards = {}

    if not S.ESPActive then return end

    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= LP and plr.Character then
            local hl = Instance.new("Highlight")
            hl.FillColor    = Color3.fromRGB(255,220,0)
            hl.OutlineColor = Color3.fromRGB(255,255,255)
            hl.FillTransparency = 0.55
            hl.DepthMode    = Enum.HighlightDepthMode.AlwaysOnTop
            hl.Parent       = plr.Character
            ESPHighlights[plr.Name] = hl

            -- billboard info
            local head = plr.Character:FindFirstChild("Head")
            if head then
                local bb = Instance.new("BillboardGui")
                bb.Size         = UDim2.new(0,100,0,42)
                bb.StudsOffset  = Vector3.new(0,2.5,0)
                bb.AlwaysOnTop  = true
                bb.Parent       = head

                local bg = Instance.new("Frame")
                bg.Size = UDim2.new(1,0,1,0)
                bg.BackgroundColor3 = Color3.fromRGB(8,8,10)
                bg.BackgroundTransparency = 0.3
                bg.BorderSizePixel = 0
                bg.Parent = bb
                local corner = Instance.new("UICorner")
                corner.CornerRadius = UDim.new(0,5)
                corner.Parent = bg

                local lbl = Instance.new("TextLabel")
                lbl.Size = UDim2.new(1,0,1,0)
                lbl.BackgroundTransparency = 1
                lbl.TextSize = 11
                lbl.Font = Enum.Font.GothamBold
                lbl.TextColor3 = Color3.fromRGB(255,220,50)
                lbl.TextXAlignment = Enum.TextXAlignment.Center
                lbl.Parent = bg
                lbl.Name = "ESPLabel"

                ESPBillboards[plr.Name] = {bb=bb, lbl=lbl, plr=plr}
            end
        end
    end
end

-- update ESP info
RunService.Heartbeat:Connect(function()
    if not S.ESPActive then return end
    for _, data in pairs(ESPBillboards) do
        local plr = data.plr
        if plr and plr.Character then
            local h = plr.Character:FindFirstChildOfClass("Humanoid")
            local root = plr.Character:FindFirstChild("HumanoidRootPart")
            if h and root and HumRP then
                local hp   = math.floor(h.Health/h.MaxHealth*100)
                local dist = math.floor((HumRP.Position-root.Position).Magnitude)
                data.lbl.Text = plr.Name.."\nHP:"..hp.."% | "..dist.."st"
            end
        end
    end
end)

Players.PlayerAdded:Connect(function(plr)
    plr.CharacterAdded:Connect(function()
        task.wait(1)
        RebuildESP()
    end)
end)
Players.PlayerRemoving:Connect(function(plr)
    if ESPHighlights[plr.Name] and ESPHighlights[plr.Name].Parent then
        ESPHighlights[plr.Name]:Destroy()
    end
    if ESPBillboards[plr.Name] then
        ESPBillboards[plr.Name].bb:Destroy()
    end
    ESPHighlights[plr.Name] = nil
    ESPBillboards[plr.Name] = nil
end)

-- ══════════════════════════════════════════════════════════════
--              SHIFT LOCK + CROSSHAIR
-- ══════════════════════════════════════════════════════════════
local ShiftLockGui, CrosshairGui

do
    local sg2 = Instance.new("ScreenGui")
    sg2.Name="CrosshairGUI"; sg2.ResetOnSpawn=false; sg2.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
    sg2.Parent = PGui

    -- crosshair: bingkai persegi panjang gepeng
    local w,h = 32,10
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0,w,0,h)
    frame.Position = UDim2.new(0.5,-w/2,0.5,-h/2)
    frame.BackgroundTransparency = 1
    frame.BorderSizePixel = 0
    frame.Parent = sg2

    -- 4 sisi bingkai
    for _, def in ipairs({
        {UDim2.new(1,0,0,1), UDim2.new(0,0,0,0)},      -- atas
        {UDim2.new(1,0,0,1), UDim2.new(0,0,1,-1)},     -- bawah
        {UDim2.new(0,1,1,0), UDim2.new(0,0,0,0)},      -- kiri
        {UDim2.new(0,1,1,0), UDim2.new(1,-1,0,0)},     -- kanan
    }) do
        local line = Instance.new("Frame")
        line.Size = def[1]; line.Position = def[2]
        line.BackgroundColor3 = Color3.fromRGB(240,240,240)
        line.BorderSizePixel = 0
        line.Parent = frame
    end

    -- titik putih tengah
    local dot2 = Instance.new("Frame")
    dot2.Size = UDim2.new(0,3,0,3)
    dot2.Position = UDim2.new(0.5,-1.5,0.5,-1.5)
    dot2.BackgroundColor3 = Color3.fromRGB(255,255,255)
    dot2.BorderSizePixel = 0
    dot2.Parent = frame
    local corner2 = Instance.new("UICorner")
    corner2.CornerRadius = UDim.new(1,0)
    corner2.Parent = dot2

    CrosshairGui = frame
end

-- Shift Lock toggle
local function ToggleShiftLock()
    S.ShiftLock = not S.ShiftLock
    LP.DevEnableMouseLock = S.ShiftLock
    if CrosshairGui then
        CrosshairGui.Visible = S.ShiftLock
    end
end

-- ══════════════════════════════════════════════════════════════
--              IDLE / FALL POSE OVERRIDES
-- ══════════════════════════════════════════════════════════════
local idleConn

local function OverrideIdle()
    idleConn = RunService.Heartbeat:Connect(function()
        if not Char or not Hum then return end
        if S.Swinging or S.Zipping or S.WallCrawl or S.Charging or S.Slingshotting then return end

        local state = Hum:GetState()
        if state == Enum.HumanoidStateType.Freefall then
            -- fall pose: tangan sedikit ke bawah
            local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
            local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
            if rS then rS.C0 = rS.C0:Lerp(CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(15),0,math.rad(-25)), 0.08) end
            if lS then lS.C0 = lS.C0:Lerp(CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(15),0,math.rad(25)), 0.08) end
        end
    end)
end

-- ══════════════════════════════════════════════════════════════
--              ADVANCED SUIT COSTUME
-- ══════════════════════════════════════════════════════════════
local costumeAdded = false

local function ApplyCostume()
    if not Char then return end
    costumeAdded = true

    -- warna dasar merah-biru
    local partColors = {
        Head          = Color3.fromRGB(180,20,20),
        Torso         = Color3.fromRGB(20,40,160),
        ["Left Arm"]  = Color3.fromRGB(180,20,20),
        ["Right Arm"] = Color3.fromRGB(180,20,20),
        ["Left Leg"]  = Color3.fromRGB(20,40,160),
        ["Right Leg"] = Color3.fromRGB(20,40,160),
        -- R15
        UpperTorso    = Color3.fromRGB(20,40,160),
        LowerTorso    = Color3.fromRGB(20,40,160),
        LeftUpperArm  = Color3.fromRGB(180,20,20),
        RightUpperArm = Color3.fromRGB(180,20,20),
        LeftLowerArm  = Color3.fromRGB(180,20,20),
        RightLowerArm = Color3.fromRGB(180,20,20),
        LeftHand      = Color3.fromRGB(220,220,235),
        RightHand     = Color3.fromRGB(220,220,235),
        LeftUpperLeg  = Color3.fromRGB(20,40,160),
        RightUpperLeg = Color3.fromRGB(20,40,160),
        LeftLowerLeg  = Color3.fromRGB(180,20,20),
        RightLowerLeg = Color3.fromRGB(180,20,20),
        LeftFoot      = Color3.fromRGB(180,20,20),
        RightFoot     = Color3.fromRGB(180,20,20),
    }

    for name, col in pairs(partColors) do
        local p = Char:FindFirstChild(name)
        if p and p:IsA("BasePart") then
            p.Color = col
            p.Material = Enum.Material.SmoothPlastic
        end
    end

    -- topeng: face decal pola jaring
    local head = Char:FindFirstChild("Head")
    if head then
        for _, d in pairs(head:GetChildren()) do if d:IsA("Decal") then d:Destroy() end end
        -- lensa putih menyipit
        local eye1 = Instance.new("Decal")
        eye1.Texture = "rbxassetid://48474294"
        eye1.Color3  = Color3.fromRGB(220,220,230)
        eye1.Face    = Enum.NormalId.Front
        eye1.Parent  = head
    end

    -- panel biru sisi badan
    local torso = Char:FindFirstChild("UpperTorso") or Char:FindFirstChild("Torso")
    if torso then
        for side = -1, 1, 2 do
            local panel = Instance.new("Part")
            panel.Size     = Vector3.new(0.15, 1.6, 0.6)
            panel.Color    = Color3.fromRGB(15,30,140)
            panel.Material = Enum.Material.SmoothPlastic
            panel.CanCollide = false
            panel.Parent   = workspace
            local pw = Instance.new("WeldConstraint")
            pw.Part0=panel; pw.Part1=torso; pw.Parent=panel
            panel.CFrame = torso.CFrame * CFrame.new(side*0.9, 0, 0)
        end
    end

    -- emblem laba-laba dada (Part putih)
    if torso then
        local spider = Instance.new("Part")
        spider.Size     = Vector3.new(0.6, 0.9, 0.08)
        spider.Color    = Color3.fromRGB(230,230,235)
        spider.Material = Enum.Material.SmoothPlastic
        spider.CanCollide = false
        spider.Parent   = workspace
        local sw2 = Instance.new("WeldConstraint")
        sw2.Part0=spider; sw2.Part1=torso; sw2.Parent=spider
        spider.CFrame = torso.CFrame * CFrame.new(0,0.2,-0.55)

        local decalS = Instance.new("Decal")
        decalS.Texture = "rbxassetid://241685484" -- spider emblem
        decalS.Face    = Enum.NormalId.Front
        decalS.Parent  = spider
    end

    -- web-shooter pergelangan
    local wristNames = {"RightHand","LeftHand","Right Arm","Left Arm"}
    for _, wn in ipairs(wristNames) do
        local wrist = Char:FindFirstChild(wn)
        if wrist and wrist:IsA("BasePart") then
            local ws = Instance.new("Part")
            ws.Size     = Vector3.new(0.35,0.18,0.5)
            ws.Color    = Color3.fromRGB(180,180,185)
            ws.Material = Enum.Material.Metal
            ws.CanCollide = false
            ws.Parent   = workspace
            local wsw = Instance.new("WeldConstraint")
            wsw.Part0=ws; wsw.Part1=wrist; wsw.Parent=ws
            ws.CFrame = wrist.CFrame * CFrame.new(0,0.3,0)
            break -- hanya 1 untuk performa
        end
    end

    -- pelindung buku jari putih
    for _, hn in ipairs({"LeftHand","RightHand"}) do
        local hand = Char:FindFirstChild(hn)
        if hand then
            local knuckle = Instance.new("Part")
            knuckle.Size     = Vector3.new(0.5,0.12,0.4)
            knuckle.Color    = Color3.fromRGB(220,220,230)
            knuckle.Material = Enum.Material.SmoothPlastic
            knuckle.CanCollide = false
            knuckle.Parent   = workspace
            local kw = Instance.new("WeldConstraint")
            kw.Part0=knuckle; kw.Part1=hand; kw.Parent=knuckle
            knuckle.CFrame = hand.CFrame * CFrame.new(0,-0.12,0.15)
        end
    end
end

-- ══════════════════════════════════════════════════════════════
--                       HUD / UI
-- ══════════════════════════════════════════════════════════════
if PGui:FindFirstChild("SpiderHUD") then PGui:FindFirstChild("SpiderHUD"):Destroy() end

local SG = Instance.new("ScreenGui")
SG.Name="SpiderHUD"; SG.ResetOnSpawn=false
SG.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
SG.Parent=PGui

-- charge bar
local chargeBarBG = Instance.new("Frame")
chargeBarBG.Size = UDim2.new(0,220,0,10)
chargeBarBG.Position = UDim2.new(0.5,-110,0,10)
chargeBarBG.BackgroundColor3 = Color3.fromRGB(20,20,25)
chargeBarBG.BorderSizePixel = 0
chargeBarBG.Parent = SG
local corner3 = Instance.new("UICorner")
corner3.CornerRadius = UDim.new(0,5)
corner3.Parent = chargeBarBG

ChargeBar = Instance.new("Frame")
ChargeBar.Size = UDim2.new(0,0,1,0)
ChargeBar.BackgroundColor3 = Color3.fromRGB(50,180,50)
ChargeBar.BorderSizePixel = 0
ChargeBar.Parent = chargeBarBG
local corner4 = Instance.new("UICorner")
corner4.CornerRadius = UDim.new(0,5)
corner4.Parent = ChargeBar

local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(0,220,0,18)
statusLbl.Position = UDim2.new(0.5,-110,0,22)
statusLbl.BackgroundTransparency = 1
statusLbl.Text = "SPIDER-MAN | ADVANCED SUIT"
statusLbl.TextColor3 = Color3.fromRGB(220,220,235)
statusLbl.TextSize = 11
statusLbl.Font = Enum.Font.GothamBold
statusLbl.Parent = SG

-- button factory
local function MkBtn(icon, label, pos, sz, cbDown, cbUp)
    local btn = Instance.new("TextButton")
    btn.Size     = sz or UDim2.new(0,70,0,70)
    btn.Position = pos
    btn.BackgroundColor3 = Color3.fromRGB(8,8,12)
    btn.BackgroundTransparency = 0.22
    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    btn.Text = ""; btn.Parent = SG

    local stroke2 = Instance.new("UIStroke")
    stroke2.Color = Color3.fromRGB(60,80,160)
    stroke2.Thickness = 1.4
    stroke2.Parent = btn

    local corner5 = Instance.new("UICorner")
    corner5.CornerRadius = UDim.new(0,12)
    corner5.Parent = btn

    -- ikon
    local iconLbl = Instance.new("TextLabel")
    iconLbl.Size = UDim2.new(1,0,0,36)
    iconLbl.Position = UDim2.new(0,0,0,5)
    iconLbl.BackgroundTransparency = 1
    iconLbl.Text = icon; iconLbl.TextSize = 24
    iconLbl.TextColor3 = Color3.fromRGB(180,200,255)
    iconLbl.Font = Enum.Font.GothamBold
    iconLbl.Parent = btn

    -- label
    local lbl2 = Instance.new("TextLabel")
    lbl2.Size = UDim2.new(1,0,0,16)
    lbl2.Position = UDim2.new(0,0,1,-18)
    lbl2.BackgroundTransparency = 1
    lbl2.Text = label; lbl2.TextSize = 9
    lbl2.TextColor3 = Color3.fromRGB(140,150,190)
    lbl2.Font = Enum.Font.Gotham
    lbl2.Parent = btn

    btn.MouseButton1Down:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.1), {BackgroundColor3=Color3.fromRGB(20,30,70)}):Play()
        if cbDown then cbDown() end
    end)
    btn.MouseButton1Up:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.1), {BackgroundColor3=Color3.fromRGB(8,8,12)}):Play()
        if cbUp then cbUp() end
    end)

    -- mobile touch
    if cbDown then
        btn.TouchLongPress:Connect(cbDown)
    end
    if cbUp then
        btn.TouchEnded:Connect(cbUp)
    end

    return btn
end

local sz2 = UDim2.new(0,70,0,70)
local pad2 = 18

-- BAWAH TENGAH: AYUN, ZIP, LOMPAT, SLINGSHOT, GLIDE
MkBtn("◇","AYUN",   UDim2.new(0.5,-180,1,-pad2-70), sz2, StartSwing,     StopSwing)
MkBtn("→","ZIP",    UDim2.new(0.5,-105,1,-pad2-70), sz2, StartZip,        ReleaseZip)
MkBtn("▲","LOMPAT", UDim2.new(0.5,-35, 1,-pad2-70), sz2, StartCharge,     ReleaseCharge)
MkBtn("⟨⟩","SLING", UDim2.new(0.5,40,  1,-pad2-70), sz2, StartSlingshot,  ReleaseSlingshot)
MkBtn("~","GLIDE",  UDim2.new(0.5,115, 1,-pad2-70), sz2,
    function() EnableGlide(true) end,
    function() EnableGlide(false) end
)

-- KIRI TENGAH: WALL CRAWL, ESP
MkBtn("||","CRAWL",    UDim2.new(0,pad2,     0.5,-80), sz2,
    function() EnableWallCrawl(not S.WallCrawl) end, nil)
MkBtn("👁","ESP",      UDim2.new(0,pad2,     0.5,  5), sz2,
    function() S.ESPActive=not S.ESPActive RebuildESP() end, nil)

-- KANAN TENGAH: SHIFT LOCK, IRON LEGS
MkBtn("⊕","SHIFT",    UDim2.new(1,-pad2-70, 0.5,-80), sz2, ToggleShiftLock, nil)
MkBtn("★","IRON",     UDim2.new(1,-pad2-70, 0.5,  5), sz2,
    function() S.IronLegsActive=not S.IronLegsActive end, nil)

-- ══════════════════════════════════════════════════════════════
--                   PC KEYBIND
-- ══════════════════════════════════════════════════════════════
local shooting2 = false
UserInputService.InputBegan:Connect(function(inp, gpe)
    if gpe or S.Locked then return end
    local k = inp.KeyCode
    if k==Enum.KeyCode.E       then StartSwing()
    elseif k==Enum.KeyCode.Q  then StartZip()
    elseif k==Enum.KeyCode.Z  then StartCharge()
    elseif k==Enum.KeyCode.F  then StartSlingshot()
    elseif k==Enum.KeyCode.G  then EnableGlide(not S.Gliding)
    elseif k==Enum.KeyCode.C  then EnableWallCrawl(not S.WallCrawl)
    elseif k==Enum.KeyCode.V  then S.ESPActive=not S.ESPActive RebuildESP()
    elseif k==Enum.KeyCode.LeftShift then ToggleShiftLock()
    elseif k==Enum.KeyCode.X  then S.IronLegsActive=not S.IronLegsActive
    end
end)

UserInputService.InputEnded:Connect(function(inp, gpe)
    local k = inp.KeyCode
    if k==Enum.KeyCode.E       then StopSwing()
    elseif k==Enum.KeyCode.Q  then ReleaseZip()
    elseif k==Enum.KeyCode.Z  then ReleaseCharge()
    elseif k==Enum.KeyCode.F  then ReleaseSlingshot()
    end
end)

-- ══════════════════════════════════════════════════════════════
--                   MAIN LOOP
-- ══════════════════════════════════════════════════════════════
RunService.RenderStepped:Connect(function(dt)
    if not Char or not HumRP then return end
    UpdateIronLegs(dt)
    -- speed blur berdasarkan kecepatan
    if not S.Swinging and not S.Slingshotting and not S.Zipping then
        local spd = HumRP.AssemblyLinearVelocity.Magnitude
        SetSpeedBlur(math.max(0, (spd-80)/60))
    end
end)

-- ══════════════════════════════════════════════════════════════
--                   INIT
-- ══════════════════════════════════════════════════════════════
task.wait(0.5)
ApplyCostume()
BuildIronLegs()
RebuildESP()
StartAutoWalk()
OverrideIdle()
AntiRagdoll and AntiRagdoll()

-- anti ragdoll ulang
if Hum then
    Hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
    Hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
end

print("[SPIDER-MAN ADVANCED SUIT] Loaded | by Ara")
