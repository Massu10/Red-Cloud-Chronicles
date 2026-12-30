--!strict
-- VfxBudget.luau
-- Limpeza agressiva e orçamento dinâmico de VFX (estilo Scythe) respeitando VfxQuality.
-- Evita queda de FPS em combates intensos de mundo aberto descartando efeitos mais antigos.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

type ActiveEffect = {
	instance: Instance,
	expiresAt: number,
	priority: number,
}

local QUALITY_LIMITS = {
	Baixo = 24,
	Medio = 64,
	["Médio"] = 64,
	Alto = 140,
}

local activeEffects: { ActiveEffect } = {}

local VfxBudget = {}

function VfxBudget.GetQualityName(): string
	if RunService:IsClient() and Players.LocalPlayer then
		return tostring(Players.LocalPlayer:GetAttribute("VfxQuality") or "Alto")
	end
	return "Alto"
end

function VfxBudget.GetMaxActiveEffects(): number
	local q = VfxBudget.GetQualityName()
	return QUALITY_LIMITS[q] or 140
end

function VfxBudget.GetParticleScale(): number
	local q = VfxBudget.GetQualityName()
	if q == "Baixo" then
		return 0.35
	elseif q == "Medio" or q == "Médio" then
		return 0.70
	end
	return 1.0
end

local function purgeExpired(now: number)
	for i = #activeEffects, 1, -1 do
		local entry = activeEffects[i]
		if not entry.instance.Parent or now >= entry.expiresAt then
			if entry.instance.Parent then
				entry.instance:Destroy()
			end
			table.remove(activeEffects, i)
		end
	end
end

function VfxBudget.Register(instance: Instance, lifetimeSeconds: number, priority: number?)
	local now = os.clock()
	purgeExpired(now)

	local maxAllowed = VfxBudget.GetMaxActiveEffects()
	local prio = priority or 1

	-- Se exceder o orçamento de VFX, descarta os efeitos de menor prioridade/mais antigos primeiro
	while #activeEffects >= maxAllowed do
		local victimIdx = 1
		local lowestPrio = activeEffects[1].priority
		for i = 2, #activeEffects do
			if activeEffects[i].priority < lowestPrio then
				lowestPrio = activeEffects[i].priority
				victimIdx = i
			end
		end
		local victim = table.remove(activeEffects, victimIdx)
		if victim and victim.instance.Parent then
			victim.instance:Destroy()
		end
	end

	local entry: ActiveEffect = {
		instance = instance,
		expiresAt = now + math.max(0.1, lifetimeSeconds),
		priority = prio,
	}
	table.insert(activeEffects, entry)

	task.delay(math.max(0.1, lifetimeSeconds), function()
		if instance.Parent then
			instance:Destroy()
		end
		local idx = table.find(activeEffects, entry)
		if idx then
			table.remove(activeEffects, idx)
		end
	end)
end

function VfxBudget.ClearAll()
	for i = #activeEffects, 1, -1 do
		local entry = activeEffects[i]
		if entry.instance.Parent then
			entry.instance:Destroy()
		end
		table.remove(activeEffects, i)
	end
end

function VfxBudget.GetActiveCount(): number
	purgeExpired(os.clock())
	return #activeEffects
end

return VfxBudget
