--!strict
-- Interface mínima da Etapa G2: quadro de missões do Sensei.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

for _, child in playerGui:GetChildren() do
	if child.Name == "G2MissionUI" then
		child:Destroy()
	end
end

local gui = Instance.new("ScreenGui")
gui.Name = "G2MissionUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 24
gui.Enabled = false
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(520, 360)
panel.BackgroundColor3 = Color3.fromRGB(13, 17, 25)
panel.BorderSizePixel = 0
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = panel

local title = Instance.new("TextLabel")
title.Position = UDim2.fromOffset(16, 10)
title.Size = UDim2.new(1, -32, 0, 28)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.Text = "MISSÕES RANK D • SENSEI"
title.TextSize = 15
title.TextColor3 = Color3.fromRGB(255, 196, 86)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local close = Instance.new("TextButton")
close.AnchorPoint = Vector2.new(1, 0)
close.Position = UDim2.new(1, -12, 0, 10)
close.Size = UDim2.fromOffset(90, 28)
close.BackgroundColor3 = Color3.fromRGB(58, 24, 32)
close.BorderSizePixel = 0
close.Font = Enum.Font.GothamBold
close.Text = "Fechar [E]"
close.TextSize = 11
close.TextColor3 = Color3.fromRGB(235, 82, 96)
close.Parent = panel
local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 6)
closeCorner.Parent = close

local resetStatsBtn = Instance.new("TextButton")
resetStatsBtn.AnchorPoint = Vector2.new(1, 0)
resetStatsBtn.Position = UDim2.new(1, -110, 0, 10)
resetStatsBtn.Size = UDim2.fromOffset(132, 28)
resetStatsBtn.BackgroundColor3 = Color3.fromRGB(48, 30, 38)
resetStatsBtn.BorderSizePixel = 0
resetStatsBtn.Font = Enum.Font.GothamBold
resetStatsBtn.Text = "Resetar Atributos"
resetStatsBtn.TextSize = 11
resetStatsBtn.TextColor3 = Color3.fromRGB(255, 196, 86)
resetStatsBtn.Parent = panel
local resetStatsCorner = Instance.new("UICorner")
resetStatsCorner.CornerRadius = UDim.new(0, 6)
resetStatsCorner.Parent = resetStatsBtn

local notice = Instance.new("TextLabel")
notice.AnchorPoint = Vector2.new(0.5, 1)
notice.Position = UDim2.new(0.5, 0, 1, -8)
notice.Size = UDim2.new(1, -32, 0, 28)
notice.BackgroundTransparency = 1
notice.Font = Enum.Font.GothamBold
notice.Text = ""
notice.TextSize = 11
notice.TextColor3 = Color3.fromRGB(255, 196, 86)
notice.Visible = false
notice.Parent = panel

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(16, 48)
scroll.Size = UDim2.new(1, -32, 1, -60)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.fromOffset(0, 0)
scroll.Parent = panel

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 8)
layout.Parent = scroll

local remote: RemoteEvent? = nil
local inventoryRemote: RemoteEvent? = nil
local missions: any = nil
local progress: { [string]: number } = {}

local function closePanel()
	gui.Enabled = false
	player:SetAttribute("ActiveMenu", "")
	player:SetAttribute("IsMenuOpen", false)
end

close.Activated:Connect(closePanel)
resetStatsBtn.Activated:Connect(function()
	if inventoryRemote then
		inventoryRemote:FireServer("ResetStats")
		notice.Text = "Solicitação de reset de atributos enviada ao Sensei."
		notice.TextColor3 = Color3.fromRGB(64, 214, 136)
		notice.Visible = true
		task.delay(3.0, function()
			notice.Visible = false
		end)
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and (input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.Escape) and gui.Enabled then
		closePanel()
	end
end)

local function render()
	for _, child in scroll:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	if not missions then
		return
	end
	for idx, mission in missions.Missions do
		local current = progress[mission.GoalKey] or 0
		local ready = current >= mission.Goal
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, 0, 0, 82)
		card.LayoutOrder = idx
		card.BackgroundColor3 = if ready then Color3.fromRGB(24, 54, 42) else Color3.fromRGB(24, 28, 40)
		card.BorderSizePixel = 0
		card.Parent = scroll
		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 8)
		cardCorner.Parent = card

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Position = UDim2.fromOffset(12, 8)
		nameLabel.Size = UDim2.new(1, -140, 0, 18)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.Text = mission.Name
		nameLabel.TextSize = 12
		nameLabel.TextColor3 = Color3.fromRGB(244, 247, 255)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = card

		local desc = Instance.new("TextLabel")
		desc.Position = UDim2.fromOffset(12, 29)
		desc.Size = UDim2.new(1, -140, 0, 42)
		desc.BackgroundTransparency = 1
		desc.Font = Enum.Font.GothamMedium
		desc.Text = mission.Desc .. string.format("\nProgresso: %d/%d • +%d XP • +%d Ryō", current, mission.Goal, mission.Xp, mission.Ryo)
		desc.TextSize = 10
		desc.TextColor3 = Color3.fromRGB(165, 178, 204)
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextYAlignment = Enum.TextYAlignment.Top
		desc.TextWrapped = true
		desc.Parent = card

		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.new(1, -10, 0.5, 0)
		btn.Size = UDim2.fromOffset(118, 32)
		btn.BackgroundColor3 = if ready then Color3.fromRGB(38, 214, 255) else Color3.fromRGB(48, 52, 64)
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.GothamBold
		btn.Text = if ready then "Concluir" else "Em progresso"
		btn.TextSize = 11
		btn.TextColor3 = if ready then Color3.fromRGB(13, 17, 25) else Color3.fromRGB(124, 138, 166)
		btn.Active = ready
		btn.Parent = card
		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(0, 7)
		btnCorner.Parent = btn
		btn.Activated:Connect(function()
			if ready and remote then
				remote:FireServer("CompleteMission", mission.Id)
			end
		end)
	end
end

task.spawn(function()
	local shared = ReplicatedStorage:WaitForChild("Shared", 15)
	if not shared then
		return
	end
	local mod = shared:WaitForChild("G2Config", 15)
	if mod and mod:IsA("ModuleScript") then
		local ok, cfg = pcall(require, mod)
		if ok then
			missions = cfg
			render()
		end
	end
end)

task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotes then
		return
	end
	local invRem = remotes:WaitForChild("InventoryAction", 10)
	if invRem and invRem:IsA("RemoteEvent") then
		inventoryRemote = invRem
	end
	local found = remotes:WaitForChild("G2Action", 15)
	if not found or not found:IsA("RemoteEvent") then
		return
	end
	remote = found
	found.OnClientEvent:Connect(function(action: any, payload: any)
		if action == "OpenMissionPanel" then
			found:FireServer("RequestSync")
			gui.Enabled = true
			player:SetAttribute("ActiveMenu", "G2Mission")
			player:SetAttribute("IsMenuOpen", true)
		elseif action == "Sync" and typeof(payload) == "table" then
			progress = payload
			render()
		elseif action == "Notice" then
			if typeof(payload) == "table" and typeof(payload.Message) == "string" then
				notice.Text = payload.Message
				notice.TextColor3 = if payload.IsError == true
					then Color3.fromRGB(235, 82, 96)
					else Color3.fromRGB(64, 214, 136)
				notice.Visible = true
				task.delay(3.0, function()
					notice.Visible = false
				end)
			end
			render()
		end
	end)
	found:FireServer("RequestSync")
end)
