--!strict
-- ProgressionEndgameServer.server.luau
-- Roteador enxuto das Etapas H, I e J (Autoridade no Servidor):
-- Delega Provas/Exames/Simulador ANBU/Kyuubi para TrialAndExamService e Bosses para WorldBossService.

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
local TrialAndExamService = require(CoreFolder:WaitForChild("TrialAndExamService"))
local WorldBossService = require(CoreFolder:WaitForChild("WorldBossService"))

local endgameRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.EndgameRemoteName)
local trunfoCooldownEnds: { [Player]: number } = {}

local function replyNotice(player: Player, ok: boolean, message: string)
	endgameRemote:FireClient(player, "Notice", { Message = message, IsError = not ok })
end

endgameRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any)
	if typeof(action) ~= "string" then
		return
	end

	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		replyNotice(player, false, "Perfil ainda carregando...")
		return
	end

	-- Provas, Exames Jogáveis, Simulador ANBU e Extração da Kyuubi (delegados ao TrialAndExamService)
	if action == "StartExamTrial" and typeof(arg1) == "string" then
		TrialAndExamService.StartExamTrial(player, arg1, if typeof(arg2) == "string" then arg2 else nil)
	elseif action == "StartAnbuSim" and typeof(arg1) == "string" then
		TrialAndExamService.StartAnbuSimulation(player, arg1)
	elseif action == "ChuninExam" then
		TrialAndExamService.StartExamTrial(player, "ChuninExam", nil)
	elseif action == "AwakenLineage" and typeof(arg1) == "string" then
		TrialAndExamService.StartExamTrial(player, "LineageAwakening", arg1)
	elseif action == "JoninExam" then
		TrialAndExamService.StartExamTrial(player, "JoninExam", nil)
	elseif action == "AnbuSanninExam" then
		TrialAndExamService.StartExamTrial(player, "AnbuSanninExam", nil)
	elseif action == "AttemptKyuubiExtraction" then
		TrialAndExamService.StartKyuubiTrial(player)

	-- Evolução de Linhagem (Estágios 2, 3 e 4)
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

	-- Escolher Clã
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

	-- Sub-elemento Tier 3 (Maestria dupla + Boss Drop NucleoElemental)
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

	-- Tier 4 Lendário (Nv. 250+ + ReliquiaOnmyoton -> Jinton & Onmyōton)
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

	-- 4º Eixo de Build (Equipar & Ativar Trunfo [T])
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

	-- Economia Gold Sink: Forja (+1 até +10) e Re-Afinidade Elemental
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

	elseif action == "ReAffinityElement" and typeof(arg1) == "string" then
		if table.find(G1Config.ElementOrder, arg1) == nil then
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

	-- Títulos & Bijūs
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
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	trunfoCooldownEnds[player] = nil
	TrialAndExamService.CleanupPlayerTrial(player)
end)

WorldBossService.Start()
