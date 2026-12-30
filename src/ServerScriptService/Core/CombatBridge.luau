--!strict
-- CombatBridge.luau
-- Ponte de servidor para rotear ataques de NPCs e Bosses pelo pipeline autoritativo do CombatServer
-- (garantindo Bloqueio RMB, Perfect Guard / Parry, Guard Break e Clone das Sombras Defensivo em PvE).

export type NpcHitParams = {
	targetModel: Model,
	targetHum: Humanoid,
	targetRoot: BasePart,
	attackerRoot: BasePart?,
	damage: number,
	knockback: number,
	upwardKnockback: number,
	isFinisher: boolean,
	blockStaminaCost: number,
	breaksGuard: boolean?,
	hitPosition: Vector3?,
	pushDir: Vector3?,
	sourceType: string,
}

type HitHandler = (params: NpcHitParams) -> boolean

local registeredHandler: HitHandler? = nil

local CombatBridge = {}

function CombatBridge.Register(handler: HitHandler)
	registeredHandler = handler
end

function CombatBridge.ApplyNpcHit(params: NpcHitParams): boolean
	if registeredHandler then
		return registeredHandler(params)
	end
	if params.targetHum.Health > 0 then
		params.targetHum:TakeDamage(params.damage)
		return true
	end
	return false
end

return CombatBridge
