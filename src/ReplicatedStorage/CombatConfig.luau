--!strict
-- CombatConfig.luau
-- Configurações centralizadas do sistema de Combate Físico (Taijutsu), Bloqueio e Dummies de Treino.

export type ComboHitConfig = {
	Name: string,
	Damage: number,
	StaminaCost: number,
	Cooldown: number,
	Knockback: number,
	UpwardKnockback: number,
	Range: number,
	IsFinisher: boolean,
	AnimDuration: number,
	AnimHitIndex: number,
}

export type HeavyChargeConfig = {
	HoldThreshold: number,
	MaxChargeTime: number,
	AutoReleaseTime: number,
	MinDamage: number,
	MaxDamage: number,
	StaminaCost: number,
	Cooldown: number,
	Knockback: number,
	UpwardKnockback: number,
	Range: number,
	AnimDuration: number,
	AnimHitIndex: number,
	GuardBreakThreshold: number,
	ChargeWalkSpeed: number,
}

export type FightingStyleConfig = {
	Name: string,
	LightName: string,
	HeavyName: string,
	LightCombo: { ComboHitConfig },
	HeavyCombo: { ComboHitConfig },
	HeavyCharge: HeavyChargeConfig,
}

export type ThrowableConfig = {
	Name: string,
	Damage: number,
	Speed: number,
	Range: number,
	Cooldown: number,
	StaminaCost: number,
	Knockback: number,
	UpwardKnockback: number,
}

export type DummyColorPalette = {
	Head: Color3,
	Torso: Color3,
	Arms: Color3,
	Legs: Color3,
	Headband: Color3,
	Plate: Color3,
	Accent: Color3,
	TargetPrimary: Color3,
}

export type DummySpawnConfig = {
	Name: string,
	Position: Vector3,
	MaxHealth: number,
	Anchored: boolean,
	RespawnTime: number,
	Material: Enum.Material,
	Colors: DummyColorPalette,
	IsArmored: boolean,
	IsCounterDummy: boolean?,
}

local DefaultFightingStyleId = "KonohaBase"
local FightingStyles: { [string]: FightingStyleConfig } = {
	KonohaBase = {
		Name = "Taijutsu da Folha",
		LightName = "Taijutsu Leve",
		HeavyName = "Taijutsu Pesado",
		LightCombo = {
			{
				Name = "Jab Rápido",
				Damage = 8,
				StaminaCost = 3,
				Cooldown = 0.21,
				Knockback = 7,
				UpwardKnockback = 2,
				Range = 6.2,
				IsFinisher = false,
				AnimDuration = 0.19,
				AnimHitIndex = 1,
			},
			{
				Name = "Direto Veloz",
				Damage = 9,
				StaminaCost = 3,
				Cooldown = 0.21,
				Knockback = 8,
				UpwardKnockback = 2,
				Range = 6.2,
				IsFinisher = false,
				AnimDuration = 0.19,
				AnimHitIndex = 2,
			},
			{
				Name = "Corte Baixo",
				Damage = 11,
				StaminaCost = 4,
				Cooldown = 0.24,
				Knockback = 12,
				UpwardKnockback = 4,
				Range = 6.6,
				IsFinisher = false,
				AnimDuration = 0.22,
				AnimHitIndex = 1,
			},
			{
				Name = "Chute Rápido",
				Damage = 15,
				StaminaCost = 6,
				Cooldown = 0.36,
				Knockback = 24,
				UpwardKnockback = 10,
				Range = 7.0,
				IsFinisher = true,
				AnimDuration = 0.30,
				AnimHitIndex = 3,
			},
		},
		HeavyCombo = {
			{
				Name = "Gancho Pesado",
				Damage = 16,
				StaminaCost = 9,
				Cooldown = 0.42,
				Knockback = 18,
				UpwardKnockback = 6,
				Range = 7.0,
				IsFinisher = false,
				AnimDuration = 0.34,
				AnimHitIndex = 2,
			},
			{
				Name = "Chute Giratório Forte",
				Damage = 20,
				StaminaCost = 11,
				Cooldown = 0.48,
				Knockback = 30,
				UpwardKnockback = 14,
				Range = 7.6,
				IsFinisher = false,
				AnimDuration = 0.38,
				AnimHitIndex = 3,
			},
			{
				Name = "Impacto Shinobi",
				Damage = 28,
				StaminaCost = 15,
				Cooldown = 0.64,
				Knockback = 56,
				UpwardKnockback = 24,
				Range = 8.0,
				IsFinisher = true,
				AnimDuration = 0.46,
				AnimHitIndex = 4,
			},
		},
		HeavyCharge = {
			HoldThreshold = 0.24,
			MaxChargeTime = 1.15,
			AutoReleaseTime = 2.4,
			MinDamage = 24,
			MaxDamage = 48,
			StaminaCost = 18,
			Cooldown = 0.72,
			Knockback = 60,
			UpwardKnockback = 26,
			Range = 8.4,
			AnimDuration = 0.46,
			AnimHitIndex = 4,
			GuardBreakThreshold = 0.95,
			ChargeWalkSpeed = 7,
		},
	},
}

local DefaultThrowableId = "ShurikenPadrao"
local Throwables: { [string]: ThrowableConfig } = {
	ShurikenPadrao = {
		Name = "Shuriken",
		Damage = 14,
		Speed = 145,
		Range = 120,
		Cooldown = 0.55,
		StaminaCost = 4,
		Knockback = 14,
		UpwardKnockback = 4,
	},
}

local defaultStyle = FightingStyles[DefaultFightingStyleId]
local defaultThrowable = Throwables[DefaultThrowableId]

local CombatConfig = {
	-- Regra de Pacote A+B: 1 estilo de luta preenche Slot 1/A (Leve) e Slot 2/B (Pesado + Carregado)
	DefaultFightingStyleId = DefaultFightingStyleId,
	FightingStyles = FightingStyles,

	-- Compatibilidade com referências diretas ao combo base
	ComboHits = defaultStyle.LightCombo :: { ComboHitConfig },

	-- Armas Arremessáveis (Slot 3 / C com toggle de mira + Mouse 1)
	DefaultThrowableId = DefaultThrowableId,
	Throwables = Throwables,

	-- Janela de combo e hitbox
	ComboResetTime = 1.15,
	ComboCountHudResetTime = 1.5,
	HitboxSize = Vector3.new(6.5, 5.5, 7.0),
	HitboxForwardOffset = 3.8,

	-- Impulso frontal no Finisher / Ataque Carregado
	FinisherLungeSpeed = 38,
	FinisherLungeDuration = 0.14,
	FinisherLungeMaxForce = 75000,

	-- Defesa / Bloqueio (Mouse 2 / RMB) com Perfect Guard / Parry, Stamina e Guard Break
	BlockInputType = Enum.UserInputType.MouseButton2,
	PerfectGuardWindow = 0.22,
	PerfectGuardStaminaRestore = 22,
	BlockDamageMultiplier = 0.25,
	BlockKnockbackMultiplier = 0.35,
	BlockWalkSpeed = 10,
	BlockHitStaminaCost = 16,
	BlockFinisherStaminaCost = 26,
	BlockShurikenStaminaCost = 10,
	GuardBreakStunDuration = 1.0,

	-- Valores base da Shuriken (espelham Throwables[DefaultThrowableId])
	ShurikenDamage = defaultThrowable.Damage,
	ShurikenSpeed = defaultThrowable.Speed,
	ShurikenRange = defaultThrowable.Range,
	ShurikenCooldown = defaultThrowable.Cooldown,
	ShurikenStaminaCost = defaultThrowable.StaminaCost,
	ShurikenKnockback = defaultThrowable.Knockback,
	ShurikenUpwardKnockback = defaultThrowable.UpwardKnockback,

	-- Clone das Sombras Defensivo Automático (2 cargas, recarga sequencial)
	ShadowCloneMaxCharges = 2,
	ShadowCloneChargeCooldown = 11.0,
	ShadowCloneChakraCost = 0,
	ShadowCloneTeleportDistance = 32,
	ShadowCloneDecoyDuration = 0.40,
	ShadowCloneInvulnDuration = 0.50,

	-- Dummy de Contra-Ataque
	CounterDummyTelegraphDuration = 0.68,
	CounterDummyCooldown = 2.2,
	CounterDummyRange = 13,
	CounterDummyDamage = 14,
	CounterDummyKnockback = 24,
	CounterDummyUpwardKnockback = 10,

	-- Feedback de impacto (câmera)
	HitShakeNormal = 0.1,
	HitShakeFinisher = 0.28,
	HurtShakeNormal = 0.08,
	HurtShakeFinisher = 0.24,

	-- Dummies de Treino na Área de Combate (X = 32, Z = 26, base do piso em Y = 0.4)
	MapFolderName = "MapaTeste",
	DummyFolderName = "BonecosTreino",
	DummyTag = "CombatDummy",
	DummyMaxDistanceFromSpawn = 55,
	DummyFallDestroyY = -20,
	DummyReturnDelay = 2.6,
	DummyReturnDistance = 10,
	DummyReturnWalkSpeed = 9,
	DummyFallRecoverTime = 1.15,
	DummyLookTarget = Vector3.new(32, 3.6, 12),

	DummySpawns = {
		{
			Name = "Dummy de Treino 1",
			Position = Vector3.new(26, 3.6, 22),
			MaxHealth = 100,
			Anchored = false,
			RespawnTime = 3.0,
			Material = Enum.Material.Wood,
			IsArmored = false,
			Colors = {
				Head = Color3.fromRGB(224, 190, 130),
				Torso = Color3.fromRGB(164, 114, 68),
				Arms = Color3.fromRGB(206, 166, 108),
				Legs = Color3.fromRGB(128, 88, 52),
				Headband = Color3.fromRGB(34, 52, 98),
				Plate = Color3.fromRGB(198, 208, 224),
				Accent = Color3.fromRGB(232, 206, 152),
				TargetPrimary = Color3.fromRGB(214, 54, 48),
			},
		},
		{
			Name = "Dummy de Treino 2",
			Position = Vector3.new(38, 3.6, 22),
			MaxHealth = 100,
			Anchored = false,
			RespawnTime = 3.0,
			Material = Enum.Material.Wood,
			IsArmored = false,
			Colors = {
				Head = Color3.fromRGB(224, 190, 130),
				Torso = Color3.fromRGB(164, 114, 68),
				Arms = Color3.fromRGB(206, 166, 108),
				Legs = Color3.fromRGB(128, 88, 52),
				Headband = Color3.fromRGB(34, 52, 98),
				Plate = Color3.fromRGB(198, 208, 224),
				Accent = Color3.fromRGB(232, 206, 152),
				TargetPrimary = Color3.fromRGB(214, 54, 48),
			},
		},
		{
			Name = "Dummy Resistente",
			Position = Vector3.new(32, 3.6, 32),
			MaxHealth = 500,
			Anchored = false,
			RespawnTime = 4.0,
			Material = Enum.Material.Metal,
			IsArmored = true,
			Colors = {
				Head = Color3.fromRGB(68, 60, 56),
				Torso = Color3.fromRGB(48, 42, 46),
				Arms = Color3.fromRGB(84, 70, 52),
				Legs = Color3.fromRGB(40, 36, 40),
				Headband = Color3.fromRGB(148, 32, 38),
				Plate = Color3.fromRGB(238, 194, 76),
				Accent = Color3.fromRGB(222, 174, 62),
				TargetPrimary = Color3.fromRGB(240, 192, 62),
			},
		},
		{
			Name = "Dummy de Contra-Ataque",
			Position = Vector3.new(26, 3.6, 32),
			MaxHealth = 250,
			Anchored = false,
			RespawnTime = 3.5,
			Material = Enum.Material.Wood,
			IsArmored = false,
			IsCounterDummy = true,
			Colors = {
				Head = Color3.fromRGB(222, 180, 126),
				Torso = Color3.fromRGB(148, 50, 46),
				Arms = Color3.fromRGB(190, 124, 94),
				Legs = Color3.fromRGB(98, 44, 42),
				Headband = Color3.fromRGB(204, 28, 42),
				Plate = Color3.fromRGB(228, 212, 196),
				Accent = Color3.fromRGB(245, 86, 46),
				TargetPrimary = Color3.fromRGB(238, 62, 44),
			},
		},
	} :: { DummySpawnConfig },

	-- Contrato de rede e validação do servidor
	RemotesFolderName = "Remotes",
	CombatActionRemoteName = "CombatAction",
	CombatVFXRemoteName = "CombatVFX",
	ServerCooldownTolerance = 0.04,
}

return CombatConfig
