--!strict
-- BossAndEnemyConfig.luau
-- Módulo único orientado a dados (Data-Driven) baseado em CONTENT_BLUEPRINT_1_300.md:
-- - PityRules (Bosses Endgame, Drop & Extração da Kyuubi, Bijūs 1–10)
-- - BaseArchetypes (6 famílias de inimigos)
-- - StyleModifiers (modificadores elementais/estilo com StatusTag)
-- - EnemyModifiers.Affixes (Blindado, Veloz, Explosivo, Regenerativo, MestreParry)
-- - ExamTrials (provas jogáveis reais para Chūnin, Linhagem, Jōnin e ANBU/Sannin)
-- - BossPhaseRules & KyuubiTrialConfig

export type PityRule = {
	HardPity: number,
	FragmentItemId: string,
	RewardItemId: string,
}

export type AffixConfig = {
	Id: string,
	Label: string,
	MinLevel: number,
	PoiseMult: number?,
	DashCdMult: number?,
	TriggerHpPct: number?,
	TelegraphSec: number?,
	RegenPctPerSec: number?,
	OutOfCombatDelay: number?,
	ParryChance: number?,
	XpMult: number?,
	RyoMult: number?,
	Color: Color3,
}

export type StyleModifierConfig = {
	Id: string,
	Label: string,
	StatusTag: string,
	AccentColor: Color3,
	DamageMult: number,
}

export type ExamTrialConfig = {
	Id: string,
	Name: string,
	GiverId: string,
	MinLevel: number,
	TimeLimitSeconds: number,
	ExaminerName: string,
	ExaminerSubtitle: string,
	ExaminerArchetype: string,
	ExaminerLevel: number,
	ExaminerHealth: number,
	ExaminerDamage: number,
	ExaminerSpeed: number,
	TorsoColor: Color3,
	AccentColor: Color3,
	RewardSummary: string,
}

local BossAndEnemyConfig = {}

-- Regras centralizadas de Pity (CONTENT_BLUEPRINT_1_300.md — Parte 4)
BossAndEnemyConfig.PityRules = {
	boss_ocular = { HardPity = 50, FragmentItemId = "frag_ocular", RewardItemId = "scroll_ems" },
	boss_selos = { HardPity = 45, FragmentItemId = "frag_selos", RewardItemId = "scroll_onmyoton" },
	boss_jinton = { HardPity = 50, FragmentItemId = "frag_jinton", RewardItemId = "scroll_jinton" },
	kyuubi_drop = { HardPity = 30, FragmentItemId = "frag_kyuubi_seal", RewardItemId = "PergaminhoExtracaoKyuubi" },
	kyuubi_extract = {
		BaseChance = 0.025,
		HardPityFragments = 15,
		FragmentItemId = "FragmentoExtracaoKyuubi",
	},
}

-- 6 Famílias Base de Inimigos (mapeamento para comportamento de IA)
BossAndEnemyConfig.BaseArchetypes = {
	ShinobiEquilibrado = { MeleeCadence = 1.50, SkillCadence = 5.4, PreferredRange = 8.0, PoiseMult = 1.0 },
	AssassinoFlanqueador = { MeleeCadence = 1.20, SkillCadence = 4.4, PreferredRange = 7.5, PoiseMult = 0.85 },
	TanqueBruiser = { MeleeCadence = 1.85, SkillCadence = 6.2, PreferredRange = 9.0, PoiseMult = 1.55 },
	ControladorMarionetista = { MeleeCadence = 1.70, SkillCadence = 4.2, PreferredRange = 22.0, PoiseMult = 0.9 },
	FeraMatilha = { MeleeCadence = 1.25, SkillCadence = 5.0, PreferredRange = 7.0, PoiseMult = 0.95 },
	ConstrutoGolem = { MeleeCadence = 2.00, SkillCadence = 6.0, PreferredRange = 9.5, PoiseMult = 1.75 },
}

-- Modificadores Elementais & de Estilo (StyleModifier)
BossAndEnemyConfig.StyleModifiers = {
	Katon = { Id = "Katon", Label = "Katon", StatusTag = "Burn", AccentColor = Color3.fromRGB(255, 114, 48), DamageMult = 1.08 },
	Suiton = { Id = "Suiton", Label = "Suiton", StatusTag = "Wet", AccentColor = Color3.fromRGB(68, 178, 255), DamageMult = 1.05 },
	Raiton = { Id = "Raiton", Label = "Raiton", StatusTag = "Shock", AccentColor = Color3.fromRGB(118, 214, 255), DamageMult = 1.10 },
	Futon = { Id = "Futon", Label = "Futon", StatusTag = "Wind", AccentColor = Color3.fromRGB(132, 238, 174), DamageMult = 1.06 },
	Doton = { Id = "Doton", Label = "Doton", StatusTag = "Earth", AccentColor = Color3.fromRGB(196, 152, 92), DamageMult = 1.05 },
	Kenjutsu = { Id = "Kenjutsu", Label = "Kenjutsu", StatusTag = "Bleed", AccentColor = Color3.fromRGB(214, 220, 230), DamageMult = 1.10 },
	Inton = { Id = "Inton", Label = "Inton (Yin)", StatusTag = "Yin", AccentColor = Color3.fromRGB(178, 108, 255), DamageMult = 1.12 },
	Yoton = { Id = "Yoton", Label = "Yōton (Yang)", StatusTag = "Yang", AccentColor = Color3.fromRGB(255, 220, 102), DamageMult = 1.08 },
} :: { [string]: StyleModifierConfig }

BossAndEnemyConfig.Tier1StyleList = { "Katon", "Suiton", "Raiton", "Futon", "Doton", "Kenjutsu" }

-- Affixes de Elite & Endgame (Nv. 60+)
BossAndEnemyConfig.EnemyModifiers = {
	Affixes = {
		Blindado = {
			Id = "Blindado",
			Label = "Blindado",
			MinLevel = 60,
			PoiseMult = 1.6,
			RyoMult = 1.25,
			Color = Color3.fromRGB(186, 196, 212),
		},
		Veloz = {
			Id = "Veloz",
			Label = "Veloz",
			MinLevel = 60,
			DashCdMult = 0.65,
			XpMult = 1.25,
			Color = Color3.fromRGB(98, 234, 212),
		},
		Explosivo = {
			Id = "Explosivo",
			Label = "Explosivo",
			MinLevel = 100,
			TriggerHpPct = 0.30,
			TelegraphSec = 1.2,
			XpMult = 1.20,
			Color = Color3.fromRGB(255, 112, 54),
		},
		Regenerativo = {
			Id = "Regenerativo",
			Label = "Regenerativo",
			MinLevel = 130,
			RegenPctPerSec = 0.015,
			OutOfCombatDelay = 4.0,
			RyoMult = 1.25,
			Color = Color3.fromRGB(108, 236, 128),
		},
		MestreParry = {
			Id = "MestreParry",
			Label = "Mestre de Parry",
			MinLevel = 180,
			ParryChance = 0.35,
			XpMult = 1.50,
			RyoMult = 1.50,
			Color = Color3.fromRGB(255, 212, 86),
		},
	} :: { [string]: AffixConfig },
}

-- Fases de Bosses Endgame (transições reais em 60% e 25% HP)
BossAndEnemyConfig.BossPhaseThresholds = {
	Phase2HpPct = 0.60,
	Phase3HpPct = 0.25,
	Phase2CloneCount = 2,
	Phase2SpeedMult = 1.15,
	Phase3SpeedMult = 1.28,
}

-- Provas / Exames Jogáveis Reais (substituem botões instantâneos de promoção)
BossAndEnemyConfig.ExamTrials = {
	ChuninExam = {
		Id = "ChuninExam",
		Name = "Exame Chūnin (Combate Real)",
		GiverId = "Kakashi",
		MinLevel = 60,
		TimeLimitSeconds = 180,
		ExaminerName = "Examinador Chūnin (Prova)",
		ExaminerSubtitle = "PROVA CHŪNIN • DERROTE PARA PROMOVER",
		ExaminerArchetype = "Cacador",
		ExaminerLevel = 60,
		ExaminerHealth = 1450,
		ExaminerDamage = 32,
		ExaminerSpeed = 16,
		TorsoColor = Color3.fromRGB(54, 96, 62),
		AccentColor = Color3.fromRGB(92, 214, 255),
		RewardSummary = "Patente Chūnin + 2º Slot Elemental + Reações Elementais + 3 Pontos",
	},
	LineageAwakening = {
		Id = "LineageAwakening",
		Name = "Prova do Despertar de Linhagem",
		GiverId = "AnciaoVale",
		MinLevel = 90,
		TimeLimitSeconds = 180,
		ExaminerName = "Guardião da Linhagem (Prova)",
		ExaminerSubtitle = "PROVA DE LINHAGEM • DERROTE PARA DESPERTAR",
		ExaminerArchetype = "Nukenin",
		ExaminerLevel = 90,
		ExaminerHealth = 2200,
		ExaminerDamage = 40,
		ExaminerSpeed = 17,
		TorsoColor = Color3.fromRGB(48, 34, 68),
		AccentColor = Color3.fromRGB(238, 72, 92),
		RewardSummary = "Desbloqueia Slot de Genética Especial (Estágio 1)",
	},
	JoninExam = {
		Id = "JoninExam",
		Name = "Exame Jōnin de Elite (Combate Real)",
		GiverId = "Kakashi",
		MinLevel = 130,
		TimeLimitSeconds = 210,
		ExaminerName = "Instrutor Jōnin Elite (Prova)",
		ExaminerSubtitle = "PROVA JŌNIN • DERROTE PARA PROMOVER",
		ExaminerArchetype = "Cacador",
		ExaminerLevel = 130,
		ExaminerHealth = 3200,
		ExaminerDamage = 48,
		ExaminerSpeed = 17.5,
		TorsoColor = Color3.fromRGB(42, 62, 88),
		AccentColor = Color3.fromRGB(178, 118, 255),
		RewardSummary = "Patente Jōnin + Tier 2 (Inton/Yin e Yōton/Yang)",
	},
	AnbuSanninExam = {
		Id = "AnbuSanninExam",
		Name = "Prova ANBU / Sannin (Combate Real)",
		GiverId = "Jiraiya",
		MinLevel = 180,
		TimeLimitSeconds = 240,
		ExaminerName = "Capitão ANBU Sombra (Prova)",
		ExaminerSubtitle = "PROVA ANBU/SANNIN • DERROTE PARA PROMOVER",
		ExaminerArchetype = "Nukenin",
		ExaminerLevel = 180,
		ExaminerHealth = 4600,
		ExaminerDamage = 56,
		ExaminerSpeed = 18.5,
		TorsoColor = Color3.fromRGB(26, 28, 36),
		AccentColor = Color3.fromRGB(255, 118, 68),
		RewardSummary = "Rank ANBU / Sannin + Acesso a Sub-elementos (Tier 3)",
	},
} :: { [string]: ExamTrialConfig }

-- Evento Supremo Jogável — Extração da Kyuubi (Rank S+ com 3 ondas + Manifestação Final)
BossAndEnemyConfig.KyuubiTrial = {
	DurationSeconds = 480,
	Wave1EchoCount = 2,
	Wave2EchoCount = 3,
	EchoHealth = 1400,
	EchoDamage = 38,
	ManifestationHealth = 5200,
	ManifestationDamage = 62,
	ManifestationSpeed = 18,
}

-- Helpers puros para composição Data-Driven (Família + Estilo + Affixes)
function BossAndEnemyConfig.RollAffixesForLevel(level: number, rng: Random): { string }
	if level < 60 then
		return {}
	end
	local eligible: { string } = {}
	for id, cfg in BossAndEnemyConfig.EnemyModifiers.Affixes do
		if level >= cfg.MinLevel then
			table.insert(eligible, id)
		end
	end
	if #eligible == 0 then
		return {}
	end

	local count = if level >= 220 then 2 elseif level >= 60 then 1 else 0
	local chosen: { string } = {}
	for _ = 1, count do
		if #eligible == 0 then
			break
		end
		local idx = rng:NextInteger(1, #eligible)
		table.insert(chosen, eligible[idx])
		table.remove(eligible, idx)
	end
	return chosen
end

function BossAndEnemyConfig.RollStyleForLevel(level: number, rng: Random): string?
	if level < 25 then
		return nil
	end
	if level >= 130 and rng:NextNumber() < 0.25 then
		return if rng:NextNumber() < 0.5 then "Inton" else "Yoton"
	end
	local list = BossAndEnemyConfig.Tier1StyleList
	return list[rng:NextInteger(1, #list)]
end

function BossAndEnemyConfig.ComputeRewardMultipliers(affixes: { string }?): (number, number)
	local xpMult = 1.0
	local ryoMult = 1.0
	if not affixes then
		return xpMult, ryoMult
	end
	for _, id in affixes do
		local cfg = BossAndEnemyConfig.EnemyModifiers.Affixes[id]
		if cfg then
			if cfg.XpMult then
				xpMult *= cfg.XpMult
			end
			if cfg.RyoMult then
				ryoMult *= cfg.RyoMult
			end
		end
	end
	return xpMult, ryoMult
end

return BossAndEnemyConfig
