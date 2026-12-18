--!strict
local Types = require(script.Parent.Types)

local Charms: { [string]: Types.CharmDefinition } = {
	None = { Id = "None", DisplayName = "None", Color = Color3.fromRGB(120, 130, 145), Shape = "Cube", CoinCost = 0 },
	CyanCore = { Id = "CyanCore", DisplayName = "Ion Cube", Color = Color3.fromRGB(0, 225, 255), Shape = "Cube", CoinCost = 180 },
	RubyOrb = { Id = "RubyOrb", DisplayName = "Ruby Orb", Color = Color3.fromRGB(255, 72, 92), Shape = "Ball", CoinCost = 260 },
	GoldStar = { Id = "GoldStar", DisplayName = "Apex Prism", Color = Color3.fromRGB(248, 204, 68), Shape = "Diamond", CoinCost = 420 },
	VioletRift = { Id = "VioletRift", DisplayName = "Void Shard", Color = Color3.fromRGB(186, 102, 255), Shape = "Diamond", CoinCost = 620 },
}

local CharmOrder = { "None", "CyanCore", "RubyOrb", "GoldStar", "VioletRift" }

local KillEffects: { [string]: Types.KillEffectDefinition } = {
	Default = { Id = "Default", DisplayName = "Standard Spark", Color = Color3.fromRGB(255, 200, 75), SecondaryColor = Color3.fromRGB(255, 110, 40), CoinCost = 0 },
	Plasma = { Id = "Plasma", DisplayName = "Plasma Surge", Color = Color3.fromRGB(0, 232, 255), SecondaryColor = Color3.fromRGB(120, 110, 255), CoinCost = 450 },
	InfernoBurst = { Id = "InfernoBurst", DisplayName = "Ember Ring", Color = Color3.fromRGB(255, 92, 28), SecondaryColor = Color3.fromRGB(255, 215, 75), CoinCost = 650 },
	FrostShatter = { Id = "FrostShatter", DisplayName = "Cryo Shatter", Color = Color3.fromRGB(185, 236, 255), SecondaryColor = Color3.fromRGB(68, 178, 255), CoinCost = 700 },
	VoidNova = { Id = "VoidNova", DisplayName = "Void Nova", Color = Color3.fromRGB(220, 92, 255), SecondaryColor = Color3.fromRGB(62, 16, 98), CoinCost = 1100 },
}

local KillEffectOrder = { "Default", "Plasma", "InfernoBurst", "FrostShatter", "VoidNova" }

local CosmeticsConfig = {
	Charms = Charms,
	CharmOrder = CharmOrder,
	KillEffects = KillEffects,
	KillEffectOrder = KillEffectOrder,
}

function CosmeticsConfig.GetCharm(id: string): Types.CharmDefinition
	return Charms[id] or Charms.None
end

function CosmeticsConfig.GetKillEffect(id: string): Types.KillEffectDefinition
	return KillEffects[id] or KillEffects.Default
end

return CosmeticsConfig
