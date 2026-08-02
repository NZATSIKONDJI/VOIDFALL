local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local InventoryService = require(script.Parent.InventoryService)
local PlayerService = require(script.Parent.PlayerService)
local RecipesConfig = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("RecipesConfig")
)

local CraftService = {}

local MAX_QUEUE_SIZE = 5
local requestRemote
local cancelRemote
local updatedRemote
local getStateRemote
local queues = {}
local processingJobs = {}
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

local function hasIngredients(player, recipe, quantity)
	for itemId, amount in pairs(recipe.Ingredients) do
		if not InventoryService:HasItem(player, itemId, amount * quantity) then
			return false, itemId
		end
	end
	return true
end

local function removeIngredients(player, recipe, quantity)
	for itemId, amount in pairs(recipe.Ingredients) do
		InventoryService:RemoveItem(player, itemId, amount * quantity)
	end
end

local function refundIngredients(player, recipe, quantity)
	for itemId, amount in pairs(recipe.Ingredients) do
		InventoryService:AddItem(player, itemId, amount * quantity)
	end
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
		if processingJobs[player] ~= job.JobId then
			return
		end
		processingJobs[player] = nil
		if queue[1] ~= job then
			self:StartNextJob(player)
			return
		end

		table.remove(queue, 1)
		local recipe = RecipesConfig.Get(job.RecipeId)
		local resultAmount = recipe.Result.Quantity * job.Quantity
		local hasSpace = InventoryService:CanAddItem(player, recipe.Result.ItemId, resultAmount)
		if not hasSpace then
			refundIngredients(player, recipe, job.Quantity)
			sync(player, "Error", "Inventaire plein : fabrication remboursée.")
		else
			InventoryService:AddItem(player, recipe.Result.ItemId, resultAmount)
			sync(player, "Completed", recipe.DisplayName .. " fabriqué.")
		end
		self:StartNextJob(player)
	end)
end

function CraftService:RequestCraft(player, recipeId, quantity)
	quantity = tonumber(quantity) or 1
	if type(recipeId) ~= "string" or quantity ~= math.floor(quantity) or quantity < 1 or quantity > 20 then
		return false, "Demande invalide."
	end
	local recipe = RecipesConfig.Get(recipeId)
	if not recipe then
		return false, "Recette inconnue."
	end
	if not isUnlocked(player, recipe) then
		return false, "Cette recette est verrouillée."
	end
	local queue = getQueue(player)
	if #queue >= MAX_QUEUE_SIZE then
		return false, "La file de fabrication est pleine."
	end
	local enough, missingItem = hasIngredients(player, recipe, quantity)
	if not enough then
		return false, "Ressource manquante : " .. tostring(missingItem)
	end

	removeIngredients(player, recipe, quantity)
	nextJobId += 1
	local job = {
		JobId = nextJobId,
		RecipeId = recipe.Id,
		Quantity = quantity,
		Duration = math.max(0, (tonumber(recipe.Duration) or 0) * quantity),
		StartedAt = nil,
	}
	table.insert(queue, job)
	self:StartNextJob(player)
	sync(player, "Queued", recipe.DisplayName .. " ajouté à la file.")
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
	refundIngredients(player, recipe, job.Quantity)
	sync(player, "Cancelled", recipe.DisplayName .. " annulé et remboursé.")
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
	print("[CraftService] Initialisé")
end

function CraftService:Start()
	requestRemote.OnServerEvent:Connect(function(player, recipeId, quantity)
		local success, message = self:RequestCraft(player, recipeId, quantity)
		if not success then
			sync(player, "Error", message)
		end
	end)
	cancelRemote.OnServerEvent:Connect(function(player, jobId)
		self:CancelCraft(player, jobId)
	end)
	getStateRemote.OnServerInvoke = function(player)
		return serializeState(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		processingJobs[player] = nil
		queues[player] = nil
	end)
	print("[CraftService] Démarré")
end

return CraftService
