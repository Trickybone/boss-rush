-- Plays sounds from Shared.Sounds that only this player hears (hit
-- sounds, music, round beeps). Sounds without an Id are skipped.
-- Also owns the volume groups that the Settings menu turns up or down.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local ContentProvider = game:GetService("ContentProvider")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))

local SoundPlayer = {}

-- Two volume groups, made only on this player's computer, so each player's
-- volume settings (Settings.luau) change only what they hear. A Sound in a
-- SoundGroup is played at its own Volume times the group's Volume.
local function makeGroup(name: string): SoundGroup
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 1
	group.Parent = SoundService
	return group
end
SoundPlayer.musicGroup = makeGroup("MusicVolume")
SoundPlayer.effectsGroup = makeGroup("EffectsVolume")

-- Puts a Sound the server made in the world (boss abilities, weapon shots,
-- explosions; see server Effects.sound) into the effects group. The server
-- can't know each player's volume, but this player's computer can still
-- choose how loud it plays here. Sounds already in a group are left alone.
local function adoptWorldSound(instance: Instance)
	if instance:IsA("Sound") and instance.SoundGroup == nil then
		instance.SoundGroup = SoundPlayer.effectsGroup
	end
end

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
	sound.SoundGroup = SoundPlayer.effectsGroup -- Music.luau moves its tracks to musicGroup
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

-- Downloads every sound in the background when the player joins. Without
-- this, a sound only starts loading the first time it plays, so it comes
-- out late (e.g. the boss's leap whoosh after the boss is already airborne).
function SoundPlayer.start()
	workspace.DescendantAdded:Connect(adoptWorldSound)
	for _, instance in workspace:GetDescendants() do
		adoptWorldSound(instance)
	end

	local list = {}
	for _, info in Sounds do
		if info.Id ~= "" then
			local sound = Instance.new("Sound")
			sound.SoundId = info.Id
			table.insert(list, sound)
		end
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end)
end

return SoundPlayer
