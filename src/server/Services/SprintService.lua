local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PlayerService = require(script.Parent.PlayerService)
local StatService = require(script.Parent.StatService)

local SprintService = {}

local WALK_SPEED = 16
local SPRINT_SPEED = 24

local STAMINA_DRAIN_PER_SECOND = 20
local STAMINA_REGEN_PER_SECOND = 12
local REGEN_DELAY = 1

local sprintRemote
local lastSprintTime = {}

local function getHumanoid(player)
	local character = player.Character
	if not character then
		return nil
	end

	return character:FindFirstChildOfClass("Humanoid")
end

local function isPlayerMoving(humanoid)
	return humanoid.MoveDirection.Magnitude > 0.05
end

local function setWalkSpeed(player, speed)
	local humanoid = getHumanoid(player)
	if humanoid then
		humanoid.WalkSpeed = speed
	end
end

local function createSprintRemote()
	local networkFolder = ReplicatedStorage:FindFirstChild("Network")

	if not networkFolder then
		networkFolder = Instance.new("Folder")
		networkFolder.Name = "Network"
		networkFolder.Parent = ReplicatedStorage
	end

	local existingRemote = networkFolder:FindFirstChild("SprintRequest")

	if existingRemote then
		return existingRemote
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = "SprintRequest"
	remote.Parent = networkFolder

	return remote
end

function SprintService:SetSprinting(player, wantsToSprint)
	local data = PlayerService:GetPlayerData(player)
	if not data then
		return
	end

	local humanoid = getHumanoid(player)
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	if wantsToSprint == true and data.Stamina > 0 then
		StatService:SetRunning(player, true)
		lastSprintTime[player] = os.clock()
	else
		StatService:SetRunning(player, false)
		setWalkSpeed(player, WALK_SPEED)
	end
end

function SprintService:UpdatePlayer(player, deltaTime)
	local data = PlayerService:GetPlayerData(player)
	if not data then
		return
	end

	local humanoid = getHumanoid(player)
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	if data.IsRunning and isPlayerMoving(humanoid) then
		setWalkSpeed(player, SPRINT_SPEED)

		StatService:ConsumeStamina(
			player,
			STAMINA_DRAIN_PER_SECOND * deltaTime
		)

		lastSprintTime[player] = os.clock()

		if data.Stamina <= 0 then
			StatService:SetRunning(player, false)
			setWalkSpeed(player, WALK_SPEED)
		end
	else
		setWalkSpeed(player, WALK_SPEED)

		local lastRun = lastSprintTime[player] or 0
		local canRegenerate = os.clock() - lastRun >= REGEN_DELAY

		if canRegenerate and data.Stamina < data.MaxStamina then
			StatService:RestoreStamina(
				player,
				STAMINA_REGEN_PER_SECOND * deltaTime
			)
		end
	end
end

function SprintService:OnCharacterAdded(player, character)
	local humanoid = character:WaitForChild("Humanoid")

	humanoid.WalkSpeed = WALK_SPEED

	local data = PlayerService:GetPlayerData(player)
	if data then
		data.IsRunning = false
	end
end

function SprintService:Init()
	sprintRemote = createSprintRemote()

	print("[SprintService] Initialisé")
end

function SprintService:Start()
	sprintRemote.OnServerEvent:Connect(function(player, wantsToSprint)
		if type(wantsToSprint) ~= "boolean" then
			return
		end

		self:SetSprinting(player, wantsToSprint)
	end)

	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(character)
			self:OnCharacterAdded(player, character)
		end)
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		player.CharacterAdded:Connect(function(character)
			self:OnCharacterAdded(player, character)
		end)

		if player.Character then
			self:OnCharacterAdded(player, player.Character)
		end
	end

	RunService.Heartbeat:Connect(function(deltaTime)
		for _, player in ipairs(Players:GetPlayers()) do
			self:UpdatePlayer(player, deltaTime)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSprintTime[player] = nil
	end)

	print("[SprintService] Démarré")
end

return SprintService