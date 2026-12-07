local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")
local Debris = game:GetService("Debris")

-- Perangkat sentuh (HP/tablet) memakai efek lebih hemat: tanpa percikan partikel
local LOW_FX = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local function spawnHitSparks(worldPos)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = worldPos
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.2, 0.4)
	e.Speed = NumberRange.new(8, 16)
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = 1
	e.Color = ColorSequence.new(Color3.fromRGB(255, 235, 170), Color3.fromRGB(255, 120, 60))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	e.Acceleration = Vector3.new(0, -20, 0)
	e.Parent = p
	p.Parent = workspace
	e:Emit(7)
	Debris:AddItem(p, 0.7)
end

-- ============================================================
-- SFX: ayunan pedang, mengasah, tombol (diputar dari client)
-- ============================================================
local SFX = {
	swing = "rbxassetid://12222216",   -- swordslash.wav
	lunge = "rbxassetid://12222208",   -- swordlunge
	sharpen = "rbxassetid://10209215", -- dispenser_generate_metal (grind loop)
	button = "rbxassetid://9065073444", -- Darkest Dungeon UI Town Button Click (12221967 mati/tidak bunyi)
}

-- ============================================================
-- BGM: Base/Hub (pelan & dark) vs Entrance/Goa (semangat & stabil)
-- Tukar ID di sini bila terbalik di telinga (logika transisi tidak perlu diubah).
-- ============================================================
local BGM_IDS = {
	base = "rbxassetid://82072010978305",
	entrance = "rbxassetid://110529297240412",
}
local BGM_VOLUME = 0.35
local BGM_FADE = 2
local BGM_ENTRANCE_RANGE = 20 -- jarak dari mulut goa yang dianggap area entrance

local bgmSounds = {}
for key, id in pairs(BGM_IDS) do
	local s = Instance.new("Sound")
	s.Name = "BGM_" .. key
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.Parent = game:GetService("SoundService")
	bgmSounds[key] = s
end
local bgmCurrent = nil
local function setBGM(key: string)
	if bgmCurrent == key or not bgmSounds[key] then return end
	bgmCurrent = key
	for k, s in pairs(bgmSounds) do
		if k == key then
			if not s.IsPlaying then s:Play() end
			TweenService:Create(s, TweenInfo.new(BGM_FADE), { Volume = BGM_VOLUME }):Play()
		else
			TweenService:Create(s, TweenInfo.new(BGM_FADE), { Volume = 0 }):Play()
			task.delay(BGM_FADE + 0.2, function()
				if bgmCurrent ~= k then s:Stop() end
			end)
		end
	end
end
setBGM("base")

-- ID animasi tubuh saat mengayunkan pedang (mudah diganti; rig dipilih otomatis R6/R15)
local SWING_ANIM_IDS = {
	R6 = { slash = 129967390, lunge = 129967476 },
	R15 = { slash = 522635514, lunge = 522638767 },
}

local function playSfx(soundId: string, parent: Instance?, volume: number?, speed: number?)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume or 0.6
	if speed then s.PlaybackSpeed = speed end
	s.Parent = parent or workspace
	s:Play()
	Debris:AddItem(s, 4)
end

local State = {
	gold = 0,
	bestDepth = 0,
	upgrades = { Weapon = 1, Armor = 1, Backpack = 1, Lantern = 1, PlotStorage = 1, Sharpness = 1 },
	backpackCount = 0,
	backpackMax = 5,
	backpackValue = 0,
	plotCount = 0,
	plotMax = 12,
	plotValue = 0,
	daily = { stats = {}, claimed = {} },
	currentDepth = 0,
}

local oldGui = playerGui:FindFirstChild("AbyssalHUD")
if oldGui then oldGui:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AbyssalHUD"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local function round(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = inst
	return c
end

local function stroke(inst, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(70, 80, 105)
	s.Thickness = thickness or 1.5
	s.Parent = inst
	return s
end

local function clampSize(inst, minW, minH, maxW, maxH)
	local c = Instance.new("UISizeConstraint")
	c.MinSize = Vector2.new(minW, minH)
	c.MaxSize = Vector2.new(maxW, maxH)
	c.Parent = inst
	return c
end

-- 1. TOP CENTER: DEPTH METER (Responsive, zero overlap)
local depthFrame = Instance.new("Frame")
depthFrame.Name = "DepthMeter"
depthFrame.AnchorPoint = Vector2.new(0.5, 0)
depthFrame.Size = UDim2.new(0.35, 0, 0, 66)
depthFrame.Position = UDim2.new(0.5, 0, 0, 10)
depthFrame.BackgroundColor3 = Color3.fromRGB(18, 22, 32)
depthFrame.BackgroundTransparency = 0.12
depthFrame.Parent = screenGui
clampSize(depthFrame, 175, 56, 310, 74)
round(depthFrame, 12)
local depthStroke = stroke(depthFrame, Color3.fromRGB(80, 210, 255), 2)

local depthLabel = Instance.new("TextLabel")
depthLabel.Size = UDim2.new(1, -14, 0, 34)
depthLabel.Position = UDim2.new(0, 7, 0, 4)
depthLabel.BackgroundTransparency = 1
depthLabel.Text = "KEDALAMAN: 0 m"
depthLabel.TextColor3 = Color3.fromRGB(120, 235, 255)
depthLabel.Font = Enum.Font.GothamBold
depthLabel.TextScaled = true
depthLabel.Parent = depthFrame

local biomeLabel = Instance.new("TextLabel")
biomeLabel.Size = UDim2.new(1, -14, 0, 22)
biomeLabel.Position = UDim2.new(0, 7, 0, 40)
biomeLabel.BackgroundTransparency = 1
biomeLabel.Text = "Permukaan Hub  |  Rekor: 0 m"
biomeLabel.TextColor3 = Color3.fromRGB(205, 215, 235)
biomeLabel.Font = Enum.Font.Gotham
biomeLabel.TextScaled = true
biomeLabel.Parent = depthFrame

-- 2. TOP LEFT: PLAYER STATS & HP (Responsive, fits cleanly left of DepthMeter)
local statsFrame = Instance.new("Frame")
statsFrame.Name = "StatsPanel"
statsFrame.Size = UDim2.new(0.28, 0, 0, 128)
statsFrame.Position = UDim2.new(0, 10, 0, 10)
statsFrame.BackgroundColor3 = Color3.fromRGB(18, 22, 32)
statsFrame.BackgroundTransparency = 0.14
statsFrame.Parent = screenGui
clampSize(statsFrame, 155, 114, 250, 136)
round(statsFrame, 12)
stroke(statsFrame, Color3.fromRGB(65, 78, 105), 1.5)

local function makeStatRow(yPos, textColor, initialText)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, -16, 0, 22)
	l.Position = UDim2.new(0, 8, 0, yPos)
	l.BackgroundTransparency = 1
	l.Text = initialText
	l.TextColor3 = textColor
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = statsFrame
	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 15
	tc.Parent = l
	return l
end

local goldLbl = makeStatRow(8, Color3.fromRGB(255, 215, 75), "Gold: 0 G")
local bagLbl = makeStatRow(34, Color3.fromRGB(130, 235, 175), "Tas Goa: 0 / 5")
local plotLbl = makeStatRow(60, Color3.fromRGB(145, 200, 255), "Gudang Plot: 0 / 12")

local hpBg = Instance.new("Frame")
hpBg.Size = UDim2.new(1, -16, 0, 22)
hpBg.Position = UDim2.new(0, 8, 0, 92)
hpBg.BackgroundColor3 = Color3.fromRGB(35, 22, 26)
hpBg.Parent = statsFrame
round(hpBg, 8)

local hpFill = Instance.new("Frame")
hpFill.Size = UDim2.new(1, 0, 1, 0)
hpFill.BackgroundColor3 = Color3.fromRGB(225, 65, 75)
hpFill.Parent = hpBg
round(hpFill, 8)

local hpText = Instance.new("TextLabel")
hpText.Size = UDim2.new(1, 0, 1, 0)
hpText.BackgroundTransparency = 1
hpText.Text = "HP: 100 / 100"
hpText.TextColor3 = Color3.fromRGB(255, 255, 255)
hpText.Font = Enum.Font.GothamBold
hpText.TextSize = 12
hpText.ZIndex = 2
hpText.Parent = hpBg

-- 3. LEFT SIDE ACTION BUTTONS
local btnCol = Instance.new("Frame")
btnCol.Size = UDim2.new(0.22, 0, 0, 276)
btnCol.Position = UDim2.new(0, 10, 0, 148)
btnCol.BackgroundTransparency = 1
btnCol.Parent = screenGui
clampSize(btnCol, 120, 276, 168, 276)

local function makeSideBtn(yPos, text, bgColor)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 36)
	b.Position = UDim2.new(0, 0, 0, yPos)
	b.BackgroundColor3 = bgColor
	b.Text = text
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.Parent = btnCol
	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 14
	tc.Parent = b
	round(b, 9)
	stroke(b, Color3.fromRGB(255, 255, 255), 1)
	b.MouseButton1Click:Connect(function()
		playSfx(SFX.button, nil, 0.3)
	end)
	return b
end

-- Tujuh tombol di plot/hub; di goa hanya "Tas" yang tampil (lihat applyLocationUI)
local btnTas = makeSideBtn(0, "Tas", Color3.fromRGB(45, 115, 210))
local btnGudang = makeSideBtn(40, "Gudang", Color3.fromRGB(60, 140, 120))
local btnJual = makeSideBtn(80, "Jual", Color3.fromRGB(190, 140, 45))
local btnUpgrade = makeSideBtn(120, "Upgrade Gear", Color3.fromRGB(45, 115, 210))
local btnReturn = makeSideBtn(160, "Pulang ke Plot", Color3.fromRGB(45, 155, 100))
local btnQuest = makeSideBtn(200, "Daily Quest", Color3.fromRGB(145, 85, 205))
local btnShop = makeSideBtn(240, "Toko Robux", Color3.fromRGB(70, 160, 90))

-- 4. TOAST NOTIFICATION
local toastLbl = Instance.new("TextLabel")
toastLbl.Name = "Toast"
toastLbl.AnchorPoint = Vector2.new(0.5, 1)
toastLbl.Size = UDim2.new(0.7, 0, 0, 42)
toastLbl.Position = UDim2.new(0.5, 0, 1, -80)
toastLbl.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
toastLbl.BackgroundTransparency = 0.1
toastLbl.Text = ""
toastLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
toastLbl.Font = Enum.Font.GothamBold
toastLbl.TextScaled = true
toastLbl.Visible = false
toastLbl.Parent = screenGui
clampSize(toastLbl, 240, 36, 460, 48)
local toastTc = Instance.new("UITextSizeConstraint")
toastTc.MaxTextSize = 15
toastTc.Parent = toastLbl
round(toastLbl, 10)
local toastStroke = stroke(toastLbl, Color3.fromRGB(90, 185, 255), 2)

local toastToken = 0
local function showToast(msg, kind)
	toastToken += 1
	local myTok = toastToken
	toastLbl.Text = msg
	if kind == "Success" then
		toastStroke.Color = Color3.fromRGB(80, 235, 130)
	elseif kind == "Error" then
		toastStroke.Color = Color3.fromRGB(245, 80, 80)
	elseif kind == "Warn" then
		toastStroke.Color = Color3.fromRGB(255, 195, 65)
	else
		toastStroke.Color = Color3.fromRGB(90, 195, 255)
	end
	toastLbl.Visible = true
	task.delay(3.5, function()
		if toastToken == myTok then
			toastLbl.Visible = false
		end
	end)
end

-- 5. UPGRADE MODAL
local upgradeModal = Instance.new("Frame")
upgradeModal.Name = "UpgradeModal"
upgradeModal.AnchorPoint = Vector2.new(0.5, 0.5)
upgradeModal.Size = UDim2.new(0.86, 0, 0.78, 0)
upgradeModal.Position = UDim2.new(0.5, 0, 0.5, 0)
upgradeModal.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
upgradeModal.Visible = false
upgradeModal.ZIndex = 10
upgradeModal.Parent = screenGui
clampSize(upgradeModal, 300, 260, 520, 420)
round(upgradeModal, 14)
stroke(upgradeModal, Color3.fromRGB(80, 155, 255), 2)

local upTitle = Instance.new("TextLabel")
upTitle.Size = UDim2.new(1, -60, 0, 42)
upTitle.Position = UDim2.new(0, 16, 0, 6)
upTitle.BackgroundTransparency = 1
upTitle.Text = "BENGKEL UPGRADE TANPA BATAS"
upTitle.TextColor3 = Color3.fromRGB(115, 200, 255)
upTitle.Font = Enum.Font.GothamBold
upTitle.TextSize = 17
upTitle.TextXAlignment = Enum.TextXAlignment.Left
upTitle.ZIndex = 11
upTitle.Parent = upgradeModal

local upClose = Instance.new("TextButton")
upClose.Size = UDim2.new(0, 34, 0, 34)
upClose.Position = UDim2.new(1, -44, 0, 10)
upClose.BackgroundColor3 = Color3.fromRGB(190, 55, 65)
upClose.Text = "X"
upClose.TextColor3 = Color3.fromRGB(255, 255, 255)
upClose.Font = Enum.Font.GothamBold
upClose.TextSize = 16
upClose.ZIndex = 11
upClose.Parent = upgradeModal
round(upClose, 8)
upClose.MouseButton1Click:Connect(function()
	upgradeModal.Visible = false
end)

local upList = Instance.new("ScrollingFrame")
upList.Size = UDim2.new(1, -24, 1, -62)
upList.Position = UDim2.new(0, 12, 0, 52)
upList.BackgroundTransparency = 1
upList.CanvasSize = UDim2.new(0, 0, 0, 500)
upList.ScrollBarThickness = 6
upList.ZIndex = 11
upList.Parent = upgradeModal

local upLayout = Instance.new("UIListLayout")
upLayout.Padding = UDim.new(0, 10)
upLayout.Parent = upList

local upgradeCards = {}
local orderedKeys = {"Weapon", "Sharpness", "Armor", "Backpack", "Lantern", "PlotStorage"}
for _, key in ipairs(orderedKeys) do
	local info = GameConfig.UpgradeTypes[key]
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -10, 0, 72)
	card.BackgroundColor3 = Color3.fromRGB(30, 36, 52)
	card.ZIndex = 12
	card.Parent = upList
	round(card, 10)

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Name = "Title"
	nameLbl.Size = UDim2.new(0.65, 0, 0, 24)
	nameLbl.Position = UDim2.new(0, 12, 0, 6)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Text = info.title .. " (Lv.1)"
	nameLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 15
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.ZIndex = 13
	nameLbl.Parent = card

	local statLbl = Instance.new("TextLabel")
	statLbl.Name = "Stat"
	statLbl.Size = UDim2.new(0.65, 0, 0, 36)
	statLbl.Position = UDim2.new(0, 12, 0, 30)
	statLbl.BackgroundTransparency = 1
	statLbl.Text = info.desc
	statLbl.TextColor3 = Color3.fromRGB(175, 210, 255)
	statLbl.Font = Enum.Font.Gotham
	statLbl.TextSize = 13
	statLbl.TextWrapped = true
	statLbl.TextXAlignment = Enum.TextXAlignment.Left
	statLbl.ZIndex = 13
	statLbl.Parent = card

	local buyBtn = Instance.new("TextButton")
	buyBtn.Name = "BuyBtn"
	buyBtn.Size = UDim2.new(0.3, -12, 0, 44)
	buyBtn.Position = UDim2.new(0.7, 0, 0.5, -22)
	buyBtn.BackgroundColor3 = Color3.fromRGB(45, 175, 95)
	buyBtn.Text = "40 G"
	buyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	buyBtn.Font = Enum.Font.GothamBold
	buyBtn.TextSize = 13
	buyBtn.ZIndex = 13
	buyBtn.Parent = card
	round(buyBtn, 8)

	buyBtn.MouseButton1Click:Connect(function()
		Remotes.BuyUpgrade:FireServer(key)
	end)

	upgradeCards[key] = { card = card, title = nameLbl, stat = statLbl, btn = buyBtn }
end

-- 6. DAILY QUEST MODAL
local questModal = Instance.new("Frame")
questModal.Name = "QuestModal"
questModal.AnchorPoint = Vector2.new(0.5, 0.5)
questModal.Size = UDim2.new(0.86, 0, 0.75, 0)
questModal.Position = UDim2.new(0.5, 0, 0.5, 0)
questModal.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
questModal.Visible = false
questModal.ZIndex = 10
questModal.Parent = screenGui
clampSize(questModal, 300, 250, 500, 380)
round(questModal, 14)
stroke(questModal, Color3.fromRGB(175, 105, 255), 2)

local qTitle = Instance.new("TextLabel")
qTitle.Size = UDim2.new(1, -60, 0, 42)
qTitle.Position = UDim2.new(0, 16, 0, 6)
qTitle.BackgroundTransparency = 1
qTitle.Text = "DAILY QUEST HARIAN"
qTitle.TextColor3 = Color3.fromRGB(210, 155, 255)
qTitle.Font = Enum.Font.GothamBold
qTitle.TextSize = 17
qTitle.TextXAlignment = Enum.TextXAlignment.Left
qTitle.ZIndex = 11
qTitle.Parent = questModal

local qClose = Instance.new("TextButton")
qClose.Size = UDim2.new(0, 34, 0, 34)
qClose.Position = UDim2.new(1, -44, 0, 10)
qClose.BackgroundColor3 = Color3.fromRGB(190, 55, 65)
qClose.Text = "X"
qClose.TextColor3 = Color3.fromRGB(255, 255, 255)
qClose.Font = Enum.Font.GothamBold
qClose.TextSize = 16
qClose.ZIndex = 11
qClose.Parent = questModal
round(qClose, 8)
qClose.MouseButton1Click:Connect(function()
	questModal.Visible = false
end)

local qList = Instance.new("ScrollingFrame")
qList.Size = UDim2.new(1, -24, 1, -62)
qList.Position = UDim2.new(0, 12, 0, 52)
qList.BackgroundTransparency = 1
qList.CanvasSize = UDim2.new(0, 0, 0, 340)
qList.ScrollBarThickness = 6
qList.ZIndex = 11
qList.Parent = questModal

local qLayout = Instance.new("UIListLayout")
qLayout.Padding = UDim.new(0, 10)
qLayout.Parent = qList

local questCards = {}
for _, tmpl in ipairs(GameConfig.DailyQuestTemplates) do
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -10, 0, 72)
	card.BackgroundColor3 = Color3.fromRGB(30, 36, 52)
	card.ZIndex = 12
	card.Parent = qList
	round(card, 10)

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(0.68, 0, 0, 24)
	tLbl.Position = UDim2.new(0, 12, 0, 6)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = tmpl.title
	tLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 15
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.ZIndex = 13
	tLbl.Parent = card

	local pLbl = Instance.new("TextLabel")
	pLbl.Name = "Prog"
	pLbl.Size = UDim2.new(0.68, 0, 0, 34)
	pLbl.Position = UDim2.new(0, 12, 0, 32)
	pLbl.BackgroundTransparency = 1
	pLbl.Text = tmpl.desc .. " (0/" .. tmpl.target .. ")"
	pLbl.TextColor3 = Color3.fromRGB(205, 210, 230)
	pLbl.Font = Enum.Font.Gotham
	pLbl.TextSize = 13
	pLbl.TextWrapped = true
	pLbl.TextXAlignment = Enum.TextXAlignment.Left
	pLbl.ZIndex = 13
	pLbl.Parent = card

	local cBtn = Instance.new("TextButton")
	cBtn.Name = "ClaimBtn"
	cBtn.Size = UDim2.new(0.28, -12, 0, 44)
	cBtn.Position = UDim2.new(0.72, 0, 0.5, -22)
	cBtn.BackgroundColor3 = Color3.fromRGB(75, 80, 100)
	cBtn.Text = "0/" .. tmpl.target
	cBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	cBtn.Font = Enum.Font.GothamBold
	cBtn.TextSize = 13
	cBtn.ZIndex = 13
	cBtn.Parent = card
	round(cBtn, 8)

	cBtn.MouseButton1Click:Connect(function()
		Remotes.ClaimQuest:FireServer(tmpl.id)
	end)

	questCards[tmpl.id] = { tmpl = tmpl, prog = pLbl, btn = cBtn }
end

local function refreshUI()
	goldLbl.Text = "Gold: " .. GameConfig.FormatNumber(State.gold) .. " G"
	local bagFull = State.backpackCount >= State.backpackMax
	bagLbl.Text = string.format("Tas Goa: %d/%d (%s G)%s", State.backpackCount, State.backpackMax, GameConfig.FormatNumber(State.backpackValue), bagFull and " [PENUH!]" or "")
	bagLbl.TextColor3 = bagFull and Color3.fromRGB(255, 100, 100) or Color3.fromRGB(130, 235, 175)

	local plotFull = State.plotCount >= State.plotMax
	plotLbl.Text = string.format("Plot: %d/%d (%s G)%s", State.plotCount, State.plotMax, GameConfig.FormatNumber(State.plotValue), plotFull and " [PENUH!]" or "")
	plotLbl.TextColor3 = plotFull and Color3.fromRGB(255, 100, 100) or Color3.fromRGB(145, 200, 255)

	local d = State.currentDepth or 0
	depthLabel.Text = string.format("KEDALAMAN: %s m", GameConfig.FormatNumber(d))
	if d <= 0 then
		biomeLabel.Text = string.format("Permukaan Hub | Rekor: %s m", GameConfig.FormatNumber(State.bestDepth))
		depthLabel.TextColor3 = Color3.fromRGB(140, 230, 255)
		depthStroke.Color = Color3.fromRGB(90, 200, 255)
	else
		local biome = GameConfig.GetBiomeForDepth(d)
		biomeLabel.Text = string.format("%s | Rekor: %s m", biome.name, GameConfig.FormatNumber(State.bestDepth))
		depthLabel.TextColor3 = biome.accentColor
		depthStroke.Color = biome.accentColor
	end

	for key, ui in pairs(upgradeCards) do
		local info = GameConfig.UpgradeTypes[key]
		local lvl = State.upgrades[key] or 1
		local cost = GameConfig.GetUpgradeCost(key, lvl)
		ui.title.Text = string.format("%s (Lv.%d)", info.title, lvl)
		ui.stat.Text = string.format("Saat ini: %s\nBerikutnya: %s", GameConfig.GetStatSummary(key, lvl), GameConfig.GetStatSummary(key, lvl + 1))
		ui.btn.Text = "UPGRADE\n" .. GameConfig.FormatNumber(cost) .. " G"
		ui.btn.BackgroundColor3 = (State.gold >= cost) and Color3.fromRGB(45, 175, 95) or Color3.fromRGB(85, 90, 105)
	end

	local claimableCount = 0
	for id, ui in pairs(questCards) do
		local tmpl = ui.tmpl
		local prog = math.min(tmpl.target, (State.daily.stats and State.daily.stats[tmpl.statKey]) or 0)
		local claimed = State.daily.claimed and State.daily.claimed[id]
		local reward = math.floor(tmpl.rewardGold * (1 + ((State.upgrades.Weapon or 1) - 1) * 0.25))
		ui.prog.Text = string.format("%s (%d/%d) | +%s G", tmpl.desc, prog, tmpl.target, GameConfig.FormatNumber(reward))
		if claimed then
			ui.btn.Text = "SUDAH\nDIKLAIM"
			ui.btn.BackgroundColor3 = Color3.fromRGB(60, 65, 80)
		elseif prog >= tmpl.target then
			ui.btn.Text = "KLAIM\n+" .. GameConfig.FormatNumber(reward)
			ui.btn.BackgroundColor3 = Color3.fromRGB(55, 185, 105)
			claimableCount += 1
		else
			ui.btn.Text = string.format("%d / %d", prog, tmpl.target)
			ui.btn.BackgroundColor3 = Color3.fromRGB(85, 90, 110)
		end
	end
	btnQuest.Text = (claimableCount > 0) and ("Daily Quest (" .. claimableCount .. "!)") or "Daily Quest"
end

-- Handler tombol kiri dipasang di akhir skrip (setelah semua modal & closeOtherModals siap).

Remotes.SellSummaryUI.OnClientEvent:Connect(function(count, total)
	showToast(string.format("Terjual %d harta  +%s G", count or 0, GameConfig.FormatNumber(total or 0)), "Success")
end)

Remotes.SyncState.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then return end
	for k, v in pairs(payload) do
		State[k] = v
	end
	refreshUI()
end)

Remotes.OpenUpgradeUI.OnClientEvent:Connect(function()
	questModal.Visible = false
	upgradeModal.Visible = true
end)

Remotes.NotifyClient.OnClientEvent:Connect(function(msg, kind)
	showToast(msg, kind)
end)

Remotes.DamagePopup.OnClientEvent:Connect(function(worldPos, text, rgb)
	if not LOW_FX and type(text) == "string" and string.sub(text, 1, 1) == "-" then
		spawnHitSparks(worldPos)
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = worldPos
	p.Parent = workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 140, 0, 40)
	bb.AlwaysOnTop = true
	bb.Parent = p

	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = type(rgb) == "table" and Color3.new(rgb[1], rgb[2], rgb[3]) or Color3.fromRGB(255, 255, 255)
	l.TextStrokeTransparency = 0.2
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.Parent = bb

	local tween = TweenService:Create(p, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = worldPos + Vector3.new(0, 3.2, 0)
	})
	tween:Play()
	task.delay(0.75, function()
		p:Destroy()
	end)
end)

-- Pola tebasan (diputar relatif terhadap Grip asli): [1] diagonal, [2] tebasan balik, [3] finisher vertikal.
-- Setiap pola punya 4 fase: ancang-ancang -> tebas -> lanjut -> kembali.
local SWING_PATTERNS = {
	{
		wind = CFrame.Angles(math.rad(44), math.rad(-12), math.rad(-30)),
		strike = CFrame.Angles(math.rad(-54), math.rad(8), math.rad(40)),
		follow = CFrame.Angles(math.rad(-86), math.rad(12), math.rad(54)),
		t = { 0.07, 0.075, 0.05, 0.15 },
	},
	{
		wind = CFrame.Angles(math.rad(34), math.rad(10), math.rad(44)),
		strike = CFrame.Angles(math.rad(-58), math.rad(-8), math.rad(-46)),
		follow = CFrame.Angles(math.rad(-84), math.rad(-12), math.rad(-58)),
		t = { 0.07, 0.075, 0.05, 0.15 },
	},
	{
		wind = CFrame.Angles(math.rad(92), 0, 0),
		strike = CFrame.Angles(math.rad(-104), 0, math.rad(6)),
		follow = CFrame.Angles(math.rad(-132), 0, math.rad(10)),
		t = { 0.1, 0.085, 0.06, 0.18 },
	},
}

-- Lengkung cahaya tipis mengikuti arah tebasan (hanya di client, hemat & cepat hilang)
local function spawnSlashStreak(root, tint, heavy)
	if LOW_FX or not root then return end
	local folder = Instance.new("Folder")
	folder.Name = "SlashFX"
	folder.Parent = workspace
	local origin = root.CFrame * CFrame.new(0, 0.4, -0.8)
	local segs = heavy and 6 or 4
	for i = 1, segs do
		local frac = (i - 1) / math.max(1, segs - 1)
		local ang = math.rad(-70 + frac * 140)
		local p = Instance.new("Part")
		p.Name = "SlashSegment"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = tint
		p.Transparency = 0.45
		p.Size = Vector3.new(0.5, 1.35, 0.12)
		p.CFrame = origin * CFrame.Angles(0, 0, ang) * CFrame.new(0, 1.7, 0)
		p.Parent = folder
		TweenService:Create(p, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Transparency = 1,
			Size = Vector3.new(0.25, 1.9, 0.08),
		}):Play()
	end
	Debris:AddItem(folder, 0.22)
end

local swingTrackCache = setmetatable({}, { __mode = "k" })
-- Muat (sekali) track animasi ayunan untuk karakter saat ini; aman bila gagal.
local function getSwingTracks()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not animator then return nil end
	if swingTrackCache[animator] then return swingTrackCache[animator] end
	local rig = (char:FindFirstChild("UpperTorso") or char:FindFirstChild("LowerTorso")) and "R15" or "R6"
	local ids = SWING_ANIM_IDS[rig]
	local tracks = {}
	for key, id in pairs(ids) do
		local anim = Instance.new("Animation")
		anim.AnimationId = "rbxassetid://" .. id
		local ok, track = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		if ok and track then
			track.Priority = Enum.AnimationPriority.Action
			tracks[key] = track
		end
	end
	swingTrackCache[animator] = tracks
	return tracks
end

local hookedTools = setmetatable({}, { __mode = "k" })
local function hookWeaponTool(tool)
	if hookedTools[tool] then return end
	if not tool:IsA("Tool") or not tool:GetAttribute("IsDungeonWeapon") then return end
	hookedTools[tool] = true

	local baseGrip = tool.Grip
	local swinging = false
	local combo = 0
	local lastSwing = 0

	local trails, sparks = {}, {}
	for _, d in ipairs(tool:GetDescendants()) do
		if d:IsA("Trail") then
			table.insert(trails, d)
		elseif d:IsA("ParticleEmitter") then
			table.insert(sparks, d)
		end
	end

	local swipeTint = Color3.fromRGB(255, 255, 255)
	if trails[1] then
		swipeTint = trails[1].Color.Keypoints[1].Value
	end

	tool.Activated:Connect(function()
		if swinging then return end
		swinging = true
		playSfx(SFX.lunge, tool.Parent, 0.3, 0.95 + math.random() * 0.12)
		Remotes.AttackMonster:FireServer()

		-- Makin tinggi tier pedang, makin banyak variasi kombo: 1 -> 2 -> 3 tebasan
		local tier = tool:GetAttribute("WeaponTier") or 1
		local sharp = tool:GetAttribute("Sharpness") or 1
		-- Pedang yang makin terasah membuka variasi kombo lebih banyak
		local maxCombo = 1
		if tier >= 6 or sharp >= 12 then
			maxCombo = 3
		elseif tier >= 3 or sharp >= 5 then
			maxCombo = 2
		end
		local now = os.clock()
		if now - lastSwing > 0.9 then
			combo = 0
		end
		combo = (combo % maxCombo) + 1
		lastSwing = now

		local pattern = SWING_PATTERNS[combo]
		local tWind, tStrike, tFollow, tRecover = pattern.t[1], pattern.t[2], pattern.t[3], pattern.t[4]

		-- Ayunan lengan bawaan Roblox (animasi "toolslash" dari skrip Animate)
		local tag = Instance.new("StringValue")
		tag.Name = "toolanim"
		tag.Value = "Slash"
		tag.Parent = tool

		-- 1) Ancang-ancang: bilah ditarik ke belakang
		TweenService:Create(tool, TweenInfo.new(tWind, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Grip = baseGrip * pattern.wind,
		}):Play()

		-- 2) Tebasan: bilah menyabet cepat, jejak & percikan menyala
		task.delay(tWind, function()
			if not tool.Parent then return end
			playSfx(SFX.swing, tool.Parent, 0.55, 0.96 + math.random() * 0.1)
			-- Animasi TUBUH ikut mengayun (lengan/torso), bukan hanya pedangnya
			local tracks = getSwingTracks()
			local animKey = (combo == maxCombo and maxCombo > 1) and "lunge" or "slash"
			local track = tracks and tracks[animKey]
			if track then
				track:Play(0.08, 1, 1.05)
				task.delay(tStrike + tFollow, function()
					if track.IsPlaying then
						track:Stop(0.15)
					end
				end)
			end
			TweenService:Create(tool, TweenInfo.new(tStrike, Enum.EasingStyle.Quart, Enum.EasingDirection.In), {
				Grip = baseGrip * pattern.strike,
			}):Play()
			for _, tr in ipairs(trails) do
				tr.Enabled = true
			end
			if not LOW_FX then
				local char = tool.Parent
				spawnSlashStreak(char:FindFirstChild("HumanoidRootPart"), swipeTint, combo == 3)
				if tier >= 4 then
					local cam = workspace.CurrentCamera
					if cam then
						local fov = cam.FieldOfView
						TweenService:Create(cam, TweenInfo.new(0.06), { FieldOfView = fov + 3 }):Play()
						task.delay(0.08, function()
							if cam then
								TweenService:Create(cam, TweenInfo.new(0.22), { FieldOfView = fov }):Play()
							end
						end)
					end
				end
			end
			if tier >= 3 then
				for _, sp in ipairs(sparks) do
					if not LOW_FX then
						sp:Emit(combo == 3 and 14 or 8)
					end
				end
			end
		end)

		-- 3) Lanjutan ayunan: bilah sedikit melanjutkan gerak (lebih hidup)
		task.delay(tWind + tStrike, function()
			if tool.Parent then
				TweenService:Create(tool, TweenInfo.new(tFollow, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Grip = baseGrip * pattern.follow,
				}):Play()
			end
			for _, tr in ipairs(trails) do
				tr.Enabled = false
			end
		end)

		-- 4) Kembali ke posisi siap
		task.delay(tWind + tStrike + tFollow, function()
			if tool.Parent then
				TweenService:Create(tool, TweenInfo.new(tRecover, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Grip = baseGrip,
				}):Play()
			end
			task.delay(tRecover, function()
				swinging = false
				tool.Grip = baseGrip
			end)
		end)
	end)
end

local function monitorCharacter(char)
	char.ChildAdded:Connect(hookWeaponTool)
	for _, ch in ipairs(char:GetChildren()) do
		hookWeaponTool(ch)
	end
end

if player.Character then
	monitorCharacter(player.Character)
end
player.CharacterAdded:Connect(monitorCharacter)

local bp = player:WaitForChild("Backpack")
bp.ChildAdded:Connect(hookWeaponTool)
for _, ch in ipairs(bp:GetChildren()) do
	hookWeaponTool(ch)
end

-- Diumumkan dulu; implementasi lengkapnya dipasang di akhir skrip setelah semua modal jadi.
local applyLocationUI = function() end

RunService.Heartbeat:Connect(function()
	local char = player.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if hum and hum.MaxHealth > 0 then
		hpFill.Size = UDim2.new(math.clamp(hum.Health / hum.MaxHealth, 0, 1), 0, 1, 0)
		hpText.Text = string.format("HP: %s / %s", GameConfig.FormatNumber(math.ceil(hum.Health)), GameConfig.FormatNumber(math.ceil(hum.MaxHealth)))
	end
	if root then
		local liveDepth = GameConfig.GetDepthFromZ(root.Position.Z)
		if liveDepth ~= State.currentDepth then
			State.currentDepth = liveDepth
			if liveDepth > State.bestDepth then
				State.bestDepth = liveDepth
			end
			refreshUI()
		end
		-- Deteksi goa: di goa hanya tombol "Tas" yang tampil
		local inCave = root.Position.Z < GameConfig.CAVE_START_Z
		if inCave ~= State.inCave then
			State.inCave = inCave
			applyLocationUI()
		end
		-- Musik latar: Base/Hub vs Entrance/Goa (crossfade halus)
		setBGM(root.Position.Z < GameConfig.CAVE_START_Z + BGM_ENTRANCE_RANGE and "entrance" or "base")
	end
end)

-- ============================================================
-- SPRINT: tahan Shift untuk berlari (halus, tanpa ganti animasi)
-- ============================================================
local sprintHeld = false
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		sprintHeld = true
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		sprintHeld = false
	end
end)

RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end
	-- Kunci total saat mengasah: WalkSpeed & JumpPower dipaksa 0 (jangan dilawan lerp sprint)
	if char:GetAttribute("Sharpening") == true then
		hum.WalkSpeed = 0
		if hum.UseJumpPower then
			hum.JumpPower = 0
		end
		return
	end
	local lantern = (State.upgrades and State.upgrades.Lantern) or 1
	local base = GameConfig.GetWalkSpeed(lantern)
	local target = base
	if sprintHeld and hum.MoveDirection.Magnitude > 0.05 and char:GetAttribute("Sharpening") ~= true then
		target = base * 1.6
	end
	hum.WalkSpeed = hum.WalkSpeed + (target - hum.WalkSpeed) * math.min(1, dt * 7)
end)

refreshUI()
-- ============================================================
-- 7. INVENTORY / SELL / STATION UI (Tas, Gudang, Jual, Batu Asah)
-- ============================================================
State.backpack = State.backpack or {}
State.plotStorage = State.plotStorage or {}
State.stationLevel = State.stationLevel or 1
State.weaponTier = State.weaponTier or 1
State.sharpCap = State.sharpCap or GameConfig.GetSharpnessCap(State.stationLevel)

local TIER_COLORS = {}
for _, tier in ipairs(GameConfig.LootTiers) do
	TIER_COLORS[tier.id] = tier.color
end

local function uiTierColor(tierId)
	return TIER_COLORS[tierId] or Color3.fromRGB(180, 190, 205)
end

local function uiItemColor(item)
	if type(item.color) == "table" and #item.color >= 3 then
		return Color3.new(item.color[1], item.color[2], item.color[3])
	end
	return uiTierColor(item.tierId)
end

local function uiSourceLabel(source)
	return (source == "backpack") and "TAS" or "GUDANG"
end

local function uiItemList(source)
	return (source == "backpack") and State.backpack or State.plotStorage
end

local function uiPanel(name, accent)
	local p = Instance.new("Frame")
	p.Name = name
	p.AnchorPoint = Vector2.new(0.5, 0.5)
	p.Size = UDim2.new(0.92, 0, 0.86, 0)
	p.Position = UDim2.new(0.5, 0, 0.5, 0)
	p.BackgroundColor3 = Color3.fromRGB(17, 21, 30)
	p.BackgroundTransparency = 0.03
	p.Visible = false
	p.ZIndex = 20
	p.Parent = screenGui
	clampSize(p, 320, 320, 700, 640)
	round(p, 14)
	stroke(p, accent, 2)
	return p
end

local function uiHeader(panel, text, accent)
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, -120, 0, 34)
	t.Position = UDim2.new(0, 16, 0, 8)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextColor3 = accent
	t.Font = Enum.Font.GothamBold
	t.TextSize = 17
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.ZIndex = 21
	t.Parent = panel

	local close = Instance.new("TextButton")
	close.Size = UDim2.new(0, 32, 0, 32)
	close.Position = UDim2.new(1, -42, 0, 9)
	close.BackgroundColor3 = Color3.fromRGB(190, 55, 65)
	close.Text = "X"
	close.TextColor3 = Color3.fromRGB(255, 255, 255)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 15
	close.ZIndex = 21
	close.Parent = panel
	round(close, 8)
	close.MouseButton1Click:Connect(function()
		panel.Visible = false
	end)
	return t
end

local function uiTab(panel, text, x, width, accent)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(width, 0, 0, 30)
	b.Position = UDim2.new(x, 0, 0, 48)
	b.BackgroundColor3 = Color3.fromRGB(38, 45, 62)
	b.Text = text
	b.TextColor3 = Color3.fromRGB(220, 230, 245)
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.ZIndex = 21
	b.Parent = panel
	round(b, 8)
	stroke(b, Color3.fromRGB(70, 82, 105), 1)
	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 13
	tc.Parent = b
	return b
end

local function uiButton(parent, text, x, y, w, h, color)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(w, 0, 0, h)
	b.Position = UDim2.new(x, 0, y, 0)
	b.BackgroundColor3 = color
	b.Text = text
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.ZIndex = 22
	b.Parent = parent
	round(b, 8)
	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 13
	tc.Parent = b
	return b
end

local function uiLabel(parent, text, x, y, w, h, color, size, align)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(w, 0, 0, h)
	l.Position = UDim2.new(x, 0, 0, y)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = color or Color3.fromRGB(220, 230, 245)
	l.Font = Enum.Font.Gotham
	l.TextSize = size or 13
	l.TextWrapped = true
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.ZIndex = 22
	l.Parent = parent
	return l
end

local function uiList(parent, yOffset, bottomOffset)
	local s = Instance.new("ScrollingFrame")
	s.Size = UDim2.new(1, -24, 1, -(yOffset + bottomOffset))
	s.Position = UDim2.new(0, 12, 0, yOffset)
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 6
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new(0, 0, 0, 0)
	s.ZIndex = 21
	s.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.Parent = s
	return s
end

-- Kartu item dipakai di inventory dan pedagang.
local function uiRenderItems(listFrame, source, selected, onChanged)
	for _, c in ipairs(listFrame:GetChildren()) do
		if not c:IsA("UIListLayout") then c:Destroy() end
	end
	local items = {}
	for _, it in ipairs(uiItemList(source)) do
		table.insert(items, it)
	end
	table.sort(items, function(a, b)
		if (a.value or 0) ~= (b.value or 0) then return (a.value or 0) > (b.value or 0) end
		return (a.depth or 0) > (b.depth or 0)
	end)

	if #items == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, -8, 0, 48)
		empty.BackgroundTransparency = 1
		empty.Text = "Belum ada item di " .. uiSourceLabel(source) .. "."
		empty.TextColor3 = Color3.fromRGB(160, 170, 190)
		empty.Font = Enum.Font.Gotham
		empty.TextSize = 14
		empty.ZIndex = 22
		empty.Parent = listFrame
		return
	end

	for _, item in ipairs(items) do
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -8, 0, 78)
		card.BackgroundColor3 = Color3.fromRGB(27, 33, 47)
		card.ZIndex = 22
		card.Parent = listFrame
		round(card, 9)
		stroke(card, uiTierColor(item.tierId), 1.5)

		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(0, 5, 1, -10)
		bar.Position = UDim2.new(0, 4, 0, 5)
		bar.BackgroundColor3 = uiItemColor(item)
		bar.BorderSizePixel = 0
		bar.ZIndex = 23
		bar.Parent = card
		round(bar, 3)

		local check = Instance.new("TextButton")
		check.Size = UDim2.new(0, 26, 0, 26)
		check.Position = UDim2.new(0, 14, 0.5, -13)
		check.BackgroundColor3 = selected[item.uid] and Color3.fromRGB(70, 180, 110) or Color3.fromRGB(45, 52, 70)
		check.Text = selected[item.uid] and "✓" or ""
		check.TextColor3 = Color3.fromRGB(255, 255, 255)
		check.Font = Enum.Font.GothamBold
		check.TextSize = 16
		check.ZIndex = 23
		check.Parent = card
		round(check, 6)

		local nameBtn = Instance.new("TextButton")
		nameBtn.Size = UDim2.new(1, -128, 0, 22)
		nameBtn.Position = UDim2.new(0, 48, 0, 3)
		nameBtn.BackgroundTransparency = 1
		nameBtn.Text = item.name or "Harta"
		nameBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		nameBtn.Font = Enum.Font.GothamBold
		nameBtn.TextSize = 14
		nameBtn.TextXAlignment = Enum.TextXAlignment.Left
		nameBtn.TextTruncate = Enum.TextTruncate.AtEnd
		nameBtn.ZIndex = 23
		nameBtn.Parent = card

		local enLbl = uiLabel(card, item.nameEn or "", 0, 23, 1, 16, Color3.fromRGB(150, 165, 192), 11)
		enLbl.Position = UDim2.new(0, 48, 0, 23)
		enLbl.Size = UDim2.new(1, -128, 0, 16)
		enLbl.TextWrapped = false
		enLbl.TextTruncate = Enum.TextTruncate.AtEnd
		enLbl.ZIndex = 23

		local loreLbl = uiLabel(card, item.lore or "", 0, 39, 1, 17, Color3.fromRGB(132, 145, 170), 10)
		loreLbl.Position = UDim2.new(0, 48, 0, 39)
		loreLbl.Size = UDim2.new(1, -128, 0, 17)
		loreLbl.TextWrapped = false
		loreLbl.TextTruncate = Enum.TextTruncate.AtEnd
		loreLbl.ZIndex = 23

		local sub = uiLabel(card, string.format("%s | %dm | %s G", item.tierDisplay or uiSourceLabel(item.tierId), math.floor(item.depth or 0), GameConfig.FormatNumber(item.value or 0)), 0, 57, 1, 18, Color3.fromRGB(178, 194, 220), 11)
		sub.Position = UDim2.new(0, 48, 0, 57)
		sub.Size = UDim2.new(1, -128, 0, 18)
		sub.TextWrapped = false
		sub.ZIndex = 23

		local fav = Instance.new("TextButton")
		fav.Size = UDim2.new(0, 30, 0, 30)
		fav.Position = UDim2.new(1, -38, 0.5, -15)
		fav.BackgroundColor3 = Color3.fromRGB(38, 44, 60)
		fav.Text = item.favorite and "★" or "☆"
		fav.TextColor3 = item.favorite and Color3.fromRGB(255, 210, 80) or Color3.fromRGB(160, 170, 190)
		fav.Font = Enum.Font.GothamBold
		fav.TextSize = 17
		fav.ZIndex = 23
		fav.Parent = card
		round(fav, 6)

		local function toggle()
			if type(item.uid) ~= "string" or item.uid == "" then return end
			if selected[item.uid] then
				selected[item.uid] = nil
			else
				selected[item.uid] = true
			end
			check.Text = selected[item.uid] and "✓" or ""
			check.BackgroundColor3 = selected[item.uid] and Color3.fromRGB(70, 180, 110) or Color3.fromRGB(45, 52, 70)
			onChanged()
		end

		check.MouseButton1Click:Connect(toggle)
		nameBtn.MouseButton1Click:Connect(toggle)
		fav.MouseButton1Click:Connect(function()
			if type(item.uid) ~= "string" or item.uid == "" then return end
			Remotes.InventoryTransfer:FireServer("favorite", source, { item.uid })
			item.favorite = not item.favorite
			fav.Text = item.favorite and "★" or "☆"
			fav.TextColor3 = item.favorite and Color3.fromRGB(255, 210, 80) or Color3.fromRGB(160, 170, 190)
		end)
	end
end

local function uiSelectedUids(selected)
	local out = {}
	for uid, on in pairs(selected) do
		if on then table.insert(out, uid) end
	end
	return out
end

-- ============================================================
-- INVENTORY MODAL
-- ============================================================
local invModal = uiPanel("InventoryModal", Color3.fromRGB(80, 200, 255))
uiHeader(invModal, "GUDANG & TAS", Color3.fromRGB(115, 210, 255))
local invGold = uiLabel(invModal, "Gold: 0 G", 0.3, 12, 0.6, 24, Color3.fromRGB(255, 215, 75), 14, Enum.TextXAlignment.Right)
invGold.ZIndex = 21
local invTabBag = uiTab(invModal, "TAS", 0.03, 0.22, Color3.fromRGB(80, 200, 255))
local invTabStore = uiTab(invModal, "GUDANG", 0.27, 0.22, Color3.fromRGB(80, 200, 255))
local invList = uiList(invModal, 86, 72)
local invInfo = uiLabel(invModal, "", 0.03, 1, 0.94, 18, Color3.fromRGB(160, 175, 200), 11)
invInfo.Position = UDim2.new(0, 12, 1, -66)
invInfo.Size = UDim2.new(1, -24, 0, 18)
local invMoveAll = uiButton(invModal, "SIMPAN SEMUA", 0.03, 0, 0.3, 40, Color3.fromRGB(45, 150, 100))
invMoveAll.Position = UDim2.new(0.03, 0, 1, -44)
local invMoveSel = uiButton(invModal, "SIMPAN TERPILIH", 0.35, 0, 0.3, 40, Color3.fromRGB(55, 120, 190))
invMoveSel.Position = UDim2.new(0.35, 0, 1, -44)
local invSell = uiButton(invModal, "JUAL TAS", 0.67, 0, 0.3, 40, Color3.fromRGB(190, 140, 45))
invSell.Position = UDim2.new(0.67, 0, 1, -44)

-- Mode panel: "info" (tombol HUD, tampilan saja) atau "transfer" (panel Simpan/Ambil dari pedestal)
local invMode = "info"
local function invApplyMode()
	local transfer = invMode == "transfer"
	invMoveAll.Visible = transfer
	invMoveSel.Visible = transfer
	invSell.Visible = transfer
end

local invSource = "backpack"
local invSelected = {}

local function invUpdateFooter()
	local n = #uiSelectedUids(invSelected)
	invMoveSel.Text = (invSource == "backpack" and "SIMPAN" or "AMBIL") .. " TERPILIH (" .. n .. ")"
	invMoveSel.BackgroundColor3 = (n > 0) and Color3.fromRGB(55, 140, 210) or Color3.fromRGB(70, 78, 95)
	invMoveAll.Text = (invSource == "backpack" and "SIMPAN SEMUA" or "AMBIL SEMUA")
	invMoveAll.BackgroundColor3 = (invSource == "backpack") and Color3.fromRGB(45, 150, 100) or Color3.fromRGB(55, 120, 190)
	invSell.Text = (invSource == "backpack") and "JUAL TAS" or "JUAL GUDANG"
	invSell.BackgroundColor3 = Color3.fromRGB(190, 140, 45)
end

local function refreshInventory()
	if not invModal.Visible then return end
	invGold.Text = "Gold: " .. GameConfig.FormatNumber(State.gold) .. " G"
	invTabBag.Text = string.format("TAS %d/%d", #State.backpack, State.backpackMax or 5)
	invTabStore.Text = string.format("GUDANG %d/%d", #State.plotStorage, State.plotMax or 12)
	invTabBag.BackgroundColor3 = (invSource == "backpack") and Color3.fromRGB(45, 110, 175) or Color3.fromRGB(38, 45, 62)
	invTabStore.BackgroundColor3 = (invSource == "storage") and Color3.fromRGB(45, 110, 175) or Color3.fromRGB(38, 45, 62)
	invInfo.Text = string.format("Total nilai %s: %s G  |  item ★ tidak ikut 'Semua'", uiSourceLabel(invSource), GameConfig.FormatNumber(
		(function()
			local v = 0
			for _, it in ipairs(uiItemList(invSource)) do v += (it.value or 0) end
			return v
		end)()
	))
	uiRenderItems(invList, invSource, invSelected, invUpdateFooter)
	invUpdateFooter()
end

local function invSetSource(source)
	invSource = source
	invSelected = {}
	refreshInventory()
end

invTabBag.MouseButton1Click:Connect(function() invSetSource("backpack") end)
invTabStore.MouseButton1Click:Connect(function() invSetSource("storage") end)
invMoveAll.MouseButton1Click:Connect(function()
	Remotes.InventoryTransfer:FireServer("move", invSource, nil)
end)
invMoveSel.MouseButton1Click:Connect(function()
	local uids = uiSelectedUids(invSelected)
	if #uids == 0 then
		showToast("Pilih item dulu (kotak centang).", "Warn")
		return
	end
	Remotes.InventoryTransfer:FireServer("move", invSource, uids)
	invSelected = {}
	invUpdateFooter()
end)

-- ============================================================
-- SELL MODAL
-- ============================================================
local sellModal = uiPanel("SellModal", Color3.fromRGB(255, 190, 80))
uiHeader(sellModal, "PEDAGANG HARTA", Color3.fromRGB(255, 205, 95))
local sellGold = uiLabel(sellModal, "Gold: 0 G", 0.3, 12, 0.6, 24, Color3.fromRGB(255, 215, 75), 14, Enum.TextXAlignment.Right)
sellGold.ZIndex = 21
local sellTabBag = uiTab(sellModal, "TAS", 0.03, 0.22, Color3.fromRGB(255, 190, 80))
local sellTabStore = uiTab(sellModal, "GUDANG", 0.27, 0.22, Color3.fromRGB(255, 190, 80))
local sellList = uiList(sellModal, 86, 158)
local sellSource = "storage"
local sellSelected = {}
local pendingSell = nil

local sellConfirm = Instance.new("Frame")
sellConfirm.Size = UDim2.new(1, -24, 0, 54)
sellConfirm.Position = UDim2.new(0, 12, 1, -156)
sellConfirm.BackgroundColor3 = Color3.fromRGB(40, 34, 22)
sellConfirm.Visible = false
sellConfirm.ZIndex = 22
sellConfirm.Parent = sellModal
round(sellConfirm, 9)
stroke(sellConfirm, Color3.fromRGB(255, 195, 80), 1.5)

-- Konfirmasi jual: dua tombol berukuran sama (px tetap), sejajar, jarak jelas, aman di ukuran layar apa pun
local sellConfirmLbl = uiLabel(sellConfirm, "", 0, 4, 1, 44, Color3.fromRGB(255, 235, 190), 12)
sellConfirmLbl.Position = UDim2.new(0, 10, 0, 4)
sellConfirmLbl.Size = UDim2.new(1, -232, 0, 46)
local sellConfirmYes = uiButton(sellConfirm, "YA, JUAL", 0, 0, 0.16, 34, Color3.fromRGB(55, 175, 95))
sellConfirmYes.Size = UDim2.new(0, 96, 0, 34)
sellConfirmYes.Position = UDim2.new(1, -106, 0, 10)
local sellConfirmNo = uiButton(sellConfirm, "BATAL", 0, 0, 0.12, 34, Color3.fromRGB(120, 70, 70))
sellConfirmNo.Size = UDim2.new(0, 96, 0, 34)
sellConfirmNo.Position = UDim2.new(1, -212, 0, 10)

local sellBtnAll = uiButton(sellModal, "JUAL SEMUA", 0.02, 0, 0.235, 38, Color3.fromRGB(190, 140, 45))
sellBtnAll.Position = UDim2.new(0.02, 0, 1, -96)
local sellBtnSel = uiButton(sellModal, "JUAL TERPILIH", 0.26, 0, 0.235, 38, Color3.fromRGB(55, 140, 210))
sellBtnSel.Position = UDim2.new(0.26, 0, 1, -96)
local sellBtnBag = uiButton(sellModal, "JUAL TAS SAJA", 0.5, 0, 0.235, 38, Color3.fromRGB(60, 150, 105))
sellBtnBag.Position = UDim2.new(0.5, 0, 1, -96)
local sellBtnStore = uiButton(sellModal, "JUAL GUDANG SAJA", 0.74, 0, 0.235, 38, Color3.fromRGB(150, 105, 190))
sellBtnStore.Position = UDim2.new(0.74, 0, 1, -96)
local sellInfo = uiLabel(sellModal, "", 0.03, 1, 0.94, 16, Color3.fromRGB(165, 180, 200), 11)
sellInfo.Position = UDim2.new(0, 12, 1, -54)
sellInfo.Size = UDim2.new(1, -24, 0, 16)

local function sellUpdateFooter()
	local n = #uiSelectedUids(sellSelected)
	sellBtnSel.Text = "JUAL TERPILIH (" .. n .. ")"
	sellBtnSel.BackgroundColor3 = (n > 0) and Color3.fromRGB(55, 140, 210) or Color3.fromRGB(70, 78, 95)
	sellBtnAll.BackgroundColor3 = Color3.fromRGB(190, 140, 45)
	sellBtnBag.BackgroundColor3 = Color3.fromRGB(60, 150, 105)
	sellBtnStore.BackgroundColor3 = Color3.fromRGB(150, 105, 190)
end

local function refreshSell()
	if not sellModal.Visible then return end
	sellGold.Text = "Gold: " .. GameConfig.FormatNumber(State.gold) .. " G"
	sellTabBag.Text = string.format("TAS %d/%d", #State.backpack, State.backpackMax or 5)
	sellTabStore.Text = string.format("GUDANG %d/%d", #State.plotStorage, State.plotMax or 12)
	sellTabBag.BackgroundColor3 = (sellSource == "backpack") and Color3.fromRGB(150, 105, 45) or Color3.fromRGB(38, 45, 62)
	sellTabStore.BackgroundColor3 = (sellSource == "storage") and Color3.fromRGB(150, 105, 45) or Color3.fromRGB(38, 45, 62)
	local total = 0
	local count = 0
	for _, it in ipairs(uiItemList(sellSource)) do
		if not it.favorite then total += (it.value or 0); count += 1 end
	end
	sellInfo.Text = string.format("%s: %d item bisa dijual, total %s G (★ tidak ikut)", uiSourceLabel(sellSource), count, GameConfig.FormatNumber(total))
	uiRenderItems(sellList, sellSource, sellSelected, sellUpdateFooter)
	sellUpdateFooter()
end

local function sellSetSource(source)
	sellSource = source
	sellSelected = {}
	pendingSell = nil
	sellConfirm.Visible = false
	refreshSell()
end

local function sellAsk(source, uids, labelText)
	local list = uiItemList(source)
	local count = 0
	local total = 0
	if uids then
		local set = {}
		for _, uid in ipairs(uids) do set[uid] = true end
		for _, it in ipairs(list) do
			if set[it.uid] then count += 1; total += (it.value or 0) end
		end
	else
		for _, it in ipairs(list) do
			if not it.favorite then count += 1; total += (it.value or 0) end
		end
	end
	if count == 0 then
		showToast("Tidak ada item yang bisa dijual di " .. uiSourceLabel(source) .. ".", "Warn")
		return
	end
	pendingSell = { source = source, uids = uids }
	sellConfirmLbl.Text = string.format("Jual %d item dari %s seharga %s G?", count, uiSourceLabel(source), GameConfig.FormatNumber(total))
	sellConfirm.Visible = true
end

sellTabBag.MouseButton1Click:Connect(function() sellSetSource("backpack") end)
sellTabStore.MouseButton1Click:Connect(function() sellSetSource("storage") end)
sellBtnAll.MouseButton1Click:Connect(function() sellAsk(sellSource, nil, "semua") end)
sellBtnSel.MouseButton1Click:Connect(function()
	local uids = uiSelectedUids(sellSelected)
	if #uids == 0 then
		showToast("Pilih item dulu (kotak centang).", "Warn")
		return
	end
	sellAsk(sellSource, uids, "terpilih")
end)
sellBtnBag.MouseButton1Click:Connect(function() sellAsk("backpack", nil, "tas") end)
sellBtnStore.MouseButton1Click:Connect(function() sellAsk("storage", nil, "gudang") end)
sellConfirmNo.MouseButton1Click:Connect(function()
	pendingSell = nil
	sellConfirm.Visible = false
end)
sellConfirmYes.MouseButton1Click:Connect(function()
	if not pendingSell then return end
	Remotes.SellItems:FireServer(pendingSell.source, pendingSell.uids)
	sellSelected = {}
	pendingSell = nil
	sellConfirm.Visible = false
end)

-- ============================================================
-- STATION MODAL (Asah / Upgrade)
-- ============================================================
local stationModal = uiPanel("StationModal", Color3.fromRGB(255, 210, 110))
uiHeader(stationModal, "MENU BATU ASAH", Color3.fromRGB(255, 220, 130))
local stationTabAsah = uiTab(stationModal, "ASAH", 0.03, 0.3, Color3.fromRGB(255, 210, 110))
local stationTabUp = uiTab(stationModal, "UPGRADE", 0.36, 0.3, Color3.fromRGB(255, 210, 110))
local stationContent = Instance.new("Frame")
stationContent.Size = UDim2.new(1, -24, 1, -96)
stationContent.Position = UDim2.new(0, 12, 0, 84)
stationContent.BackgroundTransparency = 1
stationContent.ZIndex = 21
stationContent.Parent = stationModal

local stationTab = "Asah"
local sharpeningActive = false

local function stationClear()
	for _, c in ipairs(stationContent:GetChildren()) do
		c:Destroy()
	end
end

local function stationTitle(text, y, color)
	local l = uiLabel(stationContent, text, 0, y, 1, 28, color or Color3.fromRGB(255, 240, 200), 16)
	l.Font = Enum.Font.GothamBold
	return l
end

local function stationLine(text, y, color)
	return uiLabel(stationContent, text, 0, y, 1, 24, color or Color3.fromRGB(200, 212, 232), 13)
end

local function stationActionBtn(text, y, color, onClick)
	local b = uiButton(stationContent, text, 0, y, 1, 44, color)
	b.Position = UDim2.new(0, 0, 0, y)
	b.Size = UDim2.new(1, 0, 0, 44)
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function refreshStation()
	if not stationModal.Visible then return end
	stationClear()
	stationTabAsah.BackgroundColor3 = (stationTab == "Asah") and Color3.fromRGB(150, 110, 35) or Color3.fromRGB(38, 45, 62)
	stationTabUp.BackgroundColor3 = (stationTab == "Upgrade") and Color3.fromRGB(150, 110, 35) or Color3.fromRGB(38, 45, 62)

	local stationLevel = State.stationLevel or 1
	local info = GameConfig.GetStationInfo(stationLevel)
	local sharp = (State.upgrades and State.upgrades.Sharpness) or 1
	local cap = State.sharpCap or info.sharpCap

	if stationTab == "Asah" then
		stationTitle("Sharpness Lv." .. sharp .. " / " .. cap, 4)
		stationLine("Batu: " .. info.name .. " (Lv." .. stationLevel .. ")", 36, Color3.fromRGB(185, 220, 255))
		local cost = GameConfig.GetUpgradeCost("Sharpness", sharp)
		if sharp >= cap then
			stationLine("Cap asah tercapai. Upgrade Batu Asah dulu untuk menaikkan batas.", 64, Color3.fromRGB(255, 190, 120))
			stationLine("Biaya berikutnya tidak tersedia sampai batu di-upgrade.", 88, Color3.fromRGB(190, 200, 220))
		else
			stationLine(string.format("Biaya per 1,6 detik: %s G  |  Gold: %s G", GameConfig.FormatNumber(cost), GameConfig.FormatNumber(State.gold or 0)), 64)
			stationLine("Tekan E di dekat batu untuk mulai; tekan E lagi untuk berhenti.", 88, Color3.fromRGB(170, 210, 255))
		end
		if sharpeningActive then
			stationTitle("SEDANG MENGASAH...", 124, Color3.fromRGB(120, 255, 160))
		end
		stationActionBtn(sharpeningActive and "BERHENTI MENGASAH" or "MULAI MENGASAH", 160, sharpeningActive and Color3.fromRGB(190, 70, 70) or Color3.fromRGB(45, 165, 95), function()
			Remotes.ToggleSharpen:FireServer()
		end)
		return
	end

	-- Upgrade stasiun (hanya Gold)
	stationTitle(info.name .. " (Lv." .. stationLevel .. ")", 4)
	stationLine(string.format("Cap asah sekarang: Lv.%d", info.sharpCap), 36, Color3.fromRGB(185, 220, 255))
	local cost = GameConfig.GetStationUpgradeCost(stationLevel)
	if not cost then
		stationLine("Batu Asah sudah level maksimal (Lv." .. GameConfig.GetMaxStationLevel() .. ").", 70, Color3.fromRGB(255, 235, 150))
		return
	end
	local nextInfo = GameConfig.GetStationInfo(cost.targetLevel)
	local okGold = (State.gold or 0) >= cost.gold
	stationLine("Berikutnya: " .. nextInfo.name .. " (Lv." .. cost.targetLevel .. ")  |  Cap: Lv." .. nextInfo.sharpCap, 66, Color3.fromRGB(255, 225, 160))
	stationLine(string.format("%s Gold %s (punya %s)", okGold and "✔" or "✘", GameConfig.FormatNumber(cost.gold), GameConfig.FormatNumber(State.gold or 0)), 96, okGold and Color3.fromRGB(120, 235, 150) or Color3.fromRGB(255, 150, 150))
	stationLine("Upgrade hanya butuh Gold — bentuk batu asah ikut berubah tiap level.", 122, Color3.fromRGB(170, 210, 255))
	local canUp = okGold
	stationActionBtn(canUp and "UPGRADE BATU ASAH" or "GOLD TIDAK CUKUP", 166, canUp and Color3.fromRGB(55, 145, 210) or Color3.fromRGB(85, 90, 105), function()
		if canUp then
			Remotes.StationAction:FireServer("Upgrade")
		else
			showToast("Gold tidak cukup untuk upgrade Batu Asah.", "Warn")
		end
	end)
end

stationTabAsah.MouseButton1Click:Connect(function() stationTab = "Asah"; refreshStation() end)
stationTabUp.MouseButton1Click:Connect(function() stationTab = "Upgrade"; refreshStation() end)

-- ============================================================
-- OPEN / CLOSE HANDLERS
-- ============================================================
-- ============================================================
-- TOKO ROBUX (Top Up Gold & Gamepass) - lihat GameConfig.Monetization
-- ============================================================
local shopModal = Instance.new("Frame")
shopModal.Name = "ShopModal"
shopModal.AnchorPoint = Vector2.new(0.5, 0.5)
shopModal.Size = UDim2.new(0.8, 0, 0.7, 0)
shopModal.Position = UDim2.new(0.5, 0, 0.5, 0)
shopModal.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
shopModal.Visible = false
shopModal.ZIndex = 10
shopModal.Parent = screenGui
clampSize(shopModal, 300, 260, 500, 400)
round(shopModal, 14)
stroke(shopModal, Color3.fromRGB(90, 200, 130), 2)

local sTitle = Instance.new("TextLabel")
sTitle.Size = UDim2.new(1, -60, 0, 42)
sTitle.Position = UDim2.new(0, 16, 0, 6)
sTitle.BackgroundTransparency = 1
sTitle.Text = "TOKO GOLD (ROBUX)"
sTitle.TextColor3 = Color3.fromRGB(130, 235, 160)
sTitle.Font = Enum.Font.GothamBold
sTitle.TextSize = 17
sTitle.TextXAlignment = Enum.TextXAlignment.Left
sTitle.ZIndex = 11
sTitle.Parent = shopModal

local sClose = Instance.new("TextButton")
sClose.Size = UDim2.new(0, 34, 0, 34)
sClose.Position = UDim2.new(1, -44, 0, 10)
sClose.BackgroundColor3 = Color3.fromRGB(190, 55, 65)
sClose.Text = "X"
sClose.TextColor3 = Color3.fromRGB(255, 255, 255)
sClose.Font = Enum.Font.GothamBold
sClose.TextSize = 16
sClose.ZIndex = 11
sClose.Parent = shopModal
round(sClose, 8)
sClose.MouseButton1Click:Connect(function()
	shopModal.Visible = false
end)

local sList = Instance.new("ScrollingFrame")
sList.Size = UDim2.new(1, -24, 1, -70)
sList.Position = UDim2.new(0, 12, 0, 54)
sList.BackgroundTransparency = 1
sList.BorderSizePixel = 0
sList.ScrollBarThickness = 6
sList.CanvasSize = UDim2.new(0, 0, 0, 0)
sList.AutomaticCanvasSize = Enum.AutomaticSize.Y
sList.ZIndex = 11
sList.Parent = shopModal

-- Layout grid responsif di dalam ScrollingFrame
local sPad = Instance.new("UIPadding")
sPad.PaddingTop = UDim.new(0, 4)
sPad.PaddingLeft = UDim.new(0, 4)
sPad.PaddingRight = UDim.new(0, 6)
sPad.Parent = sList
local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.new(0.5, -5, 0, 128)
grid.CellPadding = UDim2.new(0, 10, 0, 10)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = sList

-- Kartu produk modern: UICorner + UIGradient + UIStroke + ikon + tombol beli hijau.
-- Ikon: ganti Asset ID di GameConfig.Monetization (field "icon").
local function shopCard(order: number, title: string, goldText: string, iconId: string, accent: Color3, buttonColor: Color3, onClick)
	local card = Instance.new("Frame")
	card.Name = "Card_" .. title
	card.LayoutOrder = order
	card.BackgroundColor3 = Color3.fromRGB(28, 34, 48)
	card.BorderSizePixel = 0
	card.ZIndex = 11
	card.Parent = sList
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = card
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(42, 50, 70), Color3.fromRGB(18, 22, 32))
	grad.Rotation = 90
	grad.Parent = card
	local border = Instance.new("UIStroke")
	border.Color = Color3.fromRGB(90, 100, 125)
	border.Thickness = 1.5
	border.Transparency = 0.35
	border.Parent = card

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.Size = UDim2.new(0, 44, 0, 44)
	icon.Position = UDim2.new(0, 10, 0, 10)
	icon.BackgroundColor3 = Color3.fromRGB(16, 19, 27)
	icon.Image = iconId
	icon.ZIndex = 12
	icon.Parent = card
	local iCorner = Instance.new("UICorner")
	iCorner.CornerRadius = UDim.new(0, 10)
	iCorner.Parent = icon
	local fallback = Instance.new("TextLabel")
	fallback.Name = "IconFallback"
	fallback.Size = UDim2.new(1, 0, 1, 0)
	fallback.BackgroundTransparency = 1
	fallback.Text = (iconId == "") and "G" or ""
	fallback.TextColor3 = accent
	fallback.Font = Enum.Font.GothamBlack
	fallback.TextScaled = true
	fallback.ZIndex = 13
	fallback.Parent = icon

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -64, 0, 20)
	titleLbl.Position = UDim2.new(0, 60, 0, 8)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Text = title
	titleLbl.TextColor3 = Color3.fromRGB(235, 240, 250)
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 13
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.ZIndex = 12
	titleLbl.Parent = card

	local amount = Instance.new("TextLabel")
	amount.Size = UDim2.new(1, -64, 0, 24)
	amount.Position = UDim2.new(0, 60, 0, 28)
	amount.BackgroundTransparency = 1
	amount.Text = goldText
	amount.TextColor3 = Color3.fromRGB(255, 210, 90)
	amount.Font = Enum.Font.GothamBlack
	amount.TextSize = 17
	amount.TextXAlignment = Enum.TextXAlignment.Left
	amount.ZIndex = 12
	amount.Parent = card

	local buy = Instance.new("TextButton")
	buy.Size = UDim2.new(1, -20, 0, 30)
	buy.Position = UDim2.new(0, 10, 1, -40)
	buy.BackgroundColor3 = buttonColor
	buy.Text = "R$  BELI"
	buy.TextColor3 = Color3.fromRGB(255, 255, 255)
	buy.Font = Enum.Font.GothamBold
	buy.TextSize = 13
	buy.ZIndex = 13
	buy.Parent = card
	local bCorner = Instance.new("UICorner")
	bCorner.CornerRadius = UDim.new(0, 8)
	bCorner.Parent = buy
	local bGrad = Instance.new("UIGradient")
	bGrad.Color = ColorSequence.new(buttonColor:Lerp(Color3.new(1, 1, 1), 0.18), buttonColor:Lerp(Color3.new(0, 0, 0), 0.18))
	bGrad.Parent = buy

	-- Efek hover sederhana: border menyala & kartu sedikit terang
	card.MouseEnter:Connect(function()
		TweenService:Create(border, TweenInfo.new(0.15), { Transparency = 0, Thickness = 2.5, Color = accent }):Play()
		TweenService:Create(card, TweenInfo.new(0.15), { BackgroundColor3 = Color3.fromRGB(40, 48, 68) }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(border, TweenInfo.new(0.2), { Transparency = 0.35, Thickness = 1.5, Color = Color3.fromRGB(90, 100, 125) }):Play()
		TweenService:Create(card, TweenInfo.new(0.2), { BackgroundColor3 = Color3.fromRGB(28, 34, 48) }):Play()
	end)
	buy.MouseButton1Click:Connect(function()
		playSfx(SFX.button, nil, 0.3)
		onClick()
	end)
	return card
end

local shopOrder = 1
for _, p in ipairs(GameConfig.Monetization.developerProducts) do
	local product = p
	shopCard(shopOrder, product.name, "+" .. GameConfig.FormatNumber(product.gold) .. " G", product.icon or "", Color3.fromRGB(255, 200, 90), Color3.fromRGB(0, 162, 82), function()
		if product.productId <= 5 then
			showToast("ID produk belum diatur (placeholder). Isi di GameConfig.Monetization.", "Warn")
			return
		end
		MarketplaceService:PromptProductPurchase(player, product.productId)
	end)
	shopOrder += 1
end
for _, g in pairs(GameConfig.Monetization.gamepasses) do
	local pass = g
	shopCard(shopOrder, pass.name, "PERMANEN x" .. pass.multiplier, pass.icon or "", Color3.fromRGB(190, 120, 255), Color3.fromRGB(140, 60, 210), function()
		if pass.gamepassId <= 5 then
			showToast("ID gamepass belum diatur (placeholder). Isi di GameConfig.Monetization.", "Warn")
			return
		end
		MarketplaceService:PromptGamePassPurchase(player, pass.gamepassId)
	end)
	shopOrder += 1
end

local function closeOtherModals(keep)
	if keep ~= "inventory" then invModal.Visible = false end
	if keep ~= "sell" then sellModal.Visible = false end
	if keep ~= "station" then stationModal.Visible = false end
	upgradeModal.Visible = false
	questModal.Visible = false
	shopModal.Visible = false
end

Remotes.OpenInventory.OnClientEvent:Connect(function(mode)
	closeOtherModals("inventory")
	invMode = (mode == "transfer") and "transfer" or "info"
	invApplyMode()
	invSource = "backpack"
	invSelected = {}
	invModal.Visible = true
	refreshInventory()
end)

Remotes.OpenSellUI.OnClientEvent:Connect(function()
	closeOtherModals("sell")
	sellSource = (#State.plotStorage > 0) and "storage" or "backpack"
	sellSelected = {}
	pendingSell = nil
	sellConfirm.Visible = false
	sellModal.Visible = true
	refreshSell()
end)

Remotes.OpenStationUI.OnClientEvent:Connect(function()
	closeOtherModals("station")
	stationTab = "Asah"
	stationModal.Visible = true
	refreshStation()
end)

invSell.MouseButton1Click:Connect(function()
	closeOtherModals("sell")
	sellSource = invSource
	sellSelected = {}
	pendingSell = nil
	sellConfirm.Visible = false
	sellModal.Visible = true
	refreshSell()
end)

Remotes.SyncState.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then return end
	if type(payload.backpack) == "table" then State.backpack = payload.backpack end
	if type(payload.plotStorage) == "table" then State.plotStorage = payload.plotStorage end
	if payload.stationLevel then State.stationLevel = payload.stationLevel end
	if payload.weaponTier then State.weaponTier = payload.weaponTier end
	if payload.sharpCap then State.sharpCap = payload.sharpCap end
	if invModal.Visible then refreshInventory() end
	if sellModal.Visible then refreshSell() end
	if stationModal.Visible then refreshStation() end
end)

-- ============================================================
-- GRINDING HUD + ANIMASI MENGASAH
-- ============================================================
local sharpenHud = Instance.new("TextButton")
sharpenHud.Name = "SharpenHud"
sharpenHud.AutoButtonColor = false
sharpenHud.AnchorPoint = Vector2.new(0.5, 1)
sharpenHud.Size = UDim2.new(0.55, 0, 0, 38)
sharpenHud.Position = UDim2.new(0.5, 0, 1, -132)
sharpenHud.BackgroundColor3 = Color3.fromRGB(22, 30, 24)
sharpenHud.BackgroundTransparency = 0.08
sharpenHud.Text = "MENGASAH... tekan E untuk berhenti"
sharpenHud.TextColor3 = Color3.fromRGB(150, 255, 180)
sharpenHud.Font = Enum.Font.GothamBold
sharpenHud.TextScaled = true
sharpenHud.Visible = false
sharpenHud.ZIndex = 15
sharpenHud.Parent = screenGui
clampSize(sharpenHud, 240, 32, 460, 44)
round(sharpenHud, 10)
stroke(sharpenHud, Color3.fromRGB(90, 235, 140), 2)
local sharpenTc = Instance.new("UITextSizeConstraint")
sharpenTc.MaxTextSize = 14
sharpenTc.Parent = sharpenHud

-- Tombol cancel di layar: klik panel untuk berhenti mengasah (selain tombol E)
sharpenHud.MouseButton1Click:Connect(function()
	if sharpeningActive then
		playSfx(SFX.button, nil, 0.5)
		Remotes.ToggleSharpen:FireServer()
	end
end)

-- ============================================================
-- POP-UP HARTA LANGKA (Rare ke atas)
-- ============================================================
local rarePopup = Instance.new("Frame")
rarePopup.Name = "RareLootPopup"
rarePopup.AnchorPoint = Vector2.new(0.5, 0)
rarePopup.Size = UDim2.new(0, 420, 0, 74)
rarePopup.Position = UDim2.new(0.5, 0, 0, 90)
rarePopup.BackgroundColor3 = Color3.fromRGB(18, 16, 26)
rarePopup.BackgroundTransparency = 1
rarePopup.Visible = false
rarePopup.ZIndex = 30
rarePopup.Parent = screenGui
clampSize(rarePopup, 300, 60, 460, 86)
round(rarePopup, 12)
local rareStroke = Instance.new("UIStroke")
rareStroke.Thickness = 2
rareStroke.Color = Color3.fromRGB(255, 255, 255)
rareStroke.Parent = rarePopup
local rareTitle = Instance.new("TextLabel")
rareTitle.Size = UDim2.new(1, -16, 0.38, 0)
rareTitle.Position = UDim2.new(0, 8, 0, 4)
rareTitle.BackgroundTransparency = 1
rareTitle.Text = "RARE!"
rareTitle.Font = Enum.Font.GothamBlack
rareTitle.TextScaled = true
rareTitle.Parent = rarePopup
local rareItem = Instance.new("TextLabel")
rareItem.Size = UDim2.new(1, -16, 0.5, 0)
rareItem.Position = UDim2.new(0, 8, 0.4, 0)
rareItem.BackgroundTransparency = 1
rareItem.Text = ""
rareItem.Font = Enum.Font.GothamBold
rareItem.TextScaled = true
rareItem.Parent = rarePopup
local rareQueue = {}
local rareShowing = false
local function showNextRare()
	if rareShowing or #rareQueue == 0 then return end
	rareShowing = true
	local loot = table.remove(rareQueue, 1)
	local tierColor = GameConfig.Loot3D.tierColors[loot.tierId] or Color3.fromRGB(255, 255, 255)
	rareStroke.Color = tierColor
	rareTitle.Text = string.upper(tostring(loot.tierDisplay or loot.tierId or "RARE")) .. "!"
	rareTitle.TextColor3 = tierColor
	rareItem.Text = tostring(loot.name or "Harta")
	local col = loot.color
	rareItem.TextColor3 = type(col) == "table" and Color3.new(col[1], col[2], col[3]) or Color3.fromRGB(230, 235, 245)
	rarePopup.Visible = true
	rarePopup.Position = UDim2.new(0.5, 0, 0, 70)
	rarePopup.BackgroundTransparency = 1
	TweenService:Create(rarePopup, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 0.1,
		Position = UDim2.new(0.5, 0, 0, 90),
	}):Play()
	task.delay(3, function()
		TweenService:Create(rarePopup, TweenInfo.new(0.4), {
			BackgroundTransparency = 1,
			Position = UDim2.new(0.5, 0, 0, 70),
		}):Play()
		task.delay(0.45, function()
			rarePopup.Visible = false
			rareShowing = false
			showNextRare()
		end)
	end)
end
Remotes.RareLootPopup.OnClientEvent:Connect(function(loot)
	rareQueue[#rareQueue + 1] = loot
	showNextRare()
end)

local sharpenSfx = nil
Remotes.SharpenState.OnClientEvent:Connect(function(active, msg)
	sharpeningActive = active == true
	sharpenHud.Visible = sharpeningActive

	-- SFX mengasah: loop selama sedang mengasah
	if sharpenSfx then
		sharpenSfx:Destroy()
		sharpenSfx = nil
	end
	if sharpeningActive then
		sharpenSfx = Instance.new("Sound")
		sharpenSfx.Name = "SharpenSFX"
		sharpenSfx.SoundId = SFX.sharpen
		sharpenSfx.Looped = true
		sharpenSfx.Volume = 0.35
		sharpenSfx.PlaybackSpeed = 0.9
		sharpenSfx.Parent = player.Character or workspace
		sharpenSfx:Play()
		if type(msg) == "string" and msg ~= "" then
			sharpenHud.Text = "MENGASAH... " .. msg .. "  |  tekan E untuk berhenti"
		else
			sharpenHud.Text = "MENGASAH... tekan E untuk berhenti"
		end
	end
	if stationModal.Visible then refreshStation() end
end)

local sharpenLastSpark = 0
local sharpenGrip = nil
local sharpenGripBase = nil
local sharpenWheel = nil
local sharpenRestLocal = nil
-- Rotasi minimal yang memutar arah a ke b
local function rotFromTo(a: Vector3, b: Vector3): CFrame
	if a.Magnitude < 0.001 or b.Magnitude < 0.001 then return CFrame.identity end
	a, b = a.Unit, b.Unit
	local axis = a:Cross(b)
	local angle = math.acos(math.clamp(a:Dot(b), -1, 1))
	if axis.Magnitude < 0.001 then
		if a:Dot(b) > 0 then return CFrame.identity end
		axis = a:Cross(Vector3.new(1, 0, 0))
		if axis.Magnitude < 0.001 then axis = a:Cross(Vector3.new(0, 1, 0)) end
	end
	return CFrame.fromAxisAngle(axis.Unit, angle)
end
-- Cari roda batu asah terdekat (sekali per sesi mengasah)
local function findSharpeningWheel()
	local plots = workspace:FindFirstChild("PlotsFolder")
	local plot = plots and plots:FindFirstChild(player:GetAttribute("PlotName") or "")
	local st = plot and plot:FindFirstChild("SharpeningStation")
	return st and st:FindFirstChild("Wheel")
end

-- Animasi mengasah: mata pedang DIARAHKAN ke batu asah lalu digosok naik-turun (loop).
RunService.PreSimulation:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local active = (char and char:GetAttribute("Sharpening") == true) and hum ~= nil and hum.Health > 0
	local tool = char and char:FindFirstChildOfClass("Tool")
	local grip = nil
	if active then
		grip = tool and tool:FindFirstChild("RightGrip")
		if not grip then
			grip = char:FindFirstChild("RightGrip", true)
		end
	end

	if active and grip and grip:IsA("Weld") then
		if sharpenGrip ~= grip then
			sharpenGrip = grip
			sharpenGripBase = grip.C0
			sharpenWheel = findSharpeningWheel(char)
			sharpenRestLocal = nil
			local handle = tool and tool:FindFirstChild("Handle")
			local tip = tool and tool:FindFirstChild("Tip")
			if handle and tip and grip.Part0 then
				-- Arah bilah dalam ruang tangan saat istirahat (konstan)
				sharpenRestLocal = grip.Part0.CFrame:VectorToObjectSpace(tip.Position - handle.Position)
			end
		end
		local t = os.clock()
		local aim = CFrame.identity
		local tip = tool and tool:FindFirstChild("Tip")
		if sharpenWheel and sharpenRestLocal and grip.Part0 then
			-- Arahkan bilah ke batu asah, dikompensasi terhadap rotasi tangan saat ini
			local handCF = grip.Part0.CFrame
			local targetLocal = handCF:VectorToObjectSpace(sharpenWheel.Position - grip.Part0.Position)
			aim = rotFromTo(sharpenRestLocal, targetLocal)
		end
		local grind = CFrame.new(0, math.sin(t * 6.5) * 0.06, 0)
			* CFrame.Angles(math.rad(math.sin(t * 9.0) * 4), 0, math.rad(math.sin(t * 6.5) * 5))
		grip.C0 = CFrame.new(sharpenGripBase.Position) * aim * sharpenGripBase.Rotation * grind
		if not LOW_FX and t - sharpenLastSpark > 0.32 then
			sharpenLastSpark = t
			if tip then
				spawnHitSparks(tip.Position)
			elseif handle then
				spawnHitSparks(handle.Position + Vector3.new(0, 0.7, 0))
			end
		end
	elseif sharpenGrip then
		if sharpenGripBase then
			sharpenGrip.C0 = sharpenGripBase
		end
		sharpenGrip = nil
		sharpenGripBase = nil
		sharpenWheel = nil
		sharpenRestLocal = nil
	end
end)

-- ============================================================
-- TOMBOL HUD KIRI (dipasang di sini karena butuh closeOtherModals)
-- ============================================================
local function openInvInfo(source)
	closeOtherModals("inventory")
	invMode = "info"
	invApplyMode()
	invSource = source
	invSelected = {}
	invModal.Visible = true
	refreshInventory()
end

btnTas.MouseButton1Click:Connect(function() openInvInfo("backpack") end)
btnGudang.MouseButton1Click:Connect(function() openInvInfo("storage") end)

-- Jual: teleport langsung ke NPC Pedagang, UI jual terbuka otomatis
btnJual.MouseButton1Click:Connect(function()
	closeOtherModals()
	Remotes.TeleportToNPC:FireServer("sell")
end)

-- Upgrade Gear: teleport ke NPC Bengkel, UI upgrade terbuka otomatis
btnUpgrade.MouseButton1Click:Connect(function()
	closeOtherModals()
	Remotes.TeleportToNPC:FireServer("upgrade")
end)

btnReturn.MouseButton1Click:Connect(function()
	Remotes.ReturnToPlot:FireServer()
end)

btnQuest.MouseButton1Click:Connect(function()
	upgradeModal.Visible = false
	questModal.Visible = not questModal.Visible
end)

btnShop.MouseButton1Click:Connect(function()
	closeOtherModals()
	shopModal.Visible = not shopModal.Visible
end)

-- ============================================================
-- LOKASI TERKUNCI: di goa hanya "Tas" (tampilan saja)
-- ============================================================
applyLocationUI = function()
	local inCave = State.inCave == true
	btnGudang.Visible = not inCave
	btnJual.Visible = not inCave
	btnUpgrade.Visible = not inCave
	btnReturn.Visible = not inCave
	btnQuest.Visible = not inCave
	btnShop.Visible = not inCave
	btnTas.Visible = true
	if inCave then
		sellModal.Visible = false
		stationModal.Visible = false
		upgradeModal.Visible = false
		questModal.Visible = false
		shopModal.Visible = false
		if invModal.Visible and invMode ~= "info" then
			invMode = "info"
			invApplyMode()
		end
	end
end
applyLocationUI()

refreshInventory()
refreshSell()
refreshStation()
