--!strict
-- Configuração da Etapa G1: classes iniciais, maestria e afinidade elemental.

export type StarterClassConfig = {
	Id: string,
	Name: string,
	Desc: string,
	Passive: string,
	BonusStat: string,
	BonusAmount: number,
	InitialItem: string,
}

local G1Config = {}

G1Config.Classes = {
	Taijutsu = {
		Id = "Taijutsu",
		Name = "Especialista em Taijutsu",
		Desc = "Golpes leves e pesados mais consistentes.",
		Passive = "Postura Konoha: +5% de dano físico.",
		BonusStat = "Taijutsu",
		BonusAmount = 2,
		InitialItem = "Pergaminho de Taijutsu",
	},
	Ninjutsu = {
		Id = "Ninjutsu",
		Name = "Mestre de Ninjutsu",
		Desc = "Jutsus mais fortes e eficientes.",
		Passive = "Fluxo de Chakra: +5% de dano e -5% de custo.",
		BonusStat = "Ninjutsu",
		BonusAmount = 2,
		InitialItem = "Pergaminho de Ninjutsu",
	},
	Armamento = {
		Id = "Armamento",
		Name = "Shinobi de Armamento",
		Desc = "Mobilidade e recursos de arremessáveis.",
		Passive = "Armadura Leve: +5% de alcance base de arma.",
		BonusStat = "Agilidade",
		BonusAmount = 2,
		InitialItem = "Estojo de Kunai",
	},
} :: { [string]: StarterClassConfig }

G1Config.ClassOrder = { "Taijutsu", "Ninjutsu", "Armamento" }

G1Config.ElementOrder = { "Katon", "Suiton", "Raiton", "Futon", "Doton" }
G1Config.MasteryThresholds = { 0, 100, 300, 600, 1000 }

function G1Config.GetMasteryLevel(amount: number): number
	local level = 0
	for _, threshold in G1Config.MasteryThresholds do
		if amount >= threshold then
			level += 1
		else
			break
		end
	end
	return math.max(0, level - 1)
end

function G1Config.GetMasteryProgress(amount: number): (number, number)
	local level = G1Config.GetMasteryLevel(amount)
	local current = G1Config.MasteryThresholds[level + 1] or amount
	local nextThreshold = G1Config.MasteryThresholds[level + 2]
	if not nextThreshold then
		return amount - current, 0
	end
	return amount - current, nextThreshold - current
end

return G1Config
