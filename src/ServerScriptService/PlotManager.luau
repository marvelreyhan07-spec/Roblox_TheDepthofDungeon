local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DataManager = require(script.Parent:WaitForChild("DataManager"))
local GearHelper = require(script.Parent:WaitForChild("GearHelper"))
local Loot3DAssets = require(script.Parent:WaitForChild("Loot3DAssets"))

local PlotManager = {}
local PlotOwners = {} -- [Model] = Player
local PlayerPlots = {} -- [Player] = Model

local PlotsFolder = Workspace:WaitForChild("PlotsFolder")

local function updateSign(plot: Model, player: Player?)
	local sign = plot:FindFirstChild("PlotSign")
	if not sign then return end
	local sg = sign:FindFirstChild("SignGui")
	local lbl = sg and sg:FindFirstChild("OwnerLabel")
	if not lbl then return end

	if not player then
		lbl.Text = "PLOT KOSONG\nMasuk server untuk klaim"
		lbl.TextColor3 = Color3.fromRGB(200, 205, 220)
		return
	end

	local profile = DataManager.Get(player)
	if not profile then
		lbl.Text = "PLOT " .. player.DisplayName
		return
	end

	local maxCap = GameConfig.GetPlotCapacity(profile.upgrades.PlotStorage)
	local count = #profile.plotStorage
	local totalVal = 0
	for _, it in ipairs(profile.plotStorage) do
		totalVal += (it.value or 0)
	end

	local statusLine = (count >= maxCap) and "GUDANG PENUH! JUAL KE PEDAGANG" or ("Harta: " .. count .. " / " .. maxCap)
	lbl.Text = string.format("PLOT %s\n%s\nNilai: %s Gold", player.DisplayName, statusLine, GameConfig.FormatNumber(totalVal))
	lbl.TextColor3 = (count >= maxCap) and Color3.fromRGB(255, 110, 110) or Color3.fromRGB(130, 255, 170)
end

function PlotManager.RefreshVisuals(player: Player)
	local plot = PlayerPlots[player]
	if not plot then return end
	local profile = DataManager.Get(player)
	if not profile then return end

	updateSign(plot, player)

	local visuals = plot:FindFirstChild("StoredVisuals")
	local pad = plot:FindFirstChild("StoragePad")
	if not visuals or not pad then return end

	visuals:ClearAllChildren()

	local items = profile.plotStorage
	local maxDisplay = math.min(#items, 108) -- up to 3 layers of 6x6
	local padPos = pad.Position
	local baseY = padPos.Y + pad.Size.Y / 2

	for i = 1, maxDisplay do
		local item = items[i]
		local idx0 = i - 1
		local layer = math.floor(idx0 / 36)
		local rem = idx0 % 36
		local col = rem % 6
		local row = math.floor(rem / 6)

		local x = padPos.X - 6.5 + col * 2.6
		local z = padPos.Z - 6.5 + row * 2.6
		local y = baseY + 0.9 + layer * 1.9

		local p = Instance.new("Part")
		p.Name = "LootCrate_" .. i
		p.Anchored = true
		p.CanCollide = true
		p.Size = Vector3.new(1.8, 1.6, 1.8)
		p.Position = Vector3.new(x, y, z)
		p.Material = (item.tierId == "Common" or item.tierId == "Uncommon") and Enum.Material.Metal or Enum.Material.Neon
		if type(item.color) == "table" then
			p.Color = Color3.new(item.color[1], item.color[2], item.color[3])
		else
			p.Color = Color3.fromRGB(255, 205, 60)
		end
		p.Parent = visuals
	end
end

function PlotManager.AssignPlot(player: Player)
	if PlayerPlots[player] then return PlayerPlots[player] end

	local plots = PlotsFolder:GetChildren()
	table.sort(plots, function(a, b) return a.Name < b.Name end)

	for _, plot in ipairs(plots) do
		if not PlotOwners[plot] then
			PlotOwners[plot] = player
			PlayerPlots[player] = plot
			player:SetAttribute("PlotName", plot.Name)
			PlotManager.EnsureSharpeningStation(plot)
			PlotManager.RefreshVisuals(player)
			PlotManager.RefreshShowcase(player)
			return plot
		end
	end
	return nil
end

function PlotManager.ReleasePlot(player: Player)
	local plot = PlayerPlots[player]
	if not plot then return end
	PlotOwners[plot] = nil
	PlayerPlots[player] = nil
	local visuals = plot:FindFirstChild("StoredVisuals")
	if visuals then
		visuals:ClearAllChildren()
	end
	updateSign(plot, nil)
end

function PlotManager.GetPlayerPlot(player: Player): Model?
	return PlayerPlots[player]
end

function PlotManager.GetPlotOwner(plot: Model): Player?
	return PlotOwners[plot]
end

function PlotManager.GetPlotReturnCFrame(player: Player): CFrame
	local plot = PlayerPlots[player]
	if plot then
		local floor = plot:FindFirstChild("PlotFloor")
		if floor then
			return CFrame.new(floor.Position + Vector3.new(0, 4, 0))
		end
	end
	return CFrame.new(0, 5, 24)
end

-- ============================================================
-- BATU ASAH + PAJANGAN HARTA
-- Dibuat otomatis di setiap plot. Semua part Anchored & ringan
-- supaya tetap lancar di device menengah.
-- ============================================================
local StationUI = {}   -- [plot] = { title, sub, wheel, sparks }
local ShowcaseUI = {}  -- [plot] = { title, sub }
local BoundStations = {} -- [model/prompt] = true (hanya untuk sesi server ini)
local Grinding = {} -- [Player] = { token, plot, started, conn }

local WOOD = Color3.fromRGB(104, 74, 46)
local DARK_WOOD = Color3.fromRGB(58, 42, 28)
local STONE = Color3.fromRGB(128, 128, 134)

local function stationPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end

local function plotFrontCF(plot: Model, zOffset: number)
	local floor = plot:FindFirstChild("PlotFloor")
	if not floor then return nil end
	local side = (floor.Position.X < 0) and 1 or -1
	local pos = Vector3.new(floor.Position.X + side * 9, floor.Position.Y + floor.Size.Y / 2, floor.Position.Z + zOffset)
	return CFrame.lookAt(pos, Vector3.new(0, pos.Y, pos.Z))
end

local function plotBackCF(plot: Model)
	local floor = plot:FindFirstChild("PlotFloor")
	if not floor then return nil end
	local side = (floor.Position.X < 0) and 1 or -1
	local pos = Vector3.new(floor.Position.X - side * 11.5, floor.Position.Y + floor.Size.Y / 2, floor.Position.Z)
	return CFrame.lookAt(pos, Vector3.new(0, pos.Y, pos.Z))
end

function PlotManager.UpdateStationLabel(plot: Model)
	local ui = StationUI[plot]
	if not ui or not ui.sub then return end
	local owner = PlotOwners[plot]
	local profile = owner and DataManager.Get(owner)
	if profile then
		local info = GameConfig.GetStationInfo(profile.stationLevel)
		local sharp = profile.upgrades.Sharpness or 1
		local cap = info.sharpCap
		if ui.title then ui.title.Text = string.upper(info.name) end
		if sharp >= cap then
			ui.sub.Text = string.format("Asah Lv.%d/%d MAX  |  naikkan batu asah", sharp, cap)
			ui.sub.TextColor3 = Color3.fromRGB(255, 205, 120)
		else
			local cost = GameConfig.GetUpgradeCost("Sharpness", sharp)
			ui.sub.Text = string.format("Asah Lv.%d/%d  |  %s G  |  E", sharp, cap, GameConfig.FormatNumber(cost))
			ui.sub.TextColor3 = (profile.gold >= cost) and Color3.fromRGB(150, 255, 180) or Color3.fromRGB(255, 160, 160)
		end
	else
		if ui.title then ui.title.Text = "BATU ASAH" end
		ui.sub.Text = "Klaim plot untuk memakai"
		ui.sub.TextColor3 = Color3.fromRGB(200, 210, 225)
	end
end

local function stationPosition(plot: Model): Vector3?
	local st = plot:FindFirstChild("SharpeningStation")
	local base = st and st:FindFirstChild("Base")
	return base and base.Position or nil
end

local function findWeaponTool(player: Player): Tool?
	local char = player.Character
	if char then
		for _, c in ipairs(char:GetChildren()) do
			if c:IsA("Tool") and c:GetAttribute("IsDungeonWeapon") then return c end
		end
	end
	local bp = player:FindFirstChildOfClass("Backpack")
	if bp then
		for _, c in ipairs(bp:GetChildren()) do
			if c:IsA("Tool") and c:GetAttribute("IsDungeonWeapon") then return c end
		end
	end
	return nil
end

function PlotManager.StopSharpening(player: Player, message: string?, kind: string?)
	local state = Grinding[player]
	if not state then return end
	Grinding[player] = nil
	if state.conn then state.conn:Disconnect() end
	local char = player.Character
	if char then
		char:SetAttribute("Sharpening", false)
		-- Kembalikan WalkSpeed & JumpPower ke nilai semula (client melerp lagi ke kecepatan normal/sprint Shift)
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and state.prevWalkSpeed ~= nil then
			hum.UseJumpPower = state.prevUseJumpPower
			hum.JumpPower = state.prevJumpPower
			hum.WalkSpeed = state.prevWalkSpeed
		end
	end
	Remotes.SharpenState:FireClient(player, false, message or "")
	if message and message ~= "" then
		Remotes.NotifyClient:FireClient(player, message, kind or "Info")
	end
end

function PlotManager.StartSharpening(player: Player, plot: Model)
	if Grinding[player] then return end
	if PlotOwners[plot] ~= player then
		Remotes.NotifyClient:FireClient(player, "Ini bukan plot milikmu! Asah pedang di plot sendiri.", "Error")
		return
	end
	local profile = DataManager.Get(player)
	if not profile then return end
	local info = GameConfig.GetStationInfo(profile.stationLevel)
	local sharp = profile.upgrades.Sharpness or 1
	if sharp >= info.sharpCap then
		Remotes.NotifyClient:FireClient(player, string.format("Cap asah Lv.%d tercapai. Upgrade Batu Asah dulu untuk menaikkan batas.", info.sharpCap), "Warn")
		return
	end
	local cost = GameConfig.GetUpgradeCost("Sharpness", sharp)
	if profile.gold < cost then
		Remotes.NotifyClient:FireClient(player, "Gold tidak cukup! Butuh " .. GameConfig.FormatNumber(cost) .. " G untuk mengasah.", "Error")
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end
	local tool = findWeaponTool(player)
	if not tool then
		Remotes.NotifyClient:FireClient(player, "Kamu tidak memegang pedang!", "Error")
		return
	end
	if tool.Parent ~= char then hum:EquipTool(tool) end

	-- Hadapkan & dekatkan karakter ke batu asah SEBELUM mengunci gerak
	local root = char:FindFirstChild("HumanoidRootPart")
	local sp = stationPosition(plot)
	if root and sp then
		local flat = Vector3.new(root.Position.X - sp.X, 0, root.Position.Z - sp.Z)
		if flat.Magnitude < 0.5 then
			flat = Vector3.new(0, 0, 1)
		end
		flat = flat.Unit
		local standPos = Vector3.new(sp.X + flat.X * 5.4, root.Position.Y, sp.Z + flat.Z * 5.4)
		pcall(function()
			char:PivotTo(CFrame.lookAt(standPos, Vector3.new(sp.X, root.Position.Y, sp.Z)))
		end)
	end

	local token = {}
	local state = { token = token, plot = plot, started = os.clock() }
	-- Kunci pergerakan total selama mengasah: WalkSpeed = 0, JumpPower = 0
	state.prevWalkSpeed = hum.WalkSpeed
	state.prevJumpPower = hum.JumpPower
	state.prevUseJumpPower = hum.UseJumpPower
	hum.UseJumpPower = true
	hum.JumpPower = 0
	hum.WalkSpeed = 0
	Grinding[player] = state
	char:SetAttribute("Sharpening", true)
	Remotes.SharpenState:FireClient(player, true, "")

	state.conn = hum.StateChanged:Connect(function(_, newState)
		if newState == Enum.HumanoidStateType.Jumping or newState == Enum.HumanoidStateType.Freefall then
			PlotManager.StopSharpening(player, "Berhenti mengasah: kamu bergerak.", "Warn")
		end
	end)

	task.spawn(function()
		while Grinding[player] and Grinding[player].token == token do
			task.wait(1.6)
			if not (Grinding[player] and Grinding[player].token == token) then break end
			local p = DataManager.Get(player)
			local c = player.Character
			local r = c and c:FindFirstChild("HumanoidRootPart")
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if not p or not r or not h or h.Health <= 0 then
				PlotManager.StopSharpening(player, "Berhenti mengasah: karakter tidak aktif.", "Warn")
				break
			end
			if PlotManager.GetPlayerPlot(player) ~= plot then
				PlotManager.StopSharpening(player, "Berhenti mengasah: plot berubah.", "Warn")
				break
			end
			local sp = stationPosition(plot)
			if sp and (r.Position - sp).Magnitude > 12 then
				PlotManager.StopSharpening(player, "Berhenti mengasah: kamu menjauh dari batu asah.", "Warn")
				break
			end
			if os.clock() - state.started > 600 then
				PlotManager.StopSharpening(player, "Berhenti mengasah: batas waktu 10 menit.", "Warn")
				break
			end
			if not findWeaponTool(player) then
				PlotManager.StopSharpening(player, "Berhenti mengasah: pedang tidak terpasang.", "Warn")
				break
			end
			local cur = p.upgrades.Sharpness or 1
			local cap = GameConfig.GetSharpnessCap(p.stationLevel)
			if cur >= cap then
				PlotManager.StopSharpening(player, string.format("Cap Lv.%d tercapai. Upgrade Batu Asah dulu untuk melanjutkan.", cap), "Info")
				break
			end
			local cst = GameConfig.GetUpgradeCost("Sharpness", cur)
			if p.gold < cst then
				PlotManager.StopSharpening(player, "Gold habis! Mengasah berhenti.", "Warn")
				break
			end
			p.gold -= cst
			p.upgrades.Sharpness = cur + 1
			DataManager.UpdateLeaderstats(player)
			GearHelper.OnSharpnessChanged(player)
			DataManager.SyncToClient(player)
			PlotManager.UpdateStationLabel(plot)
			local ui = StationUI[plot]
			if ui and ui.sparks then ui.sparks:Emit(14) end
			if ui and ui.wheel then
				ui.wheel.CFrame = ui.wheel.CFrame * CFrame.Angles(math.rad(180), 0, 0)
			end
			Remotes.SharpenState:FireClient(player, true, string.format("Asah Lv.%d", cur + 1))
		end
	end)
end

function PlotManager.ToggleSharpen(player: Player, plot: Model)
	if Grinding[player] then
		PlotManager.StopSharpening(player, "Berhenti mengasah.", "Info")
	else
		PlotManager.StartSharpening(player, plot)
	end
end

function PlotManager.UpdateStationVisuals(plot: Model)
	local model = plot:FindFirstChild("SharpeningStation")
	if not model then return end
	local owner = PlotOwners[plot]
	local profile = owner and DataManager.Get(owner)
	local level = profile and profile.stationLevel or 1
	local visualKey = tostring(level) .. ":" .. (owner and owner.UserId or 0)
	if model:GetAttribute("StationVisualKey") == visualKey and model:FindFirstChild("StationGlow") and model:FindFirstChild("Shapes") then
		PlotManager.UpdateStationLabel(plot)
		return
	end
	model:SetAttribute("StationVisualKey", visualKey)
	local info = GameConfig.GetStationInfo(level)
	local lv = math.clamp(level, 1, #GameConfig.StationLevels)

	-- Dimensi bertumbuh mulus dari Lv.1 sampai Lv.50
	local d = 2.1 + (lv - 1) * 0.034
	local t = 0.45 + (lv - 1) * 0.0052

	local wheel = model:FindFirstChild("Wheel")
	if wheel then
		wheel.Color = info.color
		wheel.Material = info.material
	end
	for _, c in ipairs(model:GetChildren()) do
		if c.Name == "Spoke" then
			c.Color = info.color:Lerp(Color3.new(0, 0, 0), 0.35)
		end
	end

	local base = model:FindFirstChild("Base")
	if base then
		local glow = model:FindFirstChild("StationGlow")
		if not glow then
			glow = stationPart(model, "StationGlow", Vector3.new(2.3, 0.1, 2.1), base.CFrame * CFrame.new(0, 0.34, 0), info.glow, Enum.Material.Neon)
		end
		glow.Size = Vector3.new(2.3 + (d - 2.1) * 0.6, 0.1, 2.1)
		glow.Color = info.glow
		glow.Transparency = (level <= 1) and 1 or math.max(0.05, 0.45 - level * 0.008)
	end

	local runeFolder = model:FindFirstChild("Runes")
	if not runeFolder then
		runeFolder = Instance.new("Folder")
		runeFolder.Name = "Runes"
		runeFolder.Parent = model
	end
	runeFolder:ClearAllChildren()
	if base and level >= 2 then
		local count = math.min(8, 1 + level)
		for i = 1, count do
			local ang = (i / count) * math.pi * 2
			local r = 1.55
			local p = stationPart(runeFolder, "Rune", Vector3.new(0.16, 0.05, 0.5), base.CFrame * CFrame.new(math.cos(ang) * r, 0.33, math.sin(ang) * r) * CFrame.Angles(0, -ang, 0), info.glow, Enum.Material.Neon)
			p.Transparency = 0.25
		end
	end

	if wheel then
		local aura = wheel:FindFirstChild("StationAura")
		if not aura and level >= 3 then
			aura = Instance.new("ParticleEmitter")
			aura.Name = "StationAura"
			aura.Lifetime = NumberRange.new(0.5, 1.1)
			aura.Speed = NumberRange.new(1, 3)
			aura.SpreadAngle = Vector2.new(180, 180)
			aura.LightEmission = 1
			aura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
			aura.Parent = wheel
		end
		if aura then
			aura.Color = ColorSequence.new(info.glow)
			aura.Enabled = level >= 3
			aura.Rate = (level >= 3) and math.min(40, 5 + math.floor(level * 0.7)) or 0
		end
		-- Cahaya aura bertingkat (makin terang & luas di level tinggi)
		local light = wheel:FindFirstChild("StationLight")
		if not light then
			light = Instance.new("PointLight")
			light.Name = "StationLight"
			light.Shadows = false
			light.Parent = wheel
		end
		light.Color = info.glow
		light.Range = 8 + math.min(14, level * 0.6)
		light.Brightness = 0.6 + math.min(2.4, level * 0.08)
	end

	-- ===== Bentuk fisik stasiun ikut berubah per level =====
	local cf0 = base and (base.CFrame * CFrame.new(0, -0.25, 0))
	if wheel and cf0 then
		local wcf = cf0 * CFrame.new(0, 0.9 + d / 2, 0) * CFrame.Angles(0, math.rad(90), 0)
		wheel.Size = Vector3.new(t, d, d)
		wheel.CFrame = wcf
		local axle = model:FindFirstChild("Axle")
		if axle then
			axle.Size = Vector3.new(t + 1.75, 0.22, 0.22)
			axle.CFrame = wcf
		end
		for _, sp in ipairs(model:GetChildren()) do
			if sp.Name == "Spoke" then
				sp.Size = Vector3.new(t + 0.05, d - 0.2, 0.13)
			end
		end
		for _, post in ipairs(model:GetChildren()) do
			if post.Name == "Post" then
				local rel = cf0:ToObjectSpace(post.CFrame)
				local h = 2.3 + (d - 2.1)
				post.Size = Vector3.new(0.45, h, 0.45)
				post.CFrame = cf0 * CFrame.new(rel.Position.X, 0.2 + h / 2, rel.Position.Z)
			end
		end
		-- Label tidak tertutup kanopi Lv.6
		local bb = base:FindFirstChild("StationLabel")
		if bb then
			bb.StudsOffset = Vector3.new(0, (lv >= 50) and 5.6 or ((lv >= 6) and 5.4 or 3.5), 0)
		end
	end

	-- Aksesori menumpuk tiap level (bentuk, bukan cuma warna)
	local shapes = model:FindFirstChild("Shapes")
	if not shapes then
		shapes = Instance.new("Folder")
		shapes.Name = "Shapes"
		shapes.Parent = model
	end
	shapes:ClearAllChildren()
	if base and cf0 then
		if lv >= 2 then
			-- Lv.2: landasan panas (bikin)
			stationPart(shapes, "Anvil", Vector3.new(0.9, 0.34, 0.55), cf0 * CFrame.new(-1.75, 0.67, 0.75), Color3.fromRGB(70, 72, 80), Enum.Material.Metal)
			stationPart(shapes, "AnvilTop", Vector3.new(0.6, 0.2, 0.34), cf0 * CFrame.new(-1.75, 0.94, 0.75), Color3.fromRGB(96, 98, 108), Enum.Material.Metal)
		end
		if lv >= 3 then
			-- Lv.3: kristal di belakang stasiun
			local specs = { { -2.1, 1.3, math.rad(8) }, { 2.1, 1.5, math.rad(-7) }, { 0, 1.1, math.rad(3) } }
			for i, sp in ipairs(specs) do
				local crystal = stationPart(shapes, "Crystal" .. i, Vector3.new(0.3, sp[2], 0.3), cf0 * CFrame.new(sp[1], 0.5 + sp[2] / 2, -1.15) * CFrame.Angles(0, 0, sp[3]), info.color, Enum.Material.Glass)
				crystal.Transparency = 0.15
			end
		end
		if lv >= 4 then
			-- Lv.4: brazier dengan api
			stationPart(shapes, "BrazierStand", Vector3.new(0.18, 0.55, 0.18), cf0 * CFrame.new(-1.85, 0.78, -0.4), DARK_WOOD, Enum.Material.Wood)
			local bowl = stationPart(shapes, "BrazierBowl", Vector3.new(0.5, 0.7, 0.7), cf0 * CFrame.new(-1.85, 1.3, -0.4) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(60, 62, 70), Enum.Material.Metal, Enum.PartType.Cylinder)
			local fire = Instance.new("ParticleEmitter")
			fire.Name = "Fire"
			fire.Rate = 9
			fire.Lifetime = NumberRange.new(0.35, 0.7)
			fire.Speed = NumberRange.new(1.2, 2.4)
			fire.SpreadAngle = Vector2.new(20, 20)
			fire.LightEmission = 1
			fire.Color = ColorSequence.new(Color3.fromRGB(255, 160, 50), Color3.fromRGB(255, 80, 30))
			fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
			fire.Acceleration = Vector3.new(0, 2.5, 0)
			fire.Parent = bowl
		end
		if lv >= 5 then
			-- Lv.5: duri neon di empat sudut base
			for _, xz in ipairs({ { -2.2, -1.15 }, { 2.2, -1.15 }, { -2.2, 1.15 }, { 2.2, 1.15 } }) do
				stationPart(shapes, "Spike", Vector3.new(0.2, 1.0, 0.2), cf0 * CFrame.new(xz[1], 1.0, xz[2]) * CFrame.Angles(math.rad(6), 0, math.rad(5)), info.glow, Enum.Material.Neon)
			end
		end
		if lv >= 6 then
			-- Lv.6: kanopi emas di atas seluruh stasiun
			for _, xz in ipairs({ { -2.35, -1.2 }, { 2.35, -1.2 }, { -2.35, 1.2 }, { 2.35, 1.2 } }) do
				stationPart(shapes, "CanopyPost", Vector3.new(0.24, 3.7, 0.24), cf0 * CFrame.new(xz[1], 2.35, xz[2]), Color3.fromRGB(96, 70, 40), Enum.Material.Wood)
			end
			stationPart(shapes, "CanopyRoof", Vector3.new(5.5, 0.28, 3.3), cf0 * CFrame.new(0, 4.45, 0), Color3.fromRGB(120, 90, 50), Enum.Material.Wood)
			stationPart(shapes, "CanopyTrim", Vector3.new(5.1, 0.1, 2.9), cf0 * CFrame.new(0, 4.26, 0), info.glow, Enum.Material.Neon)
		end

		-- ===== Evolusi lanjutan Level 10-50 (menumpuk tiap milestone) =====
		local function ringParts(name: string, radius: number, y: number, count: number, size: Vector3, color: Color3, material: Enum.Material, tilt: number?)
			for i = 1, count do
				local ang = (i / count) * math.pi * 2
				stationPart(shapes, name, size, cf0 * CFrame.new(math.cos(ang) * radius, y, math.sin(ang) * radius) * CFrame.Angles(tilt or 0, -ang, 0), color, material)
			end
		end
		if lv >= 10 then
			ringParts("RunicRing", 1.9, 0.5, 12, Vector3.new(0.5, 0.08, 0.16), info.glow, Enum.Material.Neon)
			for _, xz in ipairs({ { -2.35, -1.2 }, { 2.35, -1.2 }, { -2.35, 1.2 }, { 2.35, 1.2 } }) do
				stationPart(shapes, "RunicPillar", Vector3.new(0.22, 1.6, 0.22), cf0 * CFrame.new(xz[1], 1.0, xz[2]), info.color, Enum.Material.Slate)
			end
		end
		if lv >= 15 then
			for _, px in ipairs({ -1.3, 1.3 }) do
				stationPart(shapes, "ObsidianPillar", Vector3.new(0.4, 2.4, 0.4), cf0 * CFrame.new(px, 1.4, -0.9), Color3.fromRGB(28, 24, 38), Enum.Material.Basalt)
				stationPart(shapes, "ObsidianCap", Vector3.new(0.5, 0.2, 0.5), cf0 * CFrame.new(px, 2.65, -0.9), info.glow, Enum.Material.Neon)
			end
		end
		if lv >= 20 then
			local core = stationPart(shapes, "EnergyCore", Vector3.new(1.0, 1.0, 1.0), cf0 * CFrame.new(0, 1.6, 0), info.glow, Enum.Material.Neon, Enum.PartType.Ball)
			core.Transparency = 0.15
			ringParts("OrbitRing", 2.4, 1.6, 10, Vector3.new(0.35, 0.06, 0.1), info.glow, Enum.Material.Neon, math.rad(18))
		end
		if lv >= 25 then
			for i = 1, 8 do
				local ang = (i / 8) * math.pi * 2
				stationPart(shapes, "CrystalRing", Vector3.new(0.22, 0.6 + (i % 3) * 0.18, 0.22), cf0 * CFrame.new(math.cos(ang) * 2.6, 0.45, math.sin(ang) * 2.6) * CFrame.Angles(0, -ang, math.rad(6)), info.color, Enum.Material.Glass)
			end
		end
		if lv >= 30 then
			ringParts("HaloRing", 3.0, 3.2, 16, Vector3.new(0.45, 0.08, 0.12), info.glow, Enum.Material.Neon)
			for _, xz in ipairs({ { -2.6, 0 }, { 2.6, 0 }, { 0, -2.6 }, { 0, 2.6 } }) do
				stationPart(shapes, "EtherPost", Vector3.new(0.18, 3.0, 0.18), cf0 * CFrame.new(xz[1], 1.5, xz[2]), info.color, Enum.Material.ForceField)
			end
		end
		if lv >= 35 then
			ringParts("RuneOrbit", 2.75, 2.2, 14, Vector3.new(0.3, 0.06, 0.08), info.glow, Enum.Material.Neon, math.rad(-24))
			for i = 1, 4 do
				local ang = (i / 4) * math.pi * 2
				stationPart(shapes, "Beam", Vector3.new(0.1, 3.4, 0.1), cf0 * CFrame.new(math.cos(ang) * 2.2, 1.9, math.sin(ang) * 2.2), info.glow, Enum.Material.Neon)
			end
		end
		if lv >= 40 then
			stationPart(shapes, "GrandSpire", Vector3.new(0.5, 4.2, 0.5), cf0 * CFrame.new(0, 2.3, -1.9), info.color, Enum.Material.Metal)
			stationPart(shapes, "GrandSpireTip", Vector3.new(0.3, 0.6, 0.3), cf0 * CFrame.new(0, 4.65, -1.9), info.glow, Enum.Material.Neon, Enum.PartType.Ball)
			for _, px in ipairs({ -2.4, 2.4 }) do
				stationPart(shapes, "SideSpire", Vector3.new(0.34, 3.0, 0.34), cf0 * CFrame.new(px, 1.7, -1.6), info.color, Enum.Material.Metal)
				stationPart(shapes, "SideSpireTip", Vector3.new(0.22, 0.4, 0.22), cf0 * CFrame.new(px, 3.4, -1.6), info.glow, Enum.Material.Neon, Enum.PartType.Ball)
			end
		end
		if lv >= 45 then
			ringParts("DualOrbitA", 3.2, 2.6, 12, Vector3.new(0.28, 0.06, 0.1), info.glow, Enum.Material.Neon, math.rad(35))
			ringParts("DualOrbitB", 3.2, 2.6, 12, Vector3.new(0.28, 0.06, 0.1), info.glow, Enum.Material.Neon, math.rad(-35))
			for _, xz in ipairs({ { -2.0, -1.1 }, { 2.0, -1.1 }, { -2.0, 1.1 }, { 2.0, 1.1 } }) do
				stationPart(shapes, "Vein", Vector3.new(0.12, 0.06, 1.0), cf0 * CFrame.new(xz[1], 0.3, xz[2]), info.glow, Enum.Material.Neon)
			end
		end
		if lv >= 50 then
			local bigCore = stationPart(shapes, "CelestialCore", Vector3.new(1.6, 1.6, 1.6), cf0 * CFrame.new(0, 2.4, 0), info.glow, Enum.Material.ForceField, Enum.PartType.Ball)
			bigCore.Transparency = 0.1
			for i = 1, 8 do
				local ang = (i / 8) * math.pi * 2
				stationPart(shapes, "CrownPoint", Vector3.new(0.18, 0.7, 0.18), cf0 * CFrame.new(math.cos(ang) * 1.5, 3.6, math.sin(ang) * 1.5) * CFrame.Angles(0, -ang, math.rad(12)), info.glow, Enum.Material.Neon)
			end
		end
	end

	PlotManager.UpdateStationLabel(plot)
end

function PlotManager.BindSharpeningStation(plot: Model, model: Instance)
	if not model then return end
	local slab = model:FindFirstChild("Slab")
	local prompt = slab and slab:FindFirstChild("SharpenPrompt")
	if prompt and not BoundStations[model] then
		BoundStations[model] = true
		prompt.ActionText = "Asah Pedang"
		prompt.ObjectText = "Batu Asah"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.RequiresLineOfSight = false
		prompt.Triggered:Connect(function(player)
			PlotManager.ToggleSharpen(player, plot)
		end)
	end
	local base = model:FindFirstChild("Base")
	local forgePrompt = base and base:FindFirstChild("ForgePrompt")
	if base and not forgePrompt then
		forgePrompt = Instance.new("ProximityPrompt")
		forgePrompt.Name = "ForgePrompt"
		forgePrompt.ActionText = "Menu Batu Asah"
		forgePrompt.ObjectText = "Batu Asah"
		forgePrompt.HoldDuration = 0.2
		forgePrompt.MaxActivationDistance = 10
		forgePrompt.KeyboardKeyCode = Enum.KeyCode.F
		forgePrompt.RequiresLineOfSight = false
		forgePrompt.Parent = base
	end
	if forgePrompt and not BoundStations[forgePrompt] then
		BoundStations[forgePrompt] = true
		forgePrompt.Triggered:Connect(function(player)
			PlotManager.StopSharpening(player)
			DataManager.SyncToClient(player)
			Remotes.OpenStationUI:FireClient(player)
		end)
	end
	local bb = base and base:FindFirstChild("StationLabel")
	local title, sub
	if bb then
		local labels = {}
		for _, c in ipairs(bb:GetChildren()) do
			if c:IsA("TextLabel") then table.insert(labels, c) end
		end
		title = bb:FindFirstChild("Title") or labels[1]
		sub = bb:FindFirstChild("Subtitle") or labels[2]
		if title then title.Name = "Title" end
		if sub then sub.Name = "Subtitle" end
	end
	local wheel = model:FindFirstChild("Wheel")
	StationUI[plot] = {
		title = title,
		sub = sub,
		wheel = wheel,
		sparks = wheel and wheel:FindFirstChild("Sparks"),
	}
	PlotManager.UpdateStationVisuals(plot)
end

function PlotManager.EnsureSharpeningStation(plot: Model)
	if not plot or not plot:IsA("Model") then return nil end
	local existing = plot:FindFirstChild("SharpeningStation")
	if existing then
		PlotManager.BindSharpeningStation(plot, existing)
		return existing
	end

	local cf = plotFrontCF(plot, 8)
	if not cf then return nil end

	local model = Instance.new("Model")
	model.Name = "SharpeningStation"

	local base = stationPart(model, "Base", Vector3.new(5, 0.5, 2.8), cf * CFrame.new(0, 0.25, 0), WOOD, Enum.Material.Wood)
	base.CanCollide = true
	local slab = stationPart(model, "Slab", Vector3.new(2.4, 0.3, 1.8), cf * CFrame.new(0, 0.65, 0), STONE, Enum.Material.Slate)
	local wheelCF = cf * CFrame.new(0, 1.95, 0) * CFrame.Angles(0, math.rad(90), 0)
	local wheel = stationPart(model, "Wheel", Vector3.new(0.45, 2.1, 2.1), wheelCF, Color3.fromRGB(150, 146, 140), Enum.Material.Slate, Enum.PartType.Cylinder)
	-- Jari-jari batu asah supaya putarannya terlihat
	for i = 0, 3 do
		local spoke = stationPart(model, "Spoke", Vector3.new(0.5, 1.9, 0.13), wheelCF * CFrame.Angles(math.rad(i * 45), 0, 0), Color3.fromRGB(78, 70, 62), Enum.Material.Wood)
		spoke.Anchored = false
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = wheel
		weld.Part1 = spoke
		weld.Parent = spoke
	end
	for _, px in ipairs({ -1.65, 1.65 }) do
		local post = stationPart(model, "Post", Vector3.new(0.45, 2.3, 0.45), cf * CFrame.new(px, 1.35, 0), DARK_WOOD, Enum.Material.Wood)
		post.CanCollide = true
	end
	stationPart(model, "Axle", Vector3.new(2.2, 0.22, 0.22), cf * CFrame.new(0, 1.95, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(72, 72, 80), Enum.Material.Metal, Enum.PartType.Cylinder)
	stationPart(model, "Trough", Vector3.new(1.0, 0.5, 1.7), cf * CFrame.new(1.85, 0.72, -0.35), DARK_WOOD, Enum.Material.Wood)
	local water = stationPart(model, "Water", Vector3.new(0.86, 0.08, 1.55), cf * CFrame.new(1.85, 0.97, -0.35), Color3.fromRGB(60, 180, 235), Enum.Material.Glass)
	water.Transparency = 0.15

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Rate = 0
	sparks.Lifetime = NumberRange.new(0.28, 0.55)
	sparks.Speed = NumberRange.new(8, 16)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -24, 0)
	sparks.LightEmission = 1
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 235, 160), Color3.fromRGB(255, 120, 40))
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
	sparks.Enabled = false
	sparks.Parent = wheel

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SharpenPrompt"
	prompt.ActionText = "Asah Pedang"
	prompt.ObjectText = "Batu Asah"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.RequiresLineOfSight = false
	prompt.Parent = slab

	local forgePrompt = Instance.new("ProximityPrompt")
	forgePrompt.Name = "ForgePrompt"
	forgePrompt.ActionText = "Tempa / Upgrade"
	forgePrompt.ObjectText = "Batu Asah"
	forgePrompt.HoldDuration = 0.2
	forgePrompt.MaxActivationDistance = 10
	forgePrompt.KeyboardKeyCode = Enum.KeyCode.F
	forgePrompt.RequiresLineOfSight = false
	forgePrompt.Parent = base

	local bb = Instance.new("BillboardGui")
	bb.Name = "StationLabel"
	bb.Size = UDim2.new(6.2, 0, 1.6, 0)
	bb.StudsOffset = Vector3.new(0, 3.5, 0)
	bb.MaxDistance = 48
	bb.Parent = base

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0.5, 0)
	title.BackgroundTransparency = 1
	title.Text = "BATU ASAH"
	title.TextColor3 = Color3.fromRGB(255, 220, 130)
	title.TextStrokeTransparency = 0.25
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.Parent = bb

	local sub = Instance.new("TextLabel")
	sub.Name = "Subtitle"
	sub.Size = UDim2.new(1, 0, 0.45, 0)
	sub.Position = UDim2.new(0, 0, 0.5, 0)
	sub.BackgroundTransparency = 1
	sub.Text = ""
	sub.TextColor3 = Color3.fromRGB(220, 232, 245)
	sub.TextStrokeTransparency = 0.3
	sub.Font = Enum.Font.Gotham
	sub.TextScaled = true
	sub.Parent = bb

	model.Parent = plot
	PlotManager.BindSharpeningStation(plot, model)
	return model
end

function PlotManager.BindTrophyDisplay(plot: Model, model: Instance)
	if not model then return end
	local back = model:FindFirstChild("Backdrop")
	local gui = back and back:FindFirstChild("ShowcaseGui")
	local title, sub
	if gui then
		local labels = {}
		for _, c in ipairs(gui:GetChildren()) do
			if c:IsA("TextLabel") then table.insert(labels, c) end
		end
		title = gui:FindFirstChild("Title") or labels[1]
		sub = gui:FindFirstChild("Subtitle") or labels[2]
		if title then title.Name = "Title" end
		if sub then sub.Name = "Subtitle" end
	end
	ShowcaseUI[plot] = { title = title, sub = sub }
end

function PlotManager.EnsureTrophyDisplay(plot: Model)
	if not plot or not plot:IsA("Model") then return nil end
	local existing = plot:FindFirstChild("TrophyDisplay")
	if existing then
		-- Papan lama (dari template plot) disesuaikan ke ukuran konfigurasi baru
		local cfg = GameConfig.Showcase
		local eBase = existing:FindFirstChild("Base")
		local eBack = existing:FindFirstChild("Backdrop")
		if eBase and eBase:IsA("BasePart") then
			eBase.Size = Vector3.new(cfg.boardWidth, 0.4, 2.6)
		end
		if eBack and eBack:IsA("BasePart") then
			eBack.Size = Vector3.new(cfg.boardWidth, cfg.boardHeight, 0.3)
		end
		PlotManager.BindTrophyDisplay(plot, existing)
		return existing
	end

	local cf = plotBackCF(plot)
	if not cf then return nil end

	local model = Instance.new("Model")
	model.Name = "TrophyDisplay"

	local cfg = GameConfig.Showcase
	local base = stationPart(model, "Base", Vector3.new(cfg.boardWidth, 0.4, 2.6), cf * CFrame.new(0, 0.2, 0), WOOD, Enum.Material.Wood)
	base.CanCollide = true
	local back = stationPart(model, "Backdrop", Vector3.new(cfg.boardWidth, cfg.boardHeight, 0.3), cf * CFrame.new(0, cfg.boardHeight / 2 + 0.3, 0.9), DARK_WOOD, Enum.Material.Wood)

	local items = Instance.new("Folder")
	items.Name = "Items"
	items.Parent = model

	local gui = Instance.new("SurfaceGui")
	gui.Name = "ShowcaseGui"
	gui.Face = Enum.NormalId.Front
	gui.PixelsPerStud = 50
	gui.Parent = back

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, -16, 0.2, 0)
	title.Position = UDim2.new(0, 8, 0, 6)
	title.BackgroundTransparency = 1
	title.Text = "PAJANGAN HARTA"
	title.TextColor3 = Color3.fromRGB(255, 215, 120)
	title.TextStrokeTransparency = 0.3
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.Parent = gui

	local sub = Instance.new("TextLabel")
	sub.Name = "Subtitle"
	sub.Size = UDim2.new(1, -16, 0.13, 0)
	sub.Position = UDim2.new(0, 8, 0.22, 0)
	sub.BackgroundTransparency = 1
	sub.Text = ""
	sub.TextColor3 = Color3.fromRGB(190, 230, 255)
	sub.TextStrokeTransparency = 0.3
	sub.Font = Enum.Font.Gotham
	sub.TextScaled = true
	sub.Parent = gui

	model.Parent = plot
	PlotManager.BindTrophyDisplay(plot, model)
	return model
end

function PlotManager.RefreshShowcase(player: Player)
	local plot = PlayerPlots[player]
	if not plot then return end
	local profile = DataManager.Get(player)
	if not profile then return end
	-- Selalu lewat EnsureTrophyDisplay: papan lama ikut di-resize ke konfigurasi baru
	local display = PlotManager.EnsureTrophyDisplay(plot)
	if not display then return end
	local items = display:FindFirstChild("Items")
	if not items then return end
	local cf = plotBackCF(plot)
	if not cf then return end

	items:ClearAllChildren()

	local trophies = profile.trophies or {}
	local totalValue = 0
	local list = {}

	for _, tier in ipairs(GameConfig.LootTiers) do
		local trophy = trophies[tier.id]
		if trophy then
			totalValue += (trophy.value or 0)
			table.insert(list, { tier = tier, trophy = trophy })
		end
	end

	local cfg = GameConfig.Showcase
	-- Isi slot tambahan dengan harta tersimpan bernilai tertinggi (Tas + Gudang)
	local entries = {}
	for _, e in ipairs(list) do
		entries[#entries + 1] = { trophy = e.trophy, tier = e.tier }
	end
	local stored = {}
	for _, it in ipairs(profile.backpack or {}) do table.insert(stored, it) end
	for _, it in ipairs(profile.plotStorage or {}) do table.insert(stored, it) end
	table.sort(stored, function(a, b) return (a.value or 0) > (b.value or 0) end)
	for _, it in ipairs(stored) do
		if #entries >= cfg.slots then break end
		entries[#entries + 1] = { trophy = it }
	end

	local cols = math.max(1, cfg.columns)
	local shown = #entries
	local bestGem = nil

	for idx, entry in ipairs(entries) do
		local trophy = entry.trophy
		local tier = entry.tier
		local row = math.floor((idx - 1) / cols)
		local col = (idx - 1) % cols
		local x = -cfg.spacing * (cols - 1) / 2 + col * cfg.spacing
		local y = 0.55 + row * 2.4
		local color = (type(trophy.color) == "table") and Color3.new(trophy.color[1], trophy.color[2], trophy.color[3]) or ((tier and tier.color) or Color3.fromRGB(180, 190, 205))

		stationPart(items, "Plinth_" .. idx, cfg.plinthSize, cf * CFrame.new(x, y, 0.12), DARK_WOOD, Enum.Material.Wood)
		local slotCF = cf * CFrame.new(x, y + 0.25, 0.12)
		local anchor: BasePart? = nil
		-- Prioritas: model lokal Loot3DModels, lalu Asset ID
		local model = Loot3DAssets.LoadLocalItem(trophy)
		if not model then
			local ids = GameConfig.GetLoot3DIds(trophy)
			if #ids > 0 then
				model = Loot3DAssets.Load(ids[(#tostring(trophy.itemId or trophy.name or "") % #ids) + 1])
			end
		end
		if model then
			anchor = Loot3DAssets.Place(model, slotCF, cfg.modelScale, items, GameConfig.Loot3D.maxSize.showcase)
		end
		if not anchor then
			anchor = stationPart(items, "Trophy_" .. idx, Vector3.new(0.68, 0.68, 0.68), slotCF * CFrame.new(0, cfg.modelScale / 2, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)), color, Enum.Material.Neon, Enum.PartType.Ball)
			anchor.Transparency = 0.05
		end

		local tierId = trophy.tierId or (tier and tier.id)
		local tierColor = tierId and GameConfig.Loot3D.tierColors[tierId]
		if tierColor and anchor then
			local light = Instance.new("PointLight")
			light.Color = tierColor
			light.Range = 7
			light.Brightness = 1.2
			light.Shadows = false
			light.Parent = anchor
		end

		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.new(math.max(1.2, cfg.spacing * 0.95), 0, 0.62, 0)
		bb.StudsOffset = Vector3.new(0, cfg.modelScale / 2 + 0.55, 0)
		bb.MaxDistance = 45
		bb.Parent = anchor

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, 0, 1, 0)
		lbl.BackgroundTransparency = 1
		local trophyName = tostring(trophy.name or (tier and tier.display) or "Harta")
		if #trophyName > cfg.labelMaxChars then trophyName = string.sub(trophyName, 1, cfg.labelMaxChars - 1) .. "…" end
		lbl.Text = trophyName .. "\n" .. tostring(trophy.tierDisplay or (tier and tier.display) or "Harta") .. " - " .. GameConfig.FormatNumber(trophy.value or 0) .. " G"
		lbl.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35)
		lbl.TextStrokeTransparency = 0.35
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.Parent = bb

		if not bestGem or (trophy.value or 0) >= (bestGem:GetAttribute("TrophyValue") or 0) then
			anchor:SetAttribute("TrophyValue", trophy.value or 0)
			bestGem = anchor
		end
	end

	if bestGem then
		local light = Instance.new("PointLight")
		light.Color = bestGem.Color
		light.Range = 9
		light.Brightness = 1.4
		light.Shadows = false
		light.Parent = bestGem
	end

	local ui = ShowcaseUI[plot]
	if ui and ui.title and ui.sub then
		ui.title.Text = "PAJANGAN " .. string.upper(string.sub(player.DisplayName, 1, 16))
		if shown > 0 then
			ui.sub.Text = string.format("%d jenis harta  |  total %s G", shown, GameConfig.FormatNumber(totalValue))
		else
			ui.sub.Text = "Belum ada harta. Masuk goa!"
		end
	end
end

return PlotManager
