local UserInputService = game:GetService("UserInputService")

print("[InputTest] Script démarré")

UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end

	print(
		"[InputTest] Touche exacte :",
		input.KeyCode.Name,
		"processed =",
		gameProcessedEvent
	)

	if input.KeyCode == Enum.KeyCode.I
		or input.KeyCode == Enum.KeyCode.Tab
		or input.KeyCode == Enum.KeyCode.Backquote
	then
		print("[InputTest] Touche inventaire détectée")
	end
end)