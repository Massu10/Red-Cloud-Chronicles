--!strict
-- WorldEnvironmentServer.server.luau
-- Etapa G: Ciclo Dia/Noite suave, alternância de Clima autoritativa e registro de tags via CollectionService.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))

local rng = Random.new()

--------------------------------------------------------------------------------
-- 1. Registro de tags via CollectionService para otimização e sistemas de mundo aberto
--------------------------------------------------------------------------------

local function tagWorldObjects()
	local mapFolder = workspace:FindFirstChild("MapaTeste")
	if not mapFolder then
		return
	end

	for _, desc in mapFolder:GetDescendants() do
		if desc:IsA("BasePart") then
			local lower = string.lower(desc.Name)
			if string.find(lower, "galho", 1, true) then
				CollectionService:AddTag(desc, "TreeBranch")
				CollectionService:AddTag(desc, "ParkourSurface")
			elseif string.find(lower, "troncogigante", 1, true) or string.find(lower, "falesia", 1, true) then
				CollectionService:AddTag(desc, "WallRunSurface")
			elseif string.find(lower, "agua", 1, true) then
				CollectionService:AddTag(desc, "WaterSurface")
			end
		elseif desc:IsA("Folder") then
			if desc.Name == "FlorestaDensa"
				or desc.Name == "BosqueArvoresGigantes"
				or desc.Name == "DesfiladeiroPedras"
				or desc.Name == "ClareiraRenegados"
			then
				CollectionService:AddTag(desc, "OpenWorldRegion")
			end
		end
	end
end

task.spawn(function()
	-- Aguarda breve instante caso o mapa esteja finalizando montagem inicial
	task.wait(0.25)
	tagWorldObjects()
end)

--------------------------------------------------------------------------------
-- 2. Ciclo Dia/Noite e Clima Autoritativos
--------------------------------------------------------------------------------

local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
if not atmosphere then
	atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "Atmosphere"
	atmosphere.Parent = Lighting
end

local currentWeather: WorldConfig.WeatherId = "Ensolarado"
local function syncWeatherAttributes(weather: WorldConfig.WeatherId)
	ReplicatedStorage:SetAttribute("WorldWeather", weather)
	local eff = (WorldConfig.WeatherCombatEffects :: any)[weather]
	ReplicatedStorage:SetAttribute("WorldWeatherEffect", if eff then eff.Label else "")
end
syncWeatherAttributes(currentWeather)

local function lerpColor(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, math.clamp(t, 0, 1))
end

local function lerpNum(a: number, b: number, t: number): number
	return a + (b - a) * math.clamp(t, 0, 1)
end

local function updateLightingForTimeAndWeather(clockTime: number, weather: WorldConfig.WeatherId)
	-- Calcula fator de luz solar (0 = meia-noite, 1 = meio-dia)
	local dayFactor = 0
	if clockTime >= 6 and clockTime <= 18 then
		dayFactor = math.sin(((clockTime - 6) / 12) * math.pi)
	end

	local sunsetFactor = 0
	if clockTime >= 16.5 and clockTime <= 19.5 then
		sunsetFactor = 1 - math.abs(clockTime - 18.0) / 1.5
	elseif clockTime >= 5.0 and clockTime <= 7.5 then
		sunsetFactor = 1 - math.abs(clockTime - 6.25) / 1.25
	end

	local weatherDim = 1.0
	local weatherDensity = 0.24
	local weatherHaze = 1.25
	if weather == "Nublado" then
		weatherDim = 0.78
		weatherDensity = 0.34
		weatherHaze = 1.85
	elseif weather == "ChuvaLeve" then
		weatherDim = 0.64
		weatherDensity = 0.42
		weatherHaze = 2.4
	elseif weather == "Neblina" then
		weatherDim = 0.72
		weatherDensity = 0.48
		weatherHaze = 3.2
	elseif weather == "FolhasVento" then
		weatherDim = 0.94
		weatherDensity = 0.28
		weatherHaze = 1.45
	end

	local nightAmbient = Color3.fromRGB(48, 56, 82)
	local dayAmbient = Color3.fromRGB(108, 102, 96)
	local sunsetAmbient = Color3.fromRGB(132, 96, 82)

	local baseAmbient = lerpColor(nightAmbient, dayAmbient, dayFactor)
	if sunsetFactor > 0.01 then
		baseAmbient = lerpColor(baseAmbient, sunsetAmbient, sunsetFactor * 0.65)
	end

	local nightOutdoor = Color3.fromRGB(58, 68, 96)
	local dayOutdoor = Color3.fromRGB(148, 138, 124)
	local sunsetOutdoor = Color3.fromRGB(178, 120, 86)

	local baseOutdoor = lerpColor(nightOutdoor, dayOutdoor, dayFactor)
	if sunsetFactor > 0.01 then
		baseOutdoor = lerpColor(baseOutdoor, sunsetOutdoor, sunsetFactor * 0.7)
	end

	Lighting.Brightness = lerpNum(0.85, 2.55, dayFactor) * weatherDim
	Lighting.Ambient = baseAmbient
	Lighting.OutdoorAmbient = baseOutdoor

	if atmosphere and atmosphere.Parent then
		local nightAtmo = Color3.fromRGB(74, 88, 126)
		local dayAtmo = Color3.fromRGB(234, 218, 196)
		local sunsetAtmo = Color3.fromRGB(246, 168, 118)
		local atmoColor = lerpColor(nightAtmo, dayAtmo, dayFactor)
		if sunsetFactor > 0.01 then
			atmoColor = lerpColor(atmoColor, sunsetAtmo, sunsetFactor * 0.75)
		end
		atmosphere.Color = atmoColor
		atmosphere.Density = weatherDensity
		atmosphere.Haze = weatherHaze
		atmosphere.Glare = if weather == "Ensolarado" then lerpNum(0.05, 0.30, dayFactor) else 0.08
	end
end

-- Loop suave do Ciclo Dia/Noite (atualiza iluminação a ~4 Hz para zero peso)
local hoursPerSecond = 24 / math.max(60, WorldConfig.DayCycleDurationSeconds)
local accum = 0
RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.25)
	accum += clampedDt
	if accum < 0.25 then
		return
	end
	local step = accum
	accum = 0

	local nextTime = (Lighting.ClockTime + hoursPerSecond * step) % 24
	Lighting.ClockTime = nextTime
	updateLightingForTimeAndWeather(nextTime, currentWeather)
end)

-- Loop de alternância de clima
task.spawn(function()
	while true do
		local waitSecs = rng:NextNumber(WorldConfig.WeatherChangeMinSeconds, WorldConfig.WeatherChangeMaxSeconds)
		task.wait(waitSecs)

		local candidates = WorldConfig.WeatherOrder
		local nextWeather = candidates[rng:NextInteger(1, #candidates)]
		if nextWeather == currentWeather and #candidates > 1 then
			nextWeather = candidates[(rng:NextInteger(1, #candidates) % #candidates) + 1]
		end
		currentWeather = nextWeather
		syncWeatherAttributes(currentWeather)
		updateLightingForTimeAndWeather(Lighting.ClockTime, currentWeather)
	end
end)
