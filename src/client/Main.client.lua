local SprintController = require(
	script.Parent.Controllers.SprintController
)

local HUDController = require(
	script.Parent.Controllers.HUDController
)

local ConsumableController = require(
	script.Parent.Controllers.ConsumableController
)

local InventoryController = require(
	script.Parent.Controllers.InventoryController
)

local ResourceController = require(
	script.Parent.Controllers.ResourceController
)

local CraftController = require(
	script.Parent.Controllers.CraftController
)

local BuildingController = require(
	script.Parent.Controllers.BuildingController
)

local controllers = {
	SprintController,
	HUDController,
	ConsumableController,
	InventoryController,
	ResourceController,
	CraftController,
	BuildingController,
}

for _, controller in ipairs(controllers) do
	if controller.Init then
		controller:Init()
	end
end

for _, controller in ipairs(controllers) do
	if controller.Start then
		controller:Start()
	end
end

print("=== VOIDFALL CLIENT READY ===")
