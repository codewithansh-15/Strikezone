--!strict
local Types = require(script.Parent.Types)

local DailyTemplates = {
	{ Id = "d_kills_10", Title = "Eliminate 10 opponents", StatKey = "Kills", Target = 10, RewardCoins = 120, RewardXP = 200 },
	{ Id = "d_hs_4", Title = "Land 4 headshots", StatKey = "Headshots", Target = 4, RewardCoins = 150, RewardXP = 240 },
	{ Id = "d_match_2", Title = "Complete 2 matches", StatKey = "MatchesPlayed", Target = 2, RewardCoins = 140, RewardXP = 220 },
	{ Id = "d_win_1", Title = "Win 1 competitive match", StatKey = "Wins", Target = 1, RewardCoins = 180, RewardXP = 280 },
}

local WeeklyTemplates = {
	{ Id = "w_kills_50", Title = "Eliminate 50 opponents", StatKey = "Kills", Target = 50, RewardCoins = 500, RewardXP = 900 },
	{ Id = "w_wins_5", Title = "Win 5 matches", StatKey = "Wins", Target = 5, RewardCoins = 600, RewardXP = 1000 },
	{ Id = "w_hs_20", Title = "Land 20 headshots", StatKey = "Headshots", Target = 20, RewardCoins = 550, RewardXP = 950 },
}

local Achievements = {
	{ Id = "ach_first_blood", Title = "First Strike", Desc = "Score your first elimination", StatKey = "Kills", Target = 1, RewardCoins = 100 },
	{ Id = "ach_sharpshooter", Title = "Sharpshooter", Desc = "Land 25 career headshots", StatKey = "Headshots", Target = 25, RewardCoins = 350 },
	{ Id = "ach_veteran", Title = "Arena Veteran", Desc = "Win 10 competitive matches", StatKey = "Wins", Target = 10, RewardCoins = 500 },
	{ Id = "ach_duelist", Title = "Duel Master", Desc = "Win 5 1v1 Duels", StatKey = "DuelWins", Target = 5, RewardCoins = 450 },
	{ Id = "ach_centurion", Title = "Centurion", Desc = "Score 100 career eliminations", StatKey = "Kills", Target = 100, RewardCoins = 750 },
}

local function cloneMissions(templates: { any }, period: "Daily" | "Weekly"): { Types.MissionProgress }
	local out: { Types.MissionProgress } = {}
	for _, t in templates do
		table.insert(out, {
			Id = t.Id,
			Title = t.Title,
			Period = period,
			StatKey = t.StatKey,
			Target = t.Target,
			Progress = 0,
			RewardCoins = t.RewardCoins,
			RewardXP = t.RewardXP,
			Claimed = false,
		})
	end
	return out
end

return {
	DailyTemplates = DailyTemplates,
	WeeklyTemplates = WeeklyTemplates,
	Achievements = Achievements,
	BuildDaily = function() return cloneMissions(DailyTemplates, "Daily") end,
	BuildWeekly = function() return cloneMissions(WeeklyTemplates, "Weekly") end,
}
