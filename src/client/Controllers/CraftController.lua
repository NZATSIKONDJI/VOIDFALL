local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RecipesConfig = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("RecipesConfig")
)
local ItemsConfig = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("ItemsConfig")
)
local Network = ReplicatedStorage:WaitForChild("Network")
local craftRequest = Network:WaitForChild("CraftRequest")
local cancelRequest = Network:WaitForChild("CancelCraftRequest")
local craftUpdated = Network:WaitForChild("CraftUpdated")
local getCraftState = Network:WaitForChild("GetCraftState")
local getInventory = Network:WaitForChild("GetInventory")
local inventoryUpdated = Network:WaitForChild("InventoryUpdated")

local CraftController = {}

local gui
local window
local recipeList
local previewTitle
local previewDescription
local ingredientLabel
local resultLabel
local craftButton
local queueFrame
local statusLabel
local selectedRecipeId
local selectedCategory = "All"
local craftState = { Queue = {}, UnlockedRecipes = {} }
local inventoryAmounts = {}

local categoryNames = {
	All = "TOUT",
	Tools = "OUTILS",
	Components = "COMPOSANTS",
	Consumables = "CONSOMMABLES",
	Equipment = "ÉQUIPEMENT",
}

local function getItemDisplayName(itemId)
	local itemData = ItemsConfig.GetItem(itemId)
	return itemData and itemData.DisplayName or itemId
end

local function corner(parent, radius)
	local item = Instance.new("UICorner")
	item.CornerRadius = UDim.new(0, radius)
	item.Parent = parent
end

local function makeLabel(parent, text, size)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.fromRGB(226, 228, 218)
	label.TextSize = size or 14
	label.Font = Enum.Font.Gotham
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local function clearChildrenOfClass(parent, className)
	for _, child in ipairs(parent:GetChildren()) do
		if child.ClassName == className then
			child:Destroy()
		end
	end
end

local function applyInventoryAmounts(inventory)
	if type(inventory) ~= "table"
		or type(inventory.Slots) ~= "table"
	then
		return false
	end

	local updatedAmounts = {}
	for _, slot in pairs(inventory.Slots) do
		if type(slot) == "table" and type(slot.ItemId) == "string" then
			updatedAmounts[slot.ItemId] = (updatedAmounts[slot.ItemId] or 0)
				+ (tonumber(slot.Quantity) or 0)
		end
	end
	if inventory.HasBackpack then
		updatedAmounts.Backpack = 1
	end

	inventoryAmounts = updatedAmounts
	return true
end

local function refreshInventoryAmounts()
	local success, inventoryOrError = pcall(function()
		return getInventory:InvokeServer()
	end)
	if not success then
		warn(
			"[CraftController] GetInventory a échoué :",
			inventoryOrError
		)
		return false, "Impossible de lire l'inventaire."
	end

	if not applyInventoryAmounts(inventoryOrError) then
		warn("[CraftController] Réponse GetInventory invalide.")
		return false, "Réponse d'inventaire invalide."
	end

	return true
end

local function showStatus(message, isError)
	statusLabel.Text = message or ""
	statusLabel.TextColor3 = isError and Color3.fromRGB(242, 112, 103) or Color3.fromRGB(133, 222, 128)
end

local function renderPreview()
	local recipe = selectedRecipeId and RecipesConfig.Get(selectedRecipeId)
	if not recipe then
		previewTitle.Text = "Sélectionne une recette"
		previewDescription.Text = ""
		ingredientLabel.Text = ""
		resultLabel.Text = ""
		craftButton.Active = false
		craftButton.BackgroundColor3 = Color3.fromRGB(65, 68, 62)
		return
	end
	local unlocked = craftState.UnlockedRecipes[recipe.Id] == true
	previewTitle.Text = unlocked and recipe.DisplayName or "🔒 " .. recipe.DisplayName
	previewDescription.Text = recipe.Description
	local lines = { "INGRÉDIENTS" }
	local canCraft = unlocked
	local missingIngredients = {}
	local alreadyOwned = recipe.Result.ItemId == "Backpack"
		and (inventoryAmounts.Backpack or 0) > 0
	for itemId, amount in pairs(recipe.Ingredients) do
		local owned = inventoryAmounts[itemId] or 0
		table.insert(lines, string.format("%s : %d/%d", getItemDisplayName(itemId), owned, amount))
		if owned < amount then
			canCraft = false
			table.insert(
				missingIngredients,
				string.format(
					"%s x%d",
					getItemDisplayName(itemId),
					amount - owned
				)
			)
		end
	end
	if alreadyOwned then
		canCraft = false
	end
	ingredientLabel.Text = table.concat(lines, "\n")
	resultLabel.Text = string.format(
		"RÉSULTAT\n%s x%d\nDurée : %.1f s%s",
		getItemDisplayName(recipe.Result.ItemId),
		recipe.Result.Quantity,
		recipe.Duration,
		recipe.Result.ItemId == "Backpack"
			and "\nÀ équiper : +15 emplacements"
			or ""
	)
	if alreadyOwned then
		craftButton.Text = "DÉJÀ POSSÉDÉ"
	elseif not unlocked then
		craftButton.Text = "RECETTE VERROUILLÉE"
	elseif not canCraft then
		craftButton.Text = "RESSOURCES MANQUANTES — CLIQUER POUR LE DÉTAIL"
	else
		craftButton.Text = "FABRIQUER"
	end

	-- Même grisé, le bouton reste cliquable afin que chaque tentative affiche
	-- une raison précise au lieu d'être ignorée silencieusement.
	craftButton.Active = true
	craftButton:SetAttribute(
		"MissingIngredients",
		table.concat(missingIngredients, ", ")
	)
	craftButton.BackgroundColor3 = canCraft and Color3.fromRGB(92, 126, 65) or Color3.fromRGB(65, 68, 62)
end

local function renderRecipes()
	clearChildrenOfClass(recipeList, "TextButton")
	for _, recipe in ipairs(RecipesConfig.GetAll()) do
		if selectedCategory == "All" or recipe.Category == selectedCategory then
			local unlocked = craftState.UnlockedRecipes[recipe.Id] == true
			local button = Instance.new("TextButton")
			button.Name = recipe.Id
			button.Size = UDim2.new(1, -8, 0, 44)
			button.BackgroundColor3 = selectedRecipeId == recipe.Id and Color3.fromRGB(79, 91, 66) or Color3.fromRGB(42, 46, 41)
			button.Text = (unlocked and "" or "🔒 ") .. recipe.DisplayName
			button.TextColor3 = unlocked and Color3.fromRGB(228, 229, 220) or Color3.fromRGB(145, 147, 140)
			button.TextSize = 14
			button.Font = Enum.Font.GothamBold
			button.Parent = recipeList
			corner(button, 6)
			button.Activated:Connect(function()
				selectedRecipeId = recipe.Id
				renderRecipes()
				renderPreview()
			end)
		end
	end
end

local function renderQueue()
	clearChildrenOfClass(queueFrame, "TextButton")
	for index, job in ipairs(craftState.Queue or {}) do
		local recipe = RecipesConfig.Get(job.RecipeId)
		local button = Instance.new("TextButton")
		button.Name = tostring(job.JobId)
		button.Size = UDim2.new(1, -8, 0, 38)
		button.BackgroundColor3 = Color3.fromRGB(48, 52, 46)
		button.TextColor3 = Color3.fromRGB(221, 222, 212)
		button.TextSize = 12
		button.Font = Enum.Font.Gotham
		button:SetAttribute("QueueIndex", index)
		button:SetAttribute("StartedAt", job.StartedAt or 0)
		button:SetAttribute("Duration", job.Duration or 0)
		button:SetAttribute("DisplayName", recipe and recipe.DisplayName or job.RecipeId)
		button.Text = (recipe and recipe.DisplayName or job.RecipeId) .. " — cliquer pour annuler"
		button.Parent = queueFrame
		corner(button, 5)
		button.Activated:Connect(function()
			cancelRequest:FireServer(job.JobId)
		end)
	end
end

local function refreshState()
	local success, stateOrError = pcall(function()
		return getCraftState:InvokeServer()
	end)
	if success and type(stateOrError) == "table" then
		craftState = stateOrError
	else
		warn(
			"[CraftController] GetCraftState a échoué :",
			stateOrError
		)
		showStatus("Impossible de charger les recettes du serveur.", true)
	end

	local inventoryLoaded, inventoryError = refreshInventoryAmounts()
	if not inventoryLoaded then
		showStatus(inventoryError, true)
	end
	renderRecipes()
	renderPreview()
	renderQueue()
end

function CraftController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "CraftHUD"
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local toggle = Instance.new("TextButton")
	toggle.Position = UDim2.new(1, -145, 0, 22)
	toggle.Size = UDim2.fromOffset(125, 36)
	toggle.BackgroundColor3 = Color3.fromRGB(43, 49, 39)
	toggle.Text = "CRAFT [C]"
	toggle.TextColor3 = Color3.fromRGB(228, 226, 207)
	toggle.Font = Enum.Font.GothamBold
	toggle.Parent = gui
	corner(toggle, 7)

	window = Instance.new("Frame")
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(760, 500)
	window.BackgroundColor3 = Color3.fromRGB(24, 27, 23)
	window.Visible = false
	window.Parent = gui
	corner(window, 10)

	local title = makeLabel(window, "ATELIER DE FABRICATION", 20)
	title.Position = UDim2.fromOffset(20, 12)
	title.Size = UDim2.new(1, -40, 0, 30)
	title.Font = Enum.Font.GothamBold

	local categories = Instance.new("Frame")
	categories.Position = UDim2.fromOffset(18, 50)
	categories.Size = UDim2.new(1, -36, 0, 34)
	categories.BackgroundTransparency = 1
	categories.Parent = window
	local categoryLayout = Instance.new("UIListLayout")
	categoryLayout.FillDirection = Enum.FillDirection.Horizontal
	categoryLayout.Padding = UDim.new(0, 7)
	categoryLayout.Parent = categories
	for _, category in ipairs({ "All", "Tools", "Components", "Consumables", "Equipment" }) do
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(137, 32)
		button.BackgroundColor3 = Color3.fromRGB(50, 56, 47)
		button.Text = categoryNames[category]
		button.TextColor3 = Color3.fromRGB(220, 221, 210)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 12
		button.Parent = categories
		corner(button, 5)
		button.Activated:Connect(function()
			selectedCategory = category
			renderRecipes()
		end)
	end

	recipeList = Instance.new("ScrollingFrame")
	recipeList.Position = UDim2.fromOffset(18, 94)
	recipeList.Size = UDim2.fromOffset(270, 350)
	recipeList.BackgroundColor3 = Color3.fromRGB(31, 34, 30)
	recipeList.BorderSizePixel = 0
	recipeList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	recipeList.CanvasSize = UDim2.new()
	recipeList.ScrollBarThickness = 5
	recipeList.Parent = window
	corner(recipeList, 7)
	local recipeLayout = Instance.new("UIListLayout")
	recipeLayout.Padding = UDim.new(0, 6)
	recipeLayout.Parent = recipeList

	previewTitle = makeLabel(window, "Sélectionne une recette", 19)
	previewTitle.Position = UDim2.fromOffset(310, 98)
	previewTitle.Size = UDim2.fromOffset(425, 30)
	previewTitle.Font = Enum.Font.GothamBold
	previewDescription = makeLabel(window, "", 13)
	previewDescription.Position = UDim2.fromOffset(310, 132)
	previewDescription.Size = UDim2.fromOffset(425, 50)
	ingredientLabel = makeLabel(window, "", 14)
	ingredientLabel.Position = UDim2.fromOffset(310, 186)
	ingredientLabel.Size = UDim2.fromOffset(205, 105)
	resultLabel = makeLabel(window, "", 14)
	resultLabel.Position = UDim2.fromOffset(530, 186)
	resultLabel.Size = UDim2.fromOffset(205, 105)

	craftButton = Instance.new("TextButton")
	craftButton.Position = UDim2.fromOffset(310, 296)
	craftButton.Size = UDim2.fromOffset(425, 42)
	craftButton.Text = "FABRIQUER"
	craftButton.TextColor3 = Color3.fromRGB(239, 239, 226)
	craftButton.TextWrapped = true
	craftButton.TextSize = 12
	craftButton.Font = Enum.Font.GothamBold
	craftButton.Parent = window
	corner(craftButton, 7)
	craftButton.Activated:Connect(function()
		if not selectedRecipeId then
			showStatus("Sélectionne d'abord une recette.", true)
			return
		end

		local missingIngredients = craftButton:GetAttribute(
			"MissingIngredients"
		)
		if type(missingIngredients) == "string"
			and missingIngredients ~= ""
		then
			showStatus(
				"Ressources manquantes : " .. missingIngredients,
				true
			)
		else
			showStatus("Demande de fabrication envoyée...", false)
		end

		print(
			"[CraftController] Demande de fabrication :",
			selectedRecipeId
		)
		craftRequest:FireServer(selectedRecipeId, 1)
	end)

	local queueTitle = makeLabel(window, "FILE DE FABRICATION", 13)
	queueTitle.Position = UDim2.fromOffset(310, 348)
	queueTitle.Size = UDim2.fromOffset(425, 20)
	queueTitle.Font = Enum.Font.GothamBold
	queueFrame = Instance.new("Frame")
	queueFrame.Position = UDim2.fromOffset(310, 372)
	queueFrame.Size = UDim2.fromOffset(425, 76)
	queueFrame.BackgroundTransparency = 1
	queueFrame.Parent = window
	local queueLayout = Instance.new("UIListLayout")
	queueLayout.Padding = UDim.new(0, 4)
	queueLayout.Parent = queueFrame

	statusLabel = makeLabel(window, "", 12)
	statusLabel.Position = UDim2.fromOffset(18, 455)
	statusLabel.Size = UDim2.new(1, -36, 0, 28)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Center

	toggle.Activated:Connect(function()
		window.Visible = not window.Visible
		if window.Visible then
			refreshState()
		end
	end)
	print("[CraftController] Initialisé")
end

function CraftController:Start()
	inventoryUpdated.OnClientEvent:Connect(function(inventory)
		if window.Visible then
			if not applyInventoryAmounts(inventory) then
				local loaded, loadError = refreshInventoryAmounts()
				if not loaded then
					showStatus(loadError, true)
				end
			end
			renderRecipes()
			renderPreview()
		end
	end)
	craftUpdated.OnClientEvent:Connect(function(state, eventName, message)
		if type(state) == "table" then
			craftState = state
		end
		local loaded, loadError = refreshInventoryAmounts()
		if not loaded then
			showStatus(loadError, true)
		end
		renderRecipes()
		renderPreview()
		renderQueue()
		showStatus(message, eventName == "Error")
	end)
	ContextActionService:BindAction("VOIDFALL_ToggleCraft", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			window.Visible = not window.Visible
			if window.Visible then
				refreshState()
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.C)
	RunService.RenderStepped:Connect(function()
		for _, button in ipairs(queueFrame:GetChildren()) do
			if button:IsA("TextButton") and button:GetAttribute("QueueIndex") == 1 then
				local duration = button:GetAttribute("Duration") or 0
				local startedAt = button:GetAttribute("StartedAt") or 0
				local remaining = math.max(0, duration - (workspace:GetServerTimeNow() - startedAt))
				button.Text = string.format("%s — %.1f s — cliquer pour annuler", button:GetAttribute("DisplayName"), remaining)
			end
		end
	end)
	refreshState()
	print("[CraftController] Démarré")
end

return CraftController
