--!strict
-- InventoryBridge.luau
-- Ponte de servidor para manter InventoryShopServer 100% sincronizado com compras em Ryō,
-- recompensas de progressão e drops de Bosses (eliminando dessincronia de cache em RAM).

type Handlers = {
	GrantEquipable: (player: Player, itemId: string) -> boolean,
	GrantConsumable: (player: Player, itemId: string, qty: number) -> boolean,
	SyncPlayer: (player: Player) -> (),
}

local registered: Handlers? = nil

local InventoryBridge = {}

function InventoryBridge.Register(handlers: Handlers)
	registered = handlers
end

function InventoryBridge.GrantEquipable(player: Player, itemId: string): boolean
	if registered then
		return registered.GrantEquipable(player, itemId)
	end
	return false
end

function InventoryBridge.GrantConsumable(player: Player, itemId: string, qty: number): boolean
	if registered then
		return registered.GrantConsumable(player, itemId, qty)
	end
	return false
end

function InventoryBridge.SyncPlayer(player: Player)
	if registered then
		registered.SyncPlayer(player)
	end
end

return InventoryBridge
