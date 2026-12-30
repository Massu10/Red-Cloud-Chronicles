--!strict
-- LockOnController.client.luau
-- Sistema de Lock-on (Foco no Alvo) via Tab ou Botão do Meio do Mouse (MMB).
-- Mantém ObjectValue "LockedTarget" e atributos IsLockedOn / LockedTargetName no LocalPlayer,
-- exibe indicador 3D BillboardGui ("LockOnMarker") no HumanoidRootPart do alvo e aplica
-- câmera assistida suave no RenderStepped (Camera.Value + 3).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local localPlayer = Players.LocalPlayer

local MAX_LOCK_DISTANCE = 75
local MAX_MAINTAIN_DISTANCE = 90
local DUMMY_TAG = "CombatDummy"
local CAMERA_BIND_NAME = "NaruGameLockOnCamera"

local ShinobiSound: any = nil
do
	local sharedFolder = ReplicatedStorage:WaitForChild("Shared", 10)
	local soundModule = sharedFolder and sharedFolder:WaitForChild("ShinobiSound", 10)
	if soundModule and soundModule:IsA("ModuleScript") then
		local ok, loaded = pcall(require, soundModule)
		if ok and type(loaded) == "table" then
			ShinobiSound = loaded
		end
	end
end

local function playLockSound()
	if ShinobiSound and type(ShinobiSound.Play) == "function" then
		ShinobiSound.Play("LockOn")
	end
end

local lockedTargetValue: ObjectValue
do
	local existing = localPlayer:FindFirstChild("LockedTarget")
	if existing and existing:IsA("ObjectValue") then
		lockedTargetValue = existing
	else
		local created = Instance.new("ObjectValue")
		created.Name = "LockedTarget"
		created.Value = nil
		created.Parent = localPlayer
		lockedTargetValue = created
	end
end

local lockOnRequestEvent: BindableEvent
do
	local existing = localPlayer:FindFirstChild("LockOnRequestEvent")
	if existing and existing:IsA("BindableEvent") then
		lockOnRequestEvent = existing
	else
		local created = Instance.new("BindableEvent")
		created.Name = "LockOnRequestEvent"
		created.Parent = localPlayer
		lockOnRequestEvent = created
	end
end

localPlayer:SetAttribute("IsLockedOn", false)
localPlayer:SetAttribute("LockedTargetName", "")

local camera: Camera? = Workspace.CurrentCamera
local currentCharacter: Model? = nil
local currentHumanoid: Humanoid? = nil
local currentRootPart: BasePart? = nil

local lockedModel: Model? = nil
local lockedHumanoid: Humanoid? = nil
local lockedRootPart: BasePart? = nil
local activeMarker: BillboardGui? = nil
local activeReticleFrame: Frame? = nil

local targetConnections: { RBXScriptConnection } = {}
local characterConnections: { RBXScriptConnection } = {}

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.IgnoreWater = true

local function isMenuOpen(): boolean
	return localPlayer:GetAttribute("IsMenuOpen") == true
end

local function isMainMenuActive(): boolean
	return localPlayer:GetAttribute("IsMenuOpen") == true
		and localPlayer:GetAttribute("ActiveMenu") == "MainMenu"
end

local function isLocalAlive(): boolean
	local hum = currentHumanoid
	local root = currentRootPart
	local char = currentCharacter
	return char ~= nil
		and char.Parent ~= nil
		and hum ~= nil
		and hum.Parent ~= nil
		and hum.Health > 0
		and root ~= nil
		and root.Parent ~= nil
end

local function resolveTargetDisplayName(model: Model): string
	local dummyName = model:GetAttribute("DummyName")
	if typeof(dummyName) == "string" and dummyName ~= "" then
		return dummyName
	end

	local targetPlayer = Players:GetPlayerFromCharacter(model)
	if targetPlayer then
		if targetPlayer.DisplayName ~= "" then
			return targetPlayer.DisplayName
		end
		return targetPlayer.Name
	end

	return model.Name
end

local function disconnectList(list: { RBXScriptConnection })
	for _, conn in list do
		conn:Disconnect()
	end
	table.clear(list)
end

local function destroyMarker()
	if activeMarker then
		activeMarker:Destroy()
		activeMarker = nil
	end
	activeReticleFrame = nil
end

local function unlockTarget(silent: boolean?)
	local wasLocked = lockedModel ~= nil
	disconnectList(targetConnections)
	destroyMarker()

	lockedModel = nil
	lockedHumanoid = nil
	lockedRootPart = nil

	lockedTargetValue.Value = nil
	localPlayer:SetAttribute("IsLockedOn", false)
	localPlayer:SetAttribute("LockedTargetName", "")

	if wasLocked and not silent then
		playLockSound()
	end
end

local function createLockOnMarker(targetRoot: BasePart, displayName: string)
	destroyMarker()

	local existing = targetRoot:FindFirstChild("LockOnMarker")
	if existing then
		existing:Destroy()
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "LockOnMarker"
	billboard.Adornee = targetRoot
	billboard.Size = UDim2.fromOffset(68, 68)
	billboard.StudsOffset = Vector3.zero
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.ClipsDescendants = false
	billboard.ResetOnSpawn = false
	billboard.MaxDistance = 120

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "TargetNameLabel"
	nameLabel.AnchorPoint = Vector2.new(0.5, 1)
	nameLabel.Position = UDim2.new(0.5, 0, 0, 2)
	nameLabel.Size = UDim2.fromOffset(180, 18)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = displayName
	nameLabel.TextSize = 12
	nameLabel.TextColor3 = Color3.fromRGB(255, 224, 148)
	nameLabel.TextStrokeTransparency = 0.25
	nameLabel.TextStrokeColor3 = Color3.fromRGB(20, 10, 10)
	nameLabel.Parent = billboard

	local reticle = Instance.new("Frame")
	reticle.Name = "ReticleFrame"
	reticle.AnchorPoint = Vector2.new(0.5, 0.5)
	reticle.Position = UDim2.fromScale(0.5, 0.5)
	reticle.Size = UDim2.fromOffset(44, 44)
	reticle.BackgroundTransparency = 1
	reticle.Parent = billboard

	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(38, 38)
	ring.BackgroundTransparency = 1
	ring.Parent = reticle

	local ringCorner = Instance.new("UICorner")
	ringCorner.CornerRadius = UDim.new(1, 0)
	ringCorner.Parent = ring

	local ringStroke = Instance.new("UIStroke")
	ringStroke.Thickness = 2.4
	ringStroke.Color = Color3.fromRGB(255, 255, 255)
	ringStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ringStroke.Parent = ring

	local ringGradient = Instance.new("UIGradient")
	ringGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(228, 52, 48)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 212, 88)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(228, 52, 48)),
	})
	ringGradient.Rotation = 45
	ringGradient.Parent = ringStroke

	local tickOffsets = {
		{ pos = UDim2.new(0.5, 0, 0, 2), size = UDim2.fromOffset(3, 9) },
		{ pos = UDim2.new(0.5, 0, 1, -2), size = UDim2.fromOffset(3, 9) },
		{ pos = UDim2.new(0, 2, 0.5, 0), size = UDim2.fromOffset(9, 3) },
		{ pos = UDim2.new(1, -2, 0.5, 0), size = UDim2.fromOffset(9, 3) },
	}
	for i, spec in tickOffsets do
		local tick = Instance.new("Frame")
		tick.Name = "Tick" .. tostring(i)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = spec.pos
		tick.Size = spec.size
		tick.BorderSizePixel = 0
		tick.BackgroundColor3 = Color3.fromRGB(255, 212, 92)
		tick.Parent = reticle

		local tickStroke = Instance.new("UIStroke")
		tickStroke.Thickness = 1
		tickStroke.Color = Color3.fromRGB(165, 26, 26)
		tickStroke.Parent = tick
	end

	local centerDot = Instance.new("Frame")
	centerDot.Name = "CenterDot"
	centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	centerDot.Position = UDim2.fromScale(0.5, 0.5)
	centerDot.Size = UDim2.fromOffset(6, 6)
	centerDot.BorderSizePixel = 0
	centerDot.BackgroundColor3 = Color3.fromRGB(255, 96, 80)
	centerDot.Parent = reticle

	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = centerDot

	billboard.Parent = targetRoot
	activeMarker = billboard
	activeReticleFrame = reticle
end

local function validateCandidate(model: Model, myRootPos: Vector3): (Humanoid?, BasePart?, number?)
	if model == currentCharacter or not model:IsDescendantOf(Workspace) then
		return nil, nil, nil
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local rootPart = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not rootPart or not rootPart:IsA("BasePart") then
		return nil, nil, nil
	end

	local dist = (rootPart.Position - myRootPos).Magnitude
	if dist > MAX_LOCK_DISTANCE then
		return nil, nil, nil
	end

	return humanoid, rootPart, dist
end

local function findBestTarget(): (Model?, Humanoid?, BasePart?)
	local myRoot = currentRootPart
	if not myRoot or not isLocalAlive() then
		return nil, nil, nil
	end

	local cam = camera or Workspace.CurrentCamera
	if not cam then
		return nil, nil, nil
	end
	camera = cam

	local camPos = cam.CFrame.Position
	local camLook = cam.CFrame.LookVector
	local viewportSize = cam.ViewportSize
	if viewportSize.X <= 0 or viewportSize.Y <= 0 then
		viewportSize = Vector2.new(1280, 720)
	end

	local seen: { [Model]: boolean } = {}
	local candidates: { Model } = {}

	local function collectModel(inst: Instance)
		if inst:IsA("Model") and not seen[inst] then
			seen[inst] = true
			table.insert(candidates, inst)
		end
	end

	for _, tagged in CollectionService:GetTagged(DUMMY_TAG) do
		collectModel(tagged)
	end

	for _, tagged in CollectionService:GetTagged("G2Enemy") do
		collectModel(tagged)
	end

	local mapaTeste = Workspace:FindFirstChild("MapaTeste")
	local dummyFolder = mapaTeste and mapaTeste:FindFirstChild("BonecosTreino")
	if dummyFolder then
		for _, child in dummyFolder:GetChildren() do
			collectModel(child)
		end
	end

	for _, otherPlayer in Players:GetPlayers() do
		if otherPlayer ~= localPlayer and otherPlayer.Character then
			collectModel(otherPlayer.Character)
		end
	end

	local bestModel: Model? = nil
	local bestHumanoid: Humanoid? = nil
	local bestRoot: BasePart? = nil
	local bestScore = math.huge

	for _, candidate in candidates do
		local hum, root, dist = validateCandidate(candidate, myRoot.Position)
		if hum and root and dist then
			local toTarget = root.Position - camPos
			local mag = toTarget.Magnitude
			if mag > 0.01 then
				local dot = toTarget.Unit:Dot(camLook)
				if dot > 0.05 then
					local vp, _onScreen = cam:WorldToViewportPoint(root.Position)
					if vp.Z > 0 then
						local dx = (vp.X / viewportSize.X) - 0.5
						local dy = (vp.Y / viewportSize.Y) - 0.5
						local screenDist = math.sqrt(dx * dx + dy * dy)
						local score = screenDist + (dist / MAX_LOCK_DISTANCE) * 0.18
						if score < bestScore then
							bestScore = score
							bestModel = candidate
							bestHumanoid = hum
							bestRoot = root
						end
					end
				end
			end
		end
	end

	return bestModel, bestHumanoid, bestRoot
end

local function lockOntoTarget(model: Model, humanoid: Humanoid, rootPart: BasePart)
	unlockTarget(true)

	local displayName = resolveTargetDisplayName(model)
	lockedModel = model
	lockedHumanoid = humanoid
	lockedRootPart = rootPart

	lockedTargetValue.Value = model
	localPlayer:SetAttribute("IsLockedOn", true)
	localPlayer:SetAttribute("LockedTargetName", displayName)

	createLockOnMarker(rootPart, displayName)
	playLockSound()

	table.insert(
		targetConnections,
		humanoid.Died:Connect(function()
			unlockTarget(false)
		end)
	)
	table.insert(
		targetConnections,
		model.AncestryChanged:Connect(function(_, parent)
			if not parent or not model:IsDescendantOf(Workspace) then
				unlockTarget(false)
			end
		end)
	)
	table.insert(
		targetConnections,
		rootPart.AncestryChanged:Connect(function(_, parent)
			if not parent or not rootPart:IsDescendantOf(Workspace) then
				unlockTarget(false)
			end
		end)
	)
end

local function toggleLockOn()
	if isMenuOpen() or not isLocalAlive() then
		return
	end

	if lockedModel then
		unlockTarget(false)
		return
	end

	local model, hum, root = findBestTarget()
	if model and hum and root then
		lockOntoTarget(model, hum, root)
	end
end

local function isCurrentTargetStillValid(): boolean
	if not lockedModel or not lockedHumanoid or not lockedRootPart then
		return false
	end
	if not isLocalAlive() or not currentRootPart then
		return false
	end
	if not lockedModel:IsDescendantOf(Workspace) or not lockedRootPart:IsDescendantOf(Workspace) then
		return false
	end
	if lockedHumanoid.Health <= 0 then
		return false
	end
	local dist = (lockedRootPart.Position - currentRootPart.Position).Magnitude
	if dist > MAX_MAINTAIN_DISTANCE then
		return false
	end
	return true
end

local function onRenderStep(dt: number)
	if not lockedModel then
		return
	end

	if isMainMenuActive() then
		unlockTarget(true)
		return
	end

	if not isCurrentTargetStillValid() then
		unlockTarget(false)
		return
	end

	local clampedDt = math.min(dt, 0.1)

	if activeReticleFrame then
		activeReticleFrame.Rotation = (activeReticleFrame.Rotation + 90 * clampedDt) % 360
	end

	if isMenuOpen() then
		return
	end

	if localPlayer:GetAttribute("CameraPresetIndex") == 1 then
		return
	end

	local cam = camera or Workspace.CurrentCamera
	local targetRoot = lockedRootPart
	local myChar = currentCharacter
	if not cam or not targetRoot or not myChar then
		return
	end
	camera = cam

	local focusPos = cam.Focus.Position
	local camDist = (cam.CFrame.Position - focusPos).Magnitude
	if camDist < 1 then
		return
	end

	local targetAimPos = targetRoot.Position + Vector3.new(0, 0.8, 0)
	local toTarget = targetAimPos - focusPos
	if toTarget.Magnitude < 0.1 then
		return
	end

	local horizontalDist = Vector3.new(toTarget.X, 0, toTarget.Z).Magnitude
	local rawPitch = math.atan2(toTarget.Y, math.max(0.01, horizontalDist))
	local desiredPitch = math.clamp(rawPitch - 0.16, math.rad(-45), math.rad(25))
	local yaw = math.atan2(-toTarget.X, -toTarget.Z)

	local desiredRotation = CFrame.Angles(0, yaw, 0) * CFrame.Angles(desiredPitch, 0, 0)
	local desiredLook = desiredRotation.LookVector
	local desiredCamPos = focusPos - desiredLook * camDist

	local excludeList: { Instance } = { myChar }
	if lockedModel then
		table.insert(excludeList, lockedModel)
	end
	raycastParams.FilterDescendantsInstances = excludeList
	local camRay = Workspace:Raycast(focusPos, desiredCamPos - focusPos, raycastParams)
	if camRay then
		local safeDist = math.max(1.5, (camRay.Position - focusPos).Magnitude - 0.45)
		desiredCamPos = focusPos - desiredLook * safeDist
	end

	local desiredCFrame = CFrame.lookAt(desiredCamPos, focusPos + desiredLook * 20)
	local alpha = 1 - math.exp(-10 * clampedDt)
	cam.CFrame = cam.CFrame:Lerp(desiredCFrame, alpha)
end

local function cleanupCharacter()
	disconnectList(characterConnections)
	unlockTarget(true)
	currentCharacter = nil
	currentHumanoid = nil
	currentRootPart = nil
end

local function onCharacterAdded(character: Model)
	cleanupCharacter()
	currentCharacter = character

	local hum = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if currentCharacter ~= character then
		return
	end
	if not hum or not hum:IsA("Humanoid") or not root or not root:IsA("BasePart") then
		return
	end

	currentHumanoid = hum
	currentRootPart = root

	table.insert(
		characterConnections,
		hum.Died:Connect(function()
			unlockTarget(true)
		end)
	)
end

lockOnRequestEvent.Event:Connect(function(action: unknown)
	if action == "Acquire" then
		if lockedModel == nil and not isMenuOpen() and isLocalAlive() then
			local model, hum, root = findBestTarget()
			if model and hum and root then
				lockOntoTarget(model, hum, root)
			end
		end
	elseif action == "Release" then
		if lockedModel ~= nil then
			unlockTarget(false)
		end
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if isMenuOpen() then
		return
	end

	if input.KeyCode == Enum.KeyCode.Tab then
		toggleLockOn()
	elseif input.UserInputType == Enum.UserInputType.MouseButton3 and not gameProcessed then
		toggleLockOn()
	end
end)

localPlayer:GetAttributeChangedSignal("IsMenuOpen"):Connect(function()
	if isMainMenuActive() and lockedModel then
		unlockTarget(true)
	end
end)

localPlayer:GetAttributeChangedSignal("ActiveMenu"):Connect(function()
	if isMainMenuActive() and lockedModel then
		unlockTarget(true)
	end
end)

Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	camera = Workspace.CurrentCamera
end)

localPlayer.CharacterAdded:Connect(onCharacterAdded)
localPlayer.CharacterRemoving:Connect(function()
	cleanupCharacter()
end)

if localPlayer.Character then
	task.spawn(onCharacterAdded, localPlayer.Character)
end

RunService:BindToRenderStep(CAMERA_BIND_NAME, Enum.RenderPriority.Camera.Value + 3, onRenderStep)
