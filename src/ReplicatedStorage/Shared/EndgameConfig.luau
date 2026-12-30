--!strict
-- EndgameConfig.luau
-- Configuração centralizada das Etapas H (Mid-Game), I (Avançado/Economia) e J (Endgame/Bosses/Bijūs).

export type ElementalReactionConfig = {
	Id: string,
	Name: string,
	ElementA: string,
	ElementB: string,
	BonusMultiplier: number,
	Color: Color3,
	EffectText: string,
}

export type ClanConfig = {
	Id: string,
	Name: string,
	BonusDesc: string,
	TradeOff: string,
	BonusStat: string,
	BonusAmount: number,
}

export type TrunfoConfig = {
	Id: string,
	Name: string,
	Category: string,
	MinLevel: number,
	Cooldown: number,
	Duration: number,
	ChakraCost: number,
	Desc: string,
	TradeOff: string,
	Color: Color3,
}

export type SubElementConfig = {
	Id: string,
	Name: string,
	ReqElementA: string,
	ReqElementB: string,
	ReqMasteryLevel: number,
	ReqBossItem: string,
	Color: Color3,
}

export type BijuuConfig = {
	Id: string,
	Tails: number,
	Name: string,
	Nature: string,
	ChakraBonus: number,
	VitalityBonus: number,
	TradeOff: string,
	Color: Color3,
}

export type BossDropEntry = {
	ItemId: string,
	ItemName: string,
	Chance: number, -- 0.005 a 0.05 (0.5% a 5%) ou maior para drops comuns
	IsRare: boolean,
	PityKey: string?,
	PityThreshold: number?,
}

export type EndgameBossConfig = {
	Id: string,
	Name: string,
	Title: string,
	Level: number,
	MaxHealth: number,
	WalkSpeed: number,
	BaseDamage: number,
	AggroRange: number,
	XpReward: number,
	RyoReward: number,
	RespawnTime: number,
	SpawnPosition: Vector3,
	TorsoColor: Color3,
	AccentColor: Color3,
	Drops: { BossDropEntry },
}

local EndgameConfig = {}

-- Contratos de rede (RemotesRegistry)
EndgameConfig.SocialRemoteName = "SocialAction"
EndgameConfig.EndgameRemoteName = "EndgameAction"
EndgameConfig.GlobalBannerRemoteName = "GlobalBanner"

-- Requisitos de Nível por Marco (Etapas H, I, J)
EndgameConfig.ChuninMinLevel = 60
EndgameConfig.LineageMinLevel = 90
EndgameConfig.JoninMinLevel = 130
EndgameConfig.AnbuSanninMinLevel = 180
EndgameConfig.Tier4MinLevel = 250

-- Economia Gold Sink (Etapa I)
EndgameConfig.MaxEquipUpgradeLevel = 10
EndgameConfig.StatResetRyoCost = 250
EndgameConfig.ReAffinityRyoCost = 800
EndgameConfig.PartyMaxMembers = 4
EndgameConfig.PartyXpBonusPerMember = 0.12

function EndgameConfig.GetUpgradeCost(currentPlus: number): number
	local lvl = math.max(0, math.floor(currentPlus))
	return 150 + lvl * lvl * 120
end

-- Etapa H: 5 Reações Elementais (2 slots de elemento)
EndgameConfig.ElementalReactions = {
	{
		Id = "Conducao",
		Name = "Condução",
		ElementA = "Suiton",
		ElementB = "Raiton",
		BonusMultiplier = 1.38,
		Color = Color3.fromRGB(98, 224, 255),
		EffectText = "CONDUÇÃO! +38% Dano Elétrico",
	},
	{
		Id = "Combustao",
		Name = "Combustão",
		ElementA = "Futon",
		ElementB = "Katon",
		BonusMultiplier = 1.42,
		Color = Color3.fromRGB(255, 118, 38),
		EffectText = "COMBUSTÃO! +42% Explosão Flamejante",
	},
	{
		Id = "Lama",
		Name = "Lama",
		ElementA = "Doton",
		ElementB = "Suiton",
		BonusMultiplier = 1.28,
		Color = Color3.fromRGB(148, 116, 78),
		EffectText = "LAMA! +28% Dano & Lentidão",
	},
	{
		Id = "SoloQuente",
		Name = "Solo Quente",
		ElementA = "Doton",
		ElementB = "Katon",
		BonusMultiplier = 1.35,
		Color = Color3.fromRGB(238, 92, 46),
		EffectText = "SOLO QUENTE! +35% Dano Vulcânico",
	},
	{
		Id = "Vapor",
		Name = "Vapor",
		ElementA = "Katon",
		ElementB = "Suiton",
		BonusMultiplier = 1.32,
		Color = Color3.fromRGB(216, 234, 248),
		EffectText = "VAPOR! +32% Dano de Pressão",
	},
} :: { ElementalReactionConfig }

function EndgameConfig.FindElementalReaction(elemA: string, elemB: string): ElementalReactionConfig?
	if elemA == "" or elemB == "" or elemA == elemB then
		return nil
	end
	for _, reaction in EndgameConfig.ElementalReactions do
		if (reaction.ElementA == elemA and reaction.ElementB == elemB)
			or (reaction.ElementA == elemB and reaction.ElementB == elemA)
		then
			return reaction
		end
	end
	return nil
end

-- Etapa H: Clãs com identidade e Trade-off equilibrado
EndgameConfig.Clans = {
	Uchiha = {
		Id = "Uchiha",
		Name = "Clã Uchiha",
		BonusDesc = "+4 Ninjutsu e afinidade com Sharingan/Katon.",
		TradeOff = "-5% Stamina máx. sob uso intenso de Genética.",
		BonusStat = "Ninjutsu",
		BonusAmount = 4,
	},
	Hyuga = {
		Id = "Hyuga",
		Name = "Clã Hyūga",
		BonusDesc = "+4 Taijutsu e precisão defensiva com Byakugan.",
		TradeOff = "Alcance de projéteis elementais -5%.",
		BonusStat = "Taijutsu",
		BonusAmount = 4,
	},
	Uzumaki = {
		Id = "Uzumaki",
		Name = "Clã Uzumaki",
		BonusDesc = "+4 Vitalidade e enorme reserva de Chakra.",
		TradeOff = "Cooldown de Dash +0.1s.",
		BonusStat = "Vitalidade",
		BonusAmount = 4,
	},
	Senju = {
		Id = "Senju",
		Name = "Clã Senju",
		BonusDesc = "+4 Chakra e regeneração superior.",
		TradeOff = "Custo de Stamina em ataques pesados +8%.",
		BonusStat = "Chakra",
		BonusAmount = 4,
	},
	Nara = {
		Id = "Nara",
		Name = "Clã Nara",
		BonusDesc = "+4 Agilidade e controle tático de sombras (Yin).",
		TradeOff = "HP base -5% em troca de controle.",
		BonusStat = "Agilidade",
		BonusAmount = 4,
	},
} :: { [string]: ClanConfig }

EndgameConfig.ClanOrder = { "Uchiha", "Hyuga", "Uzumaki", "Senju", "Nara" }

-- Estágios de Evolução de Linhagem (Etapa H -> J)
EndgameConfig.LineageStages = {
	[1] = "Despertar Base (1–2 Tomoe / Base)",
	[2] = "Forma Madura (3 Tomoe / Avançado)",
	[3] = "Mangekyō / Ápice de Clã",
	[4] = "Lendário (EMS / Rinnegan / Tenseigan)",
}

-- Etapa I: Tier 2 (Jōnin Nv. 130+) e Tier 3 (ANBU/Sannin Nv. 180+)
EndgameConfig.Tier2Elements = { "Inton", "Yoton" }

EndgameConfig.SubElements = {
	Mokuton = {
		Id = "Mokuton",
		Name = "Mokuton (Madeira)",
		ReqElementA = "Doton",
		ReqElementB = "Suiton",
		ReqMasteryLevel = 2,
		ReqBossItem = "NucleoElemental",
		Color = Color3.fromRGB(78, 168, 72),
	},
	Hyouton = {
		Id = "Hyouton",
		Name = "Hyouton (Gelo)",
		ReqElementA = "Suiton",
		ReqElementB = "Futon",
		ReqMasteryLevel = 2,
		ReqBossItem = "NucleoElemental",
		Color = Color3.fromRGB(146, 232, 255),
	},
	Ranton = {
		Id = "Ranton",
		Name = "Ranton (Tempestade)",
		ReqElementA = "Suiton",
		ReqElementB = "Raiton",
		ReqMasteryLevel = 2,
		ReqBossItem = "NucleoElemental",
		Color = Color3.fromRGB(132, 166, 255),
	},
	Youton = {
		Id = "Youton",
		Name = "Youton (Lava)",
		ReqElementA = "Katon",
		ReqElementB = "Doton",
		ReqMasteryLevel = 2,
		ReqBossItem = "NucleoElemental",
		Color = Color3.fromRGB(255, 92, 34),
	},
} :: { [string]: SubElementConfig }

EndgameConfig.SubElementOrder = { "Mokuton", "Hyouton", "Ranton", "Youton" }

-- Etapa J: Tier 4 Lendário (Nv. 250+)
EndgameConfig.Tier4Elements = { "Jinton", "Onmyoton" }

-- Etapa I: 4º Eixo de Build — Trunfo Ativo (Tecla [T])
EndgameConfig.Trunfos = {
	KenjutsuIai = {
		Id = "KenjutsuIai",
		Name = "Kenjutsu: Postura Iai",
		Category = "Estilo",
		MinLevel = 130,
		Cooldown = 22,
		Duration = 10,
		ChakraCost = 20,
		Desc = "+22% dano físico e velocidade de ataque por 10s.",
		TradeOff = "Reduz defesa passiva em 10% durante a postura.",
		Color = Color3.fromRGB(214, 224, 242),
	},
	FuinjutsuSelo = {
		Id = "FuinjutsuSelo",
		Name = "Fūinjutsu: Selo de Contenção",
		Category = "Selamento",
		MinLevel = 145,
		Cooldown = 26,
		Duration = 8,
		ChakraCost = 28,
		Desc = "Reduz custo de Jutsus em 20% e recupera Chakra ao acertar.",
		TradeOff = "Velocidade de corrida -8% enquanto ativo.",
		Color = Color3.fromRGB(168, 118, 255),
	},
	KuchiyoseSapo = {
		Id = "KuchiyoseSapo",
		Name = "Kuchiyose: Invocação dos Sapos",
		Category = "Invocação",
		MinLevel = 160,
		Cooldown = 34,
		Duration = 12,
		ChakraCost = 36,
		Desc = "Onda de impacto em área + bônus de salto e força física.",
		TradeOff = "Alto consumo de Chakra inicial.",
		Color = Color3.fromRGB(232, 92, 68),
	},
	OitoPortoes = {
		Id = "OitoPortoes",
		Name = "Hachimon: Oito Portões Internos",
		Category = "Modo",
		MinLevel = 180,
		Cooldown = 40,
		Duration = 12,
		ChakraCost = 15,
		Desc = "+35% Taijutsu e velocidade extrema por 12s.",
		TradeOff = "Drena 2% HP/s enquanto o portão estiver aberto.",
		Color = Color3.fromRGB(56, 232, 134),
	},
	ModoSabio = {
		Id = "ModoSabio",
		Name = "Senjutsu: Modo Sábio",
		Category = "Modo",
		MinLevel = 220,
		Cooldown = 45,
		Duration = 15,
		ChakraCost = 25,
		Desc = "+28% Ninjutsu, +20% Taijutsu e detecção sensorial.",
		TradeOff = "Exige 15s de recarga de energia natural após término.",
		Color = Color3.fromRGB(255, 178, 56),
	},
} :: { [string]: TrunfoConfig }

EndgameConfig.TrunfoOrder = { "KenjutsuIai", "FuinjutsuSelo", "KuchiyoseSapo", "OitoPortoes", "ModoSabio" }

-- Etapa J: Catálogo das 10 Bijūs (1 a 10 Caudas)
EndgameConfig.Bijuus = {
	Shukaku = {
		Id = "Shukaku",
		Tails = 1,
		Name = "Shukaku (Ichibi)",
		Nature = "Areia / Vento / Jiton",
		ChakraBonus = 30,
		VitalityBonus = 15,
		TradeOff = "Dreno de Stamina em dash +10%.",
		Color = Color3.fromRGB(218, 186, 128),
	},
	Matatabi = {
		Id = "Matatabi",
		Tails = 2,
		Name = "Matatabi (Nibi)",
		Nature = "Fogo Azul (Katon)",
		ChakraBonus = 35,
		VitalityBonus = 12,
		TradeOff = "Defesa física -6%.",
		Color = Color3.fromRGB(58, 168, 255),
	},
	Isobu = {
		Id = "Isobu",
		Tails = 3,
		Name = "Isobu (Sanbi)",
		Nature = "Água (Suiton) / Coral",
		ChakraBonus = 32,
		VitalityBonus = 24,
		TradeOff = "Velocidade de corrida -4%.",
		Color = Color3.fromRGB(72, 184, 178),
	},
	SonGoku = {
		Id = "SonGoku",
		Tails = 4,
		Name = "Son Gokū (Yonbi)",
		Nature = "Lava (Youton)",
		ChakraBonus = 40,
		VitalityBonus = 20,
		TradeOff = "Cooldown de Jutsus +5%.",
		Color = Color3.fromRGB(246, 98, 42),
	},
	Kokuo = {
		Id = "Kokuo",
		Tails = 5,
		Name = "Kokuō (Gobi)",
		Nature = "Vapor (Futton)",
		ChakraBonus = 42,
		VitalityBonus = 18,
		TradeOff = "Consumo passivo de F +15%.",
		Color = Color3.fromRGB(232, 236, 246),
	},
	Saiken = {
		Id = "Saiken",
		Tails = 6,
		Name = "Saiken (Rokubi)",
		Nature = "Bolhas / Ácido (Suiton)",
		ChakraBonus = 45,
		VitalityBonus = 22,
		TradeOff = "Velocidade de ataque leve -5%.",
		Color = Color3.fromRGB(168, 198, 246),
	},
	Chomei = {
		Id = "Chomei",
		Tails = 7,
		Name = "Chōmei (Nanabi)",
		Nature = "Vento / Voo (Futon)",
		ChakraBonus = 44,
		VitalityBonus = 16,
		TradeOff = "HP máximo -4% em troca de mobilidade aérea.",
		Color = Color3.fromRGB(116, 224, 128),
	},
	Gyuki = {
		Id = "Gyuki",
		Tails = 8,
		Name = "Gyūki (Hachibi)",
		Nature = "Tinta / Força / Raio",
		ChakraBonus = 55,
		VitalityBonus = 32,
		TradeOff = "Custo de bloqueio +8%.",
		Color = Color3.fromRGB(178, 122, 86),
	},
	Kurama = {
		Id = "Kurama",
		Tails = 9,
		Name = "Kurama (Kyūbi — 9 Caudas)",
		Nature = "Chakra Puro / Sensorial / Fogo",
		ChakraBonus = 75,
		VitalityBonus = 40,
		TradeOff = "Dreno elevado de Chakra em modo manto.",
		Color = Color3.fromRGB(255, 114, 34),
	},
	Jubi = {
		Id = "Jubi",
		Tails = 10,
		Name = "Jūbi (10 Caudas — Evento Mítico)",
		Nature = "Todas as Naturezas / Onmyōton",
		ChakraBonus = 100,
		VitalityBonus = 55,
		TradeOff = "Instabilidade de Chakra em combate prolongado.",
		Color = Color3.fromRGB(186, 134, 246),
	},
} :: { [string]: BijuuConfig }

EndgameConfig.BijuuOrder = {
	"Shukaku",
	"Matatabi",
	"Isobu",
	"SonGoku",
	"Kokuo",
	"Saiken",
	"Chomei",
	"Gyuki",
	"Kurama",
	"Jubi",
}

-- Evento Supremo — Extração da Kyuubi (alinhado ao CONTENT_BLUEPRINT_1_300.md / BossAndEnemyConfig)
EndgameConfig.KyuubiExtraction = {
	RequiredItemId = "PergaminhoExtracaoKyuubi",
	BaseSuccessChance = 0.025, -- 2.5% base (validado no servidor)
	PityBonusPerFail = 0.0,
	GuaranteedAtPity = 15, -- Hard Pity em 15 fragmentos
	FailXpReward = 800,
	FailRyoReward = 1200,
	SuccessTitle = "Jinchūriki da Nove Caudas",
	BadgeId = 0, -- Preencher no Creator Hub quando publicar a Badge oficial
}

-- Bosses de Endgame no Mundo Aberto (Etapa J)
EndgameConfig.Bosses = {
	{
		Id = "Boss_SanninRenegado",
		Name = "Sannin Renegado",
		Title = "BOSS TIER 3 • NV. 160",
		Level = 160,
		MaxHealth = 3200,
		WalkSpeed = 16,
		BaseDamage = 42,
		AggroRange = 64,
		XpReward = 650,
		RyoReward = 520,
		RespawnTime = 45,
		SpawnPosition = Vector3.new(0, 4.0, -568), -- Fundo da Floresta da Morte (Instância)
		TorsoColor = Color3.fromRGB(64, 34, 92),
		AccentColor = Color3.fromRGB(184, 118, 255),
		Drops = {
			{
				ItemId = "NucleoElemental",
				ItemName = "Núcleo Elemental (Tier 3)",
				Chance = 0.35,
				IsRare = false,
				PityKey = "Boss_Sannin_Nucleo",
				PityThreshold = 4,
			},
			{
				ItemId = "MantoNuvemVermelha",
				ItemName = "Manto Nuvem Vermelha (Relíquia)",
				Chance = 0.04,
				IsRare = true,
				PityKey = "Boss_Sannin_Manto",
				PityThreshold = 25,
			},
		},
	},
	{
		Id = "Boss_GuardiaoSeisVias",
		Name = "Guardião das Seis Vias",
		Title = "BOSS TIER 4 • NV. 255",
		Level = 255,
		MaxHealth = 5800,
		WalkSpeed = 17,
		BaseDamage = 58,
		AggroRange = 68,
		XpReward = 1400,
		RyoReward = 1100,
		RespawnTime = 60,
		SpawnPosition = Vector3.new(618, 4.0, -20), -- Santuário do Deserto em Sunagakure (Instância)
		TorsoColor = Color3.fromRGB(224, 224, 236),
		AccentColor = Color3.fromRGB(142, 234, 255),
		Drops = {
			{
				ItemId = "ReliquiaOnmyoton",
				ItemName = "Relíquia Onmyōton (Tier 4)",
				Chance = 0.05,
				IsRare = true,
				PityKey = "Boss_SeisVias_Reliquia",
				PityThreshold = 15,
			},
			{
				ItemId = "ArmaduraLendaria",
				ItemName = "Armadura Lendária Shinobi",
				Chance = 0.025,
				IsRare = true,
				PityKey = "Boss_SeisVias_Armadura",
				PityThreshold = 30,
			},
		},
	},
	{
		Id = "Boss_PortadorKyuubi",
		Name = "Portador da Nove Caudas",
		Title = "BOSS SUPREMO • NV. 280",
		Level = 280,
		MaxHealth = 8500,
		WalkSpeed = 18,
		BaseDamage = 72,
		AggroRange = 72,
		XpReward = 2200,
		RyoReward = 1800,
		RespawnTime = 75,
		SpawnPosition = Vector3.new(-612, 4.0, -20), -- Arena da Cachoeira no Vale do Fim (Instância)
		TorsoColor = Color3.fromRGB(178, 42, 28),
		AccentColor = Color3.fromRGB(255, 118, 38),
		Drops = {
			{
				ItemId = "PergaminhoExtracaoKyuubi",
				ItemName = "Pergaminho de Extração da Kyuubi",
				Chance = 0.03,
				IsRare = true,
				PityKey = "Boss_Kyuubi_Scroll",
				PityThreshold = 20,
			},
			{
				ItemId = "FragmentoChakraKyuubi",
				ItemName = "Fragmento de Chakra da Kyuubi",
				Chance = 0.50,
				IsRare = false,
				PityKey = nil,
				PityThreshold = nil,
			},
		},
	},
} :: { EndgameBossConfig }

-- Títulos & Badges (Etapa I / J)
EndgameConfig.Titles = {
	"Genin da Folha",
	"Sobrevivente do Exame Chūnin",
	"Despertar da Linhagem",
	"Jōnin de Elite",
	"ANBU / Sannin Lendário",
	"Kage da Folha",
	"Jinchūriki da Nove Caudas",
}

return EndgameConfig
