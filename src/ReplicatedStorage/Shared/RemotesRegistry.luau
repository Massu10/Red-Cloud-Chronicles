--!strict
-- RemotesRegistry.luau
-- Registro único e reutilizável para ReplicatedStorage/Remotes.
-- No servidor cria instâncias ausentes; no cliente aguarda via WaitForChild com timeout seguro.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTES_FOLDER_NAME = "Remotes"
local DEFAULT_WAIT_TIMEOUT = 10

local RemotesRegistry = {}

RemotesRegistry.RemotesFolderName = REMOTES_FOLDER_NAME

function RemotesRegistry.GetRemotesFolder(timeout: number?): Folder
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(REMOTES_FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			return existing
		end
		if existing then
			warn(string.format("[RemotesRegistry] Instância '%s' não é uma Folder; recriando.", REMOTES_FOLDER_NAME))
			existing:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = REMOTES_FOLDER_NAME
		folder.Parent = ReplicatedStorage
		return folder
	end

	local waitTime = timeout or DEFAULT_WAIT_TIMEOUT
	local folder = ReplicatedStorage:WaitForChild(REMOTES_FOLDER_NAME, waitTime)
	if not folder or not folder:IsA("Folder") then
		error(string.format("[RemotesRegistry] Pasta '%s' não encontrada em ReplicatedStorage após %.1fs.", REMOTES_FOLDER_NAME, waitTime))
	end
	return folder
end

function RemotesRegistry.GetOrCreateRemoteEvent(name: string, timeout: number?): RemoteEvent
	assert(typeof(name) == "string" and #name > 0, "[RemotesRegistry] Nome de RemoteEvent inválido.")
	local folder = RemotesRegistry.GetRemotesFolder(timeout)

	if RunService:IsServer() then
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteEvent") then
			return existing
		end
		if existing then
			warn(string.format("[RemotesRegistry] Instância '%s' não é um RemoteEvent; recriando.", name))
			existing:Destroy()
		end
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		return remote
	end

	local waitTime = timeout or DEFAULT_WAIT_TIMEOUT
	local remote = folder:WaitForChild(name, waitTime)
	if not remote or not remote:IsA("RemoteEvent") then
		error(string.format("[RemotesRegistry] RemoteEvent '%s' não encontrado em '%s' após %.1fs.", name, REMOTES_FOLDER_NAME, waitTime))
	end
	return remote
end

return RemotesRegistry
