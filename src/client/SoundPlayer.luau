-- Plays sounds from Shared.Sounds that only this player hears (hit
-- sounds, music, round beeps). Sounds without an Id are skipped.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))

local SoundPlayer = {}

-- Makes a Sound object for `name`, or nil if it has no Id.
function SoundPlayer.make(name: string): Sound?
	local info = Sounds[name]
	if not (info and info.Id ~= "") then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = info.Id
	sound.Volume = info.Volume or 0.5
	sound.Parent = SoundService
	return sound
end

-- Plays a one-off sound.
function SoundPlayer.play(name: string)
	local sound = SoundPlayer.make(name)
	if sound then
		sound:Play()
		Debris:AddItem(sound, 10)
	end
end

return SoundPlayer
