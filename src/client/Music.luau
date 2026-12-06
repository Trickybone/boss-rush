-- Background music and round sounds: lobby music between rounds, fight
-- music during a round, a win/lose sting at the end, countdown beeps, and
-- an alarm when the boss is low (and the fight music speeds up while the
-- boss is enraged). All tracks come from Shared.Sounds.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local SoundPlayer = require(script.Parent.SoundPlayer)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Music = {}

local FADE = TweenInfo.new(1.5)
local ENRAGED_MUSIC_SPEED = 1.15 -- faster and higher fight music

local tracks: { [string]: Sound } = {}
local current: string? = nil

local function loopTrack(name: string): Sound?
	local sound = SoundPlayer.make(name)
	if sound then
		sound.Looped = true
		sound.Volume = 0
		-- The Music volume setting scales this group, so it applies at once,
		-- even in the middle of a fade.
		sound.SoundGroup = SoundPlayer.musicGroup
		tracks[name] = sound
	end
	return sound
end

-- Fades to the given track (or to silence with nil).
local function switchTo(name: string?)
	if name == current then
		return
	end
	current = name
	for trackName, sound in tracks do
		if trackName == name then
			if not sound.IsPlaying then
				sound:Play()
			end
			TweenService:Create(sound, FADE, { Volume = Sounds[trackName].Volume or 0.3 }):Play()
		else
			TweenService:Create(sound, FADE, { Volume = 0 }):Play()
		end
	end
end

-- Fight music at normal speed, or faster while the boss is enraged.
local function setEnraged(enraged: boolean)
	local fight = tracks.FightMusic
	if fight then
		TweenService:Create(fight, FADE, { PlaybackSpeed = if enraged then ENRAGED_MUSIC_SPEED else 1 }):Play()
	end
end

local function onStateChanged()
	local state = ReplicatedStorage:GetAttribute("RoundState")
	if state ~= "Active" then
		setEnraged(false)
	end
	if state == "Starting" or state == "Active" then
		-- Silence during a fight while Config.FightMusicOn is false.
		switchTo(if Config.FightMusicOn then "FightMusic" else nil)
	elseif state == "Ended" then
		switchTo(nil)
	else
		switchTo("LobbyMusic")
	end
	if state == "Active" then
		SoundPlayer.play("RoundStart")
	end
end

function Music.start()
	loopTrack("LobbyMusic")
	loopTrack("FightMusic")

	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(onStateChanged)
	onStateChanged()

	-- Beep on each second of the pre-round countdown.
	ReplicatedStorage:GetAttributeChangedSignal("TimeLeft"):Connect(function()
		if ReplicatedStorage:GetAttribute("RoundState") == "Starting" then
			SoundPlayer.play("CountdownBeep")
		end
	end)

	ReplicatedStorage:GetAttributeChangedSignal("BossLow"):Connect(function()
		local low = ReplicatedStorage:GetAttribute("BossLow") == true
		if low then
			SoundPlayer.play("BossLow")
		end
		setEnraged(low and ReplicatedStorage:GetAttribute("RoundState") == "Active")
	end)

	Remotes:WaitForChild("RoundSummary").OnClientEvent:Connect(function(_points, _breakdown, won: boolean)
		SoundPlayer.play(if won then "WinSting" else "LoseSting")
	end)
end

return Music
