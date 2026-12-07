-- WorldBoundary: dinding gunung raksasa mengelilingi hub.
-- Self-healing: dibangun ulang tiap server start supaya tidak bisa rusak permanen.
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

-- Properti ini ber-security PluginSecurity: Script biasa tidak boleh menulisnya
-- (error "lacking capability PluginOrOpenCloud"). Nilai -1e6 juga di-clamp engine ke -50000.
-- Dibungkus pcall agar WorldBoundary tidak berhenti (dinding tetap dibangun) bila ditolak.
pcall(function()
	Workspace.FallenPartsDestroyHeight = -1e6
end)

local CENTER = Vector3.new(0, 0, 7)
local RADIUS = 94
local COLLIDE_RADIUS = 91
local SEGMENTS = 16
local SKIP_INDEX = 13 -- celah gerbang gua (arah -Z)

local folder = Workspace:FindFirstChild("WorldBoundary")
if folder then folder:Destroy() end

folder = Instance.new("Folder")
folder.Name = "WorldBoundary"
folder.Parent = Workspace

local function makePart(name, size, cf, color, material, canCollide, canQuery, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Slate
	p.CanCollide = canCollide == true
	p.CanQuery = canQuery == true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = folder
	if transparency then p.Transparency = transparency end
	return p
end

local chord = 2 * RADIUS * math.sin(math.pi / SEGMENTS)
local collideChord = 2 * COLLIDE_RADIUS * math.sin(math.pi / SEGMENTS)

for i = 1, SEGMENTS do
	if i ~= SKIP_INDEX then
		local angle = ((i - 1) / SEGMENTS) * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local pos = CENTER + dir * RADIUS
		local cf = CFrame.lookAt(Vector3.new(pos.X, 0, pos.Z), Vector3.new(pos.X + tangent.X, 0, pos.Z + tangent.Z))

		-- Kaki tebing (talus)
		makePart("BoundaryBase", Vector3.new(18, 34, chord + 4), cf * CFrame.new(0, 10, 0), Color3.fromRGB(62, 60, 66), Enum.Material.Rock, false, false)
		-- Tebing utama
		makePart("BoundaryCliff", Vector3.new(12, 118, chord + 2), cf * CFrame.new(0, 70, 0), Color3.fromRGB(52, 50, 58), Enum.Material.Slate, false, false)
		-- Puncak menjulang, tiap 2 segmen
		if i % 2 == 0 then
			makePart("BoundaryPeak", Vector3.new(22, 62, chord * 0.72), cf * CFrame.new(0, 158, 3) * CFrame.Angles(math.rad(6), math.rad(i * 7), math.rad(-4)), Color3.fromRGB(43, 41, 49), Enum.Material.Rock, false, false)
		end
		-- Dinding collision tak terlihat (blok kamera + pemain)
		local cpos = CENTER + dir * COLLIDE_RADIUS
		local ccf = CFrame.lookAt(Vector3.new(cpos.X, 0, cpos.Z), Vector3.new(cpos.X + tangent.X, 0, cpos.Z + tangent.Z))
		makePart("BoundaryCollision", Vector3.new(6, 230, collideChord + 2), ccf * CFrame.new(0, 105, 0), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, true, true, 1)
	end
end

-- Gerbang gua: dua tebing penjaga + lengkungan batu di atas jalur masuk resmi.
local gateZ = CENTER.Z - COLLIDE_RADIUS + 2
for _, side in ipairs({ -1, 1 }) do
	local x = side * 21
	makePart("GateCliff", Vector3.new(12, 96, 18), CFrame.new(x, 42, gateZ), Color3.fromRGB(66, 62, 70), Enum.Material.Rock, false, false)
	makePart("GateCollision", Vector3.new(12, 200, 18), CFrame.new(x, 96, gateZ), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, true, true, 1)
	makePart("GatePillar", Vector3.new(6, 30, 6), CFrame.new(side * 12, 12, gateZ + 1), Color3.fromRGB(78, 72, 80), Enum.Material.Slate, false, false)
end
makePart("GateLintel", Vector3.new(30, 6, 7), CFrame.new(0, 26, gateZ + 1), Color3.fromRGB(78, 72, 80), Enum.Material.Slate, false, false)

-- Band awan tipis di ketinggian, memberi kesan puncak menembus kabut.
for i = 1, 8 do
	local angle = ((i - 1) / 8) * math.pi * 2 + 0.2
	local pos = CENTER + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (RADIUS + 6)
	makePart("CloudBand", Vector3.new(34, 9, 24), CFrame.new(pos.X, 118 + (i % 3) * 5, pos.Z) * CFrame.Angles(0, angle, 0), Color3.fromRGB(205, 216, 232), Enum.Material.ForceField, false, false, 0.82)
end

-- Anti-stuck: dorong pemain yang keluar batas hub kembali ke dalam.
-- Area goa (z < -70 atau y < -12) tidak disentuh karena dungeon memang di luar cincin.
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, player in ipairs(Players:GetPlayers()) do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and hum and hum.Health > 0 then
				local pos = root.Position
				if pos.Y < -6000 then
					-- Jatuh ke void: kembalikan ke hub, jangan bunuh (dungeon bisa sangat dalam).
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = CFrame.new(CENTER.X, 8, CENTER.Z + 18)
				elseif pos.Y > -12 and pos.Z > -70 then
					local flat = Vector3.new(pos.X - CENTER.X, 0, pos.Z - CENTER.Z)
					local dist = flat.Magnitude
					if dist > COLLIDE_RADIUS + 1 then
						local dir = (dist > 0.01) and flat.Unit or Vector3.new(0, 0, 1)
						local target = CENTER + dir * (COLLIDE_RADIUS - 8)
						local rot = root.CFrame - root.CFrame.Position
						root.CFrame = CFrame.new(Vector3.new(target.X, pos.Y, target.Z)) * rot
					end
				end
			end
		end
	end
end)
