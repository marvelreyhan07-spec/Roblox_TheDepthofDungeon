local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local DataManager = require(script.Parent:WaitForChild("DataManager"))

local GearHelper = {}

-- Gaya visual pedang per tier (mengikuti level Weapon). Sengaja hemat part (<= ~14 part/pedang)
-- supaya tetap ringan di device menengah.
local STYLES = {
	[1] = { -- Pedang Kayu
		bladeLen = 3.0, bladeW = 0.62, bladeThick = 0.26,
		blade = Color3.fromRGB(165, 115, 70), bladeMat = Enum.Material.Wood,
		fuller = Color3.fromRGB(118, 80, 48),
		guard = Color3.fromRGB(80, 56, 36), guardMat = Enum.Material.Wood, guardW = 1.3,
		pommel = Color3.fromRGB(70, 48, 30), pommelMat = Enum.Material.Wood,
		edge = Color3.fromRGB(255, 225, 170),
		trailA = Color3.fromRGB(235, 205, 155), trailB = Color3.fromRGB(150, 110, 70),
		trailLife = 0.14, trailLight = 0.1,
	},
	[2] = { -- Belati Besi
		bladeLen = 3.3, bladeW = 0.6, bladeThick = 0.24,
		blade = Color3.fromRGB(198, 206, 220), bladeMat = Enum.Material.Metal,
		fuller = Color3.fromRGB(120, 130, 150),
		guard = Color3.fromRGB(58, 62, 72), guardMat = Enum.Material.Metal, guardW = 1.5,
		pommel = Color3.fromRGB(90, 96, 108), pommelMat = Enum.Material.Metal,
		edge = Color3.fromRGB(230, 240, 255),
		trailA = Color3.fromRGB(235, 240, 250), trailB = Color3.fromRGB(140, 150, 175),
		trailLife = 0.17, trailLight = 0.2,
	},
	[3] = { -- Pedang Kristal
		bladeLen = 3.8, bladeW = 0.7, bladeThick = 0.26,
		blade = Color3.fromRGB(70, 225, 255), bladeMat = Enum.Material.Neon,
		fuller = Color3.fromRGB(190, 250, 255),
		guard = Color3.fromRGB(40, 70, 100), guardMat = Enum.Material.Metal, guardW = 1.6,
		pommel = Color3.fromRGB(70, 225, 255), pommelMat = Enum.Material.Neon,
		edge = Color3.fromRGB(200, 255, 255),
		trailA = Color3.fromRGB(150, 245, 255), trailB = Color3.fromRGB(40, 140, 230),
		trailLife = 0.2, trailLight = 0.5,
	},
	[4] = { -- Kapak Magma
		bladeLen = 3.6, bladeW = 1.05, bladeThick = 0.3,
		blade = Color3.fromRGB(72, 50, 46), bladeMat = Enum.Material.Basalt,
		fuller = Color3.fromRGB(255, 110, 40),
		guard = Color3.fromRGB(40, 30, 30), guardMat = Enum.Material.Metal, guardW = 1.7,
		pommel = Color3.fromRGB(255, 105, 45), pommelMat = Enum.Material.Neon,
		edge = Color3.fromRGB(255, 150, 60),
		trailA = Color3.fromRGB(255, 190, 80), trailB = Color3.fromRGB(230, 50, 20),
		trailLife = 0.24, trailLight = 0.7,
	},
	[5] = { -- Pedang Abyssal
		bladeLen = 4.2, bladeW = 0.8, bladeThick = 0.28,
		blade = Color3.fromRGB(44, 28, 78), bladeMat = Enum.Material.Metal,
		fuller = Color3.fromRGB(185, 85, 255),
		guard = Color3.fromRGB(26, 18, 44), guardMat = Enum.Material.Metal, guardW = 1.9,
		pommel = Color3.fromRGB(185, 85, 255), pommelMat = Enum.Material.Neon,
		edge = Color3.fromRGB(205, 120, 255),
		trailA = Color3.fromRGB(225, 150, 255), trailB = Color3.fromRGB(120, 40, 220),
		trailLife = 0.28, trailLight = 0.85,
	},
	[6] = { -- Pedang Tak Terbatas
		bladeLen = 4.8, bladeW = 0.86, bladeThick = 0.28,
		blade = Color3.fromRGB(255, 238, 160), bladeMat = Enum.Material.Neon,
		fuller = Color3.fromRGB(255, 255, 255),
		guard = Color3.fromRGB(190, 150, 50), guardMat = Enum.Material.Metal, guardW = 2.1,
		pommel = Color3.fromRGB(255, 255, 255), pommelMat = Enum.Material.Neon,
		edge = Color3.fromRGB(255, 255, 220),
		trailA = Color3.fromRGB(255, 255, 235), trailB = Color3.fromRGB(255, 190, 60),
		trailLife = 0.32, trailLight = 0.95,
	},
}

local function createWeaponTool(weaponLevel: number, sharpLevel: number, weaponTier: number?): Tool
	local tier = math.clamp(weaponTier or GameConfig.GetWeaponTier(weaponLevel), 1, 6)
	local st = STYLES[tier]

	-- Makin sering diasah, bilah makin panjang & lebar (tetap dibatasi agar ringan)
	local sharp = math.max(1, sharpLevel or 1)

	local tool = Instance.new("Tool")
	tool.Name = GameConfig.GetWeaponMaterialName(tier) .. " [Lv." .. weaponLevel .. " | Asah " .. sharpLevel .. "]"
	tool:SetAttribute("IsDungeonWeapon", true)
	tool:SetAttribute("WeaponLevel", weaponLevel)
	tool:SetAttribute("WeaponTier", tier)
	tool:SetAttribute("Sharpness", sharpLevel)
	tool.CanBeDropped = false
	tool.GripPos = Vector3.new(0, -1.2, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 1.4, 0.4)
	handle.Color = Color3.fromRGB(95, 65, 40)
	handle.Material = Enum.Material.Wood
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Parent = tool

	local function add(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.Color = color
		p.Material = material
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CFrame = handle.CFrame * offset
		p.Parent = tool
		local w = Instance.new("WeldConstraint")
		w.Part0 = handle
		w.Part1 = p
		w.Parent = p
		return p
	end

	local len = st.bladeLen * math.min(1.15, 1 + (sharp - 1) * 0.012)
	local bw = st.bladeW * math.min(1.12, 1 + (sharp - 1) * 0.01)
	local th = st.bladeThick
	local guardY = 0.75
	local bladeBase = guardY + 0.16
	local bladeCenter = bladeBase + len / 2
	local bladeTop = bladeBase + len

	-- Gagang: guard + pommel
	add("Guard", Vector3.new(0.3, 0.28, st.guardW), CFrame.new(0, guardY, 0), st.guard, st.guardMat)
	add("Pommel", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, -0.8, 0), st.pommel, st.pommelMat, Enum.PartType.Ball)

	-- Bilah + ujung runcing (berlian yang diputar 45 derajat)
	local blade = add("Blade", Vector3.new(th, len, bw), CFrame.new(0, bladeCenter, 0), st.blade, st.bladeMat)
	local tipSide = bw * 0.707
	add("Tip", Vector3.new(th + 0.02, tipSide, tipSide), CFrame.new(0, bladeTop, 0) * CFrame.Angles(math.rad(45), 0, 0), st.blade, st.bladeMat)
	add("Fuller", Vector3.new(th + 0.04, len * 0.72, bw * 0.2), CFrame.new(0, bladeCenter - len * 0.05, 0), st.fuller, Enum.Material.Metal)

	-- Kilau sisi bilah: makin sering diasah makin terang
	local edgeAlpha = math.clamp(0.94 - (sharpLevel - 1) * 0.08, 0.1, 0.94)
	for _, side in ipairs({ -1, 1 }) do
		local e = add("Edge", Vector3.new(th + 0.03, len, 0.05), CFrame.new(0, bladeCenter, side * (bw / 2 - 0.01)), st.edge, Enum.Material.Neon)
		e.Transparency = edgeAlpha
	end

	-- Ornamen khas tier
	if tier == 2 then
		for _, side in ipairs({ -1, 1 }) do
			add("GuardCap", Vector3.new(0.34, 0.4, 0.2), CFrame.new(0, guardY, side * st.guardW / 2), st.pommel, Enum.Material.Metal)
		end
	elseif tier == 3 then
		for _, side in ipairs({ -1, 1 }) do
			add("CrystalWing", Vector3.new(0.2, 0.8, 0.3), CFrame.new(0, guardY + 0.3, side * 0.78) * CFrame.Angles(math.rad(side * -28), 0, 0), st.blade, Enum.Material.Neon)
		end
	elseif tier == 4 then
		-- duri kapak di sisi belakang bilah + retakan magma
		add("AxeSpike", Vector3.new(th, 0.8, 0.8), CFrame.new(0, bladeBase + len * 0.55, -bw / 2) * CFrame.Angles(math.rad(45), 0, 0), st.blade, st.bladeMat)
		for i, ang in ipairs({ 24, -24 }) do
			add("MagmaCrack" .. i, Vector3.new(th + 0.04, 0.9, 0.09), CFrame.new(0, bladeBase + len * (0.3 + i * 0.22), 0.05) * CFrame.Angles(math.rad(ang), 0, 0), st.fuller, Enum.Material.Neon)
		end
	elseif tier == 5 then
		for _, side in ipairs({ -1, 1 }) do
			add("Horn", Vector3.new(0.22, 0.9, 0.26), CFrame.new(0, guardY + 0.35, side * 0.9) * CFrame.Angles(math.rad(side * -35), 0, 0), st.pommel, Enum.Material.Neon)
			add("Spike", Vector3.new(th, 0.55, 0.55), CFrame.new(0, bladeBase + len * 0.62, side * bw / 2) * CFrame.Angles(math.rad(45), 0, 0), st.blade, st.bladeMat)
		end
	elseif tier == 6 then
		local halo = add("Halo", Vector3.new(0.08, 2.2, 2.2), CFrame.new(0, guardY + 0.1, 0), Color3.fromRGB(255, 220, 120), Enum.Material.Neon, Enum.PartType.Cylinder)
		halo.Transparency = 0.55
		for _, side in ipairs({ -1, 1 }) do
			add("Spark", Vector3.new(0.2, 0.34, 0.34), CFrame.new(0, bladeBase + len * 0.45, side * (bw / 2 + 0.55)) * CFrame.Angles(math.rad(45), 0, 0), st.fuller, Enum.Material.Neon)
		end
	end

	-- Tanda ketajaman: gerigi halus di sisi bilah + aura tipis saat asahan tinggi
	if sharp >= 4 then
		local teeth = math.min(3, 1 + math.floor(sharp / 8))
		for i = 1, teeth do
			local ty = bladeBase + len * (0.24 + (i - 1) * 0.2)
			for _, side in ipairs({ -1, 1 }) do
				add("Tooth", Vector3.new(th + 0.01, 0.1, 0.12), CFrame.new(0, ty, side * (bw / 2 + 0.01)) * CFrame.Angles(math.rad(side * 38), 0, 0), st.edge, Enum.Material.SmoothPlastic)
			end
		end
	end
	if sharp >= 8 then
		local aura = add("Aura", Vector3.new(th + 0.12, len * 0.98, bw + 0.12), CFrame.new(0, bladeCenter, 0), st.edge, Enum.Material.ForceField)
		aura.Transparency = 0.86
	end

	if tier >= 5 then
		local light = Instance.new("PointLight")
		light.Color = st.edge
		light.Range = 8
		light.Brightness = 1
		light.Shadows = false
		light.Parent = blade
	end

	-- Jejak tebasan (Trail): dinyalakan hanya saat menebas
	local a0 = Instance.new("Attachment")
	a0.Name = "TrailBase"
	a0.Position = Vector3.new(0, -len * 0.4, 0)
	a0.Parent = blade
	local a1 = Instance.new("Attachment")
	a1.Name = "TrailTip"
	a1.Position = Vector3.new(0, len / 2 + bw * 0.4, 0)
	a1.Parent = blade

	local function makeTrail(name: string, c1: Color3, c2: Color3, life: number, light: number)
		local t = Instance.new("Trail")
		t.Name = name
		t.Attachment0 = a0
		t.Attachment1 = a1
		t.Lifetime = life
		t.MinLength = 0.05
		t.FaceCamera = true
		t.LightEmission = math.clamp(light + (sharpLevel - 1) * 0.03, 0, 1)
		t.Color = ColorSequence.new(c1, c2)
		t.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		t.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0.25),
		})
		t.Enabled = false
		t.Parent = blade
		return t
	end

	makeTrail("SlashTrail", st.trailA, st.trailB, st.trailLife + math.min(0.06, (sharpLevel - 1) * 0.004), st.trailLight)
	if tier >= 5 then
		makeTrail("SlashTrailCore", Color3.new(1, 1, 1), st.trailA, st.trailLife * 0.6, 1)
	end

	-- Percikan (dipakai client saat tebasan, tier 4+)
	if tier >= 4 then
		local sp = Instance.new("ParticleEmitter")
		sp.Name = "SlashSparks"
		sp.Rate = 0
		sp.Lifetime = NumberRange.new(0.25, 0.45)
		sp.Speed = NumberRange.new(6, 12)
		sp.SpreadAngle = Vector2.new(180, 180)
		sp.Acceleration = Vector3.new(0, -14, 0)
		sp.LightEmission = 1
		sp.Color = ColorSequence.new(st.trailA, st.trailB)
		sp.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28),
			NumberSequenceKeypoint.new(1, 0),
		})
		sp.Enabled = false
		sp.Parent = blade
	end

	return tool
end

function GearHelper.ApplyCharacterGear(player: Player)
	local profile = DataManager.Get(player)
	if not profile then return end
	local char = player.Character
	if not char then return end

	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then return end

	-- Armor HP & Lantern WalkSpeed
	local newMaxHP = GameConfig.GetMaxHP(profile.upgrades.Armor)
	local ratio = (humanoid.MaxHealth > 0) and (humanoid.Health / humanoid.MaxHealth) or 1
	humanoid.MaxHealth = newMaxHP
	humanoid.Health = math.clamp(math.floor(newMaxHP * ratio), 1, newMaxHP)
	if not char:GetAttribute("Sharpening") then
		humanoid.WalkSpeed = GameConfig.GetWalkSpeed(profile.upgrades.Lantern)
	end

	-- Lantern PointLight on character root
	local lanternLight = root:FindFirstChild("DungeonLanternLight")
	if not lanternLight then
		lanternLight = Instance.new("PointLight")
		lanternLight.Name = "DungeonLanternLight"
		lanternLight.Color = Color3.fromRGB(255, 225, 165)
		lanternLight.Shadows = false
		lanternLight.Parent = root
	end
	lanternLight.Range = GameConfig.GetLanternRange(profile.upgrades.Lantern)
	lanternLight.Brightness = 1.6 + math.min(2.0, (profile.upgrades.Lantern - 1) * 0.1)

	-- Replace dungeon weapon tool in Backpack/Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local wasEquipped = false
	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") and child:GetAttribute("IsDungeonWeapon") then
			wasEquipped = true
			child:Destroy()
		end
	end
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if child:IsA("Tool") and child:GetAttribute("IsDungeonWeapon") then
				child:Destroy()
			end
		end
	end

	local newTool = createWeaponTool(profile.upgrades.Weapon, profile.upgrades.Sharpness or 1, profile.weaponTier or 1)
	if backpack then
		newTool.Parent = backpack
	end
	if wasEquipped then
		humanoid:EquipTool(newTool)
	end
end

-- Helper untuk pratinjau bentuk pedang pada level asahan tertentu (dipakai untuk uji tampilan).
function GearHelper.CreatePreviewTool(weaponLevel: number, sharpLevel: number, weaponTier: number?): Tool
	return createWeaponTool(weaponLevel, sharpLevel, weaponTier)
end

local VISUAL_CAP = 30
function GearHelper.OnSharpnessChanged(player: Player)
	local profile = DataManager.Get(player)
	if not profile then return end
	local sharp = profile.upgrades.Sharpness or 1
	if sharp <= VISUAL_CAP then return GearHelper.ApplyCharacterGear(player) end
	for _, container in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		if container then
			for _, t in ipairs(container:GetChildren()) do
				if t:IsA("Tool") and t:GetAttribute("IsDungeonWeapon") then
					t:SetAttribute("Sharpness", sharp)
					t.Name = GameConfig.GetWeaponMaterialName(profile.weaponTier or 1) .. " [Lv." .. profile.upgrades.Weapon .. " | Asah " .. sharp .. "]"
				end
			end
		end
	end
end

return GearHelper
