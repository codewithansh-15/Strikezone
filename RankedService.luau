--!strict
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchDefinitions = require(ReplicatedStorage.Shared.Config.MatchDefinitions)
local Types = require(ReplicatedStorage.Shared.Config.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local RankedService = {}
local orderedRating: OrderedDataStore? = nil
local orderedKills: OrderedDataStore? = nil
local orderedWins: OrderedDataStore? = nil
local dsAvailable = true
local cachedGlobal: any = nil
local cacheExpiresAt = 0

local function initOrderedStores()
	local ok, r, k, w = pcall(function()
		return DataStoreService:GetOrderedDataStore("STRIKEZONE_LB_Rating_v2"),
			DataStoreService:GetOrderedDataStore("STRIKEZONE_LB_Kills_v2"),
			DataStoreService:GetOrderedDataStore("STRIKEZONE_LB_Wins_v2")
	end)
	if ok then orderedRating, orderedKills, orderedWins = r, k, w else dsAvailable = false end
end

local function safeWriteOrdered(store: OrderedDataStore?, userId: number, value: number)
	if not dsAvailable or not store then return end
	local ok, err = pcall(function() store:SetAsync(tostring(userId), math.floor(value)) end)
	if not ok and typeof(err) == "string" and string.find(err, "StudioAccessToApisNotAllowed") then
		dsAvailable = false
	end
end

function RankedService.ApplyMatchResult(
	player: Player, modeId: Types.GameModeId, mapId: Types.MapId, ranked: boolean,
	outcome: "WIN" | "LOSS" | "DRAW", kills: number, deaths: number, headshots: number,
	myTeamAvgRating: number, enemyAvgRating: number
): number
	local profile = DataService.GetProfile(player)
	local delta = 0
	if ranked then
		local expected = 1 / (1 + 10 ^ ((enemyAvgRating - myTeamAvgRating) / 400))
		local actual = if outcome == "WIN" then 1.0 elseif outcome == "DRAW" then 0.5 else 0.0
		local baseDelta = 36 * (actual - expected)
		local kd = kills / math.max(1, deaths)
		local perfBonus = math.clamp((kd - 1.0) * 4 + headshots * 0.6, -4, 10)
		delta = math.round(baseDelta + (if outcome == "WIN" then math.max(2, perfBonus) else perfBonus * 0.4))
		if outcome == "WIN" and delta < 8 then delta = 8
		elseif outcome == "LOSS" and delta > -4 then delta = -4 end

		profile.Rating = math.clamp(profile.Rating + delta, 0, 5000)
		profile.RankId = select(1, MatchDefinitions.GetRankForRating(profile.Rating))
		safeWriteOrdered(orderedRating, player.UserId, profile.Rating)
	end

	safeWriteOrdered(orderedKills, player.UserId, profile.Stats.Kills)
	safeWriteOrdered(orderedWins, player.UserId, profile.Stats.Wins)
	cacheExpiresAt = 0

	local entry: Types.MatchHistoryEntry = {
		Timestamp = os.time(), ModeId = modeId, MapId = mapId, Result = outcome,
		Kills = kills, Deaths = deaths, Headshots = headshots, RatingDelta = delta, Ranked = ranked,
	}
	table.insert(profile.MatchHistory, 1, entry)
	while #profile.MatchHistory > 15 do table.remove(profile.MatchHistory) end

	DataService.MarkDirty(player)
	DataService.PushProfile(player)
	return delta
end

local function buildLiveRows(sortBy: "Rating" | "Kills" | "Wins")
	local list = {}
	for _, p in Players:GetPlayers() do
		local prof = DataService.GetProfile(p)
		local val = if sortBy == "Rating" then prof.Rating elseif sortBy == "Kills" then prof.Stats.Kills else prof.Stats.Wins
		table.insert(list, { Name = p.Name, UserId = p.UserId, Value = val, RankId = prof.RankId })
	end
	table.sort(list, function(a, b) return a.Value > b.Value end)
	return list
end

local function readGlobalOrdered(store: OrderedDataStore?, isRating: boolean)
	if not dsAvailable or not store then return nil end
	local ok, pages = pcall(function() return store:GetSortedAsync(false, 10) end)
	if not ok or not pages then return nil end
	local ok2, data = pcall(function() return pages:GetCurrentPage() end)
	if not ok2 or typeof(data) ~= "table" then return nil end
	local rows = {}
	for _, item in data do
		local uid = tonumber(item.key) or 0
		local name = `Player_{uid}`
		local nameOk, resolved = pcall(function() return Players:GetNameFromUserIdAsync(uid) end)
		if nameOk and resolved then name = resolved end
		local rId = if isRating then (select(1, MatchDefinitions.GetRankForRating(item.value))) else "—"
		table.insert(rows, { Name = name, UserId = uid, Value = item.value, RankId = rId })
	end
	return rows
end

function RankedService.GetLeaderboards()
	local now = os.clock()
	if cachedGlobal and now < cacheExpiresAt then return cachedGlobal end
	local rating = readGlobalOrdered(orderedRating, true) or buildLiveRows("Rating")
	local kills = readGlobalOrdered(orderedKills, false) or buildLiveRows("Kills")
	local wins = readGlobalOrdered(orderedWins, false) or buildLiveRows("Wins")
	if #rating == 0 then rating = buildLiveRows("Rating") end
	if #kills == 0 then kills = buildLiveRows("Kills") end
	if #wins == 0 then wins = buildLiveRows("Wins") end
	cachedGlobal = { Rating = rating, Kills = kills, Wins = wins }
	cacheExpiresAt = now + 60
	return cachedGlobal
end

function RankedService.Start(remotes: Remotes.RemoteMap)
	initOrderedStores()
	remotes.GetLeaderboards.OnServerInvoke = function(_player)
		return RankedService.GetLeaderboards()
	end
end

return RankedService
