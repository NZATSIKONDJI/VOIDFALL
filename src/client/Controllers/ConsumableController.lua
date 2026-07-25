local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConsumableController = {}

local useConsumableRemote = nil
local consumableResultRemote = nil

local initialized = false
local started = false

function ConsumableController:UseConsumable(itemId)
	if not initialized then
		warn(
			"[ConsumableController] Le contrôleur n'est pas initialisé."
		)

		return
	end

	if type(itemId) ~= "string" or itemId == "" then
		warn(
			"[ConsumableController] Identifiant de consommable invalide."
		)

		return
	end

	useConsumableRemote:FireServer(itemId)
end

function ConsumableController:Init()
	if initialized then
		return
	end

	-- Attention : Network se trouve directement dans ReplicatedStorage,
	-- et non dans ReplicatedStorage.Shared.
	local networkFolder = ReplicatedStorage:WaitForChild(
		"Network",
		10
	)

	if not networkFolder then
		error(
			"[ConsumableController] ReplicatedStorage.Network introuvable."
		)
	end

	useConsumableRemote = networkFolder:WaitForChild(
		"UseConsumableRequest",
		10
	)

	if not useConsumableRemote then
		error(
			"[ConsumableController] UseConsumableRequest introuvable dans "
				.. networkFolder:GetFullName()
		)
	end

	if not useConsumableRemote:IsA("RemoteEvent") then
		error(
			"[ConsumableController] UseConsumableRequest doit être un RemoteEvent."
		)
	end

	consumableResultRemote = networkFolder:WaitForChild(
		"ConsumableResult",
		10
	)

	if not consumableResultRemote then
		error(
			"[ConsumableController] ConsumableResult introuvable dans "
				.. networkFolder:GetFullName()
		)
	end

	if not consumableResultRemote:IsA("RemoteEvent") then
		error(
			"[ConsumableController] ConsumableResult doit être un RemoteEvent."
		)
	end

	initialized = true

	print("[ConsumableController] Initialisé")
end

function ConsumableController:Start()
	if started then
		return
	end

	if not initialized then
		error(
			"[ConsumableController] Init doit être exécuté avant Start."
		)
	end

	consumableResultRemote.OnClientEvent:Connect(
		function(result)
			if type(result) ~= "table" then
				warn(
					"[ConsumableController] Résultat serveur invalide."
				)

				return
			end

			local success = result.Success == true
			local message = result.Message or "Aucun message."
			local itemId = result.ItemId or "Inconnu"

			if success then
				print(
					"[ConsumableController]",
					itemId,
					message
				)
			else
				warn(
					"[ConsumableController]",
					itemId,
					message
				)
			end
		end
	)
	 
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
	print("Touche détectée :", input.KeyCode.Name)

	if gameProcessed then
		return
	end

	if input.KeyCode == Enum.KeyCode.One then
		print("Utilisation de Berries")
		self:UseConsumable("Berries")

	elseif input.KeyCode == Enum.KeyCode.Two then
		print("Utilisation de WaterBottle")
		self:UseConsumable("WaterBottle")

	elseif input.KeyCode == Enum.KeyCode.Three then
		print("Utilisation de CookedMeat")
		self:UseConsumable("CookedMeat")
	end
end)
	started = true

	print("[ConsumableController] Démarré")
end

return ConsumableController