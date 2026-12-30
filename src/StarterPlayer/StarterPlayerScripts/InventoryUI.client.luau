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
	{ Key = "Head", Label = "Cabeça", Aliases = { "head", "cabeca", "cabeça" } },
	{ Key = "Torso", Label = "Tronco", Aliases = { "torso", "tronco", "chest", "body" } },
	{ Key = "Legs", Label = "Perna", Aliases = { "legs", "leg", "perna", "pernas", "pants" } },
	{ Key = "Feet", Label = "Pés / Sapato", Aliases = { "feet", "foot", "pes", "pés", "sapato", "shoes", "boots" } },
	{ Key = "Weapon", Label = "Arma", Aliases = { "weapon", "arma", "melee" } },
	{ Key = "Throwable", Label = "Arremessáveis", Aliases = { "throwable", "throwables", "arremessavel", "arremessável", "arremessaveis", "arremessáveis" } },
}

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

-- Página de Loadout (2 Elementos + 1 Genética + Pool de Jutsus & Hotbar 4-0)
local loadoutPage = Instance.new("Frame")
loadoutPage.Name = "LoadoutPage"
loadoutPage.Position = UDim2.fromOffset(16, 102)
loadoutPage.Size = UDim2.new(1, -32, 1, -134)
loadoutPage.BackgroundTransparency = 1
loadoutPage.Visible = false
loadoutPage.Parent = panel

-- Seção 1: 2 Elementos + 1 Genética
local loadoutConfigCard = Instance.new("Frame")
loadoutConfigCard.Name = "ConfigCard"
loadoutConfigCard.Size = UDim2.new(1, 0, 0, 134)
loadoutConfigCard.BackgroundColor3 = COLORS.CardBg
loadoutConfigCard.BackgroundTransparency = 0.28
loadoutConfigCard.BorderSizePixel = 0
loadoutConfigCard.Parent = loadoutPage
addCorner(loadoutConfigCard, 9)
addStroke(loadoutConfigCard, COLORS.Stroke, 0.86, 1)

local loadoutConfigTitle = Instance.new("TextLabel")
loadoutConfigTitle.Position = UDim2.fromOffset(12, 7)
loadoutConfigTitle.Size = UDim2.new(1, -172, 0, 18)
loadoutConfigTitle.BackgroundTransparency = 1
loadoutConfigTitle.Font = Enum.Font.GothamBold
loadoutConfigTitle.Text = "LOADOUT SHINOBI (2 ELEMENTOS + 1 GENÉTICA)"
loadoutConfigTitle.TextSize = 11
loadoutConfigTitle.TextColor3 = COLORS.Gold
loadoutConfigTitle.TextXAlignment = Enum.TextXAlignment.Left
loadoutConfigTitle.Parent = loadoutConfigCard

local applyLoadoutBtn = Instance.new("TextButton")
applyLoadoutBtn.Name = "ApplyLoadoutButton"
applyLoadoutBtn.AnchorPoint = Vector2.new(1, 0)
applyLoadoutBtn.Position = UDim2.new(1, -10, 0, 5)
applyLoadoutBtn.Size = UDim2.fromOffset(148, 24)
applyLoadoutBtn.BackgroundColor3 = Color3.fromRGB(24, 48, 56)
applyLoadoutBtn.BorderSizePixel = 0
applyLoadoutBtn.AutoButtonColor = false
applyLoadoutBtn.Font = Enum.Font.GothamBold
applyLoadoutBtn.Text = "Aplicar Loadout"
applyLoadoutBtn.TextSize = 11
applyLoadoutBtn.TextColor3 = COLORS.ChakraCyan
applyLoadoutBtn.Parent = loadoutConfigCard
addCorner(applyLoadoutBtn, 6)
local applyLoadoutStroke = addStroke(applyLoadoutBtn, COLORS.ChakraCyan, 0.35, 1)

local function createLoadoutSelectorRow(name: string, yOffset: number, labelText: string): Frame
	local row = Instance.new("Frame")
	row.Name = name
	row.Position = UDim2.fromOffset(10, yOffset)
	row.Size = UDim2.new(1, -20, 0, 28)
	row.BackgroundTransparency = 1
	row.Parent = loadoutConfigCard

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromOffset(76, 28)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = labelText
	lbl.TextSize = 11
	lbl.TextColor3 = COLORS.TextMuted
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local container = Instance.new("Frame")
	container.Name = "Options"
	container.Position = UDim2.fromOffset(80, 0)
	container.Size = UDim2.new(1, -80, 1, 0)
	container.BackgroundTransparency = 1
	container.Parent = row

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = container

	return container
end

local el1RowOptions = createLoadoutSelectorRow("Element1Row", 33, "Elemento 1")
local el2RowOptions = createLoadoutSelectorRow("Element2Row", 66, "Elemento 2")
local genRowOptions = createLoadoutSelectorRow("GeneticRow", 99, "Genética")

-- Seção 2: Pool de Jutsus & Hotbar (4-0)
local loadoutPoolCard = Instance.new("Frame")
loadoutPoolCard.Name = "PoolCard"
loadoutPoolCard.Position = UDim2.fromOffset(0, 142)
loadoutPoolCard.Size = UDim2.new(1, 0, 1, -142)
loadoutPoolCard.BackgroundColor3 = COLORS.CardBg
loadoutPoolCard.BackgroundTransparency = 0.28
loadoutPoolCard.BorderSizePixel = 0
loadoutPoolCard.Parent = loadoutPage
addCorner(loadoutPoolCard, 9)
addStroke(loadoutPoolCard, COLORS.Stroke, 0.86, 1)

local poolHeaderTitle = Instance.new("TextLabel")
poolHeaderTitle.Position = UDim2.fromOffset(12, 6)
poolHeaderTitle.Size = UDim2.new(0.55, -12, 0, 18)
poolHeaderTitle.BackgroundTransparency = 1
poolHeaderTitle.Font = Enum.Font.GothamBold
poolHeaderTitle.Text = "POOL DE JUTSUS & HOTBAR (4–0)"
poolHeaderTitle.TextSize = 11
poolHeaderTitle.TextColor3 = COLORS.ChakraCyan
poolHeaderTitle.TextXAlignment = Enum.TextXAlignment.Left
poolHeaderTitle.Parent = loadoutPoolCard

local poolHeaderHint = Instance.new("TextLabel")
poolHeaderHint.AnchorPoint = Vector2.new(1, 0)
poolHeaderHint.Position = UDim2.new(1, -12, 0, 6)
poolHeaderHint.Size = UDim2.new(0.45, -12, 0, 18)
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
hotbarStrip.Position = UDim2.fromOffset(10, 26)
hotbarStrip.Size = UDim2.new(1, -20, 0, 22)
hotbarStrip.BackgroundTransparency = 1
hotbarStrip.Parent = loadoutPoolCard

local hotbarStripLayout = Instance.new("UIListLayout")
hotbarStripLayout.FillDirection = Enum.FillDirection.Horizontal
hotbarStripLayout.SortOrder = Enum.SortOrder.LayoutOrder
hotbarStripLayout.Padding = UDim.new(0, 4)
hotbarStripLayout.Parent = hotbarStrip

local poolScroll = Instance.new("ScrollingFrame")
poolScroll.Name = "PoolScroll"
poolScroll.Position = UDim2.fromOffset(8, 52)
poolScroll.Size = UDim2.new(1, -16, 1, -58)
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
poolScrollLayout.Padding = UDim.new(0, 6)
poolScrollLayout.Parent = poolScroll

-- Página de Status / Ninja
local statusPage = Instance.new("Frame")
statusPage.Name = "StatusPage"
statusPage.Position = UDim2.fromOffset(16, 102)
statusPage.Size = UDim2.new(1, -32, 1, -134)
statusPage.BackgroundTransparency = 1
statusPage.Visible = false
statusPage.Parent = panel

local statusCard = Instance.new("Frame")
statusCard.Size = UDim2.new(1, 0, 1, 0)
statusCard.BackgroundColor3 = COLORS.CardBg
statusCard.BackgroundTransparency = 0.28
statusCard.BorderSizePixel = 0
statusCard.Parent = statusPage
addCorner(statusCard, 9)
addStroke(statusCard, COLORS.Stroke, 0.86, 1)

local statusTitle = Instance.new("TextLabel")
statusTitle.Position = UDim2.fromOffset(12, 8)
statusTitle.Size = UDim2.new(1, -24, 0, 20)
statusTitle.BackgroundTransparency = 1
statusTitle.Font = Enum.Font.GothamBold
statusTitle.Text = "STATUS / NINJA"
statusTitle.TextSize = 12
statusTitle.TextColor3 = COLORS.Gold
statusTitle.TextXAlignment = Enum.TextXAlignment.Left
statusTitle.Parent = statusCard

local statusScroll = Instance.new("ScrollingFrame")
statusScroll.Position = UDim2.fromOffset(10, 34)
statusScroll.Size = UDim2.new(1, -20, 1, -44)
statusScroll.BackgroundTransparency = 1
statusScroll.BorderSizePixel = 0
statusScroll.ScrollBarThickness = 4
statusScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
statusScroll.CanvasSize = UDim2.fromOffset(0, 0)
statusScroll.Parent = statusCard

local statusLayout = Instance.new("UIListLayout")
statusLayout.FillDirection = Enum.FillDirection.Vertical
statusLayout.Padding = UDim.new(0, 8)
statusLayout.Parent = statusScroll

local function renderStatusPage()
	for _, conn in statusConnections do
		conn:Disconnect()
	end
	table.clear(statusConnections)

	for _, child in statusScroll:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end

	local level = tonumber(localPlayer:GetAttribute("Level")) or 1
	local rank = tostring(localPlayer:GetAttribute("ShinobiRank") or "Estudante")
	local className = tostring(localPlayer:GetAttribute("StarterClass") or "Nenhuma")
	local points = tonumber(localPlayer:GetAttribute("StatPoints")) or 0

	local unlockedElements: { string } = {}
	local rawUnlockedJson = localPlayer:GetAttribute("UnlockedElementsJson")
	if typeof(rawUnlockedJson) == "string" and rawUnlockedJson ~= "" then
		local okDec, decoded = pcall(HttpService.JSONDecode, HttpService, rawUnlockedJson)
		if okDec and typeof(decoded) == "table" then
			for _, elemId in decoded do
				if typeof(elemId) == "string" then
					table.insert(unlockedElements, elemId)
				end
			end
		end
	end

	local elemSummary = if #unlockedElements > 0 then table.concat(unlockedElements, ", ") else "Nenhum"

	local summary = Instance.new("TextLabel")
	summary.Size = UDim2.new(1, 0, 0, 56)
	summary.BackgroundColor3 = COLORS.TrackBg
	summary.BorderSizePixel = 0
	summary.Font = Enum.Font.GothamBold
	summary.Text = string.format(
		"Nv. %d  •  %s  •  Classe: %s\nPontos disponíveis: %d  •  Elementos: %s",
		level,
		rank,
		className,
		points,
		elemSummary
	)
	summary.TextSize = 12
	summary.TextColor3 = COLORS.TextPrimary
	summary.TextWrapped = true
	summary.Parent = statusScroll
	addCorner(summary, 7)

	local statNames = { "Ninjutsu", "Taijutsu", "Chakra", "Agilidade", "Vitalidade" }
	for _, statName in statNames do
		local attrName = if statName == "Chakra" then "ChakraAttribute" else statName
		local value = tonumber(localPlayer:GetAttribute(attrName)) or 5
		local equipBonus = tonumber(localPlayer:GetAttribute("EquipmentBonus" .. statName)) or 0
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 42)
		row.BackgroundColor3 = COLORS.TrackBg
		row.BorderSizePixel = 0
		row.Parent = statusScroll
		addCorner(row, 7)

		local label = Instance.new("TextLabel")
		label.Position = UDim2.fromOffset(10, 0)
		label.Size = UDim2.new(1, -120, 1, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.Text = if equipBonus > 0
			then string.format("%s  •  %d (+%d equip)", statName, value, equipBonus)
			else string.format("%s  •  %d", statName, value)
		label.TextSize = 12
		label.TextColor3 = COLORS.TextPrimary
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = row

		local plus = Instance.new("TextButton")
		plus.AnchorPoint = Vector2.new(1, 0.5)
		plus.Position = UDim2.new(1, -10, 0.5, 0)
		plus.Size = UDim2.fromOffset(90, 28)
		plus.BackgroundColor3 = if points > 0 then Color3.fromRGB(24, 48, 56) else COLORS.TrackBg
		plus.BorderSizePixel = 0
		plus.Font = Enum.Font.GothamBold
		plus.Text = "+1 ponto"
		plus.TextSize = 11
		plus.TextColor3 = if points > 0 then COLORS.ChakraCyan else COLORS.TextDim
		plus.Active = points > 0
		plus.Parent = row
		addCorner(plus, 6)
		table.insert(statusConnections, plus.Activated:Connect(function()
			if points > 0 then
				sendInventoryAction("AllocateStat", statName)
			end
		end))
	end

	local reset = Instance.new("TextButton")
	reset.Size = UDim2.new(1, 0, 0, 36)
	reset.BackgroundColor3 = COLORS.DangerBg
	reset.BorderSizePixel = 0
	reset.Font = Enum.Font.GothamBold
	reset.Text = "Resetar Atributos"
	reset.TextSize = 12
	reset.TextColor3 = COLORS.Danger
	reset.Parent = statusScroll
	addCorner(reset, 7)
	table.insert(statusConnections, reset.Activated:Connect(function()
		sendInventoryAction("ResetStats")
	end))

	local masteryTitle = Instance.new("TextLabel")
	masteryTitle.Size = UDim2.new(1, 0, 0, 22)
	masteryTitle.BackgroundTransparency = 1
	masteryTitle.Font = Enum.Font.GothamBold
	masteryTitle.Text = "MAESTRIA"
	masteryTitle.TextSize = 11
	masteryTitle.TextColor3 = COLORS.ChakraCyan
	masteryTitle.TextXAlignment = Enum.TextXAlignment.Left
	masteryTitle.Parent = statusScroll

	for _, skillName in { "TaijutsuLight", "TaijutsuHeavy", "Shuriken", "Katon", "Suiton", "Raiton", "Futon", "Doton" } do
		local mastery = tonumber(localPlayer:GetAttribute("Mastery_" .. skillName)) or 0
		local mLevel = 0
		local thresholds = if g1Config then g1Config.MasteryThresholds else { 0, 100, 300, 600, 1000 }
		for _, threshold in thresholds do
			if mastery >= threshold then
				mLevel += 1
			else
				break
			end
		end
		mLevel = math.max(0, mLevel - 1)
		local row = Instance.new("TextLabel")
		row.Size = UDim2.new(1, 0, 0, 28)
		row.BackgroundColor3 = COLORS.TrackBg
		row.BorderSizePixel = 0
		row.Font = Enum.Font.GothamMedium
		row.Text = string.format("%s  •  Nv. %d  •  %d EXP", skillName, mLevel, mastery)
		row.TextSize = 11
		row.TextColor3 = COLORS.TextPrimary
		row.Parent = statusScroll
		addCorner(row, 6)
	end

	if level >= 5 and className == "Nenhuma" then
		local classTitle = Instance.new("TextLabel")
		classTitle.Size = UDim2.new(1, 0, 0, 22)
		classTitle.BackgroundTransparency = 1
		classTitle.Font = Enum.Font.GothamBold
		classTitle.Text = "ESCOLHA SUA ESPECIALIZAÇÃO • GENIN"
		classTitle.TextSize = 11
		classTitle.TextColor3 = COLORS.Gold
		classTitle.TextXAlignment = Enum.TextXAlignment.Left
		classTitle.Parent = statusScroll

		local classOrder = if g1Config then g1Config.ClassOrder else { "Taijutsu", "Ninjutsu", "Armamento" }
		for _, classId in classOrder do
			local classCfg = if g1Config then g1Config.Classes[classId] else nil
			if classCfg then
				local btn = Instance.new("TextButton")
				btn.Size = UDim2.new(1, 0, 0, 42)
				btn.BackgroundColor3 = Color3.fromRGB(24, 48, 56)
				btn.BorderSizePixel = 0
				btn.Font = Enum.Font.GothamBold
				btn.Text = classCfg.Name .. "\n" .. classCfg.Passive
				btn.TextSize = 11
				btn.TextColor3 = COLORS.ChakraCyan
				btn.Parent = statusScroll
				addCorner(btn, 7)
				table.insert(statusConnections, btn.Activated:Connect(function()
					sendInventoryAction("ChooseStarterClass", classId)
				end))
			end
		end
	end

	if level >= 15 and #unlockedElements == 0 then
		local affinityTitle = Instance.new("TextLabel")
		affinityTitle.Size = UDim2.new(1, 0, 0, 22)
		affinityTitle.BackgroundTransparency = 1
		affinityTitle.Font = Enum.Font.GothamBold
		affinityTitle.Text = "EXAME DE AFINIDADE ELEMENTAL (1º ELEMENTO)"
		affinityTitle.TextSize = 11
		affinityTitle.TextColor3 = COLORS.Gold
		affinityTitle.TextXAlignment = Enum.TextXAlignment.Left
		affinityTitle.Parent = statusScroll

		local elementNames = if g1Config then g1Config.ElementOrder else { "Katon", "Suiton", "Raiton", "Futon", "Doton" }
		for _, elementId in elementNames do
			local btn = Instance.new("TextButton")
			btn.Size = UDim2.new(1, 0, 0, 34)
			btn.BackgroundColor3 = Color3.fromRGB(24, 48, 56)
			btn.BorderSizePixel = 0
			btn.Font = Enum.Font.GothamBold
			btn.Text = "Desbloquear " .. elementId
			btn.TextSize = 11
			btn.TextColor3 = COLORS.ChakraCyan
			btn.Parent = statusScroll
			addCorner(btn, 6)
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
		slotLbl.Text = string.upper(slotDef.Label)
		slotLbl.TextSize = 9
		slotLbl.TextColor3 = COLORS.Gold
		slotLbl.TextXAlignment = Enum.TextXAlignment.Left
		slotLbl.TextTruncate = Enum.TextTruncate.AtEnd
		slotLbl.Parent = box

		local badge = Instance.new("Frame")
		badge.AnchorPoint = Vector2.new(0.5, 0)
		badge.Position = UDim2.new(0.5, 0, 0, 22)
		badge.Size = UDim2.fromOffset(32, 32)
		badge.BackgroundColor3 = if equippedId then Color3.fromRGB(24, 48, 56) else COLORS.PanelBgBottom
		badge.BorderSizePixel = 0
		badge.Parent = box
		addCorner(badge, 6)
		addStroke(badge, if equippedId then COLORS.ChakraCyan else COLORS.Stroke, if equippedId then 0.35 else 0.85, 1)

		local badgeTxt = Instance.new("TextLabel")
		badgeTxt.Size = UDim2.fromScale(1, 1)
		badgeTxt.BackgroundTransparency = 1
		badgeTxt.Font = Enum.Font.GothamBlack
		badgeTxt.Text = if equippedItem then string.upper(string.sub(equippedItem.Name, 1, 2)) else "—"
		badgeTxt.TextSize = 12
		badgeTxt.TextColor3 = if equippedId then COLORS.ChakraCyan else COLORS.TextDim
		badgeTxt.Parent = badge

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
			card.Size = UDim2.new(1, -6, 0, 62)
			card.BackgroundColor3 = COLORS.TrackBg
			card.BackgroundTransparency = 0.14
			card.BorderSizePixel = 0
			card.LayoutOrder = idx
			card.Parent = ownedScroll
			addCorner(card, 8)
			addStroke(card, if isEquipped then COLORS.Success else COLORS.Stroke, if isEquipped then 0.35 else 0.85, 1)

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Position = UDim2.fromOffset(10, 7)
			nameLbl.Size = UDim2.new(1, -108, 0, 18)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = Enum.Font.GothamBold
			nameLbl.Text = item.Name
			nameLbl.TextSize = 13
			nameLbl.TextColor3 = COLORS.TextPrimary
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.Parent = card

			local subLbl = Instance.new("TextLabel")
			subLbl.Position = UDim2.fromOffset(10, 26)
			subLbl.Size = UDim2.new(1, -108, 0, 28)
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

	-- 3. Renderiza aba de Consumíveis
	for idx, item in catalogConsumables do
		local qty = consumableCounts[item.Id] or 0

		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -6, 0, 66)
		card.BackgroundColor3 = COLORS.CardBg
		card.BackgroundTransparency = 0.16
		card.BorderSizePixel = 0
		card.LayoutOrder = idx
		card.Parent = consPage
		addCorner(card, 9)
		addStroke(card, COLORS.Stroke, 0.85, 1)

		local qtyBadge = Instance.new("TextLabel")
		qtyBadge.AnchorPoint = Vector2.new(0, 0.5)
		qtyBadge.Position = UDim2.new(0, 12, 0.5, 0)
		qtyBadge.Size = UDim2.fromOffset(48, 36)
		qtyBadge.BackgroundColor3 = COLORS.TrackBg
		qtyBadge.BorderSizePixel = 0
		qtyBadge.Font = Enum.Font.GothamBold
		qtyBadge.Text = string.format("x%d", qty)
		qtyBadge.TextSize = 14
		qtyBadge.TextColor3 = if qty > 0 then COLORS.Gold else COLORS.TextDim
		qtyBadge.Parent = card
		addCorner(qtyBadge, 7)
		addStroke(qtyBadge, COLORS.Gold, if qty > 0 then 0.4 else 0.85, 1)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.fromOffset(72, 10)
		nameLbl.Size = UDim2.new(1, -184, 0, 20)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.Text = item.Name
		nameLbl.TextSize = 14
		nameLbl.TextColor3 = COLORS.TextPrimary
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.Parent = card

		local descLbl = Instance.new("TextLabel")
		descLbl.Position = UDim2.fromOffset(72, 31)
		descLbl.Size = UDim2.new(1, -184, 0, 24)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = Enum.Font.GothamMedium
		descLbl.Text = item.Description
		descLbl.TextSize = 11
		descLbl.TextColor3 = COLORS.TextMuted
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextWrapped = true
		descLbl.Parent = card

		local useBtn = Instance.new("TextButton")
		useBtn.AnchorPoint = Vector2.new(1, 0.5)
		useBtn.Position = UDim2.new(1, -12, 0.5, 0)
		useBtn.Size = UDim2.fromOffset(92, 34)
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

local appliedElement1 = "Katon"
local appliedElement2 = "Suiton"
local appliedGenetic = "None"
local draftElement1 = "Katon"
local draftElement2 = "Suiton"
local draftGenetic = "None"
local loadoutSlots: { [string]: string } = {}

local function normalizeKey(str: string): string
	local lowered = string.lower(str)
	lowered = string.gsub(lowered, "ū", "u")
	lowered = string.gsub(lowered, "ú", "u")
	return lowered
end

local function normalizeElementId(raw: any): string
	if typeof(raw) == "string" and raw ~= "" then
		local target = normalizeKey(raw)
		for _, opt in ipairs(elementOptions) do
			if normalizeKey(opt.Id) == target or normalizeKey(opt.Name) == target then
				return opt.Id
			end
		end
	end
	return elementOptions[1].Id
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
	if draftElement2 == draftElement1 and #elementOptions >= 2 then
		draftElement2 = if elementOptions[1].Id ~= draftElement1 then elementOptions[1].Id else elementOptions[2].Id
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

local function getPoolForCurrentDraft(): { PoolJutsuEntry }
	local list: { PoolJutsuEntry } = {}
	if typeof(jutsuConfig) ~= "table" then
		return list
	end
	local getPoolFn = jutsuConfig.GetPoolForLoadout
	if typeof(getPoolFn) ~= "function" then
		return list
	end

	local ok, rawPool = pcall(getPoolFn, draftElement1, draftElement2, draftGenetic)
	if (not ok or typeof(rawPool) ~= "table") then
		ok, rawPool = pcall(getPoolFn, {
			element1 = draftElement1,
			element2 = draftElement2,
			genetic = draftGenetic,
			Element1 = draftElement1,
			Element2 = draftElement2,
			Genetic = draftGenetic,
		})
	end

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

	for _, container in { el1RowOptions, el2RowOptions, genRowOptions, hotbarStrip, poolScroll } do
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

	local hasPendingChanges = (draftElement1 ~= appliedElement1)
		or (draftElement2 ~= appliedElement2)
		or (draftGenetic ~= appliedGenetic)

	if hasPendingChanges then
		applyLoadoutBtn.Text = "Aplicar Loadout *"
		applyLoadoutBtn.BackgroundColor3 = Color3.fromRGB(54, 42, 18)
		applyLoadoutBtn.TextColor3 = COLORS.Gold
		applyLoadoutStroke.Color = COLORS.Gold
		applyLoadoutStroke.Transparency = 0.2
		poolHeaderHint.Text = "Alterações pendentes — clique em Aplicar"
		poolHeaderHint.TextColor3 = COLORS.Gold
	else
		applyLoadoutBtn.Text = "Aplicar Loadout"
		applyLoadoutBtn.BackgroundColor3 = Color3.fromRGB(24, 48, 56)
		applyLoadoutBtn.TextColor3 = COLORS.ChakraCyan
		applyLoadoutStroke.Color = COLORS.ChakraCyan
		applyLoadoutStroke.Transparency = 0.35
		poolHeaderHint.Text = "Loadout sincronizado • Slots 4–0"
		poolHeaderHint.TextColor3 = COLORS.TextMuted
	end

	local function buildElementRow(container: Frame, selectedId: string, isRow1: boolean)
		for idx, opt in ipairs(elementOptions) do
			local isSelected = (opt.Id == selectedId)
			local btn = Instance.new("TextButton")
			btn.Name = "El_" .. opt.Id
			btn.Size = UDim2.new(1 / #elementOptions, -5, 1, 0)
			btn.LayoutOrder = idx
			btn.BackgroundColor3 = if isSelected then opt.Color:Lerp(COLORS.TrackBg, 0.7) else COLORS.TrackBg
			btn.BackgroundTransparency = if isSelected then 0.08 else 0.25
			btn.BorderSizePixel = 0
			btn.AutoButtonColor = false
			btn.Font = Enum.Font.GothamBold
			btn.Text = opt.Name
			btn.TextSize = 11
			btn.TextColor3 = if isSelected then COLORS.TextPrimary else opt.Color
			btn.Parent = container
			addCorner(btn, 6)
			addStroke(btn, opt.Color, if isSelected then 0.1 else 0.65, if isSelected then 1.5 else 1)

			table.insert(loadoutConnections, btn.Activated:Connect(function()
				if isRow1 then
					if opt.Id == draftElement2 then
						draftElement2 = draftElement1
					end
					draftElement1 = opt.Id
				else
					if opt.Id == draftElement1 then
						draftElement1 = draftElement2
					end
					draftElement2 = opt.Id
				end
				renderLoadoutPage()
			end))
		end
	end

	buildElementRow(el1RowOptions, draftElement1, true)
	buildElementRow(el2RowOptions, draftElement2, false)

	for idx, opt in ipairs(geneticOptions) do
		local isSelected = (opt.Id == draftGenetic)
		local btn = Instance.new("TextButton")
		btn.Name = "Gen_" .. opt.Id
		btn.Size = UDim2.new(1 / #geneticOptions, -5, 1, 0)
		btn.LayoutOrder = idx
		btn.BackgroundColor3 = if isSelected then opt.Color:Lerp(COLORS.TrackBg, 0.72) else COLORS.TrackBg
		btn.BackgroundTransparency = if isSelected then 0.08 else 0.25
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Font = Enum.Font.GothamBold
		btn.Text = opt.Name
		btn.TextSize = 10
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		btn.TextColor3 = if isSelected then COLORS.TextPrimary else opt.Color
		btn.Parent = genRowOptions
		addCorner(btn, 6)
		addStroke(btn, opt.Color, if isSelected then 0.1 else 0.68, if isSelected then 1.5 else 1)

		table.insert(loadoutConnections, btn.Activated:Connect(function()
			draftGenetic = opt.Id
			renderLoadoutPage()
		end))
	end

	-- Mini barra visual da hotbar 4-0
	local slotForJutsu: { [string]: string } = {}
	for idx, keyText in ipairs(JUTSU_KEYS) do
		local jId = loadoutSlots[keyText] or ""
		local entry = if jId ~= "" then resolvePoolJutsuEntry(jId) else nil
		if jId ~= "" and not slotForJutsu[jId] then
			slotForJutsu[jId] = keyText
		end

		local chip = Instance.new("TextButton")
		chip.Name = "StripSlot_" .. keyText
		chip.Size = UDim2.new(1 / #JUTSU_KEYS, -4, 1, 0)
		chip.LayoutOrder = idx
		chip.BackgroundColor3 = if entry then entry.Color:Lerp(COLORS.TrackBg, 0.78) else COLORS.TrackBg
		chip.BackgroundTransparency = if entry then 0.14 else 0.35
		chip.BorderSizePixel = 0
		chip.AutoButtonColor = false
		chip.Font = Enum.Font.GothamBold
		chip.Text = if entry then string.format("[%s] %s", keyText, entry.ShortName) else string.format("[%s] —", keyText)
		chip.TextSize = 9
		chip.TextTruncate = Enum.TextTruncate.AtEnd
		chip.TextColor3 = if entry then COLORS.TextPrimary else COLORS.TextDim
		chip.Parent = hotbarStrip
		addCorner(chip, 5)
		addStroke(chip, if entry then entry.Color else COLORS.Stroke, if entry then 0.35 else 0.85, 1)

		if jId ~= "" then
			table.insert(loadoutConnections, chip.Activated:Connect(function()
				sendLoadoutAction("AssignSlot", keyText, "")
			end))
		end
	end

	-- Lista de Jutsus no Pool
	local pool = getPoolForCurrentDraft()
	if #pool == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, -8, 0, 56)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.GothamMedium
		empty.Text = if typeof(jutsuConfig) == "table"
			then "Nenhum Jutsu encontrado para esta combinação de Elementos e Genética."
			else "Aguardando catálogo de Jutsus (Shared/JutsuConfig)..."
		empty.TextSize = 12
		empty.TextColor3 = COLORS.TextDim
		empty.TextWrapped = true
		empty.Parent = poolScroll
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
		if appliedElement2 == appliedElement1 and #elementOptions >= 2 then
			appliedElement2 = if elementOptions[1].Id ~= appliedElement1 then elementOptions[1].Id else elementOptions[2].Id
		end
		draftElement2 = appliedElement2
	end
	if rawGen ~= nil then
		appliedGenetic = normalizeGeneticId(rawGen)
		draftGenetic = appliedGenetic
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
