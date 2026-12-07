-- Loot3DAssets: memuat model 3D harta dari Asset ID dengan cache & fallback aman.
-- Dipakai DungeonManager (peti/tanah/isi harta) dan PlotManager (pajangan).
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local Loot3DAssets = {}
local cache = {}   -- [assetId] = Model template
local failed = {}  -- [assetId] = os.clock()+120 (gagal dimuat/diblokir; coba lagi setelah lewat)
-- Muat (sekali) lalu kembalikan clone. nil bila gagal -> pemanggil memakai fallback.
function Loot3DAssets.Load(assetId: number): Model?
	if type(assetId) ~= "number" then return nil end
	if cache[assetId] then
		local ok, clone = pcall(function() return cache[assetId]:Clone() end)
		return (ok and clone) or nil
	end
	if failed[assetId] and os.clock() < failed[assetId] then return nil end
	local okLoad, container = pcall(function() return InsertService:LoadAsset(assetId) end)
	if not okLoad or not container then failed[assetId] = os.clock() + 120 return nil end
	local template = nil
	for _, c in ipairs(container:GetChildren()) do
		if c:IsA("Model") then template = c break end
	end
	if not template then
		-- Sebagian aset dimuat sebagai MeshPart/Part langsung -> bungkus jadi Model
		local part = container:FindFirstChildWhichIsA("BasePart")
		if part then
			local wrapper = Instance.new("Model")
			wrapper.Name = "LootAsset_" .. assetId
			part.Parent = wrapper
			template = wrapper
		end
	end
	if not template then container:Destroy() failed[assetId] = os.clock() + 120 return nil end
	-- Lepaskan template SEBELUM menghancurkan wadah (Destroy ikut menghancurkan isi)
	template.Parent = nil
	container:Destroy()
	for _, d in ipairs(template:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Tool") or d:IsA("ForceField") then d:Destroy() end
	end
	cache[assetId] = template
	local ok, clone = pcall(function() return template:Clone() end)
	return (ok and clone) or nil
end
function Loot3DAssets.GetFailedIds()
	local list = {}
	local now = os.clock()
	for id, retryAt in pairs(failed) do
		if now < retryAt then table.insert(list, id) end
	end
	table.sort(list)
	return list
end
-- Ukur batas model manual (GetBoundingBox tidak andal untuk model bertingkat).
function Loot3DAssets.Measure(model: Model)
	local minY, maxY, minX, maxX, minZ, maxZ = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
	local n = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			n += 1
			local p, s = d.Position, d.Size
			minY = math.min(minY, p.Y - s.Y / 2)
			maxY = math.max(maxY, p.Y + s.Y / 2)
			minX = math.min(minX, p.X - s.X / 2)
			maxX = math.max(maxX, p.X + s.X / 2)
			minZ = math.min(minZ, p.Z - s.Z / 2)
			maxZ = math.max(maxZ, p.Z + s.Z / 2)
		end
	end
	if n == 0 then return nil end
	return minY, maxY, minX, maxX, minZ, maxZ
end
-- Skala model ke targetHeight lalu tempatkan dasarnya tepat di targetCF (ground snap).
-- Semua part dijadikan dekorasi (anchored, tanpa collision). Mengembalikan part terbesar.
function Loot3DAssets.Place(model: Model, targetCF: CFrame, targetHeight: number, parent: Instance, maxSize: number?): BasePart?
	local minY, maxY, minX, maxX, minZ, maxZ = Loot3DAssets.Measure(model)
	if not minY then model:Destroy() return nil end
	local h = maxY - minY
	if h > 0.05 then
		local scale = targetHeight / h
		-- Batas ukuran maksimum: dimensi terbesar (tinggi/lebar/panjang) tidak boleh
		-- melebihi maxSize; skala diperkecil proporsional agar bentuk tidak rusak.
		if maxSize and maxSize > 0 then
			local widest = math.max(maxX - minX, maxZ - minZ)
			local maxDim = math.max(h, widest)
			if maxDim * scale > maxSize then
				scale = maxSize / maxDim
			end
		end
		if math.abs(scale - 1) > 0.02 then
			pcall(function() model:ScaleTo(scale) end)
			minY, maxY, minX, maxX, minZ, maxZ = Loot3DAssets.Measure(model)
			if not minY then model:Destroy() return nil end
		end
	end
	local center = Vector3.new((minX + maxX) / 2, minY, (minZ + maxZ) / 2)
	local move = targetCF * CFrame.new(-center)
	local snaps = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then snaps[#snaps + 1] = { part = d, cf = d.CFrame } end
	end
	for _, s in ipairs(snaps) do
		s.part.CFrame = move * s.cf
		s.part.Anchored = true
		s.part.CanCollide = false
		s.part.CanQuery = false
		s.part.CanTouch = false
	end
	model.Parent = parent
	local biggest = nil
	for _, s in ipairs(snaps) do
		if not biggest or s.part.Size.Magnitude > biggest.Size.Magnitude then biggest = s.part end
	end
	return biggest
end
-- Geser seluruh model secara kaku (untuk tween naik saat harta muncul)
function Loot3DAssets.RigidMove(model: Model, delta: CFrame)
	local snaps = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then snaps[#snaps + 1] = { part = d, cf = d.CFrame } end
	end
	for _, s in ipairs(snaps) do
		s.part.CFrame = delta * s.cf
	end
end

-- ============================================================
-- PRIORITAS MODEL LOKAL dari ReplicatedStorage/Loot3DModels
-- Folder berisi Model/MeshPart/Tool/Accessory/UnionOperation dengan nama
-- "Kategori_Deskripsi" (mis. Coin_Gold, Chest_Wood, DigMound_1).
-- ============================================================
local function getLocalFolder(): Folder?
	local name = GameConfig.Loot3D.localFolder
	local folder = ReplicatedStorage:FindFirstChild(name)
	return (folder and folder:IsA("Folder")) and folder or nil
end

-- Normalisasi apa pun (Model/Tool/Accessory/MeshPart/Union) menjadi Model berisi BasePart.
local function normalize(inst: Instance): Model?
	local clone = inst:Clone()
	local model = Instance.new("Model")
	model.Name = "LootLocal_" .. clone.Name
	local parts = {}
	if clone:IsA("BasePart") then
		parts[1] = clone
	else
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then parts[#parts + 1] = d end
		end
	end
	if #parts == 0 then
		clone:Destroy()
		model:Destroy()
		return nil
	end
	if clone:IsA("BasePart") then
		clone.Parent = model
	else
		-- Pindahkan hanya BasePart (Tool/Accessory dsb. tidak ikut ke dunia game)
		for _, p in ipairs(parts) do
			local cf = p.CFrame
			p.Parent = model
			p.CFrame = cf
		end
		clone:Destroy()
	end
	for _, d in ipairs(model:GetDescendants()) do
		-- Buang skrip & suara bawaan aset (bisa berisi ContentId rusak)
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") then d:Destroy() end
	end
	return model
end

local function findLocalByPrefix(prefixLower: string, exactName: string?): Instance?
	local folder = getLocalFolder()
	if not folder then return nil end
	local matches = {}
	for _, c in ipairs(folder:GetChildren()) do
		local n = string.lower(c.Name)
		if exactName and n == string.lower(exactName) then
			return c
		end
		if prefixLower ~= "" and string.sub(n, 1, #prefixLower) == prefixLower then
			matches[#matches + 1] = c
		end
	end
	if #matches == 0 then return nil end
	return matches[math.random(1, #matches)]
end

-- Peti harta lokal sesuai tier (kayu -> besi -> batu)
function Loot3DAssets.LoadLocalChest(tierIndex: number): Model?
	local names = GameConfig.Loot3D.chestLocalNames
	local wanted = (tierIndex <= 2) and names.wood or ((tierIndex <= 4) and names.iron or names.stone)
	local inst = findLocalByPrefix("", wanted) or findLocalByPrefix("chest")
	return inst and normalize(inst) or nil
end

-- Tanah gembur lokal
function Loot3DAssets.LoadLocalDig(): Model?
	local inst = findLocalByPrefix(string.lower(GameConfig.Loot3D.digLocalPrefix))
	return inst and normalize(inst) or nil
end

-- Item harta lokal: cocokkan kategori (dari GameConfig) ke awalan nama model,
-- lalu cocokkan kata kunci item ke nama model (alias).
function Loot3DAssets.LoadLocalItem(lootData): Model?
	local category = GameConfig.GetLoot3DCategory(lootData)
	if category then
		-- Kategori dikenali: hanya model dari kategori itu. Bila belum ada
		-- (mis. tombak), kembalikan nil -> fallback bola cahaya/gem, BUKAN model acak.
		local inst = findLocalByPrefix(category)
		return inst and normalize(inst) or nil
	end
	local folder = getLocalFolder()
	if not folder then return nil end
	local text = string.lower(tostring(lootData.itemId or "") .. " " .. tostring(lootData.name or ""))
	for _, c in ipairs(folder:GetChildren()) do
		local n = string.lower(c.Name)
		for _, words in pairs(GameConfig.Loot3D.categoryKeywords) do
			for _, w in ipairs(words) do
				if text:find(string.lower(w), 1, true) and n:find(string.lower(w), 1, true) then
					return normalize(c)
				end
			end
		end
	end
	-- Fallback terakhir: model lokal acak sesuai kelompok tier
	local isHigh = lootData.tierId ~= "Common" and lootData.tierId ~= "Uncommon"
	local groups = isHigh
		and { "crown", "key", "sword", "book", "shield", "staff", "chalice" }
		or { "coin", "compass", "amulet", "dagger", "flask", "mirror", "casket", "lantern" }
	local pool = {}
	for _, g in ipairs(groups) do
		for _, c in ipairs(folder:GetChildren()) do
			if string.sub(string.lower(c.Name), 1, #g) == g then
				pool[#pool + 1] = c
			end
		end
	end
	if #pool > 0 then
		return normalize(pool[math.random(1, #pool)])
	end
	return nil
end

return Loot3DAssets
