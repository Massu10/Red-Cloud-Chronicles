--!strict
-- Configuração da Etapa G2: inimigo molde, missões Rank D e zonas seguras.

export type MissionConfig = {
	Id: string,
	Name: string,
	Desc: string,
	GoalKey: string,
	Goal: number,
	Xp: number,
	Ryo: number,
}

local G2Config = {}

G2Config.EnemySpawnPositions = {
	Vector3.new(42, 3.6, 18),
	Vector3.new(46, 3.6, 28),
	Vector3.new(50, 3.6, 22),
}

G2Config.SafeZones = {
	{ Name = "Aldeia da Folha", Center = Vector3.new(0, 4, 0), Size = Vector3.new(150, 30, 150) },
	{ Name = "Campo de Treinamento 7", Center = Vector3.new(48, 4, 26), Size = Vector3.new(40, 30, 40) },
}

G2Config.SenseiPosition = Vector3.new(48, 4.1, 34)

G2Config.Missions = {
	{
		Id = "TreinoDeCombate",
		Name = "Treino de Combate",
		Desc = "Derrote 3 inimigos do Campo de Treinamento.",
		GoalKey = "G2_EnemyKills",
		Goal = 3,
		Xp = 60,
		Ryo = 100,
	},
	{
		Id = "TreinoDeAlvos",
		Name = "Treino de Alvos",
		Desc = "Acertar 10 alvos de Shuriken.",
		GoalKey = "G2_ShurikenTargets",
		Goal = 10,
		Xp = 50,
		Ryo = 80,
	},
	{
		Id = "TreinoDeParkour",
		Name = "Treino de Parkour",
		Desc = "Complete o percurso Shinobi.",
		GoalKey = "G2_ParkourFinish",
		Goal = 1,
		Xp = 70,
		Ryo = 120,
	},
} :: { MissionConfig }

G2Config.RemoteName = "G2Action"

function G2Config.IsInSafeZone(position: Vector3): (boolean, string?)
	for _, zone in G2Config.SafeZones do
		local delta = position - zone.Center
		if math.abs(delta.X) <= zone.Size.X * 0.5
			and math.abs(delta.Y) <= zone.Size.Y * 0.5
			and math.abs(delta.Z) <= zone.Size.Z * 0.5
		then
			return true, zone.Name
		end
	end
	return false, nil
end

return G2Config
