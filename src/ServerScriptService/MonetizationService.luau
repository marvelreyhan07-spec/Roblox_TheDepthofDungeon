-- MonetizationService: cache kepemilikan gamepass & pengali gold.
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local MonetizationService = {}
local ownedCache = {} -- [userId] = { [gamepassKey] = boolean }
local retryAt = {} -- [userId] = os.clock() kapan boleh coba API lagi (kegagalan TIDAK di-cache)

function MonetizationService.SetGamepassOwned(player: Player, key: string, owned: boolean)
	local per = ownedCache[player.UserId] or {}
	per[key] = owned
	ownedCache[player.UserId] = per
end

function MonetizationService.OwnsGamepass(player: Player, key: string): boolean
	local cfg = GameConfig.Monetization.gamepasses[key]
	if not cfg then return false end
	local per = ownedCache[player.UserId]
	if per and per[key] ~= nil then return per[key] end
	if retryAt[player.UserId] and os.clock() < retryAt[player.UserId] then return false end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, cfg.gamepassId)
	end)
	if not ok then
		retryAt[player.UserId] = os.clock() + 30
		return false
	end
	MonetizationService.SetGamepassOwned(player, key, owns == true)
	return owns == true
end

function MonetizationService.GetGoldMultiplier(player: Player): number
	local cfg = GameConfig.Monetization.gamepasses.gold2x
	if cfg and MonetizationService.OwnsGamepass(player, "gold2x") then
		return cfg.multiplier
	end
	return 1
end

Players.PlayerRemoving:Connect(function(player)
	ownedCache[player.UserId] = nil
	retryAt[player.UserId] = nil
end)

return MonetizationService
