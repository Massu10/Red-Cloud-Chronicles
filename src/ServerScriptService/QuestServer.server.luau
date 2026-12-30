--!strict
-- QuestServer.server.luau
-- Autoridade no servidor para o Sistema de Quests (Aceitar -> Rastrear -> Concluir no NPC).
-- Só contabiliza objetivos específicos (TargetKey) de missões que o jogador realmente aceitou.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local QuestConfig = require(SharedFolder:WaitForChild("QuestConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local QuestBridge = require(CoreFolder:WaitForChild("QuestBridge"))

local questRemote = RemotesRegistry.GetOrCreateRemoteEvent(QuestConfig.RemoteName)

local function replyNotice(player: Player, ok: boolean, message: string)
	questRemote:FireClient(player, "Notice", { Message = message, IsError = not ok })
end

-- Registra o receptor de objetivos reportados por CombatServer, G2Server e ProgressionEndgameServer
QuestBridge.Register(function(player: Player, targetKey: string, amount: number)
	if typeof(targetKey) ~= "string" or targetKey == "" or amount <= 0 then
		return
	end
	local delta = math.max(1, math.floor(amount))
	local completedNow: { string } = {}

	PlayerDataService.MutateProfile(player, function(p)
		local changed = false
		for questId, progress in p.RPG.ActiveQuests do
			local def = QuestConfig.ById[questId]
			if def and def.TargetKey == targetKey and progress < def.Goal then
				local nextVal = math.min(def.Goal, progress + delta)
				p.RPG.ActiveQuests[questId] = nextVal
				changed = true
				if nextVal >= def.Goal then
					table.insert(completedNow, def.Name)
				end
			end
		end
		return changed, ""
	end)

	for _, questName in completedNow do
		questRemote:FireClient(player, "QuestReady", {
			Name = questName,
			Message = string.format("Missão pronta: %s! Volte ao NPC para entregar.", questName),
		})
	end
end)

questRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any)
	if typeof(action) ~= "string" or typeof(arg1) ~= "string" then
		return
	end

	local def = QuestConfig.ById[arg1]
	if not def then
		replyNotice(player, false, "Missão inválida.")
		return
	end

	if action == "AcceptQuest" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.ActiveQuests[def.Id] ~= nil then
				return false, "Você já aceitou esta missão."
			end
			if p.Progression.Level < def.MinLevel then
				return false, string.format("Requer Nível %d para aceitar esta missão.", def.MinLevel)
			end
			local activeCount = 0
			for _ in p.RPG.ActiveQuests do
				activeCount += 1
			end
			if activeCount >= QuestConfig.MaxActiveQuests then
				return false, string.format("Limite de %d missões ativas atingido.", QuestConfig.MaxActiveQuests)
			end
			if not def.Repeatable and table.find(p.RPG.CompletedMissions, def.Id) then
				return false, "Esta missão já foi concluída."
			end
			p.RPG.ActiveQuests[def.Id] = 0
			return true, string.format("Missão aceita: %s (%d/%d)", def.Name, 0, def.Goal)
		end)
		replyNotice(player, ok, msg)

	elseif action == "AbandonQuest" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			if p.RPG.ActiveQuests[def.Id] == nil then
				return false, "Esta missão não está ativa."
			end
			p.RPG.ActiveQuests[def.Id] = nil
			return true, "Missão abandonada: " .. def.Name
		end)
		replyNotice(player, ok, msg)

	elseif action == "TurnInQuest" then
		local ok, msg = PlayerDataService.MutateProfile(player, function(p)
			local progress = p.RPG.ActiveQuests[def.Id]
			if progress == nil then
				return false, "Aceite a missão primeiro."
			end
			if progress < def.Goal then
				return false, string.format("Objetivo incompleto (%d/%d).", progress, def.Goal)
			end
			p.RPG.ActiveQuests[def.Id] = nil
			if not table.find(p.RPG.CompletedMissions, def.Id) then
				table.insert(p.RPG.CompletedMissions, def.Id)
			end
			p.Progression.Ryo += def.Ryo
			return true, string.format("Missão entregue: %s! +%d XP, +¥ %d", def.Name, def.Xp, def.Ryo)
		end)
		if ok then
			PlayerDataService.AddXp(player, def.Xp)
		end
		replyNotice(player, ok, msg)
	end
end)
