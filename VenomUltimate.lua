--[[
╔══════════════════════════════════════════════════════════════╗
║          VENOM ULTIMATE SYMBIOTE - SINGLE SCRIPT            ║
║   StarterPlayerScripts | R6 & R15 Compatible               ║
║   Wall Walk | Swing | Web Zip | Tentacles | Grab | HUD     ║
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

local LP     = Players.LocalPlayer
local Mouse  = LP:GetMouse()
local Camera = workspace.CurrentCamera

-- ══════════════════════════════════════════════════════════════
--                    WAIT FOR CHARACTER
-- ══════════════════════════════════════════════════════════════
local Char, Hum, HumRP, Animator, RootJoint
local IsR6 = false

local function InitChar(char)
    Char     = char
    Hum      = char:WaitForChild("Humanoid")
    HumRP    = char:WaitForChild("HumanoidRootPart")
    Animator = Hum:WaitForChild("Animator")
    IsR6     = char:FindFirstChild("Torso") ~= nil
    RootJoint = char:FindFirstChild("HumanoidRootPart"):FindFirstChild("RootJoint")
        or char:FindFirstChild("LowerTorso") and char.LowerTorso:FindFirstChild("Root")
end

InitChar(LP.Character or LP.CharacterAdded:Wait())
LP.CharacterAdded:Connect(InitChar)

-- ══════════════════════════════════════════════════════════════
--                    SOUND IDs
-- ══════════════════════════════════════════════════════════════
local SFX = {
    Thwip1    = "rbxassetid://9114224731",
    Thwip2    = "rbxassetid://4612375233",
    WebHit    = "rbxassetid://169380525",
    Symbiote  = "rbxassetid://5852470908",
    HulkSlam  = "rbxassetid://138186576",
}

local function PlaySound(id, vol, parent)
    local s = Instance.new("Sound")
    s.SoundId  = id
    s.Volume   = vol or 0.85
    s.RollOffMaxDistance = 80
    s.Parent   = parent or HumRP
    s:Play()
    Debris:AddItem(s, 6)
    return s
end

-- ══════════════════════════════════════════════════════════════
--                    COLORS
-- ══════════════════════════════════════════════════════════════
local WEB_COLOR   = Color3.fromRGB(8, 8, 10)
local SYMP_COLOR  = Color3.fromRGB(12, 12, 15)
local CRATER_COL  = Color3.fromRGB(15, 10, 10)

-- ══════════════════════════════════════════════════════════════
--                    STATE
-- ══════════════════════════════════════════════════════════════
local S = {
    WallWalk     = false,
    Inverted     = false,
    IsSwinging   = false,
    IsFrogWall   = false,
    IsZipping    = false,
    IsCharging   = false,
    ChargeVal    = 0,
    IsGrabbing   = false,
    GrabTarget   = nil,
    TentActive   = true,
    WebCooldown  = false,
    SlowCooldown = false,
    IsOnWall     = false,
    IsLanded     = false,
    WasAirborne  = false,
    ActiveConns  = {},
}

-- ══════════════════════════════════════════════════════════════
--                    HELPERS
-- ══════════════════════════════════════════════════════════════
local function GetJoint(name)
    return Char and Char:FindFirstChild(name, true)
end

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
            e = 1 + c3*(a-1)^3 + c1*(a-1)^2
        elseif ease == "elastic" then
            if a==0 or a==1 then e=a
            else e=2^(-10*a)*math.sin((a*10-0.75)*(2*math.pi)/3)+1 end
        else
            e = 1-(1-a)^3
        end
        joint.C0 = start:Lerp(target, math.clamp(e,0,1))
        if a>=1 then c:Disconnect() end
    end)
    task.wait(t)
end

local function ResetJoints()
    local defaults = {
        ["RightShoulder"]   = CFrame.new(1.5,0.5,0),
        ["Right Shoulder"]  = CFrame.new(1.5,0.5,0),
        ["LeftShoulder"]    = CFrame.new(-1.5,0.5,0),
        ["Left Shoulder"]   = CFrame.new(-1.5,0.5,0),
        ["RightHip"]        = CFrame.new(0.5,-1,0),
        ["Right Hip"]       = CFrame.new(0.5,-1,0),
        ["LeftHip"]         = CFrame.new(-0.5,-1,0),
        ["Left Hip"]        = CFrame.new(-0.5,-1,0),
        ["RootJoint"]       = CFrame.new(0,0,0),
        ["Root"]            = CFrame.new(0,0,0),
        ["Neck"]            = CFrame.new(0,1,0),
        ["Waist"]           = CFrame.new(0,0,0),
    }
    for name, cf in pairs(defaults) do
        local j = GetJoint(name)
        if j then
            TweenService:Create(j, TweenInfo.new(0.25), {C0=cf}):Play()
        end
    end
end

-- ══════════════════════════════════════════════════════════════
--              ANTI RAGDOLL
-- ══════════════════════════════════════════════════════════════
local function AntiRagdoll()
    if not Hum then return end
    Hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
    Hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
    Hum.BreakJointsOnDeath = false
end

LP.CharacterAdded:Connect(function(c)
    task.wait(0.1)
    InitChar(c)
    AntiRagdoll()
end)
task.wait(0.2)
AntiRagdoll()

-- ══════════════════════════════════════════════════════════════
--              VENOM SKIN APPLY
-- ══════════════════════════════════════════════════════════════
local function ApplyVenomSkin()
    if not Char then return end
    for _, p in pairs(Char:GetDescendants()) do
        if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
            TweenService:Create(p, TweenInfo.new(0.5), {
                Color = Color3.fromRGB(8,8,12)
            }):Play()
        end
    end
    local head = Char:FindFirstChild("Head")
    if head then
        for _, d in pairs(head:GetChildren()) do
            if d:IsA("Decal") then d:Destroy() end
        end
        local eye = Instance.new("Decal")
        eye.Texture = "rbxassetid://48474294"
        eye.Face    = Enum.NormalId.Front
        eye.Parent  = head
    end
end

-- ══════════════════════════════════════════════════════════════
--              WEB BEAM BUILDER (2 LAYER)
-- ══════════════════════════════════════════════════════════════
local function MakeAttachment(pos, parent)
    local a = Instance.new("Attachment")
    a.WorldPosition = pos
    a.Parent = parent or workspace.Terrain
    return a
end

local function CreateDualWebBeam(a0, a1, dur)
    -- Layer luar tebal
    local outer = Instance.new("Beam")
    outer.Attachment0     = a0
    outer.Attachment1     = a1
    outer.Color           = ColorSequence.new(WEB_COLOR)
    outer.Width0          = 0.22
    outer.Width1          = 0.22
    outer.FaceCamera      = true
    outer.Segments        = 12
    outer.CurveSize0      = 1.8
    outer.CurveSize1      = 1.8
    outer.Transparency    = NumberSequence.new(0)
    outer.Parent          = workspace.Terrain

    -- Layer inti urat
    local inner = Instance.new("Beam")
    inner.Attachment0     = a0
    inner.Attachment1     = a1
    inner.Color           = ColorSequence.new(Color3.fromRGB(30,30,35))
    inner.Width0          = 0.07
    inner.Width1          = 0.07
    inner.FaceCamera      = true
    inner.Segments        = 12
    inner.CurveSize0      = 1.8
    inner.CurveSize1      = 1.8
    inner.Transparency    = NumberSequence.new(0.2)
    inner.Parent          = workspace.Terrain

    if dur then
        Debris:AddItem(a0, dur)
        Debris:AddItem(a1, dur)
        Debris:AddItem(outer, dur)
        Debris:AddItem(inner, dur)
    end

    return outer, inner, a0, a1
end

local function ShootWebTo(targetPos, dur)
    local origin  = HumRP.Position + Vector3.new(0,1,0)
    local a0 = MakeAttachment(origin)
    local a1 = MakeAttachment(targetPos)
    CreateDualWebBeam(a0, a1, dur or 2)
    PlaySound(math.random()<0.5 and SFX.Thwip1 or SFX.Thwip2, 0.8)

    -- animasi tangan shoot
    task.spawn(function()
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        if not rS then return end
        local orig = rS.C0
        TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(-70),math.rad(25),0), 0.07, "back")
        task.wait(0.12)
        TJ(rS, orig, 0.18)
    end)
    return a0, a1
end

-- ══════════════════════════════════════════════════════════════
--         4 TENTAKEL SYMBIOTE (DOC OCK STYLE 2-BONE IK)
-- ══════════════════════════════════════════════════════════════
local Tentacles = {}
local TentacleParts = {}

local function Make2BoneIK(upper, lower, target, bendAxis)
    local lu  = upper.Magnitude
    local ll  = lower.Magnitude
    local lt  = (target - Vector3.new(0,0,0)).Magnitude
    lt = math.clamp(lt, 0.01, lu+ll-0.01)
    local cosKnee = (lu^2 + lt^2 - ll^2) / (2*lu*lt)
    cosKnee = math.clamp(cosKnee, -1, 1)
    local angleKnee = math.acos(cosKnee)
    return angleKnee
end

local TENT_DEFS = {
    {name="FL", offset=CFrame.new( 0.5, -0.3, -0.6)},
    {name="FR", offset=CFrame.new(-0.5, -0.3, -0.6)},
    {name="BL", offset=CFrame.new( 0.5, -0.3,  0.6)},
    {name="BR", offset=CFrame.new(-0.5, -0.3,  0.6)},
}

local function BuildTentacleParts()
    if not Char then return end
    -- bersihkan lama
    for _, t in pairs(TentacleParts) do
        for _, p in pairs(t) do
            if p and p.Parent then p:Destroy() end
        end
    end
    TentacleParts = {}

    local torso = Char:FindFirstChild("UpperTorso") or Char:FindFirstChild("Torso")
    if not torso then return end

    for i, def in ipairs(TENT_DEFS) do
        local parts = {}
        local segCount = 6

        for s = 1, segCount do
            local seg = Instance.new("Part")
            seg.Name         = "Tent_"..def.name.."_"..s
            seg.Size         = Vector3.new(0.18, 0.18, 0.55)
            seg.Color        = Color3.fromRGB(8,8,10)
            seg.Material     = Enum.Material.SmoothPlastic
            seg.CanCollide   = false
            seg.CastShadow   = false
            seg.Anchored     = false
            seg.Parent       = workspace

            -- joint ball di ujung
            if s == segCount then
                local claw = Instance.new("Part")
                claw.Size    = Vector3.new(0.25, 0.25, 0.25)
                claw.Shape   = Enum.PartType.Ball
                claw.Color   = Color3.fromRGB(15,15,18)
                claw.Material = Enum.Material.Metal
                claw.CanCollide = false
                claw.CastShadow = false
                claw.Parent  = workspace
                parts.claw   = claw
            end
            table.insert(parts, seg)
        end

        -- target foot position
        parts.footTarget = torso.Position + def.offset.Position + Vector3.new(0,-3,0)
        parts.lerpFoot   = parts.footTarget
        parts.stepTimer  = i * 0.25
        parts.defOffset  = def.offset
        parts.name       = def.name

        TentacleParts[i] = parts
        Tentacles[i] = parts
    end
end

local tentStep = 0
local function UpdateTentacles(dt)
    if not S.TentActive or S.IsSwinging or S.WallWalk or S.Inverted then
        -- lipat ke punggung
        for i, t in ipairs(TentacleParts) do
            for s, seg in ipairs(t) do
                if type(s)=="number" and seg:IsA("BasePart") then
                    local torso = Char:FindFirstChild("UpperTorso") or Char:FindFirstChild("Torso")
                    if torso then
                        local foldPos = torso.Position + torso.CFrame:VectorToWorldSpace(
                            Vector3.new(t.defOffset.Position.X, 0.3, t.defOffset.Position.Z)
                        )
                        seg.CFrame = CFrame.new(seg.Position:Lerp(foldPos, 0.2))
                    end
                end
            end
        end
        return
    end

    local torso = Char:FindFirstChild("UpperTorso") or Char:FindFirstChild("Torso")
    if not torso then return end

    tentStep = tentStep + dt

    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {Char}
    params.FilterType = Enum.RaycastFilterType.Exclude

    local vel = HumRP.AssemblyLinearVelocity
    local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude

    for i, t in ipairs(TentacleParts) do
        -- hitung target kaki via raycast
        local rootOffset = torso.CFrame * t.defOffset
        local footIdeal  = Vector3.new(rootOffset.X, rootOffset.Y, rootOffset.Z)
            + torso.CFrame.LookVector * (speed * 0.3)

        local rayResult = workspace:Raycast(
            footIdeal + Vector3.new(0,3,0),
            Vector3.new(0,-6,0),
            params
        )
        if rayResult then
            footIdeal = rayResult.Position
        else
            footIdeal = footIdeal + Vector3.new(0,-3,0)
        end

        -- langkah bergantian diagonal
        t.stepTimer = t.stepTimer + dt
        local stepInterval = math.max(0.3, 0.6 - speed*0.02)
        if t.stepTimer >= stepInterval then
            t.stepTimer = 0
            t.footTarget = footIdeal
        end

        -- lerp kaki ke target
        t.lerpFoot = t.lerpFoot + (t.footTarget - t.lerpFoot) * math.min(dt*8, 1)

        -- 2-Bone IK
        local root2D   = Vector3.new(rootOffset.X, rootOffset.Y - 0.5, rootOffset.Z)
        local toFoot   = t.lerpFoot - root2D
        local dist     = toFoot.Magnitude
        local segLen   = dist / 2
        local up       = torso.CFrame.UpVector

        local mid = root2D + toFoot.Unit * segLen
            + up * math.sin(tentStep * 3 + i) * 0.4

        -- render segmen
        local segCount = #t
        for s = 1, segCount do
            if type(s)=="number" and t[s] and t[s]:IsA("BasePart") then
                local alpha = (s-1)/(segCount-1)
                local pos   = root2D:Lerp(mid, alpha*2 <= 1 and alpha*2 or 1)
                              :Lerp(t.lerpFoot, alpha*2 > 1 and (alpha*2-1) or 0)
                local nextAlpha = s / segCount
                local nextPos = root2D:Lerp(mid, nextAlpha*2 <= 1 and nextAlpha*2 or 1)
                               :Lerp(t.lerpFoot, nextAlpha*2 > 1 and (nextAlpha*2-1) or 0)
                t[s].CFrame = CFrame.new(pos, nextPos)
                    * CFrame.Angles(0, math.pi/2, 0)
            end
        end

        -- claw
        if t.claw then
            t.claw.CFrame = CFrame.new(t.lerpFoot)
        end
    end
end

-- ══════════════════════════════════════════════════════════════
--         IDLE/WALK/RUN - HOVER FLOAT (Doc Ock style)
-- ══════════════════════════════════════════════════════════════
local hoverBV
local hoverConn

local function StartHover()
    if hoverBV then hoverBV:Destroy() end
    Hum.PlatformStand = false
    Hum.AutoRotate    = true

    -- disable default animation
    for _, t in pairs(Hum:GetPlayingAnimationTracks()) do
        t:Stop(0)
    end

    -- freeze kaki
    local function LockLegs()
        local rH = GetJoint("RightHip")  or GetJoint("Right Hip")
        local lH = GetJoint("LeftHip")   or GetJoint("Left Hip")
        if rH then rH.C0 = CFrame.new(0.5,-1,0)*CFrame.Angles(0,0,0) end
        if lH then lH.C0 = CFrame.new(-0.5,-1,0)*CFrame.Angles(0,0,0) end
    end

    hoverConn = RunService.RenderStepped:Connect(function(dt)
        if S.IsSwinging or S.WallWalk or S.Inverted or S.IsZipping then return end
        LockLegs()
        -- bob pelan
        local bob = math.sin(tick()*1.4)*0.06
        local rJ = GetJoint("RootJoint") or GetJoint("Root")
        if rJ then
            rJ.C0 = CFrame.new(0, bob, 0)
        end
    end)

    -- hover height
    hoverBV = Instance.new("BodyPosition")
    hoverBV.MaxForce = Vector3.new(0, 4e4, 0)
    hoverBV.P        = 3000
    hoverBV.D        = 400
    hoverBV.Parent   = HumRP

    RunService.Heartbeat:Connect(function()
        if hoverBV then
            local hipH = Hum.HipHeight + 1.35
            hoverBV.Position = Vector3.new(
                HumRP.Position.X,
                HumRP.Position.Y + hipH,
                HumRP.Position.Z
            )
        end
    end)
end

-- ══════════════════════════════════════════════════════════════
--         WALL WALK SYSTEM
-- ══════════════════════════════════════════════════════════════
local wallBV, wallBG, wallConn2

local function DetectWall()
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {Char}
    params.FilterType = Enum.RaycastFilterType.Exclude
    local dirs = {
        HumRP.CFrame.RightVector,
        -HumRP.CFrame.RightVector,
        HumRP.CFrame.LookVector,
        -HumRP.CFrame.LookVector,
    }
    for _, d in pairs(dirs) do
        local r = workspace:Raycast(HumRP.Position, d*3.2, params)
        if r then return true, r end
    end
    return false, nil
end

local marchPhase = 0
local function MarchAnim(dt)
    marchPhase = marchPhase + dt * 5.5
    local sin = math.sin(marchPhase)
    local cos = math.cos(marchPhase)
    local lg  = math.rad(42)
    local ag  = math.rad(32)

    local rH  = GetJoint("RightHip")  or GetJoint("Right Hip")
    local lH  = GetJoint("LeftHip")   or GetJoint("Left Hip")
    local rS  = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
    local lS  = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
    local rJ  = GetJoint("RootJoint") or GetJoint("Root")

    if rH then rH.C0 = CFrame.new(0.5,-1,0)*CFrame.Angles(sin*lg,0,math.rad(-5)) end
    if lH then lH.C0 = CFrame.new(-0.5,-1,0)*CFrame.Angles(-sin*lg,0,math.rad(5)) end
    if rS then rS.C0 = CFrame.new(1.5,0.5,0)*CFrame.Angles(-sin*ag,0,math.rad(5)) end
    if lS then lS.C0 = CFrame.new(-1.5,0.5,0)*CFrame.Angles(sin*ag,0,math.rad(-5)) end
    if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(0,cos*math.rad(7),0) end
end

local function EnableWallWalk(on)
    S.WallWalk = on
    if on then
        Hum.PlatformStand = true
        if hoverBV then hoverBV.MaxForce = Vector3.zero end

        wallBV = Instance.new("BodyVelocity")
        wallBV.MaxForce = Vector3.new(1e5,1e5,1e5)
        wallBV.Velocity = Vector3.zero
        wallBV.Parent   = HumRP

        wallBG = Instance.new("BodyGyro")
        wallBG.MaxTorque = Vector3.new(1e5,1e5,1e5)
        wallBG.P = 2.5e4
        wallBG.Parent = HumRP

        wallConn2 = RunService.Heartbeat:Connect(function(dt)
            if not S.WallWalk then return end
            local onW, wResult = DetectWall()
            if onW then
                S.IsOnWall = true
                local wN = wResult.Normal
                local fwd = Camera.CFrame.LookVector
                fwd = (fwd - wN*fwd:Dot(wN)).Unit
                local right = fwd:Cross(wN).Unit
                wallBG.CFrame = CFrame.fromMatrix(HumRP.Position, right, wN, -fwd)

                local mv = Vector3.zero
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then mv=mv+fwd end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then mv=mv-fwd end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then mv=mv-right end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then mv=mv+right end

                wallBV.Velocity = mv.Magnitude>0 and mv.Unit*18 or Vector3.zero
                MarchAnim(dt)
                HumRP.CFrame = HumRP.CFrame:Lerp(
                    CFrame.new(wResult.Position + wN*2.3, wResult.Position + wN*2.3 + fwd),
                    0.12
                )
            else
                S.IsOnWall = false
                wallBV.Velocity = Vector3.zero
            end
        end)
    else
        S.IsOnWall = false
        Hum.PlatformStand = false
        if hoverBV then hoverBV.MaxForce = Vector3.new(0,4e4,0) end
        if wallBV  then wallBV:Destroy()  wallBV = nil end
        if wallBG  then wallBG:Destroy()  wallBG = nil end
        if wallConn2 then wallConn2:Disconnect() wallConn2=nil end
        ResetJoints()
    end
end

-- ══════════════════════════════════════════════════════════════
--         INVERTED HANG
-- ══════════════════════════════════════════════════════════════
local invertBV, invertBG, invertA0, invertA1

local function EnableInverted(on)
    S.Inverted = on
    if on then
        local params = RaycastParams.new()
        params.FilterDescendantsInstances = {Char}
        params.FilterType = Enum.RaycastFilterType.Exclude
        local r = workspace:Raycast(HumRP.Position, Vector3.new(0,80,0), params)
        if not r then
            S.Inverted = false
            return
        end
        local anchorPos = r.Position

        -- tembak jaring dari kaki ke atas
        local footPos = HumRP.Position - Vector3.new(0,2,0)
        invertA0 = MakeAttachment(footPos)
        invertA1 = MakeAttachment(anchorPos)
        CreateDualWebBeam(invertA0, invertA1, 999)
        PlaySound(SFX.Thwip1, 0.8)

        -- flip karakter
        invertBG = Instance.new("BodyGyro")
        invertBG.CFrame    = CFrame.new(HumRP.Position) * CFrame.Angles(math.pi, 0, 0)
        invertBG.MaxTorque = Vector3.new(1e5,1e5,1e5)
        invertBG.P         = 2e4
        invertBG.Parent    = HumRP

        invertBV = Instance.new("BodyPosition")
        invertBV.Position  = anchorPos - Vector3.new(0,2.5,0)
        invertBV.MaxForce  = Vector3.new(1e5,1e5,1e5)
        invertBV.P         = 4000
        invertBV.D         = 500
        invertBV.Parent    = HumRP

        Hum.PlatformStand = true

        -- pose terbalik: kaki ke atas tangan menjuntai
        task.spawn(function()
            local rH = GetJoint("RightHip")  or GetJoint("Right Hip")
            local lH = GetJoint("LeftHip")   or GetJoint("Left Hip")
            local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
            local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
            if rH then TJ(rH, CFrame.new(0.5,-1,0)*CFrame.Angles(math.rad(-30),0,0), 0.3) end
            if lH then TJ(lH, CFrame.new(-0.5,-1,0)*CFrame.Angles(math.rad(-30),0,0), 0.3) end
            if rS then TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(90),0,math.rad(20)), 0.3) end
            if lS then TJ(lS, CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(90),0,math.rad(-20)), 0.3) end

            -- swing pelan terbalik
            local t=0
            while S.Inverted do
                t=t+0.016
                local swing = math.sin(t*0.8)*0.4
                if invertBG then
                    invertBG.CFrame = CFrame.new(HumRP.Position)
                        * CFrame.Angles(math.pi, swing, 0)
                end
                task.wait(0.016)
            end
        end)

        -- update web visual
        RunService.Heartbeat:Connect(function()
            if S.Inverted and invertA0 then
                invertA0.WorldPosition = HumRP.Position - Vector3.new(0,2,0)
            end
        end)
    else
        Hum.PlatformStand = false
        if invertBV then invertBV:Destroy() invertBV=nil end
        if invertBG then invertBG:Destroy() invertBG=nil end
        if invertA0 and invertA0.Parent then invertA0:Destroy() invertA0=nil end
        if invertA1 and invertA1.Parent then invertA1:Destroy() invertA1=nil end
        ResetJoints()
    end
end

-- ══════════════════════════════════════════════════════════════
--         WEB SWING (1-BY-1 BUILDING)
-- ══════════════════════════════════════════════════════════════
local swingBV2, swingConn2
local swingA0, swingA1
local anchorPt
local frogWallConn

local function FindSwingAnchor()
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {Char}
    params.FilterType = Enum.RaycastFilterType.Exclude

    local origin = HumRP.Position
    local camFwd = Camera.CFrame.LookVector
    local searchDirs = {
        (camFwd + Vector3.new(0,0.5,0)).Unit,
        (camFwd + Vector3.new(0,0.8,0)).Unit,
        (camFwd + Vector3.new(0,1.2,0)).Unit,
        Vector3.new(0,1,0),
    }

    for _, dir in pairs(searchDirs) do
        local r = workspace:Raycast(origin, dir*180, params)
        if r and r.Position.Y > origin.Y + 4 then
            return r.Position
        end
    end

    -- spherecast fallback: cek bangunan di depan
    for dist = 20, 180, 20 do
        local checkPt = origin + camFwd * dist + Vector3.new(0,15,0)
        local r2 = workspace:Raycast(checkPt, Vector3.new(0,-30,0), params)
        if r2 then return r2.Position + Vector3.new(0,2,0) end
    end
    return nil
end

local function FrogWallPose()
    -- pose jongkok kodok di dinding
    task.spawn(function()
        local rH = GetJoint("RightHip")  or GetJoint("Right Hip")
        local lH = GetJoint("LeftHip")   or GetJoint("Left Hip")
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
        local rJ = GetJoint("RootJoint") or GetJoint("Root")

        -- kaki terbuka menekuk tajam
        if rH then TJ(rH, CFrame.new(0.5,-1,0)*CFrame.Angles(math.rad(-75),0,math.rad(45)), 0.18, "back") end
        if lH then TJ(lH, CFrame.new(-0.5,-1,0)*CFrame.Angles(math.rad(-75),0,math.rad(-45)), 0.18, "back") end
        -- tangan bertumpu di dinding
        if rS then TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(80),0,math.rad(-35)), 0.18, "back") end
        if lS then TJ(lS, CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(80),0,math.rad(35)), 0.18, "back") end
        if rJ then TJ(rJ, CFrame.new(0,-0.4,0)*CFrame.Angles(math.rad(-25),0,0), 0.18) end
    end)
end

local function StartSwing()
    if S.IsSwinging then return end

    local anchor = FindSwingAnchor()
    if not anchor then return end

    anchorPt = anchor
    S.IsSwinging = true
    S.IsFrogWall = false

    -- tembak jaring dulu, pose SETELAH jaring menempel
    local origin = HumRP.Position + Vector3.new(0,1,0)
    swingA0 = MakeAttachment(origin)
    swingA1 = MakeAttachment(anchor)
    CreateDualWebBeam(swingA0, swingA1, 999)
    PlaySound(SFX.Thwip1, 0.9)

    -- delay pose sampai jaring "keluar"
    task.wait(0.18)

    Hum.PlatformStand = true
    if hoverBV then hoverBV.MaxForce = Vector3.zero end

    swingBV2 = Instance.new("BodyVelocity")
    swingBV2.MaxForce = Vector3.new(1e5,1e5,1e5)
    swingBV2.Velocity = Vector3.zero
    swingBV2.Parent   = HumRP

    local swingVel = HumRP.AssemblyLinearVelocity
    if swingVel.Magnitude < 10 then
        swingVel = Camera.CFrame.LookVector * 25
    end

    swingConn2 = RunService.Heartbeat:Connect(function(dt)
        if not S.IsSwinging then return end

        local toAnchor = anchor - HumRP.Position
        local dist     = toAnchor.Magnitude
        local ropeDir  = toAnchor.Unit

        local gravity = Vector3.new(0,-78,0)
        local tension = ropeDir * math.max(0, (HumRP.AssemblyLinearVelocity:Dot(-ropeDir)) * 9)
        swingVel = swingVel + (gravity + tension) * dt

        if UserInputService:IsKeyDown(Enum.KeyCode.A) then
            swingVel = swingVel + Camera.CFrame.RightVector * -55 * dt
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then
            swingVel = swingVel + Camera.CFrame.RightVector * 55 * dt
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then
            swingVel = swingVel + Camera.CFrame.LookVector * 30 * dt
        end

        swingBV2.Velocity = swingVel
        if swingA0 then swingA0.WorldPosition = HumRP.Position + Vector3.new(0,1,0) end

        -- deteksi tabrak dinding → frog pose
        local params = RaycastParams.new()
        params.FilterDescendantsInstances = {Char}
        params.FilterType = Enum.RaycastFilterType.Exclude
        local fwdHit = workspace:Raycast(HumRP.Position, swingVel.Unit*2.5, params)
        if fwdHit and not S.IsFrogWall then
            local n = fwdHit.Normal
            if math.abs(n.Y) < 0.4 then
                S.IsFrogWall = true
                swingBV2.Velocity = Vector3.zero
                FrogWallPose()
                -- tempel ke dinding
                local bg = Instance.new("BodyGyro")
                bg.CFrame = CFrame.new(HumRP.Position, HumRP.Position - n) * CFrame.Angles(math.rad(-25),0,0)
                bg.MaxTorque = Vector3.new(1e5,1e5,1e5)
                bg.P = 2e4
                bg.Parent = HumRP
                Debris:AddItem(bg, 8)
            end
        end

        -- pose ayun
        if not S.IsFrogWall then
            local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
            local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
            local rH = GetJoint("RightHip")  or GetJoint("Right Hip")
            local lH = GetJoint("LeftHip")   or GetJoint("Left Hip")
            local rJ = GetJoint("RootJoint") or GetJoint("Root")
            local lean = math.clamp(swingVel.X*0.012,-0.3,0.3)
            if rS then rS.C0 = CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(-125),0,math.rad(-18)) end
            if lS then lS.C0 = CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(-125),0,math.rad(18)) end
            if rH then rH.C0 = CFrame.new(0.5,-1,0)*CFrame.Angles(math.rad(-55),0,0) end
            if lH then lH.C0 = CFrame.new(-0.5,-1,0)*CFrame.Angles(math.rad(-55),0,0) end
            if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(math.rad(-12),lean,0) end
        end
    end)
end

local function StopSwing()
    if not S.IsSwinging then return end
    S.IsSwinging = false
    S.IsFrogWall = false
    Hum.PlatformStand = false
    if hoverBV then hoverBV.MaxForce = Vector3.new(0,4e4,0) end
    if swingBV2 then swingBV2:Destroy() swingBV2=nil end
    if swingConn2 then swingConn2:Disconnect() swingConn2=nil end
    if swingA0 and swingA0.Parent then swingA0:Destroy() swingA0=nil end
    if swingA1 and swingA1.Parent then swingA1:Destroy() swingA1=nil end
    ResetJoints()
end

-- ══════════════════════════════════════════════════════════════
--         WEB ZIP (Q tahan→lepas)
-- ══════════════════════════════════════════════════════════════
local zipA0, zipA1, zipTarget
local zipHoldConn

local function StartZipHold()
    if S.IsZipping then return end
    S.IsZipping = true

    -- raycast ke crosshair
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {Char}
    params.FilterType = Enum.RaycastFilterType.Exclude
    local unitRay = Camera:ScreenPointToRay(
        Camera.ViewportSize.X/2,
        Camera.ViewportSize.Y/2
    )
    local r = workspace:Raycast(unitRay.Origin, unitRay.Direction*300, params)
    if not r then
        S.IsZipping = false
        return
    end
    zipTarget = r.Position

    local origin = HumRP.Position + Vector3.new(0,1,0)
    zipA0 = MakeAttachment(origin)
    zipA1 = MakeAttachment(zipTarget)
    CreateDualWebBeam(zipA0, zipA1, 999)
    PlaySound(SFX.Thwip2, 0.9)

    -- pose membidik: tangan kanan ke depan
    task.spawn(function()
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        if rS then TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(-85),math.rad(20),0), 0.1, "back") end
    end)

    -- update visual
    zipHoldConn = RunService.Heartbeat:Connect(function()
        if zipA0 then zipA0.WorldPosition = HumRP.Position + Vector3.new(0,1,0) end
    end)
end

local function ReleaseZip()
    if not S.IsZipping then return end
    S.IsZipping = false
    if zipHoldConn then zipHoldConn:Disconnect() zipHoldConn=nil end

    if not zipTarget then return end
    local dir = (zipTarget - HumRP.Position)
    local dist = dir.Magnitude

    -- meluncur ke target sambil berputar
    Hum.PlatformStand = true
    local bv = Instance.new("BodyVelocity")
    bv.Velocity  = dir.Unit * math.clamp(dist * 3.5, 60, 220)
    bv.MaxForce  = Vector3.new(1e5,1e5,1e5)
    bv.Parent    = HumRP

    -- pose berputar
    task.spawn(function()
        local t = 0
        local conn
        conn = RunService.RenderStepped:Connect(function(dt)
            t = t + dt
            local rJ = GetJoint("RootJoint") or GetJoint("Root")
            if rJ then rJ.C0 = CFrame.new(0,0,0)*CFrame.Angles(0,t*8,0) end
            if (HumRP.Position - zipTarget).Magnitude < 6 then
                conn:Disconnect()
                Hum.PlatformStand = false
                bv:Destroy()
                ResetJoints()
                PlaySound(SFX.WebHit, 0.9)
            end
        end)
    end)

    if zipA0 and zipA0.Parent then Debris:AddItem(zipA0, 0.5) end
    if zipA1 and zipA1.Parent then Debris:AddItem(zipA1, 0.5) end
    PlaySound(SFX.Symbiote, 0.7)
end

-- ══════════════════════════════════════════════════════════════
--         CHARGE JUMP + HULK SLAM
-- ══════════════════════════════════════════════════════════════
local chargeConn
local wasAirborne = false

local function MakeHulkSlam(pos)
    PlaySound(SFX.HulkSlam, 1.0)

    -- kawah gelap
    local crater = Instance.new("Part")
    crater.Size        = Vector3.new(8,0.4,8)
    crater.Shape       = Enum.PartType.Cylinder
    crater.Color       = CRATER_COL
    crater.Material    = Enum.Material.SmoothPlastic
    crater.CanCollide  = false
    crater.Anchored    = true
    crater.CFrame      = CFrame.new(pos) * CFrame.Angles(0,0,math.pi/2)
    crater.Parent      = workspace
    Debris:AddItem(crater, 5)

    -- 2 gelombang kejut
    for i = 1, 2 do
        local ring = Instance.new("Part")
        ring.Size       = Vector3.new(1,0.3,1)
        ring.Shape      = Enum.PartType.Cylinder
        ring.Color      = Color3.fromRGB(20,20,25)
        ring.Material   = Enum.Material.Neon
        ring.CanCollide = false
        ring.Anchored   = true
        ring.CFrame     = CFrame.new(pos + Vector3.new(0,0.3,0)) * CFrame.Angles(0,0,math.pi/2)
        ring.Parent     = workspace
        TweenService:Create(ring, TweenInfo.new(0.7+i*0.2), {
            Size        = Vector3.new(1, 0.1, 1)*( 18 + i*8),
            Transparency = 1,
        }):Play()
        Debris:AddItem(ring, 0.9+i*0.2)
    end

    -- bongkahan berterbangan
    for i = 1, 10 do
        local chunk = Instance.new("Part")
        chunk.Size     = Vector3.new(0.4,0.4,0.4)
        chunk.Color    = Color3.fromRGB(15,10,10)
        chunk.Material = Enum.Material.SmoothPlastic
        chunk.Anchored = false
        chunk.CanCollide = true
        chunk.CFrame   = CFrame.new(pos + Vector3.new(math.random(-3,3),1,math.random(-3,3)))
        chunk.Parent   = workspace
        local bv2 = Instance.new("BodyVelocity")
        bv2.Velocity = Vector3.new(math.random(-25,25), math.random(20,50), math.random(-25,25))
        bv2.MaxForce = Vector3.new(1e4,1e4,1e4)
        bv2.Parent   = chunk
        Debris:AddItem(chunk, 3)
        Debris:AddItem(bv2, 0.5)
    end

    -- camera shake
    task.spawn(function()
        for i = 1, 14 do
            Camera.CFrame = Camera.CFrame
                * CFrame.new(math.random(-3,3)*0.08, math.random(-3,3)*0.08, 0)
            task.wait(0.04)
        end
    end)

    -- superhero landing pose
    task.spawn(function()
        local rH = GetJoint("RightHip")  or GetJoint("Right Hip")
        local lH = GetJoint("LeftHip")   or GetJoint("Left Hip")
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
        local rJ = GetJoint("RootJoint") or GetJoint("Root")

        if rH then TJ(rH, CFrame.new(0.5,-1,0)*CFrame.Angles(math.rad(-65),0,math.rad(30)), 0.1, "back") end
        if lH then TJ(lH, CFrame.new(-0.5,-1,0)*CFrame.Angles(math.rad(-65),0,math.rad(-30)), 0.1, "back") end
        if rS then TJ(rS, CFrame.new(1.5,0.5,0)*CFrame.Angles(math.rad(80),0,math.rad(-45)), 0.1, "back") end
        if lS then TJ(lS, CFrame.new(-1.5,0.5,0)*CFrame.Angles(math.rad(80),0,math.rad(45)), 0.1, "back") end
        if rJ then TJ(rJ, CFrame.new(0,-0.5,0)*CFrame.Angles(math.rad(-30),0,0), 0.1) end

        task.wait(0.9)
        ResetJoints()
    end)
end

local function StartCharge()
    S.IsCharging = true
    S.ChargeVal  = 0
    chargeConn = RunService.Heartbeat:Connect(function(dt)
        if not S.IsCharging then
            chargeConn:Disconnect()
            return
        end
        S.ChargeVal = math.min(S.ChargeVal + dt/CFG_CHARGE_MAX, 1)
        -- update bar di UI (handle di bawah)
        if ChargeBarFill then
            ChargeBarFill.Size = UDim2.new(S.ChargeVal, 0, 1, 0)
            local color = S.ChargeVal < 0.5
                and Color3.fromRGB(50,180,50)
                or  Color3.fromRGB(220,60,60)
            ChargeBarFill.BackgroundColor3 = color
        end

        -- pose ancang-ancang
        local squat = S.ChargeVal * 0.6
        local rH = GetJoint("RightHip")  or GetJoint("Right Hip")
        local lH = GetJoint("LeftHip")   or GetJoint("Left Hip")
        local rJ = GetJoint("RootJoint") or GetJoint("Root")
        if rH then rH.C0 = CFrame.new(0.5,-1+squat*0.3,0)*CFrame.Angles(math.rad(-40)*squat,0,0) end
        if lH then lH.C0 = CFrame.new(-0.5,-1+squat*0.3,0)*CFrame.Angles(math.rad(-40)*squat,0,0) end
        if rJ then rJ.C0 = CFrame.new(0,-squat*0.35,0)*CFrame.Angles(math.rad(-20)*squat,0,0) end
    end)
end

local CFG_CHARGE_MAX = 1.8
local ChargeBarFill  -- set nanti dari UI

local function ReleaseJump()
    S.IsCharging = false
    if chargeConn then chargeConn:Disconnect() chargeConn=nil end

    local charge   = S.ChargeVal
    local upForce  = 50 + charge * 220
    local fwdForce = charge * 80

    wasAirborne = true

    local bv = Instance.new("BodyVelocity")
    bv.Velocity = Vector3.new(0,upForce,0) + Camera.CFrame.LookVector * fwdForce
    bv.MaxForce = Vector3.new(0,1e6,0) + Vector3.new(1e5,0,1e5)*fwdForce
    bv.Parent   = HumRP
    Debris:AddItem(bv, 0.35)

    -- cek landing untuk hulk slam
    if charge >= 0.48 then
        local landConn
        landConn = Hum.StateChanged:Connect(function(_, new)
            if new == Enum.HumanoidStateType.Landed then
                landConn:Disconnect()
                MakeHulkSlam(HumRP.Position - Vector3.new(0,3,0))
                wasAirborne = false
            end
        end)
    end

    -- reset bar
    if ChargeBarFill then
        ChargeBarFill.Size = UDim2.new(0,0,1,0)
        ChargeBarFill.BackgroundColor3 = Color3.fromRGB(50,180,50)
    end
    S.ChargeVal = 0
    ResetJoints()
end

-- ══════════════════════════════════════════════════════════════
--         WEB SHOOT (TEMBAK CEPAT / SLOW WEB)
-- ══════════════════════════════════════════════════════════════
local function FireWebProjectile(isHeavy)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {Char}
    params.FilterType = Enum.RaycastFilterType.Exclude

    local origin  = HumRP.Position + Vector3.new(0,1.5,0)
    local mouseP  = Mouse.Hit.Position
    local dir     = (mouseP - origin).Unit

    -- proyektil part
    local proj = Instance.new("Part")
    proj.Size      = Vector3.new(0.2, 0.2, isHeavy and 1.2 or 0.6)
    proj.Color     = WEB_COLOR
    proj.Material  = Enum.Material.Neon
    proj.CanCollide= false
    proj.Anchored  = false
    proj.CFrame    = CFrame.new(origin, origin+dir)
    proj.Parent    = workspace

    -- trail
    local trail    = Instance.new("Trail")
    local ta0 = Instance.new("Attachment") ta0.Parent = proj
    local ta1 = Instance.new("Attachment") ta1.Position = Vector3.new(0,0,0.5) ta1.Parent = proj
    trail.Attachment0 = ta0
    trail.Attachment1 = ta1
    trail.Color    = ColorSequence.new(WEB_COLOR)
    trail.WidthScale = NumberSequence.new(isHeavy and 0.3 or 0.15)
    trail.Lifetime = 0.4
    trail.Parent   = proj

    local spd = isHeavy and 90 or 160
    local bv3 = Instance.new("BodyVelocity")
    bv3.Velocity  = dir * spd
    bv3.MaxForce  = Vector3.new(1e5,1e5,1e5)
    bv3.Parent    = proj

    PlaySound(math.random()<0.5 and SFX.Thwip1 or SFX.Thwip2, 0.75)

    -- tangan shoot
    task.spawn(function()
        local side = math.random()<0.5
        local rS = side and (GetJoint("RightShoulder") or GetJoint("Right Shoulder"))
                        or (GetJoint("LeftShoulder")   or GetJoint("Left Shoulder"))
        if not rS then return end
        local orig = rS.C0
        local mult = side and 1 or -1
        TJ(rS, CFrame.new(mult*1.5,0.5,0)*CFrame.Angles(math.rad(-75),math.rad(mult*20),0), 0.06, "back")
        task.wait(0.1)
        TJ(rS, orig, 0.15)
    end)

    -- hit detection
    local hitConn
    hitConn = RunService.Heartbeat:Connect(function()
        if not proj or not proj.Parent then hitConn:Disconnect() return end
        local rParam = RaycastParams.new()
        rParam.FilterDescendantsInstances = {Char, proj}
        rParam.FilterType = Enum.RaycastFilterType.Exclude
        local r = workspace:Raycast(proj.Position, dir*2, rParam)
        if r then
            hitConn:Disconnect()
            PlaySound(SFX.WebHit, 0.8)

            -- bercak jaring di dinding
            local decalPart = Instance.new("Part")
            decalPart.Size      = Vector3.new(isHeavy and 2.5 or 1.5, isHeavy and 2.5 or 1.5, 0.1)
            decalPart.Color     = WEB_COLOR
            decalPart.Material  = Enum.Material.SmoothPlastic
            decalPart.CanCollide= false
            decalPart.Anchored  = true
            decalPart.CFrame    = CFrame.new(r.Position, r.Position+r.Normal)
            decalPart.Parent    = workspace
            Debris:AddItem(decalPart, 8)

            -- lambatkan target
            local plrHit = Players:GetPlayerFromCharacter(r.Instance.Parent)
                or Players:GetPlayerFromCharacter(r.Instance.Parent.Parent)
            if plrHit and plrHit ~= LP and plrHit.Character then
                local tHum = plrHit.Character:FindFirstChildOfClass("Humanoid")
                local tRoot = plrHit.Character:FindFirstChild("HumanoidRootPart")
                if tHum then
                    local origWS = tHum.WalkSpeed
                    tHum.WalkSpeed = isHeavy and 0 or 3

                    -- bungkus tubuh target
                    if tRoot then
                        local wrap = Instance.new("Part")
                        wrap.Size      = Vector3.new(3.5,5,3.5)
                        wrap.Shape     = Enum.PartType.Cylinder
                        wrap.Color     = WEB_COLOR
                        wrap.Material  = Enum.Material.SmoothPlastic
                        wrap.CanCollide= false
                        wrap.Anchored  = false
                        wrap.Transparency = 0.4
                        wrap.Parent    = workspace
                        local ww = Instance.new("WeldConstraint")
                        ww.Part0 = wrap
                        ww.Part1 = tRoot
                        ww.Parent= wrap
                        TweenService:Create(wrap, TweenInfo.new(isHeavy and 3 or 1.5), {
                            Transparency = 1
                        }):Play()
                        Debris:AddItem(wrap, isHeavy and 3 or 1.5)
                    end

                    -- ikat ke tanah kalau heavy
                    if isHeavy and tRoot then
                        local bg2 = Instance.new("BodyPosition")
                        bg2.Position = tRoot.Position
                        bg2.MaxForce = Vector3.new(1e5,1e5,1e5)
                        bg2.P = 5000
                        bg2.Parent = tRoot
                        Debris:AddItem(bg2, 3)
                        task.delay(3, function()
                            if tHum then tHum.WalkSpeed = origWS end
                        end)
                    else
                        task.delay(1.5, function()
                            if tHum then tHum.WalkSpeed = origWS end
                        end)
                    end
                end
            end
            proj:Destroy()
        end
    end)
    Debris:AddItem(proj, 4)
end

-- ══════════════════════════════════════════════════════════════
--         VENOM GRAB (4 TENTAKEL CENGKERAM)
-- ══════════════════════════════════════════════════════════════
local grabConn3
local grabTarget2

local function DoGrab()
    if S.IsGrabbing then
        -- BANTING
        if grabTarget2 and grabTarget2.Character then
            local tRoot = grabTarget2.Character:FindFirstChild("HumanoidRootPart")
            if tRoot then
                local throwDir = Camera.CFrame.LookVector
                local bv4 = Instance.new("BodyVelocity")
                bv4.Velocity = throwDir * 150 + Vector3.new(0,30,0)
                bv4.MaxForce = Vector3.new(1e6,1e6,1e6)
                bv4.Parent   = tRoot
                Debris:AddItem(bv4, 0.3)
                PlaySound(SFX.HulkSlam, 0.9)
            end
        end
        S.IsGrabbing = false
        grabTarget2  = nil
        if grabConn3 then grabConn3:Disconnect() grabConn3=nil end
        ResetJoints()
        return
    end

    -- cari target
    local best, bestD = nil, 15
    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= LP and plr.Character then
            local root = plr.Character:FindFirstChild("HumanoidRootPart")
            if root then
                local d = (HumRP.Position - root.Position).Magnitude
                if d < bestD then bestD=d best=plr end
            end
        end
    end
    if not best then return end

    S.IsGrabbing = true
    grabTarget2  = best
    local tChar  = best.Character
    local tRoot  = tChar:FindFirstChild("HumanoidRootPart")

    -- 4 tentakel maju (tangan pose cengkeram)
    task.spawn(function()
        local rS = GetJoint("RightShoulder") or GetJoint("Right Shoulder")
        local lS = GetJoint("LeftShoulder")  or GetJoint("Left Shoulder")
        if rS then TJ(rS, CFrame.new(1.5,0.5,-0.6)*CFrame.Angles(math.rad(90),0,math.rad(-20)), 0.12, "back") end
        if lS then TJ(lS, CFrame.new(-1.5,0.5,-0.6)*CFrame.Angles(math.rad(90),0,math.rad(20)), 0.12, "back") end
    end)

    -- angkat target
    if tRoot then
        local liftBV = Instance.new("BodyPosition")
        liftBV.Position = HumRP.Position + Vector3.new(0,3,-2.5)
        liftBV.MaxForce = Vector3.new(1e5,1e5,1e5)
        liftBV.P = 6000
        liftBV.Parent = tRoot

        grabConn3 = RunService.Heartbeat:Connect(function()
            if not S.IsGrabbing then
                if liftBV and liftBV.Parent then liftBV:Destroy() end
                grabConn3:Disconnect()
                return
            end
            liftBV.Position = HumRP.Position + Vector3.new(0,3,-2.5)
        end)
    end
    PlaySound(SFX.Symbiote, 0.8)
end

-- ══════════════════════════════════════════════════════════════
--                        UI / HUD
-- ══════════════════════════════════════════════════════════════
local PGui = LP.PlayerGui

-- destroy lama
if PGui:FindFirstChild("VenomHUD") then
    PGui:FindFirstChild("VenomHUD"):Destroy()
end

local SG = Instance.new("ScreenGui")
SG.Name           = "VenomHUD"
SG.ResetOnSpawn   = false
SG.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
SG.Parent         = PGui

-- helper UI
local function MkFrame(size, pos, color, parent, alpha)
    local f = Instance.new("Frame")
    f.Size = size; f.Position = pos
    f.BackgroundColor3 = color or Color3.fromRGB(10,10,12)
    f.BackgroundTransparency = alpha or 0
    f.BorderSizePixel = 0
    f.Parent = parent or SG
    return f
end

local function MkLabel(text, size, color, parent, align)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1,0,1,0)
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextSize = size or 12
    l.TextColor3 = color or Color3.fromRGB(255,255,255)
    l.Font = Enum.Font.GothamBold
    l.TextXAlignment = align or Enum.TextXAlignment.Center
    l.Parent = parent
    return l
end

local function AddCorner(p, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 8)
    c.Parent = p
end

-- crosshair
local cross = MkFrame(UDim2.new(0,30,0,30), UDim2.new(0.5,-15,0.5,-15), Color3.new(0,0,0), nil, 1)
-- lingkaran luar
local cr1 = Instance.new("UIStroke")
cr1.Color = Color3.fromRGB(220,220,220)
cr1.Thickness = 1.5
cr1.Parent = cross
AddCorner(cross, 15)
-- dot tengah
local cdot = MkFrame(UDim2.new(0,4,0,4), UDim2.new(0.5,-2,0.5,-2), Color3.fromRGB(220,60,60), cross)
AddCorner(cdot, 2)

-- status bar atas tengah
local statusBar = MkFrame(UDim2.new(0,320,0,52), UDim2.new(0.5,-160,0,8), Color3.fromRGB(8,8,10), nil, 0.3)
AddCorner(statusBar, 10)

local statusLabel = MkLabel("VENOM ULTIMATE", 13, Color3.fromRGB(180,180,220), statusBar)
statusLabel.Size = UDim2.new(1,0,0,22)
statusLabel.Position = UDim2.new(0,0,0,4)

-- charge bar
local chargeBarBG = MkFrame(UDim2.new(0.9,0,0,8), UDim2.new(0.05,0,0,30), Color3.fromRGB(25,25,30), statusBar)
AddCorner(chargeBarBG, 4)
ChargeBarFill = MkFrame(UDim2.new(0,0,1,0), UDim2.new(0,0,0,0), Color3.fromRGB(50,180,50), chargeBarBG)
AddCorner(ChargeBarFill, 4)

-- button factory
local isMobile = UserInputService.TouchEnabled

local function MkBtn(label, iconChar, pos, size, callback)
    local btn = Instance.new("TextButton")
    btn.Size     = size or UDim2.new(0, 72, 0, 72)
    btn.Position = pos
    btn.BackgroundColor3 = Color3.fromRGB(10,10,14)
    btn.BackgroundTransparency = 0.25
    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.Parent = SG
    AddCorner(btn, 12)

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(50,50,70)
    stroke.Thickness = 1.2
    stroke.Parent = btn

    -- ikon geometris
    local icon = Instance.new("TextLabel")
    icon.Size = UDim2.new(1,0,0,36)
    icon.Position = UDim2.new(0,0,0,6)
    icon.BackgroundTransparency = 1
    icon.Text = iconChar
    icon.TextSize = 22
    icon.TextColor3 = Color3.fromRGB(180,180,230)
    icon.Font = Enum.Font.GothamBold
    icon.Parent = btn

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1,0,0,18)
    lbl.Position = UDim2.new(0,0,1,-20)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextSize = 10
    lbl.TextColor3 = Color3.fromRGB(140,140,170)
    lbl.Font = Enum.Font.Gotham
    lbl.Parent = btn

    -- hover
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = Color3.fromRGB(25,20,40)
        }):Play()
        TweenService:Create(stroke, TweenInfo.new(0.15), {
            Color = Color3.fromRGB(100,80,180)
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = Color3.fromRGB(10,10,14)
        }):Play()
        TweenService:Create(stroke, TweenInfo.new(0.15), {
            Color = Color3.fromRGB(50,50,70)
        }):Play()
    end)

    if callback then
        btn.MouseButton1Click:Connect(callback)
    end
    return btn
end

-- LAYOUT TOMBOL
local sz = UDim2.new(0,72,0,72)
local pad = 14
local midY = 0.5

-- KIRI TENGAH: WALL WALK, TERBALIK
local wallBtn = MkBtn("WALL WALK", "W", UDim2.new(0, pad+10, midY, -84), sz)
local invBtn  = MkBtn("TERBALIK",  "^", UDim2.new(0, pad+10, midY,  10), sz)

-- BAWAH TENGAH: LOMPAT, ZIP, AYUN
local jumpBtn = MkBtn("LOMPAT",    "Z", UDim2.new(0.5,-114, 1,-pad-72), sz)
local zipBtn  = MkBtn("ZIP",       "Q", UDim2.new(0.5,-36,  1,-pad-72), sz)
local swingBtn= MkBtn("AYUN",      "E", UDim2.new(0.5,42,   1,-pad-72), sz)

-- KANAN TENGAH: TEMBAK, SLOW, GRAB
local shootBtn= MkBtn("TEMBAK",    "R", UDim2.new(1,-pad-82, midY, -84), sz)
local slowBtn = MkBtn("SLOW WEB",  "X", UDim2.new(1,-pad-82, midY,  10), sz)
local grabBtn = MkBtn("GRAB",      "G", UDim2.new(1,-pad-82, 0.5+0.1, 10), sz)

-- ══════════════════════════════════════════════════════════════
--              INPUT HANDLING
-- ══════════════════════════════════════════════════════════════

-- WALL WALK
wallBtn.MouseButton1Click:Connect(function()
    EnableWallWalk(not S.WallWalk)
end)

-- TERBALIK
invBtn.MouseButton1Click:Connect(function()
    EnableInverted(not S.Inverted)
end)

-- AYUN (tahan)
swingBtn.MouseButton1Down:Connect(StartSwing)
swingBtn.MouseButton1Up:Connect(StopSwing)

-- ZIP (tahan→lepas)
zipBtn.MouseButton1Down:Connect(StartZipHold)
zipBtn.MouseButton1Up:Connect(ReleaseZip)

-- LOMPAT (tahan→lepas)
jumpBtn.MouseButton1Down:Connect(function()
    StartCharge()
end)
jumpBtn.MouseButton1Up:Connect(function()
    ReleaseJump()
end)

-- TEMBAK (rapid fire tahan)
local shooting = false
shootBtn.MouseButton1Down:Connect(function()
    shooting = true
    task.spawn(function()
        while shooting do
            FireWebProjectile(false)
            task.wait(0.18)
        end
    end)
end)
shootBtn.MouseButton1Up:Connect(function() shooting=false end)

-- SLOW WEB
slowBtn.MouseButton1Click:Connect(function()
    FireWebProjectile(true)
end)

-- GRAB
grabBtn.MouseButton1Click:Connect(DoGrab)

-- PC KEYBIND
UserInputService.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    local k = inp.KeyCode
    if k == Enum.KeyCode.C then EnableWallWalk(not S.WallWalk)
    elseif k == Enum.KeyCode.V then EnableInverted(not S.Inverted)
    elseif k == Enum.KeyCode.E then StartSwing()
    elseif k == Enum.KeyCode.Q then StartZipHold()
    elseif k == Enum.KeyCode.Z then StartCharge()
    elseif k == Enum.KeyCode.R then
        shooting = true
        task.spawn(function()
            while shooting do
                FireWebProjectile(false)
                task.wait(0.18)
            end
        end)
    elseif k == Enum.KeyCode.X then FireWebProjectile(true)
    elseif k == Enum.KeyCode.G then DoGrab()
    end
end)

UserInputService.InputEnded:Connect(function(inp, gpe)
    local k = inp.KeyCode
    if k == Enum.KeyCode.E then StopSwing()
    elseif k == Enum.KeyCode.Q then ReleaseZip()
    elseif k == Enum.KeyCode.Z then ReleaseJump()
    elseif k == Enum.KeyCode.R then shooting=false
    end
end)

-- ══════════════════════════════════════════════════════════════
--              MAIN LOOP
-- ══════════════════════════════════════════════════════════════
RunService.RenderStepped:Connect(function(dt)
    if not Char or not HumRP then return end
    UpdateTentacles(dt)
end)

-- ══════════════════════════════════════════════════════════════
--              INIT
-- ══════════════════════════════════════════════════════════════
task.wait(0.5)
ApplyVenomSkin()
BuildTentacleParts()
StartHover()
AntiRagdoll()
PlaySound(SFX.Symbiote, 0.6)

LP.CharacterAdded:Connect(function(c)
    task.wait(0.5)
    InitChar(c)
    ApplyVenomSkin()
    BuildTentacleParts()
    StartHover()
    AntiRagdoll()
end)

print("[VENOM ULTIMATE] Loaded - Zetsuki | by Ara")
