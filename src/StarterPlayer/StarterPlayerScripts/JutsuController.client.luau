--!strict
-- JutsuController.client.luau
-- Controlador cliente de Jutsus (Etapa F - Red Cloud Chronicles):
-- Inputs 4-9 e 0, clique via CastJutsuSlotEvent, sincronização de Loadout/Cooldowns,
-- selos de mão via AnimationStateMachine, mira LockOn/Câmera e VFX/SFX anime locais.

local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local localPlayer = Players.LocalPlayer
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local VfxKitRegistry = require(SharedFolder:WaitForChild("VfxKitRegistry"))

local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local MAX_LOCK_AIM_DISTANCE = 85
local MAX_CAMERA_RAY_DISTANCE = 90
local FEEDBACK_COOLDOWN = 0.45

local KEYCODE_TO_SLOT: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Four] = "4",
	[Enum.KeyCode.Five] = "5",
	[Enum.KeyCode.Six] = "6",
	[Enum.KeyCode.Seven] = "7",
	[Enum.KeyCode.Eight] = "8",
	[Enum.KeyCode.Nine] = "9",
	[Enum.KeyCode.Zero] = "0",
}

local VALID_SLOT_KEYS: { [string]: boolean } = {
	["4"] = true,
	["5"] = true,
	["6"] = true,
	["7"] = true,
	["8"] = true,
	["9"] = true,
	["0"] = true,
}

-- Pasta local para VFX temporários (não replicada)
local localVfxFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("LocalJutsuVFX")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "LocalJutsuVFX"
	folder.Parent = Workspace
	return folder
end)()

-- BindableEvent para cliques nos slots da ShinobiHUD
local castJutsuSlotEvent: BindableEvent = (function(): BindableEvent
	local existing = localPlayer:FindFirstChild("CastJutsuSlotEvent")
	if existing and existing:IsA("BindableEvent") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local ev = Instance.new("BindableEvent")
	ev.Name = "CastJutsuSlotEvent"
	ev.Parent = localPlayer
	return ev
end)()

localPlayer:SetAttribute("IsCastingJutsu", false)

-- Módulos compartilhados (WaitForChild seguro)
local SharedFolder = ReplicatedStorage:WaitForChild("Shared", 15)

local JutsuConfig: any = nil
if SharedFolder then
	local mod = SharedFolder:WaitForChild("JutsuConfig", 15)
	if mod and mod:IsA("ModuleScript") then
		local ok, loaded = pcall(require, mod)
		if ok and type(loaded) == "table" then
			JutsuConfig = loaded
		end
	end
end

local ShinobiSound: any = nil
if SharedFolder then
	local mod = SharedFolder:WaitForChild("ShinobiSound", 15)
	if mod and mod:IsA("ModuleScript") then
		local ok, loaded = pcall(require, mod)
		if ok and type(loaded) == "table" then
			ShinobiSound = loaded
		end
	end
end

local function playSfx(soundKey: string, target: (Instance | Vector3)?, pitchOverride: number?)
	if ShinobiSound and type(ShinobiSound.Play) == "function" then
		pcall(ShinobiSound.Play, soundKey, target, pitchOverride)
	end
end

local function getJutsuDef(jutsuId: string): any?
	if type(JutsuConfig) ~= "table" then
		return nil
	end
	if type(JutsuConfig.GetJutsu) == "function" then
		local ok, result = pcall(JutsuConfig.GetJutsu, jutsuId)
		if ok and type(result) == "table" then
			return result
		end
	end
	if type(JutsuConfig.Jutsus) == "table" and type(JutsuConfig.Jutsus[jutsuId]) == "table" then
		return JutsuConfig.Jutsus[jutsuId]
	end
	if type(JutsuConfig.ById) == "table" and type(JutsuConfig.ById[jutsuId]) == "table" then
		return JutsuConfig.ById[jutsuId]
	end
	return nil
end

-- Estado local de loadout, cooldown e conjuração
local cachedLoadout: {
	element1: string?,
	element2: string?,
	genetic: string?,
	slots: { [string]: any },
} = {
	slots = {},
}
local slotCooldownEnds: { [string]: number } = {}
local castGeneration = 0
local lastInsufficientFeedbackAt = -100

local castJutsuRemote: RemoteEvent? = nil
local resourceSpendEvent: BindableEvent? = nil

local currentCharacter: Model? = nil
local currentHumanoid: Humanoid? = nil
local currentRootPart: BasePart? = nil
local charConnections: { RBXScriptConnection } = {}

local aimRayParams = RaycastParams.new()
aimRayParams.FilterType = Enum.RaycastFilterType.Exclude
aimRayParams.IgnoreWater = true
aimRayParams.RespectCanCollide = false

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

local function isMenuOpen(): boolean
	return localPlayer:GetAttribute("IsMenuOpen") == true
end

local function isLocalAlive(): boolean
	local char = currentCharacter
	local hum = currentHumanoid
	local root = currentRootPart
	return char ~= nil
		and char.Parent ~= nil
		and hum ~= nil
		and hum.Parent ~= nil
		and hum.Health > 0
		and root ~= nil
		and root.Parent ~= nil
end

local function clearCastingState(notifyServerCancel: boolean)
	local wasCasting = localPlayer:GetAttribute("IsCastingJutsu") == true
	castGeneration += 1
	localPlayer:SetAttribute("IsCastingJutsu", false)
	if notifyServerCancel and wasCasting and castJutsuRemote then
		castJutsuRemote:FireServer("CancelCast")
	end
end

local function resolveSlotJutsuId(slotKey: string): string?
	local slots = cachedLoadout.slots
	if type(slots) ~= "table" then
		return nil
	end
	local entry = slots[slotKey]
	if typeof(entry) == "string" and entry ~= "" then
		return entry
	end
	if type(entry) == "table" then
		local id = entry.jutsuId or entry.Id or entry.id
		if typeof(id) == "string" and id ~= "" then
			return id
		end
	end
	return nil
end

local function resolveCharacterModel(caster: any): Model?
	if typeof(caster) ~= "Instance" then
		return nil
	end
	if caster:IsA("Player") then
		return caster.Character
	end
	if caster:IsA("Model") then
		return caster
	end
	return nil
end

local function computeAimDirection(character: Model, rootPart: BasePart): Vector3
	local startPos = rootPart.Position + Vector3.new(0, 1.0, 0)

	local lockedVal = localPlayer:FindFirstChild("LockedTarget")
	if lockedVal and lockedVal:IsA("ObjectValue") then
		local targetInst = lockedVal.Value
		if targetInst and targetInst:IsA("Model") and targetInst.Parent ~= nil then
			local targetHum = targetInst:FindFirstChildOfClass("Humanoid")
			local targetPart = targetInst:FindFirstChild("HumanoidRootPart")
				or targetInst.PrimaryPart
				or targetInst:FindFirstChild("UpperTorso")
				or targetInst:FindFirstChild("Torso")
			if targetHum and targetHum.Health > 0 and targetPart and targetPart:IsA("BasePart") then
				local distFromRoot = (targetPart.Position - rootPart.Position).Magnitude
				if distFromRoot <= MAX_LOCK_AIM_DISTANCE then
					local delta = targetPart.Position - startPos
					if delta.Magnitude > 0.1 then
						return delta.Unit
					end
				end
			end
		end
	end

	local cam = Workspace.CurrentCamera
	if not cam then
		return rootPart.CFrame.LookVector
	end

	local vp = cam.ViewportSize
	local ray = cam:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5)

	local filter: { Instance } = { character, localVfxFolder }
	local combatVfx = Workspace:FindFirstChild("LocalCombatVFX")
	if combatVfx then
		table.insert(filter, combatVfx)
	end
	local moveVfx = Workspace:FindFirstChild("LocalMovementVFX")
	if moveVfx then
		table.insert(filter, moveVfx)
	end
	aimRayParams.FilterDescendantsInstances = filter

	local camToRootDist = (rootPart.Position - ray.Origin).Magnitude
	local maxRayDist = MAX_CAMERA_RAY_DISTANCE + camToRootDist
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * maxRayDist, aimRayParams)
	local targetPoint = if hit then hit.Position else (ray.Origin + ray.Direction * maxRayDist)
	local delta = targetPoint - startPos
	if delta.Magnitude > 0.25 and delta:Dot(ray.Direction) > 0 then
		return delta.Unit
	end

	return ray.Direction.Unit
end

local function notifyInsufficientChakra()
	local now = os.clock()
	if (now - lastInsufficientFeedbackAt) < FEEDBACK_COOLDOWN then
		return
	end
	lastInsufficientFeedbackAt = now
	playSfx("BlockHit", nil, 0.72)
	localPlayer:SetAttribute("JutsuFeedbackText", "Chakra insuficiente!")
	localPlayer:SetAttribute("JutsuFeedbackTime", now)
end

local function tryCastSlot(slotKey: string)
	if not VALID_SLOT_KEYS[slotKey] then
		return
	end
	if isMenuOpen() or UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if localPlayer:GetAttribute("LocalIsBlocking") == true then
		return
	end
	if localPlayer:GetAttribute("IsCastingJutsu") == true then
		return
	end
	if not isLocalAlive() then
		return
	end
	local character = currentCharacter :: Model
	local rootPart = currentRootPart :: BasePart

	local jutsuId = resolveSlotJutsuId(slotKey)
	if not jutsuId then
		return
	end
	local jutsuDef = getJutsuDef(jutsuId)
	if not jutsuDef then
		return
	end

	local cdAttr = localPlayer:GetAttribute("JutsuCooldownEnd_" .. slotKey)
	local cooldownEnd = if typeof(cdAttr) == "number" then cdAttr else (slotCooldownEnds[slotKey] or 0)
	if Workspace:GetServerTimeNow() < cooldownEnd then
		return
	end

	local currentChakraAttr = localPlayer:GetAttribute("Chakra")
	local currentChakra = if typeof(currentChakraAttr) == "number" then currentChakraAttr else 0
	local chakraCost = if typeof(jutsuDef.ChakraCost) == "number" then jutsuDef.ChakraCost else 0
	if currentChakra < chakraCost then
		notifyInsufficientChakra()
		return
	end

	if not castJutsuRemote then
		return
	end

	local aimDir = computeAimDirection(character, rootPart)
	castJutsuRemote:FireServer(slotKey, aimDir)
end

--------------------------------------------------------------------------------
-- Helpers de VFX locais (100% em LocalJutsuVFX e limpos com Debris)
--------------------------------------------------------------------------------

local function safeLookAt(origin: Vector3, target: Vector3): CFrame
	local delta = target - origin
	if delta.Magnitude < 0.001 then
		return CFrame.new(origin)
	end
	local dir = delta.Unit
	local up = if math.abs(dir.Y) > 0.98 then Vector3.new(0, 0, 1) else Vector3.new(0, 1, 0)
	return CFrame.lookAt(origin, target, up)
end

local function createVfxAnchor(position: Vector3, lifetime: number, name: string?): Part
	local anchor = Instance.new("Part")
	anchor.Name = name or "JutsuVfxAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.25, 0.25, 0.25)
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = localVfxFolder
	Debris:AddItem(anchor, lifetime)
	return anchor
end

local function spawnNeonRing(
	position: Vector3,
	color: Color3,
	startRadius: number,
	endRadius: number,
	duration: number,
	segmentCount: number,
	thickness: number,
	tiltCF: CFrame?
)
	local ringCFrame = CFrame.new(position) * (tiltCF or CFrame.Angles(math.rad(90), 0, 0))
	for i = 1, segmentCount do
		local angle = (i / segmentCount) * math.pi * 2
		local nextAngle = ((i + 1) / segmentCount) * math.pi * 2
		local midAngle = (angle + nextAngle) * 0.5
		local dir = Vector3.new(math.cos(midAngle), math.sin(midAngle), 0)
		local segStartLen = 2 * startRadius * math.sin(math.pi / segmentCount) * 1.16
		local segEndLen = 2 * endRadius * math.sin(math.pi / segmentCount) * 1.16

		local seg = Instance.new("Part")
		seg.Name = "JutsuVfxRingSeg"
		seg.Material = Enum.Material.Neon
		seg.Color = color
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		seg.Transparency = 0.1
		seg.Size = Vector3.new(segStartLen, thickness, thickness)
		local rotZ = CFrame.Angles(0, 0, midAngle + math.pi * 0.5)
		seg.CFrame = ringCFrame * CFrame.new(dir * startRadius) * rotZ
		seg.Parent = localVfxFolder

		TweenService:Create(
			seg,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				CFrame = ringCFrame * CFrame.new(dir * endRadius) * rotZ,
				Size = Vector3.new(segEndLen, thickness * 0.25, thickness * 0.25),
				Transparency = 1,
			}
		):Play()
		Debris:AddItem(seg, duration + 0.05)
	end
end

local function emitBurst(
	parent: Instance,
	texture: string,
	colorSeq: ColorSequence,
	count: number,
	speedRange: NumberRange,
	lifetimeRange: NumberRange,
	sizeSeq: NumberSequence,
	spreadDeg: number,
	drag: number,
	lightEmission: number
)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.Color = colorSeq
	emitter.LightEmission = lightEmission
	emitter.LightInfluence = 0
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.65, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = sizeSeq
	emitter.Speed = speedRange
	emitter.Lifetime = lifetimeRange
	emitter.SpreadAngle = Vector2.new(spreadDeg, spreadDeg)
	emitter.Drag = drag
	emitter.Rate = 0
	emitter.Parent = parent
	emitter:Emit(count)
end

local function spawnPoofAndLeaves(position: Vector3)
	local anchor = createVfxAnchor(position, 1.1, "ShunshinPoofAnchor")
	local att = Instance.new("Attachment")
	att.Parent = anchor

	emitBurst(
		att,
		SMOKE_TEXTURE,
		ColorSequence.new(Color3.fromRGB(235, 245, 240), Color3.fromRGB(175, 210, 190)),
		20,
		NumberRange.new(7, 17),
		NumberRange.new(0.28, 0.55),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.2),
			NumberSequenceKeypoint.new(0.45, 2.3),
			NumberSequenceKeypoint.new(1, 0.4),
		}),
		180,
		4,
		0.15
	)

	emitBurst(
		att,
		SPARK_TEXTURE,
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(125, 255, 168)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(44, 205, 110)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 130, 68)),
		}),
		22,
		NumberRange.new(10, 24),
		NumberRange.new(0.32, 0.65),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
		180,
		3.5,
		0.85
	)

	spawnNeonRing(position, Color3.fromRGB(72, 232, 136), 0.7, 4.4, 0.28, 14, 0.14)
end

local function vfxCastSeals(caster: any)
	local char = resolveCharacterModel(caster)
	if not char then
		return
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end

	local feetPos = root.Position - Vector3.new(0, 2.6, 0)
	spawnNeonRing(feetPos, Color3.fromRGB(92, 206, 255), 0.9, 3.2, 0.34, 14, 0.10)

	local handAnchor = createVfxAnchor(root.Position + root.CFrame.LookVector * 1.1 + Vector3.new(0, 0.4, 0), 0.5, "CastSealsAnchor")
	local att = Instance.new("Attachment")
	att.Parent = handAnchor
	emitBurst(
		att,
		SPARK_TEXTURE,
		ColorSequence.new(Color3.fromRGB(210, 245, 255), Color3.fromRGB(72, 192, 255)),
		10,
		NumberRange.new(3, 8),
		NumberRange.new(0.18, 0.35),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32),
			NumberSequenceKeypoint.new(1, 0),
		}),
		140,
		4,
		1
	)
end

local function vfxKatonGoukakyuu(caster: any, startPos: Vector3, aimDir: Vector3, speed: number?, range: number?)
	if typeof(startPos) ~= "Vector3" or typeof(aimDir) ~= "Vector3" then
		return
	end
	local unitDir = if aimDir.Magnitude > 0.001 then aimDir.Unit else Vector3.new(0, 0, -1)
	local projSpeed = math.max(10, tonumber(speed) or 85)
	local projRange = math.max(10, tonumber(range) or 75)
	local maxTravelTime = projRange / projSpeed

	playSfx("TaijutsuHeavy", startPos)

	local fireball = Instance.new("Part")
	fireball.Name = "KatonGoukakyuuBall"
	fireball.Shape = Enum.PartType.Ball
	fireball.Material = Enum.Material.Neon
	fireball.Color = Color3.fromRGB(255, 132, 24)
	fireball.Size = Vector3.new(3.2, 3.2, 3.2)
	fireball.Transparency = 0.08
	fireball.Anchored = true
	fireball.CanCollide = false
	fireball.CanQuery = false
	fireball.CanTouch = false
	fireball.CastShadow = false
	fireball.CFrame = safeLookAt(startPos, startPos + unitDir)
	fireball.Parent = localVfxFolder

	local innerCore = Instance.new("Part")
	innerCore.Name = "KatonInnerCore"
	innerCore.Shape = Enum.PartType.Ball
	innerCore.Material = Enum.Material.Neon
	innerCore.Color = Color3.fromRGB(255, 238, 128)
	innerCore.Size = Vector3.new(1.85, 1.85, 1.85)
	innerCore.Transparency = 0.05
	innerCore.Anchored = true
	innerCore.CanCollide = false
	innerCore.CanQuery = false
	innerCore.CanTouch = false
	innerCore.CastShadow = false
	innerCore.CFrame = fireball.CFrame
	innerCore.Parent = fireball

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 145, 36)
	light.Range = 20
	light.Brightness = 3.2
	light.Parent = fireball

	local att = Instance.new("Attachment")
	att.Parent = fireball

	local flameEmitter = Instance.new("ParticleEmitter")
	flameEmitter.Texture = SMOKE_TEXTURE
	flameEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 140)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 120, 20)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 32, 12)),
	})
	flameEmitter.LightEmission = 1
	flameEmitter.LightInfluence = 0
	flameEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	flameEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.2),
		NumberSequenceKeypoint.new(1, 0.35),
	})
	flameEmitter.Lifetime = NumberRange.new(0.22, 0.42)
	flameEmitter.Speed = NumberRange.new(4, 11)
	flameEmitter.SpreadAngle = Vector2.new(35, 35)
	flameEmitter.Rate = 55
	flameEmitter.Parent = att

	local sparkEmitter = Instance.new("ParticleEmitter")
	sparkEmitter.Texture = SPARK_TEXTURE
	sparkEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 230, 110), Color3.fromRGB(255, 95, 18))
	sparkEmitter.LightEmission = 1
	sparkEmitter.LightInfluence = 0
	sparkEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.48),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkEmitter.Lifetime = NumberRange.new(0.18, 0.36)
	sparkEmitter.Speed = NumberRange.new(6, 18)
	sparkEmitter.SpreadAngle = Vector2.new(55, 55)
	sparkEmitter.Rate = 40
	sparkEmitter.Parent = att

	spawnNeonRing(startPos, Color3.fromRGB(255, 155, 42), 0.8, 3.6, 0.24, 14, 0.16, safeLookAt(Vector3.zero, unitDir))

	local casterModel = resolveCharacterModel(caster)
	local projRayParams = RaycastParams.new()
	projRayParams.FilterType = Enum.RaycastFilterType.Exclude
	projRayParams.IgnoreWater = true
	local filter: { Instance } = { localVfxFolder }
	if casterModel then
		table.insert(filter, casterModel)
	end
	projRayParams.FilterDescendantsInstances = filter

	Debris:AddItem(fireball, maxTravelTime + 0.9)

	local elapsed = 0
	local currentPos = startPos
	local conn: RBXScriptConnection? = nil
	local function stopProjectile()
		if conn then
			conn:Disconnect()
			conn = nil
		end
		if fireball.Parent then
			flameEmitter.Enabled = false
			sparkEmitter.Enabled = false
			TweenService:Create(fireball, TweenInfo.new(0.16), { Transparency = 1, Size = Vector3.new(0.4, 0.4, 0.4) }):Play()
			TweenService:Create(innerCore, TweenInfo.new(0.14), { Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2) }):Play()
			TweenService:Create(light, TweenInfo.new(0.16), { Brightness = 0 }):Play()
			Debris:AddItem(fireball, 0.45)
		end
	end

	conn = RunService.Heartbeat:Connect(function(dt: number)
		if fireball.Parent == nil then
			if conn then
				conn:Disconnect()
				conn = nil
			end
			return
		end
		elapsed += dt
		local stepDist = projSpeed * dt
		local hit = Workspace:Raycast(currentPos, unitDir * stepDist, projRayParams)
		if hit then
			currentPos = hit.Position
			fireball.CFrame = safeLookAt(currentPos, currentPos + unitDir)
			innerCore.CFrame = fireball.CFrame
			stopProjectile()
			return
		end

		currentPos += unitDir * stepDist
		local cf = safeLookAt(currentPos, currentPos + unitDir)
		fireball.CFrame = cf
		innerCore.CFrame = cf

		if elapsed >= maxTravelTime then
			stopProjectile()
		end
	end)
end

local function vfxKatonExplosion(pos: Vector3, radius: number?)
	if typeof(pos) ~= "Vector3" then
		return
	end
	VfxKitRegistry.SpawnKit("KatonExplosion", CFrame.new(pos), math.clamp((radius or 9.5) / 9.5, 0.7, 1.6))
	local rad = math.max(4, tonumber(radius) or 12)
	playSfx("GuardBreak", pos)

	local outerSphere = Instance.new("Part")
	outerSphere.Name = "KatonExplosionSphere"
	outerSphere.Shape = Enum.PartType.Ball
	outerSphere.Material = Enum.Material.Neon
	outerSphere.Color = Color3.fromRGB(255, 112, 22)
	outerSphere.Size = Vector3.new(2.2, 2.2, 2.2)
	outerSphere.Transparency = 0.15
	outerSphere.Anchored = true
	outerSphere.CanCollide = false
	outerSphere.CanQuery = false
	outerSphere.CanTouch = false
	outerSphere.CastShadow = false
	outerSphere.CFrame = CFrame.new(pos)
	outerSphere.Parent = localVfxFolder

	local coreSphere = Instance.new("Part")
	coreSphere.Name = "KatonExplosionCore"
	coreSphere.Shape = Enum.PartType.Ball
	coreSphere.Material = Enum.Material.Neon
	coreSphere.Color = Color3.fromRGB(255, 242, 168)
	coreSphere.Size = Vector3.new(1.2, 1.2, 1.2)
	coreSphere.Transparency = 0.05
	coreSphere.Anchored = true
	coreSphere.CanCollide = false
	coreSphere.CanQuery = false
	coreSphere.CanTouch = false
	coreSphere.CastShadow = false
	coreSphere.CFrame = CFrame.new(pos)
	coreSphere.Parent = localVfxFolder

	TweenService:Create(
		outerSphere,
		TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(rad * 1.9, rad * 1.9, rad * 1.9), Transparency = 1 }
	):Play()
	TweenService:Create(
		coreSphere,
		TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(rad * 1.05, rad * 1.05, rad * 1.05), Transparency = 1 }
	):Play()
	Debris:AddItem(outerSphere, 0.42)
	Debris:AddItem(coreSphere, 0.30)

	spawnNeonRing(pos, Color3.fromRGB(255, 168, 48), 1.4, rad * 1.15, 0.36, 18, 0.24)
	spawnNeonRing(pos, Color3.fromRGB(255, 92, 24), 1.2, rad * 0.95, 0.32, 14, 0.18, CFrame.Angles(math.rad(35), math.rad(25), 0))

	local anchor = createVfxAnchor(pos, 1.35, "KatonExplosionAnchor")
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 40)
	light.Range = rad * 2.5
	light.Brightness = 4.5
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(0.45), { Brightness = 0 }):Play()

	local att = Instance.new("Attachment")
	att.Parent = anchor

	emitBurst(
		att,
		SPARK_TEXTURE,
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 170)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 128, 25)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 36, 12)),
		}),
		36,
		NumberRange.new(18, 42),
		NumberRange.new(0.28, 0.60),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(1, 0),
		}),
		180,
		3.5,
		1
	)

	emitBurst(
		att,
		SMOKE_TEXTURE,
		ColorSequence.new(Color3.fromRGB(255, 130, 45), Color3.fromRGB(48, 42, 42)),
		24,
		NumberRange.new(8, 24),
		NumberRange.new(0.45, 0.95),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 2.0),
			NumberSequenceKeypoint.new(0.5, 4.2),
			NumberSequenceKeypoint.new(1, 1.2),
		}),
		180,
		3,
		0.25
	)
end

local function vfxDotonDoryuheki(pos: Vector3, lookDir: Vector3?)
	if typeof(pos) ~= "Vector3" then
		return
	end
	VfxKitRegistry.SpawnKit("DotonDust", CFrame.new(pos), 1.15)
	local dir = if typeof(lookDir) == "Vector3" and lookDir.Magnitude > 0.01 then lookDir.Unit else Vector3.new(0, 0, -1)
	local right = dir:Cross(Vector3.new(0, 1, 0))
	if right.Magnitude < 0.01 then
		right = Vector3.new(1, 0, 0)
	else
		right = right.Unit
	end

	playSfx("TaijutsuHeavy", pos)

	local anchor = createVfxAnchor(pos, 1.3, "DotonDustAnchor")
	local att = Instance.new("Attachment")
	att.Parent = anchor

	emitBurst(
		att,
		SMOKE_TEXTURE,
		ColorSequence.new(Color3.fromRGB(168, 136, 98), Color3.fromRGB(98, 78, 56)),
		28,
		NumberRange.new(10, 22),
		NumberRange.new(0.45, 0.90),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.8),
			NumberSequenceKeypoint.new(0.5, 3.6),
			NumberSequenceKeypoint.new(1, 0.8),
		}),
		85,
		4,
		0
	)

	for i = -3, 3 do
		local offset = right * (i * 1.55)
		local rock = Instance.new("Part")
		rock.Name = "DotonDebris"
		rock.Material = Enum.Material.Slate
		rock.Color = if i % 2 == 0 then Color3.fromRGB(122, 98, 72) else Color3.fromRGB(92, 74, 56)
		rock.Size = Vector3.new(0.85, 0.85, 0.85)
		rock.Anchored = true
		rock.CanCollide = false
		rock.CanQuery = false
		rock.CanTouch = false
		rock.CastShadow = false
		local startCF = CFrame.new(pos + offset + Vector3.new(0, 0.2, 0))
			* CFrame.Angles(math.rad(i * 18), math.rad(i * 27), math.rad(i * 12))
		rock.CFrame = startCF
		rock.Parent = localVfxFolder

		local targetCF = startCF
			+ Vector3.new(0, 3.2 + math.abs(i) * 0.35, 0)
			+ dir * (if i % 2 == 0 then 1.4 else -1.4)
		TweenService:Create(
			rock,
			TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = targetCF * CFrame.Angles(0.8, 0.6, 0.4), Transparency = 1, Size = Vector3.new(0.3, 0.3, 0.3) }
		):Play()
		Debris:AddItem(rock, 0.48)
	end

	spawnNeonRing(pos + Vector3.new(0, 0.2, 0), Color3.fromRGB(185, 145, 92), 1.2, 6.2, 0.32, 14, 0.16)
end

local function vfxShunshinAprimorado(oldCF: any, newCF: any, _caster: any)
	local oldPos = if typeof(oldCF) == "CFrame" then oldCF.Position elseif typeof(oldCF) == "Vector3" then oldCF else nil
	local newPos = if typeof(newCF) == "CFrame" then newCF.Position elseif typeof(newCF) == "Vector3" then newCF else nil
	if not oldPos or not newPos then
		return
	end
	VfxKitRegistry.SpawnKit("ShunshinPoof", CFrame.new(oldPos), 0.9)
	VfxKitRegistry.SpawnKit("ShunshinPoof", CFrame.new(newPos), 0.85)

	playSfx("ShunshinPoof", oldPos)
	spawnPoofAndLeaves(oldPos)
	spawnPoofAndLeaves(newPos)

	local delta = newPos - oldPos
	if delta.Magnitude > 1.5 then
		local midPos = (oldPos + newPos) * 0.5
		local orient = safeLookAt(Vector3.zero, delta.Unit)
		spawnNeonRing(midPos, Color3.fromRGB(95, 245, 158), 0.9, 3.4, 0.24, 12, 0.12, orient)
	end
end

local function vfxFutonReppushou(origin: Vector3, dir: Vector3, range: number?)
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" then
		return
	end
	VfxKitRegistry.SpawnKit("FutonSlash", CFrame.lookAt(origin + dir.Unit * 4, origin + dir.Unit * 10), 1.0)
	local unitDir = if dir.Magnitude > 0.001 then dir.Unit else Vector3.new(0, 0, -1)
	local maxRange = math.max(10, tonumber(range) or 36)

	playSfx("DoubleJump", origin)

	local anchor = createVfxAnchor(origin, 0.7, "FutonWindAnchor")
	local att = Instance.new("Attachment")
	att.Parent = anchor
	emitBurst(
		att,
		SPARK_TEXTURE,
		ColorSequence.new(Color3.fromRGB(240, 255, 255), Color3.fromRGB(130, 242, 255)),
		24,
		NumberRange.new(26, 48),
		NumberRange.new(0.20, 0.38),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 0),
		}),
		32,
		2,
		1
	)

	local yawAngles = { -14, 0, 14 }
	for idx, deg in yawAngles do
		local bladeDir = (CFrame.Angles(0, math.rad(deg), 0) * unitDir).Unit
		local startCF = safeLookAt(origin + bladeDir * 1.4, origin + bladeDir * 10)
		local endPos = origin + bladeDir * maxRange
		local endCF = safeLookAt(endPos, endPos + bladeDir)

		local blade = Instance.new("Part")
		blade.Name = "FutonWindBlade"
		blade.Material = Enum.Material.Neon
		blade.Color = if idx == 2 then Color3.fromRGB(235, 255, 255) else Color3.fromRGB(145, 245, 255)
		blade.Size = Vector3.new(2.8, 0.28, 1.2)
		blade.Transparency = 0.14
		blade.Anchored = true
		blade.CanCollide = false
		blade.CanQuery = false
		blade.CanTouch = false
		blade.CastShadow = false
		blade.CFrame = startCF
		blade.Parent = localVfxFolder

		local duration = 0.28 + (if idx == 2 then 0 else 0.04)
		TweenService:Create(
			blade,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				CFrame = endCF,
				Size = Vector3.new(5.6, 0.16, 1.8),
				Transparency = 1,
			}
		):Play()
		Debris:AddItem(blade, duration + 0.06)

		spawnNeonRing(origin + bladeDir * 2.2, Color3.fromRGB(170, 248, 255), 0.7, 2.8, 0.22, 12, 0.12, safeLookAt(Vector3.zero, bladeDir))
	end
end

local function vfxUchihaSharingan(caster: any, duration: number?)
	local char = resolveCharacterModel(caster)
	if not char then
		return
	end
	local dur = math.clamp(tonumber(duration) or 8, 0.5, 30)
	local head = char:FindFirstChild("Head")
	local headPos = if head and head:IsA("BasePart") then head.Position else nil

	playSfx("Parry", headPos)

	local existingHl = char:FindFirstChild("SharinganHighlight")
	if existingHl then
		existingHl:Destroy()
	end

	local hl = Instance.new("Highlight")
	hl.Name = "SharinganHighlight"
	hl.FillColor = Color3.fromRGB(220, 24, 38)
	hl.FillTransparency = 0.78
	hl.OutlineColor = Color3.fromRGB(255, 52, 64)
	hl.OutlineTransparency = 0.22
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = char
	hl.Parent = char
	Debris:AddItem(hl, dur)

	if head and head:IsA("BasePart") then
		spawnNeonRing(head.Position, Color3.fromRGB(255, 42, 55), 0.5, 2.8, 0.30, 14, 0.10)

		local oldLight = head:FindFirstChild("SharinganEyeGlow")
		if oldLight then
			oldLight:Destroy()
		end
		local eyeLight = Instance.new("PointLight")
		eyeLight.Name = "SharinganEyeGlow"
		eyeLight.Color = Color3.fromRGB(255, 32, 42)
		eyeLight.Range = 7.5
		eyeLight.Brightness = 1.9
		eyeLight.Parent = head
		Debris:AddItem(eyeLight, dur)

		local eyeAtt = Instance.new("Attachment")
		eyeAtt.Name = "SharinganEyeAtt"
		eyeAtt.Position = Vector3.new(0, 0.1, -0.55)
		eyeAtt.Parent = head
		emitBurst(
			eyeAtt,
			SPARK_TEXTURE,
			ColorSequence.new(Color3.fromRGB(255, 90, 95), Color3.fromRGB(190, 15, 25)),
			14,
			NumberRange.new(2, 6),
			NumberRange.new(0.25, 0.50),
			NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.28),
				NumberSequenceKeypoint.new(1, 0),
			}),
			110,
			4,
			1
		)
		Debris:AddItem(eyeAtt, 0.8)
	end
end

local function vfxHyugaByakugan(pos: Vector3, radius: number?, caster: any)
	if typeof(pos) ~= "Vector3" then
		return
	end
	local rad = math.max(8, tonumber(radius) or 45)
	playSfx("SuperJump", pos)

	local dome = Instance.new("Part")
	dome.Name = "ByakuganPulseDome"
	dome.Shape = Enum.PartType.Ball
	dome.Material = Enum.Material.Neon
	dome.Color = Color3.fromRGB(205, 238, 255)
	dome.Size = Vector3.new(2.5, 2.5, 2.5)
	dome.Transparency = 0.55
	dome.Anchored = true
	dome.CanCollide = false
	dome.CanQuery = false
	dome.CanTouch = false
	dome.CastShadow = false
	dome.CFrame = CFrame.new(pos)
	dome.Parent = localVfxFolder

	TweenService:Create(
		dome,
		TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(rad * 2, rad * 2, rad * 2), Transparency = 1 }
	):Play()
	Debris:AddItem(dome, 0.60)

	spawnNeonRing(pos, Color3.fromRGB(220, 244, 255), 1.5, rad, 0.52, 22, 0.20)

	local anchor = createVfxAnchor(pos, 0.9, "ByakuganParticlesAnchor")
	local att = Instance.new("Attachment")
	att.Parent = anchor
	emitBurst(
		att,
		SPARK_TEXTURE,
		ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(165, 220, 255)),
		30,
		NumberRange.new(16, 36),
		NumberRange.new(0.30, 0.60),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.52),
			NumberSequenceKeypoint.new(1, 0),
		}),
		180,
		3,
		1
	)

	local char = resolveCharacterModel(caster)
	if char then
		local head = char:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			local eyeLight = Instance.new("PointLight")
			eyeLight.Name = "ByakuganEyeGlow"
			eyeLight.Color = Color3.fromRGB(220, 240, 255)
			eyeLight.Range = 8
			eyeLight.Brightness = 2.0
			eyeLight.Parent = head
			TweenService:Create(eyeLight, TweenInfo.new(0.65), { Brightness = 0 }):Play()
			Debris:AddItem(eyeLight, 0.70)
		end
	end
end

local function handleJutsuVFX(vfxType: string, ...: any)
	if vfxType == "CastSeals" then
		vfxCastSeals(...)
	elseif vfxType == "KatonGoukakyuu" or vfxType == "KatonLaunch" then
		vfxKatonGoukakyuu(...)
	elseif vfxType == "KatonExplosion" then
		vfxKatonExplosion(...)
	elseif vfxType == "DotonDoryuheki" then
		vfxDotonDoryuheki(...)
	elseif vfxType == "ShunshinAprimorado" then
		vfxShunshinAprimorado(...)
	elseif vfxType == "FutonReppushou" then
		vfxFutonReppushou(...)
	elseif vfxType == "UchihaSharingan" then
		vfxUchihaSharingan(...)
	elseif vfxType == "HyugaByakugan" then
		vfxHyugaByakugan(...)
	end
end

--------------------------------------------------------------------------------
-- Ciclo de vida do personagem e eventos de rede
--------------------------------------------------------------------------------

local function cleanupCharacter()
	for _, conn in charConnections do
		conn:Disconnect()
	end
	table.clear(charConnections)
	clearCastingState(true)
	currentCharacter = nil
	currentHumanoid = nil
	currentRootPart = nil
end

local function setupCharacter(character: Model)
	cleanupCharacter()
	currentCharacter = character

	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	local rootPart = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 10)
	if currentCharacter ~= character then
		return
	end

	if humanoid and humanoid:IsA("Humanoid") then
		currentHumanoid = humanoid
		table.insert(
			charConnections,
			humanoid.Died:Connect(function()
				clearCastingState(true)
			end)
		)
	end

	if rootPart and rootPart:IsA("BasePart") then
		currentRootPart = rootPart
	end
end

localPlayer.CharacterAdded:Connect(setupCharacter)
localPlayer.CharacterRemoving:Connect(function(character: Model)
	if currentCharacter == character then
		cleanupCharacter()
	end
end)
if localPlayer.Character then
	setupCharacter(localPlayer.Character)
end

-- Cancela conjuração se o jogador iniciar bloqueio ou abrir menu durante o cast
localPlayer:GetAttributeChangedSignal("LocalIsBlocking"):Connect(function()
	if localPlayer:GetAttribute("LocalIsBlocking") == true and localPlayer:GetAttribute("IsCastingJutsu") == true then
		clearCastingState(true)
	end
end)
localPlayer:GetAttributeChangedSignal("IsMenuOpen"):Connect(function()
	if localPlayer:GetAttribute("IsMenuOpen") == true and localPlayer:GetAttribute("IsCastingJutsu") == true then
		clearCastingState(true)
	end
end)

-- Input de teclado (4-9, 0) e clique de HUD (CastJutsuSlotEvent)
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	local slotKey = KEYCODE_TO_SLOT[input.KeyCode]
	if slotKey then
		tryCastSlot(slotKey)
	end
end)

castJutsuSlotEvent.Event:Connect(function(slotKey: any)
	if typeof(slotKey) == "string" then
		tryCastSlot(slotKey)
	end
end)

-- Conexão com Remotes (ReplicatedStorage/Remotes)
task.spawn(function()
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotesFolder then
		warn("[JutsuController] Pasta ReplicatedStorage/Remotes não encontrada.")
		return
	end

	local castEv = remotesFolder:WaitForChild("CastJutsu", 15)
	local vfxEv = remotesFolder:WaitForChild("JutsuVFX", 15)
	local loadoutEv = remotesFolder:WaitForChild("LoadoutAction", 15)

	if castEv and castEv:IsA("RemoteEvent") then
		castJutsuRemote = castEv
		castEv.OnClientEvent:Connect(function(action: any, ...: any)
			if typeof(action) ~= "string" then
				return
			end

			if action == "CastCooldown" then
				local slotKey, cooldownEnd, duration = ...
				if typeof(slotKey) == "string" and typeof(cooldownEnd) == "number" then
					slotCooldownEnds[slotKey] = cooldownEnd
					localPlayer:SetAttribute("JutsuCooldownEnd_" .. slotKey, cooldownEnd)
					localPlayer:SetAttribute("JutsuCooldownDur_" .. slotKey, if typeof(duration) == "number" then duration else 0)
				end
			elseif action == "SpendChakra" then
				local amount = ...
				if typeof(amount) == "number" and amount == amount and amount > 0 then
					local ev = getResourceSpendEvent()
					if ev then
						ev:Fire("Chakra", amount)
					end
				end
			elseif action == "CastStarted" then
				local _slotKey, jutsuId, castTime = ...
				castGeneration += 1
				local myGen = castGeneration

				localPlayer:SetAttribute("IsCastingJutsu", true)
				local sealCount = 2
				if typeof(jutsuId) == "string" then
					local def = getJutsuDef(jutsuId)
					if def and typeof(def.SealCount) == "number" then
						sealCount = def.SealCount
					end
				end
				localPlayer:SetAttribute("HandSealCount", sealCount)
				localPlayer:SetAttribute("HandSealTrigger", os.clock())
				playSfx("LockOn")

				local delaySec = (if typeof(castTime) == "number" and castTime > 0 then castTime else 0) + 0.05
				task.delay(delaySec, function()
					if castGeneration == myGen then
						localPlayer:SetAttribute("IsCastingJutsu", false)
					end
				end)
			elseif action == "CastCancelled" then
				castGeneration += 1
				localPlayer:SetAttribute("IsCastingJutsu", false)
			end
		end)
	end

	if vfxEv and vfxEv:IsA("RemoteEvent") then
		vfxEv.OnClientEvent:Connect(function(vfxType: any, ...: any)
			if typeof(vfxType) == "string" then
				handleJutsuVFX(vfxType, ...)
			end
		end)
	end

	if loadoutEv and loadoutEv:IsA("RemoteEvent") then
		loadoutEv.OnClientEvent:Connect(function(action: any, payload: any)
			if action == "Sync" and type(payload) == "table" then
				cachedLoadout = {
					element1 = if typeof(payload.element1) == "string" then payload.element1 else nil,
					element2 = if typeof(payload.element2) == "string" then payload.element2 else nil,
					genetic = if typeof(payload.genetic) == "string" then payload.genetic else nil,
					slots = if type(payload.slots) == "table" then payload.slots else {},
				}
				local ok, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
				if ok and typeof(encoded) == "string" then
					localPlayer:SetAttribute("JutsuLoadoutJson", encoded)
				end
				-- Sincroniza cooldowns por slot caso algum Jutsu tenha sido movido/removido
				local cooldownsByJutsu = if type(payload.cooldownEnds) == "table" then payload.cooldownEnds else nil
				for _, slotKey in { "4", "5", "6", "7", "8", "9", "0" } do
					local jId = cachedLoadout.slots[slotKey]
					local cdEnd = if jId and cooldownsByJutsu and typeof(cooldownsByJutsu[jId]) == "number"
						then cooldownsByJutsu[jId]
						else 0
					local def = if typeof(jId) == "string" then getJutsuDef(jId) else nil
					local cdDur = if def and typeof(def.Cooldown) == "number" then def.Cooldown else 0
					slotCooldownEnds[slotKey] = cdEnd
					localPlayer:SetAttribute("JutsuCooldownEnd_" .. slotKey, cdEnd)
					localPlayer:SetAttribute("JutsuCooldownDur_" .. slotKey, cdDur)
				end
			end
		end)
		loadoutEv:FireServer("RequestSync")
	end
end)
