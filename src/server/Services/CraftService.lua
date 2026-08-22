local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local InventoryService = require(script.Parent.InventoryService)
local PlayerService = require(script.Parent.PlayerService)
local SaveService = require(script.Parent.SaveService)
local ConfigFolder = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local RecipesConfig = require(
	ConfigFolder:WaitForChild("RecipesConfig")
)
local ItemsConfig = require(
	ConfigFolder:WaitForChild("ItemsConfig")
)

local CraftService = {}

local MAX_QUEUE_SIZE = 5
local MAX_PENDING_REFUND_AMOUNT = 1000000
local SECTION_NAME = "Crafting"
local SCHEMA_VERSION = 1
local requestRemote
local cancelRemote
local updatedRemote
local getStateRemote
local queues = {}
local processingJobs = {}
local pendingRefunds = {}
local pendingRefundWorkers = {}
local nextJobId = 0

local function getOrCreate(parent, className, name)
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	return instance
end

local function getQueue(player)
	queues[player] = queues[player] or {}
	return queues[player]
end

local function getCraftData(player)
	local playerData = PlayerService:GetPlayerData(player)
	if not playerData then
		return nil
	end
	playerData.Crafting = playerData.Crafting or { UnlockedRecipes = {} }
	playerData.Crafting.UnlockedRecipes = playerData.Crafting.UnlockedRecipes or {}
	return playerData.Crafting
end

local function isUnlocked(player, recipe)
	if not recipe.Locked then
		return true
	end
	local craftData = getCraftData(player)
	return craftData and craftData.UnlockedRecipes[recipe.Id] == true
end

local function serializeState(player)
	local queueState = {}
	for index, job in ipairs(getQueue(player)) do
		queueState[index] = {
			JobId = job.JobId,
			RecipeId = job.RecipeId,
			Quantity = job.Quantity,
			Duration = job.Duration,
			StartedAt = job.StartedAt,
		}
	end
	local unlocked = {}
	for _, recipe in ipairs(RecipesConfig.GetAll()) do
		unlocked[recipe.Id] = isUnlocked(player, recipe)
	end
	return { Queue = queueState, UnlockedRecipes = unlocked }
end

local function sync(player, eventName, message)
	updatedRemote:FireClient(player, serializeState(player), eventName, message)
end

local function isPositiveInteger(value)
	return type(value) == "number"
		and value == value
		and value > 0
		and value == math.floor(value)
end

local function addRefundItems(target, refundItems)
	if type(refundItems) ~= "table" then
		return false
	end

	local additions = {}
	for itemId, amount in pairs(refundItems) do
		if type(itemId) ~= "string"
			or itemId == "Backpack"
			or not ItemsConfig.IsValidItem(itemId)
			or not isPositiveInteger(amount)
		then
			return false
		end

		local total = (tonumber(target[itemId]) or 0) + amount
		if not isPositiveInteger(total) or total > MAX_PENDING_REFUND_AMOUNT then
			return false
		end
		additions[itemId] = total
	end

	for itemId, total in pairs(additions) do
		target[itemId] = total
	end
	return true
end

local function deserializePendingRefunds(savedData)
	if savedData == nil then
		return {}
	end
	if type(savedData) ~= "table" then
		error("Section Crafting sauvegardée invalide.")
	end

	local schemaVersion = tonumber(savedData.SchemaVersion)
	if not schemaVersion
		or schemaVersion ~= math.floor(schemaVersion)
		or schemaVersion ~= SCHEMA_VERSION
	then
		error(
			string.format(
				"Version Crafting non prise en charge : %s",
				tostring(savedData.SchemaVersion)
			)
		)
	end
	if type(savedData.PendingRefunds) ~= "table" then
		error("Remboursements Crafting sauvegardés invalides.")
	end

	local validatedRefunds = {}
	if not addRefundItems(validatedRefunds, savedData.PendingRefunds) then
		error("Objet de remboursement Crafting invalide.")
	end
	return validatedRefunds
end

local function serializePendingRefunds(player)
	local refundSnapshot = {}
	if not addRefundItems(refundSnapshot, pendingRefunds[player] or {}) then
		error("Remboursements Crafting en mémoire invalides.")
	end

	for _, job in ipairs(queues[player] or {}) do
		if not addRefundItems(refundSnapshot, job.RefundItems) then
			error("Journal de remboursement d'un craft invalide.")
		end
	end

	return {
		SchemaVersion = SCHEMA_VERSION,
		PendingRefunds = refundSnapshot,
	}
end

local function startPendingRefundWorker(player)
	if pendingRefundWorkers[player] then
		return
	end
	pendingRefundWorkers[player] = true

	task.spawn(function()
		while player.Parent do
			if not SaveService:IsPlayerLoaded(player) then
				if SaveService:GetPlayerLoadState(player) == "Failed" then
					break
				end
				task.wait(0.1)
				continue
			end

			local refunds = pendingRefunds[player]
			if type(refunds) ~= "table" or next(refunds) == nil then
				break
			end

			local madeProgress = false
			for itemId, amount in pairs(refunds) do
				if InventoryService:StoreRecoveryItem(player, itemId, amount) then
					refunds[itemId] = nil
					madeProgress = true
				end
			end

			if madeProgress then
				SaveService:MarkDirty(player, SECTION_NAME)
			else
				task.wait(2)
			end
		end

		pendingRefundWorkers[player] = nil
	end)
end

local function preserveRefundItems(player, refundItems)
	local refunds = pendingRefunds[player]
	if type(refunds) ~= "table" then
		refunds = {}
		pendingRefunds[player] = refunds
	end
	if not addRefundItems(refunds, refundItems) then
		warn("[CraftService] Journal de remboursement invalide pour", player.Name)
		return false
	end

	SaveService:MarkDirty(player, SECTION_NAME)
	startPendingRefundWorker(player)
	return true
end

local function hasIngredients(player, recipe, quantity)
	for itemId, amount in pairs(recipe.Ingredients) do
		if not InventoryService:HasItem(player, itemId, amount * quantity) then
			return false, itemId
		end
	end
	return true
end

local function removeIngredients(player, recipe, quantity)
	local removedIngredients = {}

	for itemId, amount in pairs(recipe.Ingredients) do
		local totalAmount = amount * quantity
		local amountBefore = InventoryService:GetItemAmount(player, itemId)
		local removeSucceeded = InventoryService:RemoveItem(
			player,
			itemId,
			totalAmount
		)
		local amountAfter = InventoryService:GetItemAmount(player, itemId)
		local removedAmount = math.max(0, amountBefore - amountAfter)

		if removedAmount > 0 then
			removedIngredients[itemId] = removedAmount
		end

		if not removeSucceeded or removedAmount ~= totalAmount then
			for removedItemId, rollbackAmount in pairs(removedIngredients) do
				InventoryService:RestoreItem(
					player,
					removedItemId,
					rollbackAmount
				)
			end

			return false, itemId
		end
	end

	return true, removedIngredients
end

local function refundRemovedItems(player, refundItems)
	return preserveRefundItems(player, refundItems)
end

local function findJobIndex(queue, jobId)
	for index, job in ipairs(queue) do
		if job.JobId == jobId then
			return index
		end
	end
	return nil
end

function CraftService:StartNextJob(player)
	local queue = getQueue(player)
	local job = queue[1]
	if not job or processingJobs[player] then
		return
	end

	processingJobs[player] = job.JobId
	job.StartedAt = Workspace:GetServerTimeNow()
	sync(player, "Started", nil)

	task.delay(job.Duration, function()
		-- Pendant PlayerRemoving, SaveService sérialise encore la file comme
		-- remboursement. Ne pas la consommer après le verrouillage du profil.
		if not SaveService:IsPlayerLoaded(player) then
			return
		end
		if processingJobs[player] ~= job.JobId then
			return
		end
		processingJobs[player] = nil
		if queue[1] ~= job then
			self:StartNextJob(player)
			return
		end

		table.remove(queue, 1)
		SaveService:MarkDirty(player, SECTION_NAME)
		local recipe = RecipesConfig.Get(job.RecipeId)
		local resultAmount = recipe.Result.Quantity * job.Quantity
		local hasSpace = InventoryService:CanAddItem(player, recipe.Result.ItemId, resultAmount)
		if not hasSpace then
			local storedForRecovery = recipe.StoreResultWhenFull == true
				and InventoryService:StoreRecoveryItem(
					player,
					recipe.Result.ItemId,
					resultAmount
				)
			if storedForRecovery then
				sync(
					player,
					"Completed",
					recipe.DisplayName
						.. " fabriqué. Le résultat rejoindra un slot dès qu'une place sera libre."
				)
			else
				local fullyRefunded = refundRemovedItems(player, job.RefundItems)
				sync(
					player,
					"Error",
					fullyRefunded
						and "Inventaire plein : fabrication remboursée."
						or "Inventaire plein : remboursement incomplet."
				)
			end
		else
			local resultAmountBefore = InventoryService:GetItemAmount(
				player,
				recipe.Result.ItemId
			)
			local added = InventoryService:AddItem(
				player,
				recipe.Result.ItemId,
				resultAmount
			)
			local resultAmountAfter = InventoryService:GetItemAmount(
				player,
				recipe.Result.ItemId
			)
			local addedAmount = resultAmountAfter - resultAmountBefore
			if added and addedAmount == resultAmount then
				sync(player, "Completed", recipe.DisplayName .. " fabriqué.")
				print(
					"[CraftService] Fabrication terminée :",
					player.Name,
					recipe.Result.ItemId,
					resultAmount
				)
			else
				if addedAmount > 0 then
					InventoryService:RemoveItem(
						player,
						recipe.Result.ItemId,
						addedAmount
					)
				end

				warn(
					"[CraftService] Résultat incohérent :",
					player.Name,
					recipe.Result.ItemId,
					"attendu =",
					resultAmount,
					"ajouté =",
					addedAmount
				)
				local fullyRefunded = refundRemovedItems(
					player,
					job.RefundItems
				)
				sync(
					player,
					"Error",
					fullyRefunded
						and "Ajout impossible : fabrication remboursée."
						or "Ajout impossible : remboursement incomplet."
				)
			end
		end
		self:StartNextJob(player)
	end)
end

function CraftService:RequestCraft(player, recipeId, quantity)
	quantity = tonumber(quantity) or 1
	if type(recipeId) ~= "string" or quantity ~= math.floor(quantity) or quantity < 1 then
		return false, "Demande invalide."
	end
	local recipe = RecipesConfig.Get(recipeId)
	if not recipe then
		return false, "Recette inconnue."
	end
	local maxQuantity = tonumber(recipe.MaxQuantity) or 20
	if quantity > maxQuantity then
		return false, "Quantité maximale dépassée."
	end
	if not isUnlocked(player, recipe) then
		return false, "Cette recette est verrouillée."
	end
	local queue = getQueue(player)
	if recipe.Result.ItemId == "Backpack" then
		if InventoryService:HasItem(player, "Backpack", 1) then
			return false, "Tu possèdes déjà un sac à dos."
		end
		for _, queuedJob in ipairs(queue) do
			local queuedRecipe = RecipesConfig.Get(queuedJob.RecipeId)
			if queuedRecipe and queuedRecipe.Result.ItemId == "Backpack" then
				return false, "Un sac à dos est déjà en fabrication."
			end
		end
	end
	if #queue >= MAX_QUEUE_SIZE then
		return false, "La file de fabrication est pleine."
	end
	local enough, missingItem = hasIngredients(player, recipe, quantity)
	if not enough then
		return false, "Ressource manquante : " .. tostring(missingItem)
	end

	local ingredientsRemoved, removedItemsOrFailedItem = removeIngredients(
		player,
		recipe,
		quantity
	)
	if not ingredientsRemoved then
		return false,
			"Impossible de retirer la ressource : "
			.. tostring(removedItemsOrFailedItem)
	end
	nextJobId += 1
	local job = {
		JobId = nextJobId,
		RecipeId = recipe.Id,
		Quantity = quantity,
		Duration = math.max(0, (tonumber(recipe.Duration) or 0) * quantity),
		StartedAt = nil,
		RefundItems = removedItemsOrFailedItem,
	}
	table.insert(queue, job)
	SaveService:MarkDirty(player, SECTION_NAME)
	self:StartNextJob(player)
	sync(player, "Queued", recipe.DisplayName .. " ajouté à la file.")
	print(
		"[CraftService] Fabrication acceptée :",
		player.Name,
		recipe.Id,
		quantity
	)
	return true
end

function CraftService:CancelCraft(player, jobId)
	if type(jobId) ~= "number" then
		return false
	end
	local queue = getQueue(player)
	local index = findJobIndex(queue, jobId)
	if not index then
		return false
	end
	local job = table.remove(queue, index)
	local recipe = RecipesConfig.Get(job.RecipeId)
	if processingJobs[player] == job.JobId then
		processingJobs[player] = nil
	end
	SaveService:MarkDirty(player, SECTION_NAME)
	local fullyRefunded = refundRemovedItems(player, job.RefundItems)
	sync(
		player,
		fullyRefunded and "Cancelled" or "Error",
		fullyRefunded
			and recipe.DisplayName .. " annulé et remboursé."
			or recipe.DisplayName .. " annulé : remboursement incomplet."
	)
	self:StartNextJob(player)
	return true
end

function CraftService:UnlockRecipe(player, recipeId)
	local recipe = RecipesConfig.Get(recipeId)
	local craftData = getCraftData(player)
	if not recipe or not craftData then
		return false
	end
	craftData.UnlockedRecipes[recipeId] = true
	sync(player, "Unlocked", recipe.DisplayName .. " débloqué.")
	return true
end

function CraftService:Init()
	local network = ReplicatedStorage:FindFirstChild("Network") or Instance.new("Folder")
	network.Name = "Network"
	network.Parent = ReplicatedStorage
	requestRemote = getOrCreate(network, "RemoteEvent", "CraftRequest")
	cancelRemote = getOrCreate(network, "RemoteEvent", "CancelCraftRequest")
	updatedRemote = getOrCreate(network, "RemoteEvent", "CraftUpdated")
	getStateRemote = getOrCreate(network, "RemoteFunction", "GetCraftState")
	SaveService:RegisterSection(SECTION_NAME, {
		Load = function(player, savedCrafting)
			queues[player] = {}
			processingJobs[player] = nil
			pendingRefunds[player] = deserializePendingRefunds(savedCrafting)
			if next(pendingRefunds[player]) ~= nil then
				startPendingRefundWorker(player)
			end
		end,
		Save = function(player)
			return serializePendingRefunds(player)
		end,
		Unload = function(player)
			processingJobs[player] = nil
			queues[player] = nil
			pendingRefunds[player] = nil
			pendingRefundWorkers[player] = nil
		end,
	})
	print("[CraftService] Initialisé")
end

function CraftService:Start()
	requestRemote.OnServerEvent:Connect(function(player, recipeId, quantity)
		print(
			"[CraftService] Demande reçue :",
			player.Name,
			tostring(recipeId),
			tostring(quantity)
		)
		local success, message = self:RequestCraft(player, recipeId, quantity)
		if not success then
			warn(
				"[CraftService] Demande refusée :",
				player.Name,
				tostring(recipeId),
				tostring(message)
			)
			sync(player, "Error", message)
		end
	end)
	cancelRemote.OnServerEvent:Connect(function(player, jobId)
		self:CancelCraft(player, jobId)
	end)
	getStateRemote.OnServerInvoke = function(player)
		return serializeState(player)
	end
	print("[CraftService] Démarré")
end

return CraftService
