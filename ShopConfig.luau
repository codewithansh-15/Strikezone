--!strict

-- Cosmetic-only marketplace config. Leave IDs at 0 until created on Creator Dashboard.
-- Zero pay-to-win stats are sold anywhere in STRIKEZONE.
local ShopConfig = {
	GamePasses = {
		{
			Id = "BattlePass",
			DisplayName = "Season 1 Cosmetic Pass",
			Description = "Unlocks Solaris Rift + Pulse Circuit skins & Victory Aura (cosmetic only)",
			GamePassId = 0,
			RobuxDisplay = "299 R$",
			GrantedSkins = { "Neon", "Solaris" },
		},
		{
			Id = "VictoryPack",
			DisplayName = "Sovereign Victory Pack",
			Description = "Golden & Ember Core finishes + custom victory shine",
			GamePassId = 0,
			RobuxDisplay = "199 R$",
			GrantedSkins = { "Golden", "Inferno" },
		},
	},
	CoinPacks = {
		{ Id = "Coins500", DisplayName = "500 Strike Coins", DevProductId = 0, Coins = 500, RobuxDisplay = "49 R$" },
		{ Id = "Coins1500", DisplayName = "1,500 Strike Coins", DevProductId = 0, Coins = 1500, RobuxDisplay = "129 R$" },
		{ Id = "Coins4000", DisplayName = "4,000 Strike Coins", DevProductId = 0, Coins = 4000, RobuxDisplay = "299 R$" },
	},
}

return ShopConfig
