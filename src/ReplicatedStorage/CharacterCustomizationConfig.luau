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

	-- Rostos / Expressões Temáticos Shinobi (índice 1 restaura o rosto padrão do avatar)
	Faces = {
		{ Id = "Avatar", Label = "Padrão do Avatar" },
		{ Id = "Determinado", Label = "Shinobi Determinado" },
		{ Id = "MarcasRaposa", Label = "Marcas da Raposa" },
		{ Id = "MascaraNinja", Label = "Máscara Ninja" },
		{ Id = "OlharUchiha", Label = "Olhar Carmesim" },
		{ Id = "OlharHyuga", Label = "Olhar Perolado" },
		{ Id = "Feroz", Label = "Feroz (Sannin)" },
		{ Id = "Sorridente", Label = "Sorridente (Genin)" },
	} :: { OptionEntry },

	-- Cores dos Olhos (aplicadas nos rostos customizados)
	EyeColors = {
		{ Name = "Preto", Color = Color3.fromRGB(26, 26, 32) },
		{ Name = "Azul", Color = Color3.fromRGB(48, 134, 232) },
		{ Name = "Verde", Color = Color3.fromRGB(46, 176, 98) },
		{ Name = "Castanho", Color = Color3.fromRGB(132, 82, 46) },
		{ Name = "Sharingan", Color = Color3.fromRGB(224, 34, 42) },
		{ Name = "Byakugan", Color = Color3.fromRGB(228, 222, 246) },
	} :: { ColorOption },

	-- Estilos de Cabelo Temáticos Naruto (índice 1 restaura os acessórios de cabelo do avatar)
	HairStyles = {
		{ Id = "Avatar", Label = "Padrão do Avatar" },
		{ Id = "Espetado", Label = "Espetado Folha" },
		{ Id = "EspetadoKakashi", Label = "Espetado Lateral" },
		{ Id = "Medio", Label = "Franja de Clã" },
		{ Id = "Longo", Label = "Juba Sannin" },
		{ Id = "RaboCavalo", Label = "Rabo de Cavalo" },
		{ Id = "CoquesKunoichi", Label = "Coques Kunoichi" },
	} :: { OptionEntry },

	-- Cores de Cabelo (aplicadas nos cabelos procedurais)
	HairColors = {
		{ Name = "Preto Uchiha", Color = Color3.fromRGB(24, 24, 30) },
		{ Name = "Loiro Folha", Color = Color3.fromRGB(242, 202, 68) },
		{ Name = "Ruivo Uzumaki", Color = Color3.fromRGB(198, 46, 42) },
		{ Name = "Prata Hatake", Color = Color3.fromRGB(218, 224, 234) },
		{ Name = "Castanho", Color = Color3.fromRGB(98, 62, 38) },
		{ Name = "Azul Hyūga", Color = Color3.fromRGB(34, 48, 92) },
		{ Name = "Rosa Sakura", Color = Color3.fromRGB(236, 122, 166) },
		{ Name = "Branco Sannin", Color = Color3.fromRGB(238, 240, 246) },
	} :: { ColorOption },

	-- Paleta de Roupas Iniciais Shinobi (índice 1 preserva Shirt/Pants originais do avatar)
	OutfitColors = {
		{ Name = "Padrão", Color = Color3.fromRGB(255, 255, 255), IsDefault = true },
		{ Name = "Preto ANBU", Color = Color3.fromRGB(28, 30, 38) },
		{ Name = "Azul Uchiha", Color = Color3.fromRGB(34, 52, 102) },
		{ Name = "Verde Konoha", Color = Color3.fromRGB(52, 96, 58) },
		{ Name = "Rubro Akatsuki", Color = Color3.fromRGB(148, 32, 38) },
		{ Name = "Laranja Uzumaki", Color = Color3.fromRGB(232, 114, 34) },
		{ Name = "Branco Hokage", Color = Color3.fromRGB(236, 238, 242) },
		{ Name = "Areia Suna", Color = Color3.fromRGB(192, 154, 96) },
		{ Name = "Cinza Névoa", Color = Color3.fromRGB(88, 104, 118) },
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
