-- MovementController.client.luau
-- Máquina de estados completa da movimentação shinobi, Chakra, Stamina, VFX locais/replicados
-- e câmera dinâmica. Exporta estado em atributos do LocalPlayer para desacoplamento com a HUD.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Spring = require(SharedFolder:WaitForChild("Spring"))
local VfxBudget = require(SharedFolder:WaitForChild("VfxBudget"))
local fovSpring = Spring.newNumber(MovementConfig.DefaultFOV, 0.92, 6.2)
local moveShakeSpring = Spring.newVector3(Vector3.zero, 0.6, 15)

local shinobiSound: any = nil
task.spawn(function()
	local sharedFolder = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 10)
	if not sharedFolder then
		return
	end
	local mod = sharedFolder:FindFirstChild("ShinobiSound") or sharedFolder:WaitForChild("ShinobiSound", 10)
	if mod and mod:IsA("ModuleScript") then
		local ok, loaded = pcall(require, mod)
		if ok and type(loaded) == "table" then
			shinobiSound = loaded
		end
	end
end)

local function playSfx(soundName: string, ...: any)
	if shinobiSound and type(shinobiSound.Play) == "function" then
		pcall(shinobiSound.Play, soundName, ...)
	end
end

local SoundService = game:GetService("SoundService")

local function startSfxLoop(soundName: string, parent: Instance?)
	if shinobiSound and type(shinobiSound.StartLoop) == "function" then
		local targetParent: Instance = parent or currentRootPart or SoundService
		pcall(shinobiSound.StartLoop, soundName, targetParent)
	end
end

local function stopSfxLoop(soundName: string)
	if shinobiSound and type(shinobiSound.StopLoop) == "function" then
		pcall(shinobiSound.StopLoop, soundName)
	end
end

local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera
local rng = Random.new()

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

-- Pasta local para VFX temporários (não replicada)
local localVfxFolder = workspace:FindFirstChild("LocalMovementVFX") :: Folder?
if not localVfxFolder then
	local folder = Instance.new("Folder")
	folder.Name = "LocalMovementVFX"
	folder.Parent = workspace
	localVfxFolder = folder
end

-- Referências de rede (conectadas de forma assíncrona para não bloquear o cliente)
local movementActionRemote: RemoteEvent? = nil
local movementVFXRemote: RemoteEvent? = nil

-- Recursos e toggles
local stamina = MovementConfig.MaxStamina
local chakra = MovementConfig.MaxChakra
local maxStamina = MovementConfig.MaxStamina
local maxChakra = MovementConfig.MaxChakra
local isExhausted = false
local lastStaminaSpendTime = -100
local lastChakraSpendTime = -100

local chakraControlActive = MovementConfig.DefaultChakraControlActive
local cameraPresets = MovementConfig.CameraPresets
local cameraPresetIndex = math.clamp(MovementConfig.DefaultCameraPresetIndex or 3, 1, #cameraPresets)

-- Inputs e corrida progressiva automática (sem Shift)
local continuousMoveTime = 0
local progressiveSprintAlpha = 0
local isChargeHeld = false
local isSpaceHeld = false
local wasMenuOpen = false

local function isMenuOpen(): boolean
	return localPlayer:GetAttribute("IsMenuOpen") == true
end

-- Máquina de estados
type MovementState =
	"Idle"
	| "Walk"
	| "Sprint"
	| "Dash"
	| "Slide"
	| "Airborne"
	| "WallRun"
	| "LedgeVault"
	| "WaterWalk"
	| "ChargeChakra"

local movementState: MovementState = "Idle"
local isSprinting = false
local isDashing = false
local isSliding = false
local isNinjaRolling = false
local isWallRunning = false
local isVaulting = false
local isWaterWalking = false
local isWaterSprinting = false
local isChargingChakra = false

-- Timers e cooldowns
local dashEndTime = 0
local dashCooldownEnd = 0
local dashDirection = Vector3.new(0, 0, -1)
local airDashAvailable = MovementConfig.AirDashMaxPerAir or 1

local slideStartTime = 0
local slideEndTime = 0
local slideCooldownEnd = 0
local slideDirection = Vector3.new(0, 0, -1)

local ninjaRollStartTime = 0
local ninjaRollEndTime = 0
local ninjaRollDirection = Vector3.new(0, 0, -1)

local wallRunNormal = Vector3.new(0, 0, 1)
local wallRunReenterBlockedUntil = 0

local vaultEndTime = 0
local vaultCooldownEnd = 0
local vaultDirection = Vector3.new(0, 0, -1)
local vaultTargetTopY = 0

local chargeStartTime = 0
local chargeLoopPlaying = false
local lastWaterRippleTime = 0
local lastFootstepTime = 0
local lastWaterStepTime = 0

-- Salto Ninja, Pulo Carregado (Espaço), Pulo Duplo & queda
local wasAirborne = false
local airStartTime = 0
local peakAirY = 0
local spacePressedAt = 0
local ninjaJumpPending = false
local ninjaJumpAppliedThisAir = false
local hasDoubleJump = true

local jumpHoldPending = false
local jumpHoldStart = 0
local isChargingJump = false
local jumpChargeAlpha = 0
local isChakraJumpActive = false

-- Referências do personagem atual
local currentCharacter: Model? = nil
local currentHumanoid: Humanoid? = nil
local currentRootPart: BasePart? = nil
local currentFootOffset = 3.0

-- Conexões por personagem (todas limpas em cleanupCharacter)
local charConnections: { RBXScriptConnection } = {}

-- Instâncias temporárias de física
local moveAttachment: Attachment? = nil
local activeLinearVelocity: LinearVelocity? = nil
local activeAlignOrientation: AlignOrientation? = nil
local localWaterSupport: Part? = nil

-- VFX persistentes do personagem local
local sprintDustAttachment: Attachment? = nil
local sprintDustEmitter: ParticleEmitter? = nil

type FootChakraFx = {
	attachment: Attachment,
	emitter: ParticleEmitter,
	sparkEmitter: ParticleEmitter,
	light: PointLight,
}
local footChakraEffects: { FootChakraFx } = {}
local footFxResolved = false
local lastFootChakraResolve = 0
local footFxMode = ""

type NeonRingData = {
	model: Model,
	parts: { Part },
	angles: { number },
	radius: number,
	thickness: number,
	height: number,
}

type RisingChakraPulse = {
	model: Model,
	parts: { Part },
	angles: { number },
	startedAt: number,
	duration: number,
	startRadius: number,
	endRadius: number,
	startOffsetY: number,
	endOffsetY: number,
	baseThickness: number,
	height: number,
}

type ChargeAuraBundle = {
	attachment: Attachment,
	flameEmitter: ParticleEmitter,
	sparkEmitter: ParticleEmitter,
	light: PointLight,
	highlight: Highlight,
	container: Folder,
	groundRing: Part,
	ringStroke: UIStroke,
	outerNeonRing: NeonRingData,
	innerNeonRing: NeonRingData,
	pulses: { RisingChakraPulse },
	createdAt: number,
	lastPulseTime: number,
	lightTween: Tween?,
}
local localChargeAura: ChargeAuraBundle? = nil
local remoteChargeAuras: { [Player]: ChargeAuraBundle } = {}

-- Câmera
local currentTargetFOV = MovementConfig.DefaultFOV
local currentFOVTween: Tween? = nil
local shakeIntensity = 0

-- Cache de atributos enviados à HUD
local lastAttrs: { [string]: any } = {}

-- Detecção otimizada de superfícies de água
local waterPartsSet: { [BasePart]: boolean } = {}
local waterPartsList: { BasePart } = {}

local waterRayParams = RaycastParams.new()
waterRayParams.FilterType = Enum.RaycastFilterType.Include
waterRayParams.RespectCanCollide = false

local solidRayParams = RaycastParams.new()
solidRayParams.FilterType = Enum.RaycastFilterType.Exclude
solidRayParams.RespectCanCollide = true

--------------------------------------------------------------------------------
-- Utilitários gerais
--------------------------------------------------------------------------------

local function setHudAttribute(name: string, value: any, force: boolean?)
	if not force then
		local prev = lastAttrs[name]
		if typeof(value) == "number" and typeof(prev) == "number" then
			if value == prev then
				return
			end
			if name == "Stamina" and math.abs(value - prev) < 0.05 and value > 0 and value < maxStamina then
				return
			end
			if name == "Chakra" and math.abs(value - prev) < 0.05 and value > 0 and value < maxChakra then
				return
			end
			if name == "JumpChargeAlpha" and math.abs(value - prev) < 0.01 and value > 0 and value < 1 then
				return
			end
		elseif prev == value then
			return
		end
	end
	lastAttrs[name] = value
	localPlayer:SetAttribute(name, value)
end

local function refreshResourceMaximums()
	local staminaAttr = localPlayer:GetAttribute("MaxStaminaRPG")
	local chakraAttr = localPlayer:GetAttribute("MaxChakraRPG")
	maxStamina = if typeof(staminaAttr) == "number"
		then math.max(1, staminaAttr)
		else MovementConfig.MaxStamina
	maxChakra = if typeof(chakraAttr) == "number"
		then math.max(1, chakraAttr)
		else MovementConfig.MaxChakra
end

local function syncAllHudAttributes(force: boolean?)
	refreshResourceMaximums()
	setHudAttribute("Stamina", stamina, force)
	setHudAttribute("MaxStamina", maxStamina, force)
	setHudAttribute("IsExhausted", isExhausted, force)
	setHudAttribute("Chakra", chakra, force)
	setHudAttribute("MaxChakra", maxChakra, force)
	setHudAttribute("IsChargingChakra", isChargingChakra, force)
	setHudAttribute("ChargeChakraStart", chargeStartTime, force)
	setHudAttribute("IsChargingJump", isChargingJump, force)
	setHudAttribute("JumpChargeAlpha", jumpChargeAlpha, force)
	setHudAttribute("IsChakraJumpActive", isChakraJumpActive, force)
	setHudAttribute("IsWaterSprinting", isWaterSprinting, force)
	setHudAttribute("MovementState", movementState, force)
	setHudAttribute("DashCooldownEnd", dashCooldownEnd, force)
	setHudAttribute("DashCooldownDuration", MovementConfig.DashCooldown, force)
	setHudAttribute("ChakraControlActive", chakraControlActive, force)
	local preset = cameraPresets[cameraPresetIndex]
	setHudAttribute("CameraPresetIndex", cameraPresetIndex, force)
	setHudAttribute("CameraPresetLabel", preset and preset.Name or "3ªP (2/4)", force)
end

local function getHorizontalUnit(vec: Vector3, fallback: Vector3?): Vector3
	local flat = Vector3.new(vec.X, 0, vec.Z)
	if flat.Magnitude > 0.001 then
		return flat.Unit
	end
	if fallback then
		local fallbackFlat = Vector3.new(fallback.X, 0, fallback.Z)
		if fallbackFlat.Magnitude > 0.001 then
			return fallbackFlat.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function computeFootOffset(humanoid: Humanoid, rootPart: BasePart): number
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		return rootPart.Size.Y * 0.5 + 2.0
	end
	return math.max(1.5, humanoid.HipHeight + rootPart.Size.Y * 0.5)
end

local function sendAction(action: string, arg1: any?, arg2: any?)
	if movementActionRemote then
		movementActionRemote:FireServer(action, arg1, arg2)
	end
end

local function updateSolidRayFilter()
	local filter: { Instance } = {}
	if currentCharacter then
		table.insert(filter, currentCharacter)
	end
	if localWaterSupport then
		table.insert(filter, localWaterSupport)
	end
	if localVfxFolder then
		table.insert(filter, localVfxFolder)
	end
	solidRayParams.FilterDescendantsInstances = filter
end

--------------------------------------------------------------------------------
-- Detecção de água (Agua*, IsWater == true, tag WaterSurface)
--------------------------------------------------------------------------------

local function matchesWaterRule(inst: Instance): boolean
	if not inst:IsA("BasePart") then
		return false
	end
	if inst.Name == "LocalWaterSupport" then
		return false
	end
	local prefix = MovementConfig.WaterPartNamePrefix
	if string.sub(inst.Name, 1, #prefix) == prefix then
		return true
	end
	if inst:GetAttribute(MovementConfig.WaterAttributeName) == true then
		return true
	end
	if CollectionService:HasTag(inst, MovementConfig.WaterCollectionTag) then
		return true
	end
	return false
end

local function refreshWaterRayFilter()
	waterRayParams.FilterDescendantsInstances = waterPartsList
end

local function registerWaterPart(part: BasePart)
	if waterPartsSet[part] then
		return
	end
	waterPartsSet[part] = true
	table.insert(waterPartsList, part)
	-- Permite afundar na água localmente quando o controle de chakra está desligado ou sem chakra
	part.CanCollide = false
	refreshWaterRayFilter()
end

local function unregisterWaterPart(part: BasePart)
	if not waterPartsSet[part] then
		return
	end
	waterPartsSet[part] = nil
	local idx = table.find(waterPartsList, part)
	if idx then
		table.remove(waterPartsList, idx)
	end
	refreshWaterRayFilter()
end

local function initWaterRegistry()
	for _, desc in workspace:GetDescendants() do
		if matchesWaterRule(desc) then
			registerWaterPart(desc :: BasePart)
		end
	end

	workspace.DescendantAdded:Connect(function(desc: Instance)
		if matchesWaterRule(desc) then
			registerWaterPart(desc :: BasePart)
		end
	end)

	workspace.DescendantRemoving:Connect(function(desc: Instance)
		if desc:IsA("BasePart") and waterPartsSet[desc] then
			unregisterWaterPart(desc)
		end
	end)

	CollectionService:GetInstanceAddedSignal(MovementConfig.WaterCollectionTag):Connect(function(inst: Instance)
		if inst:IsA("BasePart") then
			registerWaterPart(inst)
		end
	end)

	CollectionService:GetInstanceRemovedSignal(MovementConfig.WaterCollectionTag):Connect(function(inst: Instance)
		if inst:IsA("BasePart") and not matchesWaterRule(inst) then
			unregisterWaterPart(inst)
		end
	end)
end

local function detectWaterSurface(rootPart: BasePart): (boolean, number)
	if #waterPartsList == 0 then
		return false, 0
	end
	local topMargin = MovementConfig.WaterLiftMaxDepth + 1.0
	local origin = rootPart.Position + Vector3.new(0, topMargin, 0)
	local castLength = currentFootOffset + MovementConfig.WaterRaycastDepth + topMargin
	local waterHit = workspace:Raycast(origin, Vector3.new(0, -castLength, 0), waterRayParams)
	if not waterHit then
		return false, 0
	end

	local waterTopY = waterHit.Instance.Position.Y + waterHit.Instance.Size.Y * 0.5
	-- Garante que superfícies sólidas acima da água (ex.: ponte) prevaleçam sobre WaterWalk
	local solidOrigin = rootPart.Position + Vector3.new(0, 0.5, 0)
	local solidCastLength = currentFootOffset + MovementConfig.WaterRaycastDepth + 0.5
	local solidHit = workspace:Raycast(solidOrigin, Vector3.new(0, -solidCastLength, 0), solidRayParams)
	if solidHit and solidHit.Position.Y > (waterTopY + 0.08) then
		return false, 0
	end

	return true, waterTopY
end

local function ensureWaterSupport(): Part
	if localWaterSupport and localWaterSupport.Parent then
		return localWaterSupport
	end
	local support = Instance.new("Part")
	support.Name = "LocalWaterSupport"
	support.Anchored = true
	support.CanCollide = false
	support.CanQuery = false
	support.CanTouch = false
	support.CastShadow = false
	support.Transparency = 1
	support.Size = MovementConfig.WaterSupportSize
	support.Position = Vector3.new(0, -500, 0)
	support.Parent = workspace
	localWaterSupport = support
	updateSolidRayFilter()
	return support
end

local function disableWaterSupport()
	isWaterWalking = false
	if localWaterSupport then
		localWaterSupport.CanCollide = false
	end
end

--------------------------------------------------------------------------------
-- Câmera: FOV, Presets (1ª Pessoa + 4 níveis de 3ª Pessoa) e micro-shake
--------------------------------------------------------------------------------

local function tweenFOV(targetFOV: number, _duration: number?)
	if math.abs(currentTargetFOV - targetFOV) < 0.05 then
		return
	end
	currentTargetFOV = targetFOV
	fovSpring:SetTarget(targetFOV)
end

local function applyCameraPreset(index: number)
	local total = #cameraPresets
	if total == 0 then
		return
	end
	cameraPresetIndex = math.clamp(index, 1, total)
	local preset = cameraPresets[cameraPresetIndex]

	if currentHumanoid and currentHumanoid.Parent then
		currentHumanoid.CameraOffset = Vector3.zero
	end

	if preset.FirstPerson then
		localPlayer.CameraMinZoomDistance = 0.5
		localPlayer.CameraMaxZoomDistance = 0.5
		localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
	else
		localPlayer.CameraMode = Enum.CameraMode.Classic
		local zoom = preset.Zoom
		if zoom > localPlayer.CameraMaxZoomDistance then
			localPlayer.CameraMaxZoomDistance = zoom
			localPlayer.CameraMinZoomDistance = zoom
		else
			localPlayer.CameraMinZoomDistance = zoom
			localPlayer.CameraMaxZoomDistance = zoom
		end
	end

	setHudAttribute("CameraPresetIndex", cameraPresetIndex, true)
	setHudAttribute("CameraPresetLabel", preset.Name, true)
end

local function addCameraShake(amount: number)
	shakeIntensity = math.min(0.6, math.max(shakeIntensity, amount))
	moveShakeSpring:Impulse(Vector3.new(
		rng:NextNumber(-1, 1) * amount * 13,
		rng:NextNumber(-1, 1) * amount * 13,
		0
	))
end

--------------------------------------------------------------------------------
-- Efeitos visuais (orçados pelo VfxBudget respeitando VfxQuality)
--------------------------------------------------------------------------------

local function createVfxAnchor(position: Vector3, lifetime: number): Part
	local anchor = Instance.new("Part")
	anchor.Name = "MovementVfxAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position
	anchor.Parent = localVfxFolder or workspace
	VfxBudget.Register(anchor, lifetime, 1)
	return anchor
end

local function spawnFlatRingVfx(position: Vector3, color: Color3, startSize: number, endSize: number, duration: number, startTransparency: number, thickness: number, doubleSided: boolean?)
	local holder = createVfxAnchor(position + Vector3.new(0, 0.04, 0), duration + 0.12)
	holder.Size = Vector3.new(startSize, 0.05, startSize)

	local strokes: { UIStroke } = {}
	local faces: { Enum.NormalId } = doubleSided and { Enum.NormalId.Top, Enum.NormalId.Bottom } or { Enum.NormalId.Top }

	for _, face in faces do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(256, 256)
		gui.LightInfluence = 0
		gui.AlwaysOnTop = false
		gui.Parent = holder

		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromScale(0.86, 0.86)
		ring.BackgroundTransparency = 1
		ring.Parent = gui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = ring

		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Thickness = thickness
		stroke.Transparency = startTransparency
		stroke.Parent = ring
		table.insert(strokes, stroke)
	end

	local sizeTween = TweenService:Create(
		holder,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(endSize, 0.05, endSize) }
	)
	sizeTween:Play()
	for _, stroke in strokes do
		TweenService:Create(
			stroke,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Transparency = 1 }
		):Play()
	end
end

local function playShunshinVfx(position: Vector3, direction: Vector3, isArrival: boolean)
	local anchor = createVfxAnchor(position, 1.1)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE_TEXTURE
	smoke.Color = ColorSequence.new(
		Color3.fromRGB(228, 236, 230),
		Color3.fromRGB(162, 178, 168)
	)
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.6, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, isArrival and 0.9 or 1.3),
		NumberSequenceKeypoint.new(1, isArrival and 2.8 or 3.6),
	})
	smoke.Lifetime = NumberRange.new(0.28, 0.52)
	smoke.Speed = NumberRange.new(4, 12)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Drag = 4
	smoke.Rate = 0
	smoke.Parent = att
	smoke:Emit(isArrival and 10 or 16)

	-- Folhas shinobi girando
	local leafCount = isArrival and 5 or 9
	local leafColors = {
		Color3.fromRGB(76, 168, 86),
		Color3.fromRGB(102, 194, 96),
		Color3.fromRGB(58, 134, 68),
	}
	local baseDir = getHorizontalUnit(direction)
	for _ = 1, leafCount do
		local leaf = Instance.new("Part")
		leaf.Name = "ShunshinLeaf"
		leaf.Anchored = true
		leaf.CanCollide = false
		leaf.CanQuery = false
		leaf.CanTouch = false
		leaf.CastShadow = false
		leaf.Material = Enum.Material.SmoothPlastic
		leaf.Color = leafColors[rng:NextInteger(1, #leafColors)]
		leaf.Size = Vector3.new(rng:NextNumber(0.22, 0.36), 0.05, rng:NextNumber(0.42, 0.65))
		leaf.CFrame = CFrame.new(position + Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.6, 1.4), rng:NextNumber(-1, 1)))
			* CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28))
		leaf.Parent = localVfxFolder or workspace

		local offset = baseDir * rng:NextNumber(-2.5, 4.5)
			+ Vector3.new(rng:NextNumber(-3.6, 3.6), rng:NextNumber(-0.8, 3.2), rng:NextNumber(-3.6, 3.6))
		local life = rng:NextNumber(0.35, 0.65)
		local targetCf = CFrame.new(leaf.Position + offset)
			* CFrame.Angles(rng:NextNumber(-6, 6), rng:NextNumber(-6, 6), rng:NextNumber(-6, 6))

		TweenService:Create(
			leaf,
			TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = targetCf, Transparency = 1 }
		):Play()
		Debris:AddItem(leaf, life + 0.08)
	end

	spawnFlatRingVfx(
		position - Vector3.new(0, 1.6, 0),
		Color3.fromRGB(210, 240, 220),
		1.2,
		isArrival and 5.2 or 6.5,
		0.28,
		0.35,
		8
	)
end

local function playChakraJumpVfx(position: Vector3, normal: Vector3?)
	local anchor = createVfxAnchor(position, 0.75)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local puff = Instance.new("ParticleEmitter")
	puff.Texture = SPARK_TEXTURE
	puff.Color = ColorSequence.new(
		Color3.fromRGB(165, 232, 255),
		Color3.fromRGB(64, 168, 255)
	)
	puff.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	puff.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	puff.LightEmission = 0.8
	puff.Lifetime = NumberRange.new(0.2, 0.36)
	puff.Speed = NumberRange.new(4, 10)
	puff.SpreadAngle = Vector2.new(85, 85)
	puff.Drag = 3
	puff.Rate = 0
	puff.Parent = att
	puff:Emit(10)

	if not normal or math.abs(normal.Y) > 0.7 then
		spawnFlatRingVfx(position, Color3.fromRGB(120, 214, 255), 0.9, 4.4, 0.28, 0.25, 10)
	else
		local wallAnchor = createVfxAnchor(position, 0.4)
		wallAnchor.CFrame = CFrame.lookAt(position, position + normal) * CFrame.Angles(math.rad(90), 0, 0)
		wallAnchor.Size = Vector3.new(1.0, 0.05, 1.0)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(256, 256)
		gui.LightInfluence = 0
		gui.Parent = wallAnchor
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Size = UDim2.fromScale(0.86, 0.86)
		frame.BackgroundTransparency = 1
		frame.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(130, 220, 255)
		stroke.Thickness = 11
		stroke.Transparency = 0.2
		stroke.Parent = frame
		TweenService:Create(
			wallAnchor,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(4.8, 0.05, 4.8) }
		):Play()
		TweenService:Create(
			stroke,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Transparency = 1 }
		):Play()
	end
end

local function playLandingDustVfx(position: Vector3, intensity: number)
	local scaled = math.clamp(intensity, 0.15, 1)
	local anchor = createVfxAnchor(position, 0.9)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local dust = Instance.new("ParticleEmitter")
	dust.Texture = SMOKE_TEXTURE
	dust.Color = ColorSequence.new(
		Color3.fromRGB(206, 198, 178),
		Color3.fromRGB(168, 160, 144)
	)
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55 + scaled * 0.5),
		NumberSequenceKeypoint.new(1, 1.5 + scaled * 1.4),
	})
	dust.Lifetime = NumberRange.new(0.28, 0.52)
	dust.Speed = NumberRange.new(3 + scaled * 4, 7 + scaled * 7)
	dust.SpreadAngle = Vector2.new(85, 85)
	dust.Acceleration = Vector3.new(0, 1.2, 0)
	dust.Drag = 4
	dust.Rate = 0
	dust.Parent = att
	dust:Emit(math.floor(6 + scaled * 10))

	spawnFlatRingVfx(position, Color3.fromRGB(218, 212, 198), 1.0, 3.2 + scaled * 3.8, 0.3, 0.45, 7)
end

local function playWaterRippleVfx(position: Vector3)
	spawnFlatRingVfx(position, Color3.fromRGB(168, 234, 255), 0.9, 5.0, 0.65, 0.25, 10)
	task.delay(0.12, function()
		spawnFlatRingVfx(position, Color3.fromRGB(220, 248, 255), 0.6, 3.4, 0.52, 0.35, 6)
	end)
end

local function playDoubleJumpVfx(position: Vector3)
	local anchor = createVfxAnchor(position, 0.85)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local wind = Instance.new("ParticleEmitter")
	wind.Texture = SMOKE_TEXTURE
	wind.Color = ColorSequence.new(
		Color3.fromRGB(240, 250, 255),
		Color3.fromRGB(132, 218, 255)
	)
	wind.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 1),
	})
	wind.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 1.5),
	})
	wind.LightEmission = 0.7
	wind.LightInfluence = 0
	wind.Lifetime = NumberRange.new(0.22, 0.38)
	wind.Speed = NumberRange.new(6, 12)
	wind.SpreadAngle = Vector2.new(85, 85)
	wind.EmissionDirection = Enum.NormalId.Bottom
	wind.Drag = 4
	wind.Rate = 0
	wind.Parent = att
	wind:Emit(10)

	spawnFlatRingVfx(position, Color3.fromRGB(220, 245, 255), 1.0, 5.4, 0.32, 0.14, 11, true)
	spawnFlatRingVfx(position - Vector3.new(0, 0.08, 0), Color3.fromRGB(122, 214, 255), 0.7, 3.8, 0.24, 0.2, 8, true)
end

local function createNeonRing(parent: Instance, name: string, segmentCount: number, radius: number, thickness: number, height: number, color: Color3, transparency: number): NeonRingData
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local parts: { Part } = {}
	local angles: { number } = {}
	local segLen = 2 * radius * math.sin(math.pi / segmentCount) * 1.06

	for i = 1, segmentCount do
		local theta = ((i - 1) / segmentCount) * math.pi * 2
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = transparency
		part.Size = Vector3.new(thickness, height, segLen)
		part.Parent = model
		table.insert(parts, part)
		table.insert(angles, theta)
	end

	return {
		model = model,
		parts = parts,
		angles = angles,
		radius = radius,
		thickness = thickness,
		height = height,
	}
end

local function updateNeonRing(ring: NeonRingData, centerPos: Vector3, rotationY: number, scale: number, transparency: number)
	local r = ring.radius * scale
	local segLen = 2 * r * math.sin(math.pi / #ring.parts) * 1.06
	local cx, cy, cz = centerPos.X, centerPos.Y, centerPos.Z

	for i, part in ring.parts do
		local theta = ring.angles[i] + rotationY
		local px = cx + math.cos(theta) * r
		local pz = cz + math.sin(theta) * r
		part.Size = Vector3.new(ring.thickness, ring.height, segLen)
		part.Transparency = transparency
		part.CFrame = CFrame.new(px, cy, pz) * CFrame.Angles(0, -theta, 0)
	end
end

local function spawnRisingChakraPulse(bundle: ChargeAuraBundle, footOffset: number, now: number, useBrightTint: boolean)
	local color = useBrightTint and Color3.fromRGB(205, 252, 255) or Color3.fromRGB(70, 230, 255)
	local ringData = createNeonRing(bundle.container, "ChakraPulseRing", 12, 2.0, 0.16, 0.08, color, 0.06)
	local pulse: RisingChakraPulse = {
		model = ringData.model,
		parts = ringData.parts,
		angles = ringData.angles,
		startedAt = now,
		duration = 0.62,
		startRadius = 1.95,
		endRadius = 3.55,
		startOffsetY = -footOffset + 0.15,
		endOffsetY = 3.1,
		baseThickness = 0.16,
		height = 0.08,
	}
	table.insert(bundle.pulses, pulse)
end

local function destroyChargeAura(bundle: ChargeAuraBundle?)
	if not bundle then
		return
	end
	if bundle.lightTween then
		bundle.lightTween:Cancel()
		bundle.lightTween = nil
	end
	table.clear(bundle.pulses)
	bundle.attachment:Destroy()
	bundle.highlight:Destroy()
	bundle.container:Destroy()
end

local function createChargeAura(character: Model, rootPart: BasePart, footOffset: number?): ChargeAuraBundle
	local resolvedFootOffset = footOffset or 3.0
	local now = os.clock()

	local att = Instance.new("Attachment")
	att.Name = "ChakraChargeAttachment"
	att.Position = Vector3.new(0, -resolvedFootOffset + 1.0, 0)
	att.Parent = rootPart

	-- Camada 1: Chamas/ondas de chakra ciano-branco subindo ao redor do corpo
	local flameEmitter = Instance.new("ParticleEmitter")
	flameEmitter.Name = "ChakraFlameEmitter"
	flameEmitter.Texture = SMOKE_TEXTURE
	flameEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(235, 254, 255)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(68, 226, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 150, 255)),
	})
	flameEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(0.15, 0.12),
		NumberSequenceKeypoint.new(0.65, 0.28),
		NumberSequenceKeypoint.new(1, 1),
	})
	flameEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.35),
		NumberSequenceKeypoint.new(0.4, 2.35),
		NumberSequenceKeypoint.new(0.8, 1.65),
		NumberSequenceKeypoint.new(1, 0.4),
	})
	flameEmitter.LightEmission = 1
	flameEmitter.LightInfluence = 0
	flameEmitter.Brightness = 2.6
	flameEmitter.Lifetime = NumberRange.new(0.42, 0.72)
	flameEmitter.Speed = NumberRange.new(5.5, 11)
	flameEmitter.SpreadAngle = Vector2.new(32, 32)
	flameEmitter.EmissionDirection = Enum.NormalId.Top
	flameEmitter.Acceleration = Vector3.new(0, 12, 0)
	flameEmitter.Rotation = NumberRange.new(0, 360)
	flameEmitter.RotSpeed = NumberRange.new(-90, 90)
	flameEmitter.Rate = 60
	flameEmitter.Parent = att
	flameEmitter:Emit(14)

	-- Camada 2: Faíscas/raios de energia subindo rápido
	local sparkEmitter = Instance.new("ParticleEmitter")
	sparkEmitter.Name = "ChakraSparkEmitter"
	sparkEmitter.Texture = SPARK_TEXTURE
	sparkEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(135, 240, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(36, 196, 255)),
	})
	sparkEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.7, 0.16),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(0.5, 0.85),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	sparkEmitter.LightEmission = 1
	sparkEmitter.LightInfluence = 0
	sparkEmitter.Brightness = 3
	sparkEmitter.Lifetime = NumberRange.new(0.3, 0.55)
	sparkEmitter.Speed = NumberRange.new(9, 18)
	sparkEmitter.SpreadAngle = Vector2.new(38, 38)
	sparkEmitter.EmissionDirection = Enum.NormalId.Top
	sparkEmitter.Acceleration = Vector3.new(0, 18, 0)
	sparkEmitter.Rate = 38
	sparkEmitter.Parent = att
	sparkEmitter:Emit(10)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(80, 228, 255)
	light.Range = 22
	light.Brightness = 0
	light.Shadows = false
	light.Parent = att

	local highlight = Instance.new("Highlight")
	highlight.Name = "ChakraChargeHighlight"
	highlight.Adornee = character
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = Color3.fromRGB(40, 220, 255)
	highlight.FillTransparency = 0.48
	highlight.OutlineColor = Color3.fromRGB(180, 250, 255)
	highlight.OutlineTransparency = 0
	highlight.Enabled = true
	highlight.Parent = character

	local container = Instance.new("Folder")
	container.Name = "ChakraChargeAuraVFX"
	container.Parent = localVfxFolder or workspace

	local groundRing = Instance.new("Part")
	groundRing.Name = "ChakraChargeRing"
	groundRing.Anchored = true
	groundRing.CanCollide = false
	groundRing.CanQuery = false
	groundRing.CanTouch = false
	groundRing.CastShadow = false
	groundRing.Transparency = 1
	groundRing.Size = Vector3.new(7.0, 0.05, 7.0)
	groundRing.Position = rootPart.Position - Vector3.new(0, resolvedFootOffset - 0.06, 0)
	groundRing.Parent = container

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(256, 256)
	gui.LightInfluence = 0
	gui.Parent = groundRing

	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.88, 0.88)
	frame.BackgroundTransparency = 1
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(125, 240, 255)
	stroke.Thickness = 13
	stroke.Transparency = 0.12
	stroke.Parent = frame

	-- Anel duplo Neon girando e pulsando no chão
	local outerNeonRing = createNeonRing(container, "OuterNeonRing", 16, 3.2, 0.22, 0.08, Color3.fromRGB(50, 225, 255), 0.12)
	local innerNeonRing = createNeonRing(container, "InnerNeonRing", 12, 2.05, 0.18, 0.09, Color3.fromRGB(190, 250, 255), 0.08)

	local baseCenter = rootPart.Position - Vector3.new(0, resolvedFootOffset - 0.08, 0)
	updateNeonRing(outerNeonRing, baseCenter, 0, 1, 0.12)
	updateNeonRing(innerNeonRing, baseCenter, 0, 1, 0.08)

	local lightTween = TweenService:Create(
		light,
		TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 4.8 }
	)
	lightTween:Play()

	local bundle: ChargeAuraBundle = {
		attachment = att,
		flameEmitter = flameEmitter,
		sparkEmitter = sparkEmitter,
		light = light,
		highlight = highlight,
		container = container,
		groundRing = groundRing,
		ringStroke = stroke,
		outerNeonRing = outerNeonRing,
		innerNeonRing = innerNeonRing,
		pulses = {},
		createdAt = now,
		lastPulseTime = now - 0.3,
		lightTween = lightTween,
	}
	return bundle
end

local function updateChargeAuraVisuals(bundle: ChargeAuraBundle, rootPart: BasePart, footOffset: number, now: number)
	local elapsed = now - bundle.createdAt
	local centerPos = rootPart.Position - Vector3.new(0, footOffset - 0.08, 0)

	-- Luz pulsando forte entre 4.8 e 6.5 após rampa inicial
	if elapsed >= 0.22 then
		if bundle.lightTween then
			bundle.lightTween:Cancel()
			bundle.lightTween = nil
		end
		bundle.light.Brightness = 5.65 + math.sin(now * 10) * 0.85
	end

	-- Highlight pulsando entre 0.38 e 0.58
	bundle.highlight.FillTransparency = 0.48 + math.sin(now * 7.5) * 0.10

	-- Anel base SurfaceGui + anel duplo Neon girando em sentidos opostos
	local groundPulse = 1 + math.sin(now * 8) * 0.08
	bundle.groundRing.Position = centerPos - Vector3.new(0, 0.02, 0)
	bundle.groundRing.Size = Vector3.new(7.0 * groundPulse, 0.05, 7.0 * groundPulse)
	bundle.ringStroke.Transparency = 0.12 + (math.sin(now * 8) * 0.08 + 0.08)

	local outerScale = 1 + math.sin(now * 6.5) * 0.06
	local innerScale = 1 + math.sin(now * 8.5 + 1.4) * 0.09
	local outerTrans = 0.08 + (math.sin(now * 7) * 0.06 + 0.06)
	local innerTrans = 0.04 + (math.sin(now * 9 + 1) * 0.06 + 0.06)

	updateNeonRing(bundle.outerNeonRing, centerPos, elapsed * 2.2, outerScale, outerTrans)
	updateNeonRing(bundle.innerNeonRing, centerPos + Vector3.new(0, 0.04, 0), -elapsed * 3.4, innerScale, innerTrans)

	-- Pulsos periódicos de anéis de chakra subindo ao redor do personagem
	if (now - bundle.lastPulseTime) >= 0.36 then
		bundle.lastPulseTime = now
		spawnRisingChakraPulse(bundle, footOffset, now, math.floor(elapsed / 0.36) % 2 == 0)
	end

	for i = #bundle.pulses, 1, -1 do
		local pulse = bundle.pulses[i]
		local t = (now - pulse.startedAt) / pulse.duration
		if t >= 1 then
			pulse.model:Destroy()
			table.remove(bundle.pulses, i)
		else
			local eased = 1 - (1 - t) * (1 - t)
			local r = pulse.startRadius + (pulse.endRadius - pulse.startRadius) * eased
			local y = rootPart.Position.Y + pulse.startOffsetY + (pulse.endOffsetY - pulse.startOffsetY) * t
			local segLen = 2 * r * math.sin(math.pi / #pulse.parts) * 1.06
			local transparency = math.clamp(0.05 + t * t * 0.95, 0, 1)
			local rotY = t * 2.4
			local thickness = pulse.baseThickness * (1 - t * 0.55)
			local cx, cz = rootPart.Position.X, rootPart.Position.Z

			for j, part in pulse.parts do
				local theta = pulse.angles[j] + rotY
				part.Size = Vector3.new(thickness, pulse.height, segLen)
				part.Transparency = transparency
				part.CFrame = CFrame.new(cx + math.cos(theta) * r, y, cz + math.sin(theta) * r) * CFrame.Angles(0, -theta, 0)
			end
		end
	end
end

local function setLocalChargeAuraEnabled(enabled: boolean)
	if enabled then
		if not localChargeAura and currentCharacter and currentRootPart then
			localChargeAura = createChargeAura(currentCharacter, currentRootPart, currentFootOffset)
		end
	else
		if localChargeAura then
			destroyChargeAura(localChargeAura)
			localChargeAura = nil
		end
	end
end

local function createSprintDust(rootPart: BasePart, footOffset: number)
	if sprintDustAttachment then
		sprintDustAttachment:Destroy()
		sprintDustAttachment = nil
		sprintDustEmitter = nil
	end

	local att = Instance.new("Attachment")
	att.Name = "SprintDustAttachment"
	att.Position = Vector3.new(0, -footOffset + 0.18, 0.4)
	att.Parent = rootPart

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SMOKE_TEXTURE
	emitter.Color = ColorSequence.new(
		Color3.fromRGB(214, 206, 188),
		Color3.fromRGB(172, 164, 148)
	)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0.95),
	})
	emitter.Lifetime = NumberRange.new(0.24, 0.42)
	emitter.Speed = NumberRange.new(1.5, 4.0)
	emitter.SpreadAngle = Vector2.new(45, 45)
	emitter.Acceleration = Vector3.new(0, 1.5, 0)
	emitter.Drag = 3
	emitter.Rate = 0
	emitter.Parent = att

	sprintDustAttachment = att
	sprintDustEmitter = emitter
end

local function destroyFootChakraEffects()
	for _, fx in footChakraEffects do
		fx.attachment:Destroy()
	end
	table.clear(footChakraEffects)
	footFxResolved = false
	footFxMode = ""
end

local function resolveFootChakraEffects(character: Model, humanoid: Humanoid)
	destroyFootChakraEffects()
	lastFootChakraResolve = os.clock()

	local footTargets: { { name: string, offset: Vector3 } }
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		footTargets = {
			{ name = "LeftFoot", offset = Vector3.new(0, -0.15, 0) },
			{ name = "RightFoot", offset = Vector3.new(0, -0.15, 0) },
		}
	else
		footTargets = {
			{ name = "Left Leg", offset = Vector3.new(0, -0.95, 0) },
			{ name = "Right Leg", offset = Vector3.new(0, -0.95, 0) },
		}
	end

	for _, target in footTargets do
		local limb = character:FindFirstChild(target.name)
		if limb and limb:IsA("BasePart") then
			local att = Instance.new("Attachment")
			att.Name = "FootChakraAttachment"
			att.Position = target.offset
			att.Parent = limb

			local emitter = Instance.new("ParticleEmitter")
			emitter.Name = "FootChakraFlameEmitter"
			emitter.Texture = SMOKE_TEXTURE
			emitter.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 252, 255)),
				ColorSequenceKeypoint.new(0.45, Color3.fromRGB(45, 220, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 138, 255)),
			})
			emitter.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(0.6, 0.42),
				NumberSequenceKeypoint.new(1, 1),
			})
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.42),
				NumberSequenceKeypoint.new(0.4, 0.72),
				NumberSequenceKeypoint.new(1, 0.1),
			})
			emitter.LightEmission = 1
			emitter.LightInfluence = 0
			emitter.Brightness = 2.6
			emitter.Lifetime = NumberRange.new(0.18, 0.34)
			emitter.Speed = NumberRange.new(1.4, 3.8)
			emitter.SpreadAngle = Vector2.new(45, 45)
			emitter.EmissionDirection = Enum.NormalId.Top
			emitter.Rotation = NumberRange.new(0, 360)
			emitter.RotSpeed = NumberRange.new(-120, 120)
			emitter.LockedToPart = false
			emitter.Rate = 0
			emitter.Enabled = false
			emitter.Parent = att

			local sparkEmitter = Instance.new("ParticleEmitter")
			sparkEmitter.Name = "FootChakraSparkEmitter"
			sparkEmitter.Texture = SPARK_TEXTURE
			sparkEmitter.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(115, 238, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(45, 220, 255)),
			})
			sparkEmitter.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.08),
				NumberSequenceKeypoint.new(0.7, 0.25),
				NumberSequenceKeypoint.new(1, 1),
			})
			sparkEmitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.28),
				NumberSequenceKeypoint.new(0.5, 0.48),
				NumberSequenceKeypoint.new(1, 0.06),
			})
			sparkEmitter.LightEmission = 1
			sparkEmitter.LightInfluence = 0
			sparkEmitter.Brightness = 3
			sparkEmitter.Lifetime = NumberRange.new(0.16, 0.3)
			sparkEmitter.Speed = NumberRange.new(2.0, 5.2)
			sparkEmitter.SpreadAngle = Vector2.new(55, 55)
			sparkEmitter.EmissionDirection = Enum.NormalId.Top
			sparkEmitter.LockedToPart = false
			sparkEmitter.Rate = 0
			sparkEmitter.Enabled = false
			sparkEmitter.Parent = att

			local light = Instance.new("PointLight")
			light.Name = "FootChakraLight"
			light.Color = Color3.fromRGB(45, 220, 255)
			light.Brightness = 0
			light.Range = 4.5
			light.Shadows = false
			light.Enabled = false
			light.Parent = att

			table.insert(footChakraEffects, {
				attachment = att,
				emitter = emitter,
				sparkEmitter = sparkEmitter,
				light = light,
			})
		end
	end

	footFxResolved = #footChakraEffects >= 2
	footFxMode = ""
end

local function updateFootChakraEffects()
	local character = currentCharacter
	local humanoid = currentHumanoid
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end

	if not footFxResolved and (os.clock() - lastFootChakraResolve) >= 0.25 then
		resolveFootChakraEffects(character, humanoid)
	end
	if #footChakraEffects == 0 then
		return
	end

	local nextMode: string
	if not chakraControlActive or chakra <= 0 then
		nextMode = "off"
	elseif isWaterWalking or isWallRunning then
		nextMode = "intense"
	else
		nextMode = "idle"
	end

	if nextMode == footFxMode then
		return
	end
	footFxMode = nextMode

	for _, fx in footChakraEffects do
		if not fx.attachment.Parent then
			footFxResolved = false
			footFxMode = ""
			continue
		end
		if nextMode == "off" then
			fx.emitter.Enabled = false
			fx.emitter.Rate = 0
			fx.sparkEmitter.Enabled = false
			fx.sparkEmitter.Rate = 0
			fx.light.Enabled = false
		elseif nextMode == "intense" then
			fx.emitter.Enabled = true
			fx.emitter.Rate = 40
			fx.emitter.Speed = NumberRange.new(2.5, 5.5)
			fx.emitter.Brightness = 3
			fx.sparkEmitter.Enabled = true
			fx.sparkEmitter.Rate = 24
			fx.light.Enabled = true
			fx.light.Brightness = 2.8
			fx.light.Range = 10
		else
			fx.emitter.Enabled = true
			fx.emitter.Rate = 8
			fx.emitter.Speed = NumberRange.new(1.0, 2.4)
			fx.emitter.Brightness = 2.2
			fx.sparkEmitter.Enabled = true
			fx.sparkEmitter.Rate = 4
			fx.light.Enabled = true
			fx.light.Brightness = 0.8
			fx.light.Range = 4.5
		end
	end
end

--------------------------------------------------------------------------------
-- Instâncias de física temporárias (sempre limpas ao sair do estado ou morrer)
--------------------------------------------------------------------------------

local function clearPhysicsMovers()
	if activeLinearVelocity then
		activeLinearVelocity:Destroy()
		activeLinearVelocity = nil
	end
	if activeAlignOrientation then
		activeAlignOrientation:Destroy()
		activeAlignOrientation = nil
	end
	if moveAttachment then
		moveAttachment:Destroy()
		moveAttachment = nil
	end
end

local function ensureMoveAttachment(rootPart: BasePart): Attachment
	if moveAttachment and moveAttachment.Parent == rootPart then
		return moveAttachment
	end
	if moveAttachment then
		moveAttachment:Destroy()
	end
	local att = Instance.new("Attachment")
	att.Name = "MovementPhysicsAttachment"
	att.Parent = rootPart
	moveAttachment = att
	return att
end

local function spendChakra(amount: number): boolean
	if amount <= 0 then
		return true
	end
	if chakra < amount then
		return false
	end
	chakra = math.max(0, chakra - amount)
	lastChakraSpendTime = os.clock()
	return true
end

local function drainChakra(rate: number, dt: number): boolean
	if rate <= 0 then
		return true
	end
	chakra = math.max(0, chakra - rate * dt)
	lastChakraSpendTime = os.clock()
	return chakra > 0
end

local function spendStamina(amount: number)
	if amount <= 0 then
		return
	end
	stamina = math.max(0, stamina - amount)
	lastStaminaSpendTime = os.clock()
	if stamina <= 0 then
		isExhausted = true
	end
end

--------------------------------------------------------------------------------
-- Transições de estados especiais
--------------------------------------------------------------------------------

local function setSprintingFlag(active: boolean)
	if isSprinting == active then
		return
	end
	isSprinting = active
	if not active then
		lastStaminaSpendTime = os.clock()
	end
end

local function stopChargingChakra()
	if chargeLoopPlaying then
		chargeLoopPlaying = false
		stopSfxLoop("ChargeChakra")
	end
	if not isChargingChakra then
		return
	end
	isChargingChakra = false
	setLocalChargeAuraEnabled(false)
	sendAction("ChargeChakra", false)
end

local cachedBlockWalkSpeed: number? = nil
local cachedChargeWalkSpeed: number? = nil
local function getBlockWalkSpeed(): number
	if localPlayer:GetAttribute("IsHeavyCharging") == true then
		if cachedChargeWalkSpeed ~= nil then
			return cachedChargeWalkSpeed
		end
		local combatConfigInst = ReplicatedStorage:FindFirstChild("CombatConfig")
		if combatConfigInst and combatConfigInst:IsA("ModuleScript") then
			local ok, combatConfig = pcall(require, combatConfigInst)
			if ok and type(combatConfig) == "table" and type(combatConfig.FightingStyles) == "table" then
				local defaultStyle = combatConfig.FightingStyles[combatConfig.DefaultFightingStyleId]
				if type(defaultStyle) == "table" and type(defaultStyle.HeavyCharge) == "table" and typeof(defaultStyle.HeavyCharge.ChargeWalkSpeed) == "number" then
					cachedChargeWalkSpeed = defaultStyle.HeavyCharge.ChargeWalkSpeed
					return cachedChargeWalkSpeed
				end
			end
		end
		return 7
	end
	if cachedBlockWalkSpeed ~= nil then
		return cachedBlockWalkSpeed
	end
	local combatConfigInst = ReplicatedStorage:FindFirstChild("CombatConfig")
	if combatConfigInst and combatConfigInst:IsA("ModuleScript") then
		local ok, combatConfig = pcall(require, combatConfigInst)
		if ok and type(combatConfig) == "table" and typeof(combatConfig.BlockWalkSpeed) == "number" then
			cachedBlockWalkSpeed = combatConfig.BlockWalkSpeed
			return cachedBlockWalkSpeed
		end
	end
	return 10
end

local function isLocalBlocking(): boolean
	return localPlayer:GetAttribute("LocalIsBlocking") == true or localPlayer:GetAttribute("IsHeavyCharging") == true
end

local function exitWallRun(alignUpright: boolean)
	if not isWallRunning then
		return
	end
	isWallRunning = false
	clearPhysicsMovers()

	local humanoid = currentHumanoid
	local rootPart = currentRootPart
	if humanoid then
		humanoid.PlatformStand = false
		humanoid.AutoRotate = true
	end

	if alignUpright and rootPart then
		local lookFlat = getHorizontalUnit(-wallRunNormal, rootPart.CFrame.LookVector)
		rootPart.CFrame = CFrame.lookAt(rootPart.Position, rootPart.Position + lookFlat, Vector3.new(0, 1, 0))
	end

	if humanoid and humanoid.Health > 0 then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

local function endSlide()
	if not isSliding then
		return
	end
	isSliding = false
	clearPhysicsMovers()
	if sprintDustEmitter then
		sprintDustEmitter.Rate = 0
	end
end

local function endNinjaRoll()
	if not isNinjaRolling then
		return
	end
	isNinjaRolling = false
	clearPhysicsMovers()
	if sprintDustEmitter then
		sprintDustEmitter.Rate = 0
	end
end

local function cancelJumpCharge()
	if not jumpHoldPending and not isChargingJump and jumpChargeAlpha == 0 then
		return
	end
	jumpHoldPending = false
	isChargingJump = false
	jumpChargeAlpha = 0
	setHudAttribute("IsChargingJump", false, true)
	setHudAttribute("JumpChargeAlpha", 0, true)
end

local function trySlide()
	local rootPart = currentRootPart
	local humanoid = currentHumanoid
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return
	end
	if isSliding or isNinjaRolling or isDashing or isVaulting or isWallRunning or isChargingChakra or isChargingJump or jumpHoldPending or isLocalBlocking() then
		return
	end
	if isExhausted then
		return
	end

	if isWaterWalking or humanoid.FloorMaterial == Enum.Material.Air or humanoid.MoveDirection.Magnitude <= 0.05 then
		return
	end

	local now = os.clock()
	if now < slideCooldownEnd then
		return
	end
	if stamina < MovementConfig.SlideStaminaCost then
		return
	end

	spendStamina(MovementConfig.SlideStaminaCost)
	setSprintingFlag(false)

	slideDirection = getHorizontalUnit(humanoid.MoveDirection, rootPart.CFrame.LookVector)
	isSliding = true
	slideStartTime = now
	slideEndTime = now + MovementConfig.SlideDuration
	slideCooldownEnd = now + MovementConfig.SlideCooldown

	rootPart.CFrame = CFrame.lookAt(rootPart.Position, rootPart.Position + slideDirection, Vector3.new(0, 1, 0))

	local att = ensureMoveAttachment(rootPart)
	local lv = Instance.new("LinearVelocity")
	lv.Name = "SlideLinearVelocity"
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(MovementConfig.DashMaxHorizontalForce, 0, MovementConfig.DashMaxHorizontalForce)
	lv.VectorVelocity = slideDirection * MovementConfig.SlideSpeed
	lv.Parent = rootPart
	activeLinearVelocity = lv

	if sprintDustEmitter then
		sprintDustEmitter.Rate = 28
	end
	playSfx("Slide")
	movementState = "Slide"
	syncAllHudAttributes(false)
end

local function startNinjaRoll(moveDir: Vector3)
	local rootPart = currentRootPart
	if not rootPart then
		return
	end
	endSlide()
	setSprintingFlag(false)
	stopChargingChakra()

	local now = os.clock()
	ninjaRollDirection = getHorizontalUnit(moveDir, rootPart.CFrame.LookVector)
	isNinjaRolling = true
	ninjaRollStartTime = now
	ninjaRollEndTime = now + MovementConfig.NinjaRollDuration

	rootPart.CFrame = CFrame.lookAt(rootPart.Position, rootPart.Position + ninjaRollDirection, Vector3.new(0, 1, 0))

	local att = ensureMoveAttachment(rootPart)
	local lv = Instance.new("LinearVelocity")
	lv.Name = "NinjaRollLinearVelocity"
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(MovementConfig.DashMaxHorizontalForce, 0, MovementConfig.DashMaxHorizontalForce)
	lv.VectorVelocity = ninjaRollDirection * MovementConfig.NinjaRollForwardBoost
	lv.Parent = rootPart
	activeLinearVelocity = lv

	if sprintDustEmitter then
		sprintDustEmitter.Rate = 24
	end
	playSfx("Slide")
	movementState = "Slide"
	syncAllHudAttributes(false)
end

local function endDash()
	if not isDashing then
		return
	end
	isDashing = false
	clearPhysicsMovers()

	local rootPart = currentRootPart
	if rootPart then
		-- Reduz suavemente a velocidade residual para sensação precisa de Shunshin
		local vel = rootPart.AssemblyLinearVelocity
		local maxRunSpeed = (chakraControlActive and chakra > 0) and MovementConfig.ChakraSprintSpeed or MovementConfig.SprintSpeed
		local exitSpeed = MovementConfig.WalkSpeed + (maxRunSpeed - MovementConfig.WalkSpeed) * progressiveSprintAlpha
		local horizontal = Vector3.new(vel.X, 0, vel.Z)
		if horizontal.Magnitude > exitSpeed then
			horizontal = horizontal.Unit * exitSpeed
			rootPart.AssemblyLinearVelocity = Vector3.new(horizontal.X, vel.Y, horizontal.Z)
		end

		playShunshinVfx(rootPart.Position, dashDirection, true)
		sendAction("DashEnd", rootPart.Position)
	end
end

local function endLedgeVault()
	if not isVaulting then
		return
	end
	isVaulting = false
	clearPhysicsMovers()
	vaultCooldownEnd = os.clock() + MovementConfig.LedgeVaultCooldown

	local humanoid = currentHumanoid
	local rootPart = currentRootPart
	if humanoid and humanoid.Health > 0 then
		humanoid.PlatformStand = false
		humanoid.AutoRotate = true
	end
	if rootPart then
		local vel = rootPart.AssemblyLinearVelocity
		rootPart.AssemblyLinearVelocity = Vector3.new(
			vaultDirection.X * (MovementConfig.WalkSpeed * 0.8),
			math.min(vel.Y, 6),
			vaultDirection.Z * (MovementConfig.WalkSpeed * 0.8)
		)
	end
end

local function tryLedgeVault(probeDir: Vector3): boolean
	local rootPart = currentRootPart
	local humanoid = currentHumanoid
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return false
	end
	if isVaulting or isDashing or os.clock() < vaultCooldownEnd then
		return false
	end

	local flatProbe = getHorizontalUnit(probeDir)
	local chestOrigin = rootPart.Position + Vector3.new(0, MovementConfig.LedgeChestOffsetY, 0)
	local chestHit = workspace:Raycast(chestOrigin, flatProbe * MovementConfig.LedgeCheckDistance, solidRayParams)
	if not chestHit or math.abs(chestHit.Normal.Y) >= MovementConfig.WallNormalMaxAbsY then
		return false
	end

	local headOrigin = rootPart.Position + Vector3.new(0, MovementConfig.LedgeHeadOffsetY, 0)
	local headHit = workspace:Raycast(headOrigin, flatProbe * (MovementConfig.LedgeCheckDistance + 0.9), solidRayParams)
	if headHit then
		return false
	end

	-- Confirma que existe um topo caminhável logo à frente da quina
	local topRayOrigin = rootPart.Position
		+ flatProbe * (chestHit.Distance + 1.0)
		+ Vector3.new(0, MovementConfig.LedgeHeadOffsetY, 0)
	local topRayDepth = MovementConfig.LedgeHeadOffsetY - MovementConfig.LedgeChestOffsetY + 1.8
	local topHit = workspace:Raycast(topRayOrigin, Vector3.new(0, -topRayDepth, 0), solidRayParams)
	if not topHit or topHit.Normal.Y < MovementConfig.LedgeMinTopNormalY then
		return false
	end

	if isWallRunning then
		exitWallRun(true)
	end
	endSlide()
	endNinjaRoll()
	stopChargingChakra()
	disableWaterSupport()

	vaultDirection = getHorizontalUnit(-chestHit.Normal, flatProbe)
	vaultTargetTopY = topHit.Position.Y
	isVaulting = true
	vaultEndTime = os.clock() + MovementConfig.LedgeVaultDuration

	rootPart.CFrame = CFrame.lookAt(rootPart.Position, rootPart.Position + vaultDirection, Vector3.new(0, 1, 0))
	humanoid.AutoRotate = true

	local att = ensureMoveAttachment(rootPart)
	local lv = Instance.new("LinearVelocity")
	lv.Name = "LedgeVaultVelocity"
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = MovementConfig.WallRunMaxForce

	local neededRise = (vaultTargetTopY + currentFootOffset + 0.55) - rootPart.Position.Y
	local upSpeed = math.max(MovementConfig.LedgeVaultUpSpeed, neededRise / MovementConfig.LedgeVaultDuration)
	lv.VectorVelocity = Vector3.new(
		vaultDirection.X * MovementConfig.LedgeVaultForwardSpeed,
		upSpeed,
		vaultDirection.Z * MovementConfig.LedgeVaultForwardSpeed
	)
	lv.Parent = rootPart
	activeLinearVelocity = lv

	movementState = "LedgeVault"
	addCameraShake(0.08)
	return true
end

local function enterWallRun(hit: RaycastResult)
	local rootPart = currentRootPart
	local humanoid = currentHumanoid
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return
	end

	stopChargingChakra()
	setSprintingFlag(false)
	disableWaterSupport()

	isWallRunning = true
	wallRunNormal = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
	wasAirborne = false
	ninjaJumpPending = false
	ninjaJumpAppliedThisAir = false
	hasDoubleJump = true
	airDashAvailable = MovementConfig.AirDashMaxPerAir or 1

	humanoid.AutoRotate = false
	humanoid.PlatformStand = true

	local att = ensureMoveAttachment(rootPart)

	local lv = Instance.new("LinearVelocity")
	lv.Name = "WallRunVelocity"
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = MovementConfig.WallRunMaxForce
	lv.VectorVelocity = Vector3.new(0, MovementConfig.WallRunUpSpeed, 0)
	lv.Parent = rootPart
	activeLinearVelocity = lv

	local ao = Instance.new("AlignOrientation")
	ao.Name = "WallRunAlign"
	ao.Attachment0 = att
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.RigidityEnabled = false
	ao.MaxTorque = MovementConfig.WallRunAlignMaxTorque
	ao.Responsiveness = MovementConfig.WallRunAlignResponsiveness
	ao.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(0, 1, 0), wallRunNormal)
	ao.Parent = rootPart
	activeAlignOrientation = ao

	movementState = "WallRun"
end

local function performWallJump()
	local rootPart = currentRootPart
	local humanoid = currentHumanoid
	if not isWallRunning or not rootPart or not humanoid or humanoid.Health <= 0 then
		return
	end

	local normal = wallRunNormal
	local moveDir = Vector3.new(humanoid.MoveDirection.X, 0, humanoid.MoveDirection.Z)
	local launchDir = getHorizontalUnit(normal + moveDir * 0.28, normal)

	exitWallRun(false)
	wallRunReenterBlockedUntil = os.clock() + MovementConfig.WallRunReenterCooldown

	if not spendChakra(MovementConfig.WallJumpChakraCost) then
		chakra = 0
		lastChakraSpendTime = os.clock()
	end
	spendStamina(MovementConfig.WallJumpStaminaCost)

	local wallFeetPos = rootPart.Position - normal * 1.4
	rootPart.CFrame = CFrame.lookAt(rootPart.Position, rootPart.Position + launchDir, Vector3.new(0, 1, 0))
	local launchVel = normal * MovementConfig.WallJumpOutSpeed
		+ Vector3.new(moveDir.X * MovementConfig.WallJumpForwardBlend, MovementConfig.WallJumpUpSpeed, moveDir.Z * MovementConfig.WallJumpForwardBlend)
	rootPart.AssemblyLinearVelocity = launchVel
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)

	wasAirborne = true
	airStartTime = os.clock()
	peakAirY = rootPart.Position.Y
	ninjaJumpAppliedThisAir = true
	ninjaJumpPending = false
	hasDoubleJump = true
	movementState = "Airborne"

	playChakraJumpVfx(wallFeetPos, normal)
	addCameraShake(MovementConfig.WallJumpCameraShakeIntensity)
	sendAction("WallJump", wallFeetPos, normal)
end

local function tryDash()
	local rootPart = currentRootPart
	local humanoid = currentHumanoid
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return
	end
	if isDashing or isVaulting or isLocalBlocking() then
		return
	end

	local now = os.clock()
	if now < dashCooldownEnd then
		return
	end
	if stamina < MovementConfig.DashStaminaCost then
		return
	end
	if MovementConfig.DashChakraCost > 0 and chakra < MovementConfig.DashChakraCost then
		return
	end

	local isGroundedNow = (humanoid.FloorMaterial ~= Enum.Material.Air) or isWaterWalking or isWallRunning
	if not isGroundedNow then
		if airDashAvailable <= 0 then
			return
		end
		airDashAvailable -= 1
	end

	endSlide()
	endNinjaRoll()

	local camLook = camera and camera.CFrame.LookVector or rootPart.CFrame.LookVector
	local moveDir = humanoid.MoveDirection
	if moveDir.Magnitude > 0.05 then
		dashDirection = getHorizontalUnit(moveDir, camLook)
	else
		dashDirection = getHorizontalUnit(camLook, rootPart.CFrame.LookVector)
	end

	if isWallRunning then
		if dashDirection:Dot(wallRunNormal) < 0.25 then
			dashDirection = getHorizontalUnit(wallRunNormal)
		end
		exitWallRun(true)
	end

	stopChargingChakra()
	setSprintingFlag(false)

	spendStamina(MovementConfig.DashStaminaCost)
	if MovementConfig.DashChakraCost > 0 then
		spendChakra(MovementConfig.DashChakraCost)
	end

	isDashing = true
	dashEndTime = now + MovementConfig.DashDuration
	dashCooldownEnd = now + MovementConfig.DashCooldown

	rootPart.CFrame = CFrame.lookAt(rootPart.Position, rootPart.Position + dashDirection, Vector3.new(0, 1, 0))

	local att = ensureMoveAttachment(rootPart)
	local lv = Instance.new("LinearVelocity")
	lv.Name = "DashLinearVelocity"
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(
		MovementConfig.DashMaxHorizontalForce,
		MovementConfig.DashMaxVerticalForce,
		MovementConfig.DashMaxHorizontalForce
	)
	lv.VectorVelocity = dashDirection * MovementConfig.DashSpeed
	lv.Parent = rootPart
	activeLinearVelocity = lv

	playShunshinVfx(rootPart.Position, dashDirection, false)
	playSfx("ShunshinPoof")
	tweenFOV(MovementConfig.DashFOV, MovementConfig.DashFOVTweenTime)
	addCameraShake(MovementConfig.DashCameraShakeIntensity)
	sendAction("Dash", rootPart.Position, dashDirection)

	movementState = "Dash"
	syncAllHudAttributes(false)
end

local function applyNinjaJumpBoost(isSprintJump: boolean)
	local rootPart = currentRootPart
	local humanoid = currentHumanoid
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return
	end
	if ninjaJumpAppliedThisAir then
		return
	end
	if not spendChakra(MovementConfig.NinjaJumpChakraCost) then
		return
	end

	ninjaJumpAppliedThisAir = true
	ninjaJumpPending = false

	local vel = rootPart.AssemblyLinearVelocity
	local moveDir = getHorizontalUnit(humanoid.MoveDirection, rootPart.CFrame.LookVector)
	local hasMove = humanoid.MoveDirection.Magnitude > 0.05
	local targetY = isSprintJump
		and math.max(vel.Y, MovementConfig.NinjaJumpPower)
		or (vel.Y + MovementConfig.NinjaJumpHoldUpBoost)
	local boostHoriz = hasMove and (moveDir * MovementConfig.NinjaJumpForwardBoost) or Vector3.zero
	rootPart.AssemblyLinearVelocity = Vector3.new(vel.X + boostHoriz.X, targetY, vel.Z + boostHoriz.Z)

	local feetPos = rootPart.Position - Vector3.new(0, currentFootOffset - 0.15, 0)
	playChakraJumpVfx(feetPos, Vector3.new(0, 1, 0))
	sendAction("NinjaJump", feetPos)
end

local function tryDoubleJump(): boolean
	local rootPart = currentRootPart
	local humanoid = currentHumanoid
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return false
	end
	if isWallRunning or isVaulting or isDashing or isChargingChakra or isLocalBlocking() then
		return false
	end
	if movementState ~= "Airborne" or not wasAirborne then
		return false
	end
	if not hasDoubleJump or isExhausted or stamina < MovementConfig.DoubleJumpStaminaCost then
		return false
	end

	local now = os.clock()
	if (now - airStartTime) < MovementConfig.DoubleJumpMinAirTime then
		return false
	end
	if (now - spacePressedAt) < MovementConfig.DoubleJumpMinAirTime then
		return false
	end

	hasDoubleJump = false
	ninjaJumpPending = false
	ninjaJumpAppliedThisAir = true
	spendStamina(MovementConfig.DoubleJumpStaminaCost)

	local vel = rootPart.AssemblyLinearVelocity
	local moveDir = humanoid.MoveDirection
	local boostHoriz = Vector3.zero
	if moveDir.Magnitude > 0.05 then
		boostHoriz = getHorizontalUnit(moveDir) * MovementConfig.DoubleJumpForwardBoost
	end

	rootPart.AssemblyLinearVelocity = Vector3.new(
		vel.X + boostHoriz.X,
		MovementConfig.DoubleJumpUpSpeed,
		vel.Z + boostHoriz.Z
	)
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	peakAirY = rootPart.Position.Y

	local feetPos = rootPart.Position - Vector3.new(0, currentFootOffset - 0.12, 0)
	playDoubleJumpVfx(feetPos)
	playSfx("DoubleJump")
	addCameraShake(0.08)
	sendAction("DoubleJump", feetPos)
	syncAllHudAttributes(false)
	return true
end

--------------------------------------------------------------------------------
-- Limpeza e ciclo de vida do personagem
--------------------------------------------------------------------------------

local function cleanupCharacter()
	for _, conn in charConnections do
		conn:Disconnect()
	end
	table.clear(charConnections)

	stopChargingChakra()
	cancelJumpCharge()
	clearPhysicsMovers()
	disableWaterSupport()

	if localWaterSupport then
		localWaterSupport:Destroy()
		localWaterSupport = nil
	end

	if sprintDustAttachment then
		sprintDustAttachment:Destroy()
		sprintDustAttachment = nil
		sprintDustEmitter = nil
	end

	destroyFootChakraEffects()

	if localChargeAura then
		destroyChargeAura(localChargeAura)
		localChargeAura = nil
	end

	if currentFOVTween then
		currentFOVTween:Cancel()
		currentFOVTween = nil
	end

	if currentHumanoid and currentHumanoid.Parent then
		currentHumanoid.PlatformStand = false
		currentHumanoid.AutoRotate = true
	end

	currentCharacter = nil
	currentHumanoid = nil
	currentRootPart = nil

	isSprinting = false
	continuousMoveTime = 0
	progressiveSprintAlpha = 0
	isDashing = false
	isSliding = false
	isNinjaRolling = false
	isWallRunning = false
	isVaulting = false
	isWaterWalking = false
	isWaterSprinting = false
	isChargingChakra = false
	chargeStartTime = 0
	chargeLoopPlaying = false
	isChargeHeld = false
	isSpaceHeld = false
	wasAirborne = false
	airStartTime = 0
	ninjaJumpPending = false
	ninjaJumpAppliedThisAir = false
	hasDoubleJump = true
	jumpHoldPending = false
	jumpHoldStart = 0
	isChargingJump = false
	jumpChargeAlpha = 0
	isChakraJumpActive = false
	airDashAvailable = MovementConfig.AirDashMaxPerAir or 1
	slideCooldownEnd = 0
	lastFootstepTime = 0
	lastWaterStepTime = 0
	shakeIntensity = 0
	currentTargetFOV = MovementConfig.DefaultFOV

	setHudAttribute("IsChargingJump", false, true)
	setHudAttribute("JumpChargeAlpha", 0, true)
	setHudAttribute("IsChakraJumpActive", false, true)
	updateSolidRayFilter()
end

local function executeChargedOrQuickJump()
	if not jumpHoldPending and not isChargingJump then
		return
	end

	local wasChargingJump = isChargingJump
	local alpha = jumpChargeAlpha

	jumpHoldPending = false
	isChargingJump = false
	jumpChargeAlpha = 0
	setHudAttribute("IsChargingJump", false, true)
	setHudAttribute("JumpChargeAlpha", 0, true)

	local humanoid = currentHumanoid
	local rootPart = currentRootPart
	if not humanoid or not rootPart or humanoid.Health <= 0 then
		return
	end
	if isMenuOpen() or isDashing or isVaulting or isWallRunning or isLocalBlocking() then
		return
	end

	local isGroundedNow = (humanoid.FloorMaterial ~= Enum.Material.Air) or isWaterWalking
	if not isGroundedNow then
		return
	end

	if isSliding then
		endSlide()
	end
	if isNinjaRolling then
		endNinjaRoll()
	end
	if isChargingChakra then
		stopChargingChakra()
	end

	local useChakra = chakraControlActive and chakra >= MovementConfig.ChakraJumpCost
	if useChakra then
		spendChakra(MovementConfig.ChakraJumpCost)
	end

	local finalJumpPower: number
	if not wasChargingJump then
		finalJumpPower = useChakra and MovementConfig.ChakraJumpPower or MovementConfig.JumpPower
	else
		local baseP = useChakra and MovementConfig.ChakraJumpPower or MovementConfig.JumpPower
		local maxP = useChakra and MovementConfig.ChakraJumpChargeMaxPower or MovementConfig.JumpChargeMaxPower
		finalJumpPower = baseP + (maxP - baseP) * alpha
	end

	local vel = rootPart.AssemblyLinearVelocity
	local moveDir = humanoid.MoveDirection
	local fwd = Vector3.zero
	if moveDir.Magnitude > 0.05 then
		fwd = getHorizontalUnit(moveDir) * (MovementConfig.NinjaJumpForwardBoost * alpha)
	end
	rootPart.AssemblyLinearVelocity = Vector3.new(vel.X + fwd.X, finalJumpPower, vel.Z + fwd.Z)
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)

	local now = os.clock()
	wasAirborne = true
	airStartTime = now
	spacePressedAt = now
	peakAirY = rootPart.Position.Y
	ninjaJumpPending = false
	ninjaJumpAppliedThisAir = true
	hasDoubleJump = true

	local feetPos = rootPart.Position - Vector3.new(0, currentFootOffset - 0.12, 0)
	if useChakra or alpha >= 0.35 then
		isChakraJumpActive = true
		setHudAttribute("IsChakraJumpActive", true, true)
	end
	if useChakra then
		playChakraJumpVfx(feetPos, Vector3.new(0, 1, 0))
		sendAction("NinjaJump", feetPos)
	elseif alpha >= 0.35 then
		playLandingDustVfx(feetPos, 0.35 + alpha * 0.45)
	end
	playSfx(useChakra and "SuperJump" or "DoubleJump")
	if alpha >= 0.5 then
		addCameraShake(0.10 + alpha * 0.08)
	end
	syncAllHudAttributes(false)
end

local function handleJumpAction(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject): Enum.ContextActionResult
	if isMenuOpen() then
		if jumpHoldPending or isChargingJump then
			cancelJumpCharge()
		end
		isSpaceHeld = false
		return Enum.ContextActionResult.Pass
	end

	if inputState == Enum.UserInputState.Begin then
		isSpaceHeld = true
		if isLocalBlocking() then
			return Enum.ContextActionResult.Sink
		end

		if isWallRunning then
			performWallJump()
			return Enum.ContextActionResult.Sink
		end

		if isDashing or isVaulting then
			return Enum.ContextActionResult.Sink
		end

		local humanoid = currentHumanoid
		if not humanoid or humanoid.Health <= 0 then
			return Enum.ContextActionResult.Sink
		end

		-- Super Salto Carregado (C + Espaço)
		if isChargingChakra and chakra >= MovementConfig.SuperJumpChakraCost then
			local rootPart = currentRootPart
			if rootPart then
				cancelJumpCharge()
				stopChargingChakra()
				isChargeHeld = false
				spendChakra(MovementConfig.SuperJumpChakraCost)

				local camLook = camera and camera.CFrame.LookVector or rootPart.CFrame.LookVector
				local moveDir = humanoid.MoveDirection
				local forwardDir = moveDir.Magnitude > 0.05
					and getHorizontalUnit(moveDir, camLook)
					or getHorizontalUnit(rootPart.CFrame.LookVector, camLook)
				local boostHoriz = forwardDir * MovementConfig.SuperJumpForwardBoost
				rootPart.AssemblyLinearVelocity = Vector3.new(
					boostHoriz.X,
					MovementConfig.SuperJumpUpSpeed,
					boostHoriz.Z
				)
				humanoid:ChangeState(Enum.HumanoidStateType.Jumping)

				local now = os.clock()
				wasAirborne = true
				airStartTime = now
				spacePressedAt = now
				peakAirY = rootPart.Position.Y
				ninjaJumpPending = false
				ninjaJumpAppliedThisAir = true
				hasDoubleJump = true
				isChakraJumpActive = true
				setHudAttribute("IsChakraJumpActive", true, true)

				local feetPos = rootPart.Position - Vector3.new(0, currentFootOffset - 0.12, 0)
				spawnFlatRingVfx(feetPos, Color3.fromRGB(115, 224, 255), 1.2, 6.8, 0.36, 0.12, 12, true)
				spawnFlatRingVfx(feetPos + Vector3.new(0, 0.18, 0), Color3.fromRGB(220, 250, 255), 0.8, 4.8, 0.28, 0.18, 9, true)
				playChakraJumpVfx(feetPos, Vector3.new(0, 1, 0))
				playSfx("SuperJump")
				addCameraShake(0.22)
				sendAction("NinjaJump", feetPos)
				syncAllHudAttributes(false)
			end
			return Enum.ContextActionResult.Sink
		end

		local isGroundedNow = (humanoid.FloorMaterial ~= Enum.Material.Air) or isWaterWalking
		if isGroundedNow then
			if isSliding then
				endSlide()
			end
			if isNinjaRolling then
				endNinjaRoll()
			end
			if isChargingChakra then
				stopChargingChakra()
			end
			if not jumpHoldPending and not isChargingJump then
				jumpHoldPending = true
				jumpHoldStart = os.clock()
				isChargingJump = false
				jumpChargeAlpha = 0
			end
		else
			tryDoubleJump()
		end
		return Enum.ContextActionResult.Sink
	elseif inputState == Enum.UserInputState.End then
		isSpaceHeld = false
		ninjaJumpPending = false
		if jumpHoldPending or isChargingJump then
			executeChargedOrQuickJump()
		end
		return Enum.ContextActionResult.Sink
	elseif inputState == Enum.UserInputState.Cancel then
		isSpaceHeld = false
		ninjaJumpPending = false
		cancelJumpCharge()
		return Enum.ContextActionResult.Pass
	end

	return Enum.ContextActionResult.Pass
end

local function onCharacterAdded(character: Model)
	cleanupCharacter()

	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or localPlayer.Character ~= character then
		return
	end
	local rootPart = character:WaitForChild("HumanoidRootPart", 10)
	if not rootPart or not rootPart:IsA("BasePart") or localPlayer.Character ~= character then
		return
	end

	currentCharacter = character
	currentHumanoid = humanoid
	currentRootPart = rootPart
	currentFootOffset = computeFootOffset(humanoid, rootPart)

	refreshResourceMaximums()
	stamina = maxStamina
	chakra = maxChakra
	chakraControlActive = MovementConfig.DefaultChakraControlActive
	isExhausted = false
	lastStaminaSpendTime = -100
	lastChakraSpendTime = -100
	dashCooldownEnd = 0
	dashEndTime = 0
	airDashAvailable = MovementConfig.AirDashMaxPerAir or 1
	slideCooldownEnd = 0
	slideEndTime = 0
	ninjaRollEndTime = 0
	vaultCooldownEnd = 0
	vaultEndTime = 0
	wallRunReenterBlockedUntil = 0
	hasDoubleJump = true
	airStartTime = 0
	isWaterSprinting = false
	continuousMoveTime = 0
	progressiveSprintAlpha = 0
	chargeStartTime = 0
	lastFootstepTime = 0
	lastWaterStepTime = 0
	movementState = "Idle"
	peakAirY = rootPart.Position.Y

	humanoid.WalkSpeed = MovementConfig.WalkSpeed
	humanoid.UseJumpPower = true
	humanoid.JumpPower = MovementConfig.JumpPower
	humanoid.CameraOffset = Vector3.zero

	createSprintDust(rootPart, currentFootOffset)
	resolveFootChakraEffects(character, humanoid)
	updateFootChakraEffects()
	updateSolidRayFilter()
	applyCameraPreset(cameraPresetIndex)
	if camera then
		camera.FieldOfView = MovementConfig.DefaultFOV
	end
	currentTargetFOV = MovementConfig.DefaultFOV

	table.insert(charConnections, humanoid.Died:Connect(function()
		cleanupCharacter()
		chakraControlActive = false
		isExhausted = false
		movementState = "Idle"
		syncAllHudAttributes(true)
	end))

	table.insert(charConnections, character.AncestryChanged:Connect(function(_, parent)
		if parent == nil and currentCharacter == character then
			cleanupCharacter()
		end
	end))

	setHudAttribute("ChakraControlAutoDisabledAt", 0, true)
	syncAllHudAttributes(true)
end

--------------------------------------------------------------------------------
-- Loops principais: Heartbeat (física/estados/recursos) e visuais/câmera
--------------------------------------------------------------------------------

local function updateResources(dt: number, now: number)
	refreshResourceMaximums()
	-- Stamina
	if isSprinting or isWaterSprinting then
		stamina = math.max(0, stamina - MovementConfig.StaminaDrainPerSecond * dt)
		lastStaminaSpendTime = now
		if stamina <= 0 then
			isExhausted = true
			setSprintingFlag(false)
		end
	elseif not isDashing and stamina < maxStamina then
		if (now - lastStaminaSpendTime) >= MovementConfig.StaminaRegenDelay then
			stamina = math.min(maxStamina, stamina + MovementConfig.StaminaRegenPerSecond * dt)
			if isExhausted and stamina >= MovementConfig.MinStaminaToSprint then
				isExhausted = false
			end
		end
	end

	-- Chakra
	if isChargingChakra then
		if (now - chargeStartTime) >= MovementConfig.ChakraChargeStartDelay then
			chakra = math.min(maxChakra, chakra + MovementConfig.ChakraChargeRate * dt)
		end
	elseif chakraControlActive then
		if not isWallRunning and not isWaterWalking then
			drainChakra(MovementConfig.ChakraControlPassiveDrainPerSecond, dt)
		end
		if chakra <= 0 then
			chakraControlActive = false
			disableWaterSupport()
			if isWallRunning then
				exitWallRun(true)
			end
			updateFootChakraEffects()
			sendAction("ChakraControl", false)
			setHudAttribute("ChakraControlActive", false, true)
			setHudAttribute("ChakraControlAutoDisabledAt", now, true)
		end
	elseif not isWallRunning and not isWaterWalking and not isDashing and chakra < maxChakra then
		if (now - lastChakraSpendTime) >= MovementConfig.ChakraRegenDelay then
			chakra = math.min(maxChakra, chakra + MovementConfig.ChakraRegenPerSecond * dt)
		end
	end
end

local function stepMovement(dt: number)
	local humanoid = currentHumanoid
	local rootPart = currentRootPart
	if not humanoid or not rootPart or humanoid.Health <= 0 then
		return
	end

	if isMenuOpen() then
		wasMenuOpen = true
		endDash()
		endSlide()
		endNinjaRoll()
		exitWallRun(true)
		if isVaulting then
			endLedgeVault()
		end
		stopChargingChakra()
		cancelJumpCharge()
		isChakraJumpActive = false
		setSprintingFlag(false)
		disableWaterSupport()
		isChargeHeld = false
		isSpaceHeld = false
		ninjaJumpPending = false
		continuousMoveTime = 0
		progressiveSprintAlpha = 0
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		movementState = "Idle"
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 0
		end
		syncAllHudAttributes(false)
		return
	end

	if wasMenuOpen or humanoid.JumpPower ~= MovementConfig.JumpPower then
		wasMenuOpen = false
		humanoid.JumpPower = MovementConfig.JumpPower
	end

	local now = os.clock()
	local clampedDt = math.min(dt, 0.1)
	local moveDir = humanoid.MoveDirection
	local isMoving = moveDir.Magnitude > 0.05
	local localIsBlocking = isLocalBlocking()
	isWaterSprinting = false

	-- Estado 1: Dash / Shunshin
	if isDashing then
		if now >= dashEndTime then
			endDash()
		else
			if activeLinearVelocity then
				activeLinearVelocity.VectorVelocity = dashDirection * MovementConfig.DashSpeed
			end
			movementState = "Dash"
			updateResources(clampedDt, now)
			if sprintDustEmitter then
				sprintDustEmitter.Rate = 0
			end
			syncAllHudAttributes(false)
			return
		end
	end

	-- Estado 2: LedgeVault
	if isVaulting then
		local feetY = rootPart.Position.Y - currentFootOffset
		if now >= vaultEndTime or feetY > (vaultTargetTopY + 0.3) then
			endLedgeVault()
		else
			movementState = "LedgeVault"
			updateResources(clampedDt, now)
			if sprintDustEmitter then
				sprintDustEmitter.Rate = 0
			end
			syncAllHudAttributes(false)
			return
		end
	end

	-- Estado 2.5: Slide (LeftControl)
	if isSliding then
		if localIsBlocking or now >= slideEndTime then
			endSlide()
		else
			local progress = math.clamp((now - slideStartTime) / math.max(0.05, MovementConfig.SlideDuration), 0, 1)
			local currentSpeed = MovementConfig.SlideSpeed * (1 - progress * 0.58)
			if activeLinearVelocity then
				activeLinearVelocity.VectorVelocity = slideDirection * currentSpeed
			end
			movementState = "Slide"
			tweenFOV(MovementConfig.SprintFOV)
			if sprintDustEmitter then
				sprintDustEmitter.Rate = 28
			end
			updateResources(clampedDt, now)
			syncAllHudAttributes(false)
			return
		end
	end

	-- Estado 2.6: Ninja Roll (aterrissagem de queda alta em movimento)
	if isNinjaRolling then
		if localIsBlocking or now >= ninjaRollEndTime then
			endNinjaRoll()
		else
			local progress = math.clamp((now - ninjaRollStartTime) / math.max(0.05, MovementConfig.NinjaRollDuration), 0, 1)
			local currentSpeed = MovementConfig.NinjaRollForwardBoost * (1 - progress * 0.45)
			if activeLinearVelocity then
				activeLinearVelocity.VectorVelocity = ninjaRollDirection * currentSpeed
			end
			movementState = "Slide"
			if sprintDustEmitter then
				sprintDustEmitter.Rate = 24
			end
			updateResources(clampedDt, now)
			syncAllHudAttributes(false)
			return
		end
	end

	-- Estado 3: WallRun
	if isWallRunning then
		if localIsBlocking then
			exitWallRun(true)
		else
			local aliveChakra = chakraControlActive and drainChakra(MovementConfig.WallRunChakraDrainPerSecond, clampedDt)
			if not aliveChakra then
				exitWallRun(true)
			else
				-- Verifica se o jogador soltou movimento ou puxou para longe da parede (S)
				local awayDot = isMoving and moveDir.Unit:Dot(wallRunNormal) or 0
				if not isMoving or awayDot > 0.65 then
					exitWallRun(true)
				else
					-- Verifica LedgeVault ao chegar no topo da parede/obstáculo
					if tryLedgeVault(-wallRunNormal) then
						updateResources(clampedDt, now)
						syncAllHudAttributes(false)
						return
					end

					-- Re-projeta raycast contra a parede (suporta troncos cilíndricos!)
					local worldUp = Vector3.new(0, 1, 0)
					local wallRight = worldUp:Cross(wallRunNormal)
					if wallRight.Magnitude > 0.001 then
						wallRight = wallRight.Unit
					else
						wallRight = Vector3.new(1, 0, 0)
					end

					local strafeInput = moveDir:Dot(wallRight)
					local forwardInput = moveDir:Dot(-wallRunNormal)

					local probeDistance = MovementConfig.WallCheckDistance + 2.2
					local wallHit = workspace:Raycast(rootPart.Position, -wallRunNormal * probeDistance, solidRayParams)
					if not wallHit and math.abs(strafeInput) > 0.2 then
						local curvedProbe = (-wallRunNormal + wallRight * math.sign(strafeInput) * 0.45).Unit
						wallHit = workspace:Raycast(rootPart.Position, curvedProbe * probeDistance, solidRayParams)
					end

					if not wallHit or math.abs(wallHit.Normal.Y) >= MovementConfig.WallNormalMaxAbsY then
						exitWallRun(true)
					else
						wallRunNormal = Vector3.new(wallHit.Normal.X, 0, wallHit.Normal.Z).Unit
						wallRight = worldUp:Cross(wallRunNormal).Unit

						local upSpeed = MovementConfig.WallRunUpSpeed
							+ (MovementConfig.WallRunSprintUpSpeed - MovementConfig.WallRunUpSpeed)
								* (not isExhausted and progressiveSprintAlpha or 0)
						local desiredTangent = Vector3.zero
						if forwardInput > 0.1 then
							desiredTangent += worldUp * (upSpeed * math.clamp(forwardInput, 0.35, 1))
						end
						if math.abs(strafeInput) > 0.1 then
							desiredTangent += wallRight * (MovementConfig.WallRunStrafeSpeed * strafeInput)
						end
						if desiredTangent.Magnitude < 0.5 then
							desiredTangent = worldUp * (upSpeed * 0.7)
						end

						-- Corrige suavemente distância até a superfície
						local offsetError = wallHit.Distance - MovementConfig.WallRunDesiredOffset
						local stickVel = -wallRunNormal * math.clamp(offsetError * 6, -8, MovementConfig.WallRunStickSpeed)

						if activeLinearVelocity then
							activeLinearVelocity.VectorVelocity = desiredTangent + stickVel
						end

						if activeAlignOrientation then
							local lookDir = desiredTangent - wallRunNormal * desiredTangent:Dot(wallRunNormal)
							if lookDir.Magnitude > 0.05 then
								activeAlignOrientation.CFrame = CFrame.lookAt(Vector3.zero, lookDir.Unit, wallRunNormal)
							end
						end

						movementState = "WallRun"
						tweenFOV(MovementConfig.WallRunFOV)
						if sprintDustEmitter then
							sprintDustEmitter.Rate = 0
						end
						updateResources(clampedDt, now)
						syncAllHudAttributes(false)
						return
					end
				end
			end
		end
	end

	-- Verifica superfície de água abaixo dos pés
	local overWater, waterTopY = detectWaterSurface(rootPart)
	local feetY = rootPart.Position.Y - currentFootOffset
	local canWalkOnWater = overWater and chakraControlActive and chakra > 0

	if canWalkOnWater then
		-- Caso o jogador ative Controle de Chakra dentro d'água rasa, eleva suavemente até o topo primeiro
		local depthBelow = waterTopY - feetY
		if depthBelow > 0.15 and depthBelow <= MovementConfig.WaterLiftMaxDepth and rootPart.AssemblyLinearVelocity.Y >= -20 then
			rootPart.CFrame += Vector3.new(0, depthBelow + 0.05, 0)
			feetY = waterTopY + 0.05
		end

		-- Só ativa colisão do suporte se os pés já estiverem próximos ou acima da superfície (evita prender sob a água)
		if feetY >= waterTopY - 0.6 then
			local support = ensureWaterSupport()
			support.Size = MovementConfig.WaterSupportSize
			support.Position = Vector3.new(rootPart.Position.X, waterTopY - support.Size.Y * 0.5, rootPart.Position.Z)
			support.CanCollide = true
		else
			disableWaterSupport()
		end
	else
		disableWaterSupport()
	end

	local onWaterSurface = canWalkOnWater
		and (
			(humanoid.FloorMaterial ~= Enum.Material.Air and math.abs(feetY - waterTopY) <= 1.1)
			or (math.abs(feetY - waterTopY) <= 0.45 and rootPart.AssemblyLinearVelocity.Y <= 4)
		)
	local onSolidGround = humanoid.FloorMaterial ~= Enum.Material.Air and not onWaterSurface
	local isGrounded = onSolidGround or onWaterSurface

	-- Detecção de queda e aterrissagem suave (poeira)
	if not isGrounded then
		if jumpHoldPending or isChargingJump then
			cancelJumpCharge()
		end
		if not wasAirborne then
			wasAirborne = true
			airStartTime = now
			peakAirY = rootPart.Position.Y
		else
			peakAirY = math.max(peakAirY, rootPart.Position.Y)
		end

		-- Impulso extra ao segurar Espaço brevemente no início do pulo
		if ninjaJumpPending then
			if not isSpaceHeld then
				ninjaJumpPending = false
			elseif (now - spacePressedAt) >= MovementConfig.NinjaJumpHoldTime then
				applyNinjaJumpBoost(false)
			end
		end
	else
		hasDoubleJump = true
		airDashAvailable = MovementConfig.AirDashMaxPerAir or 1
		if wasAirborne then
			if isChakraJumpActive and (now - airStartTime) >= 0.08 then
				isChakraJumpActive = false
				setHudAttribute("IsChakraJumpActive", false, false)
			end
			if (now - airStartTime) < 0.08 and rootPart.AssemblyLinearVelocity.Y > 5 then
				peakAirY = math.max(peakAirY, rootPart.Position.Y)
			else
				local fallHeight = peakAirY - rootPart.Position.Y
				if fallHeight >= MovementConfig.MinFallDustHeight then
					local intensity = math.clamp(
						(fallHeight - MovementConfig.MinFallDustHeight)
							/ math.max(1, MovementConfig.MaxFallDustHeight - MovementConfig.MinFallDustHeight),
						0.15,
						1
					)
					local hitPos = Vector3.new(rootPart.Position.X, onWaterSurface and waterTopY or feetY, rootPart.Position.Z)
					if onWaterSurface then
						playWaterRippleVfx(hitPos)
						sendAction("WaterRipple", hitPos)
					else
						playLandingDustVfx(hitPos, intensity)
						sendAction("Land", hitPos, intensity)
					end
					addCameraShake(MovementConfig.LandingCameraShakeIntensity * intensity)
				end
				wasAirborne = false
				ninjaJumpPending = false
				ninjaJumpAppliedThisAir = false

				if not onWaterSurface and fallHeight >= MovementConfig.NinjaRollMinFallHeight and isMoving and not localIsBlocking and not isChargingChakra then
					startNinjaRoll(moveDir)
					peakAirY = rootPart.Position.Y
					updateResources(clampedDt, now)
					syncAllHudAttributes(false)
					return
				end
			end
		end
		peakAirY = rootPart.Position.Y
	end

	-- Carga do Pulo Aprimorado (segurar Espaço no chão >= JumpChargeHoldThreshold)
	if jumpHoldPending and isGrounded then
		if localIsBlocking or isChargingChakra then
			cancelJumpCharge()
		else
			local holdElapsed = now - jumpHoldStart
			if holdElapsed >= MovementConfig.JumpChargeHoldThreshold then
				isChargingJump = true
				jumpChargeAlpha = math.clamp(
					(holdElapsed - MovementConfig.JumpChargeHoldThreshold) / math.max(0.05, MovementConfig.JumpChargeMaxTime),
					0,
					1
				)
				setHudAttribute("IsChargingJump", true, false)
				setHudAttribute("JumpChargeAlpha", jumpChargeAlpha, false)
			end
		end
	elseif jumpHoldPending or isChargingJump then
		cancelJumpCharge()
	end

	-- Atualiza aceleração da corrida progressiva automática (WASD contínuo -> Sprint / Naruto Run)
	if isMoving and not localIsBlocking and not isChargingChakra and not isChargingJump and not isExhausted and stamina > 0 then
		if isGrounded then
			continuousMoveTime += clampedDt
		end
		local rampTime = math.max(0.05, MovementConfig.ProgressiveSprintRampTime)
		progressiveSprintAlpha = math.clamp((continuousMoveTime - MovementConfig.ProgressiveSprintDelay) / rampTime, 0, 1)
	else
		continuousMoveTime = 0
		progressiveSprintAlpha = 0
	end

	local maxRunSpeed = (chakraControlActive and chakra > 0) and MovementConfig.ChakraSprintSpeed or MovementConfig.SprintSpeed
	local progressiveSpeed = MovementConfig.WalkSpeed
		+ (maxRunSpeed - MovementConfig.WalkSpeed) * progressiveSprintAlpha
	local progressiveFOV = MovementConfig.DefaultFOV
		+ (MovementConfig.SprintFOV - MovementConfig.DefaultFOV) * progressiveSprintAlpha

	-- Verifica entrada em LedgeVault ou WallRun (quando movendo no ar ou acelerando contra parede)
	local sprintingCandidate = not localIsBlocking
		and not isChargingJump
		and isMoving
		and not isExhausted
		and stamina > 0
		and progressiveSprintAlpha >= MovementConfig.ProgressiveSprintPoseThreshold
	if not localIsBlocking and not isChargingJump and isMoving and (not isGrounded or progressiveSprintAlpha > 0.15) and not isChargingChakra then
		local probeDir = getHorizontalUnit(moveDir)
		-- Prioriza LedgeVault em degraus/muros baixos
		if tryLedgeVault(probeDir) then
			updateResources(clampedDt, now)
			syncAllHudAttributes(false)
			return
		end

		if chakraControlActive and chakra > 0 and now >= wallRunReenterBlockedUntil then
			local wallHit = workspace:Raycast(rootPart.Position, probeDir * MovementConfig.WallCheckDistance, solidRayParams)
			if wallHit and math.abs(wallHit.Normal.Y) < MovementConfig.WallNormalMaxAbsY then
				local intoDot = probeDir:Dot(-Vector3.new(wallHit.Normal.X, 0, wallHit.Normal.Z).Unit)
				if intoDot > 0.35 then
					enterWallRun(wallHit)
					updateResources(clampedDt, now)
					syncAllHudAttributes(false)
					return
				end
			end
		end
	end

	-- Estado 4: ChargeChakra (segurar C no chão e parado/reduzindo velocidade)
	local wantsCharge = not localIsBlocking and isChargeHeld and isGrounded
	if wantsCharge then
		if not isChargingChakra then
			isChargingChakra = true
			chargeStartTime = now
			setHudAttribute("ChargeChakraStart", chargeStartTime, true)
			setLocalChargeAuraEnabled(true)
			if not chargeLoopPlaying then
				chargeLoopPlaying = true
				startSfxLoop("ChargeChakra")
			end
			sendAction("ChargeChakra", true)
		end
		setSprintingFlag(false)
		humanoid.WalkSpeed = MovementConfig.ChargeChakraWalkSpeed
		if onWaterSurface then
			if not drainChakra(MovementConfig.WaterWalkChakraDrainPerSecond, clampedDt) then
				disableWaterSupport()
				stopChargingChakra()
			end
		end
		movementState = "ChargeChakra"
		tweenFOV(MovementConfig.DefaultFOV)
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 0
		end
		updateResources(clampedDt, now)
		syncAllHudAttributes(false)
		return
	elseif isChargingChakra then
		stopChargingChakra()
	end

	-- Estado 5: WaterWalk (Suimen Hokou)
	if onWaterSurface then
		isWaterWalking = true
		local sprintOnWater = sprintingCandidate
		local drainRate = sprintOnWater
			and MovementConfig.WaterSprintChakraDrainPerSecond
			or MovementConfig.WaterWalkChakraDrainPerSecond
		if not drainChakra(drainRate, clampedDt) then
			disableWaterSupport()
			setSprintingFlag(false)
			humanoid.WalkSpeed = localIsBlocking and getBlockWalkSpeed() or MovementConfig.WalkSpeed
			movementState = "Airborne"
			tweenFOV(MovementConfig.DefaultFOV)
		else
			setSprintingFlag(false)
			isWaterSprinting = sprintOnWater
			humanoid.WalkSpeed = localIsBlocking and getBlockWalkSpeed() or (isChargingJump and 12 or progressiveSpeed)
			tweenFOV((localIsBlocking or isChargingJump) and MovementConfig.DefaultFOV or progressiveFOV)

			local rippleInterval = isMoving and MovementConfig.WaterRippleInterval or MovementConfig.WaterRippleIdleInterval
			if (now - lastWaterRippleTime) >= rippleInterval then
				lastWaterRippleTime = now
				local ripplePos = Vector3.new(rootPart.Position.X, waterTopY, rootPart.Position.Z)
				playWaterRippleVfx(ripplePos)
				sendAction("WaterRipple", ripplePos)
			end
			if isMoving and (now - lastWaterStepTime) >= 0.28 then
				lastWaterStepTime = now
				playSfx("WaterStep")
			end

			movementState = "WaterWalk"
		end
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 0
		end
		updateResources(clampedDt, now)
		syncAllHudAttributes(false)
		return
	else
		isWaterWalking = false
	end

	-- Estado 6: Airborne
	if not isGrounded then
		setSprintingFlag(false)
		humanoid.WalkSpeed = localIsBlocking and getBlockWalkSpeed() or progressiveSpeed
		tweenFOV(localIsBlocking and MovementConfig.DefaultFOV or progressiveFOV)

		-- Queda mais lenta e suave (hang-time estilo shinobi) sem afetar subida nem movers ativos
		local airVel = rootPart.AssemblyLinearVelocity
		if airVel.Y < 4 then
			local fallScale = MovementConfig.FallGravityScale or 0.44
			local maxFallSpeed = MovementConfig.MaxFallSpeed or 56
			local compensation = workspace.Gravity * math.clamp(1 - fallScale, 0, 0.85) * clampedDt
			local softenedY = math.max(-maxFallSpeed, math.min(airVel.Y + compensation, 4))
			rootPart.AssemblyLinearVelocity = Vector3.new(airVel.X, softenedY, airVel.Z)
		end

		movementState = "Airborne"
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 0
		end
		updateResources(clampedDt, now)
		syncAllHudAttributes(false)
		return
	end

	-- Estados 7, 8, 9: Sprint / Walk / Idle
	if localIsBlocking then
		setSprintingFlag(false)
		humanoid.WalkSpeed = getBlockWalkSpeed()
		tweenFOV(MovementConfig.DefaultFOV)
		movementState = isMoving and "Walk" or "Idle"
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 0
		end
	elseif isChargingJump then
		setSprintingFlag(false)
		humanoid.WalkSpeed = 12
		tweenFOV(MovementConfig.DefaultFOV)
		movementState = isMoving and "Walk" or "Idle"
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 0
		end
	elseif sprintingCandidate then
		setSprintingFlag(true)
		humanoid.WalkSpeed = progressiveSpeed
		tweenFOV(progressiveFOV)
		movementState = "Sprint"
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 12
		end
		if (now - lastFootstepTime) >= 0.24 then
			lastFootstepTime = now
			playSfx("Footstep")
		end
	elseif isMoving then
		setSprintingFlag(false)
		humanoid.WalkSpeed = progressiveSpeed
		tweenFOV(progressiveFOV)
		movementState = "Walk"
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 0
		end
	else
		setSprintingFlag(false)
		humanoid.WalkSpeed = MovementConfig.WalkSpeed
		tweenFOV(MovementConfig.DefaultFOV)
		movementState = "Idle"
		if sprintDustEmitter then
			sprintDustEmitter.Rate = 0
		end
	end

	updateResources(clampedDt, now)
	syncAllHudAttributes(false)
end

local isLmbCameraDown = false
local isLmbCameraDragging = false
local lmbPressPosition = Vector2.zero
local lmbPendingDeltaX = 0
local lmbPendingDeltaY = 0
local LMB_DRAG_THRESHOLD = 6
local LMB_CAMERA_SENSITIVITY = 0.0055

local function stopLmbCameraDrag()
	local wasDragging = isLmbCameraDragging
	isLmbCameraDown = false
	isLmbCameraDragging = false
	lmbPendingDeltaX = 0
	lmbPendingDeltaY = 0
	if localPlayer:GetAttribute("IsLmbCameraDragging") == true then
		localPlayer:SetAttribute("IsLmbCameraDragging", false)
	end
	if wasDragging
		and localPlayer.CameraMode ~= Enum.CameraMode.LockFirstPerson
		and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition
	then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

local function updateVisualsAndCamera(dt: number)
	local clampedDt = math.min(dt, 0.1)

	-- Controle de câmera arrastando com o Botão Esquerdo do Mouse (LMB) sem acionar a defesa (RMB)
	if isLmbCameraDragging and not isMenuOpen() and (lmbPendingDeltaX ~= 0 or lmbPendingDeltaY ~= 0) then
		if not camera then
			camera = workspace.CurrentCamera
		end
		if camera and camera.CameraType == Enum.CameraType.Custom then
			local focusPos = camera.Focus.Position
			local offset = camera.CFrame.Position - focusPos
			local dist = offset.Magnitude
			if dist > 0.25 then
				local yaw = math.atan2(-offset.X, -offset.Z) - lmbPendingDeltaX * LMB_CAMERA_SENSITIVITY
				local horiz = math.sqrt(offset.X * offset.X + offset.Z * offset.Z)
				local pitch = math.atan2(offset.Y, horiz) + lmbPendingDeltaY * LMB_CAMERA_SENSITIVITY
				pitch = math.clamp(pitch, math.rad(-75), math.rad(75))
				local cosPitch = math.cos(pitch)
				local newOffset = Vector3.new(
					-math.sin(yaw) * cosPitch * dist,
					math.sin(pitch) * dist,
					-math.cos(yaw) * cosPitch * dist
				)
				camera.CFrame = CFrame.lookAt(focusPos + newOffset, focusPos)
			end
		end
		lmbPendingDeltaX = 0
		lmbPendingDeltaY = 0
	end

	-- Atualiza aura de recarga de chakra local e replicadas (brilho, anel duplo Neon e pulsos subindo)
	local now = os.clock()
	if localChargeAura and currentRootPart then
		updateChargeAuraVisuals(localChargeAura, currentRootPart, currentFootOffset, now)
	end

	for otherPlayer, bundle in remoteChargeAuras do
		local char = otherPlayer.Character
		local rp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if rp and hum and hum.Health > 0 and bundle.container.Parent then
			updateChargeAuraVisuals(bundle, rp, computeFootOffset(hum, rp), now)
		else
			destroyChargeAura(bundle)
			remoteChargeAuras[otherPlayer] = nil
		end
	end

	-- FOV suave via Spring + micro camera shake amortecido
	if not camera then
		camera = workspace.CurrentCamera
	end
	if camera then
		local smoothFov = math.clamp(fovSpring:Update(clampedDt), 55, 105)
		if math.abs(camera.FieldOfView - smoothFov) > 0.02 then
			camera.FieldOfView = smoothFov
		end
		local shakeOff = moveShakeSpring:Update(clampedDt)
		if shakeOff.Magnitude > 0.002 then
			camera.CFrame = camera.CFrame * CFrame.new(shakeOff.X, shakeOff.Y, 0)
		end
	end
	shakeIntensity = math.max(0, shakeIntensity - clampedDt * 1.9)
end

--------------------------------------------------------------------------------
-- Entradas de teclado e eventos de rede
--------------------------------------------------------------------------------

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or isMenuOpen() then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if localPlayer.CameraMode ~= Enum.CameraMode.LockFirstPerson then
			isLmbCameraDown = true
			isLmbCameraDragging = false
			lmbPressPosition = Vector2.new(input.Position.X, input.Position.Y)
			lmbPendingDeltaX = 0
			lmbPendingDeltaY = 0
			localPlayer:SetAttribute("IsLmbCameraDragging", false)
		end
		return
	end

	local keys = MovementConfig.Keybinds
	if input.KeyCode == keys.Dash then
		tryDash()
	elseif input.KeyCode == keys.Slide then
		trySlide()
	elseif input.KeyCode == keys.ChargeChakra then
		isChargeHeld = true
	elseif input.KeyCode == keys.ToggleChakraControl then
		if not chakraControlActive then
			if chakra <= 0.5 then
				return
			end
			chakraControlActive = true
		else
			chakraControlActive = false
			disableWaterSupport()
			if isWallRunning then
				exitWallRun(true)
			end
		end
		setHudAttribute("ChakraControlActive", chakraControlActive, true)
		updateFootChakraEffects()
		sendAction("ChakraControl", chakraControlActive)
	elseif input.KeyCode == keys.ToggleCameraPreset then
		cameraPresetIndex = (cameraPresetIndex % #cameraPresets) + 1
		applyCameraPreset(cameraPresetIndex)
	end
end)

UserInputService.InputChanged:Connect(function(input: InputObject)
	if not isLmbCameraDown or isMenuOpen() then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement then
		return
	end
	if not isLmbCameraDragging then
		local curPos = Vector2.new(input.Position.X, input.Position.Y)
		local moved = (curPos - lmbPressPosition).Magnitude
		if moved >= LMB_DRAG_THRESHOLD or input.Delta.Magnitude >= LMB_DRAG_THRESHOLD then
			isLmbCameraDragging = true
			localPlayer:SetAttribute("IsLmbCameraDragging", true)
			if localPlayer.CameraMode ~= Enum.CameraMode.LockFirstPerson then
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
			end
			lmbPendingDeltaX += input.Delta.X
			lmbPendingDeltaY += input.Delta.Y
		end
	else
		lmbPendingDeltaX += input.Delta.X
		lmbPendingDeltaY += input.Delta.Y
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		stopLmbCameraDrag()
	end
	local keys = MovementConfig.Keybinds
	if input.KeyCode == keys.ChargeChakra then
		isChargeHeld = false
		stopChargingChakra()
	elseif input.KeyCode == Enum.KeyCode.Space then
		isSpaceHeld = false
		ninjaJumpPending = false
	end
end)

UserInputService.WindowFocusReleased:Connect(function()
	stopLmbCameraDrag()
	continuousMoveTime = 0
	progressiveSprintAlpha = 0
	isChargeHeld = false
	isSpaceHeld = false
	ninjaJumpPending = false
	cancelJumpCharge()
	stopChargingChakra()
end)

UserInputService.JumpRequest:Connect(function()
	if isMenuOpen() then
		return
	end
	if isWallRunning and not isLocalBlocking() then
		performWallJump()
	end
end)

local function bindResourceSpendEvent()
	local existing = localPlayer:FindFirstChild("ResourceSpendEvent")
	local resourceEvent: BindableEvent
	if existing and existing:IsA("BindableEvent") then
		resourceEvent = existing
	else
		if existing then
			existing:Destroy()
		end
		resourceEvent = Instance.new("BindableEvent")
		resourceEvent.Name = "ResourceSpendEvent"
		resourceEvent.Parent = localPlayer
	end

	resourceEvent.Event:Connect(function(resourceType: string, amount: number?)
		if resourceType == "Stamina" then
			if typeof(amount) == "number" and amount == amount and amount > 0 then
				spendStamina(amount)
				if isExhausted then
					setSprintingFlag(false)
				end
				syncAllHudAttributes(true)
			end
		elseif resourceType == "RestoreStamina" then
			if typeof(amount) == "number" and amount == amount and amount < math.huge and amount > 0 then
				stamina = math.min(maxStamina, stamina + amount)
				if isExhausted and stamina >= MovementConfig.MinStaminaToSprint then
					isExhausted = false
				end
				syncAllHudAttributes(true)
			end
		elseif resourceType == "Chakra" then
			if typeof(amount) == "number" and amount == amount and amount > 0 then
				spendChakra(amount)
				syncAllHudAttributes(true)
			end
		elseif resourceType == "CancelMovement" then
			endDash()
			endSlide()
			endNinjaRoll()
			exitWallRun(true)
			cancelJumpCharge()
			stopChargingChakra()
			setSprintingFlag(false)
			syncAllHudAttributes(true)
		end
	end)
end

local function bindRemotes()
	local remotesFolder = ReplicatedStorage:WaitForChild(MovementConfig.RemotesFolderName, 15)
	if not remotesFolder then
		return
	end
	local actionEv = remotesFolder:WaitForChild(MovementConfig.MovementActionRemoteName, 10)
	local vfxEv = remotesFolder:WaitForChild(MovementConfig.MovementVFXRemoteName, 10)
	if actionEv and actionEv:IsA("RemoteEvent") then
		movementActionRemote = actionEv
	end
	if vfxEv and vfxEv:IsA("RemoteEvent") then
		movementVFXRemote = vfxEv
		vfxEv.OnClientEvent:Connect(function(sourcePlayer: Player, vfxType: string, arg1: any, arg2: any)
			if sourcePlayer == localPlayer then
				return
			end
			if vfxType == "DashStart" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
				playShunshinVfx(arg1, arg2, false)
			elseif vfxType == "DashEnd" and typeof(arg1) == "Vector3" then
				playShunshinVfx(arg1, Vector3.new(0, 0, -1), true)
			elseif vfxType == "WallJump" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
				playChakraJumpVfx(arg1, arg2)
			elseif vfxType == "NinjaJump" and typeof(arg1) == "Vector3" then
				playChakraJumpVfx(arg1, Vector3.new(0, 1, 0))
			elseif vfxType == "DoubleJump" and typeof(arg1) == "Vector3" then
				playDoubleJumpVfx(arg1)
			elseif vfxType == "Land" and typeof(arg1) == "Vector3" then
				playLandingDustVfx(arg1, typeof(arg2) == "number" and arg2 or 0.5)
			elseif vfxType == "WaterRipple" and typeof(arg1) == "Vector3" then
				playWaterRippleVfx(arg1)
			elseif vfxType == "ChargeChakra" and typeof(arg1) == "boolean" then
				local existing = remoteChargeAuras[sourcePlayer]
				if arg1 then
					if not existing then
						local char = sourcePlayer.Character
						local rp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
						local hum = char and char:FindFirstChildOfClass("Humanoid")
						if char and rp and hum and hum.Health > 0 then
							remoteChargeAuras[sourcePlayer] = createChargeAura(char, rp, computeFootOffset(hum, rp))
						end
					end
				elseif existing then
					destroyChargeAura(existing)
					remoteChargeAuras[sourcePlayer] = nil
				end
			end
		end)
	end
end

local function bindUtilityRemotes()
	local remotesFolder = ReplicatedStorage:WaitForChild(MovementConfig.RemotesFolderName, 15)
	if not remotesFolder then
		return
	end

	task.spawn(function()
		local invEv = remotesFolder:WaitForChild("InventoryAction", 15)
		if invEv and invEv:IsA("RemoteEvent") then
			invEv.OnClientEvent:Connect(function(action: any, payload: any)
				if action ~= "ApplyResource" or type(payload) ~= "table" then
					return
				end
				local changed = false
				local addChakra = payload.chakra
				if typeof(addChakra) == "number" and addChakra == addChakra and addChakra < math.huge and addChakra > 0 then
					chakra = math.min(maxChakra, chakra + addChakra)
					changed = true
				end
				local addStamina = payload.stamina
				if typeof(addStamina) == "number" and addStamina == addStamina and addStamina < math.huge and addStamina > 0 then
					stamina = math.min(maxStamina, stamina + addStamina)
					if isExhausted and stamina >= MovementConfig.MinStaminaToSprint then
						isExhausted = false
					end
					changed = true
				end
				if changed then
					syncAllHudAttributes(true)
				end
			end)
		end
	end)

	task.spawn(function()
		local debugEv = remotesFolder:WaitForChild("DebugAction", 15)
		if debugEv and debugEv:IsA("RemoteEvent") then
			debugEv.OnClientEvent:Connect(function(action: any)
				if action ~= "RefillClientResources" then
					return
				end
				refreshResourceMaximums()
				chakra = maxChakra
				stamina = maxStamina
				isExhausted = false
				dashCooldownEnd = 0
				syncAllHudAttributes(true)
			end)
		end
	end)
end

Players.PlayerRemoving:Connect(function(player: Player)
	local aura = remoteChargeAuras[player]
	if aura then
		destroyChargeAura(aura)
		remoteChargeAuras[player] = nil
	end
end)

workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	camera = workspace.CurrentCamera
end)

--------------------------------------------------------------------------------
-- Inicialização
--------------------------------------------------------------------------------

local function stepMovementAndFx(dt: number)
	stepMovement(dt)
	updateFootChakraEffects()
end

initWaterRegistry()
applyCameraPreset(cameraPresetIndex)
bindResourceSpendEvent()

localPlayer:GetAttributeChangedSignal("MaxStaminaRPG"):Connect(function()
	refreshResourceMaximums()
	stamina = math.min(maxStamina, stamina)
	syncAllHudAttributes(true)
end)
localPlayer:GetAttributeChangedSignal("MaxChakraRPG"):Connect(function()
	refreshResourceMaximums()
	chakra = math.min(maxChakra, chakra)
	syncAllHudAttributes(true)
end)
syncAllHudAttributes(true)
task.spawn(bindRemotes)
task.spawn(bindUtilityRemotes)

localPlayer.CharacterAdded:Connect(onCharacterAdded)
localPlayer.CharacterRemoving:Connect(function()
	cleanupCharacter()
end)

if localPlayer.Character then
	task.spawn(onCharacterAdded, localPlayer.Character)
end

ContextActionService:BindActionAtPriority(
	"ShinobiChargeJump",
	handleJumpAction,
	false,
	Enum.ContextActionPriority.High.Value + 50,
	Enum.KeyCode.Space
)

RunService.Heartbeat:Connect(stepMovementAndFx)
RunService:BindToRenderStep("NaruGameVisualsAndCamera", Enum.RenderPriority.Camera.Value + 1, updateVisualsAndCamera)
