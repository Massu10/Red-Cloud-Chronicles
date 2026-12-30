--!strict
-- WorldBossService.luau
-- Serviço autoritativo de Bosses de Endgame no mundo aberto:
-- Spawns, Fases Multi-Estágio (60% Clones / 25% Overdrive), DropTable + Pity + Party Loot.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local EndgameConfig = require(SharedFolder:WaitForChild("EndgameConfig"))
local BossAndEnemyConfig = require(SharedFolder:WaitForChild("BossAndEnemyConfig"))
local InventoryConfig = require(SharedFolder:WaitForChild("InventoryConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local InventoryBridge = require(CoreFolder:WaitForChild("InventoryBridge"))
local QuestBridge = require(CoreFolder:WaitForChild("QuestBridge"))
local ShinobiNpcFactory = require(CoreFolder:WaitForChild("ShinobiNpcFactory"))

local endgameRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.EndgameRemoteName)
local globalBannerRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.GlobalBannerRemoteName)

local rng = Random.new()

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
	phase: number,
	summons: { ShinobiNpcFactory.BuiltShinobiNpc },
	lastMeleeAt: number,
	lastSkillAt: number,
	lastRangedAt: number,
	stepCount: number,
}

local WorldBossService = {}
local bossRecords: { BossRecord } = {}
local started = false

local function replyNotice(player: Player, ok: boolean, message: string)
	endgameRemote:FireClient(player, "Notice", { Message = message, IsError = not ok })
end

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

	for _, drop in bossCfg.Drops do
		local pityCount = if drop.PityKey then (profile.RPG.PityCounters[drop.PityKey] or 0) else 0
		local forcedByPity = drop.PityThreshold ~= nil and (pityCount + 1 >= drop.PityThreshold)
		local won = forcedByPity or (rng:NextNumber() <= drop.Chance)

		if won then
			if drop.PityKey then
				PlayerDataService.IncrementPity(player, drop.PityKey, true)
			end
			if InventoryConfig.Equipables[drop.ItemId] then
				InventoryBridge.GrantEquipable(player, drop.ItemId)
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
	record.phase = 1
	record.summons = {}

	npc.humanoid.Died:Connect(function()
		local deathPos = npc.root.Position
		for _, cloneNpc in record.summons do
			if cloneNpc.model.Parent then
				cloneNpc.model:Destroy()
			end
		end
		record.summons = {}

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
			QuestBridge.ReportObjective(p, "Enemy_Endgame", 1)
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

function WorldBossService.Start()
	if started then
		return
	end
	started = true

	for _, bossCfg in EndgameConfig.Bosses do
		local rec: BossRecord = {
			cfg = bossCfg,
			archetype = resolveBossArchetype(bossCfg.Id),
			npc = nil,
			generation = 0,
			phase = 1,
			summons = {},
			lastMeleeAt = 0,
			lastSkillAt = 0,
			lastRangedAt = 0,
			stepCount = 0,
		}
		table.insert(bossRecords, rec)
		task.spawn(spawnBoss, rec)
	end

	local phaseCfg = BossAndEnemyConfig.BossPhaseThresholds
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

				local hpPct = hum.Health / math.max(1, hum.MaxHealth)
				if rec.phase == 1 and hpPct <= phaseCfg.Phase2HpPct then
					rec.phase = 2
					hum.WalkSpeed = cfg.WalkSpeed * phaseCfg.Phase2SpeedMult
					ShinobiNpcFactory.FlashTelegraph(npc, cfg.AccentColor, 1.0)
					for _, p in Players:GetPlayers() do
						local pr = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
						if pr and pr:IsA("BasePart") and (pr.Position - root.Position).Magnitude <= 95 then
							replyNotice(p, false, string.format("[FASE 2] %s despertou seu poder e invocou %d clones!", cfg.Name, phaseCfg.Phase2CloneCount))
						end
					end
					for cIdx = 1, phaseCfg.Phase2CloneCount do
						local offset = Vector3.new((if cIdx == 1 then -10 else 10), 1.5, 6)
						local cloneNpc = ShinobiNpcFactory.CreateShinobiModel({
							Name = cfg.Id .. "_Clone_" .. tostring(cIdx),
							DisplayName = "Clone de " .. cfg.Name,
							Subtitle = "CLONE DE FASE 2 • DISSIPA AO ABATER",
							Archetype = "Nukenin",
							Level = cfg.Level,
							MaxHealth = math.round(cfg.MaxHealth * 0.14),
							WalkSpeed = cfg.WalkSpeed * 1.05,
							Scale = 1.0,
							TorsoColor = cfg.TorsoColor,
							SkinColor = Color3.fromRGB(210, 178, 146),
							LegColor = Color3.fromRGB(26, 26, 36),
							AccentColor = cfg.AccentColor,
							SpawnPosition = root.Position + offset,
						}, bossFolder)
						CollectionService:AddTag(cloneNpc.model, "G2Enemy")
						table.insert(rec.summons, cloneNpc)
						task.delay(35, function()
							if cloneNpc.model.Parent then
								cloneNpc.model:Destroy()
							end
						end)
					end
				elseif rec.phase == 2 and hpPct <= phaseCfg.Phase3HpPct then
					rec.phase = 3
					hum.WalkSpeed = cfg.WalkSpeed * phaseCfg.Phase3SpeedMult
					ShinobiNpcFactory.FlashTelegraph(npc, Color3.fromRGB(255, 76, 48), 1.1)
					for _, p in Players:GetPlayers() do
						local pr = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
						if pr and pr:IsA("BasePart") and (pr.Position - root.Position).Magnitude <= 95 then
							replyNotice(p, false, string.format("[FASE FINAL] %s entrou em Overdrive Crítico! Prepare o Parry (RMB)!", cfg.Name))
						end
					end
				end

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

				for sIdx = #rec.summons, 1, -1 do
					local cloneNpc = rec.summons[sIdx]
					if not cloneNpc.model.Parent or cloneNpc.humanoid.Health <= 0 then
						table.remove(rec.summons, sIdx)
					else
						ShinobiNpcFactory.UpdateLocomotionPose(cloneNpc, now)
						local cDist = (targetRoot.Position - cloneNpc.root.Position).Magnitude
						if cDist <= 7.5 then
							if now >= cloneNpc.busyUntil then
								ShinobiNpcFactory.ExecuteSkill(cloneNpc, targetRoot, targetHum, "LightCombo", math.round(cfg.BaseDamage * 0.55))
							end
						else
							cloneNpc.humanoid:MoveTo(targetRoot.Position)
						end
					end
				end

				local meleeCd = if rec.phase == 3 then 1.25 elseif rec.phase == 2 then 1.40 else 1.55
				local skillCd = if rec.phase == 3 then 3.6 elseif rec.phase == 2 then 4.4 else 5.2

				if bestDist <= 9.0 then
					if now - rec.lastMeleeAt >= meleeCd then
						rec.lastMeleeAt = now
						rec.stepCount = (rec.stepCount % 3) + 1
						if rec.stepCount == 3 then
							ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "HeavyStrike", cfg.BaseDamage)
						elseif rec.stepCount == 2 and (now - rec.lastSkillAt >= skillCd) then
							rec.lastSkillAt = now
							ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "PulseAoE", cfg.BaseDamage)
						else
							ShinobiNpcFactory.ExecuteSkill(npc, targetRoot, targetHum, "LightCombo", cfg.BaseDamage)
						end
					end
				else
					hum:MoveTo(targetRoot.Position)
					if bestDist >= 12 and bestDist <= 48 and (now - rec.lastSkillAt >= skillCd) then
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
end

return WorldBossService
