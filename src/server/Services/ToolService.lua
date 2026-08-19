local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local InsertService = game:GetService("InsertService")

local InventoryService = require(script.Parent.InventoryService)
local ItemsConfig = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("ItemsConfig")
)

local ToolService = {}

local HELD_MODEL_NAME = "HeldInventoryItem"
local HOLD_ANIMATION_ID = "rbxassetid://127868713536620"
local playerConnections = {}
local holdAnimationTracks = setmetatable({}, { __mode = "k" })
local toolModelAssetCache = {}

local heldItemCategories = {
	Tool = true,
	Weapon = true,
	Resource = true,
	Component = true,
	Consumable = true,
}

local toolAlternatives = {
	Axe = { Axe = true, StoneAxe = true },
	Pickaxe = { Pickaxe = true, StonePickaxe = true },
	Hammer = { Hammer = true, CopperHammer = true },
	Knife = { Knife = true },
}

local modelRootNames = {
	"ToolModels",
	"ToolModel",
	"Models",
	"Model",
	"ItemModels",
	"Assets",
}

local toolGripOffsets = {
	Axe = CFrame.new(0, 0, 0)
		* CFrame.Angles(0, 0, math.rad(-70))
		* CFrame.Angles(math.rad(-110), math.rad(80), math.rad(105)),

	Pickaxe = CFrame.new(0, -0.45, -1.5)
		* CFrame.Angles(0, 0, math.rad(-70))
		* CFrame.Angles(math.rad(-110), math.rad(100), math.rad(105)),

	Knife = CFrame.Angles(0, math.rad(-90), 0),

	Hammer = CFrame.new(0, -0.45, -1.5)
		* CFrame.Angles(0, 0, math.rad(-70))
		* CFrame.Angles(math.rad(-110), math.rad(100), math.rad(105)),

}
local function disconnectPlayer(player)
	for _, connection in ipairs(playerConnections[player] or {}) do
		connection:Disconnect()
	end
	playerConnections[player] = nil
end

local function findToolModel(itemId)
	if type(itemId) ~= "string" then
		return nil
	end

	local function isModelCandidate(instance)
		return instance and instance:IsA("Model")
	end

	local function matchesItemName(name)
		if not name then
			return false
		end

		name = string.lower(name)
		local normalizedItemId = string.lower(itemId)

		if name == normalizedItemId then
			return true
		end

		local exactVariants = {
			normalizedItemId .. "model",
			normalizedItemId .. "tool",
			normalizedItemId .. "fbx",
			normalizedItemId .. "item",
			normalizedItemId .. "head",
			normalizedItemId .. "handle",
		}

		for _, variant in ipairs(exactVariants) do
			if name == variant then
				return true
			end
		end

		return false
	end

	local function searchInInstance(instance)
		if not instance then
			return nil
		end

		for _, child in ipairs(instance:GetDescendants()) do
			if isModelCandidate(child) and matchesItemName(child.Name) then
				return child
			end
		end

		for _, child in ipairs(instance:GetChildren()) do
			if isModelCandidate(child) and matchesItemName(child.Name) then
				return child
			end
		end

		return nil
	end

	local directMatch = ReplicatedStorage:FindFirstChild(itemId)
	if isModelCandidate(directMatch) then
		return directMatch
	end

	local toolModelsRoot = ReplicatedStorage:FindFirstChild("ToolModels")
	local found = searchInInstance(toolModelsRoot)
	if found then
		return found
	end

	for _, rootName in ipairs(modelRootNames) do
		local candidateRoot = ReplicatedStorage:FindFirstChild(rootName)
		local candidate = searchInInstance(candidateRoot)
		if candidate then
			return candidate
		end
	end

	local cachedAsset = toolModelAssetCache[itemId]
	if cachedAsset ~= nil then
		return cachedAsset or nil
	end

	local itemData = ItemsConfig.GetItem(itemId)
	local modelAssetId = itemData and tonumber(itemData.ModelAssetId)
	if not modelAssetId then
		return nil
	end

	local success, assetOrError = pcall(function()
		return InsertService:LoadAsset(modelAssetId)
	end)
	if not success or not assetOrError then
		toolModelAssetCache[itemId] = false
		warn(
			"[ToolService] Impossible de charger le modèle 3D de",
			itemId,
			"avec l'asset",
			modelAssetId,
			":",
			assetOrError
		)
		return nil
	end

	local loadedModel = assetOrError
	loadedModel.Name = itemId
	for _, descendant in ipairs(loadedModel:GetDescendants()) do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		end
	end
	loadedModel.Parent = nil
	toolModelAssetCache[itemId] = loadedModel

	return loadedModel

end

local function getHand(character)
	return character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
end

local function getGripPart(model)
	if not model then
		return nil
	end

	local handle = model:FindFirstChild("Handle", true)
	if handle and handle:IsA("BasePart") then
		return handle
	end

	return model:FindFirstChildWhichIsA("BasePart", true)
end

local function stopHoldAnimation(character)
	local track = character and holdAnimationTracks[character]
	if not track then
		return
	end

	track:Stop(0.15)
	track:Destroy()
	holdAnimationTracks[character] = nil
end

local function playHoldAnimation(character)
	stopHoldAnimation(character)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		warn("[ToolService] Animator introuvable pour l'animation de tenue.")
		return
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = HOLD_ANIMATION_ID
	local success, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	animation:Destroy()

	if not success then
		warn("[ToolService] Animation ToolGrip impossible à charger :", track)
		return
	end

	track.Priority = Enum.AnimationPriority.Action
	track.Looped = true
	holdAnimationTracks[character] = track
	track:Play(0.15)
end

local function attachModelToHand(character, model, itemId)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand or not model then
		return false
	end

	local primaryPart = getGripPart(model)
	if not primaryPart then
		return false
	end

	model.PrimaryPart = primaryPart
	model.Parent = character

	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true

			if descendant ~= primaryPart then
				local weld = Instance.new("WeldConstraint")
				weld.Name = "HeldItemWeld"
				weld.Part0 = primaryPart
				weld.Part1 = descendant
				weld.Parent = descendant
			end
		end
	end

	local grip = Instance.new("Motor6D")
	grip.Name = "HeldItemGrip"
	grip.Part0 = hand
	grip.Part1 = primaryPart
	grip.C0 = toolGripOffsets[itemId] or CFrame.identity

	grip.Parent = hand

	model:SetAttribute("ItemId", itemId)
	return true
end

local function clearHeldItem(character)
	stopHoldAnimation(character)

	local existing = character and character:FindFirstChild(HELD_MODEL_NAME)
	if existing then
		existing:Destroy()
	end
	local hand = character and getHand(character)
	local grip = hand and hand:FindFirstChild("HeldItemGrip")
	if grip then
		grip:Destroy()
	end
end

local function createHeldModel(character, itemId)
	local itemData = ItemsConfig.GetItem(itemId)
	local hand = getHand(character)
	if not itemData or not hand or not hand:IsA("BasePart") then
		return
	end

	local customToolModel = findToolModel(itemId)
	if customToolModel then
		print("[ToolService] Modèle personnalisé trouvé :", customToolModel:GetFullName())
		local modelClone = customToolModel:Clone()
		modelClone.Name = HELD_MODEL_NAME
		modelClone:SetAttribute("ItemId", itemId)
		modelClone:SetAttribute("Category", itemData.Category)

		if attachModelToHand(character, modelClone, itemId) then
			if itemData.Category == "Tool" then
				playHoldAnimation(character)
			end
			print("[ToolService] Modèle personnalisé attaché à la main.")
			return
		end

		print("[ToolService] Échec d’attachement du modèle personnalisé.")
		return
	end

	print("[ToolService] Aucun modèle personnalisé trouvé pour", itemId, "- aucun fallback généré.")
	return
end

function ToolService:GetEquippedItemId(player)
	local inventory = InventoryService:GetInventory(player)
	if not inventory then
		return nil
	end
	local selectedSlot = tonumber(inventory.SelectedSlot)
	local slotData = selectedSlot and inventory.Slots[selectedSlot]
	return slotData and slotData.ItemId or nil
end

function ToolService:RefreshHeldItem(player)
	local character = player.Character
	if not character then
		return
	end
	clearHeldItem(character)
	local itemId = self:GetEquippedItemId(player)
	local itemData = itemId and ItemsConfig.GetItem(itemId)

	-- Les objets manipulables utilisent leur modèle tenu en main. Les équipements
	-- (notamment le sac à dos) sont gérés par leur service d'équipement dédié.
	if itemData and heldItemCategories[itemData.Category] then
		createHeldModel(character, itemId)
	end
end

function ToolService:HasRequiredTool(player, toolId)
	if toolId == nil then
		return true
	end
	local equippedItemId = self:GetEquippedItemId(player)
	return equippedItemId ~= nil and (toolAlternatives[toolId] or { [toolId] = true })[equippedItemId] == true
end

function ToolService:WatchPlayer(player)
	disconnectPlayer(player)
	playerConnections[player] = {
		player:GetAttributeChangedSignal("Inventory_SelectedSlot"):Connect(function()
			self:RefreshHeldItem(player)
		end),
		player:GetAttributeChangedSignal("Inventory_Version"):Connect(function()
			self:RefreshHeldItem(player)
		end),
		player.CharacterAdded:Connect(function()
			task.defer(function()
				self:RefreshHeldItem(player)
			end)
		end),
	}
	if player.Character then
		task.defer(function()
			self:RefreshHeldItem(player)
		end)
	end
end

function ToolService:Init()
	print("[ToolService] Initialisé")
end

function ToolService:Start()
	Players.PlayerAdded:Connect(function(player)
		self:WatchPlayer(player)
	end)
	Players.PlayerRemoving:Connect(disconnectPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		self:WatchPlayer(player)
	end
	print("[ToolService] Démarré")
end

return ToolService
