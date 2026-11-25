local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local InventoryService = require(script.Parent.InventoryService)
local ItemService = require(script.Parent.ItemService)
local SaveService = require(script.Parent.SaveService)
local BuildingsConfig = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("BuildingsConfig")
)
local BuildingModelFactory = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Utils"):WaitForChild("BuildingModelFactory")
)
local ItemsConfig = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("ItemsConfig")
)

local BuildingService = {}

local SECTION_NAME = "Buildings"
local MAX_STRUCTURES_PER_PLAYER = 150
local PLACE_COOLDOWN = 0.2
local ACTION_COOLDOWN = 0.35
local ACTION_DISTANCE = 18
local COLLISION_EPSILON = 0.18
local MAX_SAVED_COORDINATE = 100000

local playerBuildingsFolder
local buildingModelsFolder
local placeBuildingRemote
local buildingActionRemote
local getBuildingStateRemote
local buildingFeedbackRemote
local structureRegistry = {}
local requestTimes = {}

local function getOrCreate(parent, className, name)
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA(className) then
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

local function isFiniteNumber(value)
	return type(value) == "number"
		and value == value
		and math.abs(value) <= MAX_SAVED_COORDINATE
end

local function isFiniteVector3(value)
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function isValidBuildingId(value)
	return type(value) == "string"
		and #value >= 8
		and #value <= 64
		and string.match(value, "^[%w%-_]+$") ~= nil
end

local function getPlayerRoot(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return root
end

local function getUnavailableDataMessage(player)
	if SaveService:GetPlayerLoadState(player) == "Failed" then
		return "Sauvegarde indisponible. Active les services API de Studio puis relance le test."
	end
	return "Tes données sont encore en cours de chargement."
end

local function getPlayerFolder(player, createIfMissing)
	local folderName = tostring(player.UserId)
	local folder = playerBuildingsFolder:FindFirstChild(folderName)
	if not folder and createIfMissing then
		folder = Instance.new("Folder")
		folder.Name = folderName
		folder:SetAttribute("OwnerUserId", player.UserId)
		folder.Parent = playerBuildingsFolder
	end
	return folder
end

local function getStructureCount(player)
	local folder = getPlayerFolder(player, false)
	return folder and #folder:GetChildren() or 0
end

local function snapCoordinate(value, gridSize)
	return math.floor(value / gridSize + 0.5) * gridSize
end

local function snapEdgeToFloor(floor, definition, worldPosition)
	if not floor or not floor.PrimaryPart then
		return nil
	end
	local floorDefinition = BuildingsConfig.Get(floor:GetAttribute("StructureId"))
	if not floorDefinition or floorDefinition.Id ~= "Floor" then
		return nil
	end
	local localPoint = floor.PrimaryPart.CFrame:PointToObjectSpace(worldPosition)
	local floorRotation = tonumber(floor:GetAttribute("RotationIndex")) or 0
	local halfX, halfZ = floorDefinition.Size.X / 2, floorDefinition.Size.Z / 2
	local distanceToXEdge = halfX - math.abs(localPoint.X)
	local distanceToZEdge = halfZ - math.abs(localPoint.Z)
	local x, z, placementRotation
	local inset = (tonumber(definition.Size.Z) or 0) / 2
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

local function normalizeRotationIndex(rotationIndex, rotationStep)
	rotationIndex = tonumber(rotationIndex)
	if not isFiniteNumber(rotationIndex)
		or rotationIndex ~= math.floor(rotationIndex)
	then
		return nil
	end

	local stepCount = math.max(1, math.floor(360 / rotationStep))
	return rotationIndex % stepCount
end

local function hasNoBuildAttribute(instance)
	local current = instance
	while current and current ~= Workspace do
		if current:GetAttribute("NoBuild") == true then
			return true
		end
		current = current.Parent
	end
	return false
end

local function findStructureAncestor(instance)
	local current = instance
	while current and current ~= playerBuildingsFolder do
		if current:IsA("Model") and current:GetAttribute("BuildingId") then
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

local function getRoofRaycastExclusions(player)
	local excluded = {}
	local folder = getPlayerFolder(player, false)
	if not folder then
		return excluded
	end

	for _, structure in ipairs(folder:GetChildren()) do
		local structureId = structure:GetAttribute("StructureId")
		if structureId ~= "Floor" then
			table.insert(excluded, structure)
		end
	end
	return excluded
end

local function validatePlacementSupport(
	player,
	definition,
	supportPart,
	snappedX,
	snappedZ,
	rotationIndex
)
	if findCharacterAncestor(supportPart) then
		return false, "Impossible de construire sur un personnage."
	end

	local resourcesFolder = Workspace:FindFirstChild("Resources")
	if resourcesFolder and supportPart:IsDescendantOf(resourcesFolder) then
		return false, "Impossible de construire sur une ressource."
	end

	local supportStructure = findStructureAncestor(supportPart)
	local placementType = definition.PlacementType
	if not supportStructure then
		if placementType == "Ground" or placementType == "Surface" then
			return true, nil
		end
		return false, "Cette structure doit être fixée à un sol."
	end

	local supportDefinition = BuildingsConfig.Get(supportStructure:GetAttribute("StructureId"))
	if not supportDefinition or not supportStructure.PrimaryPart then
		return false, "Support de construction invalide."
	end
	if placementType == "Ground" and (definition.Id == "Wall" or definition.Id == "Door") then
		return true, nil
	end
	if supportStructure:GetAttribute("OwnerUserId") ~= player.UserId then
		return false, "Ce sol ne t'appartient pas."
	end
	if placementType == "Ground" then
		return false, "Cette structure doit être posée directement sur le terrain."
	end
	if supportDefinition.Id ~= "Floor" then
		return false, "Utilise un sol comme support."
	end

	local localPoint = supportStructure.PrimaryPart.CFrame:PointToObjectSpace(
		Vector3.new(snappedX, supportStructure.PrimaryPart.Position.Y, snappedZ)
	)
	local halfX = supportDefinition.Size.X / 2
	local halfZ = supportDefinition.Size.Z / 2
	local tolerance = definition.GridSize / 2 + 0.2
	local insideSupport = math.abs(localPoint.X) <= halfX + tolerance
		and math.abs(localPoint.Z) <= halfZ + tolerance
	-- Walls and doors attach to the floor perimeter; their snapped anchor can
	-- fall just beyond the footprint. Validate them against an edge below.
	if placementType ~= "Edge" and not insideSupport then
		return false, "Le point de fixation dépasse du support."
	end

	if placementType == "Roof" then
		local centered = math.abs(localPoint.X) <= tolerance
			and math.abs(localPoint.Z) <= tolerance
		return centered, centered and nil or "Le toit doit être centré sur le sol."
	end

	if placementType == "Edge" then
		local onEdgeX = math.abs(math.abs(localPoint.X) - halfX) <= tolerance
		local onEdgeZ = math.abs(math.abs(localPoint.Z) - halfZ) <= tolerance
		local centeredOnXEdge = onEdgeX and math.abs(localPoint.Z) <= tolerance
		local centeredOnZEdge = onEdgeZ and math.abs(localPoint.X) <= tolerance
		if not centeredOnXEdge and not centeredOnZEdge then
			return false, "Le mur ou la porte doit être centré sur un bord."
		end

		local supportRotation = tonumber(supportStructure:GetAttribute("RotationIndex")) or 0
		local sameAxis = rotationIndex % 2 == supportRotation % 2
		local aligned = (centeredOnZEdge and sameAxis)
			or (centeredOnXEdge and not sameAxis)
		return aligned, aligned and nil or "Tourne la pièce pour l'aligner avec ce bord."
	end

	if placementType == "Surface" then
		local candidateCFrame = CFrame.new(snappedX, supportStructure.PrimaryPart.Position.Y, snappedZ)
			* CFrame.Angles(0, math.rad(rotationIndex * definition.RotationStep), 0)
		for _, localCorner in ipairs({
			Vector3.new(-definition.Size.X / 2, 0, -definition.Size.Z / 2),
			Vector3.new(-definition.Size.X / 2, 0, definition.Size.Z / 2),
			Vector3.new(definition.Size.X / 2, 0, -definition.Size.Z / 2),
			Vector3.new(definition.Size.X / 2, 0, definition.Size.Z / 2),
		}) do
			local worldCorner = candidateCFrame:PointToWorldSpace(localCorner)
			local supportCorner = supportStructure.PrimaryPart.CFrame:PointToObjectSpace(worldCorner)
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

local function validateGroundFootprint(player, definition, placementCFrame, baseY, supportPart)
	if definition.PlacementType ~= "Ground" and definition.PlacementType ~= "Surface" then
		return true, nil
	end
	if findStructureAncestor(supportPart) then
		return true, nil
	end

	local insetX = math.min(0.2, definition.Size.X / 4)
	local insetZ = math.min(0.2, definition.Size.Z / 4)
	local halfX = math.max(0, definition.Size.X / 2 - insetX)
	local halfZ = math.max(0, definition.Size.Z / 2 - insetZ)
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { player.Character }
	raycastParams.IgnoreWater = false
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
			raycastParams
		)
		if not result
			or result.Normal.Y < 0.7
			or result.Material == Enum.Material.Water
			or math.abs(result.Position.Y - baseY) > 0.35
			or hasNoBuildAttribute(result.Instance)
			or findCharacterAncestor(result.Instance)
			or findStructureAncestor(result.Instance)
			or (resourcesFolder and result.Instance:IsDescendantOf(resourcesFolder))
		then
			return false, "Toute la base de la structure doit reposer sur un terrain plat."
		end
	end
	return true, nil
end

local function canProcess(player, requestType, cooldown)
	local now = os.clock()
	local playerRequests = requestTimes[player]
	if not playerRequests then
		playerRequests = {}
		requestTimes[player] = playerRequests
	end

	local previous = playerRequests[requestType] or 0
	if now - previous < cooldown then
		return false
	end
	playerRequests[requestType] = now
	return true
end

local function getMissingResource(player, cost)
	for itemId, amount in pairs(cost or {}) do
		if not InventoryService:HasItem(player, itemId, amount) then
			local itemData = ItemsConfig.GetItem(itemId)
			return itemData and itemData.DisplayName or itemId
		end
	end
	return nil
end

local function restoreResources(player, removed)
	local fullyRestored = true
	for itemId, amount in pairs(removed) do
		if not InventoryService:RestoreItem(player, itemId, amount) then
			fullyRestored = false
			warn("[BuildingService] Remboursement incomplet :", player.Name, itemId, amount)
		end
	end
	return fullyRestored
end

local function consumeResources(player, cost)
	local missingResource = getMissingResource(player, cost)
	if missingResource then
		return false, missingResource
	end

	local removed = {}
	for itemId, amount in pairs(cost or {}) do
		if amount > 0 then
			if not InventoryService:RemoveItem(player, itemId, amount) then
				restoreResources(player, removed)
				return false, itemId
			end
			removed[itemId] = amount
		end
	end
	return true, removed
end

local function createHealthDisplay(model)
	local root = model.PrimaryPart
	if not root then
		return
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "BuildingHealth"
	billboard.Adornee = root
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 45
	billboard.Size = UDim2.fromOffset(110, 13)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0)
	billboard.Enabled = false
	billboard.Parent = root

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	background.BorderSizePixel = 0
	background.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = background

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(196, 65, 65)
	fill.BorderSizePixel = 0
	fill.Parent = background

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 4)
	fillCorner.Parent = fill
end

local function updateHealthDisplay(model)
	local root = model.PrimaryPart
	local billboard = root and root:FindFirstChild("BuildingHealth")
	local background = billboard and billboard:FindFirstChild("Background")
	local fill = background and background:FindFirstChild("Fill")
	if not billboard or not fill then
		return
	end

	local health = tonumber(model:GetAttribute("Health")) or 0
	local maxHealth = math.max(1, tonumber(model:GetAttribute("MaxHealth")) or 1)
	local ratio = math.clamp(health / maxHealth, 0, 1)
	fill.Size = UDim2.fromScale(ratio, 1)
	billboard.Enabled = ratio < 1
end

local function sanitizeModel(model, definition)
	local isProceduralFallback = model:GetAttribute("ProceduralFallback") == true

	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("Script")
			or descendant:IsA("LocalScript")
			or descendant:IsA("ModuleScript")
			or descendant:IsA("ProximityPrompt")
			or descendant:IsA("ClickDetector")
		then
			descendant:Destroy()
		end
	end

	local root = model:FindFirstChild("Root")
	if not root or not root:IsA("BasePart") then
		root = Instance.new("Part")
		root.Name = "Root"
		root.Size = Vector3.new(
			math.max(0.2, definition.Size.X),
			0.2,
			math.max(0.2, definition.Size.Z)
		)
		root.CFrame = model:GetPivot() * CFrame.new(0, -definition.Size.Y / 2, 0)
		root.Parent = model
	end

	model.PrimaryPart = root
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanTouch = false
			descendant.Massless = true
			if descendant == root then
				descendant.Transparency = 1
				descendant.CanCollide = false
				descendant.CanQuery = false
			elseif not isProceduralFallback then
				-- Les FBX/OBJ importés arrivent parfois avec toutes leurs collisions
				-- désactivées. Les structures finales doivent rester détectables et
				-- solides, sauf choix explicite sur une pièce décorative.
				descendant.CanQuery = true
				descendant.CanCollide = descendant:GetAttribute("BuildingCanCollide") ~= false
			end
		end
	end
	return model
end

local function hasVisibleBuildingPart(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart")
			and descendant.Name ~= "Root"
			and descendant.Transparency < 1
		then
			return true
		end
	end
	return false
end

local function createStructureModel(definition)
	local template = buildingModelsFolder:FindFirstChild(definition.ModelName or definition.Id)
	local model

	if template and (template:IsA("Model") or template:IsA("BasePart")) then
		local cloned, cloneOrError = pcall(function()
			if template:IsA("Model") then
				return template:Clone()
			end

			local wrappedModel = Instance.new("Model")
			wrappedModel.Name = definition.ModelName or definition.Id
			local part = template:Clone()
			part.Parent = wrappedModel
			return wrappedModel
		end)
		if cloned then
			model = cloneOrError
		else
			warn(
				"[BuildingService] Clone du modèle personnalisé impossible, fallback utilisé :",
				definition.Id,
				cloneOrError
			)
		end
	end

	if model and not hasVisibleBuildingPart(model) then
		warn(
			"[BuildingService] Modèle personnalisé vide ou invisible, fallback utilisé :",
			definition.Id
		)
		model:Destroy()
		model = nil
	end

	if not model then
		model = BuildingModelFactory.Create(definition)
	end

	if not model or not model:IsA("Model") then
		error("Le modèle de construction est invalide : " .. definition.Id)
	end
	return sanitizeModel(model, definition)
end

local function registerStructure(model, definition, ownerUserId, buildingId, health, rotationIndex)
	model.Name = definition.Id .. "_" .. string.sub(buildingId, 1, 8)
	model:SetAttribute("BuildingId", buildingId)
	model:SetAttribute("StructureId", definition.Id)
	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("Health", math.clamp(health or definition.MaxHealth, 0, definition.MaxHealth))
	model:SetAttribute("MaxHealth", definition.MaxHealth)
	model:SetAttribute("RotationIndex", rotationIndex)
	model:SetAttribute("SchemaVersion", 1)
	structureRegistry[buildingId] = model
	createHealthDisplay(model)
	updateHealthDisplay(model)
end

local function getCanonicalPlacement(player, definition, requestedBasePosition, rotationIndex)
	if not isFiniteVector3(requestedBasePosition) then
		return nil, nil, "Position invalide."
	end

	local normalizedRotation = normalizeRotationIndex(rotationIndex, definition.RotationStep)
	if normalizedRotation == nil then
		return nil, nil, "Rotation invalide."
	end

	local root = getPlayerRoot(player)
	if not root then
		return nil, nil, "Personnage indisponible."
	end

	local gridSize = definition.GridSize
	local snappedX = snapCoordinate(requestedBasePosition.X, gridSize)
	local snappedZ = snapCoordinate(requestedBasePosition.Z, gridSize)
	local rayHeight = math.max(12, definition.Size.Y + 4)
	local rayX = definition.PlacementType == "Edge" and requestedBasePosition.X or snappedX
	local rayZ = definition.PlacementType == "Edge" and requestedBasePosition.Z or snappedZ
	local rayOrigin = Vector3.new(rayX, requestedBasePosition.Y + rayHeight, rayZ)
	local rayDirection = Vector3.new(0, -(rayHeight + 8), 0)
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	local raycastExclusions = { player.Character }
	if (definition.Id == "Wall" or definition.Id == "Door") and playerBuildingsFolder then
		for _, ownerFolder in ipairs(playerBuildingsFolder:GetChildren()) do
			for _, structure in ipairs(ownerFolder:GetChildren()) do
				local structureDefinition = BuildingsConfig.Get(
					structure:GetAttribute("StructureId")
				)
				if structureDefinition
					and (structureDefinition.Id == "Wall" or structureDefinition.Id == "Door")
				then
					table.insert(raycastExclusions, structure)
				end
			end
		end
	end
	if definition.PlacementType == "Roof" then
		for _, structure in ipairs(getRoofRaycastExclusions(player)) do
			table.insert(raycastExclusions, structure)
		end
	end
	raycastParams.FilterDescendantsInstances = raycastExclusions
	raycastParams.IgnoreWater = false

	local result = Workspace:Raycast(rayOrigin, rayDirection, raycastParams)
	if not result or result.Normal.Y < 0.7 then
		return nil, nil, "La structure doit être posée sur une surface suffisamment plane."
	end
	if result.Material == Enum.Material.Water then
		return nil, nil, "Impossible de construire directement sur l'eau."
	end
	if hasNoBuildAttribute(result.Instance) then
		return nil, nil, "La construction est interdite dans cette zone."
	end
	if definition.PlacementType == "Edge" then
		local floor = findStructureAncestor(result.Instance)
		local edgeX, edgeZ, edgeRotation = snapEdgeToFloor(floor, definition, requestedBasePosition)
		if edgeX then
			snappedX, snappedZ = edgeX, edgeZ
			normalizedRotation = edgeRotation
		end
	end
	local validSupport, supportError = validatePlacementSupport(
		player,
		definition,
		result.Instance,
		snappedX,
		snappedZ,
		normalizedRotation
	)
	if not validSupport then
		return nil, nil, supportError
	end

	local supportStructure = findStructureAncestor(result.Instance)
	local baseY = result.Position.Y
	if supportStructure and supportStructure.PrimaryPart then
		local supportDefinition = BuildingsConfig.Get(supportStructure:GetAttribute("StructureId"))
		if supportDefinition then
			if definition.PlacementType == "Edge" then
				baseY = supportStructure.PrimaryPart.Position.Y + supportDefinition.Size.Y
			elseif definition.PlacementType == "Roof" then
				baseY = supportStructure.PrimaryPart.Position.Y
					+ supportDefinition.Size.Y
					+ (tonumber(definition.SupportHeight) or 6)
			end
		end
	end
	local basePosition = Vector3.new(snappedX, baseY, snappedZ)
	if math.abs(basePosition.Y - requestedBasePosition.Y) > 0.75 then
		return nil, nil, "La hauteur de placement est invalide."
	end
	if (root.Position - basePosition).Magnitude > definition.MaxDistance then
		return nil, nil, "La position est trop éloignée."
	end

	local lineParams = RaycastParams.new()
	lineParams.FilterType = Enum.RaycastFilterType.Exclude
	local lineExclusions = {
		player.Character,
		supportStructure or result.Instance,
	}
	if definition.PlacementType == "Roof" then
		for _, structure in ipairs(getRoofRaycastExclusions(player)) do
			table.insert(lineExclusions, structure)
		end
	end
	lineParams.FilterDescendantsInstances = lineExclusions
	local targetPosition = basePosition + Vector3.new(0, definition.Size.Y / 2, 0)
	local lineOffset = targetPosition - root.Position
	local obstruction = Workspace:Raycast(root.Position, lineOffset, lineParams)
	if obstruction and obstruction.Distance < lineOffset.Magnitude - 0.5 then
		return nil, nil, "Un obstacle bloque la ligne de construction."
	end

	local angle = math.rad(normalizedRotation * definition.RotationStep)
	local placementCFrame = CFrame.new(basePosition) * CFrame.Angles(0, angle, 0)
	local footprintValid, footprintError = validateGroundFootprint(
		player,
		definition,
		placementCFrame,
		basePosition.Y,
		result.Instance
	)
	if not footprintValid then
		return nil, nil, footprintError
	end
	return placementCFrame, normalizedRotation, nil, result.Instance
end

local function hasBlockingCollision(player, definition, placementCFrame, supportPart)
	local configuredCollisionSize = definition.CollisionSize or definition.Size
	local collisionSize = Vector3.new(
		math.max(0.1, configuredCollisionSize.X - COLLISION_EPSILON),
		math.max(0.1, configuredCollisionSize.Y - COLLISION_EPSILON),
		math.max(0.1, configuredCollisionSize.Z - COLLISION_EPSILON)
	)
	local collisionCFrame = placementCFrame * CFrame.new(0, definition.Size.Y / 2, 0)
	local filter = { player.Character }
	local supportStructure = supportPart and findStructureAncestor(supportPart)
	if supportStructure then
		local isGroundWall = (definition.Id == "Wall" or definition.Id == "Door")
			and definition.PlacementType == "Ground"
		local supportId = supportStructure:GetAttribute("StructureId")
		if not isGroundWall or supportId == "Floor" then
			table.insert(filter, supportStructure)
		end
	elseif supportPart then
		table.insert(filter, supportPart)
	end

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = filter
	overlapParams.RespectCanCollide = false

	for _, part in ipairs(Workspace:GetPartBoundsInBox(collisionCFrame, collisionSize, overlapParams)) do
		if part:GetAttribute("BuildIgnore") ~= true
			and part:GetAttribute("IgnoreBuildingCollision") ~= true
		then
			return true, part
		end
	end
	return false, nil
end

function BuildingService:PlaceBuilding(player, structureId, requestedBasePosition, rotationIndex)
	if not SaveService:IsPlayerLoaded(player) then
		return false, getUnavailableDataMessage(player)
	end
	if not canProcess(player, "Place", PLACE_COOLDOWN) then
		return false, "Placement trop rapide."
	end

	local definition = BuildingsConfig.Get(structureId)
	if not definition then
		return false, "Structure inconnue."
	end
	if getStructureCount(player) >= MAX_STRUCTURES_PER_PLAYER then
		return false, "Limite de structures atteinte."
	end
	if definition.RequiresHammer and not ItemService:HasRequiredTool(player, "Hammer") then
		return false, "Sélectionne un marteau dans la barre rapide."
	end

	local placementCFrame, normalizedRotation, placementError, supportPart =
		getCanonicalPlacement(player, definition, requestedBasePosition, rotationIndex)
	if not placementCFrame then
		return false, placementError
	end

	local collides = hasBlockingCollision(player, definition, placementCFrame, supportPart)
	if collides then
		return false, "Une autre construction ou un obstacle occupe cette position."
	end

	local consumed, removedOrMissing = consumeResources(player, definition.Cost)
	if not consumed then
		return false, "Ressource manquante : " .. tostring(removedOrMissing) .. "."
	end

	local buildingId = HttpService:GenerateGUID(false)
	local createdModel
	local created, modelOrError = pcall(function()
		createdModel = createStructureModel(definition)
		local model = createdModel
		model:PivotTo(placementCFrame)
		model.Parent = getPlayerFolder(player, true)
		registerStructure(
			model,
			definition,
			player.UserId,
			buildingId,
			definition.MaxHealth,
			normalizedRotation
		)
		return model
	end)

	if not created then
		structureRegistry[buildingId] = nil
		if createdModel then
			createdModel:Destroy()
		end
		local fullyRestored = restoreResources(player, removedOrMissing)
		warn("[BuildingService] Création impossible :", modelOrError)
		return false, fullyRestored
			and "La structure n'a pas pu être créée. Ressources remboursées."
			or "Création impossible et remboursement incomplet : libère de la place."
	end

	SaveService:MarkDirty(player, SECTION_NAME)
	player:SetAttribute("Buildings_Count", getStructureCount(player))
	return true, definition.DisplayName .. " construit.", {
		BuildingId = buildingId,
		Structure = modelOrError,
	}
end

local function validateOwnedStructure(player, buildingId)
	if type(buildingId) ~= "string" then
		return nil, nil, "Structure invalide."
	end

	local model = structureRegistry[buildingId]
	if not model or not model:IsDescendantOf(playerBuildingsFolder) then
		return nil, nil, "Structure introuvable."
	end
	if model:GetAttribute("OwnerUserId") ~= player.UserId then
		return nil, nil, "Cette structure ne t'appartient pas."
	end

	local root = getPlayerRoot(player)
	local modelRoot = model.PrimaryPart
	if not root or not modelRoot or (root.Position - modelRoot.Position).Magnitude > ACTION_DISTANCE then
		return nil, nil, "Approche-toi de la structure."
	end

	local definition = BuildingsConfig.Get(model:GetAttribute("StructureId"))
	if not definition then
		return nil, nil, "Configuration de structure introuvable."
	end
	return model, definition, nil
end

function BuildingService:RepairBuilding(player, buildingId)
	local model, definition, validationError = validateOwnedStructure(player, buildingId)
	if not model then
		return false, validationError
	end
	if definition.RequiresHammer and not ItemService:HasRequiredTool(player, "Hammer") then
		return false, "Sélectionne un marteau pour réparer."
	end

	local health = tonumber(model:GetAttribute("Health")) or 0
	if health >= definition.MaxHealth then
		return false, "Cette structure est déjà en parfait état."
	end

	local consumed, removedOrMissing = consumeResources(player, definition.RepairCost)
	if not consumed then
		return false, "Ressource de réparation manquante : " .. tostring(removedOrMissing) .. "."
	end

	model:SetAttribute("Health", definition.MaxHealth)
	updateHealthDisplay(model)
	SaveService:MarkDirty(player, SECTION_NAME)
	return true, definition.DisplayName .. " réparé.", {
		Health = definition.MaxHealth,
		MaxHealth = definition.MaxHealth,
	}
end

function BuildingService:DestroyBuilding(player, buildingId)
	local model, definition, validationError = validateOwnedStructure(player, buildingId)
	if not model then
		return false, validationError
	end
	if definition.RequiresHammer and not ItemService:HasRequiredTool(player, "Hammer") then
		return false, "Sélectionne un marteau pour démonter."
	end

	structureRegistry[buildingId] = nil
	model:Destroy()
	SaveService:MarkDirty(player, SECTION_NAME)
	player:SetAttribute("Buildings_Count", getStructureCount(player))
	return true, definition.DisplayName .. " détruit."
end

function BuildingService:HandleAction(player, action, buildingId)
	if not SaveService:IsPlayerLoaded(player) then
		return false, getUnavailableDataMessage(player)
	end
	if not canProcess(player, "Action", ACTION_COOLDOWN) then
		return false, "Action trop rapide."
	end
	if action == "Repair" then
		return self:RepairBuilding(player, buildingId)
	elseif action == "Destroy" then
		return self:DestroyBuilding(player, buildingId)
	end
	return false, "Action inconnue."
end

function BuildingService:DamageStructure(buildingId, amount)
	local model
	if type(buildingId) == "string" then
		model = structureRegistry[buildingId]
	else
		model = buildingId
	end
	if not model or not model:IsA("Model") or not model:IsDescendantOf(playerBuildingsFolder) then
		return false
	end
	local registeredId = model:GetAttribute("BuildingId")
	if not isValidBuildingId(registeredId) or structureRegistry[registeredId] ~= model then
		return false
	end

	amount = tonumber(amount)
	if not isFiniteNumber(amount) or amount <= 0 then
		return false
	end
	amount = math.min(amount, 1000000)

	local health = math.max(0, (tonumber(model:GetAttribute("Health")) or 0) - amount)
	model:SetAttribute("Health", health)
	updateHealthDisplay(model)

	local ownerUserId = tonumber(model:GetAttribute("OwnerUserId"))
	local owner = ownerUserId and ownerUserId > 0
		and Players:GetPlayerByUserId(ownerUserId)
		or nil
	if owner then
		SaveService:MarkDirty(owner, SECTION_NAME)
	end

	if health <= 0 then
		local id = registeredId
		structureRegistry[id] = nil
		model:Destroy()
		if owner then
			owner:SetAttribute("Buildings_Count", getStructureCount(owner))
			buildingFeedbackRemote:FireClient(owner, "Destroyed", {
				BuildingId = id,
				Message = "Une de tes structures a été détruite.",
			})
		end
	end
	return true
end

function BuildingService:SerializePlayerBuildings(player)
	local serialized = {
		SchemaVersion = 1,
		Structures = {},
	}
	local folder = getPlayerFolder(player, false)
	if not folder then
		return serialized
	end

	for _, model in ipairs(folder:GetChildren()) do
		local root = model:IsA("Model") and model.PrimaryPart
		local definition = BuildingsConfig.Get(model:GetAttribute("StructureId"))
		if root and definition and #serialized.Structures < MAX_STRUCTURES_PER_PLAYER then
			local position = root.Position
			table.insert(serialized.Structures, {
				BuildingId = model:GetAttribute("BuildingId"),
				StructureId = definition.Id,
				Position = {
					X = position.X,
					Y = position.Y,
					Z = position.Z,
				},
				RotationIndex = model:GetAttribute("RotationIndex") or 0,
				Health = model:GetAttribute("Health") or definition.MaxHealth,
			})
		end
	end
	return serialized
end

function BuildingService:LoadPlayerBuildings(player, savedData)
	local oldFolder = getPlayerFolder(player, false)
	if oldFolder then
		for _, model in ipairs(oldFolder:GetChildren()) do
			structureRegistry[model:GetAttribute("BuildingId")] = nil
		end
		oldFolder:Destroy()
	end

	local folder = getPlayerFolder(player, true)
	local structures = type(savedData) == "table" and savedData.Structures or {}
	if type(structures) ~= "table" then
		structures = {}
	end
	local loadedCount = 0

	for _, savedStructure in ipairs(structures) do
		if loadedCount >= MAX_STRUCTURES_PER_PLAYER then
			break
		end
		local definition = type(savedStructure) == "table"
			and BuildingsConfig.Get(savedStructure.StructureId)
		local positionData = type(savedStructure) == "table" and savedStructure.Position
		local position = type(positionData) == "table" and Vector3.new(
			tonumber(positionData.X) or math.huge,
			tonumber(positionData.Y) or math.huge,
			tonumber(positionData.Z) or math.huge
		)

		if definition and isFiniteVector3(position) then
			local rotationIndex = normalizeRotationIndex(
				savedStructure.RotationIndex or 0,
				definition.RotationStep
			) or 0
			local angle = math.rad(rotationIndex * definition.RotationStep)
			local placementCFrame = CFrame.new(position) * CFrame.Angles(0, angle, 0)
			local buildingId = isValidBuildingId(savedStructure.BuildingId)
				and savedStructure.BuildingId
				or HttpService:GenerateGUID(false)
			if structureRegistry[buildingId] then
				buildingId = HttpService:GenerateGUID(false)
			end
			local savedHealth = tonumber(savedStructure.Health)
			local health = isFiniteNumber(savedHealth)
				and math.clamp(savedHealth, 1, definition.MaxHealth)
				or definition.MaxHealth

			local loadedModel
			local success, modelOrError = pcall(function()
				loadedModel = createStructureModel(definition)
				local model = loadedModel
				model:PivotTo(placementCFrame)
				model.Parent = folder
				registerStructure(
					model,
					definition,
					player.UserId,
					buildingId,
					health,
					rotationIndex
				)
				return model
			end)
			if success then
				loadedCount += 1
			else
				structureRegistry[buildingId] = nil
				if loadedModel then
					loadedModel:Destroy()
				end
				warn("[BuildingService] Structure sauvegardée ignorée :", modelOrError)
			end
		end
	end

	player:SetAttribute("Buildings_Loaded", true)
	player:SetAttribute("Buildings_Count", loadedCount)
	print("[BuildingService]", loadedCount, "structures chargées pour", player.Name)
end

function BuildingService:UnloadPlayerBuildings(player)
	requestTimes[player] = nil
	local folder = getPlayerFolder(player, false)
	if folder then
		for _, model in ipairs(folder:GetChildren()) do
			structureRegistry[model:GetAttribute("BuildingId")] = nil
		end
		folder:Destroy()
	end
	player:SetAttribute("Buildings_Loaded", false)
end

function BuildingService:Init()
	local networkFolder = getOrCreate(ReplicatedStorage, "Folder", "Network")
	buildingModelsFolder = getOrCreate(ReplicatedStorage, "Folder", "BuildingModels")
	playerBuildingsFolder = getOrCreate(Workspace, "Folder", "PlayerBuildings")
	placeBuildingRemote = getOrCreate(networkFolder, "RemoteFunction", "PlaceBuilding")
	buildingActionRemote = getOrCreate(networkFolder, "RemoteFunction", "BuildingAction")
	getBuildingStateRemote = getOrCreate(networkFolder, "RemoteFunction", "GetBuildingState")
	buildingFeedbackRemote = getOrCreate(networkFolder, "RemoteEvent", "BuildingFeedback")

	SaveService:RegisterSection(SECTION_NAME, {
		Load = function(player, data)
			self:LoadPlayerBuildings(player, data)
		end,
		Save = function(player)
			return self:SerializePlayerBuildings(player)
		end,
		Unload = function(player)
			self:UnloadPlayerBuildings(player)
		end,
	})

	print("[BuildingService] Initialisé")
end

function BuildingService:Start()
	placeBuildingRemote.OnServerInvoke = function(player, structureId, basePosition, rotationIndex)
		local called, success, message, payload = pcall(
			self.PlaceBuilding,
			self,
			player,
			structureId,
			basePosition,
			rotationIndex
		)
		if not called then
			warn("[BuildingService] Erreur de placement :", success)
			return false, "Erreur interne pendant le placement."
		end
		return success, message, payload
	end

	buildingActionRemote.OnServerInvoke = function(player, action, buildingId)
		local called, success, message, payload = pcall(
			self.HandleAction,
			self,
			player,
			action,
			buildingId
		)
		if not called then
			warn("[BuildingService] Erreur d'action :", success)
			return false, "Erreur interne pendant l'action."
		end
		return success, message, payload
	end

	getBuildingStateRemote.OnServerInvoke = function(player)
		return {
			Loaded = SaveService:IsPlayerLoaded(player),
			LoadState = SaveService:GetPlayerLoadState(player),
			Count = getStructureCount(player),
			Maximum = MAX_STRUCTURES_PER_PLAYER,
		}
	end

	Players.PlayerRemoving:Connect(function(player)
		requestTimes[player] = nil
	end)
	print("[BuildingService] Démarré")
end

return BuildingService
