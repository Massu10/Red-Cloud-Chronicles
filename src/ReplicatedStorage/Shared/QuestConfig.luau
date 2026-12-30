--!strict
-- QuestConfig.luau
-- Catálogo unificado de Missões Shinobi (Rank D, C, B, A e S) com objetivos específicos
-- por alvo/atividade e fluxo real: Aceitar -> Rastrear na HUD -> Concluir no NPC.

export type QuestRank = "D" | "C" | "B" | "A" | "S"

export type QuestDefinition = {
	Id: string,
	Rank: QuestRank,
	GiverId: string, -- "Sensei" | "Kakashi" | "Jiraiya" | "AnciaoVale"
	GiverName: string,
	Name: string,
	Desc: string,
	ObjectiveLabel: string,
	TargetKey: string, -- Chave específica reportada pelo servidor (nunca compartilhada indevidamente)
	Goal: number,
	MinLevel: number,
	Repeatable: boolean,
	Xp: number,
	Ryo: number,
	IsBounty: boolean?,
	ModifierLabel: string?,
}

local QuestConfig = {}

QuestConfig.RemoteName = "QuestAction"
QuestConfig.MaxActiveQuests = 4

QuestConfig.Quests = {
	-- RANK D — Sensei da Academia (Campo de Treinamento 7)
	{
		Id = "RankD_AlvosShuriken",
		Rank = "D",
		GiverId = "Sensei",
		GiverName = "Sensei da Academia",
		Name = "Precisão com Shuriken",
		Desc = "Acerte 10 alvos de Shuriken no Campo de Treinamento 7.",
		ObjectiveLabel = "Alvos de Shuriken acertados",
		TargetKey = "ShurikenTarget",
		Goal = 10,
		MinLevel = 1,
		Repeatable = true,
		Xp = 55,
		Ryo = 85,
	},
	{
		Id = "RankD_OrlaFloresta",
		Rank = "D",
		GiverId = "Sensei",
		GiverName = "Sensei da Academia",
		Name = "Reconhecimento da Floresta",
		Desc = "Saia pelo Portão Principal e derrote 3 Batedores ou Lobos na Floresta da Folha.",
		ObjectiveLabel = "Inimigos da Floresta derrotados",
		TargetKey = "Enemy_Floresta",
		Goal = 3,
		MinLevel = 5,
		Repeatable = true,
		Xp = 110,
		Ryo = 150,
	},
	{
		Id = "RankD_BandidosCampo7",
		Rank = "D",
		GiverId = "Sensei",
		GiverName = "Sensei da Academia",
		Name = "Treino Contra Bandidos",
		Desc = "Derrote 3 Bandidos da Folha no Campo de Treinamento 7.",
		ObjectiveLabel = "Bandidos da Folha derrotados",
		TargetKey = "Enemy_Bandido",
		Goal = 3,
		MinLevel = 1,
		Repeatable = true,
		Xp = 80,
		Ryo = 110,
	},

	-- RANK C & B — Kakashi (Konoha)
	{
		Id = "RankC_FlorestaFolha",
		Rank = "C",
		GiverId = "Kakashi",
		GiverName = "Kakashi • Instrutor",
		Name = "Patrulha da Floresta da Folha",
		Desc = "Derrote 5 Batedores da Floresta ou Lobos Sombrios na Floresta Oeste.",
		ObjectiveLabel = "Inimigos da Floresta Oeste",
		TargetKey = "Enemy_Floresta",
		Goal = 5,
		MinLevel = 10,
		Repeatable = true,
		Xp = 220,
		Ryo = 280,
	},
	{
		Id = "RankB_CacadoresEMercenarios",
		Rank = "B",
		GiverId = "Kakashi",
		GiverName = "Kakashi • Instrutor",
		Name = "Limpeza das Rotas Shinobi",
		Desc = "Derrote 6 Caçadores dos Galhos, Bestas da Floresta da Morte ou Mercenários da Pedra.",
		ObjectiveLabel = "Alvos Mid-Game derrotados",
		TargetKey = "Enemy_MidGame",
		Goal = 6,
		MinLevel = 22,
		Repeatable = true,
		Xp = 480,
		Ryo = 560,
	},

	-- RANK A — Jiraiya (Floresta da Morte)
	{
		Id = "RankA_AmeacaFronteira",
		Rank = "A",
		GiverId = "Jiraiya",
		GiverName = "Jiraiya • Mestre Sannin",
		Name = "Contenção de Nukenins & Golens",
		Desc = "Derrote 8 Nukenins, Marionetes de Suna ou Golens de Pedra Viva.",
		ObjectiveLabel = "Alvos de Elite derrotados",
		TargetKey = "Enemy_HighTier",
		Goal = 8,
		MinLevel = 40,
		Repeatable = true,
		Xp = 1050,
		Ryo = 1200,
	},

	-- RANK S — Ancião do Vale do Fim
	{
		Id = "RankS_LendasDoVale",
		Rank = "S",
		GiverId = "AnciaoVale",
		GiverName = "Ancião do Vale do Fim",
		Name = "Guardiões do Vale do Fim",
		Desc = "Derrote 6 inimigos do Vale do Fim ou Bosses de Endgame.",
		ObjectiveLabel = "Alvos do Vale / Bosses",
		TargetKey = "Enemy_Endgame",
		Goal = 6,
		MinLevel = 60,
		Repeatable = true,
		Xp = 2100,
		Ryo = 2400,
	},

	-- BLOCO 6A: CONTRATOS DE CAÇADA (BOUNTY BOARD) — Recompensas elevadas
	{
		Id = "Bounty_CacadaFloresta",
		Rank = "C",
		GiverId = "Kakashi",
		GiverName = "Kakashi • Instrutor",
		Name = "[CAÇADA] Emboscada na Floresta",
		Desc = "Contrato de Caçada: elimine 8 inimigos da Floresta da Folha (recompensa bônus de Ryō).",
		ObjectiveLabel = "Alvos da Caçada (Floresta)",
		TargetKey = "Enemy_Floresta",
		Goal = 8,
		MinLevel = 15,
		Repeatable = true,
		Xp = 380,
		Ryo = 520,
		IsBounty = true,
		ModifierLabel = "Contrato de Caçada • +Ryō",
	},
	{
		Id = "Bounty_CacadaFronteira",
		Rank = "A",
		GiverId = "Jiraiya",
		GiverName = "Jiraiya • Mestre Sannin",
		Name = "[CAÇADA] Procurados da Fronteira",
		Desc = "Contrato de Caçada de Alto Risco: elimine 10 Nukenins, Marionetes ou Golens.",
		ObjectiveLabel = "Alvos da Caçada (Elite)",
		TargetKey = "Enemy_HighTier",
		Goal = 10,
		MinLevel = 45,
		Repeatable = true,
		Xp = 1550,
		Ryo = 1850,
		IsBounty = true,
		ModifierLabel = "Alto Risco • Recompensa Ampliada",
	},
	{
		Id = "Bounty_CacadaLendaria",
		Rank = "S",
		GiverId = "AnciaoVale",
		GiverName = "Ancião do Vale do Fim",
		Name = "[CAÇADA] Caçador de Lendas",
		Desc = "Contrato Supremo: derrote 8 Guardiões do Vale do Fim ou Bosses de Endgame.",
		ObjectiveLabel = "Alvos da Caçada (Endgame)",
		TargetKey = "Enemy_Endgame",
		Goal = 8,
		MinLevel = 75,
		Repeatable = true,
		Xp = 3200,
		Ryo = 3800,
		IsBounty = true,
		ModifierLabel = "Contrato Supremo • +XP/Ryō",
	},
} :: { QuestDefinition }

QuestConfig.ById = {} :: { [string]: QuestDefinition }
for _, q in QuestConfig.Quests do
	QuestConfig.ById[q.Id] = q
end

function QuestConfig.GetQuestsForGiver(giverId: string): { QuestDefinition }
	local list: { QuestDefinition } = {}
	for _, q in QuestConfig.Quests do
		if q.GiverId == giverId then
			table.insert(list, q)
		end
	end
	return list
end

-- Mapeia cada inimigo do mundo para sua TargetKey exata (sem vazar progresso entre ranks!)
function QuestConfig.ResolveEnemyTargetKey(enemyId: string, isBoss: boolean?): string
	if isBoss then
		return "Enemy_Endgame"
	end
	if string.find(enemyId, "BandidoFolha", 1, true) then
		return "Enemy_Bandido"
	elseif string.find(enemyId, "BatedorFloresta", 1, true) or string.find(enemyId, "LoboSombrio", 1, true) then
		return "Enemy_Floresta"
	elseif string.find(enemyId, "CacadorGalhos", 1, true)
		or string.find(enemyId, "MercenarioPedra", 1, true)
		or string.find(enemyId, "UrsoFloresta", 1, true)
	then
		return "Enemy_MidGame"
	elseif string.find(enemyId, "RenegadoFolha", 1, true)
		or string.find(enemyId, "GolemPedra", 1, true)
		or string.find(enemyId, "Suna_", 1, true)
	then
		return "Enemy_HighTier"
	elseif string.find(enemyId, "Vale_", 1, true) then
		return "Enemy_Endgame"
	end
	return "Enemy_Other"
end

return QuestConfig
