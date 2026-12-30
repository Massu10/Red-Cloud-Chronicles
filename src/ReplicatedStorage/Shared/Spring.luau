--!strict
-- Spring.luau
-- Mola física amortecida analítica para animações suaves de câmera, HUD, BGM e VFX.
-- Suporta números (number) e vetores (Vector3).

export type SpringNumber = {
	Position: number,
	Velocity: number,
	Target: number,
	DampingRatio: number,
	Frequency: number,
	Update: (self: SpringNumber, dt: number) -> number,
	Impulse: (self: SpringNumber, velocity: number) -> (),
	SetTarget: (self: SpringNumber, target: number) -> (),
}

export type SpringVector3 = {
	Position: Vector3,
	Velocity: Vector3,
	Target: Vector3,
	DampingRatio: number,
	Frequency: number,
	Update: (self: SpringVector3, dt: number) -> Vector3,
	Impulse: (self: SpringVector3, velocity: Vector3) -> (),
	SetTarget: (self: SpringVector3, target: Vector3) -> (),
}

local SpringModule = {}

local function stepScalar(pos: number, vel: number, target: number, damping: number, freq: number, dt: number): (number, number)
	local clampedDt = math.clamp(dt, 0, 0.1)
	local omega = 2 * math.pi * math.max(0.01, freq)
	local d = math.max(0.01, damping)
	local offset = pos - target

	local accel = -omega * omega * offset - 2 * d * omega * vel
	local nextVel = vel + accel * clampedDt
	local nextPos = pos + nextVel * clampedDt
	return nextPos, nextVel
end

local NumberMT = {}
NumberMT.__index = NumberMT

function SpringModule.newNumber(initial: number, dampingRatio: number?, frequency: number?): SpringNumber
	return (setmetatable({
		Position = initial,
		Velocity = 0,
		Target = initial,
		DampingRatio = dampingRatio or 1.0,
		Frequency = frequency or 4.0,
	}, NumberMT) :: any) :: SpringNumber
end

function NumberMT:Update(dt: number): number
	local p, v = stepScalar(self.Position, self.Velocity, self.Target, self.DampingRatio, self.Frequency, dt)
	self.Position = p
	self.Velocity = v
	return p
end

function NumberMT:Impulse(velocity: number)
	self.Velocity += velocity
end

function NumberMT:SetTarget(target: number)
	self.Target = target
end

local VectorMT = {}
VectorMT.__index = VectorMT

function SpringModule.newVector3(initial: Vector3, dampingRatio: number?, frequency: number?): SpringVector3
	return (setmetatable({
		Position = initial,
		Velocity = Vector3.zero,
		Target = initial,
		DampingRatio = dampingRatio or 1.0,
		Frequency = frequency or 4.0,
	}, VectorMT) :: any) :: SpringVector3
end

function VectorMT:Update(dt: number): Vector3
	local px, vx = stepScalar(self.Position.X, self.Velocity.X, self.Target.X, self.DampingRatio, self.Frequency, dt)
	local py, vy = stepScalar(self.Position.Y, self.Velocity.Y, self.Target.Y, self.DampingRatio, self.Frequency, dt)
	local pz, vz = stepScalar(self.Position.Z, self.Velocity.Z, self.Target.Z, self.DampingRatio, self.Frequency, dt)
	self.Position = Vector3.new(px, py, pz)
	self.Velocity = Vector3.new(vx, vy, vz)
	return self.Position
end

function VectorMT:Impulse(velocity: Vector3)
	self.Velocity += velocity
end

function VectorMT:SetTarget(target: Vector3)
	self.Target = target
end

return SpringModule
