local ItemsConfig = {
	Berries = {
		Id = "Berries",
		DisplayName = "Baies sauvages",
		Description = "Des baies comestibles qui restaurent légèrement la faim.",
		Category = "Consumable",

		MaxStack = 20,

		
		Icon = "rbxassetid://94613311023376",

		Consumable = {
			Hunger = 15,
			Thirst = 0,
			Health = 0,
			Stamina = 0,
		},
	},

	WaterBottle = {
		Id = "WaterBottle",
		DisplayName = "Bouteille d'eau",
		Description = "Une bouteille d'eau qui restaure la soif.",
		Category = "Consumable",

		MaxStack = 10,

		Icon = "rbxassetid://137975752555061",

		Consumable = {
			Hunger = 0,
			Thirst = 35,
			Health = 0,
			Stamina = 0,
		},
	},

	CookedMeat = {
		Id = "CookedMeat",
		DisplayName = "Viande cuite",
		Description = "Une viande cuite qui restaure fortement la faim.",
		Category = "Consumable",

		MaxStack = 10,
		Icon = "rbxassetid://117699126806745",
		Consumable = {
			Hunger = 40,
			Thirst = 0,
			Health = 5,
			Stamina = 0,
		},
	},

	Wood = {
		Id = "Wood",
		DisplayName = "Bois",
		Description = "Une ressource utilisée pour fabriquer et construire.",
		Category = "Resource",

		MaxStack = 50,

		Icon = "rbxassetid://119799293275170",
	},

	Stone = {
		Id = "Stone",
		DisplayName = "Pierre",
		Description = "Une ressource solide utilisée pour fabriquer des outils.",
		Category = "Resource",

		MaxStack = 75,

		Icon = "rbxassetid://88887098707097",
	},

	Fiber = {
		Id = "Fiber",
		DisplayName = "Fibre",
		Description = "Une fibre végétale utilisée dans plusieurs fabrications.",
		Category = "Resource",

		MaxStack = 50,

		Icon = "rbxassetid://127002445285254",
	},

	ScrapMetal = {
		Id = "ScrapMetal", DisplayName = "Fer",
		Description = "Un métal utilisé pour les constructions et fabrications avancées.",
		Category = "Resource", MaxStack = 50, Icon = "rbxassetid://97327096995415",
	},
	IronOre = {
		Id = "IronOre", DisplayName = "Minerai de fer",
		Description = "Un minerai brut extrait des gisements de fer.",
		Category = "Resource", MaxStack = 50, Icon = "rbxassetid://101924497952567",
	},
	-- CompatibilitÃ© avec les anciennes sauvegardes qui utilisent l'identifiant "Iron".
	Iron = {
		Id = "Iron", DisplayName = "Minerai de fer",
		Description = "Un minerai brut extrait des gisements de fer.",
		Category = "Resource", MaxStack = 50, Icon = "rbxassetid://101924497952567",
	},
	Herb = {
		Id = "Herb", DisplayName = "Herbe médicinale",
		Description = "Une plante utile pour les préparations.",
		Category = "Resource", MaxStack = 50, Icon = "rbxassetid://100379384256579",
	},
	Axe = {
		Id = "Axe", DisplayName = "Hache", Description = "Récolte le bois.",
		Category = "Tool", MaxStack = 1, Icon = "rbxassetid://135958736643502",
		ModelAssetId = 92392999113504,
	},
	Pickaxe = {
		Id = "Pickaxe", DisplayName = "Pioche", Description = "Brise rochers et minerais.",
		Category = "Tool", MaxStack = 1, Icon = "rbxassetid://85535726860228",
	},
	Knife = {
		Id = "Knife", DisplayName = "Couteau", Description = "Coupe les plantes.",
		Category = "Tool", MaxStack = 1, Icon = "rbxassetid://108583238115948",
		ModelAssetId = 103593139219041,
	},
	Hammer = {
		Id = "Hammer", DisplayName = "Marteau", Description = "Outil de construction.",
		Category = "Tool", MaxStack = 1, Icon = "rbxassetid://109850025571476",
		ModelAssetId = 97763672351788,
	},
	Backpack = {
		Id = "Backpack", DisplayName = "Sac à dos",
		Description = "Équipe-le dans le dos pour débloquer 15 emplacements supplémentaires.",
		Category = "Equipment", MaxStack = 1, Icon = "rbxassetid://86101195310814",
		Unique = true, InventorySlotsBonus = 15, EquipmentSlot = "Back",
	},
	StoneAxe = {
		Id = "StoneAxe", DisplayName = "Hache en pierre",
		Description = "Une hache robuste pour récolter le bois.",
		Category = "Tool", MaxStack = 1, Icon = "",
	},
	StonePickaxe = {
		Id = "StonePickaxe", DisplayName = "Pioche en pierre",
		Description = "Une pioche robuste pour les minerais.",
		Category = "Tool", MaxStack = 1, Icon = "",
	},
	IronHammer = {
		Id = "IronHammer", DisplayName = "Marteau en fer",
		Description = "Un marteau avancé de construction.",
		Category = "Tool", MaxStack = 1, Icon = "",
	},
	Rope = {
		Id = "Rope", DisplayName = "Corde",
		Description = "Un composant souple en fibres tressées.",
		Category = "Component", MaxStack = 20, Icon = "rbxassetid://128713172394682",
	},
	Bandage = {
		Id = "Bandage", DisplayName = "Bandage",
		Description = "Un bandage fabriqué avec des plantes.",
		Category = "Consumable", MaxStack = 10, Icon = "rbxassetid://110476939440504",
	},
}

function ItemsConfig.GetItem(itemId)
	if type(itemId) ~= "string" then
		return nil
	end

	return ItemsConfig[itemId]
end

function ItemsConfig.IsValidItem(itemId)
	return ItemsConfig.GetItem(itemId) ~= nil
end

function ItemsConfig.GetMaxStack(itemId)
	local item = ItemsConfig.GetItem(itemId)

	if not item then
		return 0
	end

	return item.MaxStack or 1
end

function ItemsConfig.IsConsumable(itemId)
	local item = ItemsConfig.GetItem(itemId)

	if not item then
		return false
	end

	return item.Category == "Consumable"
		and type(item.Consumable) == "table"
end

function ItemsConfig.GetIcon(itemId)
	local item = ItemsConfig.GetItem(itemId)

	if not item then
		return ""
	end

	return item.Icon or ""
end

return ItemsConfig
