--!strict
-- WorldMapUI.client.luau
-- Minimapa no canto superior direito + botão [M] + Mapa Completo interativo do Mundo Aberto (Etapa G).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

for _, child in playerGui:GetChildren() do
	if child.Name == "WorldMapUI" then
		child:Destroy()
	end
end

local COLORS = {
	PanelBg = Color3.fromRGB(13, 17, 25),
	PanelBgTop = Color3.fromRGB(22, 28, 40),
	MapBg = Color3.fromRGB(24, 34, 28),
	TrackBg = Color3.fromRGB(25, 31, 44),
	Stroke = Color3.fromRGB(215, 226, 255),
	Gold = Color3.fromRGB(255, 196, 86),
	ChakraCyan = Color3.fromRGB(38, 214, 255),
	Danger = Color3.fromRGB(240, 82, 92),
	Success = Color3.fromRGB(64, 214, 136),
	TextPrimary = Color3.fromRGB(244, 247, 255),
	TextMuted = Color3.fromRGB(165, 178, 204),
}

-- Limites globais do mundo aberto (incluindo instâncias Vale do Fim, Sunagakure e Floresta da Morte)
local WORLD_MIN_X = -700
local WORLD_MAX_X = 700
local WORLD_MIN_Z = -660
local WORLD_MAX_Z = 380
local MINIMAP_RADIUS_STUDS = 165

type PoiDef = {
	Name: string,
	Pos: Vector3,
	Color: Color3,
	Size: number,
}

local WORLD_POIS: { PoiDef } = {
	{ Name = "Praça Central", Pos = Vector3.new(0, 0, 0), Color = COLORS.Gold, Size = 9 },
	{ Name = "Portão Principal", Pos = Vector3.new(-68, 0, -6), Color = Color3.fromRGB(92, 212, 134), Size = 8 },
	{ Name = "Ramen Ichiraku", Pos = Vector3.new(-22, 0, 16), Color = Color3.fromRGB(255, 168, 72), Size = 7 },
	{ Name = "Lago da Folha", Pos = Vector3.new(4, 0, -66), Color = COLORS.ChakraCyan, Size = 8 },
	{ Name = "Sensei / Campo 7", Pos = Vector3.new(48, 0, 34), Color = Color3.fromRGB(118, 240, 162), Size = 9 },
	{ Name = "Arena Escalada", Pos = Vector3.new(0, 0, 74), Color = Color3.fromRGB(200, 186, 152), Size = 7 },
	{ Name = "Mirante Pagode", Pos = Vector3.new(112, 0, 12), Color = Color3.fromRGB(240, 182, 108), Size = 7 },
	{ Name = "Bosque Gigante", Pos = Vector3.new(-242, 0, -254), Color = Color3.fromRGB(64, 224, 182), Size = 8 },
	{ Name = "Ruínas Sul", Pos = Vector3.new(0, 0, 240), Color = COLORS.Danger, Size = 8 },
	{ Name = "Guia de Viagem", Pos = Vector3.new(-58, 0, -15), Color = COLORS.ChakraCyan, Size = 8 },
	{ Name = "Vale do Fim", Pos = Vector3.new(-560, 0, -20), Color = Color3.fromRGB(92, 196, 255), Size = 10 },
	{ Name = "Sunagakure (Areia)", Pos = Vector3.new(560, 0, -20), Color = Color3.fromRGB(244, 198, 102), Size = 10 },
	{ Name = "Floresta da Morte", Pos = Vector3.new(0, 0, -520), Color = Color3.fromRGB(122, 214, 96), Size = 10 },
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

-- Rosa dos ventos discreta (Norte)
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

-- Camadas dinâmicas do Minimapa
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

-- Marcador central do jogador no Minimapa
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

-- Botão que abre o Mapa Completo [M]
local openMapBtn = Instance.new("TextButton")
openMapBtn.Name = "OpenFullMapButton"
openMapBtn.AnchorPoint = Vector2.new(0.5, 1)
openMapBtn.Position = UDim2.new(0.5, 0, 1, -6)
openMapBtn.Size = UDim2.new(1, -16, 0, 26)
openMapBtn.BackgroundColor3 = COLORS.TrackBg
openMapBtn.BorderSizePixel = 0
openMapBtn.AutoButtonColor = false
openMapBtn.Font = Enum.Font.GothamBold
openMapBtn.Text = "MAPA COMPLETO  [M]"
openMapBtn.TextSize = 10
openMapBtn.TextColor3 = COLORS.ChakraCyan
openMapBtn.Parent = minimapCard
addCorner(openMapBtn, 6)
addStroke(openMapBtn, COLORS.ChakraCyan, 0.45, 1)

-- Blocos de região no Minimapa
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

-- POIs no Minimapa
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
-- 2. MAPA COMPLETO MODAL [M]
--------------------------------------------------------------------------------

local fullMapBackdrop = Instance.new("Frame")
fullMapBackdrop.Name = "FullMapBackdrop"
fullMapBackdrop.Size = UDim2.fromScale(1, 1)
fullMapBackdrop.BackgroundColor3 = Color3.fromRGB(6, 8, 12)
fullMapBackdrop.BackgroundTransparency = 0.35
fullMapBackdrop.BorderSizePixel = 0
fullMapBackdrop.Visible = false
fullMapBackdrop.ZIndex = 20
fullMapBackdrop.Parent = screenGui

local fullMapPanel = Instance.new("Frame")
fullMapPanel.Name = "FullMapPanel"
fullMapPanel.AnchorPoint = Vector2.new(0.5, 0.5)
fullMapPanel.Position = UDim2.fromScale(0.5, 0.5)
fullMapPanel.Size = UDim2.fromOffset(760, 520)
fullMapPanel.BackgroundColor3 = COLORS.PanelBg
fullMapPanel.BackgroundTransparency = 0.04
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
fullTitle.Size = UDim2.new(1, -160, 0, 24)
fullTitle.BackgroundTransparency = 1
fullTitle.Font = Enum.Font.GothamBold
fullTitle.Text = "MAPA DO MUNDO • RED CLOUD CHRONICLES"
fullTitle.TextSize = 15
fullTitle.TextColor3 = COLORS.Gold
fullTitle.TextXAlignment = Enum.TextXAlignment.Left
fullTitle.ZIndex = 22
fullTitle.Parent = fullMapPanel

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

local fullCanvas = Instance.new("Frame")
fullCanvas.Name = "FullMapCanvas"
fullCanvas.Position = UDim2.fromOffset(18, 46)
fullCanvas.Size = UDim2.new(1, -36, 1, -92)
fullCanvas.BackgroundColor3 = COLORS.MapBg
fullCanvas.BorderSizePixel = 0
fullCanvas.ClipsDescendants = true
fullCanvas.ZIndex = 22
fullCanvas.Parent = fullMapPanel
addCorner(fullCanvas, 9)
addStroke(fullCanvas, COLORS.Stroke, 0.75, 1)

local function worldToFullScale(pos: Vector3): (number, number)
	local sx = (pos.X - WORLD_MIN_X) / (WORLD_MAX_X - WORLD_MIN_X)
	local sz = (pos.Z - WORLD_MIN_Z) / (WORLD_MAX_Z - WORLD_MIN_Z)
	return math.clamp(sx, 0.02, 0.98), math.clamp(sz, 0.02, 0.98)
end

-- Desenha as regiões no Mapa Completo
for _, region in WorldConfig.Regions do
	local cx, cz = worldToFullScale(region.Center)
	local sw = region.Size.X / (WORLD_MAX_X - WORLD_MIN_X)
	local sh = region.Size.Z / (WORLD_MAX_Z - WORLD_MIN_Z)

	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(cx, cz)
	box.Size = UDim2.fromScale(sw, sh)
	box.BackgroundColor3 = region.AccentColor
	box.BackgroundTransparency = 0.80
	box.BorderSizePixel = 0
	box.ZIndex = 23 + math.floor(region.Priority * 0.1)
	box.Parent = fullCanvas
	addCorner(box, 8)
	addStroke(box, region.AccentColor, 0.35, 1.3)

	local lbl = Instance.new("TextLabel")
	lbl.AnchorPoint = Vector2.new(0.5, 0)
	lbl.Position = UDim2.new(0.5, 0, 0, 4)
	lbl.Size = UDim2.new(1, -8, 0, 26)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	local tag = if region.IsSafeZone then "Zona Segura" else string.format("Nv. %d–%d", region.MinLevel, region.MaxLevel)
	lbl.Text = string.format("%s\n(%s)", region.Name, tag)
	lbl.TextSize = 10
	lbl.TextColor3 = COLORS.TextPrimary
	lbl.TextStrokeTransparency = 0.35
	lbl.TextWrapped = true
	lbl.ZIndex = 26
	lbl.Parent = box
end

-- Desenha POIs no Mapa Completo
for _, poi in WORLD_POIS do
	local px, pz = worldToFullScale(poi.Pos)
	local pin = Instance.new("Frame")
	pin.AnchorPoint = Vector2.new(0.5, 0.5)
	pin.Position = UDim2.fromScale(px, pz)
	pin.Size = UDim2.fromOffset(poi.Size, poi.Size)
	pin.BackgroundColor3 = poi.Color
	pin.BorderSizePixel = 0
	pin.ZIndex = 28
	pin.Parent = fullCanvas
	addCorner(pin, poi.Size)
	addStroke(pin, Color3.fromRGB(14, 16, 22), 0.15, 1)

	local tag = Instance.new("TextLabel")
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Position = UDim2.new(0.5, 0, 1, 2)
	tag.Size = UDim2.fromOffset(100, 12)
	tag.BackgroundTransparency = 1
	tag.Font = Enum.Font.GothamMedium
	tag.Text = poi.Name
	tag.TextSize = 9
	tag.TextColor3 = COLORS.TextPrimary
	tag.TextStrokeTransparency = 0.3
	tag.ZIndex = 28
	tag.Parent = pin
end

local fullDynamicLayer = Instance.new("Frame")
fullDynamicLayer.Size = UDim2.fromScale(1, 1)
fullDynamicLayer.BackgroundTransparency = 1
fullDynamicLayer.ZIndex = 30
fullDynamicLayer.Parent = fullCanvas

local fullPlayerMarker = Instance.new("Frame")
fullPlayerMarker.AnchorPoint = Vector2.new(0.5, 0.5)
fullPlayerMarker.Size = UDim2.fromOffset(12, 12)
fullPlayerMarker.BackgroundColor3 = COLORS.Gold
fullPlayerMarker.BorderSizePixel = 0
fullPlayerMarker.ZIndex = 32
fullPlayerMarker.Parent = fullCanvas
addCorner(fullPlayerMarker, 6)
addStroke(fullPlayerMarker, Color3.fromRGB(12, 14, 20), 0.1, 2)

local fullPlayerTag = Instance.new("TextLabel")
fullPlayerTag.AnchorPoint = Vector2.new(0.5, 1)
fullPlayerTag.Position = UDim2.new(0.5, 0, 0, -2)
fullPlayerTag.Size = UDim2.fromOffset(56, 13)
fullPlayerTag.BackgroundColor3 = COLORS.PanelBg
fullPlayerTag.BackgroundTransparency = 0.18
fullPlayerTag.Font = Enum.Font.GothamBold
fullPlayerTag.Text = "VOCÊ"
fullPlayerTag.TextSize = 9
fullPlayerTag.TextColor3 = COLORS.Gold
fullPlayerTag.ZIndex = 33
fullPlayerTag.Parent = fullPlayerMarker
addCorner(fullPlayerTag, 4)

local fullFooter = Instance.new("TextLabel")
fullFooter.AnchorPoint = Vector2.new(0, 1)
fullFooter.Position = UDim2.new(0, 18, 1, -12)
fullFooter.Size = UDim2.new(1, -36, 0, 24)
fullFooter.BackgroundTransparency = 1
fullFooter.Font = Enum.Font.GothamMedium
fullFooter.Text = "Dourado: Você  •  Vermelho: Inimigos  •  Verde: Sensei/Portão  •  Pressione [M] ou [Esc] para fechar"
fullFooter.TextSize = 11
fullFooter.TextColor3 = COLORS.TextMuted
fullFooter.TextXAlignment = Enum.TextXAlignment.Left
fullFooter.ZIndex = 22
fullFooter.Parent = fullMapPanel

--------------------------------------------------------------------------------
-- 3. CONTROLE DE ABERTURA [M] & RESPONSIVIDADE
--------------------------------------------------------------------------------

local isFullMapOpen = false

local function setFullMapOpen(open: boolean)
	if isFullMapOpen == open then
		return
	end
	if open then
		-- Não abre por cima de outro menu modal (Menu Inicial, Customização, Inventário, etc.)
		if localPlayer:GetAttribute("IsMenuOpen") == true and localPlayer:GetAttribute("ActiveMenu") ~= "WorldMap" then
			return
		end
		isFullMapOpen = true
		fullMapBackdrop.Visible = true
		localPlayer:SetAttribute("ActiveMenu", "WorldMap")
		localPlayer:SetAttribute("IsMenuOpen", true)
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
	fullMapScale.Scale = math.clamp(math.min((vp.X - 40) / 760, (vp.Y - 40) / 520), 0.55, 1.05)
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

	-- Atualiza orientação da seta do jogador no Minimapa
	local cam = workspace.CurrentCamera
	local look = if cam then cam.CFrame.LookVector else root.CFrame.LookVector
	local yawDeg = math.deg(math.atan2(look.X, -look.Z))
	miniPlayerArrow.Rotation = yawDeg

	-- Atualiza regiões e POIs no Minimapa (centrado no jogador)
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

	-- Atualiza inimigos no Minimapa e no Mapa Completo
	local enemies = CollectionService:GetTagged("G2Enemy")
	local miniUsed = 0
	local fullUsed = 0
	local span = MINIMAP_RADIUS_STUDS * 2

	for _, enemy in enemies do
		if enemy:IsA("Model") and enemy.Parent then
			local eRoot = enemy:FindFirstChild("HumanoidRootPart")
			local eHum = enemy:FindFirstChildOfClass("Humanoid")
			if eRoot and eRoot:IsA("BasePart") and eHum and eHum.Health > 0 then
				if minimapCard.Visible then
					local ex = 0.5 + (eRoot.Position.X - pos.X) / span
					local ez = 0.5 + (eRoot.Position.Z - pos.Z) / span
					if ex >= 0 and ex <= 1 and ez >= 0 and ez <= 1 then
						miniUsed += 1
						local dot = getPooledDot(enemyMiniPool, miniUsed, miniDotsLayer, 5, COLORS.Danger, 7)
						dot.Position = UDim2.fromScale(ex, ez)
					end
				end
				if isFullMapOpen then
					fullUsed += 1
					local fx, fz = worldToFullScale(eRoot.Position)
					local dot = getPooledDot(enemyFullPool, fullUsed, fullDynamicLayer, 7, COLORS.Danger, 31)
					dot.Position = UDim2.fromScale(fx, fz)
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
		local px, pz = worldToFullScale(pos)
		fullPlayerMarker.Position = UDim2.fromScale(px, pz)
		fullFooter.Text = string.format(
			"%s  •  Pos: (%d, %d)  •  %s (%s)  •  [M] ou [Esc] para fechar",
			regionName,
			math.round(pos.X),
			math.round(pos.Z),
			timeStr,
			weather
		)
	end
end)
