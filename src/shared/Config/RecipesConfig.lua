local RecipesConfig = {
	StoneAxe = {
		Id = "StoneAxe",
		DisplayName = "Hache en pierre",
		Description = "Une hache robuste pour récolter le bois.",
		Category = "Tools",
		Duration = 3,
		Locked = false,
		Ingredients = { Wood = 3, Stone = 2 },
		Result = { ItemId = "StoneAxe", Quantity = 1 },
	},
	StonePickaxe = {
		Id = "StonePickaxe",
		DisplayName = "Pioche en pierre",
		Description = "Une pioche adaptée aux rochers et minerais.",
		Category = "Tools",
		Duration = 4,
		Locked = false,
		Ingredients = { Wood = 3, Stone = 4 },
		Result = { ItemId = "StonePickaxe", Quantity = 1 },
	},
	Rope = {
		Id = "Rope",
		DisplayName = "Corde",
		Description = "Un composant fabriqué à partir de fibres.",
		Category = "Components",
		Duration = 0,
		Locked = false,
		Ingredients = { Fiber = 3 },
		Result = { ItemId = "Rope", Quantity = 1 },
	},
	Bandage = {
		Id = "Bandage",
		DisplayName = "Bandage",
		Description = "Un soin simple en fibres et herbes.",
		Category = "Consumables",
		Duration = 2,
		Locked = false,
		Ingredients = { Fiber = 2, Herb = 1 },
		Result = { ItemId = "Bandage", Quantity = 1 },
	},
	Backpack = {
		Id = "Backpack",
		DisplayName = "Sac à dos",
		Description = "Équipe un sac et débloque 15 emplacements supplémentaires.",
		Category = "Equipment",
		Duration = 6,
		Locked = false,
		MaxQuantity = 1,
		Ingredients = { Fiber = 8, Rope = 2, Wood = 2 },
		Result = { ItemId = "Backpack", Quantity = 1 },
	},
	CopperHammer = {
		Id = "CopperHammer",
		DisplayName = "Marteau en cuivre",
		Description = "Un marteau avancé à débloquer.",
		Category = "Tools",
		Duration = 6,
		Locked = true,
		Ingredients = { Wood = 3, CopperOre = 6 },
		Result = { ItemId = "CopperHammer", Quantity = 1 },
	},
}

function RecipesConfig.Get(recipeId)
	return RecipesConfig[recipeId]
end

function RecipesConfig.GetAll()
	local recipes = {}
	for key, recipe in pairs(RecipesConfig) do
		if type(recipe) == "table" and recipe.Id == key then
			table.insert(recipes, recipe)
		end
	end
	table.sort(recipes, function(a, b)
		return a.DisplayName < b.DisplayName
	end)
	return recipes
end

return RecipesConfig
