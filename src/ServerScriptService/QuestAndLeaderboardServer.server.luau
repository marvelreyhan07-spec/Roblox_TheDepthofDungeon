local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DataManager = require(ServerScriptService:WaitForChild("DataManager"))

local OrderedDepthStore = nil
local OrderedGoldStore = nil
local OrderedAvailable = true

local ok1, ds1 = pcall(function() return DataStoreService:GetOrderedDataStore("AbyssalDepth_v1") end)
local ok2, ds2 = pcall(function() return DataStoreService:GetOrderedDataStore("AbyssalGold_v1") end)
if ok1 and ok2 and ds1 and ds2 then
	OrderedDepthStore = ds1
	OrderedGoldStore = ds2
else
	OrderedAvailable = false
end

-- Claim Daily Quest handler
Remotes.ClaimQuest.OnServerEvent:Connect(function(player, questId)
	if type(questId) ~= "string" then return end
	local profile = DataManager.Get(player)
	if not profile then return end

	local template = nil
	for _, q in ipairs(GameConfig.DailyQuestTemplates) do
		if q.id == questId then
			template = q
			break
		end
	end
	if not template then return end

	if profile.daily.claimed[questId] then
		Remotes.NotifyClient:FireClient(player, "Hadiah quest ini sudah diklaim hari ini!", "Warn")
		return
	end

	local progress = profile.daily.stats[template.statKey] or 0
	if progress < template.target then
		Remotes.NotifyClient:FireClient(player, "Quest belum selesai!", "Error")
		return
	end

	profile.daily.claimed[questId] = true
	local reward = math.floor(template.rewardGold * (1 + (profile.upgrades.Weapon - 1) * 0.25))
	profile.gold += reward

	DataManager.UpdateLeaderstats(player)
	DataManager.SyncToClient(player)
	Remotes.NotifyClient:FireClient(player, string.format("Quest Selesai! +%s Gold", GameConfig.FormatNumber(reward)), "Success")
end)

-- ============ LEADERBOARD BOARD ============
-- GUI dibangun ulang saat server mulai supaya teks tidak pernah
-- tertutup balok kayu dan tetap terbaca di goa yang gelap.
local HubWorld = Workspace:WaitForChild("HubWorld")
local lbBoard = HubWorld:WaitForChild("LeaderboardBoard")
local lbPanel = lbBoard:WaitForChild("BoardPanel")
local lbGui = lbPanel:WaitForChild("LeaderboardGui")

local function corner(inst: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
	return c
end

local function buildColumn(parent: Instance, name: string, x: number, accent: Color3, headerText: string)
	local col = Instance.new("Frame")
	col.Name = name
	col.Size = UDim2.new(0.48, 0, 0.82, 0)
	col.Position = UDim2.new(x, 0, 0.16, 0)
	col.BackgroundColor3 = Color3.fromRGB(20, 25, 38)
	col.BackgroundTransparency = 0.08
	col.BorderSizePixel = 0
	col.Parent = parent
	corner(col, 8)

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Transparency = 0.55
	stroke.Thickness = 1.5
	stroke.Parent = col

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Size = UDim2.new(1, -12, 0, 30)
	header.Position = UDim2.new(0, 6, 0, 4)
	header.BackgroundTransparency = 1
	header.Text = headerText
	header.TextColor3 = accent
	header.Font = Enum.Font.GothamBold
	header.TextSize = 20
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Parent = col

	local empty = Instance.new("TextLabel")
	empty.Name = "Empty"
	empty.Size = UDim2.new(1, -16, 1, -50)
	empty.Position = UDim2.new(0, 8, 0, 42)
	empty.BackgroundTransparency = 1
	empty.Text = "Belum ada data.\nMasuk ke goa untuk mencetak rekor!"
	empty.TextColor3 = Color3.fromRGB(150, 165, 190)
	empty.Font = Enum.Font.Gotham
	empty.TextSize = 14
	empty.TextWrapped = true
	empty.TextYAlignment = Enum.TextYAlignment.Top
	empty.Visible = false
	empty.Parent = col

	local rows = {}
	for i = 1, 10 do
		local row = Instance.new("Frame")
		row.Name = "Row" .. i
		row.Size = UDim2.new(1, -10, 0.082, 0)
		row.Position = UDim2.new(0, 5, 0.14 + (i - 1) * 0.083, 0)
		row.BackgroundColor3 = (i % 2 == 0) and Color3.fromRGB(30, 36, 54) or Color3.fromRGB(25, 31, 46)
		row.BackgroundTransparency = 0.15
		row.BorderSizePixel = 0
		row.Parent = col
		corner(row, 4)

		local rank = Instance.new("TextLabel")
		rank.Size = UDim2.new(0, 46, 1, 0)
		rank.Position = UDim2.new(0, 6, 0, 0)
		rank.BackgroundTransparency = 1
		rank.Text = "#" .. i
		rank.TextColor3 = Color3.fromRGB(160, 175, 200)
		rank.Font = Enum.Font.GothamBold
		rank.TextSize = 20
		rank.TextXAlignment = Enum.TextXAlignment.Left
		rank.Parent = row

		local nm = Instance.new("TextLabel")
		nm.Size = UDim2.new(1, -200, 1, 0)
		nm.Position = UDim2.new(0, 52, 0, 0)
		nm.BackgroundTransparency = 1
		nm.Text = ""
		nm.TextColor3 = Color3.fromRGB(235, 240, 250)
		nm.Font = Enum.Font.GothamBold
		nm.TextSize = 22
		nm.TextXAlignment = Enum.TextXAlignment.Left
		nm.TextTruncate = Enum.TextTruncate.AtEnd
		nm.Parent = row

		local val = Instance.new("TextLabel")
		val.Size = UDim2.new(0, 140, 1, 0)
		val.Position = UDim2.new(1, -148, 0, 0)
		val.BackgroundTransparency = 1
		val.Text = ""
		val.TextColor3 = accent
		val.Font = Enum.Font.GothamBold
		val.TextSize = 22
		val.TextXAlignment = Enum.TextXAlignment.Right
		val.Parent = row

		rows[i] = { frame = row, rank = rank, name = nm, value = val }
	end

	return { frame = col, rows = rows, empty = empty }
end

local lbBg = lbGui:FindFirstChild("Frame")
if not lbBg then
	lbBg = Instance.new("Frame")
	lbBg.Name = "Frame"
	lbBg.Parent = lbGui
end
lbBg:ClearAllChildren()
lbBg.Size = UDim2.fromScale(1, 1)
lbBg.Position = UDim2.fromScale(0, 0)
lbBg.BackgroundColor3 = Color3.fromRGB(10, 13, 20)
lbBg.BackgroundTransparency = 0
lbBg.BorderSizePixel = 0
lbBg.ClipsDescendants = true

local lbTitle = Instance.new("TextLabel")
lbTitle.Name = "Title"
lbTitle.Size = UDim2.new(1, -20, 0, 40)
lbTitle.Position = UDim2.new(0, 10, 0, 4)
lbTitle.BackgroundTransparency = 1
lbTitle.Text = "PAPAN PERINGKAT PENJELAJAH GOA"
lbTitle.TextColor3 = Color3.fromRGB(255, 210, 90)
lbTitle.Font = Enum.Font.GothamBold
lbTitle.TextScaled = true
lbTitle.Parent = lbBg
local titleSize = Instance.new("UITextSizeConstraint")
titleSize.MaxTextSize = 32
titleSize.Parent = lbTitle

lbGui.Face = Enum.NormalId.Front
lbGui.PixelsPerStud = 50
lbGui.LightInfluence = 0
lbGui.ZOffset = 2

local depthColumn = buildColumn(lbBg, "DepthColumn", 0.01, Color3.fromRGB(90, 220, 255), "KEDALAMAN TERJAUH (m)")
local goldColumn = buildColumn(lbBg, "GoldColumn", 0.51, Color3.fromRGB(255, 205, 80), "GOLD TERBANYAK")

local RANK_COLORS = {
	Color3.fromRGB(255, 210, 80),
	Color3.fromRGB(205, 215, 230),
	Color3.fromRGB(220, 150, 90),
}

local function fillColumn(column, entries, suffix: string)
	for i, row in ipairs(column.rows) do
		local entry = entries[i]
		if entry then
			row.frame.Visible = true
			row.rank.Text = "#" .. i
			row.rank.TextColor3 = RANK_COLORS[i] or Color3.fromRGB(160, 175, 200)
			row.name.Text = string.sub(entry.name, 1, 14)
			row.value.Text = GameConfig.FormatNumber(entry.value) .. suffix
		else
			row.frame.Visible = false
		end
	end
	column.empty.Visible = (#entries == 0)
end

local nameCache = {}
local function resolveName(userId: number): string
	if nameCache[userId] then return nameCache[userId] end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		nameCache[userId] = p.DisplayName
		return p.DisplayName
	end
	local ok, n = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	if ok and n then
		nameCache[userId] = n
		return n
	end
	return "Player_" .. tostring(userId)
end

local function formatEntries(entries, suffix: string): string
	if #entries == 0 then
		return "Belum ada data.\nMasuk ke goa untuk mencetak rekor!"
	end
	local lines = {}
	for i = 1, math.min(10, #entries) do
		local e = entries[i]
		table.insert(lines, string.format("#%d  %-16s %s%s", i, string.sub(e.name, 1, 16), GameConfig.FormatNumber(e.value), suffix))
	end
	return table.concat(lines, "\n")
end

-- Cache push terakhir per UserId + pembatas frekuensi tulis remote (60 dtk).
local lastPushed, nextRemote, failStreak = {}, 0, 0

local function refreshLeaderboard()
	local doRemote = os.clock() >= nextRemote
	if doRemote then nextRemote = os.clock() + 60 end

	local depthMap = {} -- [name] = value
	local goldMap = {}

	-- Push live players & merge
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = DataManager.Get(player)
		if profile then
			depthMap[player.DisplayName] = math.max(depthMap[player.DisplayName] or 0, math.floor(profile.bestDepth))
			goldMap[player.DisplayName] = math.max(goldMap[player.DisplayName] or 0, math.floor(profile.gold))

			if doRemote and OrderedAvailable and OrderedDepthStore and OrderedGoldStore and player.UserId > 0 then
				local depthVal = math.floor(profile.bestDepth)
				local goldVal = math.floor(profile.gold)
				local last = lastPushed[player.UserId]
				if not last or last.depth ~= depthVal or last.gold ~= goldVal then
					local okA = pcall(function()
						OrderedDepthStore:SetAsync(tostring(player.UserId), depthVal)
						OrderedGoldStore:SetAsync(tostring(player.UserId), goldVal)
					end)
					if okA then
						lastPushed[player.UserId] = { depth = depthVal, gold = goldVal }
						failStreak = 0
					else
						failStreak += 1
						if failStreak >= 5 then
							OrderedAvailable = false
						end
					end
				end
			end
		end
	end

	if doRemote and OrderedAvailable and OrderedDepthStore and OrderedGoldStore then
		local okD, pagesD = pcall(function() return OrderedDepthStore:GetSortedAsync(false, 10) end)
		if okD and pagesD then
			for _, item in ipairs(pagesD:GetCurrentPage()) do
				local uid = tonumber(item.key)
				local nm = uid and resolveName(uid) or item.key
				depthMap[nm] = math.max(depthMap[nm] or 0, item.value)
			end
		else
			failStreak += 1
			if failStreak >= 5 then
				OrderedAvailable = false
			end
		end

		local okG, pagesG = pcall(function() return OrderedGoldStore:GetSortedAsync(false, 10) end)
		if okG and pagesG then
			for _, item in ipairs(pagesG:GetCurrentPage()) do
				local uid = tonumber(item.key)
				local nm = uid and resolveName(uid) or item.key
				goldMap[nm] = math.max(goldMap[nm] or 0, item.value)
			end
		end
	end

	local depthArr = {}
	for nm, val in pairs(depthMap) do
		table.insert(depthArr, { name = nm, value = val })
	end
	table.sort(depthArr, function(a, b) return a.value > b.value end)

	local goldArr = {}
	for nm, val in pairs(goldMap) do
		table.insert(goldArr, { name = nm, value = val })
	end
	table.sort(goldArr, function(a, b) return a.value > b.value end)

	fillColumn(depthColumn, depthArr, " m")
	fillColumn(goldColumn, goldArr, " G")
end

task.spawn(function()
	while true do
		refreshLeaderboard()
		task.wait(8)
	end
end)
