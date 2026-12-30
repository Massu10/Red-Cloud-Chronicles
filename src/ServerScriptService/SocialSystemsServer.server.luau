--!strict
-- SocialSystemsServer.server.luau
-- Etapa H: Grupo / Party (2–4 jogadores com compartilhamento de XP e drop individual)
-- e Duelo 1v1 Aceito (PvP opcional que funciona mesmo na Aldeia sem matar o oponente).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local EndgameConfig = require(SharedFolder:WaitForChild("EndgameConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))

local socialRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.SocialRemoteName)
local globalBannerRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.GlobalBannerRemoteName)

--------------------------------------------------------------------------------
-- 1. Party (2–4 jogadores)
--------------------------------------------------------------------------------

type PartyRecord = {
	id: string,
	leader: Player,
	members: { Player },
}

local partiesById: { [string]: PartyRecord } = {}
local playerPartyId: { [Player]: string } = {}
local pendingPartyInvites: { [Player]: { partyId: string, inviterName: string, expiresAt: number } } = {}

local function syncPartyToMembers(party: PartyRecord)
	local memberNames: { string } = {}
	for _, member in party.members do
		if member.Parent == Players then
			table.insert(memberNames, member.DisplayName)
			member:SetAttribute("PartyId", party.id)
		end
	end
	for _, member in party.members do
		if member.Parent == Players then
			socialRemote:FireClient(member, "PartySync", {
				partyId = party.id,
				leaderName = party.leader.DisplayName,
				members = memberNames,
				isLeader = member == party.leader,
			})
		end
	end
end

local function clearPartyStateForPlayer(player: Player)
	playerPartyId[player] = nil
	player:SetAttribute("PartyId", "")
	socialRemote:FireClient(player, "PartySync", {
		partyId = "",
		leaderName = "",
		members = {},
		isLeader = false,
	})
end

local function leaveParty(player: Player)
	local pid = playerPartyId[player]
	if not pid then
		clearPartyStateForPlayer(player)
		return
	end
	local party = partiesById[pid]
	clearPartyStateForPlayer(player)
	if not party then
		return
	end

	local idx = table.find(party.members, player)
	if idx then
		table.remove(party.members, idx)
	end
	if #party.members == 0 then
		partiesById[pid] = nil
		return
	end
	if party.leader == player then
		party.leader = party.members[1]
	end
	syncPartyToMembers(party)
end

--------------------------------------------------------------------------------
-- 2. Duelo 1v1 Aceito
--------------------------------------------------------------------------------

type DuelRecord = {
	playerA: Player,
	playerB: Player,
	startedAt: number,
	conns: { RBXScriptConnection },
}

local activeDuels: { [Player]: DuelRecord } = {}
local pendingDuelChallenges: { [Player]: { challenger: Player, expiresAt: number } } = {}

local function endDuel(duel: DuelRecord, winner: Player?, reason: string)
	for _, conn in duel.conns do
		conn:Disconnect()
	end
	table.clear(duel.conns)

	local pA = duel.playerA
	local pB = duel.playerB
	if activeDuels[pA] == duel then
		activeDuels[pA] = nil
	end
	if activeDuels[pB] == duel then
		activeDuels[pB] = nil
	end

	if pA.Parent == Players then
		pA:SetAttribute("DuelOpponentUserId", 0)
		local hum = pA.Character and pA.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum.Health = hum.MaxHealth
		end
	end
	if pB.Parent == Players then
		pB:SetAttribute("DuelOpponentUserId", 0)
		local hum = pB.Character and pB.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum.Health = hum.MaxHealth
		end
	end

	local msg = if winner
		then string.format("%s venceu o Duelo 1v1! (%s)", winner.DisplayName, reason)
		else "Duelo 1v1 encerrado (" .. reason .. ")"

	if pA.Parent == Players then
		globalBannerRemote:FireClient(pA, { Title = "DUELO 1v1 ENCERRADO", Subtitle = msg, Color = Color3.fromRGB(255, 196, 86) })
	end
	if pB.Parent == Players then
		globalBannerRemote:FireClient(pB, { Title = "DUELO 1v1 ENCERRADO", Subtitle = msg, Color = Color3.fromRGB(255, 196, 86) })
	end
end

local function startDuel(playerA: Player, playerB: Player)
	if activeDuels[playerA] or activeDuels[playerB] then
		return
	end

	local duel: DuelRecord = {
		playerA = playerA,
		playerB = playerB,
		startedAt = os.clock(),
		conns = {},
	}
	activeDuels[playerA] = duel
	activeDuels[playerB] = duel

	playerA:SetAttribute("DuelOpponentUserId", playerB.UserId)
	playerB:SetAttribute("DuelOpponentUserId", playerA.UserId)

	local function watchFighter(fighter: Player, opponent: Player)
		local char = fighter.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum then
			return
		end
		hum.Health = hum.MaxHealth
		table.insert(duel.conns, hum.HealthChanged:Connect(function(hp: number)
			if activeDuels[fighter] ~= duel then
				return
			end
			if hp <= 5 then
				hum.Health = math.max(10, hum.MaxHealth * 0.2)
				endDuel(duel, opponent, "Nocaute")
			end
		end))
		table.insert(duel.conns, hum.Died:Connect(function()
			if activeDuels[fighter] == duel then
				endDuel(duel, opponent, "Derrota")
			end
		end))
	end

	watchFighter(playerA, playerB)
	watchFighter(playerB, playerA)

	local banner = {
		Title = "DUELO 1v1 INICIADO!",
		Subtitle = string.format("%s vs %s — Combate liberado!", playerA.DisplayName, playerB.DisplayName),
		Color = Color3.fromRGB(240, 82, 92),
	}
	globalBannerRemote:FireClient(playerA, banner)
	globalBannerRemote:FireClient(playerB, banner)

	-- Limite de 120s por duelo
	task.delay(120, function()
		if activeDuels[playerA] == duel then
			endDuel(duel, nil, "Tempo esgotado")
		end
	end)
end

--------------------------------------------------------------------------------
-- Handlers de Rede
--------------------------------------------------------------------------------

local function findTargetPlayer(nameOrId: any): Player?
	if typeof(nameOrId) == "number" then
		return Players:GetPlayerByUserId(nameOrId)
	elseif typeof(nameOrId) == "string" then
		local lower = string.lower(nameOrId)
		for _, p in Players:GetPlayers() do
			if string.lower(p.Name) == lower or string.lower(p.DisplayName) == lower then
				return p
			end
		end
	end
	return nil
end

socialRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any)
	if typeof(action) ~= "string" then
		return
	end

	if action == "RequestSync" then
		local pid = playerPartyId[player]
		if pid and partiesById[pid] then
			syncPartyToMembers(partiesById[pid])
		else
			clearPartyStateForPlayer(player)
		end
		return
	elseif action == "CreateParty" then
		if playerPartyId[player] then
			socialRemote:FireClient(player, "Notice", { Message = "Você já está em um grupo.", IsError = true })
			return
		end
		local pid = HttpService:GenerateGUID(false)
		local party: PartyRecord = { id = pid, leader = player, members = { player } }
		partiesById[pid] = party
		playerPartyId[player] = pid
		syncPartyToMembers(party)
		socialRemote:FireClient(player, "Notice", { Message = "Grupo Shinobi criado (até 4 jogadores)!", IsError = false })
	elseif action == "InviteParty" then
		local target = findTargetPlayer(arg1)
		if not target or target == player then
			socialRemote:FireClient(player, "Notice", { Message = "Jogador não encontrado.", IsError = true })
			return
		end
		local pid = playerPartyId[player]
		if not pid or not partiesById[pid] then
			pid = HttpService:GenerateGUID(false)
			local created: PartyRecord = { id = pid, leader = player, members = { player } }
			partiesById[pid] = created
			playerPartyId[player] = pid
			syncPartyToMembers(created)
		end
		local party = partiesById[pid]
		if #party.members >= EndgameConfig.PartyMaxMembers then
			socialRemote:FireClient(player, "Notice", { Message = "Grupo cheio (máx. 4).", IsError = true })
			return
		end
		if playerPartyId[target] then
			socialRemote:FireClient(player, "Notice", { Message = target.DisplayName .. " já está em outro grupo.", IsError = true })
			return
		end
		pendingPartyInvites[target] = {
			partyId = pid,
			inviterName = player.DisplayName,
			expiresAt = os.clock() + 30,
		}
		socialRemote:FireClient(target, "PartyInvite", { inviterName = player.DisplayName })
		socialRemote:FireClient(player, "Notice", { Message = "Convite enviado para " .. target.DisplayName, IsError = false })
	elseif action == "AcceptParty" then
		local invite = pendingPartyInvites[player]
		pendingPartyInvites[player] = nil
		if not invite or os.clock() > invite.expiresAt then
			socialRemote:FireClient(player, "Notice", { Message = "Convite expirado.", IsError = true })
			return
		end
		local party = partiesById[invite.partyId]
		if not party or #party.members >= EndgameConfig.PartyMaxMembers then
			socialRemote:FireClient(player, "Notice", { Message = "Grupo indisponível ou cheio.", IsError = true })
			return
		end
		if playerPartyId[player] then
			leaveParty(player)
		end
		table.insert(party.members, player)
		playerPartyId[player] = party.id
		syncPartyToMembers(party)
		socialRemote:FireClient(player, "Notice", { Message = "Você entrou no grupo de " .. party.leader.DisplayName .. "!", IsError = false })
	elseif action == "LeaveParty" then
		leaveParty(player)
		socialRemote:FireClient(player, "Notice", { Message = "Você saiu do grupo.", IsError = false })
	elseif action == "ChallengeDuel" then
		local target = findTargetPlayer(arg1)
		if not target or target == player then
			socialRemote:FireClient(player, "Notice", { Message = "Jogador inválido para duelo.", IsError = true })
			return
		end
		if activeDuels[player] or activeDuels[target] then
			socialRemote:FireClient(player, "Notice", { Message = "Um dos jogadores já está em duelo.", IsError = true })
			return
		end
		pendingDuelChallenges[target] = {
			challenger = player,
			expiresAt = os.clock() + 25,
		}
		socialRemote:FireClient(target, "DuelChallenge", { challengerName = player.DisplayName })
		socialRemote:FireClient(player, "Notice", { Message = "Desafio de Duelo 1v1 enviado para " .. target.DisplayName, IsError = false })
	elseif action == "AcceptDuel" then
		local challenge = pendingDuelChallenges[player]
		pendingDuelChallenges[player] = nil
		if not challenge or os.clock() > challenge.expiresAt or challenge.challenger.Parent ~= Players then
			socialRemote:FireClient(player, "Notice", { Message = "Desafio de duelo expirado.", IsError = true })
			return
		end
		startDuel(challenge.challenger, player)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	pendingPartyInvites[player] = nil
	pendingDuelChallenges[player] = nil
	leaveParty(player)
	local duel = activeDuels[player]
	if duel then
		local opponent = if duel.playerA == player then duel.playerB else duel.playerA
		endDuel(duel, opponent, "Desconexão")
	end
end)
