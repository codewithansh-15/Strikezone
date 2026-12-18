--!strict
local Types = require(script.Parent.Types)

local Modes: { [Types.GameModeId]: Types.GameModeDefinition } = {
	Duel1v1 = {
		Id = "Duel1v1", DisplayName = "1v1 Duel", ShortDesc = "First to 5 rounds",
		TeamSize = 1, TeamCount = 2, MinPlayersToStart = 2, TargetScore = 5,
		RoundBased = true, RoundsToWin = 5, RoundDurationSec = 75, MatchDurationSec = 420,
		RankedEligible = true, HasObjective = false,
	},
	Team2v2 = {
		Id = "Team2v2", DisplayName = "2v2 Strike", ShortDesc = "Teams of 2, first to 5",
		TeamSize = 2, TeamCount = 2, MinPlayersToStart = 2, TargetScore = 5,
		RoundBased = true, RoundsToWin = 5, RoundDurationSec = 90, MatchDurationSec = 540,
		RankedEligible = true, HasObjective = false,
	},
	Team3v3 = {
		Id = "Team3v3", DisplayName = "3v3 Tactical", ShortDesc = "Teams of 3, first to 5",
		TeamSize = 3, TeamCount = 2, MinPlayersToStart = 2, TargetScore = 5,
		RoundBased = true, RoundsToWin = 5, RoundDurationSec = 105, MatchDurationSec = 600,
		RankedEligible = true, HasObjective = false,
	},
	Team4v4 = {
		Id = "Team4v4", DisplayName = "4v4 Arena", ShortDesc = "Zone + TDM to 35 pts",
		TeamSize = 4, TeamCount = 2, MinPlayersToStart = 2, TargetScore = 35,
		RoundBased = false, RoundsToWin = 0, RoundDurationSec = 360, MatchDurationSec = 360,
		RankedEligible = true, HasObjective = true,
	},
	FreeForAll = {
		Id = "FreeForAll", DisplayName = "Free For All", ShortDesc = "Every player solo, 20 kills",
		TeamSize = 1, TeamCount = 12, MinPlayersToStart = 2, TargetScore = 20,
		RoundBased = false, RoundsToWin = 0, RoundDurationSec = 300, MatchDurationSec = 300,
		RankedEligible = false, HasObjective = false,
	},
	PracticeRange = {
		Id = "PracticeRange", DisplayName = "Practice Range", ShortDesc = "Targets & aim training",
		TeamSize = 1, TeamCount = 1, MinPlayersToStart = 1, TargetScore = 0,
		RoundBased = false, RoundsToWin = 0, RoundDurationSec = 0, MatchDurationSec = 0,
		RankedEligible = false, HasObjective = false,
	},
}

local ModeOrder: { Types.GameModeId } = { "Duel1v1", "Team2v2", "Team3v3", "Team4v4", "FreeForAll", "PracticeRange" }

local Maps: { Types.MapDefinition } = {
	{ Id = "CyberArena", DisplayName = "Cyber Arena", Theme = "Symmetrical Competitive", AccentColor = Color3.fromRGB(0, 210, 255) },
	{ Id = "NeonDistrict", DisplayName = "Neon District", Theme = "Cyberpunk City Night", AccentColor = Color3.fromRGB(255, 72, 198) },
	{ Id = "DesertOutpost", DisplayName = "Desert Outpost", Theme = "Golden Hour Military", AccentColor = Color3.fromRGB(238, 178, 76) },
	{ Id = "ArcticBase", DisplayName = "Arctic Base", Theme = "Snow Research Lab", AccentColor = Color3.fromRGB(108, 210, 255) },
	{ Id = "IndustrialZone", DisplayName = "Industrial Zone", Theme = "Sunset Steel Factory", AccentColor = Color3.fromRGB(255, 142, 48) },
}

local Ranks: { { Id: Types.RankId, MinRating: number, Color: Color3 } } = {
	{ Id = "Bronze", MinRating = 0, Color = Color3.fromRGB(185, 122, 76) },
	{ Id = "Silver", MinRating = 1000, Color = Color3.fromRGB(190, 200, 214) },
	{ Id = "Gold", MinRating = 1250, Color = Color3.fromRGB(240, 198, 65) },
	{ Id = "Platinum", MinRating = 1500, Color = Color3.fromRGB(70, 215, 215) },
	{ Id = "Diamond", MinRating = 1800, Color = Color3.fromRGB(85, 165, 255) },
	{ Id = "Master", MinRating = 2150, Color = Color3.fromRGB(190, 95, 255) },
	{ Id = "Elite", MinRating = 2500, Color = Color3.fromRGB(255, 78, 110) },
}

local MatchDefinitions = {
	SeasonId = "S1",
	SeasonName = "SEASON 1: IGNITION",
	Modes = Modes,
	ModeOrder = ModeOrder,
	Maps = Maps,
	Ranks = Ranks,
	LobbyCenter = Vector3.new(0, 160, 0),
	PracticeCenter = Vector3.new(1200, 0, 0),
	ArenaCenter = Vector3.new(0, 0, 0),
	ObjectiveCenter = Vector3.new(0, 7.5, 0),
	ObjectiveRadius = 15,
	UseReservedServers = false,
}

function MatchDefinitions.GetRankForRating(rating: number): (Types.RankId, Color3)
	local bestId: Types.RankId = "Bronze"
	local bestColor = Ranks[1].Color
	for _, r in Ranks do
		if rating >= r.MinRating then
			bestId = r.Id
			bestColor = r.Color
		end
	end
	return bestId, bestColor
end

function MatchDefinitions.GetMap(mapId: string): Types.MapDefinition?
	for _, m in Maps do
		if m.Id == mapId then return m end
	end
	return nil
end

return MatchDefinitions
