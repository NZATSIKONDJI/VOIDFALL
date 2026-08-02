local InventoryService = require(script.Parent.InventoryService)

local ToolService = {}

local toolAlternatives = {
	Axe = { "Axe", "StoneAxe" },
	Pickaxe = { "Pickaxe", "StonePickaxe" },
	Hammer = { "Hammer", "CopperHammer" },
	Knife = { "Knife" },
}

function ToolService:HasRequiredTool(player, toolId)
	if toolId == nil then
		return true
	end

	for _, candidateId in ipairs(toolAlternatives[toolId] or { toolId }) do
		if InventoryService:HasItem(player, candidateId, 1) then
			return true
		end
	end
	return false
end

function ToolService:Init()
	print("[ToolService] Initialisé")
end

function ToolService:Start()
	print("[ToolService] Démarré")
end

return ToolService
