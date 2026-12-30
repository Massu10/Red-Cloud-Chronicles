--!strict
-- ParkourController.client.luau
-- Controla o circuito cronometrado de parkour (ParkourCP_0 .. ParkourCP_5) e a HUD compacta no topo centro.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

-- Remove instância anterior caso exista
for _, child in playerGui:GetChildren() do
	if child.Name == "ParkourTimerGui" then
		child:Destroy()
	end
end

-- Carregamento seguro do módulo ShinobiSound (sem travar inicialização)
local shinobiSound: any = nil
do
	local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
	local soundMod = if sharedFolder then sharedFolder:FindFirstChild("ShinobiSound") else nil
	if soundMod and soundMod:IsA("ModuleScript") then
		local ok, mod = pcall(require, soundMod)
		if ok then
			shinobiSound = mod
		end
	else
		task.spawn(function()
			local sharedAsync = ReplicatedStorage:WaitForChild("Shared", 10)
			if not sharedAsync then
				return
			end
			local modAsync = sharedAsync:WaitForChild("ShinobiSound", 10)
			if modAsync and modAsync:IsA("ModuleScript") then
				local ok, mod = pcall(require, modAsync)
				if ok then
					shinobiSound = mod
				end
			end
		end)
	end
end

local function playSound(soundName: string)
	if shinobiSound and type(shinobiSound.Play) == "function" then
		pcall(shinobiSound.Play, soundName)
	end
end

-- Constantes do percurso
local START_RADIUS = 6.5
local CHECKPOINT_RADIUS = 7.0
local LEAVE_START_RADIUS = 8.5
local RESTART_COOLDOWN = 1.25
local TOAST_DURATION = 4.0
local TOTAL_CHECKPOINTS = 5

local COLOR_PULSE_GOLD = Color3.fromRGB(255, 214, 72)
local COLOR_PULSE_GREEN = Color3.fromRGB(84, 245, 148)
local COLOR_START_IDLE = Color3.fromRGB(62, 232, 122)

local HIDDEN_MENUS: { [string]: boolean } = {
	MainMenu = true,
	Customization = true,
	Shop = true,
	Settings = true,
}

-- Localização segura dos checkpoints no Workspace
type CheckpointEntry = {
	index: number,
	model: Model,
	ring: BasePart,
	baseColor: Color3,
	baseSize: Vector3,
	baseTransparency: number,
}

local checkpoints: { [number]: CheckpointEntry } = {}
local courseReady = false

local function loadCheckpoints(): boolean
	local mapa = workspace:WaitForChild("MapaTeste", 20)
	if not mapa then
		return false
	end
	local folder = mapa:WaitForChild("PercursoParkour", 20)
	if not folder then
		return false
	end

	local loaded: { [number]: CheckpointEntry } = {}
	for idx = 0, TOTAL_CHECKPOINTS do
		local cpName = "ParkourCP_" .. tostring(idx)
		local model = folder:WaitForChild(cpName, 15)
		if not model or not model:IsA("Model") then
			return false
		end
		local ring = model:WaitForChild("Ring", 10)
		if not ring or not ring:IsA("BasePart") then
			return false
		end
		loaded[idx] = {
			index = idx,
			model = model,
			ring = ring,
			baseColor = ring.Color,
			baseSize = ring.Size,
			baseTransparency = ring.Transparency,
		}
	end

	checkpoints = loaded
	return true
end

-- ============================================================================
-- UI COMPACTA NO TOPO CENTRO (ParkourTimerGui)
-- ============================================================================
local parkourGui = Instance.new("ScreenGui")
parkourGui.Name = "ParkourTimerGui"
parkourGui.ResetOnSpawn = false
parkourGui.IgnoreGuiInset = false
parkourGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
parkourGui.DisplayOrder = 12
parkourGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
parkourGui.Enabled = false
parkourGui.Parent = playerGui

local function addCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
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

local function addGradient(parent: Instance, topColor: Color3, bottomColor: Color3)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(topColor, bottomColor)
	gradient.Rotation = 115
	gradient.Parent = parent
end

-- Painel do cronômetro ativo
local timerPanel = Instance.new("Frame")
timerPanel.Name = "TimerPanel"
timerPanel.AnchorPoint = Vector2.new(0.5, 0)
timerPanel.Position = UDim2.new(0.5, 0, 0, 16)
timerPanel.Size = UDim2.fromOffset(318, 60)
timerPanel.BackgroundColor3 = Color3.fromRGB(13, 17, 25)
timerPanel.BackgroundTransparency = 0.14
timerPanel.BorderSizePixel = 0
timerPanel.Visible = false
timerPanel.Parent = parkourGui
addCorner(timerPanel, 10)
addStroke(timerPanel, Color3.fromRGB(76, 224, 198), 0.52, 1.2)
addGradient(timerPanel, Color3.fromRGB(22, 28, 40), Color3.fromRGB(10, 13, 19))

local timerScale = Instance.new("UIScale")
timerScale.Scale = 1
timerScale.Parent = timerPanel

local titleTag = Instance.new("TextLabel")
titleTag.Name = "CourseTitle"
titleTag.Position = UDim2.fromOffset(12, 6)
titleTag.Size = UDim2.fromOffset(120, 14)
titleTag.BackgroundTransparency = 1
titleTag.Font = Enum.Font.GothamBold
titleTag.Text = "PERCURSO SHINOBI"
titleTag.TextColor3 = Color3.fromRGB(76, 224, 198)
titleTag.TextSize = 10
titleTag.TextXAlignment = Enum.TextXAlignment.Left
titleTag.Parent = timerPanel

local timeLabel = Instance.new("TextLabel")
timeLabel.Name = "TimeLabel"
timeLabel.Position = UDim2.fromOffset(12, 22)
timeLabel.Size = UDim2.fromOffset(112, 30)
timeLabel.BackgroundTransparency = 1
timeLabel.Font = Enum.Font.Code
timeLabel.Text = "00.00s"
timeLabel.TextColor3 = Color3.fromRGB(244, 247, 255)
timeLabel.TextSize = 22
timeLabel.TextXAlignment = Enum.TextXAlignment.Left
timeLabel.Parent = timerPanel

local checkpointLabel = Instance.new("TextLabel")
checkpointLabel.Name = "CheckpointLabel"
checkpointLabel.Position = UDim2.fromOffset(132, 10)
checkpointLabel.Size = UDim2.fromOffset(92, 18)
checkpointLabel.BackgroundTransparency = 1
checkpointLabel.Font = Enum.Font.GothamBold
checkpointLabel.Text = "CP 1/5"
checkpointLabel.TextColor3 = Color3.fromRGB(255, 206, 86)
checkpointLabel.TextSize = 13
checkpointLabel.TextXAlignment = Enum.TextXAlignment.Left
checkpointLabel.Parent = timerPanel

local bestTimeLabel = Instance.new("TextLabel")
bestTimeLabel.Name = "BestTimeLabel"
bestTimeLabel.Position = UDim2.fromOffset(132, 32)
bestTimeLabel.Size = UDim2.fromOffset(112, 18)
bestTimeLabel.BackgroundTransparency = 1
bestTimeLabel.Font = Enum.Font.GothamMedium
bestTimeLabel.Text = "Recorde: --"
bestTimeLabel.TextColor3 = Color3.fromRGB(165, 178, 204)
bestTimeLabel.TextSize = 11
bestTimeLabel.TextXAlignment = Enum.TextXAlignment.Left
bestTimeLabel.Parent = timerPanel

local cancelButton = Instance.new("TextButton")
cancelButton.Name = "CancelButton"
cancelButton.AnchorPoint = Vector2.new(1, 0.5)
cancelButton.Position = UDim2.new(1, -10, 0.5, 0)
cancelButton.Size = UDim2.fromOffset(72, 28)
cancelButton.BackgroundColor3 = Color3.fromRGB(48, 24, 30)
cancelButton.BackgroundTransparency = 0.15
cancelButton.BorderSizePixel = 0
cancelButton.AutoButtonColor = true
cancelButton.Font = Enum.Font.GothamBold
cancelButton.Text = "Cancelar"
cancelButton.TextColor3 = Color3.fromRGB(255, 132, 142)
cancelButton.TextSize = 11
cancelButton.Parent = timerPanel
addCorner(cancelButton, 6)
addStroke(cancelButton, Color3.fromRGB(230, 88, 102), 0.55, 1)

-- Banner de Toast de conclusão (4s)
local toastPanel = Instance.new("Frame")
toastPanel.Name = "CompletionToast"
toastPanel.AnchorPoint = Vector2.new(0.5, 0)
toastPanel.Position = UDim2.new(0.5, 0, 0, 20)
toastPanel.Size = UDim2.fromOffset(420, 44)
toastPanel.BackgroundColor3 = Color3.fromRGB(16, 22, 32)
toastPanel.BackgroundTransparency = 0.10
toastPanel.BorderSizePixel = 0
toastPanel.Visible = false
toastPanel.Parent = parkourGui
addCorner(toastPanel, 10)
local toastStroke = addStroke(toastPanel, Color3.fromRGB(255, 206, 86), 0.25, 1.4)
addGradient(toastPanel, Color3.fromRGB(28, 35, 50), Color3.fromRGB(12, 16, 24))

local toastScale = Instance.new("UIScale")
toastScale.Scale = 1
toastScale.Parent = toastPanel

local toastLabel = Instance.new("TextLabel")
toastLabel.Name = "ToastLabel"
toastLabel.Size = UDim2.new(1, -24, 1, 0)
toastLabel.Position = UDim2.fromOffset(12, 0)
toastLabel.BackgroundTransparency = 1
toastLabel.Font = Enum.Font.GothamBold
toastLabel.Text = ""
toastLabel.TextColor3 = Color3.fromRGB(255, 218, 102)
toastLabel.TextSize = 14
toastLabel.Parent = toastPanel

-- ============================================================================
-- ESTADO E CONEXÕES (ZERO LEAKS)
-- ============================================================================
local isRunning = false
local nextIndex = 0
local startTime = 0
local bestTime: number? = nil
local lastEndedAt = 0
local waitingToLeaveStart = false
local isToastVisible = false
local toastToken = 0
local toastTween: Tween? = nil

local currentCharacter: Model? = nil
local currentRoot: BasePart? = nil
local currentHumanoid: Humanoid? = nil

local globalConnections: { RBXScriptConnection } = {}
local characterConnections: { RBXScriptConnection } = {}
local cameraViewportConn: RBXScriptConnection? = nil

local function getActiveMenu(): string
	local val = localPlayer:GetAttribute("ActiveMenu")
	if type(val) == "string" then
		return val
	end
	return ""
end

local function isMenuBlocked(): boolean
	return HIDDEN_MENUS[getActiveMenu()] == true
end

local function syncGuiVisibility()
	local blocked = isMenuBlocked()
	timerPanel.Visible = isRunning and not blocked
	toastPanel.Visible = isToastVisible and not blocked
	parkourGui.Enabled = not blocked and (isRunning or isToastVisible)
end

local function formatTime(seconds: number): string
	local clamped = math.max(0, seconds)
	return string.format("%05.2fs", clamped)
end

local function updateBestTimeText()
	if bestTime ~= nil then
		bestTimeLabel.Text = string.format("Recorde: %.2fs", bestTime)
	else
		bestTimeLabel.Text = "Recorde: --"
	end
end

local function restoreAllRings()
	for _, cp in pairs(checkpoints) do
		cp.ring.Color = cp.baseColor
		cp.ring.Size = cp.baseSize
		cp.ring.Transparency = cp.baseTransparency
	end
end

local function updateCheckpointVisuals(now: number)
	if not courseReady then
		return
	end

	local pulse = 0.5 + 0.5 * math.sin(now * 5.2)

	if not isRunning then
		for idx, cp in pairs(checkpoints) do
			if idx == 0 then
				cp.ring.Color = COLOR_START_IDLE:Lerp(COLOR_PULSE_GREEN, pulse)
				cp.ring.Transparency = 0.16 + (1 - pulse) * 0.16
				local s = 1.0 + pulse * 0.06
				cp.ring.Size = Vector3.new(cp.baseSize.X, cp.baseSize.Y * s, cp.baseSize.Z * s)
			else
				cp.ring.Color = cp.baseColor
				cp.ring.Transparency = cp.baseTransparency
				cp.ring.Size = cp.baseSize
			end
		end
		return
	end

	for idx, cp in pairs(checkpoints) do
		if idx == nextIndex then
			cp.ring.Color = COLOR_PULSE_GOLD:Lerp(COLOR_PULSE_GREEN, pulse)
			cp.ring.Transparency = 0.06 + (1 - pulse) * 0.24
			local s = 1.02 + pulse * 0.10
			cp.ring.Size = Vector3.new(cp.baseSize.X, cp.baseSize.Y * s, cp.baseSize.Z * s)
		elseif idx < nextIndex then
			cp.ring.Color = cp.baseColor
			cp.ring.Transparency = 0.72
			cp.ring.Size = cp.baseSize
		else
			cp.ring.Color = cp.baseColor
			cp.ring.Transparency = 0.35
			cp.ring.Size = cp.baseSize
		end
	end
end

local function showCompletionToast(message: string, isRecord: boolean)
	toastToken += 1
	local myToken = toastToken

	if toastTween then
		toastTween:Cancel()
		toastTween = nil
	end

	toastLabel.Text = message
	toastLabel.TextColor3 = if isRecord then Color3.fromRGB(255, 220, 96) else Color3.fromRGB(116, 238, 198)
	toastStroke.Color = if isRecord then Color3.fromRGB(255, 206, 86) else Color3.fromRGB(76, 224, 198)

	isToastVisible = true
	toastPanel.BackgroundTransparency = 0.85
	toastLabel.TextTransparency = 0.85
	syncGuiVisibility()

	toastTween = TweenService:Create(toastPanel, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 0.10,
	})
	toastTween:Play()
	TweenService:Create(toastLabel, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		TextTransparency = 0,
	}):Play()

	task.delay(TOAST_DURATION, function()
		if toastToken ~= myToken or not parkourGui.Parent then
			return
		end
		isToastVisible = false
		syncGuiVisibility()
	end)
end

local function cancelRun(requireLeaveStart: boolean)
	if not isRunning then
		return
	end
	isRunning = false
	nextIndex = 0
	lastEndedAt = os.clock()
	if requireLeaveStart then
		waitingToLeaveStart = true
	end
	restoreAllRings()
	syncGuiVisibility()
end

local function startRun()
	isRunning = true
	nextIndex = 1
	startTime = os.clock()
	waitingToLeaveStart = false
	timeLabel.Text = "00.00s"
	checkpointLabel.Text = string.format("CP %d/%d", nextIndex, TOTAL_CHECKPOINTS)
	updateBestTimeText()
	playSound("Checkpoint")
	syncGuiVisibility()
end

local function finishRun()
	local elapsed = os.clock() - startTime
	isRunning = false
	nextIndex = 0
	lastEndedAt = os.clock()
	waitingToLeaveStart = false

	local isRecord = bestTime == nil or elapsed < (bestTime :: number)
	if isRecord then
		bestTime = elapsed
	end

	playSound("ParkourFinish")
	task.spawn(function()
		local remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", 10)
		local remote = remotes and remotes:FindFirstChild("G2Action")
		if remote and remote:IsA("RemoteEvent") then
			remote:FireServer("AddProgress", "G2_ParkourFinish")
		end
	end)
	restoreAllRings()
	syncGuiVisibility()

	local message = if isRecord
		then string.format("PERCURSO COMPLETO! %.2fs (RECORDE!)", elapsed)
		else string.format("PERCURSO COMPLETO! %.2fs", elapsed)
	showCompletionToast(message, isRecord)
end

-- Escala responsiva individual por UIScale
local function updateResponsiveScale()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		return
	end
	local rawScale = math.min(viewport.X / 1280, viewport.Y / 720)
	local clamped = math.clamp(rawScale, 0.72, 1.05)
	timerScale.Scale = clamped
	toastScale.Scale = clamped
end

local function bindCameraScale()
	if cameraViewportConn then
		cameraViewportConn:Disconnect()
		cameraViewportConn = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		cameraViewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
		updateResponsiveScale()
	end
end

-- Ciclo de vida do personagem
local function clearCharacterConnections()
	for _, conn in ipairs(characterConnections) do
		conn:Disconnect()
	end
	table.clear(characterConnections)
	currentRoot = nil
	currentHumanoid = nil
end

local function bindCharacter(character: Model)
	clearCharacterConnections()
	currentCharacter = character

	local hrp = character:WaitForChild("HumanoidRootPart", 10)
	local hum = character:WaitForChild("Humanoid", 10)
	if currentCharacter ~= character then
		return
	end

	if hrp and hrp:IsA("BasePart") then
		currentRoot = hrp
	end
	if hum and hum:IsA("Humanoid") then
		currentHumanoid = hum
		table.insert(characterConnections, hum.Died:Connect(function()
			cancelRun(false)
		end))
	end
end

-- Conexões globais
table.insert(globalConnections, localPlayer.CharacterAdded:Connect(bindCharacter))
table.insert(globalConnections, localPlayer.CharacterRemoving:Connect(function(character)
	if currentCharacter == character then
		currentCharacter = nil
		clearCharacterConnections()
		cancelRun(false)
	end
end))
if localPlayer.Character then
	bindCharacter(localPlayer.Character)
end

table.insert(globalConnections, localPlayer:GetAttributeChangedSignal("ActiveMenu"):Connect(function()
	if getActiveMenu() == "MainMenu" then
		cancelRun(false)
	end
	syncGuiVisibility()
end))

table.insert(globalConnections, cancelButton.Activated:Connect(function()
	cancelRun(true)
end))

table.insert(globalConnections, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCameraScale))
bindCameraScale()

-- Inicialização assíncrona segura dos checkpoints e loop principal
task.spawn(function()
	if not loadCheckpoints() then
		warn("[ParkourController] PercursoParkour ou checkpoints ParkourCP_0..5 não encontrados no Workspace.")
		return
	end
	courseReady = true
	updateBestTimeText()

	table.insert(globalConnections, RunService.RenderStepped:Connect(function()
		local now = os.clock()
		updateCheckpointVisuals(now)

		local root = currentRoot
		local hum = currentHumanoid
		if not root or not root.Parent or not hum or hum.Health <= 0 then
			return
		end

		if getActiveMenu() == "MainMenu" then
			if isRunning then
				cancelRun(false)
			end
			return
		end

		if not isRunning then
			if isMenuBlocked() then
				return
			end
			local cpStart = checkpoints[0]
			if not cpStart then
				return
			end
			local distStart = (root.Position - cpStart.ring.Position).Magnitude
			if waitingToLeaveStart then
				if distStart > LEAVE_START_RADIUS then
					waitingToLeaveStart = false
				end
				return
			end
			if distStart <= START_RADIUS and (now - lastEndedAt) >= RESTART_COOLDOWN then
				startRun()
			end
			return
		end

		-- Atualiza HUD durante corrida
		timeLabel.Text = formatTime(now - startTime)

		local targetCp = checkpoints[nextIndex]
		if not targetCp then
			return
		end

		local dist = (root.Position - targetCp.ring.Position).Magnitude
		if dist <= CHECKPOINT_RADIUS then
			if nextIndex >= TOTAL_CHECKPOINTS then
				finishRun()
			else
				nextIndex += 1
				checkpointLabel.Text = string.format("CP %d/%d", nextIndex, TOTAL_CHECKPOINTS)
				playSound("Checkpoint")
			end
		end
	end))
end)

parkourGui.Destroying:Connect(function()
	clearCharacterConnections()
	if cameraViewportConn then
		cameraViewportConn:Disconnect()
		cameraViewportConn = nil
	end
	for _, conn in ipairs(globalConnections) do
		conn:Disconnect()
	end
	table.clear(globalConnections)
end)
