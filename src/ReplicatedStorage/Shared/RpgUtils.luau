--!strict
-- RpgUtils.luau
-- Fachada de utilitários e libs Luau recomendadas (Trove, Signal, Spring, VfxBudget).

local SharedFolder = script.Parent

local Trove = require(SharedFolder:WaitForChild("Trove"))
local Signal = require(SharedFolder:WaitForChild("Signal"))
local Spring = require(SharedFolder:WaitForChild("Spring"))
local VfxBudget = require(SharedFolder:WaitForChild("VfxBudget"))

export type Trove = Trove.Trove

local RpgUtils = {}

RpgUtils.Trove = Trove
RpgUtils.Signal = Signal
RpgUtils.Spring = Spring
RpgUtils.VfxBudget = VfxBudget

function RpgUtils.CreateTrove(): Trove.Trove
	return Trove.new()
end

return RpgUtils
