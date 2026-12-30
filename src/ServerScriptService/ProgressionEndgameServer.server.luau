--!strict
-- ProgressionEndgameServer.server.luau
-- Etapas H, I e J (Autoridade no Servidor):
-- - Exame Chūnin (2º Elemento), Despertar/Evolução de Linhagem, Clã
-- - Promoção Jōnin (Tier 2 Yin/Yang), ANBU/Sannin (Tier 3 Kekkei Genkai), Tier 4 Lendário
-- - 4º Eixo de Build (Trunfo Ativo [T] com Trade-Off), Economia Gold Sink (+1..+10 e Re-Afinidade)
-- - Bosses de Endgame com DropTable + Pity System (rolagem individual/Party) + Evento Extração da Kyuubi

local BadgeService = game:GetService("BadgeService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local EndgameConfig = require(SharedFolder:WaitForChild("EndgameConfig"))
local G1Config = require(SharedFolder:WaitForChild("G1Config"))
local InventoryConfig = require(SharedFolder:WaitForChild("InventoryConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local ShinobiNpcFactory = require(CoreFolder:WaitForChild("ShinobiNpcFactory"))

local endgameRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.EndgameRemoteName)
local globalBannerRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.GlobalBannerRemoteName)

local rng = Random.new()
local trunfoCooldownEnds: { [Player]: number } = {}

--------------------------------------------------------------------------------
-- 1. Handlers de Progressão Mid-Game (H), Avançado/Economia (I) & Endgame (J)
--------------------------------------------------------------------------------

local function replyNotice(player: Player, ok: boolean, message: string)
	endgameRemote:FireClient(player, "Notice", { Message = message, IsError = not ok })
end

endgameRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, _arg2: any)
	if typeof(action) ~= "string" then
		return
	end

	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		replyNotice(player, false, "Perfil ainda carregando...")
		return
	end

	-- ETAPA H: Exame Chūnin (Nv. 60+ -> libera 2º Slot de Elemento)
	if action == "ChuninExam" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.ChuninUnlocked then
				return false, "Exame Chūnin já concluído."
			end
			if p.Progression.Level < EndgameConfig.ChuninMinLevel then
				return false, string.format("Requer Nível %d para o Exame Chūnin.", EndgameConfig.ChuninMinLevel)
			end
			p.RPG.ChuninUnlocked = true
			p.Progression.Rank = "Chunin"
			p.Progression.ShinobiRank = "Chunin"
			p.Progression.StatPoints += 3
			return true, "Exame Chūnin concluído! 2º Slot de Elemento e Reações Elementais liberados!"
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "Sobrevivente do Exame Chūnin")
		end
		replyNotice(player, ok, msg)

	-- ETAPA H: Despertar de Linhagem / Genética Base (Nv. 90+)
	elseif action == "AwakenLineage" and typeof(arg1) == "string" then
		local valid = arg1 == "Uchiha" or arg1 == "Hyuga" or arg1 == "Uzumaki"
		if not valid then
			replyNotice(player, false, "Linhagem inválida.")
			return
		end
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.LineageStage >= 1 then
				return false, "Linhagem já despertada (" .. p.RPG.ActiveGenetic .. ")."
			end
			if p.Progression.Level < EndgameConfig.LineageMinLevel then
				return false, string.format("Requer Nível %d para despertar Linhagem.", EndgameConfig.LineageMinLevel)
			end
			p.RPG.LineageStage = 1
			p.RPG.ActiveGenetic = arg1
			return true, "Linhagem despertada: " .. arg1 .. " (Estágio 1)!"
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "Despertar da Linhagem")
		end
		replyNotice(player, ok, msg)

	-- ETAPA H/J: Evolução de Linhagem (Estágios 2, 3 e 4)
	elseif action == "EvolveLineage" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.LineageStage < 1 then
				return false, "Desperte sua Linhagem primeiro (Nv. 90)."
			end
			if p.RPG.LineageStage >= 4 then
				return false, "Linhagem já atingiu o estágio máximo Lendário!"
			end
			local nextStage = p.RPG.LineageStage + 1
			local reqLvl = if nextStage == 2 then 130 elseif nextStage == 3 then 180 else 250
			if p.Progression.Level < reqLvl then
				return false, string.format("Requer Nível %d para evoluir para o Estágio %d.", reqLvl, nextStage)
			end
			p.RPG.LineageStage = nextStage
			p.Progression.StatPoints += 3
			local label = EndgameConfig.LineageStages[nextStage] or ("Estágio " .. tostring(nextStage))
			return true, "Linhagem evoluída: " .. label
		end)
		replyNotice(player, ok, msg)

	-- ETAPA H: Escolher Clã
	elseif action == "ChooseClan" and typeof(arg1) == "string" then
		local clanCfg = EndgameConfig.Clans[arg1]
		if not clanCfg then
			replyNotice(player, false, "Clã inválido.")
			return
		end
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.Progression.Clan ~= "Sem Clã" then
				return false, "Você já pertence ao " .. p.Progression.Clan .. "."
			end
			p.Progression.Clan = clanCfg.Name
			if clanCfg.BonusStat == "Ninjutsu" then
				p.RPG.Stats.Ninjutsu += clanCfg.BonusAmount
			elseif clanCfg.BonusStat == "Taijutsu" then
				p.RPG.Stats.Taijutsu += clanCfg.BonusAmount
			elseif clanCfg.BonusStat == "Vitalidade" then
				p.RPG.Stats.Vitalidade += clanCfg.BonusAmount
			elseif clanCfg.BonusStat == "Chakra" then
				p.RPG.Stats.Chakra += clanCfg.BonusAmount
			elseif clanCfg.BonusStat == "Agilidade" then
				p.RPG.Stats.Agilidade += clanCfg.BonusAmount
			end
			return true, string.format("Bem-vindo ao %s! (%s)", clanCfg.Name, clanCfg.BonusDesc)
		end)
		replyNotice(player, ok, msg)

	-- ETAPA I: Promoção Jōnin (Nv. 130+ -> libera Tier 2: Inton & Yōton)
	elseif action == "JoninExam" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.JoninUnlocked then
				return false, "Você já é Jōnin."
			end
			if p.Progression.Level < EndgameConfig.JoninMinLevel then
				return false, string.format("Requer Nível %d para Promoção a Jōnin.", EndgameConfig.JoninMinLevel)
			end
			p.RPG.JoninUnlocked = true
			p.Progression.Rank = "Jonin"
			p.Progression.ShinobiRank = "Jonin"
			for _, elemId in EndgameConfig.Tier2Elements do
				if not table.find(p.Progression.UnlockedElements, elemId) then
					table.insert(p.Progression.UnlockedElements, elemId)
				end
			end
			return true, "Promovido a Jōnin! Tier 2 desbloqueado: Inton (Yin) e Yōton (Yang)!"
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "Jōnin de Elite")
		end
		replyNotice(player, ok, msg)

	-- ETAPA I: Promoção ANBU / Sannin (Nv. 180+)
	elseif action == "AnbuSanninExam" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.AnbuUnlocked then
				return false, "Rank ANBU / Sannin já desbloqueado."
			end
			if p.Progression.Level < EndgameConfig.AnbuSanninMinLevel then
				return false, string.format("Requer Nível %d para Rank ANBU / Sannin.", EndgameConfig.AnbuSanninMinLevel)
			end
			p.RPG.AnbuUnlocked = true
			p.Progression.Rank = "ANBU / Sannin"
			p.Progression.ShinobiRank = "ANBU / Sannin"
			return true, "Rank ANBU / Sannin alcançado! Sub-elementos (Tier 3) disponíveis."
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "ANBU / Sannin Lendário")
		end
		replyNotice(player, ok, msg)

	-- ETAPA I: Desbloquear Sub-elemento Tier 3 (Maestria dupla + Boss Drop NucleoElemental)
	elseif action == "UnlockSubElement" and typeof(arg1) == "string" then
		local subCfg = EndgameConfig.SubElements[arg1]
		if not subCfg then
			replyNotice(player, false, "Sub-elemento inválido.")
			return
		end
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if not p.RPG.AnbuUnlocked then
				return false, "Alcance o Rank ANBU / Sannin (Nv. 180) primeiro."
			end
			if table.find(p.Progression.UnlockedElements, subCfg.Id) then
				return false, subCfg.Name .. " já está desbloqueado."
			end
			local mA = G1Config.GetMasteryLevel(p.RPG.Mastery[subCfg.ReqElementA] or 0)
			local mB = G1Config.GetMasteryLevel(p.RPG.Mastery[subCfg.ReqElementB] or 0)
			if mA < subCfg.ReqMasteryLevel or mB < subCfg.ReqMasteryLevel then
				return false, string.format(
					"Requer Maestria Nv.%d em %s e %s.",
					subCfg.ReqMasteryLevel,
					subCfg.ReqElementA,
					subCfg.ReqElementB
				)
			end
			local haveBossItem = p.RPG.BossItems[subCfg.ReqBossItem] or 0
			if haveBossItem < 1 then
				return false, "Requer 1x Núcleo Elemental (drop do Boss Sannin Renegado)."
			end
			p.RPG.BossItems[subCfg.ReqBossItem] = haveBossItem - 1
			table.insert(p.Progression.UnlockedElements, subCfg.Id)
			return true, "Kekkei Genkai desbloqueada: " .. subCfg.Name .. "!"
		end)
		replyNotice(player, ok, msg)

	-- ETAPA J: Tier 4 Lendário (Nv. 250+ + ReliquiaOnmyoton -> Jinton & Onmyōton)
	elseif action == "UnlockTier4" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.Tier4Unlocked then
				return false, "Tier 4 Lendário já desbloqueado."
			end
			if p.Progression.Level < EndgameConfig.Tier4MinLevel then
				return false, string.format("Requer Nível %d para o Tier 4 Lendário.", EndgameConfig.Tier4MinLevel)
			end
			local reliquias = p.RPG.BossItems["ReliquiaOnmyoton"] or 0
			if reliquias < 1 then
				return false, "Requer 1x Relíquia Onmyōton (drop do Guardião das Seis Vias)."
			end
			p.RPG.BossItems["ReliquiaOnmyoton"] = reliquias - 1
			p.RPG.Tier4Unlocked = true
			for _, elemId in EndgameConfig.Tier4Elements do
				if not table.find(p.Progression.UnlockedElements, elemId) then
					table.insert(p.Progression.UnlockedElements, elemId)
				end
			end
			return true, "Tier 4 Lendário despertado: Jinton (Poeira) e Onmyōton (Yin-Yang)!"
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "Kage da Folha")
		end
		replyNotice(player, ok, msg)

	-- ETAPA I: 4º Eixo de Build (Equipar & Ativar Trunfo)
	elseif action == "EquipTrunfo" and typeof(arg1) == "string" then
		local trunfo = EndgameConfig.Trunfos[arg1]
		if not trunfo then
			replyNotice(player, false, "Trunfo inválido.")
			return
		end
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.Progression.Level < trunfo.MinLevel then
				return false, string.format("Requer Nível %d para %s.", trunfo.MinLevel, trunfo.Name)
			end
			if not table.find(p.RPG.UnlockedTrunfos, trunfo.Id) then
				table.insert(p.RPG.UnlockedTrunfos, trunfo.Id)
			end
			p.RPG.EquippedTrunfo = trunfo.Id
			return true, "Trunfo equipado: " .. trunfo.Name .. " (use [T] em combate)"
		end)
		replyNotice(player, ok, msg)

	elseif action == "ActivateTrunfo" then
		local trunfoId = profile.RPG.EquippedTrunfo
		local trunfo = EndgameConfig.Trunfos[trunfoId]
		if not trunfo then
			replyNotice(player, false, "Nenhum Trunfo equipado.")
			return
		end
		local now = os.clock()
		local readyAt = trunfoCooldownEnds[player] or 0
		if now < readyAt then
			replyNotice(player, false, string.format("Trunfo em recarga (%.1fs).", readyAt - now))
			return
		end
		trunfoCooldownEnds[player] = now + trunfo.Cooldown
		player:SetAttribute("ActiveTrunfoId", trunfo.Id)
		player:SetAttribute("ActiveTrunfoUntil", workspace:GetServerTimeNow() + trunfo.Duration)
		replyNotice(player, true, string.format("%s ativado por %ds!", trunfo.Name, trunfo.Duration))

		-- Aplica trade-off real dos Oito Portões (dreno de 2% HP/s durante duração)
		if trunfo.Id == "OitoPortoes" then
			task.spawn(function()
				for _ = 1, trunfo.Duration do
					task.wait(1)
					if player.Parent ~= Players then
						break
					end
					local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if hum and hum.Health > 10 then
						hum.Health = math.max(5, hum.Health - hum.MaxHealth * 0.02)
					end
				end
			end)
		end

	-- ETAPA I: Gold Sink — Aprimorar Equipamento (+1 até +10)
	elseif action == "UpgradeEquipment" and typeof(arg1) == "string" then
		local itemCfg = InventoryConfig.Equipables[arg1]
		if not itemCfg then
			replyNotice(player, false, "Equipamento inválido.")
			return
		end
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.Inventory.OwnedEquipables[arg1] ~= true then
				return false, "Você não possui este equipamento."
			end
			local curPlus = p.RPG.EquipUpgrades[arg1] or 0
			if curPlus >= EndgameConfig.MaxEquipUpgradeLevel then
				return false, "Equipamento já está no nível máximo (+10)!"
			end
			local cost = EndgameConfig.GetUpgradeCost(curPlus)
			if p.Progression.Ryo < cost then
				return false, string.format("Ryō insuficiente (precisa de ¥ %d).", cost)
			end
			p.Progression.Ryo -= cost
			p.RPG.EquipUpgrades[arg1] = curPlus + 1
			p.RPG.Stats.Taijutsu += 1
			p.RPG.Stats.Ninjutsu += 1
			return true, string.format("%s aprimorado para +%d (-¥ %d)!", itemCfg.Name, curPlus + 1, cost)
		end)
		replyNotice(player, ok, msg)

	-- ETAPA I: Gold Sink — Re-Afinidade Elemental em Ryō
	elseif action == "ReAffinityElement" and typeof(arg1) == "string" then
		local valid = table.find(G1Config.ElementOrder, arg1) ~= nil
		if not valid then
			replyNotice(player, false, "Elemento Tier 1 inválido.")
			return
		end
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.Progression.Ryo < EndgameConfig.ReAffinityRyoCost then
				return false, string.format("Requer ¥ %d para Re-Afinidade.", EndgameConfig.ReAffinityRyoCost)
			end
			if #p.Progression.UnlockedElements == 0 then
				return false, "Desbloqueie o 1º elemento no Nv. 15 primeiro."
			end
			p.Progression.Ryo -= EndgameConfig.ReAffinityRyoCost
			p.Progression.UnlockedElements[1] = arg1
			p.Progression.Element = arg1
			return true, string.format("Afinidade alterada para %s (-¥ %d)!", arg1, EndgameConfig.ReAffinityRyoCost)
		end)
		replyNotice(player, ok, msg)

	-- ETAPA I/J: Equipar Título ou Bijū
	elseif action == "EquipTitle" and typeof(arg1) == "string" then
		local ok, msg = PlayerDataService.EquipTitle(player, arg1)
		replyNotice(player, ok, msg)

	elseif action == "EquipBijuu" and typeof(arg1) == "string" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if arg1 ~= "Nenhuma" and not table.find(p.RPG.UnlockedBijuus, arg1) then
				return false, "Bijū ainda não desbloqueada."
			end
			p.RPG.EquippedBijuu = arg1
			return true, "Bijū ativa: " .. arg1
		end)
		replyNotice(player, ok, msg)

	-- ETAPA J: Evento Supremo — Tentativa de Extração da Kyuubi (9 Caudas / Kurama)
	elseif action == "AttemptKyuubiExtraction" then
		local extCfg = EndgameConfig.KyuubiExtraction
		if table.find(profile.RPG.UnlockedBijuus, "Kurama") then
			replyNotice(player, false, "Você já possui a Kurama (9 Caudas)!")
			return
		end
		if not PlayerDataService.ConsumeBossItem(player, extCfg.RequiredItemId, 1) then
			replyNotice(player, false, "Você precisa de 1x Pergaminho de Extração da Kyuubi (Boss Nv. 280)!")
			return
		end

		local pityCount = profile.RPG.PityCounters["KyuubiExtraction"] or 0
		local chance = extCfg.BaseSuccessChance + pityCount * extCfg.PityBonusPerFail
		local succeeded = (pityCount + 1 >= extCfg.GuaranteedAtPity) or (rng:NextNumber() <= chance)

		if succeeded then
			PlayerDataService.IncrementPity(player, "KyuubiExtraction", true)
			PlayerDataService.MutateProfile(player, function(p)
				if not table.find(p.RPG.UnlockedBijuus, "Kurama") then
					table.insert(p.RPG.UnlockedBijuus, "Kurama")
				end
				p.RPG.EquippedBijuu = "Kurama"
				p.RPG.Stats.Chakra += 20
				p.RPG.Stats.Vitalidade += 15
				return true, "SUCESSO!"
			end)
			PlayerDataService.AwardTitle(player, extCfg.SuccessTitle)
			if extCfg.BadgeId > 0 then
				pcall(BadgeService.AwardBadge, BadgeService, player.UserId, extCfg.BadgeId)
			end
			globalBannerRemote:FireAllClients({
				Title = "EXTRAÇÃO DA KYUUBI CONCLUÍDA!",
				Subtitle = string.format("%s tornou-se o Jinchūriki da Nove Caudas (Kurama)!", player.DisplayName),
				Color = Color3.fromRGB(255, 114, 34),
			})
			replyNotice(player, true, "EXTRAÇÃO BEM-SUCEDIDA! Kurama (9 Caudas) vinculada ao seu perfil!")
		else
			local nextPity = PlayerDataService.IncrementPity(player, "KyuubiExtraction", false)
			PlayerDataService.AddXp(player, extCfg.FailXpReward)
			PlayerDataService.AddRyo(player, extCfg.FailRyoReward)
			replyNotice(
				player,
				false,
				string.format(
					"A Kyuubi resistiu ao selo! +%d XP, +%d Ryō • Pity: %d/%d",
					extCfg.FailXpReward,
					extCfg.FailRyoReward,
					nextPity,
					extCfg.GuaranteedAtPity
				)
			)
		end
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	trunfoCooldownEnds[player] = nil
end)

--------------------------------------------------------------------------------
-- 2. Spawner de Bosses de Endgame (DropTable real + Pity System + Party Loot)
--------------------------------------------------------------------------------

local bossFolder = workspace:FindFirstChild("BossesMundo")
if not bossFolder then
	local f = Instance.new("Folder")
	f.Name = "BossesMundo"
	f.Parent = workspace
	bossFolder = f
end

type BossRecord = {
	cfg: EndgameConfig.EndgameBossConfig,
	archetype: ShinobiNpcFactory.NpcArchetype,
	npc: ShinobiNpcFactory.BuiltShinobiNpc?,
	generation: number,
	lastMeleeAt: number,
	lastSkillAt: number,
	lastRangedAt: number,
	stepCount: number,
}

local bossRecords: { BossRecord } = {}

local function resolveBossArchetype(id: string): ShinobiNpcFactory.NpcArchetype
	if string.find(id, "Kyuubi", 1, true) then
		return "BossKyuubi"
	elseif string.find(id, "SeisVias", 1, true) then
		return "BossSeisVias"
	end
	return "BossSannin"
end

local function rollDropsForPlayer(player: Player, bossCfg: EndgameConfig.EndgameBossConfig)
	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		return
	end

	-- Bônus de XP em Party
	local partyId = player:GetAttribute("PartyId")
	local partyBonus = 1.0
	if typeof(partyId) == "string" and partyId ~= "" then
		local count = 0
		for _, other in Players:GetPlayers() do
			if other:GetAttribute("PartyId") == partyId then
				count += 1
			end
		end
		partyBonus = 1 + math.max(0, count - 1) * EndgameConfig.PartyXpBonusPerMember
	end

	PlayerDataService.AddXp(player, math.round(bossCfg.XpReward * partyBonus))
	PlayerDataService.AddRyo(player, bossCfg.RyoReward)

	-- Rolagem individual de DropTable + Pity System
	for _, drop in bossCfg.Drops do
		local pityCount = if drop.PityKey then (profile.RPG.PityCounters[drop.PityKey] or 0) else 0
		local forcedByPity = drop.PityThreshold ~= nil and (pityCount + 1 >= drop.PityThreshold)
		local won = forcedByPity or (rng:NextNumber() <= drop.Chance)

		if won then
			if drop.PityKey then
				PlayerDataService.IncrementPity(player, drop.PityKey, true)
			end
			if InventoryConfig.Equipables[drop.ItemId] then
				PlayerDataService.MutateProfile(player, function(p)
					p.Inventory.OwnedEquipables[drop.ItemId] = true
					return true, ""
				end)
			else
				PlayerDataService.AddBossItem(player, drop.ItemId, 1)
			end

			if drop.IsRare then
				globalBannerRemote:FireAllClients({
					Title = "DROP RARO DE BOSS!",
					Subtitle = string.format("%s obteve [%s] de %s!", player.DisplayName, drop.ItemName, bossCfg.Name),
					Color = bossCfg.AccentColor,
				})
			else
				replyNotice(player, true, string.format("Drop recebido: %s!", drop.ItemName))
			end
		elseif drop.PityKey then
			PlayerDataService.IncrementPity(player, drop.PityKey, false)
		end
	end
end

local function spawnBoss(record: BossRecord)
	local cfg = record.cfg
	record.generation += 1
	local expectedGen = record.generation

	local bossScale = if record.archetype == "BossKyuubi" then 1.42 elseif record.archetype == "BossSeisVias" then 1.32 else 1.24
	local npc = ShinobiNpcFactory.CreateShinobiModel({
		Name = cfg.Id,
		DisplayName = string.format("[BOSS] %s (Nv. %d)", cfg.Name, cfg.Level),
		Subtitle = cfg.Title,
		Archetype = record.archetype,
		Level = cfg.Level,
		MaxHealth = cfg.MaxHealth,
		WalkSpeed = cfg.WalkSpeed,
		Scale = bossScale,
		TorsoColor = cfg.TorsoColor,
		SkinColor = Color3.fromRGB(210, 178, 146),
		LegColor = Color3.fromRGB(26, 26, 36),
		AccentColor = cfg.AccentColor,
		SpawnPosition = cfg.SpawnPosition,
		IsBoss = true,
	}, bossFolder)

	CollectionService:AddTag(npc.model, "G2Enemy")
	CollectionService:AddTag(npc.model, "EndgameBoss")
	record.npc = npc

	npc.humanoid.Died:Connect(function()
		local deathPos = npc.root.Position
		-- Entrega rolagem individual de loot para todos os jogadores próximos (e membros de suas Parties!)
		local rewarded: { [Player]: boolean } = {}
		for _, player in Players:GetPlayers() do
			local pRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if pRoot and pRoot:IsA("BasePart") and (pRoot.Position - deathPos).Magnitude <= 95 then
				rewarded[player] = true
				local partyId = player:GetAttribute("PartyId")
				if typeof(partyId) == "string" and partyId ~= "" then
					for _, mate in Players:GetPlayers() do
						if mate:GetAttribute("PartyId") == partyId then
							rewarded[mate] = true
						end
					end
				end
			end
		end
		for p, _ in rewarded do
			task.spawn(rollDropsForPlayer, p, cfg)
		end

		task.delay(3.0, function()
			if record.generation == expectedGen then
				if npc.model.Parent then
					npc.model:Destroy()
				end
				task.delay(cfg.RespawnTime, function()
					if record.generation == expectedGen then
						spawnBoss(record)
					end
				end)
			end
		end)
	end)
end

for _, bossCfg in EndgameConfig.Bosses do
	local rec: BossRecord = {
		cfg = bossCfg,
		archetype = resolveBossArchetype(bossCfg.Id),
		npc = nil,
		generation = 0,
		lastMeleeAt = 0,
		lastSkillAt = 0,
		lastRangedAt = 0,
		stepCount = 0,
	}
	table.insert(bossRecords, rec)
	task.spawn(spawnBoss, rec)
end

-- Loop de IA Shinobi dos Bosses (Ataques Rápidos/Fortes, Shuriken, Shunshin e Jutsus)
task.spawn(function()
	while true do
		task.wait(0.18)
		local now = os.clock()
		for _, rec in bossRecords do
			local npc = rec.npc
			if not npc or not npc.model.Parent or npc.humanoid.Health <= 0 then
				continue
			end

			ShinobiNpcFactory.UpdateLocomotionPose(npc, now)

			local root = npc.root
			local hum = npc.humanoid
			local cfg = rec.cfg

			if (root.Position - cfg.SpawnPosition).Magnitude > 95 then
				hum:MoveTo(cfg.SpawnPosition)
				continue
			end

			local targetRoot: BasePart? = nil
			local targetHum: Humanoid? = nil
			local bestDist = cfg.AggroRange
			for _, p in Players:GetPlayers() do
				local char = p.Character
				local pRoot = char and char:FindFirstChild("HumanoidRootPart")
				local pHum = char and char:FindFirstChildOfClass("Humanoid")
				if pRoot and pRoot:IsA("BasePart") and pHum and pHum.Health > 0 then
					local d = (pRoot.Position - root.Position).Magnitude
					if d < bestDist then
						bestDist = d
						targetRoot = pRoot
						targetHum = pHum
					end
				end
			end

			if not targetRoot or not targetHum then
				if (root.Position - cfg.SpawnPosition).Magnitude > 5 then
					hum:MoveTo(cfg.SpawnPosition)
				end
				continue
			end

			if bestDist <= 9.0 then
				if now - rec.lastMeleeAt >= 1.55 then
					rec.lastMeleeAt = now
					rec.stepCount = (rec.stepCount % 3) + 1
					if rec.stepCount == 3 then
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "HeavyStrike", cfg.BaseDamage)
					elseif rec.stepCount == 2 and (now - rec.lastSkillAt >= 5.5) then
						rec.lastSkillAt = now
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "PulseAoE", cfg.BaseDamage)
					else
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "LightCombo", cfg.BaseDamage)
					end
				end
			else
				hum:MoveTo(targetRoot.Position)
				if bestDist >= 12 and bestDist <= 48 and (now - rec.lastSkillAt >= 5.2) then
					rec.lastSkillAt = now
					if rec.archetype == "BossSannin" and bestDist > 26 then
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "Shunshin", cfg.BaseDamage)
					else
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "Katon", cfg.BaseDamage)
					end
				elseif bestDist >= 14 and bestDist <= 52 and (now - rec.lastRangedAt >= 3.6) then
					rec.lastRangedAt = now
					ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "Shuriken", cfg.BaseDamage)
				end
			end
		end
	end
end)
