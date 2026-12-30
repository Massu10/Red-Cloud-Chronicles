--!strict
-- PlayerDataService.luau
-- Serviço de aplicação / cache em sessão (Hexagonal) para perfis dos jogadores.
-- Mantém cache em RAM para leitura instantânea, Auto-Save periódico, BindToClose seguro
-- e sincroniza atributos leves no Player para a HUD.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local ProfileSchema = require(SharedFolder:WaitForChild("ProfileSchema"))

local CoreFolder = script.Parent
local PlayerDataRepository = require(CoreFolder:WaitForChild("PlayerDataRepository"))

export type PlayerProfile = ProfileSchema.PlayerProfile
export type ProfileLoadedCallback = (player: Player, profile: PlayerProfile) -> ()

type SessionState = {
	profile: PlayerProfile,
	dirty: boolean,
	lastPlayTimeFlush: number,
	isSaving: boolean,
	pendingSaveAfterCurrent: boolean,
	pendingReleaseAfterCurrent: boolean,
	released: boolean,
	isTemporaryFallback: boolean,
}

type WaiterEntry = {
	thread: thread,
	cancelled: boolean,
	timedOut: boolean,
}

local AUTO_SAVE_INTERVAL_SECONDS = 120
local DEFAULT_WAIT_TIMEOUT_SECONDS = 10
local SHUTDOWN_TIMEOUT_PROD_SECONDS = 25
local SHUTDOWN_TIMEOUT_STUDIO_SECONDS = 3

local initialized = false
local isShuttingDown = false
local activeSaves = 0

local sessionStates: { [Player]: SessionState } = {}
local loadingPlayers: { [Player]: boolean } = {}
local leavingPlayers: { [Player]: boolean } = {}
local profileWaiters: { [Player]: { WaiterEntry } } = {}
local profileLoadedCallbacks: { ProfileLoadedCallback } = {}

local PlayerDataService = {}

--------------------------------------------------------------------------------
-- Helpers internos: atributos, tempo de jogo e waiters
--------------------------------------------------------------------------------

local function syncPlayerAttributes(player: Player, profile: PlayerProfile)
	local prog = profile.Progression
	player:SetAttribute("ProfileLoaded", true)
	player:SetAttribute("Level", prog.Level)
	player:SetAttribute("XP", prog.XP)
	player:SetAttribute("MaxXP", ProfileSchema.GetXpForNextLevel(prog.Level))
	player:SetAttribute("Ryo", prog.Ryo)
	player:SetAttribute("ShinobiRank", prog.Rank)
	player:SetAttribute("Clan", prog.Clan)
	player:SetAttribute("Element", prog.Element)
	player:SetAttribute("StarterClass", prog.StarterClass)
	player:SetAttribute("SelectedClass", prog.StarterClass)
	local G1ConfigMod = SharedFolder:FindFirstChild("G1Config")
	if G1ConfigMod and G1ConfigMod:IsA("ModuleScript") then
		local okCfg, g1Cfg = pcall(require, G1ConfigMod)
		if okCfg and typeof(g1Cfg) == "table" and typeof(g1Cfg.Classes) == "table" then
			local cls = g1Cfg.Classes[prog.StarterClass]
			player:SetAttribute("ClassPassiva", if cls then cls.Passive else "")
		end
	end
	player:SetAttribute("StatPoints", prog.StatPoints)
	local stats = profile.RPG.Stats
	player:SetAttribute("Ninjutsu", stats.Ninjutsu)
	player:SetAttribute("Taijutsu", stats.Taijutsu)
	player:SetAttribute("Vitalidade", stats.Vitalidade)
	player:SetAttribute("Agilidade", stats.Agilidade)
	player:SetAttribute("ChakraAttribute", stats.Chakra)
	local bonusVit = tonumber(player:GetAttribute("EquipmentBonusVitalidade")) or 0
	local bonusCha = tonumber(player:GetAttribute("EquipmentBonusChakra")) or 0
	local bonusAgi = tonumber(player:GetAttribute("EquipmentBonusAgilidade")) or 0
	player:SetAttribute("MaxHealthRPG", 100 + (stats.Vitalidade + bonusVit) * 8)
	player:SetAttribute("MaxChakraRPG", 100 + (stats.Chakra + bonusCha) * 5)
	player:SetAttribute("MaxStaminaRPG", 100 + (stats.Agilidade + bonusAgi) * 3)
	for key, value in profile.RPG.Mastery do
		if typeof(key) == "string" and typeof(value) == "number" then
			player:SetAttribute("Mastery_" .. key, value)
		end
	end
	for key, value in profile.RPG.MissionProgress do
		if typeof(key) == "string" and typeof(value) == "number" then
			player:SetAttribute("Mission_" .. key, value)
		end
	end
	local okUnlocked, unlockedJson = pcall(HttpService.JSONEncode, HttpService, prog.UnlockedElements)
	if okUnlocked then
		player:SetAttribute("UnlockedElementsJson", unlockedJson)
	end

	-- Sincroniza campos das Etapas H, I e J para a UI
	local rpg = profile.RPG
	player:SetAttribute("ChuninUnlocked", rpg.ChuninUnlocked == true)
	player:SetAttribute("JoninUnlocked", rpg.JoninUnlocked == true)
	player:SetAttribute("AnbuUnlocked", rpg.AnbuUnlocked == true)
	player:SetAttribute("Tier4Unlocked", rpg.Tier4Unlocked == true)
	player:SetAttribute("LineageStage", rpg.LineageStage or 0)
	player:SetAttribute("ActiveGenetic", rpg.ActiveGenetic or "None")
	player:SetAttribute("EquippedTrunfo", rpg.EquippedTrunfo or "Nenhum")
	player:SetAttribute("EquippedTitle", rpg.EquippedTitle or "Nenhum")
	player:SetAttribute("EquippedBijuu", rpg.EquippedBijuu or "Nenhuma")
	local okTitles, titlesJson = pcall(HttpService.JSONEncode, HttpService, rpg.Titles)
	if okTitles then
		player:SetAttribute("TitlesJson", titlesJson)
	end
	local okTrunfos, trunfosJson = pcall(HttpService.JSONEncode, HttpService, rpg.UnlockedTrunfos)
	if okTrunfos then
		player:SetAttribute("UnlockedTrunfosJson", trunfosJson)
	end
	local okBijuus, bijuusJson = pcall(HttpService.JSONEncode, HttpService, rpg.UnlockedBijuus)
	if okBijuus then
		player:SetAttribute("UnlockedBijuusJson", bijuusJson)
	end
	local okUpgrades, upgradesJson = pcall(HttpService.JSONEncode, HttpService, rpg.EquipUpgrades)
	if okUpgrades then
		player:SetAttribute("EquipUpgradesJson", upgradesJson)
	end
	local okBossItems, bossItemsJson = pcall(HttpService.JSONEncode, HttpService, rpg.BossItems)
	if okBossItems then
		player:SetAttribute("BossItemsJson", bossItemsJson)
	end
	local okPity, pityJson = pcall(HttpService.JSONEncode, HttpService, rpg.PityCounters)
	if okPity then
		player:SetAttribute("PityCountersJson", pityJson)
	end
	local okActiveQuests, activeQuestsJson = pcall(HttpService.JSONEncode, HttpService, rpg.ActiveQuests)
	if okActiveQuests then
		player:SetAttribute("ActiveQuestsJson", activeQuestsJson)
	end
end

local function flushPlayTime(state: SessionState)
	local now = os.clock()
	local elapsed = math.max(0, now - state.lastPlayTimeFlush)
	state.lastPlayTimeFlush = now
	if elapsed > 0 then
		state.profile.Meta.TotalPlayTime += elapsed
		state.profile.Meta.UpdatedAt = os.time()
		state.dirty = true
	end
end

local function resolveWaiters(player: Player, profile: PlayerProfile?)
	local list = profileWaiters[player]
	if not list then
		return
	end
	profileWaiters[player] = nil
	for _, entry in list do
		if not entry.cancelled then
			entry.cancelled = true
			if coroutine.status(entry.thread) == "suspended" then
				task.spawn(entry.thread, profile)
			end
		end
	end
end

local function notifyProfileLoaded(player: Player, profile: PlayerProfile)
	local snapshot = table.clone(profileLoadedCallbacks)
	for _, callback in snapshot do
		task.spawn(function()
			local ok, err = pcall(callback, player, profile)
			if not ok then
				warn(string.format("[PlayerDataService] Erro em listener OnProfileLoaded: %s", tostring(err)))
			end
		end)
	end
end

--------------------------------------------------------------------------------
-- Persistência segura com serialização por jogador
--------------------------------------------------------------------------------

local function saveSessionAsync(player: Player, state: SessionState, releaseLock: boolean): boolean
	-- Evita sobrescrever dados reais do DataStore se a sessão atual estiver em modo temporário pós-falha
	if state.isTemporaryFallback then
		if releaseLock then
			state.released = true
		end
		return false
	end

	if state.released then
		return true
	end

	if state.isSaving then
		state.pendingSaveAfterCurrent = true
		if releaseLock then
			state.pendingReleaseAfterCurrent = true
		end
		while state.isSaving do
			task.wait(0.05)
		end
		if state.released then
			return true
		end
		if not state.pendingSaveAfterCurrent and not (releaseLock and not state.released) then
			return true
		end
	end

	activeSaves += 1
	state.isSaving = true
	local overallOk = true

	repeat
		local shouldRelease = releaseLock or state.pendingReleaseAfterCurrent
		state.pendingSaveAfterCurrent = false
		state.pendingReleaseAfterCurrent = false

		flushPlayTime(state)
		local snapshot = ProfileSchema.CloneProfile(state.profile)
		local hadDirty = state.dirty
		state.dirty = false

		local ok, err = PlayerDataRepository.SaveAsync(player.UserId, snapshot, shouldRelease)
		if ok then
			if shouldRelease then
				state.released = true
			end
		else
			overallOk = false
			if hadDirty then
				state.dirty = true
			end
			warn(string.format(
				"[PlayerDataService] Falha ao salvar perfil de %s (%d): %s",
				player.Name,
				player.UserId,
				tostring(err)
			))
			if err == "SessionLockLost" then
				state.released = true
				break
			end
		end
	until not state.pendingSaveAfterCurrent or state.released

	state.isSaving = false
	activeSaves = math.max(0, activeSaves - 1)

	return overallOk
end

--------------------------------------------------------------------------------
-- Ciclo de vida do jogador
--------------------------------------------------------------------------------

local function loadPlayerProfile(player: Player)
	if sessionStates[player] or loadingPlayers[player] or leavingPlayers[player] then
		return
	end
	loadingPlayers[player] = true
	player:SetAttribute("ProfileLoaded", false)

	local ok, data, err = PlayerDataRepository.LoadAsync(player.UserId)
	loadingPlayers[player] = nil

	-- Se o jogador saiu durante o LoadAsync, libera o lock imediatamente sem perder dados
	if leavingPlayers[player] or player.Parent ~= Players then
		if ok and data then
			task.spawn(function()
				activeSaves += 1
				PlayerDataRepository.SaveAsync(player.UserId, data, true)
				activeSaves = math.max(0, activeSaves - 1)
			end)
		end
		resolveWaiters(player, nil)
		leavingPlayers[player] = nil
		return
	end

	local profile: PlayerProfile
	local isTempFallback = false
	if ok and data then
		profile = ProfileSchema.MigrateAndSanitize(data)
	else
		-- Falha real de leitura ou lock ativo: usa perfil temporário somente em RAM para não apagar dados salvos
		isTempFallback = true
		profile = ProfileSchema.CreateDefaultProfile()
		warn(string.format(
			"[PlayerDataService] Não foi possível carregar perfil de %s (%d): %s. Usando perfil temporário protegido (não sobrescreverá o DataStore).",
			player.Name,
			player.UserId,
			tostring(err)
		))
	end

	local state: SessionState = {
		profile = profile,
		dirty = false,
		lastPlayTimeFlush = os.clock(),
		isSaving = false,
		pendingSaveAfterCurrent = false,
		pendingReleaseAfterCurrent = false,
		released = false,
		isTemporaryFallback = isTempFallback,
	}

	sessionStates[player] = state
	syncPlayerAttributes(player, profile)
	resolveWaiters(player, profile)
	notifyProfileLoaded(player, profile)
end

local function onPlayerAdded(player: Player)
	leavingPlayers[player] = nil
	task.spawn(loadPlayerProfile, player)
end

local function onPlayerRemoving(player: Player)
	leavingPlayers[player] = true
	resolveWaiters(player, nil)

	local state = sessionStates[player]
	if not state then
		if not loadingPlayers[player] then
			leavingPlayers[player] = nil
		end
		return
	end

	saveSessionAsync(player, state, true)
	sessionStates[player] = nil
	loadingPlayers[player] = nil
	leavingPlayers[player] = nil
end

local function startAutoSaveLoop()
	task.spawn(function()
		while not isShuttingDown do
			task.wait(AUTO_SAVE_INTERVAL_SECONDS)
			if isShuttingDown then
				break
			end
			for player, state in sessionStates do
				if not state.released and not state.isTemporaryFallback and not state.isSaving and state.dirty then
					task.spawn(saveSessionAsync, player, state, false)
				end
			end
		end
	end)
end

local function bindToCloseHandler()
	isShuttingDown = true
	local timeout = if RunService:IsStudio()
		then SHUTDOWN_TIMEOUT_STUDIO_SECONDS
		else SHUTDOWN_TIMEOUT_PROD_SECONDS
	local deadline = os.clock() + timeout

	local remaining = 0
	for player, state in sessionStates do
		if not state.released and not state.isTemporaryFallback then
			remaining += 1
			task.spawn(function()
				saveSessionAsync(player, state, true)
				remaining = math.max(0, remaining - 1)
			end)
		end
	end

	while (remaining > 0 or activeSaves > 0) and os.clock() < deadline do
		task.wait(0.05)
	end
end

--------------------------------------------------------------------------------
-- API Pública
--------------------------------------------------------------------------------

function PlayerDataService.Init()
	if initialized then
		return
	end
	initialized = true

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	startAutoSaveLoop()
	game:BindToClose(bindToCloseHandler)
end

function PlayerDataService.GetProfile(player: Player): PlayerProfile?
	local state = sessionStates[player]
	if not state then
		return nil
	end
	return state.profile
end

function PlayerDataService.WaitForProfile(player: Player, timeout: number?): PlayerProfile?
	local existing = sessionStates[player]
	if existing then
		return existing.profile
	end
	if leavingPlayers[player] or player.Parent ~= Players then
		return nil
	end

	local maxWait = timeout or DEFAULT_WAIT_TIMEOUT_SECONDS
	local currentThread = coroutine.running()
	local entry: WaiterEntry = {
		thread = currentThread,
		cancelled = false,
		timedOut = false,
	}

	local list = profileWaiters[player]
	if not list then
		list = {}
		profileWaiters[player] = list
	end
	table.insert(list, entry)

	local timeoutTask = task.delay(maxWait, function()
		if entry.cancelled then
			return
		end
		entry.cancelled = true
		entry.timedOut = true
		local waiters = profileWaiters[player]
		if waiters then
			local idx = table.find(waiters, entry)
			if idx then
				table.remove(waiters, idx)
			end
			if #waiters == 0 then
				profileWaiters[player] = nil
			end
		end
		if coroutine.status(currentThread) == "suspended" then
			task.spawn(currentThread, nil)
		end
	end)

	local profile = coroutine.yield() :: PlayerProfile?
	if not entry.timedOut then
		entry.cancelled = true
		pcall(task.cancel, timeoutTask)
	end
	return profile
end

function PlayerDataService.OnProfileLoaded(callback: ProfileLoadedCallback): () -> ()
	table.insert(profileLoadedCallbacks, callback)

	-- Evita condição de corrida caso algum jogador já tenha carregado antes do registro
	for player, state in sessionStates do
		task.spawn(function()
			local ok, err = pcall(callback, player, state.profile)
			if not ok then
				warn(string.format("[PlayerDataService] Erro em listener OnProfileLoaded: %s", tostring(err)))
			end
		end)
	end

	return function()
		local idx = table.find(profileLoadedCallbacks, callback)
		if idx then
			table.remove(profileLoadedCallbacks, idx)
		end
	end
end

function PlayerDataService.SetCustomization(player: Player, customization: any): boolean
	local state = sessionStates[player]
	if not state or state.released then
		return false
	end

	state.profile.Customization = ProfileSchema.SanitizeCustomization(customization)
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	return true
end

function PlayerDataService.AddXp(player: Player, amount: number): (number, number, boolean)
	local state = sessionStates[player]
	if not state or state.released then
		return 0, 0, false
	end
	if typeof(amount) ~= "number" or amount ~= amount or math.abs(amount) == math.huge or amount <= 0 then
		local prog = state.profile.Progression
		return prog.Level, prog.XP, false
	end

	local prog = state.profile.Progression
	if prog.Level >= ProfileSchema.MAX_LEVEL then
		prog.XP = math.min(prog.XP, 0)
		state.profile.Meta.UpdatedAt = os.time()
		state.dirty = true
		syncPlayerAttributes(player, state.profile)
		return prog.Level, prog.XP, false
	end
	local delta = math.floor(amount)
	if delta <= 0 then
		return prog.Level, prog.XP, false
	end

	prog.XP += delta
	local leveledUp = false
	while true do
		if prog.Level >= 300 then
			prog.XP = 0
			break
		end
		local needed = ProfileSchema.GetXpForNextLevel(prog.Level)
		if prog.XP < needed then
			break
		end
		prog.XP -= needed
		prog.Level += 1
		prog.StatPoints += 1
		leveledUp = true
	end

	prog.Rank = ProfileSchema.GetRankForLevel(prog.Level)
	prog.ShinobiRank = prog.Rank
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)

	return prog.Level, prog.XP, leveledUp
end

function PlayerDataService.AddRyo(player: Player, amount: number): number
	local state = sessionStates[player]
	if not state or state.released then
		return 0
	end
	if typeof(amount) ~= "number" or amount ~= amount or math.abs(amount) == math.huge then
		return state.profile.Progression.Ryo
	end

	local prog = state.profile.Progression
	local delta = math.round(amount)
	prog.Ryo = math.max(0, prog.Ryo + delta)
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)

	return prog.Ryo
end

function PlayerDataService.IncrementDummiesDefeated(player: Player): number
	local state = sessionStates[player]
	if not state or state.released then
		return 0
	end

	local combat = state.profile.Combat
	combat.DummiesDefeated += 1
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	return combat.DummiesDefeated
end

function PlayerDataService.AllocateStat(player: Player, statName: string): (boolean, number)
	local state = sessionStates[player]
	if not state or state.released then
		return false, 0
	end
	local valid = statName == "Ninjutsu" or statName == "Taijutsu" or statName == "Chakra"
		or statName == "Agilidade" or statName == "Vitalidade"
	if not valid or state.profile.Progression.StatPoints <= 0 then
		return false, state.profile.Progression.StatPoints
	end
	state.profile.Progression.StatPoints -= 1
	state.profile.RPG.Stats[statName] += 1
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return true, state.profile.Progression.StatPoints
end

function PlayerDataService.ResetStats(player: Player): boolean
	local state = sessionStates[player]
	if not state or state.released then
		return false
	end
	local stats = state.profile.RPG.Stats
	local spent = (stats.Ninjutsu - 5) + (stats.Taijutsu - 5) + (stats.Chakra - 5)
		+ (stats.Agilidade - 5) + (stats.Vitalidade - 5)
	stats.Ninjutsu = 5
	stats.Taijutsu = 5
	stats.Chakra = 5
	stats.Agilidade = 5
	stats.Vitalidade = 5
	state.profile.Progression.StatPoints += math.max(0, spent)
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return true
end

function PlayerDataService.SetStarterClass(player: Player, classId: string): (boolean, string)
	local state = sessionStates[player]
	if not state or state.released then
		return false, "Perfil indisponível"
	end
	if state.profile.Progression.Level < 5 then
		return false, "Promova-se a Genin primeiro (Nv. 5)"
	end
	local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
	local G1Config = require(SharedFolder:WaitForChild("G1Config"))
	local classCfg = G1Config.Classes[classId]
	if not classCfg then
		return false, "Especialização inválida"
	end
	if state.profile.Progression.StarterClass ~= "Nenhuma" then
		return false, "Especialização já escolhida"
	end

	state.profile.Progression.StarterClass = classId
	state.profile.Progression.ShinobiRank = "Genin"
	state.profile.Progression.Rank = "Genin"
	if classCfg.BonusStat == "Taijutsu" then
		state.profile.RPG.Stats.Taijutsu += classCfg.BonusAmount
	elseif classCfg.BonusStat == "Ninjutsu" then
		state.profile.RPG.Stats.Ninjutsu += classCfg.BonusAmount
	elseif classCfg.BonusStat == "Agilidade" then
		state.profile.RPG.Stats.Agilidade += classCfg.BonusAmount
	end
	state.profile.Progression.StatPoints += 1
	if not table.find(state.profile.RPG.Titles, "Genin da Folha") then
		table.insert(state.profile.RPG.Titles, "Genin da Folha")
	end
	state.profile.Progression.Ryo += 50
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	player:SetAttribute("SelectedClass", classId)
	player:SetAttribute("ClassPassiva", classCfg.Passive)
	return true, classCfg.InitialItem
end

function PlayerDataService.UnlockElement(player: Player, elementId: string): (boolean, string)
	local state = sessionStates[player]
	if not state or state.released then
		return false, "Perfil indisponível"
	end
	local level = state.profile.Progression.Level
	local maxSlots = if state.profile.RPG.ChuninUnlocked then 2 else 1
	if level < 15 then
		return false, "Exame disponível a partir do Nv. 15"
	end
	if #state.profile.Progression.UnlockedElements >= maxSlots then
		return false, if maxSlots == 1
			then "1º Slot de Elemento já desbloqueado (Exame Chūnin no Nv. 60 libera o 2º)"
			else "Slots elementais base já desbloqueados"
	end
	local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
	local G1Config = require(SharedFolder:WaitForChild("G1Config"))
	local valid = false
	for _, id in G1Config.ElementOrder do
		if id == elementId then
			valid = true
			break
		end
	end
	if not valid then
		return false, "Afinidade inválida"
	end
	for _, id in state.profile.Progression.UnlockedElements do
		if id == elementId then
			return false, "Elemento já desbloqueado"
		end
	end
	table.insert(state.profile.Progression.UnlockedElements, elementId)
	state.profile.Progression.Element = elementId
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return true, elementId
end

function PlayerDataService.AddMastery(player: Player, skillId: string, amount: number): (number, number)
	local state = sessionStates[player]
	if not state or state.released then
		return 0, 0
	end
	if typeof(skillId) ~= "string" or skillId == "" or typeof(amount) ~= "number" or amount <= 0 then
		return 0, 0
	end
	local mastery = state.profile.RPG.Mastery
	local current = mastery[skillId] or 0
	local added = math.clamp(math.floor(amount), 1, 100)
	local updated = math.min(5000, current + added)
	mastery[skillId] = updated
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
	local G1Config = require(SharedFolder:WaitForChild("G1Config"))
	local level = G1Config.GetMasteryLevel(updated)
	player:SetAttribute("Mastery_" .. skillId, updated)
	syncPlayerAttributes(player, state.profile)
	return updated, level
end

function PlayerDataService.GetMasteryLevel(player: Player, skillId: string): number
	local state = sessionStates[player]
	if not state then
		return 0
	end
	local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
	local G1Config = require(SharedFolder:WaitForChild("G1Config"))
	return G1Config.GetMasteryLevel(state.profile.RPG.Mastery[skillId] or 0)
end

function PlayerDataService.SetInventory(player: Player, owned: any, equipped: any, consumables: any): boolean
	local state = sessionStates[player]
	if not state or state.released then
		return false
	end

	local ownedMap: { [string]: boolean } = {}
	if typeof(owned) == "table" then
		for key, value in owned do
			if typeof(key) == "string" and value == true then
				ownedMap[key] = true
			end
		end
	end

	local equippedMap: { [string]: string } = {}
	if typeof(equipped) == "table" then
		for key, value in equipped do
			if typeof(key) == "string" and typeof(value) == "string" and value ~= "" then
				equippedMap[key] = value
			end
		end
	end

	local consumableMap: { [string]: number } = {}
	if typeof(consumables) == "table" then
		for key, value in consumables do
			if typeof(key) == "string" and typeof(value) == "number" and value == value then
				consumableMap[key] = math.clamp(math.floor(value), 0, 1000)
			end
		end
	end

	state.profile.Inventory.OwnedEquipables = ownedMap
	state.profile.Inventory.Equipped = equippedMap
	state.profile.Inventory.Consumables = consumableMap
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	return true
end

function PlayerDataService.AddMissionProgress(player: Player, goalKey: string, amount: number): number
	local state = sessionStates[player]
	if not state or state.released or typeof(goalKey) ~= "string" or typeof(amount) ~= "number" then
		return 0
	end
	local progress = state.profile.RPG.MissionProgress
	local nextValue = math.min(1000, (progress[goalKey] or 0) + math.max(0, math.floor(amount)))
	progress[goalKey] = nextValue
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	player:SetAttribute("Mission_" .. goalKey, nextValue)
	return nextValue
end

function PlayerDataService.CompleteMission(player: Player, missionId: string): (boolean, string)
	local state = sessionStates[player]
	if not state or state.released then
		return false, "Perfil indisponível"
	end
	local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
	local G2Config = require(SharedFolder:WaitForChild("G2Config"))
	local mission: any = nil
	for _, candidate in G2Config.Missions do
		if candidate.Id == missionId then
			mission = candidate
			break
		end
	end
	if not mission then
		return false, "Missão inválida"
	end
	local progress = state.profile.RPG.MissionProgress[mission.GoalKey] or 0
	if progress < mission.Goal then
		return false, "Objetivo incompleto"
	end
	local alreadyCompleted = false
	for _, completedId in state.profile.RPG.CompletedMissions do
		if completedId == missionId then
			alreadyCompleted = true
			break
		end
	end
	if not alreadyCompleted then
		table.insert(state.profile.RPG.CompletedMissions, missionId)
	end
	state.profile.RPG.MissionProgress[mission.GoalKey] = 0
	state.profile.Progression.Ryo += mission.Ryo
	PlayerDataService.AddXp(player, mission.Xp)
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return true, string.format("Missão concluída: +%d XP, +%d Ryō", mission.Xp, mission.Ryo)
end

function PlayerDataService.ResetProfile(player: Player): boolean
	local state = sessionStates[player]
	if not state or state.released then
		return false
	end

	-- Limpa atributos dinâmicos antigos de Maestria e Missões antes de sincronizar o perfil zerado
	for attrName, _ in player:GetAttributes() do
		if string.sub(attrName, 1, 8) == "Mastery_" or string.sub(attrName, 1, 8) == "Mission_" then
			player:SetAttribute(attrName, 0)
		end
	end

	state.profile = ProfileSchema.CreateDefaultProfile()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	task.spawn(saveSessionAsync, player, state, false)
	return true
end

--------------------------------------------------------------------------------
-- API Pública — Etapas H, I e J (Exames, Linhagem, Clã, Gold Sink, Bosses, Bijūs)
--------------------------------------------------------------------------------

function PlayerDataService.SpendRyo(player: Player, amount: number): boolean
	local state = sessionStates[player]
	if not state or state.released or typeof(amount) ~= "number" or amount <= 0 then
		return false
	end
	local cost = math.floor(amount)
	if state.profile.Progression.Ryo < cost then
		return false
	end
	state.profile.Progression.Ryo -= cost
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return true
end

function PlayerDataService.AwardTitle(player: Player, title: string): boolean
	local state = sessionStates[player]
	if not state or state.released or typeof(title) ~= "string" or title == "" then
		return false
	end
	if not table.find(state.profile.RPG.Titles, title) then
		table.insert(state.profile.RPG.Titles, title)
		if state.profile.RPG.EquippedTitle == "Nenhum" then
			state.profile.RPG.EquippedTitle = title
		end
		state.profile.Meta.UpdatedAt = os.time()
		state.dirty = true
		syncPlayerAttributes(player, state.profile)
		return true
	end
	return false
end

function PlayerDataService.EquipTitle(player: Player, title: string): (boolean, string)
	local state = sessionStates[player]
	if not state or state.released then
		return false, "Perfil indisponível"
	end
	if title ~= "Nenhum" and not table.find(state.profile.RPG.Titles, title) then
		return false, "Título não desbloqueado"
	end
	state.profile.RPG.EquippedTitle = title
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return true, "Título equipado: " .. title
end

function PlayerDataService.AddBossItem(player: Player, itemId: string, qty: number): number
	local state = sessionStates[player]
	if not state or state.released or typeof(itemId) ~= "string" or itemId == "" then
		return 0
	end
	local cur = state.profile.RPG.BossItems[itemId] or 0
	local updated = math.min(999, cur + math.max(1, math.floor(qty)))
	state.profile.RPG.BossItems[itemId] = updated
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return updated
end

function PlayerDataService.ConsumeBossItem(player: Player, itemId: string, qty: number): boolean
	local state = sessionStates[player]
	if not state or state.released then
		return false
	end
	local need = math.max(1, math.floor(qty))
	local cur = state.profile.RPG.BossItems[itemId] or 0
	if cur < need then
		return false
	end
	state.profile.RPG.BossItems[itemId] = cur - need
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return true
end

function PlayerDataService.IncrementPity(player: Player, pityKey: string, resetToZero: boolean?): number
	local state = sessionStates[player]
	if not state or state.released then
		return 0
	end
	local nextVal = if resetToZero then 0 else (state.profile.RPG.PityCounters[pityKey] or 0) + 1
	state.profile.RPG.PityCounters[pityKey] = nextVal
	state.profile.Meta.UpdatedAt = os.time()
	state.dirty = true
	syncPlayerAttributes(player, state.profile)
	return nextVal
end

function PlayerDataService.MutateProfile(player: Player, mutator: (profile: PlayerProfile) -> (boolean, string)): (boolean, string)
	local state = sessionStates[player]
	if not state or state.released then
		return false, "Perfil indisponível"
	end
	local ok, msg = mutator(state.profile)
	if ok then
		state.profile.Meta.UpdatedAt = os.time()
		state.dirty = true
		syncPlayerAttributes(player, state.profile)
	end
	return ok, msg
end

return PlayerDataService
