local SprintController = require(
	script.Parent.Controllers.SprintController
)

local HUDController = require(
	script.Parent.Controllers.HUDController
)
local ConsumableController = require(
	script.Parent.Controllers.ConsumableController
)

local controllers = {
	SprintController,
	HUDController,
	ConsumableController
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