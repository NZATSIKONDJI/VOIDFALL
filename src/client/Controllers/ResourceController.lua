local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local ResourceController = {}
local HUD_TEXT_COLOR = Color3.fromRGB(255, 255, 255)

local feedbackRemote = ReplicatedStorage
	:WaitForChild("Network")
	:WaitForChild("ResourceFeedback")

local screenGui
local messageLabel
local messageToken = 0
local harvestAnimationTrack

local rarityColors = {
	Common = Color3.fromRGB(205, 205, 195),
	Uncommon = Color3.fromRGB(100, 220, 115),
	Rare = Color3.fromRGB(90, 155, 255),
	Epic = Color3.fromRGB(190, 105, 255),
	Legendary = Color3.fromRGB(255, 184, 62),
}

local function showMessage(message, _color)
	messageToken += 1
	local token = messageToken
	messageLabel.Text = message
	messageLabel.TextColor3 = HUD_TEXT_COLOR
	messageLabel.Visible = true
	messageLabel.TextTransparency = 0

	task.delay(2.25, function()
		if token ~= messageToken then
			return
		end
		local tween = TweenService:Create(
			messageLabel,
			TweenInfo.new(0.35),
			{ TextTransparency = 1 }
		)
		tween:Play()
		tween.Completed:Wait()
		if token == messageToken then
			messageLabel.Visible = false
		end
	end)
end

local function flashNode(node)
	if typeof(node) ~= "Instance" or not node:IsA("BasePart") then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Adornee = node
	highlight.FillColor = Color3.fromRGB(255, 226, 116)
	highlight.FillTransparency = 0.15
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = node
	TweenService:Create(highlight, TweenInfo.new(0.2), { FillTransparency = 1 }):Play()
	task.delay(0.25, function()
		highlight:Destroy()
	end)
end

local function playSound(node, soundId)
	if typeof(node) ~= "Instance" or type(soundId) ~= "string" or soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = string.find(soundId, "rbxassetid://", 1, true) and soundId or "rbxassetid://" .. soundId
	sound.RollOffMaxDistance = 45
	sound.Volume = 0.65
	sound.Parent = node
	sound:Play()
	Debris:AddItem(sound, 6)
end

local function emitFragments(node, color, amount)
	if typeof(node) ~= "Instance" or not node:IsA("BasePart") then
		return
	end
	for _ = 1, amount do
		local fragment = Instance.new("Part")
		fragment.Shape = Enum.PartType.Ball
		fragment.Material = Enum.Material.Neon
		fragment.Color = typeof(color) == "Color3" and color or node.Color
		fragment.Size = Vector3.new(0.18, 0.18, 0.18)
		fragment.Anchored = true
		fragment.CanCollide = false
		fragment.CanQuery = false
		fragment.Position = node.Position
		fragment.Parent = workspace
		local offset = Vector3.new(math.random(-30, 30) / 10, math.random(10, 35) / 10, math.random(-30, 30) / 10)
		TweenService:Create(fragment, TweenInfo.new(0.45, Enum.EasingStyle.Quad), {
			Position = fragment.Position + offset,
			Transparency = 1,
			Size = Vector3.zero,
		}):Play()
		Debris:AddItem(fragment, 0.5)
	end
end

local function stopHarvestAnimation()
	if harvestAnimationTrack then
		harvestAnimationTrack:Stop(0.15)
		harvestAnimationTrack = nil
	end
end

local function playHarvestAnimation(prompt)
	stopHarvestAnimation()
	local node = prompt and prompt.Parent
	local animationId = node and node:GetAttribute("HarvestAnimationId")
	if type(animationId) ~= "string" or animationId == "" then
		return
	end
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if humanoid and not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	if not animator then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = string.find(animationId, "rbxassetid://", 1, true) and animationId or "rbxassetid://" .. animationId
	harvestAnimationTrack = animator:LoadAnimation(animation)
	harvestAnimationTrack.Looped = true
	harvestAnimationTrack:Play(0.15)
	animation:Destroy()
end

local function formatDrops(drops)
	local parts = {}
	for _, drop in ipairs(drops or {}) do
		table.insert(parts, string.format("%s x%d", tostring(drop.ItemId), drop.Quantity or 0))
	end
	if #parts > 0 then
		return table.concat(parts, ", ")
	end
	if Players.LocalPlayer:GetAttribute("Inventory_BackpackEquipped") ~= true then
		return "Inventaire plein — équipe un sac à dos (+15)"
	end
	return "Inventaire plein"
end

function ResourceController:Init()
	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ResourceHUD"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	messageLabel = Instance.new("TextLabel")
	messageLabel.Name = "HarvestMessage"
	messageLabel.AnchorPoint = Vector2.new(0.5, 0)
	messageLabel.Position = UDim2.fromScale(0.5, 0.12)
	messageLabel.Size = UDim2.fromOffset(520, 46)
	messageLabel.BackgroundColor3 = Color3.fromRGB(18, 21, 18)
	messageLabel.BackgroundTransparency = 0.2
	messageLabel.TextColor3 = HUD_TEXT_COLOR
	messageLabel.TextSize = 17
	messageLabel.Font = Enum.Font.GothamBold
	messageLabel.Visible = false
	messageLabel.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = messageLabel
	print("[ResourceController] Initialisé")
end

function ResourceController:Start()
	feedbackRemote.OnClientEvent:Connect(function(eventName, payload)
		payload = type(payload) == "table" and payload or {}
		if eventName == "Hit" then
			flashNode(payload.Node)
			emitFragments(payload.Node, payload.EffectColor, 5)
			playSound(payload.Node, payload.SoundId)
			showMessage(
				string.format("%s : %d/%d PV", payload.ResourceId or "Ressource", payload.Health or 0, payload.MaxHealth or 0),
				Color3.fromRGB(245, 222, 135)
			)
		elseif eventName == "Harvested" then
			emitFragments(payload.Node, payload.EffectColor, 14)
			playSound(payload.Node, payload.SoundId)
			showMessage("Récolté : " .. formatDrops(payload.Drops), rarityColors[payload.Rarity] or Color3.fromRGB(143, 224, 137))
		elseif eventName == "Respawn" then
			local node = payload.Node
			if typeof(node) == "Instance" and node:IsA("BasePart") then
				local targetTransparency = tonumber(node:GetAttribute("OriginalTransparency")) or 0
				node.Transparency = 1
				TweenService:Create(node, TweenInfo.new(0.65), { Transparency = targetTransparency }):Play()
			end
		elseif eventName == "Error" then
			showMessage(payload.Message or "Récolte impossible", Color3.fromRGB(239, 119, 105))
		end
	end)
	ProximityPromptService.PromptButtonHoldBegan:Connect(playHarvestAnimation)
	ProximityPromptService.PromptButtonHoldEnded:Connect(stopHarvestAnimation)
	ProximityPromptService.PromptTriggered:Connect(stopHarvestAnimation)
	print("[ResourceController] Démarré")
end

return ResourceController
