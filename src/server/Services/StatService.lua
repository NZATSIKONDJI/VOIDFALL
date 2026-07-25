local PlayerService = require(script.Parent.PlayerService)

local StatService = {}

local function getPlayerData(player)
	if not player then
		warn("[StatService] Joueur invalide")
		return nil
	end

	local data = PlayerService:GetPlayerData(player)

	if not data then
		warn(
			"[StatService] Données introuvables pour "
				.. player.Name
		)

		return nil
	end

	return data
end

local function isValidAmount(amount)
	return type(amount) == "number" and amount > 0
end

local function updateHumanoidHealth(player, health, maxHealth)
	local character = player.Character
	if not character then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	humanoid.MaxHealth = maxHealth
	humanoid.Health = health
end

function StatService:DamagePlayer(player, amount)
	if not isValidAmount(amount) then
		warn("[StatService] Montant de dégâts invalide")
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Health = math.clamp(
		data.Health - amount,
		0,
		data.MaxHealth
	)

	player:SetAttribute("Health", data.Health)

	updateHumanoidHealth(
		player,
		data.Health,
		data.MaxHealth
	)

	if data.Health <= 0 then
		data.IsRunning = false

		player:SetAttribute("IsRunning", false)
	end

	return true
end

function StatService:HealPlayer(player, amount)
	if not isValidAmount(amount) then
		warn("[StatService] Montant de soin invalide")
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	if data.Health <= 0 then
		return false
	end

	data.Health = math.clamp(
		data.Health + amount,
		0,
		data.MaxHealth
	)

	player:SetAttribute("Health", data.Health)

	updateHumanoidHealth(
		player,
		data.Health,
		data.MaxHealth
	)

	return true
end

function StatService:SetHealth(player, value)
	if type(value) ~= "number" then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Health = math.clamp(
		value,
		0,
		data.MaxHealth
	)

	player:SetAttribute("Health", data.Health)

	updateHumanoidHealth(
		player,
		data.Health,
		data.MaxHealth
	)

	if data.Health <= 0 then
		data.IsRunning = false
		player:SetAttribute("IsRunning", false)
	end

	return true
end

function StatService:AddHunger(player, amount)
	if not isValidAmount(amount) then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Hunger = math.clamp(
		data.Hunger + amount,
		0,
		data.MaxHunger
	)

	player:SetAttribute("Hunger", data.Hunger)

	return true
end

function StatService:ReduceHunger(player, amount)
	if not isValidAmount(amount) then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Hunger = math.clamp(
		data.Hunger - amount,
		0,
		data.MaxHunger
	)

	player:SetAttribute("Hunger", data.Hunger)

	return true
end

function StatService:SetHunger(player, value)
	if type(value) ~= "number" then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Hunger = math.clamp(
		value,
		0,
		data.MaxHunger
	)

	player:SetAttribute("Hunger", data.Hunger)

	return true
end

function StatService:AddThirst(player, amount)
	if not isValidAmount(amount) then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Thirst = math.clamp(
		data.Thirst + amount,
		0,
		data.MaxThirst
	)

	player:SetAttribute("Thirst", data.Thirst)

	return true
end

function StatService:ReduceThirst(player, amount)
	if not isValidAmount(amount) then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Thirst = math.clamp(
		data.Thirst - amount,
		0,
		data.MaxThirst
	)

	player:SetAttribute("Thirst", data.Thirst)

	return true
end

function StatService:SetThirst(player, value)
	if type(value) ~= "number" then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Thirst = math.clamp(
		value,
		0,
		data.MaxThirst
	)

	player:SetAttribute("Thirst", data.Thirst)

	return true
end

function StatService:ConsumeStamina(player, amount)
	if not isValidAmount(amount) then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Stamina = math.clamp(
		data.Stamina - amount,
		0,
		data.MaxStamina
	)

	player:SetAttribute("Stamina", data.Stamina)

	if data.Stamina <= 0 then
		data.IsRunning = false

		player:SetAttribute("IsRunning", false)
	end

	return true
end

function StatService:RestoreStamina(player, amount)
	if not isValidAmount(amount) then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Stamina = math.clamp(
		data.Stamina + amount,
		0,
		data.MaxStamina
	)

	player:SetAttribute("Stamina", data.Stamina)

	return true
end

function StatService:SetStamina(player, value)
	if type(value) ~= "number" then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	data.Stamina = math.clamp(
		value,
		0,
		data.MaxStamina
	)

	player:SetAttribute("Stamina", data.Stamina)

	if data.Stamina <= 0 then
		data.IsRunning = false

		player:SetAttribute("IsRunning", false)
	end

	return true
end

function StatService:SetRunning(player, isRunning)
	if type(isRunning) ~= "boolean" then
		return false
	end

	local data = getPlayerData(player)
	if not data then
		return false
	end

	if isRunning and data.Stamina <= 0 then
		data.IsRunning = false

		player:SetAttribute("IsRunning", false)

		return false
	end

	if isRunning and data.Health <= 0 then
		data.IsRunning = false

		player:SetAttribute("IsRunning", false)

		return false
	end

	data.IsRunning = isRunning

	player:SetAttribute(
		"IsRunning",
		data.IsRunning
	)

	return true
end

function StatService:SyncPlayerAttributes(player)
	local data = getPlayerData(player)
	if not data then
		return false
	end

	player:SetAttribute("Health", data.Health)
	player:SetAttribute("MaxHealth", data.MaxHealth)

	player:SetAttribute("Hunger", data.Hunger)
	player:SetAttribute("MaxHunger", data.MaxHunger)

	player:SetAttribute("Thirst", data.Thirst)
	player:SetAttribute("MaxThirst", data.MaxThirst)

	player:SetAttribute("Stamina", data.Stamina)
	player:SetAttribute("MaxStamina", data.MaxStamina)

	player:SetAttribute("IsRunning", data.IsRunning)

	updateHumanoidHealth(
		player,
		data.Health,
		data.MaxHealth
	)

	return true
end

function StatService:Init()
	print("[StatService] Initialisé")
end

function StatService:Start()
	print("[StatService] Démarré")
end

return StatService