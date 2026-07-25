local StatBar = require(script.Parent.Parent.Components.StatBar)

local SurvivalHUD = {}
SurvivalHUD.__index = SurvivalHUD

function SurvivalHUD.new(playerGui)
	local self = setmetatable({}, SurvivalHUD)

	self.Gui = Instance.new("ScreenGui")
	self.Gui.Name = "SurvivalHUD"
	self.Gui.ResetOnSpawn = false
	self.Gui.IgnoreGuiInset = true
	self.Gui.Parent = playerGui

	self.Container = Instance.new("Frame")
	self.Container.Name = "StatsContainer"
	self.Container.AnchorPoint = Vector2.new(0, 1)
	self.Container.Position = UDim2.fromScale(0.025, 0.96)
	self.Container.Size = UDim2.fromOffset(280, 0)
	self.Container.AutomaticSize = Enum.AutomaticSize.Y
	self.Container.BackgroundTransparency = 1
	self.Container.Parent = self.Gui

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	listLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	listLayout.Padding = UDim.new(0, 6)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = self.Container

	self.Bars = {}

	self.Bars.Health = StatBar.new(self.Container, {
		Name = "Santé",
		Icon = "+",
		Color = Color3.fromRGB(196, 65, 65),
		LayoutOrder = 1,
	})

	self.Bars.Hunger = StatBar.new(self.Container, {
		Name = "Faim",
		Icon = "F",
		Color = Color3.fromRGB(196, 135, 58),
		LayoutOrder = 2,
	})

	self.Bars.Thirst = StatBar.new(self.Container, {
		Name = "Soif",
		Icon = "S",
		Color = Color3.fromRGB(62, 141, 196),
		LayoutOrder = 3,
	})

	self.Bars.Stamina = StatBar.new(self.Container, {
		Name = "Endurance",
		Icon = "E",
		Color = Color3.fromRGB(207, 188, 67),
		LayoutOrder = 4,
	})

	return self
end

function SurvivalHUD:SetStat(statName, currentValue, maxValue)
	local bar = self.Bars[statName]

	if not bar then
		warn("[SurvivalHUD] Barre introuvable :", statName)
		return
	end

	bar:SetValue(currentValue, maxValue)
end

function SurvivalHUD:SetBarVisible(statName, isVisible)
	local bar = self.Bars[statName]

	if bar then
		bar:SetVisible(isVisible)
	end
end

function SurvivalHUD:Destroy()
	for _, bar in pairs(self.Bars) do
		bar:Destroy()
	end

	self.Gui:Destroy()
end

return SurvivalHUD