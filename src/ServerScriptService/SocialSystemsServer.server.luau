--!strict
-- SocialSystemsServer.server.luau
-- Etapa H: Grupo / Party (2–4 jogadores com compartilhamento de XP e drop individual)
-- e Duelo 1v1 Aceito (PvP opcional que funciona mesmo na Aldeia sem matar o oponente).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local EndgameConfig = require(SharedFolder:WaitForChild("EndgameConfig"))
local InventoryConfig = require(SharedFolder:WaitForChild("InventoryConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local InventoryBridge = require(CoreFolder:WaitForChild("InventoryBridge"))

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

type PendingTradeOffer = {
	sender: Player,
	ryoAmount: number,
	consumableId: string?,
	consumableQty: number,
	expiresAt: number,
}

local pendingTradeOffers: { [Player]: PendingTradeOffer } = {}
local lastTradeActionAt: { [Player]: number } = {}

socialRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any, arg3: any)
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
	elseif action == "OfferTrade" then
		local now = os.clock()
		if now - (lastTradeActionAt[player] or -100) < 2.5 then
			socialRemote:FireClient(player, "Notice", { Message = "Aguarde antes de enviar outra proposta de troca.", IsError = true })
			return
		end
		local target = findTargetPlayer(arg1)
		if not target or target == player then
			socialRemote:FireClient(player, "Notice", { Message = "Jogador inválido para troca.", IsError = true })
			return
		end
		local ryoAmt = if typeof(arg2) == "number" and arg2 == arg2 then math.clamp(math.floor(arg2), 0, 50000) else 0
		local consId = if typeof(arg3) == "string" and InventoryConfig.Consumables[arg3] ~= nil then arg3 else nil
		local consQty = if consId then 1 else 0
		if ryoAmt <= 0 and consQty <= 0 then
			socialRemote:FireClient(player, "Notice", { Message = "Informe Ryō ou consumível válido para oferecer.", IsError = true })
			return
		end

		local senderProfile = PlayerDataService.GetProfile(player)
		if not senderProfile then
			return
		end
		if senderProfile.Progression.Ryo < ryoAmt then
			socialRemote:FireClient(player, "Notice", { Message = string.format("Ryō insuficiente (você tem ¥ %d).", senderProfile.Progression.Ryo), IsError = true })
			return
		end
		if consId and (senderProfile.Inventory.Consumables[consId] or 0) < consQty then
			socialRemote:FireClient(player, "Notice", { Message = "Você não possui esse consumível disponível.", IsError = true })
			return
		end

		lastTradeActionAt[player] = now
		pendingTradeOffers[target] = {
			sender = player,
			ryoAmount = ryoAmt,
			consumableId = consId,
			consumableQty = consQty,
			expiresAt = now + 45,
		}
		local summary = if consId and ryoAmt > 0
			then string.format("¥ %d + 1x %s", ryoAmt, InventoryConfig.Consumables[consId].Name)
			elseif consId then string.format("1x %s", InventoryConfig.Consumables[consId].Name)
			else string.format("¥ %d Ryō", ryoAmt)
		socialRemote:FireClient(target, "TradeOffer", {
			senderName = player.DisplayName,
			summary = summary,
		})
		socialRemote:FireClient(player, "Notice", { Message = string.format("Proposta (%s) enviada para %s!", summary, target.DisplayName), IsError = false })
	elseif action == "AcceptTrade" then
		local offer = pendingTradeOffers[player]
		pendingTradeOffers[player] = nil
		if not offer or os.clock() > offer.expiresAt or offer.sender.Parent ~= Players then
			socialRemote:FireClient(player, "Notice", { Message = "Proposta de troca expirada ou jogador saiu.", IsError = true })
			return
		end
		local sender = offer.sender
		local debitedOk, debitMsg = PlayerDataService.MutateProfile(sender, function(p)
			if p.Progression.Ryo < offer.ryoAmount then
				return false, "O remetente não possui mais Ryō suficiente."
			end
			if offer.consumableId and (p.Inventory.Consumables[offer.consumableId] or 0) < offer.consumableQty then
				return false, "O remetente não possui mais o consumível."
			end
			p.Progression.Ryo -= offer.ryoAmount
			if offer.consumableId then
				p.Inventory.Consumables[offer.consumableId] = math.max(0, (p.Inventory.Consumables[offer.consumableId] or 0) - offer.consumableQty)
			end
			return true, "ok"
		end)
		if not debitedOk then
			socialRemote:FireClient(player, "Notice", { Message = debitMsg, IsError = true })
			return
		end

		PlayerDataService.MutateProfile(player, function(p)
			p.Progression.Ryo += offer.ryoAmount
			if offer.consumableId then
				p.Inventory.Consumables[offer.consumableId] = math.min(99, (p.Inventory.Consumables[offer.consumableId] or 0) + offer.consumableQty)
			end
			return true, "ok"
		end)
		if offer.consumableId then
			InventoryBridge.GrantConsumable(player, offer.consumableId, offer.consumableQty)
		end

		socialRemote:FireClient(player, "Notice", { Message = "Troca concluída com " .. sender.DisplayName .. "!", IsError = false })
		socialRemote:FireClient(sender, "Notice", { Message = player.DisplayName .. " aceitou sua proposta de troca!", IsError = false })
	elseif action == "DeclineTrade" then
		local offer = pendingTradeOffers[player]
		pendingTradeOffers[player] = nil
		if offer and offer.sender.Parent == Players then
			socialRemote:FireClient(offer.sender, "Notice", { Message = player.DisplayName .. " recusou a proposta de troca.", IsError = true })
		end
		socialRemote:FireClient(player, "Notice", { Message = "Proposta de troca recusada.", IsError = false })
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	pendingPartyInvites[player] = nil
	pendingDuelChallenges[player] = nil
	pendingTradeOffers[player] = nil
	lastTradeActionAt[player] = nil
	leaveParty(player)
	local duel = activeDuels[player]
	if duel then
		local opponent = if duel.playerA == player then duel.playerB else duel.playerA
		endDuel(duel, opponent, "Desconexão")
	end
end)
