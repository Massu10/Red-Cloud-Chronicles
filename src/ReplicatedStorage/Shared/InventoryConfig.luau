--!strict
-- InventoryConfig.luau
-- Catálogo centralizado de Inventário, Equipáveis, Consumíveis, Loja Robux, QoL e Debug.

export type EquipSlot = "Head" | "Torso" | "Legs" | "Feet" | "Weapon" | "Throwable"
export type SourceTag = "Base" | "LojaRyo" | "MissaoEndgame" | "BossDrop" | "LojaRobux"
export type ElementType = "Nenhum" | "Inton" | "Yōton" | "Onmyōton"
export type StatusTag = "Nenhum" | "Conducao" | "Combustao" | "Lama" | "SoloQuente" | "Vapor"

export type StatRequirements = {
	MinLevel: number?,
	Taijutsu: number?,
	Ninjutsu: number?,
	Chakra: number?,
	Agilidade: number?,
	Vitalidade: number?,
}

export type StatBonuses = {
	Taijutsu: number?,
	Ninjutsu: number?,
	Chakra: number?,
	Agilidade: number?,
	Vitalidade: number?,
}

export type EquipableConfig = {
	Id: string,
	Name: string,
	Slot: EquipSlot,
	Desc: string,
	FightingStyleId: string?,
	ThrowableId: string?,
	StatsBonus: StatBonuses?,
	Requirements: StatRequirements?,
	SourceTag: SourceTag?,
	ElementType: ElementType?,
	StatusTag: StatusTag?,
	TradeOff: string?,
	StyleTags: { string }?,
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

	-- Itens iniciais de um Estudante da Academia (Nv. 1); Bandana, Colete e Kunai vêm por progressão!
	InitialOwnedEquipables = {
		"CalcaShinobi",
		"SandaliaNinja",
		"EstiloFolha",
		"ShurikenPadrao",
	},

	EquipableOrder = {
		"BandanaFolha",
		"BandanaUchiha",
		"ColeteChunin",
		"MantoNuvemVermelha",
		"ArmaduraLendaria",
		"CalcaShinobi",
		"SandaliaNinja",
		"EstiloFolha",
		"KatanaKenjutsu",
		"ShurikenPadrao",
		"KunaiTreino",
	},

	Equipables = {
		BandanaFolha = {
			Id = "BandanaFolha",
			Name = "Bandana da Folha",
			Slot = "Head",
			Desc = "Protetor frontal shinobi tradicional da Folha.",
			StatsBonus = { Vitalidade = 1 },
			Requirements = { MinLevel = 1 },
			SourceTag = "Base",
		},
		ColeteChunin = {
			Id = "ColeteChunin",
			Name = "Colete Chunin",
			Slot = "Torso",
			Desc = "Colete tático leve usado por ninjas graduados.",
			StatsBonus = { Vitalidade = 2, Chakra = 1 },
			Requirements = { MinLevel = 5, Vitalidade = 8 },
			SourceTag = "Base",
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
			StatsBonus = { Taijutsu = 2 },
			Requirements = { MinLevel = 1, Taijutsu = 5 },
			SourceTag = "Base",
			StyleTags = { "Taijutsu" },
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
		BandanaUchiha = {
			Id = "BandanaUchiha",
			Name = "Bandana de Clã Elite",
			Slot = "Head",
			Desc = "Protetor frontal gravado com o brasão de clã lendário.",
			StatsBonus = { Ninjutsu = 4, Chakra = 3 },
			Requirements = { MinLevel = 60, Ninjutsu = 15 },
			SourceTag = "MissaoEndgame",
		},
		MantoNuvemVermelha = {
			Id = "MantoNuvemVermelha",
			Name = "Manto Nuvem Vermelha",
			Slot = "Torso",
			Desc = "Manto escuro bordado com nuvens rubras (Drop/Prestígio).",
			StatsBonus = { Ninjutsu = 6, Vitalidade = 5, Chakra = 5 },
			Requirements = { MinLevel = 130, Chakra = 20 },
			SourceTag = "BossDrop",
		},
		ArmaduraLendaria = {
			Id = "ArmaduraLendaria",
			Name = "Armadura Lendária Shinobi",
			Slot = "Torso",
			Desc = "Armadura de placas usada pelos fundadores no Endgame (Nv. 250+).",
			StatsBonus = { Vitalidade = 12, Taijutsu = 8, Ninjutsu = 8 },
			Requirements = { MinLevel = 250, Vitalidade = 35 },
			SourceTag = "BossDrop",
			TradeOff = "Velocidade de corrida -3% pelo peso das placas.",
		},
		KatanaKenjutsu = {
			Id = "KatanaKenjutsu",
			Name = "Katana Shinobi (Kenjutsu)",
			Slot = "Weapon",
			FightingStyleId = "KonohaBase",
			Desc = "Lâmina temperada com Chakra para estilos de Kenjutsu.",
			StatsBonus = { Taijutsu = 8, Agilidade = 5 },
			Requirements = { MinLevel = 130, Taijutsu = 22 },
			SourceTag = "LojaRyo",
			StyleTags = { "Kenjutsu" },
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
			InitialQty = 0,
		},
		PilulaStamina = {
			Id = "PilulaStamina",
			Name = "Pílula de Stamina",
			Desc = "Restaura fôlego para dashes, saltos e defesas.",
			StaminaRestore = 50,
			Cooldown = 4,
			InitialQty = 0,
		},
		RamenIchiraku = {
			Id = "RamenIchiraku",
			Name = "Ramen Ichiraku",
			Desc = "Refeição quente que restaura vitalidade em campo.",
			HpRestore = 40,
			Cooldown = 5,
			InitialQty = 0,
		},
	} :: { [string]: ConsumableConfig },

	ShopItemOrder = {
		"MantoNuvemVermelha",
		"BoostChakra2x",
		"PacoteRamen",
		"RerollAfinidade",
		"SlotExtraLoadout",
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
			Name = "Treino Intensivo (2x XP/Ryō)",
			PriceRobux = 99,
			Kind = "GamePass",
			AssetId = 0,
			Desc = "Dobra o ganho de XP e Ryō em treinos, missões e bosses.",
		},
		PacoteRamen = {
			Id = "PacoteRamen",
			Name = "Kit Ramen & Pílulas",
			PriceRobux = 25,
			Kind = "Product",
			AssetId = 0,
			Desc = "Repõe todos os consumíveis do inventário.",
		},
		RerollAfinidade = {
			Id = "RerollAfinidade",
			Name = "Pergaminho de Re-Afinidade",
			PriceRobux = 49,
			Kind = "Product",
			AssetId = 0,
			Desc = "Permite refazer sua escolha elemental ou de clã instantaneamente.",
		},
		SlotExtraLoadout = {
			Id = "SlotExtraLoadout",
			Name = "Expansão de Loadout Shinobi",
			PriceRobux = 129,
			Kind = "GamePass",
			AssetId = 0,
			Desc = "Libera perfis extras salvos de equipamento e Jutsus.",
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
