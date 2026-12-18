--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MovementConfig = require(ReplicatedStorage.Shared.Config.MovementConfig)
local CameraController = require(script.Parent.CameraController)
local SoundController = require(script.Parent.SoundController)

local MovementController = {}

local localPlayer = Players.LocalPlayer
local sprintHeld = false
local crouched = false
local sliding = false
local slideEndTime = 0
local slideCooldownEnd = 0
local slideSpeed = 0
local slideDir = Vector3.new(0, 0, -1)
local weaponSpeedMult = 1.0
local mobileMoveVec = Vector2.zero
local defaultHipHeight = 2.0
local stepTimer = 0

local slideAttachment: Attachment? = nil
local slideVelocity: LinearVelocity? = nil

local function stopSlide()
	sliding = false
	if slideVelocity then slideVelocity:Destroy(); slideVelocity = nil end
	if slideAttachment then slideAttachment:Destroy(); slideAttachment = nil end
	CameraController.SetSlideTilt(0)
end

function MovementController.SetWeaponSpeedMultiplier(mult: number) weaponSpeedMult = mult end
function MovementController.SetMobileMoveVector(vec: Vector2) mobileMoveVec = vec end
function MovementController.IsSprinting(): boolean return sprintHeld and not crouched and not sliding end
function MovementController.IsSliding(): boolean return sliding end
function MovementController.IsMoving(): boolean
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.MoveDirection.Magnitude > 0.1
end
function MovementController.SetSprint(held: boolean) sprintHeld = held end

function MovementController.TrySlideOrCrouch(pressed: boolean)
	if not CameraController.IsFirstPersonLocked() then return end
	if not pressed then crouched = false; return end
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and root and root:IsA("BasePart") and hum.Health > 0) then return end

	local horizVel = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	local now = os.clock()

	if grounded and horizVel.Magnitude >= MovementConfig.SlideMinStartSpeed and now >= slideCooldownEnd then
		stopSlide()
		sliding = true; crouched = false
		slideEndTime = now + MovementConfig.SlideDuration
		slideCooldownEnd = slideEndTime + MovementConfig.SlideCooldown
		slideSpeed = MovementConfig.SlideInitialSpeed
		slideDir = if hum.MoveDirection.Magnitude > 0.1 then hum.MoveDirection.Unit else horizVel.Unit

		local att = Instance.new("Attachment")
		att.Name = "SlideAttachment"; att.Parent = root; slideAttachment = att
		local lv = Instance.new("LinearVelocity")
		lv.Name = "SlideVelocity"; lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.PrimaryTangentAxis = Vector3.new(1, 0, 0)
		lv.SecondaryTangentAxis = Vector3.new(0, 0, 1)
		lv.MaxForce = 52000
		lv.PlaneVelocity = Vector2.new(slideDir.X * slideSpeed, slideDir.Z * slideSpeed)
		lv.Parent = root; slideVelocity = lv
		CameraController.SetSlideTilt(-3.5)
	else
		crouched = not crouched
	end
end

function MovementController.TriggerJump()
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if sliding then stopSlide() end
	crouched = false
	hum.Jump = true
	SoundController.Play("Jump", nil, 0.28)
end

local function onCharacterAdded(char: Model)
	stopSlide(); crouched = false
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	hum.UseJumpPower = false
	hum.JumpHeight = MovementConfig.JumpHeight
	defaultHipHeight = if hum.HipHeight > 0.5 then hum.HipHeight else 2.0
	hum.Died:Connect(stopSlide)
end

local function onHeartbeat(dt: number)
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then stopSlide(); return end

	local inCombat = CameraController.IsFirstPersonLocked()
	hum.AutoRotate = not inCombat
	if not inCombat then
		stopSlide(); crouched = false
		hum.WalkSpeed = MovementConfig.WalkSpeed
		hum.HipHeight = defaultHipHeight
		CameraController.SetMovementFOVBonus(0)
		CameraController.SetCameraOffset(MovementConfig.StandingCameraOffset)
		return
	end

	if mobileMoveVec.Magnitude > 0.08 then
		local camCF = CameraController.GetCameraCFrame()
		local lookXZ = Vector3.new(camCF.LookVector.X, 0, camCF.LookVector.Z)
		local rightXZ = Vector3.new(camCF.RightVector.X, 0, camCF.RightVector.Z)
		if lookXZ.Magnitude > 0.01 then
			hum:Move(lookXZ.Unit * mobileMoveVec.Y + rightXZ.Unit * mobileMoveVec.X, false)
		end
	end

	local now = os.clock()
	if sliding then
		if now >= slideEndTime or hum.FloorMaterial == Enum.Material.Air then
			stopSlide()
		elseif slideVelocity then
			slideSpeed *= math.exp(-MovementConfig.SlideDragRate * dt)
			slideVelocity.PlaneVelocity = Vector2.new(slideDir.X * slideSpeed, slideDir.Z * slideSpeed)
		end
	end

	local baseSpeed = MovementConfig.WalkSpeed
	local fovBonus = 0
	local offset = MovementConfig.StandingCameraOffset
	if sliding then
		baseSpeed = MovementConfig.WalkSpeed
		fovBonus = MovementConfig.SlideFOV - MovementConfig.BaseFOV
		offset = MovementConfig.SlideCameraOffset
		hum.HipHeight = math.max(0.9, defaultHipHeight - 0.75)
	elseif crouched then
		baseSpeed = MovementConfig.CrouchSpeed
		offset = MovementConfig.CrouchCameraOffset
		hum.HipHeight = math.max(1.15, defaultHipHeight - 0.5)
	else
		hum.HipHeight = defaultHipHeight
		if sprintHeld and hum.MoveDirection.Magnitude > 0.1 then
			baseSpeed = MovementConfig.SprintSpeed
			fovBonus = MovementConfig.SprintFOV - MovementConfig.BaseFOV
		end
	end

	hum.WalkSpeed = baseSpeed * weaponSpeedMult
	if hum.FloorMaterial ~= Enum.Material.Air and not sliding and hum.MoveDirection.Magnitude > 0.15 then
		local cadence = if sprintHeld then 0.30 elseif crouched then 0.55 else 0.40
		stepTimer += dt
		if stepTimer >= cadence then
			stepTimer = 0
			SoundController.Play("Footstep", nil, if crouched then 0.12 else 0.22, 0.92 + math.random() * 0.16)
		end
	else
		stepTimer = 0.25
	end
	CameraController.SetMovementFOVBonus(fovBonus)
	CameraController.SetCameraOffset(offset)
end

function MovementController.Start()
	if localPlayer.Character then onCharacterAdded(localPlayer.Character) end
	localPlayer.CharacterAdded:Connect(onCharacterAdded)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
			MovementController.SetSprint(true)
		elseif input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.ButtonB then
			MovementController.TrySlideOrCrouch(true)
		elseif input.KeyCode == Enum.KeyCode.Space then
			if sliding then stopSlide() end
			crouched = false
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
			MovementController.SetSprint(false)
		end
	end)
	RunService.Heartbeat:Connect(onHeartbeat)
end

return MovementController
