--!strict
local Types = require(script.Parent.Types)

local Tiers: { Types.BattlePassTier } = {
	{ Tier = 1, XPRequired = 100, FreeRewardType = "Coins", FreeRewardValue = "100", FreeLabel = "100 Coins", PremRewardType = "Charm", PremRewardValue = "CyanCore", PremLabel = "Ion Cube Charm" },
	{ Tier = 2, XPRequired = 250, FreeRewardType = "Coins", FreeRewardValue = "150", FreeLabel = "150 Coins", PremRewardType = "Coins", PremRewardValue = "250", PremLabel = "250 Coins" },
	{ Tier = 3, XPRequired = 450, FreeRewardType = "Skin", FreeRewardValue = "Carbon", FreeLabel = "Carbon Weave", PremRewardType = "KillEffect", PremRewardValue = "Plasma", PremLabel = "Plasma Surge FX" },
	{ Tier = 4, XPRequired = 700, FreeRewardType = "Coins", FreeRewardValue = "180", FreeLabel = "180 Coins", PremRewardType = "Charm", PremRewardValue = "RubyOrb", PremLabel = "Ruby Orb Charm" },
	{ Tier = 5, XPRequired = 1000, FreeRewardType = "Charm", FreeRewardValue = "GoldStar", FreeLabel = "Apex Prism", PremRewardType = "Skin", PremRewardValue = "Arctic", PremLabel = "Polar Frost" },
	{ Tier = 6, XPRequired = 1350, FreeRewardType = "Coins", FreeRewardValue = "220", FreeLabel = "220 Coins", PremRewardType = "KillEffect", PremRewardValue = "InfernoBurst", PremLabel = "Ember Ring FX" },
	{ Tier = 7, XPRequired = 1750, FreeRewardType = "Coins", FreeRewardValue = "260", FreeLabel = "260 Coins", PremRewardType = "Skin", PremRewardValue = "Neon", PremLabel = "Pulse Circuit" },
	{ Tier = 8, XPRequired = 2200, FreeRewardType = "Skin", FreeRewardValue = "Arctic", FreeLabel = "Polar Frost", PremRewardType = "Charm", PremRewardValue = "VioletRift", PremLabel = "Void Shard Charm" },
	{ Tier = 9, XPRequired = 2700, FreeRewardType = "Coins", FreeRewardValue = "350", FreeLabel = "350 Coins", PremRewardType = "KillEffect", PremRewardValue = "VoidNova", PremLabel = "Void Nova FX" },
	{ Tier = 10, XPRequired = 3300, FreeRewardType = "Coins", FreeRewardValue = "500", FreeLabel = "500 Coins", PremRewardType = "Skin", PremRewardValue = "Solaris", PremLabel = "Solaris Rift" },
}

return {
	SeasonName = "SEASON 1: IGNITION",
	UnlockCoinsCost = 1800, -- Lets players unlock Premium track with earned Coins OR Robux GamePass!
	Tiers = Tiers,
}
