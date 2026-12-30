-- MovementConfig.luau
-- Configurações centralizadas da movimentação shinobi, Chakra e Stamina do NaruGame.
-- Ajuste estes valores para balancear a sensação de movimento e custos sem editar lógica.

local MovementConfig = {
	-- Velocidades (studs por segundo) & Corrida Progressiva Automática
	WalkSpeed = 18,
	SprintSpeed = 36, -- Velocidade final sem Chakra nos pés
	ChakraSprintSpeed = 46, -- Velocidade final MAIOR quando F está ligado e chakra > 0
	ProgressiveSprintDelay = 0.70, -- Tempo andando antes de começar a acelerar
	ProgressiveSprintRampTime = 1.85, -- Tempo acelerando de WalkSpeed até a velocidade máxima
	ProgressiveSprintPoseThreshold = 0.65, -- A partir de 65% da rampa ativa postura Naruto Run
	ChargeChakraWalkSpeed = 0, -- Reduz a velocidade enquanto concentra chakra (C)

	-- Pulo Aprimorado com Barra de Carga (Espaço) & Bônus com Chakra (F)
	JumpPower = 76, -- Pulo rápido sem Chakra (mais alto)
	ChakraJumpPower = 98, -- Pulo rápido com Chakra F ativo
	JumpChargeHoldThreshold = 0.16, -- Segurar Espaço >= 0.16s no chão inicia barra de carga
	JumpChargeMaxTime = 0.95, -- Tempo até 100% da barra
	JumpChargeMaxPower = 126, -- Pulo máximo carregado sem Chakra
	ChakraJumpChargeMaxPower = 154, -- Pulo máximo carregado COM Chakra F ativo
	ChakraJumpCost = 4, -- Custo leve de chakra no pulo com F
	NinjaJumpPower = 106, -- Impulso vertical ao pular correndo
	NinjaJumpHoldTime = 0.14, -- Segurar Espaço por este tempo aplica impulso extra
	NinjaJumpHoldUpBoost = 26, -- Bônus vertical ao segurar Espaço no início do pulo
	NinjaJumpForwardBoost = 16, -- Bônus horizontal para frente no Salto Ninja
	NinjaJumpChakraCost = 6, -- Chakra consumido no Salto Ninja

	-- Queda mais lenta (hang-time shinobi)
	FallGravityScale = 0.44, -- Reduz a gravidade efetiva na queda para ~44%
	MaxFallSpeed = 56, -- Velocidade terminal suave na queda

	-- Pulo Duplo (consome Stamina)
	DoubleJumpStaminaCost = 14,
	DoubleJumpUpSpeed = 98,
	DoubleJumpForwardBoost = 15,
	DoubleJumpMinAirTime = 0.14, -- Evita disparar no mesmo frame do primeiro pulo

	-- Aterrissagem suave (poeira ao cair de alturas maiores)
	MinFallDustHeight = 7,
	MaxFallDustHeight = 35,

	-- Sistema de Stamina
	MaxStamina = 100,
	StaminaDrainPerSecond = 12, -- Consumo moderado na corrida progressiva automática
	StaminaRegenPerSecond = 20, -- Recuperação após delay
	StaminaRegenDelay = 0.9, -- Segundos sem correr/dash antes de regenerar
	MinStaminaToSprint = 15, -- Mínimo necessário para sair da exaustão

	-- Sistema de Chakra
	MaxChakra = 100,
	ChakraRegenPerSecond = 4, -- Regeneração passiva lenta
	ChakraRegenDelay = 1.5, -- Delay após gastar chakra antes de regenerar passivamente
	ChakraChargeRate = 32, -- Regeneração rápida ao segurar C (ChargeChakra)
	ChakraChargeStartDelay = 0.12, -- Pequeno intervalo ao começar a concentrar
	DefaultChakraControlActive = true, -- Controle de chakra nos pés (tecla F)
	ChakraControlPassiveDrainPerSecond = 1.0, -- Dreno passivo reduzido pela metade com F ligado fora de WallRun/WaterWalk
	LowChakraWarningThreshold = 0.20, -- Alerta visual de Chakra baixo (20%)

	-- Dash / Shunshin (Q) — consome apenas Stamina
	DashSpeed = 122,
	DashDuration = 0.28,
	DashCooldown = 1.25,
	DashStaminaCost = 18,
	DashChakraCost = 0,
	DashMaxHorizontalForce = 90000,
	DashMaxVerticalForce = 28000,

	-- Opcionais de movimentação shinobi
	AirDashMaxPerAir = 1, -- Q no ar como Shunshin Aéreo (1 por salto, resetado ao tocar chão/parede/água)

	-- Slide / Deslize (LeftControl)
	SlideSpeed = 48,
	SlideDuration = 0.42,
	SlideCooldown = 0.9,
	SlideStaminaCost = 10,

	-- Ninja Roll na aterrissagem
	NinjaRollMinFallHeight = 14,
	NinjaRollDuration = 0.30,
	NinjaRollForwardBoost = 24,

	-- Super Salto Carregado (C + Espaço)
	SuperJumpChakraCost = 14,
	SuperJumpUpSpeed = 142,
	SuperJumpForwardBoost = 22,

	-- Escalada em Paredes e Árvores (WallRun) & Wall Jump (consumo de Chakra reduzido pela metade)
	WallCheckDistance = 3.2,
	WallNormalMaxAbsY = 0.35, -- Apenas superfícies verticais (|normal.Y| < 0.35)
	WallRunUpSpeed = 24,
	WallRunSprintUpSpeed = 32,
	WallRunStrafeSpeed = 16,
	WallRunStickSpeed = 6, -- Puxa levemente para manter os pés firmes na superfície
	WallRunDesiredOffset = 2.6, -- Distância ideal do centro (HRP) até a parede
	WallRunMaxForce = 90000,
	WallRunAlignMaxTorque = 100000,
	WallRunAlignResponsiveness = 38,
	WallRunChakraDrainPerSecond = 5,
	WallRunReenterCooldown = 0.22, -- Evita grudar instantaneamente na mesma parede após Wall Jump

	WallJumpOutSpeed = 40, -- Impulso para longe da parede
	WallJumpUpSpeed = 74, -- Impulso vertical do Wall Jump
	WallJumpForwardBlend = 10, -- Influência horizontal extra da direção de movimento
	WallJumpChakraCost = 2.5,
	WallJumpStaminaCost = 8,

	-- Subir Beiradas (LedgeVault)
	LedgeChestOffsetY = 0.2, -- Altura do raycast do peito em relação ao HRP
	LedgeHeadOffsetY = 3.0, -- Altura do raycast acima da cabeça em relação ao HRP
	LedgeCheckDistance = 3.2,
	LedgeVaultUpSpeed = 34,
	LedgeVaultForwardSpeed = 20,
	LedgeVaultDuration = 0.24,
	LedgeVaultCooldown = 0.35,
	LedgeMinTopNormalY = 0.65, -- Normal mínima da superfície do topo para considerar caminhável

	-- Andar / Correr sobre a Água (WaterWalk / Suimen Hokou)
	WaterPartNamePrefix = "Agua",
	WaterAttributeName = "IsWater",
	WaterCollectionTag = "WaterSurface",
	WaterRaycastDepth = 6.5,
	WaterSupportSize = Vector3.new(10, 1, 10),
	WaterWalkChakraDrainPerSecond = 2.5,
	WaterSprintChakraDrainPerSecond = 4.5,
	WaterLiftMaxDepth = 4.5, -- Eleva suavemente caso ative o controle já dentro d'água rasa
	WaterRippleInterval = 0.26,
	WaterRippleIdleInterval = 0.78,

	-- Câmera, FOV, Camera Shake e Inclinação do Torso
	DefaultFOV = 70,
	SprintFOV = 84,
	DashFOV = 92,
	WallRunFOV = 78,
	FOVTweenTime = 0.22,
	DashFOVTweenTime = 0.1,

	CameraPresets = {
		{ Name = "1ª PESSOA", Zoom = 0.5, FirstPerson = true },
		{ Name = "3ªP (1/4)", Zoom = 10, FirstPerson = false },
		{ Name = "3ªP (2/4)", Zoom = 16, FirstPerson = false },
		{ Name = "3ªP (3/4)", Zoom = 24, FirstPerson = false },
		{ Name = "3ªP (4/4)", Zoom = 34, FirstPerson = false },
	},
	DefaultCameraPresetIndex = 3, -- Inicia em 3ªP (2/4) = 16 studs

	DashCameraShakeIntensity = 0.24,
	WallJumpCameraShakeIntensity = 0.16,
	LandingCameraShakeIntensity = 0.2,

	MaxSprintPitchAngle = 11, -- Graus de inclinação para frente ao correr
	MaxStrafeRollAngle = 7, -- Graus de inclinação lateral ao virar/correr de lado
	WallRunPitchAngle = 12, -- Inclinação extra durante WallRun
	TiltLerpSpeed = 10,

	-- Teclas padrão (corrida agora é progressiva automática no WASD, sem Shift)
	Keybinds = {
		Dash = Enum.KeyCode.Q,
		Slide = Enum.KeyCode.LeftControl,
		ChargeChakra = Enum.KeyCode.C,
		ToggleChakraControl = Enum.KeyCode.F,
		ToggleCameraPreset = Enum.KeyCode.V,
	},

	-- Contrato de rede e validação do servidor
	RemotesFolderName = "Remotes",
	MovementActionRemoteName = "MovementAction",
	MovementVFXRemoteName = "MovementVFX",
	ServerDashCooldownTolerance = 0.15, -- Tolerância de latência para cooldown do Dash
	ServerOriginTolerance = 45, -- Distância máxima aceita entre posição reportada e servidor
	ServerActionRateLimits = {
		DashEnd = 0.15,
		WallJump = 0.18,
		NinjaJump = 0.22,
		DoubleJump = 0.16,
		Land = 0.18,
		ChargeChakra = 0.08,
		WaterRipple = 0.18,
		ChakraControl = 0.12,
	},
}

return MovementConfig
