--!strict
local WeaponDefinitions = require(script.Parent.Config.WeaponDefinitions)
local CosmeticsConfig = require(script.Parent.Config.CosmeticsConfig)
local Types = require(script.Parent.Config.Types)

local WeaponModelBuilder = {}

local function part(model: Model, name: string, size: Vector3, localCF: CFrame, color: Color3, mat: Enum.Material, refl: number?, shape: Enum.PartType?, transparency: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat
	p.Reflectance = refl or 0
	p.Transparency = transparency or 0
	if shape then p.Shape = shape end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p:SetAttribute("LocalOffset", localCF)
	p.Parent = model
	return p
end

-- Note: For Enum.PartType.Cylinder, X is ALWAYS the cylinder's length axis.
-- Rotating CFrame.Angles(0, math.pi / 2, 0) aligns local X along weapon forward/back (-Z/+Z).
function WeaponModelBuilder.Build(weaponId: string, skinId: string, isFirstPerson: boolean, charmId: string?): (Model, BasePart, BasePart?, BasePart?, { BasePart })
	local def = WeaponDefinitions.GetWeapon(weaponId) :: Types.WeaponDefinition
	local skin = WeaponDefinitions.GetSkin(skinId)

	local model = Instance.new("Model")
	model.Name = `Weapon_{weaponId}`

	local darkMetal = Color3.fromRGB(22, 25, 32)
	local gunmetal = Color3.fromRGB(40, 45, 56)
	local rubber = Color3.fromRGB(26, 28, 32)
	local gloveCol = Color3.fromRGB(30, 34, 42)
	local sleeveCol = Color3.fromRGB(44, 52, 66)
	local steelCol = Color3.fromRGB(165, 178, 195)

	local accentCol = if skinId == "Default" then def.AccentColor else skin.AccentColor
	local baseCol = skin.BaseColor
	local secCol = skin.SecondaryColor
	local baseMat = skin.Material
	local baseRefl = skin.Reflectance

	local accentParts: { BasePart } = {}
	local function addAccent(name: string, size: Vector3, cf: CFrame, shape: Enum.PartType?): Part
		local ap = part(model, name, size, cf, accentCol, Enum.Material.Neon, 0, shape)
		table.insert(accentParts, ap)
		return ap
	end

	local root = part(model, "PrimaryBody", Vector3.new(0.2, 0.2, 0.2), CFrame.new(), darkMetal, Enum.Material.Metal, 0, nil, 1)
	model.PrimaryPart = root

	local magPart: BasePart? = nil
	local slidePart: BasePart? = nil
	local muzzleCF = CFrame.new(0, 0.08, -(def.BarrelLength + 0.35))
	local rotY90 = CFrame.Angles(0, math.pi / 2, 0)

	if weaponId == "AssaultRifle" then
		part(model, "LowerRecv", Vector3.new(0.22, 0.24, 1.15), CFrame.new(0, -0.02, -0.05), baseCol, baseMat, baseRefl)
		slidePart = part(model, "UpperRecv", Vector3.new(0.24, 0.20, 1.28), CFrame.new(0, 0.14, -0.10), secCol, baseMat, baseRefl)
		part(model, "Handguard", Vector3.new(0.23, 0.22, 1.18), CFrame.new(0, 0.08, -1.25), baseCol, baseMat, baseRefl)
		part(model, "Barrel", Vector3.new(0.95, 0.09, 0.09), CFrame.new(0, 0.09, -2.02) * rotY90, darkMetal, Enum.Material.Metal, 0.25, Enum.PartType.Cylinder)
		part(model, "Compensator", Vector3.new(0.30, 0.14, 0.14), CFrame.new(0, 0.09, -2.42) * rotY90, gunmetal, Enum.Material.Metal, 0.3, Enum.PartType.Cylinder)
		part(model, "TopRail", Vector3.new(0.12, 0.04, 1.85), CFrame.new(0, 0.25, -0.58), darkMetal, Enum.Material.Metal, 0.2)
		part(model, "HoloBase", Vector3.new(0.18, 0.06, 0.34), CFrame.new(0, 0.29, -0.02), darkMetal, Enum.Material.Metal, 0.25)
		part(model, "HoloLeft", Vector3.new(0.03, 0.18, 0.22), CFrame.new(-0.085, 0.39, -0.02), gunmetal, Enum.Material.Metal, 0.2)
		part(model, "HoloRight", Vector3.new(0.03, 0.18, 0.22), CFrame.new(0.085, 0.39, -0.02), gunmetal, Enum.Material.Metal, 0.2)
		part(model, "HoloTop", Vector3.new(0.20, 0.03, 0.22), CFrame.new(0, 0.47, -0.02), gunmetal, Enum.Material.Metal, 0.2)
		addAccent("HoloDot", Vector3.new(0.025, 0.025, 0.02), CFrame.new(0, 0.38, -0.08))
		part(model, "Foregrip", Vector3.new(0.12, 0.24, 0.16), CFrame.new(0, -0.14, -1.18) * CFrame.Angles(math.rad(22), 0, 0), rubber, Enum.Material.SmoothPlastic)
		magPart = part(model, "Mag", Vector3.new(0.13, 0.56, 0.24), CFrame.new(0, -0.34, -0.44) * CFrame.Angles(math.rad(-14), 0, 0), secCol, Enum.Material.Metal, 0.15)
		part(model, "Grip", Vector3.new(0.14, 0.38, 0.18), CFrame.new(0, -0.26, 0.36) * CFrame.Angles(math.rad(-20), 0, 0), rubber, Enum.Material.SmoothPlastic)
		part(model, "BufferTube", Vector3.new(0.58, 0.12, 0.12), CFrame.new(0, 0.10, 0.78) * rotY90, darkMetal, Enum.Material.Metal, 0.25, Enum.PartType.Cylinder)
		part(model, "Stock", Vector3.new(0.18, 0.34, 0.42), CFrame.new(0, 0.02, 1.05), baseCol, baseMat, baseRefl)
		addAccent("TrimL", Vector3.new(0.02, 0.04, 1.05), CFrame.new(-0.125, 0.12, -1.18))
		addAccent("TrimR", Vector3.new(0.02, 0.04, 1.05), CFrame.new(0.125, 0.12, -1.18))
		muzzleCF = CFrame.new(0, 0.09, -2.62)

	elseif weaponId == "SMG" then
		part(model, "Body", Vector3.new(0.24, 0.30, 1.08), CFrame.new(0, 0.05, -0.20), baseCol, baseMat, baseRefl)
		slidePart = part(model, "TopShroud", Vector3.new(0.22, 0.10, 0.96), CFrame.new(0, 0.22, -0.24), secCol, baseMat, baseRefl)
		part(model, "Suppressor", Vector3.new(0.76, 0.16, 0.16), CFrame.new(0, 0.08, -1.12) * rotY90, darkMetal, Enum.Material.Metal, 0.28, Enum.PartType.Cylinder)
		part(model, "SightMount", Vector3.new(0.14, 0.05, 0.22), CFrame.new(0, 0.29, -0.05), darkMetal, Enum.Material.Metal, 0.2)
		part(model, "SightRing", Vector3.new(0.15, 0.14, 0.14), CFrame.new(0, 0.37, -0.05), gunmetal, Enum.Material.Metal, 0.25)
		addAccent("Dot", Vector3.new(0.025, 0.025, 0.02), CFrame.new(0, 0.37, -0.05))
		magPart = part(model, "StickMag", Vector3.new(0.11, 0.62, 0.17), CFrame.new(0, -0.34, -0.44), darkMetal, Enum.Material.Metal, 0.15)
		part(model, "Grip", Vector3.new(0.14, 0.36, 0.18), CFrame.new(0, -0.22, 0.18) * CFrame.Angles(math.rad(-16), 0, 0), rubber, Enum.Material.SmoothPlastic)
		part(model, "SideLaser", Vector3.new(0.07, 0.07, 0.28), CFrame.new(0.15, 0.06, -0.58), darkMetal, Enum.Material.Metal, 0.25)
		part(model, "WireStock", Vector3.new(0.14, 0.22, 0.55), CFrame.new(0, 0.05, 0.62), gunmetal, Enum.Material.Metal, 0.2)
		addAccent("TrimL", Vector3.new(0.02, 0.04, 0.72), CFrame.new(-0.13, 0.10, -0.22))
		addAccent("TrimR", Vector3.new(0.02, 0.04, 0.72), CFrame.new(0.13, 0.10, -0.22))
		muzzleCF = CFrame.new(0, 0.08, -1.56)

	elseif weaponId == "Shotgun" then
		part(model, "Recv", Vector3.new(0.28, 0.32, 1.12), CFrame.new(0, 0.04, -0.08), baseCol, baseMat, baseRefl)
		part(model, "HeavyBarrel", Vector3.new(1.75, 0.16, 0.16), CFrame.new(0, 0.14, -1.48) * rotY90, darkMetal, Enum.Material.Metal, 0.3, Enum.PartType.Cylinder)
		part(model, "MagTube", Vector3.new(1.55, 0.12, 0.12), CFrame.new(0, -0.02, -1.38) * rotY90, gunmetal, Enum.Material.Metal, 0.25, Enum.PartType.Cylinder)
		slidePart = part(model, "Pump", Vector3.new(0.25, 0.20, 0.58), CFrame.new(0, -0.05, -1.20), secCol, Enum.Material.SmoothPlastic, 0.1)
		for i = 0, 3 do
			part(model, `Shell{i}`, Vector3.new(0.05, 0.16, 0.07), CFrame.new(-0.16, 0.08, -0.35 + i * 0.11), Color3.fromRGB(215, 50, 48), Enum.Material.SmoothPlastic, 0.1)
		end
		part(model, "IronRear", Vector3.new(0.16, 0.10, 0.08), CFrame.new(0, 0.24, 0.25), darkMetal, Enum.Material.Metal, 0.2)
		part(model, "IronFront", Vector3.new(0.05, 0.12, 0.06), CFrame.new(0, 0.26, -2.25), darkMetal, Enum.Material.Metal, 0.2)
		addAccent("Bead", Vector3.new(0.035, 0.035, 0.035), CFrame.new(0, 0.32, -2.25))
		part(model, "Stock", Vector3.new(0.22, 0.36, 0.92), CFrame.new(0, -0.08, 0.88) * CFrame.Angles(math.rad(-8), 0, 0), baseCol, baseMat, baseRefl)
		addAccent("Trim", Vector3.new(0.02, 0.05, 0.85), CFrame.new(0.15, 0.10, -0.10))
		muzzleCF = CFrame.new(0, 0.14, -2.45)

	elseif weaponId == "SniperRifle" then
		part(model, "Chassis", Vector3.new(0.26, 0.28, 1.85), CFrame.new(0, 0.0, -0.25), baseCol, baseMat, baseRefl)
		part(model, "FlutedBarrel", Vector3.new(2.05, 0.11, 0.11), CFrame.new(0, 0.12, -2.05) * rotY90, gunmetal, Enum.Material.Metal, 0.35, Enum.PartType.Cylinder)
		part(model, "MuzzleBrake", Vector3.new(0.20, 0.16, 0.38), CFrame.new(0, 0.12, -3.10), darkMetal, Enum.Material.Metal, 0.35)
		part(model, "ScopeMount", Vector3.new(0.14, 0.16, 0.56), CFrame.new(0, 0.20, -0.10), darkMetal, Enum.Material.Metal, 0.25)
		part(model, "ScopeTube", Vector3.new(0.95, 0.16, 0.16), CFrame.new(0, 0.34, -0.18) * rotY90, darkMetal, Enum.Material.Metal, 0.4, Enum.PartType.Cylinder)
		part(model, "ScopeBell", Vector3.new(0.32, 0.24, 0.24), CFrame.new(0, 0.34, -0.72) * rotY90, secCol, Enum.Material.Metal, 0.45, Enum.PartType.Cylinder)
		addAccent("ScopeLens", Vector3.new(0.02, 0.19, 0.19), CFrame.new(0, 0.34, -0.89) * rotY90, Enum.PartType.Cylinder)
		slidePart = part(model, "Bolt", Vector3.new(0.09, 0.09, 0.28), CFrame.new(0.16, 0.12, 0.12), steelCol, Enum.Material.Metal, 0.5)
		magPart = part(model, "Mag", Vector3.new(0.14, 0.32, 0.30), CFrame.new(0, -0.26, -0.35), darkMetal, Enum.Material.Metal, 0.2)
		part(model, "Stock", Vector3.new(0.22, 0.36, 0.95), CFrame.new(0, -0.02, 1.05), baseCol, baseMat, baseRefl)
		part(model, "CheekRest", Vector3.new(0.18, 0.12, 0.42), CFrame.new(0, 0.18, 0.95), rubber, Enum.Material.SmoothPlastic)
		addAccent("TrimL", Vector3.new(0.02, 0.04, 1.45), CFrame.new(-0.14, 0.06, -0.45))
		addAccent("TrimR", Vector3.new(0.02, 0.04, 1.45), CFrame.new(0.14, 0.06, -0.45))
		muzzleCF = CFrame.new(0, 0.12, -3.35)

	elseif weaponId == "BurstRifle" then
		part(model, "Body", Vector3.new(0.26, 0.32, 1.75), CFrame.new(0, 0.04, -0.10), baseCol, baseMat, baseRefl)
		slidePart = part(model, "Shroud", Vector3.new(0.24, 0.16, 1.35), CFrame.new(0, 0.18, -0.65), secCol, baseMat, baseRefl)
		part(model, "Barrel", Vector3.new(1.25, 0.10, 0.10), CFrame.new(0, 0.10, -1.52) * rotY90, darkMetal, Enum.Material.Metal, 0.3, Enum.PartType.Cylinder)
		part(model, "HoodedOptic", Vector3.new(0.20, 0.20, 0.50), CFrame.new(0, 0.36, -0.22), darkMetal, Enum.Material.Metal, 0.3)
		addAccent("OpticDot", Vector3.new(0.03, 0.03, 0.02), CFrame.new(0, 0.36, -0.42))
		magPart = part(model, "BullpupMag", Vector3.new(0.14, 0.48, 0.25), CFrame.new(0, -0.28, 0.52), secCol, Enum.Material.Metal, 0.18)
		part(model, "Foregrip", Vector3.new(0.13, 0.26, 0.14), CFrame.new(0, -0.18, -0.82), rubber, Enum.Material.SmoothPlastic)
		addAccent("PulseBarL", Vector3.new(0.03, 0.05, 1.15), CFrame.new(-0.14, 0.12, -0.58))
		addAccent("PulseBarR", Vector3.new(0.03, 0.05, 1.15), CFrame.new(0.14, 0.12, -0.58))
		muzzleCF = CFrame.new(0, 0.10, -2.28)

	elseif weaponId == "Pistol" then
		part(model, "Frame", Vector3.new(0.16, 0.16, 0.92), CFrame.new(0, 0.02, -0.18), baseCol, baseMat, baseRefl)
		slidePart = part(model, "Slide", Vector3.new(0.17, 0.16, 0.98), CFrame.new(0, 0.16, -0.18), secCol, Enum.Material.Metal, math.max(0.3, baseRefl))
		part(model, "Grip", Vector3.new(0.15, 0.44, 0.22), CFrame.new(0, -0.22, 0.16) * CFrame.Angles(math.rad(-16), 0, 0), rubber, Enum.Material.SmoothPlastic)
		magPart = part(model, "MagBase", Vector3.new(0.14, 0.06, 0.24), CFrame.new(0, -0.45, 0.22) * CFrame.Angles(math.rad(-16), 0, 0), darkMetal, Enum.Material.Metal, 0.2)
		part(model, "TacLight", Vector3.new(0.12, 0.10, 0.28), CFrame.new(0, -0.09, -0.44), darkMetal, Enum.Material.Metal, 0.25)
		addAccent("FrontSight", Vector3.new(0.03, 0.04, 0.03), CFrame.new(0, 0.26, -0.60))
		addAccent("RearSightL", Vector3.new(0.025, 0.035, 0.03), CFrame.new(-0.05, 0.26, 0.26))
		addAccent("RearSightR", Vector3.new(0.025, 0.035, 0.03), CFrame.new(0.05, 0.26, 0.26))
		muzzleCF = CFrame.new(0, 0.15, -0.78)

	elseif weaponId == "Revolver" then
		part(model, "Frame", Vector3.new(0.18, 0.24, 0.72), CFrame.new(0, 0.04, -0.06), baseCol, baseMat, baseRefl)
		part(model, "Cylinder", Vector3.new(0.30, 0.24, 0.24), CFrame.new(0, 0.10, -0.08) * rotY90, steelCol, Enum.Material.Metal, 0.55, Enum.PartType.Cylinder)
		part(model, "Barrel", Vector3.new(0.13, 0.20, 0.96), CFrame.new(0, 0.14, -0.84), secCol, baseMat, math.max(0.4, baseRefl))
		slidePart = part(model, "Hammer", Vector3.new(0.06, 0.14, 0.12), CFrame.new(0, 0.20, 0.28) * CFrame.Angles(math.rad(-25), 0, 0), steelCol, Enum.Material.Metal, 0.5)
		part(model, "Grip", Vector3.new(0.15, 0.44, 0.22), CFrame.new(0, -0.22, 0.28) * CFrame.Angles(math.rad(-24), 0, 0), Color3.fromRGB(92, 54, 32), Enum.Material.WoodPlanks)
		addAccent("FrontBead", Vector3.new(0.035, 0.04, 0.04), CFrame.new(0, 0.26, -1.26))
		muzzleCF = CFrame.new(0, 0.16, -1.38)

	else
		part(model, "Grip", Vector3.new(0.11, 0.16, 0.48), CFrame.new(0, -0.02, 0.18), rubber, Enum.Material.SmoothPlastic)
		part(model, "Guard", Vector3.new(0.28, 0.09, 0.07), CFrame.new(0, 0.0, -0.08), darkMetal, Enum.Material.Metal, 0.35)
		part(model, "Pommel", Vector3.new(0.13, 0.18, 0.10), CFrame.new(0, -0.02, 0.45), gunmetal, Enum.Material.Metal, 0.3)
		part(model, "Blade", Vector3.new(0.04, 0.19, 1.08), CFrame.new(0, 0.01, -0.64), steelCol, Enum.Material.Metal, 0.65)
		addAccent("PlasmaEdge", Vector3.new(0.025, 0.04, 1.06), CFrame.new(0, -0.08, -0.64))
		muzzleCF = CFrame.new(0, 0, -1.2)
	end

	if isFirstPerson then
		part(model, "RightGlove", Vector3.new(0.24, 0.24, 0.34), CFrame.new(0.08, -0.26, 0.34) * CFrame.Angles(math.rad(-14), 0, 0), gloveCol, Enum.Material.Fabric)
		part(model, "RightArm", Vector3.new(0.26, 0.26, 1.25), CFrame.new(0.28, -0.44, 0.98) * CFrame.Angles(math.rad(-12), math.rad(14), 0), sleeveCol, Enum.Material.Fabric)
		if weaponId ~= "CombatKnife" then
			local supportZ = if weaponId == "Pistol" or weaponId == "Revolver" then 0.22 else -0.82
			local supportX = if weaponId == "Pistol" or weaponId == "Revolver" then -0.14 else -0.10
			part(model, "LeftGlove", Vector3.new(0.23, 0.22, 0.30), CFrame.new(supportX, -0.18, supportZ), gloveCol, Enum.Material.Fabric)
			part(model, "LeftArm", Vector3.new(0.25, 0.25, 1.35), CFrame.new(supportX - 0.32, -0.44, supportZ + 0.62) * CFrame.Angles(math.rad(-18), math.rad(-26), 0), sleeveCol, Enum.Material.Fabric)
		end
	end

	-- Optional cosmetic weapon charm hanging on side rail (never obscures ADS)
	if charmId and charmId ~= "None" and weaponId ~= "CombatKnife" then
		local charmDef = CosmeticsConfig.GetCharm(charmId)
		if charmDef.Id ~= "None" then
			local cx = if weaponId == "Pistol" or weaponId == "Revolver" then 0.12 else 0.16
			local cz = if weaponId == "Pistol" or weaponId == "Revolver" then -0.25 else -0.45
			local cShape = if charmDef.Shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
			local cRot = if charmDef.Shape == "Diamond" then CFrame.Angles(math.rad(45), math.rad(45), 0) else CFrame.new()
			part(model, "CharmPin", Vector3.new(0.03, 0.03, 0.03), CFrame.new(cx, 0.10, cz), Color3.fromRGB(190, 200, 215), Enum.Material.Metal, 0.4)
			part(model, "CharmBody", Vector3.new(0.09, 0.09, 0.09), CFrame.new(cx + 0.02, 0.02, cz) * cRot, charmDef.Color, Enum.Material.Neon, 0, cShape)
		end
	end

	local muzzle = part(model, "Muzzle", Vector3.new(0.2, 0.2, 0.2), muzzleCF, Color3.new(), Enum.Material.SmoothPlastic, 0, nil, 1)
	if isFirstPerson then
		part(model, "FlashA", Vector3.new(0.04, 0.56, 0.56), muzzleCF * CFrame.new(0, 0, -0.22), Color3.fromRGB(255, 225, 130), Enum.Material.Neon, 0, nil, 1)
		part(model, "FlashB", Vector3.new(0.56, 0.04, 0.56), muzzleCF * CFrame.new(0, 0, -0.22), Color3.fromRGB(255, 175, 65), Enum.Material.Neon, 0, nil, 1)
		local light = Instance.new("PointLight")
		light.Name = "MuzzleLight"
		light.Color = Color3.fromRGB(255, 198, 108)
		light.Range = 14
		light.Brightness = 0
		light.Shadows = true
		light.Parent = muzzle
	end

	return model, muzzle, magPart, slidePart, accentParts
end

return WeaponModelBuilder
