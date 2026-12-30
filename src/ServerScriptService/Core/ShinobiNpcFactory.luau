--!strict
-- ShinobiNpcFactory.luau
-- Construtor unificado de NPCs Shinobi (inimigos do mundo aberto & Bosses de Endgame):
-- Rig R6 articulado com Motor6D, visuais temáticos por arquétipo e kit completo de combate
-- (Ataque Rápido, Ataque Forte, Arremesso de Shuriken, Defesa e Jutsus reais com VFX).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local CombatConfig = require(ReplicatedStorage:WaitForChild("CombatConfig"))
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local JutsuConfig = require(SharedFolder:WaitForChild("JutsuConfig"))
local BossAndEnemyConfig = require(SharedFolder:WaitForChild("BossAndEnemyConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local CombatBridge = require(CoreFolder:WaitForChild("CombatBridge"))
local ShinobiNpcVisuals = require(CoreFolder:WaitForChild("ShinobiNpcVisuals"))

local combatVFXRemote = RemotesRegistry.GetOrCreateRemoteEvent(CombatConfig.CombatVFXRemoteName)
local jutsuVFXRemote = RemotesRegistry.GetOrCreateRemoteEvent(JutsuConfig.JutsuVFXRemoteName)

export type NpcArchetype =
	"Bandido"
	| "Batedor"
	| "Cacador"
	| "Mercenario"
	| "Nukenin"
	| "MonstroBesta"
	| "GolemPedra"
	| "MarioneteSuna"
	| "Lojista"
	| "Viajante"
	| "Mestre"
	| "BossSannin"
	| "BossSeisVias"
	| "BossKyuubi"

export type NpcSkillId = "LightCombo" | "HeavyStrike" | "Shuriken" | "Katon" | "Futon" | "PulseAoE" | "Shunshin"

export type NpcBuildSpec = {
	Name: string,
	DisplayName: string,
	Subtitle: string,
	Archetype: NpcArchetype,
	Level: number,
	MaxHealth: number,
	WalkSpeed: number,
	Scale: number?,
	TorsoColor: Color3,
	SkinColor: Color3,
	LegColor: Color3,
	AccentColor: Color3,
	SpawnPosition: Vector3,
	IsBoss: boolean?,
	StyleModifier: string?,
	Affixes: { string }?,
}

export type NpcMotorSet = {
	rootJoint: Motor6D,
	neck: Motor6D,
	rShoulder: Motor6D,
	lShoulder: Motor6D,
	rHip: Motor6D,
	lHip: Motor6D,
	baseC0: { [string]: CFrame },
	targetC0: { [string]: CFrame },
	lerpRate: number,
}

export type BuiltShinobiNpc = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	motors: NpcMotorSet?,
	busyUntil: number,
}

local ShinobiNpcFactory = {}
local animatedNpcs: { BuiltShinobiNpc } = {}

local nextNpcProjId = 900000

type NpcProjectile = {
	id: number,
	kind: "Shuriken" | "JutsuAoE",
	ownerModel: Model,
	position: Vector3,
	direction: Vector3,
	speed: number,
	traveled: number,
	maxRange: number,
	damage: number,
	radius: number,
}

local activeProjectiles: { NpcProjectile } = {}
local projRayParams = RaycastParams.new()
projRayParams.FilterType = Enum.RaycastFilterType.Exclude
projRayParams.RespectCanCollide = false

--------------------------------------------------------------------------------
-- Helpers de construção visual e Motor6D
--------------------------------------------------------------------------------

local function createMotor(name: string, parent: BasePart, p0: BasePart, p1: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = p0
	m.Part1 = p1
	m.C0 = c0
	m.C1 = c1
	m.Parent = parent
	return m
end

--------------------------------------------------------------------------------
-- API: Construção do Rig Shinobi R15 Nativo em Cache (Zero HTTP 429 no boot!)
--------------------------------------------------------------------------------

local cachedR15Template: Model? = nil
local templateBuilding = false
local templateFailed = false

local function getOrBuildR15Template(): Model?
	if cachedR15Template then
		return cachedR15Template
	end
	if templateFailed then
		return nil
	end
	while templateBuilding do
		task.wait(0.05)
		if cachedR15Template then
			return cachedR15Template
		end
		if templateFailed then
			return nil
		end
	end

	templateBuilding = true

	local function buildTemplateDesc(useBoyBundle: boolean): HumanoidDescription
		local desc = Instance.new("HumanoidDescription")
		desc.BodyTypeScale = 0.22
		desc.ProportionScale = 0.0
		if useBoyBundle then
			-- Pacote oficial Roblox Boy R15 (mesmo corpo arredondado de um player novo!)
			desc.Torso = 376532000
			desc.LeftArm = 376531012
			desc.RightArm = 376531300
			desc.LeftLeg = 376531703
			desc.RightLeg = 376531458
		end
		return desc
	end

	-- Chama a API de avatar UMA ÚNICA VEZ no boot do servidor e guarda em cache para clonar instantaneamente!
	for _, useBoy in { true, false } do
		local ok, res = pcall(function()
			return Players:CreateHumanoidModelFromDescription(buildTemplateDesc(useBoy), Enum.HumanoidRigType.R15)
		end)
		if ok and res and res:IsA("Model") then
			local hum = res:FindFirstChildOfClass("Humanoid")
			if hum then
				pcall(function()
					hum:BuildRigFromAttachments()
				end)
			end
			local animScript = res:FindFirstChild("Animate")
			if animScript then
				animScript:Destroy()
			end
			cachedR15Template = res
			break
		else
			warn(string.format("[ShinobiNpcFactory] R15 template init (boy=%s) failed: %s", tostring(useBoy), tostring(res)))
		end
	end

	if not cachedR15Template then
		templateFailed = true
	end
	templateBuilding = false
	return cachedR15Template
end

local function tryCreateNativeR15Model(spec: NpcBuildSpec, s: number): (Model?, BasePart?, BasePart?, BasePart?, BasePart?, BasePart?, Humanoid?, NpcMotorSet?)
	local template = getOrBuildR15Template()
	if not template then
		return nil, nil, nil, nil, nil, nil, nil, nil
	end

	local _, hairColor = ShinobiNpcVisuals.ResolveHairPreset(spec)
	local model = template:Clone()

	local root = model:FindFirstChild("HumanoidRootPart")
	local head = model:FindFirstChild("Head")
	local upperTorso = model:FindFirstChild("UpperTorso")
	local lowerTorso = model:FindFirstChild("LowerTorso")
	local rUpperArm = model:FindFirstChild("RightUpperArm")
	local lUpperArm = model:FindFirstChild("LeftUpperArm")
	local rUpperLeg = model:FindFirstChild("RightUpperLeg")
	local lUpperLeg = model:FindFirstChild("LeftUpperLeg")
	local humanoid = model:FindFirstChildOfClass("Humanoid")

	if not (root and root:IsA("BasePart") and head and head:IsA("BasePart") and upperTorso and upperTorso:IsA("BasePart")
		and lowerTorso and lowerTorso:IsA("BasePart") and rUpperArm and rUpperArm:IsA("BasePart") and lUpperArm and lUpperArm:IsA("BasePart")
		and rUpperLeg and rUpperLeg:IsA("BasePart") and lUpperLeg and lUpperLeg:IsA("BasePart") and humanoid) then
		model:Destroy()
		return nil, nil, nil, nil, nil, nil, nil, nil
	end

	-- Aplica escala proporcional nativa do Humanoid R15 (Bosses 1.24x–1.42x)
	if math.abs(s - 1.0) > 0.02 then
		for _, scaleName in { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" } do
			local nv = humanoid:FindFirstChild(scaleName)
			if nv and nv:IsA("NumberValue") then
				nv.Value = s
			end
		end
	end

	ShinobiNpcVisuals.ApplyNativeR15Styling(model, spec, hairColor)
	ShinobiNpcVisuals.AttachSlimShinobiAccents(model, head, upperTorso, spec, s)

	model.PrimaryPart = root
	model:PivotTo(CFrame.new(spec.SpawnPosition))

	local rootJoint = (lowerTorso:FindFirstChild("Root") or model:FindFirstChild("Root", true)) :: Motor6D?
	local neck = (head:FindFirstChild("Neck") or model:FindFirstChild("Neck", true)) :: Motor6D?
	local rShoulder = (rUpperArm:FindFirstChild("RightShoulder") or model:FindFirstChild("RightShoulder", true)) :: Motor6D?
	local lShoulder = (lUpperArm:FindFirstChild("LeftShoulder") or model:FindFirstChild("LeftShoulder", true)) :: Motor6D?
	local rHip = (rUpperLeg:FindFirstChild("RightHip") or model:FindFirstChild("RightHip", true)) :: Motor6D?
	local lHip = (lUpperLeg:FindFirstChild("LeftHip") or model:FindFirstChild("LeftHip", true)) :: Motor6D?

	local motors: NpcMotorSet? = nil
	if rootJoint and rootJoint:IsA("Motor6D") and neck and neck:IsA("Motor6D")
		and rShoulder and rShoulder:IsA("Motor6D") and lShoulder and lShoulder:IsA("Motor6D")
		and rHip and rHip:IsA("Motor6D") and lHip and lHip:IsA("Motor6D") then
		motors = {
			rootJoint = rootJoint,
			neck = neck,
			rShoulder = rShoulder,
			lShoulder = lShoulder,
			rHip = rHip,
			lHip = lHip,
			baseC0 = {
				rootJoint = rootJoint.C0,
				neck = neck.C0,
				rShoulder = rShoulder.C0,
				lShoulder = lShoulder.C0,
				rHip = rHip.C0,
				lHip = lHip.C0,
			},
			targetC0 = {
				rootJoint = rootJoint.C0,
				neck = neck.C0,
				rShoulder = rShoulder.C0,
				lShoulder = lShoulder.C0,
				rHip = rHip.C0,
				lHip = lHip.C0,
			},
			lerpRate = 16,
		}
	else
		warn("[ShinobiNpcFactory] R15 model kept without Motor6D overrides for: " .. spec.Name)
	end

	local rHand = (model:FindFirstChild("RightHand") :: BasePart?) or rUpperArm
	local lHand = (model:FindFirstChild("LeftHand") :: BasePart?) or lUpperArm
	return model, root, head, upperTorso, rHand, lHand, humanoid, motors
end

function ShinobiNpcFactory.CreateShinobiModel(spec: NpcBuildSpec, parentFolder: Instance): BuiltShinobiNpc
	local s = spec.Scale or 1.0
	local model, root, head, torso, rightArm, leftArm, humanoid, motors = tryCreateNativeR15Model(spec, s)

	if not model or not root or not head or not torso or not rightArm or not leftArm or not humanoid then
		-- Fallback R6 caso CreateHumanoidModelFromDescription não esteja disponível
		local fbModel = Instance.new("Model")
		local fbRoot = Instance.new("Part")
		fbRoot.Name = "HumanoidRootPart"
		fbRoot.Size = Vector3.new(2 * s, 2 * s, 1 * s)
		fbRoot.Transparency = 1
		fbRoot.CanCollide = false
		fbRoot.CFrame = CFrame.new(spec.SpawnPosition)
		fbRoot.Parent = fbModel

		local fbTorso = Instance.new("Part")
		fbTorso.Name = "Torso"
		fbTorso.Size = Vector3.new(2 * s, 2 * s, 1 * s)
		fbTorso.Color = spec.TorsoColor
		fbTorso.CFrame = fbRoot.CFrame
		fbTorso.Parent = fbModel

		local fbHead = Instance.new("Part")
		fbHead.Name = "Head"
		fbHead.Size = Vector3.new(1.22 * s, 1.22 * s, 1.22 * s)
		fbHead.Color = spec.SkinColor
		fbHead.CanCollide = false
		fbHead.CFrame = fbRoot.CFrame * CFrame.new(0, 1.62 * s, 0)
		fbHead.Parent = fbModel
		local hm = Instance.new("SpecialMesh")
		hm.MeshType = Enum.MeshType.Head
		hm.Scale = Vector3.new(1.22, 1.22, 1.22)
		hm.Parent = fbHead

		local fbLA = Instance.new("Part")
		fbLA.Name = "Left Arm"
		fbLA.Size = Vector3.new(1 * s, 2 * s, 1 * s)
		fbLA.Color = spec.TorsoColor
		fbLA.CanCollide = false
		fbLA.Parent = fbModel

		local fbRA = Instance.new("Part")
		fbRA.Name = "Right Arm"
		fbRA.Size = Vector3.new(1 * s, 2 * s, 1 * s)
		fbRA.Color = spec.TorsoColor
		fbRA.CanCollide = false
		fbRA.Parent = fbModel

		local fbLL = Instance.new("Part")
		fbLL.Name = "Left Leg"
		fbLL.Size = Vector3.new(1 * s, 2 * s, 1 * s)
		fbLL.Color = spec.LegColor
		fbLL.CanCollide = false
		fbLL.Parent = fbModel

		local fbRL = Instance.new("Part")
		fbRL.Name = "Right Leg"
		fbRL.Size = Vector3.new(1 * s, 2 * s, 1 * s)
		fbRL.Color = spec.LegColor
		fbRL.CanCollide = false
		fbRL.Parent = fbModel

		local c0Root = CFrame.new(0, 0, 0)
		local c0Neck = CFrame.new(0, 1.0 * s, 0)
		local c0RSh = CFrame.new(1.0 * s, 0.5 * s, 0)
		local c0LSh = CFrame.new(-1.0 * s, 0.5 * s, 0)
		local c0RHip = CFrame.new(0.5 * s, -1.0 * s, 0)
		local c0LHip = CFrame.new(-0.5 * s, -1.0 * s, 0)

		motors = {
			rootJoint = createMotor("RootJoint", fbRoot, fbRoot, fbTorso, c0Root, CFrame.new()),
			neck = createMotor("Neck", fbTorso, fbTorso, fbHead, c0Neck, CFrame.new(0, -0.62 * s, 0)),
			rShoulder = createMotor("Right Shoulder", fbTorso, fbTorso, fbRA, c0RSh, CFrame.new(-0.5 * s, 0.5 * s, 0)),
			lShoulder = createMotor("Left Shoulder", fbTorso, fbTorso, fbLA, c0LSh, CFrame.new(0.5 * s, 0.5 * s, 0)),
			rHip = createMotor("Right Hip", fbTorso, fbTorso, fbRL, c0RHip, CFrame.new(0, 1.0 * s, 0)),
			lHip = createMotor("Left Hip", fbTorso, fbTorso, fbLL, c0LHip, CFrame.new(0, 1.0 * s, 0)),
			baseC0 = { rootJoint = c0Root, neck = c0Neck, rShoulder = c0RSh, lShoulder = c0LSh, rHip = c0RHip, lHip = c0LHip },
			targetC0 = { rootJoint = c0Root, neck = c0Neck, rShoulder = c0RSh, lShoulder = c0LSh, rHip = c0RHip, lHip = c0LHip },
			lerpRate = 16,
		}
		local fbHum = Instance.new("Humanoid")
		fbHum.RigType = Enum.HumanoidRigType.R6
		fbHum.HipHeight = 2.0 * s
		fbHum.Parent = fbModel

		model, root, head, torso, rightArm, leftArm, humanoid = fbModel, fbRoot, fbHead, fbTorso, fbRA, fbLA, fbHum
	end

	model.Name = spec.Name
	model:SetAttribute("IsG2Enemy", true)
	model:SetAttribute("EnemyLevel", spec.Level)
	model:SetAttribute("DummyName", spec.DisplayName)
	if spec.IsBoss then
		model:SetAttribute("IsEndgameBoss", true)
	end

	-- Modificador Elemental / Estilo (CONTENT_BLUEPRINT_1_300.md)
	local finalMaxHealth = spec.MaxHealth
	local finalWalkSpeed = spec.WalkSpeed
	if spec.StyleModifier then
		local styleCfg = BossAndEnemyConfig.StyleModifiers[spec.StyleModifier]
		if styleCfg then
			model:SetAttribute("EnemyStyle", styleCfg.Id)
			model:SetAttribute("EnemyStatusTag", styleCfg.StatusTag)
			ShinobiNpcVisuals.WeldDecor(rightArm, model, "AuraEstiloR", Vector3.new(0.36 * s, 0.36 * s, 0.36 * s), CFrame.new(0, 0, 0), styleCfg.AccentColor, Enum.Material.Neon, Enum.PartType.Ball)
			ShinobiNpcVisuals.WeldDecor(leftArm, model, "AuraEstiloL", Vector3.new(0.36 * s, 0.36 * s, 0.36 * s), CFrame.new(0, 0, 0), styleCfg.AccentColor, Enum.Material.Neon, Enum.PartType.Ball)
		end
	end

	-- Affixes de Elite & Endgame (Nv. 60+)
	local hasExplosivo = false
	local hasRegenerativo = false
	if spec.Affixes and #spec.Affixes > 0 then
		model:SetAttribute("EnemyAffixes", table.concat(spec.Affixes, ","))
		for _, affixId in spec.Affixes do
			local aCfg = BossAndEnemyConfig.EnemyModifiers.Affixes[affixId]
			if aCfg then
				if affixId == "Blindado" then
					finalMaxHealth = math.round(finalMaxHealth * 1.25)
					model:SetAttribute("PoiseMult", aCfg.PoiseMult or 1.6)
				elseif affixId == "Veloz" then
					finalWalkSpeed = finalWalkSpeed * 1.15
					model:SetAttribute("DashCdMult", aCfg.DashCdMult or 0.65)
				elseif affixId == "Explosivo" then
					hasExplosivo = true
				elseif affixId == "Regenerativo" then
					hasRegenerativo = true
					model:SetAttribute("RegenPctPerSec", aCfg.RegenPctPerSec or 0.015)
				elseif affixId == "MestreParry" then
					model:SetAttribute("ParryChance", aCfg.ParryChance or 0.35)
				end
			end
		end
	end

	humanoid.MaxHealth = finalMaxHealth
	humanoid.Health = finalMaxHealth
	humanoid.WalkSpeed = finalWalkSpeed
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	ShinobiNpcVisuals.CreateBillboard(head, spec.DisplayName, spec.Subtitle, spec.AccentColor, humanoid, spec.IsBoss == true)

	model.PrimaryPart = root
	model.Parent = parentFolder

	local built: BuiltShinobiNpc = {
		model = model,
		humanoid = humanoid,
		root = root,
		head = head,
		motors = motors,
		busyUntil = 0,
	}

	-- Monitoramento de Affixes reativos (Explosivo em <= 30% HP e Regenerativo fora de combate)
	local lastDamageTime = os.clock()
	local prevHealth = finalMaxHealth
	local explosiveTriggered = false
	if hasExplosivo or hasRegenerativo then
		humanoid.HealthChanged:Connect(function(newHp: number)
			if newHp < prevHealth then
				lastDamageTime = os.clock()
			end
			prevHealth = newHp
			if hasExplosivo and not explosiveTriggered and newHp > 0 and newHp <= finalMaxHealth * 0.30 then
				explosiveTriggered = true
				local aCfg = BossAndEnemyConfig.EnemyModifiers.Affixes.Explosivo
				local telegraph = (aCfg and aCfg.TelegraphSec) or 1.2
				ShinobiNpcFactory.FlashTelegraph(built, Color3.fromRGB(255, 92, 42), telegraph)
				task.delay(telegraph, function()
					if not model.Parent or humanoid.Health <= 0 or not root.Parent then
						return
					end
					jutsuVFXRemote:FireAllClients("KatonExplosion", root.Position, 16)
					for _, p in game:GetService("Players"):GetPlayers() do
						local char = p.Character
						local pRoot = char and char:FindFirstChild("HumanoidRootPart")
						local pHum = char and char:FindFirstChildOfClass("Humanoid")
						if char and pRoot and pRoot:IsA("BasePart") and pHum and pHum.Health > 0 then
							local delta = pRoot.Position - root.Position
							if delta.Magnitude <= 16 then
								local push = Vector3.new(delta.X, 0, delta.Z)
								CombatBridge.ApplyNpcHit({
									targetModel = char,
									targetHum = pHum,
									targetRoot = pRoot,
									attackerRoot = root,
									damage = math.max(18, math.round(spec.Level * 0.45)),
									knockback = 52,
									upwardKnockback = 18,
									isFinisher = true,
									blockStaminaCost = CombatConfig.BlockHitStaminaCost + 16,
									breaksGuard = true,
									hitPosition = pRoot.Position,
									pushDir = if push.Magnitude > 0.1 then push.Unit else root.CFrame.LookVector,
									sourceType = "Jutsu",
								})
							end
						end
					end
				end)
			end
		end)
		if hasRegenerativo then
			task.spawn(function()
				while model.Parent and humanoid.Health > 0 do
					task.wait(1.0)
					if os.clock() - lastDamageTime >= 4.0 and humanoid.Health < humanoid.MaxHealth then
						humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * 0.015)
					end
				end
			end)
		end
	end

	table.insert(animatedNpcs, built)
	return built
end

--------------------------------------------------------------------------------
-- Animações Motor6D interpoladas (Corrida, Ataque Rápido/Forte, Shuriken, Selos, Guarda)
--------------------------------------------------------------------------------

function ShinobiNpcFactory.ResetPose(motors: NpcMotorSet)
	motors.targetC0.rootJoint = motors.baseC0.rootJoint
	motors.targetC0.neck = motors.baseC0.neck
	motors.targetC0.rShoulder = motors.baseC0.rShoulder
	motors.targetC0.lShoulder = motors.baseC0.lShoulder
	motors.targetC0.rHip = motors.baseC0.rHip
	motors.targetC0.lHip = motors.baseC0.lHip
	motors.lerpRate = 14
end

function ShinobiNpcFactory.UpdateLocomotionPose(npc: BuiltShinobiNpc, now: number)
	if now < npc.busyUntil or not npc.root.Parent or not npc.motors then
		return
	end
	local motors = npc.motors
	if npc.model:GetAttribute("IsDefending") == true then
		motors.targetC0.rootJoint = motors.baseC0.rootJoint * CFrame.Angles(math.rad(-10), math.rad(16), 0)
		motors.targetC0.neck = motors.baseC0.neck * CFrame.Angles(math.rad(8), math.rad(-16), 0)
		motors.targetC0.rShoulder = motors.baseC0.rShoulder * CFrame.Angles(math.rad(88), math.rad(-26), 0)
		motors.targetC0.lShoulder = motors.baseC0.lShoulder * CFrame.Angles(math.rad(88), math.rad(26), 0)
		motors.targetC0.rHip = motors.baseC0.rHip * CFrame.Angles(math.rad(-16), 0, 0)
		motors.targetC0.lHip = motors.baseC0.lHip * CFrame.Angles(math.rad(16), 0, 0)
		motors.lerpRate = 18
		return
	end

	local vel = npc.root.AssemblyLinearVelocity
	local horiz = Vector3.new(vel.X, 0, vel.Z).Magnitude
	if horiz > 1.5 then
		local swing = math.sin(now * 10)
		-- Corrida Shinobi inclinada para frente com braços para trás
		motors.targetC0.rootJoint = motors.baseC0.rootJoint * CFrame.Angles(math.rad(-18), 0, 0)
		motors.targetC0.neck = motors.baseC0.neck * CFrame.Angles(math.rad(16), 0, 0)
		motors.targetC0.rShoulder = motors.baseC0.rShoulder * CFrame.Angles(math.rad(-58), 0, math.rad(14))
		motors.targetC0.lShoulder = motors.baseC0.lShoulder * CFrame.Angles(math.rad(-58), 0, math.rad(-14))
		motors.targetC0.rHip = motors.baseC0.rHip * CFrame.Angles(math.rad(swing * 44), 0, 0)
		motors.targetC0.lHip = motors.baseC0.lHip * CFrame.Angles(math.rad(-swing * 44), 0, 0)
		motors.lerpRate = 16
	else
		ShinobiNpcFactory.ResetPose(motors)
	end
end

local function flashTelegraph(npc: BuiltShinobiNpc, color: Color3, duration: number)
	if not npc.model.Parent then
		return
	end
	combatVFXRemote:FireAllClients("DummyCounterTelegraph", npc.root)
	local hl = Instance.new("Highlight")
	hl.Name = "NpcTelegraphHighlight"
	hl.FillColor = color
	hl.FillTransparency = 0.55
	hl.OutlineColor = color
	hl.OutlineTransparency = 0.05
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = npc.model
	task.delay(duration, function()
		if hl.Parent then
			hl:Destroy()
		end
	end)
end

function ShinobiNpcFactory.FlashTelegraph(npc: BuiltShinobiNpc, color: Color3, duration: number)
	flashTelegraph(npc, color, duration)
end

local function playActionPose(npc: BuiltShinobiNpc, pose: string, duration: number)
	npc.busyUntil = os.clock() + duration
	local m = npc.motors
	if not m then
		return
	end
	m.lerpRate = 24
	if pose == "Light1" then
		m.targetC0.rootJoint = m.baseC0.rootJoint * CFrame.Angles(math.rad(-14), math.rad(36), 0)
		m.targetC0.neck = m.baseC0.neck * CFrame.Angles(math.rad(10), math.rad(-30), 0)
		m.targetC0.rShoulder = m.baseC0.rShoulder * CFrame.Angles(math.rad(96), math.rad(16), 0)
		m.targetC0.lShoulder = m.baseC0.lShoulder * CFrame.Angles(math.rad(48), math.rad(-24), 0)
		m.targetC0.rHip = m.baseC0.rHip * CFrame.Angles(math.rad(-18), 0, 0)
		m.targetC0.lHip = m.baseC0.lHip * CFrame.Angles(math.rad(22), 0, 0)
	elseif pose == "Light2" then
		m.targetC0.rootJoint = m.baseC0.rootJoint * CFrame.Angles(math.rad(-16), math.rad(-40), 0)
		m.targetC0.neck = m.baseC0.neck * CFrame.Angles(math.rad(10), math.rad(32), 0)
		m.targetC0.lShoulder = m.baseC0.lShoulder * CFrame.Angles(math.rad(96), math.rad(-18), 0)
		m.targetC0.rShoulder = m.baseC0.rShoulder * CFrame.Angles(math.rad(-22), 0, math.rad(16))
		m.targetC0.rHip = m.baseC0.rHip * CFrame.Angles(math.rad(22), 0, 0)
		m.targetC0.lHip = m.baseC0.lHip * CFrame.Angles(math.rad(-18), 0, 0)
	elseif pose == "HeavyWind" then
		m.lerpRate = 16
		m.targetC0.rootJoint = m.baseC0.rootJoint * CFrame.Angles(math.rad(-20), math.rad(-46), 0)
		m.targetC0.neck = m.baseC0.neck * CFrame.Angles(math.rad(14), math.rad(40), 0)
		m.targetC0.rShoulder = m.baseC0.rShoulder * CFrame.Angles(math.rad(-46), math.rad(-24), math.rad(26))
		m.targetC0.lShoulder = m.baseC0.lShoulder * CFrame.Angles(math.rad(78), 0, 0)
		m.targetC0.rHip = m.baseC0.rHip * CFrame.Angles(math.rad(-24), 0, 0)
		m.targetC0.lHip = m.baseC0.lHip * CFrame.Angles(math.rad(28), 0, 0)
	elseif pose == "HeavyStrike" then
		m.lerpRate = 30
		m.targetC0.rootJoint = m.baseC0.rootJoint * CFrame.Angles(math.rad(-26), math.rad(58), 0)
		m.targetC0.neck = m.baseC0.neck * CFrame.Angles(math.rad(16), math.rad(-48), 0)
		m.targetC0.rShoulder = m.baseC0.rShoulder * CFrame.Angles(math.rad(108), math.rad(24), 0)
		m.targetC0.lShoulder = m.baseC0.lShoulder * CFrame.Angles(math.rad(-50), 0, math.rad(-20))
		m.targetC0.rHip = m.baseC0.rHip * CFrame.Angles(math.rad(-30), 0, 0)
		m.targetC0.lHip = m.baseC0.lHip * CFrame.Angles(math.rad(36), 0, 0)
	elseif pose == "Shuriken" then
		m.targetC0.rootJoint = m.baseC0.rootJoint * CFrame.Angles(math.rad(-16), math.rad(46), 0)
		m.targetC0.neck = m.baseC0.neck * CFrame.Angles(math.rad(10), math.rad(-38), 0)
		m.targetC0.rShoulder = m.baseC0.rShoulder * CFrame.Angles(math.rad(92), math.rad(34), 0)
		m.targetC0.lShoulder = m.baseC0.lShoulder * CFrame.Angles(math.rad(-32), 0, math.rad(-16))
	elseif pose == "HandSeals" then
		m.lerpRate = 18
		m.targetC0.rootJoint = m.baseC0.rootJoint * CFrame.Angles(math.rad(-8), 0, 0)
		m.targetC0.neck = m.baseC0.neck
		m.targetC0.rShoulder = m.baseC0.rShoulder * CFrame.Angles(math.rad(68), math.rad(-36), 0)
		m.targetC0.lShoulder = m.baseC0.lShoulder * CFrame.Angles(math.rad(68), math.rad(36), 0)
	end
end

--------------------------------------------------------------------------------
-- Combate Shinobi do NPC (Ataque Rápido, Ataque Forte, Shuriken, Jutsus)
--------------------------------------------------------------------------------

local function spawnNpcProjectile(
	ownerModel: Model,
	kind: "Shuriken" | "JutsuAoE",
	startPos: Vector3,
	aimDir: Vector3,
	speed: number,
	maxRange: number,
	damage: number,
	radius: number
)
	nextNpcProjId += 1
	local projId = nextNpcProjId
	table.insert(activeProjectiles, {
		id = projId,
		kind = kind,
		ownerModel = ownerModel,
		position = startPos,
		direction = aimDir.Unit,
		speed = speed,
		traveled = 0,
		maxRange = maxRange,
		damage = damage,
		radius = radius,
	})
	if kind == "Shuriken" then
		combatVFXRemote:FireAllClients("ShurikenThrow", nil, startPos, aimDir.Unit, speed, maxRange, projId)
	else
		jutsuVFXRemote:FireAllClients("KatonLaunch", nil, startPos, aimDir.Unit, speed, maxRange, projId)
	end
end

local function isInsideFrontHitbox(attackerRoot: BasePart, targetRoot: BasePart, maxRange: number, minDot: number): (boolean, Vector3)
	local delta = targetRoot.Position - attackerRoot.Position
	local dist = delta.Magnitude
	if dist > maxRange then
		return false, attackerRoot.CFrame.LookVector
	end
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if flat.Magnitude <= 0.1 then
		return true, attackerRoot.CFrame.LookVector
	end
	local dir = flat.Unit
	local look = Vector3.new(attackerRoot.CFrame.LookVector.X, 0, attackerRoot.CFrame.LookVector.Z)
	local lookUnit = if look.Magnitude > 0.01 then look.Unit else dir
	return lookUnit:Dot(dir) >= minDot, dir
end

function ShinobiNpcFactory.ExecuteSkill(
	npc: BuiltShinobiNpc,
	targetRoot: BasePart,
	targetHum: Humanoid,
	skill: NpcSkillId,
	baseDamage: number
)
	if not npc.model.Parent or npc.humanoid.Health <= 0 or targetHum.Health <= 0 then
		return
	end

	local root = npc.root
	local targetModel = targetRoot.Parent
	if not targetModel or not targetModel:IsA("Model") then
		return
	end

	local toTarget = targetRoot.Position - root.Position
	local flatLook = Vector3.new(toTarget.X, 0, toTarget.Z)
	if flatLook.Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flatLook.Unit)
	end

	if skill == "LightCombo" then
		playActionPose(npc, "Light1", 0.34)
		local inRange1, dir1 = isInsideFrontHitbox(root, targetRoot, 7.6, 0.2)
		if inRange1 then
			CombatBridge.ApplyNpcHit({
				targetModel = targetModel,
				targetHum = targetHum,
				targetRoot = targetRoot,
				attackerRoot = root,
				damage = baseDamage,
				knockback = 18,
				upwardKnockback = 4,
				isFinisher = false,
				blockStaminaCost = CombatConfig.BlockHitStaminaCost,
				breaksGuard = false,
				hitPosition = targetRoot.Position,
				pushDir = dir1,
				sourceType = "Taijutsu",
			})
		end
		task.delay(0.28, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetHum.Health > 0 and targetRoot.Parent then
				playActionPose(npc, "Light2", 0.34)
				local inRange2, dir2 = isInsideFrontHitbox(root, targetRoot, 8.0, 0.15)
				if inRange2 then
					CombatBridge.ApplyNpcHit({
						targetModel = targetModel,
						targetHum = targetHum,
						targetRoot = targetRoot,
						attackerRoot = root,
						damage = math.round(baseDamage * 1.15),
						knockback = 26,
						upwardKnockback = 8,
						isFinisher = false,
						blockStaminaCost = CombatConfig.BlockHitStaminaCost + 4,
						breaksGuard = false,
						hitPosition = targetRoot.Position,
						pushDir = dir2,
						sourceType = "Taijutsu",
					})
				end
			end
		end)
	elseif skill == "HeavyStrike" then
		-- Telégrafo claro (0.44s) para o jogador poder dar Parry (RMB), Dash (Q) ou ativar Clone
		playActionPose(npc, "HeavyWind", 0.44)
		flashTelegraph(npc, Color3.fromRGB(255, 92, 54), 0.44)
		task.delay(0.44, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetHum.Health > 0 and targetRoot.Parent then
				playActionPose(npc, "HeavyStrike", 0.46)
				local inRange, pushDir = isInsideFrontHitbox(root, targetRoot, 8.8, 0.2)
				if inRange then
					CombatBridge.ApplyNpcHit({
						targetModel = targetModel,
						targetHum = targetHum,
						targetRoot = targetRoot,
						attackerRoot = root,
						damage = math.round(baseDamage * 1.65),
						knockback = 48,
						upwardKnockback = 16,
						isFinisher = true,
						blockStaminaCost = CombatConfig.BlockHitStaminaCost + 18,
						breaksGuard = true,
						hitPosition = targetRoot.Position,
						pushDir = pushDir,
						sourceType = "HeavyTaijutsu",
					})
				end
			end
		end)
	elseif skill == "Shuriken" then
		playActionPose(npc, "Shuriken", 0.34)
		local startPos = root.Position + Vector3.new(0, 1.0, 0) + root.CFrame.LookVector * 1.8
		local aimDir = targetRoot.Position - startPos
		if aimDir.Magnitude > 0.1 then
			spawnNpcProjectile(npc.model, "Shuriken", startPos, aimDir.Unit, 115, 72, math.max(5, math.round(baseDamage * 0.75)), 2.5)
		end
	elseif skill == "Katon" then
		playActionPose(npc, "HandSeals", 0.48)
		flashTelegraph(npc, Color3.fromRGB(255, 128, 38), 0.46)
		task.delay(0.46, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetRoot.Parent then
				local startPos = root.Position + Vector3.new(0, 1.1, 0) + root.CFrame.LookVector * 2.2
				local aimDir = targetRoot.Position - startPos
				if aimDir.Magnitude > 0.1 then
					spawnNpcProjectile(npc.model, "JutsuAoE", startPos, aimDir.Unit, 82, 78, math.round(baseDamage * 1.55), 9.0)
				end
			end
		end)
	elseif skill == "Futon" then
		playActionPose(npc, "HandSeals", 0.42)
		flashTelegraph(npc, Color3.fromRGB(132, 232, 255), 0.40)
		task.delay(0.40, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetHum.Health > 0 and targetRoot.Parent then
				local inCone, flatDir = isInsideFrontHitbox(root, targetRoot, 26, 0.35)
				jutsuVFXRemote:FireAllClients("FutonReppushou", root.Position, flatDir, 26)
				if inCone then
					CombatBridge.ApplyNpcHit({
						targetModel = targetModel,
						targetHum = targetHum,
						targetRoot = targetRoot,
						attackerRoot = root,
						damage = math.round(baseDamage * 1.25),
						knockback = 54,
						upwardKnockback = 16,
						isFinisher = true,
						blockStaminaCost = CombatConfig.BlockHitStaminaCost + 10,
						breaksGuard = false,
						hitPosition = targetRoot.Position,
						pushDir = flatDir,
						sourceType = "Jutsu",
					})
				end
			end
		end)
	elseif skill == "PulseAoE" then
		playActionPose(npc, "HandSeals", 0.45)
		flashTelegraph(npc, Color3.fromRGB(224, 186, 98), 0.44)
		task.delay(0.44, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetHum.Health > 0 and targetRoot.Parent then
				jutsuVFXRemote:FireAllClients("HyugaByakugan", root.Position, 16, nil)
				local d = targetRoot.Position - root.Position
				if d.Magnitude <= 16 then
					local push = Vector3.new(d.X, 0, d.Z)
					local pushUnit = if push.Magnitude > 0.1 then push.Unit else root.CFrame.LookVector
					CombatBridge.ApplyNpcHit({
						targetModel = targetModel,
						targetHum = targetHum,
						targetRoot = targetRoot,
						attackerRoot = root,
						damage = math.round(baseDamage * 1.45),
						knockback = 50,
						upwardKnockback = 15,
						isFinisher = true,
						blockStaminaCost = CombatConfig.BlockHitStaminaCost + 14,
						breaksGuard = true,
						hitPosition = targetRoot.Position,
						pushDir = pushUnit,
						sourceType = "Jutsu",
					})
				end
			end
		end)
	elseif skill == "Shunshin" then
		local oldCF = root.CFrame
		local side = if math.random() > 0.5 then 1 else -1
		local dest = targetRoot.Position + targetRoot.CFrame.RightVector * (side * 8) - targetRoot.CFrame.LookVector * 5
		local newCF = CFrame.lookAt(Vector3.new(dest.X, root.Position.Y, dest.Z), Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z))
		root.CFrame = newCF
		jutsuVFXRemote:FireAllClients("ShunshinAprimorado", oldCF, newCF, nil)
	end
end

-- Loop único de Heartbeat: interpolação suave de Motor6D + projéteis dos NPCs via CombatBridge
RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.1)

	-- 1. Interpolação suave de todas as juntas Motor6D dos NPCs vivos
	for i = #animatedNpcs, 1, -1 do
		local npc = animatedNpcs[i]
		if not npc.model.Parent or npc.humanoid.Health <= 0 then
			table.remove(animatedNpcs, i)
			continue
		end
		local m = npc.motors
		if not m then
			continue
		end
		local alpha = 1 - math.exp(-m.lerpRate * clampedDt)
		m.rootJoint.C0 = m.rootJoint.C0:Lerp(m.targetC0.rootJoint, alpha)
		m.neck.C0 = m.neck.C0:Lerp(m.targetC0.neck, alpha)
		m.rShoulder.C0 = m.rShoulder.C0:Lerp(m.targetC0.rShoulder, alpha)
		m.lShoulder.C0 = m.lShoulder.C0:Lerp(m.targetC0.lShoulder, alpha)
		m.rHip.C0 = m.rHip.C0:Lerp(m.targetC0.rHip, alpha)
		m.lHip.C0 = m.lHip.C0:Lerp(m.targetC0.lHip, alpha)
	end

	-- 2. Projéteis dos NPCs (Shurikens e Jutsus AoE integrados ao CombatBridge)
	if #activeProjectiles == 0 then
		return
	end
	for i = #activeProjectiles, 1, -1 do
		local p = activeProjectiles[i]
		local stepDist = math.min(p.speed * clampedDt, p.maxRange - p.traveled)
		if stepDist <= 0.01 then
			if p.kind == "JutsuAoE" then
				jutsuVFXRemote:FireAllClients("KatonExplosion", p.position, p.radius)
			end
			table.remove(activeProjectiles, i)
			continue
		end

		projRayParams.FilterDescendantsInstances = { p.ownerModel }
		local hit = workspace:Raycast(p.position, p.direction * stepDist, projRayParams)
		if hit then
			local hitModel = hit.Instance:FindFirstAncestorOfClass("Model")
			local hitHum = if hitModel then hitModel:FindFirstChildOfClass("Humanoid") else nil
			local hitRoot = if hitModel then hitModel:FindFirstChild("HumanoidRootPart") else nil
			if hitModel and hitHum and hitHum.Health > 0 and hitRoot and hitRoot:IsA("BasePart")
				and hitModel ~= p.ownerModel and hitModel:GetAttribute("IsG2Enemy") ~= true
			then
				CombatBridge.ApplyNpcHit({
					targetModel = hitModel,
					targetHum = hitHum,
					targetRoot = hitRoot,
					attackerRoot = p.ownerModel.PrimaryPart,
					damage = p.damage,
					knockback = if p.kind == "JutsuAoE" then 42 else 14,
					upwardKnockback = if p.kind == "JutsuAoE" then 14 else 4,
					isFinisher = p.kind == "JutsuAoE",
					blockStaminaCost = if p.kind == "JutsuAoE" then CombatConfig.BlockHitStaminaCost + 12 else CombatConfig.BlockHitStaminaCost,
					breaksGuard = false,
					hitPosition = hit.Position,
					pushDir = p.direction,
					sourceType = if p.kind == "JutsuAoE" then "Jutsu" else "Shuriken",
				})
			end
			if p.kind == "Shuriken" then
				combatVFXRemote:FireAllClients("ShurikenHit", hit.Position, hit.Normal, hitHum ~= nil, p.id)
			else
				jutsuVFXRemote:FireAllClients("KatonExplosion", hit.Position, p.radius)
			end
			table.remove(activeProjectiles, i)
			continue
		end

		p.position += p.direction * stepDist
		p.traveled += stepDist
		if p.traveled >= p.maxRange then
			if p.kind == "JutsuAoE" then
				jutsuVFXRemote:FireAllClients("KatonExplosion", p.position, p.radius)
			end
			table.remove(activeProjectiles, i)
		end
	end
end)

return ShinobiNpcFactory
