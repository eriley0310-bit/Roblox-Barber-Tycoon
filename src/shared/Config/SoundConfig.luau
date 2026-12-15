--!strict
-- UI sound theme. Every UI sound is built from one soft source note so they all belong together: the note is
-- played at different pitches (PlaybackSpeed) and short note phrases (rising = good, falling = no). All of them
-- pass through the same soft chain: a low-pass filter (takes the click and edge off) and a short, quiet reverb.
--
-- Asset registry: the source note is a free Creator Store asset that was looked up, not invented:
-- "Cartoon Pop - Daily Sounds" (DailySoundsFX, synthesized, 0.2 s). Played on the client by
-- src/client/UI/UISounds.luau through the Audio API.

export type Note = {
	Speed: number, -- pitch: 1 = as recorded; 2^(semitones / 12)
	Volume: number,
	Delay: number?, -- seconds after the sound starts
}

export type Sound = {
	Notes: { Note },
	MinInterval: number?, -- seconds before the same sound may play again (stops hover spam)
}

local function semitones(n: number): number
	return 2 ^ (n / 12)
end

local sounds: { [string]: Sound } = {
	-- a light tick
	Hover = { Notes = { { Speed = semitones(7), Volume = 0.1 } }, MinInterval = 0.07 },
	-- a soft tap
	Press = { Notes = { { Speed = semitones(4), Volume = 0.3 } } },
	-- up a fourth: a small "ta-da"
	Open = { Notes = { { Speed = semitones(0), Volume = 0.28 }, { Speed = semitones(5), Volume = 0.24, Delay = 0.07 } } },
	-- the same, falling: settling down
	Close = { Notes = { { Speed = semitones(2), Volume = 0.22 }, { Speed = semitones(-3), Volume = 0.2, Delay = 0.06 } } },
	-- a major chord, rising: happy
	Success = {
		Notes = {
			{ Speed = semitones(0), Volume = 0.28 },
			{ Speed = semitones(4), Volume = 0.26, Delay = 0.07 },
			{ Speed = semitones(7), Volume = 0.26, Delay = 0.14 },
		},
	},
	-- low and falling a minor third: a gentle "uh-oh"
	Error = {
		Notes = { { Speed = semitones(-5), Volume = 0.3 }, { Speed = semitones(-8), Volume = 0.28, Delay = 0.1 } },
		MinInterval = 0.3,
	},
}

-- Frozen all the way down, so no caller can change a sound for everyone else.
for _, sound in sounds do
	for _, note in sound.Notes do
		table.freeze(note)
	end
	table.freeze(sound.Notes)
	table.freeze(sound)
end

return table.freeze({
	Asset = "rbxassetid://106984966606682", -- Cartoon Pop - Daily Sounds
	MasterVolume = 0.8, -- matches the default PlayerData.Settings.SfxVolume
	-- Shared soft chain (AudioFilter -> AudioReverb).
	LowpassFrequency = 2800, -- Hz; lower = softer, duller
	Reverb = table.freeze({ DecayTime = 0.35, WetLevel = -16, DryLevel = 0, HighCutFrequency = 5000 }),
	Sounds = table.freeze(sounds),
})
