local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BackpackVisualService = {}

local EQUIPPED_ATTRIBUTE = "Inventory_BackpackEquipped"
local MODELS_FOLDER_NAME = "BackpackModels"
local TEMPLATE_NAME = "Backpack"
local VISUAL_NAME = "EquippedBackpackVisual"
local VISUAL_ATTRIBUTE = "VOIDFALL_BackpackVisual"
local HUMANOID_TIMEOUT = 5

local playerConnections = {}
local warnedMissingTemplate = false
local warnedInvalidTemplate = false

local function disconnectPlayer(player)
	for _, connection in ipairs(playerConnections[player] or {}) do
		connection:Disconnect()
	end

	playerConnections[player] = nil
end

local function removeVisual(character)
	if not character then
		return
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") and child:GetAttribute(VISUAL_ATTRIBUTE) == true then
			child:Destroy()
		end
	end
end

local function getTemplate()
	local modelsFolder = ReplicatedStorage:FindFirstChild(MODELS_FOLDER_NAME)
	local template = modelsFolder and modelsFolder:FindFirstChild(TEMPLATE_NAME)

	if not template then
		if not warnedMissingTemplate then
			warn("[BackpackVisualService] Accessoire introuvable : ReplicatedStorage/BackpackModels/Backpack.")
			warnedMissingTemplate = true
		end

		return nil
	end

	warnedMissingTemplate = false

	if not template:IsA("Accessory") then
		if not warnedInvalidTemplate then
			warn("[BackpackVisualService] ReplicatedStorage/BackpackModels/Backpack doit être un Accessory.")
			warnedInvalidTemplate = true
		end

		return nil
	end

	local handle = template:FindFirstChild("Handle")
	local attachment = handle
		and handle:FindFirstChild("BodyBackAttachment")
	if not handle
		or not handle:IsA("BasePart")
		or not attachment
		or not attachment:IsA("Attachment")
	then
		if not warnedInvalidTemplate then
			warn(
				"[BackpackVisualService] Backpack doit contenir directement Handle > BodyBackAttachment."
			)
			warnedInvalidTemplate = true
		end

		return nil
	end

	warnedInvalidTemplate = false

	return template
end

local function ensureCharacterAttachment(character)
	local torso = character:FindFirstChild("UpperTorso")
		or character:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then
		return nil
	end

	local existing = torso:FindFirstChild("BodyBackAttachment")
	if existing and existing:IsA("Attachment") then
		return existing
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "BodyBackAttachment"
	attachment.Position = Vector3.new(0, 0, torso.Size.Z / 2)
	attachment.Parent = torso
	return attachment
end

local function addVisual(player, character)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", HUMANOID_TIMEOUT)

	if
		not humanoid
		or not humanoid:IsA("Humanoid")
		or player.Character ~= character
		or player:GetAttribute(EQUIPPED_ATTRIBUTE) ~= true
	then
		return
	end

	local template = getTemplate()
	if not template or not ensureCharacterAttachment(character) then
		return
	end

	removeVisual(character)

	local success, accessoryOrError = pcall(function()
		return template:Clone()
	end)

	if not success or not accessoryOrError then
		warn("[BackpackVisualService] Impossible de cloner le sac à dos :", accessoryOrError)
		return
	end

	local accessory = accessoryOrError
	accessory.Name = VISUAL_NAME
	accessory:SetAttribute(VISUAL_ATTRIBUTE, true)

	local handle = accessory:FindFirstChild("Handle")
	for _, child in ipairs(handle:GetChildren()) do
		if child.Name == "AccessoryWeld"
			or child.Name == "AccessoryRigidConstraint"
		then
			child:Destroy()
		end
	end

	local added, addError = pcall(function()
		humanoid:AddAccessory(accessory)
	end)

	if not added then
		accessory:Destroy()
		warn("[BackpackVisualService] Impossible d'attacher le sac à dos :", addError)
	end
end

local function refreshPlayer(player, character)
	character = character or player.Character
	if not character then
		return
	end

	if player:GetAttribute(EQUIPPED_ATTRIBUTE) == true then
		addVisual(player, character)
	else
		removeVisual(character)
	end
end

function BackpackVisualService:WatchPlayer(player)
	disconnectPlayer(player)

	playerConnections[player] = {
		player:GetAttributeChangedSignal(EQUIPPED_ATTRIBUTE):Connect(function()
			refreshPlayer(player)
		end),
		player.CharacterAdded:Connect(function(character)
			task.defer(refreshPlayer, player, character)
		end),
		player.CharacterAppearanceLoaded:Connect(function(character)
			task.defer(refreshPlayer, player, character)
		end),
	}

	if player.Character then
		task.defer(refreshPlayer, player, player.Character)
	end
end

function BackpackVisualService:Init()
	print("[BackpackVisualService] Initialisé")
end

function BackpackVisualService:Start()
	Players.PlayerAdded:Connect(function(player)
		self:WatchPlayer(player)
	end)

	Players.PlayerRemoving:Connect(disconnectPlayer)

	for _, player in ipairs(Players:GetPlayers()) do
		self:WatchPlayer(player)
	end

	print("[BackpackVisualService] Démarré")
end

return BackpackVisualService
