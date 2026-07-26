local Players = game:GetService("Players")

local InventoryController = {}

local player = Players.LocalPlayer

local initialized = false
local started = false

local slots = {}

local CONSUMABLES = {
	{
		ItemId = "Berries",
		DisplayName = "Baies",
		KeyText = "1",
		AttributeName = "Inventory_Berries",
		IconText = "🍒",
	},

	{
		ItemId = "WaterBottle",
		DisplayName = "Eau",
		KeyText = "2",
		AttributeName = "Inventory_WaterBottle",
		IconText = "💧",
	},

	{
		ItemId = "CookedMeat",
		DisplayName = "Viande",
		KeyText = "3",
		AttributeName = "Inventory_CookedMeat",
		IconText = "🥩",
	},
}

local function createCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent

	return corner
end

local function createStroke(parent)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(115, 115, 115)
	stroke.Transparency = 0.35
	stroke.Thickness = 1
	stroke.Parent = parent

	return stroke
end

local function createTextLabel(name, parent)
	local label = Instance.new("TextLabel")

	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0

	label.Font = Enum.Font.GothamMedium
	label.TextColor3 = Color3.fromRGB(240, 240, 240)
	label.TextScaled = false
	label.TextSize = 14

	label.Parent = parent

	return label
end

local function createSlot(consumable, parent)
	local slot = Instance.new("Frame")

	slot.Name = consumable.ItemId .. "Slot"

	slot.Size = UDim2.fromOffset(150, 72)

	slot.BackgroundColor3 = Color3.fromRGB(24, 27, 31)
	slot.BackgroundTransparency = 0.12
	slot.BorderSizePixel = 0

	slot.Parent = parent

	createCorner(slot, 8)
	createStroke(slot)

	local keyBackground = Instance.new("Frame")

	keyBackground.Name = "KeyBackground"

	keyBackground.AnchorPoint = Vector2.new(0, 0)
	keyBackground.Position = UDim2.fromOffset(7, 7)
	keyBackground.Size = UDim2.fromOffset(25, 25)

	keyBackground.BackgroundColor3 = Color3.fromRGB(54, 58, 65)
	keyBackground.BackgroundTransparency = 0.05
	keyBackground.BorderSizePixel = 0

	keyBackground.Parent = slot

	createCorner(keyBackground, 5)

	local keyLabel = createTextLabel(
		"KeyLabel",
		keyBackground
	)

	keyLabel.Size = UDim2.fromScale(1, 1)
	keyLabel.Text = consumable.KeyText
	keyLabel.TextSize = 13
	keyLabel.Font = Enum.Font.GothamBold

	local iconLabel = createTextLabel(
		"IconLabel",
		slot
	)

	iconLabel.AnchorPoint = Vector2.new(0, 0.5)
	iconLabel.Position = UDim2.new(0, 12, 0.5, 8)
	iconLabel.Size = UDim2.fromOffset(34, 34)

	iconLabel.Text = consumable.IconText
	iconLabel.TextSize = 24
	iconLabel.Font = Enum.Font.GothamBold

	local nameLabel = createTextLabel(
		"NameLabel",
		slot
	)

	nameLabel.Position = UDim2.fromOffset(48, 10)
	nameLabel.Size = UDim2.new(1, -58, 0, 23)

	nameLabel.Text = consumable.DisplayName
	nameLabel.TextSize = 14
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Font = Enum.Font.GothamMedium

	local quantityLabel = createTextLabel(
		"QuantityLabel",
		slot
	)

	quantityLabel.Position = UDim2.fromOffset(48, 36)
	quantityLabel.Size = UDim2.new(1, -58, 0, 24)

	quantityLabel.Text = "..."
	quantityLabel.TextSize = 18
	quantityLabel.TextXAlignment = Enum.TextXAlignment.Left
	quantityLabel.Font = Enum.Font.GothamBold

	slots[consumable.ItemId] = {
		Frame = slot,
		QuantityLabel = quantityLabel,
		IconLabel = iconLabel,
		NameLabel = nameLabel,
	}
end

local function createHUD()
	local playerGui = player:WaitForChild("PlayerGui")

	local oldHUD = playerGui:FindFirstChild(
		"ConsumablesHUD"
	)

	if oldHUD then
		oldHUD:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")

	screenGui.Name = "ConsumablesHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	screenGui.Parent = playerGui

	local mainFrame = Instance.new("Frame")

	mainFrame.Name = "ConsumablesFrame"

	mainFrame.AnchorPoint = Vector2.new(0.5, 1)
	mainFrame.Position = UDim2.new(
		0.5,
		0,
		1,
		-24
	)

	mainFrame.Size = UDim2.fromOffset(480, 82)

	mainFrame.BackgroundColor3 = Color3.fromRGB(
		12,
		14,
		17
	)

	mainFrame.BackgroundTransparency = 0.22
	mainFrame.BorderSizePixel = 0

	mainFrame.Parent = screenGui

	createCorner(mainFrame, 11)
	createStroke(mainFrame)

	local padding = Instance.new("UIPadding")

	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)

	padding.Parent = mainFrame

	local layout = Instance.new("UIListLayout")

	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment =
		Enum.HorizontalAlignment.Center

	layout.VerticalAlignment =
		Enum.VerticalAlignment.Center

	layout.Padding = UDim.new(0, 7)
	layout.SortOrder = Enum.SortOrder.LayoutOrder

	layout.Parent = mainFrame

	for index, consumable in ipairs(CONSUMABLES) do
		createSlot(consumable, mainFrame)

		slots[consumable.ItemId].Frame.LayoutOrder =
			index
	end
end

local function getQuantity(attributeName)
	local quantity = player:GetAttribute(
		attributeName
	)

	if type(quantity) ~= "number" then
		return 0
	end

	return math.max(
		0,
		math.floor(quantity)
	)
end

local function updateSlot(consumable)
	local slotData = slots[consumable.ItemId]

	if not slotData then
		return
	end

	local quantity = getQuantity(
		consumable.AttributeName
	)

	if quantity == nil then
		slotData.QuantityLabel.Text = "..."
		return
	end

	slotData.QuantityLabel.Text =
		"x" .. tostring(quantity)

	if quantity <= 0 then
		slotData.Frame.BackgroundTransparency = 0.42

		slotData.QuantityLabel.TextColor3 =
			Color3.fromRGB(140, 140, 140)

		slotData.NameLabel.TextColor3 =
			Color3.fromRGB(140, 140, 140)

		slotData.IconLabel.TextColor3 =
			Color3.fromRGB(120, 120, 120)
	else
		slotData.Frame.BackgroundTransparency = 0.12

		slotData.QuantityLabel.TextColor3 =
			Color3.fromRGB(255, 255, 255)

		slotData.NameLabel.TextColor3 =
			Color3.fromRGB(240, 240, 240)

		slotData.IconLabel.TextColor3 =
			Color3.fromRGB(220, 220, 220)
	end
end

function InventoryController:UpdateAll()
	for _, consumable in ipairs(CONSUMABLES) do
		updateSlot(consumable)
	end
end

function InventoryController:Init()
	if initialized then
		return
	end

	createHUD()

	initialized = true

	print("[InventoryController] Initialisé")
end

function InventoryController:Start()
	if started then
		return
	end

	if not initialized then
		error(
			"[InventoryController] Init doit être exécuté avant Start."
		)
	end

	for _, consumable in ipairs(CONSUMABLES) do
		player:GetAttributeChangedSignal(
			consumable.AttributeName
		):Connect(function()
			updateSlot(consumable)
		end)
	end

	self:UpdateAll()

	started = true

	print("[InventoryController] Démarré")
end

return InventoryController