local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BuildingModelFactory =
	require(Shared:WaitForChild("Utils"):WaitForChild("BuildingModelFactory"))
local BuildingsConfig = require(Shared:WaitForChild("Config"):WaitForChild("BuildingsConfig"))
local ItemsConfig = require(Shared:WaitForChild("Config"):WaitForChild("ItemsConfig"))

local Network = ReplicatedStorage:WaitForChild("Network")
local PlaceBuilding = Network:WaitForChild("PlaceBuilding")
local BuildingAction = Network:WaitForChild("BuildingAction")
local BuildingFeedback = Network:WaitForChild("BuildingFeedback")
local GetBuildingState = Network:WaitForChild("GetBuildingState")
local GetInventory = Network:WaitForChild("GetInventory")
local InventoryUpdated = Network:WaitForChild("InventoryUpdated")

local BuildingController = {}

local MODE_PLACE = "Place"
local MODE_REPAIR = "Repair"
local MODE_DESTROY = "Destroy"
local BUILDING_WHEEL_ACTION = "VOIDFALL_BuildingStructureWheel"

local PREVIEW_FOLDER_NAME = "VOIDFALL_ClientBuildingPreview"
local DEFAULT_MAX_DISTANCE = 30
local RAY_LENGTH = 500
local MIN_SURFACE_NORMAL_Y = 0.7
local COLLISION_MARGIN = 0.18
local ACTION_DISTANCE = 18

local BLACK = Color3.fromRGB(0, 0, 0)
local PANEL = Color3.fromRGB(12, 12, 12)
local PANEL_HOVER = Color3.fromRGB(24, 24, 24)
local STROKE = Color3.fromRGB(52, 52, 52)
local TEXT = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(156, 132, 54)
local VALID_COLOR = Color3.fromRGB(84, 220, 106)
local INVALID_COLOR = Color3.fromRGB(235, 82, 74)
local REPAIR_COLOR = Color3.fromRGB(90, 169, 235)

local isActive = false
local currentMode = MODE_PLACE
local selectedStructureId
local rotationIndex = 0
local requestPending = false
local maximumBuildings = 150

local currentInventory
local inventoryAmounts = {}
local structures = {}

local screenGui
local toggleButton
local catalogPanel
local manualPanel
local modeLabel
local placementStatusLabel
local feedbackLabel
local targetHealthLabel
local touchActions
local touchActionButton
local touchRotateButton
local catalogButtons = {}

local previewFolder
local previewModel
local previewHighlight
local previewVisualParts = {}
local currentPlacementPosition
local currentPlacementRotationIndex = 0
local currentPlacementValid = false
local currentPlacementReason = ""
local currentTarget
local targetHighlight

local feedbackToken = 0

local function createCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function createStroke(parent, color, thickness, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or STROKE
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function createLabel(parent, name, text)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.Gotham
	label.Text = text or ""
	label.TextColor3 = TEXT
	label.TextSize = 13
	label.Parent = parent
	return label
end

local function createButton(parent, name, text)
	local button = Instance.new("TextButton")
	button.Name = name
	button.BackgroundColor3 = BLACK
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = Enum.Font.GothamBold
	button.Text = text or ""
	button.TextColor3 = TEXT
	button.TextSize = 11
	button.TextWrapped = true
	button.Parent = parent
	createCorner(button, 7)
	local stroke = createStroke(button, STROKE, 1, 0.1)

	button.MouseEnter:Connect(function()
		button.BackgroundColor3 = PANEL_HOVER
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundColor3 = BLACK
	end)

	return button, stroke
end

local function getItemDisplayName(itemId)
	local item = ItemsConfig.GetItem(itemId)
	return item and item.DisplayName or tostring(itemId)
end

local function getConfig(structureId)
	if type(structureId) ~= "string" then
		return nil
	end
	return BuildingsConfig.Get(structureId)
end

local function getSelectedConfig()
	return getConfig(selectedStructureId)
end

local function rebuildInventoryAmounts(inventory)
	local amounts = {}
	if type(inventory) == "table" and type(inventory.Slots) == "table" then
		for _, slot in pairs(inventory.Slots) do
			if type(slot) == "table" and type(slot.ItemId) == "string" then
				amounts[slot.ItemId] = (amounts[slot.ItemId] or 0) + (tonumber(slot.Quantity) or 0)
			end
		end
	end
	inventoryAmounts = amounts
end

local function canAffordCost(cost)
	for itemId, amount in pairs(cost or {}) do
		if (inventoryAmounts[itemId] or 0) < amount then
			return false
		end
	end
	return true
end

local function canAfford(config)
	return canAffordCost(config.Cost)
end

local function getMissingForCost(cost)
	local missing = {}
	for itemId, amount in pairs(cost or {}) do
		local owned = inventoryAmounts[itemId] or 0
		if owned < amount then
			table.insert(
				missing,
				string.format("%s x%d", getItemDisplayName(itemId), amount - owned)
			)
		end
	end
	table.sort(missing)
	return missing
end

local function getMissingResources(config)
	return getMissingForCost(config.Cost)
end

local function formatCost(config)
	local costs = {}
	for itemId, amount in pairs(config.Cost or {}) do
		table.insert(costs, string.format("%s %d", getItemDisplayName(itemId), amount))
	end
	table.sort(costs)
	if #costs == 0 then
		return "Gratuit"
	end
	return table.concat(costs, "  •  ")
end

local function getSelectedItemId()
	if type(currentInventory) ~= "table" or type(currentInventory.Slots) ~= "table" then
		return nil
	end
	local selectedSlot = tonumber(currentInventory.SelectedSlot)
	local slot = selectedSlot and currentInventory.Slots[selectedSlot]
	return type(slot) == "table" and slot.ItemId or nil
end

local function hasRequiredHammer(config)
	if config.RequiresHammer ~= true then
		return true
	end
	local itemId = getSelectedItemId()
	return itemId == "Hammer" or itemId == "IronHammer"
end

local function showFeedback(message, _isSuccess)
	if not feedbackLabel then
		return
	end
	feedbackToken += 1
	local token = feedbackToken
	feedbackLabel.Text = tostring(message or "")
	feedbackLabel.TextColor3 = TEXT
	feedbackLabel.Visible = true

	task.delay(3, function()
		if feedbackToken == token and feedbackLabel then
			feedbackLabel.Visible = false
		end
	end)
end

local function requestInventory()
	task.spawn(function()
		local success, inventory = pcall(function()
			return GetInventory:InvokeServer()
		end)
		if success and type(inventory) == "table" then
			currentInventory = inventory
			rebuildInventoryAmounts(inventory)
			BuildingController:UpdateCatalog()
		end
	end)
end

local function requestBuildingState()
	task.spawn(function()
		local success, state = pcall(function()
			return GetBuildingState:InvokeServer()
		end)
		if success and type(state) == "table" then
			local configuredMaximum = tonumber(state.Maximum)
			if configuredMaximum and configuredMaximum > 0 then
				maximumBuildings = math.floor(configuredMaximum)
			end
		elseif not success then
			warn("[BuildingController] État de construction indisponible :", state)
		end
	end)
end

local function setPreviewShown(isShown)
	for _, part in ipairs(previewVisualParts) do
		part.LocalTransparencyModifier = isShown and 0 or 1
	end
	if previewHighlight then
		previewHighlight.Enabled = isShown
	end
end

local function destroyPreview()
	table.clear(previewVisualParts)
	previewHighlight = nil
	if previewModel then
		previewModel:Destroy()
		previewModel = nil
	end
	currentPlacementPosition = nil
	currentPlacementValid = false
end

local function cloneConfiguredModel(config)
	local modelsFolder = ReplicatedStorage:FindFirstChild("BuildingModels")
	local modelName = config.ModelName or config.Id
	local template = modelsFolder and modelsFolder:FindFirstChild(modelName)
	local configuredModel
	if template and (template:IsA("Model") or template:IsA("BasePart")) then
		local cloned, cloneOrError = pcall(function()
			if template:IsA("Model") then
				return template:Clone()
			end

			local model = Instance.new("Model")
			model.Name = modelName
			template:Clone().Parent = model
			return model
		end)
		if cloned then
			configuredModel = cloneOrError
		else
			warn(
				"[BuildingController] Clone du modèle personnalisé impossible :",
				config.Id,
				cloneOrError
			)
		end
	end

	if configuredModel then
		for _, descendant in ipairs(configuredModel:GetDescendants()) do
			if descendant:IsA("BasePart")
				and descendant.Name ~= "Root"
				and descendant.Transparency < 1
			then
				return configuredModel
			end
		end

		warn(
			"[BuildingController] Modèle personnalisé vide ou invisible, fallback utilisé :",
			config.Id
		)
		configuredModel:Destroy()
	end

	local success, generatedModel = pcall(function()
		return BuildingModelFactory.Create(config)
	end)
	if success and generatedModel and generatedModel:IsA("Model") then
		return generatedModel
	end
	warn(
		"[BuildingController] Impossible de créer le modèle de prévisualisation :",
		config.Id,
		generatedModel
	)
	return nil
end

local function createPreview()
	destroyPreview()
	local config = getSelectedConfig()
	if not config then
		return false
	end

	local model = cloneConfiguredModel(config)
	if not model then
		showFeedback("Modèle de construction introuvable.", false)
		return false
	end
	model.Name = "Preview_" .. config.Id
	model:SetAttribute("IsBuildingPreview", true)

	-- Les modèles importés peuvent ne pas encore posséder le Root centre-bas
	-- utilisé par le serveur. Le créer ici garde l'aperçu et le placement final
	-- exactement sur le même pivot canonique.
	local root = model:FindFirstChild("Root")
	if not root or not root:IsA("BasePart") then
		root = Instance.new("Part")
		root.Name = "Root"
		root.Size = Vector3.new(math.max(0.2, config.Size.X), 0.2, math.max(0.2, config.Size.Z))
		root.CFrame = model:GetPivot() * CFrame.new(0, -config.Size.Y / 2, 0)
		root.Parent = model
	end
	model.PrimaryPart = root

	for _, descendant in ipairs(model:GetDescendants()) do
		if
			descendant:IsA("Script")
			or descendant:IsA("LocalScript")
			or descendant:IsA("ModuleScript")
			or descendant:IsA("ProximityPrompt")
			or descendant:IsA("ClickDetector")
		then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.CastShadow = false
			if descendant.Name == "Root" then
				descendant.Transparency = 1
			else
				descendant.Transparency = math.max(descendant.Transparency, 0.55)
				table.insert(previewVisualParts, descendant)
			end
		end
	end

	previewHighlight = Instance.new("Highlight")
	previewHighlight.Name = "PlacementValidity"
	previewHighlight.Adornee = model
	previewHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	previewHighlight.FillColor = INVALID_COLOR
	previewHighlight.FillTransparency = 0.72
	previewHighlight.OutlineColor = INVALID_COLOR
	previewHighlight.OutlineTransparency = 0.05
	previewHighlight.Parent = model

	model.Parent = previewFolder
	previewModel = model
	setPreviewShown(false)
	return true
end

local function getAimScreenPosition()
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end

	local inputTypeName = UserInputService:GetLastInputType().Name
	local useScreenCenter = inputTypeName == "Touch" or string.sub(inputTypeName, 1, 7) == "Gamepad"
	if useScreenCenter then
		return camera.ViewportSize / 2
	end

	local topLeftInset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - topLeftInset
end

local function getRoofRaycastExclusions()
	local excluded = {}
	local buildingsFolder = Workspace:FindFirstChild("PlayerBuildings")
	local playerFolder = buildingsFolder
		and buildingsFolder:FindFirstChild(tostring(player.UserId))
	if not playerFolder then
		return excluded
	end

	for _, structure in ipairs(playerFolder:GetChildren()) do
		local structureId = structure:GetAttribute("StructureId")
		if structureId ~= "Floor" then
			table.insert(excluded, structure)
		end
	end
	return excluded
end

local function getEdgeRaycastExclusions()
	local excluded = {}
	local buildingsFolder = Workspace:FindFirstChild("PlayerBuildings")
	if not buildingsFolder then
		return excluded
	end
	for _, ownerFolder in ipairs(buildingsFolder:GetChildren()) do
		for _, structure in ipairs(ownerFolder:GetChildren()) do
			local structureConfig = getConfig(structure:GetAttribute("StructureId"))
			if structureConfig
				and (structureConfig.Id == "Wall" or structureConfig.Id == "Door")
			then
				table.insert(excluded, structure)
			end
		end
	end
	return excluded
end

local function makeRaycastParams(extraExcluded)
	local excluded = { previewFolder }
	if player.Character then
		table.insert(excluded, player.Character)
	end
	for _, instance in ipairs(extraExcluded or {}) do
		table.insert(excluded, instance)
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.IgnoreWater = false
	return params
end

local function raycastFromCamera()
	local camera = Workspace.CurrentCamera
	local screenPosition = getAimScreenPosition()
	if not camera or not screenPosition then
		return nil
	end
	local ray = camera:ViewportPointToRay(screenPosition.X, screenPosition.Y)
	local config = currentMode == MODE_PLACE and getSelectedConfig() or nil
	local extraExcluded
	if config and config.PlacementType == "Roof" then
		extraExcluded = getRoofRaycastExclusions()
	elseif config and (config.Id == "Wall" or config.Id == "Door") then
		extraExcluded = getEdgeRaycastExclusions()
	end
	return Workspace:Raycast(
		ray.Origin,
		ray.Direction * RAY_LENGTH,
		makeRaycastParams(extraExcluded)
	)
end

local function getCharacterRoot()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function isWithinRange(position, maxDistance)
	local root = getCharacterRoot()
	return root ~= nil and (root.Position - position).Magnitude <= maxDistance
end

local hasNoBuildAttribute

local function findBuildingAncestor(instance)
	local current = instance
	while current and current ~= Workspace do
		if current:GetAttribute("BuildingId") ~= nil then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function findCharacterAncestor(instance)
	local current = instance
	while current and current ~= Workspace do
		if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function snapEdgeToFloor(floor, config, worldPosition)
	if not floor or not floor.PrimaryPart then
		return nil
	end
	local floorConfig = getConfig(floor:GetAttribute("StructureId"))
	if not floorConfig or floorConfig.Id ~= "Floor" then
		return nil
	end
	local localPoint = floor.PrimaryPart.CFrame:PointToObjectSpace(worldPosition)
	local floorRotation = tonumber(floor:GetAttribute("RotationIndex")) or 0
	local halfX, halfZ = floorConfig.Size.X / 2, floorConfig.Size.Z / 2
	local distanceToXEdge = halfX - math.abs(localPoint.X)
	local distanceToZEdge = halfZ - math.abs(localPoint.Z)
	local x, z, placementRotation
	local inset = (tonumber(config.Size.Z) or 0) / 2
	if distanceToZEdge <= distanceToXEdge then
		z = (localPoint.Z >= 0 and 1 or -1) * (halfZ - inset)
		x = 0
		placementRotation = floorRotation % 2
	else
		x = (localPoint.X >= 0 and 1 or -1) * (halfX - inset)
		z = 0
		placementRotation = (floorRotation + 1) % 4
	end
	local edgePoint = floor.PrimaryPart.CFrame:PointToWorldSpace(Vector3.new(x, 0, z))
	return edgePoint.X, edgePoint.Z, placementRotation
end

local function validatePlacementSupport(config, supportPart, snappedX, snappedZ, placementRotationIndex)
	if findCharacterAncestor(supportPart) then
		return false, "Impossible de construire sur un personnage."
	end

	local resourcesFolder = Workspace:FindFirstChild("Resources")
	if resourcesFolder and supportPart:IsDescendantOf(resourcesFolder) then
		return false, "Impossible de construire sur une ressource."
	end

	local supportStructure = findBuildingAncestor(supportPart)
	local placementType = config.PlacementType
	if not supportStructure then
		if placementType == "Ground" or placementType == "Surface" then
			return true, nil
		end
		return false, "Cette pièce doit être fixée à un sol."
	end

	local supportConfig = getConfig(supportStructure:GetAttribute("StructureId"))
	if not supportConfig or not supportStructure:IsA("Model") or not supportStructure.PrimaryPart then
		return false, "Support de construction invalide."
	end
	if placementType == "Ground" and (config.Id == "Wall" or config.Id == "Door") then
		return true, nil
	end
	if supportStructure:GetAttribute("OwnerUserId") ~= player.UserId then
		return false, "Ce sol ne t'appartient pas."
	end
	if placementType == "Ground" then
		return false, "Cette pièce doit être posée directement sur le terrain."
	end
	if supportConfig.Id ~= "Floor" then
		return false, "Utilise un sol comme support."
	end

	local root = supportStructure.PrimaryPart
	local localPoint = root.CFrame:PointToObjectSpace(
		Vector3.new(snappedX, root.Position.Y, snappedZ)
	)
	local halfX = supportConfig.Size.X / 2
	local halfZ = supportConfig.Size.Z / 2
	local tolerance = config.GridSize / 2 + 0.2
	local insideSupport = math.abs(localPoint.X) <= halfX + tolerance
		and math.abs(localPoint.Z) <= halfZ + tolerance
	-- Edge pieces are anchored on the perimeter, so their snapped point may sit
	-- just outside the floor's footprint. The edge-specific check below is the
	-- correct boundary check for walls and doors.
	if placementType ~= "Edge" and not insideSupport then
		return false, "Le point de fixation dépasse du support."
	end

	if placementType == "Roof" then
		local centered = math.abs(localPoint.X) <= tolerance
			and math.abs(localPoint.Z) <= tolerance
		return centered, centered and nil or "Centre le toit sur le sol."
	elseif placementType == "Edge" then
		local onEdgeX = math.abs(math.abs(localPoint.X) - halfX) <= tolerance
		local onEdgeZ = math.abs(math.abs(localPoint.Z) - halfZ) <= tolerance
		local centeredOnXEdge = onEdgeX and math.abs(localPoint.Z) <= tolerance
		local centeredOnZEdge = onEdgeZ and math.abs(localPoint.X) <= tolerance
		if not centeredOnXEdge and not centeredOnZEdge then
			return false, "Centre le mur ou la porte sur un bord."
		end
		local supportRotation = tonumber(supportStructure:GetAttribute("RotationIndex")) or 0
		local sameAxis = placementRotationIndex % 2 == supportRotation % 2
		local aligned = (centeredOnZEdge and sameAxis)
			or (centeredOnXEdge and not sameAxis)
		return aligned, aligned and nil or "Tourne la pièce pour l'aligner avec ce bord."
	elseif placementType == "Surface" then
		local candidateCFrame = CFrame.new(snappedX, root.Position.Y, snappedZ)
			* CFrame.Angles(0, math.rad(placementRotationIndex * config.RotationStep), 0)
		for _, localCorner in ipairs({
			Vector3.new(-config.Size.X / 2, 0, -config.Size.Z / 2),
			Vector3.new(-config.Size.X / 2, 0, config.Size.Z / 2),
			Vector3.new(config.Size.X / 2, 0, -config.Size.Z / 2),
			Vector3.new(config.Size.X / 2, 0, config.Size.Z / 2),
		}) do
			local worldCorner = candidateCFrame:PointToWorldSpace(localCorner)
			local supportCorner = root.CFrame:PointToObjectSpace(worldCorner)
			if math.abs(supportCorner.X) > halfX + 0.1
				or math.abs(supportCorner.Z) > halfZ + 0.1
			then
				return false, "La structure dépasse du support."
			end
		end
		return true, nil
	end
	return false, "Type de support invalide."
end

local function validateGroundFootprint(config, placementCFrame, baseY, supportPart)
	if config.PlacementType ~= "Ground" and config.PlacementType ~= "Surface" then
		return true, nil
	end
	if findBuildingAncestor(supportPart) then
		return true, nil
	end

	local insetX = math.min(0.2, config.Size.X / 4)
	local insetZ = math.min(0.2, config.Size.Z / 4)
	local halfX = math.max(0, config.Size.X / 2 - insetX)
	local halfZ = math.max(0, config.Size.Z / 2 - insetZ)
	local resourcesFolder = Workspace:FindFirstChild("Resources")

	for _, localCorner in ipairs({
		Vector3.new(-halfX, 0, -halfZ),
		Vector3.new(-halfX, 0, halfZ),
		Vector3.new(halfX, 0, -halfZ),
		Vector3.new(halfX, 0, halfZ),
	}) do
		local worldCorner = placementCFrame:PointToWorldSpace(localCorner)
		local result = Workspace:Raycast(
			worldCorner + Vector3.new(0, 2, 0),
			Vector3.new(0, -4, 0),
			makeRaycastParams()
		)
		if not result
			or result.Normal.Y < MIN_SURFACE_NORMAL_Y
			or result.Material == Enum.Material.Water
			or math.abs(result.Position.Y - baseY) > 0.35
			or hasNoBuildAttribute(result.Instance)
			or findCharacterAncestor(result.Instance)
			or findBuildingAncestor(result.Instance)
			or (resourcesFolder and result.Instance:IsDescendantOf(resourcesFolder))
		then
			return false, "Toute la base doit reposer sur un terrain plat."
		end
	end
	return true, nil
end

local function hasPlacementLineOfSight(config, position, supportPart)
	local root = getCharacterRoot()
	if not root then
		return false
	end

	local excluded = { previewFolder, player.Character }
	local supportStructure = findBuildingAncestor(supportPart)
	table.insert(excluded, supportStructure or supportPart)
	if config.PlacementType == "Roof" then
		for _, structure in ipairs(getRoofRaycastExclusions()) do
			table.insert(excluded, structure)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	local targetPosition = position + Vector3.new(0, config.Size.Y / 2, 0)
	local offset = targetPosition - root.Position
	local result = Workspace:Raycast(root.Position, offset, params)
	return not result or result.Distance >= offset.Magnitude - 0.5
end

hasNoBuildAttribute = function(instance)
	local current = instance
	while current and current ~= Workspace do
		if current:GetAttribute("NoBuild") == true then
			return true
		end
		current = current.Parent
	end
	return false
end

local function hasBlockingCollision(config, placementCFrame, supportPart)
	local size = config.Size
	if typeof(size) ~= "Vector3" then
		return true
	end
	local collisionSize = typeof(config.CollisionSize) == "Vector3"
		and config.CollisionSize
		or size

	local boundsSize = Vector3.new(
		math.max(0.05, collisionSize.X - COLLISION_MARGIN),
		math.max(0.05, collisionSize.Y - COLLISION_MARGIN),
		math.max(0.05, collisionSize.Z - COLLISION_MARGIN)
	)
	local boundsCFrame = placementCFrame * CFrame.new(0, size.Y / 2, 0)

	local excluded = { previewFolder }
	if player.Character then
		table.insert(excluded, player.Character)
	end
	local supportStructure = supportPart and findBuildingAncestor(supportPart)
	if supportStructure then
		local isGroundWall = (config.Id == "Wall" or config.Id == "Door")
			and config.PlacementType == "Ground"
		local supportId = supportStructure:GetAttribute("StructureId")
		if not isGroundWall or supportId == "Floor" then
			table.insert(excluded, supportStructure)
		end
	elseif supportPart then
		table.insert(excluded, supportPart)
	end
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = excluded
	overlapParams.RespectCanCollide = false

	for _, part in ipairs(Workspace:GetPartBoundsInBox(boundsCFrame, boundsSize, overlapParams)) do
		if part:GetAttribute("BuildIgnore") ~= true
			and part:GetAttribute("IgnoreBuildingCollision") ~= true
		then
			return true
		end
	end
	return false
end

local function updatePreviewValidity(isValid, reason)
	currentPlacementValid = isValid
	currentPlacementReason = reason or ""
	if previewHighlight then
		local color = isValid and VALID_COLOR or INVALID_COLOR
		previewHighlight.FillColor = color
		previewHighlight.OutlineColor = color
	end
	if placementStatusLabel then
		placementStatusLabel.Text = reason or ""
		placementStatusLabel.TextColor3 = TEXT
	end
end

local function updatePlacementPreview()
	local config = getSelectedConfig()
	if not config or not previewModel then
		return
	end
	if requestPending then
		placementStatusLabel.Text = "Construction en cours..."
		placementStatusLabel.TextColor3 = TEXT
		return
	end
	if player:GetAttribute("SaveDataLoadFailed") == true then
		currentPlacementPosition = nil
		setPreviewShown(false)
		updatePreviewValidity(false, "Sauvegarde indisponible : placement désactivé.")
		return
	end
	if player:GetAttribute("SaveDataLoaded") ~= true
		or player:GetAttribute("Buildings_Loaded") ~= true
	then
		currentPlacementPosition = nil
		setPreviewShown(false)
		updatePreviewValidity(false, "Chargement de la base en cours...")
		return
	end
	if (tonumber(player:GetAttribute("Buildings_Count")) or 0) >= maximumBuildings then
		currentPlacementPosition = nil
		setPreviewShown(false)
		updatePreviewValidity(
			false,
			string.format("Limite de %d structures atteinte.", maximumBuildings)
		)
		return
	end

	local aimResult = raycastFromCamera()
	if not aimResult then
		currentPlacementPosition = nil
		setPreviewShown(false)
		updatePreviewValidity(false, "Aucune surface à portée.")
		return
	end

	local gridSize = math.max(0.1, tonumber(config.GridSize) or 2)
	local snappedX = math.round(aimResult.Position.X / gridSize) * gridSize
	local snappedZ = math.round(aimResult.Position.Z / gridSize) * gridSize
	local placementRotationIndex = rotationIndex
	local rayHeight = math.max(12, config.Size.Y + 4)
	local raycastExclusions
	if config.PlacementType == "Roof" then
		raycastExclusions = getRoofRaycastExclusions()
	elseif config.Id == "Wall" or config.Id == "Door" then
		raycastExclusions = getEdgeRaycastExclusions()
	end
	local result = Workspace:Raycast(
		Vector3.new(snappedX, aimResult.Position.Y + rayHeight, snappedZ),
		Vector3.new(0, -(rayHeight + 8), 0),
		makeRaycastParams(raycastExclusions)
	)
	if not result then
		currentPlacementPosition = nil
		setPreviewShown(false)
		updatePreviewValidity(false, "Aucune surface sous la grille.")
		return
	end
	local supportStructure = findBuildingAncestor(result.Instance)
	local baseY = result.Position.Y
	if supportStructure
		and supportStructure:IsA("Model")
		and supportStructure.PrimaryPart
	then
		local supportConfig = getConfig(supportStructure:GetAttribute("StructureId"))
		if supportConfig then
			if config.PlacementType == "Edge" then
				baseY = supportStructure.PrimaryPart.Position.Y + supportConfig.Size.Y
			elseif config.PlacementType == "Roof" then
				baseY = supportStructure.PrimaryPart.Position.Y
					+ supportConfig.Size.Y
					+ (tonumber(config.SupportHeight) or 6)
			end
		end
	end
	local position = Vector3.new(snappedX, baseY, snappedZ)
	local rotationStep = tonumber(config.RotationStep) or 90
	local placementCFrame = CFrame.new(position)
		* CFrame.Angles(0, math.rad(placementRotationIndex * rotationStep), 0)

	currentPlacementPosition = position
	currentPlacementRotationIndex = placementRotationIndex
	previewModel:PivotTo(placementCFrame)
	setPreviewShown(true)

	if result.Normal.Y < MIN_SURFACE_NORMAL_Y then
		updatePreviewValidity(false, "Surface trop inclinée.")
		return
	end
	if result.Material == Enum.Material.Water then
		updatePreviewValidity(false, "Impossible de construire directement sur l'eau.")
		return
	end
	if hasNoBuildAttribute(result.Instance) then
		updatePreviewValidity(false, "La construction est interdite dans cette zone.")
		return
	end
	local validSupport, supportReason = validatePlacementSupport(
		config,
		result.Instance,
		snappedX,
		snappedZ,
		placementRotationIndex
	)
	if not validSupport then
		updatePreviewValidity(false, supportReason)
		return
	end
	local footprintValid, footprintReason = validateGroundFootprint(
		config,
		placementCFrame,
		position.Y,
		result.Instance
	)
	if not footprintValid then
		updatePreviewValidity(false, footprintReason)
		return
	end
	if not isWithinRange(position, tonumber(config.MaxDistance) or DEFAULT_MAX_DISTANCE) then
		updatePreviewValidity(false, "Position trop éloignée.")
		return
	end
	if not hasPlacementLineOfSight(config, position, result.Instance) then
		updatePreviewValidity(false, "Un obstacle bloque la ligne de construction.")
		return
	end
	if hasBlockingCollision(config, placementCFrame, result.Instance) then
		updatePreviewValidity(false, "Une structure ou un objet bloque la position.")
		return
	end
	if not hasRequiredHammer(config) then
		updatePreviewValidity(false, "Équipe un marteau dans la barre rapide.")
		return
	end
	updatePreviewValidity(true, "Position valide — clic droit pour construire.")
end

local function clearTarget()
	currentTarget = nil
	if targetHighlight then
		targetHighlight.Adornee = nil
	end
	if targetHealthLabel then
		targetHealthLabel.Visible = false
	end
end

local function getBuildingPosition(building)
	if building:IsA("Model") then
		return building:GetPivot().Position
	elseif building:IsA("BasePart") then
		return building.Position
	end
	return nil
end

local function updateActionTarget()
	if requestPending then
		placementStatusLabel.Text = "Action en cours..."
		placementStatusLabel.TextColor3 = TEXT
		return
	end
	local result = raycastFromCamera()
	local target = result and findBuildingAncestor(result.Instance) or nil
	if not target then
		clearTarget()
		placementStatusLabel.Text = "Vise une de tes structures."
		placementStatusLabel.TextColor3 = TEXT
		return
	end

	local targetPosition = getBuildingPosition(target)
	local targetConfig = getConfig(target:GetAttribute("StructureId"))
	if not targetPosition or not isWithinRange(targetPosition, ACTION_DISTANCE) then
		clearTarget()
		placementStatusLabel.Text = "Structure trop éloignée."
		placementStatusLabel.TextColor3 = TEXT
		return
	end

	local ownerUserId = tonumber(target:GetAttribute("OwnerUserId"))
	if ownerUserId and ownerUserId ~= player.UserId then
		clearTarget()
		placementStatusLabel.Text = "Cette structure ne t'appartient pas."
		placementStatusLabel.TextColor3 = TEXT
		return
	end

	currentTarget = target
	if targetHighlight then
		targetHighlight.Adornee = target
		targetHighlight.FillColor = currentMode == MODE_REPAIR and REPAIR_COLOR or INVALID_COLOR
		targetHighlight.OutlineColor = targetHighlight.FillColor
	end

	local health = tonumber(target:GetAttribute("Health")) or 0
	local maxHealth = math.max(1, tonumber(target:GetAttribute("MaxHealth")) or health)
	targetHealthLabel.Visible = true
	targetHealthLabel.Text = string.format(
		"%s — %d/%d PV",
		targetConfig and targetConfig.DisplayName or "Structure",
		math.round(health),
		math.round(maxHealth)
	)

	if targetConfig and not hasRequiredHammer(targetConfig) then
		placementStatusLabel.Text = "Équipe un marteau dans la barre rapide."
		placementStatusLabel.TextColor3 = TEXT
	elseif currentMode == MODE_REPAIR and health >= maxHealth then
		placementStatusLabel.Text = "Cette structure est déjà entièrement réparée."
		placementStatusLabel.TextColor3 = TEXT
	elseif
		currentMode == MODE_REPAIR
		and targetConfig
		and not canAffordCost(targetConfig.RepairCost)
	then
		placementStatusLabel.Text = "Réparation : ressources manquantes."
		placementStatusLabel.TextColor3 = TEXT
	else
		placementStatusLabel.Text = currentMode == MODE_REPAIR and "Clic gauche pour réparer."
			or "Clic gauche pour détruire."
		placementStatusLabel.TextColor3 = TEXT
	end
end

local function updateModeView()
	if not modeLabel then
		return
	end
	local config = getSelectedConfig()
	if currentMode == MODE_PLACE then
		modeLabel.Text = "PLACEMENT — "
			.. (config and string.upper(config.DisplayName) or "STRUCTURE")
	elseif currentMode == MODE_REPAIR then
		modeLabel.Text = "MODE RÉPARATION [T]"
	else
		modeLabel.Text = "MODE DESTRUCTION [X]"
	end

	if touchActionButton then
		touchActionButton.Text = currentMode == MODE_PLACE and "PLACER"
			or (currentMode == MODE_REPAIR and "RÉPARER" or "DÉTRUIRE")
		touchActionButton.BackgroundColor3 = currentMode == MODE_DESTROY
				and Color3.fromRGB(79, 25, 23)
			or BLACK
	end
	if touchRotateButton then
		touchRotateButton.Visible = currentMode == MODE_PLACE
	end
end

local function setMode(mode)
	if mode ~= MODE_PLACE and mode ~= MODE_REPAIR and mode ~= MODE_DESTROY then
		return
	end
	currentMode = mode
	clearTarget()
	if mode == MODE_PLACE then
		createPreview()
	else
		destroyPreview()
	end
	updateModeView()
	BuildingController:UpdateCatalog()
end

local function selectStructure(structureId)
	if not getConfig(structureId) then
		return
	end
	selectedStructureId = structureId
	rotationIndex = 0
	setMode(MODE_PLACE)
end

local function selectAdjacentStructure(direction)
	if not isActive or #structures == 0 or direction == 0 then
		return
	end

	local currentIndex = 1
	for index, config in ipairs(structures) do
		if config.Id == selectedStructureId then
			currentIndex = index
			break
		end
	end

	local nextIndex = ((currentIndex - 1 + direction) % #structures) + 1
	selectStructure(structures[nextIndex].Id)
end

local function rotatePreview()
	if not isActive or currentMode ~= MODE_PLACE then
		return
	end
	local config = getSelectedConfig()
	if not config then
		return
	end
	local step = math.max(1, tonumber(config.RotationStep) or 90)
	local rotationCount = math.max(1, math.floor(360 / step))
	rotationIndex = (rotationIndex + 1) % rotationCount
end

local function handleRequestResult(callSucceeded, success, message, payload)
	requestPending = false
	if not callSucceeded then
		showFeedback("Le serveur de construction ne répond pas.", false)
		warn("[BuildingController] Appel serveur échoué :", success)
		return
	end

	if type(success) == "table" then
		local result = success
		success = result.Success == true
		message = result.Message or message
		payload = result.Payload or payload
	end
	if success ~= true then
		showFeedback(message or "Action de construction refusée.", false)
		return
	end

	showFeedback(message or "Action effectuée.", true)
	requestInventory()
	if type(payload) == "table" and payload.Inventory then
		currentInventory = payload.Inventory
		rebuildInventoryAmounts(payload.Inventory)
		BuildingController:UpdateCatalog()
	end
end

local function submitPlacement()
	if requestPending or currentMode ~= MODE_PLACE then
		return
	end
	local config = getSelectedConfig()
	if config and not canAfford(config) then
		local missing = getMissingResources(config)
		showFeedback("Ressources manquantes : " .. table.concat(missing, ", "), false)
		return
	end
	if not currentPlacementValid or not currentPlacementPosition then
		showFeedback(
			currentPlacementReason ~= "" and currentPlacementReason or "Placement impossible.",
			false
		)
		return
	end

	local structureId = selectedStructureId
	local position = currentPlacementPosition
	local submittedRotationIndex = currentPlacementRotationIndex
	requestPending = true
	placementStatusLabel.Text = "Construction demandée au serveur..."
	placementStatusLabel.TextColor3 = TEXT

	task.spawn(function()
		local callSucceeded, success, message, payload = pcall(function()
			return PlaceBuilding:InvokeServer(structureId, position, submittedRotationIndex)
		end)
		handleRequestResult(callSucceeded, success, message, payload)
	end)
end

local function submitBuildingAction()
	if requestPending or currentMode == MODE_PLACE then
		return
	end
	if not currentTarget then
		showFeedback("Vise une de tes structures.", false)
		return
	end

	local health = tonumber(currentTarget:GetAttribute("Health")) or 0
	local maxHealth = tonumber(currentTarget:GetAttribute("MaxHealth")) or health
	local targetConfig = getConfig(currentTarget:GetAttribute("StructureId"))
	if targetConfig and not hasRequiredHammer(targetConfig) then
		showFeedback("Équipe un marteau dans la barre rapide.", false)
		return
	end
	if currentMode == MODE_REPAIR and health >= maxHealth then
		showFeedback("Cette structure n'a pas besoin de réparation.", false)
		return
	end
	if
		currentMode == MODE_REPAIR
		and targetConfig
		and not canAffordCost(targetConfig.RepairCost)
	then
		showFeedback(
			"Ressources de réparation manquantes : "
				.. table.concat(getMissingForCost(targetConfig.RepairCost), ", "),
			false
		)
		return
	end
	local buildingId = currentTarget:GetAttribute("BuildingId")
	if buildingId == nil then
		showFeedback("Identifiant de structure invalide.", false)
		return
	end

	local action = currentMode
	requestPending = true
	task.spawn(function()
		local callSucceeded, success, message, payload = pcall(function()
			return BuildingAction:InvokeServer(action, buildingId)
		end)
		handleRequestResult(callSucceeded, success, message, payload)
	end)
end

local function performCurrentAction()
	if not isActive then
		return
	end
	if currentMode == MODE_PLACE then
		submitPlacement()
	else
		submitBuildingAction()
	end
end

local function getPointerGuiState(pointer)
	local intersectsPlayerGui = false
	for _, guiObject in ipairs(
		playerGui:GetGuiObjectsAtPosition(pointer.X, pointer.Y)
	) do
		intersectsPlayerGui = true
		if guiObject:IsA("GuiButton")
			or guiObject:FindFirstAncestorWhichIsA("GuiButton")
		then
			return true, true
		end
	end
	return false, intersectsPlayerGui
end

local function getOpenModalName()
	local inventoryGui = playerGui:FindFirstChild("InventoryHUD")
	local inventoryWindow = inventoryGui and inventoryGui:FindFirstChild("InventoryWindow")
	if inventoryGui and inventoryGui.Enabled and inventoryWindow and inventoryWindow.Visible then
		return "l'inventaire"
	end

	local craftGui = playerGui:FindFirstChild("CraftHUD")
	local craftWindow = craftGui and (
		craftGui:FindFirstChild("CraftWindow") or craftGui:FindFirstChildWhichIsA("Frame")
	)
	if craftGui and craftGui.Enabled and craftWindow and craftWindow.Visible then
		return "l'atelier de fabrication"
	end

	return nil
end

local function lastInputIsGamepad()
	return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
end

local function createInterface()
	local previous = playerGui:FindFirstChild("BuildingHUD")
	if previous then
		previous:Destroy()
	end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BuildingHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 30
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	toggleButton = createButton(screenGui, "ToggleBuilding", "CONSTRUIRE [B]")
	toggleButton.AnchorPoint = Vector2.new(1, 0)
	toggleButton.Position = UDim2.new(1, -20, 0, 66)
	toggleButton.Size = UDim2.fromOffset(125, 36)
	toggleButton.TextSize = 11
	toggleButton.Activated:Connect(function()
		BuildingController:SetActive(not isActive)
	end)

	feedbackLabel = createLabel(screenGui, "BuildingFeedback", "")
	feedbackLabel.AnchorPoint = Vector2.new(0.5, 0)
	feedbackLabel.Position = UDim2.new(0.5, 0, 0, 74)
	feedbackLabel.Size = UDim2.new(0.9, 0, 0, 42)
	feedbackLabel.BackgroundTransparency = 0.08
	feedbackLabel.BackgroundColor3 = BLACK
	feedbackLabel.Font = Enum.Font.GothamBold
	feedbackLabel.TextSize = 14
	feedbackLabel.TextWrapped = true
	feedbackLabel.Visible = false
	createCorner(feedbackLabel, 8)
	createStroke(feedbackLabel, STROKE, 1, 0.1)
	local feedbackSizeConstraint = Instance.new("UISizeConstraint")
	feedbackSizeConstraint.MinSize = Vector2.new(280, 42)
	feedbackSizeConstraint.MaxSize = Vector2.new(480, 42)
	feedbackSizeConstraint.Parent = feedbackLabel

	catalogPanel = Instance.new("Frame")
	catalogPanel.Name = "BuildingCatalog"
	catalogPanel.AnchorPoint = Vector2.new(0.5, 1)
	catalogPanel.Position = UDim2.new(0.5, 0, 1, -118)
	catalogPanel.Size = UDim2.new(0.92, 0, 0, 178)
	catalogPanel.BackgroundColor3 = PANEL
	catalogPanel.BorderSizePixel = 0
	catalogPanel.Visible = false
	catalogPanel.Parent = screenGui
	createCorner(catalogPanel, 10)
	createStroke(catalogPanel, STROKE, 1, 0.05)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(310, 178)
	sizeConstraint.MaxSize = Vector2.new(760, 178)
	sizeConstraint.Parent = catalogPanel

	modeLabel = createLabel(catalogPanel, "Mode", "MODE CONSTRUCTION")
	modeLabel.Position = UDim2.fromOffset(14, 7)
	modeLabel.Size = UDim2.new(1, -28, 0, 20)
	modeLabel.Font = Enum.Font.GothamBold
	modeLabel.TextSize = 12
	modeLabel.TextColor3 = TEXT
	modeLabel.TextXAlignment = Enum.TextXAlignment.Left

	local gridFrame = Instance.new("Frame")
	gridFrame.Name = "CatalogGrid"
	gridFrame.Position = UDim2.fromOffset(10, 30)
	gridFrame.Size = UDim2.new(1, -20, 0, 94)
	gridFrame.BackgroundTransparency = 1
	gridFrame.Parent = catalogPanel

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.2, -6, 0, 44)
	grid.CellPadding = UDim2.fromOffset(7, 6)
	grid.FillDirectionMaxCells = 5
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = gridFrame

	table.clear(catalogButtons)
	for index, config in ipairs(structures) do
		local button, stroke = createButton(gridFrame, config.Id, config.DisplayName)
		button.LayoutOrder = index
		button.TextSize = 10
		button.Activated:Connect(function()
			selectStructure(config.Id)
		end)
		catalogButtons[config.Id] = {
			Button = button,
			Stroke = stroke,
			Config = config,
		}
	end

	placementStatusLabel =
		createLabel(catalogPanel, "PlacementStatus", "Sélectionne une structure.")
	placementStatusLabel.Position = UDim2.fromOffset(14, 129)
	placementStatusLabel.Size = UDim2.new(1, -28, 0, 18)
	placementStatusLabel.Font = Enum.Font.GothamBold
	placementStatusLabel.TextSize = 11
	placementStatusLabel.TextXAlignment = Enum.TextXAlignment.Center

	targetHealthLabel = createLabel(catalogPanel, "TargetHealth", "")
	targetHealthLabel.Position = UDim2.fromOffset(14, 146)
	targetHealthLabel.Size = UDim2.new(1, -28, 0, 16)
	targetHealthLabel.Font = Enum.Font.GothamMedium
	targetHealthLabel.TextSize = 10
	targetHealthLabel.TextColor3 = TEXT
	targetHealthLabel.TextXAlignment = Enum.TextXAlignment.Center
	targetHealthLabel.Visible = false

	local controls = createLabel(
		catalogPanel,
		"Controls",
		"B fermer  •  Molette naviguer  •  R tourner  •  T réparer  •  X détruire  •  Échap annuler"
	)
	controls.AnchorPoint = Vector2.new(0.5, 1)
	controls.Position = UDim2.new(0.5, 0, 1, -3)
	controls.Size = UDim2.new(1, -24, 0, 14)
	controls.TextSize = 9
	controls.TextColor3 = TEXT
	controls.TextXAlignment = Enum.TextXAlignment.Center

	local manualButton = createButton(screenGui, "SurvivalManual", "MANUEL [H]")
	manualButton.AnchorPoint = Vector2.new(1, 0)
	manualButton.Position = UDim2.new(1, -20, 0, 108)
	manualButton.Size = UDim2.fromOffset(125, 34)
	manualButton.TextSize = 10
	manualPanel = Instance.new("Frame")
	manualPanel.Name = "SurvivalManualConstruction"
	manualPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	manualPanel.Position = UDim2.fromScale(0.5, 0.5)
	manualPanel.Size = UDim2.new(0.8, 0, 0, 330)
	manualPanel.BackgroundColor3 = PANEL
	manualPanel.BorderSizePixel = 0
	manualPanel.Visible = false
	manualPanel.Parent = screenGui
	createCorner(manualPanel, 10)
	createStroke(manualPanel, STROKE, 1, 0.05)
	local manualTitle = createLabel(manualPanel, "Title", "MANUEL DE SURVIE — CONSTRUCTION")
	manualTitle.Position = UDim2.fromOffset(18, 12)
	manualTitle.Size = UDim2.new(1, -36, 0, 28)
	manualTitle.Font = Enum.Font.GothamBold
	manualTitle.TextSize = 16
	manualTitle.TextXAlignment = Enum.TextXAlignment.Left
	local manualText = createLabel(manualPanel, "Instructions", "")
	manualText.Position = UDim2.fromOffset(18, 48)
	manualText.Size = UDim2.new(1, -36, 1, -104)
	manualText.Font = Enum.Font.Gotham
	manualText.TextSize = 13
	manualText.TextWrapped = true
	manualText.TextYAlignment = Enum.TextYAlignment.Top
	manualText.TextXAlignment = Enum.TextXAlignment.Left
	manualText.Text = table.concat({
		"• Ctrl + molette : choisir une construction. La molette seule reste reservee au hub de ressources.",
		"• Clic droit : construire à l'emplacement de l'aperçu.",
		"• R : tourner une pièce.",
		"• T : réparer une structure visée.",
		"• X : détruire une structure visée.",
		"• Les sols suivent une grille commune. Pour un mur ou une porte, vise une case de sol : le côté le plus proche du curseur détermine le bord d'accrochage.",
		"• Un bord déjà occupé ne peut pas recevoir un second mur. Vise la case de sol voisine pour prolonger le mur ou former un angle.",
		"",
		"CONSTRUCTIONS DISPONIBLES :",
	}, "\n")
	for _, config in ipairs(structures) do
		manualText.Text ..= string.format("\n%s — %s", config.DisplayName, formatCost(config))
	end
	local closeManual = createButton(manualPanel, "Close", "FERMER")
	closeManual.AnchorPoint = Vector2.new(1, 1)
	closeManual.Position = UDim2.new(1, -16, 1, -14)
	closeManual.Size = UDim2.fromOffset(100, 34)
	closeManual.Activated:Connect(function()
		manualPanel.Visible = false
	end)
	manualButton.Activated:Connect(function()
		manualPanel.Visible = not manualPanel.Visible
	end)

	touchActions = Instance.new("Frame")
	touchActions.Name = "TouchBuildingActions"
	touchActions.AnchorPoint = Vector2.new(1, 0.5)
	touchActions.Position = UDim2.new(1, -14, 0.3, 0)
	touchActions.Size = UDim2.fromOffset(106, 244)
	touchActions.BackgroundTransparency = 1
	touchActions.Visible = false
	touchActions.Parent = screenGui

	local touchLayout = Instance.new("UIListLayout")
	touchLayout.FillDirection = Enum.FillDirection.Vertical
	touchLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	touchLayout.Padding = UDim.new(0, 6)
	touchLayout.Parent = touchActions

	touchActionButton = createButton(touchActions, "PerformAction", "PLACER")
	touchActionButton.Size = UDim2.fromOffset(106, 42)
	touchActionButton.Activated:Connect(performCurrentAction)

	touchRotateButton = createButton(touchActions, "Rotate", "TOURNER")
	touchRotateButton.Size = UDim2.fromOffset(106, 42)
	touchRotateButton.Activated:Connect(rotatePreview)

	local repairButton = createButton(touchActions, "Repair", "RÉPARER")
	repairButton.Size = UDim2.fromOffset(106, 42)
	repairButton.Activated:Connect(function()
		setMode(MODE_REPAIR)
	end)

	local destroyButton = createButton(touchActions, "Destroy", "DÉTRUIRE")
	destroyButton.Size = UDim2.fromOffset(106, 42)
	destroyButton.Activated:Connect(function()
		setMode(MODE_DESTROY)
	end)

	local leaveButton = createButton(touchActions, "Leave", "QUITTER")
	leaveButton.Size = UDim2.fromOffset(106, 42)
	leaveButton.Activated:Connect(function()
		BuildingController:SetActive(false)
	end)
end

function BuildingController:UpdateCatalog()
	for structureId, view in pairs(catalogButtons) do
		local config = view.Config
		local isSelected = structureId == selectedStructureId
		view.Button.Text = string.format("%s\n%s", config.DisplayName, formatCost(config))
		view.Button.TextColor3 = TEXT
		view.Button.TextTransparency = 0
		view.Stroke.Color = isSelected and GOLD or STROKE
		view.Stroke.Thickness = isSelected and 1.25 or 1
		view.Stroke.Transparency = isSelected and 0.25 or 0.1
	end
end

function BuildingController:SetActive(shouldActivate)
	shouldActivate = shouldActivate == true
	if shouldActivate and player:GetAttribute("SaveDataLoadFailed") == true then
		showFeedback(
			"Sauvegarde indisponible : active les services API de Studio puis relance le test.",
			false
		)
		return
	end
	if shouldActivate and player:GetAttribute("SaveDataLoaded") ~= true then
		showFeedback("Attends la fin du chargement de tes données.", false)
		return
	end
	local openModalName = shouldActivate and getOpenModalName() or nil
	if openModalName then
		showFeedback("Ferme " .. openModalName .. " avant de construire.", false)
		return
	end
	if isActive == shouldActivate then
		return
	end
	isActive = shouldActivate
	catalogPanel.Visible = false
	touchActions.Visible = isActive and UserInputService.TouchEnabled
	toggleButton.Text = isActive and "FERMER [B]" or "CONSTRUIRE [B]"
	toggleButton.BackgroundColor3 = isActive and PANEL_HOVER or BLACK

	if isActive then
		if not selectedStructureId and structures[1] then
			selectedStructureId = structures[1].Id
		end
		rotationIndex = 0
		setMode(MODE_PLACE)
		requestInventory()
		requestBuildingState()
		if lastInputIsGamepad() then
			local selectedView = catalogButtons[selectedStructureId]
			GuiService.SelectedObject = selectedView and selectedView.Button or nil
		end
	else
		local selectedObject = GuiService.SelectedObject
		if selectedObject and screenGui and selectedObject:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = nil
		end
		currentMode = MODE_PLACE
		destroyPreview()
		clearTarget()
	end
end

function BuildingController:BindInputs()
	ContextActionService:UnbindAction(BUILDING_WHEEL_ACTION)
	ContextActionService:BindActionAtPriority(
		BUILDING_WHEEL_ACTION,
		function(_actionName, inputState, inputObject)
			local controlHeld = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			if not isActive or not controlHeld or UserInputService:GetFocusedTextBox() then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Change then
				if inputObject.Position.Z > 0 then
					selectAdjacentStructure(1)
				elseif inputObject.Position.Z < 0 then
					selectAdjacentStructure(-1)
				end
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value + 2,
		Enum.UserInputType.MouseWheel
	)

	UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
		if UserInputService:GetFocusedTextBox() then
			return
		end

		if isActive
			and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB)
		then
			self:SetActive(false)
			return
		end
		local actionClick = currentMode == MODE_PLACE
			and input.UserInputType == Enum.UserInputType.MouseButton2
			or currentMode ~= MODE_PLACE
				and input.UserInputType == Enum.UserInputType.MouseButton1
		if isActive and actionClick then
			local overButton, overPlayerGui = getPointerGuiState(input.Position)
			if not overButton and (not gameProcessedEvent or overPlayerGui) then
				performCurrentAction()
			end
			return
		end
		if gameProcessedEvent then
			return
		end

		if input.KeyCode == Enum.KeyCode.H then
			manualPanel.Visible = not manualPanel.Visible
			return
		end
		if input.KeyCode == Enum.KeyCode.B or input.KeyCode == Enum.KeyCode.ButtonY then
			self:SetActive(not isActive)
			return
		end
		if not isActive then
			return
		end

		if input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonR1 then
			rotatePreview()
		elseif input.KeyCode == Enum.KeyCode.T or input.KeyCode == Enum.KeyCode.ButtonL2 then
			setMode(MODE_REPAIR)
		elseif input.KeyCode == Enum.KeyCode.X or input.KeyCode == Enum.KeyCode.ButtonL1 then
			setMode(MODE_DESTROY)
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			performCurrentAction()
		end
	end)
end

function BuildingController:Init()
	structures = BuildingsConfig.GetAll()
	if structures[1] then
		selectedStructureId = structures[1].Id
	else
		warn("[BuildingController] BuildingsConfig ne contient aucune structure.")
	end

	local oldPreviewFolder = Workspace:FindFirstChild(PREVIEW_FOLDER_NAME)
	if oldPreviewFolder then
		oldPreviewFolder:Destroy()
	end
	previewFolder = Instance.new("Folder")
	previewFolder.Name = PREVIEW_FOLDER_NAME
	previewFolder.Parent = Workspace

	targetHighlight = Instance.new("Highlight")
	targetHighlight.Name = "BuildingTarget"
	targetHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	targetHighlight.FillTransparency = 0.78
	targetHighlight.OutlineTransparency = 0.05
	targetHighlight.Parent = previewFolder

	createInterface()
	self:UpdateCatalog()
	print("[BuildingController] Initialisé")
end

function BuildingController:Start()
	self:BindInputs()

	InventoryUpdated.OnClientEvent:Connect(function(inventory)
		if type(inventory) ~= "table" then
			return
		end
		currentInventory = inventory
		rebuildInventoryAmounts(inventory)
		self:UpdateCatalog()
	end)

	BuildingFeedback.OnClientEvent:Connect(function(eventName, payload)
		payload = type(payload) == "table" and payload or {}
		local isSuccess = eventName == "Placed"
			or eventName == "Repaired"
			or eventName == "Destroyed"
			or eventName == "Success"
		local message = payload.Message
			or (isSuccess and "Action de construction effectuée.")
			or "Action de construction refusée."
		showFeedback(message, isSuccess)
		if isSuccess then
			requestInventory()
		end
	end)

	player.CharacterAdded:Connect(function()
		if isActive then
			self:SetActive(false)
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not isActive then
			return
		end
		local openModalName = getOpenModalName()
		if openModalName then
			self:SetActive(false)
			showFeedback("Mode construction fermé : " .. openModalName .. " est ouvert.", false)
			return
		end
		if currentMode == MODE_PLACE then
			updatePlacementPreview()
		else
			updateActionTarget()
		end
	end)

	requestInventory()
	requestBuildingState()
	print("[BuildingController] Démarré")
end

return BuildingController
