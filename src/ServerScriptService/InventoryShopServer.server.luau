--!strict
-- InventoryShopServer.server.luau
-- Autoridade no servidor para Inventário (equipáveis, consumíveis), Loja Robux (MarketplaceService),
-- QoL (teleportes rápidos com rate-limit) e Painel Debug restrito ao criador/Studio.

local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CombatConfig = require(ReplicatedStorage:WaitForChild("CombatConfig"))
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local InventoryConfig = require(SharedFolder:WaitForChild("InventoryConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = script.Parent:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local InventoryBridge = require(CoreFolder:WaitForChild("InventoryBridge"))

--------------------------------------------------------------------------------
-- RemoteEvents via RemotesRegistry
--------------------------------------------------------------------------------

local inventoryRemote = RemotesRegistry.GetOrCreateRemoteEvent(InventoryConfig.InventoryRemoteName)
local shopRemote = RemotesRegistry.GetOrCreateRemoteEvent(InventoryConfig.ShopRemoteName)
local qolRemote = RemotesRegistry.GetOrCreateRemoteEvent(InventoryConfig.QoLRemoteName)
local debugRemote = RemotesRegistry.GetOrCreateRemoteEvent(InventoryConfig.DebugRemoteName)

--------------------------------------------------------------------------------
-- Tipos e estado por jogador
--------------------------------------------------------------------------------

type PlayerInventoryState = {
	owned: { [string]: boolean },
	equipped: { [string]: string? },
	consumables: { [string]: number },
	consumableCooldowns: { [string]: number },
	lastQoLTime: number,
	lastShopTime: number,
	charAddedConn: RBXScriptConnection?,
}

local playerStates: { [Player]: PlayerInventoryState } = {}

local EQUIP_VISUAL_PREFIX = "EquippedItem_"

local validSlotSet: { [string]: boolean } = {}
for _, slotName in InventoryConfig.EquipSlots do
	validSlotSet[slotName] = true
end

local dummySpawnByName: { [string]: CombatConfig.DummySpawnConfig } = {}
for _, spawnCfg in CombatConfig.DummySpawns do
	dummySpawnByName[spawnCfg.Name] = spawnCfg
end

--------------------------------------------------------------------------------
-- Helpers gerais e de autorização
--------------------------------------------------------------------------------

local function isDebugAuthorized(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	return game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
end

local function getAliveCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character or not character.Parent then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not rootPart or not rootPart:IsA("BasePart") or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, humanoid, rootPart
end

local function createInitialState(): PlayerInventoryState
	local owned: { [string]: boolean } = {}
	for _, itemId in InventoryConfig.InitialOwnedEquipables do
		owned[itemId] = true
	end

	local equipped: { [string]: string? } = {}
	for slotName, defaultId in InventoryConfig.DefaultEquipped do
		equipped[slotName] = defaultId
	end

	local consumables: { [string]: number } = {}
	for itemId, cfg in InventoryConfig.Consumables do
		consumables[itemId] = cfg.InitialQty
	end

	return {
		owned = owned,
		equipped = equipped,
		consumables = consumables,
		consumableCooldowns = {},
		lastQoLTime = -100,
		lastShopTime = -100,
		charAddedConn = nil,
	}
end

local function getOrCreateState(player: Player): PlayerInventoryState
	local state = playerStates[player]
	if not state then
		state = createInitialState()
		playerStates[player] = state
	end
	return state
end

local function syncLoadoutAttributes(player: Player, state: PlayerInventoryState)
	local weaponId = state.equipped.Weapon or InventoryConfig.DefaultEquipped.Weapon
	local weaponCfg = InventoryConfig.Equipables[weaponId]
	local fightingStyleId = if weaponCfg and weaponCfg.FightingStyleId
		then weaponCfg.FightingStyleId
		else CombatConfig.DefaultFightingStyleId

	local throwableItemId = state.equipped.Throwable or InventoryConfig.DefaultEquipped.Throwable
	local throwableCfg = InventoryConfig.Equipables[throwableItemId]
	local throwableId = if throwableCfg and throwableCfg.ThrowableId
		then throwableCfg.ThrowableId
		else CombatConfig.DefaultThrowableId

	player:SetAttribute("EquippedFightingStyle", fightingStyleId)
	player:SetAttribute("EquippedThrowable", throwableId)
	player:SetAttribute("EquippedThrowableItemId", throwableItemId)
end

local function syncEquipmentBonuses(player: Player, state: PlayerInventoryState)
	local bonuses = {
		Taijutsu = 0,
		Ninjutsu = 0,
		Chakra = 0,
		Agilidade = 0,
		Vitalidade = 0,
	}
	for _, itemId in state.equipped do
		local cfg = InventoryConfig.Equipables[itemId]
		local bonus = cfg and cfg.StatsBonus
		if typeof(bonus) == "table" then
			for _, statName in { "Taijutsu", "Ninjutsu", "Chakra", "Agilidade", "Vitalidade" } do
				bonuses[statName] += tonumber(bonus[statName]) or 0
			end
		end
	end
	for _, statName in { "Taijutsu", "Ninjutsu", "Chakra", "Agilidade", "Vitalidade" } do
		player:SetAttribute("EquipmentBonus" .. statName, bonuses[statName])
	end

	local profile = PlayerDataService.GetProfile(player)
	if profile then
		local stats = profile.RPG.Stats
		local maxHealth = 100 + (stats.Vitalidade + bonuses.Vitalidade) * 8
		local maxChakra = 100 + (stats.Chakra + bonuses.Chakra) * 5
		local maxStamina = 100 + (stats.Agilidade + bonuses.Agilidade) * 3
		player:SetAttribute("MaxHealthRPG", maxHealth)
		player:SetAttribute("MaxChakraRPG", maxChakra)
		player:SetAttribute("MaxStaminaRPG", maxStamina)
		player:SetAttribute("MaxHealth", maxHealth)
		player:SetAttribute("MaxStamina", maxStamina)
		player:SetAttribute("MaxChakra", maxChakra)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.MaxHealth = maxHealth
			humanoid.Health = math.min(humanoid.Health + 0, maxHealth)
			player:SetAttribute("Stamina", math.min(maxStamina, tonumber(player:GetAttribute("Stamina")) or maxStamina))
			player:SetAttribute("Chakra", math.min(maxChakra, tonumber(player:GetAttribute("Chakra")) or maxChakra))
		end
	end
end

local function getUnmetRequirements(player: Player, itemCfg: any): { [string]: any }
	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		return { ProfileLoaded = false }
	end
	local req = itemCfg.Requirements
	if typeof(req) ~= "table" then
		return {}
	end
	local stats = profile.RPG.Stats
	local unmet: { [string]: any } = {}
	local levelRequired = tonumber(req.MinLevel) or 0
	if profile.Progression.Level < levelRequired then
		unmet.MinLevel = { required = levelRequired, actual = profile.Progression.Level }
	end
	for _, statName in { "Taijutsu", "Ninjutsu", "Chakra", "Agilidade", "Vitalidade" } do
		local required = tonumber(req[statName]) or 0
		if stats[statName] < required then
			unmet[statName] = { required = required, actual = stats[statName] }
		end
	end
	return unmet
end

local function sendRequirementNotice(player: Player, unmet: { [string]: any })
	local parts: { string } = {}
	for key, value in unmet do
		if typeof(value) == "table" then
			table.insert(parts, string.format("%s %d/%d", key, value.actual, value.required))
		end
	end
	inventoryRemote:FireClient(player, "Notice", {
		Message = "Requisitos pendentes: " .. table.concat(parts, ", "),
		IsError = true,
	})
end

local function sendInventorySnapshot(player: Player, state: PlayerInventoryState)
	PlayerDataService.SetInventory(player, state.owned, state.equipped, state.consumables)
	syncEquipmentBonuses(player, state)
	local requirements: { [string]: any } = {}
	for itemId, cfg in InventoryConfig.Equipables do
		requirements[itemId] = getUnmetRequirements(player, cfg)
	end
	inventoryRemote:FireClient(player, "Sync", {
		equipped = table.clone(state.equipped),
		consumables = table.clone(state.consumables),
		owned = table.clone(state.owned),
		requirements = requirements,
	})
end

--------------------------------------------------------------------------------
-- Visuais leves de equipamento no Character (R15 / R6, sem colisão)
--------------------------------------------------------------------------------

local function clearSlotVisual(character: Model, slotName: string)
	local targetName = EQUIP_VISUAL_PREFIX .. slotName
	for _, child in character:GetChildren() do
		if child.Name == targetName then
			child:Destroy()
		end
	end
end

local function attachVisualPart(
	folder: Folder,
	targetPart: BasePart,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.CFrame = targetPart.CFrame * localCF
	part.Parent = folder

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = targetPart
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function hasHeadConflict(character: Model, head: BasePart): boolean
	if character:FindFirstChild("NinjaHeadband") or head:FindFirstChild("NinjaHeadband") then
		return true
	end
	for _, child in character:GetChildren() do
		if child:IsA("Accessory") and child.AccessoryType == Enum.AccessoryType.Hat then
			local lower = string.lower(child.Name)
			if string.find(lower, "bandana") or string.find(lower, "headband") then
				return true
			end
		end
	end
	return false
end

local function applyFeetVisual(folder: Folder, character: Model, humanoid: Humanoid)
	local soleColor = Color3.fromRGB(28, 34, 48)
	local strapColor = Color3.fromRGB(24, 28, 38)
	local trimColor = Color3.fromRGB(218, 222, 232)

	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		for _, footName in { "LeftFoot", "RightFoot" } do
			local foot = character:FindFirstChild(footName)
			if foot and foot:IsA("BasePart") then
				local sx = math.max(foot.Size.X, 0.9)
				local sy = foot.Size.Y
				local sz = math.max(foot.Size.Z, 0.95)
				-- Sola baixa
				attachVisualPart(
					folder,
					foot,
					footName .. "_Sole",
					Vector3.new(sx + 0.08, 0.14, sz + 0.14),
					CFrame.new(0, -sy * 0.5 + 0.06, -0.02),
					soleColor,
					Enum.Material.SmoothPlastic
				)
				-- Tira frontal sobre os dedos
				attachVisualPart(
					folder,
					foot,
					footName .. "_ToeStrap",
					Vector3.new(sx + 0.09, 0.16, sz * 0.36),
					CFrame.new(0, -sy * 0.12, -sz * 0.16),
					strapColor,
					Enum.Material.Fabric
				)
				-- Proteção de calcanhar/tornozelo
				attachVisualPart(
					folder,
					foot,
					footName .. "_HeelWrap",
					Vector3.new(sx + 0.09, sy * 0.72, sz * 0.42),
					CFrame.new(0, 0.04, sz * 0.24),
					strapColor,
					Enum.Material.Fabric
				)
				-- Detalhe branco lateral
				attachVisualPart(
					folder,
					foot,
					footName .. "_Trim",
					Vector3.new(sx + 0.10, 0.06, sz * 0.38),
					CFrame.new(0, sy * 0.28, sz * 0.24),
					trimColor,
					Enum.Material.SmoothPlastic
				)
			end
		end
	else
		for _, legName in { "Left Leg", "Right Leg" } do
			local leg = character:FindFirstChild(legName)
			if leg and leg:IsA("BasePart") then
				local bottomY = -leg.Size.Y * 0.5
				attachVisualPart(
					folder,
					leg,
					legName .. "_Sole",
					Vector3.new(leg.Size.X + 0.08, 0.16, leg.Size.Z + 0.14),
					CFrame.new(0, bottomY + 0.08, -0.02),
					soleColor,
					Enum.Material.SmoothPlastic
				)
				attachVisualPart(
					folder,
					leg,
					legName .. "_AnkleWrap",
					Vector3.new(leg.Size.X + 0.09, 0.34, leg.Size.Z + 0.08),
					CFrame.new(0, bottomY + 0.28, 0.02),
					strapColor,
					Enum.Material.Fabric
				)
			end
		end
	end
end

local function applyHeadVisual(folder: Folder, character: Model)
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	if hasHeadConflict(character, head) then
		return
	end

	local hx = head.Size.X
	local hy = head.Size.Y
	local hz = head.Size.Z

	-- Faixa discreta na testa (acima da área do rosto)
	attachVisualPart(
		folder,
		head,
		"HeadbandCloth",
		Vector3.new(hx + 0.12, math.max(0.24, hy * 0.22), hz + 0.12),
		CFrame.new(0, hy * 0.28, 0),
		Color3.fromRGB(28, 38, 66),
		Enum.Material.Fabric
	)
	-- Placa metálica frontal da Folha
	attachVisualPart(
		folder,
		head,
		"HeadbandPlate",
		Vector3.new(math.max(0.68, hx * 0.58), math.max(0.22, hy * 0.20), 0.06),
		CFrame.new(0, hy * 0.28, -(hz * 0.5 + 0.075)),
		Color3.fromRGB(194, 204, 218),
		Enum.Material.Metal
	)
end

local function applyTorsoVisual(folder: Folder, character: Model, humanoid: Humanoid)
	local torsoName = if humanoid.RigType == Enum.HumanoidRigType.R15 then "UpperTorso" else "Torso"
	local torso = character:FindFirstChild(torsoName)
	if not torso or not torso:IsA("BasePart") then
		return
	end

	local vestColor = Color3.fromRGB(64, 96, 62)
	local pocketColor = Color3.fromRGB(52, 80, 50)
	local tx, ty, tz = torso.Size.X, torso.Size.Y, torso.Size.Z

	-- Corpo do colete Chunin
	attachVisualPart(
		folder,
		torso,
		"ChuninVestBody",
		Vector3.new(tx + 0.14, ty * 0.88, tz + 0.14),
		CFrame.new(0, -ty * 0.03, 0),
		vestColor,
		Enum.Material.Fabric
	)
	-- Gola alta traseira/lateral
	attachVisualPart(
		folder,
		torso,
		"ChuninVestCollar",
		Vector3.new(tx * 0.72, 0.26, tz * 0.72),
		CFrame.new(0, ty * 0.44, tz * 0.14),
		vestColor,
		Enum.Material.Fabric
	)
	-- Bolsos frontais
	for _, side in { -1, 1 } do
		attachVisualPart(
			folder,
			torso,
			if side < 0 then "PocketL" else "PocketR",
			Vector3.new(tx * 0.26, ty * 0.24, 0.10),
			CFrame.new(side * tx * 0.26, -ty * 0.16, -(tz * 0.5 + 0.09)),
			pocketColor,
			Enum.Material.Fabric
		)
	end
end

local function applyLegsVisual(folder: Folder, character: Model, humanoid: Humanoid)
	local legName = if humanoid.RigType == Enum.HumanoidRigType.R15 then "RightUpperLeg" else "Right Leg"
	local leg = character:FindFirstChild(legName)
	if not leg or not leg:IsA("BasePart") then
		return
	end

	local lx, ly, lz = leg.Size.X, leg.Size.Y, leg.Size.Z
	local wrapY = if humanoid.RigType == Enum.HumanoidRigType.R15 then 0 else ly * 0.14

	-- Atadura branca na coxa
	attachVisualPart(
		folder,
		leg,
		"ThighWrap",
		Vector3.new(lx + 0.08, 0.34, lz + 0.08),
		CFrame.new(0, wrapY, 0),
		Color3.fromRGB(236, 238, 242),
		Enum.Material.Fabric
	)
	-- Bolsa lateral de kunais
	attachVisualPart(
		folder,
		leg,
		"KunaiHolster",
		Vector3.new(0.18, 0.42, 0.30),
		CFrame.new(lx * 0.5 + 0.09, wrapY, 0),
		Color3.fromRGB(36, 40, 48),
		Enum.Material.Fabric
	)
end

local function applySlotVisual(character: Model, slotName: string, itemId: string?)
	clearSlotVisual(character, slotName)
	if not itemId then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local itemCfg = InventoryConfig.Equipables[itemId]
	if not itemCfg or itemCfg.Slot ~= slotName then
		return
	end

	if slotName ~= "Feet" and slotName ~= "Head" and slotName ~= "Torso" and slotName ~= "Legs" then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = EQUIP_VISUAL_PREFIX .. slotName
	folder.Parent = character

	if slotName == "Feet" and itemId == "SandaliaNinja" then
		applyFeetVisual(folder, character, humanoid)
	elseif slotName == "Head" and itemId == "BandanaFolha" then
		applyHeadVisual(folder, character)
	elseif slotName == "Torso" and itemId == "ColeteChunin" then
		applyTorsoVisual(folder, character, humanoid)
	elseif slotName == "Legs" and itemId == "CalcaShinobi" then
		applyLegsVisual(folder, character, humanoid)
	end

	if #folder:GetChildren() == 0 then
		folder:Destroy()
	end
end

local function applyAllEquippedVisuals(character: Model, state: PlayerInventoryState)
	for _, slotName in InventoryConfig.EquipSlots do
		applySlotVisual(character, slotName, state.equipped[slotName])
	end
end

--------------------------------------------------------------------------------
-- Ciclo de vida do jogador e Character
--------------------------------------------------------------------------------

local function onCharacterAdded(player: Player, character: Model)
	local state = playerStates[player]
	if not state then
		return
	end

	local humanoid = character:WaitForChild("Humanoid", 10)
	local head = character:WaitForChild("Head", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not head or not head:IsA("BasePart") then
		return
	end
	if playerStates[player] ~= state or player.Character ~= character then
		return
	end

	applyAllEquippedVisuals(character, state)
	syncLoadoutAttributes(player, state)
	syncEquipmentBonuses(player, state)
end

local function onPlayerAdded(player: Player)
	local state = getOrCreateState(player)
	player:SetAttribute("IsDebugAuthorized", isDebugAuthorized(player))
	syncLoadoutAttributes(player, state)

	task.spawn(function()
		local profile = PlayerDataService.WaitForProfile(player, 10)
		if not profile or playerStates[player] ~= state or player.Parent ~= Players then
			return
		end
		local savedInventory = profile.Inventory
		if typeof(savedInventory) == "table" then
			table.clear(state.owned)
			for itemId, owned in savedInventory.OwnedEquipables do
				if owned == true then
					state.owned[itemId] = true
				end
			end
			if next(state.owned) == nil then
				for _, itemId in InventoryConfig.InitialOwnedEquipables do
					state.owned[itemId] = true
				end
			end
			if typeof(savedInventory.Equipped) == "table" then
				for slotName, itemId in savedInventory.Equipped do
					if typeof(slotName) == "string" and typeof(itemId) == "string" then
						state.equipped[slotName] = itemId
					end
				end
			end
			if typeof(savedInventory.Consumables) == "table" then
				for itemId, count in savedInventory.Consumables do
					if typeof(itemId) == "string" and typeof(count) == "number" then
						state.consumables[itemId] = math.clamp(math.floor(count), 0, 1000)
					end
				end
			end
			syncLoadoutAttributes(player, state)
			sendInventorySnapshot(player, state)
		end
	end)

	if state.charAddedConn then
		state.charAddedConn:Disconnect()
	end
	state.charAddedConn = player.CharacterAdded:Connect(function(character: Model)
		onCharacterAdded(player, character)
	end)

	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local state = playerStates[player]
	if state and state.charAddedConn then
		state.charAddedConn:Disconnect()
		state.charAddedConn = nil
	end
	playerStates[player] = nil
end

--------------------------------------------------------------------------------
-- Handlers de Remotes (Autoridade no Servidor)
--------------------------------------------------------------------------------

inventoryRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any)
	if typeof(action) ~= "string" then
		return
	end
	local state = playerStates[player]
	if not state then
		return
	end

	if action == "RequestSync" then
		syncLoadoutAttributes(player, state)
		sendInventorySnapshot(player, state)
	elseif action == "Equip" then
		if typeof(arg1) ~= "string" then
			return
		end
		local itemCfg = InventoryConfig.Equipables[arg1]
		if not itemCfg or state.owned[arg1] ~= true then
			return
		end
		local unmet = getUnmetRequirements(player, itemCfg)
		if next(unmet) ~= nil then
			sendRequirementNotice(player, unmet)
			return
		end

		state.equipped[itemCfg.Slot] = arg1
		syncLoadoutAttributes(player, state)

		local character = player.Character
		if character and character.Parent then
			applySlotVisual(character, itemCfg.Slot, arg1)
		end

		sendInventorySnapshot(player, state)
	elseif action == "Unequip" then
		if typeof(arg1) ~= "string" or not validSlotSet[arg1] then
			return
		end

		-- Weapon e Throwable mantêm sempre o item padrão
		local defaultForSlot = InventoryConfig.DefaultEquipped[arg1]
		if defaultForSlot then
			state.equipped[arg1] = defaultForSlot
		else
			state.equipped[arg1] = nil
		end

		syncLoadoutAttributes(player, state)

		local character = player.Character
		if character and character.Parent then
			applySlotVisual(character, arg1, state.equipped[arg1])
		end

		sendInventorySnapshot(player, state)
	elseif action == "AllocateStat" and typeof(arg1) == "string" then
		local ok, statPoints = PlayerDataService.AllocateStat(player, arg1)
		inventoryRemote:FireClient(player, "Notice", {
			Message = if ok then "Ponto aplicado em " .. arg1 else "Não há pontos disponíveis.",
			IsError = not ok,
		})
		sendInventorySnapshot(player, state)
	elseif action == "ResetStats" then
		if not PlayerDataService.ResetStats(player) then
			inventoryRemote:FireClient(player, "Notice", { Message = "Falha ao resetar atributos.", IsError = true })
			return
		end
		local profile = PlayerDataService.GetProfile(player)
		if profile then
			for slotName, itemId in state.equipped do
				if typeof(itemId) == "string" then
					local cfg = InventoryConfig.Equipables[itemId]
					if cfg and next(getUnmetRequirements(player, cfg)) ~= nil then
						local defaultId = InventoryConfig.DefaultEquipped[slotName]
						state.equipped[slotName] = defaultId
						local character = player.Character
						if character and character.Parent then
							applySlotVisual(character, slotName, defaultId)
						end
					end
				end
			end
		end
		syncLoadoutAttributes(player, state)
		inventoryRemote:FireClient(player, "Notice", { Message = "Atributos resetados e itens inválidos foram desequipados.", IsError = false })
		sendInventorySnapshot(player, state)
	elseif action == "ChooseStarterClass" and typeof(arg1) == "string" then
		local ok, result = PlayerDataService.SetStarterClass(player, arg1)
		if ok then
			-- Recompensa real de promoção a Genin: Bandana da Folha (+ Kunai de Treino para Armamento)
			state.owned["BandanaFolha"] = true
			if arg1 == "Armamento" then
				state.owned["KunaiTreino"] = true
			end
		end
		inventoryRemote:FireClient(player, "Notice", {
			Message = if ok then "Genin! Especialização: " .. arg1 .. " • Bandana da Folha recebida!" else result,
			IsError = not ok,
		})
		sendInventorySnapshot(player, state)
	elseif action == "UnlockElement" and typeof(arg1) == "string" then
		local ok, result = PlayerDataService.UnlockElement(player, arg1)
		if ok then
			state.owned["ColeteChunin"] = true
		end
		inventoryRemote:FireClient(player, "Notice", {
			Message = if ok then "Afinidade desbloqueada: " .. result .. " • Colete Chunin recebido!" else result,
			IsError = not ok,
		})
		sendInventorySnapshot(player, state)
	elseif action == "UseConsumable" then
		if typeof(arg1) ~= "string" then
			return
		end
		local itemCfg = InventoryConfig.Consumables[arg1]
		if not itemCfg then
			return
		end

		local currentQty = state.consumables[arg1] or 0
		if currentQty <= 0 then
			return
		end

		local now = os.clock()
		local readyAt = state.consumableCooldowns[arg1] or 0
		if now < readyAt then
			return
		end

		local _, humanoid, _ = getAliveCharacter(player)
		if not humanoid then
			return
		end

		state.consumables[arg1] = currentQty - 1
		state.consumableCooldowns[arg1] = now + itemCfg.Cooldown

		local hpRestore = itemCfg.HpRestore or 0
		if hpRestore > 0 then
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + hpRestore)
		end

		local chakraRestore = itemCfg.ChakraRestore or 0
		local staminaRestore = itemCfg.StaminaRestore or 0
		if chakraRestore > 0 or staminaRestore > 0 then
			inventoryRemote:FireClient(player, "ApplyResource", {
				chakra = chakraRestore,
				stamina = staminaRestore,
			})
		end

		sendInventorySnapshot(player, state)
	end
end)

shopRemote.OnServerEvent:Connect(function(player: Player, action: any, shopItemId: any)
	if action ~= "Buy" or typeof(shopItemId) ~= "string" then
		return
	end
	local state = playerStates[player]
	if not state then
		return
	end

	local now = os.clock()
	if (now - state.lastShopTime) < InventoryConfig.ShopCooldownSeconds then
		return
	end
	state.lastShopTime = now

	local item = InventoryConfig.ShopItems[shopItemId]
	if not item then
		return
	end

	if item.AssetId <= 0 then
		shopRemote:FireClient(player, "Notice", "Item em configuração no Creator Hub (ID pendente).")
		return
	end

	if item.Kind == "GamePass" then
		local okOwned, ownsPass = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, item.AssetId)
		end)
		if okOwned and ownsPass then
			shopRemote:FireClient(player, "Notice", "Você já possui este Game Pass!")
			return
		end
		local okPrompt, err = pcall(function()
			MarketplaceService:PromptGamePassPurchase(player, item.AssetId)
		end)
		if not okPrompt then
			warn(string.format("[InventoryShopServer] Falha no PromptGamePassPurchase: %s", tostring(err)))
		end
	elseif item.Kind == "Product" then
		local okPrompt, err = pcall(function()
			MarketplaceService:PromptProductPurchase(player, item.AssetId)
		end)
		if not okPrompt then
			warn(string.format("[InventoryShopServer] Falha no PromptProductPurchase: %s", tostring(err)))
		end
	end
end)

MarketplaceService.ProcessReceipt = function(receiptInfo: { [string]: any }): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local state = playerStates[player]
	if not state then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local productId = receiptInfo.ProductId
	for _, item in InventoryConfig.ShopItems do
		if item.Kind == "Product" and item.AssetId > 0 and item.AssetId == productId then
			if item.Id == "PacoteRamen" then
				for consId, _ in InventoryConfig.Consumables do
					state.consumables[consId] = (state.consumables[consId] or 0) + 3
				end
				sendInventorySnapshot(player, state)
				shopRemote:FireClient(player, "Notice", "Kit Ramen & Pílulas recebido com sucesso!")
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
		end
	end

	return Enum.ProductPurchaseDecision.NotProcessedYet
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, wasPurchased: boolean)
	if not wasPurchased then
		return
	end
	for _, item in InventoryConfig.ShopItems do
		if item.Kind == "GamePass" and item.AssetId > 0 and item.AssetId == gamePassId then
			shopRemote:FireClient(player, "Notice", string.format("%s desbloqueado!", item.Name))
			break
		end
	end
end)

qolRemote.OnServerEvent:Connect(function(player: Player, action: any)
	if typeof(action) ~= "string" then
		return
	end
	local state = playerStates[player]
	if not state then
		return
	end

	local now = os.clock()
	if (now - state.lastQoLTime) < InventoryConfig.QoLCooldownSeconds then
		return
	end

	local _, _, rootPart = getAliveCharacter(player)
	if not rootPart then
		return
	end

	if action == "TeleportPlaza" then
		state.lastQoLTime = now
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
		rootPart.CFrame = InventoryConfig.PlazaCFrame
	elseif action == "TeleportArena" then
		state.lastQoLTime = now
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
		rootPart.CFrame = CFrame.lookAt(InventoryConfig.ArenaPosition, InventoryConfig.ArenaLookTarget)
	end
end)

debugRemote.OnServerEvent:Connect(function(player: Player, action: any)
	if typeof(action) ~= "string" then
		return
	end
	if not isDebugAuthorized(player) then
		return
	end

	if action == "RefillAll" then
		local _, humanoid, _ = getAliveCharacter(player)
		if humanoid then
			humanoid.Health = humanoid.MaxHealth
		end
		debugRemote:FireClient(player, "RefillClientResources")
	elseif action == "ResetDummies" then
		local mapFolder = Workspace:FindFirstChild(CombatConfig.MapFolderName)
		local dummyFolder = if mapFolder then mapFolder:FindFirstChild(CombatConfig.DummyFolderName) else nil
		if not dummyFolder then
			return
		end

		for _, child in dummyFolder:GetChildren() do
			if child:IsA("Model") then
				local hum = child:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					hum.Health = hum.MaxHealth
					local hrp = child:FindFirstChild("HumanoidRootPart")
					local spawnCfg = dummySpawnByName[child.Name]
					if hrp and hrp:IsA("BasePart") and spawnCfg then
						local dist = (hrp.Position - spawnCfg.Position).Magnitude
						if dist > CombatConfig.DummyReturnDistance then
							hrp.AssemblyLinearVelocity = Vector3.zero
							hrp.AssemblyAngularVelocity = Vector3.zero
							local lookTarget = Vector3.new(
								CombatConfig.DummyLookTarget.X,
								spawnCfg.Position.Y,
								CombatConfig.DummyLookTarget.Z
							)
							hrp.CFrame = CFrame.lookAt(spawnCfg.Position, lookTarget)
						end
					end
				end
			end
		end
	elseif action == "ToggleDayNight" then
		if Lighting.ClockTime >= 6 and Lighting.ClockTime < 18 then
			Lighting.ClockTime = InventoryConfig.NightClockTime
		else
			Lighting.ClockTime = InventoryConfig.DayClockTime
		end
	elseif action == "ResetPlayerProfile" then
		if not PlayerDataService.ResetProfile(player) then
			return
		end
		-- Restaura o estado do inventário para o padrão de jogador novo
		local freshState = createInitialState()
		local currentState = playerStates[player]
		if currentState then
			currentState.owned = freshState.owned
			currentState.equipped = freshState.equipped
			currentState.consumables = freshState.consumables
			table.clear(currentState.consumableCooldowns)
			syncLoadoutAttributes(player, currentState)
			local character = player.Character
			if character and character.Parent then
				applyAllEquippedVisuals(character, currentState)
			end
			sendInventorySnapshot(player, currentState)
		end
		-- Restaura Vida/Chakra/Stamina para os valores base de Nível 1
		local _, humanoid, _ = getAliveCharacter(player)
		if humanoid then
			humanoid.Health = humanoid.MaxHealth
		end
		debugRemote:FireClient(player, "RefillClientResources")
	end
end)

--------------------------------------------------------------------------------
-- Registro no InventoryBridge (sincronia em tempo real com Lojas Ryō e Boss Drops)
--------------------------------------------------------------------------------

InventoryBridge.Register({
	GrantEquipable = function(player: Player, itemId: string): boolean
		local state = playerStates[player]
		if not state or not InventoryConfig.Equipables[itemId] then
			return false
		end
		if state.owned[itemId] == true then
			return false
		end
		state.owned[itemId] = true
		sendInventorySnapshot(player, state)
		return true
	end,
	GrantConsumable = function(player: Player, itemId: string, qty: number): boolean
		local state = playerStates[player]
		if not state or not InventoryConfig.Consumables[itemId] then
			return false
		end
		local cur = state.consumables[itemId] or 0
		state.consumables[itemId] = math.min(99, cur + math.max(1, math.floor(qty)))
		sendInventorySnapshot(player, state)
		return true
	end,
	SyncPlayer = function(player: Player)
		local state = playerStates[player]
		if state then
			sendInventorySnapshot(player, state)
		end
	end,
})

--------------------------------------------------------------------------------
-- Inicialização para jogadores já conectados e futuros
--------------------------------------------------------------------------------

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
