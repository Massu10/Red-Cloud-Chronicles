--!strict
-- InventoryConfig.luau
-- Catálogo centralizado de Inventário, Equipáveis, Consumíveis, Loja Robux, QoL e Debug.

export type EquipSlot = "Head" | "Torso" | "Legs" | "Feet" | "Weapon" | "Throwable"

export type EquipableConfig = {
	Id: string,
	Name: string,
	Slot: EquipSlot,
	Desc: string,
	FightingStyleId: string?,
	ThrowableId: string?,
}

export type ConsumableConfig = {
	Id: string,
	Name: string,
	Desc: string,
	ChakraRestore: number?,
	StaminaRestore: number?,
	HpRestore: number?,
	Cooldown: number,
	InitialQty: number,
}

export type ShopItemKind = "GamePass" | "Product"

export type ShopItemConfig = {
	Id: string,
	Name: string,
	PriceRobux: number,
	Kind: ShopItemKind,
	AssetId: number,
	Desc: string,
}

local InventoryConfig = {
	-- Contrato de rede
	RemotesFolderName = "Remotes",
	InventoryRemoteName = "InventoryAction",
	ShopRemoteName = "ShopAction",
	QoLRemoteName = "QoLAction",
	DebugRemoteName = "DebugAction",

	-- Slots de equipamento ordenados e rótulos em português
	EquipSlots = { "Head", "Torso", "Legs", "Feet", "Weapon", "Throwable" } :: { EquipSlot },
	EquipSlotLabels = {
		Head = "Cabeça",
		Torso = "Tronco",
		Legs = "Perna",
		Feet = "Pés/Sapato",
		Weapon = "Arma",
		Throwable = "Arremessáveis",
	} :: { [EquipSlot]: string },

	-- Padrões obrigatórios que nunca ficam vazios
	DefaultEquipped = {
		Weapon = "EstiloFolha",
		Throwable = "ShurikenPadrao",
	} :: { [string]: string },

	-- Itens iniciais disponíveis para testar todos os slots
	InitialOwnedEquipables = {
		"BandanaFolha",
		"ColeteChunin",
		"CalcaShinobi",
		"SandaliaNinja",
		"EstiloFolha",
		"ShurikenPadrao",
		"KunaiTreino",
	},

	EquipableOrder = {
		"BandanaFolha",
		"ColeteChunin",
		"CalcaShinobi",
		"SandaliaNinja",
		"EstiloFolha",
		"ShurikenPadrao",
		"KunaiTreino",
	},

	Equipables = {
		BandanaFolha = {
			Id = "BandanaFolha",
			Name = "Bandana da Folha",
			Slot = "Head",
			Desc = "Protetor frontal shinobi tradicional da Folha.",
		},
		ColeteChunin = {
			Id = "ColeteChunin",
			Name = "Colete Chunin",
			Slot = "Torso",
			Desc = "Colete tático leve usado por ninjas graduados.",
		},
		CalcaShinobi = {
			Id = "CalcaShinobi",
			Name = "Calça Shinobi",
			Slot = "Legs",
			Desc = "Calça ninja com ataduras e bolsa lateral na coxa.",
		},
		SandaliaNinja = {
			Id = "SandaliaNinja",
			Name = "Sandália Ninja",
			Slot = "Feet",
			Desc = "Calçado aberto para mobilidade e aderência com Chakra.",
		},
		EstiloFolha = {
			Id = "EstiloFolha",
			Name = "Taijutsu da Folha",
			Slot = "Weapon",
			FightingStyleId = "KonohaBase",
			Desc = "Estilo corpo a corpo padrão da Folha (preenche Slots A e B).",
		},
		ShurikenPadrao = {
			Id = "ShurikenPadrao",
			Name = "Shuriken Padrão",
			Slot = "Throwable",
			ThrowableId = "ShurikenPadrao",
			Desc = "Estrela ninja metálica balanceada (Slot C).",
		},
		KunaiTreino = {
			Id = "KunaiTreino",
			Name = "Kunai de Treino",
			Slot = "Throwable",
			ThrowableId = "ShurikenPadrao",
			Desc = "Kunai leve de treinamento (usa arremesso base por enquanto).",
		},
	} :: { [string]: EquipableConfig },

	ConsumableOrder = {
		"PilulaChakra",
		"PilulaStamina",
		"RamenIchiraku",
	},

	Consumables = {
		PilulaChakra = {
			Id = "PilulaChakra",
			Name = "Pílula de Chakra",
			Desc = "Recupera Chakra rapidamente durante o combate.",
			ChakraRestore = 45,
			Cooldown = 4,
			InitialQty = 5,
		},
		PilulaStamina = {
			Id = "PilulaStamina",
			Name = "Pílula de Stamina",
			Desc = "Restaura fôlego para dashes, saltos e defesas.",
			StaminaRestore = 50,
			Cooldown = 4,
			InitialQty = 5,
		},
		RamenIchiraku = {
			Id = "RamenIchiraku",
			Name = "Ramen Ichiraku",
			Desc = "Refeição quente que restaura vitalidade em campo.",
			HpRestore = 40,
			Cooldown = 5,
			InitialQty = 3,
		},
	} :: { [string]: ConsumableConfig },

	ShopItemOrder = {
		"MantoNuvemVermelha",
		"BoostChakra2x",
		"PacoteRamen",
	},

	ShopItems = {
		MantoNuvemVermelha = {
			Id = "MantoNuvemVermelha",
			Name = "Manto Nuvem Vermelha",
			PriceRobux = 149,
			Kind = "GamePass",
			AssetId = 0,
			Desc = "Manto temático exclusivo da organização.",
		},
		BoostChakra2x = {
			Id = "BoostChakra2x",
			Name = "Treino Intensivo (2x XP)",
			PriceRobux = 99,
			Kind = "GamePass",
			AssetId = 0,
			Desc = "Dobra o ganho de XP em treinos e missões.",
		},
		PacoteRamen = {
			Id = "PacoteRamen",
			Name = "Kit Ramen & Pílulas",
			PriceRobux = 25,
			Kind = "Product",
			AssetId = 0,
			Desc = "Repõe todos os consumíveis do inventário.",
		},
	} :: { [string]: ShopItemConfig },

	-- QoL e Debug
	QoLCooldownSeconds = 2.0,
	ShopCooldownSeconds = 1.0,
	PlazaCFrame = CFrame.new(0, 4.5, 0),
	ArenaPosition = Vector3.new(32, 4.5, 16),
	ArenaLookTarget = Vector3.new(32, 4.5, 26),
	DayClockTime = 15.2,
	NightClockTime = 21.5,
}

return InventoryConfig
