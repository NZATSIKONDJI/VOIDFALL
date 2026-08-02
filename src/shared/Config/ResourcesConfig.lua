local ResourcesConfig = {
	Tree = {
		DisplayName = "Arbre",
		MaxHealth = 4,
		RequiredTool = "Axe",
		HarvestTime = 0.8,
		RespawnTime = 15,
		Rarity = "Common",
		EffectColor = Color3.fromRGB(78, 116, 55),
		AnimationId = "",
		HitSoundId = "",
		BreakSoundId = "",
		Drops = {
			{ ItemId = "Wood", Min = 4, Max = 8, Chance = 1 },
		},
	},
	Rock = {
		DisplayName = "Rocher",
		MaxHealth = 5,
		RequiredTool = "Pickaxe",
		HarvestTime = 1,
		RespawnTime = 18,
		Rarity = "Common",
		EffectColor = Color3.fromRGB(155, 158, 162),
		AnimationId = "",
		HitSoundId = "",
		BreakSoundId = "",
		Drops = {
			{ ItemId = "Stone", Min = 3, Max = 7, Chance = 1 },
		},
	},
	Ore = {
		DisplayName = "Minerai de cuivre",
		MaxHealth = 7,
		RequiredTool = "Pickaxe",
		HarvestTime = 1.2,
		RespawnTime = 25,
		Rarity = "Rare",
		EffectColor = Color3.fromRGB(232, 137, 82),
		AnimationId = "",
		HitSoundId = "",
		BreakSoundId = "",
		Drops = {
			{ ItemId = "CopperOre", Min = 2, Max = 5, Chance = 1 },
			{ ItemId = "Stone", Min = 1, Max = 3, Chance = 0.65 },
		},
	},
	Plant = {
		DisplayName = "Plante fibreuse",
		MaxHealth = 2,
		RequiredTool = "Knife",
		HarvestTime = 0.5,
		RespawnTime = 10,
		Rarity = "Uncommon",
		EffectColor = Color3.fromRGB(88, 190, 94),
		AnimationId = "",
		HitSoundId = "",
		BreakSoundId = "",
		Drops = {
			{ ItemId = "Fiber", Min = 2, Max = 5, Chance = 1 },
			{ ItemId = "Herb", Min = 1, Max = 2, Chance = 0.35 },
		},
	},
	GroundWood = {
		DisplayName = "Branche au sol",
		MaxHealth = 1,
		RequiredTool = nil,
		HarvestTime = 0.25,
		RespawnTime = 8,
		Rarity = "Common",
		EffectColor = Color3.fromRGB(156, 104, 61),
		AnimationId = "",
		HitSoundId = "",
		BreakSoundId = "",
		Drops = {
			{ ItemId = "Wood", Min = 1, Max = 2, Chance = 1 },
		},
	},
}

function ResourcesConfig.Get(resourceId)
	return ResourcesConfig[resourceId]
end

return ResourcesConfig
