--!strict
-- BgmController.client.luau
-- Controlador de BGM regional com crossfade suave via Spring + Trove (Parte 4).
-- Lê VfxKitRegistry.BgmByRegion e respeita SfxVolume nas Configurações sem gerar erros se IDs estiverem vazios.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Trove = require(SharedFolder:WaitForChild("Trove"))
local Spring = require(SharedFolder:WaitForChild("Spring"))
local VfxKitRegistry = require(SharedFolder:WaitForChild("VfxKitRegistry"))

local localPlayer = Players.LocalPlayer
local trove = Trove.new()

local bgmSound = Instance.new("Sound")
bgmSound.Name = "ShinobiRegionBGM"
bgmSound.Looped = true
bgmSound.Volume = 0
bgmSound.Parent = SoundService
trove:Add(bgmSound)

local volumeSpring = Spring.newNumber(0, 1.0, 2.2)
local activeSoundId = ""

local function getMasterVolumeScale(): number
	local vol = localPlayer:GetAttribute("SfxVolume")
	if typeof(vol) == "number" then
		return math.clamp(vol, 0, 1)
	end
	return 0.75
end

local function updateTargetTrack()
	local regionId = tostring(localPlayer:GetAttribute("CurrentRegionId") or "AldeiaDaFolha")
	local spec = VfxKitRegistry.BgmByRegion[regionId] or VfxKitRegistry.BgmByRegion.AldeiaDaFolha
	if not spec or spec.SoundId == "" or string.find(spec.SoundId, "rbxassetid://", 1, true) == nil then
		volumeSpring:SetTarget(0)
		return
	end

	local targetVol = spec.BaseVolume * getMasterVolumeScale()
	if activeSoundId ~= spec.SoundId then
		activeSoundId = spec.SoundId
		bgmSound.SoundId = spec.SoundId
		bgmSound.PlaybackSpeed = spec.PlaybackSpeed
		if not bgmSound.IsPlaying then
			bgmSound:Play()
		end
	end
	volumeSpring:SetTarget(targetVol)
end

trove:Connect(localPlayer:GetAttributeChangedSignal("CurrentRegionId"), updateTargetTrack)
trove:Connect(localPlayer:GetAttributeChangedSignal("SfxVolume"), updateTargetTrack)

trove:Connect(RunService.Heartbeat, function(dt: number)
	if activeSoundId == "" then
		return
	end
	local vol = math.clamp(volumeSpring:Update(dt), 0, 1)
	bgmSound.Volume = vol
	if vol <= 0.002 and volumeSpring.Target == 0 and bgmSound.IsPlaying then
		bgmSound:Stop()
	end
end)

updateTargetTrack()
