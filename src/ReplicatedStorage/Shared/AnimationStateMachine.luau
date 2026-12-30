--!strict
-- AnimationStateMachine.luau
-- Maquina de estados unica de animacao para Red Cloud Chronicles (R15 e R6).
--
-- Principios arquiteturais:
-- 1. Zero corrupcao de C0/Attachments: toda pose procedural e escrita em Transform
--    (Motor6D ou AnimationConstraint) dentro de RunService.PreSimulation (fallback Stepped),
--    apos o Animator e antes da fisica/renderizacao.
-- 2. Auto-cura de joints (Motor6D e AnimationConstraint): escuta DescendantAdded/Removing,
--    mapeia por Part1 / Attachment1.Parent (imune a nomes customizados) e valida Parent
--    a cada passo para sobreviver a Humanoid:ApplyDescription() sem travar em joints mortos.
-- 3. Integracao hibrida com AnimationRegistry: usa AnimationTrack real quando houver
--    rbxassetid:// configurado, e fallback procedural quando o ID estiver vazio.
-- 4. Zero leaks: limpa conexoes, tracks e caches em :Destroy().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationRegistry = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimationRegistry"))

export type AnimationState = {
	movementState: string?,
	isWaterSprinting: boolean?,
	isChargingChakra: boolean?,
	chargeChakraStart: number?,
	isAttacking: boolean?,
	activeAttackHitIndex: number?,
	activeAttackMode: string?,
	activeAttackStart: number?,
	activeAttackDuration: number?,
	isHeavyCharging: boolean?,
	heavyChargeAlpha: number?,
	isThrowingShuriken: boolean?,
	shurikenAnimStart: number?,
	shurikenAnimDuration: number?,
	isBlocking: boolean?,
	isChargingJump: boolean?,
	jumpChargeAlpha: number?,
	isChakraJumpActive: boolean?,
	hitstopUntil: number?,
	now: number?,
}

type JointInstance = Motor6D | AnimationConstraint

type JointEntry = {
	motor: JointInstance,
	isConstraint: boolean,
	baseRot: CFrame,
	invBaseRot: CFrame,
}

type JointSet = {
	rigType: Enum.HumanoidRigType,
	root: JointEntry?,
	waist: JointEntry?,
	neck: JointEntry?,
	leftShoulder: JointEntry?,
	rightShoulder: JointEntry?,
	leftElbow: JointEntry?,
	rightElbow: JointEntry?,
	leftHip: JointEntry?,
	rightHip: JointEntry?,
	leftKnee: JointEntry?,
	rightKnee: JointEntry?,
}

type ActiveStateName =
	"Idle"
	| "Walk"
	| "TorsoTilt"
	| "NarutoRun"
	| "Slide"
	| "JumpCharge"
	| "ChakraJump"
	| "WallRun"
	| "HandSeals"
	| "ChargeChakra"
	| "Guard"
	| "ShurikenThrow"
	| "HeavyCharge"
	| "Combo1"
	| "Combo2"
	| "Combo3"
	| "Combo4"

type SealPose = {
	waist: CFrame,
	neck: CFrame,
	rShoulder: CFrame,
	lShoulder: CFrame,
	rElbow: CFrame,
	lElbow: CFrame,
}

local IDENTITY = CFrame.identity
local ZERO_VEC = Vector3.zero
local DEFAULT_HAND_SEAL_COUNT = 3
local DEFAULT_HAND_SEAL_DURATION = 0.48

-- Mapeamento de nomes internos da maquina -> chaves do AnimationRegistry
local STATE_TO_REGISTRY_KEY: { [string]: string } = {
	Combo1 = "Taijutsu1",
	Combo2 = "Taijutsu2",
	Combo3 = "Taijutsu3",
	Combo4 = "Taijutsu4",
	HeavyCharge = "HeavyCharge",
	ShurikenThrow = "ShurikenThrow",
	Guard = "BlockIdle",
	HandSeals = "HandSeals",
	ChargeChakra = "ChargeChakra",
	WallRun = "WallRun",
	NarutoRun = "NarutoRun",
}

local ONE_SHOT_KEYS: { [string]: boolean } = {
	Taijutsu1 = true,
	Taijutsu2 = true,
	Taijutsu3 = true,
	Taijutsu4 = true,
	ShurikenThrow = true,
	HandSeals = true,
}

local function easeOutCubic(x: number): number
	local inv = 1 - math.clamp(x, 0, 1)
	return 1 - inv * inv * inv
end

local function easeInOutQuad(x: number): number
	local t = math.clamp(x, 0, 1)
	if t < 0.5 then
		return 2 * t * t
	end
	return 1 - ((-2 * t + 2) ^ 2) / 2
end

local function lerpRot(a: CFrame, b: CFrame, alpha: number): CFrame
	return a:Lerp(b, math.clamp(alpha, 0, 1))
end

local function approach(current: number, target: number, rate: number, dt: number): number
	local alpha = 1 - math.exp(-rate * math.max(0, dt))
	local nextVal = current + (target - current) * alpha
	if math.abs(nextVal - target) < 0.002 then
		return target
	end
	return nextVal
end

local function isJointInstance(inst: Instance?): boolean
	return inst ~= nil and (inst:IsA("Motor6D") or inst:IsA("AnimationConstraint"))
end

local function isJointEnabled(inst: Instance): boolean
	local ok, enabled = pcall(function()
		return (inst :: any).Enabled
	end)
	if ok and typeof(enabled) == "boolean" then
		return enabled
	end
	return true
end

local function getJointTargetPart(inst: Instance): Instance?
	if inst:IsA("Motor6D") then
		return inst.Part1
	end
	if inst:IsA("AnimationConstraint") then
		local okAtt, att1 = pcall(function()
			return (inst :: any).Attachment1
		end)
		if okAtt and typeof(att1) == "Instance" and att1:IsA("Attachment") then
			return att1.Parent
		end
		local okPart1, part1 = pcall(function()
			return (inst :: any).Part1
		end)
		if okPart1 and typeof(part1) == "Instance" then
			return part1
		end
	end
	return nil
end

local function shouldReplaceJoint(existing: Instance?, candidate: Instance): boolean
	if not existing then
		return true
	end
	local existingEnabled = isJointEnabled(existing)
	local candidateEnabled = isJointEnabled(candidate)
	if candidateEnabled and not existingEnabled then
		return true
	end
	if not candidateEnabled and existingEnabled then
		return false
	end
	if candidate:IsA("AnimationConstraint") and existing:IsA("Motor6D") then
		return true
	end
	return false
end

local R15_PART_TO_SLOT: { [string]: string } = {
	LowerTorso = "root",
	UpperTorso = "waist",
	Head = "neck",
	LeftUpperArm = "leftShoulder",
	RightUpperArm = "rightShoulder",
	LeftLowerArm = "leftElbow",
	RightLowerArm = "rightElbow",
	LeftUpperLeg = "leftHip",
	RightUpperLeg = "rightHip",
	LeftLowerLeg = "leftKnee",
	RightLowerLeg = "rightKnee",
}

local R6_PART_TO_SLOT: { [string]: string } = {
	Torso = "root",
	Head = "neck",
	["Left Arm"] = "leftShoulder",
	["Right Arm"] = "rightShoulder",
	["Left Leg"] = "leftHip",
	["Right Leg"] = "rightHip",
}

local function makeJointEntry(inst: Instance?): JointEntry?
	if not inst or not isJointInstance(inst) then
		return nil
	end
	local isConstraint = inst:IsA("AnimationConstraint")
	local baseRot = IDENTITY
	if inst:IsA("Motor6D") then
		baseRot = inst.C0.Rotation
	elseif isConstraint then
		local ok, att0 = pcall(function()
			return (inst :: any).Attachment0
		end)
		if ok and typeof(att0) == "Instance" and att0:IsA("Attachment") then
			baseRot = att0.CFrame.Rotation
		end
	end
	return {
		motor = inst :: JointInstance,
		isConstraint = isConstraint,
		baseRot = baseRot,
		invBaseRot = baseRot:Inverse(),
	}
end

local function isEntryAlive(entry: JointEntry?): boolean
	return entry ~= nil and entry.motor.Parent ~= nil
end

local function toJointLocal(entry: JointEntry, torsoRot: CFrame, torsoOffset: Vector3?): CFrame
	local localRot = entry.invBaseRot * torsoRot * entry.baseRot
	if torsoOffset and torsoOffset ~= ZERO_VEC then
		local localPos = entry.baseRot:PointToObjectSpace(torsoOffset)
		return CFrame.new(localPos) * localRot
	end
	return localRot
end

local function applyTransform(
	entry: JointEntry?,
	torsoRot: CFrame,
	alpha: number,
	torsoOffset: Vector3?
)
	if not entry or entry.motor.Parent == nil or alpha <= 0.001 then
		return
	end
	local target = toJointLocal(entry, torsoRot, torsoOffset)
	local joint = entry.motor :: any
	if alpha >= 0.999 then
		joint.Transform = target
	else
		local current: CFrame = joint.Transform
		joint.Transform = current:Lerp(target, math.clamp(alpha, 0, 1))
	end
end

-- Compoe uma rotacao aditiva no espaco do tronco por cima do Transform atual do Animator
local function composeTransform(
	entry: JointEntry?,
	torsoRot: CFrame,
	alpha: number,
	torsoOffset: Vector3?
)
	if not entry or entry.motor.Parent == nil or alpha <= 0.001 then
		return
	end
	local w = math.clamp(alpha, 0, 1)
	local blendedRot = IDENTITY:Lerp(torsoRot, w)
	local blendedOffset = if torsoOffset then torsoOffset * w else nil
	local delta = toJointLocal(entry, blendedRot, blendedOffset)
	local joint = entry.motor :: any
	local current: CFrame = joint.Transform
	joint.Transform = delta * current
end

-- 3 selos shinobi distintos e legiveis (Tigre -> Cobra/Dragao -> Carneiro)
local SEAL_POSES: { SealPose } = {
	{
		-- Selo 1: Maos unidas na altura do esterno
		waist = CFrame.Angles(math.rad(-10), 0, 0),
		neck = CFrame.Angles(math.rad(8), 0, 0),
		rShoulder = CFrame.Angles(0, math.rad(38), 0) * CFrame.Angles(math.rad(68), 0, math.rad(-12)),
		lShoulder = CFrame.Angles(0, math.rad(-38), 0) * CFrame.Angles(math.rad(68), 0, math.rad(12)),
		rElbow = CFrame.Angles(math.rad(98), 0, 0),
		lElbow = CFrame.Angles(math.rad(98), 0, 0),
	},
	{
		-- Selo 2: Cruzamento dinamico proximo ao queixo
		waist = CFrame.Angles(math.rad(-14), math.rad(5), 0),
		neck = CFrame.Angles(math.rad(11), math.rad(-4), 0),
		rShoulder = CFrame.Angles(0, math.rad(42), 0) * CFrame.Angles(math.rad(84), 0, math.rad(-16)),
		lShoulder = CFrame.Angles(0, math.rad(-42), 0) * CFrame.Angles(math.rad(60), 0, math.rad(16)),
		rElbow = CFrame.Angles(math.rad(110), 0, 0),
		lElbow = CFrame.Angles(math.rad(86), 0, 0),
	},
	{
		-- Selo 3: Selo do Carneiro firme no centro do peito
		waist = CFrame.Angles(math.rad(-8), 0, 0),
		neck = CFrame.Angles(math.rad(6), 0, 0),
		rShoulder = CFrame.Angles(0, math.rad(40), 0) * CFrame.Angles(math.rad(74), 0, math.rad(-10)),
		lShoulder = CFrame.Angles(0, math.rad(-40), 0) * CFrame.Angles(math.rad(74), 0, math.rad(10)),
		rElbow = CFrame.Angles(math.rad(104), 0, 0),
		lElbow = CFrame.Angles(math.rad(104), 0, 0),
	},
}

local function lerpSealPose(a: SealPose, b: SealPose, alpha: number): SealPose
	return {
		waist = lerpRot(a.waist, b.waist, alpha),
		neck = lerpRot(a.neck, b.neck, alpha),
		rShoulder = lerpRot(a.rShoulder, b.rShoulder, alpha),
		lShoulder = lerpRot(a.lShoulder, b.lShoulder, alpha),
		rElbow = lerpRot(a.rElbow, b.rElbow, alpha),
		lElbow = lerpRot(a.lElbow, b.lElbow, alpha),
	}
end

local function sampleElapsed(startTime: number?, fallbackStart: number, now: number): number
	if startTime and startTime > 0 then
		if startTime > 1e8 then
			local ok, serverNow = pcall(function()
				return workspace:GetServerTimeNow()
			end)
			if ok and serverNow >= startTime then
				return serverNow - startTime
			end
		elseif now >= startTime and (now - startTime) < 60 then
			return now - startTime
		end
	end
	return math.max(0, now - fallbackStart)
end

local function findJointInPart(part: Instance?, jointName: string): Instance?
	if not part then
		return nil
	end
	local direct = part:FindFirstChild(jointName)
	if isJointInstance(direct) then
		return direct
	end
	return nil
end

local AnimationStateMachine = {}
AnimationStateMachine.__index = AnimationStateMachine

export type AnimationStateMachine = typeof(setmetatable(
	{} :: {
		_character: Model,
		_humanoid: Humanoid?,
		_rootPart: BasePart?,
		_animator: Animator?,
		_joints: JointSet?,
		_jointsDirty: boolean,
		_debugInfo: string,
		_tracks: { [string]: AnimationTrack },
		_activeTrackKey: string?,
		_activeState: ActiveStateName,
		_destroyed: boolean,
		_connections: { RBXScriptConnection },

		_latestState: AnimationState,
		_now: number,
		_lastDt: number,
		_moveSpeed: number,

		-- Blends e fases
		_guardAlpha: number,
		_narutoAlpha: number,
		_slideAlpha: number,
		_jumpChargeAlpha: number,
		_chakraJumpAlpha: number,
		_wallRunAlpha: number,
		_chargeAlpha: number,
		_heavyAlpha: number,
		_tiltPitch: number,
		_tiltRoll: number,
		_wallRunPhase: number,
		_chargeBreathPhase: number,
		_frozenAttackElapsed: number?,

		-- Estado de transicao para selos e concentracao de chakra
		_wasChargingChakra: boolean,
		_chargeLocalStart: number,
		_manualSealActive: boolean,
		_manualSealStart: number,
		_manualSealDuration: number,
		_manualSealCount: number,
	},
	AnimationStateMachine
))

function AnimationStateMachine.new(character: Model): AnimationStateMachine
	local self = setmetatable({
		_character = character,
		_humanoid = nil,
		_rootPart = nil,
		_animator = nil,
		_joints = nil,
		_jointsDirty = true,
		_debugInfo = "None|None|0",
		_tracks = {},
		_activeTrackKey = nil,
		_activeState = "Idle" :: ActiveStateName,
		_destroyed = false,
		_connections = {},

		_latestState = {},
		_now = os.clock(),
		_lastDt = 1 / 60,
		_moveSpeed = 0,

		_guardAlpha = 0,
		_narutoAlpha = 0,
		_slideAlpha = 0,
		_jumpChargeAlpha = 0,
		_chakraJumpAlpha = 0,
		_wallRunAlpha = 0,
		_chargeAlpha = 0,
		_heavyAlpha = 0,
		_tiltPitch = 0,
		_tiltRoll = 0,
		_wallRunPhase = 0,
		_chargeBreathPhase = 0,
		_frozenAttackElapsed = nil,

		_wasChargingChakra = false,
		_chargeLocalStart = 0,
		_manualSealActive = false,
		_manualSealStart = 0,
		_manualSealDuration = DEFAULT_HAND_SEAL_DURATION,
		_manualSealCount = DEFAULT_HAND_SEAL_COUNT,
	}, AnimationStateMachine)

	table.insert(
		self._connections,
		character.DescendantAdded:Connect(function(desc: Instance)
			if
				desc:IsA("Motor6D")
				or desc:IsA("AnimationConstraint")
				or desc:IsA("Animator")
				or desc:IsA("Humanoid")
			then
				self._jointsDirty = true
			end
		end)
	)
	table.insert(
		self._connections,
		character.DescendantRemoving:Connect(function(desc: Instance)
			if
				desc:IsA("Motor6D")
				or desc:IsA("AnimationConstraint")
				or desc:IsA("Animator")
				or desc:IsA("Humanoid")
			then
				self._jointsDirty = true
			end
		end)
	)

	self:_resolveRig()
	return self
end

function AnimationStateMachine:_clearTracks()
	for _, track in self._tracks do
		pcall(function()
			track:Stop(0.08)
		end)
		pcall(function()
			track:Destroy()
		end)
	end
	table.clear(self._tracks)
	self._activeTrackKey = nil
end

function AnimationStateMachine:_areCoreJointsValid(): boolean
	local joints = self._joints
	local humanoid = self._humanoid
	local rootPart = self._rootPart
	if not joints or not humanoid or not rootPart then
		return false
	end
	if humanoid.Parent == nil or rootPart.Parent == nil then
		return false
	end
	if joints.rigType ~= humanoid.RigType then
		return false
	end
	if joints.rigType == Enum.HumanoidRigType.R15 then
		return isEntryAlive(joints.waist)
			and isEntryAlive(joints.rightShoulder)
			and isEntryAlive(joints.leftShoulder)
			and isEntryAlive(joints.rightHip)
			and isEntryAlive(joints.leftHip)
			and isEntryAlive(joints.root)
	end
	return isEntryAlive(joints.root)
		and isEntryAlive(joints.neck)
		and isEntryAlive(joints.rightShoulder)
		and isEntryAlive(joints.leftShoulder)
		and isEntryAlive(joints.rightHip)
		and isEntryAlive(joints.leftHip)
end

function AnimationStateMachine:_updateDebugInfo()
	local joints = self._joints
	if not joints then
		self._debugInfo = "None|None|0"
		return
	end
	local rigLabel = if joints.rigType == Enum.HumanoidRigType.R15 then "R15" else "R6"
	local count = 0
	local hasConstraint = false
	local hasMotor = false

	local function tally(entry: JointEntry?)
		if isEntryAlive(entry) then
			count += 1
			if (entry :: JointEntry).isConstraint then
				hasConstraint = true
			else
				hasMotor = true
			end
		end
	end

	tally(joints.root)
	tally(joints.waist)
	tally(joints.neck)
	tally(joints.leftShoulder)
	tally(joints.rightShoulder)
	tally(joints.leftElbow)
	tally(joints.rightElbow)
	tally(joints.leftHip)
	tally(joints.rightHip)
	tally(joints.leftKnee)
	tally(joints.rightKnee)

	local jointKind = if count == 0
		then "None"
		elseif hasConstraint and hasMotor then "Mixed"
		elseif hasConstraint then "AnimationConstraint"
		else "Motor6D"
	self._debugInfo = string.format("%s|%s|%d", rigLabel, jointKind, count)
end

function AnimationStateMachine:GetDebugInfo(): string
	return self._debugInfo
end

function AnimationStateMachine:_resolveRig()
	local character = self._character
	if character.Parent == nil then
		self._jointsDirty = true
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	self._humanoid = humanoid
	self._rootPart = if rootPart and rootPart:IsA("BasePart") then rootPart else nil

	if not humanoid or not self._rootPart then
		self._joints = nil
		self._debugInfo = "None|None|0"
		self._jointsDirty = true
		return
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator ~= self._animator then
		self:_clearTracks()
		self._animator = animator
	end

	local rigType = humanoid.RigType
	local partToSlot = if rigType == Enum.HumanoidRigType.R15 then R15_PART_TO_SLOT else R6_PART_TO_SLOT
	local found: { [string]: Instance } = {}

	-- Varredura unica universal por Part1 / Attachment1.Parent (imune a nomes customizados)
	for _, desc in character:GetDescendants() do
		if isJointInstance(desc) then
			local targetPart = getJointTargetPart(desc)
			if targetPart and targetPart:IsA("BasePart") and targetPart.Parent == character then
				local slotName = partToSlot[targetPart.Name]
				if slotName and shouldReplaceJoint(found[slotName], desc) then
					found[slotName] = desc
				end
			end
		end
	end

	if rigType == Enum.HumanoidRigType.R15 then
		local function pickR15(slot: string, partName: string, jointName: string): JointEntry?
			local inst = found[slot] or findJointInPart(character:FindFirstChild(partName), jointName)
			return makeJointEntry(inst)
		end

		self._joints = {
			rigType = Enum.HumanoidRigType.R15,
			root = pickR15("root", "LowerTorso", "Root"),
			waist = pickR15("waist", "UpperTorso", "Waist"),
			neck = pickR15("neck", "Head", "Neck"),
			leftShoulder = pickR15("leftShoulder", "LeftUpperArm", "LeftShoulder"),
			rightShoulder = pickR15("rightShoulder", "RightUpperArm", "RightShoulder"),
			leftElbow = pickR15("leftElbow", "LeftLowerArm", "LeftElbow"),
			rightElbow = pickR15("rightElbow", "RightLowerArm", "RightElbow"),
			leftHip = pickR15("leftHip", "LeftUpperLeg", "LeftHip"),
			rightHip = pickR15("rightHip", "RightUpperLeg", "RightHip"),
			leftKnee = pickR15("leftKnee", "LeftLowerLeg", "LeftKnee"),
			rightKnee = pickR15("rightKnee", "RightLowerLeg", "RightKnee"),
		}
	else
		local torso = character:FindFirstChild("Torso")
		local function pickR6(slot: string, parentPart: Instance?, jointName: string): JointEntry?
			local inst = found[slot] or findJointInPart(parentPart, jointName)
			return makeJointEntry(inst)
		end

		self._joints = {
			rigType = Enum.HumanoidRigType.R6,
			root = pickR6("root", self._rootPart, "RootJoint"),
			waist = nil,
			neck = pickR6("neck", torso, "Neck"),
			leftShoulder = pickR6("leftShoulder", torso, "Left Shoulder"),
			rightShoulder = pickR6("rightShoulder", torso, "Right Shoulder"),
			leftElbow = nil,
			rightElbow = nil,
			leftHip = pickR6("leftHip", torso, "Left Hip"),
			rightHip = pickR6("rightHip", torso, "Right Hip"),
			leftKnee = nil,
			rightKnee = nil,
		}
	end

	self:_updateDebugInfo()
	-- Mantem jointsDirty=true se algum joint principal ainda estiver sendo recriado por ApplyDescription
	self._jointsDirty = not self:_areCoreJointsValid()
end

function AnimationStateMachine:_ensureRigReady(): boolean
	if self._destroyed then
		return false
	end
	if self._jointsDirty or not self:_areCoreJointsValid() then
		self:_resolveRig()
	end
	local humanoid = self._humanoid
	local rootPart = self._rootPart
	return self._joints ~= nil and humanoid ~= nil and rootPart ~= nil and humanoid.Health > 0
end

function AnimationStateMachine:_stopActiveTrack(fadeTime: number?)
	local activeKey = self._activeTrackKey
	if not activeKey then
		return
	end
	local track = self._tracks[activeKey]
	if track and track.IsPlaying then
		track:Stop(fadeTime or 0.08)
	end
	self._activeTrackKey = nil
end

function AnimationStateMachine:_playRegistryTrack(key: string, restartIfSame: boolean?): boolean
	if not AnimationRegistry.HasAsset(key) then
		return false
	end
	local animator = self._animator
	if not animator or animator.Parent == nil then
		return false
	end

	local track = self._tracks[key]
	if not track then
		local loaded = AnimationRegistry.LoadTrack(animator, key)
		if not loaded then
			return false
		end
		track = loaded
		self._tracks[key] = loaded
	end

	local entry = AnimationRegistry.Animations[key]
	local fadeTime = if entry then entry.FadeTime else 0.08
	local speed = if entry then entry.Speed else 1.0

	if self._activeTrackKey ~= key then
		self:_stopActiveTrack(fadeTime)
		track:Play(fadeTime, 1, speed)
		self._activeTrackKey = key
	elseif restartIfSame or (not track.IsPlaying and not ONE_SHOT_KEYS[key]) then
		track:Play(fadeTime, 1, speed)
	end

	return true
end

function AnimationStateMachine:PlayHandSeals(count: number?, duration: number?)
	if self._destroyed then
		return
	end
	local sealCount = math.max(1, math.floor(count or DEFAULT_HAND_SEAL_COUNT))
	local sealDuration = math.max(0.18, duration or DEFAULT_HAND_SEAL_DURATION)
	self._manualSealActive = true
	self._manualSealStart = os.clock()
	self._manualSealCount = sealCount
	self._manualSealDuration = sealDuration

	if AnimationRegistry.HasAsset("HandSeals") then
		self:_playRegistryTrack("HandSeals", true)
	end
end

function AnimationStateMachine:GetActiveStateName(): string
	return self._activeState
end

function AnimationStateMachine:_resolveActiveState(state: AnimationState, now: number): ActiveStateName
	local isAttacking = state.isAttacking == true
	local hitIndex = math.clamp(math.floor(state.activeAttackHitIndex or 0), 0, 4)
	if isAttacking and hitIndex >= 1 then
		if hitIndex == 1 then
			return "Combo1"
		elseif hitIndex == 2 then
			return "Combo2"
		elseif hitIndex == 3 then
			return "Combo3"
		else
			return "Combo4"
		end
	end

	if state.isHeavyCharging == true then
		return "HeavyCharge"
	end

	if state.isThrowingShuriken == true then
		return "ShurikenThrow"
	end

	if state.isBlocking == true then
		return "Guard"
	end

	local moveState = state.movementState or "Idle"
	if moveState == "WallRun" then
		return "WallRun"
	end

	local isCharging = state.isChargingChakra == true or moveState == "ChargeChakra"
	if isCharging then
		local elapsed = sampleElapsed(state.chargeChakraStart, self._chargeLocalStart, now)
		if elapsed < DEFAULT_HAND_SEAL_DURATION then
			return "HandSeals"
		end
		return "ChargeChakra"
	end

	if self._manualSealActive then
		local manualElapsed = now - self._manualSealStart
		if manualElapsed >= self._manualSealDuration or self._moveSpeed > 2.2 then
			self._manualSealActive = false
		else
			return "HandSeals"
		end
	end

	if state.isChargingJump == true then
		return "JumpCharge"
	end

	if moveState == "Slide" then
		return "Slide"
	end

	if state.isChakraJumpActive == true and moveState == "Airborne" then
		return "ChakraJump"
	end

	local isWaterSprinting = state.isWaterSprinting == true
	if moveState == "Dash" or ((moveState == "Sprint" or isWaterSprinting) and moveState ~= "Airborne") then
		return "NarutoRun"
	end

	if moveState == "Walk" and self._moveSpeed > 2.0 then
		return "TorsoTilt"
	end

	if moveState == "Walk" or self._moveSpeed > 0.6 then
		return "Walk"
	end

	return "Idle"
end

function AnimationStateMachine:Update(dt: number, state: AnimationState)
	if self._destroyed then
		return
	end
	local safeDt = math.clamp(dt, 0, 0.1)
	local now = state.now or os.clock()

	-- Hitstop: congela brevemente o tempo de combo/pose no impacto forte
	local hitstopUntil = state.hitstopUntil or 0
	if hitstopUntil <= 0 then
		local lp = Players.LocalPlayer
		if lp and lp.Character == self._character then
			local attr = lp:GetAttribute("HitstopUntil")
			if typeof(attr) == "number" then
				hitstopUntil = attr
			end
		end
	end
	if now < hitstopUntil then
		self._lastDt = 0
		self._now = now
		if self._frozenAttackElapsed == nil then
			local prevState = self._latestState
			local duration = math.max(0.05, prevState.activeAttackDuration or state.activeAttackDuration or 0.28)
			local startTime = if prevState.activeAttackStart and prevState.activeAttackStart > 0
				then prevState.activeAttackStart
				else state.activeAttackStart
			self._frozenAttackElapsed = math.clamp(sampleElapsed(startTime, now, now), 0, duration)
		end
		local activeKey = self._activeTrackKey
		if activeKey and self._tracks[activeKey] then
			self._tracks[activeKey]:AdjustSpeed(0)
		end
		return
	elseif self._frozenAttackElapsed ~= nil then
		self._frozenAttackElapsed = nil
		local activeKey = self._activeTrackKey
		if activeKey and self._tracks[activeKey] then
			local entry = AnimationRegistry.Animations[activeKey]
			self._tracks[activeKey]:AdjustSpeed(if entry then entry.Speed else 1.0)
		end
	end

	self._lastDt = safeDt
	self._now = now
	self._latestState = state

	if not self:_ensureRigReady() then
		return
	end

	local rootPart = self._rootPart :: BasePart
	local vel = rootPart.AssemblyLinearVelocity
	local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local totalSpeed = vel.Magnitude
	self._moveSpeed = horizSpeed

	local moveState = state.movementState or "Idle"
	local isCharging = state.isChargingChakra == true or moveState == "ChargeChakra"
	if isCharging and not self._wasChargingChakra then
		self._chargeLocalStart = now
		if AnimationRegistry.HasAsset("HandSeals") then
			self:_playRegistryTrack("HandSeals", true)
		end
	end
	self._wasChargingChakra = isCharging

	local prevState = self._activeState
	local activeState = self:_resolveActiveState(state, now)
	self._activeState = activeState

	-- Cancelamento instantaneo de selos manuais ao entrar em acao/defesa/movimento prioritario
	if
		self._manualSealActive
		and (
			activeState == "Combo1"
			or activeState == "Combo2"
			or activeState == "Combo3"
			or activeState == "Combo4"
			or activeState == "HeavyCharge"
			or activeState == "ShurikenThrow"
			or activeState == "Guard"
			or activeState == "WallRun"
		)
	then
		self._manualSealActive = false
	end

	-- Atualiza blends suaves para estados continuos
	local wantsGuard = activeState == "Guard"
	local wantsWallRun = activeState == "WallRun"
	local wantsSlide = activeState == "Slide"
	local wantsJumpCharge = activeState == "JumpCharge"
	local wantsChakraJump = activeState == "ChakraJump"
	local wantsNaruto = activeState == "NarutoRun"
	local wantsCharge = activeState == "ChargeChakra"
	local wantsHeavy = activeState == "HeavyCharge"

	-- Cortes rapidos para acoes de combate para evitar atraso visual
	local isInstantOverride = activeState == "Combo1"
		or activeState == "Combo2"
		or activeState == "Combo3"
		or activeState == "Combo4"
		or activeState == "ShurikenThrow"
		or activeState == "HandSeals"

	self._guardAlpha = approach(
		self._guardAlpha,
		if wantsGuard then 1 else 0,
		if isInstantOverride then 28 elseif wantsGuard then 18 else 14,
		safeDt
	)
	self._wallRunAlpha = approach(
		self._wallRunAlpha,
		if wantsWallRun then 1 else 0,
		if isInstantOverride then 28 elseif wantsWallRun then 24 else 14,
		safeDt
	)
	self._slideAlpha = approach(
		self._slideAlpha,
		if wantsSlide then 1 else 0,
		if isInstantOverride then 28 elseif wantsSlide then 24 else 16,
		safeDt
	)
	local targetJumpCharge = if wantsJumpCharge then math.clamp(state.jumpChargeAlpha or 0, 0, 1) else 0
	if wantsChakraJump then
		self._jumpChargeAlpha = 0
	else
		self._jumpChargeAlpha = approach(
			self._jumpChargeAlpha,
			targetJumpCharge,
			if isInstantOverride then 28 elseif wantsJumpCharge then 24 else 18,
			safeDt
		)
	end
	self._chakraJumpAlpha = approach(
		self._chakraJumpAlpha,
		if wantsChakraJump then 1 else 0,
		if isInstantOverride then 28 elseif wantsChakraJump then 22 else 14,
		safeDt
	)
	self._narutoAlpha = approach(
		self._narutoAlpha,
		if wantsNaruto then 1 else 0,
		if isInstantOverride then 28 elseif moveState == "Dash" then 34 elseif wantsNaruto then 18 else 12,
		safeDt
	)
	if activeState == "HandSeals" and isCharging then
		-- Aquece o blend para transicao continua do 3o selo para postura de concentracao
		self._chargeAlpha = 1
	else
		self._chargeAlpha = approach(
			self._chargeAlpha,
			if wantsCharge then 1 else 0,
			if isInstantOverride then 28 elseif wantsCharge then 14 else 12,
			safeDt
		)
	end
	local targetHeavy = if wantsHeavy then math.clamp(state.heavyChargeAlpha or 0, 0, 1) else 0
	self._heavyAlpha = approach(self._heavyAlpha, targetHeavy, if wantsHeavy then 22 else 18, safeDt)

	-- Fase de WallRun sempre energetica (minimo 10 rad/s)
	if self._wallRunAlpha > 0.01 then
		local cycleRate = math.max(10, totalSpeed * 0.48)
		self._wallRunPhase += cycleRate * safeDt
	end

	if self._chargeAlpha > 0.01 then
		self._chargeBreathPhase += safeDt * 3.4
	end

	-- Inclinacao sutil para Dash / Walk
	local targetPitch = 0
	local targetRoll = 0
	if activeState == "TorsoTilt" then
		local localVel = rootPart.CFrame:VectorToObjectSpace(vel)
		if moveState == "Dash" then
			targetPitch = math.rad(math.clamp(localVel.Z * 0.45, -18, 12))
			targetRoll = math.rad(math.clamp(-localVel.X * 0.35, -14, 14))
		else
			targetPitch = math.rad(math.clamp(localVel.Z * 0.25, -7, 4))
			targetRoll = math.rad(math.clamp(-localVel.X * 0.22, -6, 6))
		end
	end
	self._tiltPitch = approach(self._tiltPitch, targetPitch, 14, safeDt)
	self._tiltRoll = approach(self._tiltRoll, targetRoll, 14, safeDt)

	-- Gerenciamento de AnimationTrack real quando disponivel no AnimationRegistry
	local registryKey = STATE_TO_REGISTRY_KEY[activeState]
	if registryKey and AnimationRegistry.HasAsset(registryKey) then
		local isRestart = (prevState ~= activeState) and ONE_SHOT_KEYS[registryKey] == true
		self:_playRegistryTrack(registryKey, isRestart)
	elseif self._activeTrackKey ~= nil then
		self:_stopActiveTrack(0.1)
	end
end

function AnimationStateMachine:_applyComboPose(joints: JointSet, hitIndex: number, t: number, attackMode: string?)
	local torso = joints.waist or joints.root
	local rootEntry = joints.root
	local neck = joints.neck
	local rShoulder = joints.rightShoulder
	local lShoulder = joints.leftShoulder
	local rElbow = joints.rightElbow
	local lElbow = joints.leftElbow
	local rHip = joints.rightHip
	local lHip = joints.leftHip
	local rKnee = joints.rightKnee
	local lKnee = joints.leftKnee

	-- Ataque Carregado (HeavyRelease): impacto devastador com arranque profundo e giro completo de tronco
	if attackMode == "HeavyRelease" then
		local wind = 0
		local strike = 0
		local recoil = 0
		if t < 0.14 then
			wind = easeInOutQuad(t / 0.14)
		elseif t < 0.36 then
			local k = easeOutCubic((t - 0.14) / 0.22)
			wind = 1 - k
			strike = k
		elseif t < 0.68 then
			strike = 1
			recoil = math.sin(((t - 0.36) / 0.32) * math.pi) * 0.14
		else
			strike = 1 - easeInOutQuad((t - 0.68) / 0.32)
		end

		local alpha = math.min(1, wind + strike)
		local yaw = math.rad(-44 * wind + (66 + 8 * recoil) * strike)
		local pitch = math.rad(14 * wind - (28 + 6 * recoil) * strike)
		local roll = math.rad(-8 * wind - 10 * strike)
		local rootOffset = Vector3.new(0, -0.34 * wind - 0.22 * strike, 0.26 * wind - (0.52 + 0.08 * recoil) * strike)

		applyTransform(torso, CFrame.Angles(pitch, yaw, roll), alpha, if joints.waist then nil else rootOffset)
		if joints.waist then
			composeTransform(rootEntry, CFrame.Angles(math.rad(-8 * strike), math.rad(14 * strike), 0), alpha, rootOffset)
		end
		applyTransform(neck, CFrame.Angles(-pitch * 0.7, -yaw * 0.82, -roll * 0.4), alpha)
		-- Punho direito dispara em linha explosiva com rotacao de ombro
		applyTransform(
			rShoulder,
			lerpRot(
				CFrame.Angles(math.rad(-48), math.rad(-32), math.rad(28)),
				CFrame.Angles(0, math.rad(24), 0) * CFrame.Angles(math.rad(106), 0, math.rad(-8)),
				strike
			),
			alpha
		)
		applyTransform(rElbow, CFrame.Angles(math.rad(108 * wind + 6 * strike), 0, 0), alpha)
		-- Braco esquerdo puxa para tras em contra-torque
		applyTransform(
			lShoulder,
			lerpRot(
				CFrame.Angles(math.rad(72), math.rad(-22), math.rad(-10)),
				CFrame.Angles(math.rad(-54), math.rad(18), math.rad(-26)),
				strike
			),
			alpha
		)
		applyTransform(lElbow, CFrame.Angles(math.rad(34 * wind + 82 * strike), 0, 0), alpha)
		-- Base marcial profunda com perna esquerda cravada a frente e direita estendida atras
		applyTransform(lHip, CFrame.Angles(math.rad(26 * wind + 44 * strike), 0, math.rad(-8 * alpha)), alpha)
		applyTransform(rHip, CFrame.Angles(math.rad(-24 * wind - 40 * strike), 0, math.rad(8 * alpha)), alpha)
		applyTransform(lKnee, CFrame.Angles(math.rad(-34 * wind - 46 * strike), 0, 0), alpha)
		applyTransform(rKnee, CFrame.Angles(math.rad(-28 * wind - 14 * strike), 0, 0), alpha)
		return
	end

	-- Taijutsu Pesado (Slot 2 / Heavy): golpes de alto peso e chutes marciais
	if attackMode == "Heavy" then
		if hitIndex == 1 or hitIndex == 2 then
			-- Heavy 1: Chute Frontal Poderoso (Mae Geri) com projecao de quadril e contra-balanco
			local chamber = 0
			local kick = 0
			if t < 0.22 then
				chamber = easeInOutQuad(t / 0.22)
			elseif t < 0.48 then
				local k = easeOutCubic((t - 0.22) / 0.26)
				chamber = 1 - k
				kick = k
			elseif t < 0.68 then
				kick = 1
			else
				kick = 1 - easeInOutQuad((t - 0.68) / 0.32)
			end

			local alpha = math.min(1, chamber + kick)
			local rootOffset = Vector3.new(0, -0.10 * chamber + 0.08 * kick, -0.26 * kick)
			local leanBack = math.rad(18 * kick - 8 * chamber)
			local yaw = math.rad(-20 * chamber + 18 * kick)

			applyTransform(rootEntry, CFrame.Angles(leanBack, yaw, math.rad(-8 * kick)), alpha, rootOffset)
			if joints.waist then
				applyTransform(joints.waist, CFrame.Angles(math.rad(12 * kick), math.rad(10 * kick), 0), alpha)
			end
			applyTransform(neck, CFrame.Angles(math.rad(-14 * kick), -yaw * 0.75, 0), alpha)
			applyTransform(
				rHip,
				lerpRot(
					CFrame.Angles(math.rad(88), 0, math.rad(8)),
					CFrame.Angles(math.rad(104), math.rad(-10), math.rad(10)),
					kick
				),
				alpha
			)
			applyTransform(rKnee, CFrame.Angles(math.rad(-102 * chamber - 6 * kick), 0, 0), alpha)
			applyTransform(lHip, CFrame.Angles(math.rad(-18 * alpha), 0, math.rad(-6 * alpha)), alpha)
			applyTransform(lKnee, CFrame.Angles(math.rad(-18 * alpha), 0, 0), alpha)
			applyTransform(rShoulder, CFrame.Angles(math.rad(-32 * kick + 38 * chamber), 0, math.rad(28 * alpha)), alpha)
			applyTransform(lShoulder, CFrame.Angles(math.rad(68 * alpha), math.rad(-24 * alpha), math.rad(-14 * alpha)), alpha)
			applyTransform(rElbow, CFrame.Angles(math.rad(88 * alpha), 0, 0), alpha)
			applyTransform(lElbow, CFrame.Angles(math.rad(96 * alpha), 0, 0), alpha)
			return
		elseif hitIndex == 3 then
			-- Heavy 2: Chute Giratorio Alto (Konoha Senpuu Pesado) com giro de 360 graus
			local spinProgress = easeInOutQuad(math.clamp(t / 0.76, 0, 1))
			local kickPeak = math.sin(math.clamp((t - 0.10) / 0.62, 0, 1) * math.pi)
			local alpha = if t < 0.76 then math.min(1, t / 0.12) else (1 - easeInOutQuad((t - 0.76) / 0.24))
			local spinYaw = -math.rad(360) * spinProgress
			local rootOffset = Vector3.new(0, 0.28 * kickPeak, -0.34 * math.sin(spinProgress * math.pi))

			applyTransform(
				rootEntry,
				CFrame.Angles(math.rad(-18 * kickPeak), spinYaw, math.rad(24 * kickPeak)),
				alpha,
				rootOffset
			)
			if joints.waist then
				applyTransform(joints.waist, CFrame.Angles(math.rad(10 * kickPeak), math.rad(-22 * kickPeak), math.rad(10 * kickPeak)), alpha)
			end
			applyTransform(neck, CFrame.Angles(0, math.rad(22 * kickPeak), 0), alpha)
			applyTransform(rHip, CFrame.Angles(math.rad(102 * kickPeak), math.rad(-18 * kickPeak), math.rad(34 * kickPeak)), alpha)
			applyTransform(rKnee, CFrame.Angles(math.rad(-14 * kickPeak), 0, 0), alpha)
			applyTransform(lHip, CFrame.Angles(math.rad(-22 * kickPeak), 0, math.rad(-12 * kickPeak)), alpha)
			applyTransform(lKnee, CFrame.Angles(math.rad(-28 * kickPeak), 0, 0), alpha)
			applyTransform(rShoulder, CFrame.Angles(math.rad(48 * alpha), math.rad(20 * alpha), math.rad(32 * alpha)), alpha)
			applyTransform(lShoulder, CFrame.Angles(math.rad(54 * alpha), math.rad(-24 * alpha), math.rad(-28 * alpha)), alpha)
			applyTransform(rElbow, CFrame.Angles(math.rad(88 * alpha), 0, 0), alpha)
			applyTransform(lElbow, CFrame.Angles(math.rad(92 * alpha), 0, 0), alpha)
			return
		else
			-- Heavy 3 (Finisher Pesado): Chute Machadada / Esmagamento Descendente (Kakato Otoshi)
			local rise = 0
			local slam = 0
			if t < 0.30 then
				rise = easeOutCubic(t / 0.30)
			elseif t < 0.56 then
				local k = easeOutCubic((t - 0.30) / 0.26)
				rise = 1 - k
				slam = k
			elseif t < 0.74 then
				slam = 1
			else
				slam = 1 - easeInOutQuad((t - 0.74) / 0.26)
			end

			local alpha = math.min(1, rise + slam)
			local rootOffset = Vector3.new(0, 0.32 * rise - 0.28 * slam, -0.14 * rise - 0.42 * slam)
			applyTransform(rootEntry, CFrame.Angles(math.rad(16 * rise - 26 * slam), math.rad(-16 * rise + 12 * slam), 0), alpha, rootOffset)
			if joints.waist then
				applyTransform(joints.waist, CFrame.Angles(math.rad(12 * rise - 18 * slam), 0, 0), alpha)
			end
			applyTransform(neck, CFrame.Angles(math.rad(-10 * rise + 20 * slam), 0, 0), alpha)
			applyTransform(
				rHip,
				lerpRot(
					CFrame.Angles(math.rad(128), 0, math.rad(12)),
					CFrame.Angles(math.rad(36), 0, math.rad(6)),
					slam
				),
				alpha
			)
			applyTransform(rKnee, CFrame.Angles(math.rad(-16 * rise - 24 * slam), 0, 0), alpha)
			applyTransform(lHip, CFrame.Angles(math.rad(-14 * rise - 32 * slam), 0, 0), alpha)
			applyTransform(lKnee, CFrame.Angles(math.rad(-18 * rise - 38 * slam), 0, 0), alpha)
			applyTransform(
				rShoulder,
				lerpRot(CFrame.Angles(math.rad(122), 0, math.rad(24)), CFrame.Angles(math.rad(-34), 0, math.rad(22)), slam),
				alpha
			)
			applyTransform(
				lShoulder,
				lerpRot(CFrame.Angles(math.rad(96), 0, math.rad(-22)), CFrame.Angles(math.rad(-28), 0, math.rad(-20)), slam),
				alpha
			)
			applyTransform(rElbow, CFrame.Angles(math.rad(38 * alpha), 0, 0), alpha)
			applyTransform(lElbow, CFrame.Angles(math.rad(46 * alpha), 0, 0), alpha)
			return
		end
	end

	-- Taijutsu Leve (Slot 1 / Light): combo fluido de 4 golpes marciais estilo Konoha
	if hitIndex == 1 then
		-- Hit 1: Jab direito relampago com passo marcial e guarda esquerda alta
		local wind = 0
		local strike = 0
		if t < 0.14 then
			wind = easeInOutQuad(t / 0.14)
		elseif t < 0.42 then
			local k = easeOutCubic((t - 0.14) / 0.28)
			wind = 1 - k
			strike = k
		elseif t < 0.58 then
			strike = 1
		else
			strike = 1 - easeInOutQuad((t - 0.58) / 0.42)
		end

		local alpha = math.min(1, wind + strike)
		local yaw = math.rad(-24 * wind + 44 * strike)
		local pitch = math.rad(6 * wind - 18 * strike)
		local rootOffset = Vector3.new(0, -0.10 * wind - 0.12 * strike, 0.08 * wind - 0.30 * strike)

		applyTransform(torso, CFrame.Angles(pitch, yaw, math.rad(-6 * strike)), alpha, if joints.waist then nil else rootOffset)
		if joints.waist then
			composeTransform(rootEntry, CFrame.Angles(0, math.rad(10 * strike), 0), alpha, rootOffset)
		end
		applyTransform(neck, CFrame.Angles(-pitch * 0.7, -yaw * 0.82, 0), alpha)
		applyTransform(
			rShoulder,
			lerpRot(
				CFrame.Angles(math.rad(-22), math.rad(-22), math.rad(18)),
				CFrame.Angles(0, math.rad(22), 0) * CFrame.Angles(math.rad(98), 0, math.rad(-6)),
				strike
			),
			alpha
		)
		applyTransform(
			lShoulder,
			CFrame.Angles(0, math.rad(-34), 0) * CFrame.Angles(math.rad(68), 0, math.rad(12)),
			alpha
		)
		applyTransform(rElbow, CFrame.Angles(math.rad(106 * wind + 6 * strike), 0, 0), alpha)
		applyTransform(lElbow, CFrame.Angles(math.rad(110), 0, 0), alpha)
		applyTransform(lHip, CFrame.Angles(math.rad(14 * wind + 28 * strike), 0, math.rad(-6 * alpha)), alpha)
		applyTransform(rHip, CFrame.Angles(math.rad(-16 * wind - 26 * strike), 0, math.rad(6 * alpha)), alpha)
		applyTransform(lKnee, CFrame.Angles(math.rad(-16 * wind - 28 * strike), 0, 0), alpha)
		applyTransform(rKnee, CFrame.Angles(math.rad(-18 * wind - 14 * strike), 0, 0), alpha)
	elseif hitIndex == 2 then
		-- Hit 2: Cruzado/Gancho esquerdo amplo com torcao explosiva de quadril
		local wind = 0
		local strike = 0
		if t < 0.16 then
			wind = easeInOutQuad(t / 0.16)
		elseif t < 0.46 then
			local k = easeOutCubic((t - 0.16) / 0.30)
			wind = 1 - k
			strike = k
		elseif t < 0.62 then
			strike = 1
		else
			strike = 1 - easeInOutQuad((t - 0.62) / 0.38)
		end

		local alpha = math.min(1, wind + strike)
		local yaw = math.rad(30 * wind - 52 * strike)
		local pitch = math.rad(8 * wind - 20 * strike)
		local rootOffset = Vector3.new(0, -0.12 * wind - 0.14 * strike, 0.08 * wind - 0.34 * strike)

		applyTransform(torso, CFrame.Angles(pitch, yaw, math.rad(8 * strike)), alpha, if joints.waist then nil else rootOffset)
		if joints.waist then
			composeTransform(rootEntry, CFrame.Angles(0, math.rad(-14 * strike), 0), alpha, rootOffset)
		end
		applyTransform(neck, CFrame.Angles(-pitch * 0.7, -yaw * 0.82, 0), alpha)
		applyTransform(
			lShoulder,
			lerpRot(
				CFrame.Angles(math.rad(-26), math.rad(24), math.rad(-26)),
				CFrame.Angles(0, math.rad(-44), 0) * CFrame.Angles(math.rad(96), 0, math.rad(-16)),
				strike
			),
			alpha
		)
		applyTransform(
			rShoulder,
			lerpRot(
				CFrame.Angles(math.rad(68), math.rad(26), math.rad(-8)),
				CFrame.Angles(math.rad(-24), math.rad(18), math.rad(16)),
				strike
			),
			alpha
		)
		applyTransform(lElbow, CFrame.Angles(math.rad(96 * wind + 38 * strike), 0, 0), alpha)
		applyTransform(rElbow, CFrame.Angles(math.rad(98), 0, 0), alpha)
		applyTransform(rHip, CFrame.Angles(math.rad(14 * wind + 30 * strike), 0, math.rad(6 * alpha)), alpha)
		applyTransform(lHip, CFrame.Angles(math.rad(-16 * wind - 28 * strike), 0, math.rad(-6 * alpha)), alpha)
		applyTransform(rKnee, CFrame.Angles(math.rad(-16 * wind - 30 * strike), 0, 0), alpha)
		applyTransform(lKnee, CFrame.Angles(math.rad(-18 * wind - 14 * strike), 0, 0), alpha)
	elseif hitIndex == 3 then
		-- Hit 3: Chute Giratorio Konoha Senpuu (giro fluido de 360 graus com perna estendida)
		local spinProgress = easeInOutQuad(math.clamp(t / 0.74, 0, 1))
		local kickPeak = math.sin(math.clamp((t - 0.08) / 0.62, 0, 1) * math.pi)
		local alpha = if t < 0.74 then math.min(1, t / 0.10) else (1 - easeInOutQuad((t - 0.74) / 0.26))
		local spinYaw = -math.rad(360) * spinProgress
		local rootOffset = Vector3.new(0, 0.22 * kickPeak, -0.26 * math.sin(spinProgress * math.pi))

		applyTransform(
			rootEntry,
			CFrame.Angles(math.rad(-14 * kickPeak), spinYaw, math.rad(20 * kickPeak)),
			alpha,
			rootOffset
		)
		if joints.waist then
			applyTransform(joints.waist, CFrame.Angles(math.rad(8 * kickPeak), math.rad(-18 * kickPeak), math.rad(8 * kickPeak)), alpha)
		end
		applyTransform(neck, CFrame.Angles(0, math.rad(18 * kickPeak), 0), alpha)
		applyTransform(
			rHip,
			CFrame.Angles(math.rad(96 * kickPeak), math.rad(-18 * kickPeak), math.rad(28 * kickPeak)),
			alpha
		)
		applyTransform(rKnee, CFrame.Angles(math.rad(-12 * kickPeak), 0, 0), alpha)
		applyTransform(lHip, CFrame.Angles(math.rad(-18 * kickPeak), 0, math.rad(-10 * kickPeak)), alpha)
		applyTransform(lKnee, CFrame.Angles(math.rad(-22 * kickPeak), 0, 0), alpha)
		applyTransform(rShoulder, CFrame.Angles(math.rad(46 * alpha), math.rad(18 * alpha), math.rad(28 * alpha)), alpha)
		applyTransform(lShoulder, CFrame.Angles(math.rad(56 * alpha), math.rad(-22 * alpha), math.rad(-24 * alpha)), alpha)
		applyTransform(rElbow, CFrame.Angles(math.rad(86 * alpha), 0, 0), alpha)
		applyTransform(lElbow, CFrame.Angles(math.rad(88 * alpha), 0, 0), alpha)
	else
		-- Hit 4 (Finisher Leve): Gancho Ascendente / Palmada Explosiva com salto curto e extensao total
		local wind = 0
		local strike = 0
		if t < 0.20 then
			wind = easeInOutQuad(t / 0.20)
		elseif t < 0.44 then
			local k = easeOutCubic((t - 0.20) / 0.24)
			wind = 1 - k
			strike = k
		elseif t < 0.70 then
			strike = 1
		else
			strike = 1 - easeInOutQuad((t - 0.70) / 0.30)
		end

		local alpha = math.min(1, wind + strike)
		local rootOffset = Vector3.new(0, -0.34 * wind + 0.16 * strike, 0.20 * wind - 0.46 * strike)
		local yaw = math.rad(-36 * wind + 46 * strike)
		local pitch = math.rad(18 * wind - 22 * strike)

		applyTransform(torso, CFrame.Angles(pitch, yaw, math.rad(-10 * strike)), alpha, if joints.waist then nil else rootOffset)
		if joints.waist then
			composeTransform(rootEntry, CFrame.Angles(math.rad(-6 * strike), math.rad(12 * strike), 0), alpha, rootOffset)
		end
		applyTransform(neck, CFrame.Angles(-pitch * 0.65, -yaw * 0.8, 0), alpha)
		-- Braco direito varre de baixo para cima em gancho ascendente
		applyTransform(
			rShoulder,
			lerpRot(
				CFrame.Angles(math.rad(-52), math.rad(-26), math.rad(22)),
				CFrame.Angles(0, math.rad(24), 0) * CFrame.Angles(math.rad(124), 0, math.rad(-10)),
				strike
			),
			alpha
		)
		applyTransform(rElbow, CFrame.Angles(math.rad(96 * wind + 26 * strike), 0, 0), alpha)
		-- Braco esquerdo acompanha em contra-peso para tras
		applyTransform(
			lShoulder,
			lerpRot(
				CFrame.Angles(math.rad(62), math.rad(-22), math.rad(-12)),
				CFrame.Angles(math.rad(-44), math.rad(18), math.rad(-22)),
				strike
			),
			alpha
		)
		applyTransform(lElbow, CFrame.Angles(math.rad(62 * wind + 74 * strike), 0, 0), alpha)
		applyTransform(rHip, CFrame.Angles(math.rad(-24 * wind + 48 * strike), 0, math.rad(6 * alpha)), alpha)
		applyTransform(lHip, CFrame.Angles(math.rad(22 * wind - 38 * strike), 0, math.rad(-6 * alpha)), alpha)
		applyTransform(rKnee, CFrame.Angles(math.rad(-38 * wind - 36 * strike), 0, 0), alpha)
		applyTransform(lKnee, CFrame.Angles(math.rad(-30 * wind - 16 * strike), 0, 0), alpha)
	end
end

function AnimationStateMachine:_applyHeavyChargePose(joints: JointSet, alpha: number)
	local torso = joints.waist or joints.root
	local charge = math.clamp(alpha, 0, 1)
	local tension = if charge > 0.45 then math.sin(self._now * 56) * 0.028 * charge else 0
	local pulse = math.sin(self._now * 10) * 0.02 * charge
	local rootOffset = Vector3.new(tension, -0.36 * charge + pulse, 0.16 * charge)
	local yaw = math.rad(-48 * charge)
	local pitch = math.rad(-20 * charge)
	local roll = math.rad(-8 * charge)

	applyTransform(torso, CFrame.Angles(pitch, yaw, roll), charge, if joints.waist then nil else rootOffset)
	if joints.waist then
		composeTransform(joints.root, CFrame.Angles(0, math.rad(-12 * charge), 0), charge, rootOffset)
	end
	applyTransform(joints.neck, CFrame.Angles(math.rad(18 * charge), -yaw * 0.88, math.rad(6 * charge)), charge)
	-- Punho direito armado rente ao quadril/costela acumulando forca
	applyTransform(
		joints.rightShoulder,
		CFrame.Angles(math.rad(-38 - 10 * charge), math.rad(-28), math.rad(28)),
		charge
	)
	applyTransform(joints.rightElbow, CFrame.Angles(math.rad(114), 0, 0), charge)
	-- Braco esquerdo estendido a frente em guarda/mira
	applyTransform(
		joints.leftShoulder,
		CFrame.Angles(0, math.rad(-28), 0) * CFrame.Angles(math.rad(82), 0, math.rad(-8)),
		charge
	)
	applyTransform(joints.leftElbow, CFrame.Angles(math.rad(24), 0, 0), charge)
	-- Base marcial bem aberta e baixa
	applyTransform(joints.leftHip, CFrame.Angles(math.rad(42), 0, math.rad(-10)), charge)
	applyTransform(joints.rightHip, CFrame.Angles(math.rad(-34), 0, math.rad(10)), charge)
	applyTransform(joints.leftKnee, CFrame.Angles(math.rad(-46), 0, 0), charge)
	applyTransform(joints.rightKnee, CFrame.Angles(math.rad(-38), 0, 0), charge)
end

function AnimationStateMachine:_applyShurikenThrowPose(joints: JointSet, t: number)
	local torso = joints.waist or joints.root
	local rootEntry = joints.root
	local wind = 0
	local flick = 0
	if t < 0.24 then
		wind = easeInOutQuad(t / 0.24)
	elseif t < 0.50 then
		local k = easeOutCubic((t - 0.24) / 0.26)
		wind = 1 - k
		flick = k
	elseif t < 0.64 then
		flick = 1
	else
		flick = 1 - easeInOutQuad((t - 0.64) / 0.36)
	end

	local alpha = math.min(1, wind + flick)
	local yaw = math.rad(-44 * wind + 52 * flick)
	local pitch = math.rad(8 * wind - 22 * flick)
	local roll = math.rad(-8 * wind + 6 * flick)
	local rootOffset = Vector3.new(0, -0.14 * wind - 0.10 * flick, 0.10 * wind - 0.24 * flick)

	applyTransform(torso, CFrame.Angles(pitch, yaw, roll), alpha, if joints.waist then nil else rootOffset)
	if joints.waist then
		composeTransform(rootEntry, CFrame.Angles(0, math.rad(-10 * wind + 12 * flick), 0), alpha, rootOffset)
	end
	applyTransform(joints.neck, CFrame.Angles(-pitch * 0.72, -yaw * 0.85, -roll * 0.4), alpha)
	-- Braco direito arma aberto/alto e chicoteia em arco horizontal/diagonal de lancamento ninja
	applyTransform(
		joints.rightShoulder,
		lerpRot(
			CFrame.Angles(math.rad(-34), math.rad(-32), math.rad(56)),
			CFrame.Angles(0, math.rad(46), 0) * CFrame.Angles(math.rad(96), 0, math.rad(-12)),
			flick
		),
		alpha
	)
	applyTransform(joints.rightElbow, CFrame.Angles(math.rad(88 * wind + 8 * flick), 0, 0), alpha)
	-- Braco esquerdo aponta na preparacao e recua em contra-equilibrio no arremesso
	applyTransform(
		joints.leftShoulder,
		lerpRot(
			CFrame.Angles(math.rad(76), math.rad(-26), math.rad(-10)),
			CFrame.Angles(math.rad(-38), math.rad(16), math.rad(-24)),
			flick
		),
		alpha
	)
	applyTransform(joints.leftElbow, CFrame.Angles(math.rad(22 * wind + 68 * flick), 0, 0), alpha)
	-- Base agil com passo a frente no lancamento
	local legAlpha = alpha * math.clamp(1 - self._moveSpeed / 18, 0.25, 1)
	applyTransform(joints.leftHip, CFrame.Angles(math.rad(18 * wind + 26 * flick), 0, math.rad(-6 * alpha)), legAlpha)
	applyTransform(joints.rightHip, CFrame.Angles(math.rad(-16 * wind - 24 * flick), 0, math.rad(6 * alpha)), legAlpha)
	applyTransform(joints.leftKnee, CFrame.Angles(math.rad(-22 * wind - 26 * flick), 0, 0), legAlpha)
	applyTransform(joints.rightKnee, CFrame.Angles(math.rad(-18 * wind - 14 * flick), 0, 0), legAlpha)
end

function AnimationStateMachine:_applyGuardPose(joints: JointSet, alpha: number)
	local torso = joints.waist or joints.root
	local rootOffset = Vector3.new(0, -0.18 * alpha, 0)

	applyTransform(torso, CFrame.Angles(math.rad(-14), math.rad(14), 0), alpha, if joints.waist then nil else rootOffset)
	if joints.waist then
		composeTransform(joints.root, IDENTITY, alpha, rootOffset)
	end
	applyTransform(joints.neck, CFrame.Angles(math.rad(8), math.rad(-14), 0), alpha)

	-- Bracos erguidos cruzando/protegendo rosto e peito
	applyTransform(
		joints.rightShoulder,
		CFrame.Angles(0, math.rad(36), 0) * CFrame.Angles(math.rad(78), 0, math.rad(-10)),
		alpha
	)
	applyTransform(joints.rightElbow, CFrame.Angles(math.rad(96), 0, 0), alpha)
	applyTransform(
		joints.leftShoulder,
		CFrame.Angles(0, math.rad(-32), 0) * CFrame.Angles(math.rad(86), 0, math.rad(10)),
		alpha
	)
	applyTransform(joints.leftElbow, CFrame.Angles(math.rad(92), 0, 0), alpha)

	-- Base solida quando parado/lento; libera pernas para o Animator se estiver andando em guarda
	local legAlpha = alpha * math.clamp(1 - self._moveSpeed / 8, 0, 1)
	if legAlpha > 0.01 then
		applyTransform(joints.rightHip, CFrame.Angles(math.rad(18), 0, math.rad(6)), legAlpha)
		applyTransform(joints.leftHip, CFrame.Angles(math.rad(-20), 0, math.rad(-6)), legAlpha)
		applyTransform(joints.rightKnee, CFrame.Angles(math.rad(-24), 0, 0), legAlpha)
		applyTransform(joints.leftKnee, CFrame.Angles(math.rad(-20), 0, 0), legAlpha)
	end
end

function AnimationStateMachine:_applyHandSealsPose(joints: JointSet, progress: number, count: number)
	local scaled = math.clamp(progress, 0, 1) * math.max(1, count)
	local idxA = (math.floor(scaled) % #SEAL_POSES) + 1
	local idxB = ((math.floor(scaled) + 1) % #SEAL_POSES) + 1
	local localT = scaled - math.floor(scaled)
	local eased = easeInOutQuad(math.clamp(localT * 1.45, 0, 1))

	local pose = lerpSealPose(SEAL_POSES[idxA], SEAL_POSES[idxB], eased)
	local torso = joints.waist or joints.root

	-- Fade suave apenas nos primeiros/ultimos instantes sem perder nitidez dos selos
	local alpha = 1
	if progress < 0.08 then
		alpha = progress / 0.08
	elseif progress > 0.92 and self._manualSealActive then
		alpha = (1 - progress) / 0.08
	end

	applyTransform(torso, pose.waist, alpha)
	applyTransform(joints.neck, pose.neck, alpha)
	applyTransform(joints.rightShoulder, pose.rShoulder, alpha)
	applyTransform(joints.leftShoulder, pose.lShoulder, alpha)
	applyTransform(joints.rightElbow, pose.rElbow, alpha)
	applyTransform(joints.leftElbow, pose.lElbow, alpha)
end

function AnimationStateMachine:_applyChargeChakraPose(joints: JointSet, alpha: number)
	local breath = math.sin(self._chargeBreathPhase)
	local base = SEAL_POSES[3]
	local torso = joints.waist or joints.root
	local rootOffset = Vector3.new(0, (-0.12 + breath * 0.025) * alpha, 0)

	applyTransform(
		torso,
		base.waist * CFrame.Angles(math.rad(breath * 2.2), 0, 0),
		alpha,
		if joints.waist then nil else rootOffset
	)
	if joints.waist then
		composeTransform(joints.root, IDENTITY, alpha, rootOffset)
	end
	applyTransform(joints.neck, base.neck * CFrame.Angles(math.rad(-breath * 1.5), 0, 0), alpha)
	applyTransform(joints.rightShoulder, base.rShoulder * CFrame.Angles(math.rad(breath * 2.5), 0, 0), alpha)
	applyTransform(joints.leftShoulder, base.lShoulder * CFrame.Angles(math.rad(breath * 2.5), 0, 0), alpha)
	applyTransform(joints.rightElbow, base.rElbow, alpha)
	applyTransform(joints.leftElbow, base.lElbow, alpha)

	local legAlpha = alpha * math.clamp(1 - self._moveSpeed / 5, 0, 1)
	if legAlpha > 0.01 then
		applyTransform(joints.rightHip, CFrame.Angles(math.rad(14), 0, math.rad(7)), legAlpha)
		applyTransform(joints.leftHip, CFrame.Angles(math.rad(-14), 0, math.rad(-7)), legAlpha)
		applyTransform(joints.rightKnee, CFrame.Angles(math.rad(-20), 0, 0), legAlpha)
		applyTransform(joints.leftKnee, CFrame.Angles(math.rad(-20), 0, 0), legAlpha)
	end
end

function AnimationStateMachine:_applyWallRunPose(joints: JointSet, alpha: number)
	local phase = self._wallRunPhase
	local s = math.sin(phase)
	local c = math.cos(phase)
	local absS = math.abs(s)

	local torso = joints.waist or joints.root
	local rootBounce = Vector3.new(0, absS * 0.16 * alpha, 0)

	-- Tronco inclinado fortemente (-24°) para a parede + twist atletico
	local torsoRot = CFrame.Angles(math.rad(-24 - absS * 4), math.rad(s * 14), math.rad(-c * 4))
	applyTransform(torso, torsoRot, alpha, if joints.waist then nil else rootBounce)
	if joints.waist then
		composeTransform(joints.root, IDENTITY, alpha, rootBounce)
	end
	applyTransform(joints.neck, CFrame.Angles(math.rad(22), math.rad(-s * 10), 0), alpha)

	-- Pernas: ciclo bem amplo (±58° nos quadris + flexao forte de joelhos -20°..-75°)
	local rLegPitch = math.rad(8 + s * 58)
	local lLegPitch = math.rad(8 - s * 58)
	local rKneeBend = math.rad(math.clamp(-20 - math.max(0, -s) * 52 - math.max(0, c) * 18, -75, -20))
	local lKneeBend = math.rad(math.clamp(-20 - math.max(0, s) * 52 - math.max(0, -c) * 18, -75, -20))

	applyTransform(joints.rightHip, CFrame.Angles(rLegPitch, 0, math.rad(5)), alpha)
	applyTransform(joints.leftHip, CFrame.Angles(lLegPitch, 0, math.rad(-5)), alpha)
	applyTransform(joints.rightKnee, CFrame.Angles(rKneeBend, 0, 0), alpha)
	applyTransform(joints.leftKnee, CFrame.Angles(lKneeBend, 0, 0), alpha)

	-- Bracos: ciclo vigoroso oposto as pernas (±62° nos ombros + cotovelos dobrados ~80°)
	local rArmPitch = math.rad(2 - s * 62)
	local lArmPitch = math.rad(2 + s * 62)
	local rElbowBend = math.rad(80 + math.max(0, -s) * 16)
	local lElbowBend = math.rad(80 + math.max(0, s) * 16)

	applyTransform(joints.rightShoulder, CFrame.Angles(rArmPitch, 0, math.rad(12)), alpha)
	applyTransform(joints.leftShoulder, CFrame.Angles(lArmPitch, 0, math.rad(-12)), alpha)
	applyTransform(joints.rightElbow, CFrame.Angles(rElbowBend, 0, 0), alpha)
	applyTransform(joints.leftElbow, CFrame.Angles(lElbowBend, 0, 0), alpha)
end

function AnimationStateMachine:_applyJumpChargePose(joints: JointSet, alpha: number)
	local torso = joints.waist or joints.root
	local rootOffset = Vector3.new(0, -0.62, 0)

	applyTransform(torso, CFrame.Angles(math.rad(-24), 0, 0), alpha, if joints.waist then nil else rootOffset)
	if joints.waist then
		composeTransform(joints.root, IDENTITY, alpha, rootOffset)
	end
	applyTransform(joints.neck, CFrame.Angles(math.rad(18), 0, 0), alpha)

	applyTransform(joints.rightHip, CFrame.Angles(math.rad(44), 0, math.rad(6)), alpha)
	applyTransform(joints.leftHip, CFrame.Angles(math.rad(44), 0, math.rad(-6)), alpha)
	applyTransform(joints.rightKnee, CFrame.Angles(math.rad(-62), 0, 0), alpha)
	applyTransform(joints.leftKnee, CFrame.Angles(math.rad(-62), 0, 0), alpha)

	applyTransform(joints.rightShoulder, CFrame.Angles(math.rad(-55), math.rad(-8), math.rad(12)), alpha)
	applyTransform(joints.leftShoulder, CFrame.Angles(math.rad(-55), math.rad(8), math.rad(-12)), alpha)
	applyTransform(joints.rightElbow, CFrame.Angles(math.rad(22), 0, 0), alpha)
	applyTransform(joints.leftElbow, CFrame.Angles(math.rad(22), 0, 0), alpha)
end

function AnimationStateMachine:_applyChakraJumpPose(joints: JointSet, alpha: number)
	local torso = joints.waist or joints.root

	applyTransform(torso, CFrame.Angles(math.rad(-18), 0, 0), alpha)
	applyTransform(joints.neck, CFrame.Angles(math.rad(14), 0, 0), alpha)

	-- Perna direita bem flexionada a frente; perna esquerda estendida para tras
	applyTransform(joints.rightHip, CFrame.Angles(math.rad(58), 0, math.rad(5)), alpha)
	applyTransform(joints.rightKnee, CFrame.Angles(math.rad(-75), 0, 0), alpha)
	applyTransform(joints.leftHip, CFrame.Angles(math.rad(-28), 0, math.rad(-5)), alpha)
	applyTransform(joints.leftKnee, CFrame.Angles(math.rad(-18), 0, 0), alpha)

	-- Braco esquerdo estendido para tras; braco direito em equilibrio a frente
	applyTransform(joints.leftShoulder, CFrame.Angles(math.rad(-62), math.rad(8), math.rad(-12)), alpha)
	applyTransform(joints.leftElbow, CFrame.Angles(math.rad(12), 0, 0), alpha)
	applyTransform(joints.rightShoulder, CFrame.Angles(math.rad(38), math.rad(-10), math.rad(10)), alpha)
	applyTransform(joints.rightElbow, CFrame.Angles(math.rad(55), 0, 0), alpha)
end

function AnimationStateMachine:_applySlidePose(joints: JointSet, alpha: number)
	local rootOffset = Vector3.new(0, -1.05 * alpha, 0)
	if joints.waist then
		composeTransform(joints.root, CFrame.Angles(math.rad(28), math.rad(-14), 0), alpha, rootOffset)
		applyTransform(joints.waist, CFrame.Angles(math.rad(14), math.rad(8), math.rad(-6)), alpha)
	else
		applyTransform(joints.root, CFrame.Angles(math.rad(36), math.rad(-12), 0), alpha, rootOffset)
	end
	applyTransform(joints.neck, CFrame.Angles(math.rad(-34), math.rad(10), 0), alpha)

	-- Perna direita estendida a frente, esquerda recolhida sob o quadril
	local frontLegPitch = if joints.rigType == Enum.HumanoidRigType.R15 then math.rad(68) else math.rad(56)
	applyTransform(joints.rightHip, CFrame.Angles(frontLegPitch, 0, math.rad(6)), alpha)
	applyTransform(joints.rightKnee, CFrame.Angles(math.rad(-8), 0, 0), alpha)
	applyTransform(joints.leftHip, CFrame.Angles(math.rad(18), math.rad(-10), math.rad(-14)), alpha)
	applyTransform(joints.leftKnee, CFrame.Angles(math.rad(-108), 0, 0), alpha)

	-- Braco direito apoiado atras em equilibrio; esquerdo aberto a frente
	applyTransform(joints.rightShoulder, CFrame.Angles(math.rad(-48), math.rad(-10), math.rad(26)), alpha)
	applyTransform(joints.rightElbow, CFrame.Angles(math.rad(18), 0, 0), alpha)
	applyTransform(joints.leftShoulder, CFrame.Angles(math.rad(36), math.rad(16), math.rad(-38)), alpha)
	applyTransform(joints.leftElbow, CFrame.Angles(math.rad(46), 0, 0), alpha)
end

function AnimationStateMachine:_applyNarutoRunPose(joints: JointSet, alpha: number)
	-- NAO sobrescreve pernas em R15 para manter a corrida nativa do Roblox!
	local torsoPitch = if joints.rigType == Enum.HumanoidRigType.R15 then math.rad(-38) else math.rad(-32)
	local torso = joints.waist or joints.root
	applyTransform(torso, CFrame.Angles(torsoPitch, 0, 0), alpha)
	applyTransform(joints.neck, CFrame.Angles(math.rad(34), 0, 0), alpha)

	local armSway = math.sin(self._now * 16) * math.rad(3.5)
	applyTransform(
		joints.rightShoulder,
		CFrame.Angles(math.rad(-88) + armSway, math.rad(-10), math.rad(16)),
		alpha
	)
	applyTransform(
		joints.leftShoulder,
		CFrame.Angles(math.rad(-88) - armSway, math.rad(10), math.rad(-16)),
		alpha
	)
	applyTransform(joints.rightElbow, CFrame.Angles(math.rad(6), 0, 0), alpha)
	applyTransform(joints.leftElbow, CFrame.Angles(math.rad(6), 0, 0), alpha)

	-- Em R6 as pernas sao filhas do Torso: compensamos a inclinacao sem apagar o ciclo nativo
	if joints.rigType == Enum.HumanoidRigType.R6 then
		local legComp = CFrame.Angles(-torsoPitch, 0, 0)
		composeTransform(joints.rightHip, legComp, alpha)
		composeTransform(joints.leftHip, legComp, alpha)
	end
end

function AnimationStateMachine:ApplyStepped()
	if self._destroyed then
		return
	end
	if not self:_ensureRigReady() then
		return
	end
	local joints = self._joints
	if not joints then
		return
	end

	local activeState = self._activeState
	local state = self._latestState
	local now = self._now

	-- Se houver AnimationTrack real tocando para o estado ativo, nao sobrepomos com procedural
	local registryKey = STATE_TO_REGISTRY_KEY[activeState]
	if registryKey and AnimationRegistry.HasAsset(registryKey) and self._activeTrackKey == registryKey then
		return
	end

	-- Ordem de prioridade estrita
	if activeState == "Combo1" or activeState == "Combo2" or activeState == "Combo3" or activeState == "Combo4" then
		local hitIndex = math.clamp(math.floor(state.activeAttackHitIndex or 1), 1, 4)
		local duration = math.max(0.05, state.activeAttackDuration or 0.28)
		local elapsed = if self._frozenAttackElapsed ~= nil
			then self._frozenAttackElapsed
			else sampleElapsed(state.activeAttackStart, now, now)
		local t = math.clamp(elapsed / duration, 0, 1)
		self:_applyComboPose(joints, hitIndex, t, state.activeAttackMode)
		return
	end

	if activeState == "HeavyCharge" or self._heavyAlpha > 0.01 then
		self:_applyHeavyChargePose(joints, self._heavyAlpha)
		return
	end

	if activeState == "ShurikenThrow" then
		local duration = math.max(0.05, state.shurikenAnimDuration or 0.24)
		local elapsed = sampleElapsed(state.shurikenAnimStart, now, now)
		local t = math.clamp(elapsed / duration, 0, 1)
		self:_applyShurikenThrowPose(joints, t)
		return
	end

	if activeState == "Guard" or self._guardAlpha > 0.01 then
		self:_applyGuardPose(joints, self._guardAlpha)
		return
	end

	if activeState == "HandSeals" then
		local progress = 0
		local count = DEFAULT_HAND_SEAL_COUNT
		if self._manualSealActive then
			progress = math.clamp((now - self._manualSealStart) / self._manualSealDuration, 0, 1)
			count = self._manualSealCount
		else
			local elapsed = sampleElapsed(state.chargeChakraStart, self._chargeLocalStart, now)
			progress = math.clamp(elapsed / DEFAULT_HAND_SEAL_DURATION, 0, 1)
		end
		self:_applyHandSealsPose(joints, progress, count)
		return
	end

	if activeState == "ChargeChakra" or self._chargeAlpha > 0.01 then
		self:_applyChargeChakraPose(joints, self._chargeAlpha)
		return
	end

	if activeState == "WallRun" or self._wallRunAlpha > 0.01 then
		self:_applyWallRunPose(joints, self._wallRunAlpha)
		return
	end

	if activeState == "JumpCharge" or self._jumpChargeAlpha > 0.01 then
		self:_applyJumpChargePose(joints, self._jumpChargeAlpha)
		return
	end

	if activeState == "Slide" or self._slideAlpha > 0.01 then
		self:_applySlidePose(joints, self._slideAlpha)
		return
	end

	if activeState == "ChakraJump" or self._chakraJumpAlpha > 0.01 then
		self:_applyChakraJumpPose(joints, self._chakraJumpAlpha)
		return
	end

	if activeState == "NarutoRun" or self._narutoAlpha > 0.01 then
		self:_applyNarutoRunPose(joints, self._narutoAlpha)
		return
	end

	if math.abs(self._tiltPitch) > 0.004 or math.abs(self._tiltRoll) > 0.004 then
		composeTransform(joints.root, CFrame.Angles(self._tiltPitch, 0, self._tiltRoll), 1)
		return
	end

	-- Idle / Walk: delega totalmente ao Animator padrao (nao sobrescreve Transform)
end

function AnimationStateMachine:Step(dt: number, state: AnimationState)
	self:Update(dt, state)
	self:ApplyStepped()
end

function AnimationStateMachine:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true

	for _, conn in self._connections do
		conn:Disconnect()
	end
	table.clear(self._connections)

	self:_clearTracks()
	self._joints = nil
	self._debugInfo = "None|None|0"
	self._humanoid = nil
	self._rootPart = nil
	self._animator = nil
	table.clear(self._latestState)
end

return AnimationStateMachine
