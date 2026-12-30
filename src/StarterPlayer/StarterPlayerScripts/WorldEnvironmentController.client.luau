--!strict
-- WorldEnvironmentController.client.luau
-- Etapa G: Notificação elegante de regiões ao explorar + partículas de Clima respeitando VfxQuality.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

--------------------------------------------------------------------------------
-- 1. Banner de Notificação de Região
--------------------------------------------------------------------------------

for _, child in playerGui:GetChildren() do
	if child.Name == "RegionBannerUI" then
		child:Destroy()
	end
end

local bannerGui = Instance.new("ScreenGui")
bannerGui.Name = "RegionBannerUI"
bannerGui.ResetOnSpawn = false
bannerGui.DisplayOrder = 14
bannerGui.IgnoreGuiInset = true
bannerGui.Parent = playerGui

local banner = Instance.new("Frame")
banner.Name = "RegionBanner"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.new(0.5, 0, 0, 22)
banner.Size = UDim2.fromOffset(380, 62)
banner.BackgroundColor3 = Color3.fromRGB(13, 17, 25)
banner.BackgroundTransparency = 1
banner.BorderSizePixel = 0
banner.Visible = false
banner.Parent = bannerGui

local bannerCorner = Instance.new("UICorner")
bannerCorner.CornerRadius = UDim.new(0, 10)
bannerCorner.Parent = banner

local bannerStroke = Instance.new("UIStroke")
bannerStroke.Thickness = 1.4
bannerStroke.Color = Color3.fromRGB(255, 196, 86)
bannerStroke.Transparency = 1
bannerStroke.Parent = banner

local titleLabel = Instance.new("TextLabel")
titleLabel.Position = UDim2.fromOffset(14, 8)
titleLabel.Size = UDim2.new(1, -28, 0, 24)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.GothamBold
titleLabel.Text = ""
titleLabel.TextSize = 16
titleLabel.TextColor3 = Color3.fromRGB(246, 248, 255)
titleLabel.TextTransparency = 1
titleLabel.Parent = banner

local subLabel = Instance.new("TextLabel")
subLabel.Position = UDim2.fromOffset(14, 34)
subLabel.Size = UDim2.new(1, -28, 0, 18)
subLabel.BackgroundTransparency = 1
subLabel.Font = Enum.Font.GothamMedium
subLabel.Text = ""
subLabel.TextSize = 11
subLabel.TextColor3 = Color3.fromRGB(178, 192, 218)
subLabel.TextTransparency = 1
subLabel.Parent = banner

local bannerToken = 0
local currentRegionId: string = ""
local lastRegionAnnounceAt = -100

local function showRegionBanner(region: WorldConfig.RegionConfig)
	bannerToken += 1
	local myToken = bannerToken

	titleLabel.Text = string.upper(region.Name)
	local zoneTag = if region.IsSafeZone then "ZONA SEGURA" else string.format("NV. %d–%d", region.MinLevel, region.MaxLevel)
	subLabel.Text = string.format("%s  •  %s", region.Subtitle, zoneTag)
	bannerStroke.Color = region.AccentColor
	titleLabel.TextColor3 = region.AccentColor

	banner.Position = UDim2.new(0.5, 0, 0, 10)
	banner.BackgroundTransparency = 1
	bannerStroke.Transparency = 1
	titleLabel.TextTransparency = 1
	subLabel.TextTransparency = 1
	banner.Visible = true

	local inInfo = TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(banner, inInfo, { Position = UDim2.new(0.5, 0, 0, 24), BackgroundTransparency = 0.14 }):Play()
	TweenService:Create(bannerStroke, inInfo, { Transparency = 0.35 }):Play()
	TweenService:Create(titleLabel, inInfo, { TextTransparency = 0 }):Play()
	TweenService:Create(subLabel, inInfo, { TextTransparency = 0 }):Play()

	task.delay(3.2, function()
		if bannerToken ~= myToken or not banner.Parent then
			return
		end
		local outInfo = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(banner, outInfo, { Position = UDim2.new(0.5, 0, 0, 12), BackgroundTransparency = 1 }):Play()
		TweenService:Create(bannerStroke, outInfo, { Transparency = 1 }):Play()
		TweenService:Create(titleLabel, outInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(subLabel, outInfo, { TextTransparency = 1 }):Play()
		task.delay(0.48, function()
			if bannerToken == myToken and banner.Parent then
				banner.Visible = false
			end
		end)
	end)
end

--------------------------------------------------------------------------------
-- 2. Partículas de Clima respeitando VfxQuality ("Baixo" / "Médio" / "Alto")
--------------------------------------------------------------------------------

local weatherPart = Instance.new("Part")
weatherPart.Name = "LocalWeatherEmitter"
weatherPart.Size = Vector3.new(90, 2, 90)
weatherPart.Transparency = 1
weatherPart.Anchored = true
weatherPart.CanCollide = false
weatherPart.CanQuery = false
weatherPart.CanTouch = false
weatherPart.CastShadow = false
weatherPart.Parent = workspace

local rainEmitter = Instance.new("ParticleEmitter")
rainEmitter.Name = "RainEmitter"
rainEmitter.Rate = 0
rainEmitter.Lifetime = NumberRange.new(0.85, 1.25)
rainEmitter.Speed = NumberRange.new(58, 72)
rainEmitter.EmissionDirection = Enum.NormalId.Bottom
rainEmitter.SpreadAngle = Vector2.new(6, 6)
rainEmitter.Color = ColorSequence.new(Color3.fromRGB(196, 220, 255))
rainEmitter.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.45),
	NumberSequenceKeypoint.new(0.85, 0.55),
	NumberSequenceKeypoint.new(1, 1),
})
rainEmitter.Size = NumberSequence.new(0.18)
rainEmitter.Squash = NumberSequence.new(2.2)
rainEmitter.LightEmission = 0.2
rainEmitter.Parent = weatherPart

local leafEmitter = Instance.new("ParticleEmitter")
leafEmitter.Name = "LeafEmitter"
leafEmitter.Rate = 0
leafEmitter.Lifetime = NumberRange.new(3.2, 5.2)
leafEmitter.Speed = NumberRange.new(6, 12)
leafEmitter.EmissionDirection = Enum.NormalId.Bottom
leafEmitter.SpreadAngle = Vector2.new(55, 55)
leafEmitter.Acceleration = Vector3.new(7, -3, 4)
leafEmitter.RotSpeed = NumberRange.new(-90, 90)
leafEmitter.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(122, 204, 98)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(246, 174, 198)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(98, 176, 86)),
})
leafEmitter.Size = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.32),
	NumberSequenceKeypoint.new(1, 0.22),
})
leafEmitter.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.15),
	NumberSequenceKeypoint.new(0.85, 0.25),
	NumberSequenceKeypoint.new(1, 1),
})
leafEmitter.Parent = weatherPart

local function getQualityScale(): number
	local quality = tostring(localPlayer:GetAttribute("VfxQuality") or "Alto")
	if quality == "Baixo" then
		return 0.15
	elseif quality == "Médio" or quality == "Medio" then
		return 0.55
	end
	return 1.0
end

local function refreshWeatherParticles()
	local weather = tostring(ReplicatedStorage:GetAttribute("WorldWeather") or "Ensolarado")
	local scale = getQualityScale()

	if weather == "ChuvaLeve" then
		rainEmitter.Rate = if scale <= 0.2 then 0 else math.round(105 * scale)
		leafEmitter.Rate = 0
	elseif weather == "FolhasVento" then
		rainEmitter.Rate = 0
		leafEmitter.Rate = math.max(3, math.round(24 * scale))
	else
		rainEmitter.Rate = 0
		leafEmitter.Rate = 0
	end
end

ReplicatedStorage:GetAttributeChangedSignal("WorldWeather"):Connect(refreshWeatherParticles)
localPlayer:GetAttributeChangedSignal("VfxQuality"):Connect(refreshWeatherParticles)
refreshWeatherParticles()

--------------------------------------------------------------------------------
-- 3. Loop leve (0.35s para região + tracking do emissor de clima)
--------------------------------------------------------------------------------

local regionCheckAccum = 0
RunService.Heartbeat:Connect(function(dt: number)
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end

	-- Posiciona o emissor de clima acima do jogador
	weatherPart.CFrame = CFrame.new(root.Position + Vector3.new(0, 38, 0))

	regionCheckAccum += dt
	if regionCheckAccum < 0.35 then
		return
	end
	regionCheckAccum = 0

	if localPlayer:GetAttribute("IsMenuOpen") == true and localPlayer:GetAttribute("ActiveMenu") == "MainMenu" then
		return
	end

	local region = WorldConfig.GetRegionAt(root.Position)
	if region and region.Id ~= currentRegionId then
		local now = os.clock()
		if (now - lastRegionAnnounceAt) >= 1.5 then
			currentRegionId = region.Id
			lastRegionAnnounceAt = now
			localPlayer:SetAttribute("CurrentRegionId", region.Id)
			localPlayer:SetAttribute("CurrentRegionName", region.Name)
			showRegionBanner(region)
		end
	end
end)
