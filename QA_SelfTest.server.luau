--!strict
-- Enable this Script temporarily in Roblox Studio to run automated unit assertions in Output.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WeaponDefinitions = require(ReplicatedStorage.Shared.Config.WeaponDefinitions)
local MatchDefinitions = require(ReplicatedStorage.Shared.Config.MatchDefinitions)
local BattlePassConfig = require(ReplicatedStorage.Shared.Config.BattlePassConfig)
local CosmeticsConfig = require(ReplicatedStorage.Shared.Config.CosmeticsConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)

local passed = 0
local function check(cond: boolean, label: string)
	assert(cond, `[QA FAIL] {label}`)
	passed += 1
end

check(#WeaponDefinitions.WeaponOrder == 8, "8 weapons defined")
check(#WeaponDefinitions.SkinOrder == 7, "7 skins defined")
check(#MatchDefinitions.Maps == 5, "5 arena maps defined")
check(#MatchDefinitions.ModeOrder == 6, "6 game modes defined")
check(#MatchDefinitions.Ranks == 7, "7 competitive ranks defined")
check(#BattlePassConfig.Tiers == 10, "10 battle pass tiers defined")

for _, wId in WeaponDefinitions.WeaponOrder do
	local def = WeaponDefinitions.GetWeapon(wId)
	check(def ~= nil, `Weapon exists: {wId}`)
	if def then
		check(WeaponDefinitions.ComputeFalloffMultiplier(def, 0) == 1.0, `No falloff close range: {wId}`)
		check(WeaponDefinitions.ComputeFalloffMultiplier(def, 5000) == def.MinDamageMult, `Min falloff floor: {wId}`)
		local m = WeaponModelBuilder.Build(wId, "Default", true, "CyanCore")
		check(m.PrimaryPart ~= nil, `Viewmodel builds: {wId}`)
		m:Destroy()
	end
end

check(CosmeticsConfig.GetCharm("CyanCore").Id == "CyanCore", "Charm lookup")
check(CosmeticsConfig.GetKillEffect("VoidNova").Id == "VoidNova", "KillEffect lookup")
local rLow = select(1, MatchDefinitions.GetRankForRating(200))
local rHigh = select(1, MatchDefinitions.GetRankForRating(2800))
check(rLow == "Bronze" and rHigh == "Elite", "Rank thresholds valid")

print(`[STRIKEZONE QA] PASSED {passed}/{passed} automated self-tests!`)
