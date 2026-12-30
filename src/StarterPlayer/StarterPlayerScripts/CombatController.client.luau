--!strict
-- CombatController.client.luau
-- Controla Hotbar de Combate Base (1: Taijutsu Leve, 2: Taijutsu Pesado + Ataque Carregado,
-- 3: Shuriken com mira central), Bloqueio/Perfect Guard (RMB / Mouse 2),
-- publica atributos de estado limpos para o AnimationController e ShinobiHUD,
-- ponte de recursos com MovementController e VFX replicados (números flutuantes, faíscas,
-- Parry dourado, Shuriken 3D, Clone fiel + POOF anime, Aura de Carga e Guard Break).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local CombatConfig = require(ReplicatedStorage:WaitForChild("CombatConfig"))
local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementConfig"))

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

local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera
local rng = Random.new()

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Spring = require(SharedFolder:WaitForChild("Spring"))
local VfxKitRegistry = require(SharedFolder:WaitForChild("VfxKitRegistry"))
local combatShakeSpring = Spring.newVector3(Vector3.zero, 0.55, 16)

local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

-- Pasta local de VFX temporários (não replicada)
local localVfxFolder = workspace:FindFirstChild("LocalCombatVFX") :: Folder?
if not localVfxFolder then
	local folder = Instance.new("Folder")
	folder.Name = "LocalCombatVFX"
	folder.Parent = workspace
	localVfxFolder = folder
end

-- RaycastParams reutilizável para mira da Shuriken
local aimRayParams = RaycastParams.new()
aimRayParams.FilterType = Enum.RaycastFilterType.Exclude
aimRayParams.RespectCanCollide = false

-- Rede e ponte de recursos (BindableEvent criado pelo MovementController)
local combatActionRemote: RemoteEvent? = nil
local combatVFXRemote: RemoteEvent? = nil
local resourceSpendEvent: BindableEvent? = nil

-- Referências do personagem atual
local currentCharacter: Model? = nil
local currentHumanoid: Humanoid? = nil
local currentRootPart: BasePart? = nil
local charConnections: { RBXScriptConnection } = {}

-- Limpeza de impulso do Finisher
local activeLungeAttachment: Attachment? = nil
local activeLungeVelocity: LinearVelocity? = nil
local lungeCleanupToken = 0

-- Limpeza de knockback recebido (LinearVelocity curta para funcionar no chão)
local activeKnockbackAttachment: Attachment? = nil
local activeKnockbackVelocity: LinearVelocity? = nil
local knockbackCleanupToken = 0

-- Estado de combate local e Hotbar Base (1 = Leve, 2 = Pesado, 3 = Shuriken Toggle)
local activeHotbarSlot = 1
local lastTaijutsuSlot = 1
local lastAttackMode = "Light"

local isAttacking = false
local isBlocking = false
local isThrowingShuriken = false
local comboIndex = 0
local comboCount = 0
local lastAttackTime = -100
local lastLandedHitTime = -100
local nextAttackAllowedAt = 0

-- Estado do Ataque Pesado Carregado (Slot 2 / B)
local heavyHoldPending = false
local heavyHoldStart = 0
local isHeavyCharging = false
local heavyChargeStart = 0
local heavyChargeAlpha = 0
local heavyChargeFullNotified = false
local lastHeavyReleaseAt = -100

-- Referências do VFX de aura do Ataque Pesado Carregado
local heavyChargeOrb: Part? = nil
local heavyChargeWeld: WeldConstraint? = nil
local heavyChargeAtt: Attachment? = nil
local heavyChargeLight: PointLight? = nil
local heavyChargeEmitter: ParticleEmitter? = nil
local heavyChargeHighlight: Highlight? = nil

local shurikenCooldownEnd = 0
local shurikenAnimStart = 0
local shurikenAnimDuration = 0

local guardBreakUntil = 0
local lastGuardBreakTrigger = -100

local activeAttackHitIndex = 0
local activeAttackMode = "Light"
local activeAttackStart = 0
local activeAttackDuration = 0
local lastCombatPoseActive = false
local shakeIntensity = 0

-- Forward declaration para reutilizar o anel neon em spawnGuardBreakVfx
local spawnImpactRingAt: (
	position: Vector3,
	color: Color3,
	startRadius: number,
	endRadius: number,
	duration: number,
	segmentCount: number,
	thickness: number,
	tiltCF: CFrame?
) -> ()

-- Projéteis visuais de Shuriken (loop único compartilhado no Heartbeat)
type VisualShuriken = {
	id: number?,
	model: Model,
	position: Vector3,
	direction: Vector3,
	speed: number,
	distanceTraveled: number,
	maxRange: number,
	spinAngle: number,
}
local activeVisualShurikens: { VisualShuriken } = {}

--------------------------------------------------------------------------------
-- Utilitários de atributos, recursos e matemática
--------------------------------------------------------------------------------

local function getPlayerNumberAttr(name: string, fallback: number): number
	local val = localPlayer:GetAttribute(name)
	if typeof(val) == "number" then
		return val
	end
	return fallback
end

local function getPlayerBoolAttr(name: string, fallback: boolean): boolean
	local val = localPlayer:GetAttribute(name)
	if typeof(val) == "boolean" then
		return val
	end
	return fallback
end

local function getResourceSpendEvent(): BindableEvent?
	if resourceSpendEvent and resourceSpendEvent.Parent == localPlayer then
		return resourceSpendEvent
	end
	local found = localPlayer:FindFirstChild("ResourceSpendEvent")
	if found and found:IsA("BindableEvent") then
		resourceSpendEvent = found
		return found
	end
	return nil
end

local function spendResource(resourceName: string, amount: number)
	local ev = getResourceSpendEvent()
	if ev then
		ev:Fire(resourceName, amount)
	end
end

local function restoreStamina(amount: number)
	if amount <= 0 then
		return
	end
	local ev = getResourceSpendEvent()
	if ev then
		ev:Fire("RestoreStamina", amount)
	end
end

local function cancelMovement()
	local ev = getResourceSpendEvent()
	if ev then
		ev:Fire("CancelMovement")
	end
end

local function getEquippedStyle(): CombatConfig.FightingStyleConfig
	local styleAttr = localPlayer:GetAttribute("EquippedFightingStyle")
	if typeof(styleAttr) == "string" and CombatConfig.FightingStyles[styleAttr] then
		return CombatConfig.FightingStyles[styleAttr]
	end
	return CombatConfig.FightingStyles[CombatConfig.DefaultFightingStyleId]
end

local function getEquippedThrowable(): CombatConfig.ThrowableConfig
	local throwableAttr = localPlayer:GetAttribute("EquippedThrowable")
	if typeof(throwableAttr) == "string" and CombatConfig.Throwables[throwableAttr] then
		return CombatConfig.Throwables[throwableAttr]
	end
	return CombatConfig.Throwables[CombatConfig.DefaultThrowableId]
end

local function isGuardBroken(): boolean
	return os.clock() < guardBreakUntil
end

local function computeCombatPoseActive(): boolean
	return isAttacking or isBlocking or isThrowingShuriken or isHeavyCharging
end

-- ATENÇÃO: NÃO escreve IsBlocking nem ShadowCloneArmed (propriedade exclusiva do servidor!)
local function syncCombatAttributes()
	local poseActive = computeCombatPoseActive()
	localPlayer:SetAttribute("ActiveHotbarSlot", activeHotbarSlot)
	localPlayer:SetAttribute("IsThrowableEquipped", activeHotbarSlot == 3)
	localPlayer:SetAttribute("IsHeavyCharging", isHeavyCharging)
	localPlayer:SetAttribute("HeavyChargeAlpha", heavyChargeAlpha)
	localPlayer:SetAttribute("IsAttacking", isAttacking)
	localPlayer:SetAttribute("ActiveAttackHitIndex", activeAttackHitIndex)
	localPlayer:SetAttribute("ActiveAttackMode", activeAttackMode)
	localPlayer:SetAttribute("ActiveAttackStart", activeAttackStart)
	localPlayer:SetAttribute("ActiveAttackDuration", activeAttackDuration)
	localPlayer:SetAttribute("IsThrowingShuriken", isThrowingShuriken)
	localPlayer:SetAttribute("ShurikenAnimStart", shurikenAnimStart)
	localPlayer:SetAttribute("ShurikenAnimDuration", shurikenAnimDuration)
	localPlayer:SetAttribute("LocalIsBlocking", isBlocking)
	localPlayer:SetAttribute("IsCombatPoseActive", poseActive)
	localPlayer:SetAttribute("ComboCount", comboCount)
	lastCombatPoseActive = poseActive
end

local function syncCombatPoseActiveIfChanged()
	local poseActive = computeCombatPoseActive()
	if poseActive ~= lastCombatPoseActive then
		lastCombatPoseActive = poseActive
		localPlayer:SetAttribute("IsCombatPoseActive", poseActive)
	end
end

local function isBlockedByMovementState(): boolean
	local moveState = localPlayer:GetAttribute("MovementState")
	if moveState == "ChargeChakra" or moveState == "WallRun" then
		return true
	end
	if localPlayer:GetAttribute("IsChargingChakra") == true then
		return true
	end
	return false
end

local function addCameraShake(amount: number)
	shakeIntensity = math.min(0.6, math.max(shakeIntensity, amount))
	combatShakeSpring:Impulse(Vector3.new(
		rng:NextNumber(-1, 1) * amount * 14,
		rng:NextNumber(-1, 1) * amount * 14,
		0
	))
end

local function clearFinisherLunge()
	lungeCleanupToken += 1
	if activeLungeVelocity then
		activeLungeVelocity:Destroy()
		activeLungeVelocity = nil
	end
	if activeLungeAttachment then
		activeLungeAttachment:Destroy()
		activeLungeAttachment = nil
	end
end

local function applyFinisherLunge(rootPart: BasePart)
	cancelMovement()
	clearFinisherLunge()
	local token = lungeCleanupToken

	local att = Instance.new("Attachment")
	att.Name = "CombatFinisherLungeAtt"
	att.Parent = rootPart

	local look = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z)
	local dir = look.Magnitude > 0.001 and look.Unit or Vector3.new(0, 0, -1)

	local lv = Instance.new("LinearVelocity")
	lv.Name = "CombatFinisherLungeVel"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	lv.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	lv.MaxForce = CombatConfig.FinisherLungeMaxForce
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * CombatConfig.FinisherLungeSpeed
	lv.Parent = rootPart

	activeLungeAttachment = att
	activeLungeVelocity = lv

	task.delay(CombatConfig.FinisherLungeDuration, function()
		if lungeCleanupToken == token then
			clearFinisherLunge()
		end
	end)
end

local function clearKnockbackVelocity()
	knockbackCleanupToken += 1
	if activeKnockbackVelocity then
		activeKnockbackVelocity:Destroy()
		activeKnockbackVelocity = nil
	end
	if activeKnockbackAttachment then
		activeKnockbackAttachment:Destroy()
		activeKnockbackAttachment = nil
	end
end

local function applyIncomingKnockback(rootPart: BasePart, velocity: Vector3, isFinisher: boolean)
	clearKnockbackVelocity()
	clearFinisherLunge()
	if isFinisher then
		cancelMovement()
	end

	local token = knockbackCleanupToken
	local att = Instance.new("Attachment")
	att.Name = "CombatKnockbackAtt"
	att.Parent = rootPart

	local lv = Instance.new("LinearVelocity")
	lv.Name = "CombatKnockbackVel"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = 95000
	lv.VectorVelocity = velocity
	lv.Parent = rootPart

	activeKnockbackAttachment = att
	activeKnockbackVelocity = lv
	rootPart.AssemblyLinearVelocity = velocity

	task.delay(0.14, function()
		if knockbackCleanupToken == token then
			clearKnockbackVelocity()
		end
	end)
end

--------------------------------------------------------------------------------
-- VFX utilitários (Popups, Faíscas, Anel Neon, Highlight, Shuriken 3D, Fumaça Anime)
--------------------------------------------------------------------------------

local function createVfxAnchor(position: Vector3, lifetime: number): Part
	local part = Instance.new("Part")
	part.Name = "CombatVfxAnchor"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = position
	part.Parent = localVfxFolder or workspace
	Debris:AddItem(part, lifetime)
	return part
end

local function spawnWorldPopup(position: Vector3, text: string, color: Color3, duration: number?, widthPx: number?, heightPx: number?)
	local dur = duration or 0.78
	local anchor = createVfxAnchor(position, dur + 0.15)

	local gui = Instance.new("BillboardGui")
	gui.Name = "CombatStatusPopup"
	gui.Adornee = anchor
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(widthPx or 180, heightPx or 46)
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.15
	label.TextStrokeColor3 = Color3.fromRGB(16, 18, 24)
	label.Parent = gui

	TweenService:Create(
		anchor,
		TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = anchor.Position + Vector3.new(0, 2.8, 0) }
	):Play()

	task.delay(dur * 0.48, function()
		if label.Parent then
			TweenService:Create(
				label,
				TweenInfo.new(dur * 0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ TextTransparency = 1, TextStrokeTransparency = 1 }
			):Play()
		end
	end)
end

local function spawnFloatingDamage(position: Vector3, damage: number, isFinisher: boolean, wasBlocked: boolean)
	local jitter = Vector3.new(rng:NextNumber(-0.85, 0.85), rng:NextNumber(0.6, 1.3), rng:NextNumber(-0.85, 0.85))
	local anchor = createVfxAnchor(position + jitter, 0.95)

	local gui = Instance.new("BillboardGui")
	gui.Name = "DamagePopup"
	gui.Adornee = anchor
	gui.AlwaysOnTop = true
	gui.Size = isFinisher and UDim2.fromOffset(140, 68) or UDim2.fromOffset(96, 48)
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextStrokeTransparency = 0.2
	label.TextStrokeColor3 = Color3.fromRGB(16, 18, 24)

	if wasBlocked then
		label.Text = "BLOQ"
		label.TextColor3 = Color3.fromRGB(92, 198, 255)
	elseif isFinisher then
		label.Text = tostring(damage) .. "!"
		label.TextColor3 = Color3.fromRGB(255, 206, 48)
	else
		label.Text = tostring(damage)
		label.TextColor3 = (damage >= 14) and Color3.fromRGB(255, 238, 128) or Color3.fromRGB(255, 250, 235)
	end
	label.Parent = gui

	local rise = isFinisher and 3.6 or 2.5
	local duration = isFinisher and 0.82 or 0.68
	TweenService:Create(
		anchor,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = anchor.Position + Vector3.new(0, rise, 0) }
	):Play()

	if isFinisher and not wasBlocked then
		gui.Size = UDim2.fromOffset(180, 88)
		TweenService:Create(
			gui,
			TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(132, 62) }
		):Play()
	end

	task.delay(duration * 0.45, function()
		if label.Parent then
			TweenService:Create(
				label,
				TweenInfo.new(duration * 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ TextTransparency = 1, TextStrokeTransparency = 1 }
			):Play()
		end
	end)
end

local function spawnImpactSparksAndRing(position: Vector3, isFinisher: boolean, wasBlocked: boolean, attackerPlayer: Player?)
	if wasBlocked then
		local accentColor = Color3.fromRGB(88, 198, 255)
		local coreColor = Color3.fromRGB(190, 240, 255)
		local anchor = createVfxAnchor(position, 0.55)
		local att = Instance.new("Attachment")
		att.Parent = anchor

		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = SPARK_TEXTURE
		sparks.Color = ColorSequence.new(coreColor, accentColor)
		sparks.LightEmission = 0.85
		sparks.LightInfluence = 0
		sparks.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Lifetime = NumberRange.new(0.14, 0.24)
		sparks.Speed = NumberRange.new(6, 14)
		sparks.SpreadAngle = Vector2.new(140, 140)
		sparks.Drag = 4
		sparks.Rate = 0
		sparks.Parent = att
		sparks:Emit(8)

		local ringCFrame = CFrame.new(position)
		if attackerPlayer and attackerPlayer.Character then
			local aRoot = attackerPlayer.Character:FindFirstChild("HumanoidRootPart")
			if aRoot and aRoot:IsA("BasePart") then
				local delta = position - aRoot.Position
				if delta.Magnitude > 0.05 then
					ringCFrame = CFrame.lookAt(position, position + delta.Unit)
				end
			end
		end

		local segmentCount = 8
		local startRadius = 0.35
		local endRadius = 1.75
		local duration = 0.18
		local segThickness = 0.09

		for i = 1, segmentCount do
			local angle = (i / segmentCount) * math.pi * 2
			local nextAngle = ((i + 1) / segmentCount) * math.pi * 2
			local midAngle = (angle + nextAngle) * 0.5
			local dir = Vector3.new(math.cos(midAngle), math.sin(midAngle), 0)
			local segStartLen = 2 * startRadius * math.sin(math.pi / segmentCount) * 1.12
			local segEndLen = 2 * endRadius * math.sin(math.pi / segmentCount) * 1.12

			local seg = Instance.new("Part")
			seg.Name = "CombatBlockRingSeg"
			seg.Material = Enum.Material.Neon
			seg.Color = accentColor
			seg.Anchored = true
			seg.CanCollide = false
			seg.CanQuery = false
			seg.CanTouch = false
			seg.CastShadow = false
			seg.Transparency = 0.25
			seg.Size = Vector3.new(segStartLen, segThickness, segThickness)
			local rotZ = CFrame.Angles(0, 0, midAngle + math.pi * 0.5)
			seg.CFrame = ringCFrame * CFrame.new(dir * startRadius) * rotZ
			seg.Parent = localVfxFolder or workspace

			TweenService:Create(
				seg,
				TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					CFrame = ringCFrame * CFrame.new(dir * endRadius) * rotZ,
					Size = Vector3.new(segEndLen, segThickness * 0.35, segThickness * 0.35),
					Transparency = 1,
				}
			):Play()
			Debris:AddItem(seg, duration + 0.05)
		end
		return
	end

	-- Golpe normal (Taijutsu acertando): apenas um leve impacto de poeira
	local _ = isFinisher
	local anchor = createVfxAnchor(position, 0.55)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local dust = Instance.new("ParticleEmitter")
	dust.Texture = SMOKE_TEXTURE
	dust.Color = ColorSequence.new(Color3.fromRGB(224, 218, 206))
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	dust.Lifetime = NumberRange.new(0.22, 0.36)
	dust.Speed = NumberRange.new(3, 7)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Drag = 4
	dust.Rate = 0
	dust.Parent = att
	dust:Emit(6)
end

local function flashTargetHighlight(targetModel: Instance?, isFinisher: boolean, wasBlocked: boolean)
	-- Mantém apenas flash sutil em bloqueio para não poluir golpes normais de Taijutsu
	if not wasBlocked then
		return
	end
	local _ = isFinisher
	if not targetModel or not targetModel:IsA("Model") then
		return
	end
	local old = targetModel:FindFirstChild("CombatHitFlash")
	if old then
		old:Destroy()
	end

	local hl = Instance.new("Highlight")
	hl.Name = "CombatHitFlash"
	hl.Adornee = targetModel
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillColor = Color3.fromRGB(90, 200, 255)
	hl.OutlineColor = Color3.fromRGB(200, 240, 255)
	hl.FillTransparency = 0.65
	hl.OutlineTransparency = 0.35
	hl.Parent = targetModel

	TweenService:Create(
		hl,
		TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FillTransparency = 1, OutlineTransparency = 1 }
	):Play()
	Debris:AddItem(hl, 0.10)
end

local function spawnGroundDustRing(position: Vector3, ignoreModel: Instance?)
	local filter: { Instance } = {}
	if currentCharacter then
		table.insert(filter, currentCharacter)
	end
	if ignoreModel then
		table.insert(filter, ignoreModel)
	end
	if localVfxFolder then
		table.insert(filter, localVfxFolder)
	end
	local moveVfx = workspace:FindFirstChild("LocalMovementVFX")
	if moveVfx then
		table.insert(filter, moveVfx)
	end
	aimRayParams.FilterDescendantsInstances = filter
	local groundHit = workspace:Raycast(position + Vector3.new(0, 1.5, 0), Vector3.new(0, -10, 0), aimRayParams)
	local groundPos = groundHit and groundHit.Position or (position - Vector3.new(0, 2.8, 0))

	local anchor = createVfxAnchor(groundPos + Vector3.new(0, 0.15, 0), 0.75)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local dust = Instance.new("ParticleEmitter")
	dust.Texture = SMOKE_TEXTURE
	dust.Color = ColorSequence.new(Color3.fromRGB(224, 214, 192), Color3.fromRGB(168, 158, 138))
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(1, 2.4),
	})
	dust.Lifetime = NumberRange.new(0.28, 0.5)
	dust.Speed = NumberRange.new(7, 16)
	dust.SpreadAngle = Vector2.new(88, 88)
	dust.Drag = 4.5
	dust.Rate = 0
	dust.Parent = att
	dust:Emit(14)

	spawnImpactRingAt(
		groundPos + Vector3.new(0, 0.14, 0),
		Color3.fromRGB(232, 222, 198),
		1.0,
		5.8,
		0.32,
		12,
		0.22,
		CFrame.Angles(math.rad(90), 0, 0)
	)
end

local function spawnShurikenTargetVfx(hitPos: Vector3, isBullseye: boolean, scoreText: string)
	local mainColor = isBullseye and Color3.fromRGB(255, 214, 48) or Color3.fromRGB(72, 232, 255)
	local coreColor = Color3.fromRGB(255, 255, 255)

	local anchor = createVfxAnchor(hitPos, 0.85)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARK_TEXTURE
	sparks.Color = ColorSequence.new(coreColor, mainColor)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, isBullseye and 0.65 or 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Lifetime = NumberRange.new(0.2, isBullseye and 0.48 or 0.34)
	sparks.Speed = NumberRange.new(isBullseye and 14 or 9, isBullseye and 30 or 18)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Drag = 4
	sparks.Rate = 0
	sparks.Parent = att
	sparks:Emit(isBullseye and 26 or 14)

	local ringTilt: CFrame = CFrame.Angles(math.rad(90), 0, 0)
	if not camera then
		camera = workspace.CurrentCamera
	end
	if camera then
		local toCam = camera.CFrame.Position - hitPos
		if toCam.Magnitude > 0.05 then
			ringTilt = CFrame.lookAt(Vector3.zero, toCam.Unit).Rotation
		end
	end

	spawnImpactRingAt(
		hitPos,
		mainColor,
		0.4,
		isBullseye and 4.2 or 2.8,
		isBullseye and 0.32 or 0.24,
		isBullseye and 12 or 8,
		isBullseye and 0.2 or 0.14,
		ringTilt
	)

	spawnWorldPopup(
		hitPos + Vector3.new(0, 1.4, 0),
		scoreText,
		mainColor,
		isBullseye and 1.1 or 0.92,
		isBullseye and 230 or 190,
		isBullseye and 54 or 46
	)
	playSfx("TargetBullseye")
	addCameraShake(isBullseye and 0.14 or 0.06)
end

local function spawnGuardBreakVfx(position: Vector3)
	local anchor = createVfxAnchor(position, 0.95)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local shards = Instance.new("ParticleEmitter")
	shards.Texture = SPARK_TEXTURE
	shards.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 242, 200)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 118, 42)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(235, 38, 38)),
	})
	shards.LightEmission = 1
	shards.LightInfluence = 0
	shards.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(1, 0),
	})
	shards.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	shards.Lifetime = NumberRange.new(0.24, 0.54)
	shards.Speed = NumberRange.new(18, 38)
	shards.SpreadAngle = Vector2.new(180, 180)
	shards.Drag = 3.2
	shards.Rate = 0
	shards.Parent = att
	shards:Emit(32)

	local flashSphere = Instance.new("Part")
	flashSphere.Name = "GuardBreakCore"
	flashSphere.Shape = Enum.PartType.Ball
	flashSphere.Material = Enum.Material.Neon
	flashSphere.Color = Color3.fromRGB(255, 96, 48)
	flashSphere.Anchored = true
	flashSphere.CanCollide = false
	flashSphere.CanQuery = false
	flashSphere.CanTouch = false
	flashSphere.CastShadow = false
	flashSphere.Size = Vector3.new(1.0, 1.0, 1.0)
	flashSphere.Position = position
	flashSphere.Transparency = 0.12
	flashSphere.Parent = localVfxFolder or workspace
	TweenService:Create(
		flashSphere,
		TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(5.2, 5.2, 5.2), Transparency = 1 }
	):Play()
	Debris:AddItem(flashSphere, 0.28)

	spawnImpactRingAt(position, Color3.fromRGB(255, 62, 42), 0.7, 5.6, 0.30, 12, 0.26, CFrame.Angles(math.rad(90), 0, 0))
	spawnImpactRingAt(position, Color3.fromRGB(255, 168, 52), 0.55, 4.4, 0.25, 10, 0.18, CFrame.Angles(math.rad(28), math.rad(-32), 0))

	spawnWorldPopup(position + Vector3.new(0, 2.8, 0), "GUARD BREAK!", Color3.fromRGB(255, 78, 48), 1.0, 225, 54)
end

local function spawnSwingWindArc(_attackerPlayer: Player, _hitIndex: number)
	-- Arcos neon/vento removidos para manter o Taijutsu limpo.
	return
end

-- Shuriken 3D estilizada (4 lâminas escuras + pontas prateadas + núcleo + Trail prateado)
local function buildShurikenModel(startCF: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "VisualShuriken"

	local core = Instance.new("Part")
	core.Name = "Core"
	core.Size = Vector3.new(0.46, 0.08, 0.46)
	core.Material = Enum.Material.Metal
	core.Color = Color3.fromRGB(46, 52, 64)
	core.Reflectance = 0.35
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.CastShadow = false
	core.CFrame = startCF
	core.Parent = model

	local holeRing = Instance.new("Part")
	holeRing.Name = "CenterRing"
	holeRing.Shape = Enum.PartType.Cylinder
	holeRing.Size = Vector3.new(0.11, 0.22, 0.22)
	holeRing.Material = Enum.Material.SmoothPlastic
	holeRing.Color = Color3.fromRGB(220, 230, 245)
	holeRing.Anchored = true
	holeRing.CanCollide = false
	holeRing.CanQuery = false
	holeRing.CanTouch = false
	holeRing.CastShadow = false
	holeRing.CFrame = startCF * CFrame.Angles(0, 0, math.rad(90))
	holeRing.Parent = model

	-- 4 lâminas cruzadas formando estrela ninja
	for i = 0, 3 do
		local ang = math.rad(i * 90)
		local bladeCF = startCF * CFrame.Angles(0, ang, 0)

		local bladeBase = Instance.new("Part")
		bladeBase.Name = "BladeDark_" .. tostring(i + 1)
		bladeBase.Size = Vector3.new(0.32, 0.06, 0.56)
		bladeBase.Material = Enum.Material.Metal
		bladeBase.Color = Color3.fromRGB(36, 40, 48)
		bladeBase.Reflectance = 0.4
		bladeBase.Anchored = true
		bladeBase.CanCollide = false
		bladeBase.CanQuery = false
		bladeBase.CanTouch = false
		bladeBase.CastShadow = false
		bladeBase.CFrame = bladeCF * CFrame.new(0, 0, -0.44)
		bladeBase.Parent = model

		local bladeTip = Instance.new("Part")
		bladeTip.Name = "BladeEdge_" .. tostring(i + 1)
		bladeTip.Size = Vector3.new(0.14, 0.055, 0.58)
		bladeTip.Material = Enum.Material.Metal
		bladeTip.Color = Color3.fromRGB(218, 228, 244)
		bladeTip.Reflectance = 0.55
		bladeTip.Anchored = true
		bladeTip.CanCollide = false
		bladeTip.CanQuery = false
		bladeTip.CanTouch = false
		bladeTip.CastShadow = false
		bladeTip.CFrame = bladeCF * CFrame.new(0.08, 0, -0.78) * CFrame.Angles(0, math.rad(-18), 0)
		bladeTip.Parent = model
	end

	-- Trail prateado preso ao núcleo
	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(-0.35, 0, 0)
	att0.Parent = core
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(0.35, 0, 0)
	att1.Parent = core

	local trail = Instance.new("Trail")
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Lifetime = 0.14
	trail.MinLength = 0.05
	trail.LightEmission = 0.55
	trail.Color = ColorSequence.new(Color3.fromRGB(242, 248, 255), Color3.fromRGB(165, 196, 232))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	trail.Parent = core

	model.PrimaryPart = core
	model.Parent = localVfxFolder or workspace
	return model
end

local function spawnVisualShuriken(startPos: Vector3, aimDir: Vector3, speed: number, maxRange: number, projId: number?)
	local dir = aimDir.Magnitude > 0.001 and aimDir.Unit or Vector3.new(0, 0, -1)
	local startCF = CFrame.lookAt(startPos, startPos + dir)
	local model = buildShurikenModel(startCF)

	table.insert(activeVisualShurikens, {
		id = projId,
		model = model,
		position = startPos,
		direction = dir,
		speed = speed,
		distanceTraveled = 0,
		maxRange = maxRange,
		spinAngle = 0,
	})
end

local function removeVisualShurikenById(projId: number?)
	if projId == nil then
		return
	end
	for i = #activeVisualShurikens, 1, -1 do
		local proj = activeVisualShurikens[i]
		if proj.id == projId then
			if proj.model.Parent then
				proj.model:Destroy()
			end
			table.remove(activeVisualShurikens, i)
			break
		end
	end
end

local function spawnShurikenHitVfx(hitPos: Vector3, hitNormal: Vector3, hitHumanoid: boolean)
	local anchor = createVfxAnchor(hitPos, 0.65)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARK_TEXTURE
	sparks.Color = hitHumanoid
		and ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 214, 92))
		or ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 210, 236))
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, hitHumanoid and 0.48 or 0.34),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Lifetime = NumberRange.new(0.14, 0.30)
	sparks.Speed = NumberRange.new(10, 22)
	sparks.SpreadAngle = Vector2.new(90, 90)
	sparks.Drag = 4
	sparks.Rate = 0
	sparks.Parent = att
	sparks:Emit(hitHumanoid and 16 or 12)

	if not hitHumanoid then
		local dust = Instance.new("ParticleEmitter")
		dust.Texture = SMOKE_TEXTURE
		dust.Color = ColorSequence.new(Color3.fromRGB(220, 224, 232), Color3.fromRGB(150, 156, 166))
		dust.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(1, 1),
		})
		dust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(1, 1.4),
		})
		dust.Lifetime = NumberRange.new(0.22, 0.38)
		dust.Speed = NumberRange.new(3, 8)
		dust.SpreadAngle = Vector2.new(100, 100)
		dust.Rate = 0
		dust.Parent = att
		dust:Emit(6)
	end

	-- Orienta âncora para normal do impacto caso disponível
	if hitNormal.Magnitude > 0.05 then
		anchor.CFrame = CFrame.lookAt(hitPos, hitPos + hitNormal)
	end
end

-- Explosão densa de fumaça branca estilo anime (*POOF!*)
local function spawnAnimeSmokePoof(position: Vector3, scale: number?)
	local s = scale or 1
	local anchor = createVfxAnchor(position, 1.1)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SMOKE_TEXTURE
	emitter.Color = ColorSequence.new(Color3.fromRGB(252, 252, 255), Color3.fromRGB(205, 212, 224))
	emitter.LightEmission = 0.08
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.55, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4 * s),
		NumberSequenceKeypoint.new(0.45, 3.6 * s),
		NumberSequenceKeypoint.new(1, 4.8 * s),
	})
	emitter.Lifetime = NumberRange.new(0.36, 0.65)
	emitter.Speed = NumberRange.new(5 * s, 14 * s)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 4.5
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-90, 90)
	emitter.Rate = 0
	emitter.Parent = att
	emitter:Emit(28)

	-- Múltiplas esferas brancas/cinza-claro expandindo com TweenService (estética anime)
	local puffCount = 10
	for i = 1, puffCount do
		local puff = Instance.new("Part")
		puff.Name = "AnimeSmokePuff"
		puff.Shape = Enum.PartType.Ball
		puff.Material = Enum.Material.SmoothPlastic
		local shade = rng:NextInteger(228, 255)
		puff.Color = Color3.fromRGB(shade, shade, math.min(255, shade + 2))
		puff.Anchored = true
		puff.CanCollide = false
		puff.CanQuery = false
		puff.CanTouch = false
		puff.CastShadow = false
		puff.Transparency = 0.08

		local angle = (i / puffCount) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local radial = rng:NextNumber(0.35, 1.25) * s
		local yOff = rng:NextNumber(-1.4, 1.8) * s
		local startSize = rng:NextNumber(0.75, 1.35) * s
		local endSize = rng:NextNumber(3.0, 5.2) * s
		local offsetDir = Vector3.new(math.cos(angle) * radial, yOff, math.sin(angle) * radial)
		local startPos = position + offsetDir * 0.45
		local targetPos = position + offsetDir * rng:NextNumber(1.6, 2.5) + Vector3.new(0, rng:NextNumber(0.3, 1.4), 0)

		puff.Size = Vector3.new(startSize, startSize, startSize)
		puff.Position = startPos
		puff.Parent = localVfxFolder or workspace

		local dur = rng:NextNumber(0.34, 0.56)
		TweenService:Create(
			puff,
			TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Size = Vector3.new(endSize, endSize, endSize),
				Position = targetPos,
				Transparency = 1,
			}
		):Play()
		Debris:AddItem(puff, dur + 0.08)
	end
end

local cachedAssetRegistry: any = nil
local assetRegistryChecked = false

local function getAssetRegistry(): any
	if assetRegistryChecked then
		return cachedAssetRegistry
	end
	assetRegistryChecked = true
	local ok, reg = pcall(function()
		local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
		local mod = sharedFolder and sharedFolder:FindFirstChild("AssetRegistry")
		if mod and mod:IsA("ModuleScript") then
			return (require :: any)(mod)
		end
		return nil
	end)
	if ok and type(reg) == "table" then
		cachedAssetRegistry = reg
	end
	return cachedAssetRegistry
end

local function playSafeSound(position: Vector3, registryKeys: { string }, fallbackSoundId: string, volume: number, playbackSpeed: number)
	local soundId = fallbackSoundId
	local reg = getAssetRegistry()
	if reg and type(reg.HasSound) == "function" and type(reg.Sounds) == "table" then
		for _, key in registryKeys do
			if reg.HasSound(key) then
				soundId = reg.Sounds[key]
				break
			end
		end
	end
	if not soundId or soundId == "" then
		return
	end

	local anchor = createVfxAnchor(position, 1.4)
	pcall(function()
		local sound = Instance.new("Sound")
		sound.Name = "CombatSafeSound"
		sound.SoundId = soundId
		sound.Volume = volume
		sound.PlaybackSpeed = playbackSpeed
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMaxDistance = 75
		sound.Parent = anchor
		sound:Play()
	end)
end

spawnImpactRingAt = function(position: Vector3, color: Color3, startRadius: number, endRadius: number, duration: number, segmentCount: number, thickness: number, tiltCF: CFrame?)
	local ringCFrame = CFrame.new(position) * (tiltCF or CFrame.Angles(math.rad(90), 0, 0))
	for i = 1, segmentCount do
		local angle = (i / segmentCount) * math.pi * 2
		local nextAngle = ((i + 1) / segmentCount) * math.pi * 2
		local midAngle = (angle + nextAngle) * 0.5
		local dir = Vector3.new(math.cos(midAngle), math.sin(midAngle), 0)
		local segStartLen = 2 * startRadius * math.sin(math.pi / segmentCount) * 1.15
		local segEndLen = 2 * endRadius * math.sin(math.pi / segmentCount) * 1.15

		local seg = Instance.new("Part")
		seg.Name = "CombatVfxRingSeg"
		seg.Material = Enum.Material.Neon
		seg.Color = color
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		seg.Transparency = 0.08
		seg.Size = Vector3.new(segStartLen, thickness, thickness)
		local rotZ = CFrame.Angles(0, 0, midAngle + math.pi * 0.5)
		seg.CFrame = ringCFrame * CFrame.new(dir * startRadius) * rotZ
		seg.Parent = localVfxFolder or workspace

		TweenService:Create(
			seg,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				CFrame = ringCFrame * CFrame.new(dir * endRadius) * rotZ,
				Size = Vector3.new(segEndLen, thickness * 0.3, thickness * 0.3),
				Transparency = 1,
			}
		):Play()
		Debris:AddItem(seg, duration + 0.06)
	end
end

local function spawnPerfectGuardVfx(hitPos: Vector3, targetModel: Instance?)
	local goldColor = Color3.fromRGB(255, 214, 68)
	local whiteGold = Color3.fromRGB(255, 250, 224)

	local anchor = createVfxAnchor(hitPos, 0.9)
	local att = Instance.new("Attachment")
	att.Parent = anchor

	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARK_TEXTURE
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.45, goldColor),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 168, 38)),
	})
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.6, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.68),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Lifetime = NumberRange.new(0.18, 0.38)
	sparks.Speed = NumberRange.new(16, 34)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Drag = 4
	sparks.Rate = 0
	sparks.Parent = att
	sparks:Emit(26)

	local flashSphere = Instance.new("Part")
	flashSphere.Name = "ParryFlashCore"
	flashSphere.Shape = Enum.PartType.Ball
	flashSphere.Material = Enum.Material.Neon
	flashSphere.Color = whiteGold
	flashSphere.Anchored = true
	flashSphere.CanCollide = false
	flashSphere.CanQuery = false
	flashSphere.CanTouch = false
	flashSphere.CastShadow = false
	flashSphere.Size = Vector3.new(0.9, 0.9, 0.9)
	flashSphere.Position = hitPos
	flashSphere.Transparency = 0.1
	flashSphere.Parent = localVfxFolder or workspace
	TweenService:Create(
		flashSphere,
		TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(4.4, 4.4, 4.4), Transparency = 1 }
	):Play()
	Debris:AddItem(flashSphere, 0.24)

	spawnImpactRingAt(hitPos, goldColor, 0.6, 4.6, 0.26, 12, 0.22, CFrame.Angles(math.rad(90), 0, 0))
	spawnImpactRingAt(hitPos, whiteGold, 0.5, 3.6, 0.22, 10, 0.16, CFrame.Angles(math.rad(25), math.rad(35), 0))

	if targetModel and targetModel:IsA("Model") then
		local old = targetModel:FindFirstChild("CombatParryFlash")
		if old then
			old:Destroy()
		end
		local hl = Instance.new("Highlight")
		hl.Name = "CombatParryFlash"
		hl.Adornee = targetModel
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillColor = whiteGold
		hl.OutlineColor = goldColor
		hl.FillTransparency = 0.12
		hl.OutlineTransparency = 0
		hl.Parent = targetModel
		TweenService:Create(
			hl,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ FillTransparency = 1, OutlineTransparency = 1 }
		):Play()
		Debris:AddItem(hl, 0.22)
	end

	spawnWorldPopup(hitPos + Vector3.new(0, 2.5, 0), "PARRY!", goldColor, 0.82, 165, 50)
	if shinobiSound then
		playSfx("Parry")
	else
		playSafeSound(hitPos, { "PerfectGuard", "BlockImpact" }, "rbxasset://sounds/electronicpingshort.wav", 0.36, 1.65)
	end
end

-- Fallback de silhueta ninja caso o personagem não possa ser clonado
local function spawnSilhouetteDecoy(oldCFrame: CFrame, duration: number): Model
	local decoy = Instance.new("Model")
	decoy.Name = "ShadowCloneDecoy"

	local bodyColor = Color3.fromRGB(32, 46, 78)
	local accentColor = Color3.fromRGB(76, 138, 224)

	local function makePart(name: string, size: Vector3, cf: CFrame, color: Color3?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Material = Enum.Material.SmoothPlastic
		p.Color = color or bodyColor
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = decoy
		return p
	end

	makePart("Torso", Vector3.new(2, 2, 1), oldCFrame * CFrame.Angles(math.rad(-8), 0, 0))
	local head = makePart("Head", Vector3.new(2, 1, 1), oldCFrame * CFrame.new(0, 1.5, -0.1))
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	headMesh.Parent = head

	local band = makePart("Headband", Vector3.new(0.28, 1.32, 1.32), head.CFrame * CFrame.new(0, 0.22, 0) * CFrame.Angles(0, 0, math.rad(90)), accentColor)
	local bandMesh = Instance.new("SpecialMesh")
	bandMesh.MeshType = Enum.MeshType.Cylinder
	bandMesh.Parent = band

	makePart("LeftArm", Vector3.new(1, 2, 1), oldCFrame * CFrame.new(-0.65, 0.42, -0.82) * CFrame.Angles(math.rad(104), math.rad(-34), math.rad(16)))
	makePart("RightArm", Vector3.new(1, 2, 1), oldCFrame * CFrame.new(0.65, 0.48, -0.78) * CFrame.Angles(math.rad(104), math.rad(34), math.rad(-16)))
	makePart("LeftLeg", Vector3.new(1, 2, 1), oldCFrame * CFrame.new(-0.52, -1.9, 0.15) * CFrame.Angles(math.rad(-10), 0, 0))
	makePart("RightLeg", Vector3.new(1, 2, 1), oldCFrame * CFrame.new(0.52, -1.9, -0.2) * CFrame.Angles(math.rad(12), 0, 0))

	local hl = Instance.new("Highlight")
	hl.Adornee = decoy
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillColor = Color3.fromRGB(130, 86, 255)
	hl.OutlineColor = Color3.fromRGB(92, 224, 255)
	hl.FillTransparency = 0.62
	hl.OutlineTransparency = 0.15
	hl.Parent = decoy

	decoy.Parent = localVfxFolder or workspace
	Debris:AddItem(decoy, duration + 0.08)
	return decoy
end

-- Clone visual fiel do personagem (Archivable temporário, sem lógica/física) com leve Highlight roxo/ciano
local function spawnShadowCloneDecoy(targetPlayer: Player?, oldCFrame: CFrame, duration: number): Model
	local character = targetPlayer and targetPlayer.Character or nil
	if character and character.Parent then
		local prevArchivable = character.Archivable
		character.Archivable = true
		local ok, cloned = pcall(function()
			return character:Clone()
		end)
		character.Archivable = prevArchivable

		if ok and cloned and cloned:IsA("Model") then
			cloned.Name = "ShadowCloneDecoy"

			local clonedHrp = cloned:FindFirstChild("HumanoidRootPart")
			local deltaCF: CFrame? = nil
			if clonedHrp and clonedHrp:IsA("BasePart") then
				deltaCF = oldCFrame * clonedHrp.CFrame:Inverse()
			end

			local toDestroy: { Instance } = {}
			local baseParts: { BasePart } = {}

			for _, desc in cloned:GetDescendants() do
				if desc:IsA("BasePart") then
					table.insert(baseParts, desc)
				elseif desc:IsA("Script")
					or desc:IsA("LocalScript")
					or desc:IsA("ModuleScript")
					or desc:IsA("Humanoid")
					or desc:IsA("Animator")
					or desc:IsA("Sound")
					or desc:IsA("ForceField")
					or desc:IsA("BodyMover")
					or desc:IsA("Constraint")
					or desc:IsA("JointInstance")
					or desc:IsA("ParticleEmitter")
					or desc:IsA("Trail")
					or desc:IsA("Beam")
					or desc:IsA("BillboardGui")
					or desc:IsA("Highlight")
				then
					table.insert(toDestroy, desc)
				end
			end

			for _, inst in toDestroy do
				if inst.Parent then
					inst:Destroy()
				end
			end

			for _, part in baseParts do
				if part.Parent then
					if deltaCF then
						part.CFrame = deltaCF * part.CFrame
					end
					part.Anchored = true
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
					part.CastShadow = false
				end
			end

			if not deltaCF then
				cloned:PivotTo(oldCFrame)
			end

			local hl = Instance.new("Highlight")
			hl.Name = "ShadowCloneTint"
			hl.Adornee = cloned
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.FillColor = Color3.fromRGB(130, 86, 255)
			hl.OutlineColor = Color3.fromRGB(92, 224, 255)
			hl.FillTransparency = 0.65
			hl.OutlineTransparency = 0.15
			hl.Parent = cloned

			cloned.Parent = localVfxFolder or workspace
			Debris:AddItem(cloned, duration + 0.08)
			return cloned
		end
	end

	return spawnSilhouetteDecoy(oldCFrame, duration)
end

local function playShadowCloneTriggerVfx(oldCFrame: CFrame, newCFrame: CFrame, targetPlayer: Player?)
	local decoyDuration = CombatConfig.ShadowCloneDecoyDuration
	local decoy = spawnShadowCloneDecoy(targetPlayer, oldCFrame, decoyDuration)
	spawnWorldPopup(oldCFrame.Position + Vector3.new(0, 3.0, 0), "SUBSTITUIÇÃO!", Color3.fromRGB(238, 248, 255), 0.9, 195, 48)

	task.delay(decoyDuration, function()
		if decoy and decoy.Parent then
			decoy:Destroy()
		end
		spawnAnimeSmokePoof(oldCFrame.Position, 1.15)
		spawnImpactRingAt(oldCFrame.Position - Vector3.new(0, 1.2, 0), Color3.fromRGB(178, 228, 255), 0.9, 6.2, 0.30, 12, 0.18, CFrame.Angles(math.rad(90), 0, 0))
		playSafeSound(oldCFrame.Position, { "ShunshinPoof" }, "rbxasset://sounds/impact_explosion_03.mp3", 0.22, 2.0)
	end)

	-- Fumaça rápida onde o jogador reaparece
	spawnAnimeSmokePoof(newCFrame.Position, 0.85)

	if targetPlayer == localPlayer then
		addCameraShake(0.18)
	end
end

local function playCounterTelegraphVfx(dummyRoot: BasePart)
	local dummyModel = dummyRoot.Parent
	if not dummyModel or not dummyModel:IsA("Model") then
		return
	end

	local old = dummyModel:FindFirstChild("CounterTelegraphHighlight")
	if old then
		old:Destroy()
	end

	local hl = Instance.new("Highlight")
	hl.Name = "CounterTelegraphHighlight"
	hl.Adornee = dummyModel
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillColor = Color3.fromRGB(255, 76, 32)
	hl.OutlineColor = Color3.fromRGB(255, 206, 68)
	hl.FillTransparency = 0.25
	hl.OutlineTransparency = 0
	hl.Parent = dummyModel

	local flashTween = TweenService:Create(
		hl,
		TweenInfo.new(0.16, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true),
		{ FillTransparency = 0.72, OutlineTransparency = 0.4 }
	)
	flashTween:Play()
	Debris:AddItem(hl, 0.65)

	spawnWorldPopup(dummyRoot.Position + Vector3.new(0, 3.4, 0), "CONTRA-ATAQUE!", Color3.fromRGB(255, 110, 48), 0.65, 205, 46)
end

--------------------------------------------------------------------------------
-- Aura visual do Ataque Pesado Carregado (punho/corpo)
--------------------------------------------------------------------------------

local function clearHeavyChargeVfx()
	if heavyChargeWeld then
		heavyChargeWeld:Destroy()
		heavyChargeWeld = nil
	end
	if heavyChargeOrb then
		heavyChargeOrb:Destroy()
		heavyChargeOrb = nil
	end
	if heavyChargeEmitter then
		heavyChargeEmitter:Destroy()
		heavyChargeEmitter = nil
	end
	if heavyChargeLight then
		heavyChargeLight:Destroy()
		heavyChargeLight = nil
	end
	if heavyChargeAtt then
		heavyChargeAtt:Destroy()
		heavyChargeAtt = nil
	end
	if heavyChargeHighlight then
		heavyChargeHighlight:Destroy()
		heavyChargeHighlight = nil
	end
end

local function startHeavyChargeVfx(character: Model, rootPart: BasePart)
	clearHeavyChargeVfx()

	local fistPart: BasePart = rootPart
	local rightHand = character:FindFirstChild("RightHand")
	local rightArm = character:FindFirstChild("Right Arm")
	if rightHand and rightHand:IsA("BasePart") then
		fistPart = rightHand
	elseif rightArm and rightArm:IsA("BasePart") then
		fistPart = rightArm
	end

	local att = Instance.new("Attachment")
	att.Name = "HeavyChargeAtt"
	att.Position = (fistPart.Name == "Right Arm") and Vector3.new(0, -0.9, 0) or Vector3.zero
	att.Parent = fistPart

	local light = Instance.new("PointLight")
	light.Name = "HeavyChargeLight"
	light.Color = Color3.fromRGB(255, 168, 56)
	light.Brightness = 0.8
	light.Range = 7
	light.Parent = att

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "HeavyChargeSparks"
	emitter.Texture = SPARK_TEXTURE
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 180), Color3.fromRGB(255, 118, 36))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.18, 0.34)
	emitter.Speed = NumberRange.new(3, 8)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 18
	emitter.Parent = att

	local orb = Instance.new("Part")
	orb.Name = "HeavyChargeOrb"
	orb.Shape = Enum.PartType.Ball
	orb.Material = Enum.Material.Neon
	orb.Color = Color3.fromRGB(255, 168, 52)
	orb.Anchored = false
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	orb.Massless = true
	orb.Size = Vector3.new(0.75, 0.75, 0.75)
	orb.Transparency = 0.55
	orb.CFrame = fistPart.CFrame * CFrame.new(att.Position)
	orb.Parent = localVfxFolder or workspace

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = fistPart
	weld.Part1 = orb
	weld.Parent = orb

	local hl = Instance.new("Highlight")
	hl.Name = "HeavyChargeHighlight"
	hl.Adornee = character
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillColor = Color3.fromRGB(255, 152, 42)
	hl.OutlineColor = Color3.fromRGB(255, 208, 92)
	hl.FillTransparency = 0.88
	hl.OutlineTransparency = 0.55
	hl.Parent = character

	heavyChargeAtt = att
	heavyChargeLight = light
	heavyChargeEmitter = emitter
	heavyChargeOrb = orb
	heavyChargeWeld = weld
	heavyChargeHighlight = hl
end

local function updateHeavyChargeVfx(alpha: number, guardBreakThreshold: number)
	local isFull = alpha >= guardBreakThreshold
	local pulse = isFull and (0.5 + 0.5 * math.sin(os.clock() * 24)) or 0
	local color = isFull
		and Color3.fromRGB(255, 76, 38):Lerp(Color3.fromRGB(255, 232, 128), pulse * 0.45)
		or Color3.fromRGB(255, 186, 68):Lerp(Color3.fromRGB(255, 102, 34), alpha)

	if heavyChargeOrb then
		local sz = 0.75 + alpha * 1.15 + pulse * 0.25
		heavyChargeOrb.Size = Vector3.new(sz, sz, sz)
		heavyChargeOrb.Color = color
		heavyChargeOrb.Transparency = math.clamp(0.55 - alpha * 0.35 - pulse * 0.12, 0.08, 0.6)
	end
	if heavyChargeLight then
		heavyChargeLight.Color = color
		heavyChargeLight.Brightness = 0.8 + alpha * 2.4 + pulse * 0.8
		heavyChargeLight.Range = 7 + alpha * 7
	end
	if heavyChargeEmitter then
		heavyChargeEmitter.Rate = isFull and 52 or (18 + alpha * 24)
		heavyChargeEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 245, 200), color)
	end
	if heavyChargeHighlight then
		heavyChargeHighlight.FillColor = color
		heavyChargeHighlight.OutlineColor = isFull and Color3.fromRGB(255, 240, 180) or color
		heavyChargeHighlight.FillTransparency = math.clamp(0.88 - alpha * 0.22 - pulse * 0.08, 0.56, 0.9)
		heavyChargeHighlight.OutlineTransparency = math.clamp(0.55 - alpha * 0.45, 0.05, 0.6)
	end

	if isFull and not heavyChargeFullNotified then
		heavyChargeFullNotified = true
		local pos = heavyChargeOrb and heavyChargeOrb.Position or (currentRootPart and currentRootPart.Position or Vector3.zero)
		spawnImpactRingAt(pos, Color3.fromRGB(255, 88, 42), 0.4, 3.2, 0.24, 10, 0.16, CFrame.Angles(math.rad(90), 0, 0))
		addCameraShake(0.10)
		playSafeSound(pos, { "HeavyChargeFull", "ChakraBurst" }, "rbxasset://sounds/electronicpingshort.wav", 0.26, 1.35)
	end
end

--------------------------------------------------------------------------------
-- Bloqueio, Guard Break, Hotbar, Ataque Leve/Pesado/Carregado e Shuriken
--------------------------------------------------------------------------------

local function cancelHeavyCharge(notifyServer: boolean?)
	local wasCharging = isHeavyCharging
	heavyHoldPending = false
	isHeavyCharging = false
	heavyChargeStart = 0
	heavyChargeAlpha = 0
	heavyChargeFullNotified = false
	clearHeavyChargeVfx()
	syncCombatAttributes()

	if wasCharging and (notifyServer ~= false) and combatActionRemote then
		combatActionRemote:FireServer("HeavyChargeCancel")
	end
end

local function selectHotbarSlot(slotIndex: number)
	local idx = math.floor(slotIndex)
	if idx ~= 1 and idx ~= 2 and idx ~= 3 then
		return
	end

	if heavyHoldPending or isHeavyCharging then
		cancelHeavyCharge(true)
	end

	if idx == 3 then
		if activeHotbarSlot == 3 then
			activeHotbarSlot = lastTaijutsuSlot
		else
			activeHotbarSlot = 3
			local ev = localPlayer:FindFirstChild("LockOnRequestEvent")
			if ev and ev:IsA("BindableEvent") then
				ev:Fire("Acquire")
			end
		end
	else
		activeHotbarSlot = idx
		lastTaijutsuSlot = idx
	end

	syncCombatAttributes()
end

local function stopBlocking()
	if not isBlocking then
		return
	end
	isBlocking = false
	syncCombatAttributes()
	if combatActionRemote then
		combatActionRemote:FireServer("Block", false)
	end
	-- NÃO mexe em WalkSpeed aqui: MovementController é o dono de WalkSpeed!
end

local function triggerGuardBreak(skipVfx: boolean?)
	local now = os.clock()
	if (now - lastGuardBreakTrigger) < 0.25 then
		return
	end
	lastGuardBreakTrigger = now
	guardBreakUntil = now + CombatConfig.GuardBreakStunDuration

	cancelHeavyCharge(true)
	stopBlocking()
	cancelMovement()
	addCameraShake(0.32)

	if not skipVfx and currentRootPart then
		spawnGuardBreakVfx(currentRootPart.Position)
	end
end

local function startBlocking()
	if isBlocking or isGuardBroken() then
		return
	end
	local hum = currentHumanoid
	local root = currentRootPart
	if not hum or not root or hum.Health <= 0 then
		return
	end
	if isBlockedByMovementState() then
		return
	end

	if heavyHoldPending or isHeavyCharging then
		cancelHeavyCharge(false)
	end
	if isAttacking then
		isAttacking = false
		activeAttackHitIndex = 0
		activeAttackStart = 0
		activeAttackDuration = 0
		clearFinisherLunge()
	end
	if isThrowingShuriken then
		isThrowingShuriken = false
		shurikenAnimStart = 0
		shurikenAnimDuration = 0
	end

	isBlocking = true
	syncCombatAttributes()
	if combatActionRemote then
		combatActionRemote:FireServer("Block", true)
	end
end

local faceTargetToken = 0

local function faceLockedTarget(rootPart: BasePart)
	local lockedVal = localPlayer:FindFirstChild("LockedTarget")
	if not lockedVal or not lockedVal:IsA("ObjectValue") then
		return
	end
	local targetInst = lockedVal.Value
	if not targetInst then
		return
	end

	local targetRoot: BasePart? = nil
	local targetHum: Humanoid? = nil
	if targetInst:IsA("Model") then
		targetHum = targetInst:FindFirstChildOfClass("Humanoid")
		local foundRoot = targetInst:FindFirstChild("HumanoidRootPart") or targetInst.PrimaryPart
		if foundRoot and foundRoot:IsA("BasePart") then
			targetRoot = foundRoot
		end
	elseif targetInst:IsA("BasePart") then
		targetRoot = targetInst
		local model = targetInst:FindFirstAncestorOfClass("Model")
		if model then
			targetHum = model:FindFirstChildOfClass("Humanoid")
		end
	end

	if not targetRoot or (targetHum and targetHum.Health <= 0) then
		return
	end

	local initialDelta = Vector3.new(targetRoot.Position.X - rootPart.Position.X, 0, targetRoot.Position.Z - rootPart.Position.Z)
	if initialDelta.Magnitude < 0.1 or initialDelta.Magnitude > 18 then
		return
	end

	-- Gira apenas a orientação horizontal por ~0.08s preservando a posição (não trava WASD nem Finisher Lunge)
	faceTargetToken += 1
	local myToken = faceTargetToken
	local targetRot = CFrame.lookAt(Vector3.zero, initialDelta.Unit, Vector3.new(0, 1, 0)).Rotation
	local startRot = rootPart.CFrame.Rotation
	local startedAt = os.clock()
	local duration = 0.08

	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function()
		if faceTargetToken ~= myToken or not rootPart.Parent or not currentHumanoid or currentHumanoid.Health <= 0 then
			if conn then
				conn:Disconnect()
				conn = nil
			end
			return
		end
		local alpha = math.clamp((os.clock() - startedAt) / duration, 0, 1)
		local eased = 1 - (1 - alpha) * (1 - alpha)
		rootPart.CFrame = CFrame.new(rootPart.Position) * startRot:Lerp(targetRot, eased)
		if alpha >= 1 and conn then
			conn:Disconnect()
			conn = nil
		end
	end)
end

local function tryAttack(mode: string)
	local hum = currentHumanoid
	local root = currentRootPart
	if not hum or not root or hum.Health <= 0 then
		return
	end
	if isBlocking or isGuardBroken() or isBlockedByMovementState() then
		return
	end

	local now = os.clock()
	if now < nextAttackAllowedAt then
		return
	end

	faceLockedTarget(root)

	local normalizedMode = (mode == "Heavy") and "Heavy" or "Light"
	local style = getEquippedStyle()
	local comboTable = (normalizedMode == "Heavy") and style.HeavyCombo or style.LightCombo

	if (now - lastAttackTime) > CombatConfig.ComboResetTime or lastAttackMode ~= normalizedMode then
		comboIndex = 0
	end
	lastAttackMode = normalizedMode

	local nextIdx = (comboIndex % #comboTable) + 1
	local hitCfg = comboTable[nextIdx]
	comboIndex = nextIdx
	lastAttackTime = now
	nextAttackAllowedAt = now + hitCfg.Cooldown

	isAttacking = true
	isThrowingShuriken = false
	shurikenAnimStart = 0
	shurikenAnimDuration = 0
	activeAttackHitIndex = hitCfg.AnimHitIndex or nextIdx
	activeAttackMode = normalizedMode
	activeAttackStart = now
	activeAttackDuration = hitCfg.AnimDuration
	syncCombatAttributes()

	spendResource("Stamina", hitCfg.StaminaCost)

	if combatActionRemote then
		combatActionRemote:FireServer("Attack", normalizedMode)
	end

	if hitCfg.IsFinisher then
		applyFinisherLunge(root)
	end
end

local function beginHeavyInput()
	local hum = currentHumanoid
	local root = currentRootPart
	if not hum or not root or hum.Health <= 0 then
		return
	end
	if isBlocking or isGuardBroken() or isBlockedByMovementState() or isHeavyCharging then
		return
	end
	local now = os.clock()
	if now < nextAttackAllowedAt then
		return
	end

	heavyHoldPending = true
	heavyHoldStart = now
end

local function startHeavyCharge(hc: CombatConfig.HeavyChargeConfig)
	local character = currentCharacter
	local hum = currentHumanoid
	local root = currentRootPart
	if not character or not hum or not root or hum.Health <= 0 then
		heavyHoldPending = false
		return
	end
	if isBlocking or isGuardBroken() or isBlockedByMovementState() or activeHotbarSlot ~= 2 then
		heavyHoldPending = false
		return
	end
	local now = os.clock()
	if now < nextAttackAllowedAt then
		heavyHoldPending = false
		return
	end

	heavyHoldPending = false
	isHeavyCharging = true
	heavyChargeStart = now
	heavyChargeAlpha = 0
	heavyChargeFullNotified = false

	isAttacking = false
	isThrowingShuriken = false
	activeAttackHitIndex = 0
	activeAttackStart = 0
	activeAttackDuration = 0
	shurikenAnimStart = 0
	shurikenAnimDuration = 0
	clearFinisherLunge()

	startHeavyChargeVfx(character, root)
	updateHeavyChargeVfx(0, hc.GuardBreakThreshold)
	syncCombatAttributes()

	if combatActionRemote then
		combatActionRemote:FireServer("HeavyChargeStart")
	end
end

local function releaseHeavyCharge()
	if not isHeavyCharging then
		return
	end

	local now = os.clock()
	local style = getEquippedStyle()
	local hc = style.HeavyCharge
	local localAlpha = math.clamp((now - heavyChargeStart) / hc.MaxChargeTime, 0, 1)

	isHeavyCharging = false
	heavyHoldPending = false
	heavyChargeStart = 0
	heavyChargeAlpha = 0
	heavyChargeFullNotified = false
	clearHeavyChargeVfx()

	local hum = currentHumanoid
	local root = currentRootPart
	if not hum or not root or hum.Health <= 0 or isBlocking or isGuardBroken() or isBlockedByMovementState() then
		syncCombatAttributes()
		if combatActionRemote then
			combatActionRemote:FireServer("HeavyChargeCancel")
		end
		return
	end

	comboIndex = 0
	lastAttackMode = "Heavy"
	lastAttackTime = now
	nextAttackAllowedAt = now + hc.Cooldown

	isAttacking = true
	isThrowingShuriken = false
	shurikenAnimStart = 0
	shurikenAnimDuration = 0
	activeAttackHitIndex = hc.AnimHitIndex
	activeAttackMode = "HeavyRelease"
	activeAttackStart = now
	activeAttackDuration = hc.AnimDuration
	syncCombatAttributes()

	spendResource("Stamina", hc.StaminaCost)

	lastHeavyReleaseAt = now
	faceLockedTarget(root)

	if combatActionRemote then
		combatActionRemote:FireServer("HeavyChargeRelease")
	end

	applyFinisherLunge(root)
	addCameraShake(0.10 + localAlpha * 0.14)
end

local function computeShurikenAimDirection(character: Model, rootPart: BasePart, maxRange: number): Vector3
	local startPos = rootPart.Position + Vector3.new(0, 0.9, 0)

	-- Prioriza alvo travado pelo Lock-on (Tab / MMB)
	local lockedVal = localPlayer:FindFirstChild("LockedTarget")
	if lockedVal and lockedVal:IsA("ObjectValue") and lockedVal.Value then
		local targetInst = lockedVal.Value
		local targetModel: Model? = nil
		if targetInst:IsA("Model") then
			targetModel = targetInst
		elseif targetInst:IsA("BasePart") then
			targetModel = targetInst:FindFirstAncestorOfClass("Model")
		end
		if targetModel then
			local targetHum = targetModel:FindFirstChildOfClass("Humanoid")
			local targetRoot = targetModel:FindFirstChild("HumanoidRootPart")
			if targetHum and targetHum.Health > 0 and targetRoot and targetRoot:IsA("BasePart") then
				local delta = (targetRoot.Position + Vector3.new(0, 0.3, 0)) - startPos
				if delta.Magnitude > 0.05 then
					return delta.Unit
				end
			end
		end
	end

	if not camera then
		camera = workspace.CurrentCamera
	end
	if not camera then
		return rootPart.CFrame.LookVector
	end

	local viewport = camera.ViewportSize
	local ray = camera:ViewportPointToRay(viewport.X * 0.5, viewport.Y * 0.5)
	local filter: { Instance } = { character }
	if localVfxFolder then
		table.insert(filter, localVfxFolder)
	end
	local moveVfx = workspace:FindFirstChild("LocalMovementVFX")
	if moveVfx then
		table.insert(filter, moveVfx)
	end
	aimRayParams.FilterDescendantsInstances = filter

	local camToRootDist = (rootPart.Position - ray.Origin).Magnitude
	local hit = workspace:Raycast(ray.Origin, ray.Direction * (maxRange + camToRootDist), aimRayParams)
	if hit then
		local delta = hit.Position - startPos
		if delta.Magnitude > 0.2 and delta:Dot(ray.Direction) > 0 then
			return delta.Unit
		end
	end

	return ray.Direction.Unit
end

local function tryThrowShuriken()
	local character = currentCharacter
	local hum = currentHumanoid
	local root = currentRootPart
	local remote = combatActionRemote
	if not character or not hum or not root or not remote or hum.Health <= 0 then
		return
	end
	if isBlocking or isGuardBroken() or isBlockedByMovementState() then
		return
	end

	local now = os.clock()
	if now < shurikenCooldownEnd then
		return
	end

	local throwable = getEquippedThrowable()
	local stamina = getPlayerNumberAttr("Stamina", MovementConfig.MaxStamina)
	local isExhausted = getPlayerBoolAttr("IsExhausted", false)
	if isExhausted or stamina < throwable.StaminaCost then
		return
	end

	local aimDir = computeShurikenAimDirection(character, root, throwable.Range)
	shurikenCooldownEnd = now + throwable.Cooldown
	localPlayer:SetAttribute("ShurikenCooldownEnd", shurikenCooldownEnd)
	localPlayer:SetAttribute("ShurikenCooldownDuration", throwable.Cooldown)

	spendResource("Stamina", throwable.StaminaCost)
	playSfx("ShurikenThrow")
	remote:FireServer("ThrowShuriken", aimDir)

	isThrowingShuriken = true
	shurikenAnimStart = now
	shurikenAnimDuration = 0.24
	syncCombatAttributes()
end

--------------------------------------------------------------------------------
-- Loops de atualização (Heartbeat + RenderStep pós-MovementController)
--------------------------------------------------------------------------------

local function stepVisualShurikens(dt: number)
	if #activeVisualShurikens == 0 then
		return
	end

	local clampedDt = math.min(dt, 0.1)
	for i = #activeVisualShurikens, 1, -1 do
		local proj = activeVisualShurikens[i]
		if not proj.model or not proj.model.Parent then
			table.remove(activeVisualShurikens, i)
			continue
		end

		local stepDist = proj.speed * clampedDt
		proj.position += proj.direction * stepDist
		proj.distanceTraveled += stepDist
		proj.spinAngle += clampedDt * 34

		if proj.distanceTraveled >= proj.maxRange then
			proj.model:Destroy()
			table.remove(activeVisualShurikens, i)
			continue
		end

		local baseCF = CFrame.lookAt(proj.position, proj.position + proj.direction) * CFrame.Angles(0, proj.spinAngle, 0)
		proj.model:PivotTo(baseCF)
	end
end

local function stepCombat(dt: number)
	local now = os.clock()

	stepVisualShurikens(dt)

	if comboCount > 0 and (now - lastLandedHitTime) >= CombatConfig.ComboCountHudResetTime then
		comboCount = 0
		localPlayer:SetAttribute("ComboCount", 0)
	end

	local hc = getEquippedStyle().HeavyCharge
	if heavyHoldPending and not isHeavyCharging then
		if activeHotbarSlot ~= 2 or isBlocking or isGuardBroken() or isBlockedByMovementState() or not currentHumanoid or currentHumanoid.Health <= 0 then
			heavyHoldPending = false
		elseif (now - heavyHoldStart) >= hc.HoldThreshold then
			startHeavyCharge(hc)
		end
	end

	if isHeavyCharging then
		if activeHotbarSlot ~= 2 or isBlocking or isGuardBroken() or isBlockedByMovementState() or not currentHumanoid or currentHumanoid.Health <= 0 then
			cancelHeavyCharge(true)
		else
			local elapsed = now - heavyChargeStart
			heavyChargeAlpha = math.clamp(elapsed / hc.MaxChargeTime, 0, 1)
			localPlayer:SetAttribute("HeavyChargeAlpha", heavyChargeAlpha)
			updateHeavyChargeVfx(heavyChargeAlpha, hc.GuardBreakThreshold)

			local moveState = localPlayer:GetAttribute("MovementState")
			if moveState ~= "Dash" and moveState ~= "LedgeVault" and moveState ~= "WallRun" and moveState ~= "ChargeChakra" then
				currentHumanoid.WalkSpeed = hc.ChargeWalkSpeed
			end

			if elapsed >= hc.AutoReleaseTime then
				releaseHeavyCharge()
			end
		end
	end

	if isBlocking then
		if isBlockedByMovementState() or isGuardBroken() then
			stopBlocking()
		elseif currentHumanoid and currentHumanoid.Health > 0 then
			local moveState = localPlayer:GetAttribute("MovementState")
			if moveState ~= "Dash" and moveState ~= "LedgeVault" and moveState ~= "WallRun" and moveState ~= "ChargeChakra" then
				currentHumanoid.WalkSpeed = CombatConfig.BlockWalkSpeed
			end
		end
	end

	if isAttacking and (now - activeAttackStart) >= activeAttackDuration then
		isAttacking = false
		activeAttackHitIndex = 0
		activeAttackStart = 0
		activeAttackDuration = 0
		syncCombatAttributes()
	end

	if isThrowingShuriken and (now - shurikenAnimStart) >= shurikenAnimDuration then
		isThrowingShuriken = false
		shurikenAnimStart = 0
		shurikenAnimDuration = 0
		syncCombatAttributes()
	end

	syncCombatPoseActiveIfChanged()
end

local function updateCombatCameraAndSpeed(dt: number)
	local humanoid = currentHumanoid
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local clampedDt = math.min(dt, 0.1)

	local moveState = localPlayer:GetAttribute("MovementState")
	local canOverrideSpeed = moveState ~= "Dash" and moveState ~= "LedgeVault" and moveState ~= "WallRun" and moveState ~= "ChargeChakra"
	if canOverrideSpeed and not isBlockedByMovementState() and not isGuardBroken() then
		if isBlocking then
			humanoid.WalkSpeed = CombatConfig.BlockWalkSpeed
		elseif isHeavyCharging then
			humanoid.WalkSpeed = getEquippedStyle().HeavyCharge.ChargeWalkSpeed
		end
	end

	local shakeOffset = combatShakeSpring:Update(clampedDt)
	if shakeOffset.Magnitude > 0.002 then
		if not camera then
			camera = workspace.CurrentCamera
		end
		if camera then
			camera.CFrame = camera.CFrame * CFrame.new(shakeOffset.X, shakeOffset.Y, 0)
		end
	end
	shakeIntensity = math.max(0, shakeIntensity - clampedDt * 2.2)
end

--------------------------------------------------------------------------------
-- Ciclo de vida do personagem e limpeza total
--------------------------------------------------------------------------------

local function cleanupCharacter()
	for _, conn in charConnections do
		conn:Disconnect()
	end
	table.clear(charConnections)

	clearFinisherLunge()
	clearKnockbackVelocity()
	clearHeavyChargeVfx()
	faceTargetToken += 1

	if isHeavyCharging and combatActionRemote then
		combatActionRemote:FireServer("HeavyChargeCancel")
	end
	if isBlocking and combatActionRemote then
		combatActionRemote:FireServer("Block", false)
	end

	isAttacking = false
	isBlocking = false
	isThrowingShuriken = false
	heavyHoldPending = false
	heavyHoldStart = 0
	isHeavyCharging = false
	heavyChargeStart = 0
	heavyChargeAlpha = 0
	heavyChargeFullNotified = false
	lastHeavyReleaseAt = -100
	activeAttackHitIndex = 0
	activeAttackStart = 0
	activeAttackDuration = 0
	shurikenAnimStart = 0
	shurikenAnimDuration = 0
	comboIndex = 0
	lastAttackMode = "Light"
	comboCount = 0
	lastAttackTime = -100
	lastLandedHitTime = -100
	nextAttackAllowedAt = 0
	shurikenCooldownEnd = 0
	guardBreakUntil = 0
	shakeIntensity = 0

	currentCharacter = nil
	currentHumanoid = nil
	currentRootPart = nil

	localPlayer:SetAttribute("ShurikenCooldownEnd", 0)
	syncCombatAttributes()
end

local function onCharacterAdded(character: Model)
	cleanupCharacter()

	local humanoidInst = character:WaitForChild("Humanoid", 10)
	if not humanoidInst or not humanoidInst:IsA("Humanoid") or localPlayer.Character ~= character then
		return
	end
	local rootPartInst = character:WaitForChild("HumanoidRootPart", 10)
	if not rootPartInst or not rootPartInst:IsA("BasePart") or localPlayer.Character ~= character then
		return
	end

	local humanoid = humanoidInst :: Humanoid
	local rootPart = rootPartInst :: BasePart

	currentCharacter = character
	currentHumanoid = humanoid
	currentRootPart = rootPart
	syncCombatAttributes()

	table.insert(charConnections, humanoid.Died:Connect(function()
		cleanupCharacter()
	end))

	table.insert(charConnections, character.AncestryChanged:Connect(function(_, parent)
		if parent == nil and currentCharacter == character then
			cleanupCharacter()
		end
	end))
end

--------------------------------------------------------------------------------
-- Inputs e Eventos de Rede
--------------------------------------------------------------------------------

local function isGuiObjectActuallyVisible(guiObj: GuiObject): boolean
	local cur: Instance? = guiObj
	while cur do
		if cur:IsA("GuiObject") then
			if not cur.Visible then
				return false
			end
		elseif cur:IsA("ScreenGui") then
			return cur.Enabled
		end
		cur = cur.Parent
	end
	return true
end

local function isPointerOverInteractiveGui(pos: Vector2): boolean
	if UserInputService:GetFocusedTextBox() then
		return true
	end

	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end

	local customGui = playerGui:FindFirstChild("CharacterCustomizationUI")
	if customGui and customGui:IsA("ScreenGui") and customGui.Enabled then
		local panel = customGui:FindFirstChild("CustomizationPanel")
		if panel and panel:IsA("GuiObject") and panel.Visible then
			return true
		end
	end

	local objects = playerGui:GetGuiObjectsAtPosition(pos.X, pos.Y)
	for _, obj in objects do
		if obj:IsA("GuiButton") then
			if obj.Active and isGuiObjectActuallyVisible(obj) then
				return true
			end
		elseif obj:IsA("TextBox") then
			if isGuiObjectActuallyVisible(obj) then
				return true
			end
		elseif obj:IsA("GuiObject") and obj.Active and isGuiObjectActuallyVisible(obj) then
			local parentGui = obj:FindFirstAncestorOfClass("ScreenGui")
			if parentGui and parentGui.Name ~= "ShinobiHUD" then
				return true
			end
		end
	end

	return false
end

local pendingLmbAttackSlot: number? = nil
local pendingLmbPressPos = Vector2.zero
local LMB_CLICK_DRAG_LIMIT = 6

local function isMenuOpen(): boolean
	return localPlayer:GetAttribute("IsMenuOpen") == true
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if isMenuOpen() then
		return
	end

	-- MouseButton2 (RMB) pode vir marcado como gameProcessed pelo CameraModule (CameraType.Custom).
	-- Filtra apenas por GUIs interativas ou painel modal aberto sob o cursor.
	if input.UserInputType == CombatConfig.BlockInputType then
		if not isPointerOverInteractiveGui(Vector2.new(input.Position.X, input.Position.Y)) then
			startBlocking()
		end
		return
	end

	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		local isLockedOn = localPlayer:GetAttribute("IsLockedOn") == true
		if activeHotbarSlot == 1 then
			if isLockedOn then
				tryAttack("Light")
			else
				pendingLmbAttackSlot = 1
				pendingLmbPressPos = Vector2.new(input.Position.X, input.Position.Y)
			end
		elseif activeHotbarSlot == 2 then
			pendingLmbAttackSlot = nil
			pendingLmbPressPos = Vector2.new(input.Position.X, input.Position.Y)
			beginHeavyInput()
		elseif activeHotbarSlot == 3 then
			if isLockedOn then
				tryThrowShuriken()
			else
				pendingLmbAttackSlot = 3
				pendingLmbPressPos = Vector2.new(input.Position.X, input.Position.Y)
			end
		end
	elseif input.KeyCode == Enum.KeyCode.One then
		selectHotbarSlot(1)
	elseif input.KeyCode == Enum.KeyCode.Two then
		selectHotbarSlot(2)
	elseif input.KeyCode == Enum.KeyCode.Three then
		selectHotbarSlot(3)
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if isMenuOpen() then
		pendingLmbAttackSlot = nil
		stopBlocking()
		cancelHeavyCharge(true)
		return
	end

	if input.UserInputType == CombatConfig.BlockInputType then
		stopBlocking()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		local wasCameraDrag = localPlayer:GetAttribute("IsLmbCameraDragging") == true
			or (Vector2.new(input.Position.X, input.Position.Y) - pendingLmbPressPos).Magnitude >= LMB_CLICK_DRAG_LIMIT
		local queuedSlot = pendingLmbAttackSlot
		pendingLmbAttackSlot = nil

		if wasCameraDrag then
			cancelHeavyCharge(true)
			return
		end

		if queuedSlot == 1 and activeHotbarSlot == 1 then
			tryAttack("Light")
		elseif queuedSlot == 3 and activeHotbarSlot == 3 then
			tryThrowShuriken()
		elseif isHeavyCharging then
			releaseHeavyCharge()
		elseif heavyHoldPending then
			heavyHoldPending = false
			if activeHotbarSlot == 2 then
				tryAttack("Heavy")
			end
		end
	end
end)

localPlayer:GetAttributeChangedSignal("IsLmbCameraDragging"):Connect(function()
	if localPlayer:GetAttribute("IsLmbCameraDragging") == true then
		pendingLmbAttackSlot = nil
		if heavyHoldPending or isHeavyCharging then
			cancelHeavyCharge(true)
		end
	end
end)

UserInputService.WindowFocusReleased:Connect(function()
	pendingLmbAttackSlot = nil
	cancelHeavyCharge(true)
	stopBlocking()
end)

localPlayer:GetAttributeChangedSignal("IsMenuOpen"):Connect(function()
	if isMenuOpen() then
		pendingLmbAttackSlot = nil
		stopBlocking()
		cancelHeavyCharge(true)
	end
end)

local function bindRemotes()
	local remotesFolder = ReplicatedStorage:WaitForChild(CombatConfig.RemotesFolderName, 15)
	if not remotesFolder then
		return
	end
	local actionEv = remotesFolder:WaitForChild(CombatConfig.CombatActionRemoteName, 10)
	local vfxEv = remotesFolder:WaitForChild(CombatConfig.CombatVFXRemoteName, 10)
	if actionEv and actionEv:IsA("RemoteEvent") then
		combatActionRemote = actionEv
	end
	if vfxEv and vfxEv:IsA("RemoteEvent") then
		combatVFXRemote = vfxEv
		vfxEv.OnClientEvent:Connect(function(vfxType: any, arg1: any, arg2: any, arg3: any, arg4: any, arg5: any, arg6: any)
			if vfxType == "Hit" then
				local targetRoot = arg1
				local damage = typeof(arg2) == "number" and arg2 or 0
				local isFinisher = arg3 == true
				local hitPos = typeof(arg4) == "Vector3" and arg4 or (targetRoot and targetRoot:IsA("BasePart") and targetRoot.Position or nil)
				local wasBlocked = arg5 == true
				local attackerPlayer = (typeof(arg6) == "Instance" and arg6:IsA("Player")) and arg6 or nil
				local targetModel = (typeof(targetRoot) == "Instance" and targetRoot:IsA("BasePart")) and targetRoot.Parent or nil
				local isHeavyHit = isFinisher or (attackerPlayer == localPlayer and (os.clock() - lastHeavyReleaseAt) <= 0.45)

				if hitPos then
					spawnFloatingDamage(hitPos, damage, isFinisher, wasBlocked)
					spawnImpactSparksAndRing(hitPos, isFinisher, wasBlocked, attackerPlayer)
				end
				if targetModel then
					flashTargetHighlight(targetModel, isFinisher, wasBlocked)
				end

				if wasBlocked then
					playSfx("BlockHit")
				elseif isHeavyHit then
					playSfx("TaijutsuHeavy")
				else
					playSfx("TaijutsuHit")
				end

				if attackerPlayer == localPlayer then
					comboCount += 1
					lastLandedHitTime = os.clock()
					localPlayer:SetAttribute("ComboCount", comboCount)
					addCameraShake(isFinisher and CombatConfig.HitShakeFinisher or CombatConfig.HitShakeNormal)
					if isHeavyHit and not wasBlocked then
						localPlayer:SetAttribute("HitstopUntil", os.clock() + 0.055)
					end
				elseif currentRootPart and targetRoot == currentRootPart then
					if not wasBlocked and (isHeavyCharging or heavyHoldPending) then
						cancelHeavyCharge(false)
					end
					addCameraShake(isFinisher and not wasBlocked and CombatConfig.HurtShakeFinisher or CombatConfig.HurtShakeNormal)
				end
			elseif vfxType == "Swing" then
				local attackerPlayer = arg1
				local hitIdx = typeof(arg2) == "number" and arg2 or 1
				if typeof(attackerPlayer) == "Instance" and attackerPlayer:IsA("Player") then
					spawnSwingWindArc(attackerPlayer, hitIdx)
				end
			elseif vfxType == "Knockback" then
				local velocity = arg1
				local isFinisher = arg2 == true
				if typeof(velocity) == "Vector3" and currentRootPart and currentHumanoid and currentHumanoid.Health > 0 then
					applyIncomingKnockback(currentRootPart, velocity, isFinisher)
				end
			elseif vfxType == "BlockedHit" then
				local staminaCost = typeof(arg1) == "number" and arg1 or CombatConfig.BlockHitStaminaCost
				local curStamina = getPlayerNumberAttr("Stamina", MovementConfig.MaxStamina)
				spendResource("Stamina", staminaCost)

				if curStamina <= staminaCost or getPlayerBoolAttr("IsExhausted", false) then
					triggerGuardBreak(false)
				else
					task.defer(function()
						if isBlocking then
							local postStamina = getPlayerNumberAttr("Stamina", MovementConfig.MaxStamina)
							if postStamina <= 0 or getPlayerBoolAttr("IsExhausted", false) then
								triggerGuardBreak(false)
							end
						end
					end)
				end
			elseif vfxType == "ForceGuardBreak" then
				triggerGuardBreak(true)
			elseif vfxType == "GuardBreakVFX" then
				local targetRoot = arg1
				local hitPos = typeof(arg2) == "Vector3" and arg2
					or (typeof(targetRoot) == "Instance" and targetRoot:IsA("BasePart") and targetRoot.Position or nil)
				local targetModel = (typeof(targetRoot) == "Instance" and targetRoot:IsA("BasePart")) and targetRoot.Parent or nil
				if hitPos then
					spawnGuardBreakVfx(hitPos)
					VfxKitRegistry.SpawnKit("GuardBreakBurst", CFrame.new(hitPos), 1.0)
					spawnGroundDustRing(hitPos, targetModel)
					if (os.clock() - lastHeavyReleaseAt) <= 0.55 or (currentRootPart and (currentRootPart.Position - hitPos).Magnitude <= 18) then
						localPlayer:SetAttribute("HitstopUntil", os.clock() + 0.055)
					end
				end
				playSfx("GuardBreak")
			elseif vfxType == "ShurikenThrow" then
				local throwable = getEquippedThrowable()
				local startPos = arg2
				local aimDir = arg3
				local speed = typeof(arg4) == "number" and arg4 or throwable.Speed
				local maxRange = typeof(arg5) == "number" and arg5 or throwable.Range
				local projId = typeof(arg6) == "number" and arg6 or nil
				if arg1 ~= localPlayer then
					playSfx("ShurikenThrow")
				end
				if typeof(startPos) == "Vector3" and typeof(aimDir) == "Vector3" then
					spawnVisualShuriken(startPos, aimDir, speed, maxRange, projId)
				end
			elseif vfxType == "ShurikenHit" then
				local hitPos = arg1
				local hitNormal = arg2
				local hitHumanoid = arg3 == true
				local projId = typeof(arg4) == "number" and arg4 or nil
				removeVisualShurikenById(projId)
				playSfx("ShurikenHit")
				if typeof(hitPos) == "Vector3" then
					spawnShurikenHitVfx(hitPos, typeof(hitNormal) == "Vector3" and hitNormal or Vector3.new(0, 1, 0), hitHumanoid)
					if hitHumanoid then
						VfxKitRegistry.SpawnKit("HitSpark", CFrame.new(hitPos), 0.75)
					end
				end
			elseif vfxType == "ShurikenTargetHit" then
				local hitPos = typeof(arg1) == "Vector3" and arg1 or nil
				local isBullseye = arg2 == true
				local scoreText = typeof(arg3) == "string" and arg3 or (isBullseye and "NA MOSCA! +100" or "ALVO! +50")
				if hitPos then
					spawnShurikenTargetVfx(hitPos, isBullseye, scoreText)
				end
			elseif vfxType == "PerfectGuard" then
				local amount = typeof(arg1) == "number" and arg1 or CombatConfig.PerfectGuardStaminaRestore
				restoreStamina(amount)
				addCameraShake(0.14)
			elseif vfxType == "PerfectGuardVFX" then
				local targetRoot = arg1
				local hitPos = typeof(arg2) == "Vector3" and arg2
					or (typeof(targetRoot) == "Instance" and targetRoot:IsA("BasePart") and targetRoot.Position or nil)
				local targetModel = (typeof(targetRoot) == "Instance" and targetRoot:IsA("BasePart")) and targetRoot.Parent or nil
				if hitPos then
					spawnPerfectGuardVfx(hitPos, targetModel)
					VfxKitRegistry.SpawnKit("PerfectGuardFlash", CFrame.new(hitPos), 0.9)
				end
			elseif vfxType == "ShadowCloneTrigger" then
				local oldCFrame = arg1
				local newCFrame = arg2
				local targetPlayer = (typeof(arg3) == "Instance" and arg3:IsA("Player")) and arg3 or nil
				if typeof(oldCFrame) == "CFrame" and typeof(newCFrame) == "CFrame" then
					playShadowCloneTriggerVfx(oldCFrame, newCFrame, targetPlayer)
					VfxKitRegistry.SpawnKit("ClonePoof", oldCFrame, 1.0)
				end
			elseif vfxType == "DummyCounterTelegraph" then
				local dummyRoot = arg1
				if typeof(dummyRoot) == "Instance" and dummyRoot:IsA("BasePart") then
					playCounterTelegraphVfx(dummyRoot)
				end
			end
		end)
	end
end

workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	camera = workspace.CurrentCamera
end)

--------------------------------------------------------------------------------
-- Inicialização
--------------------------------------------------------------------------------

localPlayer:SetAttribute("ShurikenCooldownEnd", 0)
localPlayer:SetAttribute("ShurikenCooldownDuration", getEquippedThrowable().Cooldown)
syncCombatAttributes()

localPlayer:GetAttributeChangedSignal("EquippedThrowable"):Connect(function()
	localPlayer:SetAttribute("ShurikenCooldownDuration", getEquippedThrowable().Cooldown)
end)

-- BindableEvent para cliques na Hotbar (ShinobiHUD) selecionarem os slots 1, 2 ou 3
local hotbarSelectEventInst = localPlayer:FindFirstChild("HotbarSelectEvent")
local hotbarSelectEvent: BindableEvent
if hotbarSelectEventInst and hotbarSelectEventInst:IsA("BindableEvent") then
	hotbarSelectEvent = hotbarSelectEventInst
else
	local created = Instance.new("BindableEvent")
	created.Name = "HotbarSelectEvent"
	created.Parent = localPlayer
	hotbarSelectEvent = created
end
hotbarSelectEvent.Event:Connect(function(slotIndex: any)
	if typeof(slotIndex) == "number" then
		selectHotbarSlot(slotIndex)
	end
end)

task.spawn(function()
	local ev = localPlayer:WaitForChild("ResourceSpendEvent", 15)
	if ev and ev:IsA("BindableEvent") then
		resourceSpendEvent = ev
	end
end)

task.spawn(bindRemotes)

localPlayer.CharacterAdded:Connect(onCharacterAdded)
localPlayer.CharacterRemoving:Connect(function()
	cleanupCharacter()
end)

if localPlayer.Character then
	task.spawn(onCharacterAdded, localPlayer.Character)
end

RunService.Heartbeat:Connect(stepCombat)
RunService:BindToRenderStep("NaruGameCombatCameraAndSpeed", Enum.RenderPriority.Camera.Value + 2, updateCombatCameraAndSpeed)
