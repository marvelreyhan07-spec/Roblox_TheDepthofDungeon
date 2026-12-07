-- MonetizationServer: pembelian Developer Product (Top Up Gold) & Gamepass (2x Gold).
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local DataManager = require(ServerScriptService:WaitForChild("DataManager"))
local MonetizationService = require(ServerScriptService:WaitForChild("MonetizationService"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

-- Batasi jumlah receipt tersimpan (buang yang paling lama) agar data tidak terus membesar.
local function trimReceipts(r)
	local n, oldId, oldT = 0, nil, math.huge
	for id, t in pairs(r) do n += 1 if t < oldT then oldId, oldT = id, t end end
	if n > 60 and oldId then r[oldId] = nil end
end

MarketplaceService.ProcessReceipt = function(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local product = GameConfig.GetDeveloperProduct(receiptInfo.ProductId)
	if not product then
		warn("[Monetization] Produk tidak dikenal: " .. tostring(receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = DataManager.Get(player)
	if not profile or not DataManager.IsSafe(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	profile.receipts = profile.receipts or {}
	local id = tostring(receiptInfo.PurchaseId)
	local fresh = profile.receipts[id] == nil
	if fresh then
		profile.gold += product.gold
		profile.receipts[id] = os.time()
		trimReceipts(profile.receipts)
		DataManager.UpdateLeaderstats(player)
		DataManager.SyncToClient(player)
	end
	if not DataManager.SavePlayer(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if fresh then
		Remotes.NotifyClient:FireClient(player, string.format("+%s Gold dari %s!", GameConfig.FormatNumber(product.gold), product.name), "Success")
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- Gamepass dibeli di dalam game: status langsung aktif tanpa rejoin.
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamepassId, wasPurchased)
	if not wasPurchased then
		return
	end
	for key, cfg in pairs(GameConfig.Monetization.gamepasses) do
		if cfg.gamepassId == gamepassId then
			MonetizationService.SetGamepassOwned(player, key, true)
			Remotes.NotifyClient:FireClient(player, cfg.name .. " aktif! Gold sekarang x" .. tostring(cfg.multiplier) .. ".", "Success")
		end
	end
end)

-- Cek kepemilikan saat pemain masuk (cache awal)
Players.PlayerAdded:Connect(function(player)
	task.spawn(function()
		for key in pairs(GameConfig.Monetization.gamepasses) do
			MonetizationService.OwnsGamepass(player, key)
		end
	end)
end)
