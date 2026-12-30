--!strict
-- ShinobiHUD.client.luau
-- HUD shinobi moderna, responsiva, focada 100% em gameplay e desacoplada da lógica de combate/movimentação.
-- Lê estado via atributos do LocalPlayer e Humanoid do personagem atual.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local VfxKitRegistry = require(SharedFolder:WaitForChild("VfxKitRegistry"))
local lastObservedLevel: number? = nil

-- Limpa quaisquer instâncias anteriores de HUD antes de construir a nova
local function destroyExistingHuds()
	for _, child in playerGui:GetChildren() do
		if child.Name == "ShinobiHUD" or child.Name == "StaminaHUD" or child.Name == "ShinobiCrosshairGui" then
			child:Destroy()
		end
	end
end

destroyExistingHuds()

-- Paleta & Estética Shinobi
local COLORS = {
	PanelBg = Color3.fromRGB(13, 17, 25),
	PanelBgTop = Color3.fromRGB(22, 28, 40),
	PanelBgBottom = Color3.fromRGB(10, 13, 19),
	TrackBg = Color3.fromRGB(25, 31, 44),
	Stroke = Color3.fromRGB(215, 226, 255),
	TextPrimary = Color3.fromRGB(244, 247, 255),
	TextMuted = Color3.fromRGB(165, 178, 204),
	KeycapBg = Color3.fromRGB(32, 40, 56),
	KeycapStroke = Color3.fromRGB(115, 135, 170),

	HpGreen = Color3.fromRGB(46, 213, 115),
	HpGreenDark = Color3.fromRGB(28, 155, 82),
	HpAmber = Color3.fromRGB(255, 175, 40),
	HpAmberDark = Color3.fromRGB(212, 118, 15),
	HpRed = Color3.fromRGB(245, 72, 88),
	HpRedDark = Color3.fromRGB(185, 35, 52),

	ChakraCyan = Color3.fromRGB(38, 214, 255),
	ChakraBlue = Color3.fromRGB(30, 128, 255),

	StaminaYellow = Color3.fromRGB(255, 224, 68),
	StaminaYellowDark = Color3.fromRGB(224, 166, 20),
	StaminaAmber = Color3.fromRGB(255, 180, 48),
	StaminaRed = Color3.fromRGB(240, 68, 82),
	StaminaRedDark = Color3.fromRGB(178, 36, 48),

	Gold = Color3.fromRGB(255, 196, 86),
	MutedRed = Color3.fromRGB(220, 92, 102),

	TaijutsuLightGreen = Color3.fromRGB(78, 224, 130),
	ShurikenCyan = Color3.fromRGB(92, 224, 255),
	ClonePurple = Color3.fromRGB(174, 114, 255),
	CloneCyan = Color3.fromRGB(64, 226, 255),
	ComboGold = Color3.fromRGB(255, 190, 58),
	ComboOrange = Color3.fromRGB(240, 82, 48),
	HeavyChargeFull = Color3.fromRGB(255, 76, 54),
}

local CHAKRA_LOW_THRESHOLD = 0.20
local CHAKRA_AUTO_DISABLED_BANNER_DURATION = 2.2
local LOW_CHAKRA_SOUND_COOLDOWN = 3.5
local LOW_CHAKRA_ALERT_RED = Color3.fromRGB(255, 92, 108)

-- Dimensões base para cálculo responsivo anti-sobreposição
local STATUS_PANEL_WIDTH = 276
local STATUS_PANEL_HEIGHT = 162
local STATUS_MARGIN_LEFT = 18
local HOTBAR_BASE_WIDTH = 520 -- Compactado: apenas slots reais/equipados aparecem na JutsuBar

-- Helpers de criação de UI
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

local function addPanelGradient(parent: Instance, topColor: Color3, bottomColor: Color3, rotation: number?): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(topColor, bottomColor)
	gradient.Rotation = rotation or 90
	gradient.Parent = parent
	return gradient
end

local function createStyledPanel(name: string, parent: Instance): Frame
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.BackgroundColor3 = COLORS.PanelBg
	panel.BackgroundTransparency = 0.16
	panel.BorderSizePixel = 0
	panel.Parent = parent

	addCorner(panel, 10)
	addStroke(panel, COLORS.Stroke, 0.82, 1)
	addPanelGradient(panel, COLORS.PanelBgTop, COLORS.PanelBgBottom, 115)

	return panel
end

type ResourceBarRefs = {
	container: Frame,
	track: Frame,
	fill: Frame,
	fillGradient: UIGradient,
	glowOverlay: Frame,
	trackStroke: UIStroke,
	valueLabel: TextLabel,
}

local function createResourceBar(
	name: string,
	parent: Instance,
	layoutOrder: number,
	colorLeft: Color3,
	colorRight: Color3,
	initialText: string
): ResourceBarRefs
	local container = Instance.new("Frame")
	container.Name = name
	container.Size = UDim2.new(1, 0, 0, 22)
	container.BackgroundTransparency = 1
	container.LayoutOrder = layoutOrder
	container.Parent = parent

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Size = UDim2.fromScale(1, 1)
	track.BackgroundColor3 = COLORS.TrackBg
	track.BackgroundTransparency = 0.15
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = container
	addCorner(track, 6)
	local trackStroke = addStroke(track, COLORS.Stroke, 0.84, 1)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = track
	addCorner(fill, 6)
	local fillGradient = addPanelGradient(fill, colorLeft, colorRight, 0)

	-- Brilho superior sutil estilo anime
	local sheen = Instance.new("Frame")
	sheen.Name = "Sheen"
	sheen.Size = UDim2.new(1, 0, 0.42, 0)
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BackgroundTransparency = 0.82
	sheen.BorderSizePixel = 0
	sheen.ZIndex = 3
	sheen.Parent = fill

	-- Camada de pulso para estados especiais (ex.: concentrando chakra / exausto)
	local glowOverlay = Instance.new("Frame")
	glowOverlay.Name = "GlowOverlay"
	glowOverlay.Size = UDim2.fromScale(1, 1)
	glowOverlay.BackgroundColor3 = Color3.new(1, 1, 1)
	glowOverlay.BackgroundTransparency = 1
	glowOverlay.BorderSizePixel = 0
	glowOverlay.ZIndex = 4
	glowOverlay.Parent = track
	addCorner(glowOverlay, 6)

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "ValueLabel"
	valueLabel.Size = UDim2.new(1, -14, 1, 0)
	valueLabel.Position = UDim2.fromOffset(7, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.Text = initialText
	valueLabel.TextColor3 = COLORS.TextPrimary
	valueLabel.TextSize = 11
	valueLabel.TextXAlignment = Enum.TextXAlignment.Left
	valueLabel.TextStrokeColor3 = Color3.fromRGB(8, 10, 14)
	valueLabel.TextStrokeTransparency = 0.4
	valueLabel.ZIndex = 5
	valueLabel.Parent = track

	return {
		container = container,
		track = track,
		fill = fill,
		fillGradient = fillGradient,
		glowOverlay = glowOverlay,
		trackStroke = trackStroke,
		valueLabel = valueLabel,
	}
end

-- Construção da ScreenGui principal
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ShinobiHUD"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
screenGui.DisplayOrder = 10
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local function createPanelScale(parent: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = parent
	return scale
end

-- Carregamento seguro de ReplicatedStorage/Shared/AssetRegistry para ícones 2D e SFX
local assetRegistry: any = nil

local function tryLoadAssetRegistry(): any
	if typeof(assetRegistry) == "table" then
		return assetRegistry
	end
	local ok, modResult = pcall(function()
		local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
		local module = if sharedFolder then sharedFolder:FindFirstChild("AssetRegistry") else nil
		if module and module:IsA("ModuleScript") then
			return (require :: any)(module)
		end
		return nil
	end)
	if ok and typeof(modResult) == "table" then
		assetRegistry = modResult
	end
	return assetRegistry
end

local function getAssetIcon(key: string): string?
	local registry = tryLoadAssetRegistry()
	if typeof(registry) ~= "table" then
		return nil
	end
	if typeof(registry.GetIcon) == "function" then
		local ok, iconId = pcall(registry.GetIcon, key)
		if ok and typeof(iconId) == "string" and iconId ~= "" then
			return iconId
		end
		return nil
	end
	if typeof(registry.Icons) == "table" then
		local iconId = registry.Icons[key]
		if typeof(iconId) == "string" and iconId ~= "" and string.find(iconId, "rbxassetid://", 1, true) ~= nil then
			return iconId
		end
	end
	return nil
end

-- Som de alerta de chakra baixo (criado uma única vez no screenGui, com fallback silencioso)
local lowChakraAlertSound: Sound? = nil
do
	local sound = Instance.new("Sound")
	sound.Name = "LowChakraAlertSound"
	sound.Volume = 0.22
	sound.PlaybackSpeed = 1.15
	sound.Looped = false

	local soundId = "rbxasset://sounds/electronicpingshort.wav"
	local registry = tryLoadAssetRegistry()
	if type(registry) == "table" and type(registry.HasSound) == "function" and type(registry.Sounds) == "table" then
		if registry.HasSound("LowChakraWarning") then
			soundId = registry.Sounds.LowChakraWarning
		elseif registry.HasSound("LowChakraAlert") then
			soundId = registry.Sounds.LowChakraAlert
		end
	end

	sound.SoundId = soundId
	sound.Parent = screenGui
	lowChakraAlertSound = sound
end

-- ============================================================================
-- 1. PAINEL INFERIOR ESQUERDO — PERFIL & BARRAS DO SHINOBI
-- ============================================================================
local statusPanel = createStyledPanel("StatusPanel", screenGui)
statusPanel.AnchorPoint = Vector2.new(0, 1)
statusPanel.Position = UDim2.new(0, STATUS_MARGIN_LEFT, 1, -16)
statusPanel.Size = UDim2.fromOffset(STATUS_PANEL_WIDTH, STATUS_PANEL_HEIGHT)
local statusScale = createPanelScale(statusPanel)
addStroke(statusPanel, COLORS.Gold, 0.42, 1.4)

-- Faixa rubra-dourada no topo do card de status (estética Red Cloud Chronicles)
local statusTopAccent = Instance.new("Frame")
statusTopAccent.Name = "TopAccent"
statusTopAccent.Position = UDim2.fromOffset(10, 0)
statusTopAccent.Size = UDim2.new(1, -20, 0, 2)
statusTopAccent.BackgroundColor3 = Color3.new(1, 1, 1)
statusTopAccent.BorderSizePixel = 0
statusTopAccent.ZIndex = 4
statusTopAccent.Parent = statusPanel
addPanelGradient(statusTopAccent, Color3.fromRGB(218, 48, 56), COLORS.Gold, 0)

local statusPadding = Instance.new("UIPadding")
statusPadding.PaddingTop = UDim.new(0, 10)
statusPadding.PaddingBottom = UDim.new(0, 10)
statusPadding.PaddingLeft = UDim.new(0, 12)
statusPadding.PaddingRight = UDim.new(0, 12)
statusPadding.Parent = statusPanel

local statusHeader = Instance.new("Frame")
statusHeader.Name = "Header"
statusHeader.Size = UDim2.new(1, 0, 0, 46)
statusHeader.BackgroundTransparency = 1
statusHeader.Parent = statusPanel

local portraitFrame = Instance.new("Frame")
portraitFrame.Name = "PortraitFrame"
portraitFrame.Position = UDim2.fromOffset(0, 0)
portraitFrame.Size = UDim2.fromOffset(46, 46)
portraitFrame.BackgroundColor3 = COLORS.TrackBg
portraitFrame.BackgroundTransparency = 0.08
portraitFrame.BorderSizePixel = 0
portraitFrame.ClipsDescendants = true
portraitFrame.Parent = statusHeader
addCorner(portraitFrame, 10)

local portraitStroke = addStroke(portraitFrame, Color3.new(1, 1, 1), 0.15, 1.6)
addPanelGradient(portraitStroke, COLORS.Gold, COLORS.ChakraCyan, 45)

local portraitImage = Instance.new("ImageLabel")
portraitImage.Name = "PortraitImage"
portraitImage.Size = UDim2.fromScale(1, 1)
portraitImage.BackgroundTransparency = 1
portraitImage.BorderSizePixel = 0
portraitImage.ScaleType = Enum.ScaleType.Crop
portraitImage.Image = ""
portraitImage.Parent = portraitFrame
addCorner(portraitImage, 10)

task.spawn(function()
	local ok, content = pcall(
		Players.GetUserThumbnailAsync,
		Players,
		localPlayer.UserId,
		Enum.ThumbnailType.HeadShot,
		Enum.ThumbnailSize.Size150x150
	)
	if ok and typeof(content) == "string" and content ~= "" and screenGui.Parent and portraitImage.Parent then
		portraitImage.Image = content
	end
end)

local displayNameLabel = Instance.new("TextLabel")
displayNameLabel.Name = "DisplayNameLabel"
displayNameLabel.Position = UDim2.fromOffset(56, 2)
displayNameLabel.Size = UDim2.new(1, -56, 0, 18)
displayNameLabel.BackgroundTransparency = 1
displayNameLabel.Font = Enum.Font.GothamBold
displayNameLabel.Text = localPlayer.DisplayName
displayNameLabel.TextColor3 = COLORS.TextPrimary
displayNameLabel.TextSize = 13
displayNameLabel.TextXAlignment = Enum.TextXAlignment.Left
displayNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
displayNameLabel.TextStrokeColor3 = Color3.fromRGB(8, 10, 14)
displayNameLabel.TextStrokeTransparency = 0.55
displayNameLabel.Parent = statusHeader

local rpgMetaLabel = Instance.new("TextLabel")
rpgMetaLabel.Name = "RpgMetaLabel"
rpgMetaLabel.Position = UDim2.fromOffset(56, 20)
rpgMetaLabel.Size = UDim2.new(1, -56, 0, 14)
rpgMetaLabel.BackgroundTransparency = 1
rpgMetaLabel.Font = Enum.Font.GothamMedium
rpgMetaLabel.Text = "Nv. 1 • Estudante • ¥ 100"
rpgMetaLabel.TextColor3 = COLORS.Gold
rpgMetaLabel.TextSize = 10
rpgMetaLabel.TextXAlignment = Enum.TextXAlignment.Left
rpgMetaLabel.TextTruncate = Enum.TextTruncate.AtEnd
rpgMetaLabel.Parent = statusHeader

local statusAlertLabel = Instance.new("TextLabel")
statusAlertLabel.Name = "AlertTag"
statusAlertLabel.Position = UDim2.fromOffset(56, 34)
statusAlertLabel.Size = UDim2.new(1, -56, 0, 13)
statusAlertLabel.BackgroundTransparency = 1
statusAlertLabel.Font = Enum.Font.GothamBold
statusAlertLabel.Text = ""
statusAlertLabel.TextColor3 = COLORS.ChakraCyan
statusAlertLabel.TextSize = 9
statusAlertLabel.TextXAlignment = Enum.TextXAlignment.Left
statusAlertLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusAlertLabel.Parent = statusHeader

local barsContainer = Instance.new("Frame")
barsContainer.Name = "BarsContainer"
barsContainer.Size = UDim2.new(1, 0, 1, -54)
barsContainer.Position = UDim2.fromOffset(0, 54)
barsContainer.BackgroundTransparency = 1
barsContainer.Parent = statusPanel

local barsLayout = Instance.new("UIListLayout")
barsLayout.FillDirection = Enum.FillDirection.Vertical
barsLayout.SortOrder = Enum.SortOrder.LayoutOrder
barsLayout.Padding = UDim.new(0, 5)
barsLayout.Parent = barsContainer

local hpBar = createResourceBar("HPBar", barsContainer, 1, COLORS.HpGreenDark, COLORS.HpGreen, "HP 100/100")
local chakraBar = createResourceBar("ChakraBar", barsContainer, 2, COLORS.ChakraBlue, COLORS.ChakraCyan, "CHAKRA 100/100")
local staminaBar = createResourceBar("StaminaBar", barsContainer, 3, COLORS.StaminaYellowDark, COLORS.StaminaYellow, "STAMINA 100/100")

-- Barra fina de XP logo abaixo das 3 barras principais
local xpTrack = Instance.new("Frame")
xpTrack.Name = "XPBar"
xpTrack.LayoutOrder = 4
xpTrack.Size = UDim2.new(1, 0, 0, 6)
xpTrack.BackgroundColor3 = COLORS.TrackBg
xpTrack.BackgroundTransparency = 0.15
xpTrack.BorderSizePixel = 0
xpTrack.ClipsDescendants = true
xpTrack.Parent = barsContainer
addCorner(xpTrack, 3)
addStroke(xpTrack, COLORS.Gold, 0.72, 1)

local xpFill = Instance.new("Frame")
xpFill.Name = "Fill"
xpFill.Size = UDim2.fromScale(0, 1)
xpFill.BackgroundColor3 = COLORS.Gold
xpFill.BorderSizePixel = 0
xpFill.Parent = xpTrack
addCorner(xpFill, 3)

-- ============================================================================
-- 2. BADGE FLUTUANTE DE COMBO (VISÍVEL SOMENTE QUANDO ComboCount >= 2)
-- ============================================================================
local comboBadge = Instance.new("Frame")
comboBadge.Name = "ComboBadge"
comboBadge.AnchorPoint = Vector2.new(0.5, 1)
comboBadge.Position = UDim2.new(0.5, 92, 1, -88)
comboBadge.Size = UDim2.fromOffset(118, 26)
comboBadge.BackgroundColor3 = Color3.new(1, 1, 1)
comboBadge.BackgroundTransparency = 0.08
comboBadge.BorderSizePixel = 0
comboBadge.Visible = false
comboBadge.Parent = screenGui
local comboScale = createPanelScale(comboBadge)
addCorner(comboBadge, 7)
local comboStroke = addStroke(comboBadge, COLORS.ComboGold, 0.15, 1.5)
addPanelGradient(comboBadge, COLORS.ComboGold, COLORS.ComboOrange, 15)

local comboLabel = Instance.new("TextLabel")
comboLabel.Name = "ComboLabel"
comboLabel.Size = UDim2.fromScale(1, 1)
comboLabel.BackgroundTransparency = 1
comboLabel.Font = Enum.Font.GothamBlack
comboLabel.Text = "COMBO x2"
comboLabel.TextColor3 = COLORS.TextPrimary
comboLabel.TextSize = 12
comboLabel.TextStrokeColor3 = Color3.fromRGB(28, 12, 4)
comboLabel.TextStrokeTransparency = 0.25
comboLabel.Parent = comboBadge

-- ============================================================================
-- 3. NOVA BARRA INFERIOR — 3 BLOCOS SEPARADOS (APENAS ÍCONES)
-- ============================================================================
local hotbarContainer = Instance.new("Frame")
hotbarContainer.Name = "HotbarContainer"
hotbarContainer.AnchorPoint = Vector2.new(0.5, 1)
hotbarContainer.Position = UDim2.new(0.5, 0, 1, -16)
hotbarContainer.AutomaticSize = Enum.AutomaticSize.X
hotbarContainer.Size = UDim2.fromOffset(0, 62)
hotbarContainer.BackgroundTransparency = 1
hotbarContainer.BorderSizePixel = 0
hotbarContainer.Parent = screenGui
local hotbarScale = createPanelScale(hotbarContainer)

local hotbarContainerLayout = Instance.new("UIListLayout")
hotbarContainerLayout.FillDirection = Enum.FillDirection.Horizontal
hotbarContainerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
hotbarContainerLayout.SortOrder = Enum.SortOrder.LayoutOrder
hotbarContainerLayout.Padding = UDim.new(0, 18)
hotbarContainerLayout.Parent = hotbarContainer

local function configureBlockPanel(panel: Frame, layoutOrder: number, paddingHorizontal: number, slotGap: number)
	panel.LayoutOrder = layoutOrder
	panel.AutomaticSize = Enum.AutomaticSize.X
	panel.Size = UDim2.fromOffset(0, 62)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, paddingHorizontal)
	pad.PaddingRight = UDim.new(0, paddingHorizontal)
	pad.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, slotGap)
	layout.Parent = panel
end

local function createDiscreteKeyLabel(parent: Instance, keyText: string, textColor: Color3): TextLabel
	local keyLabel = Instance.new("TextLabel")
	keyLabel.Name = "KeyLabel"
	keyLabel.Position = UDim2.fromOffset(4, 2)
	keyLabel.Size = UDim2.fromOffset(16, 13)
	keyLabel.BackgroundTransparency = 1
	keyLabel.Font = Enum.Font.GothamBold
	keyLabel.Text = keyText
	keyLabel.TextColor3 = textColor
	keyLabel.TextStrokeColor3 = Color3.fromRGB(6, 9, 14)
	keyLabel.TextStrokeTransparency = 0.28
	keyLabel.TextSize = 10
	keyLabel.TextXAlignment = Enum.TextXAlignment.Left
	keyLabel.ZIndex = 5
	keyLabel.Parent = parent
	return keyLabel
end

-- ----------------------------------------------------------------------------
-- BLOCO 1 (ESQUERDA) — MOBILIDADE & CLONE (UtilityBar, 2 slots 50x50)
-- ----------------------------------------------------------------------------
local utilityBar = createStyledPanel("UtilityBar", hotbarContainer)
configureBlockPanel(utilityBar, 1, 8, 6)

-- Slot Q: Shunshin
local dashFrame = Instance.new("Frame")
dashFrame.Name = "UtilitySlot_Q"
dashFrame.Size = UDim2.fromOffset(50, 50)
dashFrame.BackgroundColor3 = COLORS.TrackBg
dashFrame.BackgroundTransparency = 0.16
dashFrame.BorderSizePixel = 0
dashFrame.ClipsDescendants = true
dashFrame.LayoutOrder = 1
dashFrame.Parent = utilityBar
addCorner(dashFrame, 7)
local dashStroke = addStroke(dashFrame, COLORS.Gold, 0.35, 1)

local dashIcon = Instance.new("ImageLabel")
dashIcon.Name = "Icon"
dashIcon.Size = UDim2.fromScale(1, 1)
dashIcon.BackgroundTransparency = 1
dashIcon.BorderSizePixel = 0
dashIcon.ScaleType = Enum.ScaleType.Crop
dashIcon.ImageTransparency = 0.04
dashIcon.Image = ""
dashIcon.Visible = false
dashIcon.ZIndex = 1
dashIcon.Parent = dashFrame

local dashCooldownOverlay = Instance.new("Frame")
dashCooldownOverlay.Name = "CooldownOverlay"
dashCooldownOverlay.AnchorPoint = Vector2.new(0, 1)
dashCooldownOverlay.Position = UDim2.fromScale(0, 1)
dashCooldownOverlay.Size = UDim2.fromScale(1, 0)
dashCooldownOverlay.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
dashCooldownOverlay.BackgroundTransparency = 0.24
dashCooldownOverlay.BorderSizePixel = 0
dashCooldownOverlay.ZIndex = 2
dashCooldownOverlay.Parent = dashFrame

local dashCooldownBar = Instance.new("Frame")
dashCooldownBar.Name = "CooldownBar"
dashCooldownBar.AnchorPoint = Vector2.new(0, 1)
dashCooldownBar.Position = UDim2.fromScale(0, 1)
dashCooldownBar.Size = UDim2.new(1, 0, 0, 2)
dashCooldownBar.BackgroundColor3 = COLORS.Gold
dashCooldownBar.BorderSizePixel = 0
dashCooldownBar.ZIndex = 3
dashCooldownBar.Parent = dashFrame

local dashKeyLabel = createDiscreteKeyLabel(dashFrame, "Q", COLORS.Gold)

local dashCooldownText = Instance.new("TextLabel")
dashCooldownText.Name = "CooldownText"
dashCooldownText.Size = UDim2.fromScale(1, 1)
dashCooldownText.BackgroundTransparency = 1
dashCooldownText.Font = Enum.Font.GothamBlack
dashCooldownText.Text = ""
dashCooldownText.TextColor3 = COLORS.TextPrimary
dashCooldownText.TextStrokeColor3 = Color3.fromRGB(8, 10, 14)
dashCooldownText.TextStrokeTransparency = 0.18
dashCooldownText.TextSize = 11
dashCooldownText.Visible = false
dashCooldownText.ZIndex = 5
dashCooldownText.Parent = dashFrame

-- Slot Clone das Sombras (2 cargas sequenciais)
local cloneFrame = Instance.new("Frame")
cloneFrame.Name = "UtilitySlot_Clone"
cloneFrame.Size = UDim2.fromOffset(50, 50)
cloneFrame.BackgroundColor3 = COLORS.TrackBg
cloneFrame.BackgroundTransparency = 0.16
cloneFrame.BorderSizePixel = 0
cloneFrame.ClipsDescendants = true
cloneFrame.LayoutOrder = 2
cloneFrame.Parent = utilityBar
addCorner(cloneFrame, 7)
local cloneStroke = addStroke(cloneFrame, COLORS.CloneCyan, 0.25, 1)

local cloneIcon = Instance.new("ImageLabel")
cloneIcon.Name = "Icon"
cloneIcon.Size = UDim2.fromScale(1, 1)
cloneIcon.BackgroundTransparency = 1
cloneIcon.BorderSizePixel = 0
cloneIcon.ScaleType = Enum.ScaleType.Crop
cloneIcon.ImageTransparency = 0.04
cloneIcon.Image = ""
cloneIcon.Visible = false
cloneIcon.ZIndex = 1
cloneIcon.Parent = cloneFrame

local cloneDarkOverlay = Instance.new("Frame")
cloneDarkOverlay.Name = "DarkOverlay"
cloneDarkOverlay.Size = UDim2.fromScale(1, 1)
cloneDarkOverlay.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
cloneDarkOverlay.BackgroundTransparency = 1
cloneDarkOverlay.BorderSizePixel = 0
cloneDarkOverlay.ZIndex = 2
cloneDarkOverlay.Parent = cloneFrame

local cloneGlowOverlay = Instance.new("Frame")
cloneGlowOverlay.Name = "GlowOverlay"
cloneGlowOverlay.Size = UDim2.fromScale(1, 1)
cloneGlowOverlay.BackgroundColor3 = COLORS.CloneCyan
cloneGlowOverlay.BackgroundTransparency = 1
cloneGlowOverlay.BorderSizePixel = 0
cloneGlowOverlay.ZIndex = 3
cloneGlowOverlay.Parent = cloneFrame

local cloneTimeText = Instance.new("TextLabel")
cloneTimeText.Name = "RechargeText"
cloneTimeText.Position = UDim2.fromOffset(2, 13)
cloneTimeText.Size = UDim2.new(1, -4, 0, 18)
cloneTimeText.BackgroundTransparency = 1
cloneTimeText.Font = Enum.Font.GothamBlack
cloneTimeText.Text = ""
cloneTimeText.TextColor3 = COLORS.TextPrimary
cloneTimeText.TextStrokeColor3 = Color3.fromRGB(8, 10, 14)
cloneTimeText.TextStrokeTransparency = 0.18
cloneTimeText.TextSize = 11
cloneTimeText.Visible = false
cloneTimeText.ZIndex = 5
cloneTimeText.Parent = cloneFrame

type CloneChargeBarRefs = {
	track: Frame,
	fill: Frame,
	fillGradient: UIGradient,
	stroke: UIStroke,
}

local cloneChargeBarsContainer = Instance.new("Frame")
cloneChargeBarsContainer.Name = "ChargeBars"
cloneChargeBarsContainer.AnchorPoint = Vector2.new(0, 1)
cloneChargeBarsContainer.Position = UDim2.new(0, 4, 1, -3)
cloneChargeBarsContainer.Size = UDim2.new(1, -8, 0, 4)
cloneChargeBarsContainer.BackgroundTransparency = 1
cloneChargeBarsContainer.ZIndex = 5
cloneChargeBarsContainer.Parent = cloneFrame

local cloneChargeBars: { CloneChargeBarRefs } = {}
for i = 1, 2 do
	local track = Instance.new("Frame")
	track.Name = "ChargeBar" .. tostring(i)
	track.Size = UDim2.new(0.5, -2, 1, 0)
	track.Position = if i == 1 then UDim2.fromScale(0, 0) else UDim2.new(0.5, 2, 0, 0)
	track.BackgroundColor3 = Color3.fromRGB(12, 16, 26)
	track.BackgroundTransparency = 0.08
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.ZIndex = 5
	track.Parent = cloneChargeBarsContainer
	addCorner(track, 2)
	local barStroke = addStroke(track, COLORS.Stroke, 0.85, 1)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 6
	fill.Parent = track
	addCorner(fill, 2)
	local fillGradient = addPanelGradient(fill, COLORS.ClonePurple, COLORS.CloneCyan, 0)

	cloneChargeBars[i] = {
		track = track,
		fill = fill,
		fillGradient = fillGradient,
		stroke = barStroke,
	}
end

-- ----------------------------------------------------------------------------
-- BLOCO 2 (CENTRO) — COMBATE BASE (CombatBar, 3 slots 50x50: 1, 2, 3)
-- ----------------------------------------------------------------------------
local combatBar = createStyledPanel("CombatBar", hotbarContainer)
configureBlockPanel(combatBar, 2, 8, 6)

type HotbarBaseSlotRefs = {
	slotIndex: number,
	iconKey: string,
	accentColor: Color3,
	button: TextButton,
	stroke: UIStroke,
	glowOverlay: Frame,
	iconImage: ImageLabel,
	keyLabel: TextLabel,
	cooldownOverlay: Frame?,
	cooldownBar: Frame?,
	cooldownText: TextLabel?,
	lastCooldownTenths: number,
}

local baseHotbarSlots: { [number]: HotbarBaseSlotRefs } = {}

local BASE_SLOT_DEFS: { { index: number, key: string, iconKey: string, color: Color3 } } = {
	{ index = 1, key = "1", iconKey = "TaijutsuLight", color = COLORS.TaijutsuLightGreen },
	{ index = 2, key = "2", iconKey = "TaijutsuHeavy", color = COLORS.StaminaAmber },
	{ index = 3, key = "3", iconKey = "Shuriken", color = COLORS.ShurikenCyan },
}

for _, def in ipairs(BASE_SLOT_DEFS) do
	local btn = Instance.new("TextButton")
	btn.Name = "HotbarSlot_" .. def.key
	btn.Size = UDim2.fromOffset(50, 50)
	btn.BackgroundColor3 = COLORS.TrackBg
	btn.BackgroundTransparency = 0.2
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ClipsDescendants = true
	btn.LayoutOrder = def.index
	btn.Parent = combatBar
	addCorner(btn, 7)

	local slotStroke = addStroke(btn, COLORS.Stroke, 0.72, 1)

	local iconImage = Instance.new("ImageLabel")
	iconImage.Name = "Icon"
	iconImage.Size = UDim2.fromScale(1, 1)
	iconImage.BackgroundTransparency = 1
	iconImage.BorderSizePixel = 0
	iconImage.ScaleType = Enum.ScaleType.Crop
	iconImage.ImageTransparency = 0.04
	iconImage.Image = ""
	iconImage.Visible = false
	iconImage.ZIndex = 1
	iconImage.Parent = btn

	local glowOverlay = Instance.new("Frame")
	glowOverlay.Name = "ActiveGlow"
	glowOverlay.Size = UDim2.fromScale(1, 1)
	glowOverlay.BackgroundColor3 = def.color
	glowOverlay.BackgroundTransparency = 1
	glowOverlay.BorderSizePixel = 0
	glowOverlay.ZIndex = 2
	glowOverlay.Parent = btn

	local keyLabel = createDiscreteKeyLabel(btn, def.key, COLORS.TextPrimary)

	local cooldownOverlay: Frame? = nil
	local cooldownBar: Frame? = nil
	local cooldownText: TextLabel? = nil

	if def.index == 3 then
		local overlay = Instance.new("Frame")
		overlay.Name = "CooldownOverlay"
		overlay.AnchorPoint = Vector2.new(0, 1)
		overlay.Position = UDim2.fromScale(0, 1)
		overlay.Size = UDim2.fromScale(1, 0)
		overlay.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
		overlay.BackgroundTransparency = 0.26
		overlay.BorderSizePixel = 0
		overlay.ZIndex = 3
		overlay.Parent = btn
		cooldownOverlay = overlay

		local bar = Instance.new("Frame")
		bar.Name = "CooldownBar"
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.fromScale(0, 1)
		bar.Size = UDim2.new(1, 0, 0, 2)
		bar.BackgroundColor3 = def.color
		bar.BorderSizePixel = 0
		bar.ZIndex = 4
		bar.Parent = btn
		cooldownBar = bar

		local cdText = Instance.new("TextLabel")
		cdText.Name = "CooldownText"
		cdText.Size = UDim2.fromScale(1, 1)
		cdText.BackgroundTransparency = 1
		cdText.Font = Enum.Font.GothamBlack
		cdText.Text = ""
		cdText.TextColor3 = COLORS.TextPrimary
		cdText.TextStrokeColor3 = Color3.fromRGB(8, 10, 14)
		cdText.TextStrokeTransparency = 0.18
		cdText.TextSize = 11
		cdText.Visible = false
		cdText.ZIndex = 5
		cdText.Parent = btn
		cooldownText = cdText
	end

	baseHotbarSlots[def.index] = {
		slotIndex = def.index,
		iconKey = def.iconKey,
		accentColor = def.color,
		button = btn,
		stroke = slotStroke,
		glowOverlay = glowOverlay,
		iconImage = iconImage,
		keyLabel = keyLabel,
		cooldownOverlay = cooldownOverlay,
		cooldownBar = cooldownBar,
		cooldownText = cooldownText,
		lastCooldownTenths = -1,
	}
end

-- ----------------------------------------------------------------------------
-- BLOCO 3 (DIREITA) — JUTSUS (JutsuBar, 7 slots 46x50: 4..9, 0)
-- ----------------------------------------------------------------------------
local jutsuBar = createStyledPanel("JutsuBar", hotbarContainer)
configureBlockPanel(jutsuBar, 3, 8, 5)
local jutsuBarStroke = jutsuBar:FindFirstChildOfClass("UIStroke")

type JutsuSlotRefs = {
	keyText: string,
	button: TextButton,
	stroke: UIStroke,
	iconImage: ImageLabel,
	keyLabel: TextLabel,
	cooldownOverlay: Frame,
	cooldownBar: Frame,
	cooldownText: TextLabel,
	accentColor: Color3,
	hasJutsu: boolean,
	cooldownEndAttr: string,
	cooldownDurAttr: string,
	cooldownEnd: number,
	cooldownDur: number,
	wasOnCooldown: boolean,
	lastCooldownTenths: number,
}

local JUTSU_KEYS = { "4", "5", "6", "7", "8", "9", "0" }
local jutsuHotbarSlots: { [string]: JutsuSlotRefs } = {}

for offset, keyText in ipairs(JUTSU_KEYS) do
	local btn = Instance.new("TextButton")
	btn.Name = "HotbarSlot_" .. keyText
	btn.Size = UDim2.fromOffset(46, 50)
	btn.BackgroundColor3 = COLORS.TrackBg
	btn.BackgroundTransparency = 0.35
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ClipsDescendants = true
	btn.Visible = false -- Só exibe slots com Jutsu realmente equipado (evita slots vazios na HUD)
	btn.LayoutOrder = offset
	btn.Parent = jutsuBar
	addCorner(btn, 7)
	local slotStroke = addStroke(btn, COLORS.Stroke, 0.84, 1)

	local iconImage = Instance.new("ImageLabel")
	iconImage.Name = "Icon"
	iconImage.Size = UDim2.fromScale(1, 1)
	iconImage.BackgroundTransparency = 1
	iconImage.BorderSizePixel = 0
	iconImage.ScaleType = Enum.ScaleType.Crop
	iconImage.ImageTransparency = 0.04
	iconImage.Image = ""
	iconImage.Visible = false
	iconImage.ZIndex = 1
	iconImage.Parent = btn

	local cooldownOverlay = Instance.new("Frame")
	cooldownOverlay.Name = "CooldownOverlay"
	cooldownOverlay.AnchorPoint = Vector2.new(0, 1)
	cooldownOverlay.Position = UDim2.fromScale(0, 1)
	cooldownOverlay.Size = UDim2.fromScale(1, 0)
	cooldownOverlay.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
	cooldownOverlay.BackgroundTransparency = 0.24
	cooldownOverlay.BorderSizePixel = 0
	cooldownOverlay.ZIndex = 2
	cooldownOverlay.Parent = btn

	local cooldownBar = Instance.new("Frame")
	cooldownBar.Name = "CooldownBar"
	cooldownBar.AnchorPoint = Vector2.new(0, 1)
	cooldownBar.Position = UDim2.fromScale(0, 1)
	cooldownBar.Size = UDim2.new(0, 0, 0, 2)
	cooldownBar.BackgroundColor3 = COLORS.Stroke
	cooldownBar.BorderSizePixel = 0
	cooldownBar.ZIndex = 3
	cooldownBar.Parent = btn

	local keyLabel = createDiscreteKeyLabel(btn, keyText, COLORS.TextMuted)
	keyLabel.TextTransparency = 0.25

	local cooldownText = Instance.new("TextLabel")
	cooldownText.Name = "CooldownText"
	cooldownText.Size = UDim2.fromScale(1, 1)
	cooldownText.BackgroundTransparency = 1
	cooldownText.Font = Enum.Font.GothamBlack
	cooldownText.Text = ""
	cooldownText.TextColor3 = COLORS.TextPrimary
	cooldownText.TextStrokeColor3 = Color3.fromRGB(8, 10, 14)
	cooldownText.TextStrokeTransparency = 0.18
	cooldownText.TextSize = 11
	cooldownText.Visible = false
	cooldownText.ZIndex = 5
	cooldownText.Parent = btn

	jutsuHotbarSlots[keyText] = {
		keyText = keyText,
		button = btn,
		stroke = slotStroke,
		iconImage = iconImage,
		keyLabel = keyLabel,
		cooldownOverlay = cooldownOverlay,
		cooldownBar = cooldownBar,
		cooldownText = cooldownText,
		accentColor = COLORS.Stroke,
		hasJutsu = false,
		cooldownEndAttr = "JutsuCooldownEnd_" .. keyText,
		cooldownDurAttr = "JutsuCooldownDur_" .. keyText,
		cooldownEnd = 0,
		cooldownDur = 1,
		wasOnCooldown = false,
		lastCooldownTenths = -1,
	}
end

-- ----------------------------------------------------------------------------
-- BLOCO 4 (DIREITA FINAL) — 2 SLOTS RÁPIDOS DE CONSUMÍVEIS (Z / X)
-- ----------------------------------------------------------------------------
local consumableBar = createStyledPanel("ConsumableBar", hotbarContainer)
configureBlockPanel(consumableBar, 4, 8, 6)

type ConsumableQuickSlotRefs = {
	attrName: string,
	keyText: string,
	keyCode: Enum.KeyCode,
	button: TextButton,
	stroke: UIStroke,
	titleLabel: TextLabel,
	qtyLabel: TextLabel,
	accentBar: Frame,
}

local CONSUMABLE_DISPLAY: { [string]: { short: string, color: Color3 } } = {
	RamenIchiraku = { short = "RAMEN", color = COLORS.HpGreen },
	PilulaChakra = { short = "CHAKRA", color = COLORS.ChakraCyan },
	PilulaStamina = { short = "STAMINA", color = COLORS.StaminaAmber },
}

local consumableQuickSlots: { ConsumableQuickSlotRefs } = {}
local consumableQuickCounts: { [string]: number } = {}
local lastConsumableUseAt = 0

local QUICK_CONS_DEFS = {
	{ attrName = "QuickConsumable1", keyText = "Z", keyCode = Enum.KeyCode.Z, order = 1 },
	{ attrName = "QuickConsumable2", keyText = "X", keyCode = Enum.KeyCode.X, order = 2 },
}

local function triggerQuickConsumable(slot: ConsumableQuickSlotRefs)
	local now = os.clock()
	if now - lastConsumableUseAt < 0.35 then
		return
	end
	local rawId = localPlayer:GetAttribute(slot.attrName)
	if typeof(rawId) ~= "string" or rawId == "" then
		return
	end
	local qty = consumableQuickCounts[rawId] or 0
	if qty <= 0 then
		return
	end
	lastConsumableUseAt = now
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local invRemote = if remotesFolder then remotesFolder:FindFirstChild("InventoryAction") else nil
	if invRemote and invRemote:IsA("RemoteEvent") then
		invRemote:FireServer("UseConsumable", rawId)
	end
end

local function refreshConsumableQuickSlots()
	local rawJson = localPlayer:GetAttribute("QuickConsCountsJson")
	table.clear(consumableQuickCounts)
	if typeof(rawJson) == "string" and rawJson ~= "" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, rawJson)
		if ok and typeof(decoded) == "table" then
			for itemId, count in decoded do
				if typeof(itemId) == "string" and typeof(count) == "number" then
					consumableQuickCounts[itemId] = math.max(0, math.floor(count))
				end
			end
		end
	end

	for _, slot in ipairs(consumableQuickSlots) do
		local rawId = localPlayer:GetAttribute(slot.attrName)
		local itemId = if typeof(rawId) == "string" then rawId else ""
		local info = CONSUMABLE_DISPLAY[itemId]
		if info then
			local qty = consumableQuickCounts[itemId] or 0
			slot.titleLabel.Text = info.short
			slot.titleLabel.TextColor3 = if qty > 0 then info.color else COLORS.TextMuted
			slot.qtyLabel.Text = "x" .. tostring(qty)
			slot.qtyLabel.TextColor3 = if qty > 0 then COLORS.Gold else COLORS.MutedRed
			slot.qtyLabel.Visible = true
			slot.accentBar.BackgroundColor3 = if qty > 0 then info.color else COLORS.Stroke
			slot.accentBar.BackgroundTransparency = if qty > 0 then 0.1 else 0.72
			slot.stroke.Color = if qty > 0 then info.color else COLORS.Stroke
			slot.stroke.Transparency = if qty > 0 then 0.35 else 0.8
			slot.button.BackgroundTransparency = if qty > 0 then 0.16 else 0.34
		else
			slot.titleLabel.Text = "—"
			slot.titleLabel.TextColor3 = COLORS.TextMuted
			slot.qtyLabel.Visible = false
			slot.accentBar.BackgroundColor3 = COLORS.Stroke
			slot.accentBar.BackgroundTransparency = 0.85
			slot.stroke.Color = COLORS.Stroke
			slot.stroke.Transparency = 0.84
			slot.button.BackgroundTransparency = 0.36
		end
	end
end

for _, def in ipairs(QUICK_CONS_DEFS) do
	local btn = Instance.new("TextButton")
	btn.Name = "ConsumableSlot_" .. def.keyText
	btn.Size = UDim2.fromOffset(50, 50)
	btn.BackgroundColor3 = COLORS.TrackBg
	btn.BackgroundTransparency = 0.36
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ClipsDescendants = true
	btn.LayoutOrder = def.order
	btn.Parent = consumableBar
	addCorner(btn, 7)
	local slotStroke = addStroke(btn, COLORS.Stroke, 0.84, 1)

	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentBar"
	accentBar.AnchorPoint = Vector2.new(0, 1)
	accentBar.Position = UDim2.fromScale(0, 1)
	accentBar.Size = UDim2.new(1, 0, 0, 2)
	accentBar.BackgroundColor3 = COLORS.Stroke
	accentBar.BackgroundTransparency = 0.85
	accentBar.BorderSizePixel = 0
	accentBar.ZIndex = 3
	accentBar.Parent = btn

	createDiscreteKeyLabel(btn, def.keyText, COLORS.Gold)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "ShortName"
	titleLabel.Position = UDim2.fromOffset(2, 16)
	titleLabel.Size = UDim2.new(1, -4, 0, 16)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.Text = "—"
	titleLabel.TextSize = 9
	titleLabel.TextColor3 = COLORS.TextMuted
	titleLabel.ZIndex = 4
	titleLabel.Parent = btn

	local qtyLabel = Instance.new("TextLabel")
	qtyLabel.Name = "QtyLabel"
	qtyLabel.AnchorPoint = Vector2.new(1, 1)
	qtyLabel.Position = UDim2.new(1, -3, 1, -3)
	qtyLabel.Size = UDim2.fromOffset(26, 13)
	qtyLabel.BackgroundTransparency = 1
	qtyLabel.Font = Enum.Font.GothamBold
	qtyLabel.Text = "x0"
	qtyLabel.TextSize = 10
	qtyLabel.TextColor3 = COLORS.Gold
	qtyLabel.TextXAlignment = Enum.TextXAlignment.Right
	qtyLabel.Visible = false
	qtyLabel.ZIndex = 5
	qtyLabel.Parent = btn

	local slotRef: ConsumableQuickSlotRefs = {
		attrName = def.attrName,
		keyText = def.keyText,
		keyCode = def.keyCode,
		button = btn,
		stroke = slotStroke,
		titleLabel = titleLabel,
		qtyLabel = qtyLabel,
		accentBar = accentBar,
	}
	table.insert(consumableQuickSlots, slotRef)

	btn.Activated:Connect(function()
		triggerQuickConsumable(slotRef)
	end)
end

refreshConsumableQuickSlots()

-- ============================================================================
-- 4. BARRA DE CARGA PESADA (HEAVY CHARGE — SLOT 2)
-- ============================================================================
local heavyChargePanel = Instance.new("Frame")
heavyChargePanel.Name = "HeavyChargePanel"
heavyChargePanel.AnchorPoint = Vector2.new(0.5, 0.5)
heavyChargePanel.Position = UDim2.new(0.5, 0, 0.62, 0)
heavyChargePanel.Size = UDim2.fromOffset(160, 32)
heavyChargePanel.BackgroundTransparency = 1
heavyChargePanel.Visible = false
heavyChargePanel.Parent = screenGui
local heavyChargeScale = createPanelScale(heavyChargePanel)

local heavyChargeLabel = Instance.new("TextLabel")
heavyChargeLabel.Name = "ChargeLabel"
heavyChargeLabel.Size = UDim2.new(1, 0, 0, 16)
heavyChargeLabel.Position = UDim2.fromOffset(0, 0)
heavyChargeLabel.BackgroundTransparency = 1
heavyChargeLabel.Font = Enum.Font.GothamBlack
heavyChargeLabel.Text = "CARREGANDO..."
heavyChargeLabel.TextColor3 = COLORS.StaminaAmber
heavyChargeLabel.TextSize = 11
heavyChargeLabel.TextStrokeColor3 = Color3.fromRGB(8, 10, 14)
heavyChargeLabel.TextStrokeTransparency = 0.25
heavyChargeLabel.Parent = heavyChargePanel

local heavyChargeTrack = Instance.new("Frame")
heavyChargeTrack.Name = "Track"
heavyChargeTrack.AnchorPoint = Vector2.new(0.5, 0)
heavyChargeTrack.Position = UDim2.new(0.5, 0, 0, 18)
heavyChargeTrack.Size = UDim2.fromOffset(140, 8)
heavyChargeTrack.BackgroundColor3 = COLORS.TrackBg
heavyChargeTrack.BackgroundTransparency = 0.12
heavyChargeTrack.BorderSizePixel = 0
heavyChargeTrack.ClipsDescendants = true
heavyChargeTrack.Parent = heavyChargePanel
addCorner(heavyChargeTrack, 4)
local heavyChargeStroke = addStroke(heavyChargeTrack, COLORS.StaminaAmber, 0.35, 1)

local heavyChargeFill = Instance.new("Frame")
heavyChargeFill.Name = "Fill"
heavyChargeFill.Size = UDim2.fromScale(0, 1)
heavyChargeFill.BackgroundColor3 = COLORS.StaminaAmber
heavyChargeFill.BorderSizePixel = 0
heavyChargeFill.Parent = heavyChargeTrack
addCorner(heavyChargeFill, 4)

-- ============================================================================
-- 5. BARRA DE CARGA DE PULO (JUMP CHARGE — ESPAÇO SEGURADO)
-- ============================================================================
local jumpChargePanel = Instance.new("Frame")
jumpChargePanel.Name = "JumpChargePanel"
jumpChargePanel.AnchorPoint = Vector2.new(0.5, 0.5)
jumpChargePanel.Position = UDim2.new(0.5, 0, 0.68, 0)
jumpChargePanel.Size = UDim2.fromOffset(148, 24)
jumpChargePanel.BackgroundTransparency = 1
jumpChargePanel.Visible = false
jumpChargePanel.Parent = screenGui
local jumpChargeScale = createPanelScale(jumpChargePanel)

local jumpChargeLabel = Instance.new("TextLabel")
jumpChargeLabel.Name = "ChargeLabel"
jumpChargeLabel.Size = UDim2.new(1, 0, 0, 14)
jumpChargeLabel.Position = UDim2.fromOffset(0, 0)
jumpChargeLabel.BackgroundTransparency = 1
jumpChargeLabel.Font = Enum.Font.GothamBlack
jumpChargeLabel.Text = "CARREGANDO PULO"
jumpChargeLabel.TextColor3 = COLORS.Gold
jumpChargeLabel.TextSize = 10
jumpChargeLabel.TextStrokeColor3 = Color3.fromRGB(8, 10, 14)
jumpChargeLabel.TextStrokeTransparency = 0.25
jumpChargeLabel.Parent = jumpChargePanel

local jumpChargeTrack = Instance.new("Frame")
jumpChargeTrack.Name = "Track"
jumpChargeTrack.AnchorPoint = Vector2.new(0.5, 0)
jumpChargeTrack.Position = UDim2.new(0.5, 0, 0, 16)
jumpChargeTrack.Size = UDim2.fromOffset(140, 7)
jumpChargeTrack.BackgroundColor3 = COLORS.TrackBg
jumpChargeTrack.BackgroundTransparency = 0.12
jumpChargeTrack.BorderSizePixel = 0
jumpChargeTrack.ClipsDescendants = true
jumpChargeTrack.Parent = jumpChargePanel
addCorner(jumpChargeTrack, 4)
local jumpChargeStroke = addStroke(jumpChargeTrack, COLORS.Gold, 0.35, 1)

local jumpChargeFill = Instance.new("Frame")
jumpChargeFill.Name = "Fill"
jumpChargeFill.Size = UDim2.fromScale(0, 1)
jumpChargeFill.BackgroundColor3 = COLORS.Gold
jumpChargeFill.BorderSizePixel = 0
jumpChargeFill.Parent = jumpChargeTrack
addCorner(jumpChargeFill, 4)

-- ============================================================================
-- 6. BARRA COMPACTA SUPERIOR ESQUERDA — INVENTÁRIO [I] & MENU [P]
-- ============================================================================
local topLeftMenuBar = Instance.new("Frame")
topLeftMenuBar.Name = "TopLeftMenuBar"
topLeftMenuBar.AnchorPoint = Vector2.new(0, 0)
topLeftMenuBar.Position = UDim2.new(0, 20, 0, 20)
topLeftMenuBar.Size = UDim2.fromOffset(266, 34)
topLeftMenuBar.BackgroundTransparency = 1
topLeftMenuBar.Parent = screenGui
local topLeftMenuScale = createPanelScale(topLeftMenuBar)

local topLeftLayout = Instance.new("UIListLayout")
topLeftLayout.FillDirection = Enum.FillDirection.Horizontal
topLeftLayout.SortOrder = Enum.SortOrder.LayoutOrder
topLeftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
topLeftLayout.Padding = UDim.new(0, 8)
topLeftLayout.Parent = topLeftMenuBar

type TopLeftButtonRefs = {
	button: TextButton,
	stroke: UIStroke,
	iconImage: ImageLabel,
	iconBadge: Frame,
	titleLabel: TextLabel,
	iconKey: string,
}

local topLeftButtonRefs: { TopLeftButtonRefs } = {}

local function createTopLeftButton(
	name: string,
	layoutOrder: number,
	width: number,
	labelText: string,
	keyText: string,
	iconKey: string,
	accentColor: Color3,
	isDiscreet: boolean
): (TextButton, UIStroke)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.LayoutOrder = layoutOrder
	btn.Size = UDim2.fromOffset(width, 34)
	btn.BackgroundColor3 = COLORS.PanelBg
	btn.BackgroundTransparency = if isDiscreet then 0.24 else 0.14
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.Parent = topLeftMenuBar
	addCorner(btn, 9)
	local btnStroke = addStroke(btn, if isDiscreet then COLORS.Stroke else accentColor, if isDiscreet then 0.80 else 0.55, 1)
	addPanelGradient(btn, COLORS.PanelBgTop, COLORS.PanelBgBottom, 115)

	local iconBox = Instance.new("Frame")
	iconBox.Name = "IconBadge"
	iconBox.AnchorPoint = Vector2.new(0, 0.5)
	iconBox.Position = UDim2.new(0, 8, 0.5, 0)
	iconBox.Size = UDim2.fromOffset(18, 18)
	iconBox.BackgroundColor3 = accentColor
	iconBox.BackgroundTransparency = if isDiscreet then 0.86 else 0.80
	iconBox.BorderSizePixel = 0
	iconBox.Parent = btn
	addCorner(iconBox, 5)
	addStroke(iconBox, accentColor, if isDiscreet then 0.65 else 0.42, 1)

	local iconImage = Instance.new("ImageLabel")
	iconImage.Name = "IconImage"
	iconImage.AnchorPoint = Vector2.new(0, 0.5)
	iconImage.Position = UDim2.new(0, 8, 0.5, 0)
	iconImage.Size = UDim2.fromOffset(18, 18)
	iconImage.BackgroundTransparency = 1
	iconImage.BorderSizePixel = 0
	iconImage.ScaleType = Enum.ScaleType.Fit
	iconImage.Image = ""
	iconImage.Visible = false
	iconImage.ZIndex = 3
	iconImage.Parent = btn
	addCorner(iconImage, 4)

	if not isDiscreet then
		for cellIdx = 0, 3 do
			local col = cellIdx % 2
			local row = math.floor(cellIdx / 2)
			local pip = Instance.new("Frame")
			pip.Size = UDim2.fromOffset(4, 4)
			pip.Position = UDim2.fromOffset(4 + col * 6, 4 + row * 6)
			pip.BackgroundColor3 = accentColor
			pip.BorderSizePixel = 0
			pip.Parent = iconBox
			addCorner(pip, 1)
		end
	else
		for lineIdx = 0, 2 do
			local line = Instance.new("Frame")
			line.Size = UDim2.fromOffset(10, 2)
			line.Position = UDim2.fromOffset(4, 4 + lineIdx * 4)
			line.BackgroundColor3 = COLORS.TextMuted
			line.BorderSizePixel = 0
			line.Parent = iconBox
			addCorner(line, 1)
		end
	end

	local title = Instance.new("TextLabel")
	title.Name = "Label"
	title.AnchorPoint = Vector2.new(0, 0.5)
	title.Position = UDim2.new(0, 32, 0.5, 0)
	title.Size = UDim2.new(1, -68, 1, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = labelText
	title.TextColor3 = if isDiscreet then COLORS.TextMuted else COLORS.TextPrimary
	title.TextSize = 11
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = btn

	local keyBadge = Instance.new("TextLabel")
	keyBadge.Name = "KeyBadge"
	keyBadge.AnchorPoint = Vector2.new(1, 0.5)
	keyBadge.Position = UDim2.new(1, -8, 0.5, 0)
	keyBadge.Size = UDim2.fromOffset(22, 18)
	keyBadge.BackgroundColor3 = COLORS.KeycapBg
	keyBadge.BackgroundTransparency = 0.12
	keyBadge.Font = Enum.Font.GothamBold
	keyBadge.Text = keyText
	keyBadge.TextColor3 = if isDiscreet then COLORS.TextMuted else accentColor
	keyBadge.TextSize = 10
	keyBadge.Parent = btn
	addCorner(keyBadge, 4)
	addStroke(keyBadge, COLORS.KeycapStroke, 0.60, 1)

	table.insert(topLeftButtonRefs, {
		button = btn,
		stroke = btnStroke,
		iconImage = iconImage,
		iconBadge = iconBox,
		titleLabel = title,
		iconKey = iconKey,
	})

	return btn, btnStroke
end

local inventoryMenuBtn, inventoryMenuStroke = createTopLeftButton(
	"InventoryButton",
	1,
	152,
	"INVENTÁRIO",
	"I",
	"Inventory",
	COLORS.Gold,
	false
)
local pauseMenuBtn, pauseMenuStroke = createTopLeftButton(
	"PauseMenuButton",
	2,
	106,
	"MENU",
	"P",
	"Settings",
	COLORS.TextMuted,
	true
)

-- ============================================================================
-- ESTADO & SINCRONIZAÇÃO DE DADOS (ZERO MEMORY LEAKS)
-- ============================================================================
local globalConnections: { RBXScriptConnection } = {}
local characterConnections: { RBXScriptConnection } = {}
local currentCharacter: Model? = nil
local currentHumanoid: Humanoid? = nil
local activeCameraConn: RBXScriptConnection? = nil
local slotFlashTweens: { [Frame]: Tween } = {}

-- Estado alvo vs visual (interpolação suave sem criar Tweens por frame)
local state = {
	hp = 100,
	maxHp = 100,
	hpRatioDisplay = 1,

	chakra = 100,
	maxChakra = 100,
	chakraRatioDisplay = 1,
	isChargingChakra = false,

	stamina = 100,
	maxStamina = 100,
	staminaRatioDisplay = 1,
	isExhausted = false,

	isCastingJutsu = false,
	comboCount = 0,

	dashCooldownEnd = 0,
	dashCooldownDuration = 1.5,
	dashWasOnCooldown = false,
	dashLastTenths = -1,

	shurikenCooldownEnd = 0,
	shurikenCooldownDuration = 0.65,
	shurikenWasOnCooldown = false,

	shadowCloneCharges = 2,
	shadowCloneMaxCharges = 2,
	shadowCloneRechargeDuration = 11.0,
	shadowCloneRechargeEnd = 0,
	cloneLastTenths = -1,

	chakraControlActive = true,
	chakraControlAutoDisabledAt = 0,
	chakraControlAutoDisabledLocalAt = 0,

	activeHotbarSlot = 1,
	isThrowableEquipped = false,
	isHeavyCharging = false,
	heavyChargeAlpha = 0,
	isChargingJump = false,
	jumpChargeAlpha = 0,
	equippedFightingStyle = "KonohaBase",
	equippedThrowable = "ShurikenPadrao",
}

local wasLowChakraAlert = false
local wasChargingChakraVisual = false
local wasAutoDisabledBanner = false
local wasCastingJutsuVisual = false
local lastLowChakraSoundAt = -100

local jutsuConfig: any = nil
local currentJutsuLoadoutSlots: { [string]: string } = {}

local function getNumberAttr(name: string, defaultValue: number): number
	local val = localPlayer:GetAttribute(name)
	if typeof(val) == "number" then
		return val
	end
	return defaultValue
end

local function getBoolAttr(name: string, defaultValue: boolean): boolean
	local val = localPlayer:GetAttribute(name)
	if typeof(val) == "boolean" then
		return val
	end
	return defaultValue
end

local function getStringAttr(name: string, defaultValue: string): string
	local val = localPlayer:GetAttribute(name)
	if typeof(val) == "string" then
		return val
	end
	return defaultValue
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

	-- Referência base 1280x720; ajusta suavemente de janelas menores até 4K (PC)
	local scaleW = viewport.X / 1280
	local scaleH = viewport.Y / 720
	local baseScale = math.clamp(math.min(scaleW, scaleH), 0.58, 1.06)

	-- Garante que StatusPanel (inferior esquerdo) e HotbarContainer (centro inferior) nunca se sobreponham
	local safeHalfSpace = math.max(120, viewport.X * 0.5 - STATUS_MARGIN_LEFT - 18)
	local maxBottomScale = safeHalfSpace / (STATUS_PANEL_WIDTH + HOTBAR_BASE_WIDTH * 0.5)
	local bottomScale = math.clamp(math.min(baseScale, maxBottomScale), 0.38, 1.06)

	statusScale.Scale = bottomScale
	hotbarScale.Scale = bottomScale
	comboScale.Scale = bottomScale
	heavyChargeScale.Scale = baseScale
	jumpChargeScale.Scale = baseScale
	topLeftMenuScale.Scale = baseScale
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

local function updateHpVisuals()
	local safeMax = math.max(1, state.maxHp)
	local ratio = math.clamp(state.hp / safeMax, 0, 1)
	hpBar.valueLabel.Text = string.format("HP %d/%d", math.round(math.max(0, state.hp)), math.round(safeMax))

	if ratio > 0.5 then
		hpBar.fillGradient.Color = ColorSequence.new(COLORS.HpGreenDark, COLORS.HpGreen)
	elseif ratio > 0.25 then
		hpBar.fillGradient.Color = ColorSequence.new(COLORS.HpAmberDark, COLORS.HpAmber)
	else
		hpBar.fillGradient.Color = ColorSequence.new(COLORS.HpRedDark, COLORS.HpRed)
	end
end

local function isLowChakraAlertActive(): boolean
	local ratio = state.chakra / math.max(1, state.maxChakra)
	return ratio < CHAKRA_LOW_THRESHOLD
		and state.chakraControlActive == true
		and not state.isChargingChakra
end

local function isAutoDisabledBannerActive(now: number): boolean
	if state.chakraControlActive then
		return false
	end
	local attrAt = state.chakraControlAutoDisabledAt
	if attrAt > 0 then
		if attrAt > 1_000_000_000 then
			local elapsed = workspace:GetServerTimeNow() - attrAt
			if elapsed >= -0.25 and elapsed <= CHAKRA_AUTO_DISABLED_BANNER_DURATION then
				return true
			end
		else
			local elapsed = now - attrAt
			if elapsed >= -0.25 and elapsed <= CHAKRA_AUTO_DISABLED_BANNER_DURATION then
				return true
			end
		end
	end
	local localAt = state.chakraControlAutoDisabledLocalAt
	if localAt > 0 and (now - localAt) <= CHAKRA_AUTO_DISABLED_BANNER_DURATION then
		return true
	end
	return false
end

local function restoreChakraBarVisuals()
	chakraBar.glowOverlay.BackgroundTransparency = 1
	chakraBar.trackStroke.Color = COLORS.Stroke
	chakraBar.trackStroke.Thickness = 1
	chakraBar.trackStroke.Transparency = 0.84
end

local function updateStatusAlertTag(nowOpt: number?)
	local now = nowOpt or os.clock()
	if state.isChargingChakra then
		statusAlertLabel.Text = "CARREGANDO CHAKRA"
		statusAlertLabel.TextColor3 = COLORS.ChakraCyan
	elseif isAutoDisabledBannerActive(now) then
		statusAlertLabel.Text = "CHAKRA ZERADO (F OFF)"
		statusAlertLabel.TextColor3 = LOW_CHAKRA_ALERT_RED
	elseif isLowChakraAlertActive() then
		statusAlertLabel.Text = "CHAKRA BAIXO!"
		statusAlertLabel.TextColor3 = LOW_CHAKRA_ALERT_RED
	elseif state.isExhausted then
		statusAlertLabel.Text = "EXAUSTO"
		statusAlertLabel.TextColor3 = COLORS.StaminaRed
	else
		statusAlertLabel.Text = ""
	end
end

local function updateChakraVisuals()
	local safeMax = math.max(1, state.maxChakra)
	chakraBar.valueLabel.Text = string.format("CHAKRA %d/%d", math.round(math.max(0, state.chakra)), math.round(safeMax))
	if state.isChargingChakra then
		chakraBar.trackStroke.Color = COLORS.ChakraCyan
		chakraBar.trackStroke.Thickness = 1
	elseif not isLowChakraAlertActive() then
		restoreChakraBarVisuals()
	end
	updateStatusAlertTag()
end

local function updateStaminaVisuals()
	local safeMax = math.max(1, state.maxStamina)
	local ratio = math.clamp(state.stamina / safeMax, 0, 1)

	if state.isExhausted then
		staminaBar.valueLabel.Text = string.format("STAMINA %d/%d • EXAUSTO", math.round(math.max(0, state.stamina)), math.round(safeMax))
		staminaBar.fillGradient.Color = ColorSequence.new(COLORS.StaminaRedDark, COLORS.StaminaRed)
		staminaBar.trackStroke.Color = COLORS.StaminaRed
	elseif ratio < 0.25 then
		staminaBar.valueLabel.Text = string.format("STAMINA %d/%d", math.round(math.max(0, state.stamina)), math.round(safeMax))
		staminaBar.fillGradient.Color = ColorSequence.new(COLORS.StaminaRedDark, COLORS.StaminaRed)
		staminaBar.trackStroke.Color = COLORS.StaminaRed
		staminaBar.trackStroke.Transparency = 0.55
		staminaBar.glowOverlay.BackgroundTransparency = 1
	else
		staminaBar.valueLabel.Text = string.format("STAMINA %d/%d", math.round(math.max(0, state.stamina)), math.round(safeMax))
		staminaBar.fillGradient.Color = ColorSequence.new(COLORS.StaminaYellowDark, COLORS.StaminaYellow)
		staminaBar.trackStroke.Color = COLORS.Stroke
		staminaBar.trackStroke.Transparency = 0.84
		staminaBar.glowOverlay.BackgroundTransparency = 1
	end
	updateStatusAlertTag()
end

local function updateDashCooldownVisuals(now: number)
	local remaining = state.dashCooldownEnd - now
	if remaining > 0 then
		state.dashWasOnCooldown = true
		local safeDuration = math.max(0.05, state.dashCooldownDuration)
		local remainingRatio = math.clamp(remaining / safeDuration, 0, 1)
		local readyRatio = 1 - remainingRatio

		dashCooldownOverlay.Size = UDim2.fromScale(1, remainingRatio)
		dashCooldownBar.Size = UDim2.new(readyRatio, 0, 0, 2)
		dashCooldownBar.BackgroundColor3 = COLORS.TextMuted
		dashIcon.ImageTransparency = 0.35
		dashStroke.Color = COLORS.Stroke
		dashStroke.Transparency = 0.72
		dashKeyLabel.TextColor3 = COLORS.TextMuted

		local tenths = math.ceil(remaining * 10)
		if tenths ~= state.dashLastTenths then
			state.dashLastTenths = tenths
			dashCooldownText.Text = string.format("%.1fs", remaining)
		end
		dashCooldownText.Visible = true
	else
		state.dashWasOnCooldown = false
		state.dashLastTenths = -1
		dashCooldownOverlay.Size = UDim2.fromScale(1, 0)
		dashCooldownBar.Size = UDim2.new(1, 0, 0, 2)
		dashCooldownBar.BackgroundColor3 = COLORS.Gold
		dashIcon.ImageTransparency = 0.04
		dashStroke.Color = COLORS.Gold
		dashStroke.Transparency = 0.35
		dashKeyLabel.TextColor3 = COLORS.Gold
		dashCooldownText.Visible = false
	end
end

local function updateSlot3CooldownVisuals(now: number)
	local slot3 = baseHotbarSlots[3]
	if not slot3 or not slot3.cooldownOverlay or not slot3.cooldownBar or not slot3.cooldownText then
		return
	end

	local remaining = state.shurikenCooldownEnd - now
	if remaining > 0 then
		local safeDuration = math.max(0.05, state.shurikenCooldownDuration)
		local remainingRatio = math.clamp(remaining / safeDuration, 0, 1)
		local readyRatio = 1 - remainingRatio

		slot3.cooldownOverlay.Size = UDim2.fromScale(1, remainingRatio)
		slot3.cooldownBar.Size = UDim2.new(readyRatio, 0, 0, 2)
		slot3.cooldownBar.BackgroundColor3 = COLORS.TextMuted
		slot3.iconImage.ImageTransparency = 0.36

		local tenths = math.ceil(remaining * 10)
		if tenths ~= slot3.lastCooldownTenths then
			slot3.lastCooldownTenths = tenths
			slot3.cooldownText.Text = string.format("%.1fs", remaining)
		end
		slot3.cooldownText.Visible = true
	else
		slot3.lastCooldownTenths = -1
		slot3.cooldownOverlay.Size = UDim2.fromScale(1, 0)
		slot3.cooldownBar.Size = UDim2.new(1, 0, 0, 2)
		slot3.cooldownBar.BackgroundColor3 = COLORS.ShurikenCyan
		slot3.iconImage.ImageTransparency = 0.04
		slot3.cooldownText.Visible = false
	end
end

local function updateHotbarVisuals()
	for slotIndex, slot in pairs(baseHotbarSlots) do
		local isActive = (slotIndex == state.activeHotbarSlot)
			or (slotIndex == 3 and state.isThrowableEquipped)

		if isActive then
			slot.stroke.Color = slot.accentColor
			slot.stroke.Thickness = 2.2
			slot.stroke.Transparency = 0.04
			slot.glowOverlay.BackgroundTransparency = 0.84
			slot.button.BackgroundColor3 = slot.accentColor:Lerp(COLORS.TrackBg, 0.72)
			slot.button.BackgroundTransparency = 0.06
			slot.keyLabel.TextColor3 = slot.accentColor
		else
			slot.stroke.Color = COLORS.Stroke
			slot.stroke.Thickness = 1
			slot.stroke.Transparency = 0.72
			slot.glowOverlay.BackgroundTransparency = 1
			slot.button.BackgroundColor3 = COLORS.TrackBg
			slot.button.BackgroundTransparency = 0.22
			slot.keyLabel.TextColor3 = COLORS.TextPrimary
		end
	end

	updateSlot3CooldownVisuals(os.clock())
end

type ResolvedJutsuInfo = {
	Color: Color3,
}

local function resolveJutsuInfo(jutsuId: string): ResolvedJutsuInfo?
	if jutsuId == "" then
		return nil
	end
	local raw: any = nil
	if typeof(jutsuConfig) == "table" then
		if typeof(jutsuConfig.GetById) == "function" then
			local ok, res = pcall(jutsuConfig.GetById, jutsuId)
			if ok then
				raw = res
			end
		elseif typeof(jutsuConfig.GetJutsu) == "function" then
			local ok, res = pcall(jutsuConfig.GetJutsu, jutsuId)
			if ok then
				raw = res
			end
		end
		if not raw and typeof(jutsuConfig.ById) == "table" then
			raw = jutsuConfig.ById[jutsuId]
		end
		if not raw and typeof(jutsuConfig.Jutsus) == "table" then
			raw = jutsuConfig.Jutsus[jutsuId]
			if not raw then
				for _, entry in jutsuConfig.Jutsus do
					if typeof(entry) == "table" and (entry.Id == jutsuId or entry.id == jutsuId) then
						raw = entry
						break
					end
				end
			end
		end
	end

	if typeof(raw) == "table" then
		local colorVal = if typeof(raw.Color) == "Color3" then raw.Color else COLORS.ChakraCyan
		return { Color = colorVal }
	end

	return { Color = COLORS.ChakraCyan }
end

local function updateJutsuHotbarVisuals()
	local equippedCount = 0
	for _, keyText in ipairs(JUTSU_KEYS) do
		local slot = jutsuHotbarSlots[keyText]
		local jutsuId = currentJutsuLoadoutSlots[keyText] or ""
		local info = resolveJutsuInfo(jutsuId)
		if info then
			equippedCount += 1
			local iconId = getAssetIcon(jutsuId)
			if iconId then
				slot.iconImage.Image = iconId
				slot.iconImage.ImageTransparency = 0.04
				slot.iconImage.Visible = true
			else
				slot.iconImage.Image = ""
				slot.iconImage.Visible = false
			end
			slot.hasJutsu = true
			slot.button.Visible = true
			slot.accentColor = info.Color
			slot.stroke.Color = info.Color
			slot.stroke.Transparency = 0.36
			slot.keyLabel.TextColor3 = info.Color
			slot.keyLabel.TextTransparency = 0
			slot.button.BackgroundTransparency = 0.16
			if not slot.wasOnCooldown then
				slot.cooldownBar.BackgroundColor3 = info.Color
				slot.cooldownBar.Size = UDim2.new(1, 0, 0, 2)
			end
		else
			slot.iconImage.Image = ""
			slot.iconImage.Visible = false
			slot.hasJutsu = false
			slot.button.Visible = false
			slot.accentColor = COLORS.Stroke
			slot.stroke.Color = COLORS.Stroke
			slot.stroke.Transparency = 0.84
			slot.keyLabel.TextColor3 = COLORS.TextMuted
			slot.keyLabel.TextTransparency = 0.25
			slot.button.BackgroundTransparency = 0.35
			slot.cooldownBar.BackgroundColor3 = COLORS.Stroke
			slot.cooldownBar.Size = UDim2.new(0, 0, 0, 2)
			slot.cooldownOverlay.Size = UDim2.fromScale(1, 0)
			slot.cooldownText.Visible = false
			slot.wasOnCooldown = false
			slot.lastCooldownTenths = -1
		end
	end
	jutsuBar.Visible = equippedCount > 0
end

local function refreshStaticAssetIcons()
	-- Slot Shunshin (Q)
	local shunshinIcon = getAssetIcon("Shunshin")
	if shunshinIcon then
		dashIcon.Image = shunshinIcon
		dashIcon.Visible = true
	else
		dashIcon.Image = ""
		dashIcon.Visible = false
	end

	-- Slot Clone das Sombras
	local cloneIconId = getAssetIcon("ShadowClone")
	if cloneIconId then
		cloneIcon.Image = cloneIconId
		cloneIcon.Visible = true
	else
		cloneIcon.Image = ""
		cloneIcon.Visible = false
	end

	-- Slots de Combate Base (1, 2, 3)
	for _, slot in baseHotbarSlots do
		local iconId = getAssetIcon(slot.iconKey)
		if iconId then
			slot.iconImage.Image = iconId
			slot.iconImage.ImageTransparency = 0.04
			slot.iconImage.Visible = true
		else
			slot.iconImage.Image = ""
			slot.iconImage.Visible = false
		end
	end

	-- Botões TopLeftMenuBar (Inventário [I] e Menu [P])
	for _, ref in ipairs(topLeftButtonRefs) do
		local iconId = getAssetIcon(ref.iconKey)
		if iconId then
			ref.iconImage.Image = iconId
			ref.iconImage.Visible = true
			ref.iconBadge.Visible = false
			ref.titleLabel.Position = UDim2.new(0, 31, 0.5, 0)
			ref.titleLabel.Size = UDim2.new(1, -65, 1, 0)
		else
			ref.iconImage.Image = ""
			ref.iconImage.Visible = false
			ref.iconBadge.Visible = true
			ref.titleLabel.Position = UDim2.new(0, 32, 0.5, 0)
			ref.titleLabel.Size = UDim2.new(1, -68, 1, 0)
		end
	end
end

refreshStaticAssetIcons()

local function syncJutsuLoadoutFromAttribute()
	table.clear(currentJutsuLoadoutSlots)
	local rawJson = localPlayer:GetAttribute("JutsuLoadoutJson")
	if typeof(rawJson) == "string" and rawJson ~= "" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, rawJson)
		if ok and typeof(decoded) == "table" then
			local rawSlots = decoded.slots or decoded.Slots
			if typeof(rawSlots) == "table" then
				for _, keyText in ipairs(JUTSU_KEYS) do
					local val = rawSlots[keyText]
					if typeof(val) == "string" and val ~= "" then
						currentJutsuLoadoutSlots[keyText] = val
					end
				end
			end
		end
	end
	updateJutsuHotbarVisuals()
end

local FULLSCREEN_HIDDEN_MENUS: { [string]: boolean } = {
	MainMenu = true,
	Customization = true,
	Shop = true,
	Settings = true,
}

local function getActiveMenu(): string
	return getStringAttr("ActiveMenu", "")
end

local function updateMenuVisibility()
	local activeMenu = getActiveMenu()
	local isFullscreenMenu = FULLSCREEN_HIDDEN_MENUS[activeMenu] == true
	screenGui.Enabled = not isFullscreenMenu
end

local function updateJumpChargeVisuals()
	jumpChargePanel.Visible = state.isChargingJump
	if not state.isChargingJump then
		return
	end

	local alpha = math.clamp(state.jumpChargeAlpha, 0, 1)
	jumpChargeFill.Size = UDim2.fromScale(alpha, 1)

	if state.chakraControlActive then
		jumpChargeLabel.Text = "PULO CHAKRA"
		jumpChargeLabel.TextColor3 = COLORS.ChakraCyan
		jumpChargeFill.BackgroundColor3 = COLORS.ChakraCyan
		jumpChargeStroke.Color = COLORS.ChakraCyan
		jumpChargeStroke.Transparency = if alpha >= 0.95 then 0.1 else 0.35
	else
		jumpChargeLabel.Text = "CARREGANDO PULO"
		jumpChargeLabel.TextColor3 = COLORS.Gold
		jumpChargeFill.BackgroundColor3 = COLORS.Gold
		jumpChargeStroke.Color = COLORS.Gold
		jumpChargeStroke.Transparency = if alpha >= 0.95 then 0.1 else 0.35
	end
end

local function updateHeavyChargeVisuals()
	heavyChargePanel.Visible = state.isHeavyCharging
	if not state.isHeavyCharging then
		return
	end

	local alpha = math.clamp(state.heavyChargeAlpha, 0, 1)
	heavyChargeFill.Size = UDim2.fromScale(alpha, 1)

	if alpha >= 0.95 then
		heavyChargeLabel.Text = "QUEBRA-GUARDA!"
		heavyChargeLabel.TextColor3 = COLORS.HeavyChargeFull
		heavyChargeFill.BackgroundColor3 = COLORS.HeavyChargeFull
		heavyChargeStroke.Color = COLORS.HeavyChargeFull
		heavyChargeStroke.Transparency = 0.1
	else
		local chargeColor = COLORS.StaminaAmber:Lerp(COLORS.ComboGold, alpha)
		heavyChargeLabel.Text = "CARREGANDO..."
		heavyChargeLabel.TextColor3 = COLORS.StaminaAmber
		heavyChargeFill.BackgroundColor3 = chargeColor
		heavyChargeStroke.Color = chargeColor
		heavyChargeStroke.Transparency = 0.35
	end
end

local function updateComboVisuals()
	if state.comboCount >= 2 then
		comboLabel.Text = string.format("COMBO x%d", math.floor(state.comboCount))
		comboBadge.Visible = true
	else
		comboBadge.Visible = false
	end
end

local CLONE_READY_GRADIENT = ColorSequence.new(COLORS.ClonePurple, COLORS.CloneCyan)
local CLONE_RECHARGING_GRADIENT = ColorSequence.new(COLORS.ClonePurple, Color3.fromRGB(130, 146, 220))

local function flashCloneReady(flashColor: Color3)
	local existingTween = slotFlashTweens[cloneFrame]
	if existingTween then
		existingTween:Cancel()
		slotFlashTweens[cloneFrame] = nil
	end

	cloneGlowOverlay.BackgroundColor3 = flashColor
	cloneGlowOverlay.BackgroundTransparency = 0.3
	local tween = TweenService:Create(
		cloneGlowOverlay,
		TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	slotFlashTweens[cloneFrame] = tween
	tween:Play()
end

local function updateCloneSlotVisuals(serverNow: number)
	local maxCharges = math.max(1, state.shadowCloneMaxCharges)
	local charges = math.clamp(state.shadowCloneCharges, 0, maxCharges)
	local duration = math.max(0.05, state.shadowCloneRechargeDuration)
	local rechargeEnd = state.shadowCloneRechargeEnd

	local remaining = 0
	local rechargeProgress = 0
	if charges < maxCharges and rechargeEnd > 0 then
		remaining = math.max(0, rechargeEnd - serverNow)
		rechargeProgress = 1 - math.clamp(remaining / duration, 0, 1)
	end

	-- Atualiza as 2 barrinhas segmentadas (recarga sequencial: apenas 1 enche por vez)
	for i, bar in ipairs(cloneChargeBars) do
		if i <= charges then
			bar.fill.Size = UDim2.fromScale(1, 1)
			bar.fill.BackgroundTransparency = 0
			bar.fillGradient.Color = CLONE_READY_GRADIENT
			bar.stroke.Color = COLORS.CloneCyan
			bar.stroke.Transparency = 0.45
		elseif i == charges + 1 and rechargeEnd > 0 then
			bar.fill.Size = UDim2.fromScale(rechargeProgress, 1)
			bar.fill.BackgroundTransparency = 0.12
			bar.fillGradient.Color = CLONE_RECHARGING_GRADIENT
			bar.stroke.Color = COLORS.ClonePurple
			bar.stroke.Transparency = 0.65
		else
			bar.fill.Size = UDim2.fromScale(0, 1)
			bar.stroke.Color = COLORS.Stroke
			bar.stroke.Transparency = 0.88
		end
	end

	-- Visual limpo apenas com ícone, barrinhas e tempo discreto quando < 2/2
	if charges >= maxCharges then
		cloneDarkOverlay.BackgroundTransparency = 1
		cloneIcon.ImageTransparency = 0.04
		cloneFrame.BackgroundTransparency = 0.16
		cloneStroke.Color = COLORS.CloneCyan
		cloneStroke.Transparency = 0.25
		cloneTimeText.Visible = false
		state.cloneLastTenths = -1
	elseif charges > 0 then
		cloneDarkOverlay.BackgroundTransparency = 1
		cloneIcon.ImageTransparency = 0.10
		cloneFrame.BackgroundTransparency = 0.16
		cloneStroke.Color = COLORS.ClonePurple
		cloneStroke.Transparency = 0.42
		if rechargeEnd > 0 and remaining > 0 then
			local tenths = math.ceil(remaining * 10)
			if tenths ~= state.cloneLastTenths then
				state.cloneLastTenths = tenths
				cloneTimeText.Text = string.format("%.1fs", remaining)
			end
			cloneTimeText.Visible = true
		else
			cloneTimeText.Visible = false
			state.cloneLastTenths = -1
		end
	else
		cloneDarkOverlay.BackgroundTransparency = 0.48
		cloneIcon.ImageTransparency = 0.36
		cloneFrame.BackgroundTransparency = 0.28
		cloneStroke.Color = COLORS.MutedRed
		cloneStroke.Transparency = 0.56
		if rechargeEnd > 0 and remaining > 0 then
			local tenths = math.ceil(remaining * 10)
			if tenths ~= state.cloneLastTenths then
				state.cloneLastTenths = tenths
				cloneTimeText.Text = string.format("%.1fs", remaining)
			end
			cloneTimeText.Visible = true
		else
			cloneTimeText.Visible = false
			state.cloneLastTenths = -1
		end
	end
end

-- Sincronização de personagem (Humanoid) com limpeza rigorosa
local function clearCharacterConnections()
	for _, conn in characterConnections do
		conn:Disconnect()
	end
	table.clear(characterConnections)
	currentHumanoid = nil
end

local function syncHumanoidHealth()
	if not currentHumanoid then
		return
	end
	state.hp = currentHumanoid.Health
	state.maxHp = math.max(1, currentHumanoid.MaxHealth)
	updateHpVisuals()
end

local function bindCharacter(character: Model)
	clearCharacterConnections()
	currentCharacter = character

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
	end
	-- Garante que o personagem não mudou durante o WaitForChild
	if not humanoid or currentCharacter ~= character or not character.Parent then
		return
	end

	currentHumanoid = humanoid
	table.insert(characterConnections, humanoid:GetPropertyChangedSignal("Health"):Connect(syncHumanoidHealth))
	table.insert(characterConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(syncHumanoidHealth))
	table.insert(characterConnections, humanoid.Died:Connect(function()
		state.hp = 0
		updateHpVisuals()
	end))

	syncHumanoidHealth()
	state.hpRatioDisplay = math.clamp(state.hp / math.max(1, state.maxHp), 0, 1)
	hpBar.fill.Size = UDim2.fromScale(state.hpRatioDisplay, 1)
end

-- Leitura inicial dos atributos
local function syncAllAttributes()
	state.maxStamina = math.max(1, getNumberAttr("MaxStamina", 100))
	state.stamina = getNumberAttr("Stamina", state.maxStamina)
	state.isExhausted = getBoolAttr("IsExhausted", false)

	state.maxChakra = math.max(1, getNumberAttr("MaxChakra", 100))
	state.chakra = getNumberAttr("Chakra", state.maxChakra)
	state.isChargingChakra = getBoolAttr("IsChargingChakra", false)

	state.isCastingJutsu = getBoolAttr("IsCastingJutsu", false)
	state.comboCount = getNumberAttr("ComboCount", 0)

	state.dashCooldownEnd = getNumberAttr("DashCooldownEnd", 0)
	state.dashCooldownDuration = math.max(0.05, getNumberAttr("DashCooldownDuration", 1.5))

	state.shurikenCooldownEnd = getNumberAttr("ShurikenCooldownEnd", 0)
	state.shurikenCooldownDuration = math.max(0.05, getNumberAttr("ShurikenCooldownDuration", 0.65))

	state.shadowCloneMaxCharges = math.max(1, math.floor(getNumberAttr("ShadowCloneMaxCharges", 2)))
	state.shadowCloneCharges = math.clamp(math.floor(getNumberAttr("ShadowCloneCharges", state.shadowCloneMaxCharges)), 0, state.shadowCloneMaxCharges)
	state.shadowCloneRechargeDuration = math.max(0.05, getNumberAttr("ShadowCloneRechargeDuration", 11.0))
	state.shadowCloneRechargeEnd = getNumberAttr("ShadowCloneRechargeEnd", 0)

	state.chakraControlActive = getBoolAttr("ChakraControlActive", true)
	state.chakraControlAutoDisabledAt = getNumberAttr("ChakraControlAutoDisabledAt", 0)
	state.chakraControlAutoDisabledLocalAt = 0

	state.activeHotbarSlot = math.clamp(math.floor(getNumberAttr("ActiveHotbarSlot", 1)), 1, 3)
	state.isThrowableEquipped = getBoolAttr("IsThrowableEquipped", state.activeHotbarSlot == 3)
	state.isHeavyCharging = getBoolAttr("IsHeavyCharging", false)
	state.heavyChargeAlpha = math.clamp(getNumberAttr("HeavyChargeAlpha", 0), 0, 1)
	state.isChargingJump = getBoolAttr("IsChargingJump", false)
	state.jumpChargeAlpha = math.clamp(getNumberAttr("JumpChargeAlpha", 0), 0, 1)
	state.equippedFightingStyle = getStringAttr("EquippedFightingStyle", "KonohaBase")
	state.equippedThrowable = getStringAttr("EquippedThrowable", "ShurikenPadrao")

	state.staminaRatioDisplay = math.clamp(state.stamina / state.maxStamina, 0, 1)
	state.chakraRatioDisplay = math.clamp(state.chakra / state.maxChakra, 0, 1)
	staminaBar.fill.Size = UDim2.fromScale(state.staminaRatioDisplay, 1)
	chakraBar.fill.Size = UDim2.fromScale(state.chakraRatioDisplay, 1)

	updateChakraVisuals()
	updateStaminaVisuals()
	updateComboVisuals()
	updateHotbarVisuals()
	updateMenuVisibility()
	updateHeavyChargeVisuals()
	updateJumpChargeVisuals()
	updateDashCooldownVisuals(os.clock())
	updateCloneSlotVisuals(workspace:GetServerTimeNow())
	for _, keyText in ipairs(JUTSU_KEYS) do
		local slot = jutsuHotbarSlots[keyText]
		slot.cooldownEnd = getNumberAttr(slot.cooldownEndAttr, 0)
		slot.cooldownDur = math.max(0.05, getNumberAttr(slot.cooldownDurAttr, 1))
	end
	syncJutsuLoadoutFromAttribute()
end

syncAllAttributes()

-- Listeners de atributos
local function watchAttribute(attrName: string, callback: () -> ())
	table.insert(globalConnections, localPlayer:GetAttributeChangedSignal(attrName):Connect(callback))
end

watchAttribute("Stamina", function()
	state.stamina = getNumberAttr("Stamina", 100)
	updateStaminaVisuals()
end)
watchAttribute("MaxStamina", function()
	state.maxStamina = math.max(1, getNumberAttr("MaxStamina", 100))
	updateStaminaVisuals()
end)
watchAttribute("IsExhausted", function()
	state.isExhausted = getBoolAttr("IsExhausted", false)
	updateStaminaVisuals()
end)

watchAttribute("Chakra", function()
	state.chakra = getNumberAttr("Chakra", 100)
	updateChakraVisuals()
end)
watchAttribute("MaxChakra", function()
	state.maxChakra = math.max(1, getNumberAttr("MaxChakra", 100))
	updateChakraVisuals()
end)
watchAttribute("IsChargingChakra", function()
	state.isChargingChakra = getBoolAttr("IsChargingChakra", false)
	updateChakraVisuals()
end)

watchAttribute("IsCastingJutsu", function()
	state.isCastingJutsu = getBoolAttr("IsCastingJutsu", false)
end)
watchAttribute("JutsuLoadoutJson", syncJutsuLoadoutFromAttribute)

local function updateRpgStatusHeader()
	local lvl = math.max(1, math.floor(getNumberAttr("Level", 1)))
	local rank = getStringAttr("ShinobiRank", "Estudante")
	local ryo = math.max(0, math.floor(getNumberAttr("Ryo", 100)))
	local xp = math.max(0, getNumberAttr("XP", 0))
	local maxXp = math.max(1, getNumberAttr("MaxXP", 100))
	rpgMetaLabel.Text = string.format("Nv. %d • %s • ¥ %d", lvl, rank, ryo)
	xpFill.Size = UDim2.fromScale(math.clamp(xp / maxXp, 0, 1), 1)

	if lastObservedLevel ~= nil and lvl > lastObservedLevel then
		local char = localPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			VfxKitRegistry.SpawnKit("LevelUpBurst", root.CFrame, 1.15)
		end
	end
	lastObservedLevel = lvl
end

watchAttribute("Level", updateRpgStatusHeader)
watchAttribute("ShinobiRank", updateRpgStatusHeader)
watchAttribute("Ryo", updateRpgStatusHeader)
watchAttribute("XP", updateRpgStatusHeader)
watchAttribute("MaxXP", updateRpgStatusHeader)
updateRpgStatusHeader()

for _, keyText in ipairs(JUTSU_KEYS) do
	local slot = jutsuHotbarSlots[keyText]
	watchAttribute(slot.cooldownEndAttr, function()
		slot.cooldownEnd = getNumberAttr(slot.cooldownEndAttr, 0)
	end)
	watchAttribute(slot.cooldownDurAttr, function()
		slot.cooldownDur = math.max(0.05, getNumberAttr(slot.cooldownDurAttr, 1))
	end)
end

watchAttribute("ComboCount", function()
	state.comboCount = getNumberAttr("ComboCount", 0)
	updateComboVisuals()
end)

watchAttribute("DashCooldownEnd", function()
	state.dashCooldownEnd = getNumberAttr("DashCooldownEnd", 0)
	updateDashCooldownVisuals(os.clock())
end)
watchAttribute("DashCooldownDuration", function()
	state.dashCooldownDuration = math.max(0.05, getNumberAttr("DashCooldownDuration", 1.25))
	updateDashCooldownVisuals(os.clock())
end)

watchAttribute("ShurikenCooldownEnd", function()
	state.shurikenCooldownEnd = getNumberAttr("ShurikenCooldownEnd", 0)
	state.shurikenWasOnCooldown = state.shurikenCooldownEnd > os.clock()
	updateSlot3CooldownVisuals(os.clock())
end)
watchAttribute("ShurikenCooldownDuration", function()
	state.shurikenCooldownDuration = math.max(0.05, getNumberAttr("ShurikenCooldownDuration", 0.65))
	updateSlot3CooldownVisuals(os.clock())
end)

watchAttribute("ActiveHotbarSlot", function()
	state.activeHotbarSlot = math.clamp(math.floor(getNumberAttr("ActiveHotbarSlot", 1)), 1, 3)
	state.isThrowableEquipped = getBoolAttr("IsThrowableEquipped", state.activeHotbarSlot == 3)
	updateHotbarVisuals()
end)
watchAttribute("IsThrowableEquipped", function()
	state.isThrowableEquipped = getBoolAttr("IsThrowableEquipped", state.activeHotbarSlot == 3)
	updateHotbarVisuals()
end)
watchAttribute("IsHeavyCharging", function()
	state.isHeavyCharging = getBoolAttr("IsHeavyCharging", false)
	updateHeavyChargeVisuals()
end)
watchAttribute("HeavyChargeAlpha", function()
	state.heavyChargeAlpha = math.clamp(getNumberAttr("HeavyChargeAlpha", 0), 0, 1)
	updateHeavyChargeVisuals()
end)
watchAttribute("IsChargingJump", function()
	state.isChargingJump = getBoolAttr("IsChargingJump", false)
	updateJumpChargeVisuals()
end)
watchAttribute("JumpChargeAlpha", function()
	state.jumpChargeAlpha = math.clamp(getNumberAttr("JumpChargeAlpha", 0), 0, 1)
	updateJumpChargeVisuals()
end)
watchAttribute("EquippedFightingStyle", function()
	state.equippedFightingStyle = getStringAttr("EquippedFightingStyle", "KonohaBase")
end)
watchAttribute("EquippedThrowable", function()
	state.equippedThrowable = getStringAttr("EquippedThrowable", "ShurikenPadrao")
end)

watchAttribute("ShadowCloneMaxCharges", function()
	state.shadowCloneMaxCharges = math.max(1, math.floor(getNumberAttr("ShadowCloneMaxCharges", 2)))
	state.shadowCloneCharges = math.clamp(state.shadowCloneCharges, 0, state.shadowCloneMaxCharges)
	updateCloneSlotVisuals(workspace:GetServerTimeNow())
end)
watchAttribute("ShadowCloneCharges", function()
	local previousCharges = state.shadowCloneCharges
	local newCharges = math.clamp(
		math.floor(getNumberAttr("ShadowCloneCharges", state.shadowCloneMaxCharges)),
		0,
		state.shadowCloneMaxCharges
	)
	state.shadowCloneCharges = newCharges
	if newCharges > previousCharges then
		local flashColor = if newCharges >= state.shadowCloneMaxCharges then COLORS.CloneCyan else COLORS.ClonePurple
		flashCloneReady(flashColor)
	end
	updateCloneSlotVisuals(workspace:GetServerTimeNow())
end)
watchAttribute("ShadowCloneRechargeDuration", function()
	state.shadowCloneRechargeDuration = math.max(0.05, getNumberAttr("ShadowCloneRechargeDuration", 11.0))
	updateCloneSlotVisuals(workspace:GetServerTimeNow())
end)
watchAttribute("ShadowCloneRechargeEnd", function()
	state.shadowCloneRechargeEnd = getNumberAttr("ShadowCloneRechargeEnd", 0)
	updateCloneSlotVisuals(workspace:GetServerTimeNow())
end)

watchAttribute("ChakraControlActive", function()
	state.chakraControlActive = getBoolAttr("ChakraControlActive", true)
	updateChakraVisuals()
	updateJumpChargeVisuals()
end)
watchAttribute("ChakraControlAutoDisabledAt", function()
	local newVal = getNumberAttr("ChakraControlAutoDisabledAt", 0)
	state.chakraControlAutoDisabledAt = newVal
	if newVal > 0 then
		state.chakraControlAutoDisabledLocalAt = os.clock()
	else
		state.chakraControlAutoDisabledLocalAt = 0
	end
	updateChakraVisuals()
end)
watchAttribute("ActiveMenu", updateMenuVisibility)

-- Ciclo de vida de personagem e câmera
table.insert(globalConnections, localPlayer.CharacterAdded:Connect(bindCharacter))
table.insert(globalConnections, localPlayer.CharacterRemoving:Connect(function(character)
	if currentCharacter == character then
		currentCharacter = nil
		clearCharacterConnections()
	end
end))

if localPlayer.Character then
	bindCharacter(localPlayer.Character)
end

table.insert(globalConnections, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCameraScale))
bindCameraScale()

-- Garante que nenhum StaminaHUD legado sobreviva caso outro script inicialize depois
table.insert(globalConnections, playerGui.ChildAdded:Connect(function(child)
	if child.Name == "StaminaHUD" then
		task.defer(function()
			if child.Parent then
				child:Destroy()
			end
		end)
	end
end))

-- Clique nos slots 1-3 da Hotbar dispara HotbarSelectEvent
for slotIndex, slot in pairs(baseHotbarSlots) do
	table.insert(globalConnections, slot.button.Activated:Connect(function()
		local ev = localPlayer:FindFirstChild("HotbarSelectEvent")
		if ev and ev:IsA("BindableEvent") then
			ev:Fire(slotIndex)
		end
	end))
end

-- Clique nos slots 4-0 da Hotbar dispara CastJutsuSlotEvent
for _, keyText in ipairs(JUTSU_KEYS) do
	local slot = jutsuHotbarSlots[keyText]
	table.insert(globalConnections, slot.button.Activated:Connect(function()
		local ev = localPlayer:FindFirstChild("CastJutsuSlotEvent")
		if ev and ev:IsA("BindableEvent") then
			ev:Fire(keyText)
		end
	end))
end

-- Carrega ReplicatedStorage/Shared/JutsuConfig e AssetRegistry de forma segura
task.spawn(function()
	local shared = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 12)
	if not shared or not screenGui.Parent then
		return
	end
	if typeof(assetRegistry) ~= "table" then
		local assetMod = shared:FindFirstChild("AssetRegistry") or shared:WaitForChild("AssetRegistry", 12)
		if assetMod and assetMod:IsA("ModuleScript") and screenGui.Parent then
			local okAsset, reg = pcall(require, assetMod)
			if okAsset and typeof(reg) == "table" then
				assetRegistry = reg
				refreshStaticAssetIcons()
				updateJutsuHotbarVisuals()
			end
		end
	end
	local mod = shared:FindFirstChild("JutsuConfig") or shared:WaitForChild("JutsuConfig", 12)
	if mod and mod:IsA("ModuleScript") and screenGui.Parent then
		local ok, cfg = pcall(require, mod)
		if ok and typeof(cfg) == "table" then
			jutsuConfig = cfg
			updateJutsuHotbarVisuals()
		end
	end
end)

-- Clique nos botões da barra superior esquerda dispara OpenMenuEvent
local function fireOpenMenuEvent(menuName: string)
	local ev = localPlayer:FindFirstChild("OpenMenuEvent")
	if ev and ev:IsA("BindableEvent") then
		ev:Fire(menuName)
		return
	end
	task.spawn(function()
		local waited = localPlayer:WaitForChild("OpenMenuEvent", 3)
		if waited and waited:IsA("BindableEvent") then
			waited:Fire(menuName)
		end
	end)
end

table.insert(globalConnections, inventoryMenuBtn.Activated:Connect(function()
	fireOpenMenuEvent("Inventory")
end))
table.insert(globalConnections, inventoryMenuBtn.MouseEnter:Connect(function()
	inventoryMenuBtn.BackgroundTransparency = 0.05
	inventoryMenuStroke.Transparency = 0.25
end))
table.insert(globalConnections, inventoryMenuBtn.MouseLeave:Connect(function()
	inventoryMenuBtn.BackgroundTransparency = 0.14
	inventoryMenuStroke.Transparency = 0.55
end))

table.insert(globalConnections, pauseMenuBtn.Activated:Connect(function()
	fireOpenMenuEvent("Pause")
end))
table.insert(globalConnections, pauseMenuBtn.MouseEnter:Connect(function()
	pauseMenuBtn.BackgroundTransparency = 0.10
	pauseMenuStroke.Transparency = 0.50
end))
table.insert(globalConnections, pauseMenuBtn.MouseLeave:Connect(function()
	pauseMenuBtn.BackgroundTransparency = 0.24
	pauseMenuStroke.Transparency = 0.80
end))

local function stepBarFill(
	currentRatio: number,
	currentValue: number,
	maxValue: number,
	fillFrame: Frame,
	lerpAlpha: number
): number
	local targetRatio = math.clamp(currentValue / math.max(1, maxValue), 0, 1)
	if math.abs(currentRatio - targetRatio) > 0.0005 then
		local nextRatio = currentRatio + (targetRatio - currentRatio) * lerpAlpha
		fillFrame.Size = UDim2.fromScale(nextRatio, 1)
		return nextRatio
	elseif currentRatio ~= targetRatio then
		fillFrame.Size = UDim2.fromScale(targetRatio, 1)
		return targetRatio
	end
	return currentRatio
end

-- Loop leve de interpolação visual, pulsos e cooldown em tempo real
table.insert(globalConnections, RunService.RenderStepped:Connect(function(dt: number)
	local lerpAlpha = 1 - math.exp(-14 * math.min(dt, 0.1))
	local now = os.clock()

	-- Interpolação suave das 3 barras
	state.hpRatioDisplay = stepBarFill(state.hpRatioDisplay, state.hp, state.maxHp, hpBar.fill, lerpAlpha)
	state.chakraRatioDisplay = stepBarFill(state.chakraRatioDisplay, state.chakra, state.maxChakra, chakraBar.fill, lerpAlpha)
	state.staminaRatioDisplay = stepBarFill(state.staminaRatioDisplay, state.stamina, state.maxStamina, staminaBar.fill, lerpAlpha)

	-- Pulso sutil quando concentrando chakra ou aviso de Chakra Baixo (< 20% com F ativo)
	local lowChakraAlert = isLowChakraAlertActive()
	local autoDisabledBanner = isAutoDisabledBannerActive(now)

	if state.isChargingChakra then
		wasChargingChakraVisual = true
		local pulse = 0.5 + 0.5 * math.sin(now * 7.5)
		chakraBar.glowOverlay.BackgroundColor3 = COLORS.ChakraCyan
		chakraBar.glowOverlay.BackgroundTransparency = 0.72 + (1 - pulse) * 0.22
		chakraBar.trackStroke.Color = COLORS.ChakraCyan
		chakraBar.trackStroke.Thickness = 1
		chakraBar.trackStroke.Transparency = 0.25 + (1 - pulse) * 0.45
	elseif lowChakraAlert then
		wasChargingChakraVisual = false
		local pulse = 0.5 + 0.5 * math.sin(now * 8)
		local strokeColor = COLORS.ChakraCyan:Lerp(LOW_CHAKRA_ALERT_RED, pulse)
		chakraBar.trackStroke.Color = strokeColor
		chakraBar.trackStroke.Thickness = 1.6
		chakraBar.trackStroke.Transparency = 0.14 + (1 - pulse) * 0.34
		chakraBar.glowOverlay.BackgroundColor3 = COLORS.MutedRed:Lerp(LOW_CHAKRA_ALERT_RED, pulse)
		chakraBar.glowOverlay.BackgroundTransparency = 0.74 + (1 - pulse) * 0.22

		if now - lastLowChakraSoundAt >= LOW_CHAKRA_SOUND_COOLDOWN then
			if lowChakraAlertSound and lowChakraAlertSound.Parent and lowChakraAlertSound.SoundId ~= "" and lowChakraAlertSound.IsLoaded then
				lastLowChakraSoundAt = now
				pcall(function()
					lowChakraAlertSound:Play()
				end)
			end
		end
	elseif wasLowChakraAlert or wasChargingChakraVisual then
		wasChargingChakraVisual = false
		restoreChakraBarVisuals()
	end

	if lowChakraAlert ~= wasLowChakraAlert or autoDisabledBanner ~= wasAutoDisabledBanner then
		wasLowChakraAlert = lowChakraAlert
		wasAutoDisabledBanner = autoDisabledBanner
		updateStatusAlertTag(now)
	end

	-- Pulso sutil quando exausto
	if state.isExhausted then
		local pulse = 0.5 + 0.5 * math.sin(now * 8.5)
		staminaBar.glowOverlay.BackgroundColor3 = COLORS.StaminaRed
		staminaBar.glowOverlay.BackgroundTransparency = 0.74 + (1 - pulse) * 0.2
		staminaBar.trackStroke.Transparency = 0.25 + (1 - pulse) * 0.45
	end

	-- Cooldown em tempo real do Dash / Shunshin [Q]
	if state.dashCooldownEnd - now > 0 or state.dashWasOnCooldown then
		updateDashCooldownVisuals(now)
	end

	-- Cooldown em tempo real da Shuriken (Slot 3 da Hotbar)
	if state.shurikenCooldownEnd - now > 0 or state.shurikenWasOnCooldown then
		state.shurikenWasOnCooldown = (state.shurikenCooldownEnd - now) > 0
		updateSlot3CooldownVisuals(now)
	end

	-- Pulso sutil na barra de carga pesada quando atingir Quebra-Guarda (>= 0.95)
	if state.isHeavyCharging and state.heavyChargeAlpha >= 0.95 then
		local chargePulse = 0.5 + 0.5 * math.sin(now * 14)
		heavyChargeStroke.Transparency = 0.05 + (1 - chargePulse) * 0.25
	end

	-- Estado em tempo real das 2 cargas sequenciais do Clone das Sombras
	local serverNow = workspace:GetServerTimeNow()
	if state.shadowCloneCharges < state.shadowCloneMaxCharges and state.shadowCloneRechargeEnd > 0 then
		updateCloneSlotVisuals(serverNow)
	end

	-- Cooldowns em tempo real dos slots de Jutsu (4-9, 0)
	for _, keyText in ipairs(JUTSU_KEYS) do
		local slot = jutsuHotbarSlots[keyText]
		local remaining = slot.cooldownEnd - serverNow
		if remaining > 0 then
			slot.wasOnCooldown = true
			local safeDur = math.max(0.05, slot.cooldownDur)
			local remainingRatio = math.clamp(remaining / safeDur, 0, 1)
			local readyRatio = 1 - remainingRatio

			slot.cooldownOverlay.Size = UDim2.fromScale(1, remainingRatio)
			slot.cooldownBar.Size = UDim2.new(readyRatio, 0, 0, 2)
			slot.cooldownBar.BackgroundColor3 = COLORS.TextMuted
			slot.iconImage.ImageTransparency = 0.36

			local tenths = math.ceil(remaining * 10)
			if tenths ~= slot.lastCooldownTenths then
				slot.lastCooldownTenths = tenths
				slot.cooldownText.Text = string.format("%.1fs", remaining)
			end
			slot.cooldownText.Visible = true
		elseif slot.wasOnCooldown then
			slot.wasOnCooldown = false
			slot.lastCooldownTenths = -1
			slot.cooldownOverlay.Size = UDim2.fromScale(1, 0)
			slot.cooldownBar.Size = UDim2.new(if slot.hasJutsu then 1 else 0, 0, 0, 2)
			slot.cooldownBar.BackgroundColor3 = slot.accentColor
			slot.iconImage.ImageTransparency = 0.04
			slot.cooldownText.Visible = false
		end
	end

	-- Pulso sutil na borda do JutsuBar durante selos de mão (IsCastingJutsu)
	if state.isCastingJutsu then
		wasCastingJutsuVisual = true
		local castPulse = 0.5 + 0.5 * math.sin(now * 10)
		if jutsuBarStroke then
			jutsuBarStroke.Color = COLORS.ChakraCyan
			jutsuBarStroke.Thickness = 1.8
			jutsuBarStroke.Transparency = 0.14 + (1 - castPulse) * 0.42
		end
	elseif wasCastingJutsuVisual then
		wasCastingJutsuVisual = false
		if jutsuBarStroke then
			jutsuBarStroke.Color = COLORS.Stroke
			jutsuBarStroke.Thickness = 1
			jutsuBarStroke.Transparency = 0.82
		end
	end

	-- Pulso sutil no badge de combo quando ativo
	if state.comboCount >= 2 then
		local comboPulse = 0.5 + 0.5 * math.sin(now * 8)
		comboStroke.Transparency = 0.08 + (1 - comboPulse) * 0.28
	end
end))

-- Sincronização e atalhos [Z] / [X] dos 2 slots de consumíveis na barra inferior
table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("QuickConsumable1"):Connect(refreshConsumableQuickSlots))
table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("QuickConsumable2"):Connect(refreshConsumableQuickSlots))
table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("QuickConsCountsJson"):Connect(refreshConsumableQuickSlots))
table.insert(globalConnections, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or UserInputService:GetFocusedTextBox() then
		return
	end
	if localPlayer:GetAttribute("IsMenuOpen") == true then
		return
	end
	for _, slot in ipairs(consumableQuickSlots) do
		if input.KeyCode == slot.keyCode then
			triggerQuickConsumable(slot)
			break
		end
	end
end))

-- Limpeza final caso a ScreenGui seja destruída
screenGui.Destroying:Connect(function()
	clearCharacterConnections()
	if activeCameraConn then
		activeCameraConn:Disconnect()
		activeCameraConn = nil
	end
	for _, tween in slotFlashTweens do
		tween:Cancel()
	end
	table.clear(slotFlashTweens)
	if lowChakraAlertSound then
		lowChakraAlertSound:Stop()
		lowChakraAlertSound:Destroy()
		lowChakraAlertSound = nil
	end
	for _, conn in globalConnections do
		conn:Disconnect()
	end
	table.clear(globalConnections)
end)
