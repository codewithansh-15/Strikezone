--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponDefinitions = require(ReplicatedStorage.Shared.Config.WeaponDefinitions)
local Types = require(ReplicatedStorage.Shared.Config.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AntiExploitService = require(script.Parent.AntiExploitService)
local DataService = require(script.Parent.DataService)
local WeaponService = require(script.Parent.WeaponService)

local CombatService = {}
local remoteMap: Remotes.RemoteMap
local canDamageHook: ((attacker: Player, victim: Player?, targetModel: Model) -> boolean)? = nil
local onKillHook: ((killer: Player, victim: Player?, weaponId: string, isHeadshot: boolean) -> ())? = nil

local REPLICATE_RADIUS = 360
local rng = Random.new()

function CombatService.SetCanDamageHook(hook: (attacker: Player, victim: Player?, targetModel: Model) -> boolean)
	canDamageHook = hook
end
function CombatService.SetOnKillHook(hook: (killer: Player, victim: Player?, weaponId: string, isHeadshot: boolean) -> ())
	onKillHook = hook
end

local function computeSpreadDirection(forward: Vector3, spreadDeg: number): Vector3
	if spreadDeg <= 0 then return forward end
	local ref = math.abs(forward.Y) > 0.99 and Vector3.new(1, 0, 0) or Vector3.new(0, 1, 0)
	local right = forward:Cross(ref).Unit
	local up = right:Cross(forward).Unit
	local angle = rng:NextNumber(0, math.pi * 2)
	local radius = math.tan(math.rad(spreadDeg)) * math.sqrt(rng:NextNumber())
	return (forward + right * (math.cos(angle) * radius) + up * (math.sin(angle) * radius)).Unit
end

local function resolveTargetFromInstance(inst: Instance): (Model?, Humanoid?)
	if inst:FindFirstAncestorOfClass("Accessory") then return nil, nil end
	local model = inst:FindFirstAncestorOfClass("Model")
	while model do
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum then return model, hum end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil, nil
end

local function handleShot(player: Player, weaponId: any, origin: any, direction: any, isADS: any)
	if not AntiExploitService.CheckRateLimit(player, "Fire", 10, 24) then return end
	if typeof(weaponId) ~= "string" then return end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local attackerRoot = char and char:FindFirstChild("HumanoidRootPart")
	if not (char and hum and hum.Health > 0 and attackerRoot and attackerRoot:IsA("BasePart")) then return end

	local unitDir = AntiExploitService.ValidateShotDirection(direction)
	if not unitDir then return end
	if not AntiExploitService.ValidateShotOrigin(player, origin) then return end

	local def, skinId = WeaponService.ValidateAndConsumeShot(player, weaponId)
	if not def then return end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { char }
	rayParams.IgnoreWater = true

	local spread = if isADS == true then def.ADSSpreadDeg else def.HipSpreadDeg
	local hits: { Types.ShotHitSurface } = {}
	local targetTotals: { [Humanoid]: { Damage: number, Headshot: boolean, Model: Model, Pos: Vector3, Normal: Vector3 } } = {}

	local pellets = math.max(1, def.PelletCount)
	for _ = 1, pellets do
		local shotDir = computeSpreadDirection(unitDir, spread)
		local result: RaycastResult?
		if def.FireMode == "Melee" then
			result = Workspace:Raycast(origin, shotDir * def.Range, rayParams)
			if not result then
				result = Workspace:Spherecast(origin - shotDir * 0.25, 0.9, shotDir * (def.Range + 0.25), rayParams)
			end
		else
			result = Workspace:Raycast(origin, shotDir * def.Range, rayParams)
		end

		if result then
			local targetModel, targetHum = resolveTargetFromInstance(result.Instance)
			local hitEntity = false
			if targetModel and targetHum and targetHum.Health > 0 then
				local victimPlayer = Players:GetPlayerFromCharacter(targetModel)
				local allowed = if canDamageHook
					then canDamageHook(player, victimPlayer, targetModel)
					else (victimPlayer ~= player)

				if allowed then
					hitEntity = true
					local isHeadshot = (result.Instance.Name == "Head")
					local falloff = WeaponDefinitions.ComputeFalloffMultiplier(def, result.Distance)
					local dmg = def.Damage * falloff * (if isHeadshot then def.HeadshotMultiplier else 1.0)
					local entry = targetTotals[targetHum]
					if entry then
						entry.Damage += dmg
						entry.Headshot = entry.Headshot or isHeadshot
						entry.Pos = result.Position
						entry.Normal = result.Normal
					else
						targetTotals[targetHum] = { Damage = dmg, Headshot = isHeadshot, Model = targetModel, Pos = result.Position, Normal = result.Normal }
					end
				end
			end
			table.insert(hits, { Pos = result.Position, Normal = result.Normal, Material = result.Material.Name, HitEntity = hitEntity })
		else
			table.insert(hits, { Pos = origin + shotDir * math.min(def.Range, 220), Normal = -shotDir, Material = "Air", HitEntity = false })
		end
	end

	for targetHum, info in targetTotals do
		local beforeHealth = targetHum.Health
		local finalDamage = math.round(info.Damage * 10) / 10
		targetHum:TakeDamage(finalDamage)
		local killed = beforeHealth > 0 and targetHum.Health <= 0
		local victimPlayer = Players:GetPlayerFromCharacter(info.Model)

		local killFxId = DataService.GetProfile(player).EquippedKillEffect or "Default"
		local hitPayload: Types.HitConfirmPayload = {
			Damage = finalDamage, IsHeadshot = info.Headshot, IsKill = killed, KillEffectId = killFxId,
			VictimName = if victimPlayer then victimPlayer.Name else info.Model.Name,
			WorldPos = info.Pos, Normal = info.Normal,
		}
		remoteMap.HitConfirm:FireClient(player, hitPayload)

		if victimPlayer then
			local dmgTaken: Types.DamageTakenPayload = { Damage = finalDamage, AttackerPos = attackerRoot.Position, IsHeadshot = info.Headshot }
			remoteMap.DamageTaken:FireClient(victimPlayer, dmgTaken)
		end

		if killed then
			if onKillHook then onKillHook(player, victimPlayer, def.Id, info.Headshot) end
			local killPayload: Types.KillFeedPayload = {
				KillerName = player.Name,
				VictimName = if victimPlayer then victimPlayer.Name else info.Model.Name,
				WeaponId = def.Id, IsHeadshot = info.Headshot, KillEffectId = killFxId,
			}
			remoteMap.KillFeed:FireAllClients(killPayload)
		end
	end

	local repPayload: Types.ShotReplicationPayload = { ShooterUserId = player.UserId, Origin = origin, Hits = hits, WeaponId = def.Id, SkinId = skinId }
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local otherRoot = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			if otherRoot and otherRoot:IsA("BasePart") and (otherRoot.Position - origin).Magnitude <= REPLICATE_RADIUS then
				remoteMap.ReplicateShot:FireClient(other, repPayload)
			end
		end
	end
end

function CombatService.Start(remotes: Remotes.RemoteMap)
	remoteMap = remotes
	remoteMap.RequestFire.OnServerEvent:Connect(handleShot)
end

return CombatService
