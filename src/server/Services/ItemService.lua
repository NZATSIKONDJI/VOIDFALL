local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local InsertService = game:GetService("InsertService")
local RunService = game:GetService("RunService")

local InventoryService = require(script.Parent.InventoryService)
local ItemsConfig = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("ItemsConfig")
)

local ItemService = {}

local HELD_MODEL_NAME = "HeldInventoryItem"
local HELD_VISUAL_ATTRIBUTE = "VOIDFALL_HeldItemVisual"
local RIGHT_GRIP_ATTACHMENT_NAME = "RightGripAttachment"
local playerConnections = {}
local holdAnimationTracks = setmetatable({}, { __mode = "k" })
local itemModelAssetCache = {}
local warnedMissingModels = {}
local warnedInvalidModels = {}
local DEBUG_HELD_ITEMS = RunService:IsStudio()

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

local function warnInvalidModel(itemId, message)
	if warnedInvalidModels[itemId] == message then
		return
	end

	warnedInvalidModels[itemId] = message
	warn("[ItemService] Modele invalide pour " .. itemId .. " : " .. message)
end

local function disconnectPlayer(player)
	for _, connection in ipairs(playerConnections[player] or {}) do
		connection:Disconnect()
	end
	playerConnections[player] = nil
end

local function findItemModel(itemId)
	if type(itemId) ~= "string" then
		return nil
	end

	local function isModelCandidate(instance)
		return instance
			and (instance:IsA("Model") or instance:IsA("Accessory"))
	end

	-- Source locale unique : le nom doit correspondre exactement a l'ItemId.
	local itemModelsRoot = ReplicatedStorage:FindFirstChild("ItemModels")
	local exactMatch = itemModelsRoot and itemModelsRoot:FindFirstChild(itemId)
	if isModelCandidate(exactMatch) then
		return exactMatch
	end

	local cachedAsset = itemModelAssetCache[itemId]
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
		itemModelAssetCache[itemId] = false
		warn(
			"[ItemService] Impossible de charger le modèle 3D de",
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
	itemModelAssetCache[itemId] = loadedModel

	return loadedModel

end

local function getHand(character)
	return character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
end

local function debugGripAlignment(itemId, visual, handAttachment, itemAttachment)
	if not DEBUG_HELD_ITEMS then
		return
	end

	task.defer(function()
		if not visual.Parent
			or not handAttachment.Parent
			or not itemAttachment.Parent
		then
			return
		end

		local delta = handAttachment.WorldCFrame:ToObjectSpace(
			itemAttachment.WorldCFrame
		)
		local x, y, z = delta:ToOrientation()
		local rotationError = math.max(
			math.abs(math.deg(x)),
			math.abs(math.deg(y)),
			math.abs(math.deg(z))
		)

		print(string.format(
			"[ItemService] GripDebug %s | position=%.4f | rotation=%.2f deg",
			itemId,
			delta.Position.Magnitude,
			rotationError
		))
	end)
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

local function playHoldAnimation(character, animationId)
	stopHoldAnimation(character)
	if animationId == nil then
		return
	end

	animationId = tostring(animationId)
	if tonumber(animationId) then
		animationId = "rbxassetid://" .. animationId
	end
	if not string.match(animationId, "^rbxassetid://%d+$") then
		warn("[ItemService] HoldAnimationId invalide :", animationId)
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		warn("[ItemService] Animator introuvable pour l'animation de tenue.")
		return
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = animationId
	local success, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	animation:Destroy()

	if not success then
		warn("[ItemService] Animation de tenue impossible à charger :", track)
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
		return false, "main droite ou modele introuvable"
	end

	if model:IsA("Accessory") then
		local handle = model:FindFirstChild("Handle")
		local itemGripAttachment = handle
			and handle:FindFirstChild(RIGHT_GRIP_ATTACHMENT_NAME)
		local handGripAttachment = hand:FindFirstChild(RIGHT_GRIP_ATTACHMENT_NAME)

		if
			not handle
			or not handle:IsA("BasePart")
			or not itemGripAttachment
			or not itemGripAttachment:IsA("Attachment")
			or not handGripAttachment
			or not handGripAttachment:IsA("Attachment")
		then
			return false,
				"structure attendue : Accessory > Handle > RightGripAttachment"
		end

		local visualParts = {}
		for _, descendant in ipairs(model:GetDescendants()) do
			if descendant:IsA("BasePart") then
				descendant.Anchored = false
				descendant.CanCollide = false
				descendant.CanTouch = false
				descendant.CanQuery = false
				descendant.Massless = true
				table.insert(visualParts, descendant)
			elseif descendant:IsA("JointInstance")
				or descendant:IsA("WeldConstraint")
				or descendant:IsA("RigidConstraint")
			then
				descendant:Destroy()
			end
		end

		-- Les contraintes creees pendant le test sur le Rig peuvent encore
		-- pointer vers le mannequin. On les remplace par des soudures internes.
		for _, visualPart in ipairs(visualParts) do
			if visualPart ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Name = "HeldItemWeld"
				weld.Part0 = handle
				weld.Part1 = visualPart
				weld.Parent = visualPart
			end
		end

		-- Un objet tenu conserve une taille fixe. Humanoid:AddAccessory applique
		-- les metadonnees de scale d'avatar (OriginalSize), utiles au sac mais
		-- indesirables pour un outil. Le Motor6D aligne directement les grips.
		model.Parent = character

		local grip = Instance.new("Motor6D")
		grip.Name = "HeldItemGrip"
		grip.Part0 = hand
		grip.Part1 = handle
		grip.C0 = handGripAttachment.CFrame
		grip.C1 = itemGripAttachment.CFrame
		grip.Parent = hand

		model:SetAttribute("ItemId", itemId)
		debugGripAlignment(
			itemId,
			model,
			handGripAttachment,
			itemGripAttachment
		)
		return true
	end

	local itemGripAttachment = model:FindFirstChild(RIGHT_GRIP_ATTACHMENT_NAME, true)
	local handGripAttachment = hand:FindFirstChild(RIGHT_GRIP_ATTACHMENT_NAME)
	local primaryPart = itemGripAttachment and itemGripAttachment.Parent

	if
		not itemGripAttachment
		or not itemGripAttachment:IsA("Attachment")
		or not primaryPart
		or not primaryPart:IsA("BasePart")
		or not handGripAttachment
		or not handGripAttachment:IsA("Attachment")
	then
		return false,
			"structure attendue : Model > Handle > RightGripAttachment"
	end

	local visualParts = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			table.insert(visualParts, descendant)
		elseif descendant:IsA("JointInstance")
			or descendant:IsA("WeldConstraint")
			or descendant:IsA("RigidConstraint")
		then
			-- Le template peut encore contenir des soudures de previsualisation
			-- vers le Rig. Elles sont recreees proprement dans le personnage.
			descendant:Destroy()
		end
	end

	model.PrimaryPart = primaryPart
	model.Parent = character

	for _, visualPart in ipairs(visualParts) do
		visualPart.Anchored = false
		visualPart.CanCollide = false
		visualPart.CanTouch = false
		visualPart.CanQuery = false
		visualPart.Massless = true

		if visualPart ~= primaryPart then
			local weld = Instance.new("WeldConstraint")
			weld.Name = "HeldItemWeld"
			weld.Part0 = primaryPart
			weld.Part1 = visualPart
			weld.Parent = visualPart
		end
	end

	local grip = Instance.new("Motor6D")
	grip.Name = "HeldItemGrip"
	grip.Part0 = hand
	grip.Part1 = primaryPart
	-- Aligne exactement l'attachment du modèle sur celui de la main R15.
	grip.C0 = handGripAttachment.CFrame
	grip.C1 = itemGripAttachment.CFrame

	grip.Parent = hand
	debugGripAlignment(
		itemId,
		model,
		handGripAttachment,
		itemGripAttachment
	)

	model:SetAttribute("ItemId", itemId)
	return true
end

local function clearHeldItem(character)
	stopHoldAnimation(character)

	for _, child in ipairs(character and character:GetChildren() or {}) do
		if child.Name == HELD_MODEL_NAME
			or child:GetAttribute(HELD_VISUAL_ATTRIBUTE) == true
		then
			child:Destroy()
		end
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

	local customItemModel = findItemModel(itemId)
	if customItemModel then
		warnedMissingModels[itemId] = nil

		-- Certains imports marquent une piece secondaire, son conteneur ou son
		-- rendu (SpecialMesh/SurfaceAppearance) comme non archivable. Ils
		-- disparaitraient alors silencieusement lors du Clone().
		customItemModel.Archivable = true
		local templatePartCount = 0
		for _, descendant in ipairs(customItemModel:GetDescendants()) do
			descendant.Archivable = true
			if descendant:IsA("BasePart") then
				templatePartCount += 1
			end
		end

		print(
			"[ItemService] Modèle personnalisé trouvé :",
			customItemModel:GetFullName(),
			"classe =",
			customItemModel.ClassName,
			"pieces =",
			templatePartCount
		)
		local modelClone = customItemModel:Clone()
		modelClone.Name = HELD_MODEL_NAME
		modelClone:SetAttribute(HELD_VISUAL_ATTRIBUTE, true)
		modelClone:SetAttribute("ItemId", itemId)
		modelClone:SetAttribute("Category", itemData.Category)

		local clonedPartCount = 0
		for _, descendant in ipairs(modelClone:GetDescendants()) do
			if descendant:IsA("BasePart") then
				clonedPartCount += 1
			end
		end
		if clonedPartCount ~= templatePartCount then
			warn(
				"[ItemService] Pieces perdues pendant le clonage de",
				itemId,
				"template =",
				templatePartCount,
				"clone =",
				clonedPartCount
			)
		end

		-- Les templates places dans ReplicatedStorage ne doivent pas pouvoir
		-- injecter un Script dans le personnage du joueur.
		for _, descendant in ipairs(modelClone:GetDescendants()) do
			if descendant:IsA("LuaSourceContainer") then
				descendant:Destroy()
			end
		end

		local attached, attachError = attachModelToHand(character, modelClone, itemId)
		if attached then
			warnedInvalidModels[itemId] = nil
			if itemData.HoldAnimationId ~= nil then
				playHoldAnimation(character, itemData.HoldAnimationId)
			end
			print("[ItemService] Modèle personnalisé attaché à la main.")
			return
		end

		modelClone:Destroy()
		warnInvalidModel(itemId, attachError or "attachement impossible")
		return
	end

	if not warnedMissingModels[itemId] then
		warnedMissingModels[itemId] = true
		warn(
			"[ItemService] Aucun visuel pour "
				.. itemId
				.. ". Ajoute ReplicatedStorage/ItemModels/"
				.. itemId
				.. " avec Handle > RightGripAttachment."
		)
	end
	return
end

function ItemService:GetEquippedItemId(player)
	local inventory = InventoryService:GetInventory(player)
	if not inventory then
		return nil
	end
	local selectedSlot = tonumber(inventory.SelectedSlot)
	local slotData = selectedSlot and inventory.Slots[selectedSlot]
	return slotData and slotData.ItemId or nil
end

function ItemService:RefreshHeldItem(player, forceRefresh)
	local character = player.Character
	if not character then
		return
	end

	local itemId = self:GetEquippedItemId(player)
	local itemData = itemId and ItemsConfig.GetItem(itemId)
	local shouldDisplay = itemData ~= nil
		and heldItemCategories[itemData.Category] == true
	local existing = character:FindFirstChild(HELD_MODEL_NAME)

	-- Une modification de quantite ne doit pas detruire/recreer le meme visuel.
	if not forceRefresh
		and shouldDisplay
		and existing
		and existing:GetAttribute("ItemId") == itemId
	then
		return
	end

	clearHeldItem(character)

	-- Les objets manipulables utilisent leur modèle tenu en main. Les équipements
	-- (notamment le sac à dos) sont gérés par leur service d'équipement dédié.
	if shouldDisplay then
		createHeldModel(character, itemId)
	end
end

function ItemService:HasRequiredTool(player, toolId)
	if toolId == nil then
		return true
	end
	local equippedItemId = self:GetEquippedItemId(player)
	return equippedItemId ~= nil and (toolAlternatives[toolId] or { [toolId] = true })[equippedItemId] == true
end

function ItemService:WatchPlayer(player)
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
		player.CharacterAppearanceLoaded:Connect(function(character)
			task.defer(function()
				if player.Character == character then
					-- L'apparence R15 peut changer la taille et les attachments.
					-- Recréer le visuel évite de conserver le weld pré-apparence.
					self:RefreshHeldItem(player, true)
				end
			end)
		end),
	}
	if player.Character then
		task.defer(function()
			self:RefreshHeldItem(player)
		end)
	end
end

function ItemService:Init()
	print("[ItemService] Initialisé")
end

function ItemService:Start()
	Players.PlayerAdded:Connect(function(player)
		self:WatchPlayer(player)
	end)
	Players.PlayerRemoving:Connect(disconnectPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		self:WatchPlayer(player)
	end
	print("[ItemService] Démarré")
end

return ItemService
