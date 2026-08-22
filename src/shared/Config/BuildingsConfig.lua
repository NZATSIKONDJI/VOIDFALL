local DEFAULT_GRID_SIZE = 2
local DEFAULT_MAX_DISTANCE = 30
local DEFAULT_ROTATION_STEP = 90
local WALL_HEIGHT = 6

local buildingOrder = {
	"Foundation",
	"Wall",
	"Door",
	"Floor",
	"Roof",
	"Chest",
	"Campfire",
	"Workbench",
	"Bed",
}

local BuildingsConfig = {
	Foundation = {
		Id = "Foundation",
		DisplayName = "Fondation",
		Description = "Une base solide sur laquelle assembler un abri.",
		Category = "Structural",
		SortOrder = 1,
		ModelName = "Foundation",
		Size = Vector3.new(8, 1, 8),
		PlacementType = "Ground",
		RequiresHammer = true,
		Cost = { Wood = 12, Stone = 4 },
		MaxHealth = 700,
		RepairCost = { Wood = 3, Stone = 1 },
	},
	Wall = {
		Id = "Wall",
		DisplayName = "Mur",
		Description = "Un mur en bois renforcé pour fermer un abri.",
		Category = "Structural",
		SortOrder = 2,
		ModelName = "Wall",
		Size = Vector3.new(8, WALL_HEIGHT, 0.5),
		CollisionSize = Vector3.new(7.2, WALL_HEIGHT, 0.5),
		PlacementType = "Edge",
		RequiresHammer = true,
		Cost = { Wood = 8, Stone = 2 },
		MaxHealth = 450,
		RepairCost = { Wood = 2, Stone = 1 },
	},
	Door = {
		Id = "Door",
		DisplayName = "Porte",
		Description = "Une porte simple avec des renforts métalliques.",
		Category = "Structural",
		SortOrder = 3,
		ModelName = "Door",
		Size = Vector3.new(8, WALL_HEIGHT, 0.5),
		CollisionSize = Vector3.new(7.2, WALL_HEIGHT, 0.5),
		PlacementType = "Edge",
		RequiresHammer = true,
		Cost = { Wood = 10, Fiber = 2, ScrapMetal = 1 },
		MaxHealth = 400,
		RepairCost = { Wood = 3, Fiber = 1 },
	},
	Floor = {
		Id = "Floor",
		DisplayName = "Sol",
		Description = "Un plancher modulaire à poser sur une fondation.",
		Category = "Structural",
		SortOrder = 4,
		ModelName = "Floor",
		Size = Vector3.new(8, 0.5, 8),
		CollisionSize = Vector3.new(7.2, 0.5, 7.2),
		PlacementType = "Foundation",
		RequiresHammer = true,
		Cost = { Wood = 6 },
		MaxHealth = 300,
		RepairCost = { Wood = 2 },
	},
	Roof = {
		Id = "Roof",
		DisplayName = "Toit",
		Description = "Un toit en bois qui protège un module de la base.",
		Category = "Structural",
		SortOrder = 5,
		ModelName = "Roof",
		Size = Vector3.new(8, 2, 8),
		CollisionSize = Vector3.new(7.2, 1.8, 7.2),
		PlacementType = "Roof",
		SupportHeight = WALL_HEIGHT,
		RequiresHammer = true,
		Cost = { Wood = 10, Fiber = 2 },
		MaxHealth = 350,
		RepairCost = { Wood = 3, Fiber = 1 },
	},
	Chest = {
		Id = "Chest",
		DisplayName = "Coffre",
		Description = "Un coffre pour stocker les ressources de la base.",
		Category = "Storage",
		SortOrder = 6,
		ModelName = "Chest",
		Size = Vector3.new(4, 2.5, 2.5),
		PlacementType = "Surface",
		RequiresHammer = true,
		Cost = { Wood = 12, ScrapMetal = 2 },
		MaxHealth = 300,
		RepairCost = { Wood = 3, ScrapMetal = 1 },
		StorageSlots = 12,
	},
	Campfire = {
		Id = "Campfire",
		DisplayName = "Feu de camp",
		Description = "Un foyer rudimentaire pour éclairer et cuisiner.",
		Category = "Utility",
		SortOrder = 7,
		ModelName = "Campfire",
		Size = Vector3.new(3.5, 1.5, 3.5),
		PlacementType = "Ground",
		RequiresHammer = true,
		Cost = { Wood = 4, Stone = 8 },
		MaxHealth = 250,
		RepairCost = { Wood = 1, Stone = 2 },
	},
	Workbench = {
		Id = "Workbench",
		DisplayName = "Établi",
		Description = "Un établi robuste destiné aux fabrications avancées.",
		Category = "Utility",
		SortOrder = 8,
		ModelName = "Workbench",
		Size = Vector3.new(5, 3, 3),
		PlacementType = "Surface",
		RequiresHammer = true,
		Cost = { Wood = 16, Stone = 6, ScrapMetal = 2 },
		MaxHealth = 500,
		RepairCost = { Wood = 4, Stone = 2, ScrapMetal = 1 },
	},
	Bed = {
		Id = "Bed",
		DisplayName = "Lit",
		Description = "Un couchage qui pourra servir de point de réapparition.",
		Category = "Utility",
		SortOrder = 9,
		ModelName = "Bed",
		Size = Vector3.new(6, 2, 3.5),
		PlacementType = "Surface",
		RequiresHammer = true,
		Cost = { Wood = 10, Fiber = 8, Rope = 1 },
		MaxHealth = 250,
		RepairCost = { Wood = 3, Fiber = 2 },
	},
}

for _, structureId in ipairs(buildingOrder) do
	local config = BuildingsConfig[structureId]
	config.GridSize = DEFAULT_GRID_SIZE
	config.MaxDistance = DEFAULT_MAX_DISTANCE
	config.RotationStep = DEFAULT_ROTATION_STEP
end

function BuildingsConfig.Get(structureId)
	if type(structureId) ~= "string" then
		return nil
	end

	local config = rawget(BuildingsConfig, structureId)
	if type(config) ~= "table" or config.Id ~= structureId then
		return nil
	end
	return config
end

function BuildingsConfig.GetAll()
	local buildings = {}

	for _, structureId in ipairs(buildingOrder) do
		table.insert(buildings, BuildingsConfig[structureId])
	end

	return buildings
end

return BuildingsConfig
