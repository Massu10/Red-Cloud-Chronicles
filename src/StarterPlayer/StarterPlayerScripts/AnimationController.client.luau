--!strict
-- AnimationController.client.luau
-- Controlador unico de animacoes do personagem local (Etapa A - Red Cloud Chronicles).
-- Instancia uma unica AnimationStateMachine por personagem e executa em RunService.PreSimulation
-- (com fallback para Stepped), suportando Motor6D e AnimationConstraint sem conflito com o Animator.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationStateMachine = require(Shared:WaitForChild("AnimationStateMachine"))

local localPlayer = Players.LocalPlayer

local activeCharacter: Model? = nil
local activeMachine: AnimationStateMachine.AnimationStateMachine? = nil
local steppedConn: RBXScriptConnection? = nil
local diedConn: RBXScriptConnection? = nil
local handSealConn: RBXScriptConnection? = nil
local lastHandSealTrigger: any = localPlayer:GetAttribute("HandSealTrigger")
local lastDebugInfo: string? = nil
local lastDebugActiveState: string? = nil

local function publishDebugState(machine: AnimationStateMachine.AnimationStateMachine)
	local info = machine:GetDebugInfo()
	local activeName = machine:GetActiveStateName()
	if info ~= lastDebugInfo or activeName ~= lastDebugActiveState then
		lastDebugInfo = info
		lastDebugActiveState = activeName
		localPlayer:SetAttribute("AnimDebugState", info .. "|" .. activeName)
	end
end

local function readStringAttr(name: string): string?
	local val = localPlayer:GetAttribute(name)
	return if typeof(val) == "string" then val else nil
end

local function readBoolAttr(name: string): boolean
	return localPlayer:GetAttribute(name) == true
end

local function readNumberAttr(name: string): number?
	local val = localPlayer:GetAttribute(name)
	return if typeof(val) == "number" then val else nil
end

local function readStateSnapshot(now: number): AnimationStateMachine.AnimationState
	return {
		movementState = readStringAttr("MovementState"),
		isWaterSprinting = readBoolAttr("IsWaterSprinting"),
		isChargingChakra = readBoolAttr("IsChargingChakra"),
		chargeChakraStart = readNumberAttr("ChargeChakraStart"),
		isAttacking = readBoolAttr("IsAttacking"),
		activeAttackHitIndex = readNumberAttr("ActiveAttackHitIndex"),
		activeAttackStart = readNumberAttr("ActiveAttackStart"),
		activeAttackDuration = readNumberAttr("ActiveAttackDuration"),
		isHeavyCharging = readBoolAttr("IsHeavyCharging"),
		heavyChargeAlpha = readNumberAttr("HeavyChargeAlpha"),
		isThrowingShuriken = readBoolAttr("IsThrowingShuriken"),
		shurikenAnimStart = readNumberAttr("ShurikenAnimStart"),
		shurikenAnimDuration = readNumberAttr("ShurikenAnimDuration"),
		isBlocking = readBoolAttr("LocalIsBlocking"),
		isChargingJump = readBoolAttr("IsChargingJump"),
		jumpChargeAlpha = readNumberAttr("JumpChargeAlpha"),
		isChakraJumpActive = readBoolAttr("IsChakraJumpActive"),
		now = now,
	}
end

local function teardownCurrent()
	if steppedConn then
		steppedConn:Disconnect()
		steppedConn = nil
	end
	if diedConn then
		diedConn:Disconnect()
		diedConn = nil
	end
	if handSealConn then
		handSealConn:Disconnect()
		handSealConn = nil
	end
	if activeMachine then
		activeMachine:Destroy()
		activeMachine = nil
	end
	lastDebugInfo = nil
	lastDebugActiveState = nil
	activeCharacter = nil
end

local function setupCharacter(character: Model)
	teardownCurrent()

	local machine = AnimationStateMachine.new(character)
	activeCharacter = character
	activeMachine = machine
	lastHandSealTrigger = localPlayer:GetAttribute("HandSealTrigger")

	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if activeMachine ~= machine then
		return
	end

	if humanoid and humanoid:IsA("Humanoid") then
		diedConn = humanoid.Died:Connect(function()
			if activeMachine == machine then
				teardownCurrent()
			end
		end)
	end

	handSealConn = localPlayer:GetAttributeChangedSignal("HandSealTrigger"):Connect(function()
		local trigger = localPlayer:GetAttribute("HandSealTrigger")
		if trigger ~= lastHandSealTrigger then
			lastHandSealTrigger = trigger
			if trigger ~= nil and trigger ~= 0 and trigger ~= false and activeMachine == machine then
				local count = readNumberAttr("HandSealCount")
				machine:PlayHandSeals(count)
			end
		end
	end)

	publishDebugState(machine)

	local preSim: RBXScriptSignal? = (RunService :: any).PreSimulation
	if preSim then
		steppedConn = preSim:Connect(function(dt: number)
			if activeMachine ~= machine then
				return
			end
			machine:Step(dt, readStateSnapshot(os.clock()))
			publishDebugState(machine)
		end)
	else
		steppedConn = RunService.Stepped:Connect(function(_time: number, dt: number)
			if activeMachine ~= machine then
				return
			end
			machine:Step(dt, readStateSnapshot(os.clock()))
			publishDebugState(machine)
		end)
	end
end

localPlayer.CharacterAdded:Connect(setupCharacter)
localPlayer.CharacterRemoving:Connect(function(character: Model)
	if activeCharacter == character then
		teardownCurrent()
	end
end)

if localPlayer.Character then
	setupCharacter(localPlayer.Character)
end
