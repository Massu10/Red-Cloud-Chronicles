--!strict
-- CharacterCustomizationServer.server.luau
-- Autoridade no servidor para customização de personagem (escala, corpo, pele, roupa base,
-- rosto expressivo via SurfaceGui e cabelos procedurais) sem recriar o Character.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("CharacterCustomizationConfig"))
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))

--------------------------------------------------------------------------------
-- Garantia do RemoteEvent CharacterCustomization via RemotesRegistry
--------------------------------------------------------------------------------

local customRemote = RemotesRegistry.GetOrCreateRemoteEvent(Config.RemoteName)

--------------------------------------------------------------------------------
-- Tipos internos e estado por jogador
--------------------------------------------------------------------------------

type CustomizationProfile = Config.CustomizationProfile
type ScaleLimit = Config.ScaleLimit

type BodyColorsSnapshot = {
	HeadColor3: Color3,
	LeftArmColor3: Color3,
	RightArmColor3: Color3,
	TorsoColor3: Color3,
	LeftLegColor3: Color3,
	RightLegColor3: Color3,
}

type SavedPartVisual = {
	Transparency: number,
	CastShadow: boolean,
}

type OriginalAppearance = {
	character: Model,
	bodyColors: BodyColorsSnapshot?,
	bodyColorsFromInstance: boolean,
	shirts: { [Shirt]: Color3 },
	pants: { [Pants]: Color3 },
	shirtGraphics: { [ShirtGraphic]: Color3 },
	faceDecals: { [Decal]: number },
	headTextureId: string?,
	headMeshTextureId: string?,
	savedHeadSurfaceAppearances: { SurfaceAppearance },
	hairParts: { [BasePart]: SavedPartVisual },
	baseHeadSize: Vector3,
	isR6HeadMesh: boolean,
}

type PlayerCustomState = {
	lastApplyTime: number,
	pendingApply: boolean,
	pendingSyncOnly: boolean,
	generation: number,
	hasLocalEdit: boolean,
	appearanceCache: OriginalAppearance?,
	charAddedConn: RBXScriptConnection?,
	appearanceLoadedConn: RBXScriptConnection?,
}

local playerProfiles: { [Player]: CustomizationProfile } = {}
local playerStates: { [Player]: PlayerCustomState } = {}

--------------------------------------------------------------------------------
-- Helpers de validação, clonagem e sanitização estrita
--------------------------------------------------------------------------------

local CUSTOM_HAIR_FOLDER_NAME = "CustomHair"
local CUSTOM_FACE_GUI_NAME = "CustomFaceGui"
local CUSTOM_FACE_PLATE_NAME = "CustomFacePlate"
local RATE_LIMIT_SECONDS: number = Config.ServerRateLimit or 0.08

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function cloneProfile(source: CustomizationProfile): CustomizationProfile
	return {
		BodyTypeIndex = source.BodyTypeIndex,
		HeightScale = source.HeightScale,
		WidthScale = source.WidthScale,
		DepthScale = source.DepthScale,
		HeadScale = source.HeadScale,
		SkinToneIndex = source.SkinToneIndex,
		FaceIndex = source.FaceIndex,
		EyeColorIndex = source.EyeColorIndex,
		HairStyleIndex = source.HairStyleIndex,
		HairColorIndex = source.HairColorIndex,
		TopColorIndex = source.TopColorIndex,
		BottomColorIndex = source.BottomColorIndex,
	}
end

local function sanitizeScale(rawValue: any, limit: ScaleLimit, fallback: number): number
	local base = if isFiniteNumber(rawValue) then rawValue else fallback
	local clamped = math.clamp(base, limit.Min, limit.Max)
	return math.round(clamped * 100) / 100
end

local function sanitizeIndex(rawValue: any, maxCount: number, fallback: number): number
	local count = math.max(1, maxCount)
	local base = if isFiniteNumber(rawValue) then rawValue else fallback
	return math.clamp(math.floor(base + 0.5), 1, count)
end

local function sanitizeProfile(base: CustomizationProfile, patch: any): CustomizationProfile
	local defaults = Config.DefaultProfile
	local limits = Config.ScaleLimits
	local src = if typeof(patch) == "table" then patch else nil

	local function pick(key: string, currentVal: any): any
		if src and src[key] ~= nil then
			return src[key]
		end
		return currentVal
	end

	return {
		BodyTypeIndex = sanitizeIndex(pick("BodyTypeIndex", base.BodyTypeIndex), #Config.BodyTypes, defaults.BodyTypeIndex),
		HeightScale = sanitizeScale(pick("HeightScale", base.HeightScale), limits.HeightScale, defaults.HeightScale),
		WidthScale = sanitizeScale(pick("WidthScale", base.WidthScale), limits.WidthScale, defaults.WidthScale),
		DepthScale = sanitizeScale(pick("DepthScale", base.DepthScale), limits.DepthScale, defaults.DepthScale),
		HeadScale = 1.0,
		SkinToneIndex = sanitizeIndex(pick("SkinToneIndex", base.SkinToneIndex), #Config.SkinTones, defaults.SkinToneIndex),
		FaceIndex = sanitizeIndex(pick("FaceIndex", base.FaceIndex), #Config.Faces, defaults.FaceIndex),
		EyeColorIndex = sanitizeIndex(pick("EyeColorIndex", base.EyeColorIndex), #Config.EyeColors, defaults.EyeColorIndex),
		HairStyleIndex = sanitizeIndex(pick("HairStyleIndex", base.HairStyleIndex), #Config.HairStyles, defaults.HairStyleIndex),
		HairColorIndex = sanitizeIndex(pick("HairColorIndex", base.HairColorIndex), #Config.HairColors, defaults.HairColorIndex),
		TopColorIndex = sanitizeIndex(pick("TopColorIndex", base.TopColorIndex), #Config.OutfitColors, defaults.TopColorIndex),
		BottomColorIndex = sanitizeIndex(pick("BottomColorIndex", base.BottomColorIndex), #Config.OutfitColors, defaults.BottomColorIndex),
	}
end

local function getOrCreateState(player: Player): PlayerCustomState
	local state = playerStates[player]
	if not state then
		state = {
			lastApplyTime = -100,
			pendingApply = false,
			pendingSyncOnly = false,
			generation = 0,
			hasLocalEdit = false,
			appearanceCache = nil,
			charAddedConn = nil,
			appearanceLoadedConn = nil,
		}
		playerStates[player] = state
	end
	return state
end

local function getOrCreateProfile(player: Player): CustomizationProfile
	local profile = playerProfiles[player]
	if not profile then
		profile = cloneProfile(Config.DefaultProfile)
		playerProfiles[player] = profile
	end
	return profile
end

--------------------------------------------------------------------------------
-- Captura e cache de aparência original do avatar
--------------------------------------------------------------------------------

local function isHairAccessory(instance: Instance): boolean
	if not instance:IsA("Accessory") then
		return false
	end
	if instance.AccessoryType == Enum.AccessoryType.Hair then
		return true
	end
	local handle = instance:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") then
		if handle:FindFirstChild("HairAttachment") or handle:FindFirstChild("HairAttachment", true) then
			return true
		end
	end
	local lowerName = string.lower(instance.Name)
	if string.find(lowerName, "hair", 1, true) ~= nil or string.find(lowerName, "cabelo", 1, true) ~= nil then
		return true
	end
	return false
end

local function getPartColorFallback(character: Model, partName: string, fallback: Color3): Color3
	local part = character:FindFirstChild(partName)
	if part and part:IsA("BasePart") then
		return part.Color
	end
	return fallback
end

local function saveBodyColorsAttributes(character: Model, snapshot: BodyColorsSnapshot)
	character:SetAttribute("OriginalBodyColors", true)
	character:SetAttribute("OriginalBodyColor_Head", snapshot.HeadColor3)
	character:SetAttribute("OriginalBodyColor_LeftArm", snapshot.LeftArmColor3)
	character:SetAttribute("OriginalBodyColor_RightArm", snapshot.RightArmColor3)
	character:SetAttribute("OriginalBodyColor_Torso", snapshot.TorsoColor3)
	character:SetAttribute("OriginalBodyColor_LeftLeg", snapshot.LeftLegColor3)
	character:SetAttribute("OriginalBodyColor_RightLeg", snapshot.RightLegColor3)
end

local function captureOriginalAppearance(state: PlayerCustomState, character: Model, humanoid: Humanoid, head: BasePart): OriginalAppearance
	local cache = state.appearanceCache
	if not cache or cache.character ~= character then
		local headScaleNv = humanoid:FindFirstChild("HeadScale")
		local initialHeadScale = 1.0
		if headScaleNv and headScaleNv:IsA("NumberValue") and headScaleNv.Value > 0.1 then
			initialHeadScale = headScaleNv.Value
		end

		local headMesh = head:FindFirstChildOfClass("SpecialMesh")
		local isR6HeadMesh = (humanoid.RigType == Enum.HumanoidRigType.R6)
			or (headMesh ~= nil and headMesh.MeshType == Enum.MeshType.Head)

		cache = {
			character = character,
			bodyColors = nil,
			bodyColorsFromInstance = false,
			shirts = {},
			pants = {},
			shirtGraphics = {},
			faceDecals = {},
			headTextureId = if head:IsA("MeshPart") then head.TextureID else nil,
			headMeshTextureId = if headMesh then headMesh.TextureId else nil,
			savedHeadSurfaceAppearances = {},
			hairParts = {},
			baseHeadSize = head.Size / initialHeadScale,
			isR6HeadMesh = isR6HeadMesh,
		}
		state.appearanceCache = cache
	end

	-- Captura BodyColors original na primeira vez em que estiver presente (ignora fallback criado por este script)
	if not cache.bodyColors then
		local realBc: BodyColors? = nil
		for _, child in character:GetChildren() do
			if child:IsA("BodyColors") and child:GetAttribute("CreatedByCustomization") ~= true then
				realBc = child
				break
			end
		end
		if realBc then
			local snapshot: BodyColorsSnapshot = {
				HeadColor3 = realBc.HeadColor3,
				LeftArmColor3 = realBc.LeftArmColor3,
				RightArmColor3 = realBc.RightArmColor3,
				TorsoColor3 = realBc.TorsoColor3,
				LeftLegColor3 = realBc.LeftLegColor3,
				RightLegColor3 = realBc.RightLegColor3,
			}
			cache.bodyColors = snapshot
			cache.bodyColorsFromInstance = true
			saveBodyColorsAttributes(character, snapshot)
		end
	elseif not cache.bodyColorsFromInstance then
		for _, child in character:GetChildren() do
			if child:IsA("BodyColors") and child:GetAttribute("CreatedByCustomization") ~= true then
				local snapshot: BodyColorsSnapshot = {
					HeadColor3 = child.HeadColor3,
					LeftArmColor3 = child.LeftArmColor3,
					RightArmColor3 = child.RightArmColor3,
					TorsoColor3 = child.TorsoColor3,
					LeftLegColor3 = child.LeftLegColor3,
					RightLegColor3 = child.RightLegColor3,
				}
				cache.bodyColors = snapshot
				cache.bodyColorsFromInstance = true
				saveBodyColorsAttributes(character, snapshot)
				-- Remove fallback temporário para evitar BodyColors duplicado
				for _, other in character:GetChildren() do
					if other:IsA("BodyColors") and other:GetAttribute("CreatedByCustomization") == true then
						other:Destroy()
					end
				end
				break
			end
		end
	end

	-- Captura roupas 2D (Color3 original) e acessórios de cabelo (sem sobrescrever itens já salvos)
	for _, child in character:GetChildren() do
		if child:IsA("Shirt") then
			if cache.shirts[child] == nil then
				cache.shirts[child] = child.Color3
			end
		elseif child:IsA("Pants") then
			if cache.pants[child] == nil then
				cache.pants[child] = child.Color3
			end
		elseif child:IsA("ShirtGraphic") then
			if cache.shirtGraphics[child] == nil then
				cache.shirtGraphics[child] = child.Color3
			end
		elseif isHairAccessory(child) then
			for _, desc in child:GetDescendants() do
				if desc:IsA("BasePart") and cache.hairParts[desc] == nil then
					cache.hairParts[desc] = {
						Transparency = desc.Transparency,
						CastShadow = desc.CastShadow,
					}
				end
			end
		end
	end

	-- Captura todos os Decals e SurfaceAppearances presentes na Head (Dynamic Heads / MeshPart)
	for _, desc in head:GetDescendants() do
		if desc:IsA("Decal") and desc.Name ~= CUSTOM_FACE_GUI_NAME then
			if cache.faceDecals[desc] == nil then
				cache.faceDecals[desc] = desc.Transparency
			end
		end
	end
	if head:IsA("MeshPart") and (cache.headTextureId == nil or cache.headTextureId == "") and head.TextureID ~= "" then
		cache.headTextureId = head.TextureID
	end
	if #cache.savedHeadSurfaceAppearances == 0 then
		for _, child in head:GetChildren() do
			if child:IsA("SurfaceAppearance") then
				local okClone, cloned = pcall(function()
					return child:Clone()
				end)
				if okClone and cloned and cloned:IsA("SurfaceAppearance") then
					table.insert(cache.savedHeadSurfaceAppearances, cloned)
				end
			end
		end
	end

	return cache
end

local function ensureBodyColorsSnapshot(cache: OriginalAppearance, character: Model, head: BasePart): BodyColorsSnapshot
	if cache.bodyColors then
		return cache.bodyColors
	end

	local headColor = head.Color
	local torsoColor = getPartColorFallback(character, "UpperTorso", getPartColorFallback(character, "Torso", headColor))
	local leftArmColor = getPartColorFallback(character, "LeftUpperArm", getPartColorFallback(character, "Left Arm", headColor))
	local rightArmColor = getPartColorFallback(character, "RightUpperArm", getPartColorFallback(character, "Right Arm", headColor))
	local leftLegColor = getPartColorFallback(character, "LeftUpperLeg", getPartColorFallback(character, "Left Leg", torsoColor))
	local rightLegColor = getPartColorFallback(character, "RightUpperLeg", getPartColorFallback(character, "Right Leg", torsoColor))

	local snapshot: BodyColorsSnapshot = {
		HeadColor3 = headColor,
		LeftArmColor3 = leftArmColor,
		RightArmColor3 = rightArmColor,
		TorsoColor3 = torsoColor,
		LeftLegColor3 = leftLegColor,
		RightLegColor3 = rightLegColor,
	}
	cache.bodyColors = snapshot
	saveBodyColorsAttributes(character, snapshot)
	return snapshot
end

--------------------------------------------------------------------------------
-- 1. Escalas e tipo de corpo
--------------------------------------------------------------------------------

local function setOrCreateScaleValue(humanoid: Humanoid, name: string, targetValue: number)
	local nv = humanoid:FindFirstChild(name)
	if not nv or not nv:IsA("NumberValue") then
		if nv then
			nv:Destroy()
		end
		local created = Instance.new("NumberValue")
		created.Name = name
		created.Value = targetValue
		created.Parent = humanoid
		return
	end
	if math.abs(nv.Value - targetValue) > 0.0005 then
		nv.Value = targetValue
	end
end

local function applyBodyScales(character: Model, humanoid: Humanoid, profile: CustomizationProfile)
	local bodyType = Config.BodyTypes[profile.BodyTypeIndex] or Config.BodyTypes[3]
	local targetHeight = profile.HeightScale
	local targetWidth = math.round(profile.WidthScale * bodyType.WidthMult * 1000) / 1000
	local targetDepth = math.round(profile.DepthScale * bodyType.DepthMult * 1000) / 1000
	local targetHead = 1.0
	local targetProportion = bodyType.Proportion

	-- Atributos sempre atualizados (compatível com R6 e R15)
	character:SetAttribute("CustomBodyType", bodyType.Id)
	character:SetAttribute("CustomHeightScale", targetHeight)
	character:SetAttribute("CustomWidthScale", targetWidth)
	character:SetAttribute("CustomDepthScale", targetDepth)
	character:SetAttribute("CustomHeadScale", targetHead)
	character:SetAttribute("CustomProportionScale", targetProportion)

	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		setOrCreateScaleValue(humanoid, "BodyHeightScale", targetHeight)
		setOrCreateScaleValue(humanoid, "BodyWidthScale", targetWidth)
		setOrCreateScaleValue(humanoid, "BodyDepthScale", targetDepth)
		setOrCreateScaleValue(humanoid, "HeadScale", targetHead)
		setOrCreateScaleValue(humanoid, "BodyProportionScale", targetProportion)
	end
end

--------------------------------------------------------------------------------
-- 2. Tom de pele e roupa base (BodyColors + ocultar/restaurar Shirt/Pants)
--------------------------------------------------------------------------------

local function setPartColorIfPresent(character: Model, partName: string, color: Color3)
	local part = character:FindFirstChild(partName)
	if part and part:IsA("BasePart") then
		part.Color = color
	end
end

local function applyBodyAndOutfitColors(
	character: Model,
	humanoid: Humanoid,
	head: BasePart,
	cache: OriginalAppearance,
	profile: CustomizationProfile
)
	local skinCfg = Config.SkinTones[profile.SkinToneIndex]
	local topCfg = Config.OutfitColors[profile.TopColorIndex]
	local bottomCfg = Config.OutfitColors[profile.BottomColorIndex]

	local skinIsCustom = (profile.SkinToneIndex > 1) and (skinCfg ~= nil) and (skinCfg.IsDefault ~= true)
	local topIsCustom = (profile.TopColorIndex > 1) and (topCfg ~= nil) and (topCfg.IsDefault ~= true)
	local bottomIsCustom = (profile.BottomColorIndex > 1) and (bottomCfg ~= nil) and (bottomCfg.IsDefault ~= true)

	-- Garante captura de roupas 2D adicionadas após a criação inicial do personagem
	local has2DShirt = false
	local has2DPants = false
	for _, child in character:GetChildren() do
		if child:IsA("Shirt") then
			if cache.shirts[child] == nil then
				cache.shirts[child] = child.Color3
			end
			if child.ShirtTemplate ~= "" then
				has2DShirt = true
			end
		elseif child:IsA("Pants") then
			if cache.pants[child] == nil then
				cache.pants[child] = child.Color3
			end
			if child.PantsTemplate ~= "" then
				has2DPants = true
			end
		elseif child:IsA("ShirtGraphic") then
			if cache.shirtGraphics[child] == nil then
				cache.shirtGraphics[child] = child.Color3
			end
		end
	end

	local bc = character:FindFirstChildOfClass("BodyColors")
	local needsCustomBodyColors = skinIsCustom or (topIsCustom and not has2DShirt) or (bottomIsCustom and not has2DPants)

	if bc or needsCustomBodyColors then
		local origColors = ensureBodyColorsSnapshot(cache, character, head)
		if not bc then
			local created = Instance.new("BodyColors")
			created:SetAttribute("CreatedByCustomization", true)
			created.Parent = character
			bc = created
		end

		local skinColor = if skinIsCustom and skinCfg then skinCfg.Color else origColors.HeadColor3
		local topBodyColor = if (not has2DShirt) and topIsCustom and topCfg then topCfg.Color else nil
		local bottomBodyColor = if (not has2DPants) and bottomIsCustom and bottomCfg then bottomCfg.Color else nil

		local bodyColors = bc :: BodyColors
		bodyColors.HeadColor3 = if skinIsCustom and skinCfg then skinCfg.Color else origColors.HeadColor3
		bodyColors.TorsoColor3 = topBodyColor or (if skinIsCustom then skinColor else origColors.TorsoColor3)
		bodyColors.LeftArmColor3 = topBodyColor or (if skinIsCustom then skinColor else origColors.LeftArmColor3)
		bodyColors.RightArmColor3 = topBodyColor or (if skinIsCustom then skinColor else origColors.RightArmColor3)
		bodyColors.LeftLegColor3 = bottomBodyColor or (if skinIsCustom then skinColor else origColors.LeftLegColor3)
		bodyColors.RightLegColor3 = bottomBodyColor or (if skinIsCustom then skinColor else origColors.RightLegColor3)

		-- Em R15, mantém mãos com tom de pele e LowerTorso alinhado ao BodyColors sem roupa 2D
		if humanoid.RigType == Enum.HumanoidRigType.R15 then
			local leftHandColor = if skinIsCustom then skinColor else origColors.LeftArmColor3
			local rightHandColor = if skinIsCustom then skinColor else origColors.RightArmColor3
			local lowerTorsoColor = bottomBodyColor or topBodyColor or (if skinIsCustom then skinColor else origColors.TorsoColor3)
			setPartColorIfPresent(character, "LeftHand", leftHandColor)
			setPartColorIfPresent(character, "RightHand", rightHandColor)
			setPartColorIfPresent(character, "LowerTorso", lowerTorsoColor)
		end
	end

	-- Tinge Shirt/ShirtGraphic via Color3 (NUNCA limpa ShirtTemplate/Graphic nem destrói a peça)
	local targetTopColor = if topIsCustom and topCfg then topCfg.Color else Color3.new(1, 1, 1)
	for shirt, _ in cache.shirts do
		if shirt.Parent then
			shirt.Color3 = targetTopColor
		end
	end
	for graphic, _ in cache.shirtGraphics do
		if graphic.Parent then
			graphic.Color3 = targetTopColor
		end
	end

	-- Tinge Pants via Color3 (NUNCA limpa PantsTemplate nem destrói a peça)
	local targetBottomColor = if bottomIsCustom and bottomCfg then bottomCfg.Color else Color3.new(1, 1, 1)
	for pants, _ in cache.pants do
		if pants.Parent then
			pants.Color3 = targetBottomColor
		end
	end
end

--------------------------------------------------------------------------------
-- 3. Rosto expressivo customizado (SurfaceGui na face Front da Head)
--------------------------------------------------------------------------------

type FaceRecipe = {
	eyeHeight: number,
	eyeY: number,
	eyelidThickness: number,
	pupilScale: number,
	browY: number,
	leftBrowRot: number,
	rightBrowRot: number,
	browHeight: number,
	mouthStyle: string,
}

local FACE_RECIPES: { [string]: FaceRecipe } = {
	Determinado = {
		eyeHeight = 40,
		eyeY = 0.49,
		eyelidThickness = 7,
		pupilScale = 0.56,
		browY = 0.35,
		leftBrowRot = 12,
		rightBrowRot = -12,
		browHeight = 9,
		mouthStyle = "SmirkGrin",
	},
	Serio = {
		eyeHeight = 28,
		eyeY = 0.50,
		eyelidThickness = 8,
		pupilScale = 0.52,
		browY = 0.37,
		leftBrowRot = 8,
		rightBrowRot = -8,
		browHeight = 9,
		mouthStyle = "FlatFirm",
	},
	Sorridente = {
		eyeHeight = 44,
		eyeY = 0.49,
		eyelidThickness = 5,
		pupilScale = 0.62,
		browY = 0.31,
		leftBrowRot = -7,
		rightBrowRot = 7,
		browHeight = 8,
		mouthStyle = "HappySmile",
	},
	Calmo = {
		eyeHeight = 25,
		eyeY = 0.51,
		eyelidThickness = 6,
		pupilScale = 0.56,
		browY = 0.34,
		leftBrowRot = 0,
		rightBrowRot = 0,
		browHeight = 7,
		mouthStyle = "GentleCurve",
	},
	Feroz = {
		eyeHeight = 30,
		eyeY = 0.50,
		eyelidThickness = 9,
		pupilScale = 0.42,
		browY = 0.35,
		leftBrowRot = 22,
		rightBrowRot = -22,
		browHeight = 10,
		mouthStyle = "FierceGrit",
	},
	Misterioso = {
		eyeHeight = 22,
		eyeY = 0.51,
		eyelidThickness = 8,
		pupilScale = 0.46,
		browY = 0.36,
		leftBrowRot = 6,
		rightBrowRot = -10,
		browHeight = 7,
		mouthStyle = "SubtleSmirk",
	},
}

local function addUICorner(parent: GuiObject, radiusScale: number, radiusOffset: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(radiusScale, radiusOffset or 0)
	corner.Parent = parent
end

local function clearCustomFace(character: Model, head: BasePart)
	for _, desc in head:GetDescendants() do
		if desc.Name == CUSTOM_FACE_GUI_NAME or desc.Name == CUSTOM_FACE_PLATE_NAME then
			desc:Destroy()
		end
	end
	for _, child in character:GetChildren() do
		if child.Name == CUSTOM_FACE_GUI_NAME or child.Name == CUSTOM_FACE_PLATE_NAME then
			child:Destroy()
		end
	end
end

local function applyCustomFace(
	character: Model,
	_humanoid: Humanoid,
	head: BasePart,
	cache: OriginalAppearance,
	profile: CustomizationProfile
)
	clearCustomFace(character, head)

	local faceCfg = Config.Faces[profile.FaceIndex]
	local useCustomFace = (profile.FaceIndex > 1) and (faceCfg ~= nil) and (faceCfg.Id ~= "Avatar")

	if not useCustomFace or not faceCfg then
		for decal, origTransparency in cache.faceDecals do
			if decal.Parent then
				decal.Transparency = origTransparency
			end
		end
		if head:IsA("MeshPart") and cache.headTextureId ~= nil then
			head.TextureID = cache.headTextureId
		end
		local headMesh = head:FindFirstChildOfClass("SpecialMesh")
		if headMesh and cache.headMeshTextureId ~= nil then
			headMesh.TextureId = cache.headMeshTextureId
		end
		if #cache.savedHeadSurfaceAppearances > 0 and not head:FindFirstChildOfClass("SurfaceAppearance") then
			for _, savedSa in cache.savedHeadSurfaceAppearances do
				local okClone, restored = pcall(function()
					return savedSa:Clone()
				end)
				if okClone and restored then
					restored.Parent = head
				end
			end
		end
		return
	end

	-- Captura e oculta TODOS os Decals, Texturas e SurfaceAppearances da Head (Dynamic Heads / MeshPart)
	for _, desc in head:GetDescendants() do
		if desc:IsA("Decal") then
			if cache.faceDecals[desc] == nil then
				cache.faceDecals[desc] = desc.Transparency
			end
			desc.Transparency = 1
		elseif desc:IsA("Texture") then
			desc.Transparency = 1
		end
	end
	if head:IsA("MeshPart") then
		if (cache.headTextureId == nil or cache.headTextureId == "") and head.TextureID ~= "" then
			cache.headTextureId = head.TextureID
		end
		head.TextureID = ""
	end
	local headMesh = head:FindFirstChildOfClass("SpecialMesh")
	if headMesh then
		if (cache.headMeshTextureId == nil or cache.headMeshTextureId == "") and headMesh.TextureId ~= "" then
			cache.headMeshTextureId = headMesh.TextureId
		end
		headMesh.TextureId = ""
	end
	for _, child in head:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			if #cache.savedHeadSurfaceAppearances == 0 then
				local okClone, cloned = pcall(function()
					return child:Clone()
				end)
				if okClone and cloned and cloned:IsA("SurfaceAppearance") then
					table.insert(cache.savedHeadSurfaceAppearances, cloned)
				end
			end
			child:Destroy()
		end
	end

	local recipe = FACE_RECIPES[faceCfg.Id] or FACE_RECIPES.Determinado
	local eyeCfg = Config.EyeColors[profile.EyeColorIndex] or Config.EyeColors[1]
	local eyeColor = if faceCfg.Id == "OlharUchiha"
		then Color3.fromRGB(226, 34, 44)
		elseif faceCfg.Id == "OlharHyuga" then Color3.fromRGB(232, 226, 248)
		else eyeCfg.Color

	-- Placa invisível ultrafina logo à frente da face para evitar Z-clipping em R6 (SpecialMesh) e cabeças curvas R15
	local targetHeadScale = 1.0
	local frontOffset: number
	local plateWidth: number
	local plateHeight: number
	if cache.isR6HeadMesh then
		frontOffset = 0.635
		plateWidth = 1.04
		plateHeight = 1.04
	else
		frontOffset = math.max(cache.baseHeadSize.Z * 0.5 * targetHeadScale, 0.56 * targetHeadScale) + 0.015
		plateWidth = cache.baseHeadSize.X * 0.86 * targetHeadScale
		plateHeight = cache.baseHeadSize.Y * 0.86 * targetHeadScale
	end

	local facePlate = Instance.new("Part")
	facePlate.Name = CUSTOM_FACE_PLATE_NAME
	facePlate.Size = Vector3.new(plateWidth, plateHeight, 0.02)
	facePlate.Transparency = 1
	facePlate.CanCollide = false
	facePlate.CanQuery = false
	facePlate.CanTouch = false
	facePlate.Massless = true
	facePlate.CastShadow = false
	facePlate.CFrame = head.CFrame * CFrame.new(0, 0, -frontOffset)
	facePlate.Parent = character

	local plateWeld = Instance.new("WeldConstraint")
	plateWeld.Part0 = head
	plateWeld.Part1 = facePlate
	plateWeld.Parent = facePlate

	local gui = Instance.new("SurfaceGui")
	gui.Name = CUSTOM_FACE_GUI_NAME
	gui.Face = Enum.NormalId.Front
	gui.Adornee = facePlate
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(256, 256)
	gui.LightInfluence = 0.35
	gui.AlwaysOnTop = false
	gui.ClipsDescendants = false
	gui.Parent = head

	local darkInk = Color3.fromRGB(22, 20, 26)
	local scleraColor = Color3.fromRGB(248, 250, 255)
	local browColor = (Config.HairColors[profile.HairColorIndex] or Config.HairColors[1]).Color
	-- Sobrancelha levemente escurecida para manter leitura clara mesmo em cabelos claros
	local browInk = browColor:Lerp(darkInk, 0.35)

	local function buildEye(xScale: number, side: number)
		local eyeWidth = 58
		local eyeHeight = recipe.eyeHeight

		local eyeFrame = Instance.new("Frame")
		eyeFrame.Name = if side < 0 then "LeftEye" else "RightEye"
		eyeFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		eyeFrame.Position = UDim2.fromScale(xScale, recipe.eyeY)
		eyeFrame.Size = UDim2.fromOffset(eyeWidth, eyeHeight)
		eyeFrame.BackgroundColor3 = scleraColor
		eyeFrame.BorderSizePixel = 0
		eyeFrame.ClipsDescendants = true
		eyeFrame.Parent = gui
		addUICorner(eyeFrame, 0.38, 0)

		local eyeStroke = Instance.new("UIStroke")
		eyeStroke.Color = darkInk
		eyeStroke.Thickness = 2.6
		eyeStroke.Parent = eyeFrame

		-- Íris na cor escolhida
		local irisDiameter = math.clamp(math.floor(eyeHeight * 0.88), 22, 38)
		local iris = Instance.new("Frame")
		iris.Name = "Iris"
		iris.AnchorPoint = Vector2.new(0.5, 0.5)
		iris.Position = UDim2.fromScale(0.5, 0.54)
		iris.Size = UDim2.fromOffset(irisDiameter, math.floor(irisDiameter * 1.06))
		iris.BackgroundColor3 = eyeColor
		iris.BorderSizePixel = 0
		iris.Parent = eyeFrame
		addUICorner(iris, 1, 0)

		local irisStroke = Instance.new("UIStroke")
		irisStroke.Color = eyeColor:Lerp(darkInk, 0.55)
		irisStroke.Thickness = 2
		irisStroke.Parent = iris

		-- Pupila central
		local pupilSize = math.max(8, math.floor(irisDiameter * recipe.pupilScale))
		local pupil = Instance.new("Frame")
		pupil.Name = "Pupil"
		pupil.AnchorPoint = Vector2.new(0.5, 0.5)
		pupil.Position = UDim2.fromScale(0.5, 0.5)
		pupil.Size = UDim2.fromOffset(pupilSize, pupilSize)
		pupil.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
		pupil.BorderSizePixel = 0
		pupil.Parent = iris
		addUICorner(pupil, 1, 0)

		-- Brilho especular superior (visual anime)
		local shine = Instance.new("Frame")
		shine.Name = "Highlight"
		shine.AnchorPoint = Vector2.new(0.5, 0.5)
		shine.Position = UDim2.fromScale(0.32, 0.28)
		shine.Size = UDim2.fromOffset(math.max(6, math.floor(irisDiameter * 0.30)), math.max(6, math.floor(irisDiameter * 0.30)))
		shine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		shine.BorderSizePixel = 0
		shine.ZIndex = 3
		shine.Parent = iris
		addUICorner(shine, 1, 0)

		local subShine = Instance.new("Frame")
		subShine.AnchorPoint = Vector2.new(0.5, 0.5)
		subShine.Position = UDim2.fromScale(0.68, 0.72)
		subShine.Size = UDim2.fromOffset(5, 5)
		subShine.BackgroundColor3 = Color3.fromRGB(240, 246, 255)
		subShine.BackgroundTransparency = 0.25
		subShine.BorderSizePixel = 0
		subShine.ZIndex = 3
		subShine.Parent = iris
		addUICorner(subShine, 1, 0)

		-- Pálpebra / cílio superior marcante
		local upperLid = Instance.new("Frame")
		upperLid.Name = "UpperLid"
		upperLid.AnchorPoint = Vector2.new(0.5, 0.5)
		upperLid.Position = UDim2.fromScale(xScale, recipe.eyeY - (eyeHeight / 256) * 0.48)
		upperLid.Size = UDim2.fromOffset(eyeWidth + 8, recipe.eyelidThickness)
		upperLid.BackgroundColor3 = darkInk
		upperLid.BorderSizePixel = 0
		upperLid.Rotation = if side < 0 then recipe.leftBrowRot * 0.3 else recipe.rightBrowRot * 0.3
		upperLid.ZIndex = 4
		upperLid.Parent = gui
		addUICorner(upperLid, 1, 0)

		-- Sobrancelha com ângulo próprio da expressão
		local brow = Instance.new("Frame")
		brow.Name = if side < 0 then "LeftBrow" else "RightBrow"
		brow.AnchorPoint = Vector2.new(0.5, 0.5)
		brow.Position = UDim2.fromScale(xScale, recipe.browY)
		brow.Size = UDim2.fromOffset(62, recipe.browHeight)
		brow.BackgroundColor3 = browInk
		brow.BorderSizePixel = 0
		brow.Rotation = if side < 0 then recipe.leftBrowRot else recipe.rightBrowRot
		brow.ZIndex = 5
		brow.Parent = gui
		addUICorner(brow, 0.45, 0)
	end

	buildEye(0.31, -1)
	buildEye(0.69, 1)

	-- Nariz sutil estilizado
	local nose = Instance.new("Frame")
	nose.Name = "Nose"
	nose.AnchorPoint = Vector2.new(0.5, 0.5)
	nose.Position = UDim2.fromScale(0.5, 0.625)
	nose.Size = UDim2.fromOffset(5, 9)
	nose.BackgroundColor3 = darkInk
	nose.BackgroundTransparency = 0.58
	nose.BorderSizePixel = 0
	nose.Parent = gui
	addUICorner(nose, 1, 0)

	-- Boca estilizada por expressão
	if recipe.mouthStyle == "SmirkGrin" then
		local mouth = Instance.new("Frame")
		mouth.Name = "Mouth"
		mouth.AnchorPoint = Vector2.new(0.5, 0.5)
		mouth.Position = UDim2.fromScale(0.51, 0.745)
		mouth.Size = UDim2.fromOffset(56, 7)
		mouth.BackgroundColor3 = darkInk
		mouth.BorderSizePixel = 0
		mouth.Rotation = -7
		mouth.Parent = gui
		addUICorner(mouth, 1, 0)

		local tip = Instance.new("Frame")
		tip.AnchorPoint = Vector2.new(0.5, 0.5)
		tip.Position = UDim2.fromScale(0.95, 0.25)
		tip.Size = UDim2.fromOffset(14, 6)
		tip.BackgroundColor3 = darkInk
		tip.BorderSizePixel = 0
		tip.Rotation = -28
		tip.Parent = mouth
		addUICorner(tip, 1, 0)
	elseif recipe.mouthStyle == "FlatFirm" then
		local mouth = Instance.new("Frame")
		mouth.Name = "Mouth"
		mouth.AnchorPoint = Vector2.new(0.5, 0.5)
		mouth.Position = UDim2.fromScale(0.5, 0.75)
		mouth.Size = UDim2.fromOffset(48, 6)
		mouth.BackgroundColor3 = darkInk
		mouth.BorderSizePixel = 0
		mouth.Parent = gui
		addUICorner(mouth, 1, 0)
	elseif recipe.mouthStyle == "HappySmile" then
		local mouth = Instance.new("Frame")
		mouth.Name = "Mouth"
		mouth.AnchorPoint = Vector2.new(0.5, 0.5)
		mouth.Position = UDim2.fromScale(0.5, 0.75)
		mouth.Size = UDim2.fromOffset(66, 26)
		mouth.BackgroundColor3 = Color3.fromRGB(196, 68, 72)
		mouth.BorderSizePixel = 0
		mouth.ClipsDescendants = true
		mouth.Parent = gui
		addUICorner(mouth, 0.55, 0)

		local mouthStroke = Instance.new("UIStroke")
		mouthStroke.Color = darkInk
		mouthStroke.Thickness = 3
		mouthStroke.Parent = mouth

		local teeth = Instance.new("Frame")
		teeth.AnchorPoint = Vector2.new(0.5, 0)
		teeth.Position = UDim2.fromScale(0.5, 0)
		teeth.Size = UDim2.new(1, 0, 0, 9)
		teeth.BackgroundColor3 = Color3.fromRGB(252, 252, 255)
		teeth.BorderSizePixel = 0
		teeth.Parent = mouth
	elseif recipe.mouthStyle == "GentleCurve" then
		local left = Instance.new("Frame")
		left.Name = "MouthLeft"
		left.AnchorPoint = Vector2.new(0.5, 0.5)
		left.Position = UDim2.fromScale(0.455, 0.745)
		left.Size = UDim2.fromOffset(22, 5)
		left.BackgroundColor3 = darkInk
		left.BorderSizePixel = 0
		left.Rotation = 12
		left.Parent = gui
		addUICorner(left, 1, 0)

		local right = Instance.new("Frame")
		right.Name = "MouthRight"
		right.AnchorPoint = Vector2.new(0.5, 0.5)
		right.Position = UDim2.fromScale(0.545, 0.745)
		right.Size = UDim2.fromOffset(22, 5)
		right.BackgroundColor3 = darkInk
		right.BorderSizePixel = 0
		right.Rotation = -12
		right.Parent = gui
		addUICorner(right, 1, 0)
	elseif recipe.mouthStyle == "FierceGrit" then
		local mouth = Instance.new("Frame")
		mouth.Name = "Mouth"
		mouth.AnchorPoint = Vector2.new(0.5, 0.5)
		mouth.Position = UDim2.fromScale(0.5, 0.75)
		mouth.Size = UDim2.fromOffset(72, 20)
		mouth.BackgroundColor3 = Color3.fromRGB(248, 248, 252)
		mouth.BorderSizePixel = 0
		mouth.Parent = gui
		addUICorner(mouth, 0.35, 0)

		local mouthStroke = Instance.new("UIStroke")
		mouthStroke.Color = darkInk
		mouthStroke.Thickness = 3.5
		mouthStroke.Parent = mouth

		local centerLine = Instance.new("Frame")
		centerLine.AnchorPoint = Vector2.new(0.5, 0.5)
		centerLine.Position = UDim2.fromScale(0.5, 0.5)
		centerLine.Size = UDim2.new(1, 0, 0, 2)
		centerLine.BackgroundColor3 = darkInk
		centerLine.BorderSizePixel = 0
		centerLine.Parent = mouth

		for _, xPos in { 0.25, 0.5, 0.75 } do
			local toothLine = Instance.new("Frame")
			toothLine.AnchorPoint = Vector2.new(0.5, 0.5)
			toothLine.Position = UDim2.fromScale(xPos, 0.5)
			toothLine.Size = UDim2.new(0, 2, 1, 0)
			toothLine.BackgroundColor3 = darkInk
			toothLine.BorderSizePixel = 0
			toothLine.Parent = mouth
		end
	else -- SubtleSmirk (Misterioso)
		local mouth = Instance.new("Frame")
		mouth.Name = "Mouth"
		mouth.AnchorPoint = Vector2.new(0.5, 0.5)
		mouth.Position = UDim2.fromScale(0.52, 0.745)
		mouth.Size = UDim2.fromOffset(40, 5)
		mouth.BackgroundColor3 = darkInk
		mouth.BorderSizePixel = 0
		mouth.Rotation = -8
		mouth.Parent = gui
		addUICorner(mouth, 1, 0)
	end

	-- Detalhes temáticos Naruto sobre o rosto (Marcas da Raposa / Máscara Ninja)
	if faceCfg.Id == "MarcasRaposa" then
		for _, side in { -1, 1 } do
			for idx = 1, 3 do
				local whisker = Instance.new("Frame")
				whisker.Name = string.format("Whisker_%d_%d", side, idx)
				whisker.AnchorPoint = Vector2.new(0.5, 0.5)
				whisker.Position = UDim2.fromScale(0.5 + side * 0.30, 0.56 + idx * 0.055)
				whisker.Size = UDim2.fromOffset(38, 4)
				whisker.Rotation = side * (-6 + idx * 4)
				whisker.BackgroundColor3 = Color3.fromRGB(68, 48, 42)
				whisker.BorderSizePixel = 0
				whisker.ZIndex = 6
				whisker.Parent = gui
				addUICorner(whisker, 1, 0)
			end
		end
	elseif faceCfg.Id == "MascaraNinja" then
		local clothMask = Instance.new("Frame")
		clothMask.Name = "ShinobiClothMask"
		clothMask.Position = UDim2.fromScale(0.02, 0.58)
		clothMask.Size = UDim2.fromScale(0.96, 0.42)
		clothMask.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
		clothMask.BorderSizePixel = 0
		clothMask.ZIndex = 10
		clothMask.Parent = gui
		addUICorner(clothMask, 0.14, 0)
	end
end

--------------------------------------------------------------------------------
-- 4. Cabelo procedural (SmoothPlastic + WeldConstraint na Head)
--------------------------------------------------------------------------------

local function clearCustomHair(character: Model)
	for _, child in character:GetChildren() do
		if child.Name == CUSTOM_HAIR_FOLDER_NAME then
			child:Destroy()
		end
	end
end

local function addHairPart(
	folder: Folder,
	head: BasePart,
	name: string,
	color: Color3,
	size: Vector3,
	localCFrame: CFrame,
	meshType: Enum.MeshType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
	if meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = meshType
		mesh.Parent = part
	end
	part.CFrame = head.CFrame * localCFrame
	part.Parent = folder

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function addHairWedge(
	folder: Folder,
	head: BasePart,
	name: string,
	color: Color3,
	size: Vector3,
	localCFrame: CFrame
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = size
	wedge.Color = color
	wedge.Material = Enum.Material.SmoothPlastic
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.Anchored = false
	wedge.CanCollide = false
	wedge.CanQuery = false
	wedge.CanTouch = false
	wedge.Massless = true
	wedge.CastShadow = true
	wedge.CFrame = head.CFrame * localCFrame
	wedge.Parent = folder

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = wedge
	weld.Parent = wedge
	return wedge
end

local function buildBaseHairCap(folder: Folder, head: BasePart, color: Color3, s: number)
	-- Calota superior arredondada que cobre toda a parte de cima/trás sem cobrir os olhos (-Z é frente)
	addHairPart(
		folder,
		head,
		"CapDome",
		color,
		Vector3.new(1.38 * s, 1.12 * s, 1.34 * s),
		CFrame.new(0, 0.25 * s, 0.08 * s),
		Enum.MeshType.Sphere
	)
	-- Cobertura traseira da nuca
	addHairPart(
		folder,
		head,
		"CapBack",
		color,
		Vector3.new(1.20 * s, 0.80 * s, 0.42 * s),
		CFrame.new(0, -0.06 * s, 0.46 * s),
		Enum.MeshType.Sphere
	)
end

local function buildFrontBangsAndSideburns(folder: Folder, head: BasePart, color: Color3, s: number, sleek: boolean)
	if sleek then
		-- Franja dividida anime (laterais emoldurando a testa)
		addHairWedge(
			folder,
			head,
			"BangLeft",
			color,
			Vector3.new(0.42 * s, 0.50 * s, 0.22 * s),
			CFrame.new(-0.28 * s, 0.36 * s, -0.58 * s) * CFrame.Angles(math.rad(14), math.rad(-14), math.rad(20))
		)
		addHairWedge(
			folder,
			head,
			"BangRight",
			color,
			Vector3.new(0.42 * s, 0.50 * s, 0.22 * s),
			CFrame.new(0.28 * s, 0.36 * s, -0.58 * s) * CFrame.Angles(math.rad(14), math.rad(14), math.rad(-20))
		)
		addHairWedge(
			folder,
			head,
			"BangCenter",
			color,
			Vector3.new(0.20 * s, 0.38 * s, 0.16 * s),
			CFrame.new(0.04 * s, 0.41 * s, -0.60 * s) * CFrame.Angles(math.rad(16), 0, math.rad(-8))
		)
	else
		-- Franja espetada estilo shinobi shounen
		local bangDefs = {
			{ x = -0.40, y = 0.36, z = -0.57, w = 0.26, h = 0.48, rx = 18, ry = -16, rz = 22 },
			{ x = -0.16, y = 0.40, z = -0.61, w = 0.24, h = 0.44, rx = 20, ry = -6, rz = 10 },
			{ x = 0.08, y = 0.38, z = -0.61, w = 0.25, h = 0.46, rx = 22, ry = 4, rz = -8 },
			{ x = 0.34, y = 0.37, z = -0.58, w = 0.26, h = 0.46, rx = 18, ry = 16, rz = -22 },
		}
		for i, b in bangDefs do
			addHairWedge(
				folder,
				head,
				"Bang" .. tostring(i),
				color,
				Vector3.new(b.w * s, b.h * s, 0.20 * s),
				CFrame.new(b.x * s, b.y * s, b.z * s) * CFrame.Angles(math.rad(b.rx), math.rad(b.ry), math.rad(b.rz))
			)
		end
	end

	-- Costeletas laterais
	local sideHeight = if sleek then 0.72 else 0.54
	local sideY = if sleek then -0.02 else 0.06
	for _, side in { -1, 1 } do
		addHairWedge(
			folder,
			head,
			if side < 0 then "SideburnL" else "SideburnR",
			color,
			Vector3.new(0.18 * s, sideHeight * s, 0.26 * s),
			CFrame.new(side * 0.58 * s, sideY * s, -0.34 * s) * CFrame.Angles(math.rad(-8), math.rad(side * 12), math.rad(-side * 10))
		)
	end
end

local function buildSpikyHair(folder: Folder, head: BasePart, color: Color3, s: number)
	buildBaseHairCap(folder, head, color, s)
	buildFrontBangsAndSideburns(folder, head, color, s, false)

	local spikes = {
		-- Coroa superior
		{ x = 0.00, y = 0.80, z = -0.10, w = 0.34, h = 0.68, d = 0.42, rx = -14, ry = 0, rz = 8 },
		{ x = -0.36, y = 0.72, z = -0.05, w = 0.30, h = 0.64, d = 0.36, rx = -10, ry = -12, rz = 38 },
		{ x = 0.36, y = 0.72, z = -0.05, w = 0.30, h = 0.64, d = 0.36, rx = -10, ry = 12, rz = -38 },
		-- Laterais espetadas
		{ x = -0.66, y = 0.34, z = 0.02, w = 0.26, h = 0.62, d = 0.32, rx = -6, ry = -18, rz = 66 },
		{ x = 0.66, y = 0.34, z = 0.02, w = 0.26, h = 0.62, d = 0.32, rx = -6, ry = 18, rz = -66 },
		{ x = -0.62, y = 0.02, z = 0.26, w = 0.24, h = 0.56, d = 0.30, rx = -24, ry = -28, rz = 70 },
		{ x = 0.62, y = 0.02, z = 0.26, w = 0.24, h = 0.56, d = 0.30, rx = -24, ry = 28, rz = -70 },
		-- Coroa traseira
		{ x = -0.26, y = 0.62, z = 0.42, w = 0.32, h = 0.72, d = 0.38, rx = -46, ry = -16, rz = 22 },
		{ x = 0.26, y = 0.62, z = 0.42, w = 0.32, h = 0.72, d = 0.38, rx = -46, ry = 16, rz = -22 },
		{ x = 0.00, y = 0.34, z = 0.64, w = 0.34, h = 0.74, d = 0.36, rx = -72, ry = 0, rz = 0 },
		{ x = 0.00, y = -0.08, z = 0.62, w = 0.30, h = 0.56, d = 0.30, rx = -108, ry = 0, rz = 0 },
	}
	for i, sp in spikes do
		addHairWedge(
			folder,
			head,
			"Spike" .. tostring(i),
			color,
			Vector3.new(sp.w * s, sp.h * s, sp.d * s),
			CFrame.new(sp.x * s, sp.y * s, sp.z * s) * CFrame.Angles(math.rad(sp.rx), math.rad(sp.ry), math.rad(sp.rz))
		)
	end
end

local function buildMediumHair(folder: Folder, head: BasePart, color: Color3, s: number)
	buildBaseHairCap(folder, head, color, s)
	buildFrontBangsAndSideburns(folder, head, color, s, true)

	-- Cortinas laterais lisas até o maxilar/pescoço
	for _, side in { -1, 1 } do
		addHairPart(
			folder,
			head,
			if side < 0 then "SideCurtainL" else "SideCurtainR",
			color,
			Vector3.new(0.28 * s, 1.02 * s, 0.76 * s),
			CFrame.new(side * 0.60 * s, -0.06 * s, 0.14 * s) * CFrame.Angles(0, 0, math.rad(-side * 8)),
			Enum.MeshType.Sphere
		)
	end
	-- Volume traseiro liso até a gola
	addHairPart(
		folder,
		head,
		"MidBackUpper",
		color,
		Vector3.new(1.32 * s, 1.04 * s, 0.48 * s),
		CFrame.new(0, -0.18 * s, 0.48 * s) * CFrame.Angles(math.rad(-8), 0, 0),
		Enum.MeshType.Sphere
	)
	addHairPart(
		folder,
		head,
		"MidBackLower",
		color,
		Vector3.new(1.26 * s, 0.74 * s, 0.40 * s),
		CFrame.new(0, -0.46 * s, 0.56 * s) * CFrame.Angles(math.rad(-14), 0, 0),
		Enum.MeshType.Sphere
	)
end

local function buildLongHair(folder: Folder, head: BasePart, color: Color3, s: number)
	buildMediumHair(folder, head, color, s)

	-- Cascata traseira fluida em 3 camadas afastadas das costas (torso vai até Z = +0.50)
	addHairPart(
		folder,
		head,
		"LongBackUpper",
		color,
		Vector3.new(1.42 * s, 1.24 * s, 0.36 * s),
		CFrame.new(0, -0.74 * s, 0.66 * s) * CFrame.Angles(math.rad(-8), 0, 0),
		Enum.MeshType.Sphere
	)
	addHairPart(
		folder,
		head,
		"LongBackMid",
		color,
		Vector3.new(1.36 * s, 1.28 * s, 0.34 * s),
		CFrame.new(0, -1.42 * s, 0.74 * s) * CFrame.Angles(math.rad(-4), 0, 0),
		Enum.MeshType.Sphere
	)
	addHairPart(
		folder,
		head,
		"LongBackTips",
		color,
		Vector3.new(1.18 * s, 0.92 * s, 0.28 * s),
		CFrame.new(0, -2.02 * s, 0.78 * s) * CFrame.Angles(math.rad(4), 0, 0),
		Enum.MeshType.Sphere
	)

	-- Mechas frontais longas descendo pelos lados do rosto
	for _, side in { -1, 1 } do
		addHairPart(
			folder,
			head,
			if side < 0 then "LongFrontLockL" else "LongFrontLockR",
			color,
			Vector3.new(0.22 * s, 1.18 * s, 0.24 * s),
			CFrame.new(side * 0.56 * s, -0.44 * s, -0.34 * s) * CFrame.Angles(math.rad(6), 0, math.rad(-side * 6)),
			Enum.MeshType.Sphere
		)
	end
end

local function buildPonytailHair(folder: Folder, head: BasePart, color: Color3, s: number)
	buildBaseHairCap(folder, head, color, s)
	buildFrontBangsAndSideburns(folder, head, color, s, true)

	-- Laterais penteadas para trás
	for _, side in { -1, 1 } do
		addHairPart(
			folder,
			head,
			if side < 0 then "SleekSideL" else "SleekSideR",
			color,
			Vector3.new(0.22 * s, 0.56 * s, 0.66 * s),
			CFrame.new(side * 0.59 * s, 0.14 * s, 0.14 * s) * CFrame.Angles(math.rad(14), math.rad(side * -10), 0),
			Enum.MeshType.Sphere
		)
	end

	-- Elástico de amarração shinobi
	local bandColor = Color3.fromRGB(30, 34, 42)
	addHairPart(
		folder,
		head,
		"PonytailBand",
		bandColor,
		Vector3.new(0.18 * s, 0.46 * s, 0.46 * s),
		CFrame.new(0, 0.40 * s, 0.70 * s) * CFrame.Angles(0, math.rad(90), math.rad(25)),
		Enum.MeshType.Cylinder
	)

	-- Rabo de cavalo alto arqueado e espetado na ponta
	addHairPart(
		folder,
		head,
		"PonytailBase",
		color,
		Vector3.new(0.54 * s, 0.52 * s, 0.56 * s),
		CFrame.new(0, 0.44 * s, 0.98 * s) * CFrame.Angles(math.rad(-20), 0, 0),
		Enum.MeshType.Sphere
	)
	addHairPart(
		folder,
		head,
		"PonytailMid",
		color,
		Vector3.new(0.60 * s, 0.94 * s, 0.46 * s),
		CFrame.new(0, 0.04 * s, 1.24 * s) * CFrame.Angles(math.rad(-28), 0, 0),
		Enum.MeshType.Sphere
	)
	addHairWedge(
		folder,
		head,
		"PonytailTipCenter",
		color,
		Vector3.new(0.42 * s, 0.92 * s, 0.34 * s),
		CFrame.new(0, -0.44 * s, 1.38 * s) * CFrame.Angles(math.rad(-155), 0, 0)
	)
	addHairWedge(
		folder,
		head,
		"PonytailTipLeft",
		color,
		Vector3.new(0.28 * s, 0.68 * s, 0.28 * s),
		CFrame.new(-0.22 * s, -0.22 * s, 1.36 * s) * CFrame.Angles(math.rad(-148), math.rad(-18), math.rad(14))
	)
	addHairWedge(
		folder,
		head,
		"PonytailTipRight",
		color,
		Vector3.new(0.28 * s, 0.68 * s, 0.28 * s),
		CFrame.new(0.22 * s, -0.22 * s, 1.36 * s) * CFrame.Angles(math.rad(-148), math.rad(18), math.rad(-14))
	)
end

local function applyCustomHair(
	character: Model,
	_humanoid: Humanoid,
	head: BasePart,
	cache: OriginalAppearance,
	profile: CustomizationProfile
)
	clearCustomHair(character)

	-- Garante captura de acessórios de cabelo carregados após a inicialização
	for _, child in character:GetChildren() do
		if isHairAccessory(child) then
			for _, desc in child:GetDescendants() do
				if desc:IsA("BasePart") and cache.hairParts[desc] == nil then
					cache.hairParts[desc] = {
						Transparency = desc.Transparency,
						CastShadow = desc.CastShadow,
					}
				end
			end
		end
	end

	local hairCfg = Config.HairStyles[profile.HairStyleIndex]
	local useCustomHair = (profile.HairStyleIndex > 1) and (hairCfg ~= nil) and (hairCfg.Id ~= "Avatar")

	if not useCustomHair or not hairCfg then
		for part, saved in cache.hairParts do
			if part.Parent then
				part.Transparency = saved.Transparency
				part.CastShadow = saved.CastShadow
			end
		end
		return
	end

	-- Oculta TODOS os acessórios de cabelo originais do avatar enquanto cabelo procedural estiver ativo
	for part, _ in cache.hairParts do
		if part.Parent then
			part.Transparency = 1
			part.CastShadow = false
		end
	end

	local colorCfg = Config.HairColors[profile.HairColorIndex] or Config.HairColors[1]
	local hairColor = colorCfg.Color

	local targetHeadScale = 1.0
	local s = if cache.isR6HeadMesh
		then 1.02
		else math.clamp((cache.baseHeadSize.Y * targetHeadScale) / 1.2, 0.68, 1.55)

	local folder = Instance.new("Folder")
	folder.Name = CUSTOM_HAIR_FOLDER_NAME
	folder.Parent = character

	if hairCfg.Id == "Espetado" then
		buildSpikyHair(folder, head, hairColor, s)
	elseif hairCfg.Id == "EspetadoKakashi" then
		buildSpikyHair(folder, head, hairColor, s)
		-- Topete elevado inclinado para a esquerda (estilo Kakashi Hatake)
		addHairWedge(folder, head, "KakashiSpike1", Vector3.new(0.42 * s, 0.82 * s, 0.68 * s), CFrame.new(-0.22 * s, 0.92 * s, 0.05 * s) * CFrame.Angles(math.rad(-22), math.rad(-18), math.rad(28)), hairColor)
		addHairWedge(folder, head, "KakashiSpike2", Vector3.new(0.44 * s, 0.86 * s, 0.70 * s), CFrame.new(-0.46 * s, 0.80 * s, 0.14 * s) * CFrame.Angles(math.rad(-18), math.rad(-24), math.rad(38)), hairColor)
		addHairWedge(folder, head, "KakashiSpike3", Vector3.new(0.38 * s, 0.74 * s, 0.62 * s), CFrame.new(0.12 * s, 0.88 * s, 0.12 * s) * CFrame.Angles(math.rad(-24), math.rad(-10), math.rad(18)), hairColor)
	elseif hairCfg.Id == "Medio" then
		buildMediumHair(folder, head, hairColor, s)
	elseif hairCfg.Id == "Longo" then
		buildLongHair(folder, head, hairColor, s)
	elseif hairCfg.Id == "RaboCavalo" then
		buildPonytailHair(folder, head, hairColor, s)
	elseif hairCfg.Id == "CoquesKunoichi" then
		buildBaseHairCap(folder, head, hairColor, s)
		addHairPart(folder, head, "BunL", Vector3.new(0.62 * s, 0.62 * s, 0.62 * s), CFrame.new(-0.74 * s, 0.56 * s, 0.08 * s), hairColor, Enum.PartType.Ball)
		addHairPart(folder, head, "BunR", Vector3.new(0.62 * s, 0.62 * s, 0.62 * s), CFrame.new(0.74 * s, 0.56 * s, 0.08 * s), hairColor, Enum.PartType.Ball)
		addHairPart(folder, head, "KunoichiBang", Vector3.new(0.96 * s, 0.28 * s, 0.22 * s), CFrame.new(0, 0.44 * s, -0.58 * s), hairColor)
	end
end

--------------------------------------------------------------------------------
-- Aplicação completa no Character (sem destruir/recriar o modelo)
--------------------------------------------------------------------------------

local function applyProfileToCharacter(player: Player, character: Model, profile: CustomizationProfile)
	if player.Character ~= character or not character.Parent then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head")
	if not humanoid or not head or not head:IsA("BasePart") then
		return
	end

	local state = getOrCreateState(player)
	local cache = captureOriginalAppearance(state, character, humanoid, head)

	applyBodyScales(character, humanoid, profile)
	applyBodyAndOutfitColors(character, humanoid, head, cache, profile)
	applyCustomFace(character, humanoid, head, cache, profile)
	applyCustomHair(character, humanoid, head, cache, profile)
end

local function applyAndSyncNow(player: Player, state: PlayerCustomState, syncOnly: boolean)
	state.lastApplyTime = os.clock()
	local profile = getOrCreateProfile(player)
	if not syncOnly and player.Character then
		applyProfileToCharacter(player, player.Character, profile)
	end
	customRemote:FireClient(player, "SyncProfile", cloneProfile(profile))
end

local function scheduleApplyAndSync(player: Player, state: PlayerCustomState, syncOnly: boolean)
	local now = os.clock()
	local elapsed = now - state.lastApplyTime
	if elapsed >= RATE_LIMIT_SECONDS then
		state.pendingApply = false
		state.pendingSyncOnly = true
		applyAndSyncNow(player, state, syncOnly)
		return
	end

	-- Acumula o último estado válido para aplicar assim que a janela de rate limit liberar
	if not syncOnly then
		state.pendingSyncOnly = false
	end
	if state.pendingApply then
		return
	end

	state.pendingApply = true
	local expectedGen = state.generation
	local waitTime = math.max(0.01, RATE_LIMIT_SECONDS - elapsed)
	task.delay(waitTime, function()
		if playerStates[player] ~= state or state.generation ~= expectedGen then
			return
		end
		local runSyncOnly = state.pendingSyncOnly
		state.pendingApply = false
		state.pendingSyncOnly = true
		applyAndSyncNow(player, state, runSyncOnly)
	end)
end

--------------------------------------------------------------------------------
-- Eventos de ciclo de vida do jogador e personagem
--------------------------------------------------------------------------------

local function onCharacterAdded(player: Player, character: Model)
	local state = getOrCreateState(player)
	state.appearanceCache = nil

	local humanoid = character:WaitForChild("Humanoid", 10)
	local head = character:WaitForChild("Head", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not head or not head:IsA("BasePart") then
		return
	end
	if playerStates[player] ~= state or player.Character ~= character then
		return
	end

	applyProfileToCharacter(player, character, getOrCreateProfile(player))
end

local function onPlayerAdded(player: Player)
	local state = getOrCreateState(player)
	playerProfiles[player] = cloneProfile(Config.DefaultProfile)

	if state.charAddedConn then
		state.charAddedConn:Disconnect()
	end
	if state.appearanceLoadedConn then
		state.appearanceLoadedConn:Disconnect()
	end

	state.charAddedConn = player.CharacterAdded:Connect(function(character: Model)
		onCharacterAdded(player, character)
	end)

	-- Reaplica após o carregamento completo dos acessórios/roupas do avatar
	state.appearanceLoadedConn = player.CharacterAppearanceLoaded:Connect(function(character: Model)
		if playerStates[player] ~= state or player.Character ~= character then
			return
		end
		applyProfileToCharacter(player, character, getOrCreateProfile(player))
	end)

	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end

	-- Carrega a customização persistida do DataStore assim que o perfil estiver pronto
	local expectedGen = state.generation
	task.spawn(function()
		local savedProfile = PlayerDataService.WaitForProfile(player, 10)
		if not savedProfile or playerStates[player] ~= state or state.generation ~= expectedGen or player.Parent ~= Players then
			return
		end
		if state.hasLocalEdit then
			-- Preserva e envia para o DataStore caso o jogador tenha editado antes do término do carregamento
			PlayerDataService.SetCustomization(player, getOrCreateProfile(player))
			return
		end
		local loadedCustom = sanitizeProfile(Config.DefaultProfile, savedProfile.Customization)
		playerProfiles[player] = loadedCustom
		if player.Character then
			applyProfileToCharacter(player, player.Character, loadedCustom)
		end
		customRemote:FireClient(player, "SyncProfile", cloneProfile(loadedCustom))
	end)
end

local function onPlayerRemoving(player: Player)
	local state = playerStates[player]
	if state then
		state.generation += 1
		if state.charAddedConn then
			state.charAddedConn:Disconnect()
			state.charAddedConn = nil
		end
		if state.appearanceLoadedConn then
			state.appearanceLoadedConn:Disconnect()
			state.appearanceLoadedConn = nil
		end
		state.appearanceCache = nil
	end
	playerStates[player] = nil
	playerProfiles[player] = nil
end

--------------------------------------------------------------------------------
-- Listener de rede (autoridade total no servidor)
--------------------------------------------------------------------------------

customRemote.OnServerEvent:Connect(function(player: Player, action: any, payload: any)
	if typeof(action) ~= "string" then
		return
	end
	local state = playerStates[player]
	if not state then
		return
	end

	if action == "RequestProfile" then
		scheduleApplyAndSync(player, state, true)
	elseif action == "UpdateProfile" then
		if typeof(payload) ~= "table" then
			return
		end
		local current = getOrCreateProfile(player)
		local sanitizedProfile = sanitizeProfile(current, payload)
		state.hasLocalEdit = true
		playerProfiles[player] = sanitizedProfile
		PlayerDataService.SetCustomization(player, sanitizedProfile)
		scheduleApplyAndSync(player, state, false)
	elseif action == "ResetProfile" then
		local sanitizedProfile = cloneProfile(Config.DefaultProfile)
		state.hasLocalEdit = true
		playerProfiles[player] = sanitizedProfile
		PlayerDataService.SetCustomization(player, sanitizedProfile)
		scheduleApplyAndSync(player, state, false)
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
