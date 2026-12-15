--!strict
-- Haircut minigame + service-outcome tuning. Every service in ServiceConfig must have a stage list here
-- (UnitTests checks this). Sections are the stylised hair pieces on each customer: Top, LeftSide,
-- RightSide, Back and Beard.

export type Tool = {
	Id: string,
	Name: string,
	Icon: string, -- emoji shown on the tool button (no image assets)
	Color: Color3, -- accent colour of the tool button
	Palette: string, -- Folk Stud UI palette name (FolkStudUI.COLOR) for the tool's tiles and store row
	CutLength: number?, -- hair length a hit leaves behind (0..1); nil = styling tool (no length change)
	Effect: string?, -- "Style" | "Volume" | "Wash" for styling tools
	Hint: string, -- what this step of the cut is about, shown instead of naming the tool
}

local rgb = Color3.fromRGB

export type Stage = {
	Tool: string,
	Sections: { string }, -- one hit per entry, in order (a section may repeat)
	Optional: boolean?, -- finishing touch: may be skipped for a smaller satisfaction bonus
}

local tools: { Tool } = {
	{ Id = "Clippers", Name = "Clippers", Icon = "⚡", Palette = "blue", Color = rgb(80, 140, 225), CutLength = 0.35, Hint = "Take the length down" },
	{ Id = "Trimmers", Name = "Trimmers", Icon = "📏", Palette = "purple", Color = rgb(150, 105, 220), CutLength = 0.18, Hint = "Blend and sharpen the lines" },
	{ Id = "Scissors", Name = "Scissors", Icon = "✂️", Palette = "orange", Color = rgb(225, 150, 60), CutLength = 0.6, Hint = "Shape and texture the length" },
	{ Id = "Razor", Name = "Razor", Icon = "🪒", Palette = "crimson", Color = rgb(210, 75, 75), CutLength = 0.04, Hint = "Clean, close finish" },
	{ Id = "Comb", Name = "Comb", Icon = "💇", Palette = "pink", Color = rgb(225, 100, 165), Effect = "Style", Hint = "Neaten and style" },
	{ Id = "Dryer", Name = "Hair Dryer", Icon = "💨", Palette = "hudBlue", Color = rgb(70, 185, 205), Effect = "Volume", Hint = "Dry it and add volume" },
	{ Id = "Shampoo", Name = "Shampoo", Icon = "🧴", Palette = "green", Color = rgb(80, 175, 110), Effect = "Wash", Hint = "Wash and lather" },
}

local toolsById: { [string]: Tool } = {}
for _, tool in tools do
	toolsById[tool.Id] = table.freeze(tool)
end

local SIDES = { "LeftSide", "RightSide", "Back" }

local stages: { [string]: { Stage } } = {
	basic_haircut = {
		{ Tool = "Clippers", Sections = SIDES },
		{ Tool = "Scissors", Sections = { "Top" } },
		{ Tool = "Comb", Sections = { "Top" }, Optional = true },
	},
	buzz_cut = {
		{ Tool = "Clippers", Sections = { "Top", "LeftSide", "RightSide", "Back" } },
	},
	taper = {
		{ Tool = "Clippers", Sections = SIDES },
		{ Tool = "Trimmers", Sections = { "LeftSide", "RightSide" } },
		{ Tool = "Scissors", Sections = { "Top" } },
	},
	fade = {
		{ Tool = "Clippers", Sections = SIDES },
		{ Tool = "Trimmers", Sections = SIDES },
		{ Tool = "Scissors", Sections = { "Top" } },
		{ Tool = "Comb", Sections = { "Top" }, Optional = true },
	},
	skin_fade = {
		{ Tool = "Clippers", Sections = SIDES },
		{ Tool = "Trimmers", Sections = SIDES },
		{ Tool = "Razor", Sections = SIDES },
		{ Tool = "Scissors", Sections = { "Top" } },
	},
	scissor_cut = {
		{ Tool = "Comb", Sections = { "Top" } },
		{ Tool = "Scissors", Sections = { "Top", "LeftSide", "RightSide", "Back" } },
		{ Tool = "Dryer", Sections = { "Top" }, Optional = true },
	},
	hair_styling = {
		{ Tool = "Comb", Sections = { "Top", "LeftSide", "RightSide" } },
		{ Tool = "Dryer", Sections = { "Top", "Back" } },
	},
	hair_washing = {
		{ Tool = "Shampoo", Sections = { "Top", "Back" } },
		{ Tool = "Dryer", Sections = { "Top" } },
	},
	low_taper_fade = {
		{ Tool = "Clippers", Sections = SIDES },
		{ Tool = "Trimmers", Sections = SIDES },
		{ Tool = "Razor", Sections = { "LeftSide", "RightSide" } }, -- takes the temples / neckline to skin
		{ Tool = "Scissors", Sections = { "Top" } },
		{ Tool = "Comb", Sections = { "Top" }, Optional = true },
	},
	burst_fade = {
		{ Tool = "Clippers", Sections = { "LeftSide", "RightSide" } },
		{ Tool = "Trimmers", Sections = { "LeftSide", "RightSide" } },
		{ Tool = "Razor", Sections = { "LeftSide", "RightSide" } },
		{ Tool = "Scissors", Sections = { "Top", "Back" } },
	},
	beard_trim = {
		{ Tool = "Trimmers", Sections = { "Beard", "Beard" } },
		{ Tool = "Comb", Sections = { "Beard" }, Optional = true },
	},
	beard_styling = {
		{ Tool = "Trimmers", Sections = { "Beard" } },
		{ Tool = "Razor", Sections = { "Beard", "Beard" } },
		{ Tool = "Comb", Sections = { "Beard" } },
	},
	premium_package = {
		{ Tool = "Shampoo", Sections = { "Top" } },
		{ Tool = "Clippers", Sections = SIDES },
		{ Tool = "Trimmers", Sections = SIDES },
		{ Tool = "Scissors", Sections = { "Top" } },
		{ Tool = "Dryer", Sections = { "Top" }, Optional = true },
	},
	vip_package = {
		{ Tool = "Shampoo", Sections = { "Top", "Back" } },
		{ Tool = "Clippers", Sections = SIDES },
		{ Tool = "Trimmers", Sections = SIDES },
		{ Tool = "Razor", Sections = { "LeftSide", "RightSide" } },
		{ Tool = "Scissors", Sections = { "Top" } },
		{ Tool = "Trimmers", Sections = { "Beard" } },
		{ Tool = "Dryer", Sections = { "Top" }, Optional = true },
	},
}

return table.freeze({
	Tools = tools,
	ToolsById = toolsById,
	-- Tool tray shown to the player: every tool, in this order (keys 1-7 / D-pad + bumpers).
	TrayOrder = table.freeze({ "Clippers", "Trimmers", "Scissors", "Razor", "Comb", "Dryer", "Shampoo" }),
	Stages = stages,

	-- Fade shapes, applied smoothly to every hair tile on the sides and back. A tile keeps a share (0..1) of
	-- the cut length; 0 = taken down to skin. Positions are in head units (head spans -0.5..0.5, ear at the
	-- side around y = -0.12; hair on the sides/back runs from about -0.42 up to 0.3).
	--   Skin / Full     - by height: share 0 at or below Skin, 1 at or above Full (BackSkin / BackFull for the
	--                     back of the head, if different)
	--   Min             - the lowest share the height fade reaches (a taper never goes to skin)
	--   EarInner/Outer  - by distance from the ear: 0 inside EarInner, 1 beyond EarOuter (a burst / drop)
	-- A tile takes the lowest share of the height and ear parts.
	Fades = table.freeze({
		-- Classic taper: neat, shorter at the sideburns and neckline, never down to skin.
		Taper = table.freeze({ Skin = -0.45, Full = -0.1, Min = 0.35 }),
		-- Low taper: skin only at the sideburn, round the ear and at the very bottom of the neckline.
		LowTaper = table.freeze({ Skin = -0.24, Full = -0.02, BackSkin = -0.38, BackFull = -0.16, EarInner = 0.1, EarOuter = 0.24 }),
		-- Mid fade: skin up to roughly the middle of the ear, blending out by the temple.
		MidFade = table.freeze({ Skin = -0.14, Full = 0.12 }),
		-- High skin fade: skin almost to the top of the sides; only the crown keeps length.
		HighSkinFade = table.freeze({ Skin = 0.06, Full = 0.32 }),
		-- Burst: a semicircle of skin round the ear, blending outward; the back and neckline stay long.
		Burst = table.freeze({ EarInner = 0.2, EarOuter = 0.46 }),
	}),
	EarPosition = Vector3.new(0.5, -0.12, 0.08), -- right ear, head units; the left ear mirrors X
	-- Which fade a finished service leaves behind (services not listed leave none).
	ServiceFades = table.freeze({
		taper = "Taper",
		low_taper_fade = "LowTaper",
		fade = "MidFade",
		skin_fade = "HighSkinFade",
		burst_fade = "Burst",
		premium_package = "MidFade",
		vip_package = "HighSkinFade",
	}),	Sections = table.freeze({ "Top", "LeftSide", "RightSide", "Back", "Beard" }),

	-- Timing bar: a marker sweeps 0..1..0; hitting inside the zone scores accuracy.
	Timing = table.freeze({
		SweepPeriod = table.freeze({ 1.7, 1.5, 1.3, 1.15, 1.0 }), -- seconds per full sweep, by difficulty 1..5
		ZoneWidth = table.freeze({ 0.28, 0.24, 0.2, 0.17, 0.14 }), -- fraction of the bar, by difficulty
		PerfectFraction = 0.35, -- inside this share of the zone half-width counts as Perfect
		MissFalloff = 2.5, -- accuracy reaches 0 at this many zone half-widths from the centre
		MinHitInterval = 0.3, -- server rejects hits closer together than this (seconds)
	}),

	Session = table.freeze({
		WrongToolPenalty = 0.08, -- subtracted from the final accuracy per wrong tool pick
		OptionalBonus = 0.06, -- added to quality when the finishing touch is done
		MinDurationFraction = 0.2, -- of the service BaseDuration; finishing faster caps accuracy
		TooFastAccuracyCap = 0.5,
		MaxSessionSeconds = 240,
		MaxBarberDistance = 14, -- studs from the station's barber spot
		StartDistance = 12,
	}),

	-- Satisfaction (0..100) = weighted sum of these 0..100 scores. Weights must sum to 1.
	SatisfactionWeights = table.freeze({
		Quality = 0.5,
		Wait = 0.25,
		Price = 0.15,
		Greeting = 0.1,
	}),
	UngreetedScore = 40,

	Reputation = table.freeze({
		NeutralSatisfaction = 60, -- visits above this raise reputation, below lower it
		GainPerPoint = 0.04, -- reputation change per satisfaction point away from neutral
		MaxGainPerVisit = 1.6,
		MaxLossPerVisit = 2.0,
		WalkoutPenalty = 0.6,
	}),
})
