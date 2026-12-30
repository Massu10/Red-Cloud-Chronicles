--!strict
-- MainMenuUI.client.luau
-- Coordenador central de menus (ActiveMenu / IsMenuOpen / OpenMenuEvent) e interfaces de:
-- Menu Inicial (4 botões), Loja (Robux), Configurações, Pausa/QoL e Painel Debug restrito.
-- Foco exclusivo em PC; UIScale individual por painel filho direto da ScreenGui.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

-- Limpa instâncias anteriores antes de recriar
for _, child in playerGui:GetChildren() do
	if child.Name == "MainMenuUI" then
		child:Destroy()
	end
end

-- Garante BindableEvent OpenMenuEvent em LocalPlayer
local function ensureOpenMenuEvent(): BindableEvent
	local existing = localPlayer:FindFirstChild("OpenMenuEvent")
	if existing and existing:IsA("BindableEvent") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local evt = Instance.new("BindableEvent")
	evt.Name = "OpenMenuEvent"
	evt.Parent = localPlayer
	return evt
end

local openMenuEvent = ensureOpenMenuEvent()

-- Paleta visual consistente com ShinobiHUD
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

	RedCloud = Color3.fromRGB(220, 44, 56),
	RedCloudDark = Color3.fromRGB(142, 24, 34),
	Gold = Color3.fromRGB(255, 196, 86),
	ChakraCyan = Color3.fromRGB(38, 214, 255),
	ChakraBlue = Color3.fromRGB(30, 128, 255),
	Success = Color3.fromRGB(64, 214, 136),
	Danger = Color3.fromRGB(235, 82, 96),
	DangerBg = Color3.fromRGB(58, 24, 32),
}

local VALID_MENUS: { [string]: boolean } = {
	[""] = true,
	MainMenu = true,
	Customization = true,
	Shop = true,
	Settings = true,
	Inventory = true,
	Pause = true,
}

local BLOCK_ACTION_NAME = "RedCloud_MenuBlockGameplay"
local BLOCKED_INPUTS = {
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
	Enum.KeyCode.Up,
	Enum.KeyCode.Down,
	Enum.KeyCode.Left,
	Enum.KeyCode.Right,
	Enum.KeyCode.Space,
	Enum.KeyCode.Q,
	Enum.KeyCode.C,
	Enum.KeyCode.F,
	Enum.KeyCode.V,
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
	Enum.KeyCode.Zero,
}

local COMMANDS_LIST = {
	{ key = "WASD", desc = "Mover (acelera progressivamente para Corrida Naruto; mais rápido com F)" },
	{ key = "Espaço", desc = "Pular (Segurar = Carregar Pulo) / Pulo Duplo / Wall Jump" },
	{ key = "Q", desc = "Dash / Shunshin (também funciona no ar; apenas Stamina)" },
	{ key = "Ctrl", desc = "Deslizar no chão (Slide)" },
	{ key = "1 / 2", desc = "Taijutsu Leve / Pesado (Segurar M1 no 2 = Ataque Carregado)" },
	{ key = "3", desc = "Equipar/Guardar Shuriken (trava alvo + M1 lança)" },
	{ key = "4–9, 0", desc = "Conjurar Jutsus equipados no Loadout" },
	{ key = "RMB", desc = "(Segurar) Defender / Perfect Guard (Stamina)" },
	{ key = "AUTO", desc = "Clone das Sombras (2 cargas) ativa ao defender no RMB" },
	{ key = "C", desc = "(Segurar) Concentrar Chakra (Selos de Mão)" },
	{ key = "C + Espaço", desc = "Super Salto Carregado com Chakra" },
	{ key = "F", desc = "Ligar/Desligar Chakra nos Pés (paredes, água, bônus de corrida/pulo)" },
	{ key = "V", desc = "Câmera (1ª Pessoa / 4 níveis de zoom)" },
	{ key = "Arrastar LMB", desc = "Girar câmera livremente sem ativar Defesa" },
	{ key = "M", desc = "Abrir/Fechar Mapa Completo do Mundo" },
	{ key = "K", desc = "Progressão, Exames, Forja, Bijūs & Social (Party/Duelo)" },
	{ key = "T", desc = "Ativar Trunfo (4º Eixo: Invocação / Modo / Estilo)" },
	{ key = "Tab / MMB", desc = "Lock-on (Travar câmera no alvo)" },
	{ key = "E", desc = "Interagir (Sensei / Alternar Modo do Dummy)" },
	{ key = "I", desc = "Abrir/Fechar Inventário, Status & Loadout" },
	{ key = "P", desc = "Menu de Pausa / Teleportes / Configurações" },
}

-- Estado do coordenador
local activeMenu: string = "MainMenu"
local settingsReturnMenu: string = "MainMenu"
local debugOpen: boolean = false
local isBlockingBound: boolean = false
local wasPanoramicActive: boolean = false
local cameraOrbitTime: number = 0

-- Estado de Configurações
local sfxVolumePct: number = 100
local mouseSensitivity: number = 1.0
local vfxQuality: string = "Alto"

-- Referências de rede
local shopRemote: RemoteEvent? = nil
local qolRemote: RemoteEvent? = nil
local debugRemote: RemoteEvent? = nil

-- Conexões e Tweens para limpeza
local connections: { RBXScriptConnection } = {}
local dynamicShopConnections: { RBXScriptConnection } = {}
local cameraViewportConn: RBXScriptConnection? = nil
local toastTween: Tween? = nil
local toastHideToken: number = 0
local panelScales: { UIScale } = {}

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

local function attachPanelScale(panel: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = panel
	table.insert(panelScales, scale)
	return scale
end

local function wireButtonHover(button: TextButton, normalBg: Color3, hoverBg: Color3, stroke: UIStroke?, normalStrokeTrans: number?, hoverStrokeTrans: number?)
	table.insert(connections, button.MouseEnter:Connect(function()
		button.BackgroundColor3 = hoverBg
		if stroke and hoverStrokeTrans then
			stroke.Transparency = hoverStrokeTrans
		end
	end))
	table.insert(connections, button.MouseLeave:Connect(function()
		button.BackgroundColor3 = normalBg
		if stroke and normalStrokeTrans then
			stroke.Transparency = normalStrokeTrans
		end
	end))
end

local function isDebugAuthorized(): boolean
	return localPlayer:GetAttribute("IsDebugAuthorized") == true
end

local function isPanoramicMenu(menuName: string): boolean
	return menuName == "MainMenu"
		or menuName == "Shop"
		or (menuName == "Settings" and settingsReturnMenu == "MainMenu")
end

-- ScreenGui principal
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MainMenuUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
screenGui.DisplayOrder = 20
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

-- Camada de escurecimento / bloqueio modal sem UIScale (nunca aplicar UIScale em frame 1,1)
local backdrop = Instance.new("Frame")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(6, 9, 15)
backdrop.BackgroundTransparency = 0.42
backdrop.BorderSizePixel = 0
backdrop.Active = true
backdrop.Visible = true
backdrop.ZIndex = 1
backdrop.Parent = screenGui

-- Botão modal invisível para garantir liberação de cursor mesmo em 1ª pessoa
local modalAnchor = Instance.new("TextButton")
modalAnchor.Name = "CursorModalAnchor"
modalAnchor.Size = UDim2.fromScale(1, 1)
modalAnchor.BackgroundTransparency = 1
modalAnchor.Text = ""
modalAnchor.AutoButtonColor = false
modalAnchor.Modal = true
modalAnchor.ZIndex = 1
modalAnchor.Parent = backdrop

-- ============================================================================
-- 1. PAINEL DO MENU INICIAL (ESTÉTICA SHINOBI + 4 BOTÕES)
-- ============================================================================
local mainMenuPanel = Instance.new("Frame")
mainMenuPanel.Name = "MainMenuPanel"
mainMenuPanel.AnchorPoint = Vector2.new(0, 0.5)
mainMenuPanel.Position = UDim2.new(0, 36, 0.5, 0)
mainMenuPanel.Size = UDim2.fromOffset(424, 560)
mainMenuPanel.BackgroundColor3 = COLORS.PanelBg
mainMenuPanel.BackgroundTransparency = 0.14
mainMenuPanel.BorderSizePixel = 0
mainMenuPanel.ZIndex = 5
mainMenuPanel.Parent = screenGui
attachPanelScale(mainMenuPanel)
addCorner(mainMenuPanel, 14)
addStroke(mainMenuPanel, COLORS.Gold, 0.48, 1.4)
addGradient(mainMenuPanel, Color3.fromRGB(18, 22, 34), Color3.fromRGB(9, 11, 18), 135)

-- Faixa lateral esquerda rubra-dourada (estética anime cinemática)
local topStripe = Instance.new("Frame")
topStripe.Name = "TopStripe"
topStripe.Position = UDim2.fromOffset(0, 16)
topStripe.Size = UDim2.new(0, 4, 1, -32)
topStripe.BackgroundColor3 = Color3.new(1, 1, 1)
topStripe.BorderSizePixel = 0
topStripe.ZIndex = 6
topStripe.Parent = mainMenuPanel
addCorner(topStripe, 2)
addGradient(topStripe, COLORS.RedCloud, COLORS.Gold, 90)

-- Área de Logo / Título (emblema circular + título sempre visível!)
local logoBox = Instance.new("Frame")
logoBox.Name = "LogoBox"
logoBox.Position = UDim2.fromOffset(22, 22)
logoBox.Size = UDim2.new(1, -44, 0, 96)
logoBox.BackgroundTransparency = 1
logoBox.BorderSizePixel = 0
logoBox.ZIndex = 6
logoBox.Parent = mainMenuPanel

-- Medalhão circular da Nuvem Vermelha (elimina bordas quadradas do PNG!)
local emblemBadge = Instance.new("Frame")
emblemBadge.Name = "CloudEmblem"
emblemBadge.Position = UDim2.fromOffset(0, 8)
emblemBadge.Size = UDim2.fromOffset(68, 68)
emblemBadge.BackgroundColor3 = Color3.fromRGB(22, 16, 26)
emblemBadge.BorderSizePixel = 0
emblemBadge.ClipsDescendants = true
emblemBadge.ZIndex = 7
emblemBadge.Parent = logoBox
addCorner(emblemBadge, 34)
local emblemStroke = addStroke(emblemBadge, Color3.new(1, 1, 1), 0.15, 1.8)
addGradient(emblemStroke, COLORS.RedCloud, COLORS.Gold, 45)

local logoImage = Instance.new("ImageLabel")
logoImage.Name = "LogoImage"
logoImage.AnchorPoint = Vector2.new(0.5, 0.5)
logoImage.Position = UDim2.fromScale(0.5, 0.5)
logoImage.Size = UDim2.fromScale(1.16, 1.16)
logoImage.BackgroundTransparency = 1
logoImage.BorderSizePixel = 0
logoImage.ScaleType = Enum.ScaleType.Crop
logoImage.Image = "rbxassetid://90880268588369"
logoImage.Visible = true
logoImage.ZIndex = 8
logoImage.Parent = emblemBadge
addCorner(logoImage, 38)

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "GameTitle"
titleLabel.Position = UDim2.fromOffset(80, 10)
titleLabel.Size = UDim2.new(1, -82, 0, 26)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.GothamBlack
titleLabel.Text = "RED CLOUD"
titleLabel.TextSize = 25
titleLabel.TextColor3 = COLORS.TextPrimary
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.TextStrokeColor3 = COLORS.RedCloudDark
titleLabel.TextStrokeTransparency = 0.45
titleLabel.ZIndex = 7
titleLabel.Parent = logoBox

local titleLabel2 = Instance.new("TextLabel")
titleLabel2.Name = "GameTitle2"
titleLabel2.Position = UDim2.fromOffset(80, 35)
titleLabel2.Size = UDim2.new(1, -82, 0, 24)
titleLabel2.BackgroundTransparency = 1
titleLabel2.Font = Enum.Font.GothamBlack
titleLabel2.Text = "CHRONICLES"
titleLabel2.TextSize = 22
titleLabel2.TextColor3 = COLORS.Gold
titleLabel2.TextXAlignment = Enum.TextXAlignment.Left
titleLabel2.TextStrokeColor3 = Color3.fromRGB(24, 14, 10)
titleLabel2.TextStrokeTransparency = 0.5
titleLabel2.ZIndex = 7
titleLabel2.Parent = logoBox

local subtitleLabel = Instance.new("TextLabel")
subtitleLabel.Name = "Subtitle"
subtitleLabel.Position = UDim2.fromOffset(80, 62)
subtitleLabel.Size = UDim2.new(1, -82, 0, 16)
subtitleLabel.BackgroundTransparency = 1
subtitleLabel.Font = Enum.Font.GothamBold
subtitleLabel.Text = "SHINOBI OPEN WORLD RPG"
subtitleLabel.TextSize = 10
subtitleLabel.TextColor3 = Color3.fromRGB(224, 96, 104)
subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
subtitleLabel.ZIndex = 7
subtitleLabel.Parent = logoBox

-- Card compacto com perfil do jogador no Menu Inicial
local menuProfileCard = Instance.new("Frame")
menuProfileCard.Name = "PlayerProfileCard"
menuProfileCard.Position = UDim2.fromOffset(22, 122)
menuProfileCard.Size = UDim2.new(1, -44, 0, 56)
menuProfileCard.BackgroundColor3 = COLORS.CardBg
menuProfileCard.BackgroundTransparency = 0.22
menuProfileCard.BorderSizePixel = 0
menuProfileCard.ZIndex = 6
menuProfileCard.Parent = mainMenuPanel
addCorner(menuProfileCard, 10)
addStroke(menuProfileCard, COLORS.Stroke, 0.72, 1)

local menuAvatar = Instance.new("ImageLabel")
menuAvatar.Position = UDim2.fromOffset(8, 8)
menuAvatar.Size = UDim2.fromOffset(40, 40)
menuAvatar.BackgroundColor3 = COLORS.TrackBg
menuAvatar.BorderSizePixel = 0
menuAvatar.ScaleType = Enum.ScaleType.Crop
menuAvatar.ZIndex = 7
menuAvatar.Parent = menuProfileCard
addCorner(menuAvatar, 20)
addStroke(menuAvatar, COLORS.Gold, 0.35, 1.2)
task.spawn(function()
	local ok, thumb = pcall(Players.GetUserThumbnailAsync, Players, localPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
	if ok and typeof(thumb) == "string" and menuAvatar.Parent then
		menuAvatar.Image = thumb
	end
end)

local menuPlayerName = Instance.new("TextLabel")
menuPlayerName.Position = UDim2.fromOffset(58, 9)
menuPlayerName.Size = UDim2.new(1, -68, 0, 18)
menuPlayerName.BackgroundTransparency = 1
menuPlayerName.Font = Enum.Font.GothamBold
menuPlayerName.Text = localPlayer.DisplayName
menuPlayerName.TextSize = 13
menuPlayerName.TextColor3 = COLORS.TextPrimary
menuPlayerName.TextXAlignment = Enum.TextXAlignment.Left
menuPlayerName.TextTruncate = Enum.TextTruncate.AtEnd
menuPlayerName.ZIndex = 7
menuPlayerName.Parent = menuProfileCard

local menuPlayerMeta = Instance.new("TextLabel")
menuPlayerMeta.Position = UDim2.fromOffset(58, 29)
menuPlayerMeta.Size = UDim2.new(1, -68, 0, 16)
menuPlayerMeta.BackgroundTransparency = 1
menuPlayerMeta.Font = Enum.Font.GothamMedium
menuPlayerMeta.Text = "Nv. 1 • Estudante da Academia • ¥ 0"
menuPlayerMeta.TextSize = 10
menuPlayerMeta.TextColor3 = COLORS.Gold
menuPlayerMeta.TextXAlignment = Enum.TextXAlignment.Left
menuPlayerMeta.TextTruncate = Enum.TextTruncate.AtEnd
menuPlayerMeta.ZIndex = 7
menuPlayerMeta.Parent = menuProfileCard

local function refreshMenuProfileMeta()
	local lvl = tonumber(localPlayer:GetAttribute("Level")) or 1
	local rank = tostring(localPlayer:GetAttribute("ShinobiRank") or "Estudante da Academia")
	local ryo = tonumber(localPlayer:GetAttribute("Ryo")) or 0
	menuPlayerMeta.Text = string.format("Nv. %d  •  %s  •  ¥ %d Ryō", lvl, rank, ryo)
end
refreshMenuProfileMeta()
for _, attrName in { "Level", "ShinobiRank", "Ryo" } do
	localPlayer:GetAttributeChangedSignal(attrName):Connect(refreshMenuProfileMeta)
end

-- Container dos 4 botões principais
local menuButtonsContainer = Instance.new("Frame")
menuButtonsContainer.Name = "ButtonsContainer"
menuButtonsContainer.Position = UDim2.fromOffset(22, 192)
menuButtonsContainer.Size = UDim2.new(1, -44, 0, 310)
menuButtonsContainer.BackgroundTransparency = 1
menuButtonsContainer.ZIndex = 6
menuButtonsContainer.Parent = mainMenuPanel

local menuList = Instance.new("UIListLayout")
menuList.FillDirection = Enum.FillDirection.Vertical
menuList.SortOrder = Enum.SortOrder.LayoutOrder
menuList.Padding = UDim.new(0, 12)
menuList.Parent = menuButtonsContainer

type MainMenuButtonIconRef = {
	iconKey: string,
	iconImage: ImageLabel,
	mainLabel: TextLabel,
	subLabel: TextLabel,
	isPrimary: boolean,
}

local mainMenuButtonIconRefs: { MainMenuButtonIconRef } = {}

local function createMainMenuButton(order: number, titleText: string, subText: string, accent: Color3, isPrimary: boolean, iconKey: string?): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = "Btn_" .. tostring(order)
	btn.Size = UDim2.new(1, 0, 0, if isPrimary then 64 else 56)
	btn.BackgroundColor3 = if isPrimary then Color3.fromRGB(48, 22, 28) else COLORS.ButtonBg
	btn.BackgroundTransparency = if isPrimary then 0.05 else 0.14
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.LayoutOrder = order
	btn.ZIndex = 7
	btn.Parent = menuButtonsContainer
	addCorner(btn, 10)

	local stroke = addStroke(btn, accent, if isPrimary then 0.18 else 0.62, if isPrimary then 1.6 else 1.2)
	local normalBg = btn.BackgroundColor3
	local hoverBg = if isPrimary then Color3.fromRGB(74, 28, 36) else COLORS.ButtonHover
	wireButtonHover(btn, normalBg, hoverBg, stroke, stroke.Transparency, 0.1)

	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0, 0.5)
	bar.Position = UDim2.new(0, 14, 0.5, 0)
	bar.Size = UDim2.fromOffset(5, if isPrimary then 34 else 26)
	bar.BackgroundColor3 = accent
	bar.BorderSizePixel = 0
	bar.ZIndex = 8
	bar.Parent = btn
	addCorner(bar, 3)

	local iconImage = Instance.new("ImageLabel")
	iconImage.Name = "IconImage"
	iconImage.AnchorPoint = Vector2.new(0, 0.5)
	iconImage.Position = UDim2.new(0, 28, 0.5, 0)
	iconImage.Size = UDim2.fromOffset(22, 22)
	iconImage.BackgroundTransparency = 1
	iconImage.BorderSizePixel = 0
	iconImage.ScaleType = Enum.ScaleType.Fit
	iconImage.Image = ""
	iconImage.Visible = false
	iconImage.ZIndex = 8
	iconImage.Parent = btn
	addCorner(iconImage, 5)

	local mainLbl = Instance.new("TextLabel")
	mainLbl.Position = UDim2.fromOffset(30, if isPrimary then 10 else 8)
	mainLbl.Size = UDim2.new(1, -46, 0, 24)
	mainLbl.BackgroundTransparency = 1
	mainLbl.Font = Enum.Font.GothamBold
	mainLbl.Text = titleText
	mainLbl.TextSize = if isPrimary then 18 else 15
	mainLbl.TextColor3 = COLORS.TextPrimary
	mainLbl.TextXAlignment = Enum.TextXAlignment.Left
	mainLbl.ZIndex = 8
	mainLbl.Parent = btn

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(30, if isPrimary then 35 else 31)
	subLbl.Size = UDim2.new(1, -46, 0, 16)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamMedium
	subLbl.Text = subText
	subLbl.TextSize = 11
	subLbl.TextColor3 = COLORS.TextMuted
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.ZIndex = 8
	subLbl.Parent = btn

	if iconKey and iconKey ~= "" then
		table.insert(mainMenuButtonIconRefs, {
			iconKey = iconKey,
			iconImage = iconImage,
			mainLabel = mainLbl,
			subLabel = subLbl,
			isPrimary = isPrimary,
		})
	end

	return btn
end

local playBtn = createMainMenuButton(1, "JOGAR", "Entrar em Konoha e liberar controles", COLORS.RedCloud, true, nil)
local customizeBtn = createMainMenuButton(2, "CUSTOMIZAÇÃO", "Editar corpo, rosto, cabelo e roupa base", COLORS.ChakraCyan, false, "Customization")
local shopBtn = createMainMenuButton(3, "LOJA (ROBUX)", "Itens cosméticos, mantos e consumíveis", COLORS.Gold, false, "Shop")
local settingsBtn = createMainMenuButton(4, "CONFIGURAÇÕES", "Áudio SFX, sensibilidade do mouse e VFX", COLORS.Stroke, false, "Settings")

-- Carrega AssetRegistry de ReplicatedStorage/Shared/AssetRegistry de forma segura e aplica GameLogo + ícones dos botões
local function getMenuAssetIcon(registry: any, key: string): string?
	if typeof(registry) ~= "table" then
		return nil
	end
	if typeof(registry.GetIcon) == "function" then
		local ok, iconId = pcall(registry.GetIcon, key)
		if ok and typeof(iconId) == "string" and iconId ~= "" then
			return iconId
		end
	end
	if typeof(registry.Icons) == "table" then
		local iconId = registry.Icons[key]
		if typeof(iconId) == "string" and iconId ~= "" and string.find(iconId, "rbxassetid://", 1, true) ~= nil then
			return iconId
		end
	end
	return nil
end

local function applyMainMenuAssetIcons(registry: any)
	if not screenGui.Parent then
		return
	end
	local logoId = getMenuAssetIcon(registry, "GameLogo")
	if logoId then
		logoImage.Image = logoId
		logoImage.Visible = true
	end
	emblemBadge.Visible = true
	titleLabel.Visible = true
	subtitleLabel.Visible = true

	for _, ref in ipairs(mainMenuButtonIconRefs) do
		local iconId = getMenuAssetIcon(registry, ref.iconKey)
		if iconId then
			ref.iconImage.Image = iconId
			ref.iconImage.Visible = true
			ref.mainLabel.Position = UDim2.fromOffset(58, if ref.isPrimary then 10 else 8)
			ref.mainLabel.Size = UDim2.new(1, -74, 0, 24)
			ref.subLabel.Position = UDim2.fromOffset(58, if ref.isPrimary then 35 else 31)
			ref.subLabel.Size = UDim2.new(1, -74, 0, 16)
		else
			ref.iconImage.Image = ""
			ref.iconImage.Visible = false
			ref.mainLabel.Position = UDim2.fromOffset(30, if ref.isPrimary then 10 else 8)
			ref.mainLabel.Size = UDim2.new(1, -46, 0, 24)
			ref.subLabel.Position = UDim2.fromOffset(30, if ref.isPrimary then 35 else 31)
			ref.subLabel.Size = UDim2.new(1, -46, 0, 16)
		end
	end
end

task.spawn(function()
	local shared = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 10)
	if not shared or not screenGui.Parent then
		return
	end
	local assetMod = shared:FindFirstChild("AssetRegistry") or shared:WaitForChild("AssetRegistry", 10)
	if assetMod and assetMod:IsA("ModuleScript") and screenGui.Parent then
		local ok, registry = pcall(require, assetMod)
		if ok and typeof(registry) == "table" then
			applyMainMenuAssetIcons(registry)
		end
	end
end)

local footerHint = Instance.new("TextLabel")
footerHint.Name = "FooterHint"
footerHint.AnchorPoint = Vector2.new(0.5, 1)
footerHint.Position = UDim2.new(0.5, 0, 1, -14)
footerHint.Size = UDim2.new(1, -48, 0, 18)
footerHint.BackgroundTransparency = 1
footerHint.Font = Enum.Font.GothamMedium
footerHint.Text = "[M] Mapa  •  [I] Inventário  •  [K] Progressão  •  [P] Pausa"
footerHint.TextSize = 11
footerHint.TextColor3 = COLORS.TextDim
footerHint.ZIndex = 6
footerHint.Parent = mainMenuPanel

-- ============================================================================
-- 2. PAINEL DA LOJA (ROBUX)
-- ============================================================================
local shopPanel = Instance.new("Frame")
shopPanel.Name = "ShopPanel"
shopPanel.AnchorPoint = Vector2.new(0.5, 0.5)
shopPanel.Position = UDim2.fromScale(0.5, 0.5)
shopPanel.Size = UDim2.fromOffset(660, 480)
shopPanel.BackgroundColor3 = COLORS.PanelBg
shopPanel.BackgroundTransparency = 0.08
shopPanel.BorderSizePixel = 0
shopPanel.Visible = false
shopPanel.ZIndex = 5
shopPanel.Parent = screenGui
attachPanelScale(shopPanel)
addCorner(shopPanel, 12)
addStroke(shopPanel, COLORS.Gold, 0.55, 1.3)
addGradient(shopPanel, COLORS.PanelBgTop, COLORS.PanelBgBottom, 125)

local function buildSubPanelHeader(parent: Frame, titleText: string, accentColor: Color3): TextButton
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 52)
	header.BackgroundTransparency = 1
	header.ZIndex = 6
	header.Parent = parent

	local accent = Instance.new("Frame")
	accent.AnchorPoint = Vector2.new(0, 0.5)
	accent.Position = UDim2.new(0, 18, 0.5, 0)
	accent.Size = UDim2.fromOffset(5, 22)
	accent.BackgroundColor3 = accentColor
	accent.BorderSizePixel = 0
	accent.ZIndex = 7
	accent.Parent = header
	addCorner(accent, 3)

	local lbl = Instance.new("TextLabel")
	lbl.Position = UDim2.fromOffset(32, 0)
	lbl.Size = UDim2.new(1, -150, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = titleText
	lbl.TextSize = 16
	lbl.TextColor3 = COLORS.TextPrimary
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 7
	lbl.Parent = header

	local backBtn = Instance.new("TextButton")
	backBtn.Name = "BackButton"
	backBtn.AnchorPoint = Vector2.new(1, 0.5)
	backBtn.Position = UDim2.new(1, -16, 0.5, 0)
	backBtn.Size = UDim2.fromOffset(104, 32)
	backBtn.BackgroundColor3 = COLORS.ButtonBg
	backBtn.BorderSizePixel = 0
	backBtn.AutoButtonColor = false
	backBtn.Font = Enum.Font.GothamBold
	backBtn.Text = "Voltar"
	backBtn.TextSize = 12
	backBtn.TextColor3 = COLORS.TextPrimary
	backBtn.ZIndex = 7
	backBtn.Parent = header
	addCorner(backBtn, 8)
	local bStroke = addStroke(backBtn, accentColor, 0.45, 1.1)
	wireButtonHover(backBtn, COLORS.ButtonBg, COLORS.ButtonHover, bStroke, 0.45, 0.15)

	local div = Instance.new("Frame")
	div.AnchorPoint = Vector2.new(0, 1)
	div.Position = UDim2.new(0, 16, 1, 0)
	div.Size = UDim2.new(1, -32, 0, 1)
	div.BackgroundColor3 = COLORS.Divider
	div.BackgroundTransparency = 0.85
	div.BorderSizePixel = 0
	div.ZIndex = 6
	div.Parent = header

	return backBtn
end

local shopBackBtn = buildSubPanelHeader(shopPanel, "LOJA SHINOBI (ROBUX)", COLORS.Gold)

local shopScroll = Instance.new("ScrollingFrame")
shopScroll.Name = "ShopScroll"
shopScroll.Position = UDim2.fromOffset(16, 62)
shopScroll.Size = UDim2.new(1, -32, 1, -78)
shopScroll.BackgroundTransparency = 1
shopScroll.BorderSizePixel = 0
shopScroll.ScrollBarThickness = 5
shopScroll.ScrollBarImageColor3 = COLORS.Gold
shopScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
shopScroll.CanvasSize = UDim2.fromOffset(0, 0)
shopScroll.ZIndex = 6
shopScroll.Parent = shopPanel

local shopGrid = Instance.new("UIGridLayout")
shopGrid.CellSize = UDim2.fromOffset(298, 120)
shopGrid.CellPadding = UDim2.fromOffset(12, 12)
shopGrid.SortOrder = Enum.SortOrder.LayoutOrder
shopGrid.Parent = shopScroll

local shopPad = Instance.new("UIPadding")
shopPad.PaddingTop = UDim.new(0, 4)
shopPad.PaddingBottom = UDim.new(0, 8)
shopPad.Parent = shopScroll

local shopEmptyLabel = Instance.new("TextLabel")
shopEmptyLabel.Name = "EmptyLabel"
shopEmptyLabel.AnchorPoint = Vector2.new(0.5, 0.5)
shopEmptyLabel.Position = UDim2.fromScale(0.5, 0.5)
shopEmptyLabel.Size = UDim2.new(0.8, 0, 0, 60)
shopEmptyLabel.BackgroundTransparency = 1
shopEmptyLabel.Font = Enum.Font.GothamMedium
shopEmptyLabel.Text = "Carregando catálogo da Loja..."
shopEmptyLabel.TextSize = 14
shopEmptyLabel.TextColor3 = COLORS.TextMuted
shopEmptyLabel.TextWrapped = true
shopEmptyLabel.Visible = false
shopEmptyLabel.ZIndex = 7
shopEmptyLabel.Parent = shopPanel

-- ============================================================================
-- 3. PAINEL DE CONFIGURAÇÕES (ABAS: GERAL & COMANDOS)
-- ============================================================================
local settingsPanel = Instance.new("Frame")
settingsPanel.Name = "SettingsPanel"
settingsPanel.AnchorPoint = Vector2.new(0.5, 0.5)
settingsPanel.Position = UDim2.fromScale(0.5, 0.5)
settingsPanel.Size = UDim2.fromOffset(640, 504)
settingsPanel.BackgroundColor3 = COLORS.PanelBg
settingsPanel.BackgroundTransparency = 0.08
settingsPanel.BorderSizePixel = 0
settingsPanel.Visible = false
settingsPanel.ZIndex = 5
settingsPanel.Parent = screenGui
attachPanelScale(settingsPanel)
addCorner(settingsPanel, 12)
addStroke(settingsPanel, COLORS.ChakraCyan, 0.55, 1.3)
addGradient(settingsPanel, COLORS.PanelBgTop, COLORS.PanelBgBottom, 125)

local settingsBackBtn = buildSubPanelHeader(settingsPanel, "CONFIGURAÇÕES (PC)", COLORS.ChakraCyan)

local settingsTabBar = Instance.new("Frame")
settingsTabBar.Name = "TabBar"
settingsTabBar.Position = UDim2.fromOffset(16, 60)
settingsTabBar.Size = UDim2.new(1, -32, 0, 34)
settingsTabBar.BackgroundTransparency = 1
settingsTabBar.ZIndex = 6
settingsTabBar.Parent = settingsPanel

local settingsTabLayout = Instance.new("UIListLayout")
settingsTabLayout.FillDirection = Enum.FillDirection.Horizontal
settingsTabLayout.SortOrder = Enum.SortOrder.LayoutOrder
settingsTabLayout.Padding = UDim.new(0, 8)
settingsTabLayout.Parent = settingsTabBar

local function createSettingsTabButton(order: number, labelText: string): (TextButton, UIStroke)
	local tabBtn = Instance.new("TextButton")
	tabBtn.Name = "Tab_" .. labelText
	tabBtn.Size = UDim2.new(0.5, -4, 1, 0)
	tabBtn.BackgroundColor3 = COLORS.ButtonBg
	tabBtn.BorderSizePixel = 0
	tabBtn.AutoButtonColor = false
	tabBtn.Font = Enum.Font.GothamBold
	tabBtn.Text = labelText
	tabBtn.TextSize = 12
	tabBtn.TextColor3 = COLORS.TextMuted
	tabBtn.LayoutOrder = order
	tabBtn.ZIndex = 7
	tabBtn.Parent = settingsTabBar
	addCorner(tabBtn, 8)
	local stroke = addStroke(tabBtn, COLORS.Stroke, 0.78, 1.1)
	return tabBtn, stroke
end

local settingsGeneralTabBtn, settingsGeneralTabStroke = createSettingsTabButton(1, "GERAL")
local settingsCommandsTabBtn, settingsCommandsTabStroke = createSettingsTabButton(2, "COMANDOS")

local settingsBody = Instance.new("ScrollingFrame")
settingsBody.Name = "SettingsBody"
settingsBody.Position = UDim2.fromOffset(16, 102)
settingsBody.Size = UDim2.new(1, -32, 1, -118)
settingsBody.BackgroundTransparency = 1
settingsBody.BorderSizePixel = 0
settingsBody.ScrollBarThickness = 4
settingsBody.ScrollBarImageColor3 = COLORS.ChakraCyan
settingsBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
settingsBody.CanvasSize = UDim2.fromOffset(0, 0)
settingsBody.ZIndex = 6
settingsBody.Parent = settingsPanel

local settingsLayout = Instance.new("UIListLayout")
settingsLayout.FillDirection = Enum.FillDirection.Vertical
settingsLayout.SortOrder = Enum.SortOrder.LayoutOrder
settingsLayout.Padding = UDim.new(0, 12)
settingsLayout.Parent = settingsBody

local commandsBody = Instance.new("ScrollingFrame")
commandsBody.Name = "CommandsBody"
commandsBody.Position = UDim2.fromOffset(16, 102)
commandsBody.Size = UDim2.new(1, -32, 1, -118)
commandsBody.BackgroundTransparency = 1
commandsBody.BorderSizePixel = 0
commandsBody.ScrollBarThickness = 4
commandsBody.ScrollBarImageColor3 = COLORS.ChakraCyan
commandsBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
commandsBody.CanvasSize = UDim2.fromOffset(0, 0)
commandsBody.Visible = false
commandsBody.ZIndex = 6
commandsBody.Parent = settingsPanel

local commandsLayout = Instance.new("UIListLayout")
commandsLayout.FillDirection = Enum.FillDirection.Vertical
commandsLayout.SortOrder = Enum.SortOrder.LayoutOrder
commandsLayout.Padding = UDim.new(0, 8)
commandsLayout.Parent = commandsBody

local commandsPad = Instance.new("UIPadding")
commandsPad.PaddingTop = UDim.new(0, 2)
commandsPad.PaddingBottom = UDim.new(0, 6)
commandsPad.Parent = commandsBody

-- Controle 1: Volume SFX (0% - 100%)
local function createStepperCard(order: number, title: string, valueInit: string): (Frame, TextLabel, Frame, TextButton, TextButton)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -6, 0, 66)
	card.BackgroundColor3 = COLORS.CardBg
	card.BackgroundTransparency = 0.22
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.ZIndex = 6
	card.Parent = settingsBody
	addCorner(card, 9)
	addStroke(card, COLORS.Stroke, 0.85, 1)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = card

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.65, 0, 0, 18)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = title
	lbl.TextSize = 13
	lbl.TextColor3 = COLORS.TextPrimary
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 7
	lbl.Parent = card

	local valLbl = Instance.new("TextLabel")
	valLbl.AnchorPoint = Vector2.new(1, 0)
	valLbl.Position = UDim2.new(1, 0, 0, 0)
	valLbl.Size = UDim2.new(0.35, 0, 0, 18)
	valLbl.BackgroundTransparency = 1
	valLbl.Font = Enum.Font.GothamBold
	valLbl.Text = valueInit
	valLbl.TextSize = 13
	valLbl.TextColor3 = COLORS.ChakraCyan
	valLbl.TextXAlignment = Enum.TextXAlignment.Right
	valLbl.ZIndex = 7
	valLbl.Parent = card

	local row = Instance.new("Frame")
	row.AnchorPoint = Vector2.new(0, 1)
	row.Position = UDim2.new(0, 0, 1, 0)
	row.Size = UDim2.new(1, 0, 0, 26)
	row.BackgroundTransparency = 1
	row.ZIndex = 7
	row.Parent = card

	local minus = Instance.new("TextButton")
	minus.AnchorPoint = Vector2.new(0, 0.5)
	minus.Position = UDim2.new(0, 0, 0.5, 0)
	minus.Size = UDim2.fromOffset(32, 24)
	minus.BackgroundColor3 = COLORS.ButtonBg
	minus.BorderSizePixel = 0
	minus.AutoButtonColor = false
	minus.Font = Enum.Font.GothamBold
	minus.Text = "-"
	minus.TextSize = 15
	minus.TextColor3 = COLORS.TextPrimary
	minus.ZIndex = 8
	minus.Parent = row
	addCorner(minus, 6)
	local mStroke = addStroke(minus, COLORS.Stroke, 0.78, 1)
	wireButtonHover(minus, COLORS.ButtonBg, COLORS.ButtonHover, mStroke, 0.78, 0.35)

	local plus = Instance.new("TextButton")
	plus.AnchorPoint = Vector2.new(1, 0.5)
	plus.Position = UDim2.new(1, 0, 0.5, 0)
	plus.Size = UDim2.fromOffset(32, 24)
	plus.BackgroundColor3 = COLORS.ButtonBg
	plus.BorderSizePixel = 0
	plus.AutoButtonColor = false
	plus.Font = Enum.Font.GothamBold
	plus.Text = "+"
	plus.TextSize = 15
	plus.TextColor3 = COLORS.TextPrimary
	plus.ZIndex = 8
	plus.Parent = row
	addCorner(plus, 6)
	local pStroke = addStroke(plus, COLORS.Stroke, 0.78, 1)
	wireButtonHover(plus, COLORS.ButtonBg, COLORS.ButtonHover, pStroke, 0.78, 0.35)

	local track = Instance.new("Frame")
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Position = UDim2.new(0.5, 0, 0.5, 0)
	track.Size = UDim2.new(1, -80, 0, 9)
	track.BackgroundColor3 = COLORS.TrackBg
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.ZIndex = 7
	track.Parent = row
	addCorner(track, 5)
	addStroke(track, COLORS.Stroke, 0.85, 1)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 8
	fill.Parent = track
	addCorner(fill, 5)
	addGradient(fill, COLORS.ChakraBlue, COLORS.ChakraCyan, 0)

	return card, valLbl, fill, minus, plus
end

local _, sfxValLbl, sfxFill, sfxMinusBtn, sfxPlusBtn = createStepperCard(1, "Volume dos Efeitos Sonoros (SFX)", "100%")
local _, sensValLbl, sensFill, sensMinusBtn, sensPlusBtn = createStepperCard(2, "Sensibilidade do Mouse", "1.0x")

-- Controle 3: Qualidade de VFX (Alto / Médio / Baixo)
local vfxCard = Instance.new("Frame")
vfxCard.Size = UDim2.new(1, -6, 0, 74)
vfxCard.BackgroundColor3 = COLORS.CardBg
vfxCard.BackgroundTransparency = 0.22
vfxCard.BorderSizePixel = 0
vfxCard.LayoutOrder = 3
vfxCard.ZIndex = 6
vfxCard.Parent = settingsBody
addCorner(vfxCard, 9)
addStroke(vfxCard, COLORS.Stroke, 0.85, 1)

local vfxTitle = Instance.new("TextLabel")
vfxTitle.Position = UDim2.fromOffset(14, 8)
vfxTitle.Size = UDim2.new(1, -28, 0, 18)
vfxTitle.BackgroundTransparency = 1
vfxTitle.Font = Enum.Font.GothamBold
vfxTitle.Text = "Qualidade de Efeitos Visuais (VFX)"
vfxTitle.TextSize = 13
vfxTitle.TextColor3 = COLORS.TextPrimary
vfxTitle.TextXAlignment = Enum.TextXAlignment.Left
vfxTitle.ZIndex = 7
vfxTitle.Parent = vfxCard

local vfxRow = Instance.new("Frame")
vfxRow.Position = UDim2.fromOffset(14, 32)
vfxRow.Size = UDim2.new(1, -28, 0, 30)
vfxRow.BackgroundTransparency = 1
vfxRow.ZIndex = 7
vfxRow.Parent = vfxCard

local vfxRowLayout = Instance.new("UIListLayout")
vfxRowLayout.FillDirection = Enum.FillDirection.Horizontal
vfxRowLayout.Padding = UDim.new(0, 8)
vfxRowLayout.Parent = vfxRow

local vfxOptions = { "Alto", "Médio", "Baixo" }
local vfxButtons: { { label: string, button: TextButton, stroke: UIStroke } } = {}

local function applySettingsState()
	local vol01 = math.clamp(sfxVolumePct / 100, 0, 1)
	localPlayer:SetAttribute("SfxVolume", vol01)
	sfxValLbl.Text = string.format("%d%%", sfxVolumePct)
	sfxFill.Size = UDim2.fromScale(vol01, 1)

	UserInputService.MouseDeltaSensitivity = mouseSensitivity
	localPlayer:SetAttribute("MouseSensitivity", mouseSensitivity)
	sensValLbl.Text = string.format("%.1fx", mouseSensitivity)
	sensFill.Size = UDim2.fromScale(math.clamp((mouseSensitivity - 0.2) / 1.8, 0, 1), 1)

	localPlayer:SetAttribute("VfxQuality", vfxQuality)
	for _, entry in vfxButtons do
		local selected = (entry.label == vfxQuality)
		entry.button.BackgroundColor3 = if selected then Color3.fromRGB(30, 52, 74) else COLORS.ButtonBg
		entry.button.TextColor3 = if selected then COLORS.Gold else COLORS.TextMuted
		entry.stroke.Color = if selected then COLORS.ChakraCyan else COLORS.Stroke
		entry.stroke.Transparency = if selected then 0.1 else 0.8
	end
end

for _, optionLabel in vfxOptions do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1 / 3, -6, 1, 0)
	btn.BackgroundColor3 = COLORS.ButtonBg
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.GothamBold
	btn.Text = optionLabel
	btn.TextSize = 12
	btn.TextColor3 = COLORS.TextMuted
	btn.ZIndex = 8
	btn.Parent = vfxRow
	addCorner(btn, 7)
	local stroke = addStroke(btn, COLORS.Stroke, 0.8, 1.1)

	table.insert(vfxButtons, { label = optionLabel, button = btn, stroke = stroke })
	table.insert(connections, btn.Activated:Connect(function()
		vfxQuality = optionLabel
		applySettingsState()
	end))
end

table.insert(connections, sfxMinusBtn.Activated:Connect(function()
	sfxVolumePct = math.clamp(sfxVolumePct - 10, 0, 100)
	applySettingsState()
end))
table.insert(connections, sfxPlusBtn.Activated:Connect(function()
	sfxVolumePct = math.clamp(sfxVolumePct + 10, 0, 100)
	applySettingsState()
end))

table.insert(connections, sensMinusBtn.Activated:Connect(function()
	mouseSensitivity = math.clamp(math.round((mouseSensitivity - 0.1) * 10) / 10, 0.2, 2.0)
	applySettingsState()
end))
table.insert(connections, sensPlusBtn.Activated:Connect(function()
	mouseSensitivity = math.clamp(math.round((mouseSensitivity + 0.1) * 10) / 10, 0.2, 2.0)
	applySettingsState()
end))

-- Aba COMANDOS: lista estilizada de teclas e descrições PC
for i, item in COMMANDS_LIST do
	local row = Instance.new("Frame")
	row.Name = "CommandRow_" .. tostring(i)
	row.Size = UDim2.new(1, -8, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundColor3 = COLORS.CardBg
	row.BackgroundTransparency = 0.24
	row.BorderSizePixel = 0
	row.LayoutOrder = i
	row.ZIndex = 6
	row.Parent = commandsBody
	addCorner(row, 8)
	addStroke(row, COLORS.Stroke, 0.86, 1)

	local rowPad = Instance.new("UIPadding")
	rowPad.PaddingLeft = UDim.new(0, 10)
	rowPad.PaddingRight = UDim.new(0, 12)
	rowPad.PaddingTop = UDim.new(0, 8)
	rowPad.PaddingBottom = UDim.new(0, 8)
	rowPad.Parent = row

	local keyBadge = Instance.new("TextLabel")
	keyBadge.Name = "KeyBadge"
	keyBadge.AnchorPoint = Vector2.new(0, 0.5)
	keyBadge.Position = UDim2.new(0, 0, 0.5, 0)
	keyBadge.Size = UDim2.fromOffset(96, 24)
	keyBadge.BackgroundColor3 = COLORS.TrackBg
	keyBadge.BorderSizePixel = 0
	keyBadge.Font = Enum.Font.GothamBold
	keyBadge.Text = item.key
	keyBadge.TextSize = 11
	keyBadge.TextColor3 = COLORS.ChakraCyan
	keyBadge.ZIndex = 7
	keyBadge.Parent = row
	addCorner(keyBadge, 6)
	addStroke(keyBadge, COLORS.ChakraCyan, 0.58, 1)

	local desc = Instance.new("TextLabel")
	desc.Name = "Description"
	desc.Position = UDim2.fromOffset(108, 0)
	desc.Size = UDim2.new(1, -108, 0, 24)
	desc.AutomaticSize = Enum.AutomaticSize.Y
	desc.BackgroundTransparency = 1
	desc.Font = Enum.Font.GothamMedium
	desc.Text = item.desc
	desc.TextSize = 12
	desc.TextColor3 = COLORS.TextPrimary
	desc.TextXAlignment = Enum.TextXAlignment.Left
	desc.TextYAlignment = Enum.TextYAlignment.Center
	desc.TextWrapped = true
	desc.ZIndex = 7
	desc.Parent = row
end

local activeSettingsTab: string = "Geral"

local function setSettingsTab(tabName: string)
	activeSettingsTab = if tabName == "Comandos" then "Comandos" else "Geral"
	local isGeneral = (activeSettingsTab == "Geral")

	settingsBody.Visible = isGeneral
	commandsBody.Visible = not isGeneral

	settingsGeneralTabBtn.BackgroundColor3 = if isGeneral then Color3.fromRGB(30, 52, 74) else COLORS.ButtonBg
	settingsGeneralTabBtn.TextColor3 = if isGeneral then COLORS.Gold else COLORS.TextMuted
	settingsGeneralTabStroke.Color = if isGeneral then COLORS.ChakraCyan else COLORS.Stroke
	settingsGeneralTabStroke.Transparency = if isGeneral then 0.12 else 0.78

	settingsCommandsTabBtn.BackgroundColor3 = if not isGeneral then Color3.fromRGB(30, 52, 74) else COLORS.ButtonBg
	settingsCommandsTabBtn.TextColor3 = if not isGeneral then COLORS.Gold else COLORS.TextMuted
	settingsCommandsTabStroke.Color = if not isGeneral then COLORS.ChakraCyan else COLORS.Stroke
	settingsCommandsTabStroke.Transparency = if not isGeneral then 0.12 else 0.78
end

table.insert(connections, settingsGeneralTabBtn.Activated:Connect(function()
	setSettingsTab("Geral")
end))
table.insert(connections, settingsCommandsTabBtn.Activated:Connect(function()
	setSettingsTab("Comandos")
end))

setSettingsTab("Geral")
applySettingsState()

-- ============================================================================
-- 4. PAINEL DE PAUSA / QOL [P]
-- ============================================================================
local pausePanel = Instance.new("Frame")
pausePanel.Name = "PausePanel"
pausePanel.AnchorPoint = Vector2.new(0.5, 0.5)
pausePanel.Position = UDim2.fromScale(0.5, 0.5)
pausePanel.Size = UDim2.fromOffset(390, 400)
pausePanel.BackgroundColor3 = COLORS.PanelBg
pausePanel.BackgroundTransparency = 0.05
pausePanel.BorderSizePixel = 0
pausePanel.Visible = false
pausePanel.ZIndex = 5
pausePanel.Parent = screenGui
attachPanelScale(pausePanel)
addCorner(pausePanel, 14)
addStroke(pausePanel, COLORS.Gold, 0.42, 1.5)
addGradient(pausePanel, Color3.fromRGB(22, 26, 38), Color3.fromRGB(11, 13, 20), 135)

-- Faixa decorativa rubra-dourada no topo (identidade Red Cloud Chronicles)
local pauseTopAccent = Instance.new("Frame")
pauseTopAccent.Size = UDim2.new(1, -24, 0, 3)
pauseTopAccent.Position = UDim2.fromOffset(12, 0)
pauseTopAccent.BackgroundColor3 = Color3.new(1, 1, 1)
pauseTopAccent.BorderSizePixel = 0
pauseTopAccent.ZIndex = 7
pauseTopAccent.Parent = pausePanel
addCorner(pauseTopAccent, 2)
addGradient(pauseTopAccent, Color3.fromRGB(214, 48, 56), COLORS.Gold, 0)

local pauseHeader = Instance.new("Frame")
pauseHeader.Size = UDim2.new(1, 0, 0, 62)
pauseHeader.BackgroundTransparency = 1
pauseHeader.ZIndex = 6
pauseHeader.Parent = pausePanel

local pauseLogo = Instance.new("ImageLabel")
pauseLogo.Position = UDim2.fromOffset(18, 12)
pauseLogo.Size = UDim2.fromOffset(38, 38)
pauseLogo.BackgroundColor3 = COLORS.TrackBg
pauseLogo.BackgroundTransparency = 0.2
pauseLogo.BorderSizePixel = 0
pauseLogo.Image = "rbxassetid://90880268588369"
pauseLogo.ScaleType = Enum.ScaleType.Fit
pauseLogo.ZIndex = 7
pauseLogo.Parent = pauseHeader
addCorner(pauseLogo, 8)
addStroke(pauseLogo, COLORS.Gold, 0.45, 1.1)

local pauseTitle = Instance.new("TextLabel")
pauseTitle.Position = UDim2.fromOffset(66, 12)
pauseTitle.Size = UDim2.new(1, -154, 0, 20)
pauseTitle.BackgroundTransparency = 1
pauseTitle.Font = Enum.Font.GothamBlack
pauseTitle.Text = "MENU DE PAUSA"
pauseTitle.TextSize = 15
pauseTitle.TextColor3 = COLORS.Gold
pauseTitle.TextXAlignment = Enum.TextXAlignment.Left
pauseTitle.ZIndex = 7
pauseTitle.Parent = pauseHeader

local pauseSub = Instance.new("TextLabel")
pauseSub.Position = UDim2.fromOffset(66, 33)
pauseSub.Size = UDim2.new(1, -154, 0, 14)
pauseSub.BackgroundTransparency = 1
pauseSub.Font = Enum.Font.GothamMedium
pauseSub.Text = "Red Cloud Chronicles  •  Pressione [P] para voltar"
pauseSub.TextSize = 10
pauseSub.TextColor3 = COLORS.TextMuted
pauseSub.TextXAlignment = Enum.TextXAlignment.Left
pauseSub.ZIndex = 7
pauseSub.Parent = pauseHeader

local pauseDivider = Instance.new("Frame")
pauseDivider.Position = UDim2.fromOffset(18, 60)
pauseDivider.Size = UDim2.new(1, -36, 0, 1)
pauseDivider.BackgroundColor3 = COLORS.Gold
pauseDivider.BackgroundTransparency = 0.68
pauseDivider.BorderSizePixel = 0
pauseDivider.ZIndex = 7
pauseDivider.Parent = pauseHeader

-- Botão discreto DEBUG (visível somente quando IsDebugAuthorized == true)
local pauseDebugBtn = Instance.new("TextButton")
pauseDebugBtn.Name = "DebugOpenButton"
pauseDebugBtn.AnchorPoint = Vector2.new(1, 0.5)
pauseDebugBtn.Position = UDim2.new(1, -16, 0.5, 0)
pauseDebugBtn.Size = UDim2.fromOffset(68, 26)
pauseDebugBtn.BackgroundColor3 = COLORS.TrackBg
pauseDebugBtn.BorderSizePixel = 0
pauseDebugBtn.AutoButtonColor = false
pauseDebugBtn.Font = Enum.Font.GothamBold
pauseDebugBtn.Text = "DEBUG"
pauseDebugBtn.TextSize = 10
pauseDebugBtn.TextColor3 = COLORS.Gold
pauseDebugBtn.Visible = isDebugAuthorized()
pauseDebugBtn.ZIndex = 7
pauseDebugBtn.Parent = pauseHeader
addCorner(pauseDebugBtn, 6)
local dbgBtnStroke = addStroke(pauseDebugBtn, COLORS.Gold, 0.45, 1)
wireButtonHover(pauseDebugBtn, COLORS.TrackBg, COLORS.ButtonHover, dbgBtnStroke, 0.45, 0.15)

local pauseList = Instance.new("Frame")
pauseList.Position = UDim2.fromOffset(20, 72)
pauseList.Size = UDim2.new(1, -40, 1, -86)
pauseList.BackgroundTransparency = 1
pauseList.ZIndex = 6
pauseList.Parent = pausePanel

local pauseLayout = Instance.new("UIListLayout")
pauseLayout.FillDirection = Enum.FillDirection.Vertical
pauseLayout.SortOrder = Enum.SortOrder.LayoutOrder
pauseLayout.Padding = UDim.new(0, 9)
pauseLayout.Parent = pauseList

local function createPauseButton(order: number, text: string, subtitle: string, accent: Color3, bgColor: Color3?): TextButton
	local normalBg = bgColor or Color3.fromRGB(24, 30, 44)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 50)
	btn.BackgroundColor3 = normalBg
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.LayoutOrder = order
	btn.ZIndex = 7
	btn.Parent = pauseList
	addCorner(btn, 9)
	local stroke = addStroke(btn, accent, 0.45, 1.2)
	addGradient(btn, normalBg:Lerp(Color3.new(1, 1, 1), 0.06), normalBg:Lerp(Color3.new(0, 0, 0), 0.18), 90)

	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromOffset(0, 7)
	bar.Size = UDim2.new(0, 4, 1, -14)
	bar.BackgroundColor3 = accent
	bar.BorderSizePixel = 0
	bar.ZIndex = 8
	bar.Parent = btn
	addCorner(bar, 2)

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Position = UDim2.fromOffset(16, 7)
	titleLbl.Size = UDim2.new(1, -30, 0, 18)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.Text = text
	titleLbl.TextSize = 13
	titleLbl.TextColor3 = COLORS.TextPrimary
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.ZIndex = 8
	titleLbl.Parent = btn

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(16, 26)
	subLbl.Size = UDim2.new(1, -30, 0, 14)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamMedium
	subLbl.Text = subtitle
	subLbl.TextSize = 10
	subLbl.TextColor3 = COLORS.TextMuted
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.ZIndex = 8
	subLbl.Parent = btn

	wireButtonHover(btn, normalBg, COLORS.ButtonHover, stroke, 0.45, 0.12)
	return btn
end

local resumeBtn = createPauseButton(1, "Continuar Aventura", "Voltar imediatamente para o jogo", COLORS.Success, Color3.fromRGB(22, 48, 38))
local tpPlazaBtn = createPauseButton(2, "Teleportar: Praça de Konoha", "Retornar ao centro seguro da Vila da Folha", COLORS.ChakraCyan)
local tpArenaBtn = createPauseButton(3, "Teleportar: Campo de Treinamento 7", "Ir para o Dojo, Sensei e Simulador ANBU", COLORS.Gold)
local pauseSettingsBtn = createPauseButton(4, "Configurações & Comandos", "Qualidade de VFX, áudio e mapa de teclas", COLORS.Stroke)
local backToMainBtn = createPauseButton(5, "Voltar ao Menu Inicial", "Acessar Customização, Loja ou trocar opções", COLORS.Danger, COLORS.DangerBg)

-- ============================================================================
-- 5. PAINEL DEBUG RESTRITO (F8 / APENAS IsDebugAuthorized == true)
-- ============================================================================
local debugPanel = Instance.new("Frame")
debugPanel.Name = "DebugPanel"
debugPanel.AnchorPoint = Vector2.new(1, 0.5)
debugPanel.Position = UDim2.new(1, -24, 0.5, 0)
debugPanel.Size = UDim2.fromOffset(290, 288)
debugPanel.BackgroundColor3 = COLORS.PanelBg
debugPanel.BackgroundTransparency = 0.06
debugPanel.BorderSizePixel = 0
debugPanel.Visible = false
debugPanel.ZIndex = 12
debugPanel.Parent = screenGui
attachPanelScale(debugPanel)
addCorner(debugPanel, 10)
addStroke(debugPanel, COLORS.Gold, 0.3, 1.4)
addGradient(debugPanel, COLORS.PanelBgTop, COLORS.PanelBgBottom, 120)

local dbgHeader = Instance.new("TextLabel")
dbgHeader.Position = UDim2.fromOffset(14, 10)
dbgHeader.Size = UDim2.new(1, -56, 0, 24)
dbgHeader.BackgroundTransparency = 1
dbgHeader.Font = Enum.Font.GothamBold
dbgHeader.Text = "PAINEL DEBUG [F8]"
dbgHeader.TextSize = 13
dbgHeader.TextColor3 = COLORS.Gold
dbgHeader.TextXAlignment = Enum.TextXAlignment.Left
dbgHeader.ZIndex = 13
dbgHeader.Parent = debugPanel

local dbgCloseBtn = Instance.new("TextButton")
dbgCloseBtn.AnchorPoint = Vector2.new(1, 0)
dbgCloseBtn.Position = UDim2.new(1, -10, 0, 10)
dbgCloseBtn.Size = UDim2.fromOffset(26, 24)
dbgCloseBtn.BackgroundColor3 = COLORS.ButtonBg
dbgCloseBtn.BorderSizePixel = 0
dbgCloseBtn.AutoButtonColor = false
dbgCloseBtn.Font = Enum.Font.GothamBold
dbgCloseBtn.Text = "X"
dbgCloseBtn.TextSize = 12
dbgCloseBtn.TextColor3 = COLORS.TextMuted
dbgCloseBtn.ZIndex = 13
dbgCloseBtn.Parent = debugPanel
addCorner(dbgCloseBtn, 6)
addStroke(dbgCloseBtn, COLORS.Stroke, 0.78, 1)

local dbgList = Instance.new("Frame")
dbgList.Position = UDim2.fromOffset(14, 44)
dbgList.Size = UDim2.new(1, -28, 1, -56)
dbgList.BackgroundTransparency = 1
dbgList.ZIndex = 13
dbgList.Parent = debugPanel

local dbgLayout = Instance.new("UIListLayout")
dbgLayout.FillDirection = Enum.FillDirection.Vertical
dbgLayout.SortOrder = Enum.SortOrder.LayoutOrder
dbgLayout.Padding = UDim.new(0, 8)
dbgLayout.Parent = dbgList

local function createDebugActionButton(order: number, label: string, accent: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 48)
	btn.BackgroundColor3 = COLORS.CardBg
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.GothamBold
	btn.Text = label
	btn.TextSize = 12
	btn.TextColor3 = COLORS.TextPrimary
	btn.LayoutOrder = order
	btn.ZIndex = 14
	btn.Parent = dbgList
	addCorner(btn, 8)
	local st = addStroke(btn, accent, 0.45, 1.1)
	wireButtonHover(btn, COLORS.CardBg, COLORS.ButtonHover, st, 0.45, 0.1)
	return btn
end

local dbgRefillBtn = createDebugActionButton(1, "Encher Vida / Chakra / Stamina", COLORS.Success)
local dbgResetDummiesBtn = createDebugActionButton(2, "Resetar Dummies", COLORS.ChakraCyan)
local dbgDayNightBtn = createDebugActionButton(3, "Alternar Dia / Noite", COLORS.Gold)
local dbgResetProfileBtn = createDebugActionButton(4, "Zerar Meu Perfil (Nv. 1)", COLORS.Danger)

-- ============================================================================
-- 6. TOAST DE AVISOS (LOJA / QOL / DEBUG)
-- ============================================================================
local toastFrame = Instance.new("Frame")
toastFrame.Name = "NoticeToast"
toastFrame.AnchorPoint = Vector2.new(0.5, 0)
toastFrame.Position = UDim2.new(0.5, 0, 0, -64)
toastFrame.Size = UDim2.fromOffset(420, 44)
toastFrame.BackgroundColor3 = COLORS.PanelBgTop
toastFrame.BackgroundTransparency = 0.06
toastFrame.BorderSizePixel = 0
toastFrame.Visible = false
toastFrame.ZIndex = 30
toastFrame.Parent = screenGui
attachPanelScale(toastFrame)
addCorner(toastFrame, 9)
local toastStroke = addStroke(toastFrame, COLORS.Gold, 0.25, 1.3)

local toastLabel = Instance.new("TextLabel")
toastLabel.Size = UDim2.new(1, -24, 1, 0)
toastLabel.Position = UDim2.fromOffset(12, 0)
toastLabel.BackgroundTransparency = 1
toastLabel.Font = Enum.Font.GothamBold
toastLabel.Text = ""
toastLabel.TextSize = 13
toastLabel.TextColor3 = COLORS.TextPrimary
toastLabel.TextWrapped = true
toastLabel.ZIndex = 31
toastLabel.Parent = toastFrame

local function showNotice(message: string, accent: Color3?)
	if not screenGui.Parent or message == "" then
		return
	end
	toastHideToken += 1
	local myToken = toastHideToken

	toastStroke.Color = accent or COLORS.Gold
	toastLabel.Text = message
	toastFrame.Visible = true
	if toastTween then
		toastTween:Cancel()
	end
	toastFrame.Position = UDim2.new(0.5, 0, 0, -56)
	toastTween = TweenService:Create(
		toastFrame,
		TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.5, 0, 0, 22) }
	)
	toastTween:Play()

	task.delay(3.0, function()
		if toastHideToken ~= myToken or not screenGui.Parent then
			return
		end
		local hideTween = TweenService:Create(
			toastFrame,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = UDim2.new(0.5, 0, 0, -56) }
		)
		toastTween = hideTween
		hideTween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and toastHideToken == myToken then
				toastFrame.Visible = false
			end
		end)
		hideTween:Play()
	end)
end

-- ============================================================================
-- 7. POPULAÇÃO DA LOJA VIA ReplicatedStorage/Shared/InventoryConfig.ShopItems
-- ============================================================================
local function clearShopCards()
	for _, conn in dynamicShopConnections do
		conn:Disconnect()
	end
	table.clear(dynamicShopConnections)
	for _, child in shopScroll:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function formatRobuxPrice(item: { [string]: any }): string
	local price = tonumber(item.PriceRobux or item.RobuxPrice or item.Price)
	if price and price > 0 then
		return string.format("R$ %d", math.floor(price))
	end
	return "Grátis"
end

local function populateShopFromConfig(configTbl: any)
	clearShopCards()
	local rawItems = if typeof(configTbl) == "table" then configTbl.ShopItems else nil
	if typeof(rawItems) ~= "table" then
		shopEmptyLabel.Text = "Nenhum item disponível na loja no momento."
		shopEmptyLabel.Visible = true
		return
	end

	local orderedList: { { [string]: any } } = {}
	local orderArr = configTbl.ShopItemOrder
	if typeof(orderArr) == "table" and #orderArr > 0 then
		for _, id in orderArr do
			local item = rawItems[id]
			if typeof(item) == "table" then
				table.insert(orderedList, item)
			end
		end
	else
		for key, item in rawItems do
			if typeof(item) == "table" then
				if item.Id == nil then
					item.Id = tostring(key)
				end
				table.insert(orderedList, item)
			end
		end
	end

	if #orderedList == 0 then
		shopEmptyLabel.Text = "Nenhum item disponível na loja no momento."
		shopEmptyLabel.Visible = true
		return
	end

	shopEmptyLabel.Visible = false
	for index, rawItem in orderedList do
		local itemId = tostring(rawItem.Id or ("Item_" .. tostring(index)))
		local itemName = tostring(rawItem.Name or rawItem.DisplayName or itemId)
		local itemDesc = tostring(rawItem.Desc or rawItem.Description or rawItem.Category or "Item especial da Loja Shinobi.")
		local priceText = formatRobuxPrice(rawItem)

		local card = Instance.new("Frame")
		card.Name = "ShopItem_" .. itemId
		card.BackgroundColor3 = COLORS.CardBg
		card.BackgroundTransparency = 0.16
		card.BorderSizePixel = 0
		card.LayoutOrder = index
		card.ZIndex = 7
		card.Parent = shopScroll
		addCorner(card, 10)
		addStroke(card, COLORS.Stroke, 0.8, 1)

		local title = Instance.new("TextLabel")
		title.Position = UDim2.fromOffset(12, 10)
		title.Size = UDim2.new(1, -24, 0, 20)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.Text = itemName
		title.TextSize = 14
		title.TextColor3 = COLORS.TextPrimary
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.ZIndex = 8
		title.Parent = card

		local desc = Instance.new("TextLabel")
		desc.Position = UDim2.fromOffset(12, 32)
		desc.Size = UDim2.new(1, -24, 0, 36)
		desc.BackgroundTransparency = 1
		desc.Font = Enum.Font.GothamMedium
		desc.Text = itemDesc
		desc.TextSize = 11
		desc.TextColor3 = COLORS.TextMuted
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextYAlignment = Enum.TextYAlignment.Top
		desc.TextWrapped = true
		desc.ZIndex = 8
		desc.Parent = card

		local buyBtn = Instance.new("TextButton")
		buyBtn.AnchorPoint = Vector2.new(0, 1)
		buyBtn.Position = UDim2.new(0, 12, 1, -10)
		buyBtn.Size = UDim2.new(1, -24, 0, 32)
		buyBtn.BackgroundColor3 = Color3.fromRGB(48, 38, 18)
		buyBtn.BorderSizePixel = 0
		buyBtn.AutoButtonColor = false
		buyBtn.Font = Enum.Font.GothamBold
		buyBtn.Text = string.format("Comprar (%s)", priceText)
		buyBtn.TextSize = 12
		buyBtn.TextColor3 = COLORS.Gold
		buyBtn.ZIndex = 8
		buyBtn.Parent = card
		addCorner(buyBtn, 7)
		local buyStroke = addStroke(buyBtn, COLORS.Gold, 0.4, 1.1)

		table.insert(dynamicShopConnections, buyBtn.MouseEnter:Connect(function()
			buyBtn.BackgroundColor3 = Color3.fromRGB(72, 56, 24)
			buyStroke.Transparency = 0.1
		end))
		table.insert(dynamicShopConnections, buyBtn.MouseLeave:Connect(function()
			buyBtn.BackgroundColor3 = Color3.fromRGB(48, 38, 18)
			buyStroke.Transparency = 0.4
		end))
		table.insert(dynamicShopConnections, buyBtn.Activated:Connect(function()
			if shopRemote then
				shopRemote:FireServer("Buy", itemId)
			else
				showNotice("Loja conectando ao servidor, tente novamente em instantes.", COLORS.Danger)
			end
		end))
	end
end

local function loadInventoryConfigAsync()
	task.spawn(function()
		local shared = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 12)
		if not shared or not screenGui.Parent then
			shopEmptyLabel.Text = "Catálogo indisponível."
			shopEmptyLabel.Visible = true
			return
		end
		local invMod = shared:FindFirstChild("InventoryConfig") or shared:WaitForChild("InventoryConfig", 12)
		if invMod and invMod:IsA("ModuleScript") and screenGui.Parent then
			local ok, cfg = pcall(require, invMod)
			if ok then
				populateShopFromConfig(cfg)
				return
			end
		end
		if screenGui.Parent then
			shopEmptyLabel.Text = "Catálogo da loja ainda não carregado."
			shopEmptyLabel.Visible = true
		end
	end)
end

-- ============================================================================
-- 8. COORDENAÇÃO DE MENUS, CÂMERA, CURSOR E BLOQUEIO DE GAMEPLAY
-- ============================================================================
local function syncShinobiHudVisibility(menuName: string)
	local hud = playerGui:FindFirstChild("ShinobiHUD")
	if hud and hud:IsA("ScreenGui") then
		hud.Enabled = (menuName == "" or menuName == "Pause" or menuName == "Inventory")
	end
end

local function setGameplayInputBlocked(blocked: boolean)
	if blocked and not isBlockingBound then
		isBlockingBound = true
		ContextActionService:BindActionAtPriority(
			BLOCK_ACTION_NAME,
			function()
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value + 500,
			table.unpack(BLOCKED_INPUTS)
		)
	elseif not blocked and isBlockingBound then
		isBlockingBound = false
		ContextActionService:UnbindAction(BLOCK_ACTION_NAME)
	end
end

local function restoreGameplayCamera()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Custom
	local char = localPlayer.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum then
		camera.CameraSubject = hum
	end
end

local function setActiveMenu(nextMenu: string)
	local normalized = if VALID_MENUS[nextMenu] then nextMenu else "MainMenu"
	if normalized == "Settings" and (activeMenu == "Pause" or activeMenu == "MainMenu") then
		settingsReturnMenu = activeMenu
	elseif normalized == "MainMenu" then
		settingsReturnMenu = "MainMenu"
	end

	activeMenu = normalized
	local isOpen = (activeMenu ~= "")

	local panoramic = isPanoramicMenu(activeMenu)
	if wasPanoramicActive and not panoramic then
		restoreGameplayCamera()
	end
	wasPanoramicActive = panoramic

	localPlayer:SetAttribute("ActiveMenu", activeMenu)
	localPlayer:SetAttribute("IsMenuOpen", isOpen)

	mainMenuPanel.Visible = (activeMenu == "MainMenu")
	shopPanel.Visible = (activeMenu == "Shop")
	settingsPanel.Visible = (activeMenu == "Settings")
	pausePanel.Visible = (activeMenu == "Pause")

	local showBackdrop = (activeMenu == "MainMenu" or activeMenu == "Shop" or activeMenu == "Settings" or activeMenu == "Pause")
	backdrop.Visible = isOpen or debugOpen
	backdrop.BackgroundTransparency = if activeMenu == "Customization" then 1 elseif activeMenu == "MainMenu" then 0.55 elseif showBackdrop then 0.35 elseif isOpen then 0.78 else 0.72

	if isOpen or debugOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end

	setGameplayInputBlocked(isOpen)
	syncShinobiHudVisibility(activeMenu)
end

local function setDebugPanelOpen(openState: boolean)
	if openState and not isDebugAuthorized() then
		openState = false
	end
	debugOpen = openState
	debugPanel.Visible = openState
	if openState then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
	local isOpen = (activeMenu ~= "")
	backdrop.Visible = isOpen or debugOpen
end

-- Conexões de eventos do Coordenador e Botões
table.insert(connections, openMenuEvent.Event:Connect(function(targetMenu: any)
	if typeof(targetMenu) == "string" then
		setActiveMenu(targetMenu)
	end
end))

table.insert(connections, playBtn.Activated:Connect(function()
	openMenuEvent:Fire("")
end))
table.insert(connections, customizeBtn.Activated:Connect(function()
	openMenuEvent:Fire("Customization")
end))
table.insert(connections, shopBtn.Activated:Connect(function()
	openMenuEvent:Fire("Shop")
end))
table.insert(connections, settingsBtn.Activated:Connect(function()
	settingsReturnMenu = "MainMenu"
	setSettingsTab("Geral")
	openMenuEvent:Fire("Settings")
end))

table.insert(connections, shopBackBtn.Activated:Connect(function()
	openMenuEvent:Fire("MainMenu")
end))
table.insert(connections, settingsBackBtn.Activated:Connect(function()
	openMenuEvent:Fire(settingsReturnMenu)
end))

table.insert(connections, resumeBtn.Activated:Connect(function()
	openMenuEvent:Fire("")
end))
table.insert(connections, tpPlazaBtn.Activated:Connect(function()
	if qolRemote then
		qolRemote:FireServer("TeleportPlaza")
	end
	openMenuEvent:Fire("")
end))
table.insert(connections, tpArenaBtn.Activated:Connect(function()
	if qolRemote then
		qolRemote:FireServer("TeleportArena")
	end
	openMenuEvent:Fire("")
end))
table.insert(connections, pauseSettingsBtn.Activated:Connect(function()
	settingsReturnMenu = "Pause"
	setSettingsTab("Geral")
	openMenuEvent:Fire("Settings")
end))
table.insert(connections, backToMainBtn.Activated:Connect(function()
	setDebugPanelOpen(false)
	settingsReturnMenu = "MainMenu"
	openMenuEvent:Fire("MainMenu")
end))

table.insert(connections, pauseDebugBtn.Activated:Connect(function()
	if isDebugAuthorized() then
		setDebugPanelOpen(not debugOpen)
	end
end))
table.insert(connections, dbgCloseBtn.Activated:Connect(function()
	setDebugPanelOpen(false)
end))

table.insert(connections, dbgRefillBtn.Activated:Connect(function()
	if isDebugAuthorized() and debugRemote then
		debugRemote:FireServer("RefillAll")
		showNotice("Vida, Chakra e Stamina preenchidos!", COLORS.Success)
	end
end))
table.insert(connections, dbgResetDummiesBtn.Activated:Connect(function()
	if isDebugAuthorized() and debugRemote then
		debugRemote:FireServer("ResetDummies")
		showNotice("Dummies resetados!", COLORS.ChakraCyan)
	end
end))
table.insert(connections, dbgDayNightBtn.Activated:Connect(function()
	if isDebugAuthorized() and debugRemote then
		debugRemote:FireServer("ToggleDayNight")
		showNotice("Horário Dia / Noite alternado!", COLORS.Gold)
	end
end))

local resetProfileConfirmUntil = 0
table.insert(connections, dbgResetProfileBtn.Activated:Connect(function()
	if not (isDebugAuthorized() and debugRemote) then
		return
	end
	local now = os.clock()
	if now > resetProfileConfirmUntil then
		resetProfileConfirmUntil = now + 4.0
		dbgResetProfileBtn.Text = "Confirmar: Zerar Save?"
		showNotice("Clique novamente em até 4s para zerar seu perfil!", COLORS.Danger)
		task.delay(4.0, function()
			if os.clock() >= resetProfileConfirmUntil then
				dbgResetProfileBtn.Text = "Zerar Meu Perfil (Nv. 1)"
			end
		end)
		return
	end
	resetProfileConfirmUntil = 0
	dbgResetProfileBtn.Text = "Zerar Meu Perfil (Nv. 1)"
	debugRemote:FireServer("ResetPlayerProfile")
	showNotice("Perfil zerado para Nível 1 e salvo no DataStore!", COLORS.Success)
end))

table.insert(connections, localPlayer:GetAttributeChangedSignal("IsDebugAuthorized"):Connect(function()
	local authorized = isDebugAuthorized()
	pauseDebugBtn.Visible = authorized
	if not authorized and debugOpen then
		setDebugPanelOpen(false)
	end
end))

-- Caso ShinobiHUD seja criado após MainMenuUI, sincroniza imediatamente
table.insert(connections, playerGui.ChildAdded:Connect(function(child)
	if child.Name == "ShinobiHUD" then
		syncShinobiHudVisibility(activeMenu)
	end
end))

-- Teclas de atalho [P] (Pausa) e [F8] (Debug restrito)
table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.P and not gameProcessed then
		if activeMenu == "" then
			openMenuEvent:Fire("Pause")
		elseif activeMenu == "Pause" then
			openMenuEvent:Fire("")
		end
	elseif input.KeyCode == Enum.KeyCode.F8 then
		if isDebugAuthorized() then
			setDebugPanelOpen(not debugOpen)
		end
	end
end))

-- RenderStepped: câmera panorâmica de Konoha + garantia do cursor livre enquanto menu aberto
table.insert(connections, RunService.RenderStepped:Connect(function(dt: number)
	if activeMenu ~= "" or debugOpen then
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		if not UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = true
		end
	end

	if isPanoramicMenu(activeMenu) then
		local camera = workspace.CurrentCamera
		if camera then
			if camera.CameraType ~= Enum.CameraType.Scriptable then
				camera.CameraType = Enum.CameraType.Scriptable
			end
			cameraOrbitTime += dt * 0.14
			local swayX = math.sin(cameraOrbitTime) * 7.5
			local swayY = math.cos(cameraOrbitTime * 0.7) * 1.4
			local camPos = Vector3.new(26 + swayX, 22 + swayY, 34)
			local lookTarget = Vector3.new(-4, 13, -72)
			camera.CFrame = CFrame.lookAt(camPos, lookTarget)
		end
	end
end))

-- Responsividade de UIScale individual por painel
local function updatePanelScales()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local vp = camera.ViewportSize
	if vp.X <= 0 or vp.Y <= 0 then
		return
	end
	local scaleVal = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.72, 1.35)
	for _, sc in panelScales do
		sc.Scale = scaleVal
	end
end

local function bindCameraViewport()
	if cameraViewportConn then
		cameraViewportConn:Disconnect()
		cameraViewportConn = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		cameraViewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updatePanelScales)
		updatePanelScales()
	end
end

table.insert(connections, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCameraViewport))
bindCameraViewport()

-- Conexão assíncrona dos RemoteEvents
task.spawn(function()
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotesFolder or not screenGui.Parent then
		return
	end

	local function watchRemote(name: string, onFound: (RemoteEvent) -> ())
		task.spawn(function()
			local r = remotesFolder:FindFirstChild(name) or remotesFolder:WaitForChild(name, 15)
			if r and r:IsA("RemoteEvent") and screenGui.Parent then
				onFound(r)
			end
		end)
	end

	watchRemote("ShopAction", function(remote)
		shopRemote = remote
		table.insert(connections, remote.OnClientEvent:Connect(function(action: any, payload: any)
			if action == "Notice" then
				local msg = if typeof(payload) == "string" then payload elseif typeof(payload) == "table" and payload.Message then tostring(payload.Message) else ""
				if msg ~= "" then
					showNotice(msg, COLORS.Gold)
				end
			elseif typeof(action) == "table" and action.Message then
				showNotice(tostring(action.Message), COLORS.Gold)
			end
		end))
	end)

	watchRemote("QoLAction", function(remote)
		qolRemote = remote
	end)

	watchRemote("DebugAction", function(remote)
		debugRemote = remote
	end)
end)

loadInventoryConfigAsync()

-- Inicia no Menu Inicial!
setActiveMenu("MainMenu")

-- Limpeza completa ao destruir ScreenGui
screenGui.Destroying:Connect(function()
	setGameplayInputBlocked(false)
	if wasPanoramicActive then
		restoreGameplayCamera()
	end
	if toastTween then
		toastTween:Cancel()
		toastTween = nil
	end
	if cameraViewportConn then
		cameraViewportConn:Disconnect()
		cameraViewportConn = nil
	end
	for _, conn in dynamicShopConnections do
		conn:Disconnect()
	end
	table.clear(dynamicShopConnections)
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
end)
