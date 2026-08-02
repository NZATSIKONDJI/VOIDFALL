local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ResourcesConfig = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("ResourcesConfig")
)
local ToolService = require(script.Parent.ToolService)
local DropService = require(script.Parent.DropService)

local ResourceService = {}

local MAX_DISTANCE = 14
local playerHarvestTimes = {}
local feedbackRemote
local resourcesFolder

local function getOrCreateRemote()
	local network = ReplicatedStorage:FindFirstChild("Network")
	if not network then
		network = Instance.new("Folder")
		network.Name = "Network"
		network.Parent = ReplicatedStorage
	end

	local remote = network:FindFirstChild("ResourceFeedback")
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	if remote then
		remote:Destroy()
	end

	remote = Instance.new("RemoteEvent")
	remote.Name = "ResourceFeedback"
	remote.Parent = network
	return remote
end

local function getRootPart(player)
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function getNodePart(node)
	if node:IsA("BasePart") then
		return node
	end
	if node:IsA("Model") then
		return node.PrimaryPart or node:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function setNodeEnabled(node, enabled)
	for _, descendant in ipairs(node:IsA("BasePart") and { node } or node:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local originalTransparency = tonumber(descendant:GetAttribute("OriginalTransparency")) or 0
			descendant.Transparency = enabled and originalTransparency or 1
			descendant.CanCollide = enabled
			descendant.CanQuery = enabled
		end
	end
	local prompt = node:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		prompt.Enabled = enabled
	end
	node:SetAttribute("Depleted", not enabled)
end

function ResourceService:Harvest(player, node)
	if not node:IsDescendantOf(resourcesFolder) or node:GetAttribute("Depleted") then
		return
	end

	local resourceId = node:GetAttribute("ResourceId")
	local config = ResourcesConfig.Get(resourceId)
	local rootPart = getRootPart(player)
	local nodePart = getNodePart(node)
	if not config or not rootPart or not nodePart or (rootPart.Position - nodePart.Position).Magnitude > MAX_DISTANCE then
		return
	end

	local now = os.clock()
	if now - (playerHarvestTimes[player] or 0) < 0.15 then
		return
	end
	playerHarvestTimes[player] = now

	if not ToolService:HasRequiredTool(player, config.RequiredTool) then
		feedbackRemote:FireClient(player, "Error", {
			Message = "Outil requis : " .. tostring(config.RequiredTool),
		})
		return
	end

	local health = tonumber(node:GetAttribute("Health")) or config.MaxHealth
	health = math.max(0, health - 1)
	node:SetAttribute("Health", health)
	feedbackRemote:FireAllClients("Hit", {
		Node = nodePart,
		Health = health,
		MaxHealth = config.MaxHealth,
		ResourceId = resourceId,
		Rarity = config.Rarity,
		EffectColor = config.EffectColor,
		SoundId = config.HitSoundId,
	})

	if health > 0 then
		return
	end

	setNodeEnabled(node, false)
	local drops = DropService:GiveDrops(player, config.Drops, config.Rarity)
	feedbackRemote:FireClient(player, "Harvested", {
		ResourceId = resourceId,
		Drops = drops,
		Rarity = config.Rarity,
		Node = nodePart,
		EffectColor = config.EffectColor,
		SoundId = config.BreakSoundId,
	})

	task.delay(config.RespawnTime, function()
		if node.Parent then
			node:SetAttribute("Health", config.MaxHealth)
			setNodeEnabled(node, true)
			feedbackRemote:FireAllClients("Respawn", { Node = getNodePart(node) })
		end
	end)
end

function ResourceService:RegisterNode(node)
	local nodePart = getNodePart(node)
	if not nodePart then
		return
	end

	local config = ResourcesConfig.Get(node:GetAttribute("ResourceId"))
	if not config then
		warn("[ResourceService] ResourceId inconnu pour", node:GetFullName())
		return
	end

	node:SetAttribute("Health", config.MaxHealth)
	node:SetAttribute("MaxHealth", config.MaxHealth)
	node:SetAttribute("Rarity", config.Rarity)
	node:SetAttribute("Depleted", false)
	for _, descendant in ipairs(node:IsA("BasePart") and { node } or node:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant:SetAttribute("OriginalTransparency", descendant.Transparency)
		end
	end
	node:SetAttribute("HarvestAnimationId", config.AnimationId or "")
	nodePart:SetAttribute("HarvestAnimationId", config.AnimationId or "")

	local prompt = node:FindFirstChildWhichIsA("ProximityPrompt", true) or Instance.new("ProximityPrompt")
	prompt.ActionText = config.RequiredTool and "Récolter avec " .. config.RequiredTool or "Ramasser"
	prompt.ObjectText = config.DisplayName
	prompt.HoldDuration = config.HarvestTime
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = nodePart
	prompt.Triggered:Connect(function(player)
		self:Harvest(player, node)
	end)
end

function ResourceService:Init()
	feedbackRemote = getOrCreateRemote()
	resourcesFolder = Workspace:FindFirstChild("Resources") or Instance.new("Folder")
	resourcesFolder.Name = "Resources"
	resourcesFolder.Parent = Workspace
	print("[ResourceService] Initialisé")
end

function ResourceService:Start()
	for _, node in ipairs(resourcesFolder:GetChildren()) do
		self:RegisterNode(node)
	end
	resourcesFolder.ChildAdded:Connect(function(node)
		task.defer(function()
			self:RegisterNode(node)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		playerHarvestTimes[player] = nil
	end)
	print("[ResourceService] Démarré")
end

return ResourceService
