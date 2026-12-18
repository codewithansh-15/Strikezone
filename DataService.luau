--!strict
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Config.Types)
local WeaponDefinitions = require(ReplicatedStorage.Shared.Config.WeaponDefinitions)
local CosmeticsConfig = require(ReplicatedStorage.Shared.Config.CosmeticsConfig)
local MatchDefinitions = require(ReplicatedStorage.Shared.Config.MatchDefinitions)
local MissionConfig = require(ReplicatedStorage.Shared.Config.MissionConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local STORE_NAME = "STRIKEZONE_PlayerData_v3"
local AUTOSAVE_INTERVAL = 120
local MAX_RETRIES = 3
local SESSION_LOCK_TIMEOUT = 600 -- 10 minutes stale-lock recovery
local SERVER_JOB_ID = if game.JobId ~= "" then game.JobId else `STUDIO_{os.time()}`

local DataService = {}
local profiles: { [Player]: Types.PlayerProfile } = {}
local loaded: { [Player]: boolean } = {}
local dirty: { [Player]: boolean } = {}
local loadCallbacks: { (Player, Types.PlayerProfile) -> () } = {}
local remoteMap: Remotes.RemoteMap
local dataStore: DataStore? = nil
local usingMemoryFallback = false

local function getDayStamp(): number return math.floor(os.time() / 86400) end
local function getWeekStamp(): number return math.floor(os.time() / (86400 * 7)) end

local function defaultProfile(): Types.PlayerProfile
	local allMissions = MissionConfig.BuildDaily()
	for _, w in MissionConfig.BuildWeekly() do table.insert(allMissions, w) end
	return {
		Level = 1,
		XP = 0,
		Coins = 400,
		Rating = 1000,
		RankId = "Silver",
		SeasonId = MatchDefinitions.SeasonId,
		Loadout = { [1] = "AssaultRifle", [2] = "Pistol", [3] = "CombatKnife" },
		EquippedSkins = {},
		OwnedSkins = { Default = true },
		EquippedCharm = "None",
		OwnedCharms = { None = true },
		EquippedKillEffect = "Default",
		OwnedKillEffects = { Default = true },
		BattlePassXP = 0,
		BattlePassClaimedFree = {},
		BattlePassClaimedPrem = {},
		Crosshair = { ColorIndex = 2, Gap = 7, Length = 8, Thickness = 2, Opacity = 0.92, ShowDot = true, Dynamic = true },
		Settings = {
			Sensitivity = 0.22,
			ADSSensitivityMult = 0.55,
			BaseFOV = 80,
			ForceMobileControls = false,
			MuteSounds = false,
			HitmarkersEnabled = true,
			GraphicsBoost = true,
			MobileScale = 1.0,
		},
		MobileLayout = {},
		Stats = {
			Kills = 0, Deaths = 0, Wins = 0, Losses = 0, Headshots = 0,
			PlaytimeSec = 0, MatchesPlayed = 0, DuelWins = 0, WeaponKills = {},
		},
		Missions = allMissions,
		Achievements = {},
		MatchHistory = {},
		DailyResetDay = getDayStamp(),
		WeeklyResetWeek = getWeekStamp(),
		ProcessedReceipts = {},
		BattlePassOwned = false,
		VictoryEffectOwned = false,
	}
end

local function mergeMissing(target: any, template: any)
	for k, v in template do
		if target[k] == nil then
			if typeof(v) == "table" then
				local copy = {}
				mergeMissing(copy, v)
				target[k] = copy
			else
				target[k] = v
			end
		elseif typeof(v) == "table" and typeof(target[k]) == "table"
			and k ~= "Missions" and k ~= "MatchHistory" and k ~= "EquippedSkins"
			and k ~= "OwnedSkins" and k ~= "OwnedCharms" and k ~= "OwnedKillEffects"
			and k ~= "BattlePassClaimedFree" and k ~= "BattlePassClaimedPrem"
			and k ~= "MobileLayout" and k ~= "WeaponKills" and k ~= "Achievements"
			and k ~= "ProcessedReceipts" and k ~= "Loadout" then
			mergeMissing(target[k], v)
		end
	end
end

local function normalizeIntBoolMap(raw: any): { [number]: boolean }
	local out: { [number]: boolean } = {}
	if typeof(raw) == "table" then
		for k, v in raw do
			local num = tonumber(k)
			if num and v == true then out[math.floor(num)] = true end
		end
	end
	return out
end

local function sanitizeProfile(p: any): Types.PlayerProfile
	local def = defaultProfile()
	if typeof(p) ~= "table" then return def end
	mergeMissing(p, def)

	p.Level = math.max(1, math.floor(tonumber(p.Level) or 1))
	p.XP = math.max(0, math.floor(tonumber(p.XP) or 0))
	p.Coins = math.max(0, math.floor(tonumber(p.Coins) or 0))
	p.Rating = math.clamp(math.floor(tonumber(p.Rating) or 1000), 0, 5000)
	p.RankId = select(1, MatchDefinitions.GetRankForRating(p.Rating))
	p.BattlePassXP = math.max(0, math.floor(tonumber(p.BattlePassXP) or 0))
	p.BattlePassClaimedFree = normalizeIntBoolMap(p.BattlePassClaimedFree)
	p.BattlePassClaimedPrem = normalizeIntBoolMap(p.BattlePassClaimedPrem)

	-- Soft season reset only if SeasonId actually changed
	if p.SeasonId ~= MatchDefinitions.SeasonId then
		p.SeasonId = MatchDefinitions.SeasonId
		p.BattlePassXP = 0
		p.BattlePassClaimedFree = {}
		p.BattlePassClaimedPrem = {}
		p.BattlePassOwned = false
		p.Rating = math.floor(1000 + (p.Rating - 1000) * 0.5)
		p.RankId = select(1, MatchDefinitions.GetRankForRating(p.Rating))
	end

	local rawLoadout = if typeof(p.Loadout) == "table" then p.Loadout else {}
	local cleanLoadout: { [number]: string } = {}
	for slot = 1, 3 do
		local wId = rawLoadout[slot] or rawLoadout[tostring(slot)]
		local wDef = typeof(wId) == "string" and WeaponDefinitions.GetWeapon(wId)
		cleanLoadout[slot] = if wDef and wDef.Slot == slot then wDef.Id else WeaponDefinitions.DefaultLoadout[slot]
	end
	p.Loadout = cleanLoadout

	if typeof(p.OwnedSkins) ~= "table" then p.OwnedSkins = {} end
	p.OwnedSkins.Default = true
	if typeof(p.OwnedCharms) ~= "table" then p.OwnedCharms = {} end
	p.OwnedCharms.None = true
	if not p.OwnedCharms[p.EquippedCharm] or not CosmeticsConfig.Charms[p.EquippedCharm] then
		p.EquippedCharm = "None"
	end
	if typeof(p.OwnedKillEffects) ~= "table" then p.OwnedKillEffects = {} end
	p.OwnedKillEffects.Default = true
	if not p.OwnedKillEffects[p.EquippedKillEffect] or not CosmeticsConfig.KillEffects[p.EquippedKillEffect] then
		p.EquippedKillEffect = "Default"
	end

	p.Crosshair.ColorIndex = math.clamp(math.floor(tonumber(p.Crosshair.ColorIndex) or 2), 1, #WeaponDefinitions.CrosshairColors)
	p.Crosshair.Gap = math.clamp(math.floor(tonumber(p.Crosshair.Gap) or 7), 1, 24)
	p.Crosshair.Length = math.clamp(math.floor(tonumber(p.Crosshair.Length) or 8), 2, 22)
	p.Crosshair.Thickness = math.clamp(math.floor(tonumber(p.Crosshair.Thickness) or 2), 1, 6)
	p.Crosshair.Opacity = math.clamp(tonumber(p.Crosshair.Opacity) or 0.92, 0.2, 1.0)

	p.Settings.Sensitivity = math.clamp(tonumber(p.Settings.Sensitivity) or 0.22, 0.05, 1.2)
	p.Settings.ADSSensitivityMult = math.clamp(tonumber(p.Settings.ADSSensitivityMult) or 0.55, 0.2, 1.0)
	p.Settings.BaseFOV = math.clamp(math.floor(tonumber(p.Settings.BaseFOV) or 80), 65, 100)
	p.Settings.MobileScale = math.clamp(tonumber(p.Settings.MobileScale) or 1.0, 0.7, 1.35)
	if typeof(p.Settings.GraphicsBoost) ~= "boolean" then p.Settings.GraphicsBoost = true end
	if typeof(p.MobileLayout) ~= "table" then p.MobileLayout = {} end

	local today = getDayStamp()
	local thisWeek = getWeekStamp()
	if p.DailyResetDay ~= today or p.WeeklyResetWeek ~= thisWeek or #p.Missions == 0 then
		local keep: { Types.MissionProgress } = {}
		if p.DailyResetDay == today then
			for _, m in p.Missions do if m.Period == "Daily" then table.insert(keep, m) end end
		else
			for _, m in MissionConfig.BuildDaily() do table.insert(keep, m) end
			p.DailyResetDay = today
		end
		if p.WeeklyResetWeek == thisWeek then
			for _, m in p.Missions do if m.Period == "Weekly" then table.insert(keep, m) end end
		else
			for _, m in MissionConfig.BuildWeekly() do table.insert(keep, m) end
			p.WeeklyResetWeek = thisWeek
		end
		p.Missions = keep
	end
	return p :: Types.PlayerProfile
end

local function serializeForStore(p: Types.PlayerProfile, keepLock: boolean): any
	local copy = table.clone(p)
	local strLoadout: { [string]: string } = {}
	for slot = 1, 3 do strLoadout[tostring(slot)] = p.Loadout[slot] or WeaponDefinitions.DefaultLoadout[slot] end
	copy.Loadout = strLoadout :: any

	local strFree: { [string]: boolean } = {}
	for k, v in p.BattlePassClaimedFree do if v then strFree[tostring(k)] = true end end
	local strPrem: { [string]: boolean } = {}
	for k, v in p.BattlePassClaimedPrem do if v then strPrem[tostring(k)] = true end end
	copy.BattlePassClaimedFree = strFree :: any
	copy.BattlePassClaimedPrem = strPrem :: any

	return {
		Data = copy,
		SessionLock = if keepLock then { JobId = SERVER_JOB_ID, Timestamp = os.time() } else nil,
	}
end

local function initDataStore()
	local ok, storeOrErr = pcall(function() return DataStoreService:GetDataStore(STORE_NAME) end)
	if ok and storeOrErr then dataStore = storeOrErr
	else usingMemoryFallback = true; warn("[STRIKEZONE] DataStore unavailable (API disabled?). Running session-only profiles.") end
end

function DataService.OnProfileLoaded(cb: (Player, Types.PlayerProfile) -> ()) table.insert(loadCallbacks, cb) end
function DataService.IsLoaded(player: Player): boolean return loaded[player] == true end

function DataService.GetProfile(player: Player): Types.PlayerProfile
	local p = profiles[player]
	if not p then p = defaultProfile(); profiles[player] = p end
	return p
end

function DataService.MarkDirty(player: Player)
	if loaded[player] then dirty[player] = true end
end

function DataService.PushProfile(player: Player)
	local p = profiles[player]
	if p and remoteMap and player.Parent then remoteMap.ProfileSync:FireClient(player, p) end
end

function DataService.SavePlayer(player: Player, releaseLock: boolean?)
	if not loaded[player] or usingMemoryFallback or not dataStore then return end
	if not dirty[player] and not releaseLock then return end
	local p = profiles[player]
	if not p then return end
	local key = `p_{player.UserId}`
	local envelope = serializeForStore(p, not releaseLock)

	for attempt = 1, MAX_RETRIES do
		local ok, err = pcall(function()
			(dataStore :: DataStore):UpdateAsync(key, function(old)
				if typeof(old) == "table" and typeof(old.SessionLock) == "table" then
					if old.SessionLock.JobId ~= SERVER_JOB_ID and (os.time() - (tonumber(old.SessionLock.Timestamp) or 0)) < SESSION_LOCK_TIMEOUT then
						return nil -- Respect active lock owned by another server
					end
				end
				return envelope
			end)
		end)
		if ok then
			dirty[player] = false
			return
		end
		if attempt == 1 and typeof(err) == "string" and (string.find(err, "StudioAccessToApisNotAllowed") or string.find(err, "502")) then
			usingMemoryFallback = true
			warn("[STRIKEZONE] Studio DataStore API access is turned off — using in-memory profiles.")
			return
		end
		task.wait(0.75 * attempt)
	end
end

local function loadPlayer(player: Player)
	local rawData: any = nil
	if not usingMemoryFallback and dataStore then
		local key = `p_{player.UserId}`
		for attempt = 1, MAX_RETRIES do
			local lockedElsewhere = false
			local ok, result = pcall(function()
				return (dataStore :: DataStore):UpdateAsync(key, function(old)
					if typeof(old) == "table" and old.Data ~= nil then
						local lock = old.SessionLock
						if typeof(lock) == "table" and lock.JobId ~= SERVER_JOB_ID and (os.time() - (tonumber(lock.Timestamp) or 0)) < SESSION_LOCK_TIMEOUT then
							lockedElsewhere = true
							return nil
						end
						rawData = old.Data
						return { Data = old.Data, SessionLock = { JobId = SERVER_JOB_ID, Timestamp = os.time() } }
					end
					-- First-time player OR legacy flat format
					rawData = old
					return { Data = old, SessionLock = { JobId = SERVER_JOB_ID, Timestamp = os.time() } }
				end)
			end)
			if ok and not lockedElsewhere then
				break
			elseif typeof(result) == "string" and string.find(result, "StudioAccessToApisNotAllowed") then
				usingMemoryFallback = true
				warn("[STRIKEZONE] Studio DataStore API access is turned off — using in-memory profiles.")
				break
			end
			task.wait(0.8 * attempt)
		end
	end
	if not player.Parent then return end
	local clean = sanitizeProfile(rawData)
	profiles[player] = clean
	loaded[player] = true
	dirty[player] = false
	DataService.PushProfile(player)
	for _, cb in loadCallbacks do task.spawn(cb, player, clean) end
end

function DataService.Start(remotes: Remotes.RemoteMap)
	remoteMap = remotes
	initDataStore()
	Players.PlayerAdded:Connect(loadPlayer)
	Players.PlayerRemoving:Connect(function(player)
		DataService.SavePlayer(player, true)
		profiles[player] = nil; loaded[player] = nil; dirty[player] = nil
	end)
	for _, player in Players:GetPlayers() do task.spawn(loadPlayer, player) end

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for _, player in Players:GetPlayers() do DataService.SavePlayer(player, false) end
		end
	end)

	game:BindToClose(function()
		local remaining = 0
		for _, player in Players:GetPlayers() do
			if loaded[player] then
				remaining += 1
				task.spawn(function() DataService.SavePlayer(player, true); remaining -= 1 end)
			end
		end
		local deadline = os.clock() + 10
		while remaining > 0 and os.clock() < deadline do task.wait(0.1) end
	end)
end

return DataService
