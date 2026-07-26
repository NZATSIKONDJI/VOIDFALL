local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local PlayerService = require(script.Parent.PlayerService)
local StatService = require(script.Parent.StatService)

local SurvivalService = {}

-- Perte par seconde
local HUNGER_DRAIN_PER_SECOND = 0.25
local THIRST_DRAIN_PER_SECOND = 0.35

-- Dégâts lorsqu'une statistique atteint zéro
local STARVATION_DAMAGE = 5
local DEHYDRATION_DAMAGE = 8

-- Intervalle entre les dégâts
local DAMAGE_INTERVAL = 2

-- Évite de faire les calculs à chaque frame
local UPDATE_INTERVAL = 0.25

local updateAccumulator = 0
local damageTimers = {}

local function createDamageTimer(player)
	damageTimers[player] = {
		Hunger = 0,
		Thirst = 0,
	}
end

local function getDamageTimer(player)
	local timer = damageTimers[player]

	if not timer then
		createDamageTimer(player)
		timer = damageTimers[player]
	end

	return timer
end

local function isPlayerAlive(player)
	local data = PlayerService:GetPlayerData(player)

	if not data or data.Health <= 0 then
		return false
	end

	local character = player.Character
	if not character then
		return false
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")

	return humanoid ~= nil and humanoid.Health > 0
end

function SurvivalService:UpdateNeeds(player, deltaTime)
	local data = PlayerService:GetPlayerData(player)
	if not data then
		return
	end

	if data.Health <= 0 then
		return
	end

	StatService:ReduceHunger(
		player,
		HUNGER_DRAIN_PER_SECOND * deltaTime
	)

	StatService:ReduceThirst(
		player,
		THIRST_DRAIN_PER_SECOND * deltaTime
	)
end

function SurvivalService:UpdateDamage(player, deltaTime)
	local data = PlayerService:GetPlayerData(player)
	if not data then
		return
	end

	if not isPlayerAlive(player) then
		return
	end

	local timers = getDamageTimer(player)

	if data.Hunger <= 0 then
		timers.Hunger += deltaTime

		if timers.Hunger >= DAMAGE_INTERVAL then
			timers.Hunger -= DAMAGE_INTERVAL

			StatService:DamagePlayer(
				player,
				STARVATION_DAMAGE
			)
		end
	else
		timers.Hunger = 0
	end

	if data.Thirst <= 0 then
		timers.Thirst += deltaTime

		if timers.Thirst >= DAMAGE_INTERVAL then
			timers.Thirst -= DAMAGE_INTERVAL

			StatService:DamagePlayer(
				player,
				DEHYDRATION_DAMAGE
			)
		end
	else
		timers.Thirst = 0
	end
end

function SurvivalService:UpdatePlayer(player, deltaTime)
	self:UpdateNeeds(player, deltaTime)
	self:UpdateDamage(player, deltaTime)
end

function SurvivalService:OnPlayerAdded(player)
	createDamageTimer(player)

	player.CharacterAdded:Connect(function()
		local timers = getDamageTimer(player)

		timers.Hunger = 0
		timers.Thirst = 0
	end)
end

function SurvivalService:OnPlayerRemoving(player)
	damageTimers[player] = nil
end

function SurvivalService:Init()
	print("[SurvivalService] Initialisé")
end

function SurvivalService:Start()
	for _, player in ipairs(Players:GetPlayers()) do
		self:OnPlayerAdded(player)
	end

	Players.PlayerAdded:Connect(function(player)
		self:OnPlayerAdded(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:OnPlayerRemoving(player)
	end)

	RunService.Heartbeat:Connect(function(deltaTime)
		updateAccumulator += deltaTime

		if updateAccumulator < UPDATE_INTERVAL then
			return
		end

		local elapsedTime = updateAccumulator
		updateAccumulator = 0

		for _, player in ipairs(Players:GetPlayers()) do
			self:UpdatePlayer(player, elapsedTime)
		end
	end)

	print("[SurvivalService] Démarré")
end

return SurvivalService