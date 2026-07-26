local InventoryService = {}

function InventoryService:Init()
	print("[InventoryService] Initialisé")
end

function InventoryService:Start()
	print("[InventoryService] Démarré")
end
local PlayerService = require(
	script.Parent:WaitForChild("PlayerService")
)



function InventoryService:HasItem(player, itemId, amount)
	amount = amount or 1

	local playerData = PlayerService:GetPlayerData(player)

	if not playerData then
		return false
	end

	local inventory = playerData.Inventory

	if not inventory then
		return false
	end

	local currentAmount = inventory[itemId] or 0

	return currentAmount >= amount
end

function InventoryService:GetItemAmount(player, itemId)
	local playerData = PlayerService:GetPlayerData(player)

	if not playerData or not playerData.Inventory then
		return 0
	end

	return playerData.Inventory[itemId] or 0
end

function InventoryService:AddItem(player, itemId, amount)
	amount = amount or 1

	if amount <= 0 then
		return false
	end

	local playerData = PlayerService:GetPlayerData(player)

	if not playerData or not playerData.Inventory then
		return false
	end

	local currentAmount = playerData.Inventory[itemId] or 0

	playerData.Inventory[itemId] = currentAmount + amount

	print(
		"[InventoryService] Ajout :",
		itemId,
		amount,
		"Nouveau total :",
		playerData.Inventory[itemId]
	)
	self:SyncInventory(player)
	return true
end

function InventoryService:RemoveItem(player, itemId, amount)
	amount = amount or 1

	if amount <= 0 then
		return false
	end

	if not self:HasItem(player, itemId, amount) then
		return false
	end

	local playerData = PlayerService:GetPlayerData(player)

	playerData.Inventory[itemId] -= amount

	print(
		"[InventoryService] Retrait :",
		itemId,
		amount,
		"Restant :",
		playerData.Inventory[itemId]

	)
	   self:SyncInventory(player)

	return true
end
function InventoryService:SyncInventory(player)
	local playerData = PlayerService:GetPlayerData(player)

	if not playerData or not playerData.Inventory then
		return
	end

	player:SetAttribute(
		"Inventory_Berries",
		playerData.Inventory.Berries or 0
	)

	player:SetAttribute(
		"Inventory_WaterBottle",
		playerData.Inventory.WaterBottle or 0
	)

	player:SetAttribute(
		"Inventory_CookedMeat",
		playerData.Inventory.CookedMeat or 0
	)
end

return InventoryService
