--!strict
-- WorldNpcsServer.server.luau
-- NPCs interativos de todo o mundo de Naruto:
-- - Lojistas em Ryō (Ferreiro/Armas em Konoha, Teuchi do Ichiraku Ramen, Mercador de Suna)
-- - NPCs de Missão Rank C/B/A/S (Kakashi, Jiraiya, Ancião do Vale do Fim)
-- - NPCs Viajantes entre Instâncias/Mapas (Konoha, Floresta da Morte, Aldeia da Areia, Vale do Fim)
-- - Guardas do Portão e Aldeões dando vida à Vila da Folha

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))
local JutsuConfig = require(SharedFolder:WaitForChild("JutsuConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local ShinobiNpcFactory = require(CoreFolder:WaitForChild("ShinobiNpcFactory"))

local worldNpcRemote = RemotesRegistry.GetOrCreateRemoteEvent("WorldNpcAction")
local jutsuVFXRemote = RemotesRegistry.GetOrCreateRemoteEvent(JutsuConfig.JutsuVFXRemoteName)

local npcsFolder = workspace:FindFirstChild("WorldNpcs")
if not npcsFolder then
	local f = Instance.new("Folder")
	f.Name = "WorldNpcs"
	f.Parent = workspace
	npcsFolder = f
end

type NpcSpawnDef = {
	Id: string,
	Name: string,
	Subtitle: string,
	Archetype: ShinobiNpcFactory.NpcArchetype,
	Pos: Vector3,
	LookAt: Vector3,
	TorsoColor: Color3,
	AccentColor: Color3,
	ActionText: string,
	Kind: "Shop" | "Mission" | "Travel" | "Dialogue",
	Param: string, -- ShopCategory, GiverId, CurrentInstanceId, ou frase
}

local WORLD_NPCS: { NpcSpawnDef } = {
	-- LOJISTAS EM RYŌ
	{
		Id = "Npc_TeuchiIchiraku",
		Name = "Teuchi (Ichiraku Ramen)",
		Subtitle = "LOJA DE RAMEN & PÍLULAS (RYŌ)",
		Archetype = "Lojista",
		Pos = Vector3.new(-15.5, 3.6, 16),
		LookAt = Vector3.new(0, 3.6, 16),
		TorsoColor = Color3.fromRGB(236, 230, 218),
		AccentColor = Color3.fromRGB(255, 168, 72),
		ActionText = "Comprar Ramen / Pílulas",
		Kind = "Shop",
		Param = "Ichiraku",
	},
	{
		Id = "Npc_FerreiroKonoha",
		Name = "Tenten (Armas Shinobi)",
		Subtitle = "LOJA DE EQUIPAMENTOS (RYŌ)",
		Archetype = "Lojista",
		Pos = Vector3.new(16, 3.6, -16),
		LookAt = Vector3.new(0, 3.6, 0),
		TorsoColor = Color3.fromRGB(148, 46, 56),
		AccentColor = Color3.fromRGB(255, 196, 86),
		ActionText = "Abrir Loja de Armas",
		Kind = "Shop",
		Param = "Armas",
	},
	{
		Id = "Npc_MercadorSuna",
		Name = "Mercador de Sunagakure",
		Subtitle = "LOJA DO DESERTO (RYŌ)",
		Archetype = "Lojista",
		Pos = Vector3.new(518, 3.6, -8),
		LookAt = Vector3.new(500, 3.6, -20),
		TorsoColor = Color3.fromRGB(186, 146, 92),
		AccentColor = Color3.fromRGB(244, 198, 102),
		ActionText = "Negociar Provisões",
		Kind = "Shop",
		Param = "Suna",
	},

	-- NPCS DE MISSÃO (RANK C, B, A, S)
	{
		Id = "Npc_KakashiMission",
		Name = "Kakashi • Instrutor",
		Subtitle = "MISSÕES RANK C & B",
		Archetype = "Cacador",
		Pos = Vector3.new(-32, 3.6, -14),
		LookAt = Vector3.new(-10, 3.6, -6),
		TorsoColor = Color3.fromRGB(54, 88, 56),
		AccentColor = Color3.fromRGB(92, 214, 255),
		ActionText = "Missões Rank C / B",
		Kind = "Mission",
		Param = "Kakashi",
	},
	{
		Id = "Npc_JiraiyaMission",
		Name = "Jiraiya • Mestre Sannin",
		Subtitle = "MISSÕES RANK A",
		Archetype = "Mestre",
		Pos = Vector3.new(-12, 3.6, -456),
		LookAt = Vector3.new(0, 3.6, -438),
		TorsoColor = Color3.fromRGB(168, 42, 46),
		AccentColor = Color3.fromRGB(255, 118, 68),
		ActionText = "Missões Rank A",
		Kind = "Mission",
		Param = "Jiraiya",
	},
	{
		Id = "Npc_AnciaoVale",
		Name = "Ancião do Vale do Fim",
		Subtitle = "MISSÕES RANK S",
		Archetype = "Mestre",
		Pos = Vector3.new(-508, 3.6, -8),
		LookAt = Vector3.new(-492, 3.6, -20),
		TorsoColor = Color3.fromRGB(48, 66, 98),
		AccentColor = Color3.fromRGB(92, 196, 255),
		ActionText = "Missões Rank S",
		Kind = "Mission",
		Param = "AnciaoVale",
	},

	-- NPCS VIAJANTES (VIAGEM ENTRE INSTÂNCIAS / MAPAS)
	{
		Id = "Npc_GuiaPortaoKonoha",
		Name = "Guia Shinobi de Viagem",
		Subtitle = "VIAJAR PARA OUTROS MAPAS",
		Archetype = "Viajante",
		Pos = Vector3.new(-58, 3.6, -15),
		LookAt = Vector3.new(-44, 3.6, -6),
		TorsoColor = Color3.fromRGB(46, 74, 96),
		AccentColor = Color3.fromRGB(64, 226, 255),
		ActionText = "Viajar entre Mapas",
		Kind = "Travel",
		Param = "Konoha",
	},
	{
		Id = "Npc_GuiaFlorestaMorte",
		Name = "Guia da Torre Central",
		Subtitle = "VIAJAR / RETORNAR A KONOHA",
		Archetype = "Viajante",
		Pos = Vector3.new(12, 3.6, -448),
		LookAt = Vector3.new(0, 3.6, -438),
		TorsoColor = Color3.fromRGB(46, 86, 62),
		AccentColor = Color3.fromRGB(122, 214, 96),
		ActionText = "Viajar entre Mapas",
		Kind = "Travel",
		Param = "FlorestaDaMorte",
	},
	{
		Id = "Npc_GuiaSuna",
		Name = "Caravaneiro de Suna",
		Subtitle = "VIAJAR / RETORNAR A KONOHA",
		Archetype = "Viajante",
		Pos = Vector3.new(498, 3.6, -32),
		LookAt = Vector3.new(492, 3.6, -20),
		TorsoColor = Color3.fromRGB(168, 126, 72),
		AccentColor = Color3.fromRGB(244, 198, 102),
		ActionText = "Viajar entre Mapas",
		Kind = "Travel",
		Param = "AldeiaDaAreia",
	},
	{
		Id = "Npc_GuiaValeDoFim",
		Name = "Barqueiro do Vale do Fim",
		Subtitle = "VIAJAR / RETORNAR A KONOHA",
		Archetype = "Viajante",
		Pos = Vector3.new(-498, 3.6, -32),
		LookAt = Vector3.new(-492, 3.6, -20),
		TorsoColor = Color3.fromRGB(44, 72, 108),
		AccentColor = Color3.fromRGB(92, 196, 255),
		ActionText = "Viajar entre Mapas",
		Kind = "Travel",
		Param = "ValeDoFim",
	},

	-- GUARDAS E ALDEÕES DE KONOHA (AMBIENTAÇÃO VIVA)
	{
		Id = "Npc_GuardaIzumo",
		Name = "Izumo (Guarda do Portão)",
		Subtitle = "CHŪNIN DE KONOHA",
		Archetype = "Batedor",
		Pos = Vector3.new(-62, 3.6, 4),
		LookAt = Vector3.new(-74, 3.6, -6),
		TorsoColor = Color3.fromRGB(46, 56, 72),
		AccentColor = Color3.fromRGB(118, 224, 146),
		ActionText = "Conversar",
		Kind = "Dialogue",
		Param = "Fique atento ao sair pelo Portão Principal! A Floresta da Folha está cheia de batedores e lobos de chakra.",
	},
	{
		Id = "Npc_GuardaKotetsu",
		Name = "Kotetsu (Guarda do Portão)",
		Subtitle = "CHŪNIN DE KONOHA",
		Archetype = "Batedor",
		Pos = Vector3.new(-62, 3.6, -16),
		LookAt = Vector3.new(-74, 3.6, -6),
		TorsoColor = Color3.fromRGB(46, 56, 72),
		AccentColor = Color3.fromRGB(118, 224, 146),
		ActionText = "Conversar",
		Kind = "Dialogue",
		Param = "Quer ir direto para o Vale do Fim, Sunagakure ou a Floresta da Morte? Fale com o Guia Shinobi aqui ao lado!",
	},
	{
		Id = "Npc_AldeaoPraca",
		Name = "Shinobi da Praça",
		Subtitle = "ALDEIA DA FOLHA",
		Archetype = "Bandido",
		Pos = Vector3.new(10, 3.6, 14),
		LookAt = Vector3.new(0, 3.6, 0),
		TorsoColor = Color3.fromRGB(64, 78, 96),
		AccentColor = Color3.fromRGB(255, 196, 86),
		ActionText = "Conversar",
		Kind = "Dialogue",
		Param = "Aperte [M] para ver o mapa completo do mundo, [I] para o Inventário 3D e [K] para Exames, Forja, Party e Bijūs!",
	},
}

-- Spawna todos os NPCs do mundo
for _, def in WORLD_NPCS do
	local npc = ShinobiNpcFactory.CreateShinobiModel({
		Name = def.Id,
		DisplayName = def.Name,
		Subtitle = def.Subtitle,
		Archetype = def.Archetype,
		Level = 50,
		MaxHealth = 99999,
		WalkSpeed = 0,
		Scale = 1.0,
		TorsoColor = def.TorsoColor,
		SkinColor = Color3.fromRGB(224, 184, 146),
		LegColor = Color3.fromRGB(32, 38, 52),
		AccentColor = def.AccentColor,
		SpawnPosition = def.Pos,
		IsBoss = false,
	}, npcsFolder)

	npc.model:SetAttribute("IsG2Enemy", false)
	npc.root.Anchored = true
	npc.root.CFrame = CFrame.lookAt(def.Pos, Vector3.new(def.LookAt.X, def.Pos.Y, def.LookAt.Z))

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "WorldNpcPrompt"
	prompt.ActionText = def.ActionText
	prompt.ObjectText = def.Name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = npc.root

	prompt.Triggered:Connect(function(player: Player)
		worldNpcRemote:FireClient(player, "Open", {
			kind = def.Kind,
			title = def.Name,
			subtitle = def.Subtitle,
			param = def.Param,
		})
	end)
end

--------------------------------------------------------------------------------
-- Handlers autoritativos: Compra em Ryō, Missões Rank C/B/A/S e Viagem entre Mapas
--------------------------------------------------------------------------------

local lastTravelAt: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(p)
	lastTravelAt[p] = nil
end)

worldNpcRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any)
	if typeof(action) ~= "string" then
		return
	end

	if action == "BuyRyoItem" and typeof(arg1) == "string" and typeof(arg2) == "string" then
		local itemId = arg1
		local shopCat = arg2
		local chosen: WorldConfig.RyoShopItem? = nil
		for _, item in WorldConfig.RyoShopItems do
			if item.Id == itemId and item.ShopCategory == shopCat then
				chosen = item
				break
			end
		end
		if not chosen then
			worldNpcRemote:FireClient(player, "Notice", { Message = "Item inválido.", IsError = true })
			return
		end

		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.Progression.Ryo < chosen.PriceRyo then
				return false, string.format("Ryō insuficiente (precisa de ¥ %d).", chosen.PriceRyo)
			end
			if chosen.Kind == "Equipable" then
				if p.Inventory.OwnedEquipables[chosen.Id] == true then
					return false, "Você já possui " .. chosen.Name .. "!"
				end
				p.Progression.Ryo -= chosen.PriceRyo
				p.Inventory.OwnedEquipables[chosen.Id] = true
				return true, string.format("Comprado: %s (-¥ %d)! Abra [I] para equipar.", chosen.Name, chosen.PriceRyo)
			else
				p.Progression.Ryo -= chosen.PriceRyo
				local cur = p.Inventory.Consumables[chosen.Id] or 0
				p.Inventory.Consumables[chosen.Id] = math.min(99, cur + 1)
				return true, string.format("Comprado: +1 %s (-¥ %d)!", chosen.Name, chosen.PriceRyo)
			end
		end)
		worldNpcRemote:FireClient(player, "Notice", { Message = msg, IsError = not ok })

	elseif action == "CompleteWorldMission" and typeof(arg1) == "string" then
		local chosen: WorldConfig.WorldMissionConfig? = nil
		for _, m in WorldConfig.WorldMissions do
			if m.Id == arg1 then
				chosen = m
				break
			end
		end
		if not chosen then
			worldNpcRemote:FireClient(player, "Notice", { Message = "Missão inválida.", IsError = true })
			return
		end

		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.Progression.Level < chosen.MinLevel then
				return false, string.format("Requer Nível %d para esta missão.", chosen.MinLevel)
			end
			local prog = p.RPG.MissionProgress[chosen.GoalKey] or 0
			if prog < chosen.Goal then
				return false, string.format("Objetivo incompleto (%d/%d).", prog, chosen.Goal)
			end
			p.RPG.MissionProgress[chosen.GoalKey] = prog - chosen.Goal
			p.Progression.Ryo += chosen.Ryo
			if not table.find(p.RPG.CompletedMissions, chosen.Id) then
				table.insert(p.RPG.CompletedMissions, chosen.Id)
			end
			return true, string.format("Missão %s concluída! +%d XP, +%d Ryō", chosen.Name, chosen.Xp, chosen.Ryo)
		end)
		if ok then
			PlayerDataService.AddXp(player, chosen.Xp)
		end
		worldNpcRemote:FireClient(player, "Notice", { Message = msg, IsError = not ok })

	elseif action == "TravelTo" and typeof(arg1) == "string" then
		local now = os.clock()
		if now - (lastTravelAt[player] or -100) < 2.5 then
			worldNpcRemote:FireClient(player, "Notice", { Message = "Aguarde um instante antes de viajar novamente.", IsError = true })
			return
		end

		local dest: WorldConfig.TravelDestination? = nil
		for _, d in WorldConfig.TravelDestinations do
			if d.Id == arg1 then
				dest = d
				break
			end
		end
		if not dest then
			return
		end

		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end

		lastTravelAt[player] = now
		local oldCF = root.CFrame
		local newCF = CFrame.new(dest.SpawnPosition)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = newCF
		jutsuVFXRemote:FireAllClients("ShunshinAprimorado", oldCF, newCF, player)
		worldNpcRemote:FireClient(player, "TravelDone", { Name = dest.Name })
	end
end)
