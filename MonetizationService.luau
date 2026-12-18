--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local ProgressionService = require(script.Parent.ProgressionService)

local MonetizationService = {}

local function grantGamePassBenefits(player: Player)
	if not DataService.IsLoaded(player) then return end
	local profile = DataService.GetProfile(player)
	for _, pass in ShopConfig.GamePasses do
		if pass.GamePassId and pass.GamePassId > 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.GamePassId)
			end)
			if ok and owns then
				if pass.Id == "BattlePass" then profile.BattlePassOwned = true
				elseif pass.Id == "VictoryPack" then profile.VictoryEffectOwned = true end
				for _, skinId in pass.GrantedSkins do profile.OwnedSkins[skinId] = true end
				DataService.MarkDirty(player)
			end
		end
	end
	DataService.PushProfile(player)
end

local function processReceipt(receiptInfo): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player or not DataService.IsLoaded(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = DataService.GetProfile(player)
	local purchaseKey = tostring(receiptInfo.PurchaseId)
	if profile.ProcessedReceipts[purchaseKey] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	for _, pack in ShopConfig.CoinPacks do
		if pack.DevProductId > 0 and pack.DevProductId == receiptInfo.ProductId then
			profile.ProcessedReceipts[purchaseKey] = true
			ProgressionService.GrantXPAndCoins(player, 0, pack.Coins)
			DataService.SavePlayer(player)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function MonetizationService.Start(_remotes: Remotes.RemoteMap)
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, purchased)
		if purchased and gamePassId > 0 then grantGamePassBenefits(player) end
	end)
	DataService.OnProfileLoaded(function(player) grantGamePassBenefits(player) end)
end

return MonetizationService
