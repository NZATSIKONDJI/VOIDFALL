local InventoryService = require(script.Parent.InventoryService)

local DropService = {}

local rarityQuantityMultipliers = {
	Common = 1,
	Uncommon = 1.15,
	Rare = 1.35,
	Epic = 1.65,
	Legendary = 2,
}

function DropService:GiveDrops(player, dropDefinitions, rarity)
	local awarded = {}
	local quantityMultiplier = rarityQuantityMultipliers[rarity] or 1

	for _, drop in ipairs(dropDefinitions or {}) do
		local chance = tonumber(drop.Chance) or 1

		if math.random() <= chance then
			local minimum = math.max(0, math.floor(tonumber(drop.Min) or 1))
			local maximum = math.max(minimum, math.floor(tonumber(drop.Max) or minimum))
			local amount = math.max(1, math.floor(
				math.random(minimum, maximum) * quantityMultiplier
			))

			if amount > 0 and InventoryService:AddItem(player, drop.ItemId, amount) then
				table.insert(awarded, {
					ItemId = drop.ItemId,
					Quantity = amount,
				})
			end
		end
	end

	return awarded
end

function DropService:Init()
	print("[DropService] Initialisé")
end

function DropService:Start()
	print("[DropService] Démarré")
end

return DropService
