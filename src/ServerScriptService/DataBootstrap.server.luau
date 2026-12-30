--!strict
-- DataBootstrap.server.luau
-- Bootstrap enxuto do servidor: inicializa o PlayerDataService (DataStore + cache de sessão).

local ServerScriptService = game:GetService("ServerScriptService")

local coreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(coreFolder:WaitForChild("PlayerDataService"))

PlayerDataService.Init()
