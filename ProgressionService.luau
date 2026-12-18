--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponDefinitions = require(ReplicatedStorage.Shared.Config.WeaponDefinitions)
local CosmeticsConfig = require(ReplicatedStorage.Shared.Config.CosmeticsConfig)
local BattlePassConfig = require(ReplicatedStorage.Shared.Config.BattlePassConfig)
local MissionConfig = require(ReplicatedStorage.Shared.Config.MissionConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local AntiExploitService = require(script.Parent.AntiExploitService)

local ProgressionService = {}
local remoteMap: Remotes.RemoteMap
local sessionStartTimes: { [Player]: number } = {}
local onLoadoutChanged: ((player: Player, slot: number, weaponId: string) -> ())? = nil
local onCosmeticChanged: ((player: Player) -> ())? = nil

function ProgressionService.SetLoadoutChangedHook(hook: (player: Player, slot: number, weaponId: string) -> ())
	onLoadoutChanged = hook
end
function ProgressionService.SetCosmeticChangedHook(hook: (player: Player) -> ())
	onCosmeticChanged = hook
end
function ProgressionService.XPForLevel(level: number): number
	return 200 + (level - 1) * 120
end

local function notify(player: Player, title: string, message: string, kind: string)
	if remoteMap and player.Parent then remoteMap.Notification:FireClient(player, title, message, kind) end
end

local function addXPAndCoinsInternal(player: Player, xp: number, coins: number, bpXP: number?)
	local profile = DataService.GetProfile(player)
	profile.XP += math.max(0, math.floor(xp))
	profile.Coins += math.max(0, math.floor(coins))
	if bpXP and bpXP > 0 then
		profile.BattlePassXP += math.floor(bpXP)
	end
	local leveledUp = false
	while profile.XP >= ProgressionService.XPForLevel(profile.Level) do
		profile.XP -= ProgressionService.XPForLevel(profile.Level)
		profile.Level += 1
		profile.Coins += 150
		leveledUp = true
	end
	if leveledUp then notify(player, "LEVEL UP", `Reached Level {profile.Level}! (+150 Coins)`, "success") end
	DataService.MarkDirty(player)
end

function ProgressionService.GrantXPAndCoins(player: Player, xp: number, coins: number, bpXP: number?)
	addXPAndCoinsInternal(player, xp, coins, bpXP)
	DataService.PushProfile(player)
end

local function grantRewardByType(player: Player, rType: string, rVal: string)
	local profile = DataService.GetProfile(player)
	if rType == "Coins" then
		profile.Coins += math.max(0, math.floor(tonumber(rVal) or 0))
	elseif rType == "Skin" and WeaponDefinitions.Skins[rVal] then
		profile.OwnedSkins[rVal] = true
	elseif rType == "Charm" and CosmeticsConfig.Charms[rVal] then
		profile.OwnedCharms[rVal] = true
	elseif rType == "KillEffect" and CosmeticsConfig.KillEffects[rVal] then
		profile.OwnedKillEffects[rVal] = true
	end
end

local function advanceMissions(player: Player, statKey: string, delta: number)
	local profile = DataService.GetProfile(player)
	for _, m in profile.Missions do
		if not m.Claimed and m.StatKey == statKey then
			m.Progress = math.min(m.Target, m.Progress + delta)
			if m.Progress >= m.Target then
				m.Claimed = true
				addXPAndCoinsInternal(player, m.RewardXP, m.RewardCoins, 150)
				notify(player, "MISSION COMPLETE", `{m.Title} (+{m.RewardCoins} C, +150 BP XP)`, "success")
			end
		end
	end
	local statsValue = (profile.Stats :: any)[statKey]
	if typeof(statsValue) == "number" then
		for _, ach in MissionConfig.Achievements do
			if ach.StatKey == statKey and not profile.Achievements[ach.Id] and statsValue >= ach.Target then
				profile.Achievements[ach.Id] = true
				profile.Coins += ach.RewardCoins
				DataService.MarkDirty(player)
				notify(player, "ACHIEVEMENT", `{ach.Title} (+{ach.RewardCoins} C)`, "gold")
			end
		end
	end
end

function ProgressionService.RecordKill(killer: Player, victim: Player?, weaponId: string, isHeadshot: boolean)
	if not victim then return end
	local profile = DataService.GetProfile(killer)
	profile.Stats.Kills += 1
	profile.Stats.WeaponKills[weaponId] = (profile.Stats.WeaponKills[weaponId] or 0) + 1
	profile.BattlePassXP += if isHeadshot then 35 else 25
	if isHeadshot then profile.Stats.Headshots += 1 end
	advanceMissions(killer, "Kills", 1)
	if isHeadshot then advanceMissions(killer, "Headshots", 1) end
	DataService.MarkDirty(killer)
	DataService.PushProfile(killer)
end

function ProgressionService.RecordDeath(victim: Player)
	local profile = DataService.GetProfile(victim)
	profile.Stats.Deaths += 1
	DataService.MarkDirty(victim)
	DataService.PushProfile(victim)
end

function ProgressionService.RecordMatchOutcome(player: Player, modeId: string, outcome: "WIN" | "LOSS" | "DRAW", kills: number, deaths: number, headshots: number): (number, number, number)
	local profile = DataService.GetProfile(player)
	profile.Stats.MatchesPlayed += 1
	if outcome == "WIN" then
		profile.Stats.Wins += 1
		if modeId == "Duel1v1" then profile.Stats.DuelWins += 1 end
		advanceMissions(player, "Wins", 1)
		if modeId == "Duel1v1" then advanceMissions(player, "DuelWins", 1) end
	elseif outcome == "LOSS" then
		profile.Stats.Losses += 1
	end
	advanceMissions(player, "MatchesPlayed", 1)

	local xp = 60 + kills * 22 + headshots * 10 + (if outcome == "WIN" then 110 elseif outcome == "DRAW" then 45 else 20)
	local coins = 25 + kills * 8 + headshots * 4 + (if outcome == "WIN" then 65 elseif outcome == "DRAW" then 25 else 10)
	local bpXP = 80 + kills * 18 + (if outcome == "WIN" then 120 elseif outcome == "DRAW" then 50 else 25)
	addXPAndCoinsInternal(player, xp, coins, bpXP)
	DataService.PushProfile(player)
	return xp, coins, bpXP
end

local function handleLoadoutAction(player: Player, action: any, payload: any)
	if not AntiExploitService.CheckRateLimit(player, "Loadout", 12, 10) then return end
	if typeof(action) ~= "string" or typeof(payload) ~= "table" then return end
	local profile = DataService.GetProfile(player)

	if action == "EquipWeapon" then
		local slot = payload.Slot
		local weaponId = payload.WeaponId
		if not AntiExploitService.IsFiniteNumber(slot) or slot ~= math.floor(slot) or typeof(weaponId) ~= "string" then return end
		local def = WeaponDefinitions.GetWeapon(weaponId)
		if not def or def.Slot ~= slot then return end
		profile.Loadout[slot] = weaponId
		DataService.MarkDirty(player); DataService.PushProfile(player)
		if onLoadoutChanged then onLoadoutChanged(player, slot, weaponId) end
		notify(player, "LOADOUT", `Equipped {def.DisplayName}`, "info")

	elseif action == "EquipSkin" then
		local weaponId, skinId = payload.WeaponId, payload.SkinId
		if typeof(weaponId) ~= "string" or typeof(skinId) ~= "string" then return end
		local def = WeaponDefinitions.GetWeapon(weaponId)
		if not def or not WeaponDefinitions.Skins[skinId] then return end
		if not profile.OwnedSkins[skinId] then notify(player, "LOCKED", "Unlock this finish in the Shop or Battle Pass.", "warn"); return end
		profile.EquippedSkins[weaponId] = skinId
		DataService.MarkDirty(player); DataService.PushProfile(player)
		if profile.Loadout[def.Slot] == weaponId and onLoadoutChanged then onLoadoutChanged(player, def.Slot, weaponId) end
		notify(player, "SKIN EQUIPPED", `{WeaponDefinitions.Skins[skinId].DisplayName} applied`, "info")

	elseif action == "BuySkin" then
		local skinId = payload.SkinId
		if typeof(skinId) ~= "string" then return end
		local skin = WeaponDefinitions.Skins[skinId]
		if not skin then return end
		if profile.OwnedSkins[skinId] then return end
		if profile.Coins < skin.CoinCost then notify(player, "COINS", `Need {skin.CoinCost} Coins.`, "warn"); return end
		profile.Coins -= skin.CoinCost; profile.OwnedSkins[skinId] = true
		DataService.MarkDirty(player); DataService.PushProfile(player)
		notify(player, "UNLOCKED", `Purchased {skin.DisplayName}!`, "success")

	elseif action == "EquipCharm" then
		local charmId = payload.CharmId
		if typeof(charmId) ~= "string" or not CosmeticsConfig.Charms[charmId] then return end
		if not profile.OwnedCharms[charmId] then notify(player, "LOCKED", "Buy this charm in Shop first.", "warn"); return end
		profile.EquippedCharm = charmId
		DataService.MarkDirty(player); DataService.PushProfile(player)
		if onCosmeticChanged then onCosmeticChanged(player) end
		notify(player, "CHARM EQUIPPED", CosmeticsConfig.Charms[charmId].DisplayName, "info")

	elseif action == "BuyCharm" then
		local charmId = payload.CharmId
		if typeof(charmId) ~= "string" then return end
		local ch = CosmeticsConfig.Charms[charmId]
		if not ch or profile.OwnedCharms[charmId] then return end
		if profile.Coins < ch.CoinCost then notify(player, "COINS", `Need {ch.CoinCost} Coins.`, "warn"); return end
		profile.Coins -= ch.CoinCost; profile.OwnedCharms[charmId] = true
		DataService.MarkDirty(player); DataService.PushProfile(player)
		notify(player, "CHARM UNLOCKED", ch.DisplayName, "success")

	elseif action == "EquipKillEffect" then
		local id = payload.KillEffectId
		if typeof(id) ~= "string" or not CosmeticsConfig.KillEffects[id] then return end
		if not profile.OwnedKillEffects[id] then notify(player, "LOCKED", "Buy this kill effect first.", "warn"); return end
		profile.EquippedKillEffect = id
		DataService.MarkDirty(player); DataService.PushProfile(player)
		notify(player, "KILL EFFECT", CosmeticsConfig.KillEffects[id].DisplayName, "info")

	elseif action == "BuyKillEffect" then
		local id = payload.KillEffectId
		if typeof(id) ~= "string" then return end
		local fx = CosmeticsConfig.KillEffects[id]
		if not fx or profile.OwnedKillEffects[id] then return end
		if profile.Coins < fx.CoinCost then notify(player, "COINS", `Need {fx.CoinCost} Coins.`, "warn"); return end
		profile.Coins -= fx.CoinCost; profile.OwnedKillEffects[id] = true
		DataService.MarkDirty(player); DataService.PushProfile(player)
		notify(player, "KILL FX UNLOCKED", fx.DisplayName, "success")

	elseif action == "BuyBattlePassCoins" then
		if profile.BattlePassOwned then return end
		if profile.Coins < BattlePassConfig.UnlockCoinsCost then
			notify(player, "COINS", `Need {BattlePassConfig.UnlockCoinsCost} Coins for Premium Pass.`, "warn")
			return
		end
		profile.Coins -= BattlePassConfig.UnlockCoinsCost
		profile.BattlePassOwned = true
		DataService.MarkDirty(player); DataService.PushProfile(player)
		notify(player, "BATTLE PASS", "Premium Track unlocked for Season 1!", "gold")

	elseif action == "ClaimBattlePassTier" then
		local tierNum = payload.Tier
		local isPrem = payload.Premium == true
		if not AntiExploitService.IsFiniteNumber(tierNum) then return end
		local tierDef = nil
		for _, t in BattlePassConfig.Tiers do
			if t.Tier == tierNum then tierDef = t; break end
		end
		if not tierDef then return end
		if profile.BattlePassXP < tierDef.XPRequired then
			notify(player, "LOCKED", `Need {tierDef.XPRequired} BP XP.`, "warn")
			return
		end
		if isPrem then
			if not profile.BattlePassOwned then notify(player, "PREMIUM", "Unlock the Premium Battle Pass first.", "warn"); return end
			if profile.BattlePassClaimedPrem[tierDef.Tier] then return end
			profile.BattlePassClaimedPrem[tierDef.Tier] = true
			grantRewardByType(player, tierDef.PremRewardType, tierDef.PremRewardValue)
			notify(player, "CLAIMED", `Tier {tierDef.Tier}: {tierDef.PremLabel}`, "gold")
		else
			if profile.BattlePassClaimedFree[tierDef.Tier] then return end
			profile.BattlePassClaimedFree[tierDef.Tier] = true
			grantRewardByType(player, tierDef.FreeRewardType, tierDef.FreeRewardValue)
			notify(player, "CLAIMED", `Tier {tierDef.Tier}: {tierDef.FreeLabel}`, "success")
		end
		DataService.MarkDirty(player); DataService.PushProfile(player)

	elseif action == "SaveCrosshair" then
		local c = profile.Crosshair
		if AntiExploitService.IsFiniteNumber(payload.ColorIndex) then c.ColorIndex = math.clamp(math.floor(payload.ColorIndex), 1, #WeaponDefinitions.CrosshairColors) end
		if AntiExploitService.IsFiniteNumber(payload.Gap) then c.Gap = math.clamp(math.floor(payload.Gap), 1, 24) end
		if AntiExploitService.IsFiniteNumber(payload.Length) then c.Length = math.clamp(math.floor(payload.Length), 2, 22) end
		if AntiExploitService.IsFiniteNumber(payload.Thickness) then c.Thickness = math.clamp(math.floor(payload.Thickness), 1, 6) end
		if AntiExploitService.IsFiniteNumber(payload.Opacity) then c.Opacity = math.clamp(payload.Opacity, 0.2, 1.0) end
		if typeof(payload.ShowDot) == "boolean" then c.ShowDot = payload.ShowDot end
		if typeof(payload.Dynamic) == "boolean" then c.Dynamic = payload.Dynamic end
		DataService.MarkDirty(player); DataService.PushProfile(player)

	elseif action == "SaveSettings" then
		local s = profile.Settings
		if AntiExploitService.IsFiniteNumber(payload.Sensitivity) then s.Sensitivity = math.clamp(payload.Sensitivity, 0.05, 1.2) end
		if AntiExploitService.IsFiniteNumber(payload.ADSSensitivityMult) then s.ADSSensitivityMult = math.clamp(payload.ADSSensitivityMult, 0.2, 1.0) end
		if AntiExploitService.IsFiniteNumber(payload.BaseFOV) then s.BaseFOV = math.clamp(math.floor(payload.BaseFOV), 65, 100) end
		if AntiExploitService.IsFiniteNumber(payload.MobileScale) then s.MobileScale = math.clamp(payload.MobileScale, 0.7, 1.35) end
		if typeof(payload.ForceMobileControls) == "boolean" then s.ForceMobileControls = payload.ForceMobileControls end
		if typeof(payload.MuteSounds) == "boolean" then s.MuteSounds = payload.MuteSounds end
		if typeof(payload.HitmarkersEnabled) == "boolean" then s.HitmarkersEnabled = payload.HitmarkersEnabled end
		if typeof(payload.GraphicsBoost) == "boolean" then s.GraphicsBoost = payload.GraphicsBoost end
		DataService.MarkDirty(player); DataService.PushProfile(player)

	elseif action == "SaveMobileLayout" then
		local layout = payload.Layout
		if typeof(layout) ~= "table" then return end
		local clean: { [string]: { X: number, Y: number } } = {}
		local validKeys = { FIRE = true, ADS = true, JUMP = true, SLIDE = true, RELOAD = true, SWAP = true, INSPECT = true, JOY = true }
		for k, v in layout do
			if typeof(k) == "string" and validKeys[k] and typeof(v) == "table" and AntiExploitService.IsFiniteNumber(v.X) and AntiExploitService.IsFiniteNumber(v.Y) then
				clean[k] = { X = math.clamp(v.X, 0.02, 0.98), Y = math.clamp(v.Y, 0.08, 0.96) }
			end
		end
		profile.MobileLayout = clean
		DataService.MarkDirty(player); DataService.PushProfile(player)
	end
end

function ProgressionService.Start(remotes: Remotes.RemoteMap)
	remoteMap = remotes
	remoteMap.LoadoutAction.OnServerEvent:Connect(handleLoadoutAction)
	Players.PlayerAdded:Connect(function(p) sessionStartTimes[p] = os.clock() end)
	Players.PlayerRemoving:Connect(function(p)
		local startT = sessionStartTimes[p]
		if startT then
			local prof = DataService.GetProfile(p)
			prof.Stats.PlaytimeSec += math.floor(os.clock() - startT)
			DataService.MarkDirty(p)
			sessionStartTimes[p] = nil
		end
	end)
	for _, p in Players:GetPlayers() do sessionStartTimes[p] = os.clock() end
end

return ProgressionService
