local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")

local ItemsConfig = require(
	ConfigFolder:WaitForChild("ItemsConfig")
)

local ConsumablesConfig = require(
	ConfigFolder:WaitForChild("ConsumablesConfig")
)

local Network = ReplicatedStorage:WaitForChild("Network")

local GetInventory = Network:WaitForChild("GetInventory")
local InventoryUpdated = Network:WaitForChild("InventoryUpdated")

local ConsumableController = {}

local ACTION_NAME = "UseSelectedConsumable"
local ACTION_PRIORITY = 2500
local USE_COOLDOWN = 0.35

local currentInventory = nil
local selectedSlot = 1
local lastUseTime = 0

local useConsumableRemote = nil
local resultRemote = nil

local screenGui = nil
local usePrompt = nil
local itemNameLabel = nil
local keyLabel = nil
local messageLabel = nil

local messageToken = 0

local USE_REMOTE_NAMES = {
	"UseConsumable",
	"ConsumeItem",
	"UseItem",
	"ConsumableRequest",
	"UseConsumableRequest",
}

local RESULT_REMOTE_NAMES = {
	"ConsumableResult",
	"ConsumableResponse",
	"ConsumableFeedback",
	"UseConsumableResult",
	"ConsumableMessage",
}

local function findRemoteEvent(remoteNames)
	for _, remoteName in ipairs(remoteNames) do
		local remote = Network:FindFirstChild(remoteName)

		if remote and remote:IsA("RemoteEvent") then
			return remote
		end
	end

	return nil
end

local function getItemData(itemId)
	if type(itemId) ~= "string" then
		return nil
	end

	if type(ItemsConfig.GetItem) == "function" then
		return ItemsConfig.GetItem(itemId)
	end

	return ItemsConfig[itemId]
end

local function getConsumableData(itemId)
	if type(itemId) ~= "string" then
		return nil
	end

	if type(ConsumablesConfig.GetConsumable) == "function" then
		return ConsumablesConfig.GetConsumable(itemId)
	end

	if type(ConsumablesConfig.GetItem) == "function" then
		return ConsumablesConfig.GetItem(itemId)
	end

	return ConsumablesConfig[itemId]
end

local function isConsumable(itemId)
	local consumableData = getConsumableData(itemId)

	if consumableData then
		return true
	end

	local itemData = getItemData(itemId)

	if not itemData then
		return false
	end

	return itemData.Category == "Consumable"
		or itemData.Type == "Consumable"
		or itemData.IsConsumable == true
end

local function getDisplayName(itemId)
	local itemData = getItemData(itemId)

	if not itemData then
		return itemId
	end

	return itemData.DisplayName
		or itemData.Name
		or itemId
end

local function getSelectedSlotData()
	if not currentInventory then
		return nil
	end

	if type(currentInventory.Slots) ~= "table" then
		return nil
	end

	return currentInventory.Slots[selectedSlot]
end

local function createCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent

	return corner
end

local function createStroke(parent)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(82, 85, 76)
	stroke.Thickness = 1
	stroke.Transparency = 0.15
	stroke.Parent = parent

	return stroke
end

local function createTextLabel(parent, name)
	local label = Instance.new("TextLabel")

	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Text = ""
	label.TextColor3 = Color3.fromRGB(230, 230, 220)
	label.Font = Enum.Font.Gotham
	label.TextSize = 13
	label.Parent = parent

	return label
end

local function createInterface()
	local previousGui =
		playerGui:FindFirstChild("ConsumableHUD")

	if previousGui then
		previousGui:Destroy()
	end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ConsumableHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 21
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	usePrompt = Instance.new("Frame")
	usePrompt.Name = "UsePrompt"
	usePrompt.AnchorPoint = Vector2.new(0.5, 1)
	usePrompt.Position = UDim2.new(0.5, 0, 1, -128)
	usePrompt.Size = UDim2.fromOffset(250, 46)
	usePrompt.BackgroundColor3 = Color3.fromRGB(20, 22, 20)
	usePrompt.BackgroundTransparency = 0.12
	usePrompt.BorderSizePixel = 0
	usePrompt.Visible = false
	usePrompt.Parent = screenGui

	createCorner(usePrompt, 8)
	createStroke(usePrompt)

	keyLabel = createTextLabel(usePrompt, "KeyLabel")
	keyLabel.Position = UDim2.fromOffset(9, 8)
	keyLabel.Size = UDim2.fromOffset(30, 30)
	keyLabel.BackgroundTransparency = 0
	keyLabel.BackgroundColor3 = Color3.fromRGB(53, 56, 50)
	keyLabel.Text = "E"
	keyLabel.TextSize = 14
	keyLabel.Font = Enum.Font.GothamBold
	keyLabel.TextXAlignment = Enum.TextXAlignment.Center
	keyLabel.TextYAlignment = Enum.TextYAlignment.Center

	createCorner(keyLabel, 6)

	itemNameLabel = createTextLabel(
		usePrompt,
		"ItemNameLabel"
	)

	itemNameLabel.Position = UDim2.fromOffset(49, 4)
	itemNameLabel.Size = UDim2.new(1, -58, 1, -8)
	itemNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	itemNameLabel.TextYAlignment = Enum.TextYAlignment.Center
	itemNameLabel.TextSize = 13
	itemNameLabel.Font = Enum.Font.GothamMedium
	itemNameLabel.TextTruncate = Enum.TextTruncate.AtEnd

	messageLabel = createTextLabel(
		screenGui,
		"MessageLabel"
	)

	messageLabel.AnchorPoint = Vector2.new(0.5, 0)
	messageLabel.Position = UDim2.new(0.5, 0, 0, 90)
	messageLabel.Size = UDim2.fromOffset(430, 46)
	messageLabel.BackgroundTransparency = 0.12
	messageLabel.BackgroundColor3 = Color3.fromRGB(24, 26, 23)
	messageLabel.BorderSizePixel = 0
	messageLabel.TextWrapped = true
	messageLabel.TextSize = 14
	messageLabel.Font = Enum.Font.GothamMedium
	messageLabel.Visible = false
	messageLabel.Parent = screenGui

	createCorner(messageLabel, 8)
	createStroke(messageLabel)
end

function ConsumableController:ShowMessage(
	text,
	isSuccess
)
	messageToken += 1

	local currentToken = messageToken

	messageLabel.Text = tostring(text or "")

	if isSuccess == true then
		messageLabel.TextColor3 =
			Color3.fromRGB(154, 220, 142)
	elseif isSuccess == false then
		messageLabel.TextColor3 =
			Color3.fromRGB(234, 139, 128)
	else
		messageLabel.TextColor3 =
			Color3.fromRGB(230, 230, 220)
	end

	messageLabel.Visible = true

	task.delay(2.5, function()
		if messageToken ~= currentToken then
			return
		end

		messageLabel.Visible = false
	end)
end

function ConsumableController:UpdatePrompt()
	local slotData = getSelectedSlotData()

	if not slotData then
		usePrompt.Visible = false
		return
	end

	if type(slotData.ItemId) ~= "string" then
		usePrompt.Visible = false
		return
	end

	if not isConsumable(slotData.ItemId) then
		usePrompt.Visible = false
		return
	end

	local quantity = tonumber(slotData.Quantity) or 0

	if quantity <= 0 then
		usePrompt.Visible = false
		return
	end

	itemNameLabel.Text = string.format(
		"Utiliser %s  x%d",
		getDisplayName(slotData.ItemId),
		quantity
	)

	usePrompt.Visible = true
end

function ConsumableController:SetInventory(
	inventoryData
)
	if type(inventoryData) ~= "table" then
		return
	end

	currentInventory = inventoryData

	selectedSlot =
		tonumber(inventoryData.SelectedSlot)
		or player:GetAttribute(
			"Inventory_SelectedSlot"
		)
		or 1

	selectedSlot = math.clamp(
		math.floor(selectedSlot),
		1,
		6
	)

	self:UpdatePrompt()
end

function ConsumableController:RequestInventory()
	local success, inventoryData = pcall(function()
		return GetInventory:InvokeServer()
	end)

	if not success then
		warn(
			"[ConsumableController] Impossible de récupérer l'inventaire :",
			inventoryData
		)

		return false
	end

	if type(inventoryData) ~= "table" then
		return false
	end

	self:SetInventory(inventoryData)

	return true
end

function ConsumableController:GetSelectedConsumable()
	local slotData = getSelectedSlotData()

	if not slotData then
		return nil, "L'emplacement sélectionné est vide."
	end

	local itemId = slotData.ItemId

	if type(itemId) ~= "string" then
		return nil, "Objet invalide."
	end

	if not isConsumable(itemId) then
		return nil, "Cet objet n'est pas consommable."
	end

	local quantity = tonumber(slotData.Quantity) or 0

	if quantity <= 0 then
		return nil, "Tu ne possèdes plus cet objet."
	end

	return itemId, nil
end

function ConsumableController:UseSelectedConsumable()
	local currentTime = os.clock()

	if currentTime - lastUseTime < USE_COOLDOWN then
		return
	end

	if UserInputService:GetFocusedTextBox() then
		return
	end

	local itemId, errorMessage =
		self:GetSelectedConsumable()

	if not itemId then
		self:ShowMessage(errorMessage, false)
		return
	end

	if not useConsumableRemote then
		self:ShowMessage(
			"Le service des consommables est indisponible.",
			false
		)

		return
	end

	lastUseTime = currentTime

	print(
		"[ConsumableController] Utilisation de",
		itemId,
		"depuis l'emplacement",
		selectedSlot
	)

	-- Le serveur reste responsable de toutes les vérifications :
	-- possession de l'objet, quantité et effets appliqués.
	useConsumableRemote:FireServer(
		itemId,
		selectedSlot
	)
end

function ConsumableController:HandleServerResult(...)
	local arguments = { ... }

	local itemId = nil
	local success = nil
	local message = nil

	-- Format possible :
	-- FireClient(player, itemId, success, message)
	if type(arguments[1]) == "string"
		and type(arguments[2]) == "boolean"
	then
		itemId = arguments[1]
		success = arguments[2]
		message = arguments[3]

	-- Format possible :
	-- FireClient(player, itemId, message)
	elseif type(arguments[1]) == "string"
		and type(arguments[2]) == "string"
	then
		itemId = arguments[1]
		message = arguments[2]

		local lowerMessage = string.lower(message)

		success = not (
			string.find(lowerMessage, "pas")
			or string.find(lowerMessage, "erreur")
			or string.find(lowerMessage, "rapide")
			or string.find(lowerMessage, "impossible")
		)

	-- Format possible :
	-- FireClient(player, success, message)
	elseif type(arguments[1]) == "boolean" then
		success = arguments[1]
		message = arguments[2]

	-- Format possible :
	-- FireClient(player, {
	--     ItemId = "...",
	--     Success = true,
	--     Message = "..."
	-- })
	elseif type(arguments[1]) == "table" then
		local resultData = arguments[1]

		itemId =
			resultData.ItemId
			or resultData.itemId

		success =
			resultData.Success
			or resultData.success

		message =
			resultData.Message
			or resultData.message
	end

	if type(message) ~= "string" then
		if success == true then
			message = "Objet utilisé."
		elseif success == false then
			message = "Impossible d'utiliser cet objet."
		else
			return
		end
	end

	if itemId then
		print(
			"[ConsumableController]",
			itemId,
			message
		)
	else
		print(
			"[ConsumableController]",
			message
		)
	end

	self:ShowMessage(message, success)

	task.delay(0.1, function()
		self:RequestInventory()
	end)
end

function ConsumableController:BindResultRemote()
	if resultRemote then
		resultRemote.OnClientEvent:Connect(
			function(...)
				self:HandleServerResult(...)
			end
		)

		return
	end

	-- Certains services utilisent le même RemoteEvent
	-- pour la requête client et la réponse serveur.
	if useConsumableRemote then
		useConsumableRemote.OnClientEvent:Connect(
			function(...)
				self:HandleServerResult(...)
			end
		)
	end
end

function ConsumableController:BindInputs()
	ContextActionService:UnbindAction(ACTION_NAME)

	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		function(
			_actionName,
			inputState,
			_inputObject
		)
			if inputState
				~= Enum.UserInputState.Begin
			then
				return Enum.ContextActionResult.Pass
			end

			self:UseSelectedConsumable()

			return Enum.ContextActionResult.Sink
		end,
		false,
		ACTION_PRIORITY,
		Enum.KeyCode.E,
		Enum.KeyCode.ButtonX
	)
end

function ConsumableController:WatchSelectedSlot()
	player:GetAttributeChangedSignal(
		"Inventory_SelectedSlot"
	):Connect(function()
		local attributeValue =
			player:GetAttribute(
				"Inventory_SelectedSlot"
			)

		if type(attributeValue) ~= "number" then
			return
		end

		selectedSlot = math.clamp(
			math.floor(attributeValue),
			1,
			6
		)

		if currentInventory then
			currentInventory.SelectedSlot =
				selectedSlot
		end

		self:UpdatePrompt()
	end)
end

function ConsumableController:WaitForInventory()
	task.spawn(function()
		for _ = 1, 30 do
			if self:RequestInventory() then
				return
			end

			task.wait(0.25)
		end

		warn(
			"[ConsumableController] Inventaire indisponible."
		)
	end)
end

function ConsumableController:Init()
	useConsumableRemote =
		findRemoteEvent(USE_REMOTE_NAMES)

	resultRemote =
		findRemoteEvent(RESULT_REMOTE_NAMES)

	if not useConsumableRemote then
		warn(
			"[ConsumableController] Aucun RemoteEvent d'utilisation trouvé dans ReplicatedStorage.Network."
		)
	else
		print(
			"[ConsumableController] Remote d'utilisation :",
			useConsumableRemote.Name
		)
	end

	if resultRemote then
		print(
			"[ConsumableController] Remote de résultat :",
			resultRemote.Name
		)
	end

	createInterface()

	print("[ConsumableController] Initialisé")
end

function ConsumableController:Start()
	InventoryUpdated.OnClientEvent:Connect(
		function(inventoryData)
			self:SetInventory(inventoryData)
		end
	)

	self:BindResultRemote()
	self:BindInputs()
	self:WatchSelectedSlot()
	self:WaitForInventory()

	print("[ConsumableController] Démarré")
end

return ConsumableController
