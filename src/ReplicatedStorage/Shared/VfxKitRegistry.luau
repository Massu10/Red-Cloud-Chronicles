--!strict
-- VfxKitRegistry.luau
-- Curadoria de Kits Prontos (Parte 4):
-- - Suporta models/emitters prontos do Creator Store / Flipdeck colocados em ReplicatedStorage/Assets/VfxKits/<KitId>
-- - Fallback procedural calibrado caso o kit externo ainda não tenha sido importado no Studio
-- - Integração nativa com VfxBudget (limpeza agressiva respeitando VfxQuality)
-- - Catálogo de BGM regional curado do Creator Hub

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = script.Parent
local VfxBudget = require(SharedFolder:WaitForChild("VfxBudget"))

export type VfxKitSpec = {
	Id: string,
	Category: "Jutsu" | "Combat" | "Movement" | "Progression",
	DefaultLifetime: number,
	DefaultColor: Color3,
	DefaultEmitCount: number,
	Priority: number,
	FlipbookTextureId: string, -- Cole aqui ID de Flipbook calibrado (ex: Flipdeck / Creator Store)
	FlipbookLayout: Enum.ParticleFlipbookLayout?,
}

export type BgmTrackSpec = {
	RegionId: string,
	SoundId: string, -- Cole aqui ID de áudio curado do Creator Hub (ex: "rbxassetid://123456789")
	BaseVolume: number,
	PlaybackSpeed: number,
}

local VfxKitRegistry = {}

VfxKitRegistry.KitsFolderPath = { "Assets", "VfxKits" }

-- Catálogo de Kits VFX prontos (basta importar um Model com o mesmo Id em ReplicatedStorage/Assets/VfxKits
-- OU preencher FlipbookTextureId para substituir instantaneamente o fallback)
VfxKitRegistry.Kits = {
	KatonExplosion = {
		Id = "KatonExplosion",
		Category = "Jutsu",
		DefaultLifetime = 1.4,
		DefaultColor = Color3.fromRGB(255, 112, 36),
		DefaultEmitCount = 26,
		Priority = 3,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	SuitonSplash = {
		Id = "SuitonSplash",
		Category = "Jutsu",
		DefaultLifetime = 1.2,
		DefaultColor = Color3.fromRGB(56, 178, 255),
		DefaultEmitCount = 24,
		Priority = 3,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	RaitonArc = {
		Id = "RaitonArc",
		Category = "Jutsu",
		DefaultLifetime = 0.9,
		DefaultColor = Color3.fromRGB(255, 228, 76),
		DefaultEmitCount = 18,
		Priority = 3,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	FutonSlash = {
		Id = "FutonSlash",
		Category = "Jutsu",
		DefaultLifetime = 0.95,
		DefaultColor = Color3.fromRGB(154, 240, 255),
		DefaultEmitCount = 20,
		Priority = 2,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	DotonDust = {
		Id = "DotonDust",
		Category = "Jutsu",
		DefaultLifetime = 1.3,
		DefaultColor = Color3.fromRGB(178, 134, 82),
		DefaultEmitCount = 22,
		Priority = 2,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	ShunshinPoof = {
		Id = "ShunshinPoof",
		Category = "Movement",
		DefaultLifetime = 0.85,
		DefaultColor = Color3.fromRGB(224, 232, 242),
		DefaultEmitCount = 16,
		Priority = 1,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	ClonePoof = {
		Id = "ClonePoof",
		Category = "Combat",
		DefaultLifetime = 1.0,
		DefaultColor = Color3.fromRGB(236, 240, 248),
		DefaultEmitCount = 22,
		Priority = 2,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	HitSpark = {
		Id = "HitSpark",
		Category = "Combat",
		DefaultLifetime = 0.55,
		DefaultColor = Color3.fromRGB(255, 206, 98),
		DefaultEmitCount = 12,
		Priority = 1,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2,
	},
	GuardBreakBurst = {
		Id = "GuardBreakBurst",
		Category = "Combat",
		DefaultLifetime = 0.9,
		DefaultColor = Color3.fromRGB(255, 86, 68),
		DefaultEmitCount = 24,
		Priority = 3,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	PerfectGuardFlash = {
		Id = "PerfectGuardFlash",
		Category = "Combat",
		DefaultLifetime = 0.7,
		DefaultColor = Color3.fromRGB(92, 224, 255),
		DefaultEmitCount = 16,
		Priority = 2,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2,
	},
	LevelUpBurst = {
		Id = "LevelUpBurst",
		Category = "Progression",
		DefaultLifetime = 1.6,
		DefaultColor = Color3.fromRGB(255, 212, 86),
		DefaultEmitCount = 30,
		Priority = 4,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
	BossRareDropBeam = {
		Id = "BossRareDropBeam",
		Category = "Progression",
		DefaultLifetime = 3.0,
		DefaultColor = Color3.fromRGB(255, 134, 46),
		DefaultEmitCount = 36,
		Priority = 5,
		FlipbookTextureId = "",
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	},
} :: { [string]: VfxKitSpec }

-- Catálogo de BGM regional (preencher SoundId com áudios licenciados do Creator Hub)
VfxKitRegistry.BgmByRegion = {
	AldeiaDaFolha = { RegionId = "AldeiaDaFolha", SoundId = "", BaseVolume = 0.28, PlaybackSpeed = 1.0 },
	CampoTreinamento7 = { RegionId = "CampoTreinamento7", SoundId = "", BaseVolume = 0.26, PlaybackSpeed = 1.0 },
	FlorestaDaFolha = { RegionId = "FlorestaDaFolha", SoundId = "", BaseVolume = 0.30, PlaybackSpeed = 1.0 },
	BosqueArvoresGigantes = { RegionId = "BosqueArvoresGigantes", SoundId = "", BaseVolume = 0.30, PlaybackSpeed = 1.0 },
	DesfiladeiroPedras = { RegionId = "DesfiladeiroPedras", SoundId = "", BaseVolume = 0.32, PlaybackSpeed = 1.0 },
	ClareiraRenegados = { RegionId = "ClareiraRenegados", SoundId = "", BaseVolume = 0.34, PlaybackSpeed = 1.0 },
	ValeDoFim = { RegionId = "ValeDoFim", SoundId = "", BaseVolume = 0.36, PlaybackSpeed = 1.0 },
	AldeiaDaAreia = { RegionId = "AldeiaDaAreia", SoundId = "", BaseVolume = 0.30, PlaybackSpeed = 1.0 },
	FlorestaDaMorte = { RegionId = "FlorestaDaMorte", SoundId = "", BaseVolume = 0.32, PlaybackSpeed = 1.0 },
	BossBattle = { RegionId = "BossBattle", SoundId = "", BaseVolume = 0.40, PlaybackSpeed = 1.0 },
} :: { [string]: BgmTrackSpec }

local function findCuratedTemplate(kitId: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local kits = if assets then assets:FindFirstChild("VfxKits") else nil
	if not kits then
		return nil
	end
	return kits:FindFirstChild(kitId)
end

-- Dispara um kit curado (se importado em ReplicatedStorage/Assets/VfxKits/<kitId>)
-- ou usa o emissor calibrado de fallback, sempre respeitando VfxBudget e VfxQuality.
function VfxKitRegistry.SpawnKit(kitId: string, cframe: CFrame, scale: number?)
	local spec = VfxKitRegistry.Kits[kitId]
	if not spec then
		return
	end

	local s = scale or 1.0
	local qScale = VfxBudget.GetParticleScale()

	local template = findCuratedTemplate(kitId)
	if template then
		local clone = template:Clone()
		if clone:IsA("Model") then
			clone:PivotTo(cframe)
		elseif clone:IsA("BasePart") then
			clone.CFrame = cframe
			clone.Anchored = true
			clone.CanCollide = false
		end
		clone.Parent = workspace

		for _, desc in clone:GetDescendants() do
			if desc:IsA("ParticleEmitter") then
				local rawCount = tonumber(desc:GetAttribute("EmitCount")) or spec.DefaultEmitCount
				local emitCount = math.max(1, math.round(rawCount * qScale))
				desc:Emit(emitCount)
			end
		end

		VfxBudget.Register(clone, spec.DefaultLifetime, spec.Priority)
		return
	end

	-- Fallback calibrado (pronto para receber FlipbookTextureId do Flipdeck/Creator Store)
	local anchor = Instance.new("Part")
	anchor.Name = "VfxKit_" .. kitId
	anchor.Size = Vector3.new(1, 1, 1) * s
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = cframe
	anchor.Parent = workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "KitEmitter"
	emitter.Rate = 0
	emitter.Color = ColorSequence.new(spec.DefaultColor)
	emitter.LightEmission = 0.55
	emitter.Lifetime = NumberRange.new(spec.DefaultLifetime * 0.45, spec.DefaultLifetime * 0.85)
	emitter.Speed = NumberRange.new(8 * s, 22 * s)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 4
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2 * s),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	if spec.FlipbookTextureId ~= "" then
		emitter.Texture = spec.FlipbookTextureId
		emitter.FlipbookLayout = spec.FlipbookLayout or Enum.ParticleFlipbookLayout.Grid4x4
		emitter.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	end
	emitter.Parent = anchor
	emitter:Emit(math.max(2, math.round(spec.DefaultEmitCount * qScale)))

	VfxBudget.Register(anchor, spec.DefaultLifetime, spec.Priority)
end

return VfxKitRegistry
