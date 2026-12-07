local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DataManager = require(ServerScriptService:WaitForChild("DataManager"))
local PlotManager = require(ServerScriptService:WaitForChild("PlotManager"))
local GearHelper = require(ServerScriptService:WaitForChild("GearHelper"))
local MonetizationService = require(ServerScriptService:WaitForChild("MonetizationService"))

-- Throttle per (player, aksi) + validasi lokasi: remote bisa dipanggil dari mana saja.
local calls = setmetatable({}, { __mode = "k" })
local function allow(player, name, interval)
	local t = calls[player]
	if not t then t = {} calls[player] = t end
	local now = os.clock()
	if t[name] and now - t[name] < interval then return false end
	t[name] = now
	return true
end
local function inHub(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root.Position.Z >= GameConfig.CAVE_START_Z and root.Position.Y > -12
end

local PlotsFolder = Workspace:WaitForChild("PlotsFolder")
local HubWorld = Workspace:WaitForChild("HubWorld")

local function notify(player: Player, msg: string, colorType: string?)
	Remotes.NotifyClient:FireClient(player, msg, colorType or "Info")
end

-- ============================================================
-- PEDESTAL GUDANG: buka panel Simpan/Ambil (mode transfer)
-- ============================================================
for _, plot in ipairs(PlotsFolder:GetChildren()) do
	local pedestal = plot:FindFirstChild("DepositPedestal")
	local prompt = pedestal and pedestal:FindFirstChild("DepositLootPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Triggered:Connect(function(player)
			local owner = PlotManager.GetPlotOwner(plot)
			if owner ~= player then
				notify(player, "Ini bukan plot milikmu! Cari plot dengan namamu.", "Error")
				return
			end
			PlotManager.StopSharpening(player)
			DataManager.SyncToClient(player)
			Remotes.OpenInventory:FireClient(player, "transfer")
		end)
	end
end

-- ============================================================
-- PEDAGANG: buka UI jual (Tas / Gudang, tiga mode)
-- ============================================================
local merchant = HubWorld:WaitForChild("MerchantNPC")
local merchantCounter = merchant:WaitForChild("Counter")
local sellPrompt = merchantCounter:WaitForChild("SellLootPrompt")
sellPrompt.Triggered:Connect(function(player)
	PlotManager.StopSharpening(player)
	DataManager.SyncToClient(player)
	Remotes.OpenSellUI:FireClient(player)
end)

-- ============================================================
-- BENGKEL UPGRADE (NPC lama)
-- ============================================================
local forge = HubWorld:WaitForChild("UpgradeForgeNPC")
local forgeCounter = forge:WaitForChild("Counter")
local upgradePrompt = forgeCounter:WaitForChild("OpenUpgradePrompt")
upgradePrompt.Triggered:Connect(function(player)
	PlotManager.StopSharpening(player)
	DataManager.SyncToClient(player)
	Remotes.OpenUpgradeUI:FireClient(player)
end)

Remotes.BuyUpgrade.OnServerEvent:Connect(function(player, upgradeKey)
	if not allow(player, "buy", 0.25) or not inHub(player) then return end
	if type(upgradeKey) ~= "string" then return end
	if not GameConfig.UpgradeTypes[upgradeKey] then return end

	local profile = DataManager.Get(player)
	if not profile then return end

	local curLevel = profile.upgrades[upgradeKey] or 1
	if upgradeKey == "Sharpness" and curLevel >= GameConfig.GetSharpnessCap(profile.stationLevel) then
		notify(player, "Cap asah tercapai. Upgrade Batu Asah dulu.", "Warn")
		return
	end
	local cost = GameConfig.GetUpgradeCost(upgradeKey, curLevel)

	if profile.gold < cost then
		notify(player, "Gold tidak cukup! Butuh " .. GameConfig.FormatNumber(cost) .. " Gold.", "Error")
		return
	end

	profile.gold -= cost
	profile.upgrades[upgradeKey] = curLevel + 1

	DataManager.UpdateLeaderstats(player)
	GearHelper.ApplyCharacterGear(player)
	PlotManager.RefreshVisuals(player)
	DataManager.SyncToClient(player)

	local info = GameConfig.UpgradeTypes[upgradeKey]
	notify(player, string.format("%s berhasil di-upgrade ke Lv.%d!", info.title, curLevel + 1), "Success")
end)

-- ============================================================
-- RETURN TO PLOT
-- ============================================================
local lastReturn = setmetatable({}, { __mode = "k" })
Remotes.ReturnToPlot.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if lastReturn[player] and (now - lastReturn[player]) < 2 then return end
	if not inHub(player) then return end
	lastReturn[player] = now

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then return end

	PlotManager.StopSharpening(player)
	root.CFrame = PlotManager.GetPlotReturnCFrame(player)
	notify(player, "Kembali ke Plot Pribadi! Buka pedestal hijau untuk mengatur gudang.", "Info")
end)

-- ============================================================
-- TELEPORT TOMBOL HUD: "Jual" -> Pedagang, "Upgrade Gear" -> Bengkel.
-- UI NPC terbuka otomatis setelah tiba (sama seperti menekan E).
-- ============================================================
local lastTeleport = setmetatable({}, { __mode = "k" })
Remotes.TeleportToNPC.OnServerEvent:Connect(function(player, npcId)
	if npcId ~= "sell" and npcId ~= "upgrade" then return end
	local now = os.clock()
	if lastTeleport[player] and (now - lastTeleport[player]) < 2 then return end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then return end
	if root.Position.Z < GameConfig.CAVE_START_Z then
		notify(player, "Tidak bisa teleport dari dalam goa.", "Error")
		return
	end

	local counter = (npcId == "sell") and merchantCounter or forgeCounter
	if not counter then return end
	lastTeleport[player] = now
	PlotManager.StopSharpening(player)

	-- Berdiri di depan counter, menghadap NPC
	local front = counter.CFrame * CFrame.new(0, 0, counter.Size.Z / 2 + 2.2)
	local standPos = Vector3.new(front.Position.X, counter.Position.Y + 1.5, front.Position.Z)
	char:PivotTo(CFrame.lookAt(standPos, Vector3.new(counter.Position.X, standPos.Y, counter.Position.Z)))

	DataManager.SyncToClient(player)
	if npcId == "sell" then
		Remotes.OpenSellUI:FireClient(player)
	else
		Remotes.OpenUpgradeUI:FireClient(player)
	end
end)

-- ============================================================
-- PINDAH ITEM: Tas <-> Gudang, dan tandai favorit
-- ============================================================
Remotes.InventoryTransfer.OnServerEvent:Connect(function(player, action, source, uids)
	if not allow(player, "inv", 0.2) or not inHub(player) then return end
	if type(uids) == "table" and #uids > 200 then return end
	local profile = DataManager.Get(player)
	if not profile then return end
	if source ~= "backpack" and source ~= "storage" then return end
	DataManager.EnsureUids(profile)

	if action == "favorite" then
		if type(uids) ~= "table" then return end
		for _, uid in ipairs(uids) do
			if type(uid) == "string" then
				DataManager.ToggleFavorite(profile, source, uid)
			end
		end
		DataManager.SyncToClient(player)
		return
	end

	if action ~= "move" then return end

	local target = (source == "backpack") and "storage" or "backpack"
	local fromList = DataManager.GetContainer(profile, source)
	local toList = DataManager.GetContainer(profile, target)
	if not fromList or not toList then return end

	local wanted = {}
	if type(uids) == "table" and #uids > 0 then
		for _, uid in ipairs(uids) do
			if type(uid) == "string" then wanted[uid] = true end
		end
	else
		-- "Semua" tidak menyentuh item favorit
		for _, item in ipairs(fromList) do
			if not item.favorite then wanted[item.uid] = true end
		end
	end

	local maxCap
	if target == "backpack" then
		maxCap = GameConfig.GetBackpackCapacity(profile.upgrades.Backpack)
	else
		maxCap = GameConfig.GetPlotCapacity(profile.upgrades.PlotStorage)
	end

	local moved = 0
	local kept = {}
	for _, item in ipairs(fromList) do
		if wanted[item.uid] and #toList < maxCap then
			table.insert(toList, item)
			moved += 1
		else
			table.insert(kept, item)
		end
	end

	if source == "backpack" then
		profile.backpack = kept
	else
		profile.plotStorage = kept
	end

	DataManager.SyncToClient(player)
	PlotManager.RefreshVisuals(player)
	PlotManager.RefreshShowcase(player)

	if moved == 0 then
		local destName = (target == "backpack") and "Tas" or "Gudang"
		notify(player, destName .. " penuh atau tidak ada item yang bisa dipindah.", "Warn")
	else
		local destName = (target == "backpack") and "Tas" or "Gudang"
		notify(player, string.format("%d item dipindah ke %s.", moved, destName), "Success")
	end
end)

-- ============================================================
-- JUAL: Sell All / Sell Selected / Sell tab saja
-- ============================================================
Remotes.SellItems.OnServerEvent:Connect(function(player, source, uids)
	if not allow(player, "sell", 0.5) or not inHub(player) then return end

	if source ~= "backpack" and source ~= "storage" then return end
	local profile = DataManager.Get(player)
	if not profile then return end
	DataManager.EnsureUids(profile)
	local list = DataManager.GetContainer(profile, source)
	if not list then return end

	local wanted = {}
	if type(uids) == "table" and #uids > 0 then
		for i, uid in ipairs(uids) do
			if i > 100 then break end
			if type(uid) == "string" then wanted[uid] = true end
		end
	else
		for _, item in ipairs(list) do
			if not item.favorite then wanted[item.uid] = true end
		end
	end

	-- Gamepass 2x Gold diambil SEBELUM data diubah (panggilan API bisa yield)
	local mult = MonetizationService.GetGoldMultiplier(player)
	local removed = DataManager.RemoveByUids(profile, source, wanted)
	if #removed == 0 then
		notify(player, "Tidak ada item yang bisa dijual (item favorit tidak ikut terjual).", "Warn")
		return
	end

	local total = 0
	for _, item in ipairs(removed) do
		total += (item.value or 0)
	end

	local gained = math.floor(total * mult)
	profile.gold += gained
	profile.totalSoldValue += gained
	DataManager.AddDailyProgress(player, "soldCount", #removed, false)
	DataManager.UpdateLeaderstats(player)
	DataManager.SyncToClient(player)
	PlotManager.RefreshVisuals(player)
	PlotManager.RefreshShowcase(player)

	local sourceName = (source == "backpack") and "TAS" or "GUDANG"
	Remotes.SellSummaryUI:FireClient(player, #removed, gained)
	notify(player, string.format("Terjual %d item dari %s seharga +%s Gold!%s", #removed, sourceName, GameConfig.FormatNumber(gained), mult > 1 and " (x2 Gamepass)" or ""), "Success")
end)

-- ============================================================
-- STASIUN: mulai/berhenti mengasah (tombol E / panel)
-- ============================================================
Remotes.ToggleSharpen.OnServerEvent:Connect(function(player)
	local plot = PlotManager.GetPlayerPlot(player)
	if not plot then
		notify(player, "Kamu belum punya plot. Klaim plot dulu.", "Error")
		return
	end
	PlotManager.ToggleSharpen(player, plot)
end)

-- ============================================================
-- STASIUN: upgrade level Batu Asah (hanya Gold, tanpa tempa)
-- ============================================================
Remotes.StationAction.OnServerEvent:Connect(function(player, action)
	if not allow(player, "inv", 0.2) or not inHub(player) then return end
	if type(action) ~= "string" then return end
	PlotManager.StopSharpening(player)

	local plot = PlotManager.GetPlayerPlot(player)
	if not plot then
		notify(player, "Kamu belum punya plot. Klaim plot dulu.", "Error")
		return
	end
	local profile = DataManager.Get(player)
	if not profile then return end

	if action == "Upgrade" then
		local cost = GameConfig.GetStationUpgradeCost(profile.stationLevel)
		if not cost then
			notify(player, "Batu Asah sudah level maksimal (Lv." .. GameConfig.GetMaxStationLevel() .. ").", "Info")
			return
		end
		if profile.gold < cost.gold then
			notify(player, "Gold tidak cukup! Butuh " .. GameConfig.FormatNumber(cost.gold) .. " G.", "Error")
			return
		end

		profile.gold -= cost.gold
		profile.stationLevel = cost.targetLevel

		DataManager.UpdateLeaderstats(player)
		DataManager.SyncToClient(player)
		PlotManager.UpdateStationVisuals(plot)
		PlotManager.UpdateStationLabel(plot)
		PlotManager.RefreshShowcase(player)

		local info = GameConfig.GetStationInfo(profile.stationLevel)
		notify(player, string.format("%s selesai! Cap asah naik ke Lv.%d.", info.name, info.sharpCap), "Success")
		return
	end
end)

Players.PlayerRemoving:Connect(function(player)
	PlotManager.StopSharpening(player)
end)
