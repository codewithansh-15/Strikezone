--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local MatchDefinitions = require(ReplicatedStorage.Shared.Config.MatchDefinitions)
local Types = require(ReplicatedStorage.Shared.Config.Types)
local DataService = require(script.Parent.DataService)

local MatchmakingService = {}

function MatchmakingService.AssignTeams(players: { Player }, modeDef: Types.GameModeDefinition, getPartyId: (Player) -> string?): { [Player]: number }
	local assignments: { [Player]: number } = {}
	if modeDef.Id == "FreeForAll" then
		for _, p in players do assignments[p] = 0 end
		return assignments
	end
	if modeDef.Id == "PracticeRange" then
		for _, p in players do assignments[p] = 1 end
		return assignments
	end

	local groups: { { Players: { Player }, AvgRating: number } } = {}
	local seenParty: { [string]: { Players: { Player }, AvgRating: number } } = {}

	for _, p in players do
		local pid = getPartyId(p)
		if pid then
			local g = seenParty[pid]
			if not g then
				g = { Players = {}, AvgRating = 0 }
				seenParty[pid] = g
				table.insert(groups, g)
			end
			table.insert(g.Players, p)
		else
			table.insert(groups, { Players = { p }, AvgRating = DataService.GetProfile(p).Rating })
		end
	end

	for _, g in groups do
		local sum = 0
		for _, p in g.Players do sum += DataService.GetProfile(p).Rating end
		g.AvgRating = sum / math.max(1, #g.Players)
	end
	table.sort(groups, function(a, b)
		if #a.Players ~= #b.Players then return #a.Players > #b.Players end
		return a.AvgRating > b.AvgRating
	end)

	local countA, countB, ratingA, ratingB = 0, 0, 0, 0
	for _, g in groups do
		local targetTeam = if countA > countB then 2 elseif countB > countA then 1 elseif ratingA <= ratingB then 1 else 2
		for _, p in g.Players do
			assignments[p] = targetTeam
			if targetTeam == 1 then countA += 1; ratingA += DataService.GetProfile(p).Rating
			else countB += 1; ratingB += DataService.GetProfile(p).Rating end
		end
	end

	if #players == 2 and assignments[players[1]] == assignments[players[2]] then
		assignments[players[1]] = 1
		assignments[players[2]] = 2
	end
	return assignments
end

function MatchmakingService.TeleportToReservedMatch(players: { Player }, modeId: Types.GameModeId, mapId: Types.MapId): boolean
	if not MatchDefinitions.UseReservedServers or game.PlaceId == 0 then return false end
	local ok, code = pcall(function() return TeleportService:ReserveServer(game.PlaceId) end)
	if not ok or not code then return false end
	local opts = Instance.new("TeleportOptions")
	opts.ReservedServerAccessCode = code
	opts:SetTeleportData({ ModeId = modeId, MapId = mapId })
	return (pcall(function() TeleportService:TeleportAsync(game.PlaceId, players, opts) end))
end

function MatchmakingService.Start() end

return MatchmakingService
