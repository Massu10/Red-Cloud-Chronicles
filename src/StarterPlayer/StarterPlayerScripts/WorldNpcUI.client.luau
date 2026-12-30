--!strict
-- WorldNpcUI.client.luau
-- Interface interativa para Lojistas em Ryō, NPCs de Missão (Rank C/B/A/S),
-- NPCs Viajantes (Viagem entre Instâncias/Mapas) e diálogos de aldeões.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

for _, child in playerGui:GetChildren() do
	if child.Name == "WorldNpcUI" then
		child:Destroy()
	end
end

local COLORS = {
	PanelBg = Color3.fromRGB(13, 17, 25),
	CardBg = Color3.fromRGB(22, 28, 40),
	TrackBg = Color3.fromRGB(28, 35, 50),
	Gold = Color3.fromRGB(255, 196, 86),
	Cyan = Color3.fromRGB(38, 214, 255),
	Success = Color3.fromRGB(64, 214, 136),
	Danger = Color3.fromRGB(238, 82, 92),
	TextPrimary = Color3.fromRGB(244, 247, 255),
	TextMuted = Color3.fromRGB(165, 178, 204),
}

local function addCorner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function addStroke(parent: Instance, color: Color3, transp: number, thick: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Transparency = transp
	s.Thickness = thick or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "WorldNpcUI"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 25
screenGui.Enabled = false
screenGui.Parent = playerGui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(580, 400)
panel.BackgroundColor3 = COLORS.PanelBg
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Parent = screenGui
addCorner(panel, 12)
addStroke(panel, COLORS.Gold, 0.35, 1.4)

local titleLbl = Instance.new("TextLabel")
titleLbl.Position = UDim2.fromOffset(16, 10)
titleLbl.Size = UDim2.new(1, -130, 0, 22)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.Text = "NPC SHINOBI"
titleLbl.TextSize = 14
titleLbl.TextColor3 = COLORS.Gold
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = panel

local subLbl = Instance.new("TextLabel")
subLbl.Position = UDim2.fromOffset(16, 32)
subLbl.Size = UDim2.new(1, -130, 0, 16)
subLbl.BackgroundTransparency = 1
subLbl.Font = Enum.Font.GothamMedium
subLbl.Text = ""
subLbl.TextSize = 10
subLbl.TextColor3 = COLORS.TextMuted
subLbl.TextXAlignment = Enum.TextXAlignment.Left
subLbl.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -14, 0, 10)
closeBtn.Size = UDim2.fromOffset(92, 28)
closeBtn.BackgroundColor3 = Color3.fromRGB(58, 24, 32)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "Fechar [Esc]"
closeBtn.TextSize = 10
closeBtn.TextColor3 = COLORS.Danger
closeBtn.Parent = panel
addCorner(closeBtn, 6)

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(16, 56)
scroll.Size = UDim2.new(1, -32, 1, -92)
scroll.BackgroundColor3 = COLORS.CardBg
scroll.BackgroundTransparency = 0.25
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.fromOffset(0, 0)
scroll.Parent = panel
addCorner(scroll, 8)
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 10)
pad.PaddingBottom = UDim.new(0, 10)
pad.PaddingLeft = UDim.new(0, 10)
pad.PaddingRight = UDim.new(0, 10)
pad.Parent = scroll
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 8)
list.Parent = scroll

local noticeLbl = Instance.new("TextLabel")
noticeLbl.AnchorPoint = Vector2.new(0.5, 1)
noticeLbl.Position = UDim2.new(0.5, 0, 1, -8)
noticeLbl.Size = UDim2.new(1, -32, 0, 22)
noticeLbl.BackgroundTransparency = 1
noticeLbl.Font = Enum.Font.GothamBold
noticeLbl.Text = ""
noticeLbl.TextSize = 11
noticeLbl.TextColor3 = COLORS.Gold
noticeLbl.Parent = panel

local worldNpcRemote: RemoteEvent? = nil
local currentPayload: any = nil

local function closePanel()
	screenGui.Enabled = false
	if localPlayer:GetAttribute("ActiveMenu") == "WorldNpc" then
		localPlayer:SetAttribute("ActiveMenu", "")
		localPlayer:SetAttribute("IsMenuOpen", false)
	end
end

closeBtn.Activated:Connect(closePanel)
UserInputService.InputBegan:Connect(function(input: InputObject)
	if screenGui.Enabled and input.KeyCode == Enum.KeyCode.Escape then
		closePanel()
	end
end)

local function addRow(title: string, desc: string, btnText: string, accent: Color3, onClick: () -> ())
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 62)
	card.BackgroundColor3 = COLORS.TrackBg
	card.BorderSizePixel = 0
	card.Parent = scroll
	addCorner(card, 7)
	addStroke(card, accent, 0.55, 1)

	local t = Instance.new("TextLabel")
	t.Position = UDim2.fromOffset(10, 6)
	t.Size = UDim2.new(1, -142, 0, 18)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.Text = title
	t.TextSize = 12
	t.TextColor3 = COLORS.TextPrimary
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextTruncate = Enum.TextTruncate.AtEnd
	t.Parent = card

	local d = Instance.new("TextLabel")
	d.Position = UDim2.fromOffset(10, 25)
	d.Size = UDim2.new(1, -142, 0, 32)
	d.BackgroundTransparency = 1
	d.Font = Enum.Font.GothamMedium
	d.Text = desc
	d.TextSize = 10
	d.TextColor3 = COLORS.TextMuted
	d.TextXAlignment = Enum.TextXAlignment.Left
	d.TextYAlignment = Enum.TextYAlignment.Top
	d.TextWrapped = true
	d.Parent = card

	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, -10, 0.5, 0)
	btn.Size = UDim2.fromOffset(120, 34)
	btn.BackgroundColor3 = COLORS.PanelBg
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.Text = btnText
	btn.TextSize = 11
	btn.TextColor3 = accent
	btn.Parent = card
	addCorner(btn, 6)
	addStroke(btn, accent, 0.35, 1)
	btn.Activated:Connect(onClick)
end

local function renderPayload(payload: any)
	for _, c in scroll:GetChildren() do
		if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
			c:Destroy()
		end
	end

	local kind = tostring(payload.kind or "")
	local param = tostring(payload.param or "")
	local ryo = tonumber(localPlayer:GetAttribute("Ryo")) or 0
	titleLbl.Text = tostring(payload.title or "NPC")
	subLbl.Text = string.format("%s  •  Seu Ryō: ¥ %d", tostring(payload.subtitle or ""), ryo)

	if kind == "Shop" then
		for _, item in WorldConfig.RyoShopItems do
			if item.ShopCategory == param then
				addRow(
					item.Name,
					item.Desc .. string.format("\nPreço: ¥ %d Ryō", item.PriceRyo),
					"Comprar ¥" .. tostring(item.PriceRyo),
					COLORS.Gold,
					function()
						if worldNpcRemote then
							worldNpcRemote:FireServer("BuyRyoItem", item.Id, param)
						end
					end
				)
			end
		end
	elseif kind == "Mission" then
		local kills = tonumber(localPlayer:GetAttribute("Mission_G2_EnemyKills")) or 0
		for _, m in WorldConfig.WorldMissions do
			if m.GiverId == param then
				local ready = kills >= m.Goal
				addRow(
					m.Name,
					string.format("%s\nProgresso: %d/%d • Nv. %d+ • +%d XP • +¥ %d", m.Desc, kills, m.Goal, m.MinLevel, m.Xp, m.Ryo),
					if ready then "Concluir" else "Em progresso",
					if ready then COLORS.Success else COLORS.Cyan,
					function()
						if worldNpcRemote then
							worldNpcRemote:FireServer("CompleteWorldMission", m.Id)
						end
					end
				)
			end
		end
	elseif kind == "Travel" then
		for _, dest in WorldConfig.TravelDestinations do
			local isHere = dest.Id == param
			addRow(
				dest.Name,
				string.format("%s — %s", dest.RegionType, dest.Desc),
				if isHere then "Você está aqui" else "Viajar",
				dest.AccentColor,
				function()
					if not isHere and worldNpcRemote then
						worldNpcRemote:FireServer("TravelTo", dest.Id)
						closePanel()
					end
				end
			)
		end
	elseif kind == "Dialogue" then
		local box = Instance.new("TextLabel")
		box.Size = UDim2.new(1, 0, 0, 120)
		box.BackgroundColor3 = COLORS.TrackBg
		box.BorderSizePixel = 0
		box.Font = Enum.Font.GothamMedium
		box.Text = '"' .. param .. '"'
		box.TextSize = 13
		box.TextColor3 = COLORS.TextPrimary
		box.TextWrapped = true
		box.Parent = scroll
		addCorner(box, 8)
	end
end

task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotes then
		return
	end
	local rem = remotes:WaitForChild("WorldNpcAction", 15)
	if not rem or not rem:IsA("RemoteEvent") then
		return
	end
	worldNpcRemote = rem
	rem.OnClientEvent:Connect(function(action: any, payload: any)
		if action == "Open" and typeof(payload) == "table" then
			currentPayload = payload
			noticeLbl.Text = ""
			renderPayload(payload)
			screenGui.Enabled = true
			localPlayer:SetAttribute("ActiveMenu", "WorldNpc")
			localPlayer:SetAttribute("IsMenuOpen", true)
		elseif action == "Notice" and typeof(payload) == "table" then
			noticeLbl.Text = tostring(payload.Message or "")
			noticeLbl.TextColor3 = if payload.IsError == true then COLORS.Danger else COLORS.Success
			if currentPayload and screenGui.Enabled then
				renderPayload(currentPayload)
			end
		end
	end)
end)
