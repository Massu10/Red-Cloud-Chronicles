--!strict
-- EndgameSocialUI.client.luau
-- Painel unificado das Etapas H, I e J ([K] abrir/fechar, [T] ativar Trunfo):
-- - Exames & Clã (Chūnin, Linhagem, Clã, Jōnin Tier 2, ANBU/Sannin Tier 3, Tier 4 Lendário, Títulos)
-- - Trunfo & Bijūs (4º Eixo [T], Extração da Kyuubi + Pity, Catálogo 1–10 Caudas)
-- - Forja & Economia (Aprimorar equipamentos +1..+10 em Ryō, Re-Afinidade, Itens de Boss)
-- - Social (Party 2–4 jogadores + Duelo 1v1 Aceito)
-- - Banner Global de anúncios épicos (Drops Raros, Reações Elementais, Duelo, Kyuubi)

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local AssetRegistry = require(SharedFolder:WaitForChild("AssetRegistry"))
local EndgameConfig = require(SharedFolder:WaitForChild("EndgameConfig"))
local InventoryConfig = require(SharedFolder:WaitForChild("InventoryConfig"))
local G1Config = require(SharedFolder:WaitForChild("G1Config"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

for _, child in playerGui:GetChildren() do
	if child.Name == "EndgameSocialUI" then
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
	Purple = Color3.fromRGB(178, 124, 255),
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

local function decodeJsonTable(raw: any): { [any]: any }
	if typeof(raw) == "string" and raw ~= "" then
		local ok, res = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and typeof(res) == "table" then
			return res
		end
	end
	return {}
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "EndgameSocialUI"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 22
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

--------------------------------------------------------------------------------
-- 1. BANNER GLOBAL DE ANÚNCIOS ÉPICOS (REAÇÃO ELEMENTAL / DROP RARO / KYUUBI)
--------------------------------------------------------------------------------

local banner = Instance.new("Frame")
banner.Name = "GlobalBanner"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.new(0.5, 0, 0, 88)
banner.Size = UDim2.fromOffset(460, 56)
banner.BackgroundColor3 = COLORS.PanelBg
banner.BackgroundTransparency = 0.08
banner.BorderSizePixel = 0
banner.Visible = false
banner.ZIndex = 40
banner.Parent = screenGui
addCorner(banner, 10)
local bannerStroke = Instance.new("UIStroke")
bannerStroke.Color = COLORS.Gold
bannerStroke.Thickness = 1.6
bannerStroke.Parent = banner

local bannerTitle = Instance.new("TextLabel")
bannerTitle.Position = UDim2.fromOffset(14, 6)
bannerTitle.Size = UDim2.new(1, -28, 0, 22)
bannerTitle.BackgroundTransparency = 1
bannerTitle.Font = Enum.Font.GothamBlack
bannerTitle.Text = ""
bannerTitle.TextSize = 14
bannerTitle.TextColor3 = COLORS.Gold
bannerTitle.ZIndex = 41
bannerTitle.Parent = banner

local bannerSub = Instance.new("TextLabel")
bannerSub.Position = UDim2.fromOffset(14, 29)
bannerSub.Size = UDim2.new(1, -28, 0, 20)
bannerSub.BackgroundTransparency = 1
bannerSub.Font = Enum.Font.GothamMedium
bannerSub.Text = ""
bannerSub.TextSize = 11
bannerSub.TextColor3 = COLORS.TextPrimary
bannerSub.ZIndex = 41
bannerSub.Parent = banner

local bannerToken = 0
local function showGlobalBanner(title: string, subtitle: string, color: Color3?)
	bannerToken += 1
	local myTok = bannerToken
	local col = color or COLORS.Gold
	bannerTitle.Text = title
	bannerTitle.TextColor3 = col
	bannerSub.Text = subtitle
	bannerStroke.Color = col
	banner.Position = UDim2.new(0.5, 0, 0, 72)
	banner.Visible = true
	TweenService:Create(banner, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, 92),
	}):Play()
	task.delay(4.2, function()
		if bannerToken == myTok and banner.Parent then
			banner.Visible = false
		end
	end)
end

--------------------------------------------------------------------------------
-- 2. PAINEL PRINCIPAL [K] — PROGRESSÃO, ECONOMIA & SOCIAL
--------------------------------------------------------------------------------

local backdrop = Instance.new("TextButton")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(6, 8, 13)
backdrop.BackgroundTransparency = 0.42
backdrop.BorderSizePixel = 0
backdrop.AutoButtonColor = false
backdrop.Text = ""
backdrop.Visible = false
backdrop.ZIndex = 24
backdrop.Parent = screenGui

local panel = Instance.new("Frame")
panel.Name = "EndgamePanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(720, 480)
panel.BackgroundColor3 = COLORS.PanelBg
panel.BackgroundTransparency = 0.04
panel.BorderSizePixel = 0
panel.ClipsDescendants = true
panel.Visible = false
panel.ZIndex = 25
panel.Parent = screenGui
addCorner(panel, 12)
addStroke(panel, COLORS.Gold, 0.35, 1.4)
local panelScale = Instance.new("UIScale")
panelScale.Scale = 1
panelScale.Parent = panel

local topRibbon = Instance.new("Frame")
topRibbon.Size = UDim2.new(1, 0, 0, 3)
topRibbon.BackgroundColor3 = COLORS.Gold
topRibbon.BorderSizePixel = 0
topRibbon.ZIndex = 26
topRibbon.Parent = panel
local ribbonGrad = Instance.new("UIGradient")
ribbonGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 42, 54)),
	ColorSequenceKeypoint.new(0.5, COLORS.Gold),
	ColorSequenceKeypoint.new(1, COLORS.Cyan),
})
ribbonGrad.Parent = topRibbon

local headerIcon = Instance.new("ImageLabel")
headerIcon.Position = UDim2.fromOffset(16, 11)
headerIcon.Size = UDim2.fromOffset(26, 26)
headerIcon.BackgroundTransparency = 1
headerIcon.ScaleType = Enum.ScaleType.Fit
headerIcon.Image = AssetRegistry.GetIcon("HudEndgame") or ""
headerIcon.ZIndex = 26
headerIcon.Parent = panel

local headerTitle = Instance.new("TextLabel")
headerTitle.Position = UDim2.fromOffset(48, 12)
headerTitle.Size = UDim2.new(1, -280, 0, 24)
headerTitle.BackgroundTransparency = 1
headerTitle.Font = Enum.Font.GothamBlack
headerTitle.Text = "SHINOBI • SOCIAL, FORJA & ENDGAME [K]"
headerTitle.TextSize = 14
headerTitle.TextColor3 = COLORS.Gold
headerTitle.TextXAlignment = Enum.TextXAlignment.Left
headerTitle.ZIndex = 26
headerTitle.Parent = panel

local ryoPill = Instance.new("Frame")
ryoPill.AnchorPoint = Vector2.new(1, 0)
ryoPill.Position = UDim2.new(1, -118, 0, 10)
ryoPill.Size = UDim2.fromOffset(106, 28)
ryoPill.BackgroundColor3 = COLORS.TrackBg
ryoPill.BorderSizePixel = 0
ryoPill.ZIndex = 26
ryoPill.Parent = panel
addCorner(ryoPill, 6)
addStroke(ryoPill, COLORS.Gold, 0.45, 1)

local ryoIco = Instance.new("ImageLabel")
ryoIco.AnchorPoint = Vector2.new(0, 0.5)
ryoIco.Position = UDim2.new(0, 6, 0.5, 0)
ryoIco.Size = UDim2.fromOffset(16, 16)
ryoIco.BackgroundTransparency = 1
ryoIco.ScaleType = Enum.ScaleType.Fit
ryoIco.Image = AssetRegistry.GetIcon("CurrencyRyo") or ""
ryoIco.ZIndex = 27
ryoIco.Parent = ryoPill

local ryoPillLbl = Instance.new("TextLabel")
ryoPillLbl.Position = UDim2.fromOffset(26, 0)
ryoPillLbl.Size = UDim2.new(1, -32, 1, 0)
ryoPillLbl.BackgroundTransparency = 1
ryoPillLbl.Font = Enum.Font.GothamBlack
ryoPillLbl.Text = "¥ 0"
ryoPillLbl.TextSize = 11
ryoPillLbl.TextColor3 = COLORS.Gold
ryoPillLbl.TextXAlignment = Enum.TextXAlignment.Right
ryoPillLbl.ZIndex = 27
ryoPillLbl.Parent = ryoPill

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -14, 0, 10)
closeBtn.Size = UDim2.fromOffset(96, 28)
closeBtn.BackgroundColor3 = Color3.fromRGB(58, 24, 32)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "Fechar [K]"
closeBtn.TextSize = 11
closeBtn.TextColor3 = COLORS.Danger
closeBtn.ZIndex = 26
closeBtn.Parent = panel
addCorner(closeBtn, 6)

local tabBar = Instance.new("Frame")
tabBar.Position = UDim2.fromOffset(16, 46)
tabBar.Size = UDim2.new(1, -32, 0, 34)
tabBar.BackgroundTransparency = 1
tabBar.ZIndex = 26
tabBar.Parent = panel
local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 6)
tabLayout.Parent = tabBar

local TABS = {
	{ Id = "Social", Label = "PARTY, TROCA & DUELO" },
	{ Id = "Economy", Label = "FORJA & ECONOMIA" },
	{ Id = "TrunfoBijuu", Label = "TRUNFO, TÍTULOS & BIJŪS" },
}

local activeTab = "Social"
local tabButtons: { [string]: TextButton } = {}

local contentScroll = Instance.new("ScrollingFrame")
contentScroll.Position = UDim2.fromOffset(16, 88)
contentScroll.Size = UDim2.new(1, -32, 1, -124)
contentScroll.BackgroundColor3 = COLORS.CardBg
contentScroll.BackgroundTransparency = 0.28
contentScroll.BorderSizePixel = 0
contentScroll.ScrollBarThickness = 4
contentScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
contentScroll.CanvasSize = UDim2.fromOffset(0, 0)
contentScroll.ZIndex = 26
contentScroll.Parent = panel
addCorner(contentScroll, 8)
local contentPad = Instance.new("UIPadding")
contentPad.PaddingTop = UDim.new(0, 10)
contentPad.PaddingBottom = UDim.new(0, 10)
contentPad.PaddingLeft = UDim.new(0, 10)
contentPad.PaddingRight = UDim.new(0, 10)
contentPad.Parent = contentScroll
local contentLayout = Instance.new("UIListLayout")
contentLayout.FillDirection = Enum.FillDirection.Vertical
contentLayout.Padding = UDim.new(0, 8)
contentLayout.Parent = contentScroll

local noticeLabel = Instance.new("TextLabel")
noticeLabel.AnchorPoint = Vector2.new(0.5, 1)
noticeLabel.Position = UDim2.new(0.5, 0, 1, -8)
noticeLabel.Size = UDim2.new(1, -32, 0, 22)
noticeLabel.BackgroundTransparency = 1
noticeLabel.Font = Enum.Font.GothamBold
noticeLabel.Text = ""
noticeLabel.TextSize = 11
noticeLabel.TextColor3 = COLORS.Gold
noticeLabel.ZIndex = 27
noticeLabel.Parent = panel

local endgameRemote: RemoteEvent? = nil
local socialRemote: RemoteEvent? = nil
local partyState: { partyId: string, leaderName: string, members: { string }, isLeader: boolean } = {
	partyId = "",
	leaderName = "",
	members = {},
	isLeader = false,
}
local pendingPartyInviter: string? = nil
local pendingDuelChallenger: string? = nil
local pendingTradeOffer: { senderName: string, summary: string }? = nil

local noticeToken = 0
local function setNotice(msg: string, isErr: boolean?)
	noticeToken += 1
	local myTok = noticeToken
	noticeLabel.Text = msg
	noticeLabel.TextColor3 = if isErr then COLORS.Danger else COLORS.Success
	task.delay(3.5, function()
		if noticeToken == myTok and noticeLabel.Parent then
			noticeLabel.Text = ""
		end
	end)
end

local function addSectionTitle(text: string, color: Color3)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 22)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = text
	lbl.TextSize = 11
	lbl.TextColor3 = color
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 27
	lbl.Parent = contentScroll
end

local function addActionRow(title: string, desc: string, btnText: string, btnColor: Color3, onClick: () -> ())
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 60)
	card.BackgroundColor3 = COLORS.TrackBg
	card.BackgroundTransparency = 0.1
	card.BorderSizePixel = 0
	card.ZIndex = 27
	card.Parent = contentScroll
	addCorner(card, 7)
	addStroke(card, btnColor, 0.65, 1)

	local accentBar = Instance.new("Frame")
	accentBar.Position = UDim2.fromOffset(6, 8)
	accentBar.Size = UDim2.new(0, 4, 1, -16)
	accentBar.BackgroundColor3 = btnColor
	accentBar.BorderSizePixel = 0
	accentBar.ZIndex = 28
	accentBar.Parent = card
	addCorner(accentBar, 2)

	local tLbl = Instance.new("TextLabel")
	tLbl.Position = UDim2.fromOffset(18, 6)
	tLbl.Size = UDim2.new(1, -158, 0, 18)
	tLbl.BackgroundTransparency = 1
	tLbl.Font = Enum.Font.GothamBold
	tLbl.Text = title
	tLbl.TextSize = 12
	tLbl.TextColor3 = COLORS.TextPrimary
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.TextTruncate = Enum.TextTruncate.AtEnd
	tLbl.ZIndex = 28
	tLbl.Parent = card

	local dLbl = Instance.new("TextLabel")
	dLbl.Position = UDim2.fromOffset(10, 25)
	dLbl.Size = UDim2.new(1, -150, 0, 28)
	dLbl.BackgroundTransparency = 1
	dLbl.Font = Enum.Font.GothamMedium
	dLbl.Text = desc
	dLbl.TextSize = 10
	dLbl.TextColor3 = COLORS.TextMuted
	dLbl.TextXAlignment = Enum.TextXAlignment.Left
	dLbl.TextYAlignment = Enum.TextYAlignment.Top
	dLbl.TextWrapped = true
	dLbl.ZIndex = 28
	dLbl.Parent = card

	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, -10, 0.5, 0)
	btn.Size = UDim2.fromOffset(128, 32)
	btn.BackgroundColor3 = COLORS.PanelBg
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.Text = btnText
	btn.TextSize = 11
	btn.TextColor3 = btnColor
	btn.ZIndex = 28
	btn.Parent = card
	addCorner(btn, 6)
	addStroke(btn, btnColor, 0.35, 1)
	btn.Activated:Connect(onClick)
end

local function renderContent()
	for _, child in contentScroll:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end

	for id, btn in tabButtons do
		local selected = id == activeTab
		btn.BackgroundColor3 = if selected then Color3.fromRGB(28, 48, 60) else COLORS.CardBg
		btn.TextColor3 = if selected then COLORS.Cyan else COLORS.TextMuted
	end

	local level = tonumber(localPlayer:GetAttribute("Level")) or 1
	local ryo = tonumber(localPlayer:GetAttribute("Ryo")) or 0
	local clan = tostring(localPlayer:GetAttribute("Clan") or "Sem Clã")
	local chunin = localPlayer:GetAttribute("ChuninUnlocked") == true
	local jonin = localPlayer:GetAttribute("JoninUnlocked") == true
	local anbu = localPlayer:GetAttribute("AnbuUnlocked") == true
	local tier4 = localPlayer:GetAttribute("Tier4Unlocked") == true
	local lineageStage = tonumber(localPlayer:GetAttribute("LineageStage")) or 0
	local genetic = tostring(localPlayer:GetAttribute("ActiveGenetic") or "None")
	local bossItems = decodeJsonTable(localPlayer:GetAttribute("BossItemsJson"))
	local pityCounters = decodeJsonTable(localPlayer:GetAttribute("PityCountersJson"))
	local upgrades = decodeJsonTable(localPlayer:GetAttribute("EquipUpgradesJson"))
	local titles = decodeJsonTable(localPlayer:GetAttribute("TitlesJson"))
	local bijuus = decodeJsonTable(localPlayer:GetAttribute("UnlockedBijuusJson"))
	local equippedBijuu = tostring(localPlayer:GetAttribute("EquippedBijuu") or "Nenhuma")
	local equippedTrunfo = tostring(localPlayer:GetAttribute("EquippedTrunfo") or "Nenhum")

	if activeTab == "Exams" then
		addSectionTitle("EXAMES DE PROMOÇÃO & TIERS (ETAPAS H, I, J)", COLORS.Gold)

		addActionRow(
			"Exame Chūnin (Nv. 60+)",
			if chunin then "Concluído! 2º Slot de Elemento e Reações Elementais ativos." else "Desbloqueia o 2º Slot de Elemento + Reações Elementais.",
			if chunin then "Concluído" else "Fazer Exame",
			if chunin then COLORS.Success else COLORS.Gold,
			function()
				if endgameRemote then endgameRemote:FireServer("ChuninExam") end
			end
		)

		if lineageStage == 0 then
			addSectionTitle("DESPERTAR DE LINHAGEM / GENÉTICA (NV. 90+)", COLORS.Purple)
			for _, genId in { "Uchiha", "Hyuga", "Uzumaki" } do
				addActionRow(
					"Despertar Linhagem: " .. genId,
					"Libera o Slot de Genética Especial (Estágio 1) no Loadout.",
					"Despertar",
					COLORS.Purple,
					function()
						if endgameRemote then endgameRemote:FireServer("AwakenLineage", genId) end
					end
				)
			end
		else
			local stageName = EndgameConfig.LineageStages[lineageStage] or ("Estágio " .. tostring(lineageStage))
			addActionRow(
				string.format("Linhagem %s • Estágio %d/4", genetic, lineageStage),
				stageName .. " (Evoluções em Nv. 130 / 180 / 250).",
				if lineageStage >= 4 then "Máximo" else "Evoluir",
				COLORS.Purple,
				function()
					if endgameRemote then endgameRemote:FireServer("EvolveLineage") end
				end
			)
		end

		addActionRow(
			"Promoção Jōnin — Tier 2 Yin/Yang (Nv. 130+)",
			if jonin then "Concluído! Inton (Yin) e Yōton (Yang) desbloqueados." else "Desbloqueia Inton (Genjutsu) e Yōton (Médico).",
			if jonin then "Concluído" else "Promover",
			COLORS.Cyan,
			function()
				if endgameRemote then endgameRemote:FireServer("JoninExam") end
			end
		)

		addActionRow(
			"Rank ANBU / Sannin — Tier 3 (Nv. 180+)",
			if anbu then "Ativo! Desbloqueie Sub-elementos com Maestria dupla + Núcleo Elemental." else "Habilita Sub-elementos / Kekkei Genkai.",
			if anbu then "Concluído" else "Promover",
			COLORS.Gold,
			function()
				if endgameRemote then endgameRemote:FireServer("AnbuSanninExam") end
			end
		)

		for _, subId in EndgameConfig.SubElementOrder do
			local sub = EndgameConfig.SubElements[subId]
			addActionRow(
				"Kekkei Genkai: " .. sub.Name,
				string.format("Requer ANBU + Maestria Nv.%d em %s & %s + 1x Núcleo Elemental.", sub.ReqMasteryLevel, sub.ReqElementA, sub.ReqElementB),
				"Despertar",
				sub.Color,
				function()
					if endgameRemote then endgameRemote:FireServer("UnlockSubElement", subId) end
				end
			)
		end

		addActionRow(
			"Tier 4 Lendário — Jinton & Onmyōton (Nv. 250+)",
			if tier4 then "Despertado! Jinton (Poeira) e Onmyōton (Yin-Yang) no Loadout." else "Requer Nv. 250 + 1x Relíquia Onmyōton (Boss Nv. 255).",
			if tier4 then "Despertado" else "Despertar",
			COLORS.Purple,
			function()
				if endgameRemote then endgameRemote:FireServer("UnlockTier4") end
			end
		)

		addSectionTitle("CLÃ SHINOBI (ATUAL: " .. clan .. ")", COLORS.Cyan)
		for _, clanId in EndgameConfig.ClanOrder do
			local c = EndgameConfig.Clans[clanId]
			addActionRow(c.Name, c.BonusDesc .. " | Trade-off: " .. c.TradeOff, "Escolher Clã", COLORS.Cyan, function()
				if endgameRemote then endgameRemote:FireServer("ChooseClan", clanId) end
			end)
		end

		if #titles > 0 then
			addSectionTitle("TÍTULOS CONQUISTADOS", COLORS.Gold)
			for _, t in titles do
				if typeof(t) == "string" then
					addActionRow(t, "Título exibível no perfil shinobi.", "Equipar", COLORS.Gold, function()
						if endgameRemote then endgameRemote:FireServer("EquipTitle", t) end
					end)
				end
			end
		end

	elseif activeTab == "TrunfoBijuu" then
		addSectionTitle("4º EIXO DE BUILD — TRUNFO ATIVO (TECLA [T] • ATUAL: " .. equippedTrunfo .. ")", COLORS.Cyan)
		for _, trId in EndgameConfig.TrunfoOrder do
			local tr = EndgameConfig.Trunfos[trId]
			addActionRow(
				string.format("%s (Nv. %d+)", tr.Name, tr.MinLevel),
				tr.Desc .. " | Trade-off: " .. tr.TradeOff,
				if equippedTrunfo == trId then "Ativar [T]" else "Equipar",
				tr.Color,
				function()
					if not endgameRemote then return end
					if equippedTrunfo == trId then
						endgameRemote:FireServer("ActivateTrunfo")
					else
						endgameRemote:FireServer("EquipTrunfo", trId)
					end
				end
			)
		end

		local scrolls = tonumber(bossItems["PergaminhoExtracaoKyuubi"]) or 0
		local kyuubiPity = tonumber(pityCounters["KyuubiExtraction"]) or 0
		addSectionTitle("EVENTO SUPREMO — EXTRAÇÃO DA KYUUBI (9 CAUDAS / KURAMA)", Color3.fromRGB(255, 114, 34))
		addActionRow(
			string.format("Extração da Nove Caudas • Pergaminhos: %d • Pity: %d/20", scrolls, kyuubiPity),
			"Consome 1x Pergaminho (Boss Nv. 280). Chance base 3.5% + Pity progressivo; falha dá +800 XP e +1.200 Ryō.",
			"Extrair Kyuubi",
			Color3.fromRGB(255, 114, 34),
			function()
				if endgameRemote then endgameRemote:FireServer("AttemptKyuubiExtraction") end
			end
		)

		addSectionTitle("CATÁLOGO DE BIJŪS (1–10 CAUDAS • ATIVA: " .. equippedBijuu .. ")", COLORS.Gold)
		for _, bId in EndgameConfig.BijuuOrder do
			local b = EndgameConfig.Bijuus[bId]
			local unlocked = table.find(bijuus, bId) ~= nil
			addActionRow(
				string.format("%d Caudas — %s", b.Tails, b.Name),
				string.format("%s • +%d Chakra / +%d Vit • Trade-off: %s", b.Nature, b.ChakraBonus, b.VitalityBonus, b.TradeOff),
				if unlocked then (if equippedBijuu == bId then "Equipada" else "Equipar") else "Bloqueada",
				b.Color,
				function()
					if unlocked and endgameRemote then
						endgameRemote:FireServer("EquipBijuu", bId)
					end
				end
			)
		end

	elseif activeTab == "Economy" then
		addSectionTitle(string.format("FORJA DE EQUIPAMENTOS (GOLD SINK • SEU RYŌ: ¥ %d)", ryo), COLORS.Gold)
		for _, itemId in InventoryConfig.EquipableOrder do
			local cfg = InventoryConfig.Equipables[itemId]
			if cfg then
				local plus = tonumber(upgrades[itemId]) or 0
				local cost = EndgameConfig.GetUpgradeCost(plus)
				addActionRow(
					string.format("%s (+%d)", cfg.Name, plus),
					string.format("Aprimorar para +%d (+1 Taijutsu & +1 Ninjutsu) • Custo: ¥ %d", plus + 1, cost),
					if plus >= EndgameConfig.MaxEquipUpgradeLevel then "Máximo" else ("Forjar ¥" .. tostring(cost)),
					COLORS.Gold,
					function()
						if endgameRemote then endgameRemote:FireServer("UpgradeEquipment", itemId) end
					end
				)
			end
		end

		addSectionTitle(string.format("RE-AFINIDADE ELEMENTAL (¥ %d)", EndgameConfig.ReAffinityRyoCost), COLORS.Cyan)
		for _, elemId in G1Config.ElementOrder do
			addActionRow(
				"Trocar 1º Elemento para " .. elemId,
				"Substitui sua afinidade elemental base por " .. elemId .. ".",
				"¥ " .. tostring(EndgameConfig.ReAffinityRyoCost),
				COLORS.Cyan,
				function()
					if endgameRemote then endgameRemote:FireServer("ReAffinityElement", elemId) end
				end
			)
		end

		addSectionTitle("ITENS DE BOSS & PITY", COLORS.Purple)
		local summaryParts: { string } = {}
		for k, v in bossItems do
			if typeof(v) == "number" and v > 0 then
				table.insert(summaryParts, string.format("%s: x%d", tostring(k), v))
			end
		end
		addActionRow(
			"Relíquias & Núcleos de Boss",
			if #summaryParts > 0 then table.concat(summaryParts, "  •  ") else "Derrote Bosses (Nv. 160 / 255 / 280) para obter drops raros.",
			"Nv. " .. tostring(level),
			COLORS.Purple,
			function() end
		)

	elseif activeTab == "Social" then
		addSectionTitle("GRUPO / PARTY (2–4 JOGADORES • +XP & DROP INDIVIDUAL EM BOSSES)", COLORS.Success)
		if partyState.partyId == "" then
			addActionRow("Sem Grupo Ativo", "Crie um grupo para compartilhar bônus de XP e drops individuais em Bosses.", "Criar Grupo", COLORS.Success, function()
				if socialRemote then socialRemote:FireServer("CreateParty") end
			end)
		else
			addActionRow(
				"Grupo de " .. partyState.leaderName,
				"Membros (" .. tostring(#partyState.members) .. "/4): " .. table.concat(partyState.members, ", "),
				"Sair do Grupo",
				COLORS.Danger,
				function()
					if socialRemote then socialRemote:FireServer("LeaveParty") end
				end
			)
		end

		if pendingPartyInviter then
			addActionRow("Convite de Grupo!", pendingPartyInviter .. " convidou você para o grupo.", "Aceitar Grupo", COLORS.Success, function()
				pendingPartyInviter = nil
				if socialRemote then socialRemote:FireServer("AcceptParty") end
				renderContent()
			end)
		end

		if pendingDuelChallenger then
			addActionRow("Desafio de Duelo 1v1!", pendingDuelChallenger .. " desafiou você para um Duelo 1v1!", "Aceitar Duelo", COLORS.Danger, function()
				pendingDuelChallenger = nil
				if socialRemote then socialRemote:FireServer("AcceptDuel") end
				renderContent()
			end)
		end

		if pendingTradeOffer then
			local offerRef = pendingTradeOffer
			addActionRow(
				"Proposta de Troca de " .. offerRef.senderName,
				"Oferta recebida: " .. offerRef.summary .. " (validação autoritativa no servidor).",
				"Aceitar Troca",
				COLORS.Gold,
				function()
					pendingTradeOffer = nil
					if socialRemote then socialRemote:FireServer("AcceptTrade") end
					renderContent()
				end
			)
			addActionRow(
				"Recusar Troca de " .. offerRef.senderName,
				"Cancela a proposta pendente sem transferir Ryō ou itens.",
				"Recusar",
				COLORS.Danger,
				function()
					pendingTradeOffer = nil
					if socialRemote then socialRemote:FireServer("DeclineTrade") end
					renderContent()
				end
			)
		end

		addSectionTitle("JOGADORES NO SERVIDOR (PARTY / TROCA DE RYŌ / DUELO 1v1)", COLORS.Cyan)
		local foundOther = false
		for _, other in Players:GetPlayers() do
			if other ~= localPlayer then
				foundOther = true
				addActionRow(other.DisplayName, "Convidar para Grupo Shinobi (XP compartilhado + drop individual).", "Convidar Party", COLORS.Success, function()
					if socialRemote then socialRemote:FireServer("InviteParty", other.UserId) end
				end)
				addActionRow("Troca / Enviar Ryō → " .. other.DisplayName, "Oferecer ¥ 50 Ryō (o destinatário confirma antes de transferir).", "Oferecer ¥ 50", COLORS.Gold, function()
					if socialRemote then socialRemote:FireServer("OfferTrade", other.UserId, 50) end
				end)
				addActionRow("Duelo 1v1: " .. other.DisplayName, "PvP aceito (funciona mesmo na Aldeia sem perder itens).", "Desafiar 1v1", COLORS.Danger, function()
					if socialRemote then socialRemote:FireServer("ChallengeDuel", other.UserId) end
				end)
			end
		end
		if not foundOther then
			addActionRow("Nenhum outro jogador online nesta sala", "Convide amigos para testar Party e Duelo 1v1!", "Aguardando", COLORS.TextMuted, function() end)
		end
	end
end

for idx, def in TABS do
	local btn = Instance.new("TextButton")
	btn.LayoutOrder = idx
	btn.Size = UDim2.new(1 / #TABS, -5, 1, 0)
	btn.BackgroundColor3 = COLORS.CardBg
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.Text = def.Label
	btn.TextSize = 11
	btn.TextColor3 = COLORS.TextMuted
	btn.ZIndex = 27
	btn.Parent = tabBar
	addCorner(btn, 6)
	btn.Activated:Connect(function()
		activeTab = def.Id
		renderContent()
	end)
	tabButtons[def.Id] = btn
end

local isOpen = false
local function setOpen(open: boolean)
	if isOpen == open then
		return
	end
	if open then
		if localPlayer:GetAttribute("IsMenuOpen") == true and localPlayer:GetAttribute("ActiveMenu") ~= "EndgamePanel" then
			return
		end
		isOpen = true
		backdrop.Visible = true
		panel.Visible = true
		ryoPillLbl.Text = "¥ " .. tostring(tonumber(localPlayer:GetAttribute("Ryo")) or 0)
		localPlayer:SetAttribute("ActiveMenu", "EndgamePanel")
		localPlayer:SetAttribute("IsMenuOpen", true)
		if socialRemote then
			socialRemote:FireServer("RequestSync")
		end
		renderContent()
	else
		isOpen = false
		backdrop.Visible = false
		panel.Visible = false
		if localPlayer:GetAttribute("ActiveMenu") == "EndgamePanel" then
			localPlayer:SetAttribute("ActiveMenu", "")
			localPlayer:SetAttribute("IsMenuOpen", false)
		end
	end
end

closeBtn.Activated:Connect(function()
	setOpen(false)
end)
backdrop.Activated:Connect(function()
	setOpen(false)
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.K then
		if isOpen then
			setOpen(false)
		elseif not gameProcessed then
			setOpen(true)
		end
	elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
		setOpen(false)
	elseif input.KeyCode == Enum.KeyCode.T and not gameProcessed and localPlayer:GetAttribute("IsMenuOpen") ~= true then
		if endgameRemote then
			endgameRemote:FireServer("ActivateTrunfo")
		end
	end
end)

localPlayer:GetAttributeChangedSignal("ActiveMenu"):Connect(function()
	if isOpen and localPlayer:GetAttribute("ActiveMenu") ~= "EndgamePanel" then
		isOpen = false
		backdrop.Visible = false
		panel.Visible = false
	end
end)

for _, attr in { "Level", "Ryo", "Clan", "ChuninUnlocked", "JoninUnlocked", "AnbuUnlocked", "Tier4Unlocked", "LineageStage", "EquippedTrunfo", "EquippedBijuu", "BossItemsJson", "EquipUpgradesJson", "PityCountersJson", "TitlesJson", "UnlockedBijuusJson" } do
	localPlayer:GetAttributeChangedSignal(attr):Connect(function()
		if attr == "Ryo" then
			ryoPillLbl.Text = "¥ " .. tostring(tonumber(localPlayer:GetAttribute("Ryo")) or 0)
		end
		if isOpen then
			renderContent()
		end
	end)
end

-- Conexão aos Remotes
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotes then
		return
	end

	local eg = remotes:WaitForChild(EndgameConfig.EndgameRemoteName, 15)
	if eg and eg:IsA("RemoteEvent") then
		endgameRemote = eg
		eg.OnClientEvent:Connect(function(action: any, payload: any)
			if action == "Notice" and typeof(payload) == "table" and typeof(payload.Message) == "string" then
				setNotice(payload.Message, payload.IsError == true)
				if not isOpen then
					showGlobalBanner(if payload.IsError then "AVISO SHINOBI" else "PROGRESSÃO SHINOBI", payload.Message, if payload.IsError then COLORS.Danger else COLORS.Gold)
				else
					renderContent()
				end
			end
		end)
	end

	local soc = remotes:WaitForChild(EndgameConfig.SocialRemoteName, 15)
	if soc and soc:IsA("RemoteEvent") then
		socialRemote = soc
		soc.OnClientEvent:Connect(function(action: any, payload: any)
			if action == "PartySync" and typeof(payload) == "table" then
				partyState = {
					partyId = tostring(payload.partyId or ""),
					leaderName = tostring(payload.leaderName or ""),
					members = if typeof(payload.members) == "table" then payload.members else {},
					isLeader = payload.isLeader == true,
				}
				if isOpen then renderContent() end
			elseif action == "PartyInvite" and typeof(payload) == "table" then
				pendingPartyInviter = tostring(payload.inviterName or "Jogador")
				showGlobalBanner("CONVITE DE GRUPO", pendingPartyInviter .. " convidou você! Abra [K] → Social para aceitar.", COLORS.Success)
				if isOpen then renderContent() end
			elseif action == "DuelChallenge" and typeof(payload) == "table" then
				pendingDuelChallenger = tostring(payload.challengerName or "Jogador")
				showGlobalBanner("DESAFIO DE DUELO 1v1!", pendingDuelChallenger .. " desafiou você! Abra [K] → Social para aceitar.", COLORS.Danger)
				if isOpen then renderContent() end
			elseif action == "TradeOffer" and typeof(payload) == "table" then
				pendingTradeOffer = {
					senderName = tostring(payload.senderName or "Jogador"),
					summary = tostring(payload.summary or "Ryō"),
				}
				showGlobalBanner("PROPOSTA DE TROCA!", pendingTradeOffer.senderName .. " ofereceu " .. pendingTradeOffer.summary .. " — abra [K] para aceitar.", COLORS.Gold)
				if isOpen then renderContent() end
			elseif action == "Notice" and typeof(payload) == "table" and typeof(payload.Message) == "string" then
				setNotice(payload.Message, payload.IsError == true)
			end
		end)
	end

	local gb = remotes:WaitForChild(EndgameConfig.GlobalBannerRemoteName, 15)
	if gb and gb:IsA("RemoteEvent") then
		gb.OnClientEvent:Connect(function(payload: any)
			if typeof(payload) == "table" then
				showGlobalBanner(tostring(payload.Title or "EVENTO"), tostring(payload.Subtitle or ""), payload.Color)
			end
		end)
	end
end)
