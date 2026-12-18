--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponDefinitions = require(ReplicatedStorage.Shared.Config.WeaponDefinitions)
local CosmeticsConfig = require(ReplicatedStorage.Shared.Config.CosmeticsConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)
local Types = require(ReplicatedStorage.Shared.Config.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AntiExploitService = require(script.Parent.AntiExploitService)
local DataService = require(script.Parent.DataService)
local ProgressionService = require(script.Parent.ProgressionService)

export type SlotRuntime = { WeaponId: string, Ammo: number, Reserve: number }

export type PlayerWeaponState = {
	Slots: { [number]: SlotRuntime },
	EquippedSlot: number,
	IsReloading: boolean,
	ReloadEndTime: number,
	EquipReadyTime: number,
	LastShotTime: number,
	BurstRemaining: number,
}

local WeaponService = {}
local states: { [Player]: PlayerWeaponState } = {}
local remoteMap: Remotes.RemoteMap

local function getEquippedSkin(player: Player, weaponId: string): string
	local profile = DataService.GetProfile(player)
	local skinId = profile.EquippedSkins[weaponId]
	if skinId and profile.OwnedSkins[skinId] and WeaponDefinitions.Skins[skinId] then return skinId end
	return "Default"
end

local function getEquippedCharm(player: Player): string
	local profile = DataService.GetProfile(player)
	local cId = profile.EquippedCharm
	if cId and profile.OwnedCharms[cId] and CosmeticsConfig.Charms[cId] then return cId end
	return "None"
end

local function getLoadoutMap(st: PlayerWeaponState): { [number]: string }
	return {
		[1] = st.Slots[1] and st.Slots[1].WeaponId or WeaponDefinitions.DefaultLoadout[1],
		[2] = st.Slots[2] and st.Slots[2].WeaponId or WeaponDefinitions.DefaultLoadout[2],
		[3] = st.Slots[3] and st.Slots[3].WeaponId or WeaponDefinitions.DefaultLoadout[3],
	}
end

local function updateThirdPersonProp(player: Player, weaponId: string, skinId: string, charmId: string)
	task.spawn(function()
		local char = player.Character
		if not char then return end
		local r15Hand = char:FindFirstChild("RightHand")
		local r6Arm = char:FindFirstChild("Right Arm")
		local hand = r15Hand or r6Arm or char:WaitForChild("RightHand", 2)
		if not (hand and hand:IsA("BasePart") and char.Parent) then return end
		local isR15 = (hand.Name == "RightHand")

		local old = char:FindFirstChild("EquippedWeaponProp")
		if old then old:Destroy() end

		local builtModel = WeaponModelBuilder.Build(weaponId, skinId, false, charmId)
		builtModel.Name = "EquippedWeaponProp"
		local primary = builtModel.PrimaryPart
		if not primary then builtModel:Destroy(); return end

		local gripOffset = if isR15
			then CFrame.new(0, -0.15, -0.35) * CFrame.Angles(math.rad(-82), 0, 0)
			else CFrame.new(0, -0.95, -0.35) * CFrame.Angles(math.rad(-90), 0, 0)

		local gripCF = hand.CFrame * gripOffset
		for _, desc in builtModel:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = false
				desc.CastShadow = true
				local off = desc:GetAttribute("LocalOffset")
				local rel = if typeof(off) == "CFrame" then off else CFrame.new()
				desc.CFrame = gripCF * rel
				if desc ~= primary then
					local w = Instance.new("WeldConstraint")
					w.Part0 = primary; w.Part1 = desc; w.Parent = desc
				end
			end
		end

		local handWeld = Instance.new("Weld")
		handWeld.Part0 = hand; handWeld.Part1 = primary; handWeld.C0 = gripOffset; handWeld.Parent = primary
		builtModel.Parent = char
	end)
end

local function buildStateFromProfile(player: Player): PlayerWeaponState
	local profile = DataService.GetProfile(player)
	local slots: { [number]: SlotRuntime } = {}
	for slotNum = 1, 3 do
		local weaponId = profile.Loadout[slotNum] or WeaponDefinitions.DefaultLoadout[slotNum]
		local def = WeaponDefinitions.GetWeapon(weaponId) or WeaponDefinitions.GetWeapon(WeaponDefinitions.DefaultLoadout[slotNum])
		assert(def, "Invalid default weapon")
		slots[slotNum] = { WeaponId = def.Id, Ammo = def.MagazineSize, Reserve = def.MaxReserve }
	end
	return {
		Slots = slots, EquippedSlot = 1, IsReloading = false,
		ReloadEndTime = 0, EquipReadyTime = 0, LastShotTime = 0, BurstRemaining = 0,
	}
end

local function pushSync(player: Player, rebuildProp: boolean)
	local st = states[player]
	if not st or not remoteMap or not player.Parent then return end
	local slotData = st.Slots[st.EquippedSlot]
	if not slotData then return end
	local skinId = getEquippedSkin(player, slotData.WeaponId)
	local charmId = getEquippedCharm(player)
	local payload: Types.WeaponStateSync = {
		Slot = st.EquippedSlot, WeaponId = slotData.WeaponId, SkinId = skinId, CharmId = charmId,
		Loadout = getLoadoutMap(st), Ammo = slotData.Ammo, Reserve = slotData.Reserve,
		IsReloading = st.IsReloading, ReloadEndTime = st.ReloadEndTime, EquipReadyTime = st.EquipReadyTime,
	}
	remoteMap.StateSync:FireClient(player, payload)
	if rebuildProp then updateThirdPersonProp(player, slotData.WeaponId, skinId, charmId) end
end

local function finalizeReloadIfDue(st: PlayerWeaponState, now: number)
	if not st.IsReloading or now < st.ReloadEndTime then return end
	local slotData = st.Slots[st.EquippedSlot]
	if slotData then
		local def = WeaponDefinitions.GetWeapon(slotData.WeaponId)
		if def and def.MagazineSize > 0 then
			local taken = math.min(def.MagazineSize - slotData.Ammo, slotData.Reserve)
			slotData.Ammo += taken; slotData.Reserve -= taken
		end
	end
	st.IsReloading = false; st.ReloadEndTime = 0
end

function WeaponService.EquipSlot(player: Player, slot: number): boolean
	if typeof(slot) ~= "number" or slot ~= math.floor(slot) then return false end
	local st = states[player]
	if not st or not st.Slots[slot] then return false end
	local def = WeaponDefinitions.GetWeapon(st.Slots[slot].WeaponId)
	if not def then return false end
	st.EquippedSlot = slot; st.IsReloading = false; st.ReloadEndTime = 0; st.BurstRemaining = 0
	st.EquipReadyTime = Workspace:GetServerTimeNow() + def.EquipTime
	pushSync(player, true)
	return true
end

function WeaponService.BeginReload(player: Player): boolean
	local st = states[player]
	if not st then return false end
	local now = Workspace:GetServerTimeNow()
	finalizeReloadIfDue(st, now)
	if st.IsReloading then return false end
	local slotData = st.Slots[st.EquippedSlot]
	local def = slotData and WeaponDefinitions.GetWeapon(slotData.WeaponId)
	if not (slotData and def) or def.MagazineSize <= 0 then return false end
	if slotData.Ammo >= def.MagazineSize or slotData.Reserve <= 0 then return false end
	st.IsReloading = true; st.BurstRemaining = 0; st.ReloadEndTime = now + def.ReloadTime
	pushSync(player, false)
	task.delay(def.ReloadTime + 0.02, function()
		if states[player] == st and st.IsReloading and Workspace:GetServerTimeNow() >= st.ReloadEndTime then
			finalizeReloadIfDue(st, Workspace:GetServerTimeNow())
			pushSync(player, false)
		end
	end)
	return true
end

function WeaponService.ValidateAndConsumeShot(player: Player, claimedWeaponId: string): (Types.WeaponDefinition?, string)
	local st = states[player]
	if not st then return nil, "Default" end
	local now = Workspace:GetServerTimeNow()
	finalizeReloadIfDue(st, now)
	local slotData = st.Slots[st.EquippedSlot]
	if not slotData or slotData.WeaponId ~= claimedWeaponId then return nil, "Default" end
	local def = WeaponDefinitions.GetWeapon(slotData.WeaponId)
	if not def or st.IsReloading or now < st.EquipReadyTime - 0.04 then return nil, "Default" end

	local minInterval = if def.FireMode == "Burst" and st.BurstRemaining > 0 then def.BurstDelay * 0.85 else (60 / def.FireRateRPM) * 0.86
	if (now - st.LastShotTime) < minInterval then return nil, "Default" end
	if def.MagazineSize > 0 then
		if slotData.Ammo <= 0 then pushSync(player, false); return nil, "Default" end
		slotData.Ammo -= 1
	end
	st.LastShotTime = now
	if def.FireMode == "Burst" then
		st.BurstRemaining = if st.BurstRemaining > 0 then st.BurstRemaining - 1 else math.max(0, def.BurstCount - 1)
	else
		st.BurstRemaining = 0
	end
	local skinId = getEquippedSkin(player, def.Id)
	pushSync(player, false)
	return def, skinId
end

function WeaponService.RefillAllSlots(player: Player)
	local st = states[player]
	if not st then WeaponService.ResetPlayer(player); return end
	for _, slotData in st.Slots do
		local def = WeaponDefinitions.GetWeapon(slotData.WeaponId)
		if def then slotData.Ammo = def.MagazineSize; slotData.Reserve = def.MaxReserve end
	end
	st.IsReloading = false; st.ReloadEndTime = 0; st.BurstRemaining = 0
	pushSync(player, true)
end

function WeaponService.ResetPlayer(player: Player)
	states[player] = buildStateFromProfile(player)
	pushSync(player, true)
end

function WeaponService.Start(remotes: Remotes.RemoteMap)
	remoteMap = remotes
	DataService.OnProfileLoaded(function(player) WeaponService.ResetPlayer(player) end)
	ProgressionService.SetCosmeticChangedHook(function(player) pushSync(player, true) end)
	ProgressionService.SetLoadoutChangedHook(function(player, slot, weaponId)
		local st = states[player]
		if not st then WeaponService.ResetPlayer(player); return end
		local def = WeaponDefinitions.GetWeapon(weaponId)
		if not def then return end
		st.Slots[slot] = { WeaponId = def.Id, Ammo = def.MagazineSize, Reserve = def.MaxReserve }
		if st.EquippedSlot == slot then
			st.IsReloading = false; st.BurstRemaining = 0; st.EquipReadyTime = Workspace:GetServerTimeNow() + def.EquipTime
		end
		pushSync(player, st.EquippedSlot == slot)
	end)

	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function() WeaponService.ResetPlayer(player) end)
		WeaponService.ResetPlayer(player)
	end)
	Players.PlayerRemoving:Connect(function(player) states[player] = nil end)
	remoteMap.RequestEquip.OnServerEvent:Connect(function(player, slot)
		if not AntiExploitService.CheckRateLimit(player, "Equip", 6, 8) then return end
		WeaponService.EquipSlot(player, slot)
	end)
	remoteMap.RequestReload.OnServerEvent:Connect(function(player)
		if not AntiExploitService.CheckRateLimit(player, "Reload", 4, 3) then return end
		WeaponService.BeginReload(player)
	end)
	for _, player in Players:GetPlayers() do WeaponService.ResetPlayer(player) end
end

return WeaponService
