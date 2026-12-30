--!strict
-- PlayerDataRepository.luau
-- Adapter de persistência (Hexagonal) sobre DataStoreService com Session Locking,
-- retry com exponential backoff e fallback automático em memória quando offline/Studio.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local ProfileSchema = require(SharedFolder:WaitForChild("ProfileSchema"))

export type PlayerProfile = ProfileSchema.PlayerProfile

type SessionLock = {
	JobId: string,
	Timestamp: number,
}

type StoredEnvelope = {
	Data: PlayerProfile,
	SessionLock: SessionLock?,
}

local DATASTORE_NAME = "NaruGame_PlayerProfiles_v1"
local KEY_PREFIX = "Player_"
local MAX_RETRIES = 3
local BASE_RETRY_DELAY = 0.6
local SESSION_LOCK_EXPIRATION_SECONDS = 15 * 60

-- Em Play Solo no Studio game.JobId é vazio; gera ID único por instância do servidor
local SERVER_SESSION_ID: string = if game.JobId ~= ""
	then game.JobId
	else "Studio_" .. HttpService:GenerateGUID(false)

local dataStore: GlobalDataStore? = nil
local dataStoreInitialized = false
local usingMemoryFallback = false
local fallbackWarned = false

-- Armazenamento em memória isolado (simula exatamente o envelope + SessionLock)
local memoryFallbackStore: { [string]: StoredEnvelope } = {}

local PlayerDataRepository = {}

--------------------------------------------------------------------------------
-- Helpers internos: detecção de Studio offline, envelope e backoff
--------------------------------------------------------------------------------

local function activateMemoryFallback(reason: string)
	usingMemoryFallback = true
	if not fallbackWarned then
		fallbackWarned = true
		warn(string.format(
			"[PlayerDataRepository] DataStore indisponível (%s). Fallback em memória ativado para esta sessão.",
			reason
		))
	end
end

local function isStudioApiDisabledError(errMsg: string): boolean
	if not RunService:IsStudio() then
		return false
	end
	local lower = string.lower(errMsg)
	return string.find(lower, "studioaccesstoapisnotallowed", 1, true) ~= nil
		or string.find(lower, "api services rejected request", 1, true) ~= nil
		or string.find(lower, "publish this place", 1, true) ~= nil
		or string.find(lower, "datastore can't be accessed", 1, true) ~= nil
		or string.find(lower, "cannot access datastore", 1, true) ~= nil
		or string.find(lower, "http requests are not enabled", 1, true) ~= nil
		or string.find(lower, "403", 1, true) ~= nil
		or string.find(lower, "502", 1, true) ~= nil
end

local function getStore(): GlobalDataStore?
	if usingMemoryFallback then
		return nil
	end
	if dataStoreInitialized then
		return dataStore
	end

	dataStoreInitialized = true
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if not ok then
		local errStr = tostring(result)
		if RunService:IsStudio() or isStudioApiDisabledError(errStr) then
			activateMemoryFallback(errStr)
			return nil
		end
		warn(string.format("[PlayerDataRepository] Falha ao obter DataStore '%s': %s", DATASTORE_NAME, errStr))
		return nil
	end

	dataStore = result :: GlobalDataStore
	return dataStore
end

local function getKey(userId: number): string
	return KEY_PREFIX .. tostring(userId)
end

local function isLockHeldByOtherServer(lock: SessionLock?, now: number): boolean
	if not lock then
		return false
	end
	if lock.JobId == SERVER_SESSION_ID then
		return false
	end
	return (now - lock.Timestamp) < SESSION_LOCK_EXPIRATION_SECONDS
end

local function parseEnvelope(raw: any): (any, SessionLock?)
	if typeof(raw) ~= "table" then
		return nil, nil
	end
	local tbl = raw :: { [any]: any }
	if tbl.Data ~= nil or tbl.SessionLock ~= nil then
		local lock: SessionLock? = nil
		if typeof(tbl.SessionLock) == "table" then
			local rawLock = tbl.SessionLock :: { [any]: any }
			if typeof(rawLock.JobId) == "string" and typeof(rawLock.Timestamp) == "number" then
				lock = {
					JobId = rawLock.JobId :: string,
					Timestamp = rawLock.Timestamp :: number,
				}
			end
		end
		return tbl.Data, lock
	end
	-- Compatibilidade com eventual documento salvo sem envelope
	return tbl, nil
end

local function shouldUseMemoryForUser(userId: number): boolean
	if usingMemoryFallback then
		return true
	end
	-- Jogadores de teste local multiplayer no Studio possuem UserId <= 0
	if RunService:IsStudio() and userId <= 0 then
		return true
	end
	return false
end

local function loadFromMemory(key: string): (boolean, PlayerProfile?, string?)
	local now = os.time()
	local existing = memoryFallbackStore[key]
	local rawData, lock = parseEnvelope(existing)

	if isLockHeldByOtherServer(lock, now) then
		return false, nil, "SessionLockActive"
	end

	local sanitized = ProfileSchema.MigrateAndSanitize(rawData)
	memoryFallbackStore[key] = {
		Data = ProfileSchema.CloneProfile(sanitized),
		SessionLock = {
			JobId = SERVER_SESSION_ID,
			Timestamp = now,
		},
	}
	return true, sanitized, nil
end

local function saveToMemory(key: string, profile: PlayerProfile, releaseLock: boolean): (boolean, string?)
	local now = os.time()
	local existing = memoryFallbackStore[key]
	local _, lock = parseEnvelope(existing)

	if isLockHeldByOtherServer(lock, now) then
		return false, "SessionLockLost"
	end

	local sanitized = ProfileSchema.MigrateAndSanitize(profile)
	sanitized.Meta.UpdatedAt = now
	memoryFallbackStore[key] = {
		Data = ProfileSchema.CloneProfile(sanitized),
		SessionLock = if releaseLock
			then nil
			else {
				JobId = SERVER_SESSION_ID,
				Timestamp = now,
			},
	}
	return true, nil
end

--------------------------------------------------------------------------------
-- API Pública do Repositório
--------------------------------------------------------------------------------

function PlayerDataRepository.IsUsingMemoryFallback(): boolean
	return usingMemoryFallback
end

function PlayerDataRepository.LoadAsync(userId: number): (boolean, PlayerProfile?, string?)
	local key = getKey(userId)
	if shouldUseMemoryForUser(userId) then
		return loadFromMemory(key)
	end

	local store = getStore()
	if not store then
		if usingMemoryFallback then
			return loadFromMemory(key)
		end
		return false, nil, "DataStoreUnavailable"
	end

	local lastErr = "UnknownError"
	for attempt = 1, MAX_RETRIES do
		local lockConflict = false
		local loadedProfile: PlayerProfile? = nil

		local ok, err = pcall(function()
			store:UpdateAsync(key, function(rawValue: any): StoredEnvelope?
				-- Reinicia flags locais a cada invocação interna (retry de CAS pelo Roblox)
				lockConflict = false
				loadedProfile = nil

				local now = os.time()
				local rawData, lock = parseEnvelope(rawValue)
				if isLockHeldByOtherServer(lock, now) then
					lockConflict = true
					return nil
				end

				local sanitized = ProfileSchema.MigrateAndSanitize(rawData)
				loadedProfile = ProfileSchema.CloneProfile(sanitized)

				return {
					Data = sanitized,
					SessionLock = {
						JobId = SERVER_SESSION_ID,
						Timestamp = now,
					},
				}
			end)
		end)

		if ok and not lockConflict and loadedProfile then
			return true, loadedProfile, nil
		end

		if not ok then
			local errStr = tostring(err)
			lastErr = errStr
			if isStudioApiDisabledError(errStr) then
				activateMemoryFallback(errStr)
				return loadFromMemory(key)
			end
		elseif lockConflict then
			lastErr = "SessionLockActive"
		end

		if attempt < MAX_RETRIES then
			local backoff = BASE_RETRY_DELAY * (2 ^ (attempt - 1))
			task.wait(backoff)
		end
	end

	return false, nil, lastErr
end

function PlayerDataRepository.SaveAsync(userId: number, profile: PlayerProfile, releaseLock: boolean): (boolean, string?)
	local key = getKey(userId)
	local sanitized = ProfileSchema.MigrateAndSanitize(profile)
	sanitized.Meta.UpdatedAt = os.time()

	if shouldUseMemoryForUser(userId) then
		return saveToMemory(key, sanitized, releaseLock)
	end

	local store = getStore()
	if not store then
		if usingMemoryFallback then
			return saveToMemory(key, sanitized, releaseLock)
		end
		return false, "DataStoreUnavailable"
	end

	local lastErr = "UnknownError"
	for attempt = 1, MAX_RETRIES do
		local lockLost = false

		local ok, err = pcall(function()
			store:UpdateAsync(key, function(rawValue: any): StoredEnvelope?
				lockLost = false

				local now = os.time()
				local _, lock = parseEnvelope(rawValue)
				if isLockHeldByOtherServer(lock, now) then
					lockLost = true
					return nil
				end

				return {
					Data = ProfileSchema.CloneProfile(sanitized),
					SessionLock = if releaseLock
						then nil
						else {
							JobId = SERVER_SESSION_ID,
							Timestamp = now,
						},
				}
			end)
		end)

		if ok and not lockLost then
			return true, nil
		end

		if lockLost then
			return false, "SessionLockLost"
		end

		local errStr = tostring(err)
		lastErr = errStr
		if isStudioApiDisabledError(errStr) then
			activateMemoryFallback(errStr)
			return saveToMemory(key, sanitized, releaseLock)
		end

		if attempt < MAX_RETRIES then
			local backoff = BASE_RETRY_DELAY * (2 ^ (attempt - 1))
			task.wait(backoff)
		end
	end

	return false, lastErr
end

return PlayerDataRepository
