--!strict
-- PlayerDataService.luau
-- Serviço de aplicação / cache em sessão (Hexagonal) para perfis dos jogadores.
-- Mantém cache em RAM para leitura instantânea, Auto-Save periódico, BindToClose seguro
-- e sincroniza atributos leves no Player para a HUD.

local Players = game:GetService("Players")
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
	local delta = math.floor(amount)
	if delta <= 0 then
		return prog.Level, prog.XP, false
	end

	prog.XP += delta
	local leveledUp = false
	while true do
		local needed = ProfileSchema.GetXpForNextLevel(prog.Level)
		if prog.XP < needed then
			break
		end
		prog.XP -= needed
		prog.Level += 1
		leveledUp = true
	end

	prog.Rank = ProfileSchema.GetRankForLevel(prog.Level)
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

return PlayerDataService
