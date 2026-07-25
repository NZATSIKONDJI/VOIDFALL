local Players = game:GetService("Players")

local SurvivalHUD = require(script.Parent.Parent.UI.SurvivalHUD)

local HUDController = {}

local player = Players.LocalPlayer

local hud
local connections = {}

local STAT_CONFIG = {
	Health = {
		CurrentAttribute = "Health",
		MaxAttribute = "MaxHealth",
	},

	Hunger = {
		CurrentAttribute = "Hunger",
		MaxAttribute = "MaxHunger",
	},

	Thirst = {
		CurrentAttribute = "Thirst",
		MaxAttribute = "MaxThirst",
	},

	Stamina = {
		CurrentAttribute = "Stamina",
		MaxAttribute = "MaxStamina",
	},
}

local function disconnectConnections()
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end

	table.clear(connections)
end

local function getAttributeNumber(attributeName, fallback)
	local value = player:GetAttribute(attributeName)

	if type(value) ~= "number" then
		return fallback
	end

	return value
end

local function updateStat(statName)
	local config = STAT_CONFIG[statName]

	if not config or not hud then
		return
	end

	local maxValue = getAttributeNumber(config.MaxAttribute, 100)
	local currentValue = getAttributeNumber(
		config.CurrentAttribute,
		maxValue
	)

	hud:SetStat(statName, currentValue, maxValue)
end

local function updateAllStats()
	for statName in pairs(STAT_CONFIG) do
		updateStat(statName)
	end
end

function HUDController:Init()
	local playerGui = player:WaitForChild("PlayerGui")

	local oldHud = playerGui:FindFirstChild("SurvivalHUD")

	if oldHud then
		oldHud:Destroy()
	end

	hud = SurvivalHUD.new(playerGui)

	print("[HUDController] Initialisé")
end

function HUDController:Start()
	disconnectConnections()

	for statName, config in pairs(STAT_CONFIG) do
		table.insert(
			connections,
			player:GetAttributeChangedSignal(
				config.CurrentAttribute
			):Connect(function()
				updateStat(statName)
			end)
		)

		table.insert(
			connections,
			player:GetAttributeChangedSignal(
				config.MaxAttribute
			):Connect(function()
				updateStat(statName)
			end)
		)
	end

	updateAllStats()

	print("[HUDController] Démarré")
end

return HUDController