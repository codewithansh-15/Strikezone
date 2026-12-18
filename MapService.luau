--!strict
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MatchDefinitions = require(ReplicatedStorage.Shared.Config.MatchDefinitions)
local Types = require(ReplicatedStorage.Shared.Config.Types)

local MapService = {}

local lobbyFolder: Folder
local practiceFolder: Folder
local activeMapFolder: Folder
local currentMapId: Types.MapId? = nil

local activeSpawnsA: { CFrame } = {}
local activeSpawnsB: { CFrame } = {}
local activeSpawnsFFA: { CFrame } = {}
local practiceSpawns: { CFrame } = {}
local lobbySpawns: { CFrame } = {}

type MovingDummy = { Model: Model, BasePos: Vector3, Amp: number, Speed: number, Phase: number }
type SpinningProp = { Part: BasePart, BaseCF: CFrame, Axis: Vector3, Speed: number }

local movingDummies: { MovingDummy } = {}
local lobbySpinners: { SpinningProp } = {}
local mapSpinners: { SpinningProp } = {}
local pulseNeons: { { Part: BasePart, BaseColor: Color3, Speed: number } } = {}

local function getOrCreateLightingEffect(className: string, name: string): Instance
	local ex = Lighting:FindFirstChild(name)
	if ex and ex.ClassName == className then return ex end
	if ex then ex:Destroy() end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = Lighting
	return inst
end

local function makePart(parent: Instance, name: string, size: Vector3, pos: Vector3, color: Color3, material: Enum.Material, rotDeg: Vector3?, transp: number?, canCollide: boolean?, refl: number?, castShadow: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Material = material
	p.Color = color
	p.Reflectance = refl or 0
	p.Transparency = transp or 0
	p.CanCollide = if canCollide == nil then true else canCollide
	if not p.CanCollide then p.CanQuery = false end
	p.CastShadow = if castShadow == nil then ((transp or 0) < 0.7) else castShadow
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local cf = CFrame.new(pos)
	if rotDeg then
		cf = cf * CFrame.Angles(math.rad(rotDeg.X), math.rad(rotDeg.Y), math.rad(rotDeg.Z))
	end
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function makeWedge(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.Size = size
	w.CFrame = cframe
	w.Color = color
	w.Material = material
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

local function addNeonTrim(parent: Instance, size: Vector3, pos: Vector3, color: Color3, rotDeg: Vector3?): Part
	local p = makePart(parent, "Trim", size, pos, color, Enum.Material.Neon, rotDeg, 0, false, 0, false)
	p.CanQuery = false
	return p
end

local function addSign(parent: Instance, size: Vector3, pos: Vector3, rotDeg: Vector3, bgColor: Color3, text: string, textColor: Color3)
	local board = makePart(parent, "Sign", size, pos, bgColor, Enum.Material.SmoothPlastic, rotDeg, 0, false, 0.1, false)
	board.CanQuery = false
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.LightInfluence = 0.2
		sg.Brightness = 1.4
		sg.Parent = board
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = text
		lbl.TextColor3 = textColor
		lbl.TextScaled = true
		lbl.Parent = sg
	end
end

local function addLightFixture(parent: Instance, pos: Vector3, color: Color3, brightness: number, range: number, isSpotDown: boolean?)
	local housing = makePart(parent, "LightHousing", Vector3.new(2.2, 0.4, 2.2), pos, Color3.fromRGB(28, 32, 40), Enum.Material.Metal, nil, 0, false, 0.2, false)
	local bulb = addNeonTrim(parent, Vector3.new(1.6, 0.18, 1.6), pos + Vector3.new(0, -0.22, 0), color)
	if isSpotDown then
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Bottom
		sl.Color = color
		sl.Brightness = brightness
		sl.Range = range
		sl.Angle = 95
		sl.Shadows = false
		sl.Parent = bulb
	else
		local pl = Instance.new("PointLight")
		pl.Color = color
		pl.Brightness = brightness
		pl.Range = range
		pl.Shadows = false
		pl.Parent = housing
	end
end

local function makeSandbagStack(parent: Instance, origin: Vector3, offset: Vector3, rotY: number)
	local base = CFrame.new(origin + offset) * CFrame.Angles(0, math.rad(rotY), 0)
	local bagColor = Color3.fromRGB(168, 148, 108)
	for row = 0, 2 do
		for col = -2, 2 do
			local bag = Instance.new("Part")
			bag.Anchored = true
			bag.Size = Vector3.new(2.2, 1.0, 1.4)
			bag.Color = if (row + col) % 2 == 0 then bagColor else Color3.fromRGB(154, 134, 96)
			bag.Material = Enum.Material.Fabric
			local xShift = col * 2.15 + (if row % 2 == 1 then 0.9 else 0)
			bag.CFrame = base * CFrame.new(xShift, 0.5 + row * 0.95, 0)
			bag.TopSurface = Enum.SurfaceType.Smooth
			bag.BottomSurface = Enum.SurfaceType.Smooth
			bag.Parent = parent
		end
	end
end

local function makeShippingContainer(parent: Instance, origin: Vector3, offset: Vector3, color: Color3, rotY: number)
	local base = CFrame.new(origin + offset) * CFrame.Angles(0, math.rad(rotY), 0)
	local main = Instance.new("Part")
	main.Name = "Container"
	main.Anchored = true
	main.Size = Vector3.new(18, 9, 8.5)
	main.Color = color
	main.Material = Enum.Material.Metal
	main.Reflectance = 0.14
	main.CFrame = base
	main.Parent = parent
	for i = -7, 7, 2.5 do
		for _, zSide in { -4.3, 4.3 } do
			local rib = Instance.new("Part")
			rib.Anchored = true
			rib.CanCollide = false
			rib.CanQuery = false
			rib.CastShadow = false
			rib.Size = Vector3.new(0.45, 8.6, 0.25)
			rib.Color = color:Lerp(Color3.new(0, 0, 0), 0.22)
			rib.Material = Enum.Material.Metal
			rib.CFrame = base * CFrame.new(i, 0, zSide)
			rib.Parent = parent
		end
	end
end

local function buildPerimeter(folder: Instance, origin: Vector3, halfX: number, halfZ: number, wallH: number, wallColor: Color3, accentColor: Color3, mat: Enum.Material)
	local thick = 4
	makePart(folder, "Floor", Vector3.new(halfX * 2 + thick * 2, 4, halfZ * 2 + thick * 2), origin + Vector3.new(0, -2, 0), wallColor:Lerp(Color3.new(0, 0, 0), 0.28), Enum.Material.Concrete, nil, 0, true, 0.08)
	makePart(folder, "WallN", Vector3.new(halfX * 2 + thick * 2, wallH, thick), origin + Vector3.new(0, wallH / 2, -halfZ - thick / 2), wallColor, mat)
	makePart(folder, "WallS", Vector3.new(halfX * 2 + thick * 2, wallH, thick), origin + Vector3.new(0, wallH / 2, halfZ + thick / 2), wallColor, mat)
	makePart(folder, "WallW", Vector3.new(thick, wallH, halfZ * 2), origin + Vector3.new(-halfX - thick / 2, wallH / 2, 0), wallColor, mat)
	makePart(folder, "WallE", Vector3.new(thick, wallH, halfZ * 2), origin + Vector3.new(halfX + thick / 2, wallH / 2, 0), wallColor, mat)

	local capCol = wallColor:Lerp(Color3.new(0, 0, 0), 0.35)
	makePart(folder, "CapN", Vector3.new(halfX * 2 + thick * 2, 1.4, thick + 1.4), origin + Vector3.new(0, wallH + 0.7, -halfZ - thick / 2), capCol, Enum.Material.Metal, nil, 0, false)
	makePart(folder, "CapS", Vector3.new(halfX * 2 + thick * 2, 1.4, thick + 1.4), origin + Vector3.new(0, wallH + 0.7, halfZ + thick / 2), capCol, Enum.Material.Metal, nil, 0, false)
	makePart(folder, "CapW", Vector3.new(thick + 1.4, 1.4, halfZ * 2), origin + Vector3.new(-halfX - thick / 2, wallH + 0.7, 0), capCol, Enum.Material.Metal, nil, 0, false)
	makePart(folder, "CapE", Vector3.new(thick + 1.4, 1.4, halfZ * 2), origin + Vector3.new(halfX + thick / 2, wallH + 0.7, 0), capCol, Enum.Material.Metal, nil, 0, false)

	addNeonTrim(folder, Vector3.new(halfX * 2, 0.45, 0.35), origin + Vector3.new(0, wallH - 1.5, -halfZ + 0.12), accentColor)
	addNeonTrim(folder, Vector3.new(halfX * 2, 0.45, 0.35), origin + Vector3.new(0, wallH - 1.5, halfZ - 0.12), accentColor)
	addNeonTrim(folder, Vector3.new(0.35, 0.45, halfZ * 2), origin + Vector3.new(-halfX + 0.12, wallH - 1.5, 0), accentColor)
	addNeonTrim(folder, Vector3.new(0.35, 0.45, halfZ * 2), origin + Vector3.new(halfX - 0.12, wallH - 1.5, 0), accentColor)

	for x = -halfX + 22, halfX - 22, 28 do
		for _, zSide in { -halfZ + 0.4, halfZ - 0.4 } do
			makePart(folder, "Pilaster", Vector3.new(3.2, wallH, 1.0), origin + Vector3.new(x, wallH / 2, zSide), capCol, Enum.Material.Metal, nil, 0, false)
		end
	end
end

local function makeMirroredCover(folder: Instance, origin: Vector3, size: Vector3, offset: Vector3, color: Color3, mat: Enum.Material, rotY: number?, refl: number?)
	local r1 = rotY and Vector3.new(0, rotY, 0) or nil
	local r2 = rotY and Vector3.new(0, -rotY, 0) or nil
	makePart(folder, "Cover", size, origin + offset, color, mat, r1, 0, true, refl)
	makePart(folder, "Cover", size, origin + Vector3.new(-offset.X, offset.Y, -offset.Z), color, mat, r2, 0, true, refl)
end

local function setDefaultSpawns(origin: Vector3, zOffset: number)
	activeSpawnsA = {}
	activeSpawnsB = {}
	activeSpawnsFFA = {}
	for _, x in { -18, -6, 6, 18 } do
		table.insert(activeSpawnsA, CFrame.lookAt(origin + Vector3.new(x, 3.8, zOffset), origin + Vector3.new(0, 3.8, 0)))
		table.insert(activeSpawnsB, CFrame.lookAt(origin + Vector3.new(-x, 3.8, -zOffset), origin + Vector3.new(0, 3.8, 0)))
	end
	for _, off in {
		Vector3.new(-54, 3.8, -54), Vector3.new(54, 3.8, -54), Vector3.new(-54, 3.8, 54), Vector3.new(54, 3.8, 54),
		Vector3.new(0, 3.8, -60), Vector3.new(0, 3.8, 60), Vector3.new(-60, 3.8, 0), Vector3.new(60, 3.8, 0),
	} do
		table.insert(activeSpawnsFFA, CFrame.lookAt(origin + off, origin + Vector3.new(0, 3.8, 0)))
	end
end

local function configureLighting(cfg: {
	ClockTime: number, Brightness: number, Ambient: Color3, OutdoorAmbient: Color3,
	FogColor: Color3, FogEnd: number, Exposure: number,
	AtmoDensity: number, AtmoColor: Color3, AtmoDecay: Color3, AtmoHaze: number,
	BloomInt: number, BloomSize: number, BloomThresh: number,
	CCSat: number, CCContrast: number, CCTint: Color3, SunRaysInt: number,
})
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.22
	Lighting.EnvironmentDiffuseScale = 0.85
	Lighting.EnvironmentSpecularScale = 0.92
	Lighting.ClockTime = cfg.ClockTime
	Lighting.Brightness = cfg.Brightness
	Lighting.Ambient = cfg.Ambient
	Lighting.OutdoorAmbient = cfg.OutdoorAmbient
	Lighting.FogColor = cfg.FogColor
	Lighting.FogEnd = cfg.FogEnd
	Lighting.ExposureCompensation = cfg.Exposure

	local atmo = getOrCreateLightingEffect("Atmosphere", "StrikezoneAtmosphere") :: Atmosphere
	atmo.Density = cfg.AtmoDensity
	atmo:SetAttribute("BaseDensity", cfg.AtmoDensity)
	atmo.Offset = 0.22
	atmo.Color = cfg.AtmoColor
	atmo.Decay = cfg.AtmoDecay
	atmo.Glare = 0.25
	atmo.Haze = cfg.AtmoHaze

	local bloom = getOrCreateLightingEffect("BloomEffect", "StrikezoneBloom") :: BloomEffect
	bloom.Intensity = cfg.BloomInt
	bloom.Size = cfg.BloomSize
	bloom.Threshold = cfg.BloomThresh

	local cc = getOrCreateLightingEffect("ColorCorrectionEffect", "StrikezoneColor") :: ColorCorrectionEffect
	cc.Saturation = cfg.CCSat
	cc.Contrast = cfg.CCContrast
	cc.Brightness = 0.03
	cc.TintColor = cfg.CCTint

	local sun = getOrCreateLightingEffect("SunRaysEffect", "StrikezoneSunRays") :: SunRaysEffect
	sun.Intensity = cfg.SunRaysInt
	sun.Spread = 0.72
end

function MapService.ApplyLobbyLighting()
	configureLighting({
		ClockTime = 20.6, Brightness = 2.3,
		Ambient = Color3.fromRGB(62, 78, 112), OutdoorAmbient = Color3.fromRGB(80, 102, 142),
		FogColor = Color3.fromRGB(16, 22, 38), FogEnd = 900, Exposure = 0.12,
		AtmoDensity = 0.28, AtmoColor = Color3.fromRGB(92, 138, 210), AtmoDecay = Color3.fromRGB(28, 38, 72), AtmoHaze = 1.6,
		BloomInt = 0.55, BloomSize = 22, BloomThresh = 1.05,
		CCSat = 0.14, CCContrast = 0.12, CCTint = Color3.fromRGB(238, 246, 255), SunRaysInt = 0.04,
	})
end

function MapService.ApplyPracticeLighting()
	configureLighting({
		ClockTime = 11.2, Brightness = 2.7,
		Ambient = Color3.fromRGB(110, 124, 142), OutdoorAmbient = Color3.fromRGB(140, 156, 178),
		FogColor = Color3.fromRGB(190, 212, 232), FogEnd = 820, Exposure = 0.05,
		AtmoDensity = 0.2, AtmoColor = Color3.fromRGB(192, 218, 242), AtmoDecay = Color3.fromRGB(122, 158, 198), AtmoHaze = 0.8,
		BloomInt = 0.35, BloomSize = 18, BloomThresh = 1.15,
		CCSat = 0.08, CCContrast = 0.08, CCTint = Color3.fromRGB(248, 252, 255), SunRaysInt = 0.10,
	})
end

local function applyMapLighting(mapId: Types.MapId?)
	if mapId == "NeonDistrict" then
		configureLighting({
			ClockTime = 0.2, Brightness = 1.9,
			Ambient = Color3.fromRGB(52, 48, 86), OutdoorAmbient = Color3.fromRGB(68, 56, 112),
			FogColor = Color3.fromRGB(22, 16, 42), FogEnd = 460, Exposure = 0.18,
			AtmoDensity = 0.38, AtmoColor = Color3.fromRGB(118, 58, 168), AtmoDecay = Color3.fromRGB(26, 20, 56), AtmoHaze = 2.4,
			BloomInt = 0.85, BloomSize = 26, BloomThresh = 0.92,
			CCSat = 0.22, CCContrast = 0.16, CCTint = Color3.fromRGB(245, 236, 255), SunRaysInt = 0.0,
		})
	elseif mapId == "DesertOutpost" then
		configureLighting({
			ClockTime = 16.3, Brightness = 3.0,
			Ambient = Color3.fromRGB(122, 102, 78), OutdoorAmbient = Color3.fromRGB(154, 126, 92),
			FogColor = Color3.fromRGB(228, 192, 144), FogEnd = 740, Exposure = 0.06,
			AtmoDensity = 0.30, AtmoColor = Color3.fromRGB(238, 194, 138), AtmoDecay = Color3.fromRGB(198, 132, 76), AtmoHaze = 1.8,
			BloomInt = 0.42, BloomSize = 20, BloomThresh = 1.15,
			CCSat = 0.16, CCContrast = 0.12, CCTint = Color3.fromRGB(255, 242, 224), SunRaysInt = 0.18,
		})
	elseif mapId == "ArcticBase" then
		configureLighting({
			ClockTime = 10.2, Brightness = 2.6,
			Ambient = Color3.fromRGB(120, 142, 168), OutdoorAmbient = Color3.fromRGB(150, 176, 204),
			FogColor = Color3.fromRGB(198, 220, 244), FogEnd = 580, Exposure = 0.02,
			AtmoDensity = 0.34, AtmoColor = Color3.fromRGB(196, 224, 250), AtmoDecay = Color3.fromRGB(110, 154, 205), AtmoHaze = 1.9,
			BloomInt = 0.45, BloomSize = 22, BloomThresh = 1.1,
			CCSat = 0.10, CCContrast = 0.12, CCTint = Color3.fromRGB(236, 248, 255), SunRaysInt = 0.14,
		})
	elseif mapId == "IndustrialZone" then
		configureLighting({
			ClockTime = 17.7, Brightness = 2.2,
			Ambient = Color3.fromRGB(98, 82, 68), OutdoorAmbient = Color3.fromRGB(126, 98, 76),
			FogColor = Color3.fromRGB(134, 98, 72), FogEnd = 540, Exposure = 0.1,
			AtmoDensity = 0.36, AtmoColor = Color3.fromRGB(186, 128, 82), AtmoDecay = Color3.fromRGB(82, 52, 38), AtmoHaze = 2.1,
			BloomInt = 0.58, BloomSize = 24, BloomThresh = 1.0,
			CCSat = 0.15, CCContrast = 0.14, CCTint = Color3.fromRGB(255, 238, 218), SunRaysInt = 0.16,
		})
	else
		configureLighting({
			ClockTime = 19.8, Brightness = 2.4,
			Ambient = Color3.fromRGB(70, 86, 114), OutdoorAmbient = Color3.fromRGB(90, 108, 142),
			FogColor = Color3.fromRGB(20, 28, 46), FogEnd = 680, Exposure = 0.1,
			AtmoDensity = 0.25, AtmoColor = Color3.fromRGB(88, 136, 205), AtmoDecay = Color3.fromRGB(28, 42, 74), AtmoHaze = 1.4,
			BloomInt = 0.62, BloomSize = 24, BloomThresh = 1.0,
			CCSat = 0.14, CCContrast = 0.14, CCTint = Color3.fromRGB(238, 248, 255), SunRaysInt = 0.05,
		})
	end
end

local function buildLobby()
	lobbyFolder:ClearAllChildren()
	lobbySpawns = {}
	lobbySpinners = {}
	local origin = MatchDefinitions.LobbyCenter

	makePart(lobbyFolder, "LobbyFloor", Vector3.new(116, 4, 116), origin + Vector3.new(0, -2, 0), Color3.fromRGB(18, 22, 32), Enum.Material.SmoothPlastic, nil, 0, true, 0.22)
	makePart(lobbyFolder, "UnderHull", Vector3.new(92, 6, 92), origin + Vector3.new(0, -7, 0), Color3.fromRGB(12, 16, 24), Enum.Material.Metal, nil, 0, false, 0.3)
	for i = -40, 40, 20 do
		makePart(lobbyFolder, "DeckLineX", Vector3.new(110, 0.08, 0.35), origin + Vector3.new(0, 0.04, i), Color3.fromRGB(36, 46, 66), Enum.Material.Metal, nil, 0, false, 0.3, false)
		makePart(lobbyFolder, "DeckLineZ", Vector3.new(0.35, 0.08, 110), origin + Vector3.new(i, 0.04, 0), Color3.fromRGB(36, 46, 66), Enum.Material.Metal, nil, 0, false, 0.3, false)
	end

	local pad = makePart(lobbyFolder, "CenterPad", Vector3.new(1.0, 32, 32), origin + Vector3.new(0, 0.3, 0), Color3.fromRGB(28, 34, 48), Enum.Material.Metal, Vector3.new(0, 0, 90), 0, true, 0.4)
	pad.Shape = Enum.PartType.Cylinder
	local ring = makePart(lobbyFolder, "HoloRing", Vector3.new(0.4, 34, 34), origin + Vector3.new(0, 0.35, 0), Color3.fromRGB(0, 215, 255), Enum.Material.Neon, Vector3.new(0, 0, 90), 0.2, false, 0, false)
	ring.Shape = Enum.PartType.Cylinder

	local holo = makePart(lobbyFolder, "HoloCore", Vector3.new(4.2, 4.2, 4.2), origin + Vector3.new(0, 12.5, -14), Color3.fromRGB(0, 225, 255), Enum.Material.ForceField, Vector3.new(45, 0, 45), 0.2, false, 0, false)
	table.insert(lobbySpinners, { Part = holo, BaseCF = holo.CFrame, Axis = Vector3.new(0, 1, 0), Speed = 1.1 })
	local holoRing = makePart(lobbyFolder, "HoloOrbit", Vector3.new(8.5, 0.3, 8.5), origin + Vector3.new(0, 12.5, -14), Color3.fromRGB(255, 86, 130), Enum.Material.Neon, Vector3.new(18, 0, 0), 0.35, false, 0, false)
	table.insert(lobbySpinners, { Part = holoRing, BaseCF = holoRing.CFrame, Axis = Vector3.new(0, 1, 0), Speed = -1.6 })

	for _, cx in { -50, 50 } do
		for _, cz in { -50, 50 } do
			makePart(lobbyFolder, "Pylon", Vector3.new(4.5, 24, 4.5), origin + Vector3.new(cx, 12, cz), Color3.fromRGB(26, 32, 44), Enum.Material.Metal, nil, 0, true, 0.3)
			addNeonTrim(lobbyFolder, Vector3.new(0.45, 20, 0.45), origin + Vector3.new(cx + (if cx > 0 then -2.3 else 2.3), 12, cz), Color3.fromRGB(0, 210, 255))
			addLightFixture(lobbyFolder, origin + Vector3.new(cx, 24.4, cz), Color3.fromRGB(115, 205, 255), 2.5, 48, false)
		end
	end

	for _, side in { Vector3.new(0, 3.6, 57), Vector3.new(0, 3.6, -57) } do
		makePart(lobbyFolder, "GlassRail", Vector3.new(114, 7.2, 0.8), origin + side, Color3.fromRGB(110, 185, 235), Enum.Material.Glass, nil, 0.72, true, 0.35, false)
	end
	for _, side in { Vector3.new(57, 3.6, 0), Vector3.new(-57, 3.6, 0) } do
		makePart(lobbyFolder, "GlassRail", Vector3.new(0.8, 7.2, 114), origin + side, Color3.fromRGB(110, 185, 235), Enum.Material.Glass, nil, 0.72, true, 0.35, false)
	end

	local arch = makePart(lobbyFolder, "Arch", Vector3.new(46, 17, 3.4), origin + Vector3.new(0, 9.5, -42), Color3.fromRGB(20, 25, 36), Enum.Material.Metal, nil, 0, true, 0.38)
	makePart(lobbyFolder, "ArchBase", Vector3.new(52, 2, 7), origin + Vector3.new(0, 1, -42), Color3.fromRGB(28, 34, 48), Enum.Material.Metal)
	addNeonTrim(lobbyFolder, Vector3.new(47, 0.65, 3.8), origin + Vector3.new(0, 18.2, -42), Color3.fromRGB(0, 215, 255))
	addNeonTrim(lobbyFolder, Vector3.new(47, 0.45, 3.8), origin + Vector3.new(0, 2.2, -42), Color3.fromRGB(255, 82, 108))
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.LightInfluence = 0.1
		sg.Brightness = 1.6
		sg.Parent = arch
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = "STRIKEZONE"
		lbl.TextColor3 = Color3.fromRGB(238, 250, 255)
		lbl.TextScaled = true
		lbl.Parent = sg
	end

	for _, x in { -14, -5, 5, 14 } do
		local sp = Instance.new("SpawnLocation")
		sp.Anchored = true
		sp.Neutral = true
		sp.Duration = 0
		sp.CanCollide = false
		sp.Transparency = 1
		sp.Size = Vector3.new(4, 1, 4)
		sp.CFrame = CFrame.lookAt(origin + Vector3.new(x, 3.5, 22), origin + Vector3.new(0, 3.5, -20))
		sp.Parent = lobbyFolder
		table.insert(lobbySpawns, sp.CFrame)
	end
end

local function spawnDummy(basePos: Vector3, labelText: string, moveAmp: number?, moveSpeed: number?, phase: number?)
	local model = Instance.new("Model")
	model.Name = `Target_{labelText}`

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 100
	hum.Health = 100
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"; root.Anchored = true; root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1; root.CanQuery = false; root.Position = basePos + Vector3.new(0, 3, 0); root.Parent = model

	local torso = Instance.new("Part")
	torso.Name = "UpperTorso"; torso.Anchored = true; torso.Size = Vector3.new(2.2, 2.5, 1.15)
	torso.Color = Color3.fromRGB(48, 56, 70); torso.Material = Enum.Material.Metal; torso.Reflectance = 0.25
	torso.Position = basePos + Vector3.new(0, 3.15, 0); torso.Parent = model

	local plate = Instance.new("Part")
	plate.Name = "TargetPlate"; plate.Anchored = true; plate.CanCollide = false; plate.CanQuery = false
	plate.Size = Vector3.new(1.3, 1.3, 0.2); plate.Color = Color3.fromRGB(255, 78, 86); plate.Material = Enum.Material.Neon
	plate.Position = basePos + Vector3.new(0, 3.2, 0.6); plate.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"; head.Anchored = true; head.Shape = Enum.PartType.Ball; head.Size = Vector3.new(1.5, 1.5, 1.5)
	head.Color = Color3.fromRGB(255, 208, 70); head.Material = Enum.Material.SmoothPlastic
	head.Position = basePos + Vector3.new(0, 5.2, 0); head.Parent = model

	local visor = Instance.new("Part")
	visor.Name = "Visor"; visor.Anchored = true; visor.CanCollide = false; visor.CanQuery = false
	visor.Size = Vector3.new(1.15, 0.4, 0.5); visor.Color = Color3.fromRGB(0, 225, 255); visor.Material = Enum.Material.Neon
	visor.Position = basePos + Vector3.new(0, 5.25, 0.55); visor.Parent = model

	local legs = Instance.new("Part")
	legs.Name = "LowerTorso"; legs.Anchored = true; legs.Size = Vector3.new(1.7, 1.8, 0.9)
	legs.Color = Color3.fromRGB(32, 38, 48); legs.Material = Enum.Material.Metal
	legs.Position = basePos + Vector3.new(0, 0.95, 0); legs.Parent = model

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(92, 28); bb.StudsOffset = Vector3.new(0, 2.2, 0); bb.AlwaysOnTop = false; bb.Parent = head
	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.fromScale(1, 0.58); txt.BackgroundTransparency = 1; txt.Font = Enum.Font.GothamBlack
	txt.Text = labelText; txt.TextColor3 = Color3.fromRGB(240, 248, 255); txt.TextStrokeTransparency = 0.5; txt.TextScaled = true; txt.Parent = bb
	local barBg = Instance.new("Frame")
	barBg.Size = UDim2.fromScale(1, 0.25); barBg.Position = UDim2.fromScale(0, 0.72)
	barBg.BackgroundColor3 = Color3.fromRGB(16, 20, 26); barBg.BorderSizePixel = 0; barBg.Parent = bb
	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(1, 1); barFill.BackgroundColor3 = Color3.fromRGB(255, 86, 86); barFill.BorderSizePixel = 0; barFill.Parent = barBg

	hum.HealthChanged:Connect(function(hp)
		barFill.Size = UDim2.fromScale(math.clamp(hp / hum.MaxHealth, 0, 1), 1)
		plate.Color = Color3.new(1, 1, 1)
		task.delay(0.08, function()
			if plate.Parent then plate.Color = Color3.fromRGB(255, 78, 86) end
		end)
	end)

	model.PrimaryPart = root
	model.Parent = practiceFolder

	local entry: MovingDummy? = nil
	if moveAmp and moveAmp > 0 then
		entry = { Model = model, BasePos = basePos, Amp = moveAmp, Speed = moveSpeed or 1.6, Phase = phase or 0 }
		table.insert(movingDummies, entry)
	end

	hum.Died:Connect(function()
		if entry then
			local idx = table.find(movingDummies, entry)
			if idx then table.remove(movingDummies, idx) end
		end
		task.delay(1.8, function()
			if model.Parent then model:Destroy() end
			spawnDummy(basePos, labelText, moveAmp, moveSpeed, phase)
		end)
	end)
end

local function buildPracticeRange()
	practiceFolder:ClearAllChildren()
	movingDummies = {}
	practiceSpawns = {}
	local origin = MatchDefinitions.PracticeCenter

	buildPerimeter(practiceFolder, origin, 58, 88, 24, Color3.fromRGB(38, 44, 56), Color3.fromRGB(68, 242, 168), Enum.Material.Concrete)
	addSign(practiceFolder, Vector3.new(38, 6, 1.2), origin + Vector3.new(0, 18, -87), Vector3.zero, Color3.fromRGB(16, 22, 30), "AIM & MOVEMENT RANGE", Color3.fromRGB(70, 245, 175))

	makePart(practiceFolder, "FiringLine", Vector3.new(108, 0.16, 1.2), origin + Vector3.new(0, 0.08, 45), Color3.fromRGB(0, 220, 255), Enum.Material.Neon, nil, 0.1, false, 0, false)
	for _, dist in { 18, 30, 48, 65, 80 } do
		makePart(practiceFolder, "LaneStrip", Vector3.new(72, 0.08, 0.4), origin + Vector3.new(-16, 0.05, 45 - dist), Color3.fromRGB(92, 108, 130), Enum.Material.SmoothPlastic, nil, 0, false, 0, false)
	end
	makePart(practiceFolder, "Rail1", Vector3.new(28, 0.25, 1.0), origin + Vector3.new(-8, 0.12, -16), Color3.fromRGB(0, 210, 255), Enum.Material.Metal, nil, 0, false)
	makePart(practiceFolder, "Rail2", Vector3.new(36, 0.25, 1.0), origin + Vector3.new(-4, 0.12, -35), Color3.fromRGB(0, 210, 255), Enum.Material.Metal, nil, 0, false)

	for _, z in { 30, 0, -30, -60 } do
		addLightFixture(practiceFolder, origin + Vector3.new(0, 22, z), Color3.fromRGB(220, 240, 255), 2.0, 56, true)
	end

	-- Slide gate calibrated with 5.3-stud clearance so tall R15 bundles slide smoothly underneath
	makePart(practiceFolder, "SlideGatePostL", Vector3.new(1.5, 12, 2), origin + Vector3.new(28, 6, 10), Color3.fromRGB(32, 38, 48), Enum.Material.Metal)
	makePart(practiceFolder, "SlideGatePostR", Vector3.new(1.5, 12, 2), origin + Vector3.new(44, 6, 10), Color3.fromRGB(32, 38, 48), Enum.Material.Metal)
	makePart(practiceFolder, "SlideGate", Vector3.new(17.5, 6.8, 2), origin + Vector3.new(36, 8.7, 10), Color3.fromRGB(0, 175, 225), Enum.Material.Metal, nil, 0, true, 0.3)
	addNeonTrim(practiceFolder, Vector3.new(17.5, 0.36, 2.2), origin + Vector3.new(36, 5.3, 10), Color3.fromRGB(255, 200, 62))
	makePart(practiceFolder, "JumpBox1", Vector3.new(9, 3.5, 8), origin + Vector3.new(36, 1.75, -10), Color3.fromRGB(54, 62, 78), Enum.Material.Concrete)
	makePart(practiceFolder, "JumpBox2", Vector3.new(9, 6.5, 8), origin + Vector3.new(36, 3.25, -26), Color3.fromRGB(54, 62, 78), Enum.Material.Concrete)
	makePart(practiceFolder, "JumpBox3", Vector3.new(9, 9.5, 8), origin + Vector3.new(36, 4.75, -42), Color3.fromRGB(54, 62, 78), Enum.Material.Concrete)

	spawnDummy(origin + Vector3.new(-26, 0, 27), "18M", 0)
	spawnDummy(origin + Vector3.new(-10, 0, 15), "30M", 0)
	spawnDummy(origin + Vector3.new(8, 0, -3), "48M", 0)
	spawnDummy(origin + Vector3.new(-24, 0, -20), "65M", 0)
	spawnDummy(origin + Vector3.new(0, 0, -35), "80M", 0)
	spawnDummy(origin + Vector3.new(-8, 0, -16), "MOVE-1", 12, 1.8, 0)
	spawnDummy(origin + Vector3.new(-4, 0, -35), "MOVE-2", 16, 2.4, 1.7)

	for _, x in { -18, -6, 6, 18 } do
		table.insert(practiceSpawns, CFrame.lookAt(origin + Vector3.new(x, 3.8, 60), origin + Vector3.new(0, 3.8, -20)))
	end
end

local function buildCyberArena(origin: Vector3)
	buildPerimeter(activeMapFolder, origin, 78, 88, 24, Color3.fromRGB(24, 30, 42), Color3.fromRGB(0, 212, 255), Enum.Material.SmoothPlastic)
	for x = -60, 60, 20 do
		makePart(activeMapFolder, "FloorGrid", Vector3.new(0.35, 0.06, 174), origin + Vector3.new(x, 0.03, 0), Color3.fromRGB(36, 48, 68), Enum.Material.Metal, nil, 0, false, 0.25, false)
	end
	addNeonTrim(activeMapFolder, Vector3.new(86, 0.18, 2.6), origin + Vector3.new(0, 0.09, 64), Color3.fromRGB(0, 210, 255))
	addNeonTrim(activeMapFolder, Vector3.new(86, 0.18, 2.6), origin + Vector3.new(0, 0.09, -64), Color3.fromRGB(255, 80, 92))
	addSign(activeMapFolder, Vector3.new(26, 6, 1), origin + Vector3.new(0, 16, 87), Vector3.zero, Color3.fromRGB(16, 22, 34), "ALPHA BASE", Color3.fromRGB(0, 220, 255))
	addSign(activeMapFolder, Vector3.new(26, 6, 1), origin + Vector3.new(0, 16, -87), Vector3.zero, Color3.fromRGB(34, 18, 24), "BRAVO BASE", Color3.fromRGB(255, 86, 98))

	makePart(activeMapFolder, "MidDeck", Vector3.new(30, 7, 22), origin + Vector3.new(0, 3.5, 0), Color3.fromRGB(40, 48, 62), Enum.Material.Metal, nil, 0, true, 0.3)
	addNeonTrim(activeMapFolder, Vector3.new(30.4, 0.38, 22.4), origin + Vector3.new(0, 7.05, 0), Color3.fromRGB(0, 215, 255))
	makeWedge(activeMapFolder, "RampN", Vector3.new(11, 7, 15), CFrame.new(origin + Vector3.new(0, 3.5, -18.5)), Color3.fromRGB(42, 50, 64), Enum.Material.Concrete)
	makeWedge(activeMapFolder, "RampS", Vector3.new(11, 7, 15), CFrame.new(origin + Vector3.new(0, 3.5, 18.5)) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(42, 50, 64), Enum.Material.Concrete)
	makePart(activeMapFolder, "MidCover", Vector3.new(12, 3.8, 2.2), origin + Vector3.new(0, 8.9, 0), Color3.fromRGB(58, 68, 86), Enum.Material.Metal, nil, 0, true, 0.28)

	local holo = makePart(activeMapFolder, "ArenaHalo", Vector3.new(26, 0.8, 26), origin + Vector3.new(0, 28, 0), Color3.fromRGB(0, 220, 255), Enum.Material.ForceField, nil, 0.25, false, 0, false)
	table.insert(mapSpinners, { Part = holo, BaseCF = holo.CFrame, Axis = Vector3.new(0, 1, 0), Speed = 0.65 })
	addLightFixture(activeMapFolder, origin + Vector3.new(0, 26, 0), Color3.fromRGB(145, 225, 255), 3.2, 75, true)

	makeMirroredCover(activeMapFolder, origin, Vector3.new(8.5, 14, 8.5), Vector3.new(36, 7, 0), Color3.fromRGB(38, 46, 62), Enum.Material.Metal, nil, 0.25)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(15, 5.2, 3), Vector3.new(22, 2.6, 36), Color3.fromRGB(52, 62, 80), Enum.Material.SmoothPlastic)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(15, 5.2, 3), Vector3.new(-22, 2.6, 36), Color3.fromRGB(52, 62, 80), Enum.Material.SmoothPlastic)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(11, 4.6, 11), Vector3.new(54, 2.3, 28), Color3.fromRGB(46, 54, 70), Enum.Material.Concrete)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(11, 9, 4), Vector3.new(-50, 4.5, 18), Color3.fromRGB(36, 44, 58), Enum.Material.Metal, 20, 0.22)
	setDefaultSpawns(origin, 72)
end

local function buildNeonDistrict(origin: Vector3)
	buildPerimeter(activeMapFolder, origin, 80, 90, 28, Color3.fromRGB(16, 18, 28), Color3.fromRGB(255, 72, 198), Enum.Material.Slate)
	local fl = activeMapFolder:FindFirstChild("Floor")
	if fl and fl:IsA("BasePart") then
		fl.Color = Color3.fromRGB(20, 22, 32)
		fl.Reflectance = 0.22
	end
	for z = -70, 70, 14 do
		makePart(activeMapFolder, "RoadDash", Vector3.new(0.8, 0.08, 6.5), origin + Vector3.new(0, 0.04, z), Color3.fromRGB(235, 198, 70), Enum.Material.SmoothPlastic, nil, 0, false, 0, false)
	end
	local skylineOffsets = {
		Vector3.new(-108, 42, -60), Vector3.new(-108, 56, 20), Vector3.new(108, 50, -40), Vector3.new(108, 38, 45),
		Vector3.new(-48, 62, -118), Vector3.new(42, 48, -118), Vector3.new(-45, 52, 118), Vector3.new(50, 44, 118),
	}
	for i, off in skylineOffsets do
		makePart(activeMapFolder, "Skyscraper", Vector3.new(34, off.Y * 2, 34), origin + off, Color3.fromRGB(14, 16, 26), Enum.Material.Glass, nil, 0, false, 0.28, false)
		addNeonTrim(activeMapFolder, Vector3.new(34.5, 1.0, 34.5), origin + Vector3.new(off.X, off.Y * 2 - 4, off.Z), if i % 2 == 0 then Color3.fromRGB(0, 225, 255) else Color3.fromRGB(255, 72, 198))
	end

	makeMirroredCover(activeMapFolder, origin, Vector3.new(22, 18, 26), Vector3.new(42, 9, 25), Color3.fromRGB(24, 28, 42), Enum.Material.Concrete)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(22, 20, 20), Vector3.new(-44, 10, 28), Color3.fromRGB(22, 26, 40), Enum.Material.Slate)
	addSign(activeMapFolder, Vector3.new(14, 4.5, 0.6), origin + Vector3.new(30.6, 12, 25), Vector3.new(0, 90, 0), Color3.fromRGB(14, 18, 32), "CYBER TECH", Color3.fromRGB(0, 230, 255))
	addSign(activeMapFolder, Vector3.new(14, 4.5, 0.6), origin + Vector3.new(-30.6, 12, -25), Vector3.new(0, 90, 0), Color3.fromRGB(28, 12, 32), "NEO ARCADE", Color3.fromRGB(255, 80, 205))
	addSign(activeMapFolder, Vector3.new(12, 4, 0.6), origin + Vector3.new(-44, 13, 17.5), Vector3.zero, Color3.fromRGB(18, 16, 36), "RAMEN-9", Color3.fromRGB(255, 185, 60))
	addSign(activeMapFolder, Vector3.new(12, 4, 0.6), origin + Vector3.new(44, 13, -17.5), Vector3.zero, Color3.fromRGB(12, 24, 34), "ZONE-07", Color3.fromRGB(0, 225, 255))

	makePart(activeMapFolder, "Bridge", Vector3.new(64, 1.8, 12), origin + Vector3.new(0, 11, 0), Color3.fromRGB(34, 38, 54), Enum.Material.Metal, nil, 0, true, 0.25)
	makePart(activeMapFolder, "BridgeRailN", Vector3.new(64, 3.0, 0.5), origin + Vector3.new(0, 13.4, -5.8), Color3.fromRGB(100, 180, 235), Enum.Material.Glass, nil, 0.65, true, 0.2, false)
	makePart(activeMapFolder, "BridgeRailS", Vector3.new(64, 3.0, 0.5), origin + Vector3.new(0, 13.4, 5.8), Color3.fromRGB(100, 180, 235), Enum.Material.Glass, nil, 0.65, true, 0.2, false)
	makeWedge(activeMapFolder, "BridgeRampW", Vector3.new(10, 11.9, 20), CFrame.new(origin + Vector3.new(-42, 5.95, 0)) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(34, 38, 54), Enum.Material.Metal)
	makeWedge(activeMapFolder, "BridgeRampE", Vector3.new(10, 11.9, 20), CFrame.new(origin + Vector3.new(42, 5.95, 0)) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(34, 38, 54), Enum.Material.Metal)

	for _, lp in { Vector3.new(-18, 0, 42), Vector3.new(18, 0, 42), Vector3.new(-18, 0, -42), Vector3.new(18, 0, -42) } do
		makePart(activeMapFolder, "Pole", Vector3.new(0.8, 16, 0.8), origin + lp + Vector3.new(0, 8, 0), Color3.fromRGB(30, 34, 46), Enum.Material.Metal, nil, 0, false)
		addLightFixture(activeMapFolder, origin + lp + Vector3.new(0, 16.2, 0), if lp.Z > 0 then Color3.fromRGB(0, 220, 255) else Color3.fromRGB(255, 88, 205), 2.8, 42, true)
	end

	makeMirroredCover(activeMapFolder, origin, Vector3.new(10, 4.2, 3), Vector3.new(12, 2.1, 20), Color3.fromRGB(52, 56, 72), Enum.Material.Concrete, -18)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(6, 5.5, 6), Vector3.new(0, 2.75, 45), Color3.fromRGB(38, 42, 58), Enum.Material.Metal, nil, 0.25)
	setDefaultSpawns(origin, 74)
end

local function buildDesertOutpost(origin: Vector3)
	buildPerimeter(activeMapFolder, origin, 82, 90, 24, Color3.fromRGB(194, 158, 112), Color3.fromRGB(240, 178, 72), Enum.Material.Sandstone)
	local fl = activeMapFolder:FindFirstChild("Floor")
	if fl and fl:IsA("BasePart") then fl.Color = Color3.fromRGB(216, 184, 132); fl.Material = Enum.Material.Sand end
	for _, mesa in {
		{ Pos = Vector3.new(-125, 22, -70), Size = Vector3.new(64, 44, 52) },
		{ Pos = Vector3.new(128, 28, 40), Size = Vector3.new(72, 56, 62) },
		{ Pos = Vector3.new(0, 32, -135), Size = Vector3.new(120, 64, 54) },
	} do
		makePart(activeMapFolder, "Mesa", mesa.Size, origin + mesa.Pos, Color3.fromRGB(178, 126, 86), Enum.Material.Sandstone, nil, 0, false, 0, false)
	end

	makePart(activeMapFolder, "CenterBunker", Vector3.new(26, 10, 18), origin + Vector3.new(0, 5, 0), Color3.fromRGB(176, 144, 104), Enum.Material.Sandstone)
	makePart(activeMapFolder, "RoofLipN", Vector3.new(26, 3.2, 1.5), origin + Vector3.new(0, 11.6, -8.25), Color3.fromRGB(154, 124, 88), Enum.Material.Concrete)
	makePart(activeMapFolder, "RoofLipS", Vector3.new(26, 3.2, 1.5), origin + Vector3.new(0, 11.6, 8.25), Color3.fromRGB(154, 124, 88), Enum.Material.Concrete)
	makeWedge(activeMapFolder, "BunkerRampW", Vector3.new(8, 10, 16), CFrame.new(origin + Vector3.new(-21, 5, 0)) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(168, 138, 100), Enum.Material.Concrete)
	makeWedge(activeMapFolder, "BunkerRampE", Vector3.new(8, 10, 16), CFrame.new(origin + Vector3.new(21, 5, 0)) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(168, 138, 100), Enum.Material.Concrete)
	makePart(activeMapFolder, "RadarMast", Vector3.new(1.5, 8, 1.5), origin + Vector3.new(0, 14, 0), Color3.fromRGB(78, 82, 86), Enum.Material.Metal)
	local dish = makePart(activeMapFolder, "RadarDish", Vector3.new(7.5, 2.2, 1.0), origin + Vector3.new(0, 18.2, 0), Color3.fromRGB(220, 218, 208), Enum.Material.Metal, Vector3.new(22, 0, 0), 0, false, 0.2)
	table.insert(mapSpinners, { Part = dish, BaseCF = dish.CFrame, Axis = Vector3.new(0, 1, 0), Speed = 1.4 })

	makeSandbagStack(activeMapFolder, origin, Vector3.new(0, 0, 44), 0)
	makeSandbagStack(activeMapFolder, origin, Vector3.new(0, 0, -44), 180)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(20, 11, 14), Vector3.new(46, 5.5, 28), Color3.fromRGB(164, 138, 102), Enum.Material.Sandstone)
	makeShippingContainer(activeMapFolder, origin, Vector3.new(-42, 4.5, 28), Color3.fromRGB(98, 114, 72), 12)
	makeShippingContainer(activeMapFolder, origin, Vector3.new(42, 4.5, -28), Color3.fromRGB(152, 112, 68), -12)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(9, 4.5, 9), Vector3.new(26, 2.25, 42), Color3.fromRGB(112, 106, 76), Enum.Material.WoodPlanks)
	setDefaultSpawns(origin, 75)
end

local function buildArcticBase(origin: Vector3)
	buildPerimeter(activeMapFolder, origin, 80, 88, 25, Color3.fromRGB(186, 206, 228), Color3.fromRGB(70, 200, 255), Enum.Material.Ice)
	local fl = activeMapFolder:FindFirstChild("Floor")
	if fl and fl:IsA("BasePart") then fl.Color = Color3.fromRGB(228, 238, 248); fl.Material = Enum.Material.Snow end
	for _, pk in {
		{ Pos = Vector3.new(-120, 28, -40), Size = Vector3.new(54, 56, 70), Rot = Vector3.new(0, 22, 12) },
		{ Pos = Vector3.new(124, 34, 30), Size = Vector3.new(60, 68, 76), Rot = Vector3.new(0, -18, -14) },
		{ Pos = Vector3.new(0, 30, -128), Size = Vector3.new(130, 60, 48), Rot = Vector3.new(10, 0, 0) },
	} do
		makePart(activeMapFolder, "Glacier", pk.Size, origin + pk.Pos, Color3.fromRGB(188, 218, 244), Enum.Material.Ice, pk.Rot, 0.08, false, 0.3, false)
	end

	makePart(activeMapFolder, "LabRoof", Vector3.new(36, 2.0, 32), origin + Vector3.new(0, 13.5, 0), Color3.fromRGB(60, 76, 98), Enum.Material.Metal, nil, 0, true, 0.28)
	for _, px in { -16, 16 } do
		for _, pz in { -14, 14 } do
			makePart(activeMapFolder, "LabPillar", Vector3.new(4, 13.5, 4), origin + Vector3.new(px, 6.75, pz), Color3.fromRGB(78, 96, 118), Enum.Material.Metal, nil, 0, true, 0.25)
		end
	end
	addNeonTrim(activeMapFolder, Vector3.new(36.6, 0.45, 32.6), origin + Vector3.new(0, 14.3, 0), Color3.fromRGB(70, 210, 255))
	local core = makePart(activeMapFolder, "FusionCore", Vector3.new(11, 5.2, 5.2), origin + Vector3.new(0, 6.0, 0), Color3.fromRGB(70, 225, 255), Enum.Material.Neon, Vector3.new(0, 0, 90), 0.15, true, 0, false)
	core.Shape = Enum.PartType.Cylinder
	table.insert(pulseNeons, { Part = core, BaseColor = core.Color, Speed = 2.6 })
	addLightFixture(activeMapFolder, origin + Vector3.new(0, 12.2, 0), Color3.fromRGB(115, 225, 255), 3.0, 50, true)

	makeShippingContainer(activeMapFolder, origin, Vector3.new(44, 4.5, 18), Color3.fromRGB(48, 108, 174), 0)
	makeShippingContainer(activeMapFolder, origin, Vector3.new(-44, 4.5, -18), Color3.fromRGB(48, 108, 174), 0)
	makeShippingContainer(activeMapFolder, origin, Vector3.new(-42, 4.5, 34), Color3.fromRGB(224, 104, 52), 14)
	makeShippingContainer(activeMapFolder, origin, Vector3.new(42, 4.5, -34), Color3.fromRGB(224, 104, 52), -14)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(12, 4.2, 4.2), Vector3.new(20, 2.1, 46), Color3.fromRGB(210, 226, 242), Enum.Material.Snow, 12)
	setDefaultSpawns(origin, 72)
end

local function buildIndustrialZone(origin: Vector3)
	buildPerimeter(activeMapFolder, origin, 80, 90, 28, Color3.fromRGB(58, 54, 52), Color3.fromRGB(255, 148, 48), Enum.Material.Concrete)
	for z = -54, 54, 18 do
		makePart(activeMapFolder, "HazardStrip", Vector3.new(146, 0.08, 1.0), origin + Vector3.new(0, 0.04, z), Color3.fromRGB(225, 168, 42), Enum.Material.SmoothPlastic, nil, 0, false, 0, false)
	end
	makeMirroredCover(activeMapFolder, origin, Vector3.new(14, 1.5, 56), Vector3.new(60, 10, 0), Color3.fromRGB(70, 66, 62), Enum.Material.DiamondPlate, nil, 0.25)
	makeWedge(activeMapFolder, "CatRampA", Vector3.new(9, 10.75, 18), CFrame.new(origin + Vector3.new(60, 5.375, 37)) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(70, 66, 62), Enum.Material.DiamondPlate)
	makeWedge(activeMapFolder, "CatRampB", Vector3.new(9, 10.75, 18), CFrame.new(origin + Vector3.new(-60, 5.375, -37)), Color3.fromRGB(70, 66, 62), Enum.Material.DiamondPlate)

	-- FIXED: Cylinder length axis is X -> (46, 3.2, 3.2) spans horizontally between silos at X=-20 and X=+20
	local pipe = makePart(activeMapFolder, "PipeSpan", Vector3.new(46, 3.2, 3.2), origin + Vector3.new(0, 17, 0), Color3.fromRGB(165, 108, 48), Enum.Material.Metal, nil, 0, false, 0.3)
	pipe.Shape = Enum.PartType.Cylinder

	-- Twin industrial silos with correctly oriented horizontal neon rings (rotDeg = 0,0,90)
	for _, s in { { X = -20, C = Color3.fromRGB(134, 80, 44) }, { X = 20, C = Color3.fromRGB(78, 88, 96) } } do
		local silo = makePart(activeMapFolder, "Silo", Vector3.new(22, 14, 14), origin + Vector3.new(s.X, 11, 0), s.C, Enum.Material.Metal, Vector3.new(0, 0, 90), 0, true, 0.28)
		silo.Shape = Enum.PartType.Cylinder
		local trimRing = addNeonTrim(activeMapFolder, Vector3.new(0.45, 14.4, 14.4), origin + Vector3.new(s.X, 19.5, 0), Color3.fromRGB(255, 148, 48), Vector3.new(0, 0, 90))
		trimRing.Shape = Enum.PartType.Cylinder
	end

	for _, lx in { -36, 36 } do
		for _, lz in { -44, 44 } do
			addLightFixture(activeMapFolder, origin + Vector3.new(lx, 24, lz), Color3.fromRGB(255, 182, 92), 2.8, 56, true)
		end
	end

	makeMirroredCover(activeMapFolder, origin, Vector3.new(18, 8, 8), Vector3.new(0, 4, 34), Color3.fromRGB(168, 108, 42), Enum.Material.WoodPlanks)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(12, 5, 8), Vector3.new(34, 2.5, 42), Color3.fromRGB(68, 72, 78), Enum.Material.Metal, nil, 0.2)
	makeMirroredCover(activeMapFolder, origin, Vector3.new(8, 12, 8), Vector3.new(-32, 6, 36), Color3.fromRGB(78, 66, 58), Enum.Material.Brick)
	setDefaultSpawns(origin, 75)
end

function MapService.LoadMap(mapId: Types.MapId)
	if mapId == "PracticeRange" then MapService.ApplyPracticeLighting(); return end
	if currentMapId == mapId and #activeMapFolder:GetChildren() > 0 then applyMapLighting(mapId); return end
	activeMapFolder:ClearAllChildren()
	mapSpinners = {}
	pulseNeons = {}
	currentMapId = mapId
	if mapId == "CyberArena" then buildCyberArena(MatchDefinitions.ArenaCenter)
	elseif mapId == "NeonDistrict" then buildNeonDistrict(MatchDefinitions.ArenaCenter)
	elseif mapId == "DesertOutpost" then buildDesertOutpost(MatchDefinitions.ArenaCenter)
	elseif mapId == "ArcticBase" then buildArcticBase(MatchDefinitions.ArenaCenter)
	elseif mapId == "IndustrialZone" then buildIndustrialZone(MatchDefinitions.ArenaCenter)
	else buildCyberArena(MatchDefinitions.ArenaCenter) end
	applyMapLighting(mapId)
end

function MapService.GetLobbySpawn(index: number): CFrame
	if #lobbySpawns == 0 then return CFrame.new(MatchDefinitions.LobbyCenter + Vector3.new(0, 4, 20)) end
	return lobbySpawns[((index - 1) % #lobbySpawns) + 1]
end
function MapService.GetPracticeSpawn(index: number): CFrame
	if #practiceSpawns == 0 then return CFrame.new(MatchDefinitions.PracticeCenter + Vector3.new(0, 4, 60)) end
	return practiceSpawns[((index - 1) % #practiceSpawns) + 1]
end
function MapService.GetMatchSpawn(team: number, slotIndex: number): CFrame
	local list = if team == 1 then activeSpawnsA elseif team == 2 then activeSpawnsB else activeSpawnsFFA
	if #list == 0 then return CFrame.new(MatchDefinitions.ArenaCenter + Vector3.new(0, 6, 0)) end
	return list[((slotIndex - 1) % #list) + 1]
end

function MapService.Start()
	for _, tmpName in { "Baseplate", "SpawnLocation", "TempLobbyFloor", "InitialSpawn", "LobbyPreview" } do
		local inst = Workspace:FindFirstChild(tmpName)
		if inst then inst:Destroy() end
	end

	local function ensureFolder(name: string): Folder
		local f = Workspace:FindFirstChild(name)
		if f and f:IsA("Folder") then return f end
		local nf = Instance.new("Folder"); nf.Name = name; nf.Parent = Workspace
		return nf
	end

	lobbyFolder = ensureFolder("Lobby")
	practiceFolder = ensureFolder("PracticeRange")
	activeMapFolder = ensureFolder("ActiveMap")

	buildLobby()
	buildPracticeRange()
	MapService.LoadMap("CyberArena")
	MapService.ApplyLobbyLighting()

	local t = 0
	RunService.Heartbeat:Connect(function(dt)
		t += dt
		for _, d in movingDummies do
			if d.Model.Parent then
				local targetBase = d.BasePos + Vector3.new(math.sin(t * d.Speed + d.Phase) * d.Amp, 0, 0)
				local root = d.Model:FindFirstChild("HumanoidRootPart")
				local torso = d.Model:FindFirstChild("UpperTorso")
				local plate = d.Model:FindFirstChild("TargetPlate")
				local head = d.Model:FindFirstChild("Head")
				local visor = d.Model:FindFirstChild("Visor")
				local legs = d.Model:FindFirstChild("LowerTorso")
				if root and root:IsA("BasePart") then root.Position = targetBase + Vector3.new(0, 3, 0) end
				if torso and torso:IsA("BasePart") then torso.Position = targetBase + Vector3.new(0, 3.15, 0) end
				if plate and plate:IsA("BasePart") then plate.Position = targetBase + Vector3.new(0, 3.2, 0.6) end
				if head and head:IsA("BasePart") then head.Position = targetBase + Vector3.new(0, 5.2, 0) end
				if visor and visor:IsA("BasePart") then visor.Position = targetBase + Vector3.new(0, 5.25, 0.55) end
				if legs and legs:IsA("BasePart") then legs.Position = targetBase + Vector3.new(0, 0.95, 0) end
			end
		end
		for _, sp in lobbySpinners do
			if sp.Part.Parent then sp.Part.CFrame = sp.BaseCF * CFrame.fromAxisAngle(sp.Axis, t * sp.Speed) end
		end
		for _, sp in mapSpinners do
			if sp.Part.Parent then sp.Part.CFrame = sp.BaseCF * CFrame.fromAxisAngle(sp.Axis, t * sp.Speed) end
		end
		for _, pn in pulseNeons do
			if pn.Part.Parent then
				local glow = 0.72 + 0.28 * math.sin(t * pn.Speed)
				pn.Part.Color = Color3.new(pn.BaseColor.R * glow, pn.BaseColor.G * glow, pn.BaseColor.B * glow)
			end
		end
	end)
end

return MapService
