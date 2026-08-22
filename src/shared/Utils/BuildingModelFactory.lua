local BuildingsConfig = require(
	script.Parent.Parent.Config.BuildingsConfig
)

local BuildingModelFactory = {}

local COLORS = {
	Wood = Color3.fromRGB(116, 78, 49),
	DarkWood = Color3.fromRGB(75, 48, 31),
	LightWood = Color3.fromRGB(151, 107, 67),
	Stone = Color3.fromRGB(118, 120, 124),
	DarkStone = Color3.fromRGB(77, 80, 84),
	Metal = Color3.fromRGB(72, 77, 83),
	Cloth = Color3.fromRGB(170, 157, 127),
	Pillow = Color3.fromRGB(205, 198, 178),
	Ember = Color3.fromRGB(255, 117, 31),
}

local function createPart(
	model,
	name,
	size,
	localCFrame,
	color,
	material,
	canCollide
)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = localCFrame
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = canCollide ~= false
	part.CanTouch = false
	part.CanQuery = canCollide ~= false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model

	return part
end

local function createRoot(model)
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = CFrame.new()
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root

	return root
end

local function addAttachment(root, name, position, yawDegrees)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = CFrame.new(position)
		* CFrame.Angles(0, math.rad(yawDegrees or 0), 0)
	attachment.Parent = root

	return attachment
end

local function addHorizontalSnapPoints(root, size)
	addAttachment(root, "SnapNorth", Vector3.new(0, 0, -size.Z / 2), 0)
	addAttachment(root, "SnapEast", Vector3.new(size.X / 2, 0, 0), -90)
	addAttachment(root, "SnapSouth", Vector3.new(0, 0, size.Z / 2), 180)
	addAttachment(root, "SnapWest", Vector3.new(-size.X / 2, 0, 0), 90)
end

local function addWallSnapPoints(root, size)
	addAttachment(root, "SnapLeft", Vector3.new(-size.X / 2, size.Y / 2, 0), 90)
	addAttachment(root, "SnapRight", Vector3.new(size.X / 2, size.Y / 2, 0), -90)
	addAttachment(root, "SnapBottom", Vector3.new(0, 0, 0), 0)
end

local function buildFoundation(model, config, root)
	createPart(
		model,
		"FoundationBase",
		Vector3.new(config.Size.X, 0.65, config.Size.Z),
		CFrame.new(0, 0.325, 0),
		COLORS.DarkWood,
		Enum.Material.WoodPlanks,
		true
	)

	for plankIndex = -2, 2 do
		createPart(
			model,
			"TopPlank" .. tostring(plankIndex + 3),
			Vector3.new(config.Size.X - 0.08, 0.35, 1.52),
			CFrame.new(0, 0.825, plankIndex * 1.6),
			COLORS.Wood,
			Enum.Material.WoodPlanks,
			false
		)
	end

	addHorizontalSnapPoints(root, config.Size)
end

local function buildWall(model, config, root)
	createPart(
		model,
		"WallPanel",
		Vector3.new(config.Size.X - 1.2, config.Size.Y - 0.8, 0.28),
		CFrame.new(0, config.Size.Y / 2, 0),
		COLORS.Wood,
		Enum.Material.WoodPlanks,
		true
	)
	createPart(
		model,
		"LeftPost",
		Vector3.new(0.6, config.Size.Y, config.Size.Z),
		CFrame.new(-(config.Size.X - 0.6) / 2, config.Size.Y / 2, 0),
		COLORS.DarkWood,
		Enum.Material.Wood,
		true
	)
	createPart(
		model,
		"RightPost",
		Vector3.new(0.6, config.Size.Y, config.Size.Z),
		CFrame.new((config.Size.X - 0.6) / 2, config.Size.Y / 2, 0),
		COLORS.DarkWood,
		Enum.Material.Wood,
		true
	)
	createPart(
		model,
		"TopBeam",
		Vector3.new(config.Size.X - 1.2, 0.55, config.Size.Z),
		CFrame.new(0, config.Size.Y - 0.275, 0),
		COLORS.DarkWood,
		Enum.Material.Wood,
		false
	)
	createPart(
		model,
		"DiagonalBrace",
		Vector3.new(0.35, config.Size.Y - 1, 0.38),
		CFrame.new(0, config.Size.Y / 2, -0.02)
			* CFrame.Angles(0, 0, math.rad(-51)),
		COLORS.LightWood,
		Enum.Material.Wood,
		false
	)

	addWallSnapPoints(root, config.Size)
end

local function buildDoor(model, config, root)
	local postWidth = 0.65
	local openingWidth = config.Size.X - (postWidth * 2)

	createPart(
		model,
		"LeftPost",
		Vector3.new(postWidth, config.Size.Y, config.Size.Z),
		CFrame.new(-(config.Size.X - postWidth) / 2, config.Size.Y / 2, 0),
		COLORS.DarkWood,
		Enum.Material.Wood,
		true
	)
	createPart(
		model,
		"RightPost",
		Vector3.new(postWidth, config.Size.Y, config.Size.Z),
		CFrame.new((config.Size.X - postWidth) / 2, config.Size.Y / 2, 0),
		COLORS.DarkWood,
		Enum.Material.Wood,
		true
	)
	createPart(
		model,
		"TopBeam",
		Vector3.new(openingWidth, 0.65, config.Size.Z),
		CFrame.new(0, config.Size.Y - 0.325, 0),
		COLORS.DarkWood,
		Enum.Material.Wood,
		true
	)
	local doorLeaf = createPart(
		model,
		"DoorLeaf",
		Vector3.new(openingWidth - 0.18, config.Size.Y - 0.85, 0.3),
		CFrame.new(0, (config.Size.Y - 0.85) / 2, 0),
		COLORS.Wood,
		Enum.Material.WoodPlanks,
		true
	)
	doorLeaf:SetAttribute("DoorPart", true)
	createPart(
		model,
		"DoorBrace",
		Vector3.new(openingWidth - 0.55, 0.32, 0.38),
		CFrame.new(0, config.Size.Y / 2, -0.03)
			* CFrame.Angles(0, 0, math.rad(-32)),
		COLORS.LightWood,
		Enum.Material.Wood,
		false
	)
	createPart(
		model,
		"Handle",
		Vector3.new(0.18, 0.18, 0.18),
		CFrame.new(openingWidth * 0.36, config.Size.Y * 0.48, -0.24),
		COLORS.Metal,
		Enum.Material.Metal,
		false
	).Shape = Enum.PartType.Ball

	addWallSnapPoints(root, config.Size)
end

local function buildFloor(model, config, root)
	createPart(
		model,
		"FloorBase",
		Vector3.new(config.Size.X, 0.3, config.Size.Z),
		CFrame.new(0, 0.15, 0),
		COLORS.DarkWood,
		Enum.Material.WoodPlanks,
		true
	)

	for plankIndex = -2, 2 do
		createPart(
			model,
			"FloorPlank" .. tostring(plankIndex + 3),
			Vector3.new(config.Size.X - 0.08, 0.2, 1.52),
			-- Un léger relief évite le z-fighting avec le dessus de la fondation
			-- dans laquelle le plancher est encastré.
			CFrame.new(0, 0.41, plankIndex * 1.6),
			COLORS.Wood,
			Enum.Material.WoodPlanks,
			false
		)
	end

	addHorizontalSnapPoints(root, config.Size)
end

local function buildRoof(model, config, root)
	local panelLength = 4.3
	local panelThickness = 0.3
	local roofAngle = 22

	createPart(
		model,
		"RoofPanelLeft",
		Vector3.new(panelLength, panelThickness, config.Size.Z),
		CFrame.new(-1.95, 0.97, 0) * CFrame.Angles(0, 0, math.rad(roofAngle)),
		COLORS.Wood,
		Enum.Material.WoodPlanks,
		true
	)
	createPart(
		model,
		"RoofPanelRight",
		Vector3.new(panelLength, panelThickness, config.Size.Z),
		CFrame.new(1.95, 0.97, 0) * CFrame.Angles(0, 0, math.rad(-roofAngle)),
		COLORS.Wood,
		Enum.Material.WoodPlanks,
		true
	)
	createPart(
		model,
		"RidgeBeam",
		Vector3.new(0.38, 0.38, config.Size.Z),
		CFrame.new(0, 1.8, 0),
		COLORS.DarkWood,
		Enum.Material.Wood,
		false
	)
	for index, zPosition in ipairs({ -3.6, 3.6 }) do
		createPart(
			model,
			"RoofBrace" .. tostring(index),
			Vector3.new(config.Size.X - 0.35, 0.24, 0.24),
			CFrame.new(0, 0.2, zPosition),
			COLORS.DarkWood,
			Enum.Material.Wood,
			false
		)
	end

	addHorizontalSnapPoints(root, config.Size)
end

local function buildChest(model, config)
	createPart(
		model,
		"ChestBody",
		Vector3.new(config.Size.X - 0.2, 1.8, config.Size.Z - 0.2),
		CFrame.new(0, 0.9, 0),
		COLORS.Wood,
		Enum.Material.WoodPlanks,
		true
	)
	createPart(
		model,
		"ChestLid",
		Vector3.new(config.Size.X, 0.55, config.Size.Z),
		CFrame.new(0, config.Size.Y - 0.275, 0),
		COLORS.LightWood,
		Enum.Material.WoodPlanks,
		true
	)

	for _, xPosition in ipairs({ -1.35, 1.35 }) do
		createPart(
			model,
			"MetalBand",
			Vector3.new(0.22, config.Size.Y, config.Size.Z + 0.02),
			CFrame.new(xPosition, config.Size.Y / 2, 0),
			COLORS.Metal,
			Enum.Material.Metal,
			false
		)
	end

	createPart(
		model,
		"Lock",
		Vector3.new(0.45, 0.55, 0.18),
		CFrame.new(0, config.Size.Y * 0.58, -(config.Size.Z / 2) - 0.04),
		COLORS.Metal,
		Enum.Material.Metal,
		false
	)
end

local function buildCampfire(model)
	for stoneIndex = 1, 8 do
		local angle = ((stoneIndex - 1) / 8) * math.pi * 2
		local position = Vector3.new(
			math.cos(angle) * 1.25,
			0.28,
			math.sin(angle) * 1.25
		)
		createPart(
			model,
			"RingStone" .. tostring(stoneIndex),
			Vector3.new(0.72, 0.56, 0.72),
			CFrame.new(position) * CFrame.Angles(0, -angle, 0),
			stoneIndex % 2 == 0 and COLORS.Stone or COLORS.DarkStone,
			Enum.Material.Slate,
			true
		)
	end

	for logIndex, yaw in ipairs({ -42, 42 }) do
		local log = createPart(
			model,
			"FireLog" .. tostring(logIndex),
			Vector3.new(2.2, 0.34, 0.34),
			CFrame.new(0, 0.55, 0) * CFrame.Angles(0, math.rad(yaw), 0),
			COLORS.DarkWood,
			Enum.Material.Wood,
			false
		)
		log.Shape = Enum.PartType.Cylinder
	end

	local ember = createPart(
		model,
		"Ember",
		Vector3.new(0.75, 0.85, 0.75),
		CFrame.new(0, 0.95, 0),
		COLORS.Ember,
		Enum.Material.Neon,
		false
	)
	ember.Shape = Enum.PartType.Ball
end

local function buildWorkbench(model, config)
	createPart(
		model,
		"Worktop",
		Vector3.new(config.Size.X, 0.5, config.Size.Z),
		CFrame.new(0, config.Size.Y - 0.25, 0),
		COLORS.LightWood,
		Enum.Material.WoodPlanks,
		true
	)

	for legIndex, position in ipairs({
		Vector3.new(-2.05, 1.25, -1.05),
		Vector3.new(2.05, 1.25, -1.05),
		Vector3.new(-2.05, 1.25, 1.05),
		Vector3.new(2.05, 1.25, 1.05),
	}) do
		createPart(
			model,
			"Leg" .. tostring(legIndex),
			Vector3.new(0.45, 2.5, 0.45),
			CFrame.new(position),
			COLORS.DarkWood,
			Enum.Material.Wood,
			true
		)
	end

	createPart(
		model,
		"LowerShelf",
		Vector3.new(4.25, 0.25, 2.15),
		CFrame.new(0, 0.72, 0),
		COLORS.Wood,
		Enum.Material.WoodPlanks,
		false
	)
	createPart(
		model,
		"MetalVice",
		Vector3.new(0.8, 0.65, 0.75),
		CFrame.new(1.7, config.Size.Y - 0.72, -0.82),
		COLORS.Metal,
		Enum.Material.Metal,
		false
	)
end

local function buildBed(model, config)
	createPart(
		model,
		"BedFrame",
		Vector3.new(config.Size.X, 0.55, config.Size.Z),
		CFrame.new(0, 0.275, 0),
		COLORS.DarkWood,
		Enum.Material.Wood,
		true
	)
	createPart(
		model,
		"Mattress",
		Vector3.new(config.Size.X - 0.45, 0.65, config.Size.Z - 0.4),
		CFrame.new(0, 0.875, 0),
		COLORS.Cloth,
		Enum.Material.Fabric,
		true
	)
	createPart(
		model,
		"Pillow",
		Vector3.new(1.35, 0.35, config.Size.Z - 0.75),
		CFrame.new((config.Size.X / 2) - 1.05, 1.375, 0),
		COLORS.Pillow,
		Enum.Material.Fabric,
		false
	)
	createPart(
		model,
		"Headboard",
		Vector3.new(0.35, config.Size.Y, config.Size.Z),
		CFrame.new((config.Size.X / 2) - 0.175, config.Size.Y / 2, 0),
		COLORS.Wood,
		Enum.Material.WoodPlanks,
		true
	)
end

local builders = {
	Foundation = buildFoundation,
	Wall = buildWall,
	Door = buildDoor,
	Floor = buildFloor,
	Roof = buildRoof,
	Chest = buildChest,
	Campfire = buildCampfire,
	Workbench = buildWorkbench,
	Bed = buildBed,
}

function BuildingModelFactory.Create(structureIdOrConfig)
	local config = structureIdOrConfig

	if type(structureIdOrConfig) == "string" then
		config = BuildingsConfig.Get(structureIdOrConfig)
	end

	if type(config) ~= "table"
		or type(config.Id) ~= "string"
		or typeof(config.Size) ~= "Vector3"
	then
		return nil
	end

	local builder = builders[config.Id]
	if not builder then
		return nil
	end

	local model = Instance.new("Model")
	model.Name = config.ModelName or config.Id
	model:SetAttribute("StructureId", config.Id)
	model:SetAttribute("ProceduralFallback", true)
	model:SetAttribute("MaxHealth", config.MaxHealth)

	local root = createRoot(model)
	builder(model, config, root)
	model:PivotTo(CFrame.new())

	return model
end

return BuildingModelFactory
