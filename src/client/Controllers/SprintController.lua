local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SprintController = {}

local ACTION_NAME = "VOIDFALL_Sprint"

local sprintRemote

local function handleSprintAction(_, inputState)
	if inputState == Enum.UserInputState.Begin then
		sprintRemote:FireServer(true)
	elseif inputState == Enum.UserInputState.End then
		sprintRemote:FireServer(false)
	end

	return Enum.ContextActionResult.Sink
end

function SprintController:Init()
	local networkFolder = ReplicatedStorage:WaitForChild("Network")
	sprintRemote = networkFolder:WaitForChild("SprintRequest")

	print("[SprintController] Initialisé")
end

function SprintController:Start()
	ContextActionService:BindAction(
		ACTION_NAME,
		handleSprintAction,
		true,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.ButtonL3
	)

	ContextActionService:SetTitle(ACTION_NAME, "Courir")
	ContextActionService:SetPosition(
		ACTION_NAME,
		UDim2.fromScale(0.82, 0.72)
	)

	print("[SprintController] Démarré")
end

return SprintController