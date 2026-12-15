--!strict
-- Plays the UI sound theme in SoundConfig on this client, through the Audio API:
--   one AudioPlayer per note -> AudioFilter (low-pass) -> AudioReverb -> AudioDeviceOutput (2D)
-- Every player shares the same filter and reverb, so the whole UI sounds like one instrument in one room.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local SoundConfig = require(Shared.Config.SoundConfig)

local UISounds = {}

local notePlayers: { [string]: { AudioPlayer } } = {}
local lastPlayed: { [string]: number } = {}

local function wire(folder: Instance, name: string, source: Instance, target: Instance)
	local w = Instance.new("Wire")
	w.Name = name
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = folder
end

local function setup()
	local folder = Instance.new("Folder")
	folder.Name = "UISounds"

	local filter = Instance.new("AudioFilter")
	filter.Name = "SoftFilter"
	filter.FilterType = Enum.AudioFilterType.Lowpass12dB
	filter.Frequency = SoundConfig.LowpassFrequency
	filter.Parent = folder

	local reverb = Instance.new("AudioReverb")
	reverb.Name = "Room"
	reverb.DecayTime = SoundConfig.Reverb.DecayTime
	reverb.WetLevel = SoundConfig.Reverb.WetLevel
	reverb.DryLevel = SoundConfig.Reverb.DryLevel
	reverb.HighCutFrequency = SoundConfig.Reverb.HighCutFrequency
	reverb.Parent = folder

	local output = Instance.new("AudioDeviceOutput")
	output.Name = "Output"
	output.Parent = folder

	wire(folder, "FilterToRoom", filter, reverb)
	wire(folder, "RoomToOutput", reverb, output)

	for name, sound in SoundConfig.Sounds do
		local list: { AudioPlayer } = {}
		for index, note in sound.Notes do
			local player = Instance.new("AudioPlayer")
			player.Name = name .. index
			player.Asset = SoundConfig.Asset
			player.Volume = note.Volume * SoundConfig.MasterVolume
			player.PlaybackSpeed = note.Speed
			player.Parent = folder
			wire(folder, player.Name .. "Wire", player, filter)
			table.insert(list, player)
		end
		notePlayers[name] = list
	end
	folder.Parent = SoundService
end

local function playNote(player: AudioPlayer)
	player.TimePosition = 0
	player:Play()
end

-- Plays a sound by its SoundConfig name. Unknown names are skipped silently.
function UISounds.Play(name: string)
	local list = notePlayers[name]
	local sound = SoundConfig.Sounds[name]
	if not list or not sound then
		return
	end
	local now = os.clock()
	if sound.MinInterval and now - (lastPlayed[name] or 0) < sound.MinInterval then
		return
	end
	lastPlayed[name] = now
	for index, note in sound.Notes do
		local player = list[index]
		if note.Delay and note.Delay > 0 then
			task.delay(note.Delay, playNote, player)
		else
			playNote(player)
		end
	end
end

-- Hover and press sounds for a plain GuiButton (the Folk Stud kit wires its own buttons).
function UISounds.Attach(button: GuiButton)
	button.MouseEnter:Connect(function()
		UISounds.Play("Hover")
	end)
	button.Activated:Connect(function()
		UISounds.Play("Press")
	end)
end

setup()

return UISounds
