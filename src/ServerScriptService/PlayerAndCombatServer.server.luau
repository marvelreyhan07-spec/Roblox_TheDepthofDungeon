local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DataManager = require(ServerScriptService:WaitForChild("DataManager"))
local PlotManager = require(ServerScriptService:WaitForChild("PlotManager"))
local GearHelper = require(ServerScriptService:WaitForChild("GearHelper"))
local MonetizationService = require(ServerScriptService:WaitForChild("MonetizationService"))

local SegmentsFolder = Workspace:WaitForChild("DungeonSegments")
local LastSwing = {}
local InitializedPlayers = {}

local function onPlayerAdded(player: Player)
	if InitializedPlayers[player] then return end
	InitializedPlayers[player] = true

	local profile = DataManager.LoadPlayer(player)
	if not profile or not player:IsDescendantOf(Players) then
		InitializedPlayers[player] = nil
		return
	end
	PlotManager.AssignPlot(player)

	player.CharacterAdded:Connect(function(char)
		task.wait(0.15)
		GearHelper.ApplyCharacterGear(player)
		DataManager.SyncToClient(player)

		local hum = char:WaitForChild("Humanoid", 5)
		if hum then
			hum.Died:Connect(function()
				local p = DataManager.Get(player)
				if p and #p.backpack > 0 then
					local lost = math.ceil(#p.backpack * 0.5)
					for _ = 1, lost do
						table.remove(p.backpack)
					end
					DataManager.SyncToClient(player)
					Remotes.NotifyClient:FireClient(player, string.format("Kamu tumbang di goa! %d harta di tas terjatuh.", lost), "Error")
				end
			end)
		end
	end)

	if player.Character then
		task.defer(function()
			GearHelper.ApplyCharacterGear(player)
		end)
	end

	task.delay(0.6, function()
		if player.Parent then
			DataManager.SyncToClient(player)
			Remotes.NotifyClient:FireClient(player, "Selamat datang! Klaim plotmu & masuk Goa Tanpa Batas!", "Info")
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, existingPlayer in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, existingPlayer)
end

Players.PlayerRemoving:Connect(function(player)
	InitializedPlayers[player] = nil
	LastSwing[player] = nil
	PlotManager.ReleasePlot(player)
	DataManager.RemovePlayer(player)
end)

game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(DataManager.RemovePlayer, p) end
	local t0 = os.clock()
	while DataManager.PendingSaveCount() > 0 and os.clock() - t0 < 25 do task.wait(0.2) end
end)

-- Server-validated weapon melee attack
Remotes.AttackMonster.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if LastSwing[player] and (now - LastSwing[player]) < 0.30 then
		return
	end
	LastSwing[player] = now

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then return end

	local equippedTool = char:FindFirstChildOfClass("Tool")
	if not equippedTool or not equippedTool:GetAttribute("IsDungeonWeapon") then
		return
	end

	local profile = DataManager.Get(player)
	if not profile then return end

	local sharp = profile.upgrades.Sharpness or 1
	local dmg = math.floor(GameConfig.GetWeaponDamage(profile.upgrades.Weapon) * GameConfig.GetSharpnessMultiplier(sharp))

	-- Jejak tebasan terlihat oleh pemain lain juga (Trail dinyalakan sebentar dari server)
	for _, d in ipairs(equippedTool:GetDescendants()) do
		if d:IsA("Trail") then
			d.Enabled = true
			task.delay(0.24, function()
				if d.Parent then
					d.Enabled = false
				end
			end)
		end
	end
	local reach = 10.5 + math.min(4, (profile.upgrades.Weapon - 1) * 0.2) + GameConfig.GetSharpnessReach(sharp)

	local segIdx = math.floor(GameConfig.GetDepthFromZ(root.Position.Z) / GameConfig.METERS_PER_SEGMENT)
	local candidates = {}
	for s = math.max(0, segIdx - 1), segIdx + 1 do
		local seg = SegmentsFolder:FindFirstChild("CaveSegment_" .. s)
		local monFolder = seg and seg:FindFirstChild("Monsters")
		if monFolder then
			for _, m in ipairs(monFolder:GetChildren()) do
				local mRoot, mHum = m.PrimaryPart, m:FindFirstChildOfClass("Humanoid")
				if m:GetAttribute("IsDungeonMonster") and mRoot and mHum and mHum.Health > 0 then
					local d = (mRoot.Position - root.Position).Magnitude
					if d <= reach then table.insert(candidates, { m = m, mHum = mHum, mRoot = mRoot, d = d }) end
				end
			end
		end
	end
	table.sort(candidates, function(a, b) return a.d < b.d end)
	for i = 1, math.min(2, #candidates) do
		local c = candidates[i]
		local m, mHum, mRoot = c.m, c.mHum, c.mRoot
		local curHP = m:GetAttribute("HP") or mHum.Health
		local newHP = math.max(0, curHP - dmg)
		m:SetAttribute("HP", newHP)
		mHum.Health = newHP

		-- SFX respons monster kena pukulan
		local hitSfx = Instance.new("Sound")
		hitSfx.SoundId = "rbxassetid://574999020"
		hitSfx.Volume = 0.6
		hitSfx.Parent = mRoot
		hitSfx:Play()
		task.delay(3, function()
			if hitSfx.Parent then hitSfx:Destroy() end
		end)
		Remotes.DamagePopup:FireClient(player, mRoot.Position + Vector3.new(0, 2.5, 0), "-" .. GameConfig.FormatNumber(dmg), {1, 0.35, 0.35})

		if newHP <= 0 then
			local reward = m:GetAttribute("GoldReward") or 15
			local depth = m:GetAttribute("Depth") or 0
			-- Gamepass 2x Gold berlaku untuk hadiah dari musuh
			local goldMult = MonetizationService.GetGoldMultiplier(player)
			local gained = math.floor(reward * goldMult)
			profile.gold += gained
			DataManager.AddDailyProgress(player, "kills", 1, false)
			DataManager.UpdateLeaderstats(player)

			Remotes.DamagePopup:FireClient(player, mRoot.Position + Vector3.new(0, 4, 0), "+" .. GameConfig.FormatNumber(gained) .. " G", {1, 0.85, 0.2})

			local maxCap = GameConfig.GetBackpackCapacity(profile.upgrades.Backpack)
			if math.random() < 0.45 and #profile.backpack < maxCap then
				local bonusLoot = DataManager.NormalizeItem(GameConfig.RollLootAtDepth(depth))
				if bonusLoot then
					table.insert(profile.backpack, bonusLoot)
					if DataManager.RecordLoot(player, bonusLoot) then
						PlotManager.RefreshShowcase(player)
					end
					DataManager.AddDailyProgress(player, "looted", 1, false)
					Remotes.NotifyClient:FireClient(player, "Monster menjatuhkan [" .. bonusLoot.tierDisplay .. "] " .. bonusLoot.name .. "!", "Success")
				end
			end

			-- Harta boss (Zona 3): RNG drop langsung ke Tas pembunuhnya
			-- Rate: Common/Uncommon 60% | Rare 25% | Epic 10% | Mythic 5%
			if m:GetAttribute("IsBoss") then
				if #profile.backpack >= maxCap then
					Remotes.NotifyClient:FireClient(player, "Tas penuh! Harta boss tertinggal di arena.", "Error")
				else
					local bossLoot = DataManager.NormalizeItem(GameConfig.RollBossLoot(depth))
					if bossLoot then
						table.insert(profile.backpack, bossLoot)
						if DataManager.RecordLoot(player, bossLoot) then
							PlotManager.RefreshShowcase(player)
						end
						DataManager.AddDailyProgress(player, "looted", 1, false)
						Remotes.DamagePopup:FireClient(player, mRoot.Position + Vector3.new(0, 6, 0), "[" .. bossLoot.tierDisplay .. "] " .. bossLoot.name, bossLoot.color)
						local bossName = m:GetAttribute("MonsterName") or "Boss"
						Remotes.NotifyClient:FireClient(player, bossName .. " DITAKLUKKAN! Mendapat [" .. bossLoot.tierDisplay .. "] " .. bossLoot.name .. "!", "Success")
					end
				end
			end

			DataManager.SyncToClient(player)
		end
	end
end)
