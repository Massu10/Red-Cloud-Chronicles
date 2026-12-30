--!strict
-- CharacterCustomizationConfig.luau
-- Configurações centralizadas e tipos do Sistema de Customização de Personagem do NaruGame.
-- Estruturado para futura expansão com itens temáticos Naruto (clãs, bandanas, dojutsu, mantos).

export type ScaleLimit = {
	Min: number,
	Max: number,
	Step: number,
	Default: number,
}

export type BodyTypeOption = {
	Id: string,
	Label: string,
	WidthMult: number,
	DepthMult: number,
	Proportion: number,
}

export type ColorOption = {
	Name: string,
	Color: Color3,
	IsDefault: boolean?,
}

export type OptionEntry = {
	Id: string,
	Label: string,
}

export type CustomizationProfile = {
	BodyTypeIndex: number,
	HeightScale: number,
	WidthScale: number,
	DepthScale: number,
	HeadScale: number,
	SkinToneIndex: number,
	FaceIndex: number,
	EyeColorIndex: number,
	HairStyleIndex: number,
	HairColorIndex: number,
	TopColorIndex: number,
	BottomColorIndex: number,
}

export type CustomizationPatch = {
	BodyTypeIndex: number?,
	HeightScale: number?,
	WidthScale: number?,
	DepthScale: number?,
	HeadScale: number?,
	SkinToneIndex: number?,
	FaceIndex: number?,
	EyeColorIndex: number?,
	HairStyleIndex: number?,
	HairColorIndex: number?,
	TopColorIndex: number?,
	BottomColorIndex: number?,
}

export type ScaleLimitsTable = {
	HeightScale: ScaleLimit,
	WidthScale: ScaleLimit,
	DepthScale: ScaleLimit,
	HeadScale: ScaleLimit,
}

local CharacterCustomizationConfig = {
	-- Contrato de rede e atalho da interface
	RemotesFolderName = "Remotes",
	RemoteName = "CharacterCustomization",
	ToggleKey = Enum.KeyCode.K,
	ServerRateLimit = 0.08,

	-- Limites seguros de escala corporal (R15 aplica diretamente via NumberValues do Humanoid)
	ScaleLimits = {
		HeightScale = { Min = 0.85, Max = 1.20, Step = 0.05, Default = 1.00 },
		WidthScale = { Min = 0.80, Max = 1.20, Step = 0.05, Default = 1.00 },
		DepthScale = { Min = 0.80, Max = 1.20, Step = 0.05, Default = 1.00 },
		HeadScale = { Min = 0.85, Max = 1.15, Step = 0.05, Default = 1.00 },
	} :: ScaleLimitsTable,

	-- Sexo / Tipo de Corpo
	BodyTypes = {
		{ Id = "Masculino", Label = "Masculino", WidthMult = 1.05, DepthMult = 1.02, Proportion = 0.0 },
		{ Id = "Feminino", Label = "Feminino", WidthMult = 0.88, DepthMult = 0.90, Proportion = 0.35 },
		{ Id = "Neutro", Label = "Neutro", WidthMult = 1.00, DepthMult = 1.00, Proportion = 0.15 },
	} :: { BodyTypeOption },

	-- Tons de Pele (índice 1 preserva o tom original do avatar)
	SkinTones = {
		{ Name = "Padrão", Color = Color3.fromRGB(240, 200, 165), IsDefault = true },
		{ Name = "Porcelana", Color = Color3.fromRGB(250, 224, 202) },
		{ Name = "Clara", Color = Color3.fromRGB(240, 198, 164) },
		{ Name = "Bege", Color = Color3.fromRGB(224, 178, 138) },
		{ Name = "Dourada", Color = Color3.fromRGB(204, 152, 108) },
		{ Name = "Morena", Color = Color3.fromRGB(168, 118, 82) },
		{ Name = "Cacau", Color = Color3.fromRGB(122, 78, 52) },
		{ Name = "Ébano", Color = Color3.fromRGB(82, 50, 34) },
	} :: { ColorOption },

	-- Rostos / Expressões (índice 1 restaura o rosto padrão do avatar)
	Faces = {
		{ Id = "Avatar", Label = "Padrão do Avatar" },
		{ Id = "Determinado", Label = "Determinado" },
		{ Id = "Serio", Label = "Sério" },
		{ Id = "Sorridente", Label = "Sorridente" },
		{ Id = "Calmo", Label = "Calmo" },
		{ Id = "Feroz", Label = "Feroz" },
		{ Id = "Misterioso", Label = "Misterioso" },
	} :: { OptionEntry },

	-- Cores dos Olhos (aplicadas nos rostos customizados)
	EyeColors = {
		{ Name = "Preto", Color = Color3.fromRGB(26, 26, 32) },
		{ Name = "Azul", Color = Color3.fromRGB(48, 134, 232) },
		{ Name = "Verde", Color = Color3.fromRGB(46, 176, 98) },
		{ Name = "Castanho", Color = Color3.fromRGB(132, 82, 46) },
		{ Name = "Vermelho", Color = Color3.fromRGB(214, 38, 44) },
		{ Name = "Perolado", Color = Color3.fromRGB(224, 218, 240) },
	} :: { ColorOption },

	-- Estilos de Cabelo (índice 1 restaura os acessórios de cabelo do avatar)
	HairStyles = {
		{ Id = "Avatar", Label = "Padrão do Avatar" },
		{ Id = "Espetado", Label = "Curto Espetado" },
		{ Id = "Medio", Label = "Médio Liso" },
		{ Id = "Longo", Label = "Longo" },
		{ Id = "RaboCavalo", Label = "Rabo de Cavalo" },
	} :: { OptionEntry },

	-- Cores de Cabelo (aplicadas nos cabelos procedurais)
	HairColors = {
		{ Name = "Preto", Color = Color3.fromRGB(26, 26, 30) },
		{ Name = "Loiro", Color = Color3.fromRGB(238, 198, 72) },
		{ Name = "Ruivo", Color = Color3.fromRGB(196, 48, 42) },
		{ Name = "Prata", Color = Color3.fromRGB(208, 214, 224) },
		{ Name = "Castanho", Color = Color3.fromRGB(98, 62, 38) },
		{ Name = "Azul Escuro", Color = Color3.fromRGB(34, 52, 108) },
		{ Name = "Rosa", Color = Color3.fromRGB(232, 118, 162) },
		{ Name = "Roxo", Color = Color3.fromRGB(118, 56, 154) },
	} :: { ColorOption },

	-- Cores da Roupa Base (índice 1 preserva Shirt/Pants originais do avatar)
	OutfitColors = {
		{ Name = "Padrão", Color = Color3.fromRGB(255, 255, 255), IsDefault = true },
		{ Name = "Preto", Color = Color3.fromRGB(32, 34, 40) },
		{ Name = "Azul Marinho", Color = Color3.fromRGB(34, 52, 98) },
		{ Name = "Verde Floresta", Color = Color3.fromRGB(48, 92, 58) },
		{ Name = "Vermelho Escuro", Color = Color3.fromRGB(132, 34, 38) },
		{ Name = "Laranja", Color = Color3.fromRGB(224, 108, 36) },
		{ Name = "Branco", Color = Color3.fromRGB(234, 236, 240) },
		{ Name = "Cinza", Color = Color3.fromRGB(118, 124, 134) },
		{ Name = "Vinho", Color = Color3.fromRGB(96, 32, 52) },
	} :: { ColorOption },

	-- Perfil padrão inicial (neutro, preservando aparência base do avatar)
	DefaultProfile = {
		BodyTypeIndex = 3,
		HeightScale = 1.0,
		WidthScale = 1.0,
		DepthScale = 1.0,
		HeadScale = 1.0,
		SkinToneIndex = 1,
		FaceIndex = 1,
		EyeColorIndex = 1,
		HairStyleIndex = 1,
		HairColorIndex = 1,
		TopColorIndex = 1,
		BottomColorIndex = 1,
	} :: CustomizationProfile,
}

return CharacterCustomizationConfig
