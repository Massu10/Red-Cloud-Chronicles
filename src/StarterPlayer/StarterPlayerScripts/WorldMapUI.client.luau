--!strict
-- WorldMapUI.client.luau
-- Minimapa (canto superior direito) + Mapa Completo [M] redesenhado para PC:
-- - Modo "Mapa Mundial" (visão limpa com estradas/rotas de viagem, sem texto amontoado)
-- - Modo "Zoom: Konoha" (mapa detalhado da Vila da Folha com ruas, lago e POIs espaçados)
-- - Painel lateral de inspeção da região selecionada + Legenda clara

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))
local AssetRegistry = require(SharedFolder:WaitForChild("AssetRegistry"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

for _, child in playerGui:GetChildren() do
	if child.Name == "WorldMapUI" then
		child:Destroy()
	end
end

local COLORS = {
	PanelBg = Color3.fromRGB(13, 17, 25),
	PanelBgTop = Color3.fromRGB(20, 26, 38),
	MapBg = Color3.fromRGB(18, 25, 22),
	TrackBg = Color3.fromRGB(25, 31, 44),
	Stroke = Color3.fromRGB(215, 226, 255),
	Gold = Color3.fromRGB(255, 196, 86),
	ChakraCyan = Color3.fromRGB(38, 214, 255),
	Danger = Color3.fromRGB(240, 82, 92),
	Success = Color3.fromRGB(64, 214, 136),
	Purple = Color3.fromRGB(178, 124, 255),
	TextPrimary = Color3.fromRGB(244, 247, 255),
	TextMuted = Color3.fromRGB(165, 178, 204),
}

local WORLD_BOUNDS = { minX = -700, maxX = 700, minZ = -650, maxZ = 370 }
local KONOHA_BOUNDS = { minX = -105, maxX = 135, minZ = -125, maxZ = 105 }
local MINIMAP_RADIUS_STUDS = 165

type PoiDef = {
	Name: string,
	RegionId: string,
	Pos: Vector3,
	Color: Color3,
	Size: number,
	KonohaOnly: boolean?,
}

local WORLD_POIS: { PoiDef } = {
	-- POIs detalhados de Konoha (aparecem no Zoom: Konoha e na lista lateral, sem poluir o Mapa Mundial)
	{ Name = "Praça Central", RegionId = "AldeiaDaFolha", Pos = Vector3.new(0, 0, 0), Color = COLORS.Gold, Size = 9, KonohaOnly = true },
	{ Name = "Loja da Tenten", RegionId = "AldeiaDaFolha", Pos = Vector3.new(16, 0, -21), Color = Color3.fromRGB(238, 96, 96), Size = 8, KonohaOnly = true },
	{ Name = "Kakashi & Missões", RegionId = "AldeiaDaFolha", Pos = Vector3.new(-32, 0, -19), Color = COLORS.ChakraCyan, Size = 8, KonohaOnly = true },
	{ Name = "Guia de Viagem", RegionId = "AldeiaDaFolha", Pos = Vector3.new(-58, 0, -19), Color = Color3.fromRGB(82, 232, 168), Size = 8, KonohaOnly = true },
	{ Name = "Portão Principal", RegionId = "AldeiaDaFolha", Pos = Vector3.new(-70, 0, -6), Color = Color3.fromRGB(92, 212, 134), Size = 8, KonohaOnly = true },
	{ Name = "Ramen Ichiraku", RegionId = "AldeiaDaFolha", Pos = Vector3.new(-22, 0, 16), Color = Color3.fromRGB(255, 168, 72), Size = 8, KonohaOnly = true },
	{ Name = "Mansão Hokage", RegionId = "AldeiaDaFolha", Pos = Vector3.new(-38, 0, -62), Color = Color3.fromRGB(224, 86, 76), Size = 8, KonohaOnly = true },
	{ Name = "Lago da Folha", RegionId = "AldeiaDaFolha", Pos = Vector3.new(4, 0, -66), Color = COLORS.ChakraCyan, Size = 8, KonohaOnly = true },
	{ Name = "Sensei / Campo 7", RegionId = "CampoTreinamento7", Pos = Vector3.new(48, 0, 34), Color = Color3.fromRGB(118, 240, 162), Size = 9, KonohaOnly = true },
	{ Name = "Simulador ANBU", RegionId = "CampoTreinamento7", Pos = Vector3.new(14, 0, 36), Color = COLORS.Purple, Size = 8, KonohaOnly = true },
	{ Name = "Bairro Sul", RegionId = "AldeiaDaFolha", Pos = Vector3.new(0, 0, 62), Color = Color3.fromRGB(200, 186, 152), Size = 7, KonohaOnly = true },
	{ Name = "Mirante Pagode", RegionId = "AldeiaDaFolha", Pos = Vector3.new(112, 0, 12), Color = Color3.fromRGB(240, 182, 108), Size = 8, KonohaOnly = true },
	-- POIs das Regiões Externas & Instâncias
	{ Name = "Portal da Floresta", RegionId = "FlorestaDaFolha", Pos = Vector3.new(-104, 0, -6), Color = Color3.fromRGB(92, 212, 134), Size = 8 },
	{ Name = "Boss: Sannin Renegado", RegionId = "BosqueArvoresGigantes", Pos = Vector3.new(-286, 0, -242), Color = COLORS.Purple, Size = 9 },
	{ Name = "Boss: Guardião Seis Vias", RegionId = "DesfiladeiroPedras", Pos = Vector3.new(278, 0, 12), Color = COLORS.ChakraCyan, Size = 9 },
	{ Name = "Boss: Portador Kyuubi", RegionId = "ClareiraRenegados", Pos = Vector3.new(0, 0, 276), Color = Color3.fromRGB(255, 118, 38), Size = 9 },
	{ Name = "Estátuas & Lago", RegionId = "ValeDoFim", Pos = Vector3.new(-575, 0, -20), Color = Color3.fromRGB(92, 196, 255), Size = 9 },
	{ Name = "Mansão do Kazekage", RegionId = "AldeiaDaAreia", Pos = Vector3.new(634, 0, -20), Color = Color3.fromRGB(244, 198, 102), Size = 9 },
	{ Name = "Torre Central & Ponte Tenchi", RegionId = "FlorestaDaMorte", Pos = Vector3.new(0, 0, -530), Color = Color3.fromRGB(122, 214, 96), Size = 9 },
}

local function addCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(parent: Instance, color: Color3, transparency: number, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Transparency = transparency
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "WorldMapUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
screenGui.DisplayOrder = 16
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

--------------------------------------------------------------------------------
-- 1. MINIMAPA (CANTO SUPERIOR DIREITO) + BOTÃO [M]
--------------------------------------------------------------------------------

local minimapCard = Instance.new("Frame")
minimapCard.Name = "MinimapCard"
minimapCard.AnchorPoint = Vector2.new(1, 0)
minimapCard.Position = UDim2.new(1, -18, 0, 16)
minimapCard.Size = UDim2.fromOffset(186, 226)
minimapCard.BackgroundColor3 = COLORS.PanelBg
minimapCard.BackgroundTransparency = 0.14
minimapCard.BorderSizePixel = 0
minimapCard.Parent = screenGui
addCorner(minimapCard, 10)
addStroke(minimapCard, COLORS.Gold, 0.45, 1.2)
local minimapScale = Instance.new("UIScale")
minimapScale.Scale = 1
minimapScale.Parent = minimapCard

local miniRegionLabel = Instance.new("TextLabel")
miniRegionLabel.Position = UDim2.fromOffset(8, 5)
miniRegionLabel.Size = UDim2.new(1, -16, 0, 15)
miniRegionLabel.BackgroundTransparency = 1
miniRegionLabel.Font = Enum.Font.GothamBold
miniRegionLabel.Text = "ALDEIA DA FOLHA"
miniRegionLabel.TextSize = 10
miniRegionLabel.TextColor3 = COLORS.Gold
miniRegionLabel.TextTruncate = Enum.TextTruncate.AtEnd
miniRegionLabel.Parent = minimapCard

local miniTimeLabel = Instance.new("TextLabel")
miniTimeLabel.Position = UDim2.fromOffset(8, 20)
miniTimeLabel.Size = UDim2.new(1, -16, 0, 13)
miniTimeLabel.BackgroundTransparency = 1
miniTimeLabel.Font = Enum.Font.GothamMedium
miniTimeLabel.Text = "12:00 • Ensolarado"
miniTimeLabel.TextSize = 9
miniTimeLabel.TextColor3 = COLORS.TextMuted
miniTimeLabel.Parent = minimapCard

local miniCanvas = Instance.new("Frame")
miniCanvas.Name = "MinimapCanvas"
miniCanvas.Position = UDim2.fromOffset(8, 36)
miniCanvas.Size = UDim2.fromOffset(170, 152)
miniCanvas.BackgroundColor3 = COLORS.MapBg
miniCanvas.BorderSizePixel = 0
miniCanvas.ClipsDescendants = true
miniCanvas.Parent = minimapCard
addCorner(miniCanvas, 8)
addStroke(miniCanvas, COLORS.Stroke, 0.78, 1)

local northBadge = Instance.new("TextLabel")
northBadge.AnchorPoint = Vector2.new(0.5, 0)
northBadge.Position = UDim2.new(0.5, 0, 0, 3)
northBadge.Size = UDim2.fromOffset(16, 13)
northBadge.BackgroundColor3 = COLORS.PanelBg
northBadge.BackgroundTransparency = 0.3
northBadge.Font = Enum.Font.GothamBold
northBadge.Text = "N"
northBadge.TextSize = 9
northBadge.TextColor3 = COLORS.Gold
northBadge.ZIndex = 10
northBadge.Parent = miniCanvas
addCorner(northBadge, 3)

local miniRegionsLayer = Instance.new("Frame")
miniRegionsLayer.Size = UDim2.fromScale(1, 1)
miniRegionsLayer.BackgroundTransparency = 1
miniRegionsLayer.ZIndex = 2
miniRegionsLayer.Parent = miniCanvas

local miniDotsLayer = Instance.new("Frame")
miniDotsLayer.Size = UDim2.fromScale(1, 1)
miniDotsLayer.BackgroundTransparency = 1
miniDotsLayer.ZIndex = 5
miniDotsLayer.Parent = miniCanvas

local miniPlayerArrow = Instance.new("Frame")
miniPlayerArrow.Name = "PlayerArrow"
miniPlayerArrow.AnchorPoint = Vector2.new(0.5, 0.5)
miniPlayerArrow.Position = UDim2.fromScale(0.5, 0.5)
miniPlayerArrow.Size = UDim2.fromOffset(10, 10)
miniPlayerArrow.BackgroundColor3 = COLORS.Gold
miniPlayerArrow.BorderSizePixel = 0
miniPlayerArrow.ZIndex = 8
miniPlayerArrow.Parent = miniCanvas
addCorner(miniPlayerArrow, 5)
addStroke(miniPlayerArrow, Color3.fromRGB(16, 16, 20), 0.1, 1.5)

local miniPlayerTip = Instance.new("Frame")
miniPlayerTip.AnchorPoint = Vector2.new(0.5, 1)
miniPlayerTip.Position = UDim2.new(0.5, 0, 0, -1)
miniPlayerTip.Size = UDim2.fromOffset(4, 6)
miniPlayerTip.BackgroundColor3 = Color3.fromRGB(255, 245, 200)
miniPlayerTip.BorderSizePixel = 0
miniPlayerTip.ZIndex = 9
miniPlayerTip.Parent = miniPlayerArrow
addCorner(miniPlayerTip, 2)

local openMapBtn = Instance.new("TextButton")
openMapBtn.Name = "OpenFullMapButton"
openMapBtn.AnchorPoint = Vector2.new(0.5, 1)
openMapBtn.Position = UDim2.new(0.5, 0, 1, -6)
openMapBtn.Size = UDim2.new(1, -16, 0, 26)
openMapBtn.BackgroundColor3 = COLORS.TrackBg
openMapBtn.BorderSizePixel = 0
openMapBtn.AutoButtonColor = false
openMapBtn.Font = Enum.Font.GothamBold
openMapBtn.Text = "   MAPA COMPLETO  [M]"
openMapBtn.TextSize = 10
openMapBtn.TextColor3 = COLORS.ChakraCyan
openMapBtn.Parent = minimapCard
addCorner(openMapBtn, 6)
addStroke(openMapBtn, COLORS.ChakraCyan, 0.45, 1)

local mapBtnIcon = Instance.new("ImageLabel")
mapBtnIcon.AnchorPoint = Vector2.new(0, 0.5)
mapBtnIcon.Position = UDim2.new(0, 8, 0.5, 0)
mapBtnIcon.Size = UDim2.fromOffset(16, 16)
mapBtnIcon.BackgroundTransparency = 1
mapBtnIcon.Image = AssetRegistry.GetIcon("HudMap") or ""
mapBtnIcon.ScaleType = Enum.ScaleType.Fit
mapBtnIcon.Parent = openMapBtn

local miniRegionBoxes: { { region: WorldConfig.RegionConfig, frame: Frame } } = {}
for _, region in WorldConfig.Regions do
	local box = Instance.new("Frame")
	box.Name = "MiniReg_" .. region.Id
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.BackgroundColor3 = region.AccentColor
	box.BackgroundTransparency = 0.78
	box.BorderSizePixel = 0
	box.Parent = miniRegionsLayer
	addCorner(box, 5)
	addStroke(box, region.AccentColor, 0.45, 1)
	table.insert(miniRegionBoxes, { region = region, frame = box })
end

local miniPoiDots: { { poi: PoiDef, dot: Frame } } = {}
for _, poi in WORLD_POIS do
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = poi.Color
	dot.BorderSizePixel = 0
	dot.ZIndex = 6
	dot.Parent = miniDotsLayer
	addCorner(dot, 3)
	table.insert(miniPoiDots, { poi = poi, dot = dot })
end

--------------------------------------------------------------------------------
-- 2. MAPA COMPLETO [M] — VISÃO MUNDIAL + ZOOM KONOHA + PAINEL LATERAL
--------------------------------------------------------------------------------

local fullMapBackdrop = Instance.new("Frame")
fullMapBackdrop.Name = "FullMapBackdrop"
fullMapBackdrop.Size = UDim2.fromScale(1, 1)
fullMapBackdrop.BackgroundColor3 = Color3.fromRGB(6, 8, 12)
fullMapBackdrop.BackgroundTransparency = 0.30
fullMapBackdrop.BorderSizePixel = 0
fullMapBackdrop.Visible = false
fullMapBackdrop.ZIndex = 20
fullMapBackdrop.Parent = screenGui

local fullMapPanel = Instance.new("Frame")
fullMapPanel.Name = "FullMapPanel"
fullMapPanel.AnchorPoint = Vector2.new(0.5, 0.5)
fullMapPanel.Position = UDim2.fromScale(0.5, 0.5)
fullMapPanel.Size = UDim2.fromOffset(920, 560)
fullMapPanel.BackgroundColor3 = COLORS.PanelBg
fullMapPanel.BackgroundTransparency = 0.03
fullMapPanel.BorderSizePixel = 0
fullMapPanel.ZIndex = 21
fullMapPanel.Parent = fullMapBackdrop
addCorner(fullMapPanel, 12)
addStroke(fullMapPanel, COLORS.Gold, 0.35, 1.4)
local fullMapScale = Instance.new("UIScale")
fullMapScale.Scale = 1
fullMapScale.Parent = fullMapPanel

local fullTitle = Instance.new("TextLabel")
fullTitle.Position = UDim2.fromOffset(18, 12)
fullTitle.Size = UDim2.fromOffset(360, 24)
fullTitle.BackgroundTransparency = 1
fullTitle.Font = Enum.Font.GothamBold
fullTitle.Text = "MAPA DO MUNDO • RED CLOUD CHRONICLES"
fullTitle.TextSize = 15
fullTitle.TextColor3 = COLORS.Gold
fullTitle.TextXAlignment = Enum.TextXAlignment.Left
fullTitle.ZIndex = 22
fullTitle.Parent = fullMapPanel

-- Botões de alternância de Zoom: Mapa Mundial vs Zoom Konoha
local btnWorldView = Instance.new("TextButton")
btnWorldView.Position = UDim2.fromOffset(400, 10)
btnWorldView.Size = UDim2.fromOffset(132, 28)
btnWorldView.BackgroundColor3 = COLORS.PanelBgTop
btnWorldView.BorderSizePixel = 0
btnWorldView.Font = Enum.Font.GothamBold
btnWorldView.Text = "Mapa Mundial"
btnWorldView.TextSize = 11
btnWorldView.TextColor3 = COLORS.Gold
btnWorldView.ZIndex = 22
btnWorldView.Parent = fullMapPanel
addCorner(btnWorldView, 6)
local strokeWorldView = addStroke(btnWorldView, COLORS.Gold, 0.2, 1.2)

local btnKonohaView = Instance.new("TextButton")
btnKonohaView.Position = UDim2.fromOffset(540, 10)
btnKonohaView.Size = UDim2.fromOffset(132, 28)
btnKonohaView.BackgroundColor3 = COLORS.TrackBg
btnKonohaView.BorderSizePixel = 0
btnKonohaView.Font = Enum.Font.GothamBold
btnKonohaView.Text = "Zoom: Konoha"
btnKonohaView.TextSize = 11
btnKonohaView.TextColor3 = COLORS.TextMuted
btnKonohaView.ZIndex = 22
btnKonohaView.Parent = fullMapPanel
addCorner(btnKonohaView, 6)
local strokeKonohaView = addStroke(btnKonohaView, COLORS.Stroke, 0.7, 1)

local fullCloseBtn = Instance.new("TextButton")
fullCloseBtn.AnchorPoint = Vector2.new(1, 0)
fullCloseBtn.Position = UDim2.new(1, -14, 0, 10)
fullCloseBtn.Size = UDim2.fromOffset(106, 28)
fullCloseBtn.BackgroundColor3 = Color3.fromRGB(58, 24, 32)
fullCloseBtn.BorderSizePixel = 0
fullCloseBtn.Font = Enum.Font.GothamBold
fullCloseBtn.Text = "Fechar [M]"
fullCloseBtn.TextSize = 11
fullCloseBtn.TextColor3 = COLORS.Danger
fullCloseBtn.ZIndex = 22
fullCloseBtn.Parent = fullMapPanel
addCorner(fullCloseBtn, 6)
addStroke(fullCloseBtn, COLORS.Danger, 0.45, 1)

-- Canvas Principal do Mapa (Esquerda)
local fullCanvas = Instance.new("Frame")
fullCanvas.Name = "FullMapCanvas"
fullCanvas.Position = UDim2.fromOffset(18, 48)
fullCanvas.Size = UDim2.new(1, -276, 1, -92)
fullCanvas.BackgroundColor3 = COLORS.MapBg
fullCanvas.BorderSizePixel = 0
fullCanvas.ClipsDescendants = true
fullCanvas.ZIndex = 22
fullCanvas.Parent = fullMapPanel
addCorner(fullCanvas, 9)
addStroke(fullCanvas, COLORS.Stroke, 0.75, 1)

-- Grade tática sutil no fundo do mapa
for i = 1, 5 do
	local vLine = Instance.new("Frame")
	vLine.Position = UDim2.fromScale(i / 6, 0)
	vLine.Size = UDim2.new(0, 1, 1, 0)
	vLine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	vLine.BackgroundTransparency = 0.94
	vLine.BorderSizePixel = 0
	vLine.ZIndex = 22
	vLine.Parent = fullCanvas
end
for i = 1, 4 do
	local hLine = Instance.new("Frame")
	hLine.Position = UDim2.fromScale(0, i / 5)
	hLine.Size = UDim2.new(1, 0, 0, 1)
	hLine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hLine.BackgroundTransparency = 0.94
	hLine.BorderSizePixel = 0
	hLine.ZIndex = 22
	hLine.Parent = fullCanvas
end

-- Camadas exclusivas para Modo Mundial e Modo Zoom Konoha
local worldLayer = Instance.new("Frame")
worldLayer.Name = "WorldLayer"
worldLayer.Size = UDim2.fromScale(1, 1)
worldLayer.BackgroundTransparency = 1
worldLayer.ZIndex = 23
worldLayer.Parent = fullCanvas

local konohaLayer = Instance.new("Frame")
konohaLayer.Name = "KonohaLayer"
konohaLayer.Size = UDim2.fromScale(1, 1)
konohaLayer.BackgroundTransparency = 1
konohaLayer.Visible = false
konohaLayer.ZIndex = 23
konohaLayer.Parent = fullCanvas

local fullDynamicLayer = Instance.new("Frame")
fullDynamicLayer.Size = UDim2.fromScale(1, 1)
fullDynamicLayer.BackgroundTransparency = 1
fullDynamicLayer.ZIndex = 27
fullDynamicLayer.Parent = fullCanvas

local fullPlayerMarker = Instance.new("Frame")
fullPlayerMarker.AnchorPoint = Vector2.new(0.5, 0.5)
fullPlayerMarker.Size = UDim2.fromOffset(13, 13)
fullPlayerMarker.BackgroundColor3 = COLORS.Gold
fullPlayerMarker.BorderSizePixel = 0
fullPlayerMarker.ZIndex = 34
fullPlayerMarker.Parent = fullCanvas
addCorner(fullPlayerMarker, 7)
addStroke(fullPlayerMarker, Color3.fromRGB(12, 14, 20), 0.1, 2)

local fullPlayerTag = Instance.new("TextLabel")
fullPlayerTag.AnchorPoint = Vector2.new(0.5, 1)
fullPlayerTag.Position = UDim2.new(0.5, 0, 0, -3)
fullPlayerTag.Size = UDim2.fromOffset(48, 14)
fullPlayerTag.BackgroundColor3 = COLORS.PanelBg
fullPlayerTag.BackgroundTransparency = 0.1
fullPlayerTag.Font = Enum.Font.GothamBold
fullPlayerTag.Text = "VOCÊ"
fullPlayerTag.TextSize = 9
fullPlayerTag.TextColor3 = COLORS.Gold
fullPlayerTag.ZIndex = 35
fullPlayerTag.Parent = fullPlayerMarker
addCorner(fullPlayerTag, 4)

-- Painel Lateral Direito (Inspeção da Região + POIs + Legenda)
local sidePanel = Instance.new("Frame")
sidePanel.Name = "SideInspector"
sidePanel.AnchorPoint = Vector2.new(1, 0)
sidePanel.Position = UDim2.new(1, -18, 0, 48)
sidePanel.Size = UDim2.new(0, 232, 1, -92)
sidePanel.BackgroundColor3 = COLORS.PanelBgTop
sidePanel.BorderSizePixel = 0
sidePanel.ZIndex = 22
sidePanel.Parent = fullMapPanel
addCorner(sidePanel, 9)
addStroke(sidePanel, COLORS.Stroke, 0.78, 1)

local sideRegionTitle = Instance.new("TextLabel")
sideRegionTitle.Position = UDim2.fromOffset(12, 10)
sideRegionTitle.Size = UDim2.new(1, -24, 0, 22)
sideRegionTitle.BackgroundTransparency = 1
sideRegionTitle.Font = Enum.Font.GothamBold
sideRegionTitle.Text = "Aldeia Oculta da Folha"
sideRegionTitle.TextSize = 13
sideRegionTitle.TextColor3 = COLORS.Gold
sideRegionTitle.TextXAlignment = Enum.TextXAlignment.Left
sideRegionTitle.TextTruncate = Enum.TextTruncate.AtEnd
sideRegionTitle.ZIndex = 23
sideRegionTitle.Parent = sidePanel

local sideRegionSub = Instance.new("TextLabel")
sideRegionSub.Position = UDim2.fromOffset(12, 32)
sideRegionSub.Size = UDim2.new(1, -24, 0, 30)
sideRegionSub.BackgroundTransparency = 1
sideRegionSub.Font = Enum.Font.GothamMedium
sideRegionSub.Text = "Zona Segura • Nv. 1–15"
sideRegionSub.TextSize = 10
sideRegionSub.TextColor3 = COLORS.TextMuted
sideRegionSub.TextXAlignment = Enum.TextXAlignment.Left
sideRegionSub.TextYAlignment = Enum.TextYAlignment.Top
sideRegionSub.TextWrapped = true
sideRegionSub.ZIndex = 23
sideRegionSub.Parent = sidePanel

local sidePoiHeader = Instance.new("TextLabel")
sidePoiHeader.Position = UDim2.fromOffset(12, 66)
sidePoiHeader.Size = UDim2.new(1, -24, 0, 16)
sidePoiHeader.BackgroundTransparency = 1
sidePoiHeader.Font = Enum.Font.GothamBold
sidePoiHeader.Text = "PONTOS DE INTERESSE"
sidePoiHeader.TextSize = 10
sidePoiHeader.TextColor3 = COLORS.ChakraCyan
sidePoiHeader.TextXAlignment = Enum.TextXAlignment.Left
sidePoiHeader.ZIndex = 23
sidePoiHeader.Parent = sidePanel

local sidePoiList = Instance.new("ScrollingFrame")
sidePoiList.Position = UDim2.fromOffset(10, 86)
sidePoiList.Size = UDim2.new(1, -20, 1, -206)
sidePoiList.BackgroundTransparency = 1
sidePoiList.BorderSizePixel = 0
sidePoiList.ScrollBarThickness = 4
sidePoiList.AutomaticCanvasSize = Enum.AutomaticSize.Y
sidePoiList.CanvasSize = UDim2.new(0, 0, 0, 0)
sidePoiList.ZIndex = 23
sidePoiList.Parent = sidePanel

local sideLayout = Instance.new("UIListLayout")
sideLayout.Padding = UDim.new(0, 5)
sideLayout.Parent = sidePoiList

-- Legenda fixa no rodapé do painel lateral
local legendBox = Instance.new("Frame")
legendBox.AnchorPoint = Vector2.new(0, 1)
legendBox.Position = UDim2.new(0, 10, 1, -10)
legendBox.Size = UDim2.new(1, -20, 0, 104)
legendBox.BackgroundColor3 = COLORS.PanelBg
legendBox.BorderSizePixel = 0
legendBox.ZIndex = 23
legendBox.Parent = sidePanel
addCorner(legendBox, 7)
addStroke(legendBox, COLORS.Stroke, 0.82, 1)

local legendTitle = Instance.new("TextLabel")
legendTitle.Position = UDim2.fromOffset(8, 5)
legendTitle.Size = UDim2.new(1, -16, 0, 14)
legendTitle.BackgroundTransparency = 1
legendTitle.Font = Enum.Font.GothamBold
legendTitle.Text = "LEGENDA"
legendTitle.TextSize = 9
legendTitle.TextColor3 = COLORS.TextMuted
legendTitle.TextXAlignment = Enum.TextXAlignment.Left
legendTitle.ZIndex = 24
legendTitle.Parent = legendBox

local legendItems = {
	{ Label = "Você (Posição Atual)", Color = COLORS.Gold },
	{ Label = "Inimigo / Monstro", Color = COLORS.Danger },
	{ Label = "Boss / Santuário", Color = COLORS.Purple },
	{ Label = "NPC / Viagem / Lago", Color = COLORS.ChakraCyan },
}
for i, item in legendItems do
	local rowY = 22 + (i - 1) * 19
	local dot = Instance.new("Frame")
	dot.Position = UDim2.fromOffset(10, rowY + 3)
	dot.Size = UDim2.fromOffset(9, 9)
	dot.BackgroundColor3 = item.Color
	dot.BorderSizePixel = 0
	dot.ZIndex = 24
	dot.Parent = legendBox
	addCorner(dot, 5)

	local lbl = Instance.new("TextLabel")
	lbl.Position = UDim2.fromOffset(25, rowY)
	lbl.Size = UDim2.new(1, -30, 0, 15)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamMedium
	lbl.Text = item.Label
	lbl.TextSize = 10
	lbl.TextColor3 = COLORS.TextPrimary
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 24
	lbl.Parent = legendBox
end

local fullFooter = Instance.new("TextLabel")
fullFooter.AnchorPoint = Vector2.new(0, 1)
fullFooter.Position = UDim2.new(0, 18, 1, -12)
fullFooter.Size = UDim2.new(1, -36, 0, 22)
fullFooter.BackgroundTransparency = 1
fullFooter.Font = Enum.Font.GothamMedium
fullFooter.Text = "Clique em qualquer região para inspecionar  •  Use 'Zoom: Konoha' para ver ruas e lojas  •  [M] ou [Esc] fecha"
fullFooter.TextSize = 11
fullFooter.TextColor3 = COLORS.TextMuted
fullFooter.TextXAlignment = Enum.TextXAlignment.Left
fullFooter.ZIndex = 22
fullFooter.Parent = fullMapPanel

--------------------------------------------------------------------------------
-- 2B. CONSTRUÇÃO DAS CAMADAS (MAPA MUNDIAL + ZOOM KONOHA)
--------------------------------------------------------------------------------

local currentViewMode: "World" | "Konoha" = "World"
local selectedRegionId = "AldeiaDaFolha"

local function posToScale(pos: Vector3, bounds: { minX: number, maxX: number, minZ: number, maxZ: number }): (number, number)
	local sx = (pos.X - bounds.minX) / (bounds.maxX - bounds.minX)
	local sz = (pos.Z - bounds.minZ) / (bounds.maxZ - bounds.minZ)
	return sx, sz
end

local function selectRegionInspector(region: WorldConfig.RegionConfig)
	selectedRegionId = region.Id
	sideRegionTitle.Text = region.Name
	sideRegionTitle.TextColor3 = region.AccentColor
	local tag = if region.IsSafeZone
		then "Zona Segura PvP • " .. string.format("Nv. %d–%d", region.MinLevel, region.MaxLevel)
		else string.format("Zona de Combate • Nv. %d–%d", region.MinLevel, region.MaxLevel)
	sideRegionSub.Text = string.format("%s\n%s", region.Subtitle, tag)

	for _, c in sidePoiList:GetChildren() do
		if not c:IsA("UIListLayout") then
			c:Destroy()
		end
	end

	local count = 0
	for _, poi in WORLD_POIS do
		if poi.RegionId == region.Id or (region.Id == "AldeiaDaFolha" and poi.RegionId == "CampoTreinamento7") then
			count += 1
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -4, 0, 24)
			row.BackgroundColor3 = COLORS.TrackBg
			row.BorderSizePixel = 0
			row.ZIndex = 24
			row.Parent = sidePoiList
			addCorner(row, 5)

			local d = Instance.new("Frame")
			d.Position = UDim2.fromOffset(7, 8)
			d.Size = UDim2.fromOffset(8, 8)
			d.BackgroundColor3 = poi.Color
			d.BorderSizePixel = 0
			d.ZIndex = 25
			d.Parent = row
			addCorner(d, 4)

			local txt = Instance.new("TextLabel")
			txt.Position = UDim2.fromOffset(21, 0)
			txt.Size = UDim2.new(1, -24, 1, 0)
			txt.BackgroundTransparency = 1
			txt.Font = Enum.Font.GothamMedium
			txt.Text = poi.Name
			txt.TextSize = 10
			txt.TextColor3 = COLORS.TextPrimary
			txt.TextXAlignment = Enum.TextXAlignment.Left
			txt.TextTruncate = Enum.TextTruncate.AtEnd
			txt.ZIndex = 25
			txt.Parent = row
		end
	end
	if count == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 24)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.GothamMedium
		empty.Text = "Explore a região para descobrir segredos."
		empty.TextSize = 10
		empty.TextColor3 = COLORS.TextMuted
		empty.TextWrapped = true
		empty.ZIndex = 24
		empty.Parent = sidePoiList
	end
end

-- Helper para desenhar estradas/rotas entre 2 coordenadas no Mapa Mundial
local function addRouteLine(parent: Instance, a: Vector3, b: Vector3, color: Color3, thickness: number, transp: number, bounds: any)
	local ax, az = posToScale(a, bounds)
	local bx, bz = posToScale(b, bounds)
	local dx = bx - ax
	local dz = bz - az
	local len = math.sqrt(dx * dx + dz * dz)
	local line = Instance.new("Frame")
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.fromScale((ax + bx) * 0.5, (az + bz) * 0.5)
	line.Size = UDim2.new(len, 0, 0, thickness)
	line.Rotation = math.deg(math.atan2(dz, dx))
	line.BackgroundColor3 = color
	line.BackgroundTransparency = transp
	line.BorderSizePixel = 0
	line.ZIndex = 23
	line.Parent = parent
end

-- Arte ilustrada do Mapa Mundial (cartografia anime em pergaminho via AssetRegistry)
local worldMapArtId = AssetRegistry.GetIcon("WorldMapShinobi")
local hasWorldArt = worldMapArtId ~= nil
if worldMapArtId then
	local bgImg = Instance.new("ImageLabel")
	bgImg.Name = "WorldMapArtwork"
	bgImg.Size = UDim2.fromScale(1, 1)
	bgImg.BackgroundTransparency = 1
	bgImg.Image = worldMapArtId
	bgImg.ScaleType = Enum.ScaleType.Stretch
	bgImg.ZIndex = 23
	bgImg.Parent = worldLayer
end

-- Estradas terrestres (só aparecem se não houver arte ilustrada carregada)
if not hasWorldArt then
	addRouteLine(worldLayer, Vector3.new(0, 0, 0), Vector3.new(-215, 0, 0), Color3.fromRGB(186, 162, 122), 3, 0.45, WORLD_BOUNDS)
	addRouteLine(worldLayer, Vector3.new(-215, 0, 0), Vector3.new(-215, 0, -225), Color3.fromRGB(186, 162, 122), 3, 0.45, WORLD_BOUNDS)
	addRouteLine(worldLayer, Vector3.new(0, 0, 0), Vector3.new(255, 0, 10), Color3.fromRGB(186, 162, 122), 3, 0.45, WORLD_BOUNDS)
	addRouteLine(worldLayer, Vector3.new(0, 0, 0), Vector3.new(0, 0, 250), Color3.fromRGB(186, 162, 122), 3, 0.45, WORLD_BOUNDS)
	addRouteLine(worldLayer, Vector3.new(-58, 0, -15), Vector3.new(-560, 0, -20), COLORS.ChakraCyan, 2, 0.62, WORLD_BOUNDS)
	addRouteLine(worldLayer, Vector3.new(-58, 0, -15), Vector3.new(560, 0, -20), COLORS.Gold, 2, 0.62, WORLD_BOUNDS)
	addRouteLine(worldLayer, Vector3.new(-58, 0, -15), Vector3.new(0, 0, -520), COLORS.Success, 2, 0.62, WORLD_BOUNDS)
end

-- Marcadores circulares interativos das regiões (limpos sobre a arte ilustrada, sem quadrados feios!)
for _, region in WorldConfig.Regions do
	if region.Id == "CampoTreinamento7" then
		continue
	end
	local cx, cz = posToScale(region.Center, WORLD_BOUNDS)

	local pinBtn = Instance.new("TextButton")
	pinBtn.Name = "WorldReg_" .. region.Id
	pinBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	pinBtn.Position = UDim2.fromScale(cx, cz)
	pinBtn.Size = UDim2.fromOffset(22, 22)
	pinBtn.BackgroundColor3 = region.AccentColor
	pinBtn.BackgroundTransparency = 0.15
	pinBtn.BorderSizePixel = 0
	pinBtn.Text = ""
	pinBtn.AutoButtonColor = false
	pinBtn.ZIndex = 29
	pinBtn.Parent = worldLayer
	addCorner(pinBtn, 11)
	addStroke(pinBtn, Color3.fromRGB(14, 16, 22), 0.05, 2)

	local pill = Instance.new("Frame")
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.new(0.5, 0, 0, -5)
	pill.Size = UDim2.fromOffset(124, 22)
	pill.BackgroundColor3 = COLORS.PanelBg
	pill.BackgroundTransparency = 0.12
	pill.BorderSizePixel = 0
	pill.ZIndex = 30
	pill.Parent = pinBtn
	addCorner(pill, 6)
	addStroke(pill, region.AccentColor, 0.35, 1)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -6, 1, 0)
	lbl.Position = UDim2.fromOffset(3, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	local shortName = if region.Id == "AldeiaDaFolha" then "Konoha"
		elseif region.Id == "BosqueArvoresGigantes" then "Bosque Gigante"
		elseif region.Id == "FlorestaDaMorte" then "Floresta da Morte"
		elseif region.Id == "AldeiaDaAreia" then "Sunagakure"
		elseif region.Id == "DesfiladeiroPedras" then "Desfiladeiro"
		elseif region.Id == "ClareiraRenegados" then "Clareira Sul"
		else region.Name
	local lvlTag = if region.IsSafeZone then "Segura" else string.format("Nv.%d–%d", region.MinLevel, region.MaxLevel)
	lbl.Text = string.format("%s • %s", shortName, lvlTag)
	lbl.TextSize = 9
	lbl.TextColor3 = COLORS.TextPrimary
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.ZIndex = 31
	lbl.Parent = pill

	pinBtn.Activated:Connect(function()
		selectRegionInspector(region)
	end)
end

-- Camada ZOOM: KONOHA (usa arte ilustrada de Konoha quando carregada no AssetRegistry)
local konohaMapArtId = AssetRegistry.GetIcon("KonohaVillageMap")
local hasKonohaArt = konohaMapArtId ~= nil
if konohaMapArtId then
	local kImg = Instance.new("ImageLabel")
	kImg.Name = "KonohaMapArtwork"
	kImg.Size = UDim2.fromScale(1, 1)
	kImg.BackgroundTransparency = 1
	kImg.Image = konohaMapArtId
	kImg.ScaleType = Enum.ScaleType.Stretch
	kImg.ZIndex = 23
	kImg.Parent = konohaLayer
end

local function addKonohaBlock(pos: Vector3, sizeX: number, sizeZ: number, color: Color3, transp: number, corner: number)
	if hasKonohaArt then
		return
	end
	local cx, cz = posToScale(pos, KONOHA_BOUNDS)
	local sw = sizeX / (KONOHA_BOUNDS.maxX - KONOHA_BOUNDS.minX)
	local sh = sizeZ / (KONOHA_BOUNDS.maxZ - KONOHA_BOUNDS.minZ)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(cx, cz)
	f.Size = UDim2.fromScale(sw, sh)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transp
	f.BorderSizePixel = 0
	f.ZIndex = 24
	f.Parent = konohaLayer
	if corner > 0 then
		addCorner(f, corner)
	end
end

-- Ruas principais de Konoha, Lago da Folha, Campo 7 e Praça Central no Zoom
addKonohaBlock(Vector3.new(0, 0, 0), 150, 12, Color3.fromRGB(162, 146, 118), 0.55, 3) -- Eixo Leste-Oeste
addKonohaBlock(Vector3.new(0, 0, -10), 12, 170, Color3.fromRGB(162, 146, 118), 0.55, 3) -- Eixo Norte-Sul
addKonohaBlock(Vector3.new(-21, 0, -15), 86, 10, Color3.fromRGB(186, 168, 134), 0.45, 3) -- Avenida Comercial
addKonohaBlock(Vector3.new(4, 0, -66), 46, 28, COLORS.ChakraCyan, 0.55, 8) -- Lago da Folha
addKonohaBlock(Vector3.new(4, 0, -118), 110, 16, Color3.fromRGB(146, 86, 62), 0.40, 6) -- Monte dos Kages
addKonohaBlock(Vector3.new(42, 0, 26), 44, 38, COLORS.Success, 0.78, 8) -- Campo de Treinamento 7
addKonohaBlock(Vector3.new(0, 0, 0), 22, 22, COLORS.Gold, 0.65, 20) -- Praça Central

for _, poi in WORLD_POIS do
	if poi.KonohaOnly then
		local px, pz = posToScale(poi.Pos, KONOHA_BOUNDS)
		local pin = Instance.new("Frame")
		pin.AnchorPoint = Vector2.new(0.5, 0.5)
		pin.Position = UDim2.fromScale(px, pz)
		pin.Size = UDim2.fromOffset(10, 10)
		pin.BackgroundColor3 = poi.Color
		pin.BorderSizePixel = 0
		pin.ZIndex = 29
		pin.Parent = konohaLayer
		addCorner(pin, 5)
		addStroke(pin, Color3.fromRGB(10, 12, 18), 0.1, 1.4)

		local pill = Instance.new("TextLabel")
		pill.AnchorPoint = Vector2.new(0.5, 0)
		pill.Position = UDim2.new(0.5, 0, 1, 3)
		pill.Size = UDim2.fromOffset(112, 15)
		pill.BackgroundColor3 = COLORS.PanelBg
		pill.BackgroundTransparency = 0.22
		pill.Font = Enum.Font.GothamBold
		pill.Text = poi.Name
		pill.TextSize = 9
		pill.TextColor3 = COLORS.TextPrimary
		pill.ZIndex = 30
		pill.Parent = pin
		addCorner(pill, 4)
	end
end

local function setViewMode(mode: "World" | "Konoha")
	currentViewMode = mode
	worldLayer.Visible = mode == "World"
	konohaLayer.Visible = mode == "Konoha"
	if mode == "World" then
		btnWorldView.BackgroundColor3 = COLORS.PanelBgTop
		btnWorldView.TextColor3 = COLORS.Gold
		strokeWorldView.Color = COLORS.Gold
		strokeWorldView.Transparency = 0.2
		btnKonohaView.BackgroundColor3 = COLORS.TrackBg
		btnKonohaView.TextColor3 = COLORS.TextMuted
		strokeKonohaView.Color = COLORS.Stroke
		strokeKonohaView.Transparency = 0.7
	else
		btnKonohaView.BackgroundColor3 = COLORS.PanelBgTop
		btnKonohaView.TextColor3 = COLORS.ChakraCyan
		strokeKonohaView.Color = COLORS.ChakraCyan
		strokeKonohaView.Transparency = 0.2
		btnWorldView.BackgroundColor3 = COLORS.TrackBg
		btnWorldView.TextColor3 = COLORS.TextMuted
		strokeWorldView.Color = COLORS.Stroke
		strokeWorldView.Transparency = 0.7
	end
end

btnWorldView.Activated:Connect(function()
	setViewMode("World")
end)
btnKonohaView.Activated:Connect(function()
	setViewMode("Konoha")
end)

-- Inicializa painel lateral com Konoha
for _, r in WorldConfig.Regions do
	if r.Id == "AldeiaDaFolha" then
		selectRegionInspector(r)
		break
	end
end

--------------------------------------------------------------------------------
-- 3. CONTROLE DE ABERTURA [M] & RESPONSIVIDADE
--------------------------------------------------------------------------------

local isFullMapOpen = false

local function setFullMapOpen(open: boolean)
	if isFullMapOpen == open then
		return
	end
	if open then
		if localPlayer:GetAttribute("IsMenuOpen") == true and localPlayer:GetAttribute("ActiveMenu") ~= "WorldMap" then
			return
		end
		isFullMapOpen = true
		fullMapBackdrop.Visible = true
		localPlayer:SetAttribute("ActiveMenu", "WorldMap")
		localPlayer:SetAttribute("IsMenuOpen", true)

		-- Seleciona automaticamente a região atual do jogador e ajusta o zoom se estiver em Konoha
		local char = localPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local reg = WorldConfig.GetRegionAt(root.Position)
			if reg then
				selectRegionInspector(reg)
				if reg.Id == "AldeiaDaFolha" or reg.Id == "CampoTreinamento7" then
					setViewMode("Konoha")
				else
					setViewMode("World")
				end
			end
		end
	else
		isFullMapOpen = false
		fullMapBackdrop.Visible = false
		if localPlayer:GetAttribute("ActiveMenu") == "WorldMap" then
			localPlayer:SetAttribute("ActiveMenu", "")
			localPlayer:SetAttribute("IsMenuOpen", false)
		end
	end
end

openMapBtn.Activated:Connect(function()
	setFullMapOpen(not isFullMapOpen)
end)

fullCloseBtn.Activated:Connect(function()
	setFullMapOpen(false)
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.M then
		if isFullMapOpen then
			setFullMapOpen(false)
		elseif not gameProcessed then
			setFullMapOpen(true)
		end
	elseif input.KeyCode == Enum.KeyCode.Escape and isFullMapOpen then
		setFullMapOpen(false)
	end
end)

localPlayer:GetAttributeChangedSignal("ActiveMenu"):Connect(function()
	local active = tostring(localPlayer:GetAttribute("ActiveMenu") or "")
	if isFullMapOpen and active ~= "WorldMap" then
		isFullMapOpen = false
		fullMapBackdrop.Visible = false
	end
end)

local function updateResponsiveScale()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vp = cam.ViewportSize
	if vp.X <= 0 or vp.Y <= 0 then
		return
	end
	local base = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.58, 1.06)
	minimapScale.Scale = base
	fullMapScale.Scale = math.clamp(math.min((vp.X - 36) / 920, (vp.Y - 36) / 560), 0.55, 1.05)
end

if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
	updateResponsiveScale()
end

--------------------------------------------------------------------------------
-- 4. ATUALIZAÇÃO EM TEMPO REAL (MINIMAPA + MAPA COMPLETO)
--------------------------------------------------------------------------------

local enemyMiniPool: { Frame } = {}
local enemyFullPool: { Frame } = {}

local function getPooledDot(pool: { Frame }, idx: number, parent: Instance, size: number, color: Color3, zIndex: number): Frame
	local dot = pool[idx]
	if not dot then
		dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Size = UDim2.fromOffset(size, size)
		dot.BackgroundColor3 = color
		dot.BorderSizePixel = 0
		dot.ZIndex = zIndex
		dot.Parent = parent
		addCorner(dot, size)
		pool[idx] = dot
	end
	dot.BackgroundColor3 = color
	dot.Visible = true
	return dot
end

local function formatClockTime(clockTime: number): string
	local hours = math.floor(clockTime) % 24
	local mins = math.floor((clockTime - math.floor(clockTime)) * 60)
	return string.format("%02d:%02d", hours, mins)
end

local updateAccum = 0
RunService.Heartbeat:Connect(function(dt: number)
	updateAccum += dt
	if updateAccum < 0.08 then
		return
	end
	updateAccum = 0

	local menuOpen = localPlayer:GetAttribute("IsMenuOpen") == true
	minimapCard.Visible = not menuOpen

	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end

	local pos = root.Position
	local weather = tostring(ReplicatedStorage:GetAttribute("WorldWeather") or "Ensolarado")
	local timeStr = formatClockTime(Lighting.ClockTime)
	local region = WorldConfig.GetRegionAt(pos)
	local regionName = if region then region.Name else "Terras Selvagens"

	miniRegionLabel.Text = string.upper(regionName)
	miniTimeLabel.Text = string.format("%s • %s", timeStr, weather)

	local cam = workspace.CurrentCamera
	local look = if cam then cam.CFrame.LookVector else root.CFrame.LookVector
	miniPlayerArrow.Rotation = math.deg(math.atan2(look.X, -look.Z))

	if minimapCard.Visible then
		local span = MINIMAP_RADIUS_STUDS * 2
		for _, entry in miniRegionBoxes do
			local r = entry.region
			local rx = 0.5 + (r.Center.X - pos.X) / span
			local rz = 0.5 + (r.Center.Z - pos.Z) / span
			entry.frame.Position = UDim2.fromScale(rx, rz)
			entry.frame.Size = UDim2.fromScale(r.Size.X / span, r.Size.Z / span)
		end
		for _, entry in miniPoiDots do
			local px = 0.5 + (entry.poi.Pos.X - pos.X) / span
			local pz = 0.5 + (entry.poi.Pos.Z - pos.Z) / span
			entry.dot.Position = UDim2.fromScale(px, pz)
			entry.dot.Visible = px >= -0.05 and px <= 1.05 and pz >= -0.05 and pz <= 1.05
		end
	end

	local activeBounds = if currentViewMode == "Konoha" then KONOHA_BOUNDS else WORLD_BOUNDS
	local enemies = CollectionService:GetTagged("G2Enemy")
	local miniUsed = 0
	local fullUsed = 0
	local span = MINIMAP_RADIUS_STUDS * 2

	for _, enemy in enemies do
		if enemy:IsA("Model") and enemy.Parent then
			local eRoot = enemy:FindFirstChild("HumanoidRootPart")
			local eHum = enemy:FindFirstChildOfClass("Humanoid")
			if eRoot and eRoot:IsA("BasePart") and eHum and eHum.Health > 0 then
				local isBoss = enemy:GetAttribute("IsEndgameBoss") == true
				local dotColor = if isBoss then COLORS.Purple else COLORS.Danger
				if minimapCard.Visible then
					local ex = 0.5 + (eRoot.Position.X - pos.X) / span
					local ez = 0.5 + (eRoot.Position.Z - pos.Z) / span
					if ex >= 0 and ex <= 1 and ez >= 0 and ez <= 1 then
						miniUsed += 1
						local dot = getPooledDot(enemyMiniPool, miniUsed, miniDotsLayer, if isBoss then 7 else 5, dotColor, 7)
						dot.Position = UDim2.fromScale(ex, ez)
					end
				end
				if isFullMapOpen then
					local fx, fz = posToScale(eRoot.Position, activeBounds)
					if fx >= 0.02 and fx <= 0.98 and fz >= 0.02 and fz <= 0.98 then
						fullUsed += 1
						local dot = getPooledDot(enemyFullPool, fullUsed, fullDynamicLayer, if isBoss then 9 else 6, dotColor, 28)
						dot.Position = UDim2.fromScale(fx, fz)
					end
				end
			end
		end
	end

	for i = miniUsed + 1, #enemyMiniPool do
		enemyMiniPool[i].Visible = false
	end
	for i = fullUsed + 1, #enemyFullPool do
		enemyFullPool[i].Visible = false
	end

	if isFullMapOpen then
		local px, pz = posToScale(pos, activeBounds)
		fullPlayerMarker.Visible = px >= 0.0 and px <= 1.0 and pz >= 0.0 and pz <= 1.0
		fullPlayerMarker.Position = UDim2.fromScale(math.clamp(px, 0.02, 0.98), math.clamp(pz, 0.02, 0.98))
		fullFooter.Text = string.format(
			"%s  •  Pos: (%d, %d)  •  %s (%s)  •  Clique numa região para inspecionar  •  [M] fecha",
			regionName,
			math.round(pos.X),
			math.round(pos.Z),
			timeStr,
			weather
		)
	end
end)
