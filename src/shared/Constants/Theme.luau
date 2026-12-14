--!strict
-- UI design tokens. Charcoal + warm gold barber-shop identity.

return table.freeze({
	Colors = table.freeze({
		Background = Color3.fromRGB(28, 28, 32),
		Panel = Color3.fromRGB(40, 40, 46),
		PanelLight = Color3.fromRGB(54, 54, 62),
		Gold = Color3.fromRGB(212, 175, 90),
		Text = Color3.fromRGB(245, 245, 245),
		TextMuted = Color3.fromRGB(160, 160, 170),
		Success = Color3.fromRGB(86, 176, 110),
		Danger = Color3.fromRGB(196, 78, 78),
		Info = Color3.fromRGB(90, 150, 220),
	}),
	Fonts = table.freeze({
		Regular = Enum.Font.GothamMedium,
		Bold = Enum.Font.GothamBold,
	}),
	CornerRadius = UDim.new(0, 12),
	Padding = 12,
	MinTouchTarget = 48, -- px, for mobile / controller
})
