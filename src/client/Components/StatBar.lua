local TweenService = game:GetService("TweenService")

local StatBar = {}
StatBar.__index = StatBar

local HUD_BACKGROUND_COLOR = Color3.fromRGB(0, 0, 0)
local HUD_STROKE_COLOR = Color3.fromRGB(48, 48, 48)

local TWEEN_INFO = TweenInfo.new(
	0.15,
	Enum.EasingStyle.Quad,
	Enum.EasingDirection.Out
)

function StatBar.new(parent, config)
	local self = setmetatable({}, StatBar)

	self.Name = config.Name
	self.CurrentTween = nil

	self.Container = Instance.new("Frame")
	self.Container.Name = config.Name .. "Bar"
	self.Container.Size = UDim2.new(1, 0, 0, 34)
	self.Container.BackgroundColor3 = HUD_BACKGROUND_COLOR
	self.Container.BackgroundTransparency = 0
	self.Container.BorderSizePixel = 0
	self.Container.LayoutOrder = config.LayoutOrder or 0
	self.Container.Parent = parent

	local containerCorner = Instance.new("UICorner")
	containerCorner.CornerRadius = UDim.new(0, 7)
	containerCorner.Parent = self.Container

	local containerStroke = Instance.new("UIStroke")
	containerStroke.Color = HUD_STROKE_COLOR
	containerStroke.Transparency = 0.25
	containerStroke.Thickness = 1
	containerStroke.Parent = self.Container

	self.Icon = Instance.new("TextLabel")
	self.Icon.Name = "Icon"
	self.Icon.Position = UDim2.fromOffset(8, 0)
	self.Icon.Size = UDim2.fromOffset(28, 34)
	self.Icon.BackgroundTransparency = 1
	self.Icon.Font = Enum.Font.GothamBold
	self.Icon.Text = config.Icon or ""
	self.Icon.TextColor3 = Color3.fromRGB(255, 255, 255)
	self.Icon.TextSize = 16
	self.Icon.Parent = self.Container

	self.Track = Instance.new("Frame")
	self.Track.Name = "Track"
	self.Track.AnchorPoint = Vector2.new(0, 0.5)
	self.Track.Position = UDim2.new(0, 40, 0.5, 0)
	self.Track.Size = UDim2.new(1, -48, 0, 20)
	self.Track.BackgroundColor3 = HUD_BACKGROUND_COLOR
	self.Track.BorderSizePixel = 0
	self.Track.ClipsDescendants = true
	self.Track.Parent = self.Container

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 5)
	trackCorner.Parent = self.Track

	self.Fill = Instance.new("Frame")
	self.Fill.Name = "Fill"
	self.Fill.Size = UDim2.fromScale(1, 1)
	self.Fill.BackgroundColor3 = config.Color
	self.Fill.BorderSizePixel = 0
	self.Fill.Parent = self.Track

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 5)
	fillCorner.Parent = self.Fill

	self.Label = Instance.new("TextLabel")
	self.Label.Name = "Value"
	self.Label.Size = UDim2.fromScale(1, 1)
	self.Label.BackgroundTransparency = 1
	self.Label.Font = Enum.Font.GothamBold
	self.Label.Text = config.Name
	self.Label.TextColor3 = Color3.fromRGB(255, 255, 255)
	self.Label.TextSize = 11
	self.Label.TextStrokeTransparency = 0.55
	self.Label.ZIndex = 3
	self.Label.Parent = self.Track

	return self
end

function StatBar:SetValue(currentValue, maxValue)
	maxValue = math.max(maxValue, 1)
	currentValue = math.clamp(currentValue, 0, maxValue)

	local percentage = currentValue / maxValue

	self.Label.Text = string.format(
		"%s  %d / %d",
		string.upper(self.Name),
		math.round(currentValue),
		math.round(maxValue)
	)

	if self.CurrentTween then
		self.CurrentTween:Cancel()
	end

	self.CurrentTween = TweenService:Create(
		self.Fill,
		TWEEN_INFO,
		{
			Size = UDim2.fromScale(percentage, 1),
		}
	)

	self.CurrentTween:Play()
end

function StatBar:SetVisible(isVisible)
	self.Container.Visible = isVisible
end

function StatBar:Destroy()
	if self.CurrentTween then
		self.CurrentTween:Cancel()
	end

	self.Container:Destroy()
end

return StatBar
