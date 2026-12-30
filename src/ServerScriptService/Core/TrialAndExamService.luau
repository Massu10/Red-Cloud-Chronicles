--!strict
-- TrialAndExamService.luau
-- Serviço autoritativo de Provas de Patente (Chūnin, Linhagem, Jōnin, ANBU/Sannin),
-- Evento Supremo Jogável de Extração da Kyuubi (3 Ondas + Rolagem Hard Pity)
-- e Simulador ANBU (Treino de Parry, Eco Espelhado e Boss Rush Espectral).

local BadgeService = game:GetService("BadgeService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local EndgameConfig = require(SharedFolder:WaitForChild("EndgameConfig"))
local BossAndEnemyConfig = require(SharedFolder:WaitForChild("BossAndEnemyConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local ShinobiNpcFactory = require(CoreFolder:WaitForChild("ShinobiNpcFactory"))

local endgameRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.EndgameRemoteName)
local globalBannerRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.GlobalBannerRemoteName)

local rng = Random.new()

local trialFolder = workspace:FindFirstChild("ProvasShinobi")
if not trialFolder then
	local tf = Instance.new("Folder")
	tf.Name = "ProvasShinobi"
	tf.Parent = workspace
	trialFolder = tf
end

type ActiveTrialState = {
	trialId: string,
	generation: number,
	npcs: { ShinobiNpcFactory.BuiltShinobiNpc },
	ended: boolean,
}

local TrialAndExamService = {}
local activeTrials: { [Player]: ActiveTrialState } = {}
local trialGenCounter = 0

local function replyNotice(player: Player, ok: boolean, message: string)
	endgameRemote:FireClient(player, "Notice", { Message = message, IsError = not ok })
end

function TrialAndExamService.CleanupPlayerTrial(player: Player)
	local state = activeTrials[player]
	if not state then
		return
	end
	state.ended = true
	for _, npc in state.npcs do
		if npc.model.Parent then
			npc.model:Destroy()
		end
	end
	activeTrials[player] = nil
end

local function runTrialNpcAI(npc: ShinobiNpcFactory.BuiltShinobiNpc, targetPlayer: Player, baseDamage: number, state: ActiveTrialState)
	task.spawn(function()
		local lastMelee = 0.0
		local lastSkill = 0.0
		local lastRanged = 0.0
		local step = 0
		while not state.ended and npc.model.Parent and npc.humanoid.Health > 0 and targetPlayer.Parent == Players do
			task.wait(0.18)
			local now = os.clock()
			ShinobiNpcFactory.UpdateLocomotionPose(npc, now)

			local char = targetPlayer.Character
			local pRoot = char and char:FindFirstChild("HumanoidRootPart")
			local pHum = char and char:FindFirstChildOfClass("Humanoid")
			if not pRoot or not pRoot:IsA("BasePart") or not pHum or pHum.Health <= 0 then
				continue
			end

			local dist = (pRoot.Position - npc.root.Position).Magnitude
			if dist <= 8.5 then
				if now - lastMelee >= 1.45 then
					lastMelee = now
					step = (step % 3) + 1
					if step == 3 then
						ShinobiNpcFactory.ExecuteSkill(npc, pRoot, pHum, "HeavyStrike", baseDamage)
					else
						ShinobiNpcFactory.ExecuteSkill(npc, pRoot, pHum, "LightCombo", baseDamage)
					end
				end
			else
				npc.humanoid:MoveTo(pRoot.Position)
				if dist >= 12 and dist <= 46 and (now - lastSkill >= 4.8) then
					lastSkill = now
					ShinobiNpcFactory.ExecuteSkill(npc, pRoot, pHum, if step % 2 == 0 then "Katon" else "Futon", baseDamage)
				elseif dist >= 14 and dist <= 52 and (now - lastRanged >= 3.4) then
					lastRanged = now
					ShinobiNpcFactory.ExecuteSkill(npc, pRoot, pHum, "Shuriken", baseDamage)
				end
			end
		end
	end)
end

local function grantExamReward(player: Player, trialId: string, lineageChoice: string?)
	if trialId == "ChuninExam" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.ChuninUnlocked then
				return false, "Exame Chūnin já concluído."
			end
			p.RPG.ChuninUnlocked = true
			p.Progression.Rank = "Chunin"
			p.Progression.ShinobiRank = "Chunin"
			p.Progression.StatPoints += 3
			return true, "PROVA VENCIDA! Exame Chūnin concluído: 2º Slot Elemental e Reações liberados!"
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "Sobrevivente do Exame Chūnin")
		end
		replyNotice(player, ok, msg)
	elseif trialId == "LineageAwakening" then
		local chosen = if lineageChoice == "Hyuga" or lineageChoice == "Uzumaki" then lineageChoice else "Uchiha"
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.LineageStage >= 1 then
				return false, "Linhagem já despertada."
			end
			p.RPG.LineageStage = 1
			p.RPG.ActiveGenetic = chosen
			return true, "PROVA VENCIDA! Linhagem despertada: " .. chosen .. " (Estágio 1)!"
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "Despertar da Linhagem")
		end
		replyNotice(player, ok, msg)
	elseif trialId == "JoninExam" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.JoninUnlocked then
				return false, "Você já é Jōnin."
			end
			p.RPG.JoninUnlocked = true
			p.Progression.Rank = "Jonin"
			p.Progression.ShinobiRank = "Jonin"
			for _, elemId in EndgameConfig.Tier2Elements do
				if not table.find(p.Progression.UnlockedElements, elemId) then
					table.insert(p.Progression.UnlockedElements, elemId)
				end
			end
			return true, "PROVA VENCIDA! Promovido a Jōnin! Tier 2 (Inton/Yin e Yōton/Yang) desbloqueado!"
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "Jōnin de Elite")
		end
		replyNotice(player, ok, msg)
	elseif trialId == "AnbuSanninExam" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.AnbuUnlocked then
				return false, "Rank ANBU / Sannin já desbloqueado."
			end
			p.RPG.AnbuUnlocked = true
			p.Progression.Rank = "ANBU / Sannin"
			p.Progression.ShinobiRank = "ANBU / Sannin"
			return true, "PROVA VENCIDA! Rank ANBU / Sannin alcançado! Sub-elementos (Tier 3) disponíveis."
		end)
		if ok then
			PlayerDataService.AwardTitle(player, "ANBU / Sannin Lendário")
		end
		replyNotice(player, ok, msg)
	end
end

function TrialAndExamService.StartExamTrial(player: Player, trialId: string, lineageChoice: string?)
	local cfg = BossAndEnemyConfig.ExamTrials[trialId]
	if not cfg then
		replyNotice(player, false, "Prova inválida.")
		return
	end
	if activeTrials[player] then
		replyNotice(player, false, "Você já está em uma prova de combate ativa! Derrote seu oponente primeiro.")
		return
	end

	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		return
	end
	if profile.Progression.Level < cfg.MinLevel then
		replyNotice(player, false, string.format("Requer Nível %d para iniciar %s.", cfg.MinLevel, cfg.Name))
		return
	end
	if trialId == "ChuninExam" and profile.RPG.ChuninUnlocked then
		replyNotice(player, false, "Exame Chūnin já concluído.")
		return
	elseif trialId == "LineageAwakening" and profile.RPG.LineageStage >= 1 then
		replyNotice(player, false, "Linhagem já despertada (" .. profile.RPG.ActiveGenetic .. ").")
		return
	elseif trialId == "JoninExam" and profile.RPG.JoninUnlocked then
		replyNotice(player, false, "Você já é Jōnin.")
		return
	elseif trialId == "AnbuSanninExam" and profile.RPG.AnbuUnlocked then
		replyNotice(player, false, "Rank ANBU / Sannin já desbloqueado.")
		return
	end

	local char = player.Character
	local pRoot = char and char:FindFirstChild("HumanoidRootPart")
	local pHum = char and char:FindFirstChildOfClass("Humanoid")
	if not pRoot or not pRoot:IsA("BasePart") or not pHum or pHum.Health <= 0 then
		replyNotice(player, false, "Personagem indisponível para iniciar a prova.")
		return
	end

	trialGenCounter += 1
	local spawnPos = pRoot.Position + pRoot.CFrame.LookVector * 16 + Vector3.new(0, 1.5, 0)
	local npc = ShinobiNpcFactory.CreateShinobiModel({
		Name = "Exam_" .. trialId .. "_" .. tostring(player.UserId),
		DisplayName = string.format("[PROVA] %s (Nv. %d)", cfg.ExaminerName, cfg.ExaminerLevel),
		Subtitle = cfg.ExaminerSubtitle,
		Archetype = cfg.ExaminerArchetype :: any,
		Level = cfg.ExaminerLevel,
		MaxHealth = cfg.ExaminerHealth,
		WalkSpeed = cfg.ExaminerSpeed,
		Scale = 1.08,
		TorsoColor = cfg.TorsoColor,
		SkinColor = Color3.fromRGB(214, 182, 150),
		LegColor = Color3.fromRGB(28, 30, 38),
		AccentColor = cfg.AccentColor,
		SpawnPosition = spawnPos,
		IsBoss = true,
	}, trialFolder)

	CollectionService:AddTag(npc.model, "G2Enemy")
	local state: ActiveTrialState = {
		trialId = trialId,
		generation = trialGenCounter,
		npcs = { npc },
		ended = false,
	}
	activeTrials[player] = state
	runTrialNpcAI(npc, player, cfg.ExaminerDamage, state)

	replyNotice(player, true, string.format("%s iniciada! Derrote %s em %ds!", cfg.Name, cfg.ExaminerName, cfg.TimeLimitSeconds))

	npc.humanoid.Died:Connect(function()
		if state.ended or activeTrials[player] ~= state then
			return
		end
		grantExamReward(player, trialId, lineageChoice)
		task.delay(2.0, function()
			if activeTrials[player] == state then
				TrialAndExamService.CleanupPlayerTrial(player)
			end
		end)
	end)

	pHum.Died:Connect(function()
		if not state.ended and activeTrials[player] == state then
			TrialAndExamService.CleanupPlayerTrial(player)
			replyNotice(player, false, cfg.Name .. " falhou! Treine mais e tente novamente.")
		end
	end)

	task.delay(cfg.TimeLimitSeconds, function()
		if not state.ended and activeTrials[player] == state then
			TrialAndExamService.CleanupPlayerTrial(player)
			replyNotice(player, false, "Tempo esgotado na " .. cfg.Name .. "! Tente novamente.")
		end
	end)
end

local function finishKyuubiExtractionRoll(player: Player)
	local extCfg = EndgameConfig.KyuubiExtraction
	local blueprintRule = BossAndEnemyConfig.PityRules.kyuubi_extract
	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		return
	end

	local pityCount = profile.RPG.PityCounters["KyuubiExtraction"] or 0
	local hardPity = blueprintRule.HardPityFragments or extCfg.GuaranteedAtPity
	local baseChance = blueprintRule.BaseChance or extCfg.BaseSuccessChance
	local succeeded = (pityCount + 1 >= hardPity) or (rng:NextNumber() <= baseChance)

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
			Subtitle = string.format("%s venceu a Prova Rank S+ e tornou-se Jinchūriki da Kurama!", player.DisplayName),
			Color = Color3.fromRGB(255, 114, 34),
		})
		replyNotice(player, true, "EXTRAÇÃO BEM-SUCEDIDA! Kurama (9 Caudas) vinculada ao seu perfil!")
	else
		local nextPity = PlayerDataService.IncrementPity(player, "KyuubiExtraction", false)
		PlayerDataService.AddBossItem(player, blueprintRule.FragmentItemId, 1)
		PlayerDataService.AddXp(player, extCfg.FailXpReward)
		PlayerDataService.AddRyo(player, extCfg.FailRyoReward)
		replyNotice(
			player,
			false,
			string.format(
				"A Kyuubi resistiu ao selo após a batalha! +1 Fragmento de Extração, +%d XP, +%d Ryō • Pity: %d/%d",
				extCfg.FailXpReward,
				extCfg.FailRyoReward,
				nextPity,
				hardPity
			)
		)
	end
end

function TrialAndExamService.StartKyuubiTrial(player: Player)
	local extCfg = EndgameConfig.KyuubiExtraction
	local kCfg = BossAndEnemyConfig.KyuubiTrial
	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		return
	end
	if activeTrials[player] then
		replyNotice(player, false, "Finalize sua prova de combate atual antes de iniciar a Extração da Kyuubi.")
		return
	end
	if table.find(profile.RPG.UnlockedBijuus, "Kurama") then
		replyNotice(player, false, "Você já possui a Kurama (9 Caudas)!")
		return
	end
	local char = player.Character
	local pRoot = char and char:FindFirstChild("HumanoidRootPart")
	local pHum = char and char:FindFirstChildOfClass("Humanoid")
	if not pRoot or not pRoot:IsA("BasePart") or not pHum or pHum.Health <= 0 then
		replyNotice(player, false, "Personagem indisponível.")
		return
	end
	if not PlayerDataService.ConsumeBossItem(player, extCfg.RequiredItemId, 1) then
		replyNotice(player, false, "Requer 1x Pergaminho de Extração da Kyuubi (drop do Boss Nv. 280)!")
		return
	end

	trialGenCounter += 1
	local state: ActiveTrialState = {
		trialId = "KyuubiExtraction",
		generation = trialGenCounter,
		npcs = {},
		ended = false,
	}
	activeTrials[player] = state

	pHum.Died:Connect(function()
		if not state.ended and activeTrials[player] == state then
			TrialAndExamService.CleanupPlayerTrial(player)
			PlayerDataService.AddXp(player, 400)
			replyNotice(player, false, "Você caiu durante a Extração da Kyuubi! (+400 XP de consolação)")
		end
	end)

	task.delay(kCfg.DurationSeconds, function()
		if not state.ended and activeTrials[player] == state then
			TrialAndExamService.CleanupPlayerTrial(player)
			replyNotice(player, false, "Tempo limite (8 min) esgotado na Extração da Kyuubi!")
		end
	end)

	local function spawnWave(waveIdx: number)
		if state.ended or activeTrials[player] ~= state or not pRoot.Parent then
			return
		end
		if waveIdx <= 2 then
			local count = if waveIdx == 1 then kCfg.Wave1EchoCount else kCfg.Wave2EchoCount
			local remaining = count
			replyNotice(player, true, string.format("EXTRAÇÃO DA KYUUBI — ONDA %d/3: Derrote %d Ecos de Chakra!", waveIdx, count))
			for i = 1, count do
				local angle = (i / count) * math.pi * 2
				local pos = pRoot.Position + Vector3.new(math.cos(angle) * 18, 1.5, math.sin(angle) * 18)
				local echo = ShinobiNpcFactory.CreateShinobiModel({
					Name = string.format("KyuubiEcho_%d_%d", waveIdx, i),
					DisplayName = string.format("Eco da Kyuubi (Onda %d)", waveIdx),
					Subtitle = "EXTRAÇÃO RANK S+ • CHAKRA VERMELHO",
					Archetype = "Nukenin",
					Level = 260,
					MaxHealth = kCfg.EchoHealth,
					WalkSpeed = 16.5,
					Scale = 1.05,
					TorsoColor = Color3.fromRGB(162, 34, 24),
					SkinColor = Color3.fromRGB(224, 152, 112),
					LegColor = Color3.fromRGB(48, 18, 18),
					AccentColor = Color3.fromRGB(255, 114, 34),
					SpawnPosition = pos,
					StyleModifier = "Katon",
				}, trialFolder)
				CollectionService:AddTag(echo.model, "G2Enemy")
				table.insert(state.npcs, echo)
				runTrialNpcAI(echo, player, kCfg.EchoDamage, state)
				echo.humanoid.Died:Connect(function()
					remaining -= 1
					if remaining <= 0 and not state.ended and activeTrials[player] == state then
						task.delay(1.5, function()
							spawnWave(waveIdx + 1)
						end)
					end
				end)
			end
		else
			replyNotice(player, true, "ONDA FINAL (3/3): QUEBRE O NÚCLEO DA MANIFESTAÇÃO DA KURAMA!")
			local pos = pRoot.Position + pRoot.CFrame.LookVector * 20 + Vector3.new(0, 2, 0)
			local kurama = ShinobiNpcFactory.CreateShinobiModel({
				Name = "KuramaManifestation_" .. tostring(player.UserId),
				DisplayName = "[RANK S+] Manifestação da Kurama",
				Subtitle = "NÚCLEO DA EXTRAÇÃO • DERROTE PARA ROLAR SELO",
				Archetype = "BossKyuubi",
				Level = 290,
				MaxHealth = kCfg.ManifestationHealth,
				WalkSpeed = kCfg.ManifestationSpeed,
				Scale = 1.48,
				TorsoColor = Color3.fromRGB(186, 44, 24),
				SkinColor = Color3.fromRGB(236, 148, 86),
				LegColor = Color3.fromRGB(72, 22, 18),
				AccentColor = Color3.fromRGB(255, 132, 34),
				SpawnPosition = pos,
				IsBoss = true,
				StyleModifier = "Katon",
			}, trialFolder)
			CollectionService:AddTag(kurama.model, "G2Enemy")
			table.insert(state.npcs, kurama)
			runTrialNpcAI(kurama, player, kCfg.ManifestationDamage, state)
			kurama.humanoid.Died:Connect(function()
				if state.ended or activeTrials[player] ~= state then
					return
				end
				finishKyuubiExtractionRoll(player)
				task.delay(2.0, function()
					if activeTrials[player] == state then
						TrialAndExamService.CleanupPlayerTrial(player)
					end
				end)
			end)
		end
	end

	spawnWave(1)
end

function TrialAndExamService.StartAnbuSimulation(player: Player, mode: string)
	if activeTrials[player] then
		replyNotice(player, false, "Você já está em uma simulação/prova ativa! Derrote seu oponente primeiro.")
		return
	end
	local profile = PlayerDataService.GetProfile(player)
	local char = player.Character
	local pRoot = char and char:FindFirstChild("HumanoidRootPart")
	local pHum = char and char:FindFirstChildOfClass("Humanoid")
	if not profile or not pRoot or not pRoot:IsA("BasePart") or not pHum or pHum.Health <= 0 then
		replyNotice(player, false, "Personagem indisponível para o Simulador ANBU.")
		return
	end

	local lvl = math.max(1, profile.Progression.Level)
	trialGenCounter += 1
	local state: ActiveTrialState = {
		trialId = "AnbuSim_" .. mode,
		generation = trialGenCounter,
		npcs = {},
		ended = false,
	}
	activeTrials[player] = state

	pHum.Died:Connect(function()
		if not state.ended and activeTrials[player] == state then
			TrialAndExamService.CleanupPlayerTrial(player)
			replyNotice(player, false, "Simulação ANBU encerrada (sem perda de Ryō).")
		end
	end)

	task.delay(180, function()
		if not state.ended and activeTrials[player] == state then
			TrialAndExamService.CleanupPlayerTrial(player)
			replyNotice(player, false, "Tempo da Simulação ANBU encerrado.")
		end
	end)

	if mode == "ParryDrill" then
		local pos = pRoot.Position + pRoot.CFrame.LookVector * 14 + Vector3.new(0, 1.5, 0)
		local echo = ShinobiNpcFactory.CreateShinobiModel({
			Name = "AnbuParryEcho_" .. tostring(player.UserId),
			DisplayName = "Eco ANBU — Treino de Parry",
			Subtitle = "SIMULADOR • GOLPES PESADOS TELEGRAPHED",
			Archetype = "Cacador",
			Level = lvl,
			MaxHealth = math.round(350 + lvl * 14),
			WalkSpeed = 14.5,
			Scale = 1.0,
			TorsoColor = Color3.fromRGB(34, 38, 56),
			SkinColor = Color3.fromRGB(190, 198, 224),
			LegColor = Color3.fromRGB(22, 24, 34),
			AccentColor = Color3.fromRGB(168, 118, 255),
			SpawnPosition = pos,
		}, trialFolder)
		CollectionService:AddTag(echo.model, "G2Enemy")
		table.insert(state.npcs, echo)
		task.spawn(function()
			local lastHit = 0.0
			while not state.ended and echo.model.Parent and echo.humanoid.Health > 0 and player.Parent == Players do
				task.wait(0.18)
				local now = os.clock()
				ShinobiNpcFactory.UpdateLocomotionPose(echo, now)
				if pRoot.Parent and pHum.Health > 0 then
					local d = (pRoot.Position - echo.root.Position).Magnitude
					if d <= 8.5 then
						if now - lastHit >= 2.2 then
							lastHit = now
							ShinobiNpcFactory.ExecuteSkill(echo, pRoot, pHum, "HeavyStrike", math.max(10, math.round(8 + lvl * 0.18)))
						end
					else
						echo.humanoid:MoveTo(pRoot.Position)
					end
				end
			end
		end)
		replyNotice(player, true, "Simulador ANBU (Treino de Parry) ativo! Use RMB no brilho vermelho para Perfect Guard.")
		echo.humanoid.Died:Connect(function()
			if state.ended or activeTrials[player] ~= state then
				return
			end
			local xp = math.round(60 + lvl * 4)
			PlayerDataService.AddXp(player, xp)
			replyNotice(player, true, string.format("Treino de Parry concluído! +%d XP de treino.", xp))
			task.delay(1.5, function()
				if activeTrials[player] == state then
					TrialAndExamService.CleanupPlayerTrial(player)
				end
			end)
		end)
	elseif mode == "MirrorEcho" then
		local pos = pRoot.Position + pRoot.CFrame.LookVector * 16 + Vector3.new(0, 1.5, 0)
		local style = profile.Progression.Element
		local echo = ShinobiNpcFactory.CreateShinobiModel({
			Name = "AnbuMirrorEcho_" .. tostring(player.UserId),
			DisplayName = string.format("Eco Espelhado de %s (Nv. %d)", player.DisplayName, lvl),
			Subtitle = "SIMULADOR ANBU • COMBATE COMPLETO",
			Archetype = "Nukenin",
			Level = lvl,
			MaxHealth = math.round(450 + lvl * 20),
			WalkSpeed = 16.0,
			Scale = 1.04,
			TorsoColor = Color3.fromRGB(28, 22, 42),
			SkinColor = Color3.fromRGB(186, 178, 214),
			LegColor = Color3.fromRGB(18, 16, 28),
			AccentColor = Color3.fromRGB(132, 214, 255),
			SpawnPosition = pos,
			StyleModifier = if style and style ~= "Nenhum" then style else "Katon",
		}, trialFolder)
		CollectionService:AddTag(echo.model, "G2Enemy")
		table.insert(state.npcs, echo)
		runTrialNpcAI(echo, player, math.max(12, math.round(10 + lvl * 0.25)), state)
		replyNotice(player, true, "Simulador ANBU (Eco Espelhado) iniciado! Teste seus combos e Guard Break.")
		echo.humanoid.Died:Connect(function()
			if state.ended or activeTrials[player] ~= state then
				return
			end
			local xp = math.round(90 + lvl * 6)
			PlayerDataService.AddXp(player, xp)
			replyNotice(player, true, string.format("Eco Espelhado derrotado! +%d XP de treino.", xp))
			task.delay(1.5, function()
				if activeTrials[player] == state then
					TrialAndExamService.CleanupPlayerTrial(player)
				end
			end)
		end)
	else
		local function spawnRound(roundIdx: number)
			if state.ended or activeTrials[player] ~= state or not pRoot.Parent then
				return
			end
			local pos = pRoot.Position + pRoot.CFrame.LookVector * 16 + Vector3.new(0, 1.5, 0)
			local mult = 0.8 + roundIdx * 0.35
			local echo = ShinobiNpcFactory.CreateShinobiModel({
				Name = string.format("AnbuRush_%d_%d", roundIdx, player.UserId),
				DisplayName = string.format("Eco ANBU — Rodada %d/3", roundIdx),
				Subtitle = "BOSS RUSH ESPECTRAL",
				Archetype = if roundIdx == 3 then "BossSannin" else "Cacador",
				Level = lvl + roundIdx * 5,
				MaxHealth = math.round((420 + lvl * 18) * mult),
				WalkSpeed = 15.0 + roundIdx * 0.8,
				Scale = 1.0 + (roundIdx - 1) * 0.08,
				TorsoColor = Color3.fromRGB(36 + roundIdx * 18, 24, 54),
				SkinColor = Color3.fromRGB(196, 186, 214),
				LegColor = Color3.fromRGB(20, 18, 30),
				AccentColor = Color3.fromRGB(255, 168, 72),
				SpawnPosition = pos,
				IsBoss = roundIdx == 3,
			}, trialFolder)
			CollectionService:AddTag(echo.model, "G2Enemy")
			table.insert(state.npcs, echo)
			runTrialNpcAI(echo, player, math.max(12, math.round((10 + lvl * 0.24) * mult)), state)
			replyNotice(player, true, string.format("BOSS RUSH ANBU — RODADA %d/3 iniciada!", roundIdx))
			echo.humanoid.Died:Connect(function()
				if state.ended or activeTrials[player] ~= state then
					return
				end
				if roundIdx < 3 then
					task.delay(1.5, function()
						spawnRound(roundIdx + 1)
					end)
				else
					local xp = math.round(220 + lvl * 12)
					PlayerDataService.AddXp(player, xp)
					replyNotice(player, true, string.format("BOSS RUSH ANBU CONCLUÍDO (3/3)! +%d XP!", xp))
					task.delay(1.8, function()
						if activeTrials[player] == state then
							TrialAndExamService.CleanupPlayerTrial(player)
						end
					end)
				end
			end)
		end
		spawnRound(1)
	end
end

return TrialAndExamService
