--!strict
-- ShinobiSound.luau
-- Módulo centralizado e seguro para reprodução de SFX shinobi (2D, 3D e loops).
-- Respeita AssetRegistry (quando houver rbxasset:// preenchido), fallback built-in
-- seguro (rbxasset://sounds/...) e o atributo SfxVolume do jogador local.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

export type SoundEntry = {
	SoundId: string,
	PlaybackSpeed: number,
	Volume: number,
	Looped: boolean?,
	AssetAlias: string?,
}

local DEFAULT_SFX_VOLUME = 0.7
local DEFAULT_LIFETIME_SEC = 3
local ROLL_OFF_MIN_DISTANCE = 8
local ROLL_OFF_MAX_DISTANCE = 80

local AssetRegistry: any = nil
do
	local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
	local registryInst = sharedFolder and sharedFolder:FindFirstChild("AssetRegistry")
	if registryInst and registryInst:IsA("ModuleScript") then
		local ok, loaded = pcall(require, registryInst)
		if ok and type(loaded) == "table" then
			AssetRegistry = loaded
		end
	end
end

local SOUND_CATALOG: { [string]: SoundEntry } = {
	TaijutsuHit = {
		SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
		PlaybackSpeed = 1.55,
		Volume = 0.38,
		AssetAlias = "TaijutsuHit",
	},
	TaijutsuHeavy = {
		SoundId = "rbxasset://sounds/action_jump_land.mp3",
		PlaybackSpeed = 0.85,
		Volume = 0.48,
	},
	BlockHit = {
		SoundId = "rbxasset://sounds/button.wav",
		PlaybackSpeed = 0.55,
		Volume = 0.36,
		AssetAlias = "BlockImpact",
	},
	Parry = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		PlaybackSpeed = 1.85,
		Volume = 0.60,
	},
	GuardBreak = {
		SoundId = "rbxasset://sounds/button.wav",
		PlaybackSpeed = 0.38,
		Volume = 0.52,
	},
	ShurikenThrow = {
		SoundId = "rbxasset://sounds/action_jump.mp3",
		PlaybackSpeed = 1.65,
		Volume = 0.35,
		AssetAlias = "ShurikenThrow",
	},
	ShurikenHit = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		PlaybackSpeed = 1.45,
		Volume = 0.45,
		AssetAlias = "ShurikenHit",
	},
	TargetBullseye = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		PlaybackSpeed = 1.55,
		Volume = 0.55,
	},
	ShunshinPoof = {
		SoundId = "rbxasset://sounds/action_jump.mp3",
		PlaybackSpeed = 1.75,
		Volume = 0.32,
		AssetAlias = "ShunshinPoof",
	},
	DoubleJump = {
		SoundId = "rbxasset://sounds/action_jump.mp3",
		PlaybackSpeed = 1.50,
		Volume = 0.38,
		AssetAlias = "DoubleJumpWind",
	},
	SuperJump = {
		SoundId = "rbxasset://sounds/action_jump.mp3",
		PlaybackSpeed = 0.85,
		Volume = 0.62,
	},
	Slide = {
		SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
		PlaybackSpeed = 0.90,
		Volume = 0.35,
	},
	Footstep = {
		SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
		PlaybackSpeed = 1.35,
		Volume = 0.22,
	},
	WaterStep = {
		SoundId = "rbxasset://sounds/action_swim.mp3",
		PlaybackSpeed = 1.10,
		Volume = 0.30,
	},
	Checkpoint = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		PlaybackSpeed = 1.40,
		Volume = 0.50,
	},
	ParkourFinish = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		PlaybackSpeed = 1.70,
		Volume = 0.60,
	},
	LockOn = {
		SoundId = "rbxasset://sounds/button.wav",
		PlaybackSpeed = 1.90,
		Volume = 0.30,
	},
	ChargeChakra = {
		SoundId = "rbxasset://sounds/action_swim.mp3",
		PlaybackSpeed = 0.65,
		Volume = 0.26,
		Looped = true,
		AssetAlias = "ChakraChargeLoop",
	},
}

type ActiveLoopRecord = {
	sound: Sound,
	baseVolume: number,
	connections: { RBXScriptConnection },
}

local activeLoops: { [string]: ActiveLoopRecord } = {}

local ShinobiSound = {}

local function getSfxVolume(): number
	local player = Players.LocalPlayer
	if not player then
		return DEFAULT_SFX_VOLUME
	end
	local attr = player:GetAttribute("SfxVolume")
	if typeof(attr) == "number" and attr == attr then
		return math.clamp(attr, 0, 1)
	end
	return DEFAULT_SFX_VOLUME
end

local function resolveSoundId(soundKey: string, entry: SoundEntry): string
	if AssetRegistry and type(AssetRegistry.HasSound) == "function" and type(AssetRegistry.Sounds) == "table" then
		local okDirect, hasDirect = pcall(AssetRegistry.HasSound, soundKey)
		if okDirect and hasDirect then
			local id = AssetRegistry.Sounds[soundKey]
			if type(id) == "string" and id ~= "" then
				return id
			end
		end

		if entry.AssetAlias then
			local okAlias, hasAlias = pcall(AssetRegistry.HasSound, entry.AssetAlias)
			if okAlias and hasAlias then
				local aliasId = AssetRegistry.Sounds[entry.AssetAlias]
				if type(aliasId) == "string" and aliasId ~= "" then
					return aliasId
				end
			end
		end
	end
	return entry.SoundId
end

local function resolveSpatialTarget(inst: Instance): (Instance, boolean)
	if inst:IsA("BasePart") or inst:IsA("Attachment") then
		return inst, true
	end
	if inst:IsA("Model") then
		local hrp = inst:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			return hrp, true
		end
		if inst.PrimaryPart then
			return inst.PrimaryPart, true
		end
		local anyPart = inst:FindFirstChildWhichIsA("BasePart", true)
		if anyPart then
			return anyPart, true
		end
	end
	return inst, false
end

local function configureSound(
	sound: Sound,
	soundKey: string,
	entry: SoundEntry,
	isSpatial: boolean,
	pitchOverride: number?
)
	sound.Name = "ShinobiSFX_" .. soundKey
	sound.SoundId = resolveSoundId(soundKey, entry)
	sound.Volume = math.clamp(entry.Volume * getSfxVolume(), 0, 1)

	local pitch = entry.PlaybackSpeed
	if typeof(pitchOverride) == "number" and pitchOverride == pitchOverride and pitchOverride > 0 then
		pitch = pitchOverride
	end
	sound.PlaybackSpeed = math.clamp(pitch, 0.25, 4)

	if isSpatial then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = ROLL_OFF_MIN_DISTANCE
		sound.RollOffMaxDistance = ROLL_OFF_MAX_DISTANCE
	end
end

function ShinobiSound.Play(soundKey: string, parentOrPos: (Instance | Vector3)?, pitchOverride: number?)
	local entry = SOUND_CATALOG[soundKey]
	if not entry then
		return
	end

	local sfxVolume = getSfxVolume()
	if sfxVolume <= 0 then
		return
	end

	pcall(function()
		local sound = Instance.new("Sound")
		local cleanupTarget: Instance = sound

		if typeof(parentOrPos) == "Vector3" then
			local anchor = Instance.new("Part")
			anchor.Name = "ShinobiSoundAnchor"
			anchor.Anchored = true
			anchor.CanCollide = false
			anchor.CanQuery = false
			anchor.CanTouch = false
			anchor.CastShadow = false
			anchor.Transparency = 1
			anchor.Size = Vector3.new(0.2, 0.2, 0.2)
			anchor.CFrame = CFrame.new(parentOrPos)
			anchor.Parent = Workspace

			configureSound(sound, soundKey, entry, true, pitchOverride)
			sound.Parent = anchor
			cleanupTarget = anchor
		elseif typeof(parentOrPos) == "Instance" and parentOrPos.Parent ~= nil then
			local targetParent, isSpatial = resolveSpatialTarget(parentOrPos)
			configureSound(sound, soundKey, entry, isSpatial, pitchOverride)
			sound.Parent = targetParent
		else
			configureSound(sound, soundKey, entry, false, pitchOverride)
			sound.Parent = SoundService
		end

		sound:Play()
		Debris:AddItem(cleanupTarget, DEFAULT_LIFETIME_SEC)
	end)
end

function ShinobiSound.StopLoop(loopKey: string)
	local record = activeLoops[loopKey]
	if not record then
		return
	end
	activeLoops[loopKey] = nil

	for _, conn in record.connections do
		conn:Disconnect()
	end
	table.clear(record.connections)

	pcall(function()
		if record.sound.IsPlaying then
			record.sound:Stop()
		end
		record.sound:Destroy()
	end)
end

function ShinobiSound.StartLoop(loopKey: string, parent: Instance)
	local entry = SOUND_CATALOG[loopKey]
	if not entry then
		return
	end
	if typeof(parent) ~= "Instance" or parent.Parent == nil then
		return
	end

	ShinobiSound.StopLoop(loopKey)

	pcall(function()
		local targetParent, isSpatial = resolveSpatialTarget(parent)
		local sound = Instance.new("Sound")
		configureSound(sound, loopKey, entry, isSpatial, nil)
		sound.Looped = true
		sound.Parent = targetParent

		local connections: { RBXScriptConnection } = {}
		local player = Players.LocalPlayer
		if player then
			table.insert(
				connections,
				player:GetAttributeChangedSignal("SfxVolume"):Connect(function()
					if sound.Parent then
						sound.Volume = math.clamp(entry.Volume * getSfxVolume(), 0, 1)
					end
				end)
			)
		end

		table.insert(
			connections,
			sound.Destroying:Connect(function()
				local current = activeLoops[loopKey]
				if current and current.sound == sound then
					activeLoops[loopKey] = nil
					for _, conn in current.connections do
						conn:Disconnect()
					end
					table.clear(current.connections)
				end
			end)
		)

		activeLoops[loopKey] = {
			sound = sound,
			baseVolume = entry.Volume,
			connections = connections,
		}

		sound:Play()
	end)
end

return ShinobiSound
