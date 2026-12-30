-- PlayerSetup.server.luau
-- Inicializa o personagem, cria os RemoteEvents de movimentação e valida
-- ações/cooldowns no servidor, replicando efeitos visuais para outros jogadores.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))

-- Garante pasta ReplicatedStorage/Remotes e eventos de movimentação
local function ensureRemoteEvent(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local remotesFolder = ReplicatedStorage:FindFirstChild(MovementConfig.RemotesFolderName)
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = MovementConfig.RemotesFolderName
	remotesFolder.Parent = ReplicatedStorage
end

local movementActionRemote = ensureRemoteEvent(remotesFolder, MovementConfig.MovementActionRemoteName)
local movementVFXRemote = ensureRemoteEvent(remotesFolder, MovementConfig.MovementVFXRemoteName)

type PlayerMovementData = {
	lastDashTime: number,
	dashActive: boolean,
	isChargingChakra: boolean,
	chakraControlActive: boolean,
	diedConn: RBXScriptConnection?,
	lastActionTimes: { [string]: number },
}

local playerStates: { [Player]: PlayerMovementData } = {}

local function getOrCreateState(player: Player): PlayerMovementData
	local state = playerStates[player]
	if not state then
		state = {
			lastDashTime = -100,
			dashActive = false,
			isChargingChakra = false,
			chakraControlActive = MovementConfig.DefaultChakraControlActive,
			diedConn = nil,
			lastActionTimes = {},
		}
		playerStates[player] = state
	end
	return state
end

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function getAliveCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not rootPart or not rootPart:IsA("BasePart") or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, humanoid, rootPart
end

local function getSafeOrigin(reportedOrigin: any, rootPart: BasePart): Vector3
	if isFiniteVector3(reportedOrigin) then
		local dist = (reportedOrigin - rootPart.Position).Magnitude
		if dist <= MovementConfig.ServerOriginTolerance then
			return reportedOrigin
		end
	end
	return rootPart.Position
end

local function getSafeUnitDirection(reportedDir: any, fallback: Vector3): Vector3
	if isFiniteVector3(reportedDir) then
		local mag = reportedDir.Magnitude
		if mag > 0.001 then
			return reportedDir / mag
		end
	end
	if fallback.Magnitude > 0.001 then
		return fallback.Unit
	end
	return Vector3.new(0, 0, -1)
end

local function checkRateLimit(state: PlayerMovementData, action: string, now: number): boolean
	local minInterval = MovementConfig.ServerActionRateLimits[action] or 0.1
	local lastTime = state.lastActionTimes[action] or -100
	if (now - lastTime) < minInterval then
		return false
	end
	state.lastActionTimes[action] = now
	return true
end

local function broadcastToOthers(sender: Player, vfxType: string, ...: any)
	for _, otherPlayer in Players:GetPlayers() do
		if otherPlayer ~= sender then
			movementVFXRemote:FireClient(otherPlayer, sender, vfxType, ...)
		end
	end
end

local function initializeAttributes(player: Player)
	player:SetAttribute("MaxStamina", MovementConfig.MaxStamina)
	player:SetAttribute("MaxChakra", MovementConfig.MaxChakra)
	player:SetAttribute("DashCooldownDuration", MovementConfig.DashCooldown)
	if player:GetAttribute("Stamina") == nil then
		player:SetAttribute("Stamina", MovementConfig.MaxStamina)
	end
	if player:GetAttribute("Chakra") == nil then
		player:SetAttribute("Chakra", MovementConfig.MaxChakra)
	end
	if player:GetAttribute("IsExhausted") == nil then
		player:SetAttribute("IsExhausted", false)
	end
	if player:GetAttribute("IsChargingChakra") == nil then
		player:SetAttribute("IsChargingChakra", false)
	end
	if player:GetAttribute("MovementState") == nil then
		player:SetAttribute("MovementState", "Idle")
	end
	if player:GetAttribute("DashCooldownEnd") == nil then
		player:SetAttribute("DashCooldownEnd", 0)
	end
	if player:GetAttribute("ChakraControlActive") == nil then
		player:SetAttribute("ChakraControlActive", MovementConfig.DefaultChakraControlActive)
	end
	if player:GetAttribute("CameraPresetIndex") == nil then
		local defaultIdx = MovementConfig.DefaultCameraPresetIndex or 3
		local preset = MovementConfig.CameraPresets and MovementConfig.CameraPresets[defaultIdx]
		player:SetAttribute("CameraPresetIndex", defaultIdx)
		player:SetAttribute("CameraPresetLabel", preset and preset.Name or "3ªP (2/4)")
	end
end

local function onCharacterAdded(player: Player, character: Model)
	local state = getOrCreateState(player)
	if state.diedConn then
		state.diedConn:Disconnect()
		state.diedConn = nil
	end
	state.lastDashTime = -100
	state.dashActive = false
	state.isChargingChakra = false
	state.chakraControlActive = MovementConfig.DefaultChakraControlActive
	player:SetAttribute("ChakraControlActive", MovementConfig.DefaultChakraControlActive)
	table.clear(state.lastActionTimes)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or player.Character ~= character or playerStates[player] ~= state then
		return
	end

	humanoid.WalkSpeed = MovementConfig.WalkSpeed
	humanoid.UseJumpPower = true
	humanoid.JumpPower = MovementConfig.JumpPower

	task.spawn(function()
		local profile = PlayerDataService.WaitForProfile(player, 10)
		if not profile or player.Character ~= character or humanoid.Parent ~= character then
			return
		end
		local stats = profile.RPG.Stats
		local bonusVit = tonumber(player:GetAttribute("EquipmentBonusVitalidade")) or 0
		local bonusAgi = tonumber(player:GetAttribute("EquipmentBonusAgilidade")) or 0
		local bonusCha = tonumber(player:GetAttribute("EquipmentBonusChakra")) or 0
		local maxHealth = 100 + (stats.Vitalidade + bonusVit) * 8
		local maxStamina = 100 + (stats.Agilidade + bonusAgi) * 3
		local maxChakra = 100 + (stats.Chakra + bonusCha) * 5
		humanoid.MaxHealth = maxHealth
		humanoid.Health = maxHealth
		player:SetAttribute("MaxHealth", maxHealth)
		player:SetAttribute("MaxStamina", maxStamina)
		player:SetAttribute("MaxStaminaRPG", maxStamina)
		player:SetAttribute("Stamina", maxStamina)
		player:SetAttribute("MaxChakra", maxChakra)
		player:SetAttribute("MaxChakraRPG", maxChakra)
		player:SetAttribute("Chakra", maxChakra)
	end)

	broadcastToOthers(player, "ChargeChakra", false)

	local diedConn: RBXScriptConnection? = nil
	diedConn = humanoid.Died:Connect(function()
		if state.isChargingChakra then
			state.isChargingChakra = false
			broadcastToOthers(player, "ChargeChakra", false)
		end
		state.chakraControlActive = false
		player:SetAttribute("ChakraControlActive", false)
		if diedConn then
			diedConn:Disconnect()
			if state.diedConn == diedConn then
				state.diedConn = nil
			end
			diedConn = nil
		end
	end)
	state.diedConn = diedConn
end

local function onPlayerAdded(player: Player)
	getOrCreateState(player)
	initializeAttributes(player)

	player.CharacterAdded:Connect(function(character: Model)
		onCharacterAdded(player, character)
	end)

	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local state = playerStates[player]
	if state then
		if state.diedConn then
			state.diedConn:Disconnect()
			state.diedConn = nil
		end
		if state.isChargingChakra then
			state.isChargingChakra = false
			broadcastToOthers(player, "ChargeChakra", false)
		end
		state.chakraControlActive = MovementConfig.DefaultChakraControlActive
	end
	playerStates[player] = nil
end

movementActionRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any)
	if typeof(action) ~= "string" then
		return
	end

	local state = getOrCreateState(player)
	local now = os.clock()

	-- Permitir desligar aura/controle mesmo durante morte/transição (nunca bloquear desligamento por rate limit)
	if action == "ChargeChakra" then
		if typeof(arg1) ~= "boolean" then
			return
		end
		if arg1 and not checkRateLimit(state, action, now) then
			return
		end
		local _, _, rootPart = getAliveCharacter(player)
		local active = arg1 and (rootPart ~= nil)
		if state.isChargingChakra ~= active then
			state.isChargingChakra = active
			broadcastToOthers(player, "ChargeChakra", active)
		end
		return
	elseif action == "ChakraControl" then
		if typeof(arg1) ~= "boolean" then
			return
		end
		if arg1 and not checkRateLimit(state, action, now) then
			return
		end
		local _, _, rootPart = getAliveCharacter(player)
		local active = arg1 and (rootPart ~= nil)
		state.chakraControlActive = active
		player:SetAttribute("ChakraControlActive", active)
		return
	end

	local _, _, rootPart = getAliveCharacter(player)
	if not rootPart then
		return
	end

	if action == "Dash" then
		local minCooldown = math.max(0.1, MovementConfig.DashCooldown - MovementConfig.ServerDashCooldownTolerance)
		if (now - state.lastDashTime) < minCooldown then
			return
		end
		state.lastDashTime = now
		state.dashActive = true
		local safeOrigin = getSafeOrigin(arg1, rootPart)
		local safeDir = getSafeUnitDirection(arg2, rootPart.CFrame.LookVector)
		broadcastToOthers(player, "DashStart", safeOrigin, safeDir)
	elseif action == "DashEnd" then
		if not state.dashActive then
			return
		end
		if (now - state.lastDashTime) > (MovementConfig.DashDuration + 0.6) then
			state.dashActive = false
			return
		end
		if not checkRateLimit(state, action, now) then
			return
		end
		state.dashActive = false
		local safeOrigin = getSafeOrigin(arg1, rootPart)
		broadcastToOthers(player, "DashEnd", safeOrigin)
	elseif action == "WallJump" then
		if not checkRateLimit(state, action, now) then
			return
		end
		local safeOrigin = getSafeOrigin(arg1, rootPart)
		local safeNormal = getSafeUnitDirection(arg2, Vector3.new(0, 1, 0))
		broadcastToOthers(player, "WallJump", safeOrigin, safeNormal)
	elseif action == "NinjaJump" then
		if not checkRateLimit(state, action, now) then
			return
		end
		local safeOrigin = getSafeOrigin(arg1, rootPart)
		broadcastToOthers(player, "NinjaJump", safeOrigin)
	elseif action == "DoubleJump" then
		if not checkRateLimit(state, action, now) then
			return
		end
		local safeOrigin = getSafeOrigin(arg1, rootPart)
		broadcastToOthers(player, "DoubleJump", safeOrigin)
	elseif action == "Land" then
		if not checkRateLimit(state, action, now) then
			return
		end
		local safeOrigin = getSafeOrigin(arg1, rootPart)
		local intensity = isFiniteNumber(arg2) and math.clamp(arg2, 0.1, 1) or 0.5
		broadcastToOthers(player, "Land", safeOrigin, intensity)
	elseif action == "WaterRipple" then
		if not checkRateLimit(state, action, now) then
			return
		end
		local safeOrigin = getSafeOrigin(arg1, rootPart)
		broadcastToOthers(player, "WaterRipple", safeOrigin)
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

PlayerDataService.OnProfileLoaded(function(player: Player, profile: any)
	local stats = profile.RPG.Stats
	local bonusVit = tonumber(player:GetAttribute("EquipmentBonusVitalidade")) or 0
	local bonusCha = tonumber(player:GetAttribute("EquipmentBonusChakra")) or 0
	local bonusAgi = tonumber(player:GetAttribute("EquipmentBonusAgilidade")) or 0
	local maxHealth = 100 + (stats.Vitalidade + bonusVit) * 8
	local maxChakra = 100 + (stats.Chakra + bonusCha) * 5
	local maxStamina = 100 + (stats.Agilidade + bonusAgi) * 3
	player:SetAttribute("MaxHealthRPG", maxHealth)
	player:SetAttribute("MaxChakraRPG", maxChakra)
	player:SetAttribute("MaxStaminaRPG", maxStamina)
	player:SetAttribute("MaxHealth", maxHealth)
	player:SetAttribute("MaxStamina", maxStamina)
	player:SetAttribute("MaxChakra", maxChakra)
	player:SetAttribute("Stamina", math.min(maxStamina, tonumber(player:GetAttribute("Stamina")) or maxStamina))
	player:SetAttribute("Chakra", math.min(maxChakra, tonumber(player:GetAttribute("Chakra")) or maxChakra))
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		humanoid.MaxHealth = maxHealth
		humanoid.Health = math.min(humanoid.Health + 0, maxHealth)
	end
end)

for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end
