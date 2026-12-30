--!strict
-- QuestTrackerHUD.client.luau
-- Rastreador discreto de Missões Ativas no canto superior direito (logo abaixo do Minimapa).
-- Só fica visível quando o jogador aceitou pelo menos 1 missão e nenhum menu modal está aberto.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local AssetRegistry = require(SharedFolder:WaitForChild("AssetRegistry"))
local QuestConfig = require(SharedFolder:WaitForChild("QuestConfig"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

for _, child in playerGui:GetChildren() do
	if child.Name == "QuestTrackerHUD" then
		child:Destroy()
	end
end

local COLORS = {
	PanelBg = Color3.fromRGB(13, 17, 25),
	TrackBg = Color3.fromRGB(25, 31, 44),
	Gold = Color3.fromRGB(255, 196, 86),
	Cyan = Color3.fromRGB(38, 214, 255),
	Success = Color3.fromRGB(64, 214, 136),
	TextPrimary = Color3.fromRGB(244, 247, 255),
	TextMuted = Color3.fromRGB(165, 178, 204),
}

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "QuestTrackerHUD"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
screenGui.DisplayOrder = 15
screenGui.Parent = playerGui

local container = Instance.new("Frame")
container.Name = "TrackerCard"
container.AnchorPoint = Vector2.new(1, 0)
container.Position = UDim2.new(1, -18, 0, 250)
container.Size = UDim2.fromOffset(186, 0)
container.AutomaticSize = Enum.AutomaticSize.Y
container.BackgroundColor3 = COLORS.PanelBg
container.BackgroundTransparency = 0.18
container.BorderSizePixel = 0
container.Visible = false
container.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 9)
corner.Parent = container

local stroke = Instance.new("UIStroke")
stroke.Color = COLORS.Gold
stroke.Transparency = 0.55
stroke.Thickness = 1
stroke.Parent = container

local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 8)
pad.PaddingBottom = UDim.new(0, 8)
pad.PaddingLeft = UDim.new(0, 8)
pad.PaddingRight = UDim.new(0, 8)
pad.Parent = container

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Vertical
layout.Padding = UDim.new(0, 6)
layout.Parent = container

local headerRow = Instance.new("Frame")
headerRow.Size = UDim2.new(1, 0, 0, 18)
headerRow.BackgroundTransparency = 1
headerRow.LayoutOrder = 0
headerRow.Parent = container

local headerIcon = Instance.new("ImageLabel")
headerIcon.Size = UDim2.fromOffset(16, 16)
headerIcon.Position = UDim2.fromOffset(0, 1)
headerIcon.BackgroundTransparency = 1
headerIcon.ScaleType = Enum.ScaleType.Fit
headerIcon.Image = AssetRegistry.GetIcon("HudQuests") or ""
headerIcon.Parent = headerRow

local header = Instance.new("TextLabel")
header.Position = UDim2.fromOffset(20, 0)
header.Size = UDim2.new(1, -20, 1, 0)
header.BackgroundTransparency = 1
header.Font = Enum.Font.GothamBlack
header.Text = "MISSÕES ATIVAS"
header.TextSize = 10
header.TextColor3 = COLORS.Gold
header.TextXAlignment = Enum.TextXAlignment.Left
header.Parent = headerRow

local hasAnyActive = false

local function refreshVisibility()
	local menuOpen = localPlayer:GetAttribute("IsMenuOpen") == true
	container.Visible = hasAnyActive and not menuOpen
end

local function renderTracker()
	for _, child in container:GetChildren() do
		if child:IsA("Frame") and child ~= headerRow then
			child:Destroy()
		end
	end

	local raw = localPlayer:GetAttribute("ActiveQuestsJson")
	local active: { [string]: number } = {}
	if typeof(raw) == "string" and raw ~= "" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and typeof(decoded) == "table" then
			active = decoded
		end
	end

	local count = 0
	for questId, progress in active do
		local def = QuestConfig.ById[questId]
		if def then
			count += 1
			local ready = progress >= def.Goal
			local ratio = math.clamp(progress / math.max(1, def.Goal), 0, 1)
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 46)
			row.BackgroundColor3 = COLORS.TrackBg
			row.BackgroundTransparency = 0.16
			row.BorderSizePixel = 0
			row.LayoutOrder = count
			row.Parent = container
			local rc = Instance.new("UICorner")
			rc.CornerRadius = UDim.new(0, 6)
			rc.Parent = row
			local rs = Instance.new("UIStroke")
			rs.Color = if ready then COLORS.Success else COLORS.Cyan
			rs.Transparency = if ready then 0.35 else 0.78
			rs.Thickness = 1
			rs.Parent = row

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Position = UDim2.fromOffset(7, 3)
			nameLbl.Size = UDim2.new(1, -14, 0, 14)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = Enum.Font.GothamBold
			nameLbl.Text = string.format("[%s] %s", def.Rank, def.Name)
			nameLbl.TextSize = 10
			nameLbl.TextColor3 = if ready then COLORS.Success else COLORS.TextPrimary
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.Parent = row

			local progLbl = Instance.new("TextLabel")
			progLbl.Position = UDim2.fromOffset(7, 18)
			progLbl.Size = UDim2.new(1, -14, 0, 13)
			progLbl.BackgroundTransparency = 1
			progLbl.Font = Enum.Font.GothamMedium
			progLbl.Text = if ready
				then "PRONTO! Volte a " .. def.GiverName
				else string.format("%d/%d %s", progress, def.Goal, def.ObjectiveLabel)
			progLbl.TextSize = 9
			progLbl.TextColor3 = if ready then COLORS.Success else COLORS.Cyan
			progLbl.TextXAlignment = Enum.TextXAlignment.Left
			progLbl.TextTruncate = Enum.TextTruncate.AtEnd
			progLbl.Parent = row

			local barTrack = Instance.new("Frame")
			barTrack.Position = UDim2.fromOffset(7, 34)
			barTrack.Size = UDim2.new(1, -14, 0, 5)
			barTrack.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
			barTrack.BorderSizePixel = 0
			barTrack.Parent = row
			local btc = Instance.new("UICorner")
			btc.CornerRadius = UDim.new(0, 3)
			btc.Parent = barTrack

			local barFill = Instance.new("Frame")
			barFill.Size = UDim2.new(ratio, 0, 1, 0)
			barFill.BackgroundColor3 = if ready then COLORS.Success else COLORS.Cyan
			barFill.BorderSizePixel = 0
			barFill.Parent = barTrack
			local bfc = Instance.new("UICorner")
			bfc.CornerRadius = UDim.new(0, 3)
			bfc.Parent = barFill
		end
	end

	hasAnyActive = count > 0
	refreshVisibility()
end

localPlayer:GetAttributeChangedSignal("ActiveQuestsJson"):Connect(renderTracker)
localPlayer:GetAttributeChangedSignal("IsMenuOpen"):Connect(refreshVisibility)
renderTracker()
