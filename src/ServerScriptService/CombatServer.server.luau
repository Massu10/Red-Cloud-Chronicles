--!strict
-- CombatServer.server.luau
-- Autoridade no servidor para combate Taijutsu, Shuriken, Bloqueio (RMB), Perfect Guard / Parry,
-- Clone das Sombras Defensivo Automático (2 cargas), hitboxes validadas, knockback e Dummies.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage:WaitForChild("CombatConfig"))
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local QuestBridge = require(CoreFolder:WaitForChild("QuestBridge"))
local CombatBridge = require(CoreFolder:WaitForChild("CombatBridge"))
local G1Config = require(SharedFolder:WaitForChild("G1Config"))
local G2Config = require(SharedFolder:WaitForChild("G2Config"))

--------------------------------------------------------------------------------
-- Garantia dos RemoteEvents via RemotesRegistry
--------------------------------------------------------------------------------

local combatActionRemote = RemotesRegistry.GetOrCreateRemoteEvent(CombatConfig.CombatActionRemoteName)
local combatVFXRemote = RemotesRegistry.GetOrCreateRemoteEvent(CombatConfig.CombatVFXRemoteName)

--------------------------------------------------------------------------------
-- Parâmetros espaciais reutilizáveis (evita alocação por golpe/frame)
--------------------------------------------------------------------------------

local combatOverlapParams = OverlapParams.new()
combatOverlapParams.FilterType = Enum.RaycastFilterType.Exclude

local losRayParams = RaycastParams.new()
losRayParams.FilterType = Enum.RaycastFilterType.Exclude
losRayParams.RespectCanCollide = true

local shurikenRayParams = RaycastParams.new()
shurikenRayParams.FilterType = Enum.RaycastFilterType.Exclude
shurikenRayParams.RespectCanCollide = false

local teleportRayParams = RaycastParams.new()
teleportRayParams.FilterType = Enum.RaycastFilterType.Exclude
teleportRayParams.RespectCanCollide = true

local teleportOverlapParams = OverlapParams.new()
teleportOverlapParams.FilterType = Enum.RaycastFilterType.Exclude
teleportOverlapParams.RespectCanCollide = true

--------------------------------------------------------------------------------
-- Utilitários matemáticos e de personagem
--------------------------------------------------------------------------------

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

local function getHorizontalUnit(vec: Vector3, fallback: Vector3?): Vector3
	local flat = Vector3.new(vec.X, 0, vec.Z)
	if flat.Magnitude > 0.001 then
		return flat.Unit
	end
	if fallback then
		local fb = Vector3.new(fallback.X, 0, fallback.Z)
		if fb.Magnitude > 0.001 then
			return fb.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function getCharacterFootHeight(humanoid: Humanoid, rootPart: BasePart): number
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		return rootPart.Size.Y * 0.5 + 2.0
	end
	return math.max(2.2, humanoid.HipHeight + rootPart.Size.Y * 0.5)
end

local function hasLineOfSight(origin: Vector3, targetPos: Vector3, attackerChar: Model, targetModel: Model): boolean
	local delta = targetPos - origin
	if delta.Magnitude <= 0.2 then
		return true
	end

	local ignoreList: { Instance } = { attackerChar, targetModel }
	for _ = 1, 3 do
		losRayParams.FilterDescendantsInstances = ignoreList
		local hit = workspace:Raycast(origin, delta, losRayParams)
		if not hit then
			return true
		end

		local hitModel = hit.Instance:FindFirstAncestorOfClass("Model")
		if hitModel and hitModel:FindFirstChildOfClass("Humanoid") then
			table.insert(ignoreList, hitModel)
			continue
		end

		return false
	end

	return true
end

--------------------------------------------------------------------------------
-- Estado de combate por jogador (Servidor é o ÚNICO dono de IsBlocking e ShadowCloneArmed)
--------------------------------------------------------------------------------

type PlayerCombatState = {
	comboIndex: number,
	lastAttackTime: number,
	lastAttackMode: string,
	nextAttackAllowedAt: number,
	nextShurikenAllowedAt: number,
	equippedStyleId: string,
	equippedThrowableId: string,
	heavyChargeStartTime: number,
	isBlocking: boolean,
	blockStartTime: number,
	nextPerfectGuardAllowedAt: number,
	shadowCloneCharges: number,
	shadowCloneRechargeEnd: number,
	shadowCloneInvulnUntil: number,
	guardBreakUntil: number,
	diedConn: RBXScriptConnection?,
	charAddedConn: RBXScriptConnection?,
}

local playerStates: { [Player]: PlayerCombatState } = {}

local function getFightingStyle(styleId: string): CombatConfig.FightingStyleConfig
	local style = CombatConfig.FightingStyles[styleId]
	if style then
		return style
	end
	return CombatConfig.FightingStyles[CombatConfig.DefaultFightingStyleId]
end

local function getThrowable(throwableId: string): CombatConfig.ThrowableConfig
	local throwable = CombatConfig.Throwables[throwableId]
	if throwable then
		return throwable
	end
	return CombatConfig.Throwables[CombatConfig.DefaultThrowableId]
end

local function syncLoadoutAttributes(player: Player, state: PlayerCombatState)
	player:SetAttribute("EquippedFightingStyle", state.equippedStyleId)
	player:SetAttribute("EquippedThrowable", state.equippedThrowableId)
end

local function getOrCreateState(player: Player): PlayerCombatState
	local state = playerStates[player]
	if not state then
		state = {
			comboIndex = 0,
			lastAttackTime = -100,
			lastAttackMode = "Light",
			nextAttackAllowedAt = 0,
			nextShurikenAllowedAt = 0,
			equippedStyleId = CombatConfig.DefaultFightingStyleId,
			equippedThrowableId = CombatConfig.DefaultThrowableId,
			heavyChargeStartTime = -100,
			isBlocking = false,
			blockStartTime = -100,
			nextPerfectGuardAllowedAt = 0,
			shadowCloneCharges = CombatConfig.ShadowCloneMaxCharges,
			shadowCloneRechargeEnd = 0,
			shadowCloneInvulnUntil = 0,
			guardBreakUntil = 0,
			diedConn = nil,
			charAddedConn = nil,
		}
		playerStates[player] = state
	end
	return state
end

local PERFECT_GUARD_REENTER_COOLDOWN = 0.55

local function setBlockingState(player: Player, state: PlayerCombatState, active: boolean)
	if active and not state.isBlocking then
		local now = os.clock()
		if now >= state.nextPerfectGuardAllowedAt then
			state.blockStartTime = now
			state.nextPerfectGuardAllowedAt = now + PERFECT_GUARD_REENTER_COOLDOWN
		else
			state.blockStartTime = -100
		end
	elseif not active then
		state.blockStartTime = -100
	end
	state.isBlocking = active
	player:SetAttribute("IsBlocking", active)
end

local function syncShadowCloneAttributes(player: Player, state: PlayerCombatState)
	player:SetAttribute("ShadowCloneCharges", state.shadowCloneCharges)
	player:SetAttribute("ShadowCloneMaxCharges", CombatConfig.ShadowCloneMaxCharges)
	player:SetAttribute("ShadowCloneRechargeDuration", CombatConfig.ShadowCloneChargeCooldown)
	player:SetAttribute("ShadowCloneRechargeEnd", state.shadowCloneRechargeEnd)
	player:SetAttribute("ShadowCloneArmed", state.shadowCloneCharges > 0)
end

local function resetCombatState(player: Player, state: PlayerCombatState)
	state.comboIndex = 0
	state.lastAttackTime = -100
	state.lastAttackMode = "Light"
	state.nextAttackAllowedAt = 0
	state.nextShurikenAllowedAt = 0
	state.heavyChargeStartTime = -100
	state.shadowCloneInvulnUntil = 0
	state.nextPerfectGuardAllowedAt = 0
	state.shadowCloneCharges = CombatConfig.ShadowCloneMaxCharges
	state.shadowCloneRechargeEnd = 0
	setBlockingState(player, state, false)
	syncShadowCloneAttributes(player, state)
	syncLoadoutAttributes(player, state)
end

local function onCharacterAdded(player: Player, character: Model)
	local state = getOrCreateState(player)
	if state.diedConn then
		state.diedConn:Disconnect()
		state.diedConn = nil
	end
	resetCombatState(player, state)

	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid or player.Character ~= character then
		return
	end

	state.diedConn = humanoid.Died:Connect(function()
		resetCombatState(player, state)
		if state.diedConn then
			state.diedConn:Disconnect()
			state.diedConn = nil
		end
	end)
end

local function onPlayerAdded(player: Player)
	local state = getOrCreateState(player)
	state.shadowCloneCharges = CombatConfig.ShadowCloneMaxCharges
	state.shadowCloneRechargeEnd = 0
	player:SetAttribute("IsBlocking", false)
	syncShadowCloneAttributes(player, state)
	syncLoadoutAttributes(player, state)

	if state.charAddedConn then
		state.charAddedConn:Disconnect()
	end
	state.charAddedConn = player.CharacterAdded:Connect(function(character: Model)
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
		if state.charAddedConn then
			state.charAddedConn:Disconnect()
			state.charAddedConn = nil
		end
	end
	playerStates[player] = nil
end

--------------------------------------------------------------------------------
-- Gerenciador de Bonecos de Treino (Dummies R6) e Contra-Ataque
--------------------------------------------------------------------------------

type DummyRecord = {
	spawnConfig: CombatConfig.DummySpawnConfig,
	model: Model?,
	humanoid: Humanoid?,
	rootPart: BasePart?,
	modeLabel: TextLabel?,
	defenseHighlight: Highlight?,
	connections: { RBXScriptConnection },
	cleanupCallbacks: { () -> () },
	respawning: boolean,
	lastHitTime: number,
	recoveringFall: boolean,
	isReturning: boolean,
	isCountering: boolean,
	lastCounterTime: number,
	lastAttacker: Player?,
	trainingMode: string, -- "Normal" | "Defendendo" | "Contra-Ataque"
	guardBreakUntil: number,
	generation: number,
}

local function getDummyXpReward(cfg: CombatConfig.DummySpawnConfig): number
	if cfg.IsArmored then
		return 35
	elseif cfg.IsCounterDummy then
		return 25
	end
	return 15
end

local dummyRecords: { DummyRecord } = {}
local dummiesByModel: { [Model]: DummyRecord } = {}
local dummyFolder: Folder? = nil

local function ensureDummyFolder(): Folder
	if dummyFolder and dummyFolder.Parent then
		return dummyFolder
	end

	local mapFolder = workspace:FindFirstChild(CombatConfig.MapFolderName)
	if not mapFolder then
		mapFolder = workspace:WaitForChild(CombatConfig.MapFolderName, 10)
	end
	if not mapFolder then
		local createdMap = Instance.new("Folder")
		createdMap.Name = CombatConfig.MapFolderName
		createdMap.Parent = workspace
		mapFolder = createdMap
	end

	local existing = mapFolder:FindFirstChild(CombatConfig.DummyFolderName)
	if existing and existing:IsA("Folder") then
		dummyFolder = existing
		return existing
	end
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = CombatConfig.DummyFolderName
	folder.Parent = mapFolder
	dummyFolder = folder
	return folder
end

local function createMotor6D(name: string, parent: BasePart, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = part0
	motor.Part1 = part1
	motor.C0 = c0
	motor.C1 = c1
	motor.Parent = parent
	return motor
end

local function weldDecorativePart(parent: BasePart, part: Part)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Parent = parent.Parent

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = parent
	weld.Part1 = part
	weld.Parent = part
end

local function attachDummyFaceAndTarget(head: Part, torso: Part, colors: CombatConfig.DummyColorPalette)
	-- Rosto simples no Dummy (SurfaceGui sem asset IDs externos)
	local faceGui = Instance.new("SurfaceGui")
	faceGui.Name = "DummyFace"
	faceGui.Face = Enum.NormalId.Front
	faceGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	faceGui.CanvasSize = Vector2.new(128, 64)
	faceGui.LightInfluence = 0.2
	faceGui.Parent = head

	local function makeEye(xScale: number)
		local eye = Instance.new("Frame")
		eye.AnchorPoint = Vector2.new(0.5, 0.5)
		eye.Position = UDim2.fromScale(xScale, 0.56)
		eye.Size = UDim2.fromOffset(18, 18)
		eye.BackgroundTransparency = 1
		eye.Parent = faceGui

		local bar1 = Instance.new("Frame")
		bar1.AnchorPoint = Vector2.new(0.5, 0.5)
		bar1.Position = UDim2.fromScale(0.5, 0.5)
		bar1.Size = UDim2.fromOffset(16, 4)
		bar1.Rotation = 45
		bar1.BorderSizePixel = 0
		bar1.BackgroundColor3 = Color3.fromRGB(36, 26, 22)
		bar1.Parent = eye

		local bar2 = bar1:Clone()
		bar2.Rotation = -45
		bar2.Parent = eye
	end

	makeEye(0.32)
	makeEye(0.68)

	local mouth = Instance.new("Frame")
	mouth.AnchorPoint = Vector2.new(0.5, 0.5)
	mouth.Position = UDim2.fromScale(0.5, 0.80)
	mouth.Size = UDim2.fromOffset(28, 4)
	mouth.BorderSizePixel = 0
	mouth.BackgroundColor3 = Color3.fromRGB(36, 26, 22)
	mouth.Parent = faceGui

	-- Alvo concêntrico no peito e nas costas
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local targetGui = Instance.new("SurfaceGui")
		targetGui.Name = "ChestTarget_" .. face.Name
		targetGui.Face = face
		targetGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		targetGui.CanvasSize = Vector2.new(128, 128)
		targetGui.LightInfluence = 0.25
		targetGui.Parent = torso

		local outer = Instance.new("Frame")
		outer.AnchorPoint = Vector2.new(0.5, 0.5)
		outer.Position = UDim2.fromScale(0.5, 0.45)
		outer.Size = UDim2.fromOffset(82, 82)
		outer.BackgroundColor3 = colors.TargetPrimary
		outer.BorderSizePixel = 0
		outer.Parent = targetGui
		local c1 = Instance.new("UICorner")
		c1.CornerRadius = UDim.new(1, 0)
		c1.Parent = outer

		local mid = Instance.new("Frame")
		mid.AnchorPoint = Vector2.new(0.5, 0.5)
		mid.Position = UDim2.fromScale(0.5, 0.5)
		mid.Size = UDim2.fromOffset(52, 52)
		mid.BackgroundColor3 = Color3.fromRGB(246, 240, 226)
		mid.BorderSizePixel = 0
		mid.Parent = outer
		local c2 = Instance.new("UICorner")
		c2.CornerRadius = UDim.new(1, 0)
		c2.Parent = mid

		local center = Instance.new("Frame")
		center.AnchorPoint = Vector2.new(0.5, 0.5)
		center.Position = UDim2.fromScale(0.5, 0.5)
		center.Size = UDim2.fromOffset(24, 24)
		center.BackgroundColor3 = colors.TargetPrimary
		center.BorderSizePixel = 0
		center.Parent = mid
		local c3 = Instance.new("UICorner")
		c3.CornerRadius = UDim.new(1, 0)
		c3.Parent = center
	end
end

local function attachNinjaHeadband(head: Part, colors: CombatConfig.DummyColorPalette)
	-- Faixa de tecido ao redor da testa
	local band = Instance.new("Part")
	band.Name = "FaixaNinja"
	band.Size = Vector3.new(0.28, 1.32, 1.32)
	band.Color = colors.Headband
	band.Material = Enum.Material.Fabric
	band.CFrame = head.CFrame * CFrame.new(0, 0.24, 0) * CFrame.Angles(0, 0, math.rad(90))
	local bandMesh = Instance.new("SpecialMesh")
	bandMesh.MeshType = Enum.MeshType.Cylinder
	bandMesh.Scale = Vector3.new(1, 1, 1)
	bandMesh.Parent = band
	weldDecorativePart(head, band)

	-- Placa metálica frontal da faixa
	local plate = Instance.new("Part")
	plate.Name = "PlacaNinja"
	plate.Size = Vector3.new(0.68, 0.24, 0.08)
	plate.Color = colors.Plate
	plate.Material = Enum.Material.Metal
	plate.Reflectance = 0.25
	plate.CFrame = head.CFrame * CFrame.new(0, 0.24, -0.66)
	weldDecorativePart(head, plate)

	-- Pontas traseiras da faixa
	for i, angleDeg in { -22, 20 } do
		local tail = Instance.new("Part")
		tail.Name = "PontaFaixa" .. tostring(i)
		tail.Size = Vector3.new(0.16, 0.05, 0.62)
		tail.Color = colors.Headband
		tail.Material = Enum.Material.Fabric
		tail.CFrame = head.CFrame
			* CFrame.new(i == 1 and -0.14 or 0.14, 0.14, 0.86)
			* CFrame.Angles(math.rad(-26), math.rad(angleDeg), 0)
		weldDecorativePart(head, tail)
	end
end

local function attachArmoredAccents(torso: Part, leftArm: Part, rightArm: Part, colors: CombatConfig.DummyColorPalette)
	for _, armInfo in { { part = leftArm, side = -1 }, { part = rightArm, side = 1 } } do
		local pad = Instance.new("Part")
		pad.Name = "OmbreiraDourada"
		pad.Size = Vector3.new(1.16, 0.42, 1.18)
		pad.Color = colors.Accent
		pad.Material = Enum.Material.Metal
		pad.Reflectance = 0.22
		pad.CFrame = armInfo.part.CFrame * CFrame.new(armInfo.side * 0.08, 0.82, 0) * CFrame.Angles(0, 0, math.rad(-armInfo.side * 12))
		weldDecorativePart(armInfo.part, pad)
	end

	local belt = Instance.new("Part")
	belt.Name = "CintoDourado"
	belt.Size = Vector3.new(2.12, 0.26, 1.12)
	belt.Color = colors.Accent
	belt.Material = Enum.Material.Metal
	belt.Reflectance = 0.2
	belt.CFrame = torso.CFrame * CFrame.new(0, -0.78, 0)
	weldDecorativePart(torso, belt)
end

local function attachCounterDummyAccents(torso: Part, leftArm: Part, rightArm: Part, colors: CombatConfig.DummyColorPalette)
	for _, armInfo in { { part = leftArm, side = -1 }, { part = rightArm, side = 1 } } do
		local wrap = Instance.new("Part")
		wrap.Name = "FaixaPunhoContra"
		wrap.Size = Vector3.new(1.08, 0.48, 1.08)
		wrap.Color = colors.Headband
		wrap.Material = Enum.Material.Fabric
		wrap.CFrame = armInfo.part.CFrame * CFrame.new(0, -0.58, 0)
		weldDecorativePart(armInfo.part, wrap)
	end

	local sash = Instance.new("Part")
	sash.Name = "FaixaCinturaContra"
	sash.Size = Vector3.new(2.1, 0.3, 1.12)
	sash.Color = colors.Headband
	sash.Material = Enum.Material.Fabric
	sash.CFrame = torso.CFrame * CFrame.new(0, -0.78, 0)
	weldDecorativePart(torso, sash)
end

local function createDummyHealthBillboard(
	head: Part,
	humanoid: Humanoid,
	spawnConfig: CombatConfig.DummySpawnConfig
): (RBXScriptConnection, () -> (), TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "DummyStatusGui"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(154, 54)
	gui.StudsOffset = Vector3.new(0, 2.3, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 28
	gui.Parent = head

	local container = Instance.new("Frame")
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	container.BackgroundTransparency = 0.24
	container.BorderSizePixel = 0
	container.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = container

	local stroke = Instance.new("UIStroke")
	if spawnConfig.IsCounterDummy then
		stroke.Color = spawnConfig.Colors.Accent
		stroke.Transparency = 0.35
		stroke.Thickness = 1.4
	elseif spawnConfig.IsArmored then
		stroke.Color = spawnConfig.Colors.Accent
		stroke.Transparency = 0.55
		stroke.Thickness = 1.2
	else
		stroke.Color = Color3.fromRGB(220, 228, 240)
		stroke.Transparency = 0.55
		stroke.Thickness = 1.2
	end
	stroke.Parent = container

	local modeLabel = Instance.new("TextLabel")
	modeLabel.Name = "ModeLabel"
	modeLabel.BackgroundTransparency = 1
	modeLabel.Position = UDim2.fromOffset(8, 2)
	modeLabel.Size = UDim2.new(1, -16, 0, 14)
	modeLabel.Font = Enum.Font.GothamBold
	modeLabel.Text = "[MODO: NORMAL]"
	modeLabel.TextSize = 10
	modeLabel.TextColor3 = Color3.fromRGB(185, 200, 220)
	modeLabel.TextStrokeTransparency = 0.45
	modeLabel.TextTruncate = Enum.TextTruncate.AtEnd
	modeLabel.Parent = container

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Position = UDim2.fromOffset(8, 16)
	nameLabel.Size = UDim2.new(1, -16, 0, 18)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = spawnConfig.Name
	nameLabel.TextSize = 12
	if spawnConfig.IsCounterDummy then
		nameLabel.TextColor3 = Color3.fromRGB(255, 134, 96)
	elseif spawnConfig.IsArmored then
		nameLabel.TextColor3 = Color3.fromRGB(255, 218, 108)
	else
		nameLabel.TextColor3 = Color3.fromRGB(244, 247, 255)
	end
	nameLabel.TextStrokeTransparency = 0.5
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = container

	local barTrack = Instance.new("Frame")
	barTrack.Name = "HealthTrack"
	barTrack.Position = UDim2.new(0, 8, 0, 38)
	barTrack.Size = UDim2.new(1, -16, 0, 18)
	barTrack.BackgroundColor3 = Color3.fromRGB(30, 34, 46)
	barTrack.BorderSizePixel = 0
	barTrack.Parent = container

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 5)
	trackCorner.Parent = barTrack

	local fill = Instance.new("Frame")
	fill.Name = "HealthFill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(56, 214, 118)
	fill.BorderSizePixel = 0
	fill.Parent = barTrack

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 5)
	fillCorner.Parent = fill

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HpText"
	hpLabel.BackgroundTransparency = 1
	hpLabel.Size = UDim2.fromScale(1, 1)
	hpLabel.Font = Enum.Font.GothamBold
	hpLabel.TextSize = 11
	hpLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	hpLabel.TextStrokeTransparency = 0.35
	hpLabel.ZIndex = 2
	hpLabel.Parent = barTrack

	local function getHealthColor(ratio: number): Color3
		if ratio > 0.55 then
			return Color3.fromRGB(56, 214, 118)
		elseif ratio > 0.25 then
			return Color3.fromRGB(255, 178, 46)
		else
			return Color3.fromRGB(242, 72, 86)
		end
	end

	local activeTween: Tween? = nil

	local function cancelActiveTween()
		if activeTween then
			activeTween:Cancel()
			activeTween = nil
		end
	end

	local function updateBar()
		local maxHp = math.max(1, humanoid.MaxHealth)
		local curHp = math.clamp(humanoid.Health, 0, maxHp)
		local ratio = curHp / maxHp
		hpLabel.Text = string.format("%d / %d", math.ceil(curHp), math.ceil(maxHp))
		cancelActiveTween()
		activeTween = TweenService:Create(
			fill,
			TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Size = UDim2.fromScale(ratio, 1),
				BackgroundColor3 = getHealthColor(ratio),
			}
		)
		activeTween:Play()
	end

	updateBar()
	local conn = humanoid.HealthChanged:Connect(updateBar)
	return conn, cancelActiveTween, modeLabel
end

local function updateDummyModeVisuals(record: DummyRecord, overrideText: string?, overrideColor: Color3?)
	local model = record.model
	local mode = record.trainingMode
	if model then
		model:SetAttribute("TrainingMode", mode)
		model:SetAttribute("IsCounterDummy", mode == "Contra-Ataque")
	end

	local label = record.modeLabel
	if label and label.Parent then
		if overrideText then
			label.Text = overrideText
			label.TextColor3 = overrideColor or Color3.fromRGB(115, 255, 168)
		elseif mode == "Defendendo" then
			if os.clock() < record.guardBreakUntil then
				label.Text = "[QUEBRADO! GUARD BREAK]"
				label.TextColor3 = Color3.fromRGB(255, 92, 68)
			else
				label.Text = "[DEFENDENDO — GUARD BREAK]"
				label.TextColor3 = Color3.fromRGB(88, 204, 255)
			end
		elseif mode == "Contra-Ataque" then
			label.Text = "[MODO: CONTRA-ATAQUE]"
			label.TextColor3 = Color3.fromRGB(255, 118, 72)
		else
			label.Text = "[MODO: NORMAL]"
			label.TextColor3 = Color3.fromRGB(185, 200, 220)
		end
	end

	local hl = record.defenseHighlight
	if hl and hl.Parent then
		hl.Enabled = (mode == "Defendendo") and (os.clock() >= record.guardBreakUntil)
	end
end

local function cleanupDummyRecord(record: DummyRecord)
	for _, fn in record.cleanupCallbacks do
		fn()
	end
	table.clear(record.cleanupCallbacks)

	for _, conn in record.connections do
		conn:Disconnect()
	end
	table.clear(record.connections)

	if record.defenseHighlight and record.defenseHighlight.Parent then
		record.defenseHighlight:Destroy()
	end
	record.defenseHighlight = nil
	record.modeLabel = nil

	if record.model then
		dummiesByModel[record.model] = nil
		if record.model.Parent then
			record.model:Destroy()
		end
		record.model = nil
	end
	record.humanoid = nil
	record.rootPart = nil
	record.recoveringFall = false
	record.isReturning = false
	record.isCountering = false
	record.guardBreakUntil = 0
	record.lastAttacker = nil
end

local spawnDummy: (record: DummyRecord) -> ()

local function scheduleDummyRespawn(record: DummyRecord)
	if record.respawning then
		return
	end
	record.respawning = true
	record.generation += 1
	local expectedGen = record.generation

	local oldModel = record.model
	if oldModel then
		dummiesByModel[oldModel] = nil
	end

	task.delay(record.spawnConfig.RespawnTime, function()
		if record.generation ~= expectedGen then
			return
		end
		cleanupDummyRecord(record)
		record.respawning = false
		spawnDummy(record)
	end)
end

spawnDummy = function(record: DummyRecord)
	cleanupDummyRecord(record)
	record.respawning = false
	record.lastHitTime = -100
	record.recoveringFall = false
	record.isReturning = false
	record.isCountering = false
	record.lastAttacker = nil

	local cfg = record.spawnConfig
	local colors = cfg.Colors
	local folder = ensureDummyFolder()

	local model = Instance.new("Model")
	model.Name = cfg.Name

	local spawnCFrame = CFrame.lookAt(cfg.Position, Vector3.new(CombatConfig.DummyLookTarget.X, cfg.Position.Y, CombatConfig.DummyLookTarget.Z))

	local function makeLimb(name: string, size: Vector3, color: Color3, canCollide: boolean, transparency: number?): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Color = color
		part.Material = cfg.Material
		part.Anchored = cfg.Anchored
		part.CanCollide = canCollide
		part.Transparency = transparency or 0
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = spawnCFrame
		part.Parent = model
		return part
	end

	local hrp = makeLimb("HumanoidRootPart", Vector3.new(2, 2, 1), colors.Torso, false, 1)
	local torso = makeLimb("Torso", Vector3.new(2, 2, 1), colors.Torso, true, 0)
	local head = makeLimb("Head", Vector3.new(2, 1, 1), colors.Head, true, 0)
	local leftArm = makeLimb("Left Arm", Vector3.new(1, 2, 1), colors.Arms, false, 0)
	local rightArm = makeLimb("Right Arm", Vector3.new(1, 2, 1), colors.Arms, false, 0)
	local leftLeg = makeLimb("Left Leg", Vector3.new(1, 2, 1), colors.Legs, false, 0)
	local rightLeg = makeLimb("Right Leg", Vector3.new(1, 2, 1), colors.Legs, false, 0)

	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	headMesh.Parent = head

	-- Motor6Ds padrão R6
	local rootRot = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	local rightRot = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	local leftRot = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

	createMotor6D("RootJoint", hrp, hrp, torso, rootRot, rootRot)
	createMotor6D("Neck", torso, torso, head, CFrame.new(0, 1, 0) * rootRot, CFrame.new(0, -0.5, 0) * rootRot)
	createMotor6D("Right Shoulder", torso, torso, rightArm, CFrame.new(1, 0.5, 0) * rightRot, CFrame.new(-0.5, 0.5, 0) * rightRot)
	createMotor6D("Left Shoulder", torso, torso, leftArm, CFrame.new(-1, 0.5, 0) * leftRot, CFrame.new(0.5, 0.5, 0) * leftRot)
	createMotor6D("Right Hip", torso, torso, rightLeg, CFrame.new(1, -1, 0) * rightRot, CFrame.new(0.5, 1, 0) * rightRot)
	createMotor6D("Left Hip", torso, torso, leftLeg, CFrame.new(-1, -1, 0) * leftRot, CFrame.new(-0.5, 1, 0) * leftRot)

	-- Posiciona limbs exatamente conforme os Motor6Ds
	head.CFrame = spawnCFrame * CFrame.new(0, 1.5, 0)
	leftArm.CFrame = spawnCFrame * CFrame.new(-1.5, 0, 0)
	rightArm.CFrame = spawnCFrame * CFrame.new(1.5, 0, 0)
	leftLeg.CFrame = spawnCFrame * CFrame.new(-0.5, -2, 0)
	rightLeg.CFrame = spawnCFrame * CFrame.new(0.5, -2, 0)

	attachDummyFaceAndTarget(head, torso, colors)
	attachNinjaHeadband(head, colors)
	if cfg.IsArmored then
		attachArmoredAccents(torso, leftArm, rightArm, colors)
	elseif cfg.IsCounterDummy then
		attachCounterDummyAccents(torso, leftArm, rightArm, colors)
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.MaxHealth = cfg.MaxHealth
	humanoid.Health = cfg.MaxHealth
	humanoid.WalkSpeed = CombatConfig.DummyReturnWalkSpeed
	humanoid.AutoRotate = true
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = true
	humanoid.Parent = model

	model.PrimaryPart = hrp
	CollectionService:AddTag(model, CombatConfig.DummyTag)
	model:SetAttribute("IsCombatDummy", true)
	model:SetAttribute("DummyName", cfg.Name)
	model:SetAttribute("IsCounterDummy", record.trainingMode == "Contra-Ataque")
	model:SetAttribute("TrainingMode", record.trainingMode)

	local defenseHighlight = Instance.new("Highlight")
	defenseHighlight.Name = "DummyDefenseHighlight"
	defenseHighlight.Adornee = model
	defenseHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
	defenseHighlight.FillColor = Color3.fromRGB(64, 184, 255)
	defenseHighlight.OutlineColor = Color3.fromRGB(168, 232, 255)
	defenseHighlight.FillTransparency = 0.84
	defenseHighlight.OutlineTransparency = 0.18
	defenseHighlight.Enabled = (record.trainingMode == "Defendendo")
	defenseHighlight.Parent = model

	local healthConn, cancelHealthTween, modeLabel = createDummyHealthBillboard(head, humanoid, cfg)
	table.insert(record.connections, healthConn)
	table.insert(record.cleanupCallbacks, cancelHealthTween)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DummyModePrompt"
	prompt.ActionText = "Alternar Modo"
	prompt.ObjectText = cfg.Name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.RequiresLineOfSight = false
	prompt.Parent = torso

	local promptConn = prompt.Triggered:Connect(function()
		if record.respawning or not record.humanoid or record.humanoid.Health <= 0 then
			return
		end
		record.isCountering = false
		if record.trainingMode == "Normal" then
			record.trainingMode = "Defendendo"
			record.guardBreakUntil = 0
			updateDummyModeVisuals(record)
		elseif record.trainingMode == "Defendendo" then
			record.trainingMode = "Contra-Ataque"
			record.guardBreakUntil = 0
			updateDummyModeVisuals(record)
		else
			-- "Contra-Ataque" -> "Resetar Vida" (restaura HP cheio e retorna a "Normal")
			record.trainingMode = "Normal"
			record.guardBreakUntil = 0
			record.recoveringFall = false
			record.humanoid.Health = record.humanoid.MaxHealth
			local expectedGen = record.generation
			updateDummyModeVisuals(record, "[VIDA RESETADA!]", Color3.fromRGB(98, 255, 162))
			task.delay(0.85, function()
				if record.generation == expectedGen and not record.respawning and record.trainingMode == "Normal" then
					updateDummyModeVisuals(record)
				end
			end)
		end
	end)
	table.insert(record.connections, promptConn)

	local diedConn = humanoid.Died:Connect(function()
		local killer = record.lastAttacker
		record.lastAttacker = nil
		if killer and killer.Parent == Players then
			local xpReward = getDummyXpReward(cfg)
			PlayerDataService.AddXp(killer, xpReward)
			PlayerDataService.IncrementDummiesDefeated(killer)
		end
		scheduleDummyRespawn(record)
	end)
	table.insert(record.connections, diedConn)

	model.Parent = folder
	if not cfg.Anchored then
		pcall(function()
			hrp:SetNetworkOwner(nil)
		end)
	end

	record.model = model
	record.humanoid = humanoid
	record.rootPart = hrp
	record.modeLabel = modeLabel
	record.defenseHighlight = defenseHighlight
	record.guardBreakUntil = 0
	dummiesByModel[model] = record
	updateDummyModeVisuals(record)
end

local function initDummies()
	ensureDummyFolder()
	for _, spawnCfg in CombatConfig.DummySpawns do
		local record: DummyRecord = {
			spawnConfig = spawnCfg,
			model = nil,
			humanoid = nil,
			rootPart = nil,
			modeLabel = nil,
			defenseHighlight = nil,
			connections = {},
			cleanupCallbacks = {},
			respawning = false,
			lastHitTime = -100,
			recoveringFall = false,
			isReturning = false,
			isCountering = false,
			lastCounterTime = -100,
			lastAttacker = nil,
			trainingMode = spawnCfg.IsCounterDummy and "Contra-Ataque" or "Normal",
			guardBreakUntil = 0,
			generation = 0,
		}
		table.insert(dummyRecords, record)
		spawnDummy(record)
	end

	-- Monitor único centralizado para recuperação após queda, retorno suave e orientação para DummyLookTarget
	task.spawn(function()
		while true do
			task.wait(0.25)
			local now = os.clock()
			for _, record in dummyRecords do
				if record.respawning then
					continue
				end
				local model = record.model
				local hum = record.humanoid
				local hrp = record.rootPart
				if not model or not model.Parent or not hum or not hrp or not hrp.Parent then
					scheduleDummyRespawn(record)
					continue
				end

				local spawnPos = record.spawnConfig.Position
				local dist = (hrp.Position - spawnPos).Magnitude
				if dist > CombatConfig.DummyMaxDistanceFromSpawn or hrp.Position.Y < CombatConfig.DummyFallDestroyY then
					scheduleDummyRespawn(record)
					continue
				end

				if not record.spawnConfig.Anchored and hum.Health > 0 then
					local humState = hum:GetState()
					-- Sempre garante recuperação se estiver em FallingDown (mesmo se recoveringFall já tiver sido limpo)
					if (record.recoveringFall or humState == Enum.HumanoidStateType.FallingDown)
						and (now - record.lastHitTime) >= CombatConfig.DummyFallRecoverTime
					then
						record.recoveringFall = false
						hum:ChangeState(Enum.HumanoidStateType.GettingUp)
					end

					if not record.recoveringFall
						and humState ~= Enum.HumanoidStateType.FallingDown
						and not record.isCountering
						and (now - record.lastHitTime) >= CombatConfig.DummyReturnDelay
					then
						if dist > CombatConfig.DummyReturnDistance then
							record.isReturning = true
							hum:MoveTo(Vector3.new(spawnPos.X, hrp.Position.Y, spawnPos.Z))
						else
							local lookTarget = Vector3.new(CombatConfig.DummyLookTarget.X, hrp.Position.Y, CombatConfig.DummyLookTarget.Z)
							local desiredDir = getHorizontalUnit(lookTarget - hrp.Position)
							local currentDir = getHorizontalUnit(hrp.CFrame.LookVector)
							if record.isReturning or currentDir:Dot(desiredDir) < 0.96 then
								record.isReturning = false
								hrp.CFrame = CFrame.lookAt(hrp.Position, lookTarget)
							end
						end
					end
				end
			end
		end
	end)
end

--------------------------------------------------------------------------------
-- Lógica central autoritativa: Clone das Sombras, Defesa, Dano, Knockback e Contra-Ataque
--------------------------------------------------------------------------------

local function applyKnockbackToTarget(
	targetModel: Model,
	targetHum: Humanoid,
	targetRoot: BasePart,
	targetPlayer: Player?,
	pushDir: Vector3,
	knockbackSpeed: number,
	upwardSpeed: number,
	isFinisher: boolean,
	wasBlocked: boolean
)
	local velocity = Vector3.new(pushDir.X * knockbackSpeed, upwardSpeed, pushDir.Z * knockbackSpeed)

	if targetPlayer then
		-- Jogador: envia knockback replicado (cliente aplica LinearVelocity curta) + fallback no servidor
		combatVFXRemote:FireClient(targetPlayer, "Knockback", velocity, isFinisher and not wasBlocked)
		targetRoot.AssemblyLinearVelocity = velocity
	else
		local dummyRec = dummiesByModel[targetModel]
		if targetRoot.Anchored then
			return
		end
		if isFinisher and not wasBlocked then
			targetHum:ChangeState(Enum.HumanoidStateType.FallingDown)
			if dummyRec then
				dummyRec.recoveringFall = true
			end
		end
		targetRoot.AssemblyLinearVelocity = velocity
		if isFinisher and not wasBlocked then
			targetRoot.AssemblyAngularVelocity = Vector3.new(pushDir.Z * 7, 4.5, -pushDir.X * 7)
		end
	end
end

local function isTooCloseToHumanoid(pos: Vector3, targetModel: Model, attackerRoot: BasePart?): boolean
	if attackerRoot and attackerRoot.Parent then
		local horiz = Vector2.new(pos.X - attackerRoot.Position.X, pos.Z - attackerRoot.Position.Z).Magnitude
		if horiz < 3.2 and math.abs(pos.Y - attackerRoot.Position.Y) < 5.0 then
			return true
		end
	end

	for _, record in dummyRecords do
		local dRoot = record.rootPart
		local dHum = record.humanoid
		if not record.respawning and dRoot and dRoot.Parent and dHum and dHum.Health > 0 and record.model ~= targetModel then
			local horiz = Vector2.new(pos.X - dRoot.Position.X, pos.Z - dRoot.Position.Z).Magnitude
			if horiz < 2.8 and math.abs(pos.Y - dRoot.Position.Y) < 4.5 then
				return true
			end
		end
	end

	return false
end

local function validateTeleportDestination(
	originPos: Vector3,
	desiredPos: Vector3,
	footHeight: number,
	targetModel: Model,
	pathIgnoreList: { Instance },
	finalIgnoreList: { Instance },
	attackerRoot: BasePart?,
	minMoveDist: number
): Vector3?
	local delta = Vector3.new(desiredPos.X - originPos.X, 0, desiredPos.Z - originPos.Z)
	if delta.Magnitude < minMoveDist then
		return nil
	end

	local dir = delta.Unit
	local targetDist = delta.Magnitude
	local checkPos = Vector3.new(desiredPos.X, originPos.Y, desiredPos.Z)

	-- Varredura Blockcast no trajeto (pés até cabeça) para não atravessar paredes, árvores, telhados ou dummies
	teleportRayParams.FilterDescendantsInstances = pathIgnoreList
	local sweepOrigin = originPos + Vector3.new(0, 0.3, 0)
	local sweepCFrame = CFrame.lookAt(sweepOrigin, sweepOrigin + dir)
	local sweepSize = Vector3.new(2.2, 3.4, 1.2)
	local blockHit = workspace:Blockcast(sweepCFrame, sweepSize, dir * targetDist, teleportRayParams)
	if blockHit then
		local clampedDist = blockHit.Distance - 2.8
		if clampedDist < minMoveDist then
			return nil
		end
		checkPos = Vector3.new(originPos.X + dir.X * clampedDist, originPos.Y, originPos.Z + dir.Z * clampedDist)
	end

	-- Verifica teto acima do destino para não subir por engano no topo de telhados/copas
	teleportRayParams.FilterDescendantsInstances = finalIgnoreList
	local ceilingHit = workspace:Raycast(checkPos, Vector3.new(0, 5.5, 0), teleportRayParams)
	local groundStartY = ceilingHit and math.min(checkPos.Y + 4.5, ceilingHit.Position.Y - 0.5) or (checkPos.Y + 4.5)
	local groundOrigin = Vector3.new(checkPos.X, math.max(checkPos.Y + 0.5, groundStartY), checkPos.Z)

	-- Verifica chão sólido e caminhável abaixo do destino (nunca void nem telhado íngreme)
	local groundHit = workspace:Raycast(groundOrigin, Vector3.new(0, -24, 0), teleportRayParams)
	if not groundHit then
		return nil
	end
	if groundHit.Normal.Y < 0.65 then
		return nil
	end
	if groundHit.Position.Y < (CombatConfig.DummyFallDestroyY + 10) then
		return nil
	end
	if math.abs(groundHit.Position.Y - (originPos.Y - footHeight)) > 12 then
		return nil
	end

	local groundModel = groundHit.Instance:FindFirstAncestorOfClass("Model")
	if groundModel and groundModel:FindFirstChildOfClass("Humanoid") then
		return nil
	end

	local finalPos = Vector3.new(checkPos.X, groundHit.Position.Y + footHeight, checkPos.Z)
	if not isFiniteVector3(finalPos) then
		return nil
	end

	if isTooCloseToHumanoid(finalPos, targetModel, attackerRoot) then
		return nil
	end

	-- Verifica espaço livre (2.4 x 4.0 x 2.4) sem colidir com paredes, árvores, telhados ou dummies
	teleportOverlapParams.FilterDescendantsInstances = finalIgnoreList
	local blockingParts = workspace:GetPartBoundsInBox(
		CFrame.new(finalPos + Vector3.new(0, 0.25, 0)),
		Vector3.new(2.4, 4.0, 2.4),
		teleportOverlapParams
	)
	for _, part in blockingParts do
		if part.CanCollide then
			return nil
		end
	end

	return finalPos
end

local TELEPORT_DISTANCE_SCALES = { 1.0, 0.78, 0.56, 0.38 }

local function computeShadowCloneTeleportCFrame(
	targetModel: Model,
	targetHum: Humanoid,
	targetRoot: BasePart,
	attackerRoot: BasePart?,
	pushDir: Vector3
): CFrame
	local dist = CombatConfig.ShadowCloneTeleportDistance
	local footHeight = getCharacterFootHeight(targetHum, targetRoot)
	local originPos = targetRoot.Position

	-- Lista final inclui dummies e atacante para nunca teleportar para dentro deles
	local finalIgnoreList: { Instance } = { targetModel }
	local throughAttackerIgnoreList: { Instance } = { targetModel }
	local towardAttackerDir: Vector3? = nil
	if attackerRoot and attackerRoot.Parent and attackerRoot.Parent:IsA("Model") then
		table.insert(throughAttackerIgnoreList, attackerRoot.Parent)
		towardAttackerDir = getHorizontalUnit(attackerRoot.Position - originPos, -pushDir)
	end

	local backward = -pushDir
	local right = Vector3.new(-pushDir.Z, 0, pushDir.X)

	type CandidateDir = { dir: Vector3, allowThroughAttacker: boolean }
	local directions: { CandidateDir } = {}
	if towardAttackerDir then
		-- Preferência 1: atrás do atacante (estilo anime!)
		table.insert(directions, { dir = towardAttackerDir, allowThroughAttacker = true })
	end
	table.insert(directions, { dir = backward, allowThroughAttacker = false })
	table.insert(directions, { dir = right, allowThroughAttacker = false })
	table.insert(directions, { dir = -right, allowThroughAttacker = false })
	table.insert(directions, { dir = (right + backward).Unit, allowThroughAttacker = false })
	table.insert(directions, { dir = (-right + backward).Unit, allowThroughAttacker = false })
	table.insert(directions, { dir = (right + pushDir).Unit, allowThroughAttacker = false })
	table.insert(directions, { dir = (-right + pushDir).Unit, allowThroughAttacker = false })
	table.insert(directions, { dir = pushDir, allowThroughAttacker = false })

	local chosenPos: Vector3? = nil
	for _, scale in TELEPORT_DISTANCE_SCALES do
		local scaledDist = dist * scale
		for _, entry in directions do
			local candidate = originPos + entry.dir * scaledDist
			local pathIgnore = entry.allowThroughAttacker and throughAttackerIgnoreList or finalIgnoreList
			local valid = validateTeleportDestination(
				originPos,
				candidate,
				footHeight,
				targetModel,
				pathIgnore,
				finalIgnoreList,
				attackerRoot,
				4.0
			)
			if valid then
				chosenPos = valid
				break
			end
		end
		if chosenPos then
			break
		end
	end

	-- Fallback curto seguro (7 studs lateral/recuo) caso tudo esteja bloqueado
	if not chosenPos then
		local shortOffsets = { right * 7, -right * 7, backward * 7, pushDir * 7 }
		for _, offset in shortOffsets do
			local valid = validateTeleportDestination(
				originPos,
				originPos + offset,
				footHeight,
				targetModel,
				finalIgnoreList,
				finalIgnoreList,
				attackerRoot,
				2.5
			)
			if valid then
				chosenPos = valid
				break
			end
		end
	end

	if not chosenPos then
		chosenPos = originPos
	end

	local lookPoint = attackerRoot
		and Vector3.new(attackerRoot.Position.X, chosenPos.Y, attackerRoot.Position.Z)
		or Vector3.new(originPos.X, chosenPos.Y, originPos.Z)

	if (lookPoint - chosenPos).Magnitude > 0.1 then
		return CFrame.lookAt(chosenPos, lookPoint)
	end
	return CFrame.new(chosenPos) * targetRoot.CFrame.Rotation
end

local function triggerShadowCloneSubstitution(
	targetPlayer: Player,
	targetState: PlayerCombatState,
	targetModel: Model,
	targetHum: Humanoid,
	targetRoot: BasePart,
	attackerRoot: BasePart?,
	pushDir: Vector3
)
	local wasFull = targetState.shadowCloneCharges >= CombatConfig.ShadowCloneMaxCharges
	targetState.shadowCloneCharges = math.max(0, targetState.shadowCloneCharges - 1)
	if wasFull or targetState.shadowCloneRechargeEnd <= 0 then
		targetState.shadowCloneRechargeEnd = workspace:GetServerTimeNow() + CombatConfig.ShadowCloneChargeCooldown
	end
	-- Caso já estivesse 1 -> 0, mantém o timer atual da primeira recarga rodando sem resetar
	syncShadowCloneAttributes(targetPlayer, targetState)

	targetState.shadowCloneInvulnUntil = os.clock() + CombatConfig.ShadowCloneInvulnDuration

	local oldCFrame = targetRoot.CFrame
	local newCFrame = computeShadowCloneTeleportCFrame(targetModel, targetHum, targetRoot, attackerRoot, pushDir)

	targetRoot.AssemblyLinearVelocity = Vector3.zero
	targetRoot.AssemblyAngularVelocity = Vector3.zero
	targetRoot.CFrame = newCFrame

	combatVFXRemote:FireAllClients("ShadowCloneTrigger", oldCFrame, newCFrame, targetPlayer)
end

type IncomingHitInfo = {
	targetModel: Model,
	targetHum: Humanoid,
	targetRoot: BasePart,
	targetPlayer: Player?,
	attackerPlayer: Player?,
	attackerRoot: BasePart?,
	damage: number,
	knockback: number,
	upwardKnockback: number,
	isFinisher: boolean,
	blockStaminaCost: number,
	breaksGuard: boolean?,
	hitPosition: Vector3?,
	pushDir: Vector3?,
	sourceType: string,
}

local applyIncomingHit: (info: IncomingHitInfo) -> boolean

local function tryTriggerCounterDummy(record: DummyRecord, attackerPlayer: Player)
	if record.trainingMode ~= "Contra-Ataque" or record.respawning or record.isCountering then
		return
	end
	local hum = record.humanoid
	local dummyRoot = record.rootPart
	if not hum or not dummyRoot or not dummyRoot.Parent or hum.Health <= 0 then
		return
	end

	local now = os.clock()
	if (now - record.lastCounterTime) < CombatConfig.CounterDummyCooldown then
		return
	end

	record.isCountering = true
	record.lastCounterTime = now
	local expectedGen = record.generation

	-- Orienta o Dummy para encarar o atacante durante o aviso
	local _, _, initialAttackerRoot = getAliveCharacter(attackerPlayer)
	if initialAttackerRoot and not record.spawnConfig.Anchored and not record.recoveringFall then
		local lookAtPos = Vector3.new(initialAttackerRoot.Position.X, dummyRoot.Position.Y, initialAttackerRoot.Position.Z)
		if (lookAtPos - dummyRoot.Position).Magnitude > 0.1 then
			dummyRoot.CFrame = CFrame.lookAt(dummyRoot.Position, lookAtPos)
		end
	end

	combatVFXRemote:FireAllClients("DummyCounterTelegraph", dummyRoot)

	task.delay(CombatConfig.CounterDummyTelegraphDuration, function()
		if record.generation ~= expectedGen or record.respawning then
			record.isCountering = false
			return
		end
		local curHum = record.humanoid
		local curRoot = record.rootPart
		if not curHum or not curRoot or not curRoot.Parent or curHum.Health <= 0 then
			record.isCountering = false
			return
		end

		local attackerChar, attackerHum, attackerRoot = getAliveCharacter(attackerPlayer)
		if attackerChar and attackerHum and attackerRoot then
			local dist = (attackerRoot.Position - curRoot.Position).Magnitude
			if dist <= CombatConfig.CounterDummyRange then
				local lookAtPos = Vector3.new(attackerRoot.Position.X, curRoot.Position.Y, attackerRoot.Position.Z)
				if not record.spawnConfig.Anchored and (lookAtPos - curRoot.Position).Magnitude > 0.1 then
					curRoot.CFrame = CFrame.lookAt(curRoot.Position, lookAtPos)
				end
				applyIncomingHit({
					targetModel = attackerChar,
					targetHum = attackerHum,
					targetRoot = attackerRoot,
					targetPlayer = attackerPlayer,
					attackerPlayer = nil,
					attackerRoot = curRoot,
					damage = CombatConfig.CounterDummyDamage,
					knockback = CombatConfig.CounterDummyKnockback,
					upwardKnockback = CombatConfig.CounterDummyUpwardKnockback,
					isFinisher = false,
					blockStaminaCost = CombatConfig.BlockHitStaminaCost,
					sourceType = "Counter",
				})
			end
		end

		record.isCountering = false
	end)
end

applyIncomingHit = function(info: IncomingHitInfo): boolean
	if info.targetHum.Health <= 0 then
		return false
	end
	if info.targetModel:FindFirstChildOfClass("ForceField") then
		return false
	end
	if info.attackerPlayer and info.targetPlayer then
		local isDuel = info.attackerPlayer:GetAttribute("DuelOpponentUserId") == info.targetPlayer.UserId
			and info.targetPlayer:GetAttribute("DuelOpponentUserId") == info.attackerPlayer.UserId
		if not isDuel then
			local targetSafe = G2Config.IsInSafeZone(info.targetRoot.Position)
			local attackerSafe = G2Config.IsInSafeZone(info.attackerRoot.Position)
			if targetSafe or attackerSafe then
				return false
			end
		end
	end

	local now = os.clock()
	local targetPlayer = info.targetPlayer
	local targetState = targetPlayer and playerStates[targetPlayer] or nil

	local fallbackLook = info.targetRoot.CFrame.LookVector
	local pushDir: Vector3
	if info.pushDir and info.pushDir.Magnitude > 0.001 then
		pushDir = getHorizontalUnit(info.pushDir, fallbackLook)
	elseif info.attackerRoot then
		pushDir = getHorizontalUnit(info.targetRoot.Position - info.attackerRoot.Position, info.attackerRoot.CFrame.LookVector)
	else
		pushDir = getHorizontalUnit(-fallbackLook)
	end

	local hitPosition = info.hitPosition
	if not hitPosition then
		if info.attackerRoot then
			local toAttacker = info.attackerRoot.Position - info.targetRoot.Position
			local contactOffset = toAttacker.Magnitude > 0.05 and toAttacker.Unit * 1.1 or Vector3.zero
			hitPosition = info.targetRoot.Position + contactOffset + Vector3.new(0, 0.35, 0)
		else
			hitPosition = info.targetRoot.Position + Vector3.new(0, 0.35, 0)
		end
	end

	-- 1. Micro i-frame pós-substituição
	if targetPlayer and targetState and now < targetState.shadowCloneInvulnUntil then
		return false
	end

	local wasBlocked = false
	local guardBroken = false
	local finalDamage = info.damage
	local knockbackMult = 1

	-- 2. Resolução defensiva com RMB (Mouse 2): Perfect Guard -> Clone Automático -> Guard Break / Bloqueio Normal
	if targetPlayer and targetState and targetState.isBlocking then
		-- A) Perfect Guard / Parry
		if (now - targetState.blockStartTime) <= CombatConfig.PerfectGuardWindow then
			combatVFXRemote:FireClient(targetPlayer, "PerfectGuard", CombatConfig.PerfectGuardStaminaRestore)
			combatVFXRemote:FireAllClients("PerfectGuardVFX", info.targetRoot, hitPosition, targetPlayer)
			return true
		end

		-- B) Clone das Sombras Automático (2 cargas sequenciais)
		if targetState.shadowCloneCharges >= 1 then
			triggerShadowCloneSubstitution(
				targetPlayer,
				targetState,
				info.targetModel,
				info.targetHum,
				info.targetRoot,
				info.attackerRoot,
				pushDir
			)
			return true
		end

		-- C) Guard Break Imediato (ataque pesado carregado) ou Bloqueio Normal (0/2 cargas)
		if info.breaksGuard == true then
			guardBroken = true
			setBlockingState(targetPlayer, targetState, false)
			finalDamage = math.max(1, math.round(info.damage * 0.5))
			knockbackMult = 0.85
		else
			wasBlocked = true
			finalDamage = math.max(1, math.round(info.damage * CombatConfig.BlockDamageMultiplier))
			knockbackMult = CombatConfig.BlockKnockbackMultiplier
		end
	end

	-- Dano não bloqueado interrompe carga do ataque pesado no servidor
	if not wasBlocked and targetPlayer and targetState then
		targetState.heavyChargeStartTime = -100
	end

	local dummyRec = dummiesByModel[info.targetModel]
	if dummyRec then
		dummyRec.lastHitTime = now
		if info.attackerPlayer then
			dummyRec.lastAttacker = info.attackerPlayer
		end

		-- Dummy de treino no modo Defendendo (permite testar Guard Break solo)
		if not targetPlayer and dummyRec.trainingMode == "Defendendo" and now >= dummyRec.guardBreakUntil then
			if info.breaksGuard == true then
				guardBroken = true
				dummyRec.guardBreakUntil = now + 2.5
				finalDamage = math.max(1, math.round(info.damage * 0.5))
				knockbackMult = 1.2
				local expectedGen = dummyRec.generation
				updateDummyModeVisuals(dummyRec)
				task.delay(2.55, function()
					if dummyRec.generation == expectedGen and not dummyRec.respawning then
						updateDummyModeVisuals(dummyRec)
					end
				end)
			else
				wasBlocked = true
				finalDamage = math.max(1, math.round(info.damage * 0.25))
				knockbackMult = CombatConfig.BlockKnockbackMultiplier
			end
		end
	end

	info.targetHum:TakeDamage(finalDamage)

	if wasBlocked and targetPlayer then
		combatVFXRemote:FireClient(targetPlayer, "BlockedHit", info.blockStaminaCost, info.isFinisher)
	end

	applyKnockbackToTarget(
		info.targetModel,
		info.targetHum,
		info.targetRoot,
		targetPlayer,
		pushDir,
		info.knockback * knockbackMult,
		info.upwardKnockback * knockbackMult,
		info.isFinisher,
		wasBlocked
	)

	combatVFXRemote:FireAllClients(
		"Hit",
		info.targetRoot,
		finalDamage,
		info.isFinisher,
		hitPosition,
		wasBlocked,
		info.attackerPlayer
	)

	if guardBroken then
		if targetPlayer then
			if targetState then
				targetState.guardBreakUntil = now + CombatConfig.GuardBreakStunDuration
			end
			combatVFXRemote:FireClient(targetPlayer, "ForceGuardBreak")
		end
		combatVFXRemote:FireAllClients("GuardBreakVFX", info.targetRoot, hitPosition)
	end

	if dummyRec and dummyRec.trainingMode == "Contra-Ataque" and info.attackerPlayer and info.targetHum.Health > 0 then
		tryTriggerCounterDummy(dummyRec, info.attackerPlayer)
	end

	return true
end

--------------------------------------------------------------------------------
-- Combate Taijutsu (Slot 1/A Leve, Slot 2/B Pesado + Ataque Carregado)
--------------------------------------------------------------------------------

local function getG1DamageMultiplier(player: Player, masteryKey: string): number
	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		return 1
	end
	local masteryLevel = G1Config.GetMasteryLevel(profile.RPG.Mastery[masteryKey] or 0)
	local masteryBonus = masteryLevel * 0.02
	local taijutsuBonus = math.max(0, profile.RPG.Stats.Taijutsu - 5) * 0.01
	local equipmentBonusAttr = player:GetAttribute("EquipmentBonusTaijutsu")
	local equipmentBonus = if typeof(equipmentBonusAttr) == "number" then equipmentBonusAttr * 0.01 else 0
	local classBonus = if profile.Progression.StarterClass == "Taijutsu" then 0.05 else 0
	return 1 + masteryBonus + taijutsuBonus + equipmentBonus + classBonus
end

local function performMeleeHitbox(
	player: Player,
	character: Model,
	rootPart: BasePart,
	baseRange: number,
	range: number,
	damage: number,
	knockback: number,
	upwardKnockback: number,
	isFinisher: boolean,
	blockStaminaCost: number,
	breaksGuard: boolean
)
	local extraRange = math.max(0, range - baseRange)
	local boxSize = CombatConfig.HitboxSize + Vector3.new(0, 0, extraRange)
	local boxCFrame = rootPart.CFrame * CFrame.new(0, 0, -(CombatConfig.HitboxForwardOffset + extraRange * 0.5))

	combatOverlapParams.FilterDescendantsInstances = { character }
	local parts = workspace:GetPartBoundsInBox(boxCFrame, boxSize, combatOverlapParams)
	local hitHumanoids: { [Humanoid]: boolean } = {}

	for _, part in parts do
		local targetModel = part:FindFirstAncestorOfClass("Model")
		if not targetModel or targetModel == character then
			continue
		end

		local targetHum = targetModel:FindFirstChildOfClass("Humanoid")
		if not targetHum or targetHum.Health <= 0 or hitHumanoids[targetHum] then
			continue
		end

		local targetRoot = targetModel:FindFirstChild("HumanoidRootPart")
		if not targetRoot or not targetRoot:IsA("BasePart") then
			continue
		end

		hitHumanoids[targetHum] = true

		-- Raycast rápido de linha de visão para evitar atravessar paredes sólidas
		if not hasLineOfSight(rootPart.Position, targetRoot.Position, character, targetModel) then
			continue
		end

		local targetPlayer = Players:GetPlayerFromCharacter(targetModel)
		local masteryKey = if isFinisher then "TaijutsuHeavy" else "TaijutsuLight"
		local scaledDamage = math.round(damage * getG1DamageMultiplier(player, masteryKey))
		local didHit = applyIncomingHit({
			targetModel = targetModel,
			targetHum = targetHum,
			targetRoot = targetRoot,
			targetPlayer = targetPlayer,
			attackerPlayer = player,
			attackerRoot = rootPart,
			damage = scaledDamage,
			knockback = knockback,
			upwardKnockback = upwardKnockback,
			isFinisher = isFinisher,
			blockStaminaCost = blockStaminaCost,
			breaksGuard = breaksGuard,
			sourceType = "Taijutsu",
		})
		if didHit then
			PlayerDataService.AddMastery(player, masteryKey, if isFinisher then 18 else 12)
		end
	end
end

local function handleAttack(player: Player, state: PlayerCombatState, rawMode: any)
	local character, _, rootPart = getAliveCharacter(player)
	if not character or not rootPart then
		return
	end
	if state.isBlocking then
		return
	end

	local now = os.clock()
	if now < state.nextAttackAllowedAt then
		return
	end

	local mode = (rawMode == "Heavy") and "Heavy" or "Light"
	local style = getFightingStyle(state.equippedStyleId)
	local comboTable = (mode == "Heavy") and style.HeavyCombo or style.LightCombo

	if state.heavyChargeStartTime > 0 then
		state.heavyChargeStartTime = -100
	end

	if (now - state.lastAttackTime) > CombatConfig.ComboResetTime or state.lastAttackMode ~= mode then
		state.comboIndex = 0
	end
	state.lastAttackMode = mode

	local nextIndex = (state.comboIndex % #comboTable) + 1
	local hitCfg = comboTable[nextIndex]
	state.comboIndex = nextIndex
	state.lastAttackTime = now
	state.nextAttackAllowedAt = now + math.max(0.08, hitCfg.Cooldown - CombatConfig.ServerCooldownTolerance)

	combatVFXRemote:FireAllClients("Swing", player, hitCfg.AnimHitIndex or nextIndex)

	local baseRange = style.LightCombo[1].Range
	local blockStaminaCost = hitCfg.IsFinisher and CombatConfig.BlockFinisherStaminaCost or CombatConfig.BlockHitStaminaCost
	performMeleeHitbox(
		player,
		character,
		rootPart,
		baseRange,
		hitCfg.Range,
		hitCfg.Damage,
		hitCfg.Knockback,
		hitCfg.UpwardKnockback,
		hitCfg.IsFinisher,
		blockStaminaCost,
		false
	)
end

local function handleHeavyChargeStart(player: Player, state: PlayerCombatState)
	local character, _, rootPart = getAliveCharacter(player)
	if not character or not rootPart then
		return
	end
	if state.isBlocking then
		return
	end

	local now = os.clock()
	if now < state.nextAttackAllowedAt then
		return
	end
	if state.heavyChargeStartTime > 0 then
		return
	end

	state.heavyChargeStartTime = now
end

local function handleHeavyChargeCancel(state: PlayerCombatState)
	state.heavyChargeStartTime = -100
end

local function handleHeavyChargeRelease(player: Player, state: PlayerCombatState)
	local character, _, rootPart = getAliveCharacter(player)
	if not character or not rootPart then
		state.heavyChargeStartTime = -100
		return
	end
	if state.isBlocking or state.heavyChargeStartTime <= 0 then
		state.heavyChargeStartTime = -100
		return
	end

	local now = os.clock()
	local chargeStart = state.heavyChargeStartTime
	state.heavyChargeStartTime = -100

	local style = getFightingStyle(state.equippedStyleId)
	local hc = style.HeavyCharge
	local chargeRatio = math.clamp((now - chargeStart) / hc.MaxChargeTime, 0, 1)
	local damage = math.round(hc.MinDamage + (hc.MaxDamage - hc.MinDamage) * chargeRatio)
	local breaksGuard = chargeRatio >= hc.GuardBreakThreshold

	state.comboIndex = 0
	state.lastAttackMode = "Heavy"
	state.lastAttackTime = now
	state.nextAttackAllowedAt = now + math.max(0.12, hc.Cooldown - CombatConfig.ServerCooldownTolerance)

	combatVFXRemote:FireAllClients("Swing", player, hc.AnimHitIndex)

	local baseRange = style.LightCombo[1].Range
	performMeleeHitbox(
		player,
		character,
		rootPart,
		baseRange,
		hc.Range,
		damage,
		hc.Knockback,
		hc.UpwardKnockback,
		true,
		CombatConfig.BlockFinisherStaminaCost,
		breaksGuard
	)
end

--------------------------------------------------------------------------------
-- Arremesso de Shuriken (Slot 3/C) autoritativo com Raycast passo-a-passo
--------------------------------------------------------------------------------

type ActiveShuriken = {
	id: number,
	owner: Player,
	ownerCharacter: Model,
	position: Vector3,
	direction: Vector3,
	speed: number,
	distanceTraveled: number,
	maxRange: number,
	damage: number,
	knockback: number,
	upwardKnockback: number,
}

local activeShurikens: { ActiveShuriken } = {}
local nextShurikenId = 0

local TARGET_FACE_NAMES: { [string]: boolean } = {
	TargetFace = true,
	TargetRingRed = true,
	TargetRingWhite = true,
	TargetBullseye = true,
}

local function findShurikenTargetCenter(inst: BasePart): (BasePart?, Vector3?)
	if inst:GetAttribute("IsShurikenTarget") == true then
		return inst, inst.Position
	end
	local model = inst:FindFirstAncestorOfClass("Model")
	if model and string.sub(model.Name, 1, 14) == "ShurikenTarget" then
		if not TARGET_FACE_NAMES[inst.Name] then
			return nil, nil
		end
		local facePart = model:FindFirstChild("TargetFace")
		if facePart and facePart:IsA("BasePart") then
			return facePart, facePart.Position
		end
		for _, desc in model:GetDescendants() do
			if desc:IsA("BasePart") and desc:GetAttribute("IsShurikenTarget") == true then
				return desc, desc.Position
			end
		end
		return inst, inst.Position
	end
	return nil, nil
end

local function raycastShurikenStep(origin: Vector3, stepVec: Vector3, ownerCharacter: Model): RaycastResult?
	local ignoreList: { Instance } = { ownerCharacter }
	for _ = 1, 4 do
		shurikenRayParams.FilterDescendantsInstances = ignoreList
		local hit = workspace:Raycast(origin, stepVec, shurikenRayParams)
		if not hit then
			return nil
		end

		local inst = hit.Instance
		if inst:GetAttribute("IsShurikenTarget") == true then
			return hit
		end
		local hitModel = inst:FindFirstAncestorOfClass("Model")
		if hitModel and (hitModel:FindFirstChildOfClass("Humanoid") or string.sub(hitModel.Name, 1, 14) == "ShurikenTarget") then
			return hit
		end

		-- Ignora superfícies não-colidíveis sem Humanoid (ex.: água, zonas transparentes)
		if not inst.CanCollide then
			table.insert(ignoreList, inst)
			continue
		end

		return hit
	end
	return nil
end

local function handleThrowShuriken(player: Player, state: PlayerCombatState, rawAimDir: any)
	local character, _, rootPart = getAliveCharacter(player)
	if not character or not rootPart then
		return
	end
	if state.isBlocking then
		return
	end

	local now = os.clock()
	if now < state.nextShurikenAllowedAt then
		return
	end

	if not isFiniteVector3(rawAimDir) or rawAimDir.Magnitude < 0.001 then
		return
	end
	local aimDir = rawAimDir.Unit

	local throwable = getThrowable(state.equippedThrowableId)
	state.nextShurikenAllowedAt = now + math.max(0.1, throwable.Cooldown - CombatConfig.ServerCooldownTolerance)

	nextShurikenId += 1
	local projId = nextShurikenId
	local startPos = rootPart.Position + Vector3.new(0, 0.9, 0) + aimDir * 2.1

	table.insert(activeShurikens, {
		id = projId,
		owner = player,
		ownerCharacter = character,
		position = startPos,
		direction = aimDir,
		speed = throwable.Speed,
		distanceTraveled = 0,
		maxRange = throwable.Range,
		damage = throwable.Damage,
		knockback = throwable.Knockback,
		upwardKnockback = throwable.UpwardKnockback,
	})

	combatVFXRemote:FireAllClients(
		"ShurikenThrow",
		player,
		startPos,
		aimDir,
		throwable.Speed,
		throwable.Range,
		projId
	)
end

RunService.Heartbeat:Connect(function(dt: number)
	-- Recarga sequencial das cargas do Clone das Sombras (uma barrinha por vez)
	local serverNow = workspace:GetServerTimeNow()
	local maxCharges = CombatConfig.ShadowCloneMaxCharges
	local chargeCooldown = CombatConfig.ShadowCloneChargeCooldown
	for player, state in playerStates do
		if player.Parent == Players and state.shadowCloneCharges < maxCharges and state.shadowCloneRechargeEnd > 0 then
			if serverNow >= state.shadowCloneRechargeEnd then
				state.shadowCloneCharges += 1
				if state.shadowCloneCharges >= maxCharges then
					state.shadowCloneCharges = maxCharges
					state.shadowCloneRechargeEnd = 0
				else
					state.shadowCloneRechargeEnd += chargeCooldown
				end
				syncShadowCloneAttributes(player, state)
			end
		end
	end

	if #activeShurikens == 0 then
		return
	end

	local clampedDt = math.min(dt, 0.1)
	for i = #activeShurikens, 1, -1 do
		local proj = activeShurikens[i]
		local remaining = proj.maxRange - proj.distanceTraveled
		local stepDist = math.min(proj.speed * clampedDt, remaining)
		if stepDist <= 0.001 then
			table.remove(activeShurikens, i)
			continue
		end

		local stepVec = proj.direction * stepDist
		local hit = raycastShurikenStep(proj.position, stepVec, proj.ownerCharacter)
		if hit then
			local targetModel = hit.Instance:FindFirstAncestorOfClass("Model")
			local targetHum = targetModel and targetModel:FindFirstChildOfClass("Humanoid") or nil
			local targetRoot = targetModel and targetModel:FindFirstChild("HumanoidRootPart") or nil
			local isValidHumanoid = targetModel ~= nil
				and targetModel ~= proj.ownerCharacter
				and targetHum ~= nil
				and targetHum.Health > 0
				and targetRoot ~= nil
				and targetRoot:IsA("BasePart")

			if isValidHumanoid and targetModel and targetHum and targetRoot and targetRoot:IsA("BasePart") then
				local targetPlayer = Players:GetPlayerFromCharacter(targetModel)
				local _, _, ownerRoot = getAliveCharacter(proj.owner)
				local masteryKey = "Shuriken"
				local profile = PlayerDataService.GetProfile(proj.owner)
				local masteryLevel = if profile then G1Config.GetMasteryLevel(profile.RPG.Mastery[masteryKey] or 0) else 0
				local classBonus = if profile and profile.Progression.StarterClass == "Armamento" then 0.05 else 0
				local scaledDamage = math.round(proj.damage * (1 + masteryLevel * 0.02 + classBonus))
				local didHit = applyIncomingHit({
					targetModel = targetModel,
					targetHum = targetHum,
					targetRoot = targetRoot,
					targetPlayer = targetPlayer,
					attackerPlayer = proj.owner,
					attackerRoot = ownerRoot,
					damage = scaledDamage,
					knockback = proj.knockback,
					upwardKnockback = proj.upwardKnockback,
					isFinisher = false,
					blockStaminaCost = CombatConfig.BlockShurikenStaminaCost,
					breaksGuard = false,
					hitPosition = hit.Position,
					pushDir = getHorizontalUnit(proj.direction),
					sourceType = "Shuriken",
				})
				if didHit then
					PlayerDataService.AddMastery(proj.owner, masteryKey, 10)
				end
				combatVFXRemote:FireAllClients("ShurikenHit", hit.Position, hit.Normal, true, proj.id)
			else
				local targetPart, centerPos = findShurikenTargetCenter(hit.Instance)
				if targetPart and centerPos then
					local distFromCenter = (hit.Position - centerPos).Magnitude
					local isBullseye = distFromCenter <= 0.9
					local scoreText = isBullseye and "NA MOSCA! +100" or "ALVO! +50"
					combatVFXRemote:FireAllClients("ShurikenTargetHit", hit.Position, isBullseye, scoreText)
					QuestBridge.ReportObjective(proj.owner, "ShurikenTarget", 1)

					local origColorAttr = targetPart:GetAttribute("_OrigTargetColor")
					local origColor: Color3 = if typeof(origColorAttr) == "Color3" then origColorAttr else targetPart.Color
					if typeof(origColorAttr) ~= "Color3" then
						targetPart:SetAttribute("_OrigTargetColor", origColor)
					end
					local prevToken = targetPart:GetAttribute("_FlashToken")
					local token = (if typeof(prevToken) == "number" then prevToken else 0) + 1
					targetPart:SetAttribute("_FlashToken", token)
					targetPart.Color = isBullseye and Color3.fromRGB(255, 214, 52) or Color3.fromRGB(82, 232, 255)
					task.delay(0.25, function()
						if targetPart.Parent and targetPart:GetAttribute("_FlashToken") == token then
							targetPart.Color = origColor
						end
					end)
				end
				combatVFXRemote:FireAllClients("ShurikenHit", hit.Position, hit.Normal, false, proj.id)
			end

			table.remove(activeShurikens, i)
			continue
		end

		proj.position += stepVec
		proj.distanceTraveled += stepDist
		if proj.distanceTraveled >= proj.maxRange then
			table.remove(activeShurikens, i)
		end
	end
end)

--------------------------------------------------------------------------------
-- Despachante de Rede e Inicialização
--------------------------------------------------------------------------------

combatActionRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any)
	if typeof(action) ~= "string" then
		return
	end

	local state = getOrCreateState(player)

	if os.clock() < state.guardBreakUntil then
		if action == "HeavyChargeCancel" then
			handleHeavyChargeCancel(state)
		elseif action == "Block" and arg1 == false then
			setBlockingState(player, state, false)
		end
		return
	end

	if action == "Block" then
		if typeof(arg1) ~= "boolean" then
			return
		end
		if arg1 then
			state.heavyChargeStartTime = -100
			local _, _, rootPart = getAliveCharacter(player)
			if not rootPart then
				setBlockingState(player, state, false)
				return
			end
		end
		setBlockingState(player, state, arg1)
	elseif action == "Attack" then
		handleAttack(player, state, arg1)
	elseif action == "HeavyChargeStart" then
		handleHeavyChargeStart(player, state)
	elseif action == "HeavyChargeCancel" then
		handleHeavyChargeCancel(state)
	elseif action == "HeavyChargeRelease" then
		handleHeavyChargeRelease(player, state)
	elseif action == "ThrowShuriken" then
		handleThrowShuriken(player, state, arg1)
	end
end)

CombatBridge.Register(function(params: CombatBridge.NpcHitParams): boolean
	local targetPlayer = Players:GetPlayerFromCharacter(params.targetModel)
	return applyIncomingHit({
		targetModel = params.targetModel,
		targetHum = params.targetHum,
		targetRoot = params.targetRoot,
		targetPlayer = targetPlayer,
		attackerPlayer = nil,
		attackerRoot = params.attackerRoot,
		damage = params.damage,
		knockback = params.knockback,
		upwardKnockback = params.upwardKnockback,
		isFinisher = params.isFinisher,
		blockStaminaCost = params.blockStaminaCost,
		breaksGuard = params.breaksGuard,
		hitPosition = params.hitPosition,
		pushDir = params.pushDir,
		sourceType = params.sourceType,
	})
end)

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

task.spawn(initDummies)
