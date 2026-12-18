--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local WeaponDefinitions = require(ReplicatedStorage.Shared.Config.WeaponDefinitions)
local CosmeticsConfig = require(ReplicatedStorage.Shared.Config.CosmeticsConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)
local FXPool = require(ReplicatedStorage.Shared.FXPool)
local Types = require(ReplicatedStorage.Shared.Config.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CameraController = require(script.Parent.CameraController)
local MovementController = require(script.Parent.MovementController)
local SoundController = require(script.Parent.SoundController)

local WeaponController = {}

local localPlayer = Players.LocalPlayer
local remoteMap: Remotes.RemoteMap
local rng = Random.new()

local equippedSlot = 1
local equippedWeaponId = "AssaultRifle"
local equippedSkinId = "Default"
local equippedCharmId = "None"
local currentLoadout: { [number]: string } = { [1] = "AssaultRifle", [2] = "Pistol", [3] = "CombatKnife" }
local ammo = 30
local reserve = 120
local isReloading = false
local reloadDuration = 1
local reloadEndTime = 0
local equipReadyTime = 0

local fireHeld = false
local adsHeld = false
local lastShotTime = 0
local shotIndex = 0
local burstToken = 0
local inspectTimer = 0

local viewmodel: Model? = nil
local vmParts: { { Part: BasePart, BaseOffset: CFrame } } = {}
local muzzlePart: BasePart? = nil
local magPart: BasePart? = nil
local slidePart: BasePart? = nil
local flashA: BasePart? = nil
local flashB: BasePart? = nil
local flashLight: PointLight? = nil
local accentParts: { BasePart } = {}

local adsAlpha = 0
local kickZ = 0
local kickPitch = 0
local slideKick = 0
local knifeSwingAlpha = 0
local swayOffset = Vector2.zero
local muzzleFlashTimer = 0
local flashSpin = 0
local animClock = 0
local prevCamPosY = 0
local vertInertia = 0

local activeBulletHoles: { Part } = {}
local MAX_BULLET_HOLES = 32

export type HUDHooks = {
	OnStateChanged: ((def: Types.WeaponDefinition, skinId: string, slot: number, loadout: { [number]: string }, ammo: number, reserve: number, reloading: boolean) -> ())?,
	OnReloadProgress: ((pct: number) -> ())?,
	OnCrosshairSpread: ((spreadPx: number, adsAlpha: number, style: Types.CrosshairStyle) -> ())?,
	OnScopeChanged: ((active: boolean) -> ())?,
	OnHitConfirm: ((payload: Types.HitConfirmPayload) -> ())?,
	OnDamageTaken: ((payload: Types.DamageTakenPayload) -> ())?,
	OnKillFeed: ((payload: Types.KillFeedPayload) -> ())?,
}
local hudHooks: HUDHooks = {}
function WeaponController.SetHUDHooks(hooks: HUDHooks) hudHooks = hooks end

local function rebuildViewmodel(weaponId: string, skinId: string, charmId: string)
	if viewmodel then viewmodel:Destroy(); viewmodel = nil end
	vmParts = {}; accentParts = {}
	muzzlePart = nil; magPart = nil; slidePart = nil; flashA = nil; flashB = nil; flashLight = nil
	local def = WeaponDefinitions.GetWeapon(weaponId)
	if not def then return end

	local model, muzzle, mag, slide, accents = WeaponModelBuilder.Build(weaponId, skinId, true, charmId)
	muzzlePart = muzzle; magPart = mag; slidePart = slide; accentParts = accents
	flashA = model:FindFirstChild("FlashA") :: BasePart?
	flashB = model:FindFirstChild("FlashB") :: BasePart?
	flashLight = muzzle:FindFirstChild("MuzzleLight") :: PointLight?

	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			local off = desc:GetAttribute("LocalOffset")
			table.insert(vmParts, { Part = desc, BaseOffset = if typeof(off) == "CFrame" then off else CFrame.new() })
		end
	end
	model.Parent = Workspace.CurrentCamera or Workspace
	viewmodel = model
	MovementController.SetWeaponSpeedMultiplier(def.MoveSpeedMult)
end

local function spawnTracer(fromPos: Vector3, toPos: Vector3, color: Color3)
	local dist = (toPos - fromPos).Magnitude
	if dist < 1.2 then return end
	local beam = FXPool.Acquire("Tracer", 24, function()
		local p = Instance.new("Part")
		p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CastShadow = false
		p.Material = Enum.Material.Neon
		return p
	end)
	beam.Color = color
	beam.Transparency = 0.15
	beam.Size = Vector3.new(0.045, 0.045, dist)
	beam.CFrame = CFrame.lookAt(fromPos:Lerp(toPos, 0.5), toPos)
	task.delay(0.048, function() FXPool.Release(beam) end)
end

local function spawnShellCasing(ejectCF: CFrame)
	local shell = FXPool.Acquire("Casing", 20, function()
		local p = Instance.new("Part")
		p.Size = Vector3.new(0.06, 0.06, 0.16)
		p.Color = Color3.fromRGB(228, 184, 72); p.Material = Enum.Material.Metal; p.Reflectance = 0.5
		p.CanCollide = false; p.CanQuery = false; p.CastShadow = false
		return p
	end)
	shell.Anchored = false
	shell.CFrame = ejectCF
	shell.AssemblyLinearVelocity = ejectCF.RightVector * rng:NextNumber(8, 13) + Vector3.new(0, rng:NextNumber(4, 7), 0)
	shell.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-18, 18), rng:NextNumber(-18, 18), rng:NextNumber(-18, 18))
	task.delay(0.75, function() FXPool.Release(shell) end)
end

local function spawnImpactFX(pos: Vector3, normal: Vector3, matName: string, isEntity: boolean)
	if matName == "Air" then return end
	if not isEntity then
		local hole = FXPool.Acquire("Hole", MAX_BULLET_HOLES, function()
			local p = Instance.new("Part")
			p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CastShadow = false
			p.Size = Vector3.new(0.28, 0.28, 0.04); p.Color = Color3.fromRGB(18, 18, 22)
			p.Material = Enum.Material.SmoothPlastic
			return p
		end)
		hole.Transparency = 0.25
		hole.CFrame = CFrame.lookAt(pos + normal * 0.02, pos + normal * 1.02)
		table.insert(activeBulletHoles, hole)
		while #activeBulletHoles > MAX_BULLET_HOLES do
			local old = table.remove(activeBulletHoles, 1)
			if old then FXPool.Release(old) end
		end
	end

	local burstColor = if isEntity then Color3.fromRGB(255, 195, 70)
		elseif matName == "Snow" or matName == "Ice" then Color3.fromRGB(220, 240, 255)
		elseif matName == "Sand" or matName == "Sandstone" then Color3.fromRGB(228, 194, 132)
		elseif matName == "Metal" or matName == "DiamondPlate" then Color3.fromRGB(255, 215, 110)
		else Color3.fromRGB(190, 196, 206)

	for _ = 1, 4 do
		local spark = FXPool.Acquire("Spark", 36, function()
			local p = Instance.new("Part")
			p.CanCollide = false; p.CanQuery = false; p.CastShadow = false
			return p
		end)
		spark.Anchored = false
		spark.Material = if isEntity or matName == "Metal" then Enum.Material.Neon else Enum.Material.SmoothPlastic
		spark.Color = burstColor
		local s = rng:NextNumber(0.06, 0.14)
		spark.Size = Vector3.new(s, s, s)
		spark.Position = pos + normal * 0.1
		spark.AssemblyLinearVelocity = normal * rng:NextNumber(6, 15) + Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(2, 9), rng:NextNumber(-7, 7))
		task.delay(0.22, function() FXPool.Release(spark) end)
	end
end

local function spawnKillEffectFX(pos: Vector3, effectId: string)
	local def = CosmeticsConfig.GetKillEffect(effectId)
	for i = 1, 12 do
		local shard = FXPool.Acquire("KillShard", 32, function()
			local p = Instance.new("Part")
			p.CanCollide = false; p.CanQuery = false; p.CastShadow = false; p.Material = Enum.Material.Neon
			return p
		end)
		shard.Anchored = false
		shard.Color = if i % 2 == 0 then def.Color else def.SecondaryColor
		local sz = rng:NextNumber(0.18, 0.42)
		shard.Size = Vector3.new(sz, sz, sz)
		shard.Position = pos
		local ang = (i / 12) * math.pi * 2
		shard.AssemblyLinearVelocity = Vector3.new(math.cos(ang) * rng:NextNumber(10, 20), rng:NextNumber(6, 18), math.sin(ang) * rng:NextNumber(10, 20))
		shard.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12))
		task.delay(0.55, function() FXPool.Release(shard) end)
	end
end

local function notifyHUD()
	local def = WeaponDefinitions.GetWeapon(equippedWeaponId)
	if def and hudHooks.OnStateChanged then
		hudHooks.OnStateChanged(def, equippedSkinId, equippedSlot, currentLoadout, ammo, reserve, isReloading)
	end
end

local function executeSingleShot(def: Types.WeaponDefinition)
	if not CameraController.IsFirstPersonLocked() then return end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	inspectTimer = 0
	local origin = cam.CFrame.Position
	local look = cam.CFrame.LookVector

	remoteMap.RequestFire:FireServer(def.Id, origin, look, adsHeld and adsAlpha > 0.4)
	lastShotTime = os.clock(); shotIndex += 1
	if def.MagazineSize > 0 then ammo = math.max(0, ammo - 1) end
	SoundController.Play(`Fire_{def.Id}`, nil, 0.45, rng:NextNumber(0.95, 1.05))

	if def.FireMode == "Melee" then
		knifeSwingAlpha = 1.0; kickPitch -= 0.2; CameraController.AddScreenShake(0.25)
	else
		kickZ = math.min(0.42, kickZ + 0.20); kickPitch += 0.085; slideKick = 0.22; muzzleFlashTimer = 0.05; flashSpin = rng:NextNumber(0, math.pi)
		local pat = def.RecoilPattern
		local patYaw = if pat and #pat > 0 then pat[((shotIndex - 1) % #pat) + 1] else 0
		CameraController.AddRecoil(def.RecoilPitch, patYaw + rng:NextNumber(-def.RecoilYawRange * 0.45, def.RecoilYawRange * 0.45), def.RecoilRecovery)
		if def.Id == "SniperRifle" or def.Id == "Shotgun" then CameraController.AddScreenShake(0.65)
		elseif def.Id == "Revolver" then CameraController.AddScreenShake(0.4) end

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local excludeList: { Instance } = { FXPool.GetFolder() }
		if localPlayer.Character then table.insert(excludeList, localPlayer.Character) end
		if cam then table.insert(excludeList, cam) end
		params.FilterDescendantsInstances = excludeList
		local ray = Workspace:Raycast(origin, look * math.min(def.Range, 360), params)
		local endPos = if ray then ray.Position else (origin + look * math.min(def.Range, 200))

		if muzzlePart then
			local skin = WeaponDefinitions.GetSkin(equippedSkinId)
			local col = if equippedSkinId == "Default" then def.AccentColor else skin.AccentColor
			spawnTracer(muzzlePart.Position, endPos, col)
			if def.Id ~= "Revolver" and def.Id ~= "Shotgun" then
				spawnShellCasing(muzzlePart.CFrame * CFrame.new(0.2, 0.05, def.BarrelLength * 0.72))
			end
		end
		if ray then
			local hitHum = ray.Instance:FindFirstAncestorOfClass("Model")
			local isEnt = hitHum ~= nil and hitHum:FindFirstChildOfClass("Humanoid") ~= nil
			spawnImpactFX(ray.Position, ray.Normal, ray.Material.Name, isEnt)
		end
	end
	notifyHUD()
end

local function tryFire()
	if not CameraController.IsFirstPersonLocked() then return end
	local def = WeaponDefinitions.GetWeapon(equippedWeaponId)
	if not def then return end
	if isReloading or Workspace:GetServerTimeNow() < equipReadyTime then return end
	if def.MagazineSize > 0 and ammo <= 0 then
		SoundController.Play("EmptyClick", nil, 0.4)
		WeaponController.Reload()
		return
	end
	if (os.clock() - lastShotTime) < (60 / def.FireRateRPM) then return end
	if def.FireMode == "Burst" then
		burstToken += 1; local myToken = burstToken
		task.spawn(function()
			for i = 1, def.BurstCount do
				if burstToken ~= myToken or isReloading or (def.MagazineSize > 0 and ammo <= 0) or not CameraController.IsFirstPersonLocked() then break end
				executeSingleShot(def)
				if i < def.BurstCount then task.wait(def.BurstDelay) end
			end
		end)
	else
		executeSingleShot(def)
	end
end

function WeaponController.EquipSlot(slot: number)
	if slot < 1 or slot > 3 then return end
	burstToken += 1; shotIndex = 0; inspectTimer = 0
	remoteMap.RequestEquip:FireServer(slot)
end
function WeaponController.CycleSlot() WeaponController.EquipSlot((equippedSlot % 3) + 1) end
function WeaponController.Inspect()
	if not isReloading and not adsHeld then inspectTimer = 2.0 end
end
function WeaponController.Reload()
	local def = WeaponDefinitions.GetWeapon(equippedWeaponId)
	if not def or def.MagazineSize <= 0 or isReloading or ammo >= def.MagazineSize or reserve <= 0 then return end
	burstToken += 1; shotIndex = 0; inspectTimer = 0
	SoundController.Play("Reload", nil, 0.4)
	remoteMap.RequestReload:FireServer()
end
function WeaponController.SetFireHeld(held: boolean) fireHeld = held; if held then tryFire() end end
function WeaponController.SetADS(held: boolean) adsHeld = held; if held then inspectTimer = 0 end end

local function updateViewmodel(dt: number)
	animClock += dt
	local def = WeaponDefinitions.GetWeapon(equippedWeaponId)
	local cam = Workspace.CurrentCamera
	if not (def and cam) then return end

	local visible = CameraController.IsFirstPersonLocked()
	if not visible then
		if viewmodel then viewmodel.Parent = nil end
		fireHeld = false; adsHeld = false; inspectTimer = 0
		CameraController.SetADS(false, nil)
		if hudHooks.OnScopeChanged then hudHooks.OnScopeChanged(false) end
		return
	end

	local targetAds = if adsHeld and not isReloading and def.FireMode ~= "Melee" then 1 else 0
	adsAlpha += (targetAds - adsAlpha) * math.min(1, dt / math.max(0.04, def.ADSTime))
	CameraController.SetADS(targetAds == 1, def.ADSFOV)

	local scopeActive = def.HasScopeOverlay and adsAlpha > 0.78
	if hudHooks.OnScopeChanged then hudHooks.OnScopeChanged(scopeActive) end
	if viewmodel then viewmodel.Parent = if scopeActive then nil else cam end

	if hudHooks.OnCrosshairSpread then
		local spreadDeg = def.HipSpreadDeg + (def.ADSSpreadDeg - def.HipSpreadDeg) * adsAlpha
		hudHooks.OnCrosshairSpread(spreadDeg * 5.2, adsAlpha, def.CrosshairStyle)
	end
	if isReloading and hudHooks.OnReloadProgress then
		local remaining = math.max(0, reloadEndTime - Workspace:GetServerTimeNow())
		hudHooks.OnReloadProgress(math.clamp(1 - (remaining / math.max(0.1, reloadDuration)), 0, 1))
	end
	if fireHeld and (def.FireMode == "Auto" or def.FireMode == "Burst" or def.FireMode == "Melee") then tryFire() end
	if (os.clock() - lastShotTime) > 0.35 then shotIndex = 0 end
	if inspectTimer > 0 then inspectTimer = math.max(0, inspectTimer - dt) end

	if muzzleFlashTimer > 0 then
		muzzleFlashTimer -= dt
		if flashLight then flashLight.Brightness = 5.5 end
		if flashA then flashA.Transparency = 0.08 end
		if flashB then flashB.Transparency = 0.12 end
	else
		if flashLight then flashLight.Brightness = 0 end
		if flashA then flashA.Transparency = 1 end
		if flashB then flashB.Transparency = 1 end
	end

	local skin = WeaponDefinitions.GetSkin(equippedSkinId)
	if skin.Animated then
		if skin.AnimMode == "Rainbow" then
			local hue = (animClock * 0.28) % 1
			for _, ap in accentParts do ap.Color = Color3.fromHSV(hue, 0.82, 1) end
		elseif skin.AnimMode == "Pulse" then
			local glow = 0.6 + 0.4 * math.sin(animClock * 5.2)
			for _, ap in accentParts do ap.Color = Color3.new(skin.AccentColor.R * glow, skin.AccentColor.G * glow, skin.AccentColor.B * glow) end
		elseif skin.AnimMode == "Ember" then
			local heat = 0.5 + 0.5 * math.sin(animClock * 7.5)
			for _, ap in accentParts do ap.Color = Color3.fromRGB(255, math.floor(60 + heat * 120), 20) end
		end
	end

	if not (viewmodel and viewmodel.Parent) then return end

	local md = UserInputService:GetMouseDelta()
	swayOffset = swayOffset:Lerp(Vector2.new(math.clamp(-md.X * 0.004, -0.14, 0.14), math.clamp(md.Y * 0.004, -0.14, 0.14)), math.min(1, dt * 11))
	local camY = cam.CFrame.Position.Y
	vertInertia = vertInertia * math.max(0, 1 - dt * 10) + math.clamp(-(camY - prevCamPosY) * 0.25, -0.12, 0.12)
	prevCamPosY = camY

	kickZ *= math.max(0, 1 - dt * 15); kickPitch *= math.max(0, 1 - dt * 13); slideKick *= math.max(0, 1 - dt * 18)
	knifeSwingAlpha = math.max(0, knifeSwingAlpha - dt * 5.2)

	local moveScale = if MovementController.IsSprinting() then 1.0 elseif MovementController.IsMoving() then 0.55 else 0.12
	local bobFreq = if MovementController.IsSprinting() then 11 else 6.5
	local bobX = math.cos(animClock * bobFreq) * 0.032 * moveScale * (1 - adsAlpha * 0.85)
	local bobY = math.abs(math.sin(animClock * bobFreq)) * 0.032 * moveScale * (1 - adsAlpha * 0.85)

	local reloadProg = if isReloading then math.clamp(1 - (reloadEndTime - Workspace:GetServerTimeNow()) / math.max(0.1, reloadDuration), 0, 1) else 0
	local reloadDip = if isReloading then -0.42 * math.sin(reloadProg * math.pi) else 0
	local reloadRoll = if isReloading then -0.52 * math.sin(reloadProg * math.pi) else 0
	local sprintYaw = if MovementController.IsSprinting() and adsAlpha < 0.2 and not isReloading then 0.34 else 0
	local slideCant = if MovementController.IsSliding() and adsAlpha < 0.3 then 0.58 else 0
	local inspAlpha = if inspectTimer > 0 then math.sin((inspectTimer / 2.0) * math.pi) else 0
	local knifeSlashYaw = math.sin(knifeSwingAlpha * math.pi) * -0.95
	local knifeSlashZ = math.sin(knifeSwingAlpha * math.pi) * -0.42

	local pos = def.ViewmodelOffset:Lerp(def.ADSOffset, adsAlpha)
		+ Vector3.new(swayOffset.X + bobX - inspAlpha * 0.32, swayOffset.Y + bobY + vertInertia + reloadDip + inspAlpha * 0.16, kickZ + knifeSlashZ + inspAlpha * 0.22)
	local baseCF = cam.CFrame * CFrame.new(pos) * CFrame.Angles(kickPitch + inspAlpha * 0.12, -sprintYaw + knifeSlashYaw + inspAlpha * 0.85, reloadRoll + slideCant + inspAlpha * 0.42)

	for _, entry in vmParts do
		local extra = CFrame.new()
		if entry.Part == magPart and isReloading then extra = CFrame.new(0, -0.75 * math.sin(reloadProg * math.pi), 0)
		elseif entry.Part == slidePart then extra = CFrame.new(0, 0, slideKick)
		elseif entry.Part == flashA or entry.Part == flashB then extra = CFrame.Angles(0, 0, flashSpin) end
		entry.Part.CFrame = baseCF * entry.BaseOffset * extra
	end
end

function WeaponController.Start(remotes: Remotes.RemoteMap)
	remoteMap = remotes

	remoteMap.StateSync.OnClientEvent:Connect(function(payload: Types.WeaponStateSync)
		local chId = payload.CharmId or "None"
		local changed = (payload.WeaponId ~= equippedWeaponId) or (payload.SkinId ~= equippedSkinId) or (chId ~= equippedCharmId)
		equippedSlot = payload.Slot; equippedWeaponId = payload.WeaponId; equippedSkinId = payload.SkinId or "Default"; equippedCharmId = chId
		if payload.Loadout then currentLoadout = payload.Loadout end
		ammo = payload.Ammo; reserve = payload.Reserve; isReloading = payload.IsReloading
		reloadEndTime = payload.ReloadEndTime; equipReadyTime = payload.EquipReadyTime
		local def = WeaponDefinitions.GetWeapon(equippedWeaponId)
		reloadDuration = if def then math.max(0.2, def.ReloadTime) else 1
		if changed then burstToken += 1; shotIndex = 0; rebuildViewmodel(equippedWeaponId, equippedSkinId, equippedCharmId) end
		notifyHUD()
	end)

	remoteMap.HitConfirm.OnClientEvent:Connect(function(payload: Types.HitConfirmPayload)
		SoundController.Play(if payload.IsKill then "KillConfirm" elseif payload.IsHeadshot then "Headshot" else "HitConfirm", nil, 0.5)
		spawnImpactFX(payload.WorldPos, payload.Normal, "Metal", true)
		if payload.IsKill then spawnKillEffectFX(payload.WorldPos, payload.KillEffectId or "Default") end
		if hudHooks.OnHitConfirm then hudHooks.OnHitConfirm(payload) end
	end)
	remoteMap.DamageTaken.OnClientEvent:Connect(function(payload: Types.DamageTakenPayload)
		CameraController.AddScreenShake(if payload.IsHeadshot then 0.9 else 0.45)
		if hudHooks.OnDamageTaken then hudHooks.OnDamageTaken(payload) end
	end)
	remoteMap.KillFeed.OnClientEvent:Connect(function(payload: Types.KillFeedPayload)
		if hudHooks.OnKillFeed then hudHooks.OnKillFeed(payload) end
	end)
	remoteMap.ReplicateShot.OnClientEvent:Connect(function(payload: Types.ShotReplicationPayload)
		local def = WeaponDefinitions.GetWeapon(payload.WeaponId)
		local skin = WeaponDefinitions.GetSkin(payload.SkinId or "Default")
		local color = if payload.SkinId and payload.SkinId ~= "Default" then skin.AccentColor elseif def then def.AccentColor else Color3.fromRGB(255, 220, 120)
		SoundController.Play(`Fire_{payload.WeaponId}`, payload.Origin, 0.34)
		for _, hit in payload.Hits do
			spawnTracer(payload.Origin, hit.Pos, color)
			if hit.Material ~= "Air" then spawnImpactFX(hit.Pos, hit.Normal, hit.Material, hit.HitEntity) end
		end
	end)
	remoteMap.SoundEvent.OnClientEvent:Connect(function(key, pos, vol) SoundController.Play(key, pos, vol) end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not CameraController.IsFirstPersonLocked() then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then WeaponController.SetFireHeld(true)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.ButtonL2 then WeaponController.SetADS(true)
		elseif input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonX then WeaponController.Reload()
		elseif input.KeyCode == Enum.KeyCode.F then WeaponController.Inspect()
		elseif input.KeyCode == Enum.KeyCode.One then WeaponController.EquipSlot(1)
		elseif input.KeyCode == Enum.KeyCode.Two then WeaponController.EquipSlot(2)
		elseif input.KeyCode == Enum.KeyCode.Three then WeaponController.EquipSlot(3) end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then WeaponController.SetFireHeld(false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.ButtonL2 then WeaponController.SetADS(false) end
	end)
	UserInputService.InputChanged:Connect(function(input, processed)
		if processed or input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
		if not CameraController.IsFirstPersonLocked() then return end
		WeaponController.EquipSlot(((equippedSlot - 1 + (if input.Position.Z > 0 then -1 else 1)) % 3) + 1)
	end)

	rebuildViewmodel(equippedWeaponId, equippedSkinId, equippedCharmId)
	notifyHUD()
	RunService:BindToRenderStep("StrikezoneViewmodel", Enum.RenderPriority.Camera.Value + 2, updateViewmodel)
end

return WeaponController
