--!strict
-- JutsuServer.server.luau
-- Autoridade no servidor para o Sistema de Jutsus e Loadout (2 Elementos + 1 Genética):
-- - Validação de Loadout e bloqueio durante combate ativo
-- - Auto-preenchimento e atribuição manual dos slots "4".."0"
-- - Conjuração com selos canceláveis (dano, bloqueio, morte ou cancelamento manual)
-- - Execução autoritativa de Katon, Doton, Shunshin+, Futon, Sharingan e Byakugan

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ServerScriptService = game:GetService("ServerScriptService")

local CombatConfig = require(ReplicatedStorage:WaitForChild("CombatConfig"))
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local JutsuConfig = require(SharedFolder:WaitForChild("JutsuConfig"))
local RemotesRegistry = require(SharedFolder:WaitForChild("RemotesRegistry"))
local CoreFolder = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(CoreFolder:WaitForChild("PlayerDataService"))
local G1Config = require(SharedFolder:WaitForChild("G1Config"))
local G2Config = require(SharedFolder:WaitForChild("G2Config"))
local WorldConfig = require(SharedFolder:WaitForChild("WorldConfig"))
local EndgameConfig = require(SharedFolder:WaitForChild("EndgameConfig"))

local globalBannerRemote = RemotesRegistry.GetOrCreateRemoteEvent(EndgameConfig.GlobalBannerRemoteName)

--------------------------------------------------------------------------------
-- RemoteEvents via RemotesRegistry
--------------------------------------------------------------------------------

local castJutsuRemote = RemotesRegistry.GetOrCreateRemoteEvent(JutsuConfig.CastJutsuRemoteName)
local jutsuVFXRemote = RemotesRegistry.GetOrCreateRemoteEvent(JutsuConfig.JutsuVFXRemoteName)
local loadoutRemote = RemotesRegistry.GetOrCreateRemoteEvent(JutsuConfig.LoadoutRemoteName)
local combatVFXRemote = RemotesRegistry.GetOrCreateRemoteEvent(CombatConfig.CombatVFXRemoteName)

--------------------------------------------------------------------------------
-- Constantes e parâmetros espaciais reutilizáveis
--------------------------------------------------------------------------------

local WALL_RISE_TIME = 0.28
local WALL_SINK_TIME = 0.45
local CAST_DAMAGE_INTERRUPT_EPSILON = 0.5
local FUTON_CONE_HALF_ANGLE_COS = math.cos(math.rad(35))
local TELEPORT_DISTANCE_SCALES = { 1.0, 0.85, 0.7, 0.55, 0.4, 0.25 }

local validSlotKeys: { [string]: boolean } = {}
for _, key in JutsuConfig.HotbarJutsuKeys do
	validSlotKeys[key] = true
end

local projectileRayParams = RaycastParams.new()
projectileRayParams.FilterType = Enum.RaycastFilterType.Exclude
projectileRayParams.RespectCanCollide = false

local losRayParams = RaycastParams.new()
losRayParams.FilterType = Enum.RaycastFilterType.Exclude
losRayParams.RespectCanCollide = true

local groundRayParams = RaycastParams.new()
groundRayParams.FilterType = Enum.RaycastFilterType.Exclude
groundRayParams.RespectCanCollide = true

local teleportRayParams = RaycastParams.new()
teleportRayParams.FilterType = Enum.RaycastFilterType.Exclude
teleportRayParams.RespectCanCollide = true

local teleportOverlapParams = OverlapParams.new()
teleportOverlapParams.FilterType = Enum.RaycastFilterType.Exclude
teleportOverlapParams.RespectCanCollide = true

local areaOverlapParams = OverlapParams.new()
areaOverlapParams.FilterType = Enum.RaycastFilterType.Exclude

local function getJutsuModifiers(player: Player, jutsu: any): (number, number, number)
	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		return 1, 1, 1
	end
	local key = tostring(jutsu.Element or "Jutsu")
	local masteryLevel = G1Config.GetMasteryLevel(profile.RPG.Mastery[key] or 0)
	local ninjutsuBonus = math.max(0, profile.RPG.Stats.Ninjutsu - 5) * 0.01
	local equipmentAttr = player:GetAttribute("EquipmentBonusNinjutsu")
	local equipmentBonus = if typeof(equipmentAttr) == "number" then equipmentAttr * 0.01 else 0
	local classBonus = if profile.Progression.StarterClass == "Ninjutsu" then 0.05 else 0
	local weather = ReplicatedStorage:GetAttribute("WorldWeather")
	local weatherMult = WorldConfig.GetWeatherElementMultiplier(if typeof(weather) == "string" then weather else nil, key)
	local damageMultiplier = (1 + masteryLevel * 0.02 + ninjutsuBonus + equipmentBonus + classBonus) * weatherMult
	local costMultiplier = math.max(0.8, 1 - masteryLevel * 0.02 - ninjutsuBonus * 0.5 - equipmentBonus * 0.5 - classBonus)
	local cooldownMultiplier = math.max(0.82, 1 - masteryLevel * 0.015)
	return damageMultiplier, costMultiplier, cooldownMultiplier
end

local function getJutsuDamage(player: Player, jutsu: any): number
	local damageMultiplier, _, _ = getJutsuModifiers(player, jutsu)
	return math.round(jutsu.Damage * damageMultiplier)
end

--------------------------------------------------------------------------------
-- Tipos e estado por jogador
--------------------------------------------------------------------------------

type PlayerJutsuState = {
	element1: string,
	element2: string,
	genetic: string,
	slots: { [string]: string? },
	cooldownEnds: { [string]: number }, -- [jutsuId] = serverTimeNow
	isCasting: boolean,
	castGen: number,
	lastCombatTime: number,
	lastHp: number,
	connections: { RBXScriptConnection },
	charConnections: { RBXScriptConnection },
}

type ActiveKatonProjectile = {
	id: number,
	owner: Player,
	ownerCharacter: Model,
	element: string,
	position: Vector3,
	direction: Vector3,
	speed: number,
	distanceTraveled: number,
	maxRange: number,
	damage: number,
	radius: number,
	knockback: number,
	upwardKnockback: number,
}

local playerStates: { [Player]: PlayerJutsuState } = {}
local activeKatonProjectiles: { ActiveKatonProjectile } = {}
local nextProjectileId = 0

--------------------------------------------------------------------------------
-- Utilitários matemáticos e de personagem
--------------------------------------------------------------------------------

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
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

local function getHorizontalUnit(vec: Vector3, fallback: Vector3?): Vector3
	local flat = Vector3.new(vec.X, 0, vec.Z)
	if flat.Magnitude > 0.001 then
		return flat.Unit
	end
	if fallback then
		local fb = Vector3.new(fallback.X, 0, fallback.Z)
		if fb.Magnitude > 0.001 then
			return fb.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function getCharacterFootHeight(humanoid: Humanoid, rootPart: BasePart): number
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		return rootPart.Size.Y * 0.5 + 2.0
	end
	return math.max(2.2, humanoid.HipHeight + rootPart.Size.Y * 0.5)
end

local function hasLineOfSight(origin: Vector3, targetPos: Vector3, ignoreModelA: Model?, ignoreModelB: Model?): boolean
	local delta = targetPos - origin
	if delta.Magnitude <= 0.25 then
		return true
	end

	local ignoreList: { Instance } = {}
	if ignoreModelA and ignoreModelA.Parent then
		table.insert(ignoreList, ignoreModelA)
	end
	if ignoreModelB and ignoreModelB.Parent then
		table.insert(ignoreList, ignoreModelB)
	end

	for _ = 1, 4 do
		losRayParams.FilterDescendantsInstances = ignoreList
		local hit = workspace:Raycast(origin, delta, losRayParams)
		if not hit then
			return true
		end

		local hitModel = hit.Instance:FindFirstAncestorOfClass("Model")
		if hitModel and hitModel:FindFirstChildOfClass("Humanoid") then
			table.insert(ignoreList, hitModel)
			continue
		end

		return false
	end

	return true
end

local function disconnectList(list: { RBXScriptConnection })
	for _, conn in list do
		conn:Disconnect()
	end
	table.clear(list)
end

--------------------------------------------------------------------------------
-- Loadout, slots e sincronização
--------------------------------------------------------------------------------

local function syncLoadoutAttributes(player: Player, state: PlayerJutsuState)
	player:SetAttribute("LoadoutElement1", state.element1)
	player:SetAttribute("LoadoutElement2", state.element2)
	player:SetAttribute("LoadoutGenetic", state.genetic)
end

local function getCombatLockRemaining(player: Player, state: PlayerJutsuState): number
	if player:GetAttribute("IsAttacking") == true or player:GetAttribute("IsBlocking") == true or state.isCasting then
		return JutsuConfig.CombatLockDuration
	end
	return math.max(0, JutsuConfig.CombatLockDuration - (os.clock() - state.lastCombatTime))
end

local function isGeneralJutsuUnlocked(player: Player): boolean
	local profile = PlayerDataService.GetProfile(player)
	if not profile then
		return false
	end
	return profile.Progression.StarterClass ~= "Nenhuma" or profile.Progression.Level >= 5
end

local function isJutsuAllowedForPlayer(player: Player, state: PlayerJutsuState, jutsuId: string): boolean
	if not JutsuConfig.IsJutsuAllowedForLoadout(jutsuId, state.element1, state.element2, state.genetic) then
		return false
	end
	local jutsu = JutsuConfig.Jutsus[jutsuId]
	if jutsu and jutsu.Element == "General" then
		return isGeneralJutsuUnlocked(player)
	end
	return true
end

local function getPoolForPlayer(player: Player, state: PlayerJutsuState): { string }
	local rawPool = JutsuConfig.GetPoolForLoadout(state.element1, state.element2, state.genetic)
	local filtered: { string } = {}
	for _, jutsuId in rawPool do
		if isJutsuAllowedForPlayer(player, state, jutsuId) then
			table.insert(filtered, jutsuId)
		end
	end
	return filtered
end

local function sendLoadoutSync(player: Player, state: PlayerJutsuState)
	syncLoadoutAttributes(player, state)
	loadoutRemote:FireClient(player, "Sync", {
		element1 = state.element1,
		element2 = state.element2,
		genetic = state.genetic,
		slots = table.clone(state.slots),
		pool = getPoolForPlayer(player, state),
		cooldownEnds = table.clone(state.cooldownEnds),
		combatLockRemaining = getCombatLockRemaining(player, state),
	})
end

local function reconcileAndAutofillSlots(player: Player, state: PlayerJutsuState)
	local pool = getPoolForPlayer(player, state)
	local allowedSet: { [string]: boolean } = {}
	for _, jutsuId in pool do
		allowedSet[jutsuId] = true
	end

	local assignedSet: { [string]: boolean } = {}
	for _, slotKey in JutsuConfig.HotbarJutsuKeys do
		local jutsuId = state.slots[slotKey]
		if jutsuId then
			if allowedSet[jutsuId] and not assignedSet[jutsuId] then
				assignedSet[jutsuId] = true
			else
				state.slots[slotKey] = nil
			end
		end
	end

	local nextPoolIndex = 1
	for _, slotKey in JutsuConfig.HotbarJutsuKeys do
		if state.slots[slotKey] == nil then
			while nextPoolIndex <= #pool and assignedSet[pool[nextPoolIndex]] do
				nextPoolIndex += 1
			end
			if nextPoolIndex <= #pool then
				local chosen = pool[nextPoolIndex]
				state.slots[slotKey] = chosen
				assignedSet[chosen] = true
				nextPoolIndex += 1
			end
		end
	end
end

local function markInCombat(state: PlayerJutsuState)
	state.lastCombatTime = os.clock()
end

local function cancelActiveCast(player: Player, state: PlayerJutsuState, reason: string?, notifyClient: boolean?)
	if not state.isCasting then
		return
	end
	state.castGen += 1
	state.isCasting = false
	player:SetAttribute("IsCastingJutsu", false)

	if notifyClient then
		castJutsuRemote:FireClient(player, "CastCancelled", reason or "Cancelled")
		jutsuVFXRemote:FireAllClients("CastCancelled", player)
	end
end

--------------------------------------------------------------------------------
-- Dano e knockback autoritativos para Dummies e Jogadores
--------------------------------------------------------------------------------

local function applyJutsuHit(
	attacker: Player,
	targetModel: Model,
	targetHum: Humanoid,
	targetRoot: BasePart,
	damage: number,
	pushDir: Vector3,
	knockbackSpeed: number,
	upwardSpeed: number,
	isHeavyKnockback: boolean
)
	if targetHum.Health <= 0 then
		return
	end
	if targetModel:FindFirstChildOfClass("ForceField") then
		return
	end

	local targetPlayer = Players:GetPlayerFromCharacter(targetModel)
	if targetPlayer then
		local isDuel = attacker:GetAttribute("DuelOpponentUserId") == targetPlayer.UserId
			and targetPlayer:GetAttribute("DuelOpponentUserId") == attacker.UserId
		if not isDuel then
			local _, _, attackerRoot = getAliveCharacter(attacker)
			local targetSafe = G2Config.IsInSafeZone(targetRoot.Position)
			local attackerSafe = attackerRoot and G2Config.IsInSafeZone(attackerRoot.Position) or false
			if targetSafe or attackerSafe then
				return
			end
		end
	end
	if damage > 0 then
		targetHum:TakeDamage(damage)
		if targetPlayer then
			local targetState = playerStates[targetPlayer]
			if targetState then
				markInCombat(targetState)
				if targetState.isCasting then
					cancelActiveCast(targetPlayer, targetState, "Damaged", true)
				end
			end
		end
	end

	local attackerState = playerStates[attacker]
	if attackerState then
		markInCombat(attackerState)
	end

	if knockbackSpeed <= 0 and upwardSpeed <= 0 then
		return
	end

	local flatDir = getHorizontalUnit(pushDir)
	local velocity = Vector3.new(flatDir.X * knockbackSpeed, upwardSpeed, flatDir.Z * knockbackSpeed)

	if targetPlayer then
		combatVFXRemote:FireClient(targetPlayer, "Knockback", velocity, isHeavyKnockback)
		targetRoot.AssemblyLinearVelocity = velocity
	else
		if targetRoot.Anchored then
			return
		end
		if isHeavyKnockback then
			targetHum:ChangeState(Enum.HumanoidStateType.FallingDown)
		end
		targetRoot.AssemblyLinearVelocity = velocity
		if isHeavyKnockback then
			targetRoot.AssemblyAngularVelocity = Vector3.new(flatDir.Z * 7, 4.0, -flatDir.X * 7)
		end
	end
end

--------------------------------------------------------------------------------
-- Segurança espacial para Shunshin Aprimorado e Muro de Terra
--------------------------------------------------------------------------------

local function isTooCloseToOtherHumanoid(pos: Vector3, selfModel: Model): boolean
	for _, otherPlayer in Players:GetPlayers() do
		local otherChar = otherPlayer.Character
		if otherChar and otherChar ~= selfModel then
			local otherRoot = otherChar:FindFirstChild("HumanoidRootPart")
			local otherHum = otherChar:FindFirstChildOfClass("Humanoid")
			if otherRoot and otherRoot:IsA("BasePart") and otherHum and otherHum.Health > 0 then
				local horiz = Vector2.new(pos.X - otherRoot.Position.X, pos.Z - otherRoot.Position.Z).Magnitude
				if horiz < 2.8 and math.abs(pos.Y - otherRoot.Position.Y) < 4.5 then
					return true
				end
			end
		end
	end

	local mapFolder = workspace:FindFirstChild(CombatConfig.MapFolderName)
	local dummyFolder = if mapFolder then mapFolder:FindFirstChild(CombatConfig.DummyFolderName) else nil
	if dummyFolder then
		for _, child in dummyFolder:GetChildren() do
			if child:IsA("Model") and child ~= selfModel then
				local dRoot = child:FindFirstChild("HumanoidRootPart")
				local dHum = child:FindFirstChildOfClass("Humanoid")
				if dRoot and dRoot:IsA("BasePart") and dHum and dHum.Health > 0 then
					local horiz = Vector2.new(pos.X - dRoot.Position.X, pos.Z - dRoot.Position.Z).Magnitude
					if horiz < 2.6 and math.abs(pos.Y - dRoot.Position.Y) < 4.5 then
						return true
					end
				end
			end
		end
	end

	return false
end

local function validateShunshinDestination(
	originPos: Vector3,
	dir: Vector3,
	desiredDist: number,
	footHeight: number,
	character: Model
): Vector3?
	if desiredDist < 3.0 then
		return nil
	end

	local ignoreList: { Instance } = { character }
	teleportRayParams.FilterDescendantsInstances = ignoreList

	local sweepOrigin = originPos + Vector3.new(0, 0.3, 0)
	local sweepCFrame = CFrame.lookAt(sweepOrigin, sweepOrigin + dir)
	local sweepSize = Vector3.new(2.2, 3.4, 1.2)
	local blockHit = workspace:Blockcast(sweepCFrame, sweepSize, dir * desiredDist, teleportRayParams)

	local finalDist = desiredDist
	if blockHit then
		finalDist = blockHit.Distance - 2.6
		if finalDist < 3.0 then
			return nil
		end
	end

	local checkPos = Vector3.new(originPos.X + dir.X * finalDist, originPos.Y, originPos.Z + dir.Z * finalDist)

	-- Evita subir por engano no topo de telhados/copas
	local ceilingHit = workspace:Raycast(checkPos, Vector3.new(0, 5.5, 0), teleportRayParams)
	local groundStartY = if ceilingHit then math.min(checkPos.Y + 4.5, ceilingHit.Position.Y - 0.5) else (checkPos.Y + 4.5)
	local groundOrigin = Vector3.new(checkPos.X, math.max(checkPos.Y + 0.5, groundStartY), checkPos.Z)

	-- Valida chão sólido e caminhável
	local groundHit = workspace:Raycast(groundOrigin, Vector3.new(0, -24, 0), teleportRayParams)
	if not groundHit then
		return nil
	end
	if groundHit.Normal.Y < 0.65 then
		return nil
	end
	if groundHit.Position.Y < (CombatConfig.DummyFallDestroyY + 10) then
		return nil
	end
	if math.abs(groundHit.Position.Y - (originPos.Y - footHeight)) > 14 then
		return nil
	end

	local groundModel = groundHit.Instance:FindFirstAncestorOfClass("Model")
	if groundModel and groundModel:FindFirstChildOfClass("Humanoid") then
		return nil
	end

	local finalPos = Vector3.new(checkPos.X, groundHit.Position.Y + footHeight, checkPos.Z)
	if not isFiniteVector3(finalPos) then
		return nil
	end
	if isTooCloseToOtherHumanoid(finalPos, character) then
		return nil
	end

	teleportOverlapParams.FilterDescendantsInstances = ignoreList
	local blockingParts = workspace:GetPartBoundsInBox(
		CFrame.new(finalPos + Vector3.new(0, 0.25, 0)),
		Vector3.new(2.4, 4.0, 2.4),
		teleportOverlapParams
	)
	for _, part in blockingParts do
		if part.CanCollide then
			return nil
		end
	end

	return finalPos
end

--------------------------------------------------------------------------------
-- Execução autoritativa dos 6 Jutsus
--------------------------------------------------------------------------------

local function explodeKatonProjectile(proj: ActiveKatonProjectile, explosionPos: Vector3, hitNormal: Vector3?)
	local radius = proj.radius
	local losOrigin = if hitNormal then explosionPos + hitNormal * 0.45 else explosionPos - proj.direction * 0.35

	local ignoreList: { Instance } = {}
	if proj.ownerCharacter.Parent then
		table.insert(ignoreList, proj.ownerCharacter)
	end
	areaOverlapParams.FilterDescendantsInstances = ignoreList

	local parts = workspace:GetPartBoundsInBox(
		CFrame.new(explosionPos),
		Vector3.new(radius * 2, radius * 2, radius * 2),
		areaOverlapParams
	)

	local hitHumanoids: { [Humanoid]: boolean } = {}
	for _, part in parts do
		local targetModel = part:FindFirstAncestorOfClass("Model")
		if not targetModel or targetModel == proj.ownerCharacter then
			continue
		end
		local targetHum = targetModel:FindFirstChildOfClass("Humanoid")
		if not targetHum or targetHum.Health <= 0 or hitHumanoids[targetHum] then
			continue
		end
		local targetRoot = targetModel:FindFirstChild("HumanoidRootPart")
		if not targetRoot or not targetRoot:IsA("BasePart") then
			continue
		end

		if (targetRoot.Position - explosionPos).Magnitude > (radius + 1.5) then
			continue
		end

		hitHumanoids[targetHum] = true
		if not hasLineOfSight(losOrigin, targetRoot.Position, proj.ownerCharacter, targetModel) then
			continue
		end

		local pushDir = getHorizontalUnit(targetRoot.Position - explosionPos, proj.direction)
		local finalDamage = proj.damage
		local nowSec = os.clock()
		local prevElem = targetModel:GetAttribute("LastElementHit")
		local prevTime = targetModel:GetAttribute("LastElementHitTime")
		if typeof(prevElem) == "string" and typeof(prevTime) == "number" and (nowSec - prevTime) <= 6.0 then
			local reaction = EndgameConfig.FindElementalReaction(prevElem, proj.element)
			if reaction then
				finalDamage = math.round(finalDamage * reaction.BonusMultiplier)
				targetModel:SetAttribute("LastElementHit", "")
				targetModel:SetAttribute("LastElementHitTime", 0)
				globalBannerRemote:FireClient(proj.owner, {
					Title = "REAÇÃO ELEMENTAL: " .. reaction.Name,
					Subtitle = reaction.EffectText,
					Color = reaction.Color,
				})
			else
				targetModel:SetAttribute("LastElementHit", proj.element)
				targetModel:SetAttribute("LastElementHitTime", nowSec)
			end
		else
			targetModel:SetAttribute("LastElementHit", proj.element)
			targetModel:SetAttribute("LastElementHitTime", nowSec)
		end

		applyJutsuHit(
			proj.owner,
			targetModel,
			targetHum,
			targetRoot,
			finalDamage,
			pushDir,
			proj.knockback,
			proj.upwardKnockback,
			true
		)
	end

	jutsuVFXRemote:FireAllClients("KatonExplosion", explosionPos, radius)
end

local function raycastProjectileStep(origin: Vector3, stepVec: Vector3, ownerCharacter: Model): RaycastResult?
	local ignoreList: { Instance } = {}
	if ownerCharacter.Parent then
		table.insert(ignoreList, ownerCharacter)
	end

	for _ = 1, 4 do
		projectileRayParams.FilterDescendantsInstances = ignoreList
		local hit = workspace:Raycast(origin, stepVec, projectileRayParams)
		if not hit then
			return nil
		end

		local inst = hit.Instance
		local hitModel = inst:FindFirstAncestorOfClass("Model")
		if hitModel and hitModel:FindFirstChildOfClass("Humanoid") then
			return hit
		end

		if not inst.CanCollide then
			table.insert(ignoreList, inst)
			continue
		end

		return hit
	end

	return nil
end

local function executeKatonGoukakyuu(
	player: Player,
	character: Model,
	rootPart: BasePart,
	aimDir: Vector3,
	jutsu: JutsuConfig.JutsuEntry
)
	local speed = jutsu.Speed or 95
	local range = jutsu.Range or 85
	local radius = jutsu.Radius or 9.5
	local knockback = jutsu.Knockback or 36
	local upward = jutsu.UpwardKnockback or 14

	local muzzleOrigin = rootPart.Position + Vector3.new(0, 1.0, 0)
	local muzzleOffset = aimDir * 2.4
	nextProjectileId += 1
	local projId = nextProjectileId

	local proj: ActiveKatonProjectile = {
		id = projId,
		owner = player,
		ownerCharacter = character,
		element = jutsu.Element,
		position = muzzleOrigin + muzzleOffset,
		direction = aimDir,
		speed = speed,
		distanceTraveled = 0,
		maxRange = range,
		damage = getJutsuDamage(player, jutsu),
		radius = radius,
		knockback = knockback,
		upwardKnockback = upward,
	}

	local muzzleHit = raycastProjectileStep(muzzleOrigin, muzzleOffset, character)
	if muzzleHit then
		explodeKatonProjectile(proj, muzzleHit.Position, muzzleHit.Normal)
		return
	end

	table.insert(activeKatonProjectiles, proj)

	jutsuVFXRemote:FireAllClients("KatonLaunch", player, proj.position, aimDir, speed, range, projId)
end

local function executeDotonDoryuheki(
	player: Player,
	character: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	aimDir: Vector3,
	jutsu: JutsuConfig.JutsuEntry
)
	local wallSize = jutsu.WallSize or Vector3.new(16, 11, 2.6)
	local wallDuration = jutsu.WallDuration or 7.5
	local forwardOffset = jutsu.ForwardOffset or 7.5
	local flatAim = getHorizontalUnit(aimDir, rootPart.CFrame.LookVector)
	local footHeight = getCharacterFootHeight(humanoid, rootPart)

	local targetXZ = rootPart.Position + flatAim * forwardOffset
	groundRayParams.FilterDescendantsInstances = { character }
	local groundHit = workspace:Raycast(
		Vector3.new(targetXZ.X, rootPart.Position.Y + 8, targetXZ.Z),
		Vector3.new(0, -28, 0),
		groundRayParams
	)
	local groundY = rootPart.Position.Y - footHeight
	if groundHit then
		local hitModel = groundHit.Instance:FindFirstAncestorOfClass("Model")
		if not (hitModel and hitModel:FindFirstChildOfClass("Humanoid")) then
			groundY = groundHit.Position.Y
		end
	end

	local buriedPos = Vector3.new(targetXZ.X, groundY - wallSize.Y * 0.5 - 0.5, targetXZ.Z)
	local raisedPos = Vector3.new(targetXZ.X, groundY + wallSize.Y * 0.5 - 0.2, targetXZ.Z)

	local wallModel = Instance.new("Model")
	wallModel.Name = "DotonWall"
	wallModel:SetAttribute("OwnerUserId", player.UserId)

	local mainWall = Instance.new("Part")
	mainWall.Name = "WallBody"
	mainWall.Size = wallSize
	mainWall.Material = Enum.Material.Cobblestone
	mainWall.Color = Color3.fromRGB(132, 98, 66)
	mainWall.Anchored = true
	mainWall.CanCollide = true
	mainWall.CastShadow = true
	mainWall.TopSurface = Enum.SurfaceType.Smooth
	mainWall.BottomSurface = Enum.SurfaceType.Smooth
	mainWall.CFrame = CFrame.lookAt(buriedPos, buriedPos + flatAim)
	mainWall.Parent = wallModel

	local crestOffset = CFrame.new(0, wallSize.Y * 0.5 + 0.15, 0)
	local crestPart = Instance.new("Part")
	crestPart.Name = "WallCrest"
	crestPart.Size = Vector3.new(wallSize.X + 0.5, 0.85, wallSize.Z + 0.45)
	crestPart.Material = Enum.Material.Slate
	crestPart.Color = Color3.fromRGB(98, 86, 74)
	crestPart.Anchored = true
	crestPart.CanCollide = true
	crestPart.CastShadow = true
	crestPart.TopSurface = Enum.SurfaceType.Smooth
	crestPart.BottomSurface = Enum.SurfaceType.Smooth
	crestPart.CFrame = mainWall.CFrame * crestOffset
	crestPart.Parent = wallModel

	wallModel.PrimaryPart = mainWall
	wallModel.Parent = workspace

	local raisedCFrame = CFrame.lookAt(raisedPos, raisedPos + flatAim)
	local buriedCFrame = CFrame.lookAt(buriedPos, buriedPos + flatAim)
	local riseInfo = TweenInfo.new(WALL_RISE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(mainWall, riseInfo, { CFrame = raisedCFrame }):Play()
	TweenService:Create(crestPart, riseInfo, { CFrame = raisedCFrame * crestOffset }):Play()

	jutsuVFXRemote:FireAllClients("DotonDoryuheki", raisedPos, flatAim)

	task.delay(WALL_RISE_TIME + wallDuration, function()
		if not wallModel.Parent then
			return
		end
		local sinkInfo = TweenInfo.new(WALL_SINK_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		if mainWall.Parent then
			TweenService:Create(mainWall, sinkInfo, { CFrame = buriedCFrame }):Play()
		end
		if crestPart.Parent then
			TweenService:Create(crestPart, sinkInfo, { CFrame = buriedCFrame * crestOffset }):Play()
		end
	end)

	Debris:AddItem(wallModel, WALL_RISE_TIME + wallDuration + WALL_SINK_TIME + 0.25)
end

local function executeShunshinAprimorado(
	player: Player,
	character: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	aimDir: Vector3,
	jutsu: JutsuConfig.JutsuEntry
)
	local maxDist = jutsu.Distance or 42
	local flatAim = getHorizontalUnit(aimDir, rootPart.CFrame.LookVector)
	local footHeight = getCharacterFootHeight(humanoid, rootPart)
	local originPos = rootPart.Position

	local chosenPos: Vector3? = nil
	for _, scale in TELEPORT_DISTANCE_SCALES do
		local valid = validateShunshinDestination(originPos, flatAim, maxDist * scale, footHeight, character)
		if valid then
			chosenPos = valid
			break
		end
	end

	local oldCFrame = rootPart.CFrame
	local newCFrame: CFrame
	if chosenPos then
		newCFrame = CFrame.lookAt(chosenPos, chosenPos + flatAim)
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
		rootPart.CFrame = newCFrame
	else
		newCFrame = oldCFrame
	end

	jutsuVFXRemote:FireAllClients("ShunshinAprimorado", oldCFrame, newCFrame, player)
end

local function executeFutonReppushou(
	player: Player,
	character: Model,
	rootPart: BasePart,
	aimDir: Vector3,
	jutsu: JutsuConfig.JutsuEntry
)
	local origin = rootPart.Position
	local flatAim = getHorizontalUnit(aimDir, rootPart.CFrame.LookVector)
	local range = jutsu.Range or 28
	local coneWidth = jutsu.ConeWidth or 11
	local halfWidth = coneWidth * 0.5
	local knockback = jutsu.Knockback or 62
	local upward = jutsu.UpwardKnockback or 18

	local boxCenter = origin + flatAim * (range * 0.5)
	local boxCFrame = CFrame.lookAt(boxCenter, boxCenter + flatAim)
	local boxSize = Vector3.new(math.max(range * 1.3, coneWidth + 6), 12, range + 4)

	areaOverlapParams.FilterDescendantsInstances = { character }
	local parts = workspace:GetPartBoundsInBox(boxCFrame, boxSize, areaOverlapParams)

	local losOrigin = origin + Vector3.new(0, 0.5, 0)
	local hitHumanoids: { [Humanoid]: boolean } = {}

	for _, part in parts do
		local targetModel = part:FindFirstAncestorOfClass("Model")
		if not targetModel or targetModel == character then
			continue
		end
		local targetHum = targetModel:FindFirstChildOfClass("Humanoid")
		if not targetHum or targetHum.Health <= 0 or hitHumanoids[targetHum] then
			continue
		end
		local targetRoot = targetModel:FindFirstChild("HumanoidRootPart")
		if not targetRoot or not targetRoot:IsA("BasePart") then
			continue
		end

		local delta = targetRoot.Position - origin
		if math.abs(delta.Y) > 7.5 then
			continue
		end

		local horizDelta = Vector3.new(delta.X, 0, delta.Z)
		local horizDist = horizDelta.Magnitude
		if horizDist > (range + 1.0) then
			continue
		end

		local forwardDist = horizDelta:Dot(flatAim)
		if forwardDist < -0.5 then
			continue
		end

		local lateralDist = (horizDelta - flatAim * forwardDist).Magnitude
		local inAngle = horizDist < 0.01 or horizDelta.Unit:Dot(flatAim) >= FUTON_CONE_HALF_ANGLE_COS
		local inCorridor = forwardDist >= 0 and lateralDist <= halfWidth
		if not inAngle and not inCorridor then
			continue
		end

		hitHumanoids[targetHum] = true
		if not hasLineOfSight(losOrigin, targetRoot.Position + Vector3.new(0, 0.5, 0), character, targetModel) then
			continue
		end

		local finalDmg = getJutsuDamage(player, jutsu)
		local nowSec = os.clock()
		local prevElem = targetModel:GetAttribute("LastElementHit")
		local prevTime = targetModel:GetAttribute("LastElementHitTime")
		if typeof(prevElem) == "string" and typeof(prevTime) == "number" and (nowSec - prevTime) <= 6.0 then
			local reaction = EndgameConfig.FindElementalReaction(prevElem, jutsu.Element)
			if reaction then
				finalDmg = math.round(finalDmg * reaction.BonusMultiplier)
				targetModel:SetAttribute("LastElementHit", "")
				targetModel:SetAttribute("LastElementHitTime", 0)
				globalBannerRemote:FireClient(player, {
					Title = "REAÇÃO ELEMENTAL: " .. reaction.Name,
					Subtitle = reaction.EffectText,
					Color = reaction.Color,
				})
			else
				targetModel:SetAttribute("LastElementHit", jutsu.Element)
				targetModel:SetAttribute("LastElementHitTime", nowSec)
			end
		else
			targetModel:SetAttribute("LastElementHit", jutsu.Element)
			targetModel:SetAttribute("LastElementHitTime", nowSec)
		end

		applyJutsuHit(player, targetModel, targetHum, targetRoot, finalDmg, flatAim, knockback, upward, true)
	end

	jutsuVFXRemote:FireAllClients("FutonReppushou", origin, flatAim, range)
end

local function executeUchihaSharingan(player: Player, jutsu: JutsuConfig.JutsuEntry)
	local buffDuration = jutsu.BuffDuration or 8.0
	player:SetAttribute("SharinganActiveUntil", workspace:GetServerTimeNow() + buffDuration)
	jutsuVFXRemote:FireAllClients("UchihaSharingan", player, buffDuration)
end

local function executeHyugaByakugan(
	player: Player,
	character: Model,
	rootPart: BasePart,
	jutsu: JutsuConfig.JutsuEntry
)
	local origin = rootPart.Position
	local radius = jutsu.Radius or 15
	local knockback = jutsu.Knockback or 45
	local upward = jutsu.UpwardKnockback or 14

	areaOverlapParams.FilterDescendantsInstances = { character }
	local parts = workspace:GetPartBoundsInBox(
		CFrame.new(origin),
		Vector3.new(radius * 2, 14, radius * 2),
		areaOverlapParams
	)

	local losOrigin = origin + Vector3.new(0, 0.5, 0)
	local hitHumanoids: { [Humanoid]: boolean } = {}

	for _, part in parts do
		local targetModel = part:FindFirstAncestorOfClass("Model")
		if not targetModel or targetModel == character then
			continue
		end
		local targetHum = targetModel:FindFirstChildOfClass("Humanoid")
		if not targetHum or targetHum.Health <= 0 or hitHumanoids[targetHum] then
			continue
		end
		local targetRoot = targetModel:FindFirstChild("HumanoidRootPart")
		if not targetRoot or not targetRoot:IsA("BasePart") then
			continue
		end

		local delta = targetRoot.Position - origin
		if math.abs(delta.Y) > 8.0 then
			continue
		end
		local horizDelta = Vector3.new(delta.X, 0, delta.Z)
		if horizDelta.Magnitude > (radius + 1.0) then
			continue
		end

		hitHumanoids[targetHum] = true
		if not hasLineOfSight(losOrigin, targetRoot.Position + Vector3.new(0, 0.5, 0), character, targetModel) then
			continue
		end

		local pushDir = getHorizontalUnit(horizDelta, rootPart.CFrame.LookVector)
		applyJutsuHit(player, targetModel, targetHum, targetRoot, getJutsuDamage(player, jutsu), pushDir, knockback, upward, true)
	end

	jutsuVFXRemote:FireAllClients("HyugaByakugan", origin, radius, player)
end

local function executeJutsuEffect(
	player: Player,
	character: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	aimDir: Vector3,
	jutsu: JutsuConfig.JutsuEntry
)
	if jutsu.Category == "ProjectileAoE" then
		executeKatonGoukakyuu(player, character, rootPart, aimDir, jutsu)
	elseif jutsu.Id == "DotonDoryuheki" then
		executeDotonDoryuheki(player, character, humanoid, rootPart, aimDir, jutsu)
	elseif jutsu.Id == "ShunshinAprimorado" then
		executeShunshinAprimorado(player, character, humanoid, rootPart, aimDir, jutsu)
	elseif jutsu.Category == "Control" then
		executeFutonReppushou(player, character, rootPart, aimDir, jutsu)
	elseif jutsu.Id == "UchihaSharingan" then
		executeUchihaSharingan(player, jutsu)
	elseif jutsu.Id == "HyugaByakugan" then
		executeHyugaByakugan(player, character, rootPart, jutsu)
	elseif jutsu.Id == "YotonPalmaMistica" then
		local healAmt = math.round(humanoid.MaxHealth * 0.25)
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + healAmt)
		local partyId = player:GetAttribute("PartyId")
		if typeof(partyId) == "string" and partyId ~= "" then
			for _, other in Players:GetPlayers() do
				if other ~= player and other:GetAttribute("PartyId") == partyId then
					local _, oHum, oRoot = getAliveCharacter(other)
					if oHum and oRoot and (oRoot.Position - rootPart.Position).Magnitude <= 32 then
						oHum.Health = math.min(oHum.MaxHealth, oHum.Health + math.round(oHum.MaxHealth * 0.18))
					end
				end
			end
		end
		jutsuVFXRemote:FireAllClients("HyugaByakugan", rootPart.Position, 10, player)
	end
end

--------------------------------------------------------------------------------
-- Loop único de Heartbeat para projéteis Katon
--------------------------------------------------------------------------------

RunService.Heartbeat:Connect(function(dt: number)
	if #activeKatonProjectiles == 0 then
		return
	end

	local clampedDt = math.min(dt, 0.1)
	for i = #activeKatonProjectiles, 1, -1 do
		local proj = activeKatonProjectiles[i]
		local remaining = proj.maxRange - proj.distanceTraveled
		local stepDist = math.min(proj.speed * clampedDt, remaining)
		if stepDist <= 0.001 then
			explodeKatonProjectile(proj, proj.position, nil)
			table.remove(activeKatonProjectiles, i)
			continue
		end

		local stepVec = proj.direction * stepDist
		local hit = raycastProjectileStep(proj.position, stepVec, proj.ownerCharacter)
		if hit then
			explodeKatonProjectile(proj, hit.Position, hit.Normal)
			table.remove(activeKatonProjectiles, i)
			continue
		end

		proj.position += stepVec
		proj.distanceTraveled += stepDist
		if proj.distanceTraveled >= proj.maxRange then
			explodeKatonProjectile(proj, proj.position, nil)
			table.remove(activeKatonProjectiles, i)
		end
	end
end)

--------------------------------------------------------------------------------
-- Ciclo de vida do jogador e Character
--------------------------------------------------------------------------------

local function bindCharacter(player: Player, state: PlayerJutsuState, character: Model)
	disconnectList(state.charConnections)
	cancelActiveCast(player, state, "Respawn", false)
	player:SetAttribute("IsCastingJutsu", false)
	player:SetAttribute("SharinganActiveUntil", 0)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	if playerStates[player] ~= state or player.Character ~= character then
		return
	end

	state.lastHp = humanoid.Health

	table.insert(state.charConnections, humanoid.HealthChanged:Connect(function(newHealth: number)
		if newHealth < state.lastHp - 0.01 then
			markInCombat(state)
		end
		if state.isCasting and newHealth < state.lastHp - CAST_DAMAGE_INTERRUPT_EPSILON then
			cancelActiveCast(player, state, "Damaged", true)
		end
		state.lastHp = newHealth
	end))

	table.insert(state.charConnections, humanoid.Died:Connect(function()
		cancelActiveCast(player, state, "Died", false)
		player:SetAttribute("SharinganActiveUntil", 0)
		disconnectList(state.charConnections)
	end))
end

local function onPlayerAdded(player: Player)
	local state: PlayerJutsuState = {
		element1 = "Nenhum",
		element2 = "Nenhum",
		genetic = "None",
		slots = {},
		cooldownEnds = {},
		isCasting = false,
		castGen = 0,
		lastCombatTime = -100,
		lastHp = 100,
		connections = {},
		charConnections = {},
	}
	reconcileAndAutofillSlots(player, state)
	playerStates[player] = state

	player:SetAttribute("IsCastingJutsu", false)
	player:SetAttribute("SharinganActiveUntil", 0)

	local function syncFromProfile()
		local profile = PlayerDataService.GetProfile(player)
		if not profile or playerStates[player] ~= state then
			return
		end
		local unlocked = profile.Progression.UnlockedElements
		if #unlocked == 0 then
			state.element1 = "Nenhum"
			state.element2 = "Nenhum"
		else
			local primary = profile.Progression.Element
			if primary == "Nenhum" or not table.find(unlocked, primary) then
				primary = unlocked[1]
			end
			state.element1 = primary
			if profile.RPG.ChuninUnlocked then
				if state.element2 == "Nenhum" or state.element2 == state.element1 or not table.find(unlocked, state.element2) then
					state.element2 = "Nenhum"
					for _, elemId in unlocked do
						if elemId ~= state.element1 then
							state.element2 = elemId
							break
						end
					end
				end
			else
				state.element2 = "Nenhum"
			end
		end
		if profile.RPG.LineageStage >= 1 and profile.RPG.ActiveGenetic ~= "None" then
			state.genetic = profile.RPG.ActiveGenetic
		else
			state.genetic = "None"
		end
		reconcileAndAutofillSlots(player, state)
		sendLoadoutSync(player, state)
	end

	task.spawn(function()
		local profile = PlayerDataService.WaitForProfile(player, 10)
		if profile and playerStates[player] == state then
			syncFromProfile()
		end
	end)

	for _, attrName in { "StarterClass", "Element", "UnlockedElementsJson", "Level", "ChuninUnlocked", "ActiveGenetic", "LineageStage" } do
		table.insert(state.connections, player:GetAttributeChangedSignal(attrName):Connect(syncFromProfile))
	end

	table.insert(state.connections, player:GetAttributeChangedSignal("IsAttacking"):Connect(function()
		if player:GetAttribute("IsAttacking") == true then
			markInCombat(state)
		end
	end))

	table.insert(state.connections, player:GetAttributeChangedSignal("IsBlocking"):Connect(function()
		if player:GetAttribute("IsBlocking") == true then
			markInCombat(state)
			if state.isCasting then
				cancelActiveCast(player, state, "Blocked", true)
			end
		end
	end))

	table.insert(state.connections, player.CharacterAdded:Connect(function(character: Model)
		bindCharacter(player, state, character)
	end))

	sendLoadoutSync(player, state)

	if player.Character then
		task.spawn(bindCharacter, player, state, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local state = playerStates[player]
	if state then
		state.castGen += 1
		state.isCasting = false
		disconnectList(state.charConnections)
		disconnectList(state.connections)
	end
	playerStates[player] = nil
end

--------------------------------------------------------------------------------
-- Handlers de Remotes (Autoridade no Servidor)
--------------------------------------------------------------------------------

loadoutRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any, arg3: any)
	if typeof(action) ~= "string" then
		return
	end
	local state = playerStates[player]
	if not state then
		return
	end

	if action == "RequestSync" then
		sendLoadoutSync(player, state)
	elseif action == "SetLoadout" then
		if getCombatLockRemaining(player, state) > 0 then
			loadoutRemote:FireClient(player, "Notice", "Não é possível trocar o Loadout durante combate ativo!")
			return
		end

		local element1: any = arg1
		local element2: any = arg2
		local genetic: any = arg3
		if typeof(arg1) == "table" then
			local tbl = arg1 :: { [string]: any }
			element1 = tbl.Element1 or tbl.element1
			element2 = tbl.Element2 or tbl.element2
			genetic = tbl.Genetic or tbl.genetic
		end

		if typeof(element1) ~= "string" or typeof(element2) ~= "string" or typeof(genetic) ~= "string" then
			return
		end
		if not JutsuConfig.Elements[element1] or not JutsuConfig.Elements[element2] then
			return
		end
		if element1 == element2 then
			loadoutRemote:FireClient(player, "Notice", "Escolha dois elementos diferentes!")
			return
		end
		if not JutsuConfig.Genetics[genetic] then
			return
		end
		local profile = PlayerDataService.GetProfile(player)
		if not profile then
			loadoutRemote:FireClient(player, "Notice", "Perfil ainda não carregado!")
			return
		end
		if genetic ~= "None" then
			if profile.RPG.LineageStage < 1 or profile.RPG.ActiveGenetic ~= genetic then
				loadoutRemote:FireClient(player, "Notice", "Desperte sua Linhagem (Nv. 90+) para usar Genética!")
				return
			end
		end
		if element2 ~= "Nenhum" and not profile.RPG.ChuninUnlocked then
			loadoutRemote:FireClient(player, "Notice", "Conclua o Exame Chūnin (Nv. 60) para usar o 2º Elemento!")
			return
		end
		local function isElementUnlocked(id: string): boolean
			if id == "Nenhum" then
				return true
			end
			for _, unlocked in profile.Progression.UnlockedElements do
				if unlocked == id then
					return true
				end
			end
			return false
		end
		if not isElementUnlocked(element1) or not isElementUnlocked(element2) then
			loadoutRemote:FireClient(player, "Notice", "Elemento bloqueado. Complete o Exame de Afinidade (Nv. 15)!")
			return
		end

		state.element1 = element1
		state.element2 = element2
		state.genetic = genetic
		reconcileAndAutofillSlots(player, state)
		sendLoadoutSync(player, state)
	elseif action == "AssignSlot" then
		if getCombatLockRemaining(player, state) > 0 then
			loadoutRemote:FireClient(player, "Notice", "Não é possível alterar slots de Jutsu durante combate ativo!")
			return
		end
		if typeof(arg1) ~= "string" or not validSlotKeys[arg1] then
			return
		end
		if typeof(arg2) ~= "string" then
			return
		end
		local slotKey = arg1
		local jutsuId = arg2

		if jutsuId == "" then
			state.slots[slotKey] = nil
			sendLoadoutSync(player, state)
			return
		end

		if not isJutsuAllowedForPlayer(player, state, jutsuId) then
			return
		end

		for otherKey, otherJutsuId in state.slots do
			if otherKey ~= slotKey and otherJutsuId == jutsuId then
				state.slots[otherKey] = nil
			end
		end
		state.slots[slotKey] = jutsuId
		sendLoadoutSync(player, state)
	end
end)

castJutsuRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any)
	if typeof(action) ~= "string" then
		return
	end
	local state = playerStates[player]
	if not state then
		return
	end

	if action == "CancelCast" then
		cancelActiveCast(player, state, "Manual", true)
		return
	end

	local slotKey: string
	local rawAimDir: any
	if action == "Cast" then
		if typeof(arg1) ~= "string" or not validSlotKeys[arg1] then
			return
		end
		slotKey = arg1
		rawAimDir = arg2
	elseif validSlotKeys[action] then
		slotKey = action
		rawAimDir = arg1
	else
		return
	end

	if not isFiniteVector3(rawAimDir) or (rawAimDir :: Vector3).Magnitude < 0.001 then
		return
	end
	local aimDir = (rawAimDir :: Vector3).Unit

	local character, humanoid, _ = getAliveCharacter(player)
	if not character or not humanoid then
		return
	end
	if player:GetAttribute("IsBlocking") == true then
		return
	end
	if state.isCasting then
		return
	end

	local jutsuId = state.slots[slotKey]
	if not jutsuId or jutsuId == "" then
		return
	end
	if not isJutsuAllowedForPlayer(player, state, jutsuId) then
		return
	end

	local jutsu = JutsuConfig.Jutsus[jutsuId]
	if not jutsu then
		return
	end

	local serverNow = workspace:GetServerTimeNow()
	local cooldownEnd = state.cooldownEnds[jutsu.Id] or 0
	if serverNow < cooldownEnd then
		return
	end

	state.isCasting = true
	state.castGen += 1
	local expectedGen = state.castGen
	local castCharacter = character
	local hpAtStart = humanoid.Health
	markInCombat(state)
	player:SetAttribute("IsCastingJutsu", true)

	castJutsuRemote:FireClient(player, "CastStarted", slotKey, jutsu.Id, jutsu.CastTime)
	jutsuVFXRemote:FireAllClients("CastSeals", player, jutsu.Id)

	task.delay(jutsu.CastTime, function()
		if playerStates[player] ~= state or state.castGen ~= expectedGen then
			return
		end

		state.isCasting = false
		player:SetAttribute("IsCastingJutsu", false)

		local curChar, curHum, curRoot = getAliveCharacter(player)
		if not curChar or not curHum or not curRoot or curChar ~= castCharacter then
			return
		end
		if player:GetAttribute("IsBlocking") == true then
			castJutsuRemote:FireClient(player, "CastCancelled", "Blocked")
			jutsuVFXRemote:FireAllClients("CastCancelled", player)
			return
		end
		if curHum.Health < hpAtStart - CAST_DAMAGE_INTERRUPT_EPSILON then
			castJutsuRemote:FireClient(player, "CastCancelled", "Damaged")
			jutsuVFXRemote:FireAllClients("CastCancelled", player)
			return
		end
		if state.slots[slotKey] ~= jutsu.Id then
			castJutsuRemote:FireClient(player, "CastCancelled", "SlotChanged")
			jutsuVFXRemote:FireAllClients("CastCancelled", player)
			return
		end
		if not isJutsuAllowedForPlayer(player, state, jutsu.Id) then
			castJutsuRemote:FireClient(player, "CastCancelled", "LoadoutChanged")
			jutsuVFXRemote:FireAllClients("CastCancelled", player)
			return
		end

		local finishNow = workspace:GetServerTimeNow()
		local _, costMultiplier, cooldownMultiplier = getJutsuModifiers(player, jutsu)
		local castCooldown = math.max(0.5, jutsu.Cooldown * cooldownMultiplier)
		local castCost = math.max(1, math.round(jutsu.ChakraCost * costMultiplier))
		local newCooldownEnd = finishNow + castCooldown
		state.cooldownEnds[jutsu.Id] = newCooldownEnd
		markInCombat(state)

		castJutsuRemote:FireClient(player, "SpendChakra", castCost)
		castJutsuRemote:FireClient(player, "CastCooldown", slotKey, newCooldownEnd, castCooldown)

		executeJutsuEffect(player, curChar, curHum, curRoot, aimDir, jutsu)
		PlayerDataService.AddMastery(player, tostring(jutsu.Element or "Jutsu"), 15)
	end)
end)

--------------------------------------------------------------------------------
-- Inicialização
--------------------------------------------------------------------------------

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
