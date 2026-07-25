local ConsumablesConfig = {
	Berries = {
		DisplayName = "Baies sauvages",
		Category = "Food",

		Effects = {
			Hunger = 15,
		},
	},

	CookedMeat = {
		DisplayName = "Viande cuite",
		Category = "Food",

		Effects = {
			Hunger = 40,
			Health = 5,
		},
	},

	WaterBottle = {
		DisplayName = "Bouteille d\'eau",
		Category = "Drink",

		Effects = {
			Thirst = 35,
		},
	},

	FullCanteen = {
		DisplayName = "Gourde pleine",
		Category = "Drink",

		Effects = {
			Thirst = 65,
		},
	},

	SurvivalRation = {
		DisplayName = "Ration de survie",
		Category = "Food",

		Effects = {
			Hunger = 30,
			Thirst = 10,
			Health = 10,
		},
	},
}

return ConsumablesConfig
