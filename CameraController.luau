--!strict
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local MovementConfig = require(ReplicatedStorage.Shared.Config.MovementConfig)

local CameraController = {}

local localPlayer = Players.LocalPlayer
local yaw = 0
local pitch = 0
local recoilPitch = 0
local recoilYaw = 0
local recoilRecoveryRate = 10
local shakePower = 0
local rng = Random.new()

local sensitivity = MovementConfig.DefaultSensitivity
local adsSensitivityMult = MovementConfig.ADSSensitivityMult
local baseFOV = MovementConfig.BaseFOV
local adsActive = false
local adsFOV = MovementConfig.BaseFOV
local moveFOVBonus = 0
local currentFOV = MovementConfig.BaseFOV
local currentOffset = MovementConfig.StandingCameraOffset
local targetOffset = MovementConfig.StandingCameraOffset
local slideRoll = 0
local targetSlideRoll = 0

local combatActive = false
local menuOpen = true
local gamepadStick = Vector2.zero
local lobbyOrbitAngle = 0.35
local graphicsBoost = true
local victoryOrbit = false

local function getMenuBlur(): DepthOfFieldEffect?
	local existing = Lighting:FindFirstChild("StrikezoneMenuDOF")
	if existing and existing:IsA("DepthOfFieldEffect") then
		return existing
	end
	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "StrikezoneMenuDOF"
	dof.FarIntensity = 0.55
	dof.FocusDistance = 6
	dof.InFocusRadius = 10
	dof.NearIntensity = 0.15
	dof.Enabled = true
	dof.Parent = Lighting
	return dof
end

local function refreshMouseAndBlur()
	local shouldLock = combatActive and not menuOpen and UserInputService.MouseEnabled and not UserInputService.TouchEnabled
	UserInputService.MouseBehavior = if shouldLock then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = not shouldLock
	local dof = getMenuBlur()
	if dof then
		dof.Enabled = (menuOpen or not combatActive) and graphicsBoost
	end
end

function CameraController.SetGraphicsBoost(enabled: boolean)
	graphicsBoost = enabled
	for _, effName in { "StrikezoneBloom", "StrikezoneSunRays", "StrikezoneAtmosphere" } do
		local eff = Lighting:FindFirstChild(effName)
		if eff then
			if eff:IsA("PostEffect") then
				eff.Enabled = enabled
			elseif eff:IsA("Atmosphere") then
				local base = eff:GetAttribute("BaseDensity")
				eff.Density = if enabled then (if typeof(base) == "number" then base else 0.28) else 0.0
			end
		end
	end
	refreshMouseAndBlur()
end

function CameraController.SetYawPitch(yawDeg: number, pitchDeg: number?)
	yaw = yawDeg
	if pitchDeg then
		pitch = math.clamp(pitchDeg, -MovementConfig.MaxPitchDeg, MovementConfig.MaxPitchDeg)
	end
	recoilPitch = 0
	recoilYaw = 0
end

function CameraController.SetVictoryOrbit(active: boolean)
	victoryOrbit = active
end

function CameraController.SetCombatActive(active: boolean)
	combatActive = active
	refreshMouseAndBlur()
end

function CameraController.SetMenuOpen(open: boolean)
	menuOpen = open
	refreshMouseAndBlur()
end

function CameraController.IsFirstPersonLocked(): boolean
	return combatActive and not menuOpen
end

function CameraController.SetSensitivity(sens: number, adsMult: number?)
	sensitivity = math.clamp(sens, 0.05, 1.2)
	if adsMult then adsSensitivityMult = math.clamp(adsMult, 0.2, 1.0) end
end

function CameraController.SetBaseFOV(fov: number)
	baseFOV = math.clamp(fov, 65, 100)
end

function CameraController.SetADS(active: boolean, targetAdsFOV: number?)
	adsActive = active
	if targetAdsFOV then adsFOV = targetAdsFOV end
end

function CameraController.SetMovementFOVBonus(bonus: number)
	moveFOVBonus = bonus
end

function CameraController.SetCameraOffset(offset: Vector3)
	targetOffset = offset
end

function CameraController.SetSlideTilt(deg: number)
	targetSlideRoll = deg
end

function CameraController.AddRecoil(pitchDeg: number, yawDeg: number, recovery: number)
	recoilPitch += pitchDeg
	recoilYaw += yawDeg
	recoilRecoveryRate = recovery
end

function CameraController.AddScreenShake(power: number)
	shakePower = math.clamp(shakePower + power, 0, 2.2)
end

function CameraController.ApplyLookDelta(dx: number, dy: number)
	if not combatActive or menuOpen then return end
	local mult = sensitivity * (if adsActive then adsSensitivityMult else 1.0)
	yaw -= dx * mult
	pitch = math.clamp(pitch - dy * mult, -MovementConfig.MaxPitchDeg, MovementConfig.MaxPitchDeg)
end

function CameraController.GetCameraCFrame(): CFrame
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame or CFrame.new()
end

function CameraController.GetLookYawRad(): number
	return math.rad(yaw)
end

local function setCharLocalTransparency(char: Model, val: number)
	for _, obj in char:GetDescendants() do
		if obj:IsA("BasePart") or obj:IsA("Decal") then
			(obj :: any).LocalTransparencyModifier = val
		end
	end
end

local function updateCamera(dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	cam.CameraType = Enum.CameraType.Scriptable

	local char = localPlayer.Character
	local head = char and char:FindFirstChild("Head")
	local root = char and char:FindFirstChild("HumanoidRootPart")

	if not combatActive or victoryOrbit then
		lobbyOrbitAngle += dt * (if victoryOrbit then 0.55 else 0.14)
		local basePos = if root and root:IsA("BasePart") then root.Position else Vector3.new(0, 163, 20)
		local focus = basePos + Vector3.new(0, 2.6, -2.5)
		local camX = focus.X + math.sin(lobbyOrbitAngle) * 14
		local camZ = math.clamp(focus.Z + math.cos(lobbyOrbitAngle) * 13 + 4, basePos.Z - 14, basePos.Z + 22)
		cam.CFrame = CFrame.lookAt(Vector3.new(camX, focus.Y + 4.8, camZ), focus)
		cam.FieldOfView = 68
		if char then setCharLocalTransparency(char, 0) end
		return
	end

	if not (head and head:IsA("BasePart") and root and root:IsA("BasePart")) then return end

	if not menuOpen and UserInputService.MouseEnabled and not UserInputService.TouchEnabled then
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		local delta = UserInputService:GetMouseDelta()
		CameraController.ApplyLookDelta(delta.X, delta.Y)
	end

	if not menuOpen and gamepadStick.Magnitude > MovementConfig.GamepadDeadzone then
		local gpMult = MovementConfig.GamepadSensitivity * dt * (if adsActive then adsSensitivityMult else 1.0)
		yaw -= gamepadStick.X * gpMult
		pitch = math.clamp(pitch - gamepadStick.Y * gpMult, -MovementConfig.MaxPitchDeg, MovementConfig.MaxPitchDeg)
	end

	local recoverAlpha = math.min(1, dt * recoilRecoveryRate)
	recoilPitch *= (1 - recoverAlpha)
	recoilYaw *= (1 - recoverAlpha)
	shakePower = math.max(0, shakePower - dt * 6.5)
	local sX = if shakePower > 0.01 then rng:NextNumber(-shakePower, shakePower) * 0.45 else 0
	local sY = if shakePower > 0.01 then rng:NextNumber(-shakePower, shakePower) * 0.45 else 0
	slideRoll += (targetSlideRoll - slideRoll) * math.min(1, dt * 10)

	if not root.Anchored then
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, math.rad(yaw), 0)
	end

	currentOffset = currentOffset:Lerp(targetOffset, math.min(1, dt * MovementConfig.CameraOffsetLerpSpeed))
	local camPos = head.Position + Vector3.new(0, currentOffset.Y, 0)
	local finalRot = CFrame.Angles(0, math.rad(yaw + recoilYaw + sY), 0)
		* CFrame.Angles(math.rad(math.clamp(pitch + recoilPitch + sX, -89, 89)), 0, 0)
		* CFrame.Angles(0, 0, math.rad(slideRoll))
	cam.CFrame = CFrame.new(camPos) * finalRot

	local targetFov = if adsActive then adsFOV else (baseFOV + moveFOVBonus)
	currentFOV += (targetFov - currentFOV) * math.min(1, dt * MovementConfig.FOVLerpSpeed)
	cam.FieldOfView = currentFOV

	setCharLocalTransparency(char, 1)
end

function CameraController.Start()
	refreshMouseAndBlur()
	UserInputService.WindowFocused:Connect(refreshMouseAndBlur)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.Thumbstick2 then
			gamepadStick = Vector2.new(input.Position.X, -input.Position.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.Thumbstick2 then
			gamepadStick = Vector2.zero
		end
	end)
	RunService:BindToRenderStep("StrikezoneCamera", Enum.RenderPriority.Camera.Value + 1, updateCamera)
end

return CameraController
