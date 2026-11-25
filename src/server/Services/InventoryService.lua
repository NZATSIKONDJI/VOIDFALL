local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerService = require(
	script.Parent:WaitForChild("PlayerService")
)
local SaveService = require(
	script.Parent:WaitForChild("SaveService")
)

local ConfigFolder = ReplicatedStorage
	:WaitForChild("Shared")
	:WaitForChild("Config")

local ItemsConfig = require(
	ConfigFolder:WaitForChild("ItemsConfig")
)

local InventoryService = {}

local BASE_SLOT_COUNT = 10
local BACKPACK_SLOT_COUNT = 15
local TOTAL_SLOT_COUNT = BASE_SLOT_COUNT + BACKPACK_SLOT_COUNT
local DEFAULT_HOTBAR_SLOTS = 6
local INVENTORY_SCHEMA_VERSION = 7
local REQUEST_COOLDOWN = 0.08

-- Kit utilisé pendant les premiers tests persistants du Sprint 5. La migration
-- ne s'applique que si les 25 slots correspondent exactement, afin de ne jamais
-- remplacer les ressources réellement gagnées par un joueur.
local LEGACY_STARTER_SLOTS = {
	[1] = { ItemId = "Axe", Quantity = 1 },
	[2] = { ItemId = "Pickaxe", Quantity = 1 },
	[3] = { ItemId = "Knife", Quantity = 1 },
	[4] = { ItemId = "Hammer", Quantity = 1 },
	[5] = { ItemId = "Rope", Quantity = 2 },
	[6] = { ItemId = "Bandage", Quantity = 5 },
	[7] = { ItemId = "WaterBottle", Quantity = 5 },
	[8] = { ItemId = "Wood", Quantity = 12 },
	[9] = { ItemId = "Fiber", Quantity = 8 },
	[10] = { ItemId = "Iron", Quantity = 20 },
}

-- Kit exact produit par la première migration vers le schéma 4. Il est reconnu
-- séparément pour appliquer uniquement le passage Pierre x2 -> Pierre x20.
local INTERMEDIATE_STARTER_SLOTS = {
	[1] = { ItemId = "Axe", Quantity = 1 },
	[2] = { ItemId = "Pickaxe", Quantity = 1 },
	[3] = { ItemId = "Knife", Quantity = 1 },
	[4] = { ItemId = "Hammer", Quantity = 1 },
	[5] = { ItemId = "Stone", Quantity = 2 },
	[6] = { ItemId = "Bandage", Quantity = 5 },
	[7] = { ItemId = "WaterBottle", Quantity = 5 },
	[8] = { ItemId = "Wood", Quantity = 20 },
	[9] = { ItemId = "Fiber", Quantity = 20 },
	[10] = { ItemId = "Iron", Quantity = 20 },
}

-- Starter kit currently used before iron was added to the live default data.
-- Only this exact untouched inventory receives the one-time iron migration.
local CURRENT_STARTER_WITHOUT_IRON = {
	[1] = { ItemId = "Axe", Quantity = 1 },
	[2] = { ItemId = "Pickaxe", Quantity = 1 },
	[3] = { ItemId = "Knife", Quantity = 1 },
	[4] = { ItemId = "Hammer", Quantity = 1 },
	[5] = { ItemId = "Stone", Quantity = 50 },
	[6] = { ItemId = "Bandage", Quantity = 50 },
	[7] = { ItemId = "Rope", Quantity = 50 },
	[8] = { ItemId = "Wood", Quantity = 50 },
	[9] = { ItemId = "Fiber", Quantity = 50 },
}

local getInventoryRemote
local inventoryUpdatedRemote
local moveItemRemote
local splitStackRemote
local selectSlotRemote
local setBackpackEquippedRemote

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
		SchemaVersion = INVENTORY_SCHEMA_VERSION,
		MaxSlots = BASE_SLOT_COUNT,
		BaseSlots = BASE_SLOT_COUNT,
		BackpackSlots = BACKPACK_SLOT_COUNT,
		HasBackpack = false,
		BackpackEquipped = false,
		HotbarSlots = DEFAULT_HOTBAR_SLOTS,
		SelectedSlot = 1,

		Slots = {},
		RecoveryItems = {},
	}
end

local function matchesStarterInventory(inventory, expectedSlots)
	if inventory.BackpackEquipped == true or inventory.HasBackpack == true then
		return false
	end
	if next(inventory.RecoveryItems or {}) ~= nil then
		return false
	end

	for slotIndex = 1, TOTAL_SLOT_COUNT do
		local actual = inventory.Slots[slotIndex]
		local expected = expectedSlots[slotIndex]
		if expected then
			if type(actual) ~= "table"
				or actual.ItemId ~= expected.ItemId
				or actual.Quantity ~= expected.Quantity
			then
				return false
			end
		elseif actual ~= nil then
			return false
		end
	end

	return true
end

local function migrateLegacyStarterInventory(inventory)
	local matchesLegacy = matchesStarterInventory(
		inventory,
		LEGACY_STARTER_SLOTS
	)
	local matchesIntermediate = matchesStarterInventory(
		inventory,
		INTERMEDIATE_STARTER_SLOTS
	)
	local matchesCurrentWithoutIron = matchesStarterInventory(
		inventory,
		CURRENT_STARTER_WITHOUT_IRON
	)
	if not matchesLegacy and not matchesIntermediate and not matchesCurrentWithoutIron then
		return false
	end

	if matchesCurrentWithoutIron then
		inventory.Slots[10] = { ItemId = "Iron", Quantity = 20 }
	else
		inventory.Slots[5] = { ItemId = "Stone", Quantity = 20 }
		inventory.Slots[8] = { ItemId = "Wood", Quantity = 20 }
		inventory.Slots[9] = { ItemId = "Fiber", Quantity = 20 }
	end
	return true
end

local function migrateIronAlias(inventory)
	for _, slotData in pairs(inventory.Slots or {}) do
		if type(slotData) == "table" and slotData.ItemId == "Iron" then
			-- Keep the full amount while switching to the identifier used by
			-- the IronOre recipe and resource definition.
			slotData.ItemId = "IronOre"
		end
	end
	local ironAmount = inventory.RecoveryItems and inventory.RecoveryItems.Iron
	if type(ironAmount) == "number" and ironAmount > 0 then
		inventory.RecoveryItems.IronOre =
			(inventory.RecoveryItems.IronOre or 0) + ironAmount
		inventory.RecoveryItems.Iron = nil
	end
end

local function sanitizeSavedInteger(value, defaultValue, minimum, maximum)
	value = tonumber(value)
	if type(value) ~= "number"
		or value ~= value
		or math.abs(value) > 1000000
	then
		return defaultValue
	end
	return math.clamp(math.floor(value), minimum, maximum)
end

local function canMutateInventory(player)
	return SaveService:IsPlayerLoaded(player)
end

local function waitForPlayerData(player)
	for _ = 1, 100 do
		local playerData = PlayerService:GetPlayerData(player)
		if playerData then
			return playerData
		end
		if not player.Parent then
			break
		end
		task.wait(0.05)
	end
	error("Données joueur indisponibles pour " .. player.Name)
end

local function deserializeInventory(savedInventory)
	if type(savedInventory) ~= "table" then
		return nil
	end

	local rawSchemaVersion = tonumber(savedInventory.SchemaVersion)
	if savedInventory.SchemaVersion ~= nil
		and (not rawSchemaVersion
			or rawSchemaVersion ~= rawSchemaVersion
			or rawSchemaVersion ~= math.floor(rawSchemaVersion))
	then
		error("Version d'inventaire sauvegardée invalide.")
	end
	if rawSchemaVersion and rawSchemaVersion > INVENTORY_SCHEMA_VERSION then
		error(
			string.format(
				"Version d'inventaire non prise en charge : %s (serveur : %d)",
				tostring(rawSchemaVersion),
				INVENTORY_SCHEMA_VERSION
			)
		)
	end
	local savedSchemaVersion = sanitizeSavedInteger(
		savedInventory.SchemaVersion,
		1,
		1,
		INVENTORY_SCHEMA_VERSION
	)
	local inventory = createDefaultInventory()
	inventory.BackpackEquipped = savedInventory.BackpackEquipped == true
	inventory.HotbarSlots = sanitizeSavedInteger(
		savedInventory.HotbarSlots,
		DEFAULT_HOTBAR_SLOTS,
		1,
		DEFAULT_HOTBAR_SLOTS
	)
	inventory.SelectedSlot = sanitizeSavedInteger(
		savedInventory.SelectedSlot,
		1,
		1,
		inventory.HotbarSlots
	)

	if savedInventory.Slots == nil then
		error("Inventaire sauvegardé invalide : tableau Slots absent.")
	elseif type(savedInventory.Slots) ~= "table" then
		error("Inventaire sauvegardé invalide : tableau Slots illisible.")
	end
	if savedInventory.RecoveryItems ~= nil
		and type(savedInventory.RecoveryItems) ~= "table"
	then
		error("Inventaire sauvegardé invalide : récupération illisible.")
	end

	local savedSlots = savedInventory.Slots
	local hadRejectedData = false
	local occupiedSlotKeys = {}
	for rawSlotIndex, slotData in pairs(savedSlots) do
		local keyType = type(rawSlotIndex)
		local numericSlotIndex = (keyType == "number" or keyType == "string")
			and tonumber(rawSlotIndex)
			or nil
		local validSlotKey = numericSlotIndex ~= nil
			and numericSlotIndex == math.floor(numericSlotIndex)
			and numericSlotIndex >= 1
			and numericSlotIndex <= TOTAL_SLOT_COUNT
		if keyType == "string" and validSlotKey
			and rawSlotIndex ~= tostring(numericSlotIndex)
		then
			validSlotKey = false
		end

		local containsItemData = slotData ~= nil and slotData ~= false
		if not validSlotKey and containsItemData then
			hadRejectedData = true
		elseif validSlotKey and containsItemData then
			if occupiedSlotKeys[numericSlotIndex] then
				hadRejectedData = true
			else
				occupiedSlotKeys[numericSlotIndex] = true
			end
		end
	end
	for slotIndex = 1, TOTAL_SLOT_COUNT do
		local slotData = savedSlots[slotIndex] or savedSlots[tostring(slotIndex)]
		if type(slotData) == "table" and ItemsConfig.IsValidItem(slotData.ItemId) then
			local quantity = sanitizeSavedInteger(slotData.Quantity, 0, 0, 1000000)
			if quantity > 0 then
				local maxStack = getMaxStack(slotData.ItemId)
				inventory.Slots[slotIndex] = {
					ItemId = slotData.ItemId,
					Quantity = math.min(quantity, maxStack),
				}
				local overflow = quantity - maxStack
				if overflow > 0 then
					inventory.RecoveryItems[slotData.ItemId] =
						(inventory.RecoveryItems[slotData.ItemId] or 0) + overflow
				end
			else
				hadRejectedData = true
			end
		elseif slotData ~= nil and slotData ~= false then
			hadRejectedData = true
		end
	end

	local savedRecoveryItems = type(savedInventory.RecoveryItems) == "table"
		and savedInventory.RecoveryItems
		or {}
	for itemId, amount in pairs(savedRecoveryItems) do
		if ItemsConfig.IsValidItem(itemId) then
			local validAmount = sanitizeSavedInteger(amount, 0, 0, 1000000)
			if validAmount > 0 then
				inventory.RecoveryItems[itemId] =
					(inventory.RecoveryItems[itemId] or 0) + validAmount
			else
				hadRejectedData = true
			end
		else
			hadRejectedData = true
		end
	end
	if hadRejectedData then
		error("Inventaire sauvegardé invalide : migration arrêtée pour protéger les objets.")
	end

	if savedSchemaVersion < INVENTORY_SCHEMA_VERSION then
		migrateLegacyStarterInventory(inventory)
		migrateIronAlias(inventory)
	end
	inventory.SchemaVersion = INVENTORY_SCHEMA_VERSION

	return inventory
end

local function serializeInventory(inventory)
	local serialized = {
		SchemaVersion = INVENTORY_SCHEMA_VERSION,
		BackpackEquipped = inventory.BackpackEquipped == true,
		HotbarSlots = inventory.HotbarSlots,
		SelectedSlot = inventory.SelectedSlot,
		Slots = {},
		RecoveryItems = {},
	}

	for slotIndex = 1, TOTAL_SLOT_COUNT do
		local slotData = inventory.Slots[slotIndex]
		serialized.Slots[slotIndex] = slotData and {
			ItemId = slotData.ItemId,
			Quantity = slotData.Quantity,
		} or false
	end
	for itemId, amount in pairs(inventory.RecoveryItems or {}) do
		serialized.RecoveryItems[itemId] = amount
	end
	return serialized
end

local function findBackpackSlot(inventory)
	for slotIndex = 1, TOTAL_SLOT_COUNT do
		local slotData = inventory.Slots[slotIndex]
		if type(slotData) == "table"
			and slotData.ItemId == "Backpack"
		then
			return slotIndex
		end
	end

	return nil
end

local function refreshInventoryCapacity(inventory)
	inventory.BaseSlots = BASE_SLOT_COUNT
	inventory.BackpackSlots = BACKPACK_SLOT_COUNT
	inventory.BackpackEquipped = inventory.BackpackEquipped == true
	inventory.HasBackpack = inventory.BackpackEquipped
		or findBackpackSlot(inventory) ~= nil
	inventory.MaxSlots = inventory.BackpackEquipped
		and TOTAL_SLOT_COUNT
		or BASE_SLOT_COUNT
end

local function getStorageSlotLimit(inventory)
	return inventory.BackpackEquipped and TOTAL_SLOT_COUNT or BASE_SLOT_COUNT
end

local function normalizeBackpackState(inventory)
	local storedBackpackSlot = nil
	local removedDuplicates = 0

	for slotIndex = 1, TOTAL_SLOT_COUNT do
		local slotData = inventory.Slots[slotIndex]
		if type(slotData) == "table"
			and slotData.ItemId == "Backpack"
		then
			if inventory.BackpackEquipped or storedBackpackSlot then
				inventory.Slots[slotIndex] = nil
				removedDuplicates += 1
			else
				storedBackpackSlot = slotIndex
				slotData.Quantity = 1
			end
		end
	end

	if storedBackpackSlot and storedBackpackSlot > BASE_SLOT_COUNT then
		local emptyBaseSlot = nil
		for slotIndex = 1, BASE_SLOT_COUNT do
			if inventory.Slots[slotIndex] == nil then
				emptyBaseSlot = slotIndex
				break
			end
		end

		if emptyBaseSlot then
			inventory.Slots[emptyBaseSlot] = inventory.Slots[storedBackpackSlot]
			inventory.Slots[storedBackpackSlot] = nil
		else
			-- Une ancienne sauvegarde ne doit jamais perdre son sac.
			inventory.Slots[storedBackpackSlot] = nil
			inventory.BackpackEquipped = true
		end
	end

	refreshInventoryCapacity(inventory)
	return removedDuplicates
end

local function findEmptyBaseSlot(inventory)
	for slotIndex = 1, BASE_SLOT_COUNT do
		if inventory.Slots[slotIndex] == nil then
			return slotIndex
		end
	end

	return nil
end

local function isBackpackStorageEmpty(inventory)
	for slotIndex = BASE_SLOT_COUNT + 1, TOTAL_SLOT_COUNT do
		if type(inventory.Slots[slotIndex]) == "table" then
			return false
		end
	end

	return true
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

local function canProcessRequest(player, actionName)
	local now = os.clock()
	local playerTimes = lastRequestTimes[player]
	if not playerTimes then
		playerTimes = {}
		lastRequestTimes[player] = playerTimes
	end

	local requestKey = actionName or "Default"
	local previousTime = playerTimes[requestKey] or 0

	if now - previousTime < REQUEST_COOLDOWN then
		return false
	end

	playerTimes[requestKey] = now

	return true
end

local function addToInventoryData(inventory, itemId, amount, requestedSlotLimit)
	local itemData = ItemsConfig.GetItem(itemId)

	if not itemData then
		return amount
	end

	local maxStack = itemData.MaxStack or 1
	local remaining = amount
	local slotLimit = math.clamp(
		tonumber(requestedSlotLimit) or getStorageSlotLimit(inventory),
		1,
		TOTAL_SLOT_COUNT
	)

	for slotIndex = 1, slotLimit do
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

	for slotIndex = 1, slotLimit do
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

local function restoreRecoveryItems(inventory)
	if type(inventory.RecoveryItems) ~= "table" then
		inventory.RecoveryItems = {}
		return
	end

	for itemId, amount in pairs(inventory.RecoveryItems) do
		local validAmount = tonumber(amount)
		if itemId == "Backpack"
			or not ItemsConfig.IsValidItem(itemId)
			or not validAmount
			or validAmount <= 0
		then
			inventory.RecoveryItems[itemId] = nil
		else
			local remaining = addToInventoryData(
				inventory,
				itemId,
				math.floor(validAmount)
			)
			inventory.RecoveryItems[itemId] = remaining > 0
				and remaining
				or nil
		end
	end
end

local function migrateOldInventory(oldInventory)
	local newInventory = createDefaultInventory()
	local migratedBackpackEquipped = false
	newInventory.BackpackEquipped = true
	refreshInventoryCapacity(newInventory)

	for itemId, quantity in pairs(oldInventory) do
		if type(itemId) == "string"
			and ItemsConfig.IsValidItem(itemId)
			and type(quantity) == "number"
			and quantity > 0
		then
			if itemId == "Backpack" then
				migratedBackpackEquipped = true
			else
				local remaining = addToInventoryData(
					newInventory,
					itemId,
					math.floor(quantity)
				)
				if remaining > 0 then
					newInventory.RecoveryItems[itemId] = remaining
				end
			end
		end
	end

	newInventory.BackpackEquipped = migratedBackpackEquipped
	if newInventory.Slots[BASE_SLOT_COUNT + 1] ~= nil then
		newInventory.BackpackEquipped = true
	end
	newInventory.SchemaVersion = INVENTORY_SCHEMA_VERSION
	normalizeBackpackState(newInventory)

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

	for slotIndex, slotData in pairs(inventory.Slots) do
		if type(slotIndex) == "number" and slotData == false then
			inventory.Slots[slotIndex] = nil
		end
	end

	local schemaVersion = tonumber(inventory.SchemaVersion) or 1
	if schemaVersion < 3 then
		inventory.BackpackEquipped = inventory.HasBackpack == true

		for slotIndex = BASE_SLOT_COUNT + 1, TOTAL_SLOT_COUNT do
			if type(inventory.Slots[slotIndex]) == "table" then
				inventory.BackpackEquipped = true
				break
			end
		end
	end
	if schemaVersion < INVENTORY_SCHEMA_VERSION then
		migrateLegacyStarterInventory(inventory)
		migrateIronAlias(inventory)
		inventory.SchemaVersion = INVENTORY_SCHEMA_VERSION
	end

	local removedDuplicateBackpacks = normalizeBackpackState(inventory)
	if removedDuplicateBackpacks > 0 then
		warn(
			"[InventoryService] Sacs dupliqués retirés pour",
			player.Name,
			removedDuplicateBackpacks
		)
	end
	restoreRecoveryItems(inventory)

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
	local totalAmount = itemId == "Backpack"
		and inventory.BackpackEquipped
		and 1
		or 0

	for slotIndex = 1, inventory.MaxSlots do
		local slotData = inventory.Slots[slotIndex]

		if slotData and slotData.ItemId == itemId then
			totalAmount += slotData.Quantity
		end
	end

	return totalAmount
end

function InventoryService:HasItem(player, itemId, amount)
	if not canMutateInventory(player) then
		return false
	end
	amount = amount or 1

	if not isPositiveInteger(amount) then
		return false
	end

	return self:GetItemAmount(player, itemId) >= amount
end

function InventoryService:CanAddItem(player, itemId, amount)
	if not canMutateInventory(player) then
		return false
	end
	amount = amount or 1
	if not ItemsConfig.IsValidItem(itemId) or not isPositiveInteger(amount) then
		return false
	end
	local inventory = self:EnsureInventory(player)
	if not inventory then
		return false
	end
	if itemId == "Backpack"
		and (amount ~= 1 or inventory.HasBackpack)
	then
		return false
	end
	local maxStack = ItemsConfig.GetMaxStack(itemId)
	local capacity = 0
	local slotLimit = getStorageSlotLimit(inventory)
	for slotIndex = 1, slotLimit do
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
	if not canMutateInventory(player) then
		return false
	end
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
	if not self:CanAddItem(player, itemId, amount) then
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

function InventoryService:RestoreItem(player, itemId, amount)
	if not canMutateInventory(player) then
		return false
	end
	amount = amount or 1

	if not ItemsConfig.IsValidItem(itemId)
		or not isPositiveInteger(amount)
	then
		return false
	end

	if itemId == "Backpack" then
		return self:AddItem(player, itemId, amount)
	end

	local inventory = self:EnsureInventory(player)
	if not inventory then
		return false
	end

	-- Un remboursement peut retourner dans les slots conservés du sac même
	-- lorsque celui-ci est temporairement déséquipé.
	local restoreLimit = inventory.HasBackpack
		and TOTAL_SLOT_COUNT
		or BASE_SLOT_COUNT
	local remaining = addToInventoryData(
		inventory,
		itemId,
		amount,
		restoreLimit
	)

	if remaining < amount then
		self:SyncInventory(player)
	end

	return remaining == 0
end

function InventoryService:StoreRecoveryItem(player, itemId, amount)
	if not canMutateInventory(player)
		or itemId == "Backpack"
		or not ItemsConfig.IsValidItem(itemId)
		or not isPositiveInteger(amount)
	then
		return false
	end

	local inventory = self:EnsureInventory(player)
	if not inventory then
		return false
	end
	inventory.RecoveryItems = inventory.RecoveryItems or {}
	local currentAmount = tonumber(inventory.RecoveryItems[itemId]) or 0
	if currentAmount + amount > 1000000 then
		return false
	end

	inventory.RecoveryItems[itemId] = currentAmount + amount
	self:SyncInventory(player)
	return true
end

function InventoryService:RemoveItem(player, itemId, amount)
	if not canMutateInventory(player) then
		return false
	end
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
	if itemId == "Backpack" then
		-- Un sac porté, ou contenant encore des ressources, ne peut pas être
		-- consommé ou supprimé implicitement.
		if inventory.BackpackEquipped
			or not isBackpackStorageEmpty(inventory)
		then
			return false
		end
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

function InventoryService:EquipBackpack(player, slotIndex)
	if not canMutateInventory(player) then
		return false, "Inventaire encore en cours de chargement."
	end
	local inventory = self:EnsureInventory(player)
	if not inventory then
		return false, "Inventaire indisponible."
	end

	if inventory.BackpackEquipped then
		return false, "Le sac à dos est déjà équipé."
	end

	if type(slotIndex) ~= "number"
		or slotIndex ~= math.floor(slotIndex)
		or slotIndex < 1
		or slotIndex > BASE_SLOT_COUNT
	then
		return false, "Emplacement du sac invalide."
	end

	local slotData = inventory.Slots[slotIndex]
	if not slotData or slotData.ItemId ~= "Backpack" then
		return false, "Aucun sac à dos dans cet emplacement."
	end

	-- Le sac quitte l'inventaire et occupe l'emplacement d'équipement DOS.
	inventory.Slots[slotIndex] = nil
	inventory.BackpackEquipped = true
	normalizeBackpackState(inventory)
	self:SyncInventory(player)

	return true, "Sac à dos équipé : 15 emplacements débloqués."
end

function InventoryService:UnequipBackpack(player)
	if not canMutateInventory(player) then
		return false, "Inventaire encore en cours de chargement."
	end
	local inventory = self:EnsureInventory(player)
	if not inventory then
		return false, "Inventaire indisponible."
	end

	if not inventory.BackpackEquipped then
		return false, "Aucun sac à dos n'est équipé."
	end

	local emptySlot = findEmptyBaseSlot(inventory)
	if not emptySlot then
		return false, "Libère un emplacement de base avant de retirer le sac."
	end

	inventory.Slots[emptySlot] = {
		ItemId = "Backpack",
		Quantity = 1,
	}
	inventory.BackpackEquipped = false
	normalizeBackpackState(inventory)
	self:SyncInventory(player)

	return true, "Sac à dos retiré et replacé dans l'inventaire."
end

function InventoryService:SetBackpackEquipped(player, shouldEquip, slotIndex)
	if shouldEquip then
		return self:EquipBackpack(player, slotIndex)
	end

	return self:UnequipBackpack(player)
end

function InventoryService:GetSlot(player, slotIndex)
	if not canMutateInventory(player) then
		return nil
	end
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
	if not canMutateInventory(player) then
		return false
	end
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

	if slotData.ItemId == "Backpack"
		and not isBackpackStorageEmpty(inventory)
	then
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
	if not canMutateInventory(player) then
		return false
	end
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
	if not canMutateInventory(player) then
		return false
	end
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
	if not canMutateInventory(player) then
		return false
	end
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
		BaseSlots = BASE_SLOT_COUNT,
		BackpackSlots = BACKPACK_SLOT_COUNT,
		HasBackpack = inventory.HasBackpack,
		BackpackEquipped = inventory.BackpackEquipped,
		HotbarSlots = inventory.HotbarSlots,
		SelectedSlot = inventory.SelectedSlot,
		Slots = {},
	}

	for slotIndex = 1, TOTAL_SLOT_COUNT do
		local slotData = inventory.Slots[slotIndex]

		if slotIndex <= inventory.MaxSlots and slotData then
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

	player:SetAttribute("Inventory_BaseSlots", BASE_SLOT_COUNT)
	player:SetAttribute("Inventory_BackpackSlots", BACKPACK_SLOT_COUNT)
	player:SetAttribute("Inventory_HasBackpack", inventory.HasBackpack)
	player:SetAttribute(
		"Inventory_BackpackEquipped",
		inventory.BackpackEquipped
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

	SaveService:MarkDirty(player, "Inventory")
end

function InventoryService:InitializePlayer(player)
	task.spawn(function()
		for _ = 1, 100 do
			if not player.Parent then
				return
			end

			local playerData =
				PlayerService:GetPlayerData(player)

			if playerData and SaveService:IsPlayerLoaded(player) then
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

	setBackpackEquippedRemote = getOrCreateRemoteFunction(
		networkFolder,
		"SetBackpackEquipped"
	)

	SaveService:RegisterSection("Inventory", {
		Load = function(player, savedInventory)
			local playerData = waitForPlayerData(player)
			local loadedInventory = deserializeInventory(savedInventory)
			if loadedInventory then
				playerData.Inventory = loadedInventory
			end
			self:EnsureInventory(player)
			self:SyncInventory(player)
		end,
		Save = function(player)
			local inventory = self:EnsureInventory(player)
			if not inventory then
				error("Inventaire indisponible pour " .. player.Name)
			end
			return serializeInventory(inventory)
		end,
		Unload = function(player)
			PlayerService:RemovePlayerData(player)
		end,
	})

	print("[InventoryService] Initialisé")
end

function InventoryService:Start()
	getInventoryRemote.OnServerInvoke = function(player)
		if not SaveService:IsPlayerLoaded(player) then
			return nil
		end
		return self:GetClientInventory(player)
	end

	moveItemRemote.OnServerEvent:Connect(
		function(player, fromSlotIndex, toSlotIndex)
			if not canProcessRequest(player, "MoveItem") then
				return
			end

			if not isPositiveInteger(fromSlotIndex)
				or not isPositiveInteger(toSlotIndex)
			then
				return
			end

			self:MoveItem(player, fromSlotIndex, toSlotIndex)
		end
	)

	splitStackRemote.OnServerEvent:Connect(
		function(
			player,
			fromSlotIndex,
			toSlotIndex,
			amount
		)
			if not canProcessRequest(player, "SplitStack") then
				return
			end

			if not isPositiveInteger(fromSlotIndex)
				or not isPositiveInteger(toSlotIndex)
				or not isPositiveInteger(amount)
			then
				return
			end

			self:SplitStack(
				player,
				fromSlotIndex,
				toSlotIndex,
				amount
			)
		end
	)

	selectSlotRemote.OnServerEvent:Connect(
		function(player, slotIndex)
			if not canProcessRequest(player, "SelectSlot") then
				return
			end

			if not isPositiveInteger(slotIndex) then
				return
			end

			local success = self:SetSelectedSlot(player, slotIndex)

			if success then
				self:SyncInventory(player)
			end
		end
	)

	setBackpackEquippedRemote.OnServerInvoke = function(
		player,
		shouldEquip,
		slotIndex
	)
		if not canProcessRequest(player, "BackpackEquipment") then
			return false, "Action trop rapide."
		end

		if type(shouldEquip) ~= "boolean" then
			return false, "Action d'équipement invalide."
		end

		if shouldEquip and not isPositiveInteger(slotIndex) then
			return false, "Emplacement du sac invalide."
		end

		return self:SetBackpackEquipped(
			player,
			shouldEquip,
			shouldEquip and slotIndex or nil
		)
	end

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
