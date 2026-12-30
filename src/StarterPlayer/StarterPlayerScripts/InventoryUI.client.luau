--!strict
-- InventoryUI.client.luau
-- Interface shinobi de Inventário In-Game (PC-only, centralizada 680x460, UIScale individual).
-- Abre/fecha via OpenMenuEvent ("Inventory") ou tecla [I] (apenas durante gameplay).
-- Comunica exclusivamente via ReplicatedStorage/Remotes/InventoryAction e lê Shared/InventoryConfig.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

-- Limpa instâncias anteriores antes de recriar
for _, child in playerGui:GetChildren() do
	if child.Name == "InventoryUI" then
		child:Destroy()
	end
end

-- Paleta shinobi consistente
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
	Success = Color3.fromRGB(64, 214, 136),
	Danger = Color3.fromRGB(235, 82, 96),
	DangerBg = Color3.fromRGB(58, 24, 32),
}

export type SlotDef = {
	Key: string,
	Label: string,
	Aliases: { string },
}

local EQUIP_SLOTS: { SlotDef } = {
	{ Key = "Head", Label = "CABEÇA", Aliases = { "head", "cabeca", "cabeça" } },
	{ Key = "Torso", Label = "TRONCO", Aliases = { "torso", "tronco", "chest", "body" } },
	{ Key = "Legs", Label = "PERNA", Aliases = { "legs", "leg", "perna", "pernas", "pants" } },
	{ Key = "Feet", Label = "PÉS / SAPATO", Aliases = { "feet", "foot", "pes", "pés", "sapato", "shoes", "boots" } },
	{ Key = "Weapon", Label = "ARMA", Aliases = { "weapon", "arma", "melee" } },
	{ Key = "Throwable", Label = "ARREMESSÁVEIS", Aliases = { "throwable", "throwables", "arremessavel", "arremessável", "arremessaveis", "arremessáveis" } },
}

local ITEM_ICON_IDS: { [string]: string } = {
	EstiloFolha = "rbxassetid://104368165352388",
	ShurikenPadrao = "rbxassetid://125766887500453",
	KatanaKenjutsu = "rbxassetid://99581581432653",
	KunaiTreino = "rbxassetid://96929301708727",
	SandaliaNinja = "rbxassetid://108608310896532",
	MantoNuvemVermelha = "rbxassetid://118763447405361",
}

local function formatStatsSummary(statsBonus: { [string]: number }?): string
	if typeof(statsBonus) ~= "table" then
		return ""
	end
	local short: { [string]: string } = {
		Vitalidade = "VIT",
		Taijutsu = "TAI",
		Ninjutsu = "NIN",
		Chakra = "CHK",
		Agilidade = "AGI",
	}
	local parts: { string } = {}
	for k, v in statsBonus do
		if typeof(v) == "number" and v ~= 0 then
			table.insert(parts, string.format("+%d %s", v, short[k] or k))
		end
	end
	table.sort(parts)
	return table.concat(parts, "  •  ")
end

type ItemEntry = {
	Id: string,
	Name: string,
	Description: string,
	Slot: string,
	Category: string,
	IsConsumable: boolean,
}

local FALLBACK_CONSUMABLES: { ItemEntry } = {
	{
		Id = "ChakraPill",
		Name = "Pílula de Chakra",
		Description = "Restaura Chakra rapidamente em combate.",
		Slot = "",
		Category = "Consumível",
		IsConsumable = true,
	},
	{
		Id = "StaminaPill",
		Name = "Pílula de Stamina",
		Description = "Recupera Stamina para Shunshin e Taijutsu.",
		Slot = "",
		Category = "Consumível",
		IsConsumable = true,
	},
	{
		Id = "IchirakuRamen",
		Name = "Ramen Ichiraku",
		Description = "Recupera Vida e energia shinobi.",
		Slot = "",
		Category = "Consumível",
		IsConsumable = true,
	},
}

-- Estado
local catalogById: { [string]: ItemEntry } = {}
local catalogEquipables: { ItemEntry } = {}
local catalogConsumables: { ItemEntry } = {}
local ownedSet: { [string]: boolean } = {}
local equippedBySlot: { [string]: string } = {}
local consumableCounts: { [string]: number } = {}
local requirementsById: { [string]: { [string]: any } } = {}
local g1Config: any = nil

local activeTab: string = "Equipables"
local isOpen: boolean = false
local inventoryRemote: RemoteEvent? = nil

-- Conexões e Tweens
local globalConnections: { RBXScriptConnection } = {}
local dynamicConnections: { RBXScriptConnection } = {}
local statusConnections: { RBXScriptConnection } = {}
local activeCameraConn: RBXScriptConnection? = nil
local panelTween: Tween? = nil
local noticeToken: number = 0
local sendInventoryAction: (action: string, arg1: any?, arg2: any?) -> ()

local function fireOpenMenu(targetMenu: string)
	local evt = localPlayer:FindFirstChild("OpenMenuEvent")
	if evt and evt:IsA("BindableEvent") then
		evt:Fire(targetMenu)
	else
		localPlayer:SetAttribute("ActiveMenu", targetMenu)
		localPlayer:SetAttribute("IsMenuOpen", targetMenu ~= "")
	end
end

local function normalizeSlotKey(rawSlot: any): string
	if typeof(rawSlot) ~= "string" then
		return ""
	end
	local lower = string.lower(rawSlot)
	for _, slotDef in EQUIP_SLOTS do
		for _, alias in slotDef.Aliases do
			if lower == alias then
				return slotDef.Key
			end
		end
	end
	return rawSlot
end

local function getSlotLabel(slotKey: string): string
	local norm = normalizeSlotKey(slotKey)
	for _, slotDef in EQUIP_SLOTS do
		if slotDef.Key == norm then
			return slotDef.Label
		end
	end
	return if slotKey ~= "" then slotKey else "Equipável"
end

-- Helpers UI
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

-- ScreenGui principal
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "InventoryUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
screenGui.DisplayOrder = 25
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

-- Painel centralizado (780x480) com UIScale individual
local panel = Instance.new("Frame")
panel.Name = "InventoryPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(780, 480)
panel.BackgroundColor3 = COLORS.PanelBg
panel.BackgroundTransparency = 0.08
panel.BorderSizePixel = 0
panel.Visible = false
panel.ClipsDescendants = true
panel.Parent = screenGui

local panelScale = Instance.new("UIScale")
panelScale.Scale = 1
panelScale.Parent = panel

addCorner(panel, 12)
addStroke(panel, COLORS.Stroke, 0.72, 1.3)
addGradient(panel, COLORS.PanelBgTop, COLORS.PanelBgBottom, 125)

-- Cabeçalho
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 50)
header.BackgroundTransparency = 1
header.Parent = panel

local headerAccent = Instance.new("Frame")
headerAccent.AnchorPoint = Vector2.new(0, 0.5)
headerAccent.Position = UDim2.new(0, 18, 0.5, 0)
headerAccent.Size = UDim2.fromOffset(5, 20)
headerAccent.BackgroundColor3 = COLORS.Gold
headerAccent.BorderSizePixel = 0
headerAccent.Parent = header
addCorner(headerAccent, 3)

local headerTitle = Instance.new("TextLabel")
headerTitle.Position = UDim2.fromOffset(32, 0)
headerTitle.Size = UDim2.new(1, -160, 1, 0)
headerTitle.BackgroundTransparency = 1
headerTitle.Font = Enum.Font.GothamBold
headerTitle.Text = "INVENTÁRIO SHINOBI"
headerTitle.TextSize = 15
headerTitle.TextColor3 = COLORS.TextPrimary
headerTitle.TextXAlignment = Enum.TextXAlignment.Left
headerTitle.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseButton"
closeBtn.AnchorPoint = Vector2.new(1, 0.5)
closeBtn.Position = UDim2.new(1, -16, 0.5, 0)
closeBtn.Size = UDim2.fromOffset(108, 30)
closeBtn.BackgroundColor3 = COLORS.ButtonBg
closeBtn.BorderSizePixel = 0
closeBtn.AutoButtonColor = false
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "Fechar [I]"
closeBtn.TextSize = 12
closeBtn.TextColor3 = COLORS.TextPrimary
closeBtn.Parent = header
addCorner(closeBtn, 7)
local closeStroke = addStroke(closeBtn, COLORS.ChakraCyan, 0.45, 1)

local headerDiv = Instance.new("Frame")
headerDiv.AnchorPoint = Vector2.new(0, 1)
headerDiv.Position = UDim2.new(0, 16, 1, 0)
headerDiv.Size = UDim2.new(1, -32, 0, 1)
headerDiv.BackgroundColor3 = COLORS.Divider
headerDiv.BackgroundTransparency = 0.85
headerDiv.BorderSizePixel = 0
headerDiv.Parent = header

-- Barra de Abas (Equipáveis | Consumíveis | Loadout)
local tabBar = Instance.new("Frame")
tabBar.Position = UDim2.fromOffset(16, 58)
tabBar.Size = UDim2.new(1, -32, 0, 36)
tabBar.BackgroundColor3 = COLORS.CardBg
tabBar.BackgroundTransparency = 0.25
tabBar.BorderSizePixel = 0
tabBar.Parent = panel
addCorner(tabBar, 8)
addStroke(tabBar, COLORS.Stroke, 0.88, 1)

local tabPad = Instance.new("UIPadding")
tabPad.PaddingLeft = UDim.new(0, 4)
tabPad.PaddingRight = UDim.new(0, 4)
tabPad.PaddingTop = UDim.new(0, 4)
tabPad.PaddingBottom = UDim.new(0, 4)
tabPad.Parent = tabBar

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 6)
tabLayout.Parent = tabBar

local function createTabBtn(text: string): (TextButton, UIStroke)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1 / 4, -4, 1, 0)
	btn.BackgroundColor3 = COLORS.ButtonBg
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.GothamBold
	btn.Text = text
	btn.TextSize = 12
	btn.TextColor3 = COLORS.TextMuted
	btn.Parent = tabBar
	addCorner(btn, 6)
	local st = addStroke(btn, COLORS.ChakraCyan, 1, 1)
	return btn, st
end

local equipTabBtn, equipTabStroke = createTabBtn("EQUIPÁVEIS")
local consTabBtn, consTabStroke = createTabBtn("CONSUMÍVEIS")
local loadoutTabBtn, loadoutTabStroke = createTabBtn("LOADOUT")
local statusTabBtn, statusTabStroke = createTabBtn("STATUS")

-- Banner de aviso interno do inventário
local noticeBar = Instance.new("TextLabel")
noticeBar.Name = "NoticeBar"
noticeBar.AnchorPoint = Vector2.new(0.5, 1)
noticeBar.Position = UDim2.new(0.5, 0, 1, -10)
noticeBar.Size = UDim2.new(1, -32, 0, 22)
noticeBar.BackgroundTransparency = 1
noticeBar.Font = Enum.Font.GothamBold
noticeBar.Text = ""
noticeBar.TextSize = 12
noticeBar.TextColor3 = COLORS.Gold
noticeBar.Visible = false
noticeBar.Parent = panel

-- Página de Equipáveis (6 slots + lista de itens possuídos)
local equipPage = Instance.new("Frame")
equipPage.Name = "EquipablesPage"
equipPage.Position = UDim2.fromOffset(16, 102)
equipPage.Size = UDim2.new(1, -32, 1, -134)
equipPage.BackgroundTransparency = 1
equipPage.Parent = panel

-- Coluna esquerda: Preview 3D de Corpo Inteiro + 6 Caixinhas de Slots Equipados ao lado
local slotsCol = Instance.new("Frame")
slotsCol.Name = "SlotsColumn"
slotsCol.Size = UDim2.new(0.56, -6, 1, 0)
slotsCol.BackgroundColor3 = COLORS.CardBg
slotsCol.BackgroundTransparency = 0.28
slotsCol.BorderSizePixel = 0
slotsCol.Parent = equipPage
addCorner(slotsCol, 9)
addStroke(slotsCol, COLORS.Stroke, 0.86, 1)

local slotsTitle = Instance.new("TextLabel")
slotsTitle.Position = UDim2.fromOffset(10, 8)
slotsTitle.Size = UDim2.new(1, -20, 0, 18)
slotsTitle.BackgroundTransparency = 1
slotsTitle.Font = Enum.Font.GothamBold
slotsTitle.Text = "PERSONAGEM & EQUIPAMENTOS (6 SLOTS)"
slotsTitle.TextSize = 11
slotsTitle.TextColor3 = COLORS.Gold
slotsTitle.TextXAlignment = Enum.TextXAlignment.Left
slotsTitle.Parent = slotsCol

local slotsLeftCol = Instance.new("Frame")
slotsLeftCol.Name = "LeftEquipBoxes"
slotsLeftCol.Position = UDim2.fromOffset(8, 32)
slotsLeftCol.Size = UDim2.new(0, 96, 1, -40)
slotsLeftCol.BackgroundTransparency = 1
slotsLeftCol.Parent = slotsCol
local slotsLeftLayout = Instance.new("UIListLayout")
slotsLeftLayout.FillDirection = Enum.FillDirection.Vertical
slotsLeftLayout.SortOrder = Enum.SortOrder.LayoutOrder
slotsLeftLayout.Padding = UDim.new(0, 8)
slotsLeftLayout.Parent = slotsLeftCol

local slotsRightCol = Instance.new("Frame")
slotsRightCol.Name = "RightEquipBoxes"
slotsRightCol.AnchorPoint = Vector2.new(1, 0)
slotsRightCol.Position = UDim2.new(1, -8, 0, 32)
slotsRightCol.Size = UDim2.new(0, 96, 1, -40)
slotsRightCol.BackgroundTransparency = 1
slotsRightCol.Parent = slotsCol
local slotsRightLayout = Instance.new("UIListLayout")
slotsRightLayout.FillDirection = Enum.FillDirection.Vertical
slotsRightLayout.SortOrder = Enum.SortOrder.LayoutOrder
slotsRightLayout.Padding = UDim.new(0, 8)
slotsRightLayout.Parent = slotsRightCol

-- Preview 3D de corpo inteiro no centro entre as caixinhas
local previewFrame = Instance.new("Frame")
previewFrame.Name = "CharacterPreviewFrame"
previewFrame.Position = UDim2.fromOffset(110, 32)
previewFrame.Size = UDim2.new(1, -220, 1, -40)
previewFrame.BackgroundColor3 = COLORS.PanelBgBottom
previewFrame.BackgroundTransparency = 0.12
previewFrame.BorderSizePixel = 0
previewFrame.ClipsDescendants = true
previewFrame.Parent = slotsCol
addCorner(previewFrame, 8)
addStroke(previewFrame, COLORS.Gold, 0.55, 1)

local previewViewport = Instance.new("ViewportFrame")
previewViewport.Name = "PreviewViewport"
previewViewport.Size = UDim2.new(1, 0, 1, -28)
previewViewport.BackgroundTransparency = 1
previewViewport.Ambient = Color3.fromRGB(168, 174, 190)
previewViewport.LightColor = Color3.fromRGB(255, 248, 236)
previewViewport.LightDirection = Vector3.new(-0.6, -1, -0.8)
previewViewport.Parent = previewFrame

local previewWorld = Instance.new("WorldModel")
previewWorld.Name = "PreviewWorld"
previewWorld.Parent = previewViewport

local previewCamera = Instance.new("Camera")
previewCamera.FieldOfView = 36
previewCamera.Parent = previewViewport
previewViewport.CurrentCamera = previewCamera

local previewRotLeft = Instance.new("TextButton")
previewRotLeft.AnchorPoint = Vector2.new(0, 1)
previewRotLeft.Position = UDim2.new(0, 8, 1, -4)
previewRotLeft.Size = UDim2.fromOffset(36, 22)
previewRotLeft.BackgroundColor3 = COLORS.TrackBg
previewRotLeft.BorderSizePixel = 0
previewRotLeft.Font = Enum.Font.GothamBold
previewRotLeft.Text = "◀"
previewRotLeft.TextSize = 11
previewRotLeft.TextColor3 = COLORS.Gold
previewRotLeft.Parent = previewFrame
addCorner(previewRotLeft, 5)

local previewRotRight = Instance.new("TextButton")
previewRotRight.AnchorPoint = Vector2.new(1, 1)
previewRotRight.Position = UDim2.new(1, -8, 1, -4)
previewRotRight.Size = UDim2.fromOffset(36, 22)
previewRotRight.BackgroundColor3 = COLORS.TrackBg
previewRotRight.BorderSizePixel = 0
previewRotRight.Font = Enum.Font.GothamBold
previewRotRight.Text = "▶"
previewRotRight.TextSize = 11
previewRotRight.TextColor3 = COLORS.Gold
previewRotRight.Parent = previewFrame
addCorner(previewRotRight, 5)

local previewHint = Instance.new("TextLabel")
previewHint.AnchorPoint = Vector2.new(0.5, 1)
previewHint.Position = UDim2.new(0.5, 0, 1, -4)
previewHint.Size = UDim2.new(1, -92, 0, 22)
previewHint.BackgroundTransparency = 1
previewHint.Font = Enum.Font.GothamMedium
previewHint.Text = "Girar 360°"
previewHint.TextSize = 10
previewHint.TextColor3 = COLORS.TextDim
previewHint.Parent = previewFrame

local previewYaw = math.rad(180)
local previewClone: Model? = nil

local function updatePreviewCamera()
	if not previewClone or not previewClone.Parent then
		return
	end
	previewClone:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, previewYaw, 0))
	local cf, size = previewClone:GetBoundingBox()
	local maxDim = math.max(size.Y, size.X * 1.15, 4.5)
	local dist = maxDim * 1.52
	local center = cf.Position
	previewCamera.CFrame = CFrame.lookAt(center + Vector3.new(0, 0.15, dist), center)
end

local function refreshCharacterPreview()
	if previewClone then
		previewClone:Destroy()
		previewClone = nil
	end
	local char = localPlayer.Character
	if not char or not char.Parent then
		return
	end
	local prevArchivable = char.Archivable
	char.Archivable = true
	local ok, cloned = pcall(function()
		return char:Clone()
	end)
	char.Archivable = prevArchivable
	if not ok or not cloned or not cloned:IsA("Model") then
		return
	end
	for _, desc in cloned:GetDescendants() do
		if desc:IsA("BaseScript")
			or desc:IsA("Sound")
			or desc:IsA("ForceField")
			or desc:IsA("BillboardGui")
			or desc:IsA("Highlight")
		then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = true
		end
	end
	local hum = cloned:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	cloned.Parent = previewWorld
	previewClone = cloned
	updatePreviewCamera()
end

table.insert(globalConnections, previewRotLeft.Activated:Connect(function()
	previewYaw -= math.rad(35)
	updatePreviewCamera()
end))

table.insert(globalConnections, previewRotRight.Activated:Connect(function()
	previewYaw += math.rad(35)
	updatePreviewCamera()
end))

-- Coluna direita: Lista de Equipáveis Possuídos
local ownedCol = Instance.new("Frame")
ownedCol.Name = "OwnedColumn"
ownedCol.AnchorPoint = Vector2.new(1, 0)
ownedCol.Position = UDim2.fromScale(1, 0)
ownedCol.Size = UDim2.new(0.44, -6, 1, 0)
ownedCol.BackgroundColor3 = COLORS.CardBg
ownedCol.BackgroundTransparency = 0.28
ownedCol.BorderSizePixel = 0
ownedCol.Parent = equipPage
addCorner(ownedCol, 9)
addStroke(ownedCol, COLORS.Stroke, 0.86, 1)

local ownedTitle = Instance.new("TextLabel")
ownedTitle.Position = UDim2.fromOffset(12, 8)
ownedTitle.Size = UDim2.new(1, -24, 0, 18)
ownedTitle.BackgroundTransparency = 1
ownedTitle.Font = Enum.Font.GothamBold
ownedTitle.Text = "ITENS POSSUÍDOS"
ownedTitle.TextSize = 11
ownedTitle.TextColor3 = COLORS.ChakraCyan
ownedTitle.TextXAlignment = Enum.TextXAlignment.Left
ownedTitle.Parent = ownedCol

local ownedScroll = Instance.new("ScrollingFrame")
ownedScroll.Position = UDim2.fromOffset(8, 30)
ownedScroll.Size = UDim2.new(1, -16, 1, -36)
ownedScroll.BackgroundTransparency = 1
ownedScroll.BorderSizePixel = 0
ownedScroll.ScrollBarThickness = 4
ownedScroll.ScrollBarImageColor3 = COLORS.ChakraCyan
ownedScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
ownedScroll.CanvasSize = UDim2.fromOffset(0, 0)
ownedScroll.Parent = ownedCol

local ownedListLayout = Instance.new("UIListLayout")
ownedListLayout.FillDirection = Enum.FillDirection.Vertical
ownedListLayout.SortOrder = Enum.SortOrder.LayoutOrder
ownedListLayout.Padding = UDim.new(0, 8)
ownedListLayout.Parent = ownedScroll

-- Página de Consumíveis
local consPage = Instance.new("ScrollingFrame")
consPage.Name = "ConsumablesPage"
consPage.Position = UDim2.fromOffset(16, 102)
consPage.Size = UDim2.new(1, -32, 1, -134)
consPage.BackgroundTransparency = 1
consPage.BorderSizePixel = 0
consPage.ScrollBarThickness = 4
consPage.ScrollBarImageColor3 = COLORS.Success
consPage.AutomaticCanvasSize = Enum.AutomaticSize.Y
consPage.CanvasSize = UDim2.fromOffset(0, 0)
consPage.Visible = false
consPage.Parent = panel

local consLayout = Instance.new("UIListLayout")
consLayout.FillDirection = Enum.FillDirection.Vertical
consLayout.SortOrder = Enum.SortOrder.LayoutOrder
consLayout.Padding = UDim.new(0, 8)
consLayout.Parent = consPage

-- Página de Loadout (3 Cards de Afinidade/Linhagem + Hotbar 4-0 + Grimório de Jutsus)
local loadoutPage = Instance.new("Frame")
loadoutPage.Name = "LoadoutPage"
loadoutPage.Position = UDim2.fromOffset(16, 102)
loadoutPage.Size = UDim2.new(1, -32, 1, -134)
loadoutPage.BackgroundTransparency = 1
loadoutPage.Visible = false
loadoutPage.Parent = panel

-- Seção 1: 3 Cards de Progressão Shinobi (1º Elemento | 2º Elemento | Linhagem)
local loadoutConfigCard = Instance.new("Frame")
loadoutConfigCard.Name = "ConfigCard"
loadoutConfigCard.Size = UDim2.new(1, 0, 0, 128)
loadoutConfigCard.BackgroundColor3 = COLORS.CardBg
loadoutConfigCard.BackgroundTransparency = 0.22
loadoutConfigCard.BorderSizePixel = 0
loadoutConfigCard.Parent = loadoutPage
addCorner(loadoutConfigCard, 10)
addStroke(loadoutConfigCard, COLORS.Stroke, 0.84, 1)

local loadoutConfigTitle = Instance.new("TextLabel")
loadoutConfigTitle.Position = UDim2.fromOffset(14, 8)
loadoutConfigTitle.Size = UDim2.new(1, -178, 0, 18)
loadoutConfigTitle.BackgroundTransparency = 1
loadoutConfigTitle.Font = Enum.Font.GothamBlack
loadoutConfigTitle.Text = "AFINIDADE ELEMENTAL & LINHAGEM SHINOBI"
loadoutConfigTitle.TextSize = 11
loadoutConfigTitle.TextColor3 = COLORS.Gold
loadoutConfigTitle.TextXAlignment = Enum.TextXAlignment.Left
loadoutConfigTitle.Parent = loadoutConfigCard

local applyLoadoutBtn = Instance.new("TextButton")
applyLoadoutBtn.Name = "ApplyLoadoutButton"
applyLoadoutBtn.AnchorPoint = Vector2.new(1, 0)
applyLoadoutBtn.Position = UDim2.new(1, -10, 0, 6)
applyLoadoutBtn.Size = UDim2.fromOffset(148, 22)
applyLoadoutBtn.BackgroundColor3 = Color3.fromRGB(24, 48, 56)
applyLoadoutBtn.BorderSizePixel = 0
applyLoadoutBtn.AutoButtonColor = false
applyLoadoutBtn.Font = Enum.Font.GothamBold
applyLoadoutBtn.Text = "Aplicar Loadout"
applyLoadoutBtn.TextSize = 10
applyLoadoutBtn.TextColor3 = COLORS.ChakraCyan
applyLoadoutBtn.Visible = false
applyLoadoutBtn.Parent = loadoutConfigCard
addCorner(applyLoadoutBtn, 6)
local applyLoadoutStroke = addStroke(applyLoadoutBtn, COLORS.ChakraCyan, 0.35, 1)

local affinityCardsRow = Instance.new("Frame")
affinityCardsRow.Name = "AffinityCardsRow"
affinityCardsRow.Position = UDim2.fromOffset(10, 32)
affinityCardsRow.Size = UDim2.new(1, -20, 0, 88)
affinityCardsRow.BackgroundTransparency = 1
affinityCardsRow.Parent = loadoutConfigCard

local affinityCardsLayout = Instance.new("UIListLayout")
affinityCardsLayout.FillDirection = Enum.FillDirection.Horizontal
affinityCardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
affinityCardsLayout.Padding = UDim.new(0, 8)
affinityCardsLayout.Parent = affinityCardsRow

-- Seção 2: Hotbar (4-0) & Grimório de Jutsus Desbloqueados
local loadoutPoolCard = Instance.new("Frame")
loadoutPoolCard.Name = "PoolCard"
loadoutPoolCard.Position = UDim2.fromOffset(0, 136)
loadoutPoolCard.Size = UDim2.new(1, 0, 1, -136)
loadoutPoolCard.BackgroundColor3 = COLORS.CardBg
loadoutPoolCard.BackgroundTransparency = 0.22
loadoutPoolCard.BorderSizePixel = 0
loadoutPoolCard.Parent = loadoutPage
addCorner(loadoutPoolCard, 10)
addStroke(loadoutPoolCard, COLORS.Stroke, 0.84, 1)

local poolHeaderTitle = Instance.new("TextLabel")
poolHeaderTitle.Position = UDim2.fromOffset(14, 8)
poolHeaderTitle.Size = UDim2.new(0.55, -14, 0, 18)
poolHeaderTitle.BackgroundTransparency = 1
poolHeaderTitle.Font = Enum.Font.GothamBlack
poolHeaderTitle.Text = "GRIMÓRIO DE JUTSUS & BARRA (4–0)"
poolHeaderTitle.TextSize = 11
poolHeaderTitle.TextColor3 = COLORS.ChakraCyan
poolHeaderTitle.TextXAlignment = Enum.TextXAlignment.Left
poolHeaderTitle.Parent = loadoutPoolCard

local poolHeaderHint = Instance.new("TextLabel")
poolHeaderHint.AnchorPoint = Vector2.new(1, 0)
poolHeaderHint.Position = UDim2.new(1, -14, 0, 8)
poolHeaderHint.Size = UDim2.new(0.45, -14, 0, 18)
poolHeaderHint.BackgroundTransparency = 1
poolHeaderHint.Font = Enum.Font.GothamMedium
poolHeaderHint.Text = "Slots ativos: 4–0"
poolHeaderHint.TextSize = 10
poolHeaderHint.TextColor3 = COLORS.TextMuted
poolHeaderHint.TextXAlignment = Enum.TextXAlignment.Right
poolHeaderHint.TextTruncate = Enum.TextTruncate.AtEnd
poolHeaderHint.Parent = loadoutPoolCard

local hotbarStrip = Instance.new("Frame")
hotbarStrip.Name = "HotbarStrip"
hotbarStrip.Position = UDim2.fromOffset(10, 30)
hotbarStrip.Size = UDim2.new(1, -20, 0, 34)
hotbarStrip.BackgroundTransparency = 1
hotbarStrip.Parent = loadoutPoolCard

local hotbarStripLayout = Instance.new("UIListLayout")
hotbarStripLayout.FillDirection = Enum.FillDirection.Horizontal
hotbarStripLayout.SortOrder = Enum.SortOrder.LayoutOrder
hotbarStripLayout.Padding = UDim.new(0, 6)
hotbarStripLayout.Parent = hotbarStrip

local poolScroll = Instance.new("ScrollingFrame")
poolScroll.Name = "PoolScroll"
poolScroll.Position = UDim2.fromOffset(10, 72)
poolScroll.Size = UDim2.new(1, -20, 1, -80)
poolScroll.BackgroundTransparency = 1
poolScroll.BorderSizePixel = 0
poolScroll.ScrollBarThickness = 4
poolScroll.ScrollBarImageColor3 = COLORS.ChakraCyan
poolScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
poolScroll.CanvasSize = UDim2.fromOffset(0, 0)
poolScroll.Parent = loadoutPoolCard

local poolScrollLayout = Instance.new("UIListLayout")
poolScrollLayout.FillDirection = Enum.FillDirection.Vertical
poolScrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
poolScrollLayout.Padding = UDim.new(0, 8)
poolScrollLayout.Parent = poolScroll

-- Página de Status / Ficha Shinobi (2 Colunas: Ficha & Maestria | Atributos & Progressão)
local statusPage = Instance.new("Frame")
statusPage.Name = "StatusPage"
statusPage.Position = UDim2.fromOffset(16, 102)
statusPage.Size = UDim2.new(1, -32, 1, -134)
statusPage.BackgroundTransparency = 1
statusPage.Visible = false
statusPage.Parent = panel

local statusLeftCol = Instance.new("Frame")
statusLeftCol.Name = "StatusLeftCol"
statusLeftCol.Size = UDim2.new(0.45, -6, 1, 0)
statusLeftCol.BackgroundColor3 = COLORS.CardBg
statusLeftCol.BackgroundTransparency = 0.22
statusLeftCol.BorderSizePixel = 0
statusLeftCol.Parent = statusPage
addCorner(statusLeftCol, 10)
addStroke(statusLeftCol, COLORS.Stroke, 0.84, 1)

local statusLeftScroll = Instance.new("ScrollingFrame")
statusLeftScroll.Name = "LeftScroll"
statusLeftScroll.Position = UDim2.fromOffset(10, 10)
statusLeftScroll.Size = UDim2.new(1, -20, 1, -20)
statusLeftScroll.BackgroundTransparency = 1
statusLeftScroll.BorderSizePixel = 0
statusLeftScroll.ScrollBarThickness = 3
statusLeftScroll.ScrollBarImageColor3 = COLORS.Gold
statusLeftScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
statusLeftScroll.CanvasSize = UDim2.fromOffset(0, 0)
statusLeftScroll.Parent = statusLeftCol

local statusLeftLayout = Instance.new("UIListLayout")
statusLeftLayout.FillDirection = Enum.FillDirection.Vertical
statusLeftLayout.SortOrder = Enum.SortOrder.LayoutOrder
statusLeftLayout.Padding = UDim.new(0, 8)
statusLeftLayout.Parent = statusLeftScroll

local statusRightCol = Instance.new("Frame")
statusRightCol.Name = "StatusRightCol"
statusRightCol.Position = UDim2.new(0.45, 6, 0, 0)
statusRightCol.Size = UDim2.new(0.55, -6, 1, 0)
statusRightCol.BackgroundColor3 = COLORS.CardBg
statusRightCol.BackgroundTransparency = 0.22
statusRightCol.BorderSizePixel = 0
statusRightCol.Parent = statusPage
addCorner(statusRightCol, 10)
addStroke(statusRightCol, COLORS.Stroke, 0.84, 1)

local statusScroll = Instance.new("ScrollingFrame")
statusScroll.Name = "RightScroll"
statusScroll.Position = UDim2.fromOffset(10, 10)
statusScroll.Size = UDim2.new(1, -20, 1, -20)
statusScroll.BackgroundTransparency = 1
statusScroll.BorderSizePixel = 0
statusScroll.ScrollBarThickness = 4
statusScroll.ScrollBarImageColor3 = COLORS.ChakraCyan
statusScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
statusScroll.CanvasSize = UDim2.fromOffset(0, 0)
statusScroll.Parent = statusRightCol

local statusLayout = Instance.new("UIListLayout")
statusLayout.FillDirection = Enum.FillDirection.Vertical
statusLayout.SortOrder = Enum.SortOrder.LayoutOrder
statusLayout.Padding = UDim.new(0, 7)
statusLayout.Parent = statusScroll

local STAT_META: { { id: string, desc: string, color: Color3 } } = {
	{ id = "Ninjutsu", desc = "Amplifica o dano dos seus Jutsus elementais", color = COLORS.ChakraCyan },
	{ id = "Taijutsu", desc = "Aumenta dano de combos físicos e ataque pesado", color = COLORS.Success },
	{ id = "Chakra", desc = "Eleva o Chakra máximo e a velocidade de carga", color = Color3.fromRGB(64, 152, 255) },
	{ id = "Agilidade", desc = "Melhora velocidade, fôlego e Stamina máxima", color = COLORS.Gold },
	{ id = "Vitalidade", desc = "Aumenta HP máximo e resistência em combate", color = Color3.fromRGB(240, 96, 108) },
}

local MASTERY_LABELS: { [string]: { name: string, color: Color3 } } = {
	TaijutsuLight = { name = "Taijutsu Leve", color = COLORS.Success },
	TaijutsuHeavy = { name = "Taijutsu Pesado", color = COLORS.Gold },
	Shuriken = { name = "Arremesso (Shuriken)", color = COLORS.ChakraCyan },
	Katon = { name = "Katon (Fogo)", color = Color3.fromRGB(255, 96, 56) },
	Suiton = { name = "Suiton (Água)", color = Color3.fromRGB(56, 178, 255) },
	Raiton = { name = "Raiton (Raio)", color = Color3.fromRGB(255, 214, 68) },
	Futon = { name = "Futon (Vento)", color = Color3.fromRGB(110, 232, 168) },
	Doton = { name = "Doton (Terra)", color = Color3.fromRGB(196, 146, 86) },
}

local function renderStatusPage()
	for _, conn in statusConnections do
		conn:Disconnect()
	end
	table.clear(statusConnections)

	for _, container in { statusLeftScroll, statusScroll } do
		for _, child in container:GetChildren() do
			if not child:IsA("UIListLayout") then
				child:Destroy()
			end
		end
	end

	local level = tonumber(localPlayer:GetAttribute("Level")) or 1
	local xp = tonumber(localPlayer:GetAttribute("XP")) or 0
	local nextXp = 100 + math.max(0, level - 1) * 75
	local xpAlpha = math.clamp(xp / math.max(1, nextXp), 0, 1)
	local ryo = tonumber(localPlayer:GetAttribute("Ryo")) or 0
	local rank = tostring(localPlayer:GetAttribute("ShinobiRank") or localPlayer:GetAttribute("Rank") or "Estudante")
	local className = tostring(localPlayer:GetAttribute("StarterClass") or "Nenhuma")
	local points = tonumber(localPlayer:GetAttribute("StatPoints")) or 0

	local maxHp = 100
	local char = localPlayer.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum then
		maxHp = math.floor(hum.MaxHealth + 0.5)
	end
	local maxChakra = math.floor((tonumber(localPlayer:GetAttribute("MaxChakra")) or 100) + 0.5)
	local maxStamina = math.floor((tonumber(localPlayer:GetAttribute("MaxStamina")) or 100) + 0.5)

	local unlockedElements: { string } = {}
	local rawUnlockedJson = localPlayer:GetAttribute("UnlockedElementsJson")
	if typeof(rawUnlockedJson) == "string" and rawUnlockedJson ~= "" then
		local okDec, decoded = pcall(HttpService.JSONDecode, HttpService, rawUnlockedJson)
		if okDec and typeof(decoded) == "table" then
			for _, elemId in decoded do
				if typeof(elemId) == "string" and elemId ~= "" and elemId ~= "Nenhum" then
					table.insert(unlockedElements, elemId)
				end
			end
		end
	end

	local elemSummary = if #unlockedElements > 0 then table.concat(unlockedElements, ", ") else "Nenhum"

	-- ========================================================================
	-- COLUNA ESQUERDA: FICHA DO SHINOBI + COMBATE + MAESTRIA
	-- ========================================================================
	local profileBanner = Instance.new("Frame")
	profileBanner.Size = UDim2.new(1, -2, 0, 96)
	profileBanner.BackgroundColor3 = COLORS.TrackBg
	profileBanner.BackgroundTransparency = 0.12
	profileBanner.BorderSizePixel = 0
	profileBanner.LayoutOrder = 1
	profileBanner.Parent = statusLeftScroll
	addCorner(profileBanner, 8)
	addStroke(profileBanner, COLORS.Gold, 0.58, 1)

	local avatarImg = Instance.new("ImageLabel")
	avatarImg.Position = UDim2.fromOffset(10, 10)
	avatarImg.Size = UDim2.fromOffset(50, 50)
	avatarImg.BackgroundColor3 = COLORS.CardBg
	avatarImg.BorderSizePixel = 0
	avatarImg.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", localPlayer.UserId)
	avatarImg.Parent = profileBanner
	addCorner(avatarImg, 8)
	addStroke(avatarImg, COLORS.Gold, 0.35, 1)

	local playerNameLbl = Instance.new("TextLabel")
	playerNameLbl.Position = UDim2.fromOffset(70, 10)
	playerNameLbl.Size = UDim2.new(1, -80, 0, 18)
	playerNameLbl.BackgroundTransparency = 1
	playerNameLbl.Font = Enum.Font.GothamBlack
	playerNameLbl.Text = localPlayer.DisplayName
	playerNameLbl.TextSize = 14
	playerNameLbl.TextColor3 = COLORS.TextPrimary
	playerNameLbl.TextXAlignment = Enum.TextXAlignment.Left
	playerNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	playerNameLbl.Parent = profileBanner

	local rankLine = Instance.new("TextLabel")
	rankLine.Position = UDim2.fromOffset(70, 29)
	rankLine.Size = UDim2.new(1, -80, 0, 16)
	rankLine.BackgroundTransparency = 1
	rankLine.Font = Enum.Font.GothamBold
	rankLine.Text = string.format("Nv. %d / 300  •  %s  •  ¥ %d", level, rank, ryo)
	rankLine.TextSize = 11
	rankLine.TextColor3 = COLORS.Gold
	rankLine.TextXAlignment = Enum.TextXAlignment.Left
	rankLine.TextTruncate = Enum.TextTruncate.AtEnd
	rankLine.Parent = profileBanner

	local subInfo = Instance.new("TextLabel")
	subInfo.Position = UDim2.fromOffset(70, 46)
	subInfo.Size = UDim2.new(1, -80, 0, 14)
	subInfo.BackgroundTransparency = 1
	subInfo.Font = Enum.Font.GothamMedium
	subInfo.Text = string.format("Classe: %s  •  Elem.: %s", className, elemSummary)
	subInfo.TextSize = 10
	subInfo.TextColor3 = COLORS.TextMuted
	subInfo.TextXAlignment = Enum.TextXAlignment.Left
	subInfo.TextTruncate = Enum.TextTruncate.AtEnd
	subInfo.Parent = profileBanner

	-- Barra de XP
	local xpTrack = Instance.new("Frame")
	xpTrack.Position = UDim2.fromOffset(10, 70)
	xpTrack.Size = UDim2.new(1, -20, 0, 16)
	xpTrack.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
	xpTrack.BorderSizePixel = 0
	xpTrack.Parent = profileBanner
	addCorner(xpTrack, 5)
	addStroke(xpTrack, COLORS.ChakraCyan, 0.7, 1)

	local xpFill = Instance.new("Frame")
	xpFill.Size = UDim2.new(xpAlpha, 0, 1, 0)
	xpFill.BackgroundColor3 = COLORS.ChakraCyan
	xpFill.BackgroundTransparency = 0.25
	xpFill.BorderSizePixel = 0
	xpFill.Parent = xpTrack
	addCorner(xpFill, 5)

	local xpText = Instance.new("TextLabel")
	xpText.Size = UDim2.fromScale(1, 1)
	xpText.BackgroundTransparency = 1
	xpText.Font = Enum.Font.GothamBold
	xpText.Text = string.format("XP  %d / %d  (%d%%)", xp, nextXp, math.floor(xpAlpha * 100))
	xpText.TextSize = 10
	xpText.TextColor3 = COLORS.TextPrimary
	xpText.Parent = xpTrack

	-- Resumo de Recursos Derivados (HP / Chakra / Stamina)
	local vitalsGrid = Instance.new("Frame")
	vitalsGrid.Size = UDim2.new(1, -2, 0, 48)
	vitalsGrid.BackgroundTransparency = 1
	vitalsGrid.LayoutOrder = 2
	vitalsGrid.Parent = statusLeftScroll

	local vitalsLayout = Instance.new("UIListLayout")
	vitalsLayout.FillDirection = Enum.FillDirection.Horizontal
	vitalsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	vitalsLayout.Padding = UDim.new(0, 6)
	vitalsLayout.Parent = vitalsGrid

	local vitalDefs = {
		{ label = "HP MÁX", val = tostring(maxHp), color = COLORS.Success },
		{ label = "CHAKRA", val = tostring(maxChakra), color = COLORS.ChakraCyan },
		{ label = "STAMINA", val = tostring(maxStamina), color = COLORS.Gold },
	}
	for idx, vDef in ipairs(vitalDefs) do
		local tile = Instance.new("Frame")
		tile.Size = UDim2.new(1 / 3, -4, 1, 0)
		tile.LayoutOrder = idx
		tile.BackgroundColor3 = COLORS.TrackBg
		tile.BackgroundTransparency = 0.16
		tile.BorderSizePixel = 0
		tile.Parent = vitalsGrid
		addCorner(tile, 7)
		addStroke(tile, vDef.color, 0.55, 1)

		local tLbl = Instance.new("TextLabel")
		tLbl.Position = UDim2.fromOffset(0, 5)
		tLbl.Size = UDim2.new(1, 0, 0, 14)
		tLbl.BackgroundTransparency = 1
		tLbl.Font = Enum.Font.GothamBold
		tLbl.Text = vDef.label
		tLbl.TextSize = 9
		tLbl.TextColor3 = vDef.color
		tLbl.Parent = tile

		local vLbl = Instance.new("TextLabel")
		vLbl.Position = UDim2.fromOffset(0, 20)
		vLbl.Size = UDim2.new(1, 0, 0, 22)
		vLbl.BackgroundTransparency = 1
		vLbl.Font = Enum.Font.GothamBlack
		vLbl.Text = vDef.val
		vLbl.TextSize = 15
		vLbl.TextColor3 = COLORS.TextPrimary
		vLbl.Parent = tile
	end

	-- Maestria de Combate (somente base + elementos realmente desbloqueados)
	local masteryTitle = Instance.new("TextLabel")
	masteryTitle.Size = UDim2.new(1, -2, 0, 18)
	masteryTitle.BackgroundTransparency = 1
	masteryTitle.Font = Enum.Font.GothamBlack
	masteryTitle.Text = "MAESTRIA DE COMBATE"
	masteryTitle.TextSize = 10
	masteryTitle.TextColor3 = COLORS.ChakraCyan
	masteryTitle.TextXAlignment = Enum.TextXAlignment.Left
	masteryTitle.LayoutOrder = 3
	masteryTitle.Parent = statusLeftScroll

	local skillsToShow: { string } = { "TaijutsuLight", "TaijutsuHeavy", "Shuriken" }
	for _, elemId in ipairs(unlockedElements) do
		if MASTERY_LABELS[elemId] then
			table.insert(skillsToShow, elemId)
		end
	end

	local thresholds = if g1Config then g1Config.MasteryThresholds else { 0, 100, 300, 600, 1000 }
	for idx, skillName in ipairs(skillsToShow) do
		local meta = MASTERY_LABELS[skillName] or { name = skillName, color = COLORS.ChakraCyan }
		local mastery = tonumber(localPlayer:GetAttribute("Mastery_" .. skillName)) or 0
		local mLevel = 0
		local nextThresh = thresholds[#thresholds] or 1000
		local prevThresh = 0
		for tIdx, threshold in ipairs(thresholds) do
			if mastery >= threshold then
				mLevel = tIdx - 1
				prevThresh = threshold
				nextThresh = thresholds[tIdx + 1] or threshold
			else
				nextThresh = threshold
				break
			end
		end
		local span = math.max(1, nextThresh - prevThresh)
		local mAlpha = if nextThresh <= prevThresh then 1 else math.clamp((mastery - prevThresh) / span, 0, 1)

		local mCard = Instance.new("Frame")
		mCard.Size = UDim2.new(1, -2, 0, 38)
		mCard.BackgroundColor3 = COLORS.TrackBg
		mCard.BackgroundTransparency = 0.2
		mCard.BorderSizePixel = 0
		mCard.LayoutOrder = 3 + idx
		mCard.Parent = statusLeftScroll
		addCorner(mCard, 7)
		addStroke(mCard, meta.color, 0.72, 1)

		local mName = Instance.new("TextLabel")
		mName.Position = UDim2.fromOffset(10, 4)
		mName.Size = UDim2.new(0.65, -10, 0, 16)
		mName.BackgroundTransparency = 1
		mName.Font = Enum.Font.GothamBold
		mName.Text = meta.name
		mName.TextSize = 11
		mName.TextColor3 = COLORS.TextPrimary
		mName.TextXAlignment = Enum.TextXAlignment.Left
		mName.Parent = mCard

		local mStat = Instance.new("TextLabel")
		mStat.AnchorPoint = Vector2.new(1, 0)
		mStat.Position = UDim2.new(1, -10, 0, 4)
		mStat.Size = UDim2.new(0.35, 0, 0, 16)
		mStat.BackgroundTransparency = 1
		mStat.Font = Enum.Font.GothamBold
		mStat.Text = string.format("Nv. %d • %d XP", mLevel, mastery)
		mStat.TextSize = 10
		mStat.TextColor3 = meta.color
		mStat.TextXAlignment = Enum.TextXAlignment.Right
		mStat.Parent = mCard

		local mTrack = Instance.new("Frame")
		mTrack.Position = UDim2.fromOffset(10, 25)
		mTrack.Size = UDim2.new(1, -20, 0, 6)
		mTrack.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
		mTrack.BorderSizePixel = 0
		mTrack.Parent = mCard
		addCorner(mTrack, 3)

		local mFill = Instance.new("Frame")
		mFill.Size = UDim2.new(mAlpha, 0, 1, 0)
		mFill.BackgroundColor3 = meta.color
		mFill.BorderSizePixel = 0
		mFill.Parent = mTrack
		addCorner(mFill, 3)
	end

	-- ========================================================================
	-- COLUNA DIREITA: ATRIBUTOS SHINOBI & MARCOS DE PROGRESSÃO
	-- ========================================================================
	local attrHeader = Instance.new("Frame")
	attrHeader.Size = UDim2.new(1, -2, 0, 30)
	attrHeader.BackgroundTransparency = 1
	attrHeader.LayoutOrder = 1
	attrHeader.Parent = statusScroll

	local attrTitle = Instance.new("TextLabel")
	attrTitle.Size = UDim2.new(0.5, 0, 1, 0)
	attrTitle.BackgroundTransparency = 1
	attrTitle.Font = Enum.Font.GothamBlack
	attrTitle.Text = "ATRIBUTOS SHINOBI"
	attrTitle.TextSize = 11
	attrTitle.TextColor3 = COLORS.Gold
	attrTitle.TextXAlignment = Enum.TextXAlignment.Left
	attrTitle.Parent = attrHeader

	local pointsPill = Instance.new("TextLabel")
	pointsPill.AnchorPoint = Vector2.new(1, 0.5)
	pointsPill.Position = UDim2.new(1, -92, 0.5, 0)
	pointsPill.Size = UDim2.fromOffset(108, 24)
	pointsPill.BackgroundColor3 = if points > 0 then Color3.fromRGB(54, 42, 18) else COLORS.TrackBg
	pointsPill.BorderSizePixel = 0
	pointsPill.Font = Enum.Font.GothamBlack
	pointsPill.Text = string.format("PONTOS: %d", points)
	pointsPill.TextSize = 11
	pointsPill.TextColor3 = if points > 0 then COLORS.Gold else COLORS.TextMuted
	pointsPill.Parent = attrHeader
	addCorner(pointsPill, 6)
	addStroke(pointsPill, if points > 0 then COLORS.Gold else COLORS.Stroke, if points > 0 then 0.2 else 0.8, 1)

	local reset = Instance.new("TextButton")
	reset.AnchorPoint = Vector2.new(1, 0.5)
	reset.Position = UDim2.new(1, 0, 0.5, 0)
	reset.Size = UDim2.fromOffset(84, 24)
	reset.BackgroundColor3 = COLORS.DangerBg
	reset.BorderSizePixel = 0
	reset.AutoButtonColor = false
	reset.Font = Enum.Font.GothamBold
	reset.Text = "Resetar"
	reset.TextSize = 10
	reset.TextColor3 = COLORS.Danger
	reset.Parent = attrHeader
	addCorner(reset, 6)
	addStroke(reset, COLORS.Danger, 0.45, 1)
	table.insert(statusConnections, reset.Activated:Connect(function()
		sendInventoryAction("ResetStats")
	end))

	for idx, statMeta in ipairs(STAT_META) do
		local statName = statMeta.id
		local attrName = if statName == "Chakra" then "ChakraAttribute" else statName
		local value = tonumber(localPlayer:GetAttribute(attrName)) or 5
		local equipBonus = tonumber(localPlayer:GetAttribute("EquipmentBonus" .. statName)) or 0

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -2, 0, 52)
		row.BackgroundColor3 = COLORS.TrackBg
		row.BackgroundTransparency = 0.14
		row.BorderSizePixel = 0
		row.LayoutOrder = 1 + idx
		row.Parent = statusScroll
		addCorner(row, 8)
		addStroke(row, statMeta.color, 0.68, 1)

		local accent = Instance.new("Frame")
		accent.Position = UDim2.fromOffset(6, 7)
		accent.Size = UDim2.new(0, 4, 1, -14)
		accent.BackgroundColor3 = statMeta.color
		accent.BorderSizePixel = 0
		accent.Parent = row
		addCorner(accent, 2)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.fromOffset(18, 7)
		nameLbl.Size = UDim2.new(1, -140, 0, 18)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBlack
		nameLbl.Text = if equipBonus > 0
			then string.format("%s   %d  (+%d equip)", statName, value, equipBonus)
			else string.format("%s   %d", statName, value)
		nameLbl.TextSize = 13
		nameLbl.TextColor3 = COLORS.TextPrimary
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.Parent = row

		local descLbl = Instance.new("TextLabel")
		descLbl.Position = UDim2.fromOffset(18, 27)
		descLbl.Size = UDim2.new(1, -140, 0, 16)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = Enum.Font.GothamMedium
		descLbl.Text = statMeta.desc
		descLbl.TextSize = 10
		descLbl.TextColor3 = COLORS.TextMuted
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextTruncate = Enum.TextTruncate.AtEnd
		descLbl.Parent = row

		local plus = Instance.new("TextButton")
		plus.AnchorPoint = Vector2.new(1, 0.5)
		plus.Position = UDim2.new(1, -10, 0.5, 0)
		plus.Size = UDim2.fromOffset(82, 30)
		plus.BackgroundColor3 = if points > 0 then statMeta.color:Lerp(COLORS.TrackBg, 0.72) else Color3.fromRGB(20, 24, 34)
		plus.BorderSizePixel = 0
		plus.AutoButtonColor = false
		plus.Font = Enum.Font.GothamBold
		plus.Text = "+1 Ponto"
		plus.TextSize = 11
		plus.TextColor3 = if points > 0 then COLORS.TextPrimary else COLORS.TextDim
		plus.Active = points > 0
		plus.Parent = row
		addCorner(plus, 7)
		addStroke(plus, if points > 0 then statMeta.color else COLORS.Stroke, if points > 0 then 0.25 else 0.85, 1)

		table.insert(statusConnections, plus.Activated:Connect(function()
			if points > 0 then
				sendInventoryAction("AllocateStat", statName)
			end
		end))
	end

	if level >= 5 and className == "Nenhuma" then
		local classTitle = Instance.new("TextLabel")
		classTitle.Size = UDim2.new(1, -2, 0, 20)
		classTitle.BackgroundTransparency = 1
		classTitle.Font = Enum.Font.GothamBlack
		classTitle.Text = "ESCOLHA SUA ESPECIALIZAÇÃO • GENIN (NV. 5+)"
		classTitle.TextSize = 10
		classTitle.TextColor3 = COLORS.Gold
		classTitle.TextXAlignment = Enum.TextXAlignment.Left
		classTitle.LayoutOrder = 20
		classTitle.Parent = statusScroll

		local classOrder = if g1Config then g1Config.ClassOrder else { "Taijutsu", "Ninjutsu", "Armamento" }
		for idx, classId in ipairs(classOrder) do
			local classCfg = if g1Config then g1Config.Classes[classId] else nil
			if classCfg then
				local btn = Instance.new("TextButton")
				btn.Size = UDim2.new(1, -2, 0, 44)
				btn.BackgroundColor3 = Color3.fromRGB(24, 48, 56)
				btn.BorderSizePixel = 0
				btn.AutoButtonColor = false
				btn.Font = Enum.Font.GothamBold
				btn.Text = classCfg.Name .. "\n" .. classCfg.Passive
				btn.TextSize = 11
				btn.TextColor3 = COLORS.ChakraCyan
				btn.LayoutOrder = 20 + idx
				btn.Parent = statusScroll
				addCorner(btn, 7)
				addStroke(btn, COLORS.ChakraCyan, 0.35, 1)
				table.insert(statusConnections, btn.Activated:Connect(function()
					sendInventoryAction("ChooseStarterClass", classId)
				end))
			end
		end
	end

	if level >= 15 and #unlockedElements == 0 then
		local affinityTitle = Instance.new("TextLabel")
		affinityTitle.Size = UDim2.new(1, -2, 0, 20)
		affinityTitle.BackgroundTransparency = 1
		affinityTitle.Font = Enum.Font.GothamBlack
		affinityTitle.Text = "EXAME DE AFINIDADE ELEMENTAL (1º ELEMENTO • NV. 15+)"
		affinityTitle.TextSize = 10
		affinityTitle.TextColor3 = COLORS.Gold
		affinityTitle.TextXAlignment = Enum.TextXAlignment.Left
		affinityTitle.LayoutOrder = 30
		affinityTitle.Parent = statusScroll

		local elementNames = if g1Config then g1Config.ElementOrder else { "Katon", "Suiton", "Raiton", "Futon", "Doton" }
		for idx, elementId in ipairs(elementNames) do
			local btn = Instance.new("TextButton")
			btn.Size = UDim2.new(1, -2, 0, 34)
			btn.BackgroundColor3 = Color3.fromRGB(24, 48, 56)
			btn.BorderSizePixel = 0
			btn.AutoButtonColor = false
			btn.Font = Enum.Font.GothamBold
			btn.Text = "Desbloquear " .. elementId
			btn.TextSize = 11
			btn.TextColor3 = COLORS.ChakraCyan
			btn.LayoutOrder = 30 + idx
			btn.Parent = statusScroll
			addCorner(btn, 6)
			addStroke(btn, COLORS.ChakraCyan, 0.4, 1)
			table.insert(statusConnections, btn.Activated:Connect(function()
				sendInventoryAction("UnlockElement", elementId)
			end))
		end
	end
end

-- ============================================================================
-- PARSING DO CATÁLOGO E SINCRONIZAÇÃO DE ESTADO
-- ============================================================================
local function registerItem(raw: any, forceConsumable: boolean?)
	if typeof(raw) ~= "table" then
		return
	end
	local id = tostring(raw.Id or raw.id or raw.Name or "")
	if id == "" then
		return
	end
	local rawType = string.lower(tostring(raw.Type or raw.Category or raw.Kind or ""))
	local isCons = if forceConsumable ~= nil
		then forceConsumable
		else (raw.IsConsumable == true or rawType == "consumable" or rawType == "consumivel" or rawType == "consumível")

	local slot = normalizeSlotKey(raw.Slot or raw.EquipSlot or "")
	local entry: ItemEntry = {
		Id = id,
		Name = tostring(raw.Name or raw.DisplayName or id),
		Description = tostring(raw.Description or raw.Desc or ""),
		Slot = slot,
		Category = tostring(raw.Category or (if isCons then "Consumível" else getSlotLabel(slot))),
		IsConsumable = isCons,
	}
	catalogById[id] = entry
	if isCons then
		table.insert(catalogConsumables, entry)
	else
		table.insert(catalogEquipables, entry)
	end
end

local function loadInventoryCatalog(cfg: any)
	table.clear(catalogById)
	table.clear(catalogEquipables)
	table.clear(catalogConsumables)

	if typeof(cfg) == "table" then
		local lists = {
			{ tbl = cfg.Equipables or cfg.Items or cfg.Equipment, cons = nil :: boolean? },
			{ tbl = cfg.Consumables, cons = true :: boolean? },
			{ tbl = cfg.ShopItems, cons = nil :: boolean? },
		}
		local seen: { [string]: boolean } = {}
		for _, source in lists do
			if typeof(source.tbl) == "table" then
				for _, item in source.tbl do
					if typeof(item) == "table" then
						local id = tostring(item.Id or item.id or "")
						if id ~= "" and not seen[id] then
							seen[id] = true
							registerItem(item, source.cons)
						end
					end
				end
			end
		end
	end

	if #catalogConsumables == 0 then
		for _, fb in FALLBACK_CONSUMABLES do
			catalogById[fb.Id] = fb
			table.insert(catalogConsumables, fb)
		end
	end
end

loadInventoryCatalog(nil)

local function showNotice(msg: string, color: Color3?)
	if msg == "" then
		return
	end
	noticeToken += 1
	local myToken = noticeToken
	noticeBar.Text = msg
	noticeBar.TextColor3 = color or COLORS.Gold
	noticeBar.Visible = true
	task.delay(2.8, function()
		if noticeToken == myToken and screenGui.Parent then
			noticeBar.Visible = false
		end
	end)
end

local function clearDynamicUi()
	for _, conn in dynamicConnections do
		conn:Disconnect()
	end
	table.clear(dynamicConnections)

	for _, container in { slotsLeftCol, slotsRightCol, ownedScroll, consPage } do
		for _, child in container:GetChildren() do
			if not child:IsA("UIListLayout") then
				child:Destroy()
			end
		end
	end
end

sendInventoryAction = function(action: string, arg1: any?, arg2: any?)
	if not inventoryRemote then
		showNotice("Conectando ao sistema de inventário...", COLORS.Danger)
		return
	end
	if arg2 ~= nil then
		inventoryRemote:FireServer(action, arg1, arg2)
	else
		inventoryRemote:FireServer(action, arg1)
	end
end

local function renderInventoryLists()
	clearDynamicUi()

	-- 1. Renderiza os 6 slots equipáveis em caixinhas ao lado do Preview 3D (3 à esquerda, 3 à direita)
	for idx, slotDef in EQUIP_SLOTS do
		local equippedId = equippedBySlot[slotDef.Key]
		local equippedItem = if equippedId then catalogById[equippedId] else nil
		local targetParent = if idx <= 3 then slotsLeftCol else slotsRightCol

		local box = Instance.new("Frame")
		box.Name = "EquipBox_" .. slotDef.Key
		box.Size = UDim2.new(1, 0, 0, 94)
		box.BackgroundColor3 = COLORS.TrackBg
		box.BackgroundTransparency = 0.10
		box.BorderSizePixel = 0
		box.LayoutOrder = idx
		box.Parent = targetParent
		addCorner(box, 8)
		addStroke(box, if equippedId then COLORS.ChakraCyan else COLORS.Stroke, if equippedId then 0.25 else 0.82, 1.2)

		local slotLbl = Instance.new("TextLabel")
		slotLbl.Position = UDim2.fromOffset(6, 5)
		slotLbl.Size = UDim2.new(1, -26, 0, 14)
		slotLbl.BackgroundTransparency = 1
		slotLbl.Font = Enum.Font.GothamBold
		slotLbl.Text = slotDef.Label
		slotLbl.TextSize = 9
		slotLbl.TextColor3 = COLORS.Gold
		slotLbl.TextXAlignment = Enum.TextXAlignment.Left
		slotLbl.TextTruncate = Enum.TextTruncate.AtEnd
		slotLbl.Parent = box

		local badge = Instance.new("Frame")
		badge.AnchorPoint = Vector2.new(0.5, 0)
		badge.Position = UDim2.new(0.5, 0, 0, 21)
		badge.Size = UDim2.fromOffset(36, 36)
		badge.BackgroundColor3 = if equippedId then Color3.fromRGB(20, 38, 48) else COLORS.PanelBgBottom
		badge.BorderSizePixel = 0
		badge.ClipsDescendants = true
		badge.Parent = box
		addCorner(badge, 7)
		addStroke(badge, if equippedId then COLORS.Gold else COLORS.Stroke, if equippedId then 0.30 else 0.85, 1.1)

		local iconId = if equippedItem then ITEM_ICON_IDS[equippedItem.Id] else nil
		if iconId then
			local ico = Instance.new("ImageLabel")
			ico.Size = UDim2.fromScale(1, 1)
			ico.BackgroundTransparency = 1
			ico.Image = iconId
			ico.ScaleType = Enum.ScaleType.Fit
			ico.Parent = badge
		else
			local badgeTxt = Instance.new("TextLabel")
			badgeTxt.Size = UDim2.fromScale(1, 1)
			badgeTxt.BackgroundTransparency = 1
			badgeTxt.Font = Enum.Font.GothamBlack
			badgeTxt.Text = if equippedItem then string.upper(string.sub(equippedItem.Name, 1, 2)) else "—"
			badgeTxt.TextSize = 12
			badgeTxt.TextColor3 = if equippedId then COLORS.ChakraCyan else COLORS.TextDim
			badgeTxt.Parent = badge
		end

		local itemLbl = Instance.new("TextLabel")
		itemLbl.Position = UDim2.fromOffset(5, 58)
		itemLbl.Size = UDim2.new(1, -10, 0, 30)
		itemLbl.BackgroundTransparency = 1
		itemLbl.Font = Enum.Font.GothamMedium
		itemLbl.Text = if equippedItem then equippedItem.Name elseif equippedId then equippedId else "Vazio"
		itemLbl.TextSize = 10
		itemLbl.TextColor3 = if equippedId then COLORS.TextPrimary else COLORS.TextDim
		itemLbl.TextWrapped = true
		itemLbl.TextTruncate = Enum.TextTruncate.AtEnd
		itemLbl.Parent = box

		if equippedId and equippedId ~= "" then
			local unequipBtn = Instance.new("TextButton")
			unequipBtn.AnchorPoint = Vector2.new(1, 0)
			unequipBtn.Position = UDim2.new(1, -4, 0, 4)
			unequipBtn.Size = UDim2.fromOffset(18, 18)
			unequipBtn.BackgroundColor3 = COLORS.DangerBg
			unequipBtn.BorderSizePixel = 0
			unequipBtn.AutoButtonColor = false
			unequipBtn.Font = Enum.Font.GothamBold
			unequipBtn.Text = "×"
			unequipBtn.TextSize = 12
			unequipBtn.TextColor3 = COLORS.Danger
			unequipBtn.Parent = box
			addCorner(unequipBtn, 4)

			table.insert(dynamicConnections, unequipBtn.Activated:Connect(function()
				sendInventoryAction("Unequip", slotDef.Key)
			end))
		end
	end

	if isOpen then
		task.delay(0.15, refreshCharacterPreview)
	end

	-- 2. Renderiza itens equipáveis possuídos
	local ownedEquipList: { ItemEntry } = {}
	for itemId, hasItem in ownedSet do
		if hasItem then
			local entry = catalogById[itemId]
			if entry and not entry.IsConsumable then
				table.insert(ownedEquipList, entry)
			elseif not entry then
				table.insert(ownedEquipList, {
					Id = itemId,
					Name = itemId,
					Description = "Item equipável desbloqueado.",
					Slot = "",
					Category = "Equipável",
					IsConsumable = false,
				})
			end
		end
	end
	table.sort(ownedEquipList, function(a, b)
		return a.Name < b.Name
	end)

	if #ownedEquipList == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, -8, 0, 72)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.GothamMedium
		empty.Text = "Você ainda não possui equipáveis.\nAdquira novos itens na Loja ou explorando Konoha!"
		empty.TextSize = 12
		empty.TextColor3 = COLORS.TextDim
		empty.TextWrapped = true
		empty.Parent = ownedScroll
	else
		for idx, item in ownedEquipList do
			local slotKey = normalizeSlotKey(item.Slot)
			local isEquipped = (slotKey ~= "" and equippedBySlot[slotKey] == item.Id)
			local unmet = requirementsById[item.Id]
			local hasRequirements = typeof(unmet) == "table" and next(unmet) ~= nil
			if not isEquipped then
				for _, eqId in equippedBySlot do
					if eqId == item.Id then
						isEquipped = true
						break
					end
				end
			end

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -6, 0, 68)
			card.BackgroundColor3 = COLORS.TrackBg
			card.BackgroundTransparency = 0.10
			card.BorderSizePixel = 0
			card.LayoutOrder = idx
			card.Parent = ownedScroll
			addCorner(card, 8)
			addStroke(card, if isEquipped then COLORS.Success else COLORS.Gold, if isEquipped then 0.30 else 0.72, 1.1)

			-- Miniatura de ícone à esquerda do card do item
			local cardIconBox = Instance.new("Frame")
			cardIconBox.Position = UDim2.fromOffset(8, 12)
			cardIconBox.Size = UDim2.fromOffset(44, 44)
			cardIconBox.BackgroundColor3 = COLORS.PanelBgBottom
			cardIconBox.BorderSizePixel = 0
			cardIconBox.ClipsDescendants = true
			cardIconBox.Parent = card
			addCorner(cardIconBox, 7)
			addStroke(cardIconBox, if isEquipped then COLORS.Success else COLORS.ChakraCyan, 0.45, 1)

			local cardIconId = ITEM_ICON_IDS[item.Id]
			if cardIconId then
				local ci = Instance.new("ImageLabel")
				ci.Size = UDim2.fromScale(1, 1)
				ci.BackgroundTransparency = 1
				ci.Image = cardIconId
				ci.ScaleType = Enum.ScaleType.Fit
				ci.Parent = cardIconBox
			else
				local ct = Instance.new("TextLabel")
				ct.Size = UDim2.fromScale(1, 1)
				ct.BackgroundTransparency = 1
				ct.Font = Enum.Font.GothamBlack
				ct.Text = string.upper(string.sub(item.Name, 1, 2))
				ct.TextSize = 13
				ct.TextColor3 = COLORS.Gold
				ct.Parent = cardIconBox
			end

			local cfgItem = InventoryConfig.Equipables[item.Id]
			local bonusText = if cfgItem then formatStatsSummary(cfgItem.StatsBonus) else ""

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Position = UDim2.fromOffset(60, 7)
			nameLbl.Size = UDim2.new(1, -160, 0, 18)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = Enum.Font.GothamBold
			nameLbl.Text = if bonusText ~= "" then string.format("%s  (%s)", item.Name, bonusText) else item.Name
			nameLbl.TextSize = 12
			nameLbl.TextColor3 = COLORS.TextPrimary
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.Parent = card

			local subLbl = Instance.new("TextLabel")
			subLbl.Position = UDim2.fromOffset(60, 26)
			subLbl.Size = UDim2.new(1, -160, 0, 34)
			subLbl.BackgroundTransparency = 1
			subLbl.Font = Enum.Font.GothamMedium
			subLbl.Text = string.format("[%s] %s", getSlotLabel(slotKey), item.Description)
			subLbl.TextSize = 11
			subLbl.TextColor3 = COLORS.TextMuted
			if hasRequirements then
				local requirementParts: { string } = {}
				for key, value in unmet do
					if typeof(value) == "table" then
						table.insert(requirementParts, string.format("%s %d/%d", key, value.actual, value.required))
					end
				end
				subLbl.Text = subLbl.Text .. "\nRequer: " .. table.concat(requirementParts, ", ")
				subLbl.TextColor3 = COLORS.Danger
			end
			subLbl.TextXAlignment = Enum.TextXAlignment.Left
			subLbl.TextYAlignment = Enum.TextYAlignment.Top
			subLbl.TextWrapped = true
			subLbl.Parent = card

			local actionBtn = Instance.new("TextButton")
			actionBtn.AnchorPoint = Vector2.new(1, 0.5)
			actionBtn.Position = UDim2.new(1, -10, 0.5, 0)
			actionBtn.Size = UDim2.fromOffset(86, 30)
			actionBtn.BackgroundColor3 = if isEquipped then COLORS.DangerBg else Color3.fromRGB(24, 48, 56)
			actionBtn.BorderSizePixel = 0
			actionBtn.AutoButtonColor = false
			actionBtn.Font = Enum.Font.GothamBold
			actionBtn.Text = if isEquipped then "Desequipar" elseif hasRequirements then "Bloqueado" else "Equipar"
			actionBtn.TextSize = 11
			actionBtn.TextColor3 = if isEquipped then COLORS.Danger elseif hasRequirements then COLORS.Danger else COLORS.ChakraCyan
			actionBtn.Active = isEquipped or not hasRequirements
			actionBtn.Parent = card
			addCorner(actionBtn, 7)
			addStroke(actionBtn, if isEquipped then COLORS.Danger elseif hasRequirements then COLORS.Danger else COLORS.ChakraCyan, 0.4, 1)

			table.insert(dynamicConnections, actionBtn.Activated:Connect(function()
				if isEquipped then
					sendInventoryAction("Unequip", slotKey)
				elseif not hasRequirements then
					sendInventoryAction("Equip", item.Id)
				end
			end))
		end
	end

	-- 3. Renderiza aba de Consumíveis (com atribuição aos 2 slots rápidos [Z] e [X] da barra inferior)
	local consHint = Instance.new("TextLabel")
	consHint.Size = UDim2.new(1, -6, 0, 22)
	consHint.BackgroundTransparency = 1
	consHint.Font = Enum.Font.GothamMedium
	consHint.Text = "Atribua até 2 consumíveis aos atalhos [Z] e [X] no final da barra inferior. Compre mais no Ichiraku Ramen."
	consHint.TextSize = 11
	consHint.TextColor3 = COLORS.TextMuted
	consHint.TextXAlignment = Enum.TextXAlignment.Left
	consHint.LayoutOrder = 0
	consHint.Parent = consPage

	local quickSlot1 = localPlayer:GetAttribute("QuickConsumable1")
	local quickSlot2 = localPlayer:GetAttribute("QuickConsumable2")

	for idx, item in catalogConsumables do
		local qty = consumableCounts[item.Id] or 0
		local isInZ = (quickSlot1 == item.Id)
		local isInX = (quickSlot2 == item.Id)
		local cfgCons = InventoryConfig.Consumables[item.Id]
		local effectTag = if cfgCons and cfgCons.HpRestore
			then string.format("+%d HP", cfgCons.HpRestore)
			elseif cfgCons and cfgCons.ChakraRestore then string.format("+%d Chakra", cfgCons.ChakraRestore)
			elseif cfgCons and cfgCons.StaminaRestore then string.format("+%d Stamina", cfgCons.StaminaRestore)
			else ""
		local accentColor = if cfgCons and cfgCons.HpRestore
			then COLORS.Success
			elseif cfgCons and cfgCons.ChakraRestore then COLORS.ChakraCyan
			else COLORS.Gold

		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -6, 0, 68)
		card.BackgroundColor3 = COLORS.CardBg
		card.BackgroundTransparency = 0.14
		card.BorderSizePixel = 0
		card.LayoutOrder = idx
		card.Parent = consPage
		addCorner(card, 9)
		addStroke(card, if isInZ or isInX then accentColor else COLORS.Stroke, if isInZ or isInX then 0.35 else 0.85, 1)

		local qtyBadge = Instance.new("TextLabel")
		qtyBadge.AnchorPoint = Vector2.new(0, 0.5)
		qtyBadge.Position = UDim2.new(0, 12, 0.5, 0)
		qtyBadge.Size = UDim2.fromOffset(48, 38)
		qtyBadge.BackgroundColor3 = COLORS.TrackBg
		qtyBadge.BorderSizePixel = 0
		qtyBadge.Font = Enum.Font.GothamBlack
		qtyBadge.Text = string.format("x%d", qty)
		qtyBadge.TextSize = 14
		qtyBadge.TextColor3 = if qty > 0 then accentColor else COLORS.TextDim
		qtyBadge.Parent = card
		addCorner(qtyBadge, 7)
		addStroke(qtyBadge, accentColor, if qty > 0 then 0.35 else 0.85, 1)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.fromOffset(72, 10)
		nameLbl.Size = UDim2.new(1, -306, 0, 20)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.Text = if effectTag ~= "" then string.format("%s  (%s)", item.Name, effectTag) else item.Name
		nameLbl.TextSize = 13
		nameLbl.TextColor3 = COLORS.TextPrimary
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Parent = card

		local descLbl = Instance.new("TextLabel")
		descLbl.Position = UDim2.fromOffset(72, 31)
		descLbl.Size = UDim2.new(1, -306, 0, 26)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = Enum.Font.GothamMedium
		descLbl.Text = item.Description
		descLbl.TextSize = 11
		descLbl.TextColor3 = COLORS.TextMuted
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextWrapped = true
		descLbl.Parent = card

		local slotZBtn = Instance.new("TextButton")
		slotZBtn.AnchorPoint = Vector2.new(1, 0.5)
		slotZBtn.Position = UDim2.new(1, -162, 0.5, 0)
		slotZBtn.Size = UDim2.fromOffset(62, 32)
		slotZBtn.BackgroundColor3 = if isInZ then Color3.fromRGB(54, 42, 18) else COLORS.TrackBg
		slotZBtn.BorderSizePixel = 0
		slotZBtn.AutoButtonColor = false
		slotZBtn.Font = Enum.Font.GothamBold
		slotZBtn.Text = if isInZ then "Z ✓" else "Barra Z"
		slotZBtn.TextSize = 11
		slotZBtn.TextColor3 = if isInZ then COLORS.Gold else COLORS.TextMuted
		slotZBtn.Parent = card
		addCorner(slotZBtn, 7)
		addStroke(slotZBtn, if isInZ then COLORS.Gold else COLORS.Stroke, if isInZ then 0.2 else 0.8, 1)

		local slotXBtn = Instance.new("TextButton")
		slotXBtn.AnchorPoint = Vector2.new(1, 0.5)
		slotXBtn.Position = UDim2.new(1, -94, 0.5, 0)
		slotXBtn.Size = UDim2.fromOffset(62, 32)
		slotXBtn.BackgroundColor3 = if isInX then Color3.fromRGB(18, 46, 58) else COLORS.TrackBg
		slotXBtn.BorderSizePixel = 0
		slotXBtn.AutoButtonColor = false
		slotXBtn.Font = Enum.Font.GothamBold
		slotXBtn.Text = if isInX then "X ✓" else "Barra X"
		slotXBtn.TextSize = 11
		slotXBtn.TextColor3 = if isInX then COLORS.ChakraCyan else COLORS.TextMuted
		slotXBtn.Parent = card
		addCorner(slotXBtn, 7)
		addStroke(slotXBtn, if isInX then COLORS.ChakraCyan else COLORS.Stroke, if isInX then 0.2 else 0.8, 1)

		local useBtn = Instance.new("TextButton")
		useBtn.AnchorPoint = Vector2.new(1, 0.5)
		useBtn.Position = UDim2.new(1, -12, 0.5, 0)
		useBtn.Size = UDim2.fromOffset(74, 32)
		useBtn.BackgroundColor3 = if qty > 0 then Color3.fromRGB(24, 54, 42) else COLORS.TrackBg
		useBtn.BorderSizePixel = 0
		useBtn.AutoButtonColor = false
		useBtn.Font = Enum.Font.GothamBold
		useBtn.Text = "Usar"
		useBtn.TextSize = 12
		useBtn.TextColor3 = if qty > 0 then COLORS.Success else COLORS.TextDim
		useBtn.Active = (qty > 0)
		useBtn.Parent = card
		addCorner(useBtn, 7)
		addStroke(useBtn, if qty > 0 then COLORS.Success else COLORS.Stroke, if qty > 0 then 0.35 else 0.85, 1)

		table.insert(dynamicConnections, slotZBtn.Activated:Connect(function()
			if localPlayer:GetAttribute("QuickConsumable1") == item.Id then
				localPlayer:SetAttribute("QuickConsumable1", "")
				showNotice(item.Name .. " removido do atalho [Z].", COLORS.TextMuted)
			else
				if localPlayer:GetAttribute("QuickConsumable2") == item.Id then
					localPlayer:SetAttribute("QuickConsumable2", "")
				end
				localPlayer:SetAttribute("QuickConsumable1", item.Id)
				showNotice(item.Name .. " equipado no atalho [Z].", COLORS.Gold)
			end
			renderInventoryLists()
		end))

		table.insert(dynamicConnections, slotXBtn.Activated:Connect(function()
			if localPlayer:GetAttribute("QuickConsumable2") == item.Id then
				localPlayer:SetAttribute("QuickConsumable2", "")
				showNotice(item.Name .. " removido do atalho [X].", COLORS.TextMuted)
			else
				if localPlayer:GetAttribute("QuickConsumable1") == item.Id then
					localPlayer:SetAttribute("QuickConsumable1", "")
				end
				localPlayer:SetAttribute("QuickConsumable2", item.Id)
				showNotice(item.Name .. " equipado no atalho [X].", COLORS.ChakraCyan)
			end
			renderInventoryLists()
		end))

		table.insert(dynamicConnections, useBtn.Activated:Connect(function()
			if qty > 0 then
				sendInventoryAction("UseConsumable", item.Id)
			else
				showNotice("Você não possui " .. item.Name .. " disponível.", COLORS.Danger)
			end
		end))
	end
end

local function applyInventorySync(payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	local rawOwned = payload.owned or payload.OwnedItems or payload.Owned
	if typeof(rawOwned) == "table" then
		table.clear(ownedSet)
		for k, v in rawOwned do
			if typeof(k) == "number" and typeof(v) == "string" then
				ownedSet[v] = true
			elseif typeof(k) == "string" and v == true then
				ownedSet[k] = true
			end
		end
	end

	local rawEquipped = payload.equipped or payload.Equipped
	if typeof(rawEquipped) == "table" then
		table.clear(equippedBySlot)
		for slotRaw, itemIdRaw in rawEquipped do
			if typeof(slotRaw) == "string" and typeof(itemIdRaw) == "string" and itemIdRaw ~= "" then
				equippedBySlot[normalizeSlotKey(slotRaw)] = itemIdRaw
			end
		end
	end

	local rawConsumables = payload.consumables or payload.Consumables
	if typeof(rawConsumables) == "table" then
		table.clear(consumableCounts)
		for itemId, count in rawConsumables do
			if typeof(itemId) == "string" and typeof(count) == "number" then
				consumableCounts[itemId] = math.max(0, math.floor(count))
			end
		end
		local okEnc, encodedCounts = pcall(HttpService.JSONEncode, HttpService, consumableCounts)
		if okEnc and typeof(encodedCounts) == "string" then
			localPlayer:SetAttribute("QuickConsCountsJson", encodedCounts)
		end
	end

	local rawRequirements = payload.requirements or payload.Requirements
	if typeof(rawRequirements) == "table" then
		table.clear(requirementsById)
		for itemId, unmet in rawRequirements do
			if typeof(itemId) == "string" and typeof(unmet) == "table" then
				requirementsById[itemId] = unmet
			end
		end
	end

	renderInventoryLists()
	renderStatusPage()
end

local applyLoadoutSync: (payload: any) -> ()

local JUTSU_KEYS: { string } = { "4", "5", "6", "7", "8", "9", "0" }

type ElementOption = {
	Id: string,
	Name: string,
	Color: Color3,
}

type GeneticOption = {
	Id: string,
	Name: string,
	Color: Color3,
}

type PoolJutsuEntry = {
	Id: string,
	Name: string,
	ShortName: string,
	Description: string,
	ChakraCost: number,
	Cooldown: number,
	SourceLabel: string,
	Color: Color3,
}

local elementOptions: { ElementOption } = {
	{ Id = "Katon", Name = "Katon", Color = Color3.fromRGB(255, 96, 56) },
	{ Id = "Suiton", Name = "Suiton", Color = Color3.fromRGB(56, 178, 255) },
	{ Id = "Raiton", Name = "Raiton", Color = Color3.fromRGB(255, 214, 68) },
	{ Id = "Futon", Name = "Futon", Color = Color3.fromRGB(110, 232, 168) },
	{ Id = "Doton", Name = "Doton", Color = Color3.fromRGB(196, 146, 86) },
}

local geneticOptions: { GeneticOption } = {
	{ Id = "None", Name = "Nenhuma", Color = Color3.fromRGB(150, 165, 192) },
	{ Id = "Uchiha", Name = "Uchiha (Sharingan)", Color = Color3.fromRGB(235, 68, 86) },
	{ Id = "Hyuga", Name = "Hyūga (Byakugan)", Color = Color3.fromRGB(205, 222, 255) },
	{ Id = "Uzumaki", Name = "Uzumaki (Vitalidade)", Color = Color3.fromRGB(255, 154, 64) },
}

local jutsuConfig: any = nil
local loadoutRemote: RemoteEvent? = nil
local loadoutConnections: { RBXScriptConnection } = {}

local appliedElement1 = "Nenhum"
local appliedElement2 = "Nenhum"
local appliedGenetic = "None"
local draftElement1 = "Nenhum"
local draftElement2 = "Nenhum"
local draftGenetic = "None"
local loadoutSlots: { [string]: string } = {}
local syncedPoolIds: { string }? = nil

local function normalizeKey(str: string): string
	local lowered = string.lower(str)
	lowered = string.gsub(lowered, "ū", "u")
	lowered = string.gsub(lowered, "ú", "u")
	return lowered
end

local function normalizeElementId(raw: any): string
	if typeof(raw) == "string" and raw ~= "" then
		local target = normalizeKey(raw)
		if target == "nenhum" or target == "none" or target == "nenhuma" then
			return "Nenhum"
		end
		for _, opt in ipairs(elementOptions) do
			if normalizeKey(opt.Id) == target or normalizeKey(opt.Name) == target then
				return opt.Id
			end
		end
	end
	return "Nenhum"
end

local function normalizeGeneticId(raw: any): string
	if typeof(raw) == "string" and raw ~= "" then
		local target = normalizeKey(raw)
		if target == "nenhuma" or target == "none" or target == "nenhum" then
			for _, opt in ipairs(geneticOptions) do
				local norm = normalizeKey(opt.Id)
				if norm == "none" or norm == "nenhuma" or norm == "nenhum" then
					return opt.Id
				end
			end
		end
		for _, opt in ipairs(geneticOptions) do
			if normalizeKey(opt.Id) == target or normalizeKey(opt.Name) == target then
				return opt.Id
			end
		end
	end
	return geneticOptions[1].Id
end

local function loadJutsuConfigOptions(cfg: any)
	if typeof(cfg) ~= "table" then
		return
	end
	if typeof(cfg.Elements) == "table" then
		local parsed: { ElementOption } = {}
		local defaultOrder = { "Katon", "Suiton", "Raiton", "Futon", "Doton" }
		if #cfg.Elements > 0 then
			for _, item in ipairs(cfg.Elements) do
				if typeof(item) == "table" then
					local id = tostring(item.Id or item.id or item.Name or "")
					if id ~= "" then
						table.insert(parsed, {
							Id = id,
							Name = tostring(item.Name or item.DisplayName or id),
							Color = if typeof(item.Color) == "Color3" then item.Color else COLORS.ChakraCyan,
						})
					end
				elseif typeof(item) == "string" then
					table.insert(parsed, {
						Id = item,
						Name = item,
						Color = COLORS.ChakraCyan,
					})
				end
			end
		else
			for _, id in ipairs(defaultOrder) do
				local item = cfg.Elements[id]
				if typeof(item) == "table" then
					table.insert(parsed, {
						Id = id,
						Name = tostring(item.Name or item.DisplayName or id),
						Color = if typeof(item.Color) == "Color3" then item.Color else COLORS.ChakraCyan,
					})
				end
			end
		end
		if #parsed >= 2 then
			elementOptions = parsed
		end
	end

	if typeof(cfg.Genetics) == "table" then
		local parsedGen: { GeneticOption } = {}
		local defaultGenOrder = { "None", "Nenhuma", "Uchiha", "Hyuga", "Hyūga", "Uzumaki" }
		if #cfg.Genetics > 0 then
			for _, item in ipairs(cfg.Genetics) do
				if typeof(item) == "table" then
					local id = tostring(item.Id or item.id or item.Name or "")
					if id ~= "" then
						table.insert(parsedGen, {
							Id = id,
							Name = tostring(item.DisplayName or item.Name or id),
							Color = if typeof(item.Color) == "Color3" then item.Color else COLORS.Stroke,
						})
					end
				end
			end
		else
			local seen: { [string]: boolean } = {}
			for _, id in ipairs(defaultGenOrder) do
				local item = cfg.Genetics[id]
				if typeof(item) == "table" and not seen[id] then
					seen[id] = true
					table.insert(parsedGen, {
						Id = id,
						Name = tostring(item.DisplayName or item.Name or id),
						Color = if typeof(item.Color) == "Color3" then item.Color else COLORS.Stroke,
					})
				end
			end
			for id, item in cfg.Genetics do
				if typeof(id) == "string" and typeof(item) == "table" and not seen[id] then
					seen[id] = true
					table.insert(parsedGen, {
						Id = id,
						Name = tostring(item.DisplayName or item.Name or id),
						Color = if typeof(item.Color) == "Color3" then item.Color else COLORS.Stroke,
					})
				end
			end
		end
		if #parsedGen >= 1 then
			geneticOptions = parsedGen
		end
	end

	draftElement1 = normalizeElementId(draftElement1)
	draftElement2 = normalizeElementId(draftElement2)
	if draftElement2 ~= "Nenhum" and draftElement2 == draftElement1 then
		draftElement2 = "Nenhum"
	end
	draftGenetic = normalizeGeneticId(draftGenetic)
	appliedElement1 = normalizeElementId(appliedElement1)
	appliedElement2 = normalizeElementId(appliedElement2)
	appliedGenetic = normalizeGeneticId(appliedGenetic)
end

local function resolvePoolJutsuEntry(raw: any, fallbackId: string?): PoolJutsuEntry?
	if typeof(raw) == "string" then
		local id = raw
		if typeof(jutsuConfig) == "table" then
			local fn = jutsuConfig.GetById or jutsuConfig.GetJutsu
			if typeof(fn) == "function" then
				local ok, res = pcall(fn, id)
				if ok and typeof(res) == "table" then
					raw = res
				end
			elseif typeof(jutsuConfig.ById) == "table" and typeof(jutsuConfig.ById[id]) == "table" then
				raw = jutsuConfig.ById[id]
			elseif typeof(jutsuConfig.Jutsus) == "table" and typeof(jutsuConfig.Jutsus[id]) == "table" then
				raw = jutsuConfig.Jutsus[id]
			end
		end
		if typeof(raw) == "string" then
			return {
				Id = id,
				Name = id,
				ShortName = id,
				Description = "Técnica Shinobi",
				ChakraCost = 0,
				Cooldown = 0,
				SourceLabel = "Jutsu",
				Color = COLORS.ChakraCyan,
			}
		end
	end

	if typeof(raw) ~= "table" then
		return nil
	end
	local id = tostring(raw.Id or raw.id or fallbackId or raw.Name or "")
	if id == "" then
		return nil
	end
	local nameStr = tostring(raw.Name or raw.DisplayName or id)
	local shortStr = tostring(raw.ShortName or nameStr)
	local cost = if typeof(raw.ChakraCost) == "number" then raw.ChakraCost else 0
	local cd = if typeof(raw.Cooldown) == "number" then raw.Cooldown else 0
	local sourceStr = tostring(raw.Element or raw.Genetic or raw.Source or raw.Category or "Shinobi")
	local colorVal = if typeof(raw.Color) == "Color3" then raw.Color else COLORS.ChakraCyan

	return {
		Id = id,
		Name = nameStr,
		ShortName = shortStr,
		Description = tostring(raw.Description or raw.Desc or ""),
		ChakraCost = cost,
		Cooldown = cd,
		SourceLabel = sourceStr,
		Color = colorVal,
	}
end

local function getUnlockedElementsList(): { string }
	local list: { string } = {}
	local rawJson = localPlayer:GetAttribute("UnlockedElementsJson")
	if typeof(rawJson) == "string" and rawJson ~= "" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, rawJson)
		if ok and typeof(decoded) == "table" then
			for _, elemId in ipairs(decoded) do
				if typeof(elemId) == "string" and elemId ~= "" and elemId ~= "Nenhum" then
					table.insert(list, elemId)
				end
			end
		end
	end
	return list
end

local function findElementOption(elemId: string): ElementOption?
	for _, opt in ipairs(elementOptions) do
		if opt.Id == elemId then
			return opt
		end
	end
	return nil
end

local function findGeneticOption(genId: string): GeneticOption?
	for _, opt in ipairs(geneticOptions) do
		if opt.Id == genId then
			return opt
		end
	end
	return nil
end

local function getPoolForCurrentDraft(): { PoolJutsuEntry }
	local list: { PoolJutsuEntry } = {}
	-- Quando não há alterações pendentes e o servidor enviou o pool real, respeita 100% o pool do servidor
	local hasPending = (draftElement1 ~= appliedElement1)
		or (draftElement2 ~= appliedElement2)
		or (draftGenetic ~= appliedGenetic)
	if not hasPending and syncedPoolIds ~= nil then
		local seen: { [string]: boolean } = {}
		for _, jutsuId in ipairs(syncedPoolIds) do
			local entry = resolvePoolJutsuEntry(jutsuId, jutsuId)
			if entry and not seen[entry.Id] then
				seen[entry.Id] = true
				table.insert(list, entry)
			end
		end
		return list
	end

	-- Se o jogador ainda não tem nenhum elemento nem genética desbloqueados, pool elemental é vazio
	if draftElement1 == "Nenhum" and draftElement2 == "Nenhum" and draftGenetic == "None" then
		return list
	end

	if typeof(jutsuConfig) ~= "table" then
		return list
	end
	local getPoolFn = jutsuConfig.GetPoolForLoadout
	if typeof(getPoolFn) ~= "function" then
		return list
	end

	local ok, rawPool = pcall(getPoolFn, draftElement1, draftElement2, draftGenetic)
	if ok and typeof(rawPool) == "table" then
		local seen: { [string]: boolean } = {}
		for k, v in rawPool do
			local fallbackId = if typeof(k) == "string" then k else nil
			local entry = resolvePoolJutsuEntry(v, fallbackId)
			if entry and not seen[entry.Id] then
				seen[entry.Id] = true
				table.insert(list, entry)
			end
		end
	end

	return list
end

local function clearLoadoutDynamicUi()
	for _, conn in loadoutConnections do
		conn:Disconnect()
	end
	table.clear(loadoutConnections)

	for _, container in { affinityCardsRow, hotbarStrip, poolScroll } do
		for _, child in container:GetChildren() do
			if not child:IsA("UIListLayout") then
				child:Destroy()
			end
		end
	end
end

local function sendLoadoutAction(action: string, arg1: any, arg2: any?)
	if not loadoutRemote then
		showNotice("Conectando ao sistema de Loadout...", COLORS.Danger)
		return
	end
	if arg2 ~= nil then
		loadoutRemote:FireServer(action, arg1, arg2)
	else
		loadoutRemote:FireServer(action, arg1)
	end
end

local function renderLoadoutPage()
	clearLoadoutDynamicUi()

	local unlockedElements = getUnlockedElementsList()
	local chuninUnlocked = localPlayer:GetAttribute("ChuninUnlocked") == true
	local lineageStage = localPlayer:GetAttribute("LineageStage")
	local activeGeneticAttr = localPlayer:GetAttribute("ActiveGenetic")
	local unlockedGeneticId = if (typeof(lineageStage) == "number" and lineageStage >= 1)
		and typeof(activeGeneticAttr) == "string"
		and activeGeneticAttr ~= ""
		and activeGeneticAttr ~= "None"
		then normalizeGeneticId(activeGeneticAttr)
		else "None"

	local hasAnyUnlockedAffinity = (#unlockedElements > 0) or (unlockedGeneticId ~= "None")
	local hasPendingChanges = (draftElement1 ~= appliedElement1)
		or (draftElement2 ~= appliedElement2)
		or (draftGenetic ~= appliedGenetic)

	applyLoadoutBtn.Visible = hasAnyUnlockedAffinity
	if hasPendingChanges then
		applyLoadoutBtn.Text = "Aplicar Loadout *"
		applyLoadoutBtn.BackgroundColor3 = Color3.fromRGB(54, 42, 18)
		applyLoadoutBtn.TextColor3 = COLORS.Gold
		applyLoadoutStroke.Color = COLORS.Gold
		applyLoadoutStroke.Transparency = 0.2
		poolHeaderHint.Text = "Alterações pendentes — clique em Aplicar"
		poolHeaderHint.TextColor3 = COLORS.Gold
	elseif not hasAnyUnlockedAffinity then
		poolHeaderHint.Text = "Academia • Desbloqueie seu 1º Elemento no Nv. 15"
		poolHeaderHint.TextColor3 = COLORS.TextMuted
	else
		applyLoadoutBtn.Text = "Loadout Sincronizado"
		applyLoadoutBtn.BackgroundColor3 = Color3.fromRGB(20, 38, 46)
		applyLoadoutBtn.TextColor3 = COLORS.ChakraCyan
		applyLoadoutStroke.Color = COLORS.ChakraCyan
		applyLoadoutStroke.Transparency = 0.45
		poolHeaderHint.Text = "Clique em um Jutsu para equipar nos slots 4–0"
		poolHeaderHint.TextColor3 = COLORS.TextMuted
	end

	-- Helper para criar os 3 Cards de Progressão Shinobi
	local function createAffinityCard(order: number, headerText: string, accent: Color3, locked: boolean, lockReqText: string, lockHintText: string): Frame
		local card = Instance.new("Frame")
		card.Name = "AffinityCard_" .. tostring(order)
		card.Size = UDim2.new(1 / 3, -6, 1, 0)
		card.LayoutOrder = order
		card.BackgroundColor3 = if locked then Color3.fromRGB(16, 20, 30) else COLORS.TrackBg
		card.BackgroundTransparency = if locked then 0.18 else 0.08
		card.BorderSizePixel = 0
		card.Parent = affinityCardsRow
		addCorner(card, 8)
		addStroke(card, if locked then COLORS.Stroke else accent, if locked then 0.84 else 0.38, 1)

		local topBar = Instance.new("Frame")
		topBar.Size = UDim2.new(1, 0, 0, 3)
		topBar.BackgroundColor3 = if locked then COLORS.TextDim else accent
		topBar.BackgroundTransparency = if locked then 0.65 else 0.1
		topBar.BorderSizePixel = 0
		topBar.Parent = card

		local header = Instance.new("TextLabel")
		header.Position = UDim2.fromOffset(10, 7)
		header.Size = UDim2.new(1, -20, 0, 14)
		header.BackgroundTransparency = 1
		header.Font = Enum.Font.GothamBlack
		header.Text = headerText
		header.TextSize = 10
		header.TextColor3 = if locked then COLORS.TextDim else accent
		header.TextXAlignment = Enum.TextXAlignment.Left
		header.Parent = card

		if locked then
			local lockBadge = Instance.new("TextLabel")
			lockBadge.Position = UDim2.fromOffset(10, 27)
			lockBadge.Size = UDim2.new(1, -20, 0, 22)
			lockBadge.BackgroundColor3 = Color3.fromRGB(26, 32, 46)
			lockBadge.BorderSizePixel = 0
			lockBadge.Font = Enum.Font.GothamBold
			lockBadge.Text = "BLOQUEADO • " .. lockReqText
			lockBadge.TextSize = 10
			lockBadge.TextColor3 = COLORS.Gold
			lockBadge.Parent = card
			addCorner(lockBadge, 5)
			addStroke(lockBadge, COLORS.Gold, 0.72, 1)

			local hintLbl = Instance.new("TextLabel")
			hintLbl.Position = UDim2.fromOffset(10, 54)
			hintLbl.Size = UDim2.new(1, -20, 0, 28)
			hintLbl.BackgroundTransparency = 1
			hintLbl.Font = Enum.Font.GothamMedium
			hintLbl.Text = lockHintText
			hintLbl.TextSize = 10
			hintLbl.TextColor3 = COLORS.TextMuted
			hintLbl.TextXAlignment = Enum.TextXAlignment.Left
			hintLbl.TextYAlignment = Enum.TextYAlignment.Top
			hintLbl.TextWrapped = true
			hintLbl.Parent = card
		end

		return card
	end

	-- CARD 1: 1º ELEMENTO (AFINIDADE — Nv. 15)
	local el1Locked = (#unlockedElements == 0)
	local el1Opt = findElementOption(draftElement1)
	local el1Card = createAffinityCard(
		1,
		"1º ELEMENTO (AFINIDADE)",
		if el1Opt then el1Opt.Color else COLORS.Gold,
		el1Locked,
		"Nv. 15",
		"Conclua o Exame de Afinidade para despertar seu 1º Elemento."
	)
	if not el1Locked then
		local activeLbl = Instance.new("TextLabel")
		activeLbl.Position = UDim2.fromOffset(10, 24)
		activeLbl.Size = UDim2.new(1, -20, 0, 22)
		activeLbl.BackgroundTransparency = 1
		activeLbl.Font = Enum.Font.GothamBlack
		activeLbl.Text = if el1Opt then el1Opt.Name else "Nenhum"
		activeLbl.TextSize = 15
		activeLbl.TextColor3 = if el1Opt then el1Opt.Color else COLORS.TextPrimary
		activeLbl.TextXAlignment = Enum.TextXAlignment.Left
		activeLbl.Parent = el1Card

		local pillsRow = Instance.new("Frame")
		pillsRow.Position = UDim2.fromOffset(10, 52)
		pillsRow.Size = UDim2.new(1, -20, 0, 26)
		pillsRow.BackgroundTransparency = 1
		pillsRow.Parent = el1Card
		local pLayout = Instance.new("UIListLayout")
		pLayout.FillDirection = Enum.FillDirection.Horizontal
		pLayout.Padding = UDim.new(0, 4)
		pLayout.Parent = pillsRow

		for idx, elemId in ipairs(unlockedElements) do
			local opt = findElementOption(elemId)
			if opt then
				local isSel = (draftElement1 == opt.Id)
				local pill = Instance.new("TextButton")
				pill.Size = UDim2.new(1 / #unlockedElements, -4, 1, 0)
				pill.LayoutOrder = idx
				pill.BackgroundColor3 = if isSel then opt.Color:Lerp(COLORS.TrackBg, 0.68) else COLORS.CardBg
				pill.BorderSizePixel = 0
				pill.AutoButtonColor = false
				pill.Font = Enum.Font.GothamBold
				pill.Text = opt.Id
				pill.TextSize = 10
				pill.TextColor3 = if isSel then COLORS.TextPrimary else opt.Color
				pill.Parent = pillsRow
				addCorner(pill, 5)
				addStroke(pill, opt.Color, if isSel then 0.1 else 0.65, 1)

				table.insert(loadoutConnections, pill.Activated:Connect(function()
					if opt.Id == draftElement2 then
						draftElement2 = draftElement1
					end
					draftElement1 = opt.Id
					renderLoadoutPage()
				end))
			end
		end
	end

	-- CARD 2: 2º ELEMENTO (EXAME CHŪNIN — Nv. 60)
	local el2Locked = (not chuninUnlocked) or (#unlockedElements < 2)
	local el2Opt = findElementOption(draftElement2)
	local el2Card = createAffinityCard(
		2,
		"2º ELEMENTO (CHŪNIN)",
		if el2Opt then el2Opt.Color else COLORS.ChakraCyan,
		el2Locked,
		"Nv. 60",
		"Vença o Exame Chūnin com o Kakashi para combinar 2 elementos."
	)
	if not el2Locked then
		local activeLbl = Instance.new("TextLabel")
		activeLbl.Position = UDim2.fromOffset(10, 24)
		activeLbl.Size = UDim2.new(1, -20, 0, 22)
		activeLbl.BackgroundTransparency = 1
		activeLbl.Font = Enum.Font.GothamBlack
		activeLbl.Text = if el2Opt then el2Opt.Name else "Nenhum"
		activeLbl.TextSize = 15
		activeLbl.TextColor3 = if el2Opt then el2Opt.Color else COLORS.TextPrimary
		activeLbl.TextXAlignment = Enum.TextXAlignment.Left
		activeLbl.Parent = el2Card

		local pillsRow = Instance.new("Frame")
		pillsRow.Position = UDim2.fromOffset(10, 52)
		pillsRow.Size = UDim2.new(1, -20, 0, 26)
		pillsRow.BackgroundTransparency = 1
		pillsRow.Parent = el2Card
		local pLayout = Instance.new("UIListLayout")
		pLayout.FillDirection = Enum.FillDirection.Horizontal
		pLayout.Padding = UDim.new(0, 4)
		pLayout.Parent = pillsRow

		for idx, elemId in ipairs(unlockedElements) do
			local opt = findElementOption(elemId)
			if opt then
				local isSel = (draftElement2 == opt.Id)
				local pill = Instance.new("TextButton")
				pill.Size = UDim2.new(1 / #unlockedElements, -4, 1, 0)
				pill.LayoutOrder = idx
				pill.BackgroundColor3 = if isSel then opt.Color:Lerp(COLORS.TrackBg, 0.68) else COLORS.CardBg
				pill.BorderSizePixel = 0
				pill.AutoButtonColor = false
				pill.Font = Enum.Font.GothamBold
				pill.Text = opt.Id
				pill.TextSize = 10
				pill.TextColor3 = if isSel then COLORS.TextPrimary else opt.Color
				pill.Parent = pillsRow
				addCorner(pill, 5)
				addStroke(pill, opt.Color, if isSel then 0.1 else 0.65, 1)

				table.insert(loadoutConnections, pill.Activated:Connect(function()
					if opt.Id == draftElement1 then
						draftElement1 = draftElement2
					end
					draftElement2 = opt.Id
					renderLoadoutPage()
				end))
			end
		end
	end

	-- CARD 3: LINHAGEM / GENÉTICA (DESPERTAR — Nv. 90)
	local genLocked = (unlockedGeneticId == "None")
	local genOpt = findGeneticOption(draftGenetic)
	local genCard = createAffinityCard(
		3,
		"LINHAGEM & GENÉTICA",
		if genOpt and draftGenetic ~= "None" then genOpt.Color else COLORS.Danger,
		genLocked,
		"Nv. 90",
		"Desperte sua linhagem (Sharingan, Byakugan ou Uzumaki) no Nv. 90."
	)
	if not genLocked then
		local activeLbl = Instance.new("TextLabel")
		activeLbl.Position = UDim2.fromOffset(10, 24)
		activeLbl.Size = UDim2.new(1, -20, 0, 22)
		activeLbl.BackgroundTransparency = 1
		activeLbl.Font = Enum.Font.GothamBlack
		activeLbl.Text = if genOpt then genOpt.Name else "Nenhuma"
		activeLbl.TextSize = 14
		activeLbl.TextColor3 = if genOpt then genOpt.Color else COLORS.TextPrimary
		activeLbl.TextXAlignment = Enum.TextXAlignment.Left
		activeLbl.TextTruncate = Enum.TextTruncate.AtEnd
		activeLbl.Parent = genCard

		local toggleBtn = Instance.new("TextButton")
		toggleBtn.Position = UDim2.fromOffset(10, 52)
		toggleBtn.Size = UDim2.new(1, -20, 0, 26)
		toggleBtn.BackgroundColor3 = if draftGenetic == unlockedGeneticId then Color3.fromRGB(58, 24, 30) else COLORS.CardBg
		toggleBtn.BorderSizePixel = 0
		toggleBtn.AutoButtonColor = false
		toggleBtn.Font = Enum.Font.GothamBold
		toggleBtn.Text = if draftGenetic == unlockedGeneticId then "Linhagem Ativa (Clique p/ Desativar)" else "Ativar " .. unlockedGeneticId
		toggleBtn.TextSize = 10
		toggleBtn.TextColor3 = if draftGenetic == unlockedGeneticId then COLORS.TextPrimary else COLORS.Gold
		toggleBtn.Parent = genCard
		addCorner(toggleBtn, 5)
		addStroke(toggleBtn, if draftGenetic == unlockedGeneticId then COLORS.Danger else COLORS.Gold, 0.35, 1)

		table.insert(loadoutConnections, toggleBtn.Activated:Connect(function()
			draftGenetic = if draftGenetic == unlockedGeneticId then "None" else unlockedGeneticId
			renderLoadoutPage()
		end))
	end

	-- Mini barra visual da hotbar 4-0 (mais espaçada e legível)
	local slotForJutsu: { [string]: string } = {}
	for idx, keyText in ipairs(JUTSU_KEYS) do
		local jId = loadoutSlots[keyText] or ""
		local entry = if jId ~= "" then resolvePoolJutsuEntry(jId) else nil
		if jId ~= "" and not slotForJutsu[jId] then
			slotForJutsu[jId] = keyText
		end

		local chip = Instance.new("TextButton")
		chip.Name = "StripSlot_" .. keyText
		chip.Size = UDim2.new(1 / #JUTSU_KEYS, -5, 1, 0)
		chip.LayoutOrder = idx
		chip.BackgroundColor3 = if entry then entry.Color:Lerp(COLORS.TrackBg, 0.76) else Color3.fromRGB(16, 20, 30)
		chip.BackgroundTransparency = if entry then 0.1 else 0.25
		chip.BorderSizePixel = 0
		chip.AutoButtonColor = false
		chip.Text = ""
		chip.Parent = hotbarStrip
		addCorner(chip, 6)
		addStroke(chip, if entry then entry.Color else COLORS.Stroke, if entry then 0.3 else 0.86, 1)

		local keyBadge = Instance.new("TextLabel")
		keyBadge.Position = UDim2.fromOffset(5, 2)
		keyBadge.Size = UDim2.fromOffset(18, 12)
		keyBadge.BackgroundTransparency = 1
		keyBadge.Font = Enum.Font.GothamBlack
		keyBadge.Text = keyText
		keyBadge.TextSize = 10
		keyBadge.TextColor3 = if entry then COLORS.Gold else COLORS.TextDim
		keyBadge.TextXAlignment = Enum.TextXAlignment.Left
		keyBadge.Parent = chip

		local slotText = Instance.new("TextLabel")
		slotText.Position = UDim2.fromOffset(5, 14)
		slotText.Size = UDim2.new(1, -10, 0, 16)
		slotText.BackgroundTransparency = 1
		slotText.Font = Enum.Font.GothamBold
		slotText.Text = if entry then entry.ShortName else "Vazio"
		slotText.TextSize = 10
		slotText.TextTruncate = Enum.TextTruncate.AtEnd
		slotText.TextColor3 = if entry then COLORS.TextPrimary else COLORS.TextDim
		slotText.TextXAlignment = Enum.TextXAlignment.Left
		slotText.Parent = chip

		if jId ~= "" then
			table.insert(loadoutConnections, chip.Activated:Connect(function()
				sendLoadoutAction("AssignSlot", keyText, "")
			end))
		end
	end

	-- Lista de Jutsus no Grimório
	local pool = getPoolForCurrentDraft()
	if #pool == 0 then
		local emptyCard = Instance.new("Frame")
		emptyCard.Size = UDim2.new(1, -6, 0, 142)
		emptyCard.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
		emptyCard.BackgroundTransparency = 0.14
		emptyCard.BorderSizePixel = 0
		emptyCard.Parent = poolScroll
		addCorner(emptyCard, 9)
		addStroke(emptyCard, COLORS.Gold, 0.72, 1)

		local emptyTitle = Instance.new("TextLabel")
		emptyTitle.Position = UDim2.fromOffset(16, 14)
		emptyTitle.Size = UDim2.new(1, -32, 0, 20)
		emptyTitle.BackgroundTransparency = 1
		emptyTitle.Font = Enum.Font.GothamBlack
		emptyTitle.Text = "NENHUM JUTSU DESBLOQUEADO AINDA"
		emptyTitle.TextSize = 13
		emptyTitle.TextColor3 = COLORS.Gold
		emptyTitle.TextXAlignment = Enum.TextXAlignment.Left
		emptyTitle.Parent = emptyCard

		local emptyDesc = Instance.new("TextLabel")
		emptyDesc.Position = UDim2.fromOffset(16, 38)
		emptyDesc.Size = UDim2.new(1, -32, 0, 92)
		emptyDesc.BackgroundTransparency = 1
		emptyDesc.Font = Enum.Font.GothamMedium
		emptyDesc.Text = "• Nv. 1–14 (Academia): Lute usando Taijutsu [1/2], Shuriken [3], Shunshin [Q] e Clone das Sombras.\n"
			.. "• Nv. 15 (Exame de Afinidade): Desperte seu 1º Elemento (Katon, Suiton, Raiton, Futon ou Doton) para aprender seus primeiros Jutsus.\n"
			.. "• Nv. 60 / Nv. 90: Conclua o Exame Chūnin (2º Elemento) e o Despertar de Linhagem para expandir seu Grimório."
		emptyDesc.TextSize = 11
		emptyDesc.TextColor3 = COLORS.TextMuted
		emptyDesc.TextXAlignment = Enum.TextXAlignment.Left
		emptyDesc.TextYAlignment = Enum.TextYAlignment.Top
		emptyDesc.TextWrapped = true
		emptyDesc.Parent = emptyCard
		return
	end

	local firstFreeSlot: string? = nil
	for _, keyText in ipairs(JUTSU_KEYS) do
		if not loadoutSlots[keyText] or loadoutSlots[keyText] == "" then
			firstFreeSlot = keyText
			break
		end
	end

	for idx, jutsu in ipairs(pool) do
		local equippedSlot = slotForJutsu[jutsu.Id]
		local isEquipped = (equippedSlot ~= nil)

		local nextTargetSlot: string = "4"
		if equippedSlot then
			local curIdx = table.find(JUTSU_KEYS, equippedSlot) or 1
			local foundFreeAfter: string? = nil
			for offset = 1, #JUTSU_KEYS - 1 do
				local checkIdx = ((curIdx - 1 + offset) % #JUTSU_KEYS) + 1
				local candidate = JUTSU_KEYS[checkIdx]
				if not loadoutSlots[candidate] or loadoutSlots[candidate] == "" then
					foundFreeAfter = candidate
					break
				end
			end
			if foundFreeAfter then
				nextTargetSlot = foundFreeAfter
			else
				nextTargetSlot = JUTSU_KEYS[(curIdx % #JUTSU_KEYS) + 1]
			end
		elseif firstFreeSlot then
			nextTargetSlot = firstFreeSlot
		end

		local card = Instance.new("Frame")
		card.Name = "PoolJutsu_" .. jutsu.Id
		card.Size = UDim2.new(1, -6, 0, 54)
		card.BackgroundColor3 = COLORS.TrackBg
		card.BackgroundTransparency = 0.14
		card.BorderSizePixel = 0
		card.LayoutOrder = idx
		card.Parent = poolScroll
		addCorner(card, 8)
		addStroke(card, if isEquipped then jutsu.Color else COLORS.Stroke, if isEquipped then 0.3 else 0.85, 1)

		local accentBar = Instance.new("Frame")
		accentBar.Size = UDim2.new(0, 4, 1, -12)
		accentBar.Position = UDim2.fromOffset(6, 6)
		accentBar.BackgroundColor3 = jutsu.Color
		accentBar.BorderSizePixel = 0
		accentBar.Parent = card
		addCorner(accentBar, 2)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.fromOffset(16, 6)
		nameLbl.Size = UDim2.new(1, -190, 0, 18)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.Text = if equippedSlot
			then string.format("%s  [Slot %s]", jutsu.Name, equippedSlot)
			else jutsu.Name
		nameLbl.TextSize = 12
		nameLbl.TextColor3 = if isEquipped then jutsu.Color else COLORS.TextPrimary
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Parent = card

		local statsParts: { string } = {}
		if jutsu.SourceLabel ~= "" then
			table.insert(statsParts, jutsu.SourceLabel)
		end
		if jutsu.ChakraCost > 0 then
			table.insert(statsParts, string.format("%d Chakra", math.floor(jutsu.ChakraCost)))
		end
		if jutsu.Cooldown > 0 then
			table.insert(statsParts, string.format("%.1fs CD", jutsu.Cooldown))
		end
		if jutsu.Description ~= "" then
			table.insert(statsParts, jutsu.Description)
		end

		local descLbl = Instance.new("TextLabel")
		descLbl.Position = UDim2.fromOffset(16, 25)
		descLbl.Size = UDim2.new(1, -190, 0, 23)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = Enum.Font.GothamMedium
		descLbl.Text = table.concat(statsParts, " • ")
		descLbl.TextSize = 10
		descLbl.TextColor3 = COLORS.TextMuted
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextYAlignment = Enum.TextYAlignment.Top
		descLbl.TextTruncate = Enum.TextTruncate.AtEnd
		descLbl.Parent = card

		local equipBtn = Instance.new("TextButton")
		equipBtn.AnchorPoint = Vector2.new(1, 0.5)
		equipBtn.Position = UDim2.new(1, if isEquipped then -42 else -10, 0.5, 0)
		equipBtn.Size = UDim2.fromOffset(if isEquipped then 116 else 148, 30)
		equipBtn.BackgroundColor3 = jutsu.Color:Lerp(COLORS.TrackBg, 0.78)
		equipBtn.BorderSizePixel = 0
		equipBtn.AutoButtonColor = false
		equipBtn.Font = Enum.Font.GothamBold
		equipBtn.Text = if isEquipped
			then string.format("Mover → [%s]", nextTargetSlot)
			else string.format("Equipar [%s]", nextTargetSlot)
		equipBtn.TextSize = 11
		equipBtn.TextColor3 = COLORS.TextPrimary
		equipBtn.Parent = card
		addCorner(equipBtn, 7)
		addStroke(equipBtn, jutsu.Color, 0.35, 1)

		table.insert(loadoutConnections, equipBtn.Activated:Connect(function()
			if hasPendingChanges then
				showNotice("Clique em 'Aplicar Loadout' antes de equipar este Jutsu!", COLORS.Gold)
				return
			end
			sendLoadoutAction("AssignSlot", nextTargetSlot, jutsu.Id)
		end))

		if isEquipped and equippedSlot then
			local clearBtn = Instance.new("TextButton")
			clearBtn.AnchorPoint = Vector2.new(1, 0.5)
			clearBtn.Position = UDim2.new(1, -10, 0.5, 0)
			clearBtn.Size = UDim2.fromOffset(28, 30)
			clearBtn.BackgroundColor3 = COLORS.DangerBg
			clearBtn.BorderSizePixel = 0
			clearBtn.AutoButtonColor = false
			clearBtn.Font = Enum.Font.GothamBold
			clearBtn.Text = "X"
			clearBtn.TextSize = 11
			clearBtn.TextColor3 = COLORS.Danger
			clearBtn.Parent = card
			addCorner(clearBtn, 7)
			addStroke(clearBtn, COLORS.Danger, 0.45, 1)

			table.insert(loadoutConnections, clearBtn.Activated:Connect(function()
				sendLoadoutAction("AssignSlot", equippedSlot, "")
			end))
		end
	end
end

applyLoadoutSync = function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	local rawEl1 = payload.element1 or payload.Element1
	local rawEl2 = payload.element2 or payload.Element2
	local rawGen = payload.genetic or payload.Genetic

	if rawEl1 ~= nil then
		appliedElement1 = normalizeElementId(rawEl1)
		draftElement1 = appliedElement1
	end
	if rawEl2 ~= nil then
		appliedElement2 = normalizeElementId(rawEl2)
		if appliedElement2 ~= "Nenhum" and appliedElement2 == appliedElement1 then
			appliedElement2 = "Nenhum"
		end
		draftElement2 = appliedElement2
	end
	if rawGen ~= nil then
		appliedGenetic = normalizeGeneticId(rawGen)
		draftGenetic = appliedGenetic
	end

	local rawPool = payload.pool or payload.Pool
	if typeof(rawPool) == "table" then
		local parsedPool: { string } = {}
		for _, jId in ipairs(rawPool) do
			if typeof(jId) == "string" and jId ~= "" then
				table.insert(parsedPool, jId)
			end
		end
		syncedPoolIds = parsedPool
	end

	local rawSlots = payload.slots or payload.Slots
	if typeof(rawSlots) == "table" then
		table.clear(loadoutSlots)
		for _, keyText in ipairs(JUTSU_KEYS) do
			local val = rawSlots[keyText]
			if typeof(val) == "string" and val ~= "" then
				loadoutSlots[keyText] = val
			end
		end
	end

	renderLoadoutPage()
end

local function tryReadAttributesFallback()
	local rawInv = localPlayer:GetAttribute("InventoryStateJson")
	if typeof(rawInv) == "string" and rawInv ~= "" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, rawInv)
		if ok and typeof(decoded) == "table" then
			applyInventorySync(decoded)
		end
	end
	local rawLoadout = localPlayer:GetAttribute("JutsuLoadoutJson")
	if typeof(rawLoadout) == "string" and rawLoadout ~= "" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, rawLoadout)
		if ok and typeof(decoded) == "table" then
			applyLoadoutSync(decoded)
		end
	end
end

-- ============================================================================
-- ABAS, ABERTURA/FECHAMENTO & RESPONSIVIDADE
-- ============================================================================
local function setActiveTab(tabName: string)
	activeTab = tabName
	local isEquip = (tabName == "Equipables")
	local isCons = (tabName == "Consumables")
	local isLoadout = (tabName == "Loadout")
	local isStatus = (tabName == "Status")

	equipPage.Visible = isEquip
	consPage.Visible = isCons
	loadoutPage.Visible = isLoadout
	statusPage.Visible = isStatus

	equipTabBtn.BackgroundTransparency = if isEquip then 0.12 else 1
	equipTabBtn.TextColor3 = if isEquip then COLORS.TextPrimary else COLORS.TextMuted
	equipTabStroke.Transparency = if isEquip then 0.4 else 1

	consTabBtn.BackgroundTransparency = if isCons then 0.12 else 1
	consTabBtn.TextColor3 = if isCons then COLORS.TextPrimary else COLORS.TextMuted
	consTabStroke.Transparency = if isCons then 0.4 else 1

	loadoutTabBtn.BackgroundTransparency = if isLoadout then 0.12 else 1
	loadoutTabBtn.TextColor3 = if isLoadout then COLORS.TextPrimary else COLORS.TextMuted
	loadoutTabStroke.Transparency = if isLoadout then 0.4 else 1

	statusTabBtn.BackgroundTransparency = if isStatus then 0.12 else 1
	statusTabBtn.TextColor3 = if isStatus then COLORS.TextPrimary else COLORS.TextMuted
	statusTabStroke.Transparency = if isStatus then 0.4 else 1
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
		if inventoryRemote then
			inventoryRemote:FireServer("RequestSync")
		end
		if loadoutRemote then
			loadoutRemote:FireServer("RequestSync")
		end
		tryReadAttributesFallback()
		renderInventoryLists()
		renderLoadoutPage()
		renderStatusPage()
		refreshCharacterPreview()
		panel.Position = UDim2.new(0.5, 0, 0.54, 0)
		panel.Visible = true
		panelTween = TweenService:Create(
			panel,
			TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Position = UDim2.fromScale(0.5, 0.5) }
		)
		panelTween:Play()
	else
		panel.Visible = false
	end
end

local function syncWithActiveMenu()
	local current = localPlayer:GetAttribute("ActiveMenu")
	setPanelOpen(current == "Inventory")
end

local function updateResponsiveScale()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local vp = camera.ViewportSize
	if vp.X <= 0 or vp.Y <= 0 then
		return
	end
	panelScale.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.72, 1.25)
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

-- Inicialização de UI e conexões
setActiveTab("Equipables")
renderInventoryLists()
renderLoadoutPage()
renderStatusPage()

table.insert(globalConnections, equipTabBtn.Activated:Connect(function()
	setActiveTab("Equipables")
end))
table.insert(globalConnections, consTabBtn.Activated:Connect(function()
	setActiveTab("Consumables")
end))
table.insert(globalConnections, loadoutTabBtn.Activated:Connect(function()
	setActiveTab("Loadout")
end))
table.insert(globalConnections, statusTabBtn.Activated:Connect(function()
	setActiveTab("Status")
	renderStatusPage()
end))
table.insert(globalConnections, applyLoadoutBtn.Activated:Connect(function()
	sendLoadoutAction("SetLoadout", {
		Element1 = draftElement1,
		Element2 = draftElement2,
		Genetic = draftGenetic,
	})
end))

table.insert(globalConnections, closeBtn.Activated:Connect(function()
	fireOpenMenu("")
end))
table.insert(globalConnections, closeBtn.MouseEnter:Connect(function()
	closeBtn.BackgroundColor3 = COLORS.ButtonHover
	closeStroke.Transparency = 0.15
end))
table.insert(globalConnections, closeBtn.MouseLeave:Connect(function()
	closeBtn.BackgroundColor3 = COLORS.ButtonBg
	closeStroke.Transparency = 0.45
end))

-- Tecla [I]: alterna Inventário apenas quando jogando ("") ou já no Inventário ("Inventory")
table.insert(globalConnections, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.I then
		local current = localPlayer:GetAttribute("ActiveMenu")
		if current == nil or current == "" then
			fireOpenMenu("Inventory")
		elseif current == "Inventory" then
			fireOpenMenu("")
		end
	end
end))

table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("ActiveMenu"):Connect(syncWithActiveMenu))
table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("InventoryStateJson"):Connect(tryReadAttributesFallback))
table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("JutsuLoadoutJson"):Connect(tryReadAttributesFallback))
for _, attrName in { "Level", "ShinobiRank", "StarterClass", "StatPoints", "Ninjutsu", "Taijutsu", "ChakraAttribute", "Agilidade", "Vitalidade", "UnlockedElementsJson", "EquipmentBonusNinjutsu", "EquipmentBonusTaijutsu", "EquipmentBonusChakra", "EquipmentBonusAgilidade", "EquipmentBonusVitalidade" } do
	table.insert(globalConnections, localPlayer:GetAttributeChangedSignal(attrName):Connect(renderStatusPage))
end
for _, masteryName in { "TaijutsuLight", "TaijutsuHeavy", "Shuriken", "Katon", "Suiton", "Raiton", "Futon", "Doton" } do
	table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("Mastery_" .. masteryName):Connect(renderStatusPage))
end
tryReadAttributesFallback()
syncWithActiveMenu()

table.insert(globalConnections, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCameraScale))
bindCameraScale()

task.spawn(function()
	local shared = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 12)
	if not shared or not screenGui.Parent then
		return
	end
	local mod = shared:FindFirstChild("G1Config") or shared:WaitForChild("G1Config", 12)
	if mod and mod:IsA("ModuleScript") then
		local ok, cfg = pcall(require, mod)
		if ok then
			g1Config = cfg
			renderStatusPage()
		end
	end
end)

-- Carrega Shared/InventoryConfig de forma assíncrona e segura
task.spawn(function()
	local shared = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 12)
	if not shared or not screenGui.Parent then
		return
	end
	local mod = shared:FindFirstChild("InventoryConfig") or shared:WaitForChild("InventoryConfig", 12)
	if mod and mod:IsA("ModuleScript") and screenGui.Parent then
		local ok, cfg = pcall(require, mod)
		if ok then
			loadInventoryCatalog(cfg)
			renderInventoryLists()
		end
	end
end)

-- Conecta em ReplicatedStorage/Remotes/InventoryAction
task.spawn(function()
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotesFolder or not screenGui.Parent then
		return
	end
	local remote = remotesFolder:FindFirstChild("InventoryAction") or remotesFolder:WaitForChild("InventoryAction", 15)
	if not remote or not remote:IsA("RemoteEvent") or not screenGui.Parent then
		return
	end

	inventoryRemote = remote
	table.insert(globalConnections, remote.OnClientEvent:Connect(function(action: any, payload: any)
		if action == "SyncInventory" or action == "Sync" then
			applyInventorySync(payload)
		elseif typeof(action) == "table" then
			applyInventorySync(action)
		elseif action == "Notice" then
			local msg = if typeof(payload) == "string" then payload elseif typeof(payload) == "table" and payload.Message then tostring(payload.Message) else ""
			showNotice(msg, COLORS.Gold)
		end
	end))

	remote:FireServer("RequestSync")
end)

-- Carrega Shared/JutsuConfig de forma assíncrona e segura
task.spawn(function()
	local shared = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 12)
	if not shared or not screenGui.Parent then
		return
	end
	local mod = shared:FindFirstChild("JutsuConfig") or shared:WaitForChild("JutsuConfig", 12)
	if mod and mod:IsA("ModuleScript") and screenGui.Parent then
		local ok, cfg = pcall(require, mod)
		if ok and typeof(cfg) == "table" then
			jutsuConfig = cfg
			loadJutsuConfigOptions(cfg)
			renderLoadoutPage()
		end
	end
end)

-- Conecta em ReplicatedStorage/Remotes/LoadoutAction
task.spawn(function()
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotesFolder or not screenGui.Parent then
		return
	end
	local remote = remotesFolder:FindFirstChild("LoadoutAction") or remotesFolder:WaitForChild("LoadoutAction", 15)
	if not remote or not remote:IsA("RemoteEvent") or not screenGui.Parent then
		return
	end

	loadoutRemote = remote
	table.insert(globalConnections, remote.OnClientEvent:Connect(function(action: any, payload: any)
		if action == "Sync" or action == "SyncLoadout" then
			applyLoadoutSync(payload)
		elseif typeof(action) == "table" then
			applyLoadoutSync(action)
		elseif action == "Notice" then
			local msg = if typeof(payload) == "string"
				then payload
				elseif typeof(payload) == "table" and payload.Message then tostring(payload.Message)
				elseif typeof(payload) == "table" and payload.Text then tostring(payload.Text)
				else ""
			local isErr = (typeof(payload) == "table" and (payload.IsError == true or payload.Success == false))
				or string.find(string.lower(msg), "combate") ~= nil
				or string.find(string.lower(msg), "bloquead") ~= nil
				or string.find(string.lower(msg), "erro") ~= nil
				or string.find(string.lower(msg), "inválid") ~= nil
			showNotice(msg, if isErr then COLORS.Danger else COLORS.Gold)
		end
	end))

	remote:FireServer("RequestSync")
end)

-- Limpeza completa ao destruir ScreenGui
screenGui.Destroying:Connect(function()
	clearDynamicUi()
	clearLoadoutDynamicUi()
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
