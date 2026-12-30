--!strict
-- ShinobiNpcFactory.luau
-- Construtor unificado de NPCs Shinobi (inimigos do mundo aberto & Bosses de Endgame):
-- Rig R6 articulado com Motor6D, visuais temáticos por arquétipo e kit completo de combate
-- (Ataque Rápido, Ataque Forte, Arremesso de Shuriken, Defesa e Jutsus reais com VFX).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(ReplicatedStorage:WaitForChild("CombatConfig"))
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local JutsuConfig = require(SharedFolder:WaitForChild("JutsuConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))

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
}

export type NpcMotorSet = {
	rootJoint: Motor6D,
	neck: Motor6D,
	rShoulder: Motor6D,
	lShoulder: Motor6D,
	rHip: Motor6D,
	lHip: Motor6D,
	baseC0: { [string]: CFrame },
}

export type BuiltShinobiNpc = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	motors: NpcMotorSet,
	busyUntil: number,
}

local ShinobiNpcFactory = {}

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

local function weldDecor(parentPart: BasePart, model: Model, name: string, size: Vector3, localCF: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CFrame = parentPart.CFrame * localCF
	p.Parent = model

	local w = Instance.new("WeldConstraint")
	w.Part0 = parentPart
	w.Part1 = p
	w.Parent = p
	return p
end

local function attachShinobiFace(head: Part, eyeColor: Color3, isMasked: boolean)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "ShinobiFace"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(128, 128)
	gui.LightInfluence = 0.2
	gui.Parent = head

	if isMasked then
		-- Máscara estilo ANBU/Caçador com fendas de olhos
		local maskBg = Instance.new("Frame")
		maskBg.Size = UDim2.fromScale(1, 1)
		maskBg.BackgroundColor3 = Color3.fromRGB(238, 238, 244)
		maskBg.BorderSizePixel = 0
		maskBg.Parent = gui
		local stripe = Instance.new("Frame")
		stripe.AnchorPoint = Vector2.new(0.5, 0.5)
		stripe.Position = UDim2.fromScale(0.5, 0.22)
		stripe.Size = UDim2.fromOffset(70, 10)
		stripe.BackgroundColor3 = Color3.fromRGB(204, 42, 48)
		stripe.BorderSizePixel = 0
		stripe.Parent = maskBg
	end

	for _, xScale in { 0.30, 0.70 } do
		local eye = Instance.new("Frame")
		eye.AnchorPoint = Vector2.new(0.5, 0.5)
		eye.Position = UDim2.fromScale(xScale, 0.52)
		eye.Size = UDim2.fromOffset(22, 12)
		eye.BackgroundColor3 = eyeColor
		eye.BorderSizePixel = 0
		eye.Parent = gui
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 4)
		c.Parent = eye
	end

	if not isMasked then
		local browL = Instance.new("Frame")
		browL.AnchorPoint = Vector2.new(0.5, 0.5)
		browL.Position = UDim2.fromScale(0.30, 0.38)
		browL.Size = UDim2.fromOffset(26, 4)
		browL.Rotation = 12
		browL.BackgroundColor3 = Color3.fromRGB(28, 24, 24)
		browL.BorderSizePixel = 0
		browL.Parent = gui

		local browR = browL:Clone()
		browR.Position = UDim2.fromScale(0.70, 0.38)
		browR.Rotation = -12
		browR.Parent = gui
	end
end

local function attachArchetypeVisuals(
	model: Model,
	head: Part,
	torso: Part,
	leftArm: Part,
	rightArm: Part,
	rightLeg: Part,
	spec: NpcBuildSpec,
	s: number
)
	local archetype = spec.Archetype
	local isMasked = archetype == "Cacador"
	local eyeColor = if archetype == "BossKyuubi"
		then Color3.fromRGB(255, 62, 32)
		elseif archetype == "BossSeisVias" then Color3.fromRGB(168, 134, 255)
		elseif archetype == "Nukenin" or archetype == "BossSannin" then Color3.fromRGB(228, 48, 56)
		else Color3.fromRGB(26, 26, 34)

	attachShinobiFace(head, eyeColor, isMasked)

	-- Cabelo / topo estilizado
	local hairColor = if archetype == "BossSeisVias"
		then Color3.fromRGB(238, 240, 248)
		elseif archetype == "BossKyuubi" then Color3.fromRGB(255, 168, 42)
		else Color3.fromRGB(30, 28, 34)
	weldDecor(head, model, "HairCap", Vector3.new(1.32 * s, 0.45 * s, 1.32 * s), CFrame.new(0, 0.48 * s, 0.05 * s), hairColor, Enum.Material.SmoothPlastic)

	-- Bandana shinobi (exceto Seis Vias / Kyuubi que usam coroa/aura)
	if archetype ~= "BossSeisVias" and archetype ~= "BossKyuubi" then
		local bandCol = if archetype == "Batedor" then Color3.fromRGB(38, 62, 42)
			elseif archetype == "Mercenario" then Color3.fromRGB(88, 66, 48)
			else Color3.fromRGB(28, 34, 52)
		weldDecor(head, model, "Headband", Vector3.new(1.30 * s, 0.24 * s, 1.30 * s), CFrame.new(0, 0.22 * s, 0), bandCol, Enum.Material.Fabric)
		weldDecor(head, model, "HeadbandPlate", Vector3.new(0.68 * s, 0.20 * s, 0.08 * s), CFrame.new(0, 0.22 * s, -0.66 * s), Color3.fromRGB(196, 204, 218), Enum.Material.Metal)
		weldDecor(head, model, "HeadbandTail", Vector3.new(0.18 * s, 0.08 * s, 0.65 * s), CFrame.new(0, 0.14 * s, 0.85 * s) * CFrame.Angles(math.rad(-25), 0, 0), bandCol, Enum.Material.Fabric)
	end

	-- Traje específico por arquétipo
	if archetype == "MonstroBesta" then
		-- Besta selvagem de chakra: orelhas/chifres pontudos, juba/crista neon e cauda feroz
		weldDecor(head, model, "BeastEarL", Vector3.new(0.32 * s, 0.72 * s, 0.32 * s), CFrame.new(-0.46 * s, 0.78 * s, 0) * CFrame.Angles(0, 0, math.rad(18)), spec.TorsoColor, Enum.Material.SmoothPlastic)
		weldDecor(head, model, "BeastEarR", Vector3.new(0.32 * s, 0.72 * s, 0.32 * s), CFrame.new(0.46 * s, 0.78 * s, 0) * CFrame.Angles(0, 0, math.rad(-18)), spec.TorsoColor, Enum.Material.SmoothPlastic)
		weldDecor(torso, model, "BeastSpine", Vector3.new(0.55 * s, 1.8 * s, 0.65 * s), CFrame.new(0, 0.2 * s, 0.65 * s), spec.AccentColor, Enum.Material.Neon)
		weldDecor(torso, model, "BeastTail", Vector3.new(0.42 * s, 0.42 * s, 2.6 * s), CFrame.new(0, -0.5 * s, 1.55 * s) * CFrame.Angles(math.rad(24), 0, 0), spec.TorsoColor, Enum.Material.SmoothPlastic)
	elseif archetype == "GolemPedra" then
		-- Golem de pedra viva: blocos rochosos pesados nos ombros e núcleo brilhante no peito
		weldDecor(torso, model, "GolemCore", Vector3.new(0.85 * s, 0.85 * s, 0.25 * s), CFrame.new(0, 0.1 * s, -0.58 * s), spec.AccentColor, Enum.Material.Neon, Enum.PartType.Ball)
		weldDecor(leftArm, model, "RockShoulderL", Vector3.new(1.45 * s, 0.95 * s, 1.45 * s), CFrame.new(-0.15 * s, 0.7 * s, 0), Color3.fromRGB(98, 94, 88), Enum.Material.Slate)
		weldDecor(rightArm, model, "RockShoulderR", Vector3.new(1.45 * s, 0.95 * s, 1.45 * s), CFrame.new(0.15 * s, 0.7 * s, 0), Color3.fromRGB(98, 94, 88), Enum.Material.Slate)
	elseif archetype == "MarioneteSuna" then
		-- Marionete de Suna: faixas de madeira/metal articuladas e cauda de escorpião
		weldDecor(torso, model, "PuppetArmor", Vector3.new(2.14 * s, 1.8 * s, 1.18 * s), CFrame.new(0, 0, 0), Color3.fromRGB(116, 78, 48), Enum.Material.Wood)
		weldDecor(torso, model, "ScorpionTail", Vector3.new(0.32 * s, 0.32 * s, 3.0 * s), CFrame.new(0, 0.75 * s, 1.2 * s) * CFrame.Angles(math.rad(55), 0, 0), Color3.fromRGB(196, 152, 74), Enum.Material.Metal)
		weldDecor(torso, model, "ScorpionStinger", Vector3.new(0.36 * s, 0.36 * s, 0.7 * s), CFrame.new(0, 1.95 * s, 0.35 * s) * CFrame.Angles(math.rad(-25), 0, 0), spec.AccentColor, Enum.Material.Neon)
	elseif archetype == "Lojista" then
		-- Avental comercial + faixa na cabeça
		weldDecor(torso, model, "ShopApron", Vector3.new(2.10 * s, 1.7 * s, 1.12 * s), CFrame.new(0, -0.1 * s, -0.04 * s), Color3.fromRGB(238, 232, 218), Enum.Material.Fabric)
		weldDecor(torso, model, "ShopSash", Vector3.new(2.16 * s, 0.30 * s, 1.16 * s), CFrame.new(0, -0.65 * s, 0), spec.AccentColor, Enum.Material.Fabric)
	elseif archetype == "Viajante" then
		-- Capa de viajante + chapéu cônico shinobi
		weldDecor(head, model, "TravelHat", Vector3.new(2.8 * s, 0.32 * s, 2.8 * s), CFrame.new(0, 0.68 * s, 0), Color3.fromRGB(214, 182, 118), Enum.Material.Wood, Enum.PartType.Cylinder)
		weldDecor(torso, model, "TravelCloak", Vector3.new(2.26 * s, 2.1 * s, 1.24 * s), CFrame.new(0, -0.1 * s, 0.08 * s), spec.TorsoColor, Enum.Material.Fabric)
	elseif archetype == "Mestre" then
		-- Manto de Mestre/Hokage branco com barra flamejante
		weldDecor(torso, model, "MasterCloak", Vector3.new(2.26 * s, 2.2 * s, 1.24 * s), CFrame.new(0, -0.1 * s, 0), Color3.fromRGB(242, 240, 234), Enum.Material.Fabric)
		weldDecor(torso, model, "MasterTrim", Vector3.new(2.30 * s, 0.38 * s, 1.28 * s), CFrame.new(0, -0.92 * s, 0), spec.AccentColor, Enum.Material.Fabric)
	elseif archetype == "Batedor" then
		-- Colete tático da Folha + bolsos + bolsa de kunai na coxa
		weldDecor(torso, model, "VestBody", Vector3.new(2.14 * s, 1.75 * s, 1.14 * s), CFrame.new(0, -0.04 * s, 0), Color3.fromRGB(56, 92, 54), Enum.Material.Fabric)
		weldDecor(torso, model, "VestCollar", Vector3.new(1.5 * s, 0.30 * s, 0.9 * s), CFrame.new(0, 0.92 * s, 0.12 * s), Color3.fromRGB(56, 92, 54), Enum.Material.Fabric)
		weldDecor(rightLeg, model, "KunaiPouch", Vector3.new(0.24 * s, 0.45 * s, 0.34 * s), CFrame.new(0.55 * s, 0.15 * s, 0), Color3.fromRGB(36, 38, 46), Enum.Material.Fabric)
	elseif archetype == "Cacador" then
		-- Cachecol e armadura leve ANBU
		weldDecor(torso, model, "AnbuChest", Vector3.new(2.12 * s, 1.4 * s, 1.14 * s), CFrame.new(0, 0.1 * s, 0), Color3.fromRGB(186, 194, 208), Enum.Material.SmoothPlastic)
		weldDecor(torso, model, "AnbuScarf", Vector3.new(1.7 * s, 0.32 * s, 1.24 * s), CFrame.new(0, 0.94 * s, 0), spec.AccentColor, Enum.Material.Fabric)
	elseif archetype == "Mercenario" then
		-- Ombreiras blindadas e cinto metálico
		weldDecor(leftArm, model, "ShoulderL", Vector3.new(1.18 * s, 0.46 * s, 1.18 * s), CFrame.new(-0.06 * s, 0.78 * s, 0), Color3.fromRGB(152, 118, 82), Enum.Material.Metal)
		weldDecor(rightArm, model, "ShoulderR", Vector3.new(1.18 * s, 0.46 * s, 1.18 * s), CFrame.new(0.06 * s, 0.78 * s, 0), Color3.fromRGB(152, 118, 82), Enum.Material.Metal)
		weldDecor(torso, model, "HeavyBelt", Vector3.new(2.16 * s, 0.32 * s, 1.18 * s), CFrame.new(0, -0.78 * s, 0), Color3.fromRGB(196, 152, 74), Enum.Material.Metal)
	elseif archetype == "Nukenin" or archetype == "BossSannin" then
		-- Manto com gola alta e detalhes rubros/roxos
		local cloakCol = if archetype == "BossSannin" then Color3.fromRGB(52, 28, 76) else Color3.fromRGB(24, 22, 30)
		weldDecor(torso, model, "CloakCollar", Vector3.new(2.26 * s, 0.56 * s, 1.32 * s), CFrame.new(0, 0.96 * s, 0.08 * s), cloakCol, Enum.Material.Fabric)
		weldDecor(torso, model, "CloakBack", Vector3.new(2.3 * s, 2.5 * s, 0.24 * s), CFrame.new(0, -0.25 * s, 0.62 * s) * CFrame.Angles(math.rad(6), 0, 0), cloakCol, Enum.Material.Fabric)
		weldDecor(torso, model, "CloakAccent", Vector3.new(2.18 * s, 0.34 * s, 1.18 * s), CFrame.new(0, -0.72 * s, 0), spec.AccentColor, Enum.Material.Fabric)
	elseif archetype == "BossSeisVias" then
		-- Manto branco/dourado + 5 esferas Gudōdama em arco atrás das costas
		weldDecor(torso, model, "SageCloak", Vector3.new(2.26 * s, 2.2 * s, 1.24 * s), CFrame.new(0, -0.1 * s, 0), Color3.fromRGB(238, 240, 248), Enum.Material.Fabric)
		weldDecor(torso, model, "SageCollar", Vector3.new(2.35 * s, 0.45 * s, 1.35 * s), CFrame.new(0, 0.96 * s, 0.06 * s), Color3.fromRGB(245, 206, 102), Enum.Material.Neon)
		for i = -2, 2 do
			local angle = math.rad(i * 34)
			local ox = math.sin(angle) * 2.4 * s
			local oy = 0.6 * s + math.cos(angle) * 1.8 * s
			weldDecor(torso, model, "Gudodama_" .. tostring(i + 3), Vector3.new(0.75 * s, 0.75 * s, 0.75 * s), CFrame.new(ox, oy, 1.25 * s), Color3.fromRGB(20, 18, 28), Enum.Material.Neon, Enum.PartType.Ball)
		end
	elseif archetype == "BossKyuubi" then
		-- Manto de chakra laranja brilhante + caudas flamejantes atrás
		weldDecor(torso, model, "KyuubiMantle", Vector3.new(2.28 * s, 2.15 * s, 1.26 * s), CFrame.new(0, 0, 0), Color3.fromRGB(255, 118, 34), Enum.Material.Neon)
		for i = -2, 2 do
			local tailYaw = math.rad(i * 22)
			local tailPitch = math.rad(28 + math.abs(i) * 8)
			weldDecor(
				torso,
				model,
				"KyuubiTail_" .. tostring(i + 3),
				Vector3.new(0.45 * s, 0.45 * s, 3.6 * s),
				CFrame.new(i * 0.45 * s, -0.35 * s, 1.9 * s) * CFrame.Angles(tailPitch, tailYaw, 0),
				Color3.fromRGB(255, 134, 38),
				Enum.Material.Neon
			)
		end
	else
		-- Bandido da Folha: faixa simples na cintura
		weldDecor(torso, model, "BeltSash", Vector3.new(2.10 * s, 0.28 * s, 1.12 * s), CFrame.new(0, -0.78 * s, 0), spec.AccentColor, Enum.Material.Fabric)
	end
end

local function createBillboard(head: BasePart, title: string, subtitle: string, accent: Color3, humanoid: Humanoid, isBoss: boolean)
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyStatus"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(if isBoss then 230 else 196, if isBoss then 62 else 56)
	gui.StudsOffset = Vector3.new(0, if isBoss then 3.4 else 2.6, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = if isBoss then 135 else 95
	gui.Parent = head

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 14, 22)
	bg.BackgroundTransparency = 0.16
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 7)
	bc.Parent = bg
	local bs = Instance.new("UIStroke")
	bs.Color = accent
	bs.Thickness = if isBoss then 1.5 else 1.1
	bs.Transparency = 0.35
	bs.Parent = bg

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Position = UDim2.fromOffset(6, 3)
	nameLbl.Size = UDim2.new(1, -12, 0, 17)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBlack
	nameLbl.Text = title
	nameLbl.TextSize = if isBoss then 12 else 11
	nameLbl.TextColor3 = accent
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Parent = bg

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(6, 20)
	subLbl.Size = UDim2.new(1, -12, 0, 13)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamMedium
	subLbl.Text = subtitle
	subLbl.TextSize = 9
	subLbl.TextColor3 = Color3.fromRGB(210, 216, 230)
	subLbl.Parent = bg

	local track = Instance.new("Frame")
	track.Position = UDim2.new(0, 8, 0, 36)
	track.Size = UDim2.new(1, -16, 0, 14)
	track.BackgroundColor3 = Color3.fromRGB(32, 32, 44)
	track.BorderSizePixel = 0
	track.Parent = bg
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0, 4)
	tc.Parent = track

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = if isBoss then accent else Color3.fromRGB(64, 214, 128)
	fill.BorderSizePixel = 0
	fill.Parent = track
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0, 4)
	fc.Parent = fill

	local hpLbl = Instance.new("TextLabel")
	hpLbl.Size = UDim2.fromScale(1, 1)
	hpLbl.BackgroundTransparency = 1
	hpLbl.Font = Enum.Font.GothamBold
	hpLbl.TextSize = 9
	hpLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	hpLbl.TextStrokeTransparency = 0.35
	hpLbl.ZIndex = 2
	hpLbl.Parent = track

	local function refreshHp()
		local maxHp = math.max(1, humanoid.MaxHealth)
		local curHp = math.clamp(humanoid.Health, 0, maxHp)
		local r = curHp / maxHp
		fill.Size = UDim2.fromScale(r, 1)
		if not isBoss then
			fill.BackgroundColor3 = if r > 0.5
				then Color3.fromRGB(64, 214, 128)
				elseif r > 0.25 then Color3.fromRGB(246, 178, 52)
				else Color3.fromRGB(235, 74, 86)
		end
		hpLbl.Text = string.format("%d / %d", math.ceil(curHp), math.ceil(maxHp))
	end
	refreshHp()
	humanoid.HealthChanged:Connect(refreshHp)
end

--------------------------------------------------------------------------------
-- API: Construção do Rig Shinobi R6 articulado
--------------------------------------------------------------------------------

function ShinobiNpcFactory.CreateShinobiModel(spec: NpcBuildSpec, parentFolder: Instance): BuiltShinobiNpc
	local s = spec.Scale or 1.0
	local model = Instance.new("Model")
	model.Name = spec.Name
	model:SetAttribute("IsG2Enemy", true)
	model:SetAttribute("EnemyLevel", spec.Level)
	model:SetAttribute("DummyName", spec.DisplayName)
	if spec.IsBoss then
		model:SetAttribute("IsEndgameBoss", true)
	end

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2 * s, 2 * s, 1 * s)
	root.Transparency = 1
	root.Anchored = false
	root.CanCollide = false
	root.CFrame = CFrame.new(spec.SpawnPosition)
	root.Parent = model

	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Size = Vector3.new(2 * s, 2 * s, 1 * s)
	torso.Color = spec.TorsoColor
	torso.Material = Enum.Material.Fabric
	torso.CFrame = root.CFrame
	torso.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.25 * s, 1.25 * s, 1.25 * s)
	head.Color = spec.SkinColor
	head.CanCollide = false
	head.CFrame = root.CFrame * CFrame.new(0, 1.62 * s, 0)
	head.Parent = model

	local leftArm = Instance.new("Part")
	leftArm.Name = "Left Arm"
	leftArm.Size = Vector3.new(1 * s, 2 * s, 1 * s)
	leftArm.Color = spec.TorsoColor
	leftArm.Material = Enum.Material.Fabric
	leftArm.CanCollide = false
	leftArm.CFrame = root.CFrame * CFrame.new(-1.5 * s, 0, 0)
	leftArm.Parent = model

	local rightArm = Instance.new("Part")
	rightArm.Name = "Right Arm"
	rightArm.Size = Vector3.new(1 * s, 2 * s, 1 * s)
	rightArm.Color = spec.TorsoColor
	rightArm.Material = Enum.Material.Fabric
	rightArm.CanCollide = false
	rightArm.CFrame = root.CFrame * CFrame.new(1.5 * s, 0, 0)
	rightArm.Parent = model

	local leftLeg = Instance.new("Part")
	leftLeg.Name = "Left Leg"
	leftLeg.Size = Vector3.new(1 * s, 2 * s, 1 * s)
	leftLeg.Color = spec.LegColor
	leftLeg.Material = Enum.Material.Fabric
	leftLeg.CanCollide = false
	leftLeg.CFrame = root.CFrame * CFrame.new(-0.5 * s, -2 * s, 0)
	leftLeg.Parent = model

	local rightLeg = Instance.new("Part")
	rightLeg.Name = "Right Leg"
	rightLeg.Size = Vector3.new(1 * s, 2 * s, 1 * s)
	rightLeg.Color = spec.LegColor
	rightLeg.Material = Enum.Material.Fabric
	rightLeg.CanCollide = false
	rightLeg.CFrame = root.CFrame * CFrame.new(0.5 * s, -2 * s, 0)
	rightLeg.Parent = model

	-- Articulações Motor6D padrão R6
	local c0Root = CFrame.new(0, 0, 0)
	local c0Neck = CFrame.new(0, 1.0 * s, 0)
	local c0RSh = CFrame.new(1.0 * s, 0.5 * s, 0)
	local c0LSh = CFrame.new(-1.0 * s, 0.5 * s, 0)
	local c0RHip = CFrame.new(0.5 * s, -1.0 * s, 0)
	local c0LHip = CFrame.new(-0.5 * s, -1.0 * s, 0)

	local motors: NpcMotorSet = {
		rootJoint = createMotor("RootJoint", root, root, torso, c0Root, CFrame.new()),
		neck = createMotor("Neck", torso, torso, head, c0Neck, CFrame.new(0, -0.62 * s, 0)),
		rShoulder = createMotor("Right Shoulder", torso, torso, rightArm, c0RSh, CFrame.new(-0.5 * s, 0.5 * s, 0)),
		lShoulder = createMotor("Left Shoulder", torso, torso, leftArm, c0LSh, CFrame.new(0.5 * s, 0.5 * s, 0)),
		rHip = createMotor("Right Hip", torso, torso, rightLeg, c0RHip, CFrame.new(0, 1.0 * s, 0)),
		lHip = createMotor("Left Hip", torso, torso, leftLeg, c0LHip, CFrame.new(0, 1.0 * s, 0)),
		baseC0 = {
			rootJoint = c0Root,
			neck = c0Neck,
			rShoulder = c0RSh,
			lShoulder = c0LSh,
			rHip = c0RHip,
			lHip = c0LHip,
		},
	}

	attachArchetypeVisuals(model, head, torso, leftArm, rightArm, rightLeg, spec, s)

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.MaxHealth = spec.MaxHealth
	humanoid.Health = spec.MaxHealth
	humanoid.WalkSpeed = spec.WalkSpeed
	humanoid.HipHeight = 2.0 * s
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model

	createBillboard(head, spec.DisplayName, spec.Subtitle, spec.AccentColor, humanoid, spec.IsBoss == true)

	model.PrimaryPart = root
	model.Parent = parentFolder

	return {
		model = model,
		humanoid = humanoid,
		root = root,
		head = head,
		motors = motors,
		busyUntil = 0,
	}
end

--------------------------------------------------------------------------------
-- Animações Motor6D (Corrida, Ataque Rápido, Ataque Forte, Shuriken, Selos, Guarda)
--------------------------------------------------------------------------------

function ShinobiNpcFactory.ResetPose(motors: NpcMotorSet)
	motors.rootJoint.C0 = motors.baseC0.rootJoint
	motors.neck.C0 = motors.baseC0.neck
	motors.rShoulder.C0 = motors.baseC0.rShoulder
	motors.lShoulder.C0 = motors.baseC0.lShoulder
	motors.rHip.C0 = motors.baseC0.rHip
	motors.lHip.C0 = motors.baseC0.lHip
end

function ShinobiNpcFactory.UpdateLocomotionPose(npc: BuiltShinobiNpc, now: number)
	if now < npc.busyUntil or not npc.root.Parent then
		return
	end
	local motors = npc.motors
	if npc.model:GetAttribute("IsDefending") == true then
		motors.rootJoint.C0 = motors.baseC0.rootJoint * CFrame.Angles(math.rad(-10), math.rad(16), 0)
		motors.rShoulder.C0 = motors.baseC0.rShoulder * CFrame.Angles(math.rad(88), math.rad(-26), 0)
		motors.lShoulder.C0 = motors.baseC0.lShoulder * CFrame.Angles(math.rad(88), math.rad(26), 0)
		motors.rHip.C0 = motors.baseC0.rHip * CFrame.Angles(math.rad(-16), 0, 0)
		motors.lHip.C0 = motors.baseC0.lHip * CFrame.Angles(math.rad(16), 0, 0)
		return
	end

	local vel = npc.root.AssemblyLinearVelocity
	local horiz = Vector3.new(vel.X, 0, vel.Z).Magnitude
	if horiz > 1.5 then
		local swing = math.sin(now * 10)
		-- Corrida Shinobi inclinada para frente com braços para trás
		motors.rootJoint.C0 = motors.baseC0.rootJoint * CFrame.Angles(math.rad(-18), 0, 0)
		motors.neck.C0 = motors.baseC0.neck * CFrame.Angles(math.rad(16), 0, 0)
		motors.rShoulder.C0 = motors.baseC0.rShoulder * CFrame.Angles(math.rad(-58), 0, math.rad(14))
		motors.lShoulder.C0 = motors.baseC0.lShoulder * CFrame.Angles(math.rad(-58), 0, math.rad(-14))
		motors.rHip.C0 = motors.baseC0.rHip * CFrame.Angles(math.rad(swing * 44), 0, 0)
		motors.lHip.C0 = motors.baseC0.lHip * CFrame.Angles(math.rad(-swing * 44), 0, 0)
	else
		ShinobiNpcFactory.ResetPose(motors)
	end
end

local function playActionPose(npc: BuiltShinobiNpc, pose: string, duration: number)
	npc.busyUntil = os.clock() + duration
	local m = npc.motors
	if pose == "Light1" then
		m.rootJoint.C0 = m.baseC0.rootJoint * CFrame.Angles(math.rad(-14), math.rad(34), 0)
		m.rShoulder.C0 = m.baseC0.rShoulder * CFrame.Angles(math.rad(96), math.rad(14), 0)
		m.lShoulder.C0 = m.baseC0.lShoulder * CFrame.Angles(math.rad(48), math.rad(-24), 0)
	elseif pose == "Light2" then
		m.rootJoint.C0 = m.baseC0.rootJoint * CFrame.Angles(math.rad(-16), math.rad(-38), 0)
		m.lShoulder.C0 = m.baseC0.lShoulder * CFrame.Angles(math.rad(96), math.rad(-18), 0)
		m.rShoulder.C0 = m.baseC0.rShoulder * CFrame.Angles(math.rad(-20), 0, math.rad(16))
	elseif pose == "HeavyWind" then
		m.rootJoint.C0 = m.baseC0.rootJoint * CFrame.Angles(math.rad(-18), math.rad(-42), 0)
		m.rShoulder.C0 = m.baseC0.rShoulder * CFrame.Angles(math.rad(-44), math.rad(-20), math.rad(24))
		m.lShoulder.C0 = m.baseC0.lShoulder * CFrame.Angles(math.rad(76), 0, 0)
	elseif pose == "HeavyStrike" then
		m.rootJoint.C0 = m.baseC0.rootJoint * CFrame.Angles(math.rad(-24), math.rad(56), 0)
		m.rShoulder.C0 = m.baseC0.rShoulder * CFrame.Angles(math.rad(108), math.rad(22), 0)
		m.lShoulder.C0 = m.baseC0.lShoulder * CFrame.Angles(math.rad(-48), 0, math.rad(-18))
		m.rHip.C0 = m.baseC0.rHip * CFrame.Angles(math.rad(-28), 0, 0)
		m.lHip.C0 = m.baseC0.lHip * CFrame.Angles(math.rad(34), 0, 0)
	elseif pose == "Shuriken" then
		m.rootJoint.C0 = m.baseC0.rootJoint * CFrame.Angles(math.rad(-16), math.rad(46), 0)
		m.rShoulder.C0 = m.baseC0.rShoulder * CFrame.Angles(math.rad(92), math.rad(34), 0)
		m.lShoulder.C0 = m.baseC0.lShoulder * CFrame.Angles(math.rad(-32), 0, math.rad(-16))
	elseif pose == "HandSeals" then
		m.rootJoint.C0 = m.baseC0.rootJoint * CFrame.Angles(math.rad(-8), 0, 0)
		m.rShoulder.C0 = m.baseC0.rShoulder * CFrame.Angles(math.rad(68), math.rad(-36), 0)
		m.lShoulder.C0 = m.baseC0.lShoulder * CFrame.Angles(math.rad(68), math.rad(36), 0)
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
	local toTarget = targetRoot.Position - root.Position
	local flatLook = Vector3.new(toTarget.X, 0, toTarget.Z)
	if flatLook.Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flatLook.Unit)
	end

	if skill == "LightCombo" then
		playActionPose(npc, "Light1", 0.34)
		if toTarget.Magnitude <= 7.5 then
			targetHum:TakeDamage(baseDamage)
		end
		task.delay(0.24, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetHum.Health > 0 then
				playActionPose(npc, "Light2", 0.32)
				if (targetRoot.Position - root.Position).Magnitude <= 7.8 then
					targetHum:TakeDamage(math.round(baseDamage * 1.15))
				end
			end
		end)
	elseif skill == "HeavyStrike" then
		-- Breve telégrafo + golpe pesado com knockback
		playActionPose(npc, "HeavyWind", 0.34)
		task.delay(0.32, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetHum.Health > 0 then
				playActionPose(npc, "HeavyStrike", 0.44)
				local curDelta = targetRoot.Position - root.Position
				if curDelta.Magnitude <= 8.5 then
					targetHum:TakeDamage(math.round(baseDamage * 1.65))
					local pushDir = Vector3.new(curDelta.X, 0, curDelta.Z)
					if pushDir.Magnitude > 0.1 then
						targetRoot.AssemblyLinearVelocity = pushDir.Unit * 44 + Vector3.new(0, 14, 0)
					end
				end
			end
		end)
	elseif skill == "Shuriken" then
		playActionPose(npc, "Shuriken", 0.32)
		local startPos = root.Position + Vector3.new(0, 1.0, 0) + root.CFrame.LookVector * 1.8
		local aimDir = (targetRoot.Position - startPos)
		if aimDir.Magnitude > 0.1 then
			spawnNpcProjectile(npc.model, "Shuriken", startPos, aimDir.Unit, 115, 72, math.max(5, math.round(baseDamage * 0.75)), 2.5)
		end
	elseif skill == "Katon" then
		playActionPose(npc, "HandSeals", 0.45)
		task.delay(0.42, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetRoot.Parent then
				local startPos = root.Position + Vector3.new(0, 1.1, 0) + root.CFrame.LookVector * 2.2
				local aimDir = (targetRoot.Position - startPos)
				if aimDir.Magnitude > 0.1 then
					spawnNpcProjectile(npc.model, "JutsuAoE", startPos, aimDir.Unit, 82, 78, math.round(baseDamage * 1.55), 9.0)
				end
			end
		end)
	elseif skill == "Futon" then
		playActionPose(npc, "HandSeals", 0.38)
		task.delay(0.36, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetHum.Health > 0 then
				local dir = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
				local flatDir = if dir.Magnitude > 0.1 then dir.Unit else root.CFrame.LookVector
				jutsuVFXRemote:FireAllClients("FutonReppushou", root.Position, flatDir, 26)
				if (targetRoot.Position - root.Position).Magnitude <= 26 then
					targetHum:TakeDamage(math.round(baseDamage * 1.25))
					targetRoot.AssemblyLinearVelocity = flatDir * 52 + Vector3.new(0, 15, 0)
				end
			end
		end)
	elseif skill == "PulseAoE" then
		playActionPose(npc, "HandSeals", 0.40)
		task.delay(0.38, function()
			if npc.model.Parent and npc.humanoid.Health > 0 and targetHum.Health > 0 then
				jutsuVFXRemote:FireAllClients("HyugaByakugan", root.Position, 16, nil)
				local d = targetRoot.Position - root.Position
				if d.Magnitude <= 16 then
					targetHum:TakeDamage(math.round(baseDamage * 1.45))
					local push = Vector3.new(d.X, 0, d.Z)
					if push.Magnitude > 0.1 then
						targetRoot.AssemblyLinearVelocity = push.Unit * 48 + Vector3.new(0, 14, 0)
					end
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

-- Loop único de Heartbeat para projéteis dos NPCs (Shurikens e Jutsus AoE)
RunService.Heartbeat:Connect(function(dt: number)
	if #activeProjectiles == 0 then
		return
	end
	local clampedDt = math.min(dt, 0.1)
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
			if hitHum and hitHum.Health > 0 and hitModel ~= p.ownerModel and hitModel:GetAttribute("IsG2Enemy") ~= true then
				hitHum:TakeDamage(p.damage)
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
