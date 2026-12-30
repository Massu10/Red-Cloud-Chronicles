--!strict
-- QuestBridge.luau
-- Ponte de servidor para reportar objetivos específicos de Quests ativas
-- (ex: ShurikenTarget, ParkourFinish, Enemy_Bandido, Enemy_Floresta, etc.).

type ReportFn = (player: Player, targetKey: string, amount: number) -> ()

local reportHandler: ReportFn? = nil

local QuestBridge = {}

function QuestBridge.Register(handler: ReportFn)
	reportHandler = handler
end

function QuestBridge.ReportObjective(player: Player, targetKey: string, amount: number?)
	if reportHandler then
		reportHandler(player, targetKey, amount or 1)
	end
end

return QuestBridge
