local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerService = require(
	script.Parent:WaitForChild("PlayerService")
)

local ConfigFolder = ReplicatedStorage
	:WaitForChild("Shared")
	:WaitForChild("Config")

local ItemsConfig = require(
	ConfigFolder:WaitForChild("ItemsConfig")
)

local InventoryService = {}

local DEFAULT_MAX_SLOTS = 24
local DEFAULT_HOTBAR_SLOTS = 6
local REQUEST_COOLDOWN = 0.08

local getInventoryRemote
local inventoryUpdatedRemote
local moveItemRemote
local splitStackRemote
local selectSlotRemote

local lastRequestTimes = {}

local function normalizeItemId(itemId)
	if type(itemId) ~= "string" then
		return nil
	end

	local normalized = string.gsub(itemId, "^%s*(.-)%s*$", "%1")
	return string.lower(normalized)
end

local function getMaxStack(itemId)
	local configuredMaxStack = tonumber(
		ItemsConfig.GetMaxStack(itemId)
	)

	if configuredMaxStack and configuredMaxStack > 0 then
		return configuredMaxStack
	end

	local normalizedItemId = normalizeItemId(itemId)

	for configuredId, itemData in pairs(ItemsConfig) do
		if type(itemData) == "table"
			and normalizeItemId(configuredId) == normalizedItemId
		then
			return tonumber(itemData.MaxStack) or 1
		end
	end

	return 1
end

local function isPositiveInteger(value)
	return type(value) == "number"
		and value > 0
		and value == math.floor(value)
end

local function createDefaultInventory()
	return {
		MaxSlots = DEFAULT_MAX_SLOTS,
		HotbarSlots = DEFAULT_HOTBAR_SLOTS,
		SelectedSlot = 1,

		Slots = {},
	}
end

local function isValidSlotIndex(inventory, slotIndex)
	return type(slotIndex) == "number"
		and slotIndex == math.floor(slotIndex)
		and slotIndex >= 1
		and slotIndex <= inventory.MaxSlots
end

local function getOrCreateNetworkFolder()
	local networkFolder = ReplicatedStorage:FindFirstChild("Network")

	if not networkFolder then
		networkFolder = Instance.new("Folder")
		networkFolder.Name = "Network"
		networkFolder.Parent = ReplicatedStorage
	end

	return networkFolder
end

local function getOrCreateRemoteEvent(parent, remoteName)
	local existing = parent:FindFirstChild(remoteName)

	if existing then
		if existing:IsA("RemoteEvent") then
			return existing
		end

		existing:Destroy()
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = remoteName
	remote.Parent = parent

	return remote
end

local function getOrCreateRemoteFunction(parent, remoteName)
	local existing = parent:FindFirstChild(remoteName)

	if existing then
		if existing:IsA("RemoteFunction") then
			return existing
		end

		existing:Destroy()
	end

	local remote = Instance.new("RemoteFunction")
	remote.Name = remoteName
	remote.Parent = parent

	return remote
end

local function canProcessRequest(player)
	local now = os.clock()
	local previousTime = lastRequestTimes[player] or 0

	if now - previousTime < REQUEST_COOLDOWN then
		return false
	end

	lastRequestTimes[player] = now

	return true
end

local function addToInventoryData(inventory, itemId, amount)
	local itemData = ItemsConfig.GetItem(itemId)

	if not itemData then
		return amount
	end

	local maxStack = itemData.MaxStack or 1
	local remaining = amount

	for slotIndex = 1, inventory.MaxSlots do
		local slotData = inventory.Slots[slotIndex]

		if slotData
			and slotData.ItemId == itemId
			and slotData.Quantity < maxStack
		then
			local availableSpace =
				maxStack - slotData.Quantity

			local amountToAdd = math.min(
				availableSpace,
				remaining
			)

			slotData.Quantity += amountToAdd
			remaining -= amountToAdd

			if remaining <= 0 then
				return 0
			end
		end
	end

	for slotIndex = 1, inventory.MaxSlots do
		if inventory.Slots[slotIndex] == nil then
			local amountToAdd = math.min(
				maxStack,
				remaining
			)

			inventory.Slots[slotIndex] = {
				ItemId = itemId,
				Quantity = amountToAdd,
			}

			remaining -= amountToAdd

			if remaining <= 0 then
				return 0
			end
		end
	end

	return remaining
end

local function migrateOldInventory(oldInventory)
	local newInventory = createDefaultInventory()

	for itemId, quantity in pairs(oldInventory) do
		if type(itemId) == "string"
			and ItemsConfig.IsValidItem(itemId)
			and type(quantity) == "number"
			and quantity > 0
		then
			addToInventoryData(
				newInventory,
				itemId,
				math.floor(quantity)
			)
		end
	end

	return newInventory
end

function InventoryService:EnsureInventory(player)
	local playerData = PlayerService:GetPlayerData(player)

	if not playerData then
		return nil
	end

	local inventory = playerData.Inventory

	if type(inventory) ~= "table" then
		inventory = createDefaultInventory()
		playerData.Inventory = inventory

		return inventory
	end

	if type(inventory.Slots) ~= "table" then
		inventory = migrateOldInventory(inventory)
		playerData.Inventory = inventory

		print(
			"[InventoryService] Ancien inventaire migré pour",
			player.Name
		)

		return inventory
	end

	inventory.MaxSlots =
		tonumber(inventory.MaxSlots)
		or DEFAULT_MAX_SLOTS

	inventory.MaxSlots = math.max(
		1,
		math.floor(inventory.MaxSlots)
	)

	inventory.HotbarSlots =
		tonumber(inventory.HotbarSlots)
		or DEFAULT_HOTBAR_SLOTS

	inventory.HotbarSlots = math.clamp(
		math.floor(inventory.HotbarSlots),
		1,
		inventory.MaxSlots
	)

	inventory.SelectedSlot =
		tonumber(inventory.SelectedSlot)
		or 1

	inventory.SelectedSlot = math.clamp(
		math.floor(inventory.SelectedSlot),
		1,
		inventory.HotbarSlots
	)

	return inventory
end

function InventoryService:GetInventory(player)
	return self:EnsureInventory(player)
end

function InventoryService:GetItemAmount(player, itemId)
	if not ItemsConfig.IsValidItem(itemId) then
		return 0
	end

	local inventory = self:EnsureInventory(player)

	if not inventory then
		return 0
	end

	local totalAmount = 0

	for slotIndex = 1, inventory.MaxSlots do
		local slotData = inventory.Slots[slotIndex]

		if slotData and slotData.ItemId == itemId then
			totalAmount += slotData.Quantity
		end
	end

	return totalAmount
end

function InventoryService:HasItem(player, itemId, amount)
	amount = amount or 1

	if not isPositiveInteger(amount) then
		return false
	end

	return self:GetItemAmount(player, itemId) >= amount
end

function InventoryService:CanAddItem(player, itemId, amount)
	amount = amount or 1
	if not ItemsConfig.IsValidItem(itemId) or not isPositiveInteger(amount) then
		return false
	end
	local inventory = self:EnsureInventory(player)
	if not inventory then
		return false
	end
	local maxStack = ItemsConfig.GetMaxStack(itemId)
	local capacity = 0
	for slotIndex = 1, inventory.MaxSlots do
		local slotData = inventory.Slots[slotIndex]
		if not slotData then
			capacity += maxStack
		elseif slotData.ItemId == itemId then
			capacity += math.max(0, maxStack - (tonumber(slotData.Quantity) or 0))
		end
		if capacity >= amount then
			return true
		end
	end
	return false
end

function InventoryService:AddItem(player, itemId, amount)
	amount = amount or 1

	if not ItemsConfig.IsValidItem(itemId) then
		warn(
			"[InventoryService] Objet inconnu :",
			tostring(itemId)
		)

		return false
	end

	if not isPositiveInteger(amount) then
		return false
	end

	local inventory = self:EnsureInventory(player)

	if not inventory then
		return false
	end

	local remaining = addToInventoryData(
		inventory,
		itemId,
		amount
	)

	local amountAdded = amount - remaining

	if amountAdded > 0 then
		print(
			"[InventoryService] Ajout :",
			itemId,
			amountAdded,
			"Total :",
			self:GetItemAmount(player, itemId)
		)

		self:SyncInventory(player)
	end

	return remaining == 0
end

function InventoryService:RemoveItem(player, itemId, amount)
	amount = amount or 1

	if not isPositiveInteger(amount) then
		return false
	end

	if not self:HasItem(player, itemId, amount) then
		return false
	end

	local inventory = self:EnsureInventory(player)

	if not inventory then
		return false
	end

	local remaining = amount

	for slotIndex = inventory.MaxSlots, 1, -1 do
		local slotData = inventory.Slots[slotIndex]

		if slotData and slotData.ItemId == itemId then
			local amountToRemove = math.min(
				slotData.Quantity,
				remaining
			)

			slotData.Quantity -= amountToRemove
			remaining -= amountToRemove

			if slotData.Quantity <= 0 then
				inventory.Slots[slotIndex] = nil
			end

			if remaining <= 0 then
				break
			end
		end
	end

	print(
		"[InventoryService] Retrait :",
		itemId,
		amount,
		"Restant :",
		self:GetItemAmount(player, itemId)
	)

	self:SyncInventory(player)

	return true
end

function InventoryService:GetSlot(player, slotIndex)
	local inventory = self:EnsureInventory(player)

	if not inventory then
		return nil
	end

	if not isValidSlotIndex(inventory, slotIndex) then
		return nil
	end

	return inventory.Slots[slotIndex]
end

function InventoryService:RemoveFromSlot(
	player,
	slotIndex,
	amount
)
	amount = amount or 1

	local inventory = self:EnsureInventory(player)

	if not inventory then
		return false
	end

	if not isValidSlotIndex(inventory, slotIndex) then
		return false
	end

	if not isPositiveInteger(amount) then
		return false
	end

	local slotData = inventory.Slots[slotIndex]

	if not slotData or slotData.Quantity < amount then
		return false
	end

	slotData.Quantity -= amount

	if slotData.Quantity <= 0 then
		inventory.Slots[slotIndex] = nil
	end

	self:SyncInventory(player)

	return true
end

function InventoryService:MoveItem(
	player,
	fromSlotIndex,
	toSlotIndex
)
	local inventory = self:EnsureInventory(player)

	if not inventory then
		return false
	end

	if not isValidSlotIndex(inventory, fromSlotIndex)
		or not isValidSlotIndex(inventory, toSlotIndex)
	then
		return false
	end

	if fromSlotIndex == toSlotIndex then
		return true
	end

	local fromSlot = inventory.Slots[fromSlotIndex]
	local toSlot = inventory.Slots[toSlotIndex]

	if not fromSlot then
		return false
	end

	if not toSlot then
		inventory.Slots[toSlotIndex] = fromSlot
		inventory.Slots[fromSlotIndex] = nil

		self:SyncInventory(player)

		return true
	end

	local sameItem = normalizeItemId(fromSlot.ItemId) ~= nil
		and normalizeItemId(fromSlot.ItemId) == normalizeItemId(toSlot.ItemId)

	print(
		"[InventoryService] MoveItem :",
		fromSlotIndex,
		"->",
		toSlotIndex,
		"source =",
		tostring(fromSlot.ItemId),
		"cible =",
		tostring(toSlot.ItemId),
		"même objet =",
		sameItem
	)

	-- Le serveur choisit seul : même objet = fusion, sinon permutation.
	if sameItem then
		local maxStack = getMaxStack(fromSlot.ItemId)
		local fromQuantity = tonumber(fromSlot.Quantity) or 0
		local toQuantity = tonumber(toSlot.Quantity) or 0
		local freeSpace = maxStack - toQuantity

		if freeSpace <= 0 or fromQuantity <= 0 then
			return false
		end

		local amountToMove = math.min(
			freeSpace,
			fromQuantity
		)

		toSlot.Quantity = toQuantity + amountToMove
		fromSlot.Quantity = fromQuantity - amountToMove

		if fromSlot.Quantity <= 0 then
			inventory.Slots[fromSlotIndex] = nil
		end

		self:SyncInventory(player)

		return true
	end

	inventory.Slots[fromSlotIndex] = toSlot
	inventory.Slots[toSlotIndex] = fromSlot

	self:SyncInventory(player)

	return true
end

function InventoryService:SplitStack(
	player,
	fromSlotIndex,
	toSlotIndex,
	amount
)
	local inventory = self:EnsureInventory(player)

	if not inventory then
		return false
	end

	if not isValidSlotIndex(inventory, fromSlotIndex)
		or not isValidSlotIndex(inventory, toSlotIndex)
	then
		return false
	end

	if fromSlotIndex == toSlotIndex then
		return false
	end

	if not isPositiveInteger(amount) then
		return false
	end

	local fromSlot = inventory.Slots[fromSlotIndex]
	local toSlot = inventory.Slots[toSlotIndex]

	if not fromSlot then
		return false
	end

	if amount >= fromSlot.Quantity then
		return false
	end

	if not toSlot then
		fromSlot.Quantity -= amount

		inventory.Slots[toSlotIndex] = {
			ItemId = fromSlot.ItemId,
			Quantity = amount,
		}

		self:SyncInventory(player)

		return true
	end

	if toSlot.ItemId ~= fromSlot.ItemId then
		return false
	end

	local maxStack = ItemsConfig.GetMaxStack(
		fromSlot.ItemId
	)

	local freeSpace = maxStack - toSlot.Quantity

	if freeSpace <= 0 then
		return false
	end

	local amountToMove = math.min(
		amount,
		freeSpace
	)

	fromSlot.Quantity -= amountToMove
	toSlot.Quantity += amountToMove

	self:SyncInventory(player)

	return true
end

function InventoryService:SetSelectedSlot(player, slotIndex)
	local inventory = self:EnsureInventory(player)

	if not inventory then
		return false
	end

	if type(slotIndex) ~= "number"
		or slotIndex ~= math.floor(slotIndex)
		or slotIndex < 1
		or slotIndex > inventory.HotbarSlots
	then
		return false
	end

	inventory.SelectedSlot = slotIndex

	player:SetAttribute(
		"Inventory_SelectedSlot",
		slotIndex
	)

	return true
end

function InventoryService:GetClientInventory(player)
	local inventory = self:EnsureInventory(player)

	if not inventory then
		return nil
	end

	local clientInventory = {
		MaxSlots = inventory.MaxSlots,
		HotbarSlots = inventory.HotbarSlots,
		SelectedSlot = inventory.SelectedSlot,
		Slots = {},
	}

	for slotIndex = 1, inventory.MaxSlots do
		local slotData = inventory.Slots[slotIndex]

		if slotData then
			clientInventory.Slots[slotIndex] = {
				ItemId = slotData.ItemId,
				Quantity = slotData.Quantity,
			}
		else
			-- Évite les tableaux numériques avec des trous lors de la réplication.
			clientInventory.Slots[slotIndex] = false
		end
	end

	return clientInventory
end

function InventoryService:SyncInventory(player)
	local inventory = self:EnsureInventory(player)

	if not inventory then
		return
	end

	player:SetAttribute(
		"Inventory_Berries",
		self:GetItemAmount(player, "Berries")
	)

	player:SetAttribute(
		"Inventory_WaterBottle",
		self:GetItemAmount(player, "WaterBottle")
	)

	player:SetAttribute(
		"Inventory_CookedMeat",
		self:GetItemAmount(player, "CookedMeat")
	)

	player:SetAttribute(
		"Inventory_MaxSlots",
		inventory.MaxSlots
	)

	player:SetAttribute(
		"Inventory_HotbarSlots",
		inventory.HotbarSlots
	)

	player:SetAttribute(
		"Inventory_SelectedSlot",
		inventory.SelectedSlot
	)

	local inventoryVersion =
		player:GetAttribute("Inventory_Version")
		or 0

	player:SetAttribute(
		"Inventory_Version",
		inventoryVersion + 1
	)

	if inventoryUpdatedRemote then
		inventoryUpdatedRemote:FireClient(
			player,
			self:GetClientInventory(player)
		)
	end
end

function InventoryService:InitializePlayer(player)
	task.spawn(function()
		for _ = 1, 100 do
			if not player.Parent then
				return
			end

			local playerData =
				PlayerService:GetPlayerData(player)

			if playerData then
				self:EnsureInventory(player)
				self:SyncInventory(player)

				print(
					"[InventoryService] Inventaire prêt pour",
					player.Name
				)

				return
			end

			task.wait(0.1)
		end

		warn(
			"[InventoryService] Impossible d'initialiser l'inventaire de",
			player.Name
		)
	end)
end

function InventoryService:Init()
	local networkFolder = getOrCreateNetworkFolder()

	getInventoryRemote = getOrCreateRemoteFunction(
		networkFolder,
		"GetInventory"
	)

	inventoryUpdatedRemote = getOrCreateRemoteEvent(
		networkFolder,
		"InventoryUpdated"
	)

	moveItemRemote = getOrCreateRemoteEvent(
		networkFolder,
		"MoveInventoryItem"
	)

	splitStackRemote = getOrCreateRemoteEvent(
		networkFolder,
		"SplitInventoryStack"
	)

	selectSlotRemote = getOrCreateRemoteEvent(
		networkFolder,
		"SelectInventorySlot"
	)

	print("[InventoryService] Initialisé")
end

function InventoryService:Start()
	getInventoryRemote.OnServerInvoke = function(player)
		return self:GetClientInventory(player)
	end

	moveItemRemote.OnServerEvent:Connect(
		function(player, fromSlotIndex, toSlotIndex)
			if type(fromSlotIndex) ~= "number"
				or type(toSlotIndex) ~= "number"
			then
				return
			end

			self:MoveItem(
				player,
				math.floor(fromSlotIndex),
				math.floor(toSlotIndex)
			)
		end
	)

	splitStackRemote.OnServerEvent:Connect(
		function(
			player,
			fromSlotIndex,
			toSlotIndex,
			amount
		)
			if not canProcessRequest(player) then
				return
			end

			if type(fromSlotIndex) ~= "number"
				or type(toSlotIndex) ~= "number"
				or type(amount) ~= "number"
			then
				return
			end

			self:SplitStack(
				player,
				math.floor(fromSlotIndex),
				math.floor(toSlotIndex),
				math.floor(amount)
			)
		end
	)

	selectSlotRemote.OnServerEvent:Connect(
		function(player, slotIndex)
			if not canProcessRequest(player) then
				return
			end

			if type(slotIndex) ~= "number" then
				return
			end

			local success = self:SetSelectedSlot(
				player,
				math.floor(slotIndex)
			)

			if success then
				self:SyncInventory(player)
			end
		end
	)

	Players.PlayerAdded:Connect(function(player)
		self:InitializePlayer(player)
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		self:InitializePlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastRequestTimes[player] = nil
	end)

	print("[InventoryService] Démarré")
end

return InventoryService
