local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DataManager = require(ServerScriptService:WaitForChild("DataManager"))
local PlotManager = require(ServerScriptService:WaitForChild("PlotManager"))
local Loot3DAssets = require(ServerScriptService:WaitForChild("Loot3DAssets"))
local InsertService = game:GetService("InsertService")

-- ============================================================
-- SOUND ID INTERAKSI TAHAN E (mudah diganti)
-- chest.process = selama E ditahan di peti | chest.open = saat peti selesai terbuka
-- dig.process   = selama E ditahan menggali  | dig.done    = saat tanah selesai digali
-- ============================================================
local HOLD_SFX = {
	chest = {
		process = "rbxassetid://9120829478",   -- kriet kayu peti
		open = "rbxassetid://85293451280295", -- peti terbuka (148752521 tidak berbunyi)
	},
	dig = {
		process = "rbxassetid://9120634046", -- kerukan tanah
		done = "rbxassetid://9120863506",    -- tanah selesai digali
	},
}

-- Batas mulut goa: monster tidak boleh mengejar keluar melewati pintu goa
local CAVE_MOUTH_Z = GameConfig.CAVE_START_Z - 2

-- Cache template model monster dari Asset ID (dimuat sekali via InsertService, di-clone tiap spawn)
local MonsterRigCache: { [number]: Model } = {}

local function loadMonsterRig(assetId: number): Model?
	local cached = MonsterRigCache[assetId]
	if cached then
		return cached:Clone()
	end
	local ok, container = pcall(function()
		return InsertService:LoadAsset(assetId)
	end)
	if not ok or not container then
		warn("[DungeonManager] Gagal memuat model monster AssetId " .. tostring(assetId))
		return nil
	end
	local template: Model? = nil
	for _, c in ipairs(container:GetChildren()) do
		if c:IsA("Model") then
			template = c
			break
		end
	end
	if template then
		-- Lepaskan template dari container SEBELUM menghancurkan wadahnya.
		-- (Destroy pada container ikut menghancurkan isi template -> Clone jadi model kosong.)
		template.Parent = nil
		container:Destroy()
	elseif container:IsA("Model") then
		template = container
		container.Parent = nil
	else
		container:Destroy()
		warn("[DungeonManager] Asset " .. tostring(assetId) .. " tidak berisi Model")
		return nil
	end
	-- Buang skrip internal: model dipakai murni sebagai tampilan + Humanoid
	for _, d in ipairs(template:GetDescendants()) do
		-- Buang skrip/suara bawaan aset (SFX monster dibuat sendiri)
		if d:IsA("LuaSourceContainer") or d:IsA("Tool") or d:IsA("ForceField") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	MonsterRigCache[assetId] = template
	return template:Clone()
end

-- Animasi monster: ID animasi default Roblox per tipe rig (aman bila gagal dimuat)
local MONSTER_ANIM_IDS = {
	-- Isi nil (hapus) bila tidak dipakai; track hanya dimuat bila ID berupa angka.
	R6 = {
		walk = 180426354,
		idle = 180435571,
		attack = 129967390, -- tool slash R6
		hit = nil,          -- ID animasi kena serangan (opsional)
		death = nil,        -- ID animasi mati (opsional)
	},
	R15 = {
		walk = 507777826,
		idle = 507766666,
		attack = 522635514, -- tool slash R15
		hit = nil,
		death = nil,
	},
}

local function getRigType(rig: Model): string?
	if rig:FindFirstChild("UpperTorso") or rig:FindFirstChild("LowerTorso") or rig:FindFirstChild("RightUpperArm") then
		return "R15"
	elseif rig:FindFirstChild("Torso") or (rig:FindFirstChild("Right Arm") and rig:FindFirstChild("Left Arm")) then
		return "R6"
	end
	return nil
end

local function hasMotor6D(rig: Model): boolean
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("Motor6D") then
			return true
		end
	end
	return false
end

local function loadAnimTrack(animator: Animator, assetId: number?): AnimationTrack?
	if type(assetId) ~= "number" then return nil end
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://" .. assetId
	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if ok and track then
		return track
	end
	return nil
end

local SegmentsFolder = Workspace:WaitForChild("DungeonSegments")
local LootFolder = Workspace:WaitForChild("DungeonLoot")
local MonstersFolder = Workspace:WaitForChild("DungeonMonsters")

local ActiveSegments = {} -- [segIdx] = Model
local SegmentLoot = {}    -- [segIdx] = { Part/Model }
local SegmentMonsters = {} -- [segIdx] = { Model }

local L = GameConfig.SEGMENT_LENGTH
local D = GameConfig.SEGMENT_DROP_Y
local W = GameConfig.TUNNEL_WIDTH
local H = GameConfig.TUNNEL_HEIGHT
local DIAG = math.sqrt(L * L + D * D)
local SLOPE_ANGLE = math.atan2(D, L)

local function makePart(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(p :: any)[k] = v
	end
	return p
end

local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

-- Transformasi kaku untuk Model: JANGAN pakai PivotTo di sini.
-- GetPivot() pada model bertingkat bisa mengembalikan rotasi tak wajar; PivotTo
-- kemudian memiringkan model dan tinggi bbox membesar tiap panggilan.
local function rigidTransform(rig: Model, delta: CFrame)
	local snaps = {}
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("BasePart") then
			snaps[#snaps + 1] = { part = d, cf = d.CFrame }
		end
	end
	for _, s in ipairs(snaps) do
		s.part.CFrame = delta * s.cf
	end
end

local function makeDust(parent: Instance, color: Color3)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Dust"
	pe.Color = ColorSequence.new(color)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.5) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.5, 0.9)
	pe.Speed = NumberRange.new(3, 6)
	pe.SpreadAngle = Vector2.new(70, 70)
	pe.Acceleration = Vector3.new(0, -2, 0)
	pe.Rate = 22
	pe.Enabled = false
	pe.Parent = parent
	return pe
end

-- Bola cahaya berwarna tier yang naik dari peti/galian saat harta diambil
local function riseOrb(position: Vector3, color: Color3)
	local orb = makePart({
		Name = "LootOrb",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.1, 1.1, 1.1),
		Position = position,
		Color = color,
		Material = Enum.Material.Neon,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	orb.Parent = LootFolder
	TweenService:Create(orb, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = position + Vector3.new(0, 3, 0),
		Transparency = 1,
	}):Play()
	Debris:AddItem(orb, 1.2)
end

-- Model 3D harta asli; fallback ke bola cahaya bila aset gagal dimuat.
local function riseLootItem(position: Vector3, lootData): boolean
	-- Prioritas: model lokal Loot3DModels, lalu Asset ID
	local model = Loot3DAssets.LoadLocalItem(lootData)
	if not model then
		local ids = GameConfig.GetLoot3DIds(lootData)
		if #ids == 0 then return false end
		model = Loot3DAssets.Load(ids[math.random(1, #ids)])
	end
	if not model then return false end
	local anchor = Loot3DAssets.Place(model, CFrame.new(position) * CFrame.Angles(0, math.random() * math.pi * 2, 0), GameConfig.Loot3D.itemHeight, LootFolder, GameConfig.Loot3D.maxSize.item)
	if not anchor then return false end
	-- Aura kelangkaan Rare ke atas
	local tierColor = GameConfig.Loot3D.tierColors[lootData.tierId]
	if tierColor then
		local light = Instance.new("PointLight")
		light.Color = tierColor
		light.Range = 10
		light.Brightness = 1.8
		light.Shadows = false
		light.Parent = anchor
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			TweenService:Create(d, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = d.CFrame + Vector3.new(0, 3, 0),
				Transparency = 1,
			}):Play()
		end
	end
	Debris:AddItem(model, 1.4)
	return true
end

-- Pecahan koin saat peti terbuka / tanah tergali (visual ringan, cepat hilang)
local function spawnCoins(position: Vector3, color: Color3, count: number?)
	local n = count or 6
	for i = 1, n do
		local c = makePart({
			Name = "Coin",
			Size = Vector3.new(0.3, 0.12, 0.3),
			Position = position,
			Color = color,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Transparency = 0.1,
			Shape = Enum.PartType.Cylinder,
		})
		c.Orientation = Vector3.new(0, 0, 90)
		c.Parent = LootFolder
		local dir = Vector3.new(math.random(-10, 10) / 10, 1, math.random(-10, 10) / 10).Unit
		TweenService:Create(c, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = position + dir * math.random(3, 6),
			Orientation = Vector3.new(math.random(0, 360), math.random(0, 360), 90),
			Transparency = 1,
		}):Play()
		Debris:AddItem(c, 0.6)
	end
end

-- Harta di goa: PETI (buka tutup) atau TANAH GALIAN (tahan tombol untuk menggali).
-- Makin dalam, makin sering harta terkubur dan butuh waktu gali lebih lama.
local function spawnLootNode(segIdx: number, segFolder: Folder, zPos: number, yFloor: number)
	local segDepth = segIdx * GameConfig.METERS_PER_SEGMENT + math.random(2, GameConfig.METERS_PER_SEGMENT - 2)
	local lootData = GameConfig.RollLootAtDepth(segDepth)
	lootData.uid = DataManager.NewUid()
	local lootColor = Color3.new(lootData.color[1], lootData.color[2], lootData.color[3])
	local tierIndex = 1
	for i, t in ipairs(GameConfig.LootTiers) do
		if t.id == lootData.tierId then
			tierIndex = i
			break
		end
	end
	local biome = GameConfig.GetBiomeForDepth(segDepth)
	local xOffset = math.random(-math.floor(W / 2 - 4), math.floor(W / 2 - 4))

	local digChance = math.clamp(0.12 + segDepth / 350, 0.12, 0.75)
	local isDig = math.random() < digChance

	local node = Instance.new("Model")
	node.Name = (isDig and "DigSpot_" or "Chest_") .. lootData.tierId
	local baseCF = CFrame.new(xOffset, yFloor, zPos) * CFrame.Angles(-SLOPE_ANGLE, 0, 0)

	local base: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false

	local playOpen: () -> ()
	local holdBegan: () -> ()
	local holdEnded: () -> ()
	local collected = false
	local labelOffset = 3.4

	-- Audio tahan-E: loop selama E ditahan, berhenti bersih saat dilepas/batal/selesai.
	local holdSound: Sound? = nil
	local holdCount = 0
	local function beginHoldSound(soundId: string)
		holdCount += 1
		if holdCount > 1 or not base.Parent then return end
		if holdSound then holdSound:Destroy() end
		local s = Instance.new("Sound")
		s.SoundId = soundId
		s.Looped = true
		s.Volume = 0.5
		s.Parent = base
		s:Play()
		holdSound = s
	end
	local function endHoldSound()
		holdCount = math.max(0, holdCount - 1)
		if holdCount == 0 and holdSound then
			holdSound:Stop()
			holdSound:Destroy()
			holdSound = nil
		end
	end
	local function playSoundOnce(soundId: string, volume: number?)
		local s = Instance.new("Sound")
		s.SoundId = soundId
		s.Volume = volume or 0.6
		s.Parent = base
		s:Play()
		task.delay(5, function()
			if s.Parent then s:Destroy() end
		end)
	end

	if not isDig then
		-- PETI -------------------------------------------------------
		local rustic = (biome.minDepth == 0)
		local bodyColor = rustic and Color3.fromRGB(112, 76, 42) or biome.wallColor:Lerp(Color3.new(0, 0, 0), 0.25)
		local bodyMat = rustic and Enum.Material.Wood or Enum.Material.Metal

		base = makePart({
			Name = "Base",
			Size = Vector3.new(3.2, 1.8, 2.2),
			CFrame = baseCF * CFrame.new(0, 0.9, 0),
			Color = bodyColor,
			Material = bodyMat,
			Parent = node,
		})
		node.PrimaryPart = base

		for _, bx in ipairs({ -1.1, 1.1 }) do
			makePart({
				Name = "Band",
				Size = Vector3.new(0.3, 1.86, 2.26),
				CFrame = baseCF * CFrame.new(bx, 0.9, 0),
				Color = Color3.fromRGB(60, 62, 70),
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = node,
			})
		end

		local hinge = baseCF * CFrame.new(0, 1.8, -1.1)
		local closedCF = hinge * CFrame.new(0, 0.25, 1.1)
		local openCF = hinge * CFrame.Angles(math.rad(-105), 0, 0) * CFrame.new(0, 0.25, 1.1)
		local peekCF = hinge * CFrame.Angles(math.rad(-14), 0, 0) * CFrame.new(0, 0.25, 1.1)

		local lid = makePart({
			Name = "Lid",
			Size = Vector3.new(3.2, 0.5, 2.2),
			CFrame = closedCF,
			Color = bodyColor:Lerp(Color3.new(1, 1, 1), 0.08),
			Material = bodyMat,
			CanCollide = false,
			Parent = node,
		})

		makePart({
			Name = "Lock",
			Size = Vector3.new(0.55, 0.6, 0.25),
			CFrame = baseCF * CFrame.new(0, 1.55, 1.15),
			Color = Color3.fromRGB(235, 190, 70),
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = node,
		})

		if not rustic then
			makePart({
				Name = "Rune",
				Size = Vector3.new(2.4, 0.12, 0.12),
				CFrame = baseCF * CFrame.new(0, 1.1, 1.12),
				Color = biome.accentColor,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = node,
			})
		end

		local glow = makePart({
			Name = "Glow",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.4, 1.4, 1.4),
			CFrame = baseCF * CFrame.new(0, 1.7, 0),
			Color = lootColor,
			Material = Enum.Material.Neon,
			Transparency = 1,
			CanCollide = false,
			Parent = node,
		})

		-- Model peti 3D sesuai tier maksimalnya (fallback: peti prosedural di atas)
		local chestModel: Model? = Loot3DAssets.LoadLocalChest(tierIndex)
		if not chestModel then
			for _, c in ipairs(GameConfig.Loot3D.chests) do
				if tierIndex <= c.maxTierIndex then
					chestModel = Loot3DAssets.Load(c.assetId)
					break
				end
			end
		end
		if chestModel then
			for _, ch in ipairs(node:GetChildren()) do
				if ch:IsA("BasePart") and ch ~= base then
					ch.Transparency = 1
					ch.CanQuery = false
					ch.CanTouch = false
				end
			end
			base.Transparency = 1
			Loot3DAssets.Place(chestModel, baseCF, GameConfig.Loot3D.chestHeight, node, GameConfig.Loot3D.maxSize.chest)
		end

		prompt.ActionText = "Buka Peti"
		prompt.ObjectText = "Peti Harta"
		prompt.HoldDuration = 0.6

		holdBegan = function()
			beginHoldSound(HOLD_SFX.chest.process)
			TweenService:Create(lid, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = peekCF }):Play()
		end
		holdEnded = function()
			endHoldSound()
			if not collected then
				TweenService:Create(lid, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = closedCF }):Play()
			end
		end
		playOpen = function()
			endHoldSound()
			playSoundOnce(HOLD_SFX.chest.open, 0.65)
			TweenService:Create(lid, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = openCF }):Play()
			-- Gembok pecah lalu koin meledak keluar dari peti
			local lock = node:FindFirstChild("Lock")
			if lock and lock:IsA("BasePart") then
				TweenService:Create(lock, TweenInfo.new(0.25), { Transparency = 1, Size = Vector3.new(0.1, 0.1, 0.1) }):Play()
			end
			glow.Transparency = 0.25
			TweenService:Create(glow, TweenInfo.new(1.0), { Transparency = 1 }):Play()
			spawnCoins(base.Position + Vector3.new(0, 2.0, 0), lootColor, 7)
			if chestModel then
				for _, d in ipairs(chestModel:GetDescendants()) do
					if d:IsA("BasePart") then
						TweenService:Create(d, TweenInfo.new(0.8), { Transparency = 1, CFrame = d.CFrame + Vector3.new(0, 0.6, 0) }):Play()
					end
				end
			end
			if not riseLootItem(base.Position + Vector3.new(0, 2.2, 0), lootData) then
				riseOrb(base.Position + Vector3.new(0, 2.2, 0), lootColor)
			end
		end
	else
		-- TANAH GALIAN -----------------------------------------------
		local dirtColor = biome.floorColor:Lerp(Color3.fromRGB(100, 76, 52), 0.55)

		base = makePart({
			Name = "Base",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.5, 4.8, 4.8),
			CFrame = baseCF * CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = dirtColor,
			Material = Enum.Material.Ground,
			Parent = node,
		})
		node.PrimaryPart = base

		local top = makePart({
			Name = "MoundTop",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.9, 3.2, 3.2),
			CFrame = baseCF * CFrame.new(0, 1.55, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = dirtColor:Lerp(Color3.new(0, 0, 0), 0.12),
			Material = Enum.Material.Ground,
			CanCollide = false,
			Parent = node,
		})

		local rocks = {}
		for i = 1, 4 do
			local ang = math.rad(i * 90 + math.random(-25, 25))
			local rad = 2.2 + math.random() * 0.7
			local sz = 0.8 + math.random() * 0.7
			table.insert(rocks, makePart({
				Name = "Rock",
				Size = Vector3.new(sz, sz * 0.8, sz),
				CFrame = baseCF * CFrame.new(math.cos(ang) * rad, sz * 0.35, math.sin(ang) * rad)
					* CFrame.Angles(math.rad(math.random(0, 50)), math.rad(math.random(0, 180)), math.rad(math.random(0, 50))),
				Color = biome.wallColor:Lerp(Color3.new(0, 0, 0), 0.2),
				Material = biome.material,
				CanCollide = false,
				Parent = node,
			}))
		end

		-- Kilau kecil berwarna tier mengintip dari tanah (petunjuk samar)
		local peek = makePart({
			Name = "Peek",
			Size = Vector3.new(0.5, 0.35, 0.5),
			CFrame = baseCF * CFrame.new(0.3, 2.0, 0.2) * CFrame.Angles(0, math.rad(35), math.rad(12)),
			Color = lootColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = node,
		})

		local dust = makeDust(base, dirtColor:Lerp(Color3.new(1, 1, 1), 0.2))

		-- Model tanah gembur 3D (fallback: gundukan prosedural di atas)
		local digModel: Model? = Loot3DAssets.LoadLocalDig()
		if not digModel then
			local digIds = GameConfig.Loot3D.digModels
			if #digIds > 0 then
				digModel = Loot3DAssets.Load(digIds[math.random(1, #digIds)])
			end
		end
		if digModel then
			for _, ch in ipairs(node:GetChildren()) do
				if ch:IsA("BasePart") and ch ~= base then
					ch.Transparency = 1
					ch.CanQuery = false
					ch.CanTouch = false
				end
			end
			Loot3DAssets.Place(digModel, baseCF, GameConfig.Loot3D.digHeight, node, GameConfig.Loot3D.maxSize.dig)
		end

		prompt.ActionText = "Gali Tanah"
		prompt.ObjectText = "Tanah Gembur"
		prompt.HoldDuration = 1.1 + math.min(1.0, segDepth / 500)
		labelOffset = 3.0

		-- Tanah bergetar selama digali
		local holders = 0
		local baseHome, topHome = base.CFrame, top.CFrame
		holdBegan = function()
			holders += 1
			beginHoldSound(HOLD_SFX.dig.process)
			dust.Enabled = true
			if holders > 1 then
				return
			end
			task.spawn(function()
				while holders > 0 and base.Parent and not collected do
					local dx, dz = (math.random() - 0.5) * 0.2, (math.random() - 0.5) * 0.2
					base.CFrame = baseHome * CFrame.new(0, 0, 0) + Vector3.new(dx, 0, dz)
					top.CFrame = topHome + Vector3.new(dx, 0, dz)
					task.wait(0.05)
				end
				if base.Parent and not collected then
					base.CFrame = baseHome
					top.CFrame = topHome
				end
			end)
		end
		holdEnded = function()
			holders = math.max(0, holders - 1)
			endHoldSound()
			if holders == 0 then
				dust.Enabled = false
			end
		end
		playOpen = function()
			endHoldSound()
			playSoundOnce(HOLD_SFX.dig.done, 0.6)
			dust.Enabled = true
			task.delay(0.35, function()
				dust.Enabled = false
			end)
			-- Lubang galian muncul dan menganga saat tanah dibuka
			local pit = makePart({
				Name = "Pit",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.25, 3.8, 3.8),
				CFrame = baseCF * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(24, 18, 14),
				Material = Enum.Material.Ground,
				CanCollide = false,
				CanQuery = false,
				Transparency = 0.35,
				Parent = node,
			})
			TweenService:Create(pit, TweenInfo.new(0.45), { Transparency = 0.12 }):Play()

			local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(base, info, { Transparency = 1, Size = Vector3.new(0.2, base.Size.Y, base.Size.Z) }):Play()
			TweenService:Create(top, info, { Transparency = 1, Size = Vector3.new(0.2, top.Size.Y, top.Size.Z) }):Play()
			for _, r in ipairs(rocks) do
				TweenService:Create(r, info, { Transparency = 1 }):Play()
			end
			TweenService:Create(peek, info, { Transparency = 1 }):Play()
			spawnCoins(base.Position + Vector3.new(0, 1.4, 0), lootColor, 8)
			if digModel then
				for _, d in ipairs(digModel:GetDescendants()) do
					if d:IsA("BasePart") then
						TweenService:Create(d, TweenInfo.new(0.7), { Transparency = 1, CFrame = d.CFrame + Vector3.new(0, 0.4, 0) }):Play()
					end
				end
			end
			if not riseLootItem(base.Position + Vector3.new(0, 1.8, 0), lootData) then
				riseOrb(base.Position + Vector3.new(0, 1.8, 0), lootColor)
			end
		end
	end

	-- Cahaya samar berwarna tier = petunjuk kelangkaan tanpa membuka isinya
	local light = Instance.new("PointLight")
	light.Color = lootColor
	light.Range = 12
	light.Brightness = 1.1
	light.Parent = base

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(4.5, 0, 1.1, 0)
	bb.StudsOffset = Vector3.new(0, labelOffset, 0)
	bb.MaxDistance = 38
	bb.Parent = base

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = prompt.ObjectText
	lbl.TextColor3 = lootColor:Lerp(Color3.new(1, 1, 1), 0.35)
	lbl.TextStrokeTransparency = 0.2
	lbl.Font = Enum.Font.GothamBold
	lbl.TextScaled = true
	lbl.Parent = bb

	prompt.Parent = base
	node.Parent = segFolder

	prompt.PromptButtonHoldBegan:Connect(function()
		if not collected then
			holdBegan()
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function()
		holdEnded()
	end)

	prompt.Triggered:Connect(function(player)
		if collected then return end
		local profile = DataManager.Get(player)
		if not profile then return end

		local maxCap = GameConfig.GetBackpackCapacity(profile.upgrades.Backpack)
		if #profile.backpack >= maxCap then
			Remotes.NotifyClient:FireClient(player, "Tas penuh (" .. #profile.backpack .. "/" .. maxCap .. ")! Kembali ke Plot untuk menyimpan harta.", "Error")
			holdEnded()
			return
		end

		collected = true
		prompt.Enabled = false
		table.insert(profile.backpack, lootData)
		local newTrophy = DataManager.RecordLoot(player, lootData)
		DataManager.AddDailyProgress(player, "looted", 1, false)
		DataManager.SyncToClient(player)
		if newTrophy then
			PlotManager.RefreshShowcase(player)
		end
		Remotes.DamagePopup:FireClient(player, base.Position + Vector3.new(0, 2, 0), "+1 " .. lootData.name, lootData.color)
		-- Pop-up layar untuk harta Rare ke atas
		if GameConfig.Loot3D.tierColors[lootData.tierId] then
			local popupRemote = Remotes:FindFirstChild("RareLootPopup")
			if popupRemote then
				popupRemote:FireClient(player, lootData)
			end
		end

		bb.Enabled = false
		light.Enabled = false
		playOpen()
		task.delay(1.4, function()
			if node.Parent then
				node:Destroy()
			end
		end)

		-- Harta baru muncul lagi di titik yang sama setelah beberapa saat
		task.delay(math.random(18, 28), function()
			if ActiveSegments[segIdx] and segFolder.Parent then
				spawnLootNode(segIdx, segFolder, zPos, yFloor)
			end
		end)
	end)
end

local function spawnMonster(segIdx: number, monFolder: Folder, zPos: number, yFloor: number, forcedAssetId: number?, isBoss: boolean?)
	local depthMeters = math.max(5, segIdx * GameConfig.METERS_PER_SEGMENT + math.random(3, GameConfig.METERS_PER_SEGMENT - 3))
	local zone = GameConfig.GetMonsterZone(depthMeters)
	-- Segmen biasa di luar arena boss tetap memakai monster elit (zona 2)
	if zone.isBossZone and not isBoss then
		zone = GameConfig.MonsterZones[2]
	end
	local stats = GameConfig.GetZoneMonsterStats(depthMeters, zone)
	local tmpl = GameConfig.GetMonsterStatsAtDepth(depthMeters).template -- hanya untuk tampilan blok cadangan
	local assetId = forcedAssetId or zone.modelIds[math.random(1, #zone.modelIds)]

	local xOffset = math.random(-math.floor(W / 2 - 5), math.floor(W / 2 - 5))
	local spawnPos = Vector3.new(xOffset, yFloor + 1.5, zPos)

	local m: Model? = nil
	local body: BasePart? = nil
	local hum: Humanoid? = nil
	local rigName: string? = nil
	local rigHeight = tmpl.size.Y

	-- Muat model aset sesuai zona (kroco / elit / boss)
	local rig = loadMonsterRig(assetId)
	if rig then
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("Tool") or d:IsA("ForceField") then
				d:Destroy()
			end
		end
		local rigHum = rig:FindFirstChildOfClass("Humanoid")
		if not rigHum then
			-- Beberapa model aset (mis. boss) tidak punya Humanoid -> buat agar bisa digerakkan & diserang
			rigHum = Instance.new("Humanoid")
			rigHum.Parent = rig
		end
		-- Deteksi rig beranimasi (punya Motor6D) vs perakitan statis tanpa sendi
		local hasMotor = false
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("Motor6D") then
				hasMotor = true
				break
			end
		end
		local hrp: BasePart? = nil
		if hasMotor then
			hrp = rig:FindFirstChild("HumanoidRootPart") or rig.PrimaryPart or rig:FindFirstChildWhichIsA("BasePart")
		else
			-- Perakitan statis: pakai part TERBESAR sebagai akar agar stabil saat digerakkan
			for _, p in ipairs(rig:GetDescendants()) do
				if p:IsA("BasePart") and (hrp == nil or (p.Size.X * p.Size.Y * p.Size.Z) > (hrp.Size.X * hrp.Size.Y * hrp.Size.Z)) then
					hrp = p
				end
			end
		end
		if hrp then
			hrp.Name = "HumanoidRootPart"
			for _, p in ipairs(rig:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Anchored = false
				end
			end
			-- Ukur tinggi & dasar model langsung dari BasePart (lebih andal daripada
			-- GetBoundingBox/GetExtentsSize pada model bertingkat yang bisa mengembalikan nilai liar).
			local function measureRig()
				local minY, maxY = 1e9, -1e9
				for _, p in ipairs(rig:GetDescendants()) do
					if p:IsA("BasePart") then
						minY = math.min(minY, p.Position.Y - p.Size.Y / 2)
						maxY = math.max(maxY, p.Position.Y + p.Size.Y / 2)
					end
				end
				if minY > maxY then return nil end
				return minY, maxY - minY
			end
			-- Skalakan model agar tingginya konsisten per zona
			local targetH = zone.targetHeight * (isBoss and 1.3 or 1)
			local _, hNow = measureRig()
			if hNow and hNow > 0.5 then
				local scale = targetH / hNow
				if math.abs(scale - 1) > 0.08 then
					pcall(function()
						rig:ScaleTo(scale)
					end)
				end
			end
			local pivotPos = rig:GetPivot().Position
			rigidTransform(rig, CFrame.new(spawnPos) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0) * CFrame.new(-pivotPos))
			local minY, hFinal = measureRig()
			if minY and hFinal then
				rigidTransform(rig, CFrame.new(0, (yFloor + 0.3) - minY, 0))
				rigHeight = hFinal
			end
			-- Perakitan tanpa Motor6D: kunci semua part ke akar supaya tidak berhamburan
			-- (tanpa weld, physics membiarkan 1000+ part jatuh terpisah dan model rusak)
			if not hasMotor then
				for _, p in ipairs(rig:GetDescendants()) do
					if p:IsA("BasePart") and p ~= hrp then
						local w = Instance.new("WeldConstraint")
						w.Part0 = hrp
						w.Part1 = p
						w.Parent = p
					end
				end
				-- Model statis tanpa sendi: akar dikunci di lantai agar Humanoid tidak
				-- menarik model naik/turun. Pergerakan ditangani AI (lihat glideTo).
				hrp.Anchored = true
				rig:SetAttribute("StaticRig", true)
				rigHum.HipHeight = 0
				-- Koreksi akhir: turunkan tepat sampai bagian terbawah menyentuh lantai
				local lowest = 1e9
				for _, p in ipairs(rig:GetDescendants()) do
					if p:IsA("BasePart") then
						lowest = math.min(lowest, p.Position.Y - p.Size.Y / 2)
					end
				end
				if lowest < 1e8 then
					hrp.CFrame = hrp.CFrame * CFrame.new(0, (yFloor + 0.3) - lowest, 0)
				end
				-- Y acuan untuk self-heal bila ada yang mendorong model keluar lantai
				rig:SetAttribute("HomeY", hrp.Position.Y)
				-- Koreksi susulan: Humanoid kadang mengangkat model beberapa stud setelah spawn
				task.delay(1, function()
					if not rig.Parent or rig:GetAttribute("StaticRig") ~= true then return end
					local lowest2 = 1e9
					for _, p in ipairs(rig:GetDescendants()) do
						if p:IsA("BasePart") then
							lowest2 = math.min(lowest2, p.Position.Y - p.Size.Y / 2)
						end
					end
					if lowest2 < 1e8 then
						local dy = (yFloor + 0.3) - lowest2
						if math.abs(dy) > 0.5 and math.abs(dy) < 10 then
							hrp.CFrame = hrp.CFrame * CFrame.new(0, dy, 0)
							rig:SetAttribute("HomeY", hrp.Position.Y)
						end
					end
				end)
			end
			rigHum.MaxHealth = stats.maxHP
			rigHum.Health = stats.maxHP
			rigHum.WalkSpeed = zone.speed
			rigHum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			rigHum.BreakJointsOnDeath = false
			m = rig
			body = hrp
			hum = rigHum
			rigName = rig.Name
			m.PrimaryPart = body
		end
	end

	if not (m and body and hum) then
		-- Cadangan: rig R6 sederhana ber-sendi supaya tetap bisa beranimasi jalan & serang
		m = Instance.new("Model")
		local baseCF = CFrame.new(xOffset, yFloor + 3, zPos) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0)
		local bodyColor = tmpl.color
		local function rbPart(name: string, size: Vector3, cf: CFrame, canCollide: boolean): BasePart
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.CFrame = cf
			p.Color = bodyColor
			p.Material = Enum.Material.SmoothPlastic
			p.Anchored = false
			p.CanCollide = canCollide
			p.Parent = m
			return p
		end
		local hrp = rbPart("HumanoidRootPart", Vector3.new(2, 2, 1), baseCF, true)
		local torso = rbPart("Torso", Vector3.new(2, 2, 1), baseCF, true)
		local head = rbPart("Head", Vector3.new(2, 1, 1), baseCF * CFrame.new(0, 1.5, 0), false)
		local rArm = rbPart("Right Arm", Vector3.new(1, 2, 1), baseCF * CFrame.new(1.5, 0, 0), false)
		local lArm = rbPart("Left Arm", Vector3.new(1, 2, 1), baseCF * CFrame.new(-1.5, 0, 0), false)
		local rLeg = rbPart("Right Leg", Vector3.new(1, 2, 1), baseCF * CFrame.new(0.5, -2, 0), false)
		local lLeg = rbPart("Left Leg", Vector3.new(1, 2, 1), baseCF * CFrame.new(-0.5, -2, 0), false)
		local function rbJoint(name: string, p0: BasePart, p1: BasePart, c0: CFrame, c1: CFrame)
			local j = Instance.new("Motor6D")
			j.Name = name
			j.Part0 = p0
			j.Part1 = p1
			j.C0 = c0
			j.C1 = c1
			j.Parent = p0
		end
		rbJoint("RootJoint", hrp, torso, CFrame.new(), CFrame.new())
		rbJoint("Neck", torso, head, CFrame.new(0, 1, 0), CFrame.new(0, -0.5, 0))
		rbJoint("Right Shoulder", torso, rArm, CFrame.new(1, 0.5, 0), CFrame.new(-0.5, 0.5, 0))
		rbJoint("Left Shoulder", torso, lArm, CFrame.new(-1, 0.5, 0), CFrame.new(0.5, 0.5, 0))
		rbJoint("Right Hip", torso, rLeg, CFrame.new(0.5, -1, 0), CFrame.new(0, 1, 0))
		rbJoint("Left Hip", torso, lLeg, CFrame.new(-0.5, -1, 0), CFrame.new(0, 1, 0))
		-- Mata menyala di kepala
		for _, ex in ipairs({-0.45, 0.45}) do
			local eye = Instance.new("Part")
			eye.Name = "Eye"
			eye.Size = Vector3.new(0.3, 0.3, 0.2)
			eye.Color = Color3.fromRGB(255, 45, 45)
			eye.Material = Enum.Material.Neon
			eye.CanCollide = false
			eye.Massless = true
			eye.CFrame = head.CFrame * CFrame.new(ex, 0.1, -0.55)
			eye.Parent = m
			local w = Instance.new("WeldConstraint")
			w.Part0 = head
			w.Part1 = eye
			w.Parent = eye
		end
		hum = Instance.new("Humanoid")
		hum.RigType = Enum.HumanoidRigType.R6
		hum.MaxHealth = stats.maxHP
		hum.Health = stats.maxHP
		hum.WalkSpeed = tmpl.speed
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.Parent = m
		body = hrp
		rigHeight = 5
		m.PrimaryPart = hrp
	end

	-- Atribut bersama untuk UI HP, damage, drop, dan pemicu boss
	-- Nama tampilan konsisten (lihat GameConfig.MonsterNames / MonsterNameAliases)
	local displayName = GameConfig.GetMonsterDisplayName(assetId, rigName or tmpl.id)
	m.Name = displayName .. "_" .. segIdx
	m:SetAttribute("IsDungeonMonster", true)
	m:SetAttribute("IsBoss", isBoss == true)
	m:SetAttribute("SegIdx", segIdx)
	m:SetAttribute("MaxHP", stats.maxHP)
	m:SetAttribute("HP", stats.maxHP)
	m:SetAttribute("Damage", stats.damage)
	m:SetAttribute("GoldReward", stats.goldReward)
	m:SetAttribute("Depth", depthMeters)
	m:SetAttribute("DisplayName", displayName)
	m:SetAttribute("MonsterName", (isBoss and "[BOSS] " or "") .. displayName)
	local atkReach = rigName and (zone.targetHeight * 0.6 + 3.2) or (tmpl.size.Z * 0.65 + 3.2)

	-- Overhead HP & Name Billboard
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(4.5, 0, 1.4, 0)
	bb.StudsOffset = Vector3.new(0, rigHeight / 2 + 2.2, 0)
	bb.MaxDistance = 65
	bb.Parent = body

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, 0, 0.55, 0)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Text = string.format("%s (%dm)", displayName, depthMeters)
	nameLbl.TextColor3 = Color3.fromRGB(255, 195, 195)
	nameLbl.TextStrokeTransparency = 0.2
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextScaled = true
	nameLbl.Parent = bb

	local barBg = Instance.new("Frame")
	barBg.Size = UDim2.new(0.9, 0, 0.28, 0)
	barBg.Position = UDim2.new(0.05, 0, 0.62, 0)
	barBg.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	barBg.BorderSizePixel = 0
	barBg.Parent = bb

	local barFill = Instance.new("Frame")
	barFill.Name = "HPFill"
	barFill.Size = UDim2.new(1, 0, 1, 0)
	barFill.BackgroundColor3 = Color3.fromRGB(235, 65, 65)
	barFill.BorderSizePixel = 0
	barFill.Parent = barBg

	m.Parent = monFolder

	local respawnScheduled = false
	local function scheduleRespawn(delaySec: number)
		if respawnScheduled or isBoss then return end
		respawnScheduled = true
		task.delay(delaySec, function()
			if ActiveSegments[segIdx] and monFolder.Parent then
				spawnMonster(segIdx, monFolder, zPos, yFloor)
			end
		end)
	end
	m.Destroying:Connect(function()
		if isBoss then
			local seg = ActiveSegments[segIdx]
			if seg and seg:GetAttribute("BossActive") then
				seg:SetAttribute("BossActive", false)
				seg:SetAttribute("BossCooldownUntil", os.time() + 30)
			end
		else
			scheduleRespawn(18)
		end
	end)

	-- Notifikasi spawn boss (nama sesuai pemetaan)
	if isBoss then
		Remotes.NotifyClient:FireAllClients("[BOSS] " .. displayName .. " muncul!", "Warn")
	end

	-- SFX spawn: raungan monster
	local roar = Instance.new("Sound")
	roar.SoundId = "rbxassetid://130783046"
	roar.Volume = 0.8
	roar.Parent = body
	roar:Play()
	task.delay(4, function()
		if roar.Parent then roar:Destroy() end
	end)

	-- === Animasi monster: berjalan saat mengejar, ayunan saat menyerang ===
	-- Animator bisa berada di Humanoid atau AnimationController (struktur model aset beragam)
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		local animController = m:FindFirstChildOfClass("AnimationController")
		animator = animController and animController:FindFirstChildOfClass("Animator") or nil
	end
	if not animator then
		animator = Instance.new("Animator")
		local animController = m:FindFirstChildOfClass("AnimationController")
		animator.Parent = animController or hum
	end
	local walkTrack: AnimationTrack? = nil
	local idleTrack: AnimationTrack? = nil
	local attackTrack: AnimationTrack? = nil
	local hitTrack: AnimationTrack? = nil
	local deathTrack: AnimationTrack? = nil
	local rigType = getRigType(m)
	if rigType and hasMotor6D(m) then
		local ids = MONSTER_ANIM_IDS[rigType]
		walkTrack = loadAnimTrack(animator, ids.walk)
		idleTrack = loadAnimTrack(animator, ids.idle)
		attackTrack = loadAnimTrack(animator, ids.attack)
		hitTrack = loadAnimTrack(animator, ids.hit)
		deathTrack = loadAnimTrack(animator, ids.death)
	end
	-- Rig tanpa animasi limbal (model statis/welded): gerak prosedural (bob) saat berjalan
	local proceduralWalk = (walkTrack == nil)
	local baseHipHeight = hum.HipHeight
	local bobToken = 0
	local loopState: string? = nil
	local function setLoop(name: string?)
		if loopState == name then return end
		if loopState == "walk" and walkTrack then walkTrack:Stop(0.25) end
		if loopState == "idle" and idleTrack then idleTrack:Stop(0.25) end
		loopState = name
		if name == "walk" and walkTrack then
			walkTrack:Play(0.25)
		elseif name == "idle" and idleTrack then
			idleTrack:Play(0.25)
		end
		bobToken += 1
		if name == "walk" and proceduralWalk then
			local myToken = bobToken
			task.spawn(function()
				while myToken == bobToken and loopState == "walk" and m.Parent and hum.Parent and hum.Health > 0 do
					hum.HipHeight = baseHipHeight + math.abs(math.sin(os.clock() * 7)) * 0.28
					task.wait(0.06)
				end
				if hum.Parent then
					hum.HipHeight = baseHipHeight
				end
			end)
		elseif hum.Parent then
			hum.HipHeight = baseHipHeight
		end
	end
	m:SetAttribute("AnimRig", rigType or (hasMotor6D(m) and "custom" or "static"))
	m:SetAttribute("AnimMode", proceduralWalk and "procedural" or "limb")

	-- === Pas di lantai: sesuaikan HipHeight untuk rig ber-sendi (iteratif & aman) ===
	local function lowestPartY(): number?
		local lowest = 1e9
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				lowest = math.min(lowest, p.Position.Y - p.Size.Y / 2)
			end
		end
		return lowest < 1e8 and lowest or nil
	end
	if not m:GetAttribute("StaticRig") then
		task.spawn(function()
			for _ = 1, 6 do
				task.wait(0.5)
				if not m.Parent or not hum.Parent or hum.Health <= 0 then break end
				local lowest = lowestPartY()
				if not lowest then break end
				local delta = (yFloor + 0.3) - lowest
				if math.abs(delta) < 0.4 then break end
				hum.HipHeight = math.clamp(hum.HipHeight + delta, 0, 50)
			end
			if hum.Parent then
				m:SetAttribute("GroundFit", hum.HipHeight)
			end
		end)
	end

	-- === Animasi kena serangan (Hit) ===
	hum.HealthChanged:Connect(function(newHP)
		if newHP <= 0 or newHP >= hum.MaxHealth then return end
		if hitTrack then
			hitTrack:Play(0.08, 1, 1)
			task.delay(0.5, function()
				if hitTrack.IsPlaying then hitTrack:Stop(0.15) end
			end)
		end
	end)

	local function playAttackAnim(targetPos: Vector3)
		m:SetAttribute("Attacking", true)
		local shoulder = m:FindFirstChild("RightShoulder", true) or m:FindFirstChild("Right Shoulder", true)
		if attackTrack then
			-- Animasi serang dari track (lengan/tubuh ikut bergerak)
			attackTrack:Play(0.1, 1, 1)
			task.delay(0.6, function()
				if attackTrack.IsPlaying then attackTrack:Stop(0.15) end
			end)
		elseif shoulder and shoulder:IsA("Motor6D") then
			-- Rig ber-sendi (R6/R15): ayunkan lengan kanan ke depan
			local base = shoulder.C0
			TweenService:Create(shoulder, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { C0 = base * CFrame.Angles(math.rad(-80), 0, 0) }):Play()
			task.delay(0.2, function()
				if shoulder.Parent then
					TweenService:Create(shoulder, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { C0 = base }):Play()
				end
			end)
		else
			-- Rig statis tanpa sendi: hentakan maju singkat ke arah target
			pcall(function()
				local base = body.Position
				local dir = targetPos - base
				dir = Vector3.new(dir.X, 0, dir.Z)
				if dir.Magnitude < 0.1 or dir.Magnitude ~= dir.Magnitude then return end
				local push = CFrame.new(dir.Unit * 1.2)
				rigidTransform(m, push)
				task.delay(0.22, function()
					if m.Parent then
						rigidTransform(m, push:Inverse())
					end
				end)
			end)
		end
		task.delay(0.35, function()
			if m.Parent then
				m:SetAttribute("Attacking", false)
			end
		end)
	end

	-- Rig statis (tanpa Motor6D) digerakkan manual karena akarnya dikunci (anchored).
	local function glideTo(targetPos: Vector3, speed: number)
		if m:GetAttribute("StaticRig") ~= true then
			hum:MoveTo(targetPos)
			return
		end
		-- Tolak target tidak valid (NaN/inf) agar CFrame model tidak rusak
		if targetPos.X ~= targetPos.X or targetPos.Z ~= targetPos.Z
			or math.abs(targetPos.X) > 50000 or math.abs(targetPos.Z) > 50000 then
			return
		end
		local cur = body.Position
		local flat = Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z)
		if flat.Magnitude < 1.2 then return end
		local step = math.min(speed * 0.12, flat.Magnitude)
		local newPos = cur + flat.Unit * step
		-- Akar dikunci (anchored) dan semua part ter-weld ke akar: cukup set CFrame akar.
		body.CFrame = CFrame.lookAt(newPos, Vector3.new(targetPos.X, newPos.Y, targetPos.Z))
	end

	-- Kembalikan model statis ke ketinggian lantai bila ada dorongan aneh (mis. CFrame tak valid)
	local function healStaticHeight()
		if m:GetAttribute("StaticRig") ~= true then return end
		local homeY = m:GetAttribute("HomeY")
		local bp = body.Position
		if not homeY then return end
		if bp.Y ~= bp.Y or math.abs(bp.Y - homeY) > 4 then
			local x = (bp.X == bp.X) and bp.X or 0
			local z = (bp.Z == bp.Z) and bp.Z or 0
			body.CFrame = CFrame.new(x, homeY, z) * (body.CFrame - body.CFrame.Position)
		end
	end

	local homePos = spawnPos
	local lastAttack = 0
	local fitCounter = 0

	-- Monster AI loop
	task.spawn(function()
		while m.Parent and hum.Parent and hum.Health > 0 and ActiveSegments[segIdx] do
			-- Cek berkala tinggi kaki (rig ber-sendi) agar tidak tenggelam/melayang
			if not m:GetAttribute("StaticRig") then
				fitCounter += 1
				if fitCounter % 10 == 0 then
					local lowest = lowestPartY()
					if lowest then
						local delta = (yFloor + 0.3) - lowest
						if math.abs(delta) > 0.6 then
							hum.HipHeight = math.clamp(hum.HipHeight + delta, 0, 50)
						end
					end
				end
			end
			-- Keep UI synced
			local hp = m:GetAttribute("HP") or hum.Health
			local maxHP = m:GetAttribute("MaxHP") or hum.MaxHealth
			barFill.Size = UDim2.new(math.clamp(hp / maxHP, 0, 1), 0, 1, 0)

			-- Find nearest alive player within 42 studs
			local bestRoot = nil
			local bestHum = nil
			local bestDist = 42
			for _, p in ipairs(Players:GetPlayers()) do
				local c = p.Character
				local r = c and c:FindFirstChild("HumanoidRootPart")
				local ph = c and c:FindFirstChildOfClass("Humanoid")
				if r and ph and ph.Health > 0 then
					local dist = (r.Position - body.Position).Magnitude
					if dist < bestDist then
						bestDist = dist
						bestRoot = r
						bestHum = ph
					end
				end
			end

			-- Monster dikurung di dalam goa: tidak mengejar melewati pintu/mulut goa
			local targetInCave = bestRoot ~= nil and bestRoot.Position.Z < GameConfig.CAVE_START_Z
			local atCaveMouth = body.Position.Z > CAVE_MOUTH_Z
			if bestRoot and bestHum and targetInCave and not atCaveMouth then
				setLoop("walk")
				local chasePos = bestRoot.Position
				if chasePos.Z > CAVE_MOUTH_Z then
					chasePos = Vector3.new(chasePos.X, chasePos.Y, CAVE_MOUTH_Z)
				end
				glideTo(chasePos, zone.speed)
				if bestDist <= atkReach then
					local now = os.clock()
					if (now - lastAttack) >= 1.15 and bestHum.Parent then
						lastAttack = now
						playAttackAnim(bestRoot.Position)
						bestHum:TakeDamage(stats.damage)

						-- SFX serangan monster
						local growl = Instance.new("Sound")
						growl.SoundId = "rbxassetid://9120031442"
						growl.Volume = 0.7
						growl.Parent = body
						growl:Play()
						task.delay(3, function()
							if growl.Parent then growl:Destroy() end
						end)
					end
				end
			else
				-- Target di luar goa / monster menyentuh pintu: berhenti mengejar & kembali ke area
				setLoop("idle")
				if (body.Position - homePos).Magnitude > 2 then
					glideTo(homePos, zone.speed)
				end
			end
			healStaticHeight()
			task.wait(0.28)
		end
	end)

	-- Respawn handler when killed
	hum.Died:Connect(function()
		if walkTrack then walkTrack:Stop(0.2) end
		if idleTrack then idleTrack:Stop(0.2) end
		if deathTrack then
			deathTrack:Play(0.05, 1, 1)
		elseif m:GetAttribute("StaticRig") == true then
			-- Roboh prosedural untuk rig statis (tidak ada tulang): miringkan di titik kaki
			local lowest = lowestPartY()
			if lowest then
				local pivot = CFrame.new(body.Position.X, lowest, body.Position.Z)
				body.CFrame = pivot * CFrame.Angles(math.rad(-78), 0, 0) * pivot:Inverse() * body.CFrame
			end
		end
		local wasBoss = m:GetAttribute("IsBoss") == true
		if wasBoss then
			-- Arena bebas lagi, tapi boss berikutnya baru bisa dipanggil setelah cooldown
			local seg = ActiveSegments[segIdx]
			if seg then
				seg:SetAttribute("BossActive", false)
				seg:SetAttribute("BossCooldownUntil", os.time() + GameConfig.BOSS_RESPAWN_COOLDOWN)
			end
		end
		task.delay(deathTrack and 2.2 or 1.6, function()
			if m and m.Parent then
				m:Destroy()
			end
		end)
		scheduleRespawn(18)
	end)
end

local function buildSegment(segIdx: number)
	if ActiveSegments[segIdx] then return end

	local depthStart = segIdx * GameConfig.METERS_PER_SEGMENT
	local biome = GameConfig.GetBiomeForDepth(depthStart)

	local segModel = Instance.new("Model")
	segModel.Name = "CaveSegment_" .. segIdx

	local zStart = GameConfig.CAVE_START_Z - segIdx * L
	local zEnd = zStart - L
	local yStart = GameConfig.CAVE_START_Y - segIdx * D
	local yEnd = yStart - D
	local zMid = (zStart + zEnd) / 2
	local yMid = (yStart + yEnd) / 2

	-- Sloped Floor (-angle tilts -Z downward)
	local slopeCF = CFrame.new(0, yMid, zMid) * CFrame.Angles(-SLOPE_ANGLE, 0, 0)

	-- Ruang boss (zona 3): goa melebar jadi arena terbuka
	local isArena = GameConfig.IsBossArenaSegment(segIdx)
	local segW = isArena and (W * GameConfig.BOSS_ARENA_WIDTH_MULT) or W

	makePart({
		Name = "Floor",
		Size = Vector3.new(segW, 2, DIAG + 1.5),
		CFrame = slopeCF * CFrame.new(0, -1, 0),
		Color = biome.floorColor,
		Material = biome.material,
		Parent = segModel,
	})

	-- Ceiling
	makePart({
		Name = "Ceiling",
		Size = Vector3.new(segW + 4, 3, DIAG + 2),
		CFrame = slopeCF * CFrame.new(0, H + 1, 0),
		Color = biome.wallColor,
		Material = biome.material,
		Parent = segModel,
	})

	-- Left & Right Walls
	for _, side in ipairs({-1, 1}) do
		makePart({
			Name = (side == -1) and "WallLeft" or "WallRight",
			Size = Vector3.new(4, H + 4, DIAG + 2),
			CFrame = slopeCF * CFrame.new(side * (segW / 2 + 1.5), H / 2, 0),
			Color = biome.wallColor,
			Material = biome.material,
			Parent = segModel,
		})
	end

	-- Atmospheric glowing crystal/torch accents every segment
	for _, side in ipairs({-1, 1}) do
		local crys = makePart({
			Name = "BiomeCrystal",
			Size = Vector3.new(1.2, 2.8, 1.2),
			CFrame = slopeCF * CFrame.new(side * (segW / 2 - 1), 6, 0),
			Color = biome.accentColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = segModel,
		})
		if side == -1 then
			local pl = Instance.new("PointLight")
			pl.Color = biome.accentColor
			-- Deeper segments get dimmer ambient cave lights so Player Lantern upgrade truly shines!
			pl.Range = math.max(16, 30 - math.floor(segIdx * 1.2))
			pl.Brightness = math.max(0.5, 1.4 - segIdx * 0.06)
			pl.Parent = crys
		end
	end

	-- Depth Marker Sign on right wall
	local signPart = makePart({
		Name = "DepthSign",
		Size = Vector3.new(0.5, 3.2, 8),
		CFrame = slopeCF * CFrame.new(segW / 2 - 0.8, 6.5, 8),
		Color = Color3.fromRGB(25, 25, 32),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = segModel,
	})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Left
	sg.CanvasSize = Vector2.new(360, 140)
	sg.Parent = signPart
	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(1, 0, 1, 0)
	sLbl.BackgroundTransparency = 1
	sLbl.Text = string.format("%dm\n%s", depthStart, biome.name)
	sLbl.TextColor3 = biome.accentColor
	sLbl.Font = Enum.Font.GothamBold
	sLbl.TextScaled = true
	sLbl.Parent = sg

	-- Return Rope / Portal every 2 segments (every 50m, starting at 50m)
	if segIdx > 0 and segIdx % 2 == 0 then
		local pad = makePart({
			Name = "ReturnPortal",
			Size = Vector3.new(5, 0.6, 5),
			Position = Vector3.new(-W / 2 + 4.5, yStart + 0.3, zStart - 6),
			Color = Color3.fromRGB(80, 255, 170),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = segModel,
		})
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Pulang ke Plot (" .. depthStart .. "m)"
		prompt.ObjectText = "Portal Kembali"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = pad
		prompt.Triggered:Connect(function(player)
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root then
				root.CFrame = PlotManager.GetPlotReturnCFrame(player)
				Remotes.NotifyClient:FireClient(player, "Berhasil keluar dari goa di kedalaman " .. depthStart .. "m!", "Success")
			end
		end)
	end

	-- Subfolders for dynamic loot & monsters
	local lootSub = Instance.new("Folder")
	lootSub.Name = "Loot"
	lootSub.Parent = segModel

	local monSub = Instance.new("Folder")
	monSub.Name = "Monsters"
	monSub.Parent = segModel

	segModel.Parent = SegmentsFolder
	ActiveSegments[segIdx] = segModel

	-- Populate Loot Nodes (3-4 per segment)
	local lootCount = math.random(3, 4)
	for i = 1, lootCount do
		local t = (i - 0.5) / lootCount
		local lz = zStart - t * L
		local ly = yStart - t * D
		spawnLootNode(segIdx, lootSub, lz, ly)
	end

	if isArena then
		-- ARENA BOSS (Zona 3): tidak ada monster biasa; pemicu memanggil boss saat player masuk
		segModel:SetAttribute("BossActive", false)
		local trigger = makePart({
			Name = "BossTrigger",
			Size = Vector3.new(math.max(10, segW - 8), H, L - 10),
			CFrame = slopeCF * CFrame.new(0, H / 2, 0),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = true,
			Parent = segModel,
		})
		trigger.Touched:Connect(function(hit)
			if segModel:GetAttribute("BossActive") then
				return
			end
			local player = Players:GetPlayerFromCharacter(hit.Parent)
			if not player then
				return
			end
			-- Cooldown setelah boss kalah (beri waktu istirahat/loot)
			local now = os.time()
			local untilT = segModel:GetAttribute("BossCooldownUntil") or 0
			if now < untilT then
				-- Notifikasi maksimal sekali tiap 5 detik
				if now - (segModel:GetAttribute("BossCooldownNotif") or 0) >= 5 then
					segModel:SetAttribute("BossCooldownNotif", now)
					Remotes.NotifyClient:FireClient(player, string.format("Arena boss tenang: boss berikutnya dalam %d detik.", untilT - now), "Info")
				end
				return
			end
			-- Cegah instance boss ganda (mis. Touched berulang sebelum atribut tersinkron)
			for _, ch in ipairs(monSub:GetChildren()) do
				if ch:GetAttribute("IsBoss") then
					segModel:SetAttribute("BossActive", true)
					return
				end
			end
			segModel:SetAttribute("BossActive", true)
			local bossZone = GameConfig.MonsterZones[3]
			local bossAssetId = bossZone.modelIds[math.random(1, #bossZone.modelIds)]
			local ok, err = pcall(spawnMonster, segIdx, monSub, zMid, yMid, bossAssetId, true)
			if not ok then
				warn("[Boss] spawn gagal: " .. tostring(err))
				segModel:SetAttribute("BossActive", false)
				segModel:SetAttribute("BossCooldownUntil", os.time() + 15)
			end
		end)
	else
		-- Populate Monsters (1 on seg 0, 2-3 on deeper segments)
		local monCount = (segIdx == 0) and 1 or math.random(2, 3)
		for i = 1, monCount do
			local t = i / (monCount + 1)
			local mz = zStart - t * L
			local my = yStart - t * D
			spawnMonster(segIdx, monSub, mz, my)
		end
	end
end

-- Pre-build initial 6 segments (0m - 150m)
for i = 0, 5 do
	buildSegment(i)
end

-- Endless streaming & player depth tracker loop
task.spawn(function()
	while true do
		local maxSegNeeded = 5
		for _, player in ipairs(Players:GetPlayers()) do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root then
				local depth = GameConfig.GetDepthFromZ(root.Position.Z)
				local prevDepth = player:GetAttribute("CurrentDepth") or 0
				player:SetAttribute("CurrentDepth", depth)

				local segIdx = math.floor(depth / GameConfig.METERS_PER_SEGMENT)
				if segIdx + 4 > maxSegNeeded then
					maxSegNeeded = segIdx + 4
				end

				local profile = DataManager.Get(player)
				if profile then
					if depth > profile.bestDepth then
						profile.bestDepth = depth
						DataManager.UpdateLeaderstats(player)
					end
					if depth > 0 then
						DataManager.AddDailyProgress(player, "maxDepthToday", depth, true)
					end
				end
			end
		end

		-- Build new segments ahead smoothly
		for s = 0, maxSegNeeded do
			if not ActiveSegments[s] then
				buildSegment(s)
				task.wait()
			end
		end

		task.wait(0.35)
	end
end)
