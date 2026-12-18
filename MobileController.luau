--!strict
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CameraController = require(script.Parent.CameraController)
local MovementController = require(script.Parent.MovementController)
local WeaponController = require(script.Parent.WeaponController)

local MobileController = {}

local localPlayer = Players.LocalPlayer
local screenGui: ScreenGui
local container: Frame
local forceShow = false
local editMode = false
local activeCombat = false
local buttonScale = 1.0

local lookTouch: InputObject? = nil
local lastLookPos = Vector2.zero
local moveTouch: InputObject? = nil
local moveCenter = Vector2.zero
local fireTouch: InputObject? = nil
local adsToggled = false
local adsBtnRef: TextButton? = nil

local namedControls: { [string]: GuiObject } = {}
local defaultPositions: { [string]: UDim2 } = {}
local controlScales: { [string]: UIScale } = {}
local onSaveLayout: (({ [string]: { X: number, Y: number } }) -> ())? = nil

function MobileController.SetSaveLayoutCallback(cb: ({ [string]: { X: number, Y: number } }) -> ())
	onSaveLayout = cb
end

local function refreshVisibility()
	if container then container.Visible = (UserInputService.TouchEnabled or forceShow) and activeCombat end
end

function MobileController.SetCombatVisible(visible: boolean)
	activeCombat = visible
	if not visible then
		fireTouch = nil; lookTouch = nil; moveTouch = nil; adsToggled = false
		WeaponController.SetFireHeld(false); WeaponController.SetADS(false); MovementController.SetMobileMoveVector(Vector2.zero)
		if adsBtnRef then adsBtnRef.BackgroundColor3 = Color3.fromRGB(0, 155, 220) end
	end
	refreshVisibility()
end

function MobileController.SetForceShow(show: boolean) forceShow = show; refreshVisibility() end
function MobileController.SetEditMode(enabled: boolean) editMode = enabled end

function MobileController.SetButtonScale(scale: number)
	buttonScale = math.clamp(scale, 0.7, 1.35)
	for _, sc in controlScales do sc.Scale = buttonScale end
end

function MobileController.ApplySavedLayout(layout: { [string]: { X: number, Y: number } }?)
	if not layout then return end
	for key, coord in layout do
		local obj = namedControls[key]
		if obj and typeof(coord) == "table" and typeof(coord.X) == "number" and typeof(coord.Y) == "number" then
			obj.Position = UDim2.fromScale(coord.X, coord.Y)
		end
	end
end

function MobileController.ResetLayout()
	for key, pos in defaultPositions do
		if namedControls[key] then namedControls[key].Position = pos end
	end
	if onSaveLayout then onSaveLayout({}) end
end

local function makeDraggable(key: string, obj: GuiObject)
	namedControls[key] = obj
	defaultPositions[key] = obj.Position
	local sc = Instance.new("UIScale", obj)
	sc.Scale = buttonScale
	controlScales[key] = sc

	obj.InputBegan:Connect(function(inp)
		if editMode and (inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1) then
			local startPos = obj.Position; local startMouse = inp.Position
			local cam = Workspace.CurrentCamera
			local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
			local conn: RBXScriptConnection
			conn = UserInputService.InputChanged:Connect(function(moveInp)
				if moveInp.UserInputType == inp.UserInputType then
					local d = moveInp.Position - startMouse
					local sx = math.clamp((startPos.X.Scale * vp.X + startPos.X.Offset + d.X) / vp.X, 0.04, 0.96)
					local sy = math.clamp((startPos.Y.Scale * vp.Y + startPos.Y.Offset + d.Y) / vp.Y, 0.10, 0.94)
					obj.Position = UDim2.fromScale(sx, sy)
				end
			end)
			local endConn: RBXScriptConnection
			endConn = UserInputService.InputEnded:Connect(function(endInp)
				if endInp == inp then
					conn:Disconnect(); endConn:Disconnect()
					if onSaveLayout then
						local out: { [string]: { X: number, Y: number } } = {}
						for k, ctrl in namedControls do
							local cx = (ctrl.AbsolutePosition.X + ctrl.AbsoluteSize.X * 0.5) / math.max(1, vp.X)
							local cy = (ctrl.AbsolutePosition.Y + ctrl.AbsoluteSize.Y * 0.5) / math.max(1, vp.Y)
							out[k] = { X = math.clamp(cx, 0.04, 0.96), Y = math.clamp(cy, 0.10, 0.94) }
						end
						onSaveLayout(out)
					end
				end
			end)
		end
	end)
end

local function makeActionBtn(key: string, parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size; btn.Position = pos; btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.BackgroundColor3 = color; btn.BackgroundTransparency = 0.28
	btn.Font = Enum.Font.GothamBlack; btn.Text = text; btn.TextColor3 = Color3.fromRGB(245, 250, 255); btn.TextSize = 12
	btn.AutoButtonColor = true; btn.Parent = parent
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
	local stroke = Instance.new("UIStroke", btn); stroke.Color = Color3.new(1, 1, 1); stroke.Transparency = 0.7; stroke.Thickness = 1.5
	makeDraggable(key, btn)
	return btn
end

function MobileController.Start()
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "StrikezoneMobile"; screenGui.ResetOnSpawn = false; screenGui.IgnoreGuiInset = true; screenGui.DisplayOrder = 8
	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")
	container = Instance.new("Frame")
	container.Size = UDim2.fromScale(1, 1); container.BackgroundTransparency = 1; container.Visible = false; container.Parent = screenGui

	local lookZone = Instance.new("Frame")
	lookZone.Size = UDim2.fromScale(0.58, 1); lookZone.Position = UDim2.fromScale(0.42, 0); lookZone.BackgroundTransparency = 1; lookZone.Parent = container
	lookZone.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and not lookTouch and not editMode then
			lookTouch = input; lastLookPos = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)

	local joyBase = Instance.new("Frame")
	joyBase.Size = UDim2.fromOffset(124, 124); joyBase.Position = UDim2.new(0, 96, 1, -138); joyBase.AnchorPoint = Vector2.new(0.5, 0.5)
	joyBase.BackgroundColor3 = Color3.fromRGB(14, 20, 32); joyBase.BackgroundTransparency = 0.42; joyBase.Parent = container
	Instance.new("UICorner", joyBase).CornerRadius = UDim.new(1, 0)
	local jbStroke = Instance.new("UIStroke", joyBase); jbStroke.Color = Color3.fromRGB(0, 210, 255); jbStroke.Transparency = 0.65
	makeDraggable("JOY", joyBase)

	local joyKnob = Instance.new("Frame")
	joyKnob.Size = UDim2.fromOffset(52, 52); joyKnob.Position = UDim2.fromScale(0.5, 0.5); joyKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	joyKnob.BackgroundColor3 = Color3.fromRGB(0, 215, 255); joyKnob.BackgroundTransparency = 0.28; joyKnob.Parent = joyBase
	Instance.new("UICorner", joyKnob).CornerRadius = UDim.new(1, 0)
	joyBase.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and not moveTouch and not editMode then
			moveTouch = input; moveCenter = joyBase.AbsolutePosition + joyBase.AbsoluteSize * 0.5
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == lookTouch then
			local cur = Vector2.new(input.Position.X, input.Position.Y)
			local delta = cur - lastLookPos; lastLookPos = cur
			CameraController.ApplyLookDelta(delta.X * 1.35, delta.Y * 1.35)
		elseif input == moveTouch then
			local diff = Vector2.new(input.Position.X, input.Position.Y) - moveCenter
			local maxR = 48 * buttonScale
			local clamped = if diff.Magnitude > maxR then diff.Unit * maxR else diff
			joyKnob.Position = UDim2.new(0.5, clamped.X / buttonScale, 0.5, clamped.Y / buttonScale)
			MovementController.SetMobileMoveVector(Vector2.new(clamped.X / maxR, -clamped.Y / maxR))
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == lookTouch then lookTouch = nil
		elseif input == fireTouch then fireTouch = nil; WeaponController.SetFireHeld(false)
		elseif input == moveTouch then moveTouch = nil; joyKnob.Position = UDim2.fromScale(0.5, 0.5); MovementController.SetMobileMoveVector(Vector2.zero) end
	end)

	local fireBtn = makeActionBtn("FIRE", container, "FIRE", UDim2.fromOffset(78, 78), UDim2.new(1, -86, 1, -138), Color3.fromRGB(242, 68, 78))
	fireBtn.InputBegan:Connect(function(i)
		if not editMode and not fireTouch and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1) then
			fireTouch = i; WeaponController.SetFireHeld(true)
		end
	end)
	local adsBtn = makeActionBtn("ADS", container, "ADS", UDim2.fromOffset(58, 58), UDim2.new(1, -172, 1, -168), Color3.fromRGB(0, 155, 220))
	adsBtnRef = adsBtn
	adsBtn.Activated:Connect(function()
		if editMode then return end
		adsToggled = not adsToggled; WeaponController.SetADS(adsToggled)
		adsBtn.BackgroundColor3 = if adsToggled then Color3.fromRGB(0, 225, 255) else Color3.fromRGB(0, 155, 220)
	end)
	makeActionBtn("JUMP", container, "JUMP", UDim2.fromOffset(58, 58), UDim2.new(1, -76, 1, -228), Color3.fromRGB(36, 46, 62)).Activated:Connect(function() if not editMode then MovementController.TriggerJump() end end)
	makeActionBtn("SLIDE", container, "SLIDE", UDim2.fromOffset(58, 58), UDim2.new(1, -172, 1, -92), Color3.fromRGB(36, 46, 62)).Activated:Connect(function() if not editMode then MovementController.TrySlideOrCrouch(true) end end)
	makeActionBtn("RELOAD", container, "RELOAD", UDim2.fromOffset(62, 44), UDim2.new(1, -252, 1, -124), Color3.fromRGB(42, 52, 68)).Activated:Connect(function() if not editMode then WeaponController.Reload() end end)
	makeActionBtn("SWAP", container, "SWAP", UDim2.fromOffset(62, 44), UDim2.new(1, -252, 1, -70), Color3.fromRGB(42, 52, 68)).Activated:Connect(function() if not editMode then WeaponController.CycleSlot() end end)
	makeActionBtn("INSPECT", container, "FX", UDim2.fromOffset(44, 44), UDim2.new(1, -76, 1, -296), Color3.fromRGB(48, 58, 78)).Activated:Connect(function() if not editMode then WeaponController.Inspect() end end)
	refreshVisibility()
end

return MobileController
