local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ZoomController = {}

local ZOOM_ACTION = "VOIDFALL_CtrlMouseWheelZoom"
local MIN_FIELD_OF_VIEW = 30
local MAX_FIELD_OF_VIEW = 80
local FIELD_OF_VIEW_STEP = 4

local function isControlDown()
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
end

function ZoomController:HandleMouseWheel(_actionName, inputState, inputObject)
	if inputState ~= Enum.UserInputState.Change
		or not isControlDown()
		or UserInputService:GetFocusedTextBox()
	then
		return Enum.ContextActionResult.Pass
	end

	local camera = Workspace.CurrentCamera
	if camera then
		local wheelDelta = inputObject.Position.Z
		if wheelDelta ~= 0 then
			camera.FieldOfView = math.clamp(
				camera.FieldOfView - math.sign(wheelDelta) * FIELD_OF_VIEW_STEP,
				MIN_FIELD_OF_VIEW,
				MAX_FIELD_OF_VIEW
			)
		end
	end

	return Enum.ContextActionResult.Sink
end

function ZoomController:Start()
	ContextActionService:UnbindAction(ZOOM_ACTION)
	ContextActionService:BindActionAtPriority(
		ZOOM_ACTION,
		function(...)
			return self:HandleMouseWheel(...)
		end,
		false,
		Enum.ContextActionPriority.High.Value + 1,
		Enum.UserInputType.MouseWheel
	)
end

return ZoomController
