--!strict
-- JutsuConfig.luau
-- Configuração centralizada de Elementos, Genéticas, Loadout (2 Elementos + 1 Genética),
-- Jutsus e helpers puros de validação compartilhados entre cliente e servidor.

export type JutsuCategory = "ProjectileAoE" | "Barrier" | "Mobility" | "Control" | "Genetic"

export type ElementConfig = {
	Id: string,
	Name: string,
	Color: Color3,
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
}

local Elements: { [string]: ElementConfig } = {
	Katon = {
		Id = "Katon",
		Name = "Katon (Fogo)",
		Color = Color3.fromRGB(255, 108, 36),
	},
	Suiton = {
		Id = "Suiton",
		Name = "Suiton (Água)",
		Color = Color3.fromRGB(48, 168, 255),
	},
	Raiton = {
		Id = "Raiton",
		Name = "Raiton (Raio)",
		Color = Color3.fromRGB(255, 224, 72),
	},
	Futon = {
		Id = "Futon",
		Name = "Futon (Vento)",
		Color = Color3.fromRGB(142, 238, 255),
	},
	Doton = {
		Id = "Doton",
		Name = "Doton (Terra)",
		Color = Color3.fromRGB(178, 134, 82),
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
	"DotonDoryuheki",
	"ShunshinAprimorado",
	"FutonReppushou",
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
		Element1 = "Katon",
		Element2 = "Doton",
		Genetic = "Uchiha",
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
