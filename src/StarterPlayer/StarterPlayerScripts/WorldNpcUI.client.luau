--!strict
-- WorldNpcUI.client.luau
-- Interface unificada de NPCs:
-- - Missões (Sensei Rank D, Kakashi C/B, Jiraiya A, Ancião S) com fluxo real Aceitar -> Rastrear -> Entregar
-- - Lojistas em Ryō (Teuchi Ichiraku, Tenten Armas, Mercador Suna) com sincronia imediata no [I]
-- - Viajantes entre Instâncias e Diálogos

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local AssetRegistry = require(SharedFolder:WaitForChild("AssetRegistry"))
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))
local QuestConfig = require(SharedFolder:WaitForChild("QuestConfig"))
local BossAndEnemyConfig = require(SharedFolder:WaitForChild("BossAndEnemyConfig"))
local EndgameConfig = require(SharedFolder:WaitForChild("EndgameConfig"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

for _, child in playerGui:GetChildren() do
	if child.Name == "WorldNpcUI" or child.Name == "G2MissionUI" then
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

local function readActiveQuests(): { [string]: number }
	local raw = localPlayer:GetAttribute("ActiveQuestsJson")
	if typeof(raw) == "string" and raw ~= "" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and typeof(decoded) == "table" then
			return decoded
		end
	end
	return {}
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "WorldNpcUI"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 25
screenGui.Enabled = false
screenGui.Parent = playerGui

local backdrop = Instance.new("TextButton")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(6, 8, 13)
backdrop.BackgroundTransparency = 0.42
backdrop.BorderSizePixel = 0
backdrop.AutoButtonColor = false
backdrop.Text = ""
backdrop.Parent = screenGui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(660, 450)
panel.BackgroundColor3 = COLORS.PanelBg
panel.BackgroundTransparency = 0.04
panel.BorderSizePixel = 0
panel.ClipsDescendants = true
panel.Parent = screenGui
addCorner(panel, 12)
addStroke(panel, COLORS.Gold, 0.35, 1.4)

local topRibbon = Instance.new("Frame")
topRibbon.Size = UDim2.new(1, 0, 0, 3)
topRibbon.BackgroundColor3 = COLORS.Gold
topRibbon.BorderSizePixel = 0
topRibbon.Parent = panel
local ribbonGrad = Instance.new("UIGradient")
ribbonGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 42, 54)),
	ColorSequenceKeypoint.new(0.5, COLORS.Gold),
	ColorSequenceKeypoint.new(1, COLORS.Cyan),
})
ribbonGrad.Parent = topRibbon

local roleIconBox = Instance.new("Frame")
roleIconBox.Position = UDim2.fromOffset(16, 12)
roleIconBox.Size = UDim2.fromOffset(38, 38)
roleIconBox.BackgroundColor3 = COLORS.TrackBg
roleIconBox.BorderSizePixel = 0
roleIconBox.Parent = panel
addCorner(roleIconBox, 8)
addStroke(roleIconBox, COLORS.Gold, 0.35, 1)

local roleIconImg = Instance.new("ImageLabel")
roleIconImg.Position = UDim2.fromOffset(4, 4)
roleIconImg.Size = UDim2.new(1, -8, 1, -8)
roleIconImg.BackgroundTransparency = 1
roleIconImg.ScaleType = Enum.ScaleType.Fit
roleIconImg.Image = AssetRegistry.GetIcon("HudQuests") or ""
roleIconImg.Parent = roleIconBox

local titleLbl = Instance.new("TextLabel")
titleLbl.Position = UDim2.fromOffset(64, 12)
titleLbl.Size = UDim2.new(1, -300, 0, 20)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.Text = "NPC SHINOBI"
titleLbl.TextSize = 15
titleLbl.TextColor3 = COLORS.Gold
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
titleLbl.Parent = panel

local subLbl = Instance.new("TextLabel")
subLbl.Position = UDim2.fromOffset(64, 33)
subLbl.Size = UDim2.new(1, -300, 0, 16)
subLbl.BackgroundTransparency = 1
subLbl.Font = Enum.Font.GothamMedium
subLbl.Text = ""
subLbl.TextSize = 10
subLbl.TextColor3 = COLORS.TextMuted
subLbl.TextXAlignment = Enum.TextXAlignment.Left
subLbl.TextTruncate = Enum.TextTruncate.AtEnd
subLbl.Parent = panel

local ryoPill = Instance.new("Frame")
ryoPill.AnchorPoint = Vector2.new(1, 0)
ryoPill.Position = UDim2.new(1, -112, 0, 14)
ryoPill.Size = UDim2.fromOffset(108, 28)
ryoPill.BackgroundColor3 = COLORS.TrackBg
ryoPill.BorderSizePixel = 0
ryoPill.Parent = panel
addCorner(ryoPill, 7)
addStroke(ryoPill, COLORS.Gold, 0.45, 1)

local ryoIcon = Instance.new("ImageLabel")
ryoIcon.AnchorPoint = Vector2.new(0, 0.5)
ryoIcon.Position = UDim2.new(0, 6, 0.5, 0)
ryoIcon.Size = UDim2.fromOffset(18, 18)
ryoIcon.BackgroundTransparency = 1
ryoIcon.ScaleType = Enum.ScaleType.Fit
ryoIcon.Image = AssetRegistry.GetIcon("CurrencyRyo") or ""
ryoIcon.Parent = ryoPill

local ryoPillLbl = Instance.new("TextLabel")
ryoPillLbl.Position = UDim2.fromOffset(28, 0)
ryoPillLbl.Size = UDim2.new(1, -34, 1, 0)
ryoPillLbl.BackgroundTransparency = 1
ryoPillLbl.Font = Enum.Font.GothamBlack
ryoPillLbl.Text = "¥ 0"
ryoPillLbl.TextSize = 12
ryoPillLbl.TextColor3 = COLORS.Gold
ryoPillLbl.TextXAlignment = Enum.TextXAlignment.Right
ryoPillLbl.Parent = ryoPill

local resetStatsBtn = Instance.new("TextButton")
resetStatsBtn.AnchorPoint = Vector2.new(1, 0)
resetStatsBtn.Position = UDim2.new(1, -228, 0, 14)
resetStatsBtn.Size = UDim2.fromOffset(112, 28)
resetStatsBtn.BackgroundColor3 = Color3.fromRGB(48, 30, 38)
resetStatsBtn.BorderSizePixel = 0
resetStatsBtn.Font = Enum.Font.GothamBold
resetStatsBtn.Text = "Resetar Stats"
resetStatsBtn.TextSize = 10
resetStatsBtn.TextColor3 = COLORS.Gold
resetStatsBtn.Visible = false
resetStatsBtn.Parent = panel
addCorner(resetStatsBtn, 7)
addStroke(resetStatsBtn, COLORS.Gold, 0.55, 1)

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -14, 0, 14)
closeBtn.Size = UDim2.fromOffset(90, 28)
closeBtn.BackgroundColor3 = Color3.fromRGB(58, 24, 32)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "Fechar [Esc]"
closeBtn.TextSize = 10
closeBtn.TextColor3 = COLORS.Danger
closeBtn.Parent = panel
addCorner(closeBtn, 7)
addStroke(closeBtn, COLORS.Danger, 0.45, 1)

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(16, 60)
scroll.Size = UDim2.new(1, -32, 1, -96)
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
local questRemote: RemoteEvent? = nil
local inventoryRemote: RemoteEvent? = nil
local currentPayload: any = nil

local function closePanel()
	screenGui.Enabled = false
	if localPlayer:GetAttribute("ActiveMenu") == "WorldNpc" then
		localPlayer:SetAttribute("ActiveMenu", "")
		localPlayer:SetAttribute("IsMenuOpen", false)
	end
end

closeBtn.Activated:Connect(closePanel)
backdrop.Activated:Connect(closePanel)
resetStatsBtn.Activated:Connect(function()
	if inventoryRemote then
		inventoryRemote:FireServer("ResetStats")
		noticeLbl.Text = "Atributos resetados pelo Sensei!"
		noticeLbl.TextColor3 = COLORS.Success
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject)
	if screenGui.Enabled and input.KeyCode == Enum.KeyCode.Escape then
		closePanel()
	end
end)

local function addRow(title: string, desc: string, btnText: string, accent: Color3, onClick: () -> (), secondaryText: string?, onSecondary: (() -> ())?)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 72)
	card.BackgroundColor3 = COLORS.TrackBg
	card.BackgroundTransparency = 0.1
	card.BorderSizePixel = 0
	card.Parent = scroll
	addCorner(card, 8)
	addStroke(card, accent, 0.55, 1)

	local accentBar = Instance.new("Frame")
	accentBar.Position = UDim2.fromOffset(6, 8)
	accentBar.Size = UDim2.new(0, 4, 1, -16)
	accentBar.BackgroundColor3 = accent
	accentBar.BorderSizePixel = 0
	accentBar.Parent = card
	addCorner(accentBar, 2)

	local rightSpace = if secondaryText then 224 else 152

	local t = Instance.new("TextLabel")
	t.Position = UDim2.fromOffset(18, 7)
	t.Size = UDim2.new(1, -rightSpace, 0, 18)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.Text = title
	t.TextSize = 13
	t.TextColor3 = COLORS.TextPrimary
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextTruncate = Enum.TextTruncate.AtEnd
	t.Parent = card

	local d = Instance.new("TextLabel")
	d.Position = UDim2.fromOffset(18, 27)
	d.Size = UDim2.new(1, -rightSpace, 0, 38)
	d.BackgroundTransparency = 1
	d.Font = Enum.Font.GothamMedium
	d.Text = desc
	d.TextSize = 11
	d.TextColor3 = COLORS.TextMuted
	d.TextXAlignment = Enum.TextXAlignment.Left
	d.TextYAlignment = Enum.TextYAlignment.Top
	d.TextWrapped = true
	d.Parent = card

	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, -10, 0.5, 0)
	btn.Size = UDim2.fromOffset(118, 34)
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

	if secondaryText and onSecondary then
		local sec = Instance.new("TextButton")
		sec.AnchorPoint = Vector2.new(1, 0.5)
		sec.Position = UDim2.new(1, -134, 0.5, 0)
		sec.Size = UDim2.fromOffset(72, 30)
		sec.BackgroundColor3 = Color3.fromRGB(52, 24, 30)
		sec.BorderSizePixel = 0
		sec.Font = Enum.Font.GothamBold
		sec.Text = secondaryText
		sec.TextSize = 10
		sec.TextColor3 = COLORS.Danger
		sec.Parent = card
		addCorner(sec, 6)
		sec.Activated:Connect(onSecondary)
	end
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
	local level = tonumber(localPlayer:GetAttribute("Level")) or 1
	local weatherEffect = tostring(ReplicatedStorage:GetAttribute("WorldWeatherEffect") or "")
	titleLbl.Text = tostring(payload.title or "NPC")
	ryoPillLbl.Text = string.format("¥ %d", ryo)
	subLbl.Text = string.format(
		"%s  •  Nv. %d%s",
		tostring(payload.subtitle or ""),
		level,
		if weatherEffect ~= "" then ("  •  " .. weatherEffect) else ""
	)
	resetStatsBtn.Visible = payload.canResetStats == true

	local iconKey = if kind == "Shop"
		then "Shop"
		elseif kind == "Travel" then "HudMap"
		elseif kind == "Simulator" then "HudEndgame"
		else "HudQuests"
	roleIconImg.Image = AssetRegistry.GetIcon(iconKey) or ""

	if kind == "Shop" then
		for _, item in WorldConfig.RyoShopItems do
			if item.ShopCategory == param then
				local canAfford = ryo >= item.PriceRyo
				addRow(
					item.Name,
					item.Desc .. string.format("\nPreço: ¥ %d Ryō%s", item.PriceRyo, if canAfford then "" else "  •  Saldo insuficiente"),
					if canAfford then ("Comprar ¥" .. tostring(item.PriceRyo)) else ("¥ " .. tostring(item.PriceRyo)),
					if canAfford then COLORS.Gold else COLORS.Danger,
					function()
						if worldNpcRemote then
							worldNpcRemote:FireServer("BuyRyoItem", item.Id, param)
						end
					end
				)
			end
		end
	elseif kind == "Mission" then
		local activeQuests = readActiveQuests()
		local giverQuests = QuestConfig.GetQuestsForGiver(param)
		for _, q in giverQuests do
			local prog = activeQuests[q.Id]
			local isAccepted = prog ~= nil
			local isReady = isAccepted and prog >= q.Goal
			local locked = level < q.MinLevel

			local statusLine = if isReady
				then string.format("CONCLUÍDA (%d/%d) • +%d XP • +¥ %d", prog, q.Goal, q.Xp, q.Ryo)
				elseif isAccepted then string.format("Em progresso: %d/%d • +%d XP • +¥ %d", prog, q.Goal, q.Xp, q.Ryo)
				elseif locked then string.format("Requer Nv. %d • +%d XP • +¥ %d", q.MinLevel, q.Xp, q.Ryo)
				else string.format("Disponível (Nv. %d+) • +%d XP • +¥ %d", q.MinLevel, q.Xp, q.Ryo)

			local btnText = if isReady then "Entregar" elseif isAccepted then "Ativa" elseif locked then "Bloqueada" else "Aceitar"
			local accent = if isReady then COLORS.Success elseif isAccepted then COLORS.Cyan elseif locked then COLORS.Danger else COLORS.Gold

			addRow(
				string.format("[Rank %s] %s", q.Rank, q.Name),
				q.Desc .. "\n" .. statusLine,
				btnText,
				accent,
				function()
					if not questRemote then return end
					if isReady then
						questRemote:FireServer("TurnInQuest", q.Id)
					elseif not isAccepted and not locked then
						questRemote:FireServer("AcceptQuest", q.Id)
					end
				end,
				if isAccepted and not isReady then "Abandonar" else nil,
				if isAccepted and not isReady then function()
					if questRemote then
						questRemote:FireServer("AbandonQuest", q.Id)
					end
				end else nil
			)
		end

		-- Provas & Exames de Combate Real vinculados ao NPC (Bloco 5)
		local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
		local endgameRemote = remotesFolder and remotesFolder:FindFirstChild(EndgameConfig.EndgameRemoteName)
		for _, trialCfg in BossAndEnemyConfig.ExamTrials do
			if trialCfg.GiverId == param then
				local locked = level < trialCfg.MinLevel
				addRow(
					"[PROVA] " .. trialCfg.Name,
					string.format("%s\nRequer Nv. %d • Limite: %ds", trialCfg.RewardSummary, trialCfg.MinLevel, trialCfg.TimeLimitSeconds),
					if locked then "Nv. " .. tostring(trialCfg.MinLevel) else "Iniciar Prova",
					if locked then COLORS.Danger else COLORS.Cyan,
					function()
						if not locked and endgameRemote and endgameRemote:IsA("RemoteEvent") then
							endgameRemote:FireServer("StartExamTrial", trialCfg.Id, "Uchiha")
							closePanel()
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
	elseif kind == "Simulator" then
		local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
		local endgameRemote = remotesFolder and remotesFolder:FindFirstChild(EndgameConfig.EndgameRemoteName)
		local modes = {
			{
				Id = "ParryDrill",
				Title = "[TREINO] Parry & Perfect Guard (RMB)",
				Desc = "Invoca um Eco ANBU focado em golpes pesados telegraphed para dominar o timing de Parry (0.22s) sem gastar Ryō.",
				Accent = COLORS.Cyan,
			},
			{
				Id = "MirrorEcho",
				Title = "[DUELO] Eco Espelhado (Seu Nível)",
				Desc = "Invoca uma sombra de tinta no seu nível com combos completos, Shuriken e Jutsu para testar Guard Break e builds.",
				Accent = COLORS.Gold,
			},
			{
				Id = "BossRush3",
				Title = "[DESAFIO] Boss Rush Espectral (3 Rodadas)",
				Desc = "Enfrente 3 Ecos ANBU escalonados em sequência sem custo de entrada e ganhe bônus de XP ao concluir.",
				Accent = Color3.fromRGB(186, 128, 255),
			},
		}
		for _, m in modes do
			addRow(
				m.Title,
				m.Desc,
				"Iniciar",
				m.Accent,
				function()
					if endgameRemote and endgameRemote:IsA("RemoteEvent") then
						endgameRemote:FireServer("StartAnbuSim", m.Id)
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

for _, attr in { "ActiveQuestsJson", "Ryo", "Level" } do
	localPlayer:GetAttributeChangedSignal(attr):Connect(function()
		if screenGui.Enabled and currentPayload then
			renderPayload(currentPayload)
		end
	end)
end

task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotes then
		return
	end

	local inv = remotes:WaitForChild("InventoryAction", 10)
	if inv and inv:IsA("RemoteEvent") then
		inventoryRemote = inv
	end

	local qRem = remotes:WaitForChild(QuestConfig.RemoteName, 15)
	if qRem and qRem:IsA("RemoteEvent") then
		questRemote = qRem
		qRem.OnClientEvent:Connect(function(action: any, payload: any)
			if action == "Notice" and typeof(payload) == "table" then
				noticeLbl.Text = tostring(payload.Message or "")
				noticeLbl.TextColor3 = if payload.IsError == true then COLORS.Danger else COLORS.Success
				if currentPayload and screenGui.Enabled then
					renderPayload(currentPayload)
				end
			end
		end)
	end

	local rem = remotes:WaitForChild("WorldNpcAction", 15)
	if rem and rem:IsA("RemoteEvent") then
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
	end
end)
