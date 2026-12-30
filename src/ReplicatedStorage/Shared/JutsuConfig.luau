--!strict
-- JutsuConfig.luau
-- Configuração centralizada de Elementos, Genéticas, Loadout (2 Elementos + 1 Genética),
-- Jutsus e helpers puros de validação compartilhados entre cliente e servidor.

export type JutsuCategory = "ProjectileAoE" | "Barrier" | "Mobility" | "Control" | "Genetic"

export type ElementConfig = {
	Id: string,
	Name: string,
	Color: Color3,
	ElementType: string?,
	SourceTag: string?,
	StatusTag: string?,
}

export type GeneticConfig = {
	Id: string,
	Name: string,
	Color: Color3,
}

export type LoadoutSelection = {
	Element1: string,
	Element2: string,
	Genetic: string,
}

export type JutsuEntry = {
	Id: string,
	DisplayName: string,
	ShortName: string,
	Element: string, -- "Katon" | "Suiton" | "Raiton" | "Futon" | "Doton" | "General" | "Genetic"
	Genetic: string?, -- obrigatório quando Element == "Genetic"
	Category: JutsuCategory,
	ChakraCost: number,
	Cooldown: number,
	CastTime: number,
	SealCount: number,
	Damage: number,
	Radius: number?,
	Range: number?,
	Speed: number?,
	ConeWidth: number?,
	Knockback: number?,
	UpwardKnockback: number?,
	WallSize: Vector3?,
	WallDuration: number?,
	ForwardOffset: number?,
	Distance: number?,
	BuffDuration: number?,
	Color: Color3,
}

local ElementOrder: { string } = {
	"Katon",
	"Suiton",
	"Raiton",
	"Futon",
	"Doton",
	"Inton",
	"Yoton",
	"Mokuton",
	"Hyouton",
	"Ranton",
	"Youton",
	"Jinton",
	"Onmyoton",
}

local Elements: { [string]: ElementConfig } = {
	Nenhum = {
		Id = "Nenhum",
		Name = "Nenhum",
		Color = Color3.fromRGB(165, 178, 204),
		ElementType = "Nenhum",
		SourceTag = "Base",
	},
	Katon = {
		Id = "Katon",
		Name = "Katon (Fogo)",
		Color = Color3.fromRGB(255, 108, 36),
		ElementType = "Tier1",
		SourceTag = "Base",
		StatusTag = "Combustao",
	},
	Suiton = {
		Id = "Suiton",
		Name = "Suiton (Água)",
		Color = Color3.fromRGB(48, 168, 255),
		ElementType = "Tier1",
		SourceTag = "Base",
		StatusTag = "Vapor",
	},
	Raiton = {
		Id = "Raiton",
		Name = "Raiton (Raio)",
		Color = Color3.fromRGB(255, 224, 72),
		ElementType = "Tier1",
		SourceTag = "Base",
		StatusTag = "Conducao",
	},
	Futon = {
		Id = "Futon",
		Name = "Futon (Vento)",
		Color = Color3.fromRGB(142, 238, 255),
		ElementType = "Tier1",
		SourceTag = "Base",
		StatusTag = "Combustao",
	},
	Doton = {
		Id = "Doton",
		Name = "Doton (Terra)",
		Color = Color3.fromRGB(178, 134, 82),
		ElementType = "Tier1",
		SourceTag = "Base",
		StatusTag = "Lama",
	},
	Inton = {
		Id = "Inton",
		Name = "Inton (Yin / Genjutsu)",
		Color = Color3.fromRGB(146, 98, 236),
		ElementType = "Inton",
		SourceTag = "MissaoEndgame",
	},
	Yoton = {
		Id = "Yoton",
		Name = "Yōton (Yang / Médico)",
		Color = Color3.fromRGB(118, 244, 174),
		ElementType = "Yōton",
		SourceTag = "MissaoEndgame",
	},
	Mokuton = {
		Id = "Mokuton",
		Name = "Mokuton (Madeira)",
		Color = Color3.fromRGB(78, 168, 72),
		ElementType = "Tier3",
		SourceTag = "BossDrop",
	},
	Hyouton = {
		Id = "Hyouton",
		Name = "Hyouton (Gelo)",
		Color = Color3.fromRGB(146, 232, 255),
		ElementType = "Tier3",
		SourceTag = "BossDrop",
	},
	Ranton = {
		Id = "Ranton",
		Name = "Ranton (Tempestade)",
		Color = Color3.fromRGB(132, 166, 255),
		ElementType = "Tier3",
		SourceTag = "BossDrop",
	},
	Youton = {
		Id = "Youton",
		Name = "Youton (Lava)",
		Color = Color3.fromRGB(255, 92, 34),
		ElementType = "Tier3",
		SourceTag = "BossDrop",
	},
	Jinton = {
		Id = "Jinton",
		Name = "Jinton (Poeira • Kekkei Tōta)",
		Color = Color3.fromRGB(246, 246, 255),
		ElementType = "Tier4",
		SourceTag = "BossDrop",
	},
	Onmyoton = {
		Id = "Onmyoton",
		Name = "Onmyōton (Yin-Yang)",
		Color = Color3.fromRGB(196, 146, 255),
		ElementType = "Onmyōton",
		SourceTag = "BossDrop",
	},
}

local GeneticOrder: { string } = {
	"None",
	"Uchiha",
	"Hyuga",
	"Uzumaki",
}

local Genetics: { [string]: GeneticConfig } = {
	None = {
		Id = "None",
		Name = "Nenhuma",
		Color = Color3.fromRGB(165, 178, 204),
	},
	Uchiha = {
		Id = "Uchiha",
		Name = "Uchiha (Sharingan)",
		Color = Color3.fromRGB(224, 38, 48),
	},
	Hyuga = {
		Id = "Hyuga",
		Name = "Hyūga (Byakugan)",
		Color = Color3.fromRGB(218, 228, 255),
	},
	Uzumaki = {
		Id = "Uzumaki",
		Name = "Uzumaki (Vitalidade)",
		Color = Color3.fromRGB(255, 152, 68),
	},
}

local JutsuOrder: { string } = {
	"KatonGoukakyuu",
	"SuitonSuiryuudan",
	"RaitonChidori",
	"DotonDoryuheki",
	"ShunshinAprimorado",
	"FutonReppushou",
	"IntonGenjutsu",
	"YotonPalmaMistica",
	"MokutonPrisao",
	"HyoutonEspelhos",
	"RantonLaser",
	"YoutonMagma",
	"JintonDesintegracao",
	"OnmyotonEsfera",
	"UchihaSharingan",
	"HyugaByakugan",
}

local Jutsus: { [string]: JutsuEntry } = {
	KatonGoukakyuu = {
		Id = "KatonGoukakyuu",
		DisplayName = "Katon: Goukakyuu no Jutsu",
		ShortName = "Bola Fogo",
		Element = "Katon",
		Category = "ProjectileAoE",
		ChakraCost = 28,
		Cooldown = 7.0,
		CastTime = 0.45,
		SealCount = 3,
		Damage = 34,
		Radius = 9.5,
		Range = 85,
		Speed = 95,
		Knockback = 36,
		UpwardKnockback = 14,
		Color = Color3.fromRGB(255, 108, 36),
	},
	DotonDoryuheki = {
		Id = "DotonDoryuheki",
		DisplayName = "Doton: Doryuheki",
		ShortName = "Muro Terra",
		Element = "Doton",
		Category = "Barrier",
		ChakraCost = 24,
		Cooldown = 9.0,
		CastTime = 0.40,
		SealCount = 2,
		Damage = 0,
		WallSize = Vector3.new(16, 11, 2.6),
		WallDuration = 7.5,
		ForwardOffset = 7.5,
		Color = Color3.fromRGB(178, 134, 82),
	},
	ShunshinAprimorado = {
		Id = "ShunshinAprimorado",
		DisplayName = "Shunshin Aprimorado",
		ShortName = "Shunshin+",
		Element = "General",
		Category = "Mobility",
		ChakraCost = 18,
		Cooldown = 6.0,
		CastTime = 0.22,
		SealCount = 1,
		Damage = 0,
		Distance = 42,
		Color = Color3.fromRGB(92, 232, 168),
	},
	FutonReppushou = {
		Id = "FutonReppushou",
		DisplayName = "Futon: Reppushou",
		ShortName = "Palma Vento",
		Element = "Futon",
		Category = "Control",
		ChakraCost = 20,
		Cooldown = 5.5,
		CastTime = 0.35,
		SealCount = 2,
		Damage = 22,
		Range = 28,
		ConeWidth = 11,
		Knockback = 62,
		UpwardKnockback = 18,
		Color = Color3.fromRGB(142, 238, 255),
	},
	UchihaSharingan = {
		Id = "UchihaSharingan",
		DisplayName = "Sharingan: Visão Aguçada",
		ShortName = "Sharingan",
		Element = "Genetic",
		Genetic = "Uchiha",
		Category = "Genetic",
		ChakraCost = 15,
		Cooldown = 14.0,
		CastTime = 0.25,
		SealCount = 1,
		Damage = 0,
		BuffDuration = 8.0,
		Color = Color3.fromRGB(224, 38, 48),
	},
	HyugaByakugan = {
		Id = "HyugaByakugan",
		DisplayName = "Byakugan: Pulso de Chakra",
		ShortName = "Byakugan",
		Element = "Genetic",
		Genetic = "Hyuga",
		Category = "Genetic",
		ChakraCost = 20,
		Cooldown = 12.0,
		CastTime = 0.30,
		SealCount = 1,
		Damage = 20,
		Radius = 15,
		Knockback = 45,
		UpwardKnockback = 14,
		Color = Color3.fromRGB(218, 228, 255),
	},
	SuitonSuiryuudan = {
		Id = "SuitonSuiryuudan",
		DisplayName = "Suiton: Dragão de Água",
		ShortName = "Dragão Água",
		Element = "Suiton",
		Category = "ProjectileAoE",
		ChakraCost = 26,
		Cooldown = 6.8,
		CastTime = 0.42,
		SealCount = 3,
		Damage = 32,
		Radius = 9.0,
		Range = 82,
		Speed = 92,
		Knockback = 40,
		UpwardKnockback = 14,
		Color = Color3.fromRGB(48, 168, 255),
	},
	RaitonChidori = {
		Id = "RaitonChidori",
		DisplayName = "Raiton: Lança Relâmpago",
		ShortName = "Lança Raio",
		Element = "Raiton",
		Category = "Control",
		ChakraCost = 24,
		Cooldown = 6.2,
		CastTime = 0.32,
		SealCount = 2,
		Damage = 36,
		Range = 26,
		ConeWidth = 9,
		Knockback = 42,
		UpwardKnockback = 12,
		Color = Color3.fromRGB(255, 224, 72),
	},
	IntonGenjutsu = {
		Id = "IntonGenjutsu",
		DisplayName = "Inton: Pulso de Genjutsu",
		ShortName = "Genjutsu",
		Element = "Inton",
		Category = "Control",
		ChakraCost = 30,
		Cooldown = 10.0,
		CastTime = 0.35,
		SealCount = 2,
		Damage = 38,
		Range = 30,
		ConeWidth = 14,
		Knockback = 20,
		UpwardKnockback = 8,
		Color = Color3.fromRGB(146, 98, 236),
	},
	YotonPalmaMistica = {
		Id = "YotonPalmaMistica",
		DisplayName = "Yōton: Palma Mística (Cura)",
		ShortName = "Cura Yang",
		Element = "Yoton",
		Category = "Genetic",
		ChakraCost = 26,
		Cooldown = 11.0,
		CastTime = 0.35,
		SealCount = 2,
		Damage = 0,
		BuffDuration = 6.0,
		Color = Color3.fromRGB(118, 244, 174),
	},
	MokutonPrisao = {
		Id = "MokutonPrisao",
		DisplayName = "Mokuton: Muralha Viva",
		ShortName = "Mokuton",
		Element = "Mokuton",
		Category = "ProjectileAoE",
		ChakraCost = 34,
		Cooldown = 8.5,
		CastTime = 0.44,
		SealCount = 3,
		Damage = 52,
		Radius = 11.0,
		Range = 80,
		Speed = 90,
		Knockback = 48,
		UpwardKnockback = 18,
		Color = Color3.fromRGB(78, 168, 72),
	},
	HyoutonEspelhos = {
		Id = "HyoutonEspelhos",
		DisplayName = "Hyouton: Lanças de Gelo",
		ShortName = "Gelo",
		Element = "Hyouton",
		Category = "ProjectileAoE",
		ChakraCost = 34,
		Cooldown = 8.0,
		CastTime = 0.40,
		SealCount = 3,
		Damage = 50,
		Radius = 10.5,
		Range = 88,
		Speed = 105,
		Knockback = 44,
		UpwardKnockback = 14,
		Color = Color3.fromRGB(146, 232, 255),
	},
	RantonLaser = {
		Id = "RantonLaser",
		DisplayName = "Ranton: Circo de Raios",
		ShortName = "Tempestade",
		Element = "Ranton",
		Category = "ProjectileAoE",
		ChakraCost = 36,
		Cooldown = 8.2,
		CastTime = 0.42,
		SealCount = 3,
		Damage = 54,
		Radius = 11.0,
		Range = 90,
		Speed = 110,
		Knockback = 46,
		UpwardKnockback = 16,
		Color = Color3.fromRGB(132, 166, 255),
	},
	YoutonMagma = {
		Id = "YoutonMagma",
		DisplayName = "Youton: Esfera de Lava",
		ShortName = "Lava",
		Element = "Youton",
		Category = "ProjectileAoE",
		ChakraCost = 36,
		Cooldown = 8.8,
		CastTime = 0.45,
		SealCount = 3,
		Damage = 58,
		Radius = 12.0,
		Range = 82,
		Speed = 88,
		Knockback = 52,
		UpwardKnockback = 20,
		Color = Color3.fromRGB(255, 92, 34),
	},
	JintonDesintegracao = {
		Id = "JintonDesintegracao",
		DisplayName = "Jinton: Desintegração Atômica",
		ShortName = "Jinton",
		Element = "Jinton",
		Category = "ProjectileAoE",
		ChakraCost = 48,
		Cooldown = 12.0,
		CastTime = 0.55,
		SealCount = 3,
		Damage = 88,
		Radius = 14.0,
		Range = 95,
		Speed = 115,
		Knockback = 65,
		UpwardKnockback = 22,
		Color = Color3.fromRGB(246, 246, 255),
	},
	OnmyotonEsfera = {
		Id = "OnmyotonEsfera",
		DisplayName = "Onmyōton: Esfera da Verdade",
		ShortName = "Onmyōton",
		Element = "Onmyoton",
		Category = "ProjectileAoE",
		ChakraCost = 50,
		Cooldown = 12.5,
		CastTime = 0.55,
		SealCount = 3,
		Damage = 92,
		Radius = 14.5,
		Range = 95,
		Speed = 112,
		Knockback = 70,
		UpwardKnockback = 24,
		Color = Color3.fromRGB(196, 146, 255),
	},
}

local JutsuConfig = {
	-- Contrato de rede (RemotesRegistry)
	CastJutsuRemoteName = "CastJutsu",
	JutsuVFXRemoteName = "JutsuVFX",
	LoadoutRemoteName = "LoadoutAction",

	-- Teclas da hotbar reservadas para Jutsus (4..0)
	HotbarJutsuKeys = { "4", "5", "6", "7", "8", "9", "0" },

	-- Bloqueio de troca de Loadout durante combate ativo (segundos)
	CombatLockDuration = 5.0,

	-- Catálogo de Elementos, Genéticas e Loadout inicial
	ElementOrder = ElementOrder,
	Elements = Elements,
	GeneticOrder = GeneticOrder,
	Genetics = Genetics,
	DefaultLoadout = {
		Element1 = "Nenhum",
		Element2 = "Nenhum",
		Genetic = "None",
	} :: LoadoutSelection,

	-- Catálogo de Jutsus
	JutsuOrder = JutsuOrder,
	Jutsus = Jutsus,
}

function JutsuConfig.IsJutsuAllowedForLoadout(
	jutsuId: string,
	element1: string,
	element2: string,
	genetic: string
): boolean
	local jutsu = Jutsus[jutsuId]
	if not jutsu then
		return false
	end

	if jutsu.Element == "General" then
		return true
	end

	if jutsu.Element == "Genetic" then
		return genetic ~= "None" and jutsu.Genetic ~= nil and jutsu.Genetic == genetic
	end

	return jutsu.Element == element1 or jutsu.Element == element2
end

function JutsuConfig.GetPoolForLoadout(
	element1: string,
	element2: string,
	genetic: string
): { string }
	local pool: { string } = {}
	for _, jutsuId in JutsuOrder do
		if JutsuConfig.IsJutsuAllowedForLoadout(jutsuId, element1, element2, genetic) then
			table.insert(pool, jutsuId)
		end
	end
	return pool
end

return JutsuConfig
