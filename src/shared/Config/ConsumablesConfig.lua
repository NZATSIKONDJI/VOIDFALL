local ItemsConfig = require(
	script.Parent:WaitForChild("ItemsConfig")
)

local ConsumablesConfig = {}

for itemId, itemData in pairs(ItemsConfig) do
	if type(itemData) == "table"
		and itemData.Category == "Consumable"
	then
		ConsumablesConfig[itemId] = {
			DisplayName = itemData.DisplayName,
			Effects = itemData.Consumable,
		}
	end
end

return ConsumablesConfig