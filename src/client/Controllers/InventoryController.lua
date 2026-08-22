local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local ItemsConfig = require(
	ConfigFolder:WaitForChild("ItemsConfig")
)

local Network = ReplicatedStorage:WaitForChild("Network")

local GetInventory = Network:WaitForChild("GetInventory")
local InventoryUpdated = Network:WaitForChild("InventoryUpdated")
local MoveInventoryItem = Network:WaitForChild("MoveInventoryItem")
local SelectInventorySlot = Network:WaitForChild("SelectInventorySlot")
local SetBackpackEquippedRemote = Network:WaitForChild(
	"SetBackpackEquipped"
)

local InventoryController = {}

local BASE_SLOT_COUNT = 10
local BACKPACK_SLOT_COUNT = 15
local INVENTORY_SLOT_COUNT = BASE_SLOT_COUNT + BACKPACK_SLOT_COUNT
local HOTBAR_SLOT_COUNT = 6
local INVENTORY_COLUMNS = 5

local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 1
local ACTION_NAME = "InventoryHotbarSelection"
local WHEEL_ACTION_NAME = "VOIDFALL_InventoryWheel"

local SLOT_SIZE = 62
local SLOT_PADDING = 7

-- Palette commune avec le fond noir des icones d'objets.
local HUD_BACKGROUND_COLOR = Color3.fromRGB(0, 0, 0)
local SLOT_HOVER_BACKGROUND_COLOR = Color3.fromRGB(18, 18, 18)
local SLOT_DRAG_BACKGROUND_COLOR = Color3.fromRGB(30, 30, 30)
local SLOT_LOCKED_BACKGROUND_COLOR = Color3.fromRGB(8, 8, 8)
local SLOT_STROKE_COLOR = Color3.fromRGB(48, 48, 48)
local SLOT_LOCKED_STROKE_COLOR = Color3.fromRGB(34, 34, 34)
local INVENTORY_TEXT_COLOR = Color3.fromRGB(255, 255, 255)
local SLOT_TEXT_COLOR = INVENTORY_TEXT_COLOR
local SELECTION_COLOR = Color3.fromRGB(166, 139, 54)

local currentInventory = nil
local inventoryOpen = false
local pressedSlot = nil
local pressedView = nil
local pressPosition = nil
local dragging = false
local dragSourceSlot = nil
local hoveredDropSlot = nil
local hoveredDropView = nil
local DRAG_THRESHOLD = 7

local screenGui
local inventoryWindow
local inventoryGrid
local hotbarFrame
local descriptionFrame
local inventorySubtitle
local backpackEquipmentButton
local backpackEquipmentStatus
local backpackEquipmentHint

local descriptionName
local descriptionCategory
local descriptionText
local descriptionStack
local dragGhost
local dragGhostIcon
local dragGhostFallback
local dragGhostQuantity
local descriptionSlotIndex = nil
local wheelInventorySlotIndex = nil
local equipmentRequestPending = false
local equipmentFeedbackToken = 0
local equipmentFeedbackMessage = nil

local inventorySlots = {}
local hotbarSlots = {}

local function updateInventorySelectionIndicators()
	for slotIndex, slot in pairs(inventorySlots) do
		if slot and slot.SelectedIndicator then
			slot.SelectedIndicator.Visible = inventoryOpen
				and slotIndex == wheelInventorySlotIndex
		end
	end
end

local keyCodes = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,

}
local hotbarLabels = {
	[1] = "&",
	[2] = "é",
	[3] = '"',
	[4] = "'",
	[5] = "(",
	[6] = "-",
}
local itemSymbols = {
	Berries = "●",
	WaterBottle = "▰",
	CookedMeat = "◆",
	Wood = "▥",
	Stone = "⬟",
	Fiber = "≋",
}


local function getPointerPosition()
	-- Le ScreenGui utilise IgnoreGuiInset = true.
	-- AbsolutePosition et GetMouseLocation utilisent donc les mêmes coordonnées écran.
	return UserInputService:GetMouseLocation()
end

local categoryNames = {
	Consumable = "Consommable",
	Resource = "Ressource",
	Tool = "Outil",
	Weapon = "Arme",
	Building = "Construction",
	Equipment = "Équipement",
	Armor = "Équipement",
}

local function createCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent

	return corner
end

local function createStroke(parent, color, thickness, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent

	return stroke
end

local function createPadding(parent, top, bottom, left, right)
	local padding = Instance.new("UIPadding")

	padding.PaddingTop = UDim.new(0, top or 0)
	padding.PaddingBottom = UDim.new(0, bottom or 0)
	padding.PaddingLeft = UDim.new(0, left or 0)
	padding.PaddingRight = UDim.new(0, right or 0)

	padding.Parent = parent

	return padding
end

local function createTextLabel(parent, name, text)
	local label = Instance.new("TextLabel")

	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Text = text or ""
	label.TextColor3 = INVENTORY_TEXT_COLOR
	label.TextSize = 14
	label.Font = Enum.Font.Gotham
	label.Parent = parent

	return label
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

local function getSlotData(slotIndex)
	if not currentInventory then
		return nil
	end

	if type(currentInventory.Slots) ~= "table" then
		return nil
	end

	return currentInventory.Slots[slotIndex]
end

local function getAccessibleInventorySlotCount()
	if not currentInventory then
		return 0
	end

	local configuredCount = tonumber(currentInventory.MaxSlots)
	if not configuredCount then
		configuredCount = currentInventory.BackpackEquipped == true
			and INVENTORY_SLOT_COUNT
			or BASE_SLOT_COUNT
	end

	return math.clamp(
		math.floor(configuredCount),
		1,
		INVENTORY_SLOT_COUNT
	)
end

local function getHotbarSlotCount()
	if not currentInventory then
		return 0
	end

	local configuredCount = tonumber(currentInventory.HotbarSlots)
		or HOTBAR_SLOT_COUNT
	return math.clamp(
		math.floor(configuredCount),
		1,
		HOTBAR_SLOT_COUNT
	)
end

local function isWindowVisible(screenName, windowName)
	local gui = playerGui:FindFirstChild(screenName)
	if not gui or (gui:IsA("ScreenGui") and not gui.Enabled) then
		return false
	end

	local window = gui:FindFirstChild(windowName)
	return window ~= nil
		and window:IsA("GuiObject")
		and window.Visible
end

local function isAnotherMenuOpen()
	return isWindowVisible("CraftHUD", "CraftWindow")
		or isWindowVisible("BuildingHUD", "BuildingCatalog")
end

local function isBackpackSlot(slotIndex)
	local slotData = getSlotData(slotIndex)

	return type(slotData) == "table"
		and slotData.ItemId == "Backpack"
end

local function updateBackpackEquipmentView()
	if not backpackEquipmentButton
		or not backpackEquipmentStatus
		or not backpackEquipmentHint
	then
		return
	end

	local isEquipped = currentInventory ~= nil
		and currentInventory.BackpackEquipped == true
	local hasBackpack = isEquipped
		or (currentInventory ~= nil
			and currentInventory.HasBackpack == true)
	local selectedBackpack = descriptionSlotIndex ~= nil
		and isBackpackSlot(descriptionSlotIndex)

	backpackEquipmentStatus.Text = "ÉQUIPEMENT — DOS"

	if equipmentRequestPending then
		backpackEquipmentButton.Active = false
		backpackEquipmentButton.AutoButtonColor = false
		backpackEquipmentButton.BackgroundColor3 = Color3.fromRGB(63, 66, 60)
		backpackEquipmentButton.Text = "MISE À JOUR..."
	elseif isEquipped then
		backpackEquipmentButton.Active = true
		backpackEquipmentButton.AutoButtonColor = true
		backpackEquipmentButton.BackgroundColor3 = Color3.fromRGB(92, 79, 48)
		backpackEquipmentButton.Text = "SAC À DOS ÉQUIPÉ\nCLIQUER POUR RETIRER"
	elseif selectedBackpack then
		backpackEquipmentButton.Active = true
		backpackEquipmentButton.AutoButtonColor = true
		backpackEquipmentButton.BackgroundColor3 = Color3.fromRGB(72, 99, 58)
		backpackEquipmentButton.Text = "DOS : VIDE\nÉQUIPER CE SAC"
	else
		backpackEquipmentButton.Active = false
		backpackEquipmentButton.AutoButtonColor = false
		backpackEquipmentButton.BackgroundColor3 = Color3.fromRGB(43, 46, 42)
		backpackEquipmentButton.Text = hasBackpack
			and "DOS : VIDE\nSÉLECTIONNE LE SAC"
			or "DOS : VIDE\nAUCUN SAC"
	end

	if equipmentFeedbackMessage then
		backpackEquipmentHint.Text = equipmentFeedbackMessage
		backpackEquipmentHint.TextColor3 = INVENTORY_TEXT_COLOR
	elseif equipmentRequestPending then
		backpackEquipmentHint.Text = "Demande envoyée au serveur..."
		backpackEquipmentHint.TextColor3 = INVENTORY_TEXT_COLOR
	elseif isEquipped then
		backpackEquipmentHint.Text = "+15 actifs. Le contenu sera conservé mais verrouillé si tu le retires."
		backpackEquipmentHint.TextColor3 = INVENTORY_TEXT_COLOR
	elseif selectedBackpack then
		backpackEquipmentHint.Text = "Clique ici ou fais un clic droit sur le sac."
		backpackEquipmentHint.TextColor3 = INVENTORY_TEXT_COLOR
	elseif hasBackpack then
		backpackEquipmentHint.Text = "Sélectionne le sac dans les 10 emplacements de base."
		backpackEquipmentHint.TextColor3 = INVENTORY_TEXT_COLOR
	else
		backpackEquipmentHint.Text = "Fabrique un sac à dos pour débloquer 15 emplacements."
		backpackEquipmentHint.TextColor3 = INVENTORY_TEXT_COLOR
	end
end

local function showEquipmentFeedback(message, _isError)
	equipmentFeedbackToken += 1
	local token = equipmentFeedbackToken

	equipmentFeedbackMessage = tostring(message or "")
	updateBackpackEquipmentView()

	task.delay(3.5, function()
		if equipmentFeedbackToken ~= token then
			return
		end

		equipmentFeedbackMessage = nil
		updateBackpackEquipmentView()
	end)
end

local function getItemSymbol(itemId)
	local configuredSymbol = itemSymbols[itemId]

	if configuredSymbol then
		return configuredSymbol
	end

	local itemData = getItemData(itemId)

	if itemData and type(itemData.DisplayName) == "string" then
		return string.upper(string.sub(itemData.DisplayName, 1, 1))
	end

	return "?"
end

local function clearDescription()
	descriptionSlotIndex = nil
	descriptionName.Text = "Aucun objet sélectionné"
	descriptionCategory.Text = ""
	descriptionText.Text =
		"Sélectionne un objet pour afficher sa description."
	descriptionStack.Text = ""
	updateBackpackEquipmentView()
end

local function showDescription(slotIndex)
	local slotData = getSlotData(slotIndex)

	if not slotData then
		clearDescription()
		return
	end

	descriptionSlotIndex = slotIndex
	if inventoryOpen then
		wheelInventorySlotIndex = slotIndex
		updateInventorySelectionIndicators()
	end

	local itemData = getItemData(slotData.ItemId)

	if not itemData then
		descriptionName.Text = slotData.ItemId
		descriptionCategory.Text = "Objet inconnu"
		descriptionText.Text =
			"Aucune configuration trouvée pour cet objet."
		descriptionStack.Text =
			"Quantité : " .. tostring(slotData.Quantity or 0)
		updateBackpackEquipmentView()

		return
	end

	descriptionName.Text =
		itemData.DisplayName
		or slotData.ItemId

	descriptionCategory.Text =
		categoryNames[itemData.Category]
		or itemData.Category
		or "Objet"

	descriptionText.Text =
		itemData.Description
		or "Aucune description disponible."

	if slotData.ItemId == "Backpack" then
		descriptionStack.Text = string.format(
			"Quantité : %d   |   Clic droit pour équiper",
			slotData.Quantity or 0
		)
	else
		descriptionStack.Text = string.format(
			"Quantité : %d   |   Empilement maximal : %d",
			slotData.Quantity or 0,
			itemData.MaxStack or 1
		)
	end

	updateBackpackEquipmentView()
end

local function showWheelInventorySelection(slotIndex)
	wheelInventorySlotIndex = slotIndex
	updateInventorySelectionIndicators()

	if getSlotData(slotIndex) then
		showDescription(slotIndex)
		return
	end

	descriptionSlotIndex = nil
	descriptionName.Text = "Emplacement " .. tostring(slotIndex)
	descriptionCategory.Text = "Emplacement accessible"
	descriptionText.Text = "Cet emplacement est vide."
	descriptionStack.Text = ""
	updateBackpackEquipmentView()
end

local function createSlot(parent, slotIndex, isHotbar)
	local button = Instance.new("TextButton")

	button.Name = "Slot_" .. slotIndex
	button.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
	button.BackgroundColor3 = HUD_BACKGROUND_COLOR
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Active = true
	button.Text = ""
	button:SetAttribute("InventorySlotIndex", slotIndex)
	button:SetAttribute(
		"InventorySlotView",
		isHotbar and "Hotbar" or "Inventory"
	)
	button.Parent = parent

	createCorner(button, 7)

	local stroke = createStroke(
		button,
		SLOT_STROKE_COLOR,
		1,
		0.15
	)

	local slotNumber = createTextLabel(
		button,
		"SlotNumber",
		isHotbar and (hotbarLabels[slotIndex] or tostring(slotIndex)) or tostring(slotIndex)
	)

	slotNumber.Position = UDim2.fromOffset(3, 2)
	slotNumber.Size = UDim2.fromOffset(18, 16)
	slotNumber.TextXAlignment = Enum.TextXAlignment.Left
	slotNumber.TextYAlignment = Enum.TextYAlignment.Top
	slotNumber.TextColor3 = SLOT_TEXT_COLOR
	slotNumber.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	slotNumber.TextStrokeTransparency = isHotbar and 0.2 or 1
	slotNumber.TextSize = 11
	slotNumber.Font = Enum.Font.GothamBold
	slotNumber.ZIndex = 4

	local icon = Instance.new("ImageLabel")

	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.43)
	icon.Size = UDim2.fromOffset(48, 48)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.Image = ""
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = button

	local fallbackIcon = createTextLabel(button, "FallbackIcon", "")

	fallbackIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	fallbackIcon.Position = UDim2.fromScale(0.5, 0.43)
	fallbackIcon.Size = UDim2.fromOffset(42, 42)
	fallbackIcon.TextSize = 30
	fallbackIcon.Font = Enum.Font.GothamBold
	fallbackIcon.TextColor3 = INVENTORY_TEXT_COLOR

	local quantity = createTextLabel(button, "Quantity", "")

	quantity.AnchorPoint = Vector2.new(1, 1)
	quantity.Position = UDim2.new(1, -6, 1, -5)
	quantity.Size = UDim2.fromOffset(45, 20)
	quantity.TextXAlignment = Enum.TextXAlignment.Right
	quantity.TextYAlignment = Enum.TextYAlignment.Bottom
	quantity.TextSize = 13
	quantity.Font = Enum.Font.GothamBold
	quantity.TextColor3 = SLOT_TEXT_COLOR

	local itemName = createTextLabel(button, "ItemName", "")

	itemName.AnchorPoint = Vector2.new(0.5, 1)
	itemName.Position = UDim2.new(0.5, 0, 1, -5)
	itemName.Size = UDim2.new(1, -14, 0, 18)
	itemName.TextSize = 10
	itemName.Font = Enum.Font.GothamMedium
	itemName.TextColor3 = INVENTORY_TEXT_COLOR
	itemName.TextTruncate = Enum.TextTruncate.AtEnd
	itemName.Visible = not isHotbar

	local lockOverlay = Instance.new("TextLabel")
	lockOverlay.Name = "BackpackLock"
	lockOverlay.Size = UDim2.fromScale(1, 1)
	lockOverlay.BackgroundColor3 = Color3.fromRGB(15, 17, 16)
	lockOverlay.BackgroundTransparency = 0.08
	lockOverlay.BorderSizePixel = 0
	lockOverlay.Text = "SAC\nREQUIS"
	lockOverlay.TextWrapped = true
	lockOverlay.TextColor3 = INVENTORY_TEXT_COLOR
	lockOverlay.TextSize = 10
	lockOverlay.Font = Enum.Font.GothamBold
	lockOverlay.ZIndex = 5
	lockOverlay.Visible = false
	lockOverlay.Parent = button
	createCorner(lockOverlay, 7)

	local selectedIndicator = Instance.new("Frame")

	selectedIndicator.Name = "SelectedIndicator"
	selectedIndicator.AnchorPoint = Vector2.new(0.5, 1)
	selectedIndicator.Position = UDim2.fromScale(0.5, 1)
	selectedIndicator.Size = UDim2.new(1, -12, 0, 2)
	selectedIndicator.BackgroundColor3 = SELECTION_COLOR
	selectedIndicator.BorderSizePixel = 0
	selectedIndicator.Visible = false
	selectedIndicator.Parent = button

	createCorner(selectedIndicator, 2)

	local slot = {
		Button = button,
		Stroke = stroke,
		Icon = icon,
		FallbackIcon = fallbackIcon,
		Quantity = quantity,
		ItemName = itemName,
		SelectedIndicator = selectedIndicator,
		SlotNumber = slotNumber,
		SlotIndex = slotIndex,
		IsHotbar = isHotbar,
		IsAccessible = true,
		LockOverlay = lockOverlay,
	}

	button.MouseEnter:Connect(function()
		if not slot.IsAccessible then
			return
		end
		-- On mémorise directement le slot survolé.
		-- Le drop ne dépend plus d'un calcul de coordonnées.
		hoveredDropSlot = slotIndex
		hoveredDropView = slot

		local slotData = getSlotData(slotIndex)

		if slotData then
			showDescription(slotIndex)
		end

		TweenService:Create(
			button,
			TweenInfo.new(0.1),
			{
				BackgroundColor3 = dragging
					and SLOT_DRAG_BACKGROUND_COLOR
					or SLOT_HOVER_BACKGROUND_COLOR,
			}
		):Play()
	end)

	button.MouseLeave:Connect(function()
		if hoveredDropView == slot then
			hoveredDropSlot = nil
			hoveredDropView = nil
		end

		TweenService:Create(
			button,
			TweenInfo.new(0.1),
			{
				BackgroundColor3 = slot.IsAccessible
					and HUD_BACKGROUND_COLOR
					or SLOT_LOCKED_BACKGROUND_COLOR,
			}
		):Play()
	end)

	return slot
end

local function createInterface()
	local previousGui = playerGui:FindFirstChild("InventoryHUD")

	if previousGui then
		previousGui:Destroy()
	end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "InventoryHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 20
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	dragGhost = Instance.new("Frame")
	dragGhost.Name = "DragGhost"
	dragGhost.AnchorPoint = Vector2.new(0.5, 0.5)
	dragGhost.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
	dragGhost.BackgroundColor3 = Color3.fromRGB(37, 40, 36)
	dragGhost.BackgroundTransparency = 0.08
	dragGhost.BorderSizePixel = 0
	dragGhost.Active = false
	dragGhost.Selectable = false
	dragGhost.Visible = false
	dragGhost.ZIndex = 100
	dragGhost.Parent = screenGui
	createCorner(dragGhost, 8)
	createStroke(dragGhost, Color3.fromRGB(205, 174, 74), 2, 0)

	dragGhostIcon = Instance.new("ImageLabel")
	dragGhostIcon.Name = "Icon"
	dragGhostIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	dragGhostIcon.Position = UDim2.fromScale(0.5, 0.45)
	dragGhostIcon.Size = UDim2.fromOffset(52, 52)
	dragGhostIcon.BackgroundTransparency = 1
	dragGhostIcon.Image = ""
	dragGhostIcon.ScaleType = Enum.ScaleType.Fit
	dragGhostIcon.ZIndex = 101
	dragGhostIcon.Parent = dragGhost

	dragGhostFallback = createTextLabel(dragGhost, "FallbackIcon", "")
	dragGhostFallback.AnchorPoint = Vector2.new(0.5, 0.5)
	dragGhostFallback.Position = UDim2.fromScale(0.5, 0.45)
	dragGhostFallback.Size = UDim2.fromOffset(48, 48)
	dragGhostFallback.TextSize = 31
	dragGhostFallback.Font = Enum.Font.GothamBold
	dragGhostFallback.ZIndex = 101

	dragGhostQuantity = createTextLabel(dragGhost, "Quantity", "")
	dragGhostQuantity.AnchorPoint = Vector2.new(1, 1)
	dragGhostQuantity.Position = UDim2.new(1, -7, 1, -6)
	dragGhostQuantity.Size = UDim2.fromOffset(48, 20)
	dragGhostQuantity.TextXAlignment = Enum.TextXAlignment.Right
	dragGhostQuantity.TextYAlignment = Enum.TextYAlignment.Bottom
	dragGhostQuantity.TextSize = 14
	dragGhostQuantity.Font = Enum.Font.GothamBold
	dragGhostQuantity.ZIndex = 102

	local darkOverlay = Instance.new("TextButton")

	darkOverlay.Name = "DarkOverlay"
	darkOverlay.Size = UDim2.fromScale(1, 1)
	darkOverlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	darkOverlay.BackgroundTransparency = 0.45
	darkOverlay.BorderSizePixel = 0
	darkOverlay.Text = ""
	darkOverlay.Visible = false
	darkOverlay.AutoButtonColor = false
	darkOverlay.Parent = screenGui

	inventoryWindow = Instance.new("Frame")

	inventoryWindow.Name = "InventoryWindow"
	inventoryWindow.AnchorPoint = Vector2.new(0.5, 0.5)
	inventoryWindow.Position = UDim2.fromScale(0.5, 0.47)
	inventoryWindow.Size = UDim2.fromOffset(720, 490)
	inventoryWindow.BackgroundColor3 = Color3.fromRGB(22, 24, 22)
	inventoryWindow.BorderSizePixel = 0
	inventoryWindow.Visible = false
	inventoryWindow.Parent = screenGui

	createCorner(inventoryWindow, 10)
	createStroke(
		inventoryWindow,
		Color3.fromRGB(83, 86, 78),
		1,
		0.1
	)

	local title = createTextLabel(
		inventoryWindow,
		"Title",
		"INVENTAIRE"
	)

	title.Position = UDim2.fromOffset(24, 15)
	title.Size = UDim2.new(1, -100, 0, 36)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Font = Enum.Font.GothamBold
	title.TextSize = 23
	title.TextColor3 = INVENTORY_TEXT_COLOR

	inventorySubtitle = createTextLabel(
		inventoryWindow,
		"Subtitle",
		"10 EMPLACEMENTS DE BASE • SAC À DOS VERROUILLÉ (+15)"
	)

	inventorySubtitle.Position = UDim2.fromOffset(26, 47)
	inventorySubtitle.Size = UDim2.new(1, -100, 0, 18)
	inventorySubtitle.TextXAlignment = Enum.TextXAlignment.Left
	inventorySubtitle.Font = Enum.Font.GothamMedium
	inventorySubtitle.TextSize = 11
	inventorySubtitle.TextColor3 = INVENTORY_TEXT_COLOR

	local closeButton = Instance.new("TextButton")

	closeButton.Name = "CloseButton"
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -18, 0, 17)
	closeButton.Size = UDim2.fromOffset(34, 34)
	closeButton.BackgroundColor3 = Color3.fromRGB(42, 44, 41)
	closeButton.BorderSizePixel = 0
	closeButton.Text = "×"
	closeButton.TextColor3 = INVENTORY_TEXT_COLOR
	closeButton.TextSize = 24
	closeButton.Font = Enum.Font.GothamMedium
	closeButton.Parent = inventoryWindow

	createCorner(closeButton, 7)

	local gridContainer = Instance.new("Frame")

	gridContainer.Name = "GridContainer"
	gridContainer.Position = UDim2.fromOffset(24, 84)
	gridContainer.Size = UDim2.fromOffset(484, 366)
	gridContainer.BackgroundColor3 = Color3.fromRGB(17, 19, 17)
	gridContainer.BorderSizePixel = 0
	gridContainer.Parent = inventoryWindow

	createCorner(gridContainer, 8)
	createStroke(
		gridContainer,
		Color3.fromRGB(58, 61, 55),
		1,
		0.25
	)

	createPadding(
		gridContainer,
		11,
		11,
		11,
		11
	)

	inventoryGrid = Instance.new("Frame")

	inventoryGrid.Name = "InventoryGrid"
	inventoryGrid.Size = UDim2.fromScale(1, 1)
	inventoryGrid.BackgroundTransparency = 1
	inventoryGrid.Parent = gridContainer

	local gridLayout = Instance.new("UIGridLayout")

	gridLayout.CellSize = UDim2.fromOffset(
		SLOT_SIZE,
		SLOT_SIZE
	)

	gridLayout.CellPadding = UDim2.fromOffset(
		SLOT_PADDING,
		SLOT_PADDING
	)

	gridLayout.FillDirectionMaxCells = INVENTORY_COLUMNS
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = inventoryGrid

	descriptionFrame = Instance.new("Frame")

	descriptionFrame.Name = "DescriptionFrame"
	descriptionFrame.Position = UDim2.fromOffset(526, 84)
	descriptionFrame.Size = UDim2.fromOffset(170, 366)
	descriptionFrame.BackgroundColor3 = Color3.fromRGB(28, 30, 27)
	descriptionFrame.BorderSizePixel = 0
	descriptionFrame.Parent = inventoryWindow

	createCorner(descriptionFrame, 8)
	createStroke(
		descriptionFrame,
		Color3.fromRGB(65, 68, 61),
		1,
		0.2
	)

	createPadding(
		descriptionFrame,
		15,
		15,
		15,
		15
	)

	descriptionName = createTextLabel(
		descriptionFrame,
		"ItemName",
		"Aucun objet sélectionné"
	)

	descriptionName.Size = UDim2.new(1, 0, 0, 48)
	descriptionName.TextWrapped = true
	descriptionName.TextXAlignment = Enum.TextXAlignment.Left
	descriptionName.TextYAlignment = Enum.TextYAlignment.Top
	descriptionName.Font = Enum.Font.GothamBold
	descriptionName.TextSize = 17
	descriptionName.TextColor3 = INVENTORY_TEXT_COLOR

	descriptionCategory = createTextLabel(
		descriptionFrame,
		"Category",
		""
	)

	descriptionCategory.Position = UDim2.fromOffset(0, 55)
	descriptionCategory.Size = UDim2.new(1, 0, 0, 20)
	descriptionCategory.TextXAlignment = Enum.TextXAlignment.Left
	descriptionCategory.Font = Enum.Font.GothamBold
	descriptionCategory.TextSize = 11
	descriptionCategory.TextColor3 = INVENTORY_TEXT_COLOR

	descriptionText = createTextLabel(
		descriptionFrame,
		"Description",
		"Sélectionne un objet pour afficher sa description."
	)

	descriptionText.Position = UDim2.fromOffset(0, 88)
	descriptionText.Size = UDim2.new(1, 0, 0, 82)
	descriptionText.TextWrapped = true
	descriptionText.TextXAlignment = Enum.TextXAlignment.Left
	descriptionText.TextYAlignment = Enum.TextYAlignment.Top
	descriptionText.Font = Enum.Font.Gotham
	descriptionText.TextSize = 13
	descriptionText.TextColor3 = INVENTORY_TEXT_COLOR

	backpackEquipmentStatus = createTextLabel(
		descriptionFrame,
		"BackEquipmentStatus",
		"ÉQUIPEMENT — DOS"
	)
	backpackEquipmentStatus.Position = UDim2.fromOffset(0, 178)
	backpackEquipmentStatus.Size = UDim2.new(1, 0, 0, 16)
	backpackEquipmentStatus.TextXAlignment = Enum.TextXAlignment.Left
	backpackEquipmentStatus.Font = Enum.Font.GothamBold
	backpackEquipmentStatus.TextSize = 10
	backpackEquipmentStatus.TextColor3 = INVENTORY_TEXT_COLOR

	backpackEquipmentButton = Instance.new("TextButton")
	backpackEquipmentButton.Name = "BackEquipmentSlot"
	backpackEquipmentButton.Position = UDim2.fromOffset(0, 200)
	backpackEquipmentButton.Size = UDim2.new(1, 0, 0, 52)
	backpackEquipmentButton.BackgroundColor3 = Color3.fromRGB(43, 46, 42)
	backpackEquipmentButton.BorderSizePixel = 0
	backpackEquipmentButton.AutoButtonColor = false
	backpackEquipmentButton.Active = false
	backpackEquipmentButton.Text = "DOS : VIDE\nAUCUN SAC"
	backpackEquipmentButton.TextWrapped = true
	backpackEquipmentButton.TextColor3 = INVENTORY_TEXT_COLOR
	backpackEquipmentButton.TextSize = 10
	backpackEquipmentButton.Font = Enum.Font.GothamBold
	backpackEquipmentButton.Parent = descriptionFrame
	createCorner(backpackEquipmentButton, 7)
	createStroke(
		backpackEquipmentButton,
		Color3.fromRGB(74, 77, 69),
		1,
		0.15
	)

	backpackEquipmentHint = createTextLabel(
		descriptionFrame,
		"BackEquipmentHint",
		"Fabrique un sac à dos pour débloquer 15 emplacements."
	)
	backpackEquipmentHint.Position = UDim2.fromOffset(0, 258)
	backpackEquipmentHint.Size = UDim2.new(1, 0, 0, 42)
	backpackEquipmentHint.TextWrapped = true
	backpackEquipmentHint.TextXAlignment = Enum.TextXAlignment.Left
	backpackEquipmentHint.TextYAlignment = Enum.TextYAlignment.Top
	backpackEquipmentHint.Font = Enum.Font.Gotham
	backpackEquipmentHint.TextSize = 9
	backpackEquipmentHint.TextColor3 = INVENTORY_TEXT_COLOR

	descriptionStack = createTextLabel(
		descriptionFrame,
		"StackInformation",
		""
	)

	descriptionStack.AnchorPoint = Vector2.new(0, 1)
	descriptionStack.Position = UDim2.fromScale(0, 1)
	descriptionStack.Size = UDim2.new(1, 0, 0, 30)
	descriptionStack.TextWrapped = true
	descriptionStack.TextXAlignment = Enum.TextXAlignment.Left
	descriptionStack.TextYAlignment = Enum.TextYAlignment.Bottom
	descriptionStack.Font = Enum.Font.GothamMedium
	descriptionStack.TextSize = 11
	descriptionStack.TextColor3 = INVENTORY_TEXT_COLOR

	backpackEquipmentButton.Activated:Connect(function()
		if equipmentRequestPending or not currentInventory then
			return
		end

		if currentInventory.BackpackEquipped == true then
			InventoryController:RequestBackpackEquipment(false)
		elseif descriptionSlotIndex
			and isBackpackSlot(descriptionSlotIndex)
		then
			InventoryController:RequestBackpackEquipment(
				true,
				descriptionSlotIndex
			)
		end
	end)

	hotbarFrame = Instance.new("Frame")

	hotbarFrame.Name = "Hotbar"
	hotbarFrame.AnchorPoint = Vector2.new(0.5, 1)
	hotbarFrame.Position = UDim2.new(0.5, 0, 1, -24)
	hotbarFrame.Size = UDim2.fromOffset(
		(HOTBAR_SLOT_COUNT * SLOT_SIZE)
			+ ((HOTBAR_SLOT_COUNT - 1) * SLOT_PADDING)
			+ 20,
		SLOT_SIZE + 20
	)

	hotbarFrame.BackgroundColor3 = HUD_BACKGROUND_COLOR
	hotbarFrame.BackgroundTransparency = 0
	hotbarFrame.BorderSizePixel = 0
	hotbarFrame.Parent = screenGui

	createCorner(hotbarFrame, 10)
	createStroke(
		hotbarFrame,
		SLOT_STROKE_COLOR,
		1,
		0.15
	)

	createPadding(
		hotbarFrame,
		10,
		10,
		10,
		10
	)

	local hotbarLayout = Instance.new("UIListLayout")

	hotbarLayout.FillDirection = Enum.FillDirection.Horizontal
	hotbarLayout.HorizontalAlignment =
		Enum.HorizontalAlignment.Center

	hotbarLayout.VerticalAlignment =
		Enum.VerticalAlignment.Center

	hotbarLayout.Padding = UDim.new(0, SLOT_PADDING)
	hotbarLayout.SortOrder = Enum.SortOrder.LayoutOrder
	hotbarLayout.Parent = hotbarFrame

	for slotIndex = 1, INVENTORY_SLOT_COUNT do
		local slot = createSlot(
			inventoryGrid,
			slotIndex,
			false
		)

		slot.Button.LayoutOrder = slotIndex
		inventorySlots[slotIndex] = slot
	end

	for slotIndex = 1, HOTBAR_SLOT_COUNT do
		local slot = createSlot(
			hotbarFrame,
			slotIndex,
			true
		)

		slot.Button.LayoutOrder = slotIndex
		hotbarSlots[slotIndex] = slot
	end

	closeButton.Activated:Connect(function()
		InventoryController:SetInventoryOpen(false)
	end)

	darkOverlay.Activated:Connect(function()
		InventoryController:SetInventoryOpen(false)
	end)

	clearDescription()

	return darkOverlay
end

local darkOverlayReference

local function resetDragHighlights()
	for _, slot in pairs(inventorySlots) do
		if slot and slot.Button then
			slot.Button.BackgroundColor3 = slot.IsAccessible
				and HUD_BACKGROUND_COLOR
				or SLOT_LOCKED_BACKGROUND_COLOR
		end
	end

	for _, slot in pairs(hotbarSlots) do
		if slot and slot.Button then
			slot.Button.BackgroundColor3 = HUD_BACKGROUND_COLOR
		end
	end
end

local function hideDragGhost()
	if dragGhost then
		dragGhost.Visible = false
	end

	resetDragHighlights()
	dragging = false
	dragSourceSlot = nil
	pressedSlot = nil
	pressedView = nil
	pressPosition = nil
end

local function showDragGhost(slotIndex, mousePosition)
	local slotData = getSlotData(slotIndex)

	if not slotData or not dragGhost then
		return false
	end

	local itemData = getItemData(slotData.ItemId)
	local iconAsset = itemData and itemData.Icon or ""
	local hasImageIcon = type(iconAsset) == "string"
		and iconAsset ~= ""
		and iconAsset ~= "rbxassetid://0"

	dragGhostIcon.Image = hasImageIcon and iconAsset or ""
	dragGhostIcon.Visible = hasImageIcon
	dragGhostFallback.Text = hasImageIcon and "" or getItemSymbol(slotData.ItemId)
	dragGhostFallback.Visible = not hasImageIcon
	dragGhostQuantity.Text = "x" .. tostring(slotData.Quantity or 0)
	dragGhost.Position = UDim2.fromOffset(mousePosition.X, mousePosition.Y)
	dragGhost.Visible = true

	return true
end

local function beginDrag(mousePosition)
	if dragging
		or not pressedSlot
		or (pressedView and not pressedView.IsAccessible)
		or not getSlotData(pressedSlot)
	then
		return
	end

	dragging = showDragGhost(pressedSlot, mousePosition)

	if not dragging then
		return
	end

	dragSourceSlot = pressedSlot
end

local function moveDrag(mousePosition)
	if not pressedSlot or not pressPosition then
		return
	end

	if not dragging then
		local distance = (mousePosition - pressPosition).Magnitude

		if distance < DRAG_THRESHOLD then
			return
		end

		beginDrag(mousePosition)
	end

	if dragging then
		dragGhost.Position = UDim2.fromOffset(mousePosition.X, mousePosition.Y)
	end
end

local function finishDrag(_mousePosition)
	if not pressedSlot then
		return
	end

	local sourceSlot = dragSourceSlot or pressedSlot
	local sourceView = pressedView
	local wasDragging = dragging
	local targetSlot = hoveredDropSlot

	print(
		"[InventoryController] Drop :",
		"source =",
		sourceSlot,
		"cible =",
		targetSlot
	)

	hideDragGhost()

	if wasDragging then
		if targetSlot and targetSlot ~= sourceSlot then
			print(
				"[InventoryController] Envoi MoveInventoryItem :",
				sourceSlot,
				"->",
				targetSlot
			)

			MoveInventoryItem:FireServer(
				sourceSlot,
				targetSlot
			)

			clearDescription()
		elseif targetSlot == sourceSlot then
			showDescription(sourceSlot)
		else
			warn(
				"[InventoryController] Aucun slot ciblé au drop"
			)
		end

		hoveredDropSlot = nil
		hoveredDropView = nil

		return
	end

	if sourceView and sourceView.IsHotbar then
		InventoryController:SelectHotbarSlot(sourceSlot)

		if inventoryOpen then
			showDescription(sourceSlot)
		end
	elseif inventoryOpen and getSlotData(sourceSlot) then
		showDescription(sourceSlot)
	else
		clearDescription()
	end

	hoveredDropSlot = nil
	hoveredDropView = nil
end

local function updateSlotVisual(slot, slotData, isAccessible)
	if not slot then
		return
	end

	slot.IsAccessible = isAccessible ~= false
	slot.Button.Active = slot.IsAccessible
	slot.LockOverlay.Visible = not slot.IsAccessible
	if not slot.IsAccessible then
		slot.Icon.Image = ""
		slot.Icon.Visible = false
		slot.FallbackIcon.Text = ""
		slot.FallbackIcon.Visible = false
		slot.Quantity.Text = ""
		slot.ItemName.Text = ""
		slot.Button.BackgroundColor3 = SLOT_LOCKED_BACKGROUND_COLOR
		slot.Stroke.Color = SLOT_LOCKED_STROKE_COLOR
		slot.Stroke.Thickness = 1
		return
	end
	slot.LockOverlay.Visible = false
	slot.Button.BackgroundColor3 = HUD_BACKGROUND_COLOR

	if not slotData then
		slot.Icon.Image = ""
		slot.Icon.Visible = false
		slot.FallbackIcon.Text = ""
		slot.FallbackIcon.Visible = false
		slot.Quantity.Text = ""
		slot.ItemName.Text = ""

		slot.Stroke.Color = SLOT_STROKE_COLOR
		slot.Stroke.Thickness = 1

		return
	end

	local itemData = getItemData(slotData.ItemId)
	local iconAsset = ""

	if itemData and type(itemData.Icon) == "string" then
		iconAsset = itemData.Icon
	end

	local hasImageIcon =
		iconAsset ~= ""
		and iconAsset ~= "rbxassetid://0"

	if hasImageIcon then
		slot.Icon.Image = iconAsset
		slot.Icon.Visible = true
		slot.FallbackIcon.Text = ""
		slot.FallbackIcon.Visible = false
	else
		slot.Icon.Image = ""
		slot.Icon.Visible = false
		slot.FallbackIcon.Text = getItemSymbol(slotData.ItemId)
		slot.FallbackIcon.Visible = true
	end

	slot.Quantity.Text = "x" .. tostring(
		slotData.Quantity or 0
	)

	if itemData then
		slot.ItemName.Text =
			itemData.DisplayName
			or slotData.ItemId
	else
		slot.ItemName.Text = slotData.ItemId
	end

	slot.Stroke.Color = SLOT_STROKE_COLOR
	slot.Stroke.Thickness = 1
end

function InventoryController:UpdateInterface()
	if not currentInventory then
		return
	end

	local selectedSlot =
		currentInventory.SelectedSlot
		or 1
	local isBackpackEquipped = currentInventory.BackpackEquipped == true
	local hasBackpack = isBackpackEquipped
		or currentInventory.HasBackpack == true
	local occupiedSlots = 0
	if not isBackpackEquipped
		and pressedSlot
		and pressedSlot > BASE_SLOT_COUNT
	then
		hideDragGhost()
	end

	for slotIndex = 1, INVENTORY_SLOT_COUNT do
		local slotData = getSlotData(slotIndex)
		local isAccessible = slotIndex <= BASE_SLOT_COUNT
			or isBackpackEquipped
		local inventorySlot = inventorySlots[slotIndex]

		if inventorySlot and slotIndex > BASE_SLOT_COUNT then
			inventorySlot.LockOverlay.Text = hasBackpack
				and "SAC\nÀ ÉQUIPER"
				or "SAC\nREQUIS"
		end

		if isAccessible and slotData then
			occupiedSlots += 1
		end

		updateSlotVisual(
			inventorySlot,
			slotData,
			isAccessible
		)
	end
	updateInventorySelectionIndicators()

	local activeSlots = isBackpackEquipped
		and INVENTORY_SLOT_COUNT
		or BASE_SLOT_COUNT
	if inventorySubtitle then
		if isBackpackEquipped then
			inventorySubtitle.Text = string.format(
				"%d/%d EMPLACEMENTS • SAC À DOS ÉQUIPÉ (+%d)",
				occupiedSlots,
				activeSlots,
				BACKPACK_SLOT_COUNT
			)
		elseif hasBackpack then
			inventorySubtitle.Text = string.format(
				"%d/%d EMPLACEMENTS • SAC DISPONIBLE — CLIC DROIT POUR ÉQUIPER",
				occupiedSlots,
				activeSlots
			)
		else
			inventorySubtitle.Text = string.format(
				"%d/%d EMPLACEMENTS • FABRIQUE UN SAC À DOS (+%d)",
				occupiedSlots,
				activeSlots,
				BACKPACK_SLOT_COUNT
			)
		end
	end

	for slotIndex = 1, HOTBAR_SLOT_COUNT do
		local slotData = getSlotData(slotIndex)
		local hotbarSlot = hotbarSlots[slotIndex]

		updateSlotVisual(hotbarSlot, slotData, true)

		local isSelected = slotIndex == selectedSlot

		hotbarSlot.SelectedIndicator.Visible =
			isSelected

		if isSelected then
			hotbarSlot.Stroke.Color =
				SELECTION_COLOR

			hotbarSlot.Stroke.Thickness = 2
		else
			hotbarSlot.Stroke.Color =
				SLOT_STROKE_COLOR

			hotbarSlot.Stroke.Thickness = 1
		end
	end

	if inventoryOpen and wheelInventorySlotIndex then
		showWheelInventorySelection(wheelInventorySlotIndex)
	elseif descriptionSlotIndex and getSlotData(descriptionSlotIndex) then
		showDescription(descriptionSlotIndex)
	elseif descriptionSlotIndex then
		clearDescription()
	else
		updateBackpackEquipmentView()
	end

end

function InventoryController:SetInventoryOpen(isOpen)
	local shouldOpen = isOpen == true
	if shouldOpen and isAnotherMenuOpen() then
		return
	end
	inventoryOpen = shouldOpen

	print(
		"[InventoryController] SetInventoryOpen :",
		inventoryOpen
	)

	if not inventoryWindow then
		warn(
			"[InventoryController] inventoryWindow est introuvable"
		)

		return
	end

	if not darkOverlayReference then
		warn(
			"[InventoryController] darkOverlayReference est introuvable"
		)

		return
	end

	inventoryWindow.Visible = inventoryOpen
	darkOverlayReference.Visible = inventoryOpen

	if inventoryOpen then
		UserInputService.MouseIconEnabled = true
		self:RequestInventory()

		print(
			"[InventoryController] Fenêtre visible :",
			inventoryWindow.Visible
		)
	else
		wheelInventorySlotIndex = nil
		updateInventorySelectionIndicators()
		hideDragGhost()
		clearDescription()
		self:UpdateInterface()

		print("[InventoryController] Inventaire fermé")
	end
end

function InventoryController:ToggleInventory()
	self:SetInventoryOpen(not inventoryOpen)
end

function InventoryController:SelectHotbarSlot(slotIndex)
	if type(slotIndex) ~= "number" then
		return
	end

	if slotIndex < 1 or slotIndex > HOTBAR_SLOT_COUNT then
		return
	end

	-- Le sac est un équipement de dos, pas un outil à tenir dans la main.
	-- Un clic (ou la touche de hotbar correspondante) l'équipe directement.
	if isBackpackSlot(slotIndex) then
		if inventoryOpen then
			showDescription(slotIndex)
		end

		self:RequestBackpackEquipment(true, slotIndex)
		return
	end

	print(
		"[InventoryController] Slot hotbar sélectionné :",
		slotIndex
	)

	if currentInventory then
		currentInventory.SelectedSlot = slotIndex
		self:UpdateInterface()
	end

	SelectInventorySlot:FireServer(slotIndex)
end

function InventoryController:RequestBackpackEquipment(
	shouldEquip,
	slotIndex
)
	if equipmentRequestPending then
		return
	end

	if not currentInventory then
		showEquipmentFeedback("Inventaire indisponible.", true)
		return
	end

	shouldEquip = shouldEquip == true

	if shouldEquip then
		if currentInventory.BackpackEquipped == true then
			showEquipmentFeedback("Le sac à dos est déjà équipé.", true)
			return
		end

		if type(slotIndex) ~= "number"
			or slotIndex ~= math.floor(slotIndex)
			or slotIndex < 1
			or slotIndex > BASE_SLOT_COUNT
			or not isBackpackSlot(slotIndex)
		then
			showEquipmentFeedback(
				"Sélectionne le sac dans un emplacement de base.",
				true
			)
			return
		end
	elseif currentInventory.BackpackEquipped ~= true then
		showEquipmentFeedback("Aucun sac à dos n'est équipé.", true)
		return
	end

	equipmentRequestPending = true
	equipmentFeedbackToken += 1
	equipmentFeedbackMessage = nil
	updateBackpackEquipmentView()

	task.spawn(function()
		local callSucceeded, requestSucceeded, reason = pcall(function()
			return SetBackpackEquippedRemote:InvokeServer(
				shouldEquip,
				shouldEquip and slotIndex or nil
			)
		end)

		equipmentRequestPending = false

		if not callSucceeded then
			showEquipmentFeedback(
				"Impossible de contacter le serveur.",
				true
			)
			warn(
				"[InventoryController] SetBackpackEquipped a échoué :",
				requestSucceeded
			)
			return
		end

		self:RequestInventory()

		if requestSucceeded ~= true then
			showEquipmentFeedback(
				reason or "Impossible de modifier l'équipement.",
				true
			)
			return
		end

		clearDescription()
		showEquipmentFeedback(
			reason
				or (shouldEquip
					and "Sac à dos équipé : 15 emplacements débloqués."
					or "Sac à dos retiré et rangé dans l'inventaire."),
			false
		)
	end)
end

function InventoryController:ConnectSlotButtons()
	local function connectSlot(slotIndex, slot)
		slot.Button.InputBegan:Connect(function(input)
			local isPrimaryInput =
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch

			if not isPrimaryInput then
				return
			end
			if not slot.IsAccessible then
				return
			end

			if not slot.IsHotbar and not inventoryOpen then
				return
			end

			pressedSlot = slotIndex
			pressedView = slot
			pressPosition = getPointerPosition()
			dragging = false
			dragSourceSlot = nil
		end)

		slot.Button.MouseButton2Click:Connect(function()
			if not slot.IsAccessible then
				return
			end

			if isBackpackSlot(slotIndex) then
				self:RequestBackpackEquipment(true, slotIndex)
				return
			end

			if not slot.IsHotbar
				and type(self.HandleSplitSlotClick) == "function"
			then
				self:HandleSplitSlotClick(slotIndex)
			end
		end)
	end

	for slotIndex, slot in pairs(inventorySlots) do
		connectSlot(slotIndex, slot)
	end

	for slotIndex, slot in pairs(hotbarSlots) do
		connectSlot(slotIndex, slot)
	end

	UserInputService.InputChanged:Connect(function(input)
		local isPointerMovement =
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch

		if not isPointerMovement or not pressedSlot then
			return
		end

		moveDrag(getPointerPosition())
	end)

	UserInputService.InputEnded:Connect(function(input)
		local isPrimaryInput =
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch

		if not isPrimaryInput or not pressedSlot then
			return
		end

		finishDrag(getPointerPosition())
	end)
end

function InventoryController:RequestInventory()
	local success, inventoryData = pcall(function()
		return GetInventory:InvokeServer()
	end)

	if not success then
		warn(
			"[InventoryController] Impossible de récupérer l'inventaire :",
			inventoryData
		)

		return false
	end

	if type(inventoryData) ~= "table" then
		return false
	end

	currentInventory = inventoryData
	self:UpdateInterface()

	return true
end

function InventoryController:WaitForInventory()
	task.spawn(function()
		for _ = 1, 30 do
			if self:RequestInventory() then
				print(
					"[InventoryController] Inventaire reçu"
				)

				return
			end

			task.wait(0.25)
		end

		warn(
			"[InventoryController] L'inventaire n'a pas pu être chargé."
		)
	end)
end

function InventoryController:HandleHotbarAction(
	_actionName,
	inputState,
	inputObject
)
	if inputState ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end

	local slotIndex = keyCodes[inputObject.KeyCode]

	if not slotIndex then
		return Enum.ContextActionResult.Pass
	end

	self:SelectHotbarSlot(slotIndex)

	return Enum.ContextActionResult.Sink
end

function InventoryController:HandleMouseWheel(inputState, input)
	if isAnotherMenuOpen() then
		return Enum.ContextActionResult.Pass
	end
	if not input
		or input.UserInputType ~= Enum.UserInputType.MouseWheel
		or not currentInventory
		or UserInputService:GetFocusedTextBox()
	then
		return Enum.ContextActionResult.Pass
	end
	if inputState ~= Enum.UserInputState.Change then
		return Enum.ContextActionResult.Sink
	end
	if dragging or pressedSlot then
		return Enum.ContextActionResult.Sink
	end

	local wheelDelta = input.Position.Z
	if wheelDelta == 0 then
		return Enum.ContextActionResult.Sink
	end
	local direction = wheelDelta > 0 and 1 or -1

	if inventoryOpen then
		local slotCount = getAccessibleInventorySlotCount()
		if slotCount <= 0 then
			return Enum.ContextActionResult.Sink
		end

		local currentSlot = wheelInventorySlotIndex
			or descriptionSlotIndex
			or tonumber(currentInventory.SelectedSlot)
		if not currentSlot then
			currentSlot = direction > 0 and 0 or 1
		else
			currentSlot = math.clamp(
				math.floor(currentSlot),
				1,
				slotCount
			)
		end

		for _ = 1, slotCount do
			local nextSlot = ((currentSlot - 1 + direction) % slotCount) + 1
			local slot = inventorySlots[nextSlot]
			currentSlot = nextSlot
			if slot and slot.IsAccessible then
				showWheelInventorySelection(nextSlot)
				return Enum.ContextActionResult.Sink
			end
		end
		return Enum.ContextActionResult.Sink
	end

	local hotbarSlotCount = getHotbarSlotCount()
	if hotbarSlotCount <= 0 then
		return Enum.ContextActionResult.Sink
	end

	local currentSlot = tonumber(currentInventory.SelectedSlot) or 1
	currentSlot = math.clamp(
		math.floor(currentSlot),
		1,
		hotbarSlotCount
	)
	local nextSlot = ((currentSlot - 1 + direction) % hotbarSlotCount) + 1
	self:SelectHotbarSlot(nextSlot)
	return Enum.ContextActionResult.Sink
end

function InventoryController:BindInputs()
	ContextActionService:UnbindAction(ACTION_NAME)
	ContextActionService:UnbindAction(WHEEL_ACTION_NAME)
	ContextActionService:UnbindAction("VOIDFALL_ToggleInventory")

	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		function(_actionName, inputState, inputObject)
			if inputState ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end

			local slotIndex = keyCodes[inputObject.KeyCode]

			if not slotIndex then
				return Enum.ContextActionResult.Pass
			end

			print(
				"[InventoryController] Sélection hotbar :",
				slotIndex
			)

			self:SelectHotbarSlot(slotIndex)

			return Enum.ContextActionResult.Sink
		end,
		false,
		ACTION_PRIORITY,
		Enum.KeyCode.One,
		Enum.KeyCode.Two,
		Enum.KeyCode.Three,
		Enum.KeyCode.Four,
		Enum.KeyCode.Five,
		Enum.KeyCode.Six
	)

	ContextActionService:BindActionAtPriority(
		WHEEL_ACTION_NAME,
		function(_actionName, inputState, inputObject)
			return self:HandleMouseWheel(inputState, inputObject)
		end,
		false,
		ACTION_PRIORITY,
		Enum.UserInputType.MouseWheel
	)

	UserInputService.InputBegan:Connect(function(input, _gameProcessedEvent)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		print(
			"[InventoryController] Clavier :",
			input.KeyCode.Name
		)

		local isInventoryKey = input.KeyCode == Enum.KeyCode.F

		if not isInventoryKey then
			return
		end

		if UserInputService:GetFocusedTextBox() then
			print(
				"[InventoryController] Touche inventaire bloquée par une zone de texte"
			)

			return
		end

		print("[InventoryController] Basculement de l'inventaire")

		self:ToggleInventory()
	end)

	print("[InventoryController] Contrôles liés")
end

function InventoryController:Init()
	table.clear(inventorySlots)
	table.clear(hotbarSlots)

	darkOverlayReference = createInterface()

	self:ConnectSlotButtons()

	print("[InventoryController] Initialisé")
end

function InventoryController:Start()
	InventoryUpdated.OnClientEvent:Connect(
		function(inventoryData)
			if type(inventoryData) ~= "table" then
				return
			end

			currentInventory = inventoryData
			self:UpdateInterface()
		end
	)

	self:BindInputs()
	self:WaitForInventory()

	print("[InventoryController] Démarré")
end

return InventoryController
