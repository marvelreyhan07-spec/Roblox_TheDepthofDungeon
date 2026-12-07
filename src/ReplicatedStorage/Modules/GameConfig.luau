-- GameConfig: Shared constants, endless scaling formulas, biomes, loot tiers, monsters, and daily quests.
local GameConfig = {}

-- Cave layout geometry
GameConfig.CAVE_START_Z = -68
GameConfig.CAVE_START_Y = 0
GameConfig.SEGMENT_LENGTH = 48
GameConfig.SEGMENT_DROP_Y = 7 -- descends 7 studs per segment (~8.3 deg slope)
GameConfig.TUNNEL_WIDTH = 28
GameConfig.TUNNEL_HEIGHT = 18
GameConfig.METERS_PER_SEGMENT = 25

function GameConfig.GetDepthFromZ(zPos: number): number
	if zPos >= GameConfig.CAVE_START_Z then
		return 0
	end
	local dist = GameConfig.CAVE_START_Z - zPos
	return math.floor((dist / GameConfig.SEGMENT_LENGTH) * GameConfig.METERS_PER_SEGMENT)
end

-- Biomes based on depth in meters
GameConfig.Biomes = {
	{
		minDepth = 0,
		name = "Goa Batu",
		wallColor = Color3.fromRGB(78, 76, 82),
		floorColor = Color3.fromRGB(64, 62, 68),
		accentColor = Color3.fromRGB(255, 175, 80),
		material = Enum.Material.Rock,
	},
	{
		minDepth = 50,
		name = "Goa Kristal",
		wallColor = Color3.fromRGB(48, 65, 92),
		floorColor = Color3.fromRGB(40, 52, 74),
		accentColor = Color3.fromRGB(70, 230, 255),
		material = Enum.Material.Slate,
	},
	{
		minDepth = 150,
		name = "Goa Magma",
		wallColor = Color3.fromRGB(58, 34, 32),
		floorColor = Color3.fromRGB(45, 24, 24),
		accentColor = Color3.fromRGB(255, 105, 35),
		material = Enum.Material.Basalt,
	},
	{
		minDepth = 300,
		name = "Jurang Abyssal",
		wallColor = Color3.fromRGB(42, 26, 62),
		floorColor = Color3.fromRGB(30, 18, 48),
		accentColor = Color3.fromRGB(185, 85, 255),
		material = Enum.Material.Cobblestone,
	},
	{
		minDepth = 600,
		name = "Retakan Tak Terbatas",
		wallColor = Color3.fromRGB(24, 52, 48),
		floorColor = Color3.fromRGB(18, 38, 36),
		accentColor = Color3.fromRGB(90, 255, 175),
		material = Enum.Material.CrackedLava,
	},
}

function GameConfig.GetBiomeForDepth(depthMeters: number)
	local chosen = GameConfig.Biomes[1]
	for _, b in ipairs(GameConfig.Biomes) do
		if depthMeters >= b.minDepth then
			chosen = b
		end
	end
	return chosen
end

-- Loot Tiers
GameConfig.LootTiers = {
	{
		id = "Common",
		display = "Biasa",
		name = "Bijih Besi",
		baseValue = 12,
		items = {
			{ id = "CrustedBronzeCoin", name = "Koin Perunggu Berkerak", en = "Crusted Bronze Coin", lore = "Lapisan karat hijau menutupi profil raja yang tak lagi dikenali; masih berat di genggaman.", baseValue = 10 },
			{ id = "RustedBrassCompass", name = "Kompas Kuningan Berkarat", en = "Rusted Brass Compass", lore = "Jarumnya macet menunjuk selatan, kaca retak dan berembun lumpur tua.", baseValue = 12 },
			{ id = "BogStoneAmulet", name = "Kalung Batu Rawa", en = "Bog-Stone Amulet", lore = "Tali kulitnya membusuk, batu hitamnya berlendir gambut dan berbau rawa.", baseValue = 9 },
			{ id = "BuriedDelversDagger", name = "Belati Penggali Terkubur", en = "Buried Delver's Dagger", lore = "Bilah pendek tumpul, gagang dibalut kain lapuk; bekas dipakai menggali tanah liat.", baseValue = 14 },
			{ id = "MossyAmberFlask", name = "Botol Kaca Buram Berlumut", en = "Mossy Amber Flask", lore = "Kaca buram kehijauan, sumbat kayu mengembang; dulu mungkin berisi obat penjelajah.", baseValue = 11 },
			{ id = "LostShepherdsBell", name = "Lonceng Gembala Hilang", en = "Lost Shepherd's Bell", lore = "Perunggu kecil berlekuk, tali rami putus; dentingnya tinggal bisikan.", baseValue = 10 },
			{ id = "MudCakedMinersGlove", name = "Sarung Tangan Penambang Berlumpur", en = "Mud-Caked Miner's Glove", lore = "Kulit mengeras oleh lumpur kering, jahitan pecah di jempol.", baseValue = 8 },
			{ id = "CorrodedGateKey", name = "Kunci Gerbang Karatan", en = "Corroded Gate Key", lore = "Gigi kunci aus dan gagang berkarat; tak ada pintu yang cocok lagi.", baseValue = 13 },
		},
		color = Color3.fromRGB(175, 180, 190),
		material = Enum.Material.Metal,
		minDepth = 0,
		weightBase = 65,
	},
	{
		id = "Uncommon",
		display = "Lumayan",
		name = "Perak Goa",
		baseValue = 32,
		items = {
			{ id = "MerchantsSealedCasket", name = "Peti Segel Pedagang Kuno", en = "Merchant's Sealed Casket", lore = "Lak segel lilin masih utuh, kayunya berasap; tak ada yang berani membukanya.", baseValue = 34 },
			{ id = "RingOfTheLostCrest", name = "Cincin Stempel Bangsawan Lenyap", en = "Ring of the Lost Crest", lore = "Ukiran lambang keluarga sudah aus, batu birunya retak halus.", baseValue = 30 },
			{ id = "TarnishedBronzeMirror", name = "Cermin Perunggu Kusam", en = "Tarnished Bronze Mirror", lore = "Pantulan wajah tampak lebih tua; lapisan peraknya mengelupas.", baseValue = 28 },
			{ id = "WeatheredWhetstone", name = "Batu Asah Sihir Tua", en = "Weathered Whetstone", lore = "Permukaannya berlubang oleh ribuan bilah; serbuk batu berkilau seperti garam.", baseValue = 26 },
			{ id = "MossyIronLantern", name = "Lentera Besi Berlumut", en = "Mossy Iron Lantern", lore = "Kacanya pecah, sumbu hangus, lumut tumbuh di engsel.", baseValue = 32 },
			{ id = "WayfarersHideMap", name = "Peta Kulit Penjelajah", en = "Wayfarer's Hide Map", lore = "Tinta luntur dan beberapa jalur sengaja dirobek; sudutnya menunjuk arah yang tak ada di peta modern.", baseValue = 36 },
			{ id = "EtchedRitualBowl", name = "Mangkuk Upacara Berukir", en = "Etched Ritual Bowl", lore = "Tepinya bergerigi, ukiran spiral dipenuhi tanah; baunya seperti dupa basi.", baseValue = 25 },
			{ id = "LegionnairesBuckle", name = "Gesper Sabuk Legiun", en = "Legionnaire's Buckle", lore = "Logam tebal berkarat, lambang elang hampir hilang, tali kulitnya mengeras.", baseValue = 29 },
		},
		color = Color3.fromRGB(115, 200, 255),
		material = Enum.Material.Glass,
		minDepth = 0,
		weightBase = 25,
	},
	{
		id = "Rare",
		display = "Langka",
		name = "Zamrud Dalam",
		baseValue = 85,
		items = {
			{ id = "DustCoveredCrownRelic", name = "Relik Mahkota Berdebu", en = "Dust-Covered Crown Relic", lore = "Mahkota upacara kecil dengan batu kusam; debu gua mengisi setiap celah.", baseValue = 90 },
			{ id = "KeyOfTheSunkenRuins", name = "Kunci Reruntuhan Tenggelam", en = "Key of the Sunken Ruins", lore = "Kunci batu berukir gelombang; terasa dingin dan basah meski kering.", baseValue = 82 },
			{ id = "TrappedHuntersCloak", name = "Jubah Pemburu Terperangkap", en = "Trapped Hunter's Cloak", lore = "Kain tebal penuh lubang, jahitan dilepas tergesa-gesa; ada bekas cakar di punggung.", baseValue = 78 },
			{ id = "TarnishedSilverMusicBox", name = "Kotak Musik Perak Usang", en = "Tarnished Silver Music Box", lore = "Masih berbunyi satu nada sumbang saat digoyang; engselnya berderit.", baseValue = 95 },
			{ id = "RunicSlateOfTheAncients", name = "Batu Mantra Berukir Kuno", en = "Runic Slate of the Ancients", lore = "Lempengan batu hitam dengan rune yang menyala redup saat disentuh.", baseValue = 100 },
			{ id = "BuriedTempleBell", name = "Lonceng Kuil Terkubur", en = "Buried Temple Bell", lore = "Lonceng perunggu setinggi telapak, penuh tanah; gema terakhirnya tertinggal di dalam.", baseValue = 76 },
			{ id = "RuneStitchedScabbard", name = "Sarung Pedang Berhias Rune", en = "Rune-Stitched Scabbard", lore = "Kulit mengeras, benang perak membentuk pola pelindung; pedangnya sudah lama hilang.", baseValue = 88 },
			{ id = "GravewardensMask", name = "Topeng Penjaga Makam", en = "Gravewarden's Mask", lore = "Topeng kayu bercat pudar dengan mata batu; bagian dalamnya tergores kuku.", baseValue = 84 },
		},
		color = Color3.fromRGB(70, 235, 130),
		material = Enum.Material.Neon,
		minDepth = 25,
		weightBase = 16,
	},
	{
		id = "Epic",
		display = "Epik",
		name = "Delima Api",
		baseValue = 230,
		items = {
			{ id = "GildedSkullOfTheForgottenPrince", name = "Tengkorak Berlapis Emas", en = "Gilded Skull of the Forgotten Prince", lore = "Lapisan emasnya mengelupas di rahang; gigi aslinya masih lengkap.", baseValue = 240 },
			{ id = "SealedSoulUrn", name = "Bejana Jiwa Tersegel", en = "Sealed Soul Urn", lore = "Guci tanah liat disegel lilin hitam; kadang terasa berdenyut.", baseValue = 220 },
			{ id = "AncestralBladeOfTheLostDynasty", name = "Pedang Pusaka Musnah", en = "Ancestral Blade of the Lost Dynasty", lore = "Bilah patah setengah, ukiran nama wangsa terhapus oleh api.", baseValue = 260 },
			{ id = "AstrolabeOfTheLostVoyagers", name = "Kompas Bintang Astralis", en = "Astrolabe of the Lost Voyagers", lore = "Cincin logam berputar sendiri saat malam; penunjuknya menunjuk bintang yang tak ada.", baseValue = 230 },
			{ id = "JournalOfTheFirstExplorer", name = "Buku Harian Penjelajah Pertama", en = "Journal of the First Explorer", lore = "Halaman terakhir disobek; tulisan berhenti di kalimat 'jangan turun lebih dalam'.", baseValue = 210 },
			{ id = "PetrifiedDragonClaw", name = "Cakar Naga Membatu", en = "Petrified Dragon Claw", lore = "Cakar sepanjang lengan, membatu oleh mineral, masih hangat di ujungnya.", baseValue = 250 },
			{ id = "ChainOfBoundSouls", name = "Rantai Jiwa Terkunci", en = "Chain of Bound Souls", lore = "Rantai besi dengan liontin kunci; setiap mata rantai bergetar pelan.", baseValue = 225 },
			{ id = "SilverPlagueMask", name = "Topeng Wabah Perak", en = "Silver Plague Mask", lore = "Paruh logam berisi rempah kering; bagian dalamnya bernoda hitam.", baseValue = 235 },
		},
		color = Color3.fromRGB(255, 75, 120),
		material = Enum.Material.Neon,
		minDepth = 75,
		weightBase = 10,
	},
	{
		id = "Legendary",
		display = "Legendaris",
		name = "Inti Mithril",
		baseValue = 620,
		items = {
			{ id = "EyeOfTheSunkenEmpire", name = "Mata Harta Karun Kalahari", en = "Eye of the Sunken Empire", lore = "Permata sebesar kepalan dengan inti berputar; memantulkan cahaya yang tidak ada.", baseValue = 640 },
			{ id = "AegisOfTheEternalGuard", name = "Perisai Pengawal Abadi", en = "Aegis of the Eternal Guard", lore = "Perisai besar berlapis emas dan baja; lambang mata terjaga masih utuh.", baseValue = 620 },
			{ id = "CrownOfTheForgottenMonarch", name = "Mahkota Raja Yang Terlupakan", en = "Crown of the Forgotten Monarch", lore = "Lingkaran emas dengan tujuh batu; satu hilang menyisakan rongga berdebu.", baseValue = 700 },
			{ id = "ScepterOfThePrimordialTitan", name = "Tongkat Batu Mahakarya Purba", en = "Scepter of the Primordial Titan", lore = "Tongkat batu setinggi manusia; ukirannya menggambarkan gunung yang belum ada.", baseValue = 660 },
			{ id = "ChaliceOfTheUndyingSun", name = "Cawan Darah Keabadian", en = "Chalice of the Undying Sun", lore = "Cawan perak dengan dasar kemerahan; cairan di dalamnya tak pernah kering.", baseValue = 680 },
			{ id = "SpearOfTheFirstDawn", name = "Tombak Fajar Pertama", en = "Spear of the First Dawn", lore = "Mata tombak memancarkan cahaya pagi; gagangnya hangus oleh matahari purba.", baseValue = 600 },
			{ id = "HammerOfTheGodSmith", name = "Palu Penempa Dewa", en = "Hammer of the God-Smith", lore = "Kepala palu berukir rune penempaan; setiap pukulan terasa seperti detak jantung bumi.", baseValue = 650 },
			{ id = "LineageTomeOfTheLostHouse", name = "Silsilah Wangsa Hilang", en = "Lineage Tome of the Lost House", lore = "Buku tebal dengan nama-nama yang terhapus sendiri; hanya satu nama tersisa.", baseValue = 630 },
		},
		color = Color3.fromRGB(255, 205, 50),
		material = Enum.Material.Neon,
		minDepth = 150,
		weightBase = 6,
	},
	{
		id = "Mythic",
		display = "Mitos",
		name = "Relik Abyssal",
		baseValue = 1750,
		items = {
			{ id = "HeartOfTheFallenCitadel", name = "Jantung Kota Yang Runtuh", en = "Heart of the Fallen Citadel", lore = "Kristal sebesar dada, berdenyut lambat; di dalamnya terlihat bayangan menara yang runtuh.", baseValue = 1800 },
			{ id = "CharredCodexOfEternity", name = "Kitab Takdir Yang Terbakar", en = "Charred Codex of Eternity", lore = "Hanya sampul dan beberapa halaman tersisa; tulisan di tepinya masih bergerak.", baseValue = 1750 },
			{ id = "RingOfTheTectonicArchitect", name = "Cincin Pencipta Benua", en = "Ring of the Tectonic Architect", lore = "Cincin batu dengan peta benua yang bergeser setiap kali dipakai.", baseValue = 1900 },
			{ id = "MirrorOfParallelFates", name = "Cermin Jiwa Semesta", en = "Mirror of Parallel Fates", lore = "Cermin retak yang memantulkan versi lain ruangan; kadang ada sosok yang tidak ada.", baseValue = 1850 },
			{ id = "PandorasReliquaryOfTheVoid", name = "Peti Pandora Dunia Bawah", en = "Pandora's Reliquary of the Void", lore = "Peti hitam berukir mata; tutupnya bergetar saat ada yang berniat membukanya.", baseValue = 2000 },
			{ id = "HourglassOfTheLastDawn", name = "Jam Pasir Kiamat", en = "Hourglass of the Last Dawn", lore = "Pasir di dalamnya mengalir ke atas; setiap butir berkilau seperti bintang yang mati.", baseValue = 1780 },
			{ id = "KeyToTheNamelessDoor", name = "Kunci Pintu Tanpa Nama", en = "Key to the Nameless Door", lore = "Kunci tanpa gigi, hanya lubang di tengahnya; terasa berat seperti memegang rahasia.", baseValue = 1820 },
			{ id = "EmberOfTheFirstFlame", name = "Bara Api Pertama", en = "Ember of the First Flame", lore = "Bara kecil yang tidak pernah padam; hangatnya mengingatkan pada awal dunia.", baseValue = 1950 },
		},
		color = Color3.fromRGB(190, 95, 255),
		material = Enum.Material.Neon,
		minDepth = 275,
		weightBase = 3.5,
	},
	{
		id = "Transcendent",
		display = "Transenden",
		name = "Jantung Dunia",
		baseValue = 5000,
		items = {
			{ id = "CoreOfTheBuriedWorld", name = "Inti Dunia Terkubur", en = "Core of the Buried World", lore = "Bola energi padat; gravitasi di sekitarnya membengkokkan debu.", baseValue = 5200 },
			{ id = "CrownOfTheFirstLight", name = "Mahkota Cahaya Pertama", en = "Crown of the First Light", lore = "Mahkota tanpa logam, terbuat dari cahaya yang membeku; menyilaukan namun tidak panas.", baseValue = 5400 },
			{ id = "ScrollOfUnwrittenFate", name = "Gulungan Takdir Tanpa Tinta", en = "Scroll of Unwritten Fate", lore = "Gulungan kosong; apa pun yang ditulis di atasnya perlahan menghilang.", baseValue = 5000 },
			{ id = "EyeOfThePrimordialWyrm", name = "Mata Naga Purba", en = "Eye of the Primordial Wyrm", lore = "Mata besar yang mengikuti gerak pemegangnya; pupilnya seperti jurang.", baseValue = 5600 },
		},
		color = Color3.fromRGB(95, 255, 240),
		material = Enum.Material.ForceField,
		minDepth = 450,
		weightBase = 2,
	},
}

-- Material pedang: hanya bisa naik lewat penempaan di Batu Asah.
GameConfig.WeaponMaterials = {
	{ tier = 1, name = "Pedang Kayu", short = "Kayu", color = Color3.fromRGB(170, 120, 70) },
	{ tier = 2, name = "Pedang Perak", short = "Perak", color = Color3.fromRGB(205, 215, 230) },
	{ tier = 3, name = "Pedang Kristal", short = "Kristal", color = Color3.fromRGB(90, 230, 255) },
	{ tier = 4, name = "Pedang Magma", short = "Magma", color = Color3.fromRGB(255, 110, 45) },
	{ tier = 5, name = "Pedang Abyssal", short = "Abyssal", color = Color3.fromRGB(185, 90, 255) },
	{ tier = 6, name = "Pedang Cahaya", short = "Cahaya", color = Color3.fromRGB(255, 235, 150) },
}

function GameConfig.GetWeaponMaterial(tier: number)
	local idx = math.clamp(tonumber(tier) or 1, 1, #GameConfig.WeaponMaterials)
	return GameConfig.WeaponMaterials[idx]
end

function GameConfig.GetWeaponMaterialName(tier: number): string
	return GameConfig.GetWeaponMaterial(tier).name
end

-- Level Batu Asah: menentukan cap Sharpness. Upgrade stasiun hanya butuh Gold.
-- ============================================================
-- BATU ASAH: Level 1-50 (kurva bertahap)
-- Tahap evolusi warna/material/aura per milestone; level di antaranya
-- diinterpolasi warnanya agar transisi mulus.
-- ============================================================
GameConfig.StationLevelMax = 50
GameConfig.StationTiers = {
	{ minLevel = 1, name = "Batu Asah Kayu", color = Color3.fromRGB(150, 146, 140), material = Enum.Material.Slate, glow = Color3.fromRGB(140, 120, 90) },
	{ minLevel = 5, name = "Batu Asah Perunggu", color = Color3.fromRGB(176, 122, 74), material = Enum.Material.Metal, glow = Color3.fromRGB(255, 170, 80) },
	{ minLevel = 10, name = "Batu Asah Kristal", color = Color3.fromRGB(90, 220, 240), material = Enum.Material.Glass, glow = Color3.fromRGB(90, 230, 255) },
	{ minLevel = 15, name = "Batu Asah Obsidian", color = Color3.fromRGB(45, 40, 60), material = Enum.Material.Basalt, glow = Color3.fromRGB(150, 90, 255) },
	{ minLevel = 20, name = "Batu Asah Magma", color = Color3.fromRGB(90, 55, 48), material = Enum.Material.Basalt, glow = Color3.fromRGB(255, 105, 40) },
	{ minLevel = 25, name = "Batu Asah Abyssal", color = Color3.fromRGB(58, 40, 92), material = Enum.Material.Cobblestone, glow = Color3.fromRGB(185, 90, 255) },
	{ minLevel = 30, name = "Batu Asah Ethereal", color = Color3.fromRGB(70, 160, 160), material = Enum.Material.Neon, glow = Color3.fromRGB(90, 255, 220) },
	{ minLevel = 35, name = "Batu Asah Void", color = Color3.fromRGB(30, 20, 45), material = Enum.Material.Granite, glow = Color3.fromRGB(255, 60, 180) },
	{ minLevel = 40, name = "Batu Asah Solar", color = Color3.fromRGB(200, 140, 40), material = Enum.Material.Neon, glow = Color3.fromRGB(255, 200, 60) },
	{ minLevel = 45, name = "Batu Asah Astral", color = Color3.fromRGB(120, 90, 200), material = Enum.Material.ForceField, glow = Color3.fromRGB(150, 180, 255) },
	{ minLevel = 50, name = "Batu Asah Celestial", color = Color3.fromRGB(235, 215, 150), material = Enum.Material.ForceField, glow = Color3.fromRGB(255, 235, 150) },
}

function GameConfig.GetStationTier(level: number)
	local tier = GameConfig.StationTiers[1]
	for _, t in ipairs(GameConfig.StationTiers) do
		if level >= t.minLevel then
			tier = t
		end
	end
	return tier
end

-- Biaya upgrade gold naik bertahap: 150 x lv^1.6 x 1.05^lv
function GameConfig.GetStationLevelCost(level: number): number
	return math.floor(150 * (level ^ 1.6) * (1.05 ^ level))
end

GameConfig.StationLevels = {}
for lv = 1, GameConfig.StationLevelMax do
	local tier = GameConfig.GetStationTier(lv)
	local nextTier = nil
	for _, t in ipairs(GameConfig.StationTiers) do
		if t.minLevel > lv and (nextTier == nil or t.minLevel < nextTier.minLevel) then
			nextTier = t
		end
	end
	local color, glow = tier.color, tier.glow
	if nextTier then
		local span = nextTier.minLevel - tier.minLevel
		local alpha = (span > 0) and math.clamp((lv - tier.minLevel) / span, 0, 1) * 0.6 or 0
		color = tier.color:Lerp(nextTier.color, alpha)
		glow = tier.glow:Lerp(nextTier.glow, alpha)
	end
	table.insert(GameConfig.StationLevels, {
		level = lv,
		name = tier.name,
		sharpCap = lv * 5,
		tierCap = math.ceil(lv / 8),
		color = color,
		material = tier.material,
		glow = glow,
		upgradeGold = (lv < GameConfig.StationLevelMax) and GameConfig.GetStationLevelCost(lv) or nil,
	})
end

function GameConfig.GetMaxStationLevel(): number
	return #GameConfig.StationLevels
end

function GameConfig.GetStationInfo(level: number)
	local idx = math.clamp(tonumber(level) or 1, 1, #GameConfig.StationLevels)
	return GameConfig.StationLevels[idx]
end

function GameConfig.GetSharpnessCap(stationLevel: number): number
	return GameConfig.GetStationInfo(stationLevel).sharpCap
end

function GameConfig.GetStationUpgradeCost(level: number)
	local info = GameConfig.GetStationInfo(level)
	if not info.upgradeGold then return nil end
	return {
		gold = info.upgradeGold,
		targetLevel = info.level + 1,
	}
end

function GameConfig.GetTierDisplay(tierId: string): string
	for _, tier in ipairs(GameConfig.LootTiers) do
		if tier.id == tierId then return tier.display end
	end
	return tierId
end

function GameConfig.RollLootAtDepth(depthMeters: number)
	local candidates = {}
	local totalWeight = 0
	for idx, tier in ipairs(GameConfig.LootTiers) do
		if depthMeters >= tier.minDepth then
			-- Higher depth shifts weights toward rarer items and reduces Common dominance
			local depthBoost = 1 + (depthMeters / 100) * (idx * 0.45)
			if idx == 1 then
				depthBoost = math.max(0.25, 1 - depthMeters / 400)
			end
			local w = tier.weightBase * depthBoost
			totalWeight += w
			table.insert(candidates, { tier = tier, weight = w })
		end
	end

	local roll = math.random() * totalWeight
	local acc = 0
	local picked = candidates[1].tier
	for _, entry in ipairs(candidates) do
		acc += entry.weight
		if roll <= acc then
			picked = entry.tier
			break
		end
	end

	local item = picked.items and picked.items[math.random(1, #picked.items)] or nil
	local baseValue = item and item.baseValue or picked.baseValue
	local valueMult = 1 + (depthMeters * 0.035)
	local finalValue = math.max(1, math.floor(baseValue * valueMult))

	return {
		tierId = picked.id,
		tierDisplay = picked.display,
		itemId = item and item.id or picked.id,
		name = item and item.name or picked.name,
		nameEn = item and item.en or picked.name,
		lore = item and item.lore or "",
		value = finalValue,
		depth = depthMeters,
		color = { picked.color.R, picked.color.G, picked.color.B },
	}
end

-- ============================================================
-- DROP RATE BOSS (Zona 3): Common/Uncommon 60% | Rare 25% | Epic 10% | Mythic 5%
-- ============================================================
GameConfig.BossDropChances = { mythic = 5, epic = 10, rare = 25 } -- sisa 60% dibagi rata Common/Uncommon

function GameConfig.RollBossLoot(depthMeters: number)
	local roll = math.random() * 100
	local tierId: string
	if roll <= GameConfig.BossDropChances.mythic then
		tierId = "Mythic"
	elseif roll <= GameConfig.BossDropChances.mythic + GameConfig.BossDropChances.epic then
		tierId = "Epic"
	elseif roll <= GameConfig.BossDropChances.mythic + GameConfig.BossDropChances.epic + GameConfig.BossDropChances.rare then
		tierId = "Rare"
	else
		tierId = (math.random() < 0.5) and "Common" or "Uncommon"
	end

	local tier
	for _, t in ipairs(GameConfig.LootTiers) do
		if t.id == tierId then
			tier = t
			break
		end
	end
	if not tier then
		return GameConfig.RollLootAtDepth(depthMeters)
	end

	local item = tier.items and tier.items[math.random(1, #tier.items)] or nil
	local baseValue = item and item.baseValue or tier.baseValue
	local finalValue = math.max(1, math.floor(baseValue * (1 + depthMeters * 0.05)))

	return {
		tierId = tier.id,
		tierDisplay = tier.display,
		itemId = item and item.id or tier.id,
		name = item and item.name or tier.name,
		nameEn = item and item.en or tier.name,
		lore = item and item.lore or "",
		value = finalValue,
		depth = depthMeters,
		color = { tier.color.R, tier.color.G, tier.color.B },
	}
end

-- ============================================================
-- KATALOG MODEL 3D HARTA & PAJANGAN (mudah diganti)
-- ============================================================
GameConfig.Loot3D = {
	-- Peti harta menurut tier tertinggi yang bisa muncul:
	-- kayu (Common/Uncommon), menengah (Uncommon/Rare), batu (Rare+)
	chests = {
		{ maxTierIndex = 2, assetId = 107128789219427 },
		{ maxTierIndex = 4, assetId = 13220585042 },
		{ maxTierIndex = 99, assetId = 123761484848770 },
	},
	digModels = { 112390816380969, 105260222396231 },
	-- Model per kategori item (lebih dari satu ID -> dipilih acak)
	itemCategories = {
		coin = { 14223919926, 98071342643792 },
		compass = { 857966417, 29106629 },
		amulet = { 31955695, 527781954 },
		dagger = { 8295218993, 7380900684 },
		flask = { 85222372155438, 94953719 },
		mirror = { 99168734403554 },
		casket = { 90731042330097 },
		lantern = { 1611978869 },
		crown = { 10719570371, 128704285847128 },
		key = { 99954139448022, 1394767268 },
		sword = { 14999985207, 9792997693 },
		book = { 1808693582, 124636130520428 },
		shield = { 82664575229852 },
		staff = { 603474297 },
		chalice = { 130521795615571 },
		-- Belum ada model tombak/senjata galah: sengaja KOSONG agar tidak
		-- mengambil model mahkota/kategori lain secara keliru.
		spear = {},
	},
	-- Kata kunci (dicocokkan ke itemId + nama item) -> kategori di atas
	categoryKeywords = {
		coin = { "Coin", "Koin" },
		compass = { "Compass", "Kompas", "Astrolabe" },
		amulet = { "Amulet", "Kalung", "Ring", "Cincin", "Buckle", "Gesper", "Crest", "Stamp" },
		dagger = { "Dagger", "Belati" },
		flask = { "Flask", "Botol", "Vial" },
		mirror = { "Mirror", "Cermin" },
		casket = { "Casket", "Peti", "Urn", "Bejana" },
		lantern = { "Lantern", "Lentera" },
		crown = { "Crown", "Mahkota" },
		key = { "Key", "Kunci" },
		sword = { "Blade", "Sword", "Bilah" },
		book = { "Journal", "Tome", "Book", "Buku", "Codex", "Scroll", "Gulungan", "Map", "Peta" },
		shield = { "Shield", "Perisai", "Aegis" },
		staff = { "Scepter", "Staff", "Tongkat", "Hammer", "Palu" },
		chalice = { "Chalice", "Cawan", "Bowl", "Mangkuk" },
		spear = { "Spear", "Tombak", "Lance" },
	},
	-- Warna efek kelangkaan (Rare ke atas)
	tierColors = {
		Rare = Color3.fromRGB(0, 170, 255),
		Epic = Color3.fromRGB(170, 85, 255),
		Legendary = Color3.fromRGB(255, 170, 0),
		Mythic = Color3.fromRGB(255, 0, 85),
	},
	itemHeight = 1.6,  -- tinggi model harta saat muncul (stud)
	chestHeight = 2.4, -- tinggi model peti 3D
	digHeight = 2.0,   -- tinggi model tanah gembur 3D
	-- Batas dimensi terbesar (stud) per jenis objek: model raksasa di-rescale proporsional
	maxSize = {
		chest = 4.5,
		dig = 4.5,
		item = 2.6,
		showcase = 2.4,
	},

	-- Prioritas model lokal dari folder ini (nama model = "Kategori_Deskripsi")
	localFolder = "Loot3DModels",
	chestLocalNames = { wood = "Chest_Wood", iron = "Chest_Iron", stone = "Chest_Stone" },
	digLocalPrefix = "DigMound",
}

-- Kategori model untuk sebuah loot (mis. "coin", "crown") atau nil.
-- Urutan kategori diurutkan agar hasil deterministik (pairs() tidak berurutan).
function GameConfig.GetLoot3DCategory(lootData): string?
	local text = tostring(lootData.itemId or "") .. " " .. tostring(lootData.name or "")
	local categories = {}
	for category in pairs(GameConfig.Loot3D.categoryKeywords) do
		categories[#categories + 1] = category
	end
	table.sort(categories)
	for _, category in ipairs(categories) do
		for _, w in ipairs(GameConfig.Loot3D.categoryKeywords[category]) do
			if text:find(w, 1, true) then
				return category
			end
		end
	end
	return nil
end

-- Daftar ID model untuk sebuah loot: kategori cocok dulu, lalu pool per kelompok tier.
function GameConfig.GetLoot3DIds(lootData): { number }
	local category = GameConfig.GetLoot3DCategory(lootData)
	if category then
		return GameConfig.Loot3D.itemCategories[category] or {}
	end
	local isHigh = lootData.tierId ~= "Common" and lootData.tierId ~= "Uncommon"
	local groups = isHigh
		and { "crown", "key", "sword", "book", "shield", "staff", "chalice" }
		or { "coin", "compass", "amulet", "dagger", "flask", "mirror", "casket", "lantern" }
	local pool = {}
	for _, g in ipairs(groups) do
		for _, id in ipairs(GameConfig.Loot3D.itemCategories[g] or {}) do
			table.insert(pool, id)
		end
	end
	return pool
end

-- ============================================================
-- PAJANGAN HARTA (Showcase) - konfigurasi terpusat
-- ============================================================
GameConfig.Showcase = {
	slots = 12,        -- total slot pajangan
	columns = 6,       -- slot per baris
	spacing = 2.15,    -- jarak antar-slot (stud)
	modelScale = 1.7,  -- tinggi model 3D pajangan (stud)
	boardWidth = 15.5, -- lebar papan pajangan
	boardHeight = 7.0, -- tinggi papan
	labelMaxChars = 22,
	plinthSize = Vector3.new(1.2, 0.5, 1.2),
}

-- ============================================================
-- MONETISASI (Robux): ganti ID di sini setelah membuat produk di
-- Roblox Dashboard (Creator Hub > Monetisasi > Developer Products / Passes)
-- ============================================================
GameConfig.Monetization = {
	-- Developer Products (Top Up Gold sekali beli)
	-- icon = Asset ID gambar (isi "rbxassetid://XXXX" agar tampil; kosong = ikon teks bawaan)
	developerProducts = {
		{ key = "PouchOfGold", productId = 3740481008, name = "Pouch of Gold", gold = 5000, robux = 25, icon = "" },
		{ key = "BagOfGold", productId = 3740482347, name = "Bag of Gold", gold = 25000, robux = 99, icon = "" },
		{ key = "ChestOfGold", productId = 3740482581, name = "Chest of Gold", gold = 100000, robux = 249, icon = "" },
		{ key = "VaultOfGold", productId = 3740482737, name = "Vault of Gold", gold = 500000, robux = 499, icon = "" },
	},
	-- Gamepass (permanen)
	gamepasses = {
		gold2x = { gamepassId = 2107454935, name = "2x Gold Multiplier", multiplier = 2, icon = "" },
	},
}

function GameConfig.GetDeveloperProduct(productId: number)
	for _, p in ipairs(GameConfig.Monetization.developerProducts) do
		if p.productId == productId then
			return p
		end
	end
	return nil
end

-- Endless Upgrade Formulas (No Max Level!)
GameConfig.UpgradeTypes = {
	Sharpness = {
		key = "Sharpness",
		title = "Batu Asah Pedang",
		desc = "Asah pedang: damage & jangkauan naik, kilau bilah makin terang",
		order = 6,
	},
	Weapon = {
		key = "Weapon",
		title = "Senjata Goa",
		desc = "Tingkatkan damage serangan & jangkauan",
		order = 1,
	},
	Armor = {
		key = "Armor",
		title = "Baju Zirah",
		desc = "Tingkatkan HP maksimal & ketahanan",
		order = 2,
	},
	Backpack = {
		key = "Backpack",
		title = "Tas Jarahan",
		desc = "Bawa lebih banyak harta dari goa",
		order = 3,
	},
	Lantern = {
		key = "Lantern",
		title = "Lentera & Sepatu",
		desc = "Cahaya lebih terang & gerak lebih cepat",
		order = 4,
	},
	PlotStorage = {
		key = "PlotStorage",
		title = "Gudang Plot",
		desc = "Perbesar kapasitas simpan harta di plot",
		order = 5,
	},
}

function GameConfig.GetWeaponDamage(level: number): number
	return math.floor(18 * (1.28 ^ (level - 1)))
end

function GameConfig.GetWeaponTitle(level: number): string
	if level < 3 then return "Pedang Kayu"
	elseif level < 6 then return "Belati Besi"
	elseif level < 10 then return "Pedang Kristal"
	elseif level < 15 then return "Kapak Magma"
	elseif level < 22 then return "Pedang Abyssal"
	else return "Pedang Tak Terbatas"
	end
end

-- Tier tampilan pedang (1-6) mengikuti level Weapon
function GameConfig.GetWeaponTier(level: number): number
	if level < 3 then return 1
	elseif level < 6 then return 2
	elseif level < 10 then return 3
	elseif level < 15 then return 4
	elseif level < 22 then return 5
	else return 6
	end
end

-- Ketajaman (Batu Asah): tanpa batas level
function GameConfig.GetSharpnessMultiplier(level: number): number
	return 1 + 0.07 * (math.max(1, level) - 1)
end

function GameConfig.GetSharpnessReach(level: number): number
	return math.min(1.5, (math.max(1, level) - 1) * 0.1)
end

function GameConfig.GetMaxHP(armorLevel: number): number
	return math.floor(100 * (1.22 ^ (armorLevel - 1)))
end

function GameConfig.GetBackpackCapacity(level: number): number
	return 5 + (level - 1) * 3
end

function GameConfig.GetLanternRange(level: number): number
	return 26 + (level - 1) * 6
end

function GameConfig.GetWalkSpeed(lanternLevel: number): number
	return 18 + math.min(26, (lanternLevel - 1) * 1.1)
end

function GameConfig.GetPlotCapacity(level: number): number
	return 12 + (level - 1) * 8
end

function GameConfig.GetUpgradeCost(upgradeKey: string, currentLevel: number): number
	local lvl = math.max(1, currentLevel)
	if upgradeKey == "Weapon" then
		return math.floor(40 * (1.42 ^ (lvl - 1)))
	elseif upgradeKey == "Armor" then
		return math.floor(45 * (1.40 ^ (lvl - 1)))
	elseif upgradeKey == "Backpack" then
		return math.floor(35 * (1.36 ^ (lvl - 1)))
	elseif upgradeKey == "Lantern" then
		return math.floor(50 * (1.35 ^ (lvl - 1)))
	elseif upgradeKey == "PlotStorage" then
		return math.floor(60 * (1.38 ^ (lvl - 1)))
	elseif upgradeKey == "Sharpness" then
		return math.floor(30 * (1.33 ^ (lvl - 1)))
	end
	return 100
end

function GameConfig.GetStatSummary(upgradeKey: string, level: number): string
	if upgradeKey == "Weapon" then
		return GameConfig.GetWeaponDamage(level) .. " DMG (" .. GameConfig.GetWeaponTitle(level) .. ")"
	elseif upgradeKey == "Armor" then
		return GameConfig.GetMaxHP(level) .. " Max HP"
	elseif upgradeKey == "Backpack" then
		return GameConfig.GetBackpackCapacity(level) .. " Slot Tas"
	elseif upgradeKey == "Lantern" then
		return GameConfig.GetLanternRange(level) .. " Cahaya | " .. string.format("%.1f", GameConfig.GetWalkSpeed(level)) .. " Speed"
	elseif upgradeKey == "PlotStorage" then
		return GameConfig.GetPlotCapacity(level) .. " Slot Gudang"
	elseif upgradeKey == "Sharpness" then
		return "+" .. math.floor((GameConfig.GetSharpnessMultiplier(level) - 1) * 100 + 0.5) .. "% DMG, +" .. string.format("%.1f", GameConfig.GetSharpnessReach(level)) .. " Jangkauan"
	end
	return ""
end

-- Monster Archetypes by Depth
GameConfig.MonsterTypes = {
	{
		id = "CaveSlime",
		name = "Slime Goa",
		minDepth = 0,
		hpMult = 1.0,
		dmgMult = 1.0,
		speed = 11,
		color = Color3.fromRGB(90, 210, 105),
		size = Vector3.new(3.2, 2.4, 3.2),
	},
	{
		id = "StoneGoblin",
		name = "Goblin Batu",
		minDepth = 40,
		hpMult = 1.45,
		dmgMult = 1.25,
		speed = 14.5,
		color = Color3.fromRGB(130, 138, 120),
		size = Vector3.new(2.8, 4.2, 2.2),
	},
	{
		id = "CrystalGolem",
		name = "Golem Kristal",
		minDepth = 100,
		hpMult = 2.2,
		dmgMult = 1.6,
		speed = 10.5,
		color = Color3.fromRGB(70, 215, 255),
		size = Vector3.new(4.2, 5.5, 3.6),
	},
	{
		id = "MagmaHound",
		name = "Anjing Magma",
		minDepth = 175,
		hpMult = 2.8,
		dmgMult = 2.0,
		speed = 17.5,
		color = Color3.fromRGB(255, 95, 35),
		size = Vector3.new(3.4, 3.2, 4.4),
	},
	{
		id = "AbyssalWarden",
		name = "Penjaga Abyssal",
		minDepth = 300,
		hpMult = 3.8,
		dmgMult = 2.5,
		speed = 15.5,
		color = Color3.fromRGB(170, 65, 255),
		size = Vector3.new(4.4, 6.2, 3.8),
	},
}

function GameConfig.GetMonsterStatsAtDepth(depthMeters: number)
	local pool = {}
	for _, m in ipairs(GameConfig.MonsterTypes) do
		if depthMeters >= m.minDepth then
			table.insert(pool, m)
		end
	end
	local chosen = pool[math.random(1, #pool)]
	local depthFactor = 1 + (depthMeters / 25) * 0.45 + ((depthMeters / 100) ^ 1.35) * 0.5
	local hp = math.floor(35 * chosen.hpMult * depthFactor)
	local dmg = math.floor(8 * chosen.dmgMult * (1 + (depthMeters / 35) * 0.35))
	local goldDrop = math.floor(14 * chosen.hpMult * (1 + depthMeters * 0.032))

	return {
		template = chosen,
		maxHP = hp,
		damage = dmg,
		goldReward = goldDrop,
		depth = depthMeters,
	}
end

-- ============================================================
-- ZONA MONSTER BERDASARKAN KEDALAMAN GOA (3 zona)
-- Zona 1 (<75m): monster kroco/goa dangkal | Zona 2 (75-200m): monster elit | Zona 3 (>200m): ruang boss
-- modelIds = Asset ID model monster yang dimuat otomatis oleh server (InsertService)
-- ============================================================
GameConfig.MonsterZones = {
	{
		id = 1,
		name = "Goa Dangkal",
		maxDepth = 75,
		modelIds = { 122758292891191, 120601084165387, 13634789164 },
		hpMult = 1.0,
		dmgMult = 1.0,
		speed = 11,
		targetHeight = 5,
	},
	{
		id = 2,
		name = "Goa Dalam",
		maxDepth = 200,
		modelIds = { 113019079921693, 305333994, 217734325 },
		hpMult = 2.3,
		dmgMult = 1.7,
		speed = 12.5,
		targetHeight = 7.5,
	},
	{
		id = 3,
		name = "Ruang Boss",
		maxDepth = math.huge,
		modelIds = { 131737374494831 }, -- Boss Dragon (7860215611) dihapus
		hpMult = 7,
		dmgMult = 2.6,
		speed = 13,
		targetHeight = 13,
		isBossZone = true,
	},
}

function GameConfig.GetMonsterZone(depthMeters: number)
	for _, z in ipairs(GameConfig.MonsterZones) do
		if depthMeters < z.maxDepth then
			return z
		end
	end
	return GameConfig.MonsterZones[#GameConfig.MonsterZones]
end

-- ============================================================
-- NAMA TAMPILAN MONSTER (mudah diganti)
-- Dipakai untuk m.Name, atribut DisplayName/MonsterName, label HP di atas
-- kepala, dan notifikasi spawn/kalah.
-- ============================================================
GameConfig.MonsterNames = {
	-- Zona 1 - Kroco (Goa Dangkal)
	[122758292891191] = "Cave Crawler",
	[120601084165387] = "Gloom Goblin",
	[13634789164] = "Decayed Watcher",
	-- Zona 2 - Menengah / Elit (Goa Dalam)
	[113019079921693] = "Deepcave Orc Raider",
	[305333994] = "Stonehide Golem",
	[217734325] = "Abyssal Brute",
	-- Zona 3 - Boss (Ujung Goa / Boss Room)
	[131737374494831] = "Malakor, Lord of the Abyss",
	-- [7860215611] Boss Dragon dihapus
}

-- Alias berdasarkan potongan nama model asli (prioritas DI ATAS pemetaan ID).
-- Catatan: ID 131737374494831 adalah model "Hajoon", jadi tampil sebagai
-- "Hajoon, Sovereign of the Abyss". Hapus baris ini bila ingin nama ID
-- ("Malakor, Lord of the Abyss") yang dipakai.
GameConfig.MonsterNameAliases = {
	Hajoon = "Hajoon, Sovereign of the Abyss",
}

function GameConfig.GetMonsterDisplayName(assetId: number?, originalName: string?): string
	local n = originalName or ""
	for key, alias in pairs(GameConfig.MonsterNameAliases) do
		if n:find(key, 1, true) then
			return alias
		end
	end
	if assetId and GameConfig.MonsterNames[assetId] then
		return GameConfig.MonsterNames[assetId]
	end
	return n ~= "" and n or "Monster Goa"
end

function GameConfig.GetZoneMonsterStats(depthMeters: number, zoneOverride)
	local zone = zoneOverride or GameConfig.GetMonsterZone(depthMeters)
	local depthFactor = 1 + (depthMeters / 25) * 0.45 + ((depthMeters / 100) ^ 1.35) * 0.5
	return {
		zone = zone,
		maxHP = math.floor(35 * zone.hpMult * depthFactor),
		damage = math.floor(8 * zone.dmgMult * (1 + (depthMeters / 35) * 0.35)),
		goldReward = math.floor(14 * zone.hpMult * (1 + depthMeters * 0.032)),
		depth = depthMeters,
	}
end

-- Ruang boss: arena melebar 2x di zona 3 (mulai segmen 8 / 200m, tiap 6 segmen)
GameConfig.BOSS_ARENA_FIRST_SEG = 8
GameConfig.BOSS_ARENA_INTERVAL = 6
GameConfig.BOSS_ARENA_WIDTH_MULT = 2
GameConfig.BOSS_RESPAWN_COOLDOWN = 180 -- detik jeda setelah boss kalah sebelum bisa dipanggil lagi

function GameConfig.IsBossArenaSegment(segIdx: number): boolean
	if segIdx < GameConfig.BOSS_ARENA_FIRST_SEG then
		return false
	end
	return (segIdx - GameConfig.BOSS_ARENA_FIRST_SEG) % GameConfig.BOSS_ARENA_INTERVAL == 0
end

-- Daily Quest Definitions
GameConfig.DailyQuestTemplates = {
	{
		id = "loot_treasures",
		title = "Pemburu Harta Goa",
		desc = "Kumpulkan harta jarahan di dalam goa",
		statKey = "looted",
		target = 12,
		rewardGold = 350,
	},
	{
		id = "kill_monsters",
		title = "Penakluk Monster",
		desc = "Kalahkan monster penghuni goa",
		statKey = "kills",
		target = 8,
		rewardGold = 450,
	},
	{
		id = "sell_gold",
		title = "Pedagang Andal",
		desc = "Jual harta dari plot ke pedagang",
		statKey = "soldCount",
		target = 10,
		rewardGold = 500,
	},
	{
		id = "reach_depth",
		title = "Penjelajah Kedalaman",
		desc = "Capai kedalaman goa minimal 75m",
		statKey = "maxDepthToday",
		target = 75,
		rewardGold = 650,
	},
}

function GameConfig.GetCurrentDayKey(): string
	local t = os.date("!*t")
	return string.format("%04d-%02d-%02d", t.year, t.month, t.day)
end

function GameConfig.FormatNumber(n: number): string
	local formatted = tostring(math.floor(n))
	while true do
		local k
		formatted, k = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
		if k == 0 then break end
	end
	return formatted
end

return GameConfig
