local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryService = require(script.Parent.InventoryService)
local PlayerService = require(script.Parent.PlayerService)
local StatService = require(script.Parent.StatService)

local ConsumableService = {}

local USE_COOLDOWN = 0.5

local playerCooldowns = {}

local useConsumableRemote = nil
local consumableResultRemote = nil

-- Chargement du fichier de configuration
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")

print("===== CONTENU DE REPLICATEDSTORAGE.SHARED.CONFIG =====")

for _, child in ipairs(ConfigFolder:GetChildren()) do
	print(
		"[ConsumableService] Élément trouvé :",
		"[" .. child.Name .. "]",
		child.ClassName,
		child:GetFullName()
	)
end

local ConsumablesConfigModule =
	ConfigFolder:FindFirstChild("ConsumablesConfig")

-- Solution temporaire si le fichier n'a pas exactement le bon nom
if not ConsumablesConfigModule then
	for _, child in ipairs(ConfigFolder:GetChildren()) do
		if child:IsA("ModuleScript") then
			ConsumablesConfigModule = child

			warn(
				"[ConsumableService] Le module de configuration s'appelle ["
					.. child.Name
					.. "] au lieu de [ConsumablesConfig]."
			)

			break
		end
	end
end

if not ConsumablesConfigModule then
	error(
		"[ConsumableService] Aucun ModuleScript trouvé dans "
			.. ConfigFolder:GetFullName()
	)
end

if not ConsumablesConfigModule:IsA("ModuleScript") then
	error(
		"[ConsumableService] "
			.. ConsumablesConfigModule:GetFullName()
			.. " doit être un ModuleScript."
	)
end

print(
	"[ConsumableService] Configuration chargée :",
	ConsumablesConfigModule:GetFullName()
)

local ConsumablesConfig = require(ConsumablesConfigModule)

local function getOrCreateFolder(parent, folderName)
	local existingObject = parent:FindFirstChild(folderName)

	if existingObject then
		if existingObject:IsA("Folder") then
			return existingObject
		end

		warn(
			"[ConsumableService] "
				.. existingObject:GetFullName()
				.. " n'est pas un Folder. Remplacement en cours."
		)

		existingObject:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = folderName
	folder.Parent = parent

	return folder
end

local function getOrCreateRemoteEvent(parent, remoteName)
	local existingObject = parent:FindFirstChild(remoteName)

	if existingObject then
		if existingObject:IsA("RemoteEvent") then
			return existingObject
		end

		warn(
			"[ConsumableService] "
				.. existingObject:GetFullName()
				.. " n'est pas un RemoteEvent. Remplacement en cours."
		)

		existingObject:Destroy()
	end

	local remoteEvent = Instance.new("RemoteEvent")
	remoteEvent.Name = remoteName
	remoteEvent.Parent = parent

	return remoteEvent
end

local function sendResult(player, success, message, itemId)
	if not consumableResultRemote then
		warn(
			"[ConsumableService] ConsumableResult n'est pas initialisé."
		)

		return
	end

	consumableResultRemote:FireClient(player, {
		Success = success,
		Message = message,
		ItemId = itemId,
	})
end

local function isOnCooldown(player)
	local lastUseTime = playerCooldowns[player]

	if not lastUseTime then
		return false
	end

	return os.clock() - lastUseTime < USE_COOLDOWN
end

local function startCooldown(player)
	playerCooldowns[player] = os.clock()
end

local function canReceiveEffects(player, effects)
	local playerData = PlayerService:GetPlayerData(player)

	if not playerData then
		return false
	end

	if playerData.Health and playerData.Health <= 0 then
		return false
	end

	if
		type(effects.Health) == "number"
		and effects.Health > 0
		and playerData.Health
		and playerData.MaxHealth
		and playerData.Health < playerData.MaxHealth
	then
		return true
	end

	if
		type(effects.Hunger) == "number"
		and effects.Hunger > 0
		and playerData.Hunger
		and playerData.MaxHunger
		and playerData.Hunger < playerData.MaxHunger
	then
		return true
	end

	if
		type(effects.Thirst) == "number"
		and effects.Thirst > 0
		and playerData.Thirst
		and playerData.MaxThirst
		and playerData.Thirst < playerData.MaxThirst
	then
		return true
	end

	if
		type(effects.Stamina) == "number"
		and effects.Stamina > 0
		and playerData.Stamina
		and playerData.MaxStamina
		and playerData.Stamina < playerData.MaxStamina
	then
		return true
	end

	return false
end

function ConsumableService:ApplyEffects(player, effects)
	if type(effects) ~= "table" then
		return false
	end

	local effectApplied = false

	if type(effects.Health) == "number" and effects.Health > 0 then
		StatService:HealPlayer(player, effects.Health)
		effectApplied = true
	end

	if type(effects.Hunger) == "number" and effects.Hunger > 0 then
		StatService:AddHunger(player, effects.Hunger)
		effectApplied = true
	end

	if type(effects.Thirst) == "number" and effects.Thirst > 0 then
		StatService:AddThirst(player, effects.Thirst)
		effectApplied = true
	end

	if type(effects.Stamina) == "number" and effects.Stamina > 0 then
		StatService:RestoreStamina(player, effects.Stamina)
		effectApplied = true
	end

	return effectApplied
end

function ConsumableService:UseConsumable(player, itemId, slotIndex)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false, "Joueur invalide."
	end

	if type(itemId) ~= "string" then
		return false, "Objet invalide."
	end

	if #itemId == 0 or #itemId > 64 then
		return false, "Identifiant d'objet invalide."
	end

	if type(slotIndex) ~= "number"
		or slotIndex ~= math.floor(slotIndex)
	then
		return false, "Emplacement invalide."
	end

	if isOnCooldown(player) then
		return false, "Action trop rapide."
	end

	startCooldown(player)

	local playerData = PlayerService:GetPlayerData(player)

	if not playerData then
		return false, "Données du joueur indisponibles."
	end

	if playerData.Health and playerData.Health <= 0 then
		return false, "Impossible d'utiliser un objet en étant mort."
	end

	local consumableData = ConsumablesConfig[itemId]

	if not consumableData then
		return false, "Cet objet n'est pas consommable."
	end

	local effects = consumableData.Effects

	if type(effects) ~= "table" then
		return false, "Configuration du consommable invalide."
	end

	local selectedSlot = InventoryService:GetSlot(
		player,
		slotIndex
	)

	if not selectedSlot
		or selectedSlot.ItemId ~= itemId
		or (tonumber(selectedSlot.Quantity) or 0) < 1
	then
		return false, "Tu ne possèdes pas cet objet."
	end

	if not canReceiveEffects(player, effects) then
		return false, "Tes statistiques sont déjà au maximum."
	end

	local itemRemoved = InventoryService:RemoveFromSlot(
		player,
		slotIndex,
		1
	)

	if not itemRemoved then
		return false, "Impossible de retirer l'objet de l'inventaire."
	end

	local effectApplied = self:ApplyEffects(
		player,
		effects
	)

	if not effectApplied then
		InventoryService:AddItem(
			player,
			itemId,
			1
		)

		return false, "Aucun effet n'a pu être appliqué."
	end

	local displayName = consumableData.DisplayName or itemId

	return true, displayName .. " utilisé."
end

function ConsumableService:HandleUseRequest(player, itemId, slotIndex)
	local success, message = self:UseConsumable(
		player,
		itemId,
		slotIndex
	)

	sendResult(
		player,
		success,
		message,
		itemId
	)
end

function ConsumableService:Init()
	print("[ConsumableService] Début de l'initialisation")

	local networkFolder = getOrCreateFolder(
		ReplicatedStorage,
		"Network"
	)

	useConsumableRemote = getOrCreateRemoteEvent(
		networkFolder,
		"UseConsumableRequest"
	)

	consumableResultRemote = getOrCreateRemoteEvent(
		networkFolder,
		"ConsumableResult"
	)

	print(
		"[ConsumableService] RemoteEvents créés dans :",
		networkFolder:GetFullName()
	)

	print("[ConsumableService] Initialisé")
end

function ConsumableService:Start()
	if not useConsumableRemote then
		error(
			"[ConsumableService] UseConsumableRequest n'a pas été initialisé."
		)
	end

	if not consumableResultRemote then
		error(
			"[ConsumableService] ConsumableResult n'a pas été initialisé."
		)
	end

	useConsumableRemote.OnServerEvent:Connect(
		function(player, itemId, slotIndex)
			self:HandleUseRequest(player, itemId, slotIndex)
		end
	)

	Players.PlayerRemoving:Connect(
		function(player)
			playerCooldowns[player] = nil
		end
	)

	print("[ConsumableService] Démarré")
end

function ConsumableService:Start()
	if not useConsumableRemote then
		error(
			"[ConsumableService] UseConsumableRequest n'a pas été initialisé."
		)
	end

	if not consumableResultRemote then
		error(
			"[ConsumableService] ConsumableResult n'a pas été initialisé."
		)
	end

	useConsumableRemote.OnServerEvent:Connect(
		function(player, itemId, slotIndex)
			self:HandleUseRequest(
				player,
				itemId,
				slotIndex
			)
		end
	)

	Players.PlayerRemoving:Connect(
		function(player)
			playerCooldowns[player] = nil
		end
	)

	print("[ConsumableService] Démarré")
end

return ConsumableService
