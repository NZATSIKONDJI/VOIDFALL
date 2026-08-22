local Players = game:GetService("Players")

local PlayerService = {}

PlayerService.PlayerData = {}

function PlayerService:CreatePlayerData(player)
	if self.PlayerData[player] then
		return self.PlayerData[player]
	end

	self.PlayerData[player] = {
		Health = 100,
		MaxHealth = 100,

		Hunger = 100,
		MaxHunger = 100,

		Thirst = 100,
		MaxThirst = 100,

		Stamina = 100,
		MaxStamina = 100,

		Inventory = {
			SchemaVersion = 3,
			MaxSlots = 10,
			BaseSlots = 10,
			BackpackSlots = 15,
			HasBackpack = false,
			BackpackEquipped = false,
			HotbarSlots = 6,
			SelectedSlot = 1,

			Slots = {
				[1] = { ItemId = "ScrapMetal", Quantity = 10 },
				[2] = { ItemId = "IronOre", Quantity = 10 },
				[3] = { ItemId = "Axe", Quantity = 10 },
				[4] = { ItemId = "Hammer", Quantity = 10 },
				[5] = { ItemId = "Rope", Quantity = 10 },
				[6] = { ItemId = "Bandage", Quantity = 10 },
				[7] = { ItemId = "WaterBottle", Quantity = 10 },
				[8] = { ItemId = "Wood", Quantity = 10 },
				[9] = { ItemId = "CookedMeat", Quantity = 10 },
				[10] = { ItemId = "Fiber", Quantity = 10 },
				
			},
		},

		IsRunning = false,
	}

	player:SetAttribute("Health", 100)
	player:SetAttribute("MaxHealth", 100)

	player:SetAttribute("Hunger", 100)
	player:SetAttribute("MaxHunger", 100)

	player:SetAttribute("Thirst", 100)
	player:SetAttribute("MaxThirst", 100)

	player:SetAttribute("Stamina", 100)
	player:SetAttribute("MaxStamina", 100)

	player:SetAttribute("IsRunning", false)

	print("[PlayerService] Données créées pour", player.Name)

	return self.PlayerData[player]
end

function PlayerService:RemovePlayerData(player)
	self.PlayerData[player] = nil

	print("[PlayerService] Données supprimées pour", player.Name)
end

function PlayerService:GetPlayerData(player)
	return self.PlayerData[player]
end

function PlayerService:Init()
	print("[PlayerService] Initialisé")
end

function PlayerService:Start()
	Players.PlayerAdded:Connect(function(player)
		self:CreatePlayerData(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:RemovePlayerData(player)
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		self:CreatePlayerData(player)
	end

	print("[PlayerService] Démarré")
end

return PlayerService
