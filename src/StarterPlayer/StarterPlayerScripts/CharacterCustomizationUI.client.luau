--!strict
-- CharacterCustomizationUI.client.luau
-- Interface shinobi de customização de personagem com painel esquerdo e câmera ao vivo no personagem REAL.
-- Aberta exclusivamente via OpenMenuEvent / ActiveMenu == "Customization" (sem botão flutuante e sem [K]).
-- Não expõe controle de HeadScale. Comunica via ReplicatedStorage/Remotes/CharacterCustomization.
-- Foco exclusivo em PC; UIScale individual por painel filho direto da ScreenGui.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LIVE_CAM_BIND_NAME = "CustomizationLiveCamera"
local LIVE_CAM_FOV = 42
local DEFAULT_GAMEPLAY_FOV = 70

local BODY_CAM_DISTANCE = 7.5
local BODY_CAM_HEIGHT = 0.65
local BODY_CAM_LOOK_HEIGHT = 0.15
local BODY_CAM_LATERAL = -1.15

local FACE_CAM_DISTANCE = 3.2
local FACE_CAM_HEIGHT = 0.12
local FACE_CAM_LOOK_HEIGHT = 0.0
local FACE_CAM_LATERAL = -0.45

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

-- Limpa instâncias anteriores e eventual binding remanescente da câmera antes de construir a nova UI
pcall(function()
	RunService:UnbindFromRenderStep(LIVE_CAM_BIND_NAME)
end)

for _, child in playerGui:GetChildren() do
	if child.Name == "CharacterCustomizationUI" then
		child:Destroy()
	end
end

-- Paleta shinobi consistente com ShinobiHUD e MainMenuUI
local COLORS = {
	PanelBg = Color3.fromRGB(13, 17, 25),
	PanelBgTop = Color3.fromRGB(22, 28, 40),
	PanelBgBottom = Color3.fromRGB(10, 13, 19),
	CardBg = Color3.fromRGB(19, 24, 36),
	TrackBg = Color3.fromRGB(25, 31, 44),
	ButtonBg = Color3.fromRGB(28, 36, 52),
	ButtonHover = Color3.fromRGB(38, 49, 70),
	Stroke = Color3.fromRGB(215, 226, 255),
	Divider = Color3.fromRGB(180, 200, 235),

	TextPrimary = Color3.fromRGB(244, 247, 255),
	TextMuted = Color3.fromRGB(165, 178, 204),
	TextDim = Color3.fromRGB(124, 138, 166),

	Gold = Color3.fromRGB(255, 196, 86),
	ChakraCyan = Color3.fromRGB(38, 214, 255),
	ChakraBlue = Color3.fromRGB(30, 128, 255),
	Danger = Color3.fromRGB(235, 82, 96),
	DangerBg = Color3.fromRGB(58, 24, 32),
	Success = Color3.fromRGB(64, 214, 136),
}

type ScaleLimit = {
	Min: number,
	Max: number,
	Step: number,
	Default: number,
}

type ConfigData = {
	RemoteName: string,
	ScaleLimits: { [string]: ScaleLimit },
	BodyTypes: { any },
	SkinTones: { any },
	Faces: { any },
	EyeColors: { any },
	HairStyles: { any },
	HairColors: { any },
	OutfitColors: { any },
	DefaultProfile: { [string]: any }?,
}

local FALLBACK_CONFIG: ConfigData = {
	RemoteName = "CharacterCustomization",
	ScaleLimits = {
		HeightScale = { Min = 0.85, Max = 1.20, Step = 0.05, Default = 1.0 },
		WidthScale = { Min = 0.80, Max = 1.20, Step = 0.05, Default = 1.0 },
		DepthScale = { Min = 0.80, Max = 1.20, Step = 0.05, Default = 1.0 },
	},
	BodyTypes = { "Masculino", "Feminino", "Neutro" },
	SkinTones = {
		Color3.fromRGB(240, 200, 165),
		Color3.fromRGB(250, 224, 202),
		Color3.fromRGB(240, 198, 164),
		Color3.fromRGB(224, 178, 138),
		Color3.fromRGB(204, 152, 108),
		Color3.fromRGB(168, 118, 82),
		Color3.fromRGB(122, 78, 52),
		Color3.fromRGB(82, 50, 34),
	},
	Faces = { "Padrão do Avatar", "Determinado", "Sério", "Sorridente", "Calmo", "Feroz", "Misterioso" },
	EyeColors = {
		Color3.fromRGB(26, 26, 32),
		Color3.fromRGB(48, 134, 232),
		Color3.fromRGB(46, 176, 98),
		Color3.fromRGB(132, 82, 46),
		Color3.fromRGB(214, 38, 44),
		Color3.fromRGB(224, 218, 240),
	},
	HairStyles = { "Padrão do Avatar", "Curto Espetado", "Médio Liso", "Longo", "Rabo de Cavalo" },
	HairColors = {
		Color3.fromRGB(26, 26, 30),
		Color3.fromRGB(238, 198, 72),
		Color3.fromRGB(196, 48, 42),
		Color3.fromRGB(208, 214, 224),
		Color3.fromRGB(98, 62, 38),
		Color3.fromRGB(34, 52, 108),
		Color3.fromRGB(232, 118, 162),
		Color3.fromRGB(118, 56, 154),
	},
	OutfitColors = {
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(32, 34, 40),
		Color3.fromRGB(34, 52, 98),
		Color3.fromRGB(48, 92, 58),
		Color3.fromRGB(132, 34, 38),
		Color3.fromRGB(224, 108, 36),
		Color3.fromRGB(234, 236, 240),
		Color3.fromRGB(118, 124, 134),
		Color3.fromRGB(96, 32, 52),
	},
}

local function extractScaleLimit(raw: any, fallback: ScaleLimit): ScaleLimit
	if typeof(raw) ~= "table" then
		return fallback
	end
	return {
		Min = tonumber(raw.Min or raw.min) or fallback.Min,
		Max = tonumber(raw.Max or raw.max) or fallback.Max,
		Step = tonumber(raw.Step or raw.step) or fallback.Step,
		Default = tonumber(raw.Default or raw.default) or fallback.Default,
	}
end

local function normalizeConfig(raw: any): ConfigData
	if typeof(raw) ~= "table" then
		return FALLBACK_CONFIG
	end
	local rawLimits = if typeof(raw.ScaleLimits) == "table" then raw.ScaleLimits else {}
	local scaleLimits: { [string]: ScaleLimit } = {}
	for key, fb in FALLBACK_CONFIG.ScaleLimits do
		scaleLimits[key] = extractScaleLimit(rawLimits[key], fb)
	end

	local function pickList(candidate: any, fallback: { any }): { any }
		if typeof(candidate) == "table" and #candidate > 0 then
			return candidate
		end
		return fallback
	end

	return {
		RemoteName = if typeof(raw.RemoteName) == "string" and raw.RemoteName ~= ""
			then raw.RemoteName
			else FALLBACK_CONFIG.RemoteName,
		ScaleLimits = scaleLimits,
		BodyTypes = pickList(raw.BodyTypes, FALLBACK_CONFIG.BodyTypes),
		SkinTones = pickList(raw.SkinTones, FALLBACK_CONFIG.SkinTones),
		Faces = pickList(raw.Faces, FALLBACK_CONFIG.Faces),
		EyeColors = pickList(raw.EyeColors, FALLBACK_CONFIG.EyeColors),
		HairStyles = pickList(raw.HairStyles, FALLBACK_CONFIG.HairStyles),
		HairColors = pickList(raw.HairColors, FALLBACK_CONFIG.HairColors),
		OutfitColors = pickList(raw.OutfitColors, FALLBACK_CONFIG.OutfitColors),
		DefaultProfile = if typeof(raw.DefaultProfile) == "table" then raw.DefaultProfile else nil,
	}
end

local function tryLoadConfigModule(moduleObj: Instance?): ConfigData?
	if not moduleObj or not moduleObj:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, moduleObj)
	if ok and typeof(result) == "table" then
		return normalizeConfig(result)
	end
	return nil
end

local config: ConfigData = tryLoadConfigModule(ReplicatedStorage:FindFirstChild("CharacterCustomizationConfig"))
	or FALLBACK_CONFIG

local function getOptionLabel(entry: any, fallback: string): string
	if typeof(entry) == "string" then
		return entry
	elseif typeof(entry) == "table" then
		local label = entry.Label or entry.DisplayName or entry.Name or entry.Id
		if typeof(label) == "string" and label ~= "" then
			return label
		end
	end
	return fallback
end

local function getOptionColor(entry: any): Color3
	if typeof(entry) == "Color3" then
		return entry
	elseif typeof(entry) == "table" then
		local color = entry.Color or entry.color or entry.Value
		if typeof(color) == "Color3" then
			return color
		end
	end
	return Color3.fromRGB(200, 200, 200)
end

local function roundToStep(value: number, step: number): number
	if step <= 0 then
		return value
	end
	local snapped = math.round(value / step) * step
	return math.round(snapped * 1000) / 1000
end

local function clampIndex(value: any, count: number): number
	local maxCount = math.max(1, count)
	local num = tonumber(value) or 1
	return math.clamp(math.round(num), 1, maxCount)
end

local function clampScale(value: any, limit: ScaleLimit): number
	local num = tonumber(value) or limit.Default
	local clamped = math.clamp(num, limit.Min, limit.Max)
	return math.clamp(roundToStep(clamped, limit.Step), limit.Min, limit.Max)
end

type ProfileState = {
	BodyTypeIndex: number,
	HeightScale: number,
	WidthScale: number,
	DepthScale: number,
	SkinToneIndex: number,
	FaceIndex: number,
	EyeColorIndex: number,
	HairStyleIndex: number,
	HairColorIndex: number,
	TopColorIndex: number,
	BottomColorIndex: number,
}

local function buildDefaultProfile(): ProfileState
	local def = config.DefaultProfile or {}
	return {
		BodyTypeIndex = clampIndex(def.BodyTypeIndex or 3, #config.BodyTypes),
		HeightScale = clampScale(def.HeightScale or config.ScaleLimits.HeightScale.Default, config.ScaleLimits.HeightScale),
		WidthScale = clampScale(def.WidthScale or config.ScaleLimits.WidthScale.Default, config.ScaleLimits.WidthScale),
		DepthScale = clampScale(def.DepthScale or config.ScaleLimits.DepthScale.Default, config.ScaleLimits.DepthScale),
		SkinToneIndex = clampIndex(def.SkinToneIndex or 1, #config.SkinTones),
		FaceIndex = clampIndex(def.FaceIndex or 1, #config.Faces),
		EyeColorIndex = clampIndex(def.EyeColorIndex or 1, #config.EyeColors),
		HairStyleIndex = clampIndex(def.HairStyleIndex or 1, #config.HairStyles),
		HairColorIndex = clampIndex(def.HairColorIndex or 1, #config.HairColors),
		TopColorIndex = clampIndex(def.TopColorIndex or 1, #config.OutfitColors),
		BottomColorIndex = clampIndex(def.BottomColorIndex or 1, #config.OutfitColors),
	}
end

local profile: ProfileState = buildDefaultProfile()

local function applyServerProfile(rawProfile: { [string]: any })
	if rawProfile.BodyTypeIndex ~= nil then
		profile.BodyTypeIndex = clampIndex(rawProfile.BodyTypeIndex, #config.BodyTypes)
	end
	if rawProfile.HeightScale ~= nil then
		profile.HeightScale = clampScale(rawProfile.HeightScale, config.ScaleLimits.HeightScale)
	end
	if rawProfile.WidthScale ~= nil then
		profile.WidthScale = clampScale(rawProfile.WidthScale, config.ScaleLimits.WidthScale)
	end
	if rawProfile.DepthScale ~= nil then
		profile.DepthScale = clampScale(rawProfile.DepthScale, config.ScaleLimits.DepthScale)
	end
	if rawProfile.SkinToneIndex ~= nil then
		profile.SkinToneIndex = clampIndex(rawProfile.SkinToneIndex, #config.SkinTones)
	end
	if rawProfile.FaceIndex ~= nil then
		profile.FaceIndex = clampIndex(rawProfile.FaceIndex, #config.Faces)
	end
	if rawProfile.EyeColorIndex ~= nil then
		profile.EyeColorIndex = clampIndex(rawProfile.EyeColorIndex, #config.EyeColors)
	end
	if rawProfile.HairStyleIndex ~= nil then
		profile.HairStyleIndex = clampIndex(rawProfile.HairStyleIndex, #config.HairStyles)
	end
	if rawProfile.HairColorIndex ~= nil then
		profile.HairColorIndex = clampIndex(rawProfile.HairColorIndex, #config.HairColors)
	end
	if rawProfile.TopColorIndex ~= nil then
		profile.TopColorIndex = clampIndex(rawProfile.TopColorIndex, #config.OutfitColors)
	end
	if rawProfile.BottomColorIndex ~= nil then
		profile.BottomColorIndex = clampIndex(rawProfile.BottomColorIndex, #config.OutfitColors)
	end
end

-- Estado geral & conexões
local globalConnections: { RBXScriptConnection } = {}
local dynamicConnections: { RBXScriptConnection } = {}
local activeCameraConn: RBXScriptConnection? = nil
local panelTween: Tween? = nil
local fovTween: Tween? = nil
local remoteEvent: RemoteEvent? = nil
local isOpen = false
local activeTab = "Corpo"

-- Estado da câmera ao vivo (no personagem real)
local isLiveCamBound = false
local savedCameraType: Enum.CameraType? = nil
local savedCameraFov: number = DEFAULT_GAMEPLAY_FOV
local previewYaw: number = 0
local autoRotate: boolean = true
local zoomMode: string = "Corpo"
local isDraggingCamera: boolean = false
local lastDragX: number = 0
local needsCameraSnap: boolean = true
local curCamDist: number = BODY_CAM_DISTANCE
local curCamHeight: number = BODY_CAM_HEIGHT
local curCamLateral: number = BODY_CAM_LATERAL
local curFocusPos: Vector3? = nil

local function fireOpenMenu(targetMenu: string)
	local evt = localPlayer:FindFirstChild("OpenMenuEvent")
	if evt and evt:IsA("BindableEvent") then
		evt:Fire(targetMenu)
	else
		localPlayer:SetAttribute("ActiveMenu", targetMenu)
		localPlayer:SetAttribute("IsMenuOpen", targetMenu ~= "")
	end
end

-- Helpers de UI
local function addCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addStroke(parent: Instance, color: Color3, transparency: number, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Transparency = transparency
	stroke.Thickness = thickness or 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function addGradient(parent: Instance, c0: Color3, c1: Color3, rotation: number?): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(c0, c1)
	gradient.Rotation = rotation or 90
	gradient.Parent = parent
	return gradient
end

local function createSectionTitle(parent: Instance, text: string, layoutOrder: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = "Section_" .. text
	label.Size = UDim2.new(1, 0, 0, 18)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = string.upper(text)
	label.TextSize = 11
	label.TextColor3 = COLORS.TextMuted
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.LayoutOrder = layoutOrder
	label.Parent = parent
	return label
end

-- ScreenGui principal
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "CharacterCustomizationUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
screenGui.DisplayOrder = 25
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

-- ============================================================================
-- 1. ÁREA DE ARRASTE TRANSPARENTE (SEM UIScale — ATRÁS DOS PAINÉIS)
-- ============================================================================
local dragZone = Instance.new("Frame")
dragZone.Name = "CameraDragZone"
dragZone.Size = UDim2.fromScale(1, 1)
dragZone.BackgroundTransparency = 1
dragZone.BorderSizePixel = 0
dragZone.Active = true
dragZone.Visible = false
dragZone.ZIndex = 1
dragZone.Parent = screenGui

-- ============================================================================
-- 2. PAINEL DE OPÇÕES NO LADO ESQUERDO (440x560, METADE DIREITA LIVRE)
-- ============================================================================
local panel = Instance.new("Frame")
panel.Name = "CustomizationPanel"
panel.Size = UDim2.fromOffset(440, 560)
panel.AnchorPoint = Vector2.new(0, 0.5)
panel.Position = UDim2.new(0, 28, 0.5, 0)
panel.BackgroundColor3 = COLORS.PanelBg
panel.BackgroundTransparency = 0.08
panel.BorderSizePixel = 0
panel.Active = true
panel.Visible = false
panel.ClipsDescendants = true
panel.ZIndex = 5
panel.Parent = screenGui

local panelScale = Instance.new("UIScale")
panelScale.Scale = 1
panelScale.Parent = panel

addCorner(panel, 13)
addStroke(panel, COLORS.Stroke, 0.72, 1.3)
addGradient(panel, COLORS.PanelBgTop, COLORS.PanelBgBottom, 125)

-- Cabeçalho
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 50)
header.BackgroundTransparency = 1
header.Parent = panel

local headerAccent = Instance.new("Frame")
headerAccent.Name = "Accent"
headerAccent.AnchorPoint = Vector2.new(0, 0.5)
headerAccent.Position = UDim2.new(0, 18, 0.5, 0)
headerAccent.Size = UDim2.fromOffset(5, 20)
headerAccent.BackgroundColor3 = Color3.new(1, 1, 1)
headerAccent.BorderSizePixel = 0
headerAccent.Parent = header
addCorner(headerAccent, 3)
addGradient(headerAccent, COLORS.Gold, COLORS.ChakraCyan, 90)

local headerTitle = Instance.new("TextLabel")
headerTitle.Name = "Title"
headerTitle.Position = UDim2.new(0, 32, 0, 0)
headerTitle.Size = UDim2.new(1, -176, 1, 0)
headerTitle.BackgroundTransparency = 1
headerTitle.Font = Enum.Font.GothamBold
headerTitle.Text = "CUSTOMIZAÇÃO DE SHINOBI"
headerTitle.TextSize = 14
headerTitle.TextColor3 = COLORS.TextPrimary
headerTitle.TextXAlignment = Enum.TextXAlignment.Left
headerTitle.TextTruncate = Enum.TextTruncate.AtEnd
headerTitle.Parent = header

local closeXBtn = Instance.new("TextButton")
closeXBtn.Name = "CloseButton"
closeXBtn.AnchorPoint = Vector2.new(1, 0.5)
closeXBtn.Position = UDim2.new(1, -16, 0.5, 0)
closeXBtn.Size = UDim2.fromOffset(122, 30)
closeXBtn.BackgroundColor3 = COLORS.ButtonBg
closeXBtn.BackgroundTransparency = 0.2
closeXBtn.BorderSizePixel = 0
closeXBtn.AutoButtonColor = false
closeXBtn.Font = Enum.Font.GothamBold
closeXBtn.Text = "Voltar ao Menu"
closeXBtn.TextSize = 12
closeXBtn.TextColor3 = COLORS.TextPrimary
closeXBtn.Parent = header
addCorner(closeXBtn, 7)
local closeXStroke = addStroke(closeXBtn, COLORS.Stroke, 0.78, 1)

local headerDivider = Instance.new("Frame")
headerDivider.Name = "Divider"
headerDivider.AnchorPoint = Vector2.new(0, 1)
headerDivider.Position = UDim2.new(0, 16, 1, 0)
headerDivider.Size = UDim2.new(1, -32, 0, 1)
headerDivider.BackgroundColor3 = COLORS.Divider
headerDivider.BackgroundTransparency = 0.86
headerDivider.BorderSizePixel = 0
headerDivider.Parent = header

-- Área de abas e controles
local bodyArea = Instance.new("Frame")
bodyArea.Name = "BodyArea"
bodyArea.Position = UDim2.fromOffset(16, 58)
bodyArea.Size = UDim2.new(1, -32, 1, -120)
bodyArea.BackgroundTransparency = 1
bodyArea.Parent = panel

local tabBar = Instance.new("Frame")
tabBar.Name = "TabBar"
tabBar.Size = UDim2.new(1, 0, 0, 36)
tabBar.BackgroundColor3 = COLORS.CardBg
tabBar.BackgroundTransparency = 0.3
tabBar.BorderSizePixel = 0
tabBar.Parent = bodyArea
addCorner(tabBar, 8)
addStroke(tabBar, COLORS.Stroke, 0.88, 1)

local tabPadding = Instance.new("UIPadding")
tabPadding.PaddingLeft = UDim.new(0, 3)
tabPadding.PaddingRight = UDim.new(0, 3)
tabPadding.PaddingTop = UDim.new(0, 3)
tabPadding.PaddingBottom = UDim.new(0, 3)
tabPadding.Parent = tabBar

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
tabLayout.Padding = UDim.new(0, 4)
tabLayout.Parent = tabBar

type TabRefs = {
	id: string,
	button: TextButton,
	stroke: UIStroke,
	indicator: Frame,
	page: Frame,
}

local tabs: { TabRefs } = {}

local scrollFrame = Instance.new("ScrollingFrame")
scrollFrame.Name = "ContentScroll"
scrollFrame.Position = UDim2.fromOffset(0, 42)
scrollFrame.Size = UDim2.new(1, 0, 1, -42)
scrollFrame.BackgroundTransparency = 1
scrollFrame.BorderSizePixel = 0
scrollFrame.ScrollBarThickness = 4
scrollFrame.ScrollBarImageColor3 = COLORS.ChakraCyan
scrollFrame.ScrollBarImageTransparency = 0.4
scrollFrame.ScrollingDirection = Enum.ScrollingDirection.Y
scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
scrollFrame.Parent = bodyArea

local scrollPadding = Instance.new("UIPadding")
scrollPadding.PaddingLeft = UDim.new(0, 2)
scrollPadding.PaddingRight = UDim.new(0, 10)
scrollPadding.PaddingTop = UDim.new(0, 6)
scrollPadding.PaddingBottom = UDim.new(0, 12)
scrollPadding.Parent = scrollFrame

local function createTab(id: string, labelText: string, order: number): TabRefs
	local btn = Instance.new("TextButton")
	btn.Name = "Tab_" .. id
	btn.Size = UDim2.new(1 / 3, -3, 1, 0)
	btn.BackgroundColor3 = COLORS.ButtonBg
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.GothamMedium
	btn.Text = labelText
	btn.TextSize = 12
	btn.TextColor3 = COLORS.TextMuted
	btn.LayoutOrder = order
	btn.Parent = tabBar
	addCorner(btn, 6)
	local stroke = addStroke(btn, COLORS.ChakraCyan, 1, 1)

	local indicator = Instance.new("Frame")
	indicator.Name = "Indicator"
	indicator.AnchorPoint = Vector2.new(0.5, 1)
	indicator.Position = UDim2.new(0.5, 0, 1, -1)
	indicator.Size = UDim2.new(0.65, 0, 0, 2)
	indicator.BackgroundColor3 = COLORS.ChakraCyan
	indicator.BorderSizePixel = 0
	indicator.Visible = false
	indicator.Parent = btn
	addCorner(indicator, 1)
	addGradient(indicator, COLORS.Gold, COLORS.ChakraCyan, 0)

	local page = Instance.new("Frame")
	page.Name = "Page_" .. id
	page.Size = UDim2.new(1, 0, 0, 0)
	page.AutomaticSize = Enum.AutomaticSize.Y
	page.BackgroundTransparency = 1
	page.Visible = (id == activeTab)
	page.Parent = scrollFrame

	local pageLayout = Instance.new("UIListLayout")
	pageLayout.FillDirection = Enum.FillDirection.Vertical
	pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pageLayout.Padding = UDim.new(0, 11)
	pageLayout.Parent = page

	local ref: TabRefs = {
		id = id,
		button = btn,
		stroke = stroke,
		indicator = indicator,
		page = page,
	}
	table.insert(tabs, ref)
	return ref
end

local bodyTab = createTab("Corpo", "Corpo", 1)
local faceHairTab = createTab("Rosto & Cabelo", "Rosto & Cabelo", 2)
local outfitTab = createTab("Visual Base", "Visual Base", 3)

-- Rodapé fixo
local footer = Instance.new("Frame")
footer.Name = "Footer"
footer.AnchorPoint = Vector2.new(0, 1)
footer.Position = UDim2.new(0, 0, 1, 0)
footer.Size = UDim2.new(1, 0, 0, 56)
footer.BackgroundTransparency = 1
footer.Parent = panel

local footerDivider = Instance.new("Frame")
footerDivider.Name = "Divider"
footerDivider.Position = UDim2.new(0, 16, 0, 0)
footerDivider.Size = UDim2.new(1, -32, 0, 1)
footerDivider.BackgroundColor3 = COLORS.Divider
footerDivider.BackgroundTransparency = 0.86
footerDivider.BorderSizePixel = 0
footerDivider.Parent = footer

local resetBtn = Instance.new("TextButton")
resetBtn.Name = "ResetButton"
resetBtn.AnchorPoint = Vector2.new(0, 0.5)
resetBtn.Position = UDim2.new(0, 16, 0.5, 1)
resetBtn.Size = UDim2.fromOffset(130, 34)
resetBtn.BackgroundColor3 = COLORS.DangerBg
resetBtn.BackgroundTransparency = 0.16
resetBtn.BorderSizePixel = 0
resetBtn.AutoButtonColor = false
resetBtn.Font = Enum.Font.GothamBold
resetBtn.Text = "Resetar Padrão"
resetBtn.TextSize = 12
resetBtn.TextColor3 = COLORS.Danger
resetBtn.Parent = footer
addCorner(resetBtn, 8)
local resetStroke = addStroke(resetBtn, COLORS.Danger, 0.45, 1)

local saveBackBtn = Instance.new("TextButton")
saveBackBtn.Name = "SaveAndBackButton"
saveBackBtn.AnchorPoint = Vector2.new(1, 0.5)
saveBackBtn.Position = UDim2.new(1, -16, 0.5, 1)
saveBackBtn.Size = UDim2.fromOffset(186, 34)
saveBackBtn.BackgroundColor3 = Color3.fromRGB(24, 52, 46)
saveBackBtn.BackgroundTransparency = 0.08
saveBackBtn.BorderSizePixel = 0
saveBackBtn.AutoButtonColor = false
saveBackBtn.Font = Enum.Font.GothamBold
saveBackBtn.Text = "Salvar e Voltar"
saveBackBtn.TextSize = 13
saveBackBtn.TextColor3 = COLORS.Success
saveBackBtn.Parent = footer
addCorner(saveBackBtn, 8)
local saveBackStroke = addStroke(saveBackBtn, COLORS.Success, 0.35, 1.2)

-- ============================================================================
-- 3. BARRA FLUTUANTE DE CONTROLES DE CÂMERA (CANTO INFERIOR DIREITO)
-- ============================================================================
local cameraBar = Instance.new("Frame")
cameraBar.Name = "CameraControlsBar"
cameraBar.AnchorPoint = Vector2.new(1, 1)
cameraBar.Position = UDim2.new(1, -28, 1, -24)
cameraBar.Size = UDim2.fromOffset(330, 42)
cameraBar.BackgroundColor3 = COLORS.PanelBg
cameraBar.BackgroundTransparency = 0.12
cameraBar.BorderSizePixel = 0
cameraBar.Active = true
cameraBar.Visible = false
cameraBar.ZIndex = 5
cameraBar.Parent = screenGui

local cameraBarScale = Instance.new("UIScale")
cameraBarScale.Scale = 1
cameraBarScale.Parent = cameraBar

addCorner(cameraBar, 10)
addStroke(cameraBar, COLORS.ChakraCyan, 0.55, 1.2)
addGradient(cameraBar, COLORS.PanelBgTop, COLORS.PanelBgBottom, 120)

local cameraBarPadding = Instance.new("UIPadding")
cameraBarPadding.PaddingLeft = UDim.new(0, 7)
cameraBarPadding.PaddingRight = UDim.new(0, 7)
cameraBarPadding.PaddingTop = UDim.new(0, 6)
cameraBarPadding.PaddingBottom = UDim.new(0, 6)
cameraBarPadding.Parent = cameraBar

local cameraBarLayout = Instance.new("UIListLayout")
cameraBarLayout.FillDirection = Enum.FillDirection.Horizontal
cameraBarLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
cameraBarLayout.VerticalAlignment = Enum.VerticalAlignment.Center
cameraBarLayout.SortOrder = Enum.SortOrder.LayoutOrder
cameraBarLayout.Padding = UDim.new(0, 6)
cameraBarLayout.Parent = cameraBar

local function createCameraBarButton(name: string, text: string, widthPx: number, order: number): (TextButton, UIStroke)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(widthPx, 30)
	btn.BackgroundColor3 = COLORS.ButtonBg
	btn.BackgroundTransparency = 0.12
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.GothamBold
	btn.Text = text
	btn.TextSize = 11
	btn.TextColor3 = COLORS.TextPrimary
	btn.LayoutOrder = order
	btn.Parent = cameraBar
	addCorner(btn, 7)
	local stroke = addStroke(btn, COLORS.Stroke, 0.78, 1)

	table.insert(globalConnections, btn.MouseEnter:Connect(function()
		btn.BackgroundColor3 = COLORS.ButtonHover
		stroke.Transparency = 0.3
	end))
	table.insert(globalConnections, btn.MouseLeave:Connect(function()
		btn.BackgroundColor3 = COLORS.ButtonBg
		stroke.Transparency = 0.78
	end))

	return btn, stroke
end

local rotLeftBtn = createCameraBarButton("RotateLeftButton", "< Girar", 62, 1)
local rotAutoBtn = createCameraBarButton("AutoRotateButton", "Auto: ON", 76, 2)
local rotRightBtn = createCameraBarButton("RotateRightButton", "Girar >", 62, 3)
local zoomToggleBtn = createCameraBarButton("ZoomToggleButton", "Zoom: Corpo", 98, 4)

-- ============================================================================
-- 4. CONSTRUTORES DE CONTROLES INTERNOS + SINCRONIZAÇÃO DE ESTADO
-- ============================================================================
type BodyTypeBtnRef = {
	index: number,
	button: TextButton,
	stroke: UIStroke,
}

type ScaleRowRef = {
	field: string,
	limit: ScaleLimit,
	valueLabel: TextLabel,
	fillBar: Frame,
	minusBtn: TextButton,
	plusBtn: TextButton,
}

type SwatchRef = {
	index: number,
	button: TextButton,
	stroke: UIStroke,
	dot: Frame,
}

type SelectorRef = {
	field: string,
	listGetter: () -> { any },
	valueLabel: TextLabel,
	counterLabel: TextLabel,
}

local bodyTypeRefs: { BodyTypeBtnRef } = {}
local scaleRowRefs: { ScaleRowRef } = {}
local swatchGroups: { { field: string, items: { SwatchRef } } } = {}
local selectorRefs: { SelectorRef } = {}

local function clearDynamicConnections()
	for _, conn in dynamicConnections do
		conn:Disconnect()
	end
	table.clear(dynamicConnections)
end

local function refreshAllUI()
	for _, ref in bodyTypeRefs do
		local selected = (profile.BodyTypeIndex == ref.index)
		ref.button.BackgroundColor3 = if selected then Color3.fromRGB(30, 48, 68) else COLORS.ButtonBg
		ref.button.BackgroundTransparency = if selected then 0.06 else 0.28
		ref.button.TextColor3 = if selected then COLORS.TextPrimary else COLORS.TextMuted
		ref.button.Font = if selected then Enum.Font.GothamBold else Enum.Font.GothamMedium
		ref.stroke.Color = if selected then COLORS.ChakraCyan else COLORS.Stroke
		ref.stroke.Transparency = if selected then 0.15 else 0.85
		ref.stroke.Thickness = if selected then 1.4 else 1
	end

	for _, row in scaleRowRefs do
		local currentVal = (profile :: any)[row.field] :: number
		local pct = math.round(currentVal * 100)
		row.valueLabel.Text = string.format("%d%%", pct)

		local span = math.max(0.01, row.limit.Max - row.limit.Min)
		local ratio = math.clamp((currentVal - row.limit.Min) / span, 0, 1)
		row.fillBar.Size = UDim2.fromScale(ratio, 1)

		local atMin = currentVal <= row.limit.Min + 0.001
		local atMax = currentVal >= row.limit.Max - 0.001
		row.minusBtn.TextColor3 = if atMin then COLORS.TextDim else COLORS.TextPrimary
		row.minusBtn.BackgroundTransparency = if atMin then 0.55 else 0.18
		row.plusBtn.TextColor3 = if atMax then COLORS.TextDim else COLORS.TextPrimary
		row.plusBtn.BackgroundTransparency = if atMax then 0.55 else 0.18
	end

	for _, sel in selectorRefs do
		local list = sel.listGetter()
		local count = math.max(1, #list)
		local idx = clampIndex((profile :: any)[sel.field], count)
		local label = getOptionLabel(list[idx], "Padrão " .. tostring(idx))
		sel.valueLabel.Text = label
		sel.counterLabel.Text = string.format("%d / %d", idx, count)
	end

	for _, group in swatchGroups do
		local selectedIdx = (profile :: any)[group.field] :: number
		for _, swatch in group.items do
			local selected = (swatch.index == selectedIdx)
			swatch.stroke.Color = if selected then COLORS.Gold else COLORS.Stroke
			swatch.stroke.Transparency = if selected then 0 else 0.72
			swatch.stroke.Thickness = if selected then 2.4 else 1
			swatch.dot.Visible = selected
		end
	end
end

local function updateProfileField(field: string, value: any)
	(profile :: any)[field] = value
	refreshAllUI()
	if remoteEvent then
		remoteEvent:FireServer("UpdateProfile", { [field] = value })
	end
end

local function createBodyTypeSelector(parent: Instance, layoutOrder: number)
	createSectionTitle(parent, "Sexo / Tipo de Corpo", layoutOrder)

	local row = Instance.new("Frame")
	row.Name = "BodyTypeRow"
	row.Size = UDim2.new(1, 0, 0, 34)
	row.BackgroundTransparency = 1
	row.LayoutOrder = layoutOrder + 1
	row.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.Parent = row

	local count = math.max(1, #config.BodyTypes)
	for i, entry in config.BodyTypes do
		local btn = Instance.new("TextButton")
		btn.Name = "BodyType_" .. tostring(i)
		btn.Size = UDim2.new(1 / count, -math.floor(6 * (count - 1) / count), 1, 0)
		btn.BackgroundColor3 = COLORS.ButtonBg
		btn.BackgroundTransparency = 0.25
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Font = Enum.Font.GothamMedium
		btn.Text = getOptionLabel(entry, "Tipo " .. tostring(i))
		btn.TextSize = 12
		btn.TextColor3 = COLORS.TextMuted
		btn.Parent = row
		addCorner(btn, 7)
		local stroke = addStroke(btn, COLORS.Stroke, 0.85, 1)

		table.insert(bodyTypeRefs, {
			index = i,
			button = btn,
			stroke = stroke,
		})

		table.insert(dynamicConnections, btn.Activated:Connect(function()
			updateProfileField("BodyTypeIndex", i)
		end))
	end
end

local function createScaleControl(parent: Instance, title: string, field: string, limit: ScaleLimit, layoutOrder: number)
	local card = Instance.new("Frame")
	card.Name = "Scale_" .. field
	card.Size = UDim2.new(1, 0, 0, 52)
	card.BackgroundColor3 = COLORS.CardBg
	card.BackgroundTransparency = 0.28
	card.BorderSizePixel = 0
	card.LayoutOrder = layoutOrder
	card.Parent = parent
	addCorner(card, 8)
	addStroke(card, COLORS.Stroke, 0.88, 1)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = card

	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.Size = UDim2.new(0.6, 0, 0, 16)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.Text = title
	label.TextSize = 12
	label.TextColor3 = COLORS.TextPrimary
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = card

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.AnchorPoint = Vector2.new(1, 0)
	valueLabel.Position = UDim2.new(1, 0, 0, 0)
	valueLabel.Size = UDim2.new(0.4, 0, 0, 16)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.Text = "100%"
	valueLabel.TextSize = 12
	valueLabel.TextColor3 = COLORS.ChakraCyan
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.Parent = card

	local controls = Instance.new("Frame")
	controls.Name = "Controls"
	controls.AnchorPoint = Vector2.new(0, 1)
	controls.Position = UDim2.new(0, 0, 1, 0)
	controls.Size = UDim2.new(1, 0, 0, 22)
	controls.BackgroundTransparency = 1
	controls.Parent = card

	local minusBtn = Instance.new("TextButton")
	minusBtn.Name = "Minus"
	minusBtn.AnchorPoint = Vector2.new(0, 0.5)
	minusBtn.Position = UDim2.new(0, 0, 0.5, 0)
	minusBtn.Size = UDim2.fromOffset(26, 22)
	minusBtn.BackgroundColor3 = COLORS.ButtonBg
	minusBtn.BackgroundTransparency = 0.18
	minusBtn.BorderSizePixel = 0
	minusBtn.AutoButtonColor = false
	minusBtn.Font = Enum.Font.GothamBold
	minusBtn.Text = "-"
	minusBtn.TextSize = 14
	minusBtn.TextColor3 = COLORS.TextPrimary
	minusBtn.Parent = controls
	addCorner(minusBtn, 6)
	addStroke(minusBtn, COLORS.Stroke, 0.82, 1)

	local plusBtn = Instance.new("TextButton")
	plusBtn.Name = "Plus"
	plusBtn.AnchorPoint = Vector2.new(1, 0.5)
	plusBtn.Position = UDim2.new(1, 0, 0.5, 0)
	plusBtn.Size = UDim2.fromOffset(26, 22)
	plusBtn.BackgroundColor3 = COLORS.ButtonBg
	plusBtn.BackgroundTransparency = 0.18
	plusBtn.BorderSizePixel = 0
	plusBtn.AutoButtonColor = false
	plusBtn.Font = Enum.Font.GothamBold
	plusBtn.Text = "+"
	plusBtn.TextSize = 14
	plusBtn.TextColor3 = COLORS.TextPrimary
	plusBtn.Parent = controls
	addCorner(plusBtn, 6)
	addStroke(plusBtn, COLORS.Stroke, 0.82, 1)

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Position = UDim2.new(0.5, 0, 0.5, 0)
	track.Size = UDim2.new(1, -68, 0, 8)
	track.BackgroundColor3 = COLORS.TrackBg
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = controls
	addCorner(track, 4)
	addStroke(track, COLORS.Stroke, 0.88, 1)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0.5, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.Parent = track
	addCorner(fill, 4)
	addGradient(fill, COLORS.ChakraBlue, COLORS.ChakraCyan, 0)

	table.insert(scaleRowRefs, {
		field = field,
		limit = limit,
		valueLabel = valueLabel,
		fillBar = fill,
		minusBtn = minusBtn,
		plusBtn = plusBtn,
	})

	table.insert(dynamicConnections, minusBtn.Activated:Connect(function()
		local current = (profile :: any)[field] :: number
		local nextVal = clampScale(current - limit.Step, limit)
		if math.abs(nextVal - current) > 0.0005 then
			updateProfileField(field, nextVal)
		end
	end))

	table.insert(dynamicConnections, plusBtn.Activated:Connect(function()
		local current = (profile :: any)[field] :: number
		local nextVal = clampScale(current + limit.Step, limit)
		if math.abs(nextVal - current) > 0.0005 then
			updateProfileField(field, nextVal)
		end
	end))
end

local function createCycleSelector(
	parent: Instance,
	title: string,
	field: string,
	listGetter: () -> { any },
	layoutOrder: number
)
	createSectionTitle(parent, title, layoutOrder)

	local card = Instance.new("Frame")
	card.Name = "Selector_" .. field
	card.Size = UDim2.new(1, 0, 0, 42)
	card.BackgroundColor3 = COLORS.CardBg
	card.BackgroundTransparency = 0.28
	card.BorderSizePixel = 0
	card.LayoutOrder = layoutOrder + 1
	card.Parent = parent
	addCorner(card, 8)
	addStroke(card, COLORS.Stroke, 0.88, 1)

	local prevBtn = Instance.new("TextButton")
	prevBtn.Name = "Prev"
	prevBtn.AnchorPoint = Vector2.new(0, 0.5)
	prevBtn.Position = UDim2.new(0, 6, 0.5, 0)
	prevBtn.Size = UDim2.fromOffset(30, 30)
	prevBtn.BackgroundColor3 = COLORS.ButtonBg
	prevBtn.BackgroundTransparency = 0.18
	prevBtn.BorderSizePixel = 0
	prevBtn.AutoButtonColor = false
	prevBtn.Font = Enum.Font.GothamBold
	prevBtn.Text = "<"
	prevBtn.TextSize = 14
	prevBtn.TextColor3 = COLORS.TextPrimary
	prevBtn.Parent = card
	addCorner(prevBtn, 7)
	addStroke(prevBtn, COLORS.Stroke, 0.82, 1)

	local nextBtn = Instance.new("TextButton")
	nextBtn.Name = "Next"
	nextBtn.AnchorPoint = Vector2.new(1, 0.5)
	nextBtn.Position = UDim2.new(1, -6, 0.5, 0)
	nextBtn.Size = UDim2.fromOffset(30, 30)
	nextBtn.BackgroundColor3 = COLORS.ButtonBg
	nextBtn.BackgroundTransparency = 0.18
	nextBtn.BorderSizePixel = 0
	nextBtn.AutoButtonColor = false
	nextBtn.Font = Enum.Font.GothamBold
	nextBtn.Text = ">"
	nextBtn.TextSize = 14
	nextBtn.TextColor3 = COLORS.TextPrimary
	nextBtn.Parent = card
	addCorner(nextBtn, 7)
	addStroke(nextBtn, COLORS.Stroke, 0.82, 1)

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.Position = UDim2.new(0, 42, 0, 4)
	valueLabel.Size = UDim2.new(1, -84, 0, 20)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.Text = "Padrão"
	valueLabel.TextSize = 13
	valueLabel.TextColor3 = COLORS.TextPrimary
	valueLabel.TextTruncate = Enum.TextTruncate.AtEnd
	valueLabel.Parent = card

	local counterLabel = Instance.new("TextLabel")
	counterLabel.Name = "Counter"
	counterLabel.Position = UDim2.new(0, 42, 0, 23)
	counterLabel.Size = UDim2.new(1, -84, 0, 14)
	counterLabel.BackgroundTransparency = 1
	counterLabel.Font = Enum.Font.GothamMedium
	counterLabel.Text = "1 / 1"
	counterLabel.TextSize = 10
	counterLabel.TextColor3 = COLORS.ChakraCyan
	counterLabel.Parent = card

	table.insert(selectorRefs, {
		field = field,
		listGetter = listGetter,
		valueLabel = valueLabel,
		counterLabel = counterLabel,
	})

	local function stepOption(delta: number)
		local count = math.max(1, #listGetter())
		local current = clampIndex((profile :: any)[field], count)
		local nextIdx = ((current - 1 + delta) % count) + 1
		updateProfileField(field, nextIdx)
	end

	table.insert(dynamicConnections, prevBtn.Activated:Connect(function()
		stepOption(-1)
	end))
	table.insert(dynamicConnections, nextBtn.Activated:Connect(function()
		stepOption(1)
	end))
end

local function createColorSwatchGrid(
	parent: Instance,
	title: string,
	field: string,
	colorList: { any },
	layoutOrder: number
)
	createSectionTitle(parent, title, layoutOrder)

	local count = math.max(1, #colorList)
	local colsPerRow = 9
	local rows = math.max(1, math.ceil(count / colsPerRow))
	local cardHeight = 20 + rows * 30 + math.max(0, rows - 1) * 9

	local card = Instance.new("Frame")
	card.Name = "Colors_" .. field
	card.Size = UDim2.new(1, 0, 0, cardHeight)
	card.BackgroundColor3 = COLORS.CardBg
	card.BackgroundTransparency = 0.28
	card.BorderSizePixel = 0
	card.LayoutOrder = layoutOrder + 1
	card.Parent = parent
	addCorner(card, 8)
	addStroke(card, COLORS.Stroke, 0.88, 1)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = card

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(30, 30)
	grid.CellPadding = UDim2.fromOffset(9, 9)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = card

	local items: { SwatchRef } = {}
	for i, entry in colorList do
		local color = getOptionColor(entry)
		local btn = Instance.new("TextButton")
		btn.Name = "Swatch_" .. tostring(i)
		btn.Size = UDim2.fromOffset(30, 30)
		btn.BackgroundColor3 = color
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.LayoutOrder = i
		btn.Parent = card
		addCorner(btn, 999)
		local stroke = addStroke(btn, COLORS.Stroke, 0.72, 1)

		local dot = Instance.new("Frame")
		dot.Name = "SelectedDot"
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(0.5, 0.5)
		dot.Size = UDim2.fromOffset(8, 8)
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.BorderSizePixel = 0
		dot.Visible = false
		dot.Parent = btn
		addCorner(dot, 999)
		addStroke(dot, Color3.new(0, 0, 0), 0.35, 1)

		table.insert(items, {
			index = i,
			button = btn,
			stroke = stroke,
			dot = dot,
		})

		table.insert(dynamicConnections, btn.Activated:Connect(function()
			updateProfileField(field, i)
		end))
	end

	table.insert(swatchGroups, {
		field = field,
		items = items,
	})
end

local function clearPageChildren(page: Frame)
	for _, child in page:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function buildAllTabContents()
	clearDynamicConnections()
	table.clear(bodyTypeRefs)
	table.clear(scaleRowRefs)
	table.clear(swatchGroups)
	table.clear(selectorRefs)

	clearPageChildren(bodyTab.page)
	clearPageChildren(faceHairTab.page)
	clearPageChildren(outfitTab.page)

	-- ABA 1: CORPO (sem HeadScale)
	createBodyTypeSelector(bodyTab.page, 10)
	createSectionTitle(bodyTab.page, "Proporções do Corpo", 20)
	createScaleControl(bodyTab.page, "Altura", "HeightScale", config.ScaleLimits.HeightScale, 21)
	createScaleControl(bodyTab.page, "Largura", "WidthScale", config.ScaleLimits.WidthScale, 22)
	createScaleControl(bodyTab.page, "Profundidade", "DepthScale", config.ScaleLimits.DepthScale, 23)
	createColorSwatchGrid(bodyTab.page, "Tom de Pele", "SkinToneIndex", config.SkinTones, 30)

	-- ABA 2: ROSTO & CABELO
	createCycleSelector(faceHairTab.page, "Rosto (Expressão)", "FaceIndex", function()
		return config.Faces
	end, 10)
	createColorSwatchGrid(faceHairTab.page, "Cor dos Olhos", "EyeColorIndex", config.EyeColors, 20)
	createCycleSelector(faceHairTab.page, "Cabelo (Estilo)", "HairStyleIndex", function()
		return config.HairStyles
	end, 30)
	createColorSwatchGrid(faceHairTab.page, "Cor do Cabelo", "HairColorIndex", config.HairColors, 40)

	-- ABA 3: VISUAL BASE
	createColorSwatchGrid(outfitTab.page, "Parte Superior / Camisa", "TopColorIndex", config.OutfitColors, 10)
	createColorSwatchGrid(outfitTab.page, "Parte Inferior / Calça", "BottomColorIndex", config.OutfitColors, 20)

	refreshAllUI()
end

-- ============================================================================
-- 5. CÂMERA AO VIVO FOCADA NO PERSONAGEM REAL (SURFACEGUI + LAYERED CLOTHING)
-- ============================================================================
local function setAutoRotate(enabled: boolean)
	autoRotate = enabled
	rotAutoBtn.Text = if enabled then "Auto: ON" else "Auto: OFF"
	rotAutoBtn.TextColor3 = if enabled then COLORS.ChakraCyan else COLORS.TextMuted
end

local function setZoomMode(mode: string)
	local normalized = if mode == "Rosto" then "Rosto" else "Corpo"
	zoomMode = normalized
	zoomToggleBtn.Text = "Zoom: " .. normalized
	zoomToggleBtn.TextColor3 = if normalized == "Rosto" then COLORS.Gold else COLORS.TextPrimary
end

local function cancelFovTween()
	if fovTween then
		fovTween:Cancel()
		fovTween = nil
	end
end

local function updateLiveCamera(dt: number)
	if not isOpen then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local char = localPlayer.Character
	if not char or not char.Parent then
		return
	end
	local rootPart = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	if not rootPart or not rootPart:IsA("BasePart") then
		return
	end

	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if math.abs(camera.FieldOfView - LIVE_CAM_FOV) > 0.05 then
		camera.FieldOfView = LIVE_CAM_FOV
	end

	if autoRotate and not isDraggingCamera then
		previewYaw += dt * 0.45
	end

	local isFace = (zoomMode == "Rosto")
	local heightFactor = math.clamp(profile.HeightScale, 0.96, 1.18)
	local targetDist = if isFace then FACE_CAM_DISTANCE else BODY_CAM_DISTANCE * heightFactor
	local targetHeight = if isFace then FACE_CAM_HEIGHT else BODY_CAM_HEIGHT
	local targetLateral = if isFace then FACE_CAM_LATERAL else BODY_CAM_LATERAL

	local focusPart: BasePart = rootPart
	if isFace then
		local head = char:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			focusPart = head
		end
	end

	local targetFocus = focusPart.Position + Vector3.new(0, if isFace then FACE_CAM_LOOK_HEIGHT else BODY_CAM_LOOK_HEIGHT, 0)
	if isFace and focusPart == rootPart then
		targetFocus = rootPart.Position + Vector3.new(0, 1.5, 0)
	end

	if needsCameraSnap or not curFocusPos then
		needsCameraSnap = false
		curCamDist = targetDist
		curCamHeight = targetHeight
		curCamLateral = targetLateral
		curFocusPos = targetFocus
	else
		local alpha = 1 - math.exp(-dt * 10)
		curCamDist += (targetDist - curCamDist) * alpha
		curCamHeight += (targetHeight - curCamHeight) * alpha
		curCamLateral += (targetLateral - curCamLateral) * alpha
		curFocusPos = curFocusPos:Lerp(targetFocus, alpha)
	end

	-- Base 0 = frente do personagem (LookVector horizontal do HumanoidRootPart)
	local rawLook = rootPart.CFrame.LookVector
	local flatLook = Vector3.new(rawLook.X, 0, rawLook.Z)
	if flatLook.Magnitude < 0.001 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end

	local camDir = CFrame.Angles(0, previewYaw, 0):VectorToWorldSpace(flatLook).Unit
	local camForward = -camDir
	local camRight = camForward:Cross(Vector3.yAxis).Unit

	local focusPos = curFocusPos :: Vector3
	local lookAt = focusPos + camRight * curCamLateral
	local camPos = focusPos + camDir * curCamDist + Vector3.new(0, curCamHeight, 0) + camRight * curCamLateral

	camera.CFrame = CFrame.lookAt(camPos, lookAt)
end

local function bindLiveCamera()
	cancelFovTween()
	local camera = workspace.CurrentCamera
	if camera then
		savedCameraType = camera.CameraType
		savedCameraFov = if camera.FieldOfView > 0 then camera.FieldOfView else DEFAULT_GAMEPLAY_FOV
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = LIVE_CAM_FOV
	else
		savedCameraType = Enum.CameraType.Custom
		savedCameraFov = DEFAULT_GAMEPLAY_FOV
	end

	previewYaw = 0
	needsCameraSnap = true
	curFocusPos = nil

	if not isLiveCamBound then
		isLiveCamBound = true
		RunService:BindToRenderStep(LIVE_CAM_BIND_NAME, Enum.RenderPriority.Camera.Value + 5, updateLiveCamera)
	end
end

local function unbindLiveCamera(smoothRestore: boolean)
	if isLiveCamBound then
		isLiveCamBound = false
		pcall(function()
			RunService:UnbindFromRenderStep(LIVE_CAM_BIND_NAME)
		end)
	end

	cancelFovTween()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end

	local currentMenu = localPlayer:GetAttribute("ActiveMenu")
	if currentMenu == "" then
		camera.CameraType = Enum.CameraType.Custom
	elseif savedCameraType then
		camera.CameraType = savedCameraType
	end

	local targetFov = if savedCameraFov > 45 and savedCameraFov <= 120 then savedCameraFov else DEFAULT_GAMEPLAY_FOV
	if smoothRestore then
		fovTween = TweenService:Create(
			camera,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ FieldOfView = targetFov }
		)
		fovTween:Play()
	else
		camera.FieldOfView = targetFov
	end
end

-- ============================================================================
-- 6. TROCA DE ABAS, COORDENAÇÃO VIA ActiveMenu & RESPONSIVIDADE
-- ============================================================================
local function setActiveTab(tabId: string)
	activeTab = tabId
	scrollFrame.CanvasPosition = Vector2.zero

	for _, tab in tabs do
		local selected = (tab.id == tabId)
		tab.page.Visible = selected
		tab.indicator.Visible = selected
		tab.button.BackgroundTransparency = if selected then 0.15 else 1
		tab.button.Font = if selected then Enum.Font.GothamBold else Enum.Font.GothamMedium
		tab.button.TextColor3 = if selected then COLORS.TextPrimary else COLORS.TextMuted
		tab.stroke.Transparency = if selected then 0.55 else 1
	end

	if tabId == "Rosto & Cabelo" then
		setZoomMode("Rosto")
	else
		setZoomMode("Corpo")
	end
end

local function setPanelOpen(openState: boolean)
	if isOpen == openState and panel.Visible == openState then
		return
	end
	isOpen = openState

	if panelTween then
		panelTween:Cancel()
		panelTween = nil
	end

	if openState then
		setZoomMode(if activeTab == "Rosto & Cabelo" then "Rosto" else "Corpo")
		panel.Position = UDim2.new(0, -16, 0.5, 0)
		panel.Visible = true
		cameraBar.Visible = true
		dragZone.Visible = true
		bindLiveCamera()
		panelTween = TweenService:Create(
			panel,
			TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0, 28, 0.5, 0) }
		)
		panelTween:Play()
	else
		isDraggingCamera = false
		dragZone.Visible = false
		cameraBar.Visible = false
		panel.Visible = false
		unbindLiveCamera(true)
	end
end

local function syncWithActiveMenu()
	local currentMenu = localPlayer:GetAttribute("ActiveMenu")
	setPanelOpen(currentMenu == "Customization")
end

local function updateResponsiveScale()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		return
	end
	local rawScale = math.min(viewport.X / 1280, viewport.Y / 720)
	local clamped = math.clamp(rawScale, 0.72, 1.35)
	panelScale.Scale = clamped
	cameraBarScale.Scale = clamped
end

local function bindCameraScale()
	if activeCameraConn then
		activeCameraConn:Disconnect()
		activeCameraConn = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		activeCameraConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
		updateResponsiveScale()
	end
end

-- Inicializa UI
buildAllTabContents()
setActiveTab("Corpo")
setAutoRotate(true)

for _, tab in tabs do
	table.insert(globalConnections, tab.button.Activated:Connect(function()
		setActiveTab(tab.id)
	end))
end

-- Controles da barra flutuante de câmera
table.insert(globalConnections, rotLeftBtn.Activated:Connect(function()
	setAutoRotate(false)
	previewYaw += math.rad(40)
end))
table.insert(globalConnections, rotRightBtn.Activated:Connect(function()
	setAutoRotate(false)
	previewYaw -= math.rad(40)
end))
table.insert(globalConnections, rotAutoBtn.Activated:Connect(function()
	setAutoRotate(not autoRotate)
end))
table.insert(globalConnections, zoomToggleBtn.Activated:Connect(function()
	setZoomMode(if zoomMode == "Corpo" then "Rosto" else "Corpo")
end))

-- Arraste livre em 360° na metade direita da tela (fora do painel esquerdo e da barra de câmera)
table.insert(globalConnections, dragZone.InputBegan:Connect(function(input: InputObject)
	if not isOpen or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end
	local panelRightEdge = panel.AbsolutePosition.X + panel.AbsoluteSize.X
	if input.Position.X < panelRightEdge then
		return
	end
	isDraggingCamera = true
	lastDragX = input.Position.X
	setAutoRotate(false)
end))

table.insert(globalConnections, UserInputService.InputChanged:Connect(function(input: InputObject)
	if isDraggingCamera and input.UserInputType == Enum.UserInputType.MouseMovement then
		local deltaX = input.Position.X - lastDragX
		lastDragX = input.Position.X
		previewYaw -= deltaX * 0.009
	end
end))

table.insert(globalConnections, UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		isDraggingCamera = false
	end
end))

-- Botões de retorno ao Menu Inicial e Reset
table.insert(globalConnections, closeXBtn.Activated:Connect(function()
	fireOpenMenu("MainMenu")
end))
table.insert(globalConnections, closeXBtn.MouseEnter:Connect(function()
	closeXBtn.BackgroundColor3 = COLORS.ButtonHover
	closeXStroke.Transparency = 0.25
end))
table.insert(globalConnections, closeXBtn.MouseLeave:Connect(function()
	closeXBtn.BackgroundColor3 = COLORS.ButtonBg
	closeXStroke.Transparency = 0.78
end))

table.insert(globalConnections, saveBackBtn.Activated:Connect(function()
	fireOpenMenu("MainMenu")
end))
table.insert(globalConnections, saveBackBtn.MouseEnter:Connect(function()
	saveBackBtn.BackgroundColor3 = Color3.fromRGB(32, 72, 62)
	saveBackStroke.Transparency = 0.1
end))
table.insert(globalConnections, saveBackBtn.MouseLeave:Connect(function()
	saveBackBtn.BackgroundColor3 = Color3.fromRGB(24, 52, 46)
	saveBackStroke.Transparency = 0.35
end))

table.insert(globalConnections, resetBtn.Activated:Connect(function()
	profile = buildDefaultProfile()
	refreshAllUI()
	if remoteEvent then
		remoteEvent:FireServer("ResetProfile")
	end
end))
table.insert(globalConnections, resetBtn.MouseEnter:Connect(function()
	resetBtn.BackgroundTransparency = 0.05
	resetStroke.Transparency = 0.2
end))
table.insert(globalConnections, resetBtn.MouseLeave:Connect(function()
	resetBtn.BackgroundTransparency = 0.16
	resetStroke.Transparency = 0.45
end))

-- Observa ActiveMenu e reposiciona câmera se personagem renascer enquanto aberta
table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("ActiveMenu"):Connect(syncWithActiveMenu))
syncWithActiveMenu()

table.insert(globalConnections, localPlayer.CharacterAdded:Connect(function()
	if isOpen then
		needsCameraSnap = true
		curFocusPos = nil
	end
end))

-- Escala responsiva da câmera
table.insert(globalConnections, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCameraScale))
bindCameraScale()

-- Se CharacterCustomizationConfig replicar depois da inicialização, recarrega opções
if not ReplicatedStorage:FindFirstChild("CharacterCustomizationConfig") then
	table.insert(globalConnections, ReplicatedStorage.ChildAdded:Connect(function(child)
		if child.Name == "CharacterCustomizationConfig" then
			local loaded = tryLoadConfigModule(child)
			if loaded then
				config = loaded
				applyServerProfile(profile :: any)
				buildAllTabContents()
			end
		end
	end))
end

-- Conexão assíncrona com RemoteEvent ReplicatedStorage/Remotes/CharacterCustomization
task.spawn(function()
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
		or ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotesFolder or not screenGui.Parent then
		return
	end

	local remote = remotesFolder:FindFirstChild(config.RemoteName)
		or remotesFolder:WaitForChild(config.RemoteName, 15)
	if not remote or not remote:IsA("RemoteEvent") or not screenGui.Parent then
		return
	end

	remoteEvent = remote
	table.insert(globalConnections, remote.OnClientEvent:Connect(function(action: string, payload: any)
		if action == "SyncProfile" and typeof(payload) == "table" then
			applyServerProfile(payload)
			refreshAllUI()
		end
	end))

	remote:FireServer("RequestProfile")
end)

-- Limpeza completa ao destruir a ScreenGui
screenGui.Destroying:Connect(function()
	isOpen = false
	isDraggingCamera = false
	unbindLiveCamera(false)
	clearDynamicConnections()
	if activeCameraConn then
		activeCameraConn:Disconnect()
		activeCameraConn = nil
	end
	if panelTween then
		panelTween:Cancel()
		panelTween = nil
	end
	for _, conn in globalConnections do
		conn:Disconnect()
	end
	table.clear(globalConnections)
end)
