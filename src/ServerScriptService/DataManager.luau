local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local DataManager = {}
local Profiles = {}
local DataStoreAvailable = true
local MainStore = nil

local LOCK_TTL, AUTOSAVE_EVERY, MAX_RETRY = 300, 60, 5
local PendingSaves = 0
local ProfileSafe, Closing = {}, {}
local function dsKey(player) return "player_" .. player.UserId end
local function withRetry(fn)
	for i = 1, MAX_RETRY do
		if pcall(fn) then return true end
		task.wait(math.min(2 ^ i, 16))
	end
	return false
end
local function lockedByOther(old)
	local l = old and old._lock
	return l ~= nil and l.job ~= game.JobId and os.time() - l.t < LOCK_TTL
end
local function acquire(player)
	local locked, saved = false, nil
	local ok = withRetry(function()
		MainStore:UpdateAsync(dsKey(player), function(old)
			locked, saved = false, nil
			if lockedByOther(old) then locked = true return nil end
			old = old or {}
			old._lock = { job = game.JobId, t = os.time() }
			saved = old
			return old
		end)
	end)
	return ok, locked, saved
end

local ok, store = pcall(function()
	return DataStoreService:GetDataStore("AbyssalHoard_v1")
end)
if ok and store then
	MainStore = store
else
	DataStoreAvailable = false
	warn("[DataManager] DataStore unavailable (local/unpublished place). Running in session mode.")
end

local function newUid(): string
	return HttpService:GenerateGUID(false)
end
DataManager.NewUid = newUid

local function normalizeItem(item)
	if type(item) ~= "table" then return nil end
	local tierId = type(item.tierId) == "string" and item.tierId or "Common"
	local out = {
		uid = (type(item.uid) == "string" and #item.uid > 0) and item.uid or newUid(),
		itemId = type(item.itemId) == "string" and item.itemId or tierId,
		tierId = tierId,
		tierDisplay = type(item.tierDisplay) == "string" and item.tierDisplay or GameConfig.GetTierDisplay(tierId),
		name = type(item.name) == "string" and item.name or "Harta Tak Dikenal",
		value = math.max(1, math.floor(tonumber(item.value) or 1)),
		depth = math.max(0, math.floor(tonumber(item.depth) or 0)),
		favorite = item.favorite == true,
	}
	if type(item.color) == "table" and #item.color >= 3 then
		out.color = {
			math.clamp(tonumber(item.color[1]) or 1, 0, 1),
			math.clamp(tonumber(item.color[2]) or 1, 0, 1),
			math.clamp(tonumber(item.color[3]) or 1, 0, 1),
		}
	end
	if type(item.nameEn) == "string" then out.nameEn = item.nameEn end
	if type(item.lore) == "string" then out.lore = item.lore end
	return out
end
DataManager.NormalizeItem = normalizeItem

local function normalizeList(list)
	local out = {}
	if type(list) ~= "table" then return out end
	for _, item in ipairs(list) do
		local normalized = normalizeItem(item)
		if normalized then table.insert(out, normalized) end
	end
	return out
end

local function makeDefaultProfile()
	return {
		gold = 0,
		bestDepth = 0,
		totalSoldValue = 0,
		weaponTier = 1,
		stationLevel = 1,
		upgrades = {
			Weapon = 1,
			Armor = 1,
			Backpack = 1,
			Lantern = 1,
			PlotStorage = 1,
			Sharpness = 1,
		},
		backpack = {},
		trophies = {},
		lootCounts = {},
		plotStorage = {},
		receipts = {},
		daily = {
			dayKey = GameConfig.GetCurrentDayKey(),
			stats = {
				looted = 0,
				kills = 0,
				soldCount = 0,
				maxDepthToday = 0,
			},
			claimed = {},
		},
	}
end

local function ensureDailyReset(profile)
	local today = GameConfig.GetCurrentDayKey()
	if not profile.daily or profile.daily.dayKey ~= today then
		profile.daily = {
			dayKey = today,
			stats = {
				looted = 0,
				kills = 0,
				soldCount = 0,
				maxDepthToday = 0,
			},
			claimed = {},
		}
	end
end

-- Terapkan data tersimpan ke profil baru (dipakai LoadPlayer setelah lock didapat).
local function applySaved(profile, saved)
	profile.gold = tonumber(saved.gold) or 0
	profile.bestDepth = tonumber(saved.bestDepth) or 0
	profile.totalSoldValue = tonumber(saved.totalSoldValue) or 0
	if type(saved.upgrades) == "table" then
		for k, v in pairs(profile.upgrades) do
			profile.upgrades[k] = math.max(1, tonumber(saved.upgrades[k]) or v)
		end
	end
	if type(saved.plotStorage) == "table" then
		profile.plotStorage = normalizeList(saved.plotStorage)
	end
	if type(saved.backpack) == "table" then
		profile.backpack = normalizeList(saved.backpack)
	end
	if type(saved.trophies) == "table" then
		profile.trophies = saved.trophies
	end
	if type(saved.lootCounts) == "table" then
		profile.lootCounts = saved.lootCounts
	end
	if type(saved.daily) == "table" then
		profile.daily = saved.daily
	end
	profile.weaponTier = math.clamp(tonumber(saved.weaponTier) or GameConfig.GetWeaponTier(profile.upgrades.Weapon), 1, 6)
	profile.stationLevel = math.clamp(tonumber(saved.stationLevel) or 1, 1, #GameConfig.StationLevels)
	profile.receipts = type(saved.receipts) == "table" and saved.receipts or {}
end

function DataManager.LoadPlayer(player: Player)
	local profile = makeDefaultProfile()
	local safe = true
	if DataStoreAvailable and MainStore then
		safe = false
		for _ = 1, 6 do
			local ok, locked, saved = acquire(player)
			if ok and not locked then
				if type(saved) == "table" then applySaved(profile, saved) end
				safe = true
				break
			end
			task.wait(5)
			if not player:IsDescendantOf(Players) then return nil end
		end
	end
	if not safe then
		player:Kick("Data belum bisa dimuat. Coba masuk lagi sebentar lagi.")
		return nil
	end
	if not player:IsDescendantOf(Players) then
		DataManager.ReleaseLock(player)
		return nil
	end

	ProfileSafe[player] = true
	ensureDailyReset(profile)
	Profiles[player] = profile

	-- Create Roblox leaderstats
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local goldVal = Instance.new("IntValue")
	goldVal.Name = "Gold"
	goldVal.Value = profile.gold
	goldVal.Parent = ls

	local depthVal = Instance.new("IntValue")
	depthVal.Name = "MaxDepth"
	depthVal.Value = profile.bestDepth
	depthVal.Parent = ls

	return profile
end

-- Perbaikan diri: setiap item wajib punya uid (item lama / jatuh dari monster).
function DataManager.EnsureUids(profile)
	if not profile then return end
	for _, key in ipairs({ "backpack", "plotStorage" }) do
		local list = profile[key]
		if type(list) == "table" then
			for _, item in ipairs(list) do
				if type(item) == "table" and (type(item.uid) ~= "string" or item.uid == "") then
					item.uid = newUid()
				end
			end
		end
	end
end

function DataManager.Get(player: Player)
	return Profiles[player]
end

function DataManager.GetAllProfiles()
	return Profiles
end

function DataManager.UpdateLeaderstats(player: Player)
	local profile = Profiles[player]
	if not profile then return end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		local g = ls:FindFirstChild("Gold")
		local d = ls:FindFirstChild("MaxDepth")
		if g then g.Value = math.floor(profile.gold) end
		if d then d.Value = math.floor(profile.bestDepth) end
	end
end

function DataManager.SyncToClient(player: Player, extra)
	local profile = Profiles[player]
	if not profile then return end
	ensureDailyReset(profile)
	DataManager.EnsureUids(profile)

	local plotValue = 0
	for _, item in ipairs(profile.plotStorage) do
		plotValue += (item.value or 0)
	end

	local backpackValue = 0
	for _, item in ipairs(profile.backpack) do
		backpackValue += (item.value or 0)
	end

	local payload = {
		gold = profile.gold,
		bestDepth = profile.bestDepth,
		upgrades = profile.upgrades,
		weaponTier = profile.weaponTier,
		stationLevel = profile.stationLevel,
		sharpCap = GameConfig.GetSharpnessCap(profile.stationLevel),
		backpack = profile.backpack,
		backpackCount = #profile.backpack,
		backpackMax = GameConfig.GetBackpackCapacity(profile.upgrades.Backpack),
		backpackValue = backpackValue,
		plotStorage = profile.plotStorage,
		plotCount = #profile.plotStorage,
		plotMax = GameConfig.GetPlotCapacity(profile.upgrades.PlotStorage),
		plotValue = plotValue,
		daily = profile.daily,
		plotName = player:GetAttribute("PlotName") or "",
	}
	if extra then
		for k, v in pairs(extra) do
			payload[k] = v
		end
	end
	Remotes.SyncState:FireClient(player, payload)
end

-- Lepas session lock milik server ini (dipanggil bila load batal / pemain keluar).
function DataManager.ReleaseLock(player: Player)
	if not MainStore then return end
	withRetry(function()
		MainStore:UpdateAsync(dsKey(player), function(old)
			if old and old._lock and old._lock.job == game.JobId then old._lock = nil return old end
			return nil
		end)
	end)
end

function DataManager.SavePlayer(player: Player, release: boolean?): boolean
	local profile = Profiles[player]
	if not profile or not ProfileSafe[player] or not MainStore then return true end
	local data = {
		gold = profile.gold,
		bestDepth = profile.bestDepth,
		totalSoldValue = profile.totalSoldValue,
		weaponTier = profile.weaponTier,
		stationLevel = profile.stationLevel,
		upgrades = profile.upgrades,
		backpack = profile.backpack,
		plotStorage = profile.plotStorage,
		trophies = profile.trophies,
		lootCounts = profile.lootCounts,
		daily = profile.daily,
		receipts = profile.receipts,
	}
	PendingSaves += 1
	local wrote = false
	local ok = withRetry(function()
		MainStore:UpdateAsync(dsKey(player), function(old)
			wrote = false
			if lockedByOther(old) then return nil end
			data._lock = (not release) and { job = game.JobId, t = os.time() } or nil
			wrote = true
			return data
		end)
	end)
	PendingSaves -= 1
	return ok and wrote
end

-- Catat harta yang ditemukan: hitung per tier + simpan temuan terbaik (untuk pajangan di plot).
-- Mengembalikan true kalau ada trofi baru/terbaik (pajangan perlu di-refresh).
function DataManager.RecordLoot(player: Player, lootData): boolean
	local profile = Profiles[player]
	if not profile or type(lootData) ~= "table" then return false end
	local id = lootData.tierId
	if type(id) ~= "string" then return false end

	profile.trophies = profile.trophies or {}
	profile.lootCounts = profile.lootCounts or {}
	profile.lootCounts[id] = (profile.lootCounts[id] or 0) + 1

	local best = profile.trophies[id]
	if not best or (lootData.value or 0) > (best.value or 0) then
		profile.trophies[id] = {
			itemId = lootData.itemId,
			name = lootData.name,
			value = lootData.value,
			depth = lootData.depth,
			color = lootData.color,
		}
		return true
	end
	return false
end

function DataManager.RemovePlayer(player: Player)
	if Closing[player] then return end
	Closing[player] = true
	DataManager.SavePlayer(player, true)
	Profiles[player], ProfileSafe[player], Closing[player] = nil, nil, nil
end

function DataManager.PendingSaveCount() return PendingSaves end
function DataManager.IsSafe(player) return ProfileSafe[player] == true end

-- Autosave berkala (tiap AUTOSAVE_EVERY detik), bergiliran agar tidak membanjiri DataStore.
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_EVERY)
		for player in pairs(Profiles) do
			if not Closing[player] then task.spawn(DataManager.SavePlayer, player) end
			task.wait(0.4)
		end
	end
end)

function DataManager.AddDailyProgress(player: Player, statKey: string, amount: number, isMax: boolean?)
	local profile = Profiles[player]
	if not profile then return end
	ensureDailyReset(profile)
	if isMax then
		if amount > (profile.daily.stats[statKey] or 0) then
			profile.daily.stats[statKey] = amount
		end
	else
		profile.daily.stats[statKey] = (profile.daily.stats[statKey] or 0) + amount
	end
end

-- ============================================================
-- HELPER INVENTORY (dipakai ShopAndPlotServer / PlotManager)
-- ============================================================
function DataManager.GetContainer(profile, source)
	if not profile then return nil end
	if source == "backpack" then return profile.backpack end
	if source == "storage" or source == "plotStorage" then return profile.plotStorage end
	return nil
end

function DataManager.FindItem(profile, source, uid)
	local list = DataManager.GetContainer(profile, source)
	if not list then return nil, nil end
	for idx, item in ipairs(list) do
		if item.uid == uid then return item, idx end
	end
	return nil, nil
end

function DataManager.CountTier(profile, source, tierId): number
	local list = DataManager.GetContainer(profile, source)
	if not list then return 0 end
	local count = 0
	for _, item in ipairs(list) do
		if item.tierId == tierId then count += 1 end
	end
	return count
end

-- Ambil item termurah dari tier tertentu (kecuali favorit), untuk biaya upgrade/tempa.
function DataManager.ConsumeTier(profile, source, tierId, count): number
	local list = DataManager.GetContainer(profile, source)
	if not list or count <= 0 then return 0 end
	local candidates = {}
	for idx, item in ipairs(list) do
		if item.tierId == tierId and not item.favorite then
			table.insert(candidates, { idx = idx, value = item.value or 0 })
		end
	end
	table.sort(candidates, function(a, b) return a.value < b.value end)
	local removeSet = {}
	local consumed = 0
	for _, entry in ipairs(candidates) do
		if consumed >= count then break end
		removeSet[entry.idx] = true
		consumed += 1
	end
	if consumed == 0 then return 0 end
	local kept = {}
	for idx, item in ipairs(list) do
		if not removeSet[idx] then table.insert(kept, item) end
	end
	if source == "backpack" then
		profile.backpack = kept
	else
		profile.plotStorage = kept
	end
	return consumed
end

-- Hapus item berdasarkan daftar uid. Mengembalikan item yang benar-benar dihapus.
function DataManager.RemoveByUids(profile, source, uidSet): { any }
	local list = DataManager.GetContainer(profile, source)
	if not list then return {} end
	local removed = {}
	local kept = {}
	for _, item in ipairs(list) do
		if uidSet[item.uid] then
			table.insert(removed, item)
		else
			table.insert(kept, item)
		end
	end
	if #removed == 0 then return removed end
	if source == "backpack" then
		profile.backpack = kept
	else
		profile.plotStorage = kept
	end
	return removed
end

function DataManager.ToggleFavorite(profile, source, uid): boolean
	local item = DataManager.FindItem(profile, source, uid)
	if not item then return false end
	item.favorite = not item.favorite
	return true
end

return DataManager
