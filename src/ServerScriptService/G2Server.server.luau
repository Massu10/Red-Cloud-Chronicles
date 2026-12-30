--!strict
-- Etapa G2 + Etapa G: Inimigos Shinobi articulados (Motor6D, visuais por arquétipo e kit
-- completo de combate: Ataque Rápido, Ataque Forte, Shuriken e Jutsus), Sensei e Missões Rank D.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local G2Config = require(SharedFolder:WaitForChild("G2Config"))
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))
local QuestConfig = require(SharedFolder:WaitForChild("QuestConfig"))
local BossAndEnemyConfig = require(SharedFolder:WaitForChild("BossAndEnemyConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local QuestBridge = require(CoreFolder:WaitForChild("QuestBridge"))
local ShinobiNpcFactory = require(CoreFolder:WaitForChild("ShinobiNpcFactory"))

local g2Remote = RemotesRegistry.GetOrCreateRemoteEvent(G2Config.RemoteName)
local worldNpcRemote = RemotesRegistry.GetOrCreateRemoteEvent("WorldNpcAction")

type EnemyRecord = {
	preset: WorldConfig.EnemyPresetConfig,
	archetype: ShinobiNpcFactory.NpcArchetype,
	npc: ShinobiNpcFactory.BuiltShinobiNpc?,
	spawnPosition: Vector3,
	respawning: boolean,
	generation: number,
	lastMeleeTime: number,
	lastRangedTime: number,
	lastJutsuTime: number,
	lastDefendTime: number,
	attackCount: number,
}

local enemyRecords: { EnemyRecord } = {}
local affixRng = Random.new()

local enemiesFolder = workspace:FindFirstChild("InimigosMundo")
if not enemiesFolder then
	local folder = Instance.new("Folder")
	folder.Name = "InimigosMundo"
	folder.Parent = workspace
	enemiesFolder = folder
end

local function resolveArchetype(preset: WorldConfig.EnemyPresetConfig): ShinobiNpcFactory.NpcArchetype
	if typeof(preset.Archetype) == "string" and preset.Archetype ~= "" then
		return preset.Archetype :: any
	end
	local id = preset.Id
	if string.find(id, "Batedor", 1, true) then
		return "Batedor"
	elseif string.find(id, "Cacador", 1, true) then
		return "Cacador"
	elseif string.find(id, "Mercenario", 1, true) then
		return "Mercenario"
	elseif string.find(id, "Renegado", 1, true) then
		return "Nukenin"
	end
	return "Bandido"
end

local function createEnemy(record: EnemyRecord)
	local preset = record.preset
	record.respawning = false
	record.generation += 1
	local expectedGeneration = record.generation

	-- Composição Data-Driven (CONTENT_BLUEPRINT_1_300.md): Estilo + Affixes por nível
	local rolledStyle = BossAndEnemyConfig.RollStyleForLevel(preset.Level, affixRng)
	local rolledAffixes = BossAndEnemyConfig.RollAffixesForLevel(preset.Level, affixRng)
	local xpMult, ryoMult = BossAndEnemyConfig.ComputeRewardMultipliers(rolledAffixes)
	local tags: { string } = {}
	if rolledStyle then
		table.insert(tags, rolledStyle)
	end
	for _, afId in rolledAffixes do
		local aCfg = BossAndEnemyConfig.EnemyModifiers.Affixes[afId]
		table.insert(tags, if aCfg then aCfg.Label else afId)
	end
	local subtitle = preset.RankLabel
	if #tags > 0 then
		subtitle = string.format("%s • [%s]", preset.RankLabel, table.concat(tags, " | "))
	end

	local npc = ShinobiNpcFactory.CreateShinobiModel({
		Name = preset.Id,
		DisplayName = string.format("%s (Nv. %d)", preset.Name, preset.Level),
		Subtitle = subtitle,
		Archetype = record.archetype,
		Level = preset.Level,
		MaxHealth = preset.MaxHealth,
		WalkSpeed = preset.WalkSpeed,
		Scale = preset.Scale or 1.0,
		TorsoColor = preset.TorsoColor,
		SkinColor = preset.SkinColor,
		LegColor = preset.LegColor,
		AccentColor = preset.AccentColor,
		SpawnPosition = record.spawnPosition,
		IsBoss = false,
		StyleModifier = rolledStyle,
		Affixes = rolledAffixes,
	}, enemiesFolder)

	CollectionService:AddTag(npc.model, "G2Enemy")
	record.npc = npc

	npc.humanoid.Died:Connect(function()
		local deathPos = npc.root.Position
		task.delay(2.5, function()
			if record.generation == expectedGeneration then
				record.respawning = true
				if npc.model.Parent then
					npc.model:Destroy()
				end
				task.delay(preset.RespawnTime, function()
					if record.generation == expectedGeneration then
						createEnemy(record)
					end
				end)
			end
		end)

		local killer: Player? = nil
		local closestDist = 45
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
			if playerRoot and playerRoot:IsA("BasePart") then
				local dist = (playerRoot.Position - deathPos).Magnitude
				if dist <= closestDist then
					closestDist = dist
					killer = player
				end
			end
		end
		if killer then
			PlayerDataService.AddXp(killer, math.round(preset.XpReward * xpMult))
			PlayerDataService.AddRyo(killer, math.round(preset.RyoReward * ryoMult))
			local targetKey = QuestConfig.ResolveEnemyTargetKey(preset.Id, false)
			QuestBridge.ReportObjective(killer, targetKey, 1)
		end

		-- Loot visual flutuante coletável
		local orb = Instance.new("Part")
		orb.Name = "LootOrbe"
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.new(1.5, 1.5, 1.5)
		orb.Color = preset.AccentColor
		orb.Material = Enum.Material.Neon
		orb.Anchored = true
		orb.CanCollide = false
		orb.CFrame = CFrame.new(deathPos + Vector3.new(0, 1.2, 0))
		orb.Parent = workspace
		local lootSound = Instance.new("Sound")
		lootSound.Name = "LootSound"
		lootSound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
		lootSound.Volume = 0.42
		lootSound.PlaybackSpeed = 1.35
		lootSound.Parent = orb
		lootSound:Play()
		local floatTween = TweenService:Create(
			orb,
			TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ CFrame = CFrame.new(deathPos + Vector3.new(0, 2.0, 0)) * CFrame.Angles(0, math.pi, 0) }
		)
		floatTween:Play()
		local collected = false
		local ryoBonus = math.max(10, math.round(preset.RyoReward * 0.6))
		orb.Touched:Connect(function(hit)
			if collected or not orb.Parent then
				return
			end
			local character = hit:FindFirstAncestorOfClass("Model")
			local player = character and Players:GetPlayerFromCharacter(character)
			if player then
				collected = true
				floatTween:Cancel()
				PlayerDataService.AddRyo(player, ryoBonus)
				g2Remote:FireClient(player, "Notice", {
					Message = string.format("Loot coletado: +%d Ryō", ryoBonus),
					IsError = false,
				})
				orb:Destroy()
			end
		end)
		Debris:AddItem(orb, 14)
	end)
end

local function getNearestPlayer(root: BasePart, maxDistance: number): (Player?, BasePart?, Humanoid?)
	local nearestPlayer: Player? = nil
	local nearestRoot: BasePart? = nil
	local nearestHum: Humanoid? = nil
	local nearestDistance = maxDistance
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
		local playerHum = character and character:FindFirstChildOfClass("Humanoid")
		if playerRoot and playerRoot:IsA("BasePart") and playerHum and playerHum.Health > 0 then
			local distance = (playerRoot.Position - root.Position).Magnitude
			if distance < nearestDistance then
				nearestDistance = distance
				nearestPlayer = player
				nearestRoot = playerRoot
				nearestHum = playerHum
			end
		end
	end
	return nearestPlayer, nearestRoot, nearestHum
end

for _, preset in WorldConfig.EnemySpawns do
	local record: EnemyRecord = {
		preset = preset,
		archetype = resolveArchetype(preset),
		npc = nil,
		spawnPosition = preset.SpawnPosition,
		respawning = false,
		generation = 0,
		lastMeleeTime = 0,
		lastRangedTime = 0,
		lastJutsuTime = 0,
		lastDefendTime = 0,
		attackCount = 0,
	}
	table.insert(enemyRecords, record)
	task.spawn(createEnemy, record)
end

-- Loop de IA Shinobi + Animação Motor6D
task.spawn(function()
	while true do
		task.wait(0.16)
		local now = os.clock()
		for _, record in enemyRecords do
			local npc = record.npc
			if not npc or not npc.model.Parent or npc.humanoid.Health <= 0 then
				continue
			end

			ShinobiNpcFactory.UpdateLocomotionPose(npc, now)

			local root = npc.root
			local hum = npc.humanoid
			local preset = record.preset
			local arch = record.archetype

			local leashDist = (root.Position - record.spawnPosition).Magnitude
			if leashDist > 78 then
				hum:MoveTo(record.spawnPosition)
				continue
			end

			local _, targetRoot, targetHum = getNearestPlayer(root, preset.AggroRange)
			if not targetRoot or not targetHum then
				if leashDist > 4 then
					hum:MoveTo(record.spawnPosition)
				end
				continue
			end

			local dist = (targetRoot.Position - root.Position).Magnitude

			-- Defesa ocasional (Mercenário defende com mais frequência)
			local defendCooldown = if arch == "Mercenario" then 5.5 else 8.0
			if dist <= 11 and now - record.lastDefendTime >= defendCooldown then
				record.lastDefendTime = now
				npc.model:SetAttribute("IsDefending", true)
				task.delay(1.15, function()
					if npc.model.Parent then
						npc.model:SetAttribute("IsDefending", false)
					end
				end)
				continue
			end

			-- Combate corpo-a-corpo (Ataque Rápido ou Ataque Forte conforme o arquétipo)
			if dist <= 6.8 then
				if now - record.lastMeleeTime >= 1.75 then
					record.lastMeleeTime = now
					record.attackCount = (record.attackCount % 3) + 1
					if (arch == "Mercenario" or arch == "Nukenin" or arch == "GolemPedra" or arch == "MonstroBesta") and record.attackCount == 3 then
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "HeavyStrike", preset.BaseDamage)
					elseif (arch == "Mercenario" or arch == "GolemPedra") and record.attackCount == 2 and (now - record.lastJutsuTime >= 7.0) then
						record.lastJutsuTime = now
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "PulseAoE", preset.BaseDamage)
					else
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "LightCombo", preset.BaseDamage)
					end
				end
			else
				hum:MoveTo(targetRoot.Position)

				-- Jutsus concisos por arquétipo em média distância
				if dist >= 10 and dist <= 34 and (now - record.lastJutsuTime >= 6.5) then
					if arch == "Batedor" and dist <= 24 then
						record.lastJutsuTime = now
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "Futon", preset.BaseDamage)
					elseif arch == "Cacador" then
						record.lastJutsuTime = now
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, if dist > 18 then "Shunshin" else "Futon", preset.BaseDamage)
					elseif arch == "Nukenin" then
						record.lastJutsuTime = now
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "Katon", preset.BaseDamage)
					elseif arch == "MonstroBesta" and dist <= 20 then
						record.lastJutsuTime = now
						ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "Shunshin", preset.BaseDamage)
					end
				-- Arremesso de Shuriken à distância (Bandido, Batedor, Caçador, Nukenin, Marionete)
				elseif arch ~= "MonstroBesta" and arch ~= "GolemPedra" and dist >= 13 and dist <= 44 and (now - record.lastRangedTime >= (if arch == "Bandido" then 6.5 else 4.0)) then
					record.lastRangedTime = now
					ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "Shuriken", preset.BaseDamage)
				end
			end
		end
	end
end)

--------------------------------------------------------------------------------
-- NPC Sensei da Academia (Visual Shinobi completo)
--------------------------------------------------------------------------------

local senseiNpc = ShinobiNpcFactory.CreateShinobiModel({
	Name = "SenseiG2",
	DisplayName = "Sensei da Academia",
	Subtitle = "MISSÕES RANK D & TREINO",
	Archetype = "Batedor",
	Level = 50,
	MaxHealth = 99999,
	WalkSpeed = 0,
	Scale = 1.0,
	TorsoColor = Color3.fromRGB(42, 54, 68),
	SkinColor = Color3.fromRGB(224, 184, 146),
	LegColor = Color3.fromRGB(32, 38, 52),
	AccentColor = Color3.fromRGB(255, 196, 86),
	SpawnPosition = G2Config.SenseiPosition,
	IsBoss = false,
}, workspace)
senseiNpc.model:SetAttribute("IsG2Enemy", false)
senseiNpc.root.Anchored = true
local senseiAnchor = Instance.new("Attachment")
senseiAnchor.Name = "SenseiPromptAnchor"
senseiAnchor.Position = Vector3.new(0, 1.2, -1.4)
senseiAnchor.Parent = senseiNpc.root

local senseiPrompt = Instance.new("ProximityPrompt")
senseiPrompt.Name = "SenseiPrompt"
senseiPrompt.ActionText = "Receber Missões"
senseiPrompt.ObjectText = "Sensei da Academia"
senseiPrompt.HoldDuration = 0
senseiPrompt.MaxActivationDistance = 14
senseiPrompt.RequiresLineOfSight = false
senseiPrompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
senseiPrompt.KeyboardKeyCode = Enum.KeyCode.E
senseiPrompt.UIOffset = Vector2.new(0, -14)
senseiPrompt.Parent = senseiAnchor

local lastParkourClaim: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(player)
	lastParkourClaim[player] = nil
end)

senseiPrompt.Triggered:Connect(function(player)
	worldNpcRemote:FireClient(player, "Open", {
		kind = "Mission",
		title = "Sensei da Academia",
		subtitle = "MISSÕES RANK D & TREINO",
		param = "Sensei",
		canResetStats = true,
	})
end)

g2Remote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any)
	if typeof(action) ~= "string" then
		return
	end
	if action == "AddProgress" and typeof(arg1) == "string" then
		if arg1 == "G2_ParkourFinish" then
			local now = os.clock()
			if now - (lastParkourClaim[player] or -100) < 15 then
				return
			end
			lastParkourClaim[player] = now
			QuestBridge.ReportObjective(player, "ParkourFinish", 1)
		end
	end
end)
