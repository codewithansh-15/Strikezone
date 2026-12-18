--!strict
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

-- Upload the included WAV files from /audio/ in Roblox Studio Asset Manager
-- and paste their returned "rbxassetid://..." IDs below.
-- Left as "" by default so there are zero 403/failed-load errors on initial launch.
local SOUND_IDS: { [string]: string } = {
	Fire_AssaultRifle = "", -- audio/fire_ar.wav
	Fire_SMG = "",          -- audio/fire_smg.wav
	Fire_Shotgun = "",      -- audio/fire_shotgun.wav
	Fire_SniperRifle = "",  -- audio/fire_sniper.wav
	Fire_BurstRifle = "",   -- audio/fire_burst.wav
	Fire_Pistol = "",       -- audio/fire_pistol.wav
	Fire_Revolver = "",     -- audio/fire_revolver.wav
	Fire_CombatKnife = "",  -- audio/knife_swing.wav
	Reload = "",            -- audio/reload.wav
	EmptyClick = "",        -- audio/empty_click.wav
	HitConfirm = "",        -- audio/hit_confirm.wav
	Headshot = "",          -- audio/headshot.wav
	KillConfirm = "",       -- audio/kill_confirm.wav
	Countdown = "",         -- audio/countdown.wav
	RoundGo = "",           -- audio/round_go.wav
	Victory = "",           -- audio/victory.wav
	Defeat = "",            -- audio/defeat.wav
	Footstep = "",          -- audio/footstep.wav
	Jump = "",              -- audio/jump.wav
	UIClick = "",           -- audio/ui_click.wav
}

local SoundController = {}
local muted = false

function SoundController.SetMuted(isMuted: boolean)
	muted = isMuted
end

function SoundController.Play(key: string, worldPos: Vector3?, volume: number?, pitch: number?)
	if muted then return end
	local assetId = SOUND_IDS[key]
	if not assetId or assetId == "" then return end

	local sound = Instance.new("Sound")
	sound.SoundId = assetId
	sound.Volume = volume or 0.45
	sound.PlaybackSpeed = pitch or 1.0

	if worldPos and worldPos.Magnitude > 0.01 then
		local anchor = Instance.new("Part")
		anchor.Anchored = true; anchor.CanCollide = false; anchor.CanQuery = false; anchor.Transparency = 1
		anchor.Size = Vector3.new(0.2, 0.2, 0.2); anchor.Position = worldPos; anchor.Parent = Workspace
		sound.RollOffMaxDistance = 175
		sound.Parent = anchor; sound:Play()
		Debris:AddItem(anchor, 2.5)
	else
		sound.Parent = SoundService; sound:Play()
		Debris:AddItem(sound, 2.5)
	end
end

return SoundController
