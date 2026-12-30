--!strict
-- ShinobiNpcVisuals.luau
-- Camada estética limpa para NPCs R15 nativos do Roblox (Players:CreateHumanoidModelFromDescription):
-- Usa malhas nativas do avatar Roblox (rosto Decal curvo, mãos/pés nativos, cabelo de catálogo tingido)
-- + acessórios shinobi finos e proporcionais (sem caixas quadradas engolindo o corpo!).

local ShinobiNpcVisuals = {}

function ShinobiNpcVisuals.WeldDecor(
	parentPart: BasePart,
	model: Model,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	mat: Enum.Material?,
	shape: Enum.PartType?,
	isWedge: boolean?
): BasePart
	local p: BasePart
	if isWedge then
		p = Instance.new("WedgePart")
	else
		local part = Instance.new("Part")
		if shape then
			part.Shape = shape
		end
		p = part
	end
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CFrame = parentPart.CFrame * localCF
	p.Parent = model

	local w = Instance.new("WeldConstraint")
	w.Part0 = parentPart
	w.Part1 = p
	w.Parent = p
	return p
end

local weldDecor = ShinobiNpcVisuals.WeldDecor

-- Seleciona cor de cabelo por personagem/arquétipo (cabelo base gratuito Pal Hair 63690008 aplicado em etapa separada segura)
function ShinobiNpcVisuals.ResolveHairPreset(spec: any): (string, Color3)
	local archetype = spec.Archetype
	local lowerName = string.lower(spec.DisplayName or spec.Name)
	local isKakashi = string.find(lowerName, "kakashi", 1, true) ~= nil
	local isJiraiya = string.find(lowerName, "jiraiya", 1, true) ~= nil
	local isTenten = string.find(lowerName, "tenten", 1, true) ~= nil
	local isTeuchi = string.find(lowerName, "teuchi", 1, true) ~= nil

	if archetype == "GolemPedra" or archetype == "MonstroBesta" or isTeuchi then
		return "", Color3.fromRGB(36, 34, 40)
	end

	local hairColor = if isKakashi or isJiraiya or archetype == "BossSeisVias" or archetype == "Mestre"
		then Color3.fromRGB(232, 236, 244)
		elseif archetype == "BossKyuubi" then Color3.fromRGB(255, 162, 42)
		elseif isTenten then Color3.fromRGB(82, 52, 36)
		else Color3.fromRGB(32, 30, 38)

	-- Usa apenas IDs starter 100% oficiais gratuitos do Roblox (Pal Hair / Chestnut Bun)
	local hairId = if isTenten then "62724852" else "63690008"
	return hairId, hairColor
end

-- Pinta as partes nativas R15 (mãos cor de pele, pés sandália, mangas/colete) sem empilhar caixas
function ShinobiNpcVisuals.ApplyNativeR15Styling(model: Model, spec: any, hairColor: Color3)
	local archetype = spec.Archetype
	local lowerName = string.lower(spec.DisplayName or spec.Name)
	local isKakashi = string.find(lowerName, "kakashi", 1, true) ~= nil
	local isJiraiya = string.find(lowerName, "jiraiya", 1, true) ~= nil
	local isTenten = string.find(lowerName, "tenten", 1, true) ~= nil
	local isTeuchi = string.find(lowerName, "teuchi", 1, true) ~= nil

	local upperColor = spec.TorsoColor
	local lowerColor = spec.LegColor
	local sleeveColor = spec.TorsoColor
	local sandalColor = Color3.fromRGB(34, 38, 48)

	if isKakashi or archetype == "Batedor" then
		upperColor = Color3.fromRGB(62, 102, 62) -- Colete verde da Folha
		sleeveColor = Color3.fromRGB(38, 46, 66) -- Blusa azul-marinho sob o colete
		lowerColor = Color3.fromRGB(34, 40, 56)
	elseif isTenten then
		upperColor = Color3.fromRGB(184, 52, 58)
		sleeveColor = Color3.fromRGB(238, 232, 224)
		lowerColor = Color3.fromRGB(48, 56, 46)
	elseif isTeuchi then
		upperColor = Color3.fromRGB(238, 234, 224)
		sleeveColor = Color3.fromRGB(238, 234, 224)
		lowerColor = Color3.fromRGB(62, 54, 48)
	elseif isJiraiya then
		upperColor = Color3.fromRGB(174, 46, 48)
		sleeveColor = Color3.fromRGB(108, 114, 84)
		lowerColor = Color3.fromRGB(78, 84, 62)
	elseif archetype == "Cacador" then
		upperColor = Color3.fromRGB(188, 196, 210) -- Peitoral cinza ANBU
		sleeveColor = Color3.fromRGB(34, 38, 50)
		lowerColor = Color3.fromRGB(28, 32, 42)
	elseif archetype == "Viajante" then
		upperColor = spec.TorsoColor
		sleeveColor = Color3.fromRGB(42, 56, 74)
		lowerColor = Color3.fromRGB(34, 38, 48)
	end

	local partColors: { [string]: Color3 } = {
		Head = spec.SkinColor,
		UpperTorso = upperColor,
		LowerTorso = lowerColor,
		LeftUpperArm = sleeveColor,
		RightUpperArm = sleeveColor,
		LeftLowerArm = sleeveColor,
		RightLowerArm = sleeveColor,
		LeftHand = if archetype == "GolemPedra" or archetype == "MonstroBesta" then sleeveColor else spec.SkinColor,
		RightHand = if archetype == "GolemPedra" or archetype == "MonstroBesta" then sleeveColor else spec.SkinColor,
		LeftUpperLeg = lowerColor,
		RightUpperLeg = lowerColor,
		LeftLowerLeg = lowerColor,
		RightLowerLeg = lowerColor,
		LeftFoot = sandalColor,
		RightFoot = sandalColor,
	}

	-- Rosto expressivo estilo anime Naruto (SurfaceGui limpa na frente da cabeça)
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		for _, child in head:GetChildren() do
			if child:IsA("Decal") and string.lower(child.Name) == "face" then
				child.Transparency = 1
			elseif child.Name == "NpcFaceGui" then
				child:Destroy()
			end
		end

		local faceGui = Instance.new("SurfaceGui")
		faceGui.Name = "NpcFaceGui"
		faceGui.Face = Enum.NormalId.Front
		faceGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		faceGui.CanvasSize = Vector2.new(128, 128)
		faceGui.LightInfluence = 0.25
		faceGui.Parent = head

		local eyeColor = if isKakashi then Color3.fromRGB(38, 42, 52)
			elseif archetype == "BossKyuubi" then Color3.fromRGB(235, 42, 32)
			elseif archetype == "BossSeisVias" then Color3.fromRGB(168, 128, 255)
			elseif archetype == "Nukenin" or archetype == "Bandido" then Color3.fromRGB(184, 48, 52)
			else Color3.fromRGB(34, 42, 58)

		-- Olhos anime (esclera + íris + pupila + brilho)
		for _, xPos in { 28, 76 } do
			local eyeBg = Instance.new("Frame")
			eyeBg.Position = UDim2.fromOffset(xPos, 42)
			eyeBg.Size = UDim2.fromOffset(24, 18)
			eyeBg.BackgroundColor3 = Color3.fromRGB(244, 246, 252)
			eyeBg.BorderSizePixel = 0
			eyeBg.Parent = faceGui
			local ec = Instance.new("UICorner")
			ec.CornerRadius = UDim.new(0, 6)
			ec.Parent = eyeBg

			local iris = Instance.new("Frame")
			iris.AnchorPoint = Vector2.new(0.5, 0.5)
			iris.Position = UDim2.fromScale(0.5, 0.52)
			iris.Size = UDim2.fromOffset(12, 13)
			iris.BackgroundColor3 = eyeColor
			iris.BorderSizePixel = 0
			iris.Parent = eyeBg
			local ic = Instance.new("UICorner")
			ic.CornerRadius = UDim.new(1, 0)
			ic.Parent = iris

			local shine = Instance.new("Frame")
			shine.Position = UDim2.fromOffset(2, 2)
			shine.Size = UDim2.fromOffset(4, 4)
			shine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			shine.BorderSizePixel = 0
			shine.Parent = iris
			local sc = Instance.new("UICorner")
			sc.CornerRadius = UDim.new(1, 0)
			sc.Parent = shine

			local brow = Instance.new("Frame")
			brow.Position = UDim2.fromOffset(xPos - 2, 33)
			brow.Size = UDim2.fromOffset(28, 4)
			brow.BackgroundColor3 = hairColor
			brow.BorderSizePixel = 0
			brow.Rotation = if archetype == "Bandido" or archetype == "Nukenin" or spec.IsBoss
				then (if xPos < 50 then 14 else -14)
				else 0
			brow.Parent = faceGui
		end

		if isKakashi or archetype == "Cacador" then
			-- Máscara ninja de tecido escuro cobrindo a metade inferior do rosto
			local mask = Instance.new("Frame")
			mask.Position = UDim2.fromOffset(0, 66)
			mask.Size = UDim2.fromOffset(128, 62)
			mask.BackgroundColor3 = if archetype == "Cacador" and not isKakashi
				then Color3.fromRGB(238, 240, 246)
				else Color3.fromRGB(32, 38, 52)
			mask.BorderSizePixel = 0
			mask.Parent = faceGui
			if archetype == "Cacador" and not isKakashi then
				-- Marcas rubras da máscara ANBU
				for _, mx in { 24, 86 } do
					local mark = Instance.new("Frame")
					mark.Position = UDim2.fromOffset(mx, 14)
					mark.Size = UDim2.fromOffset(18, 6)
					mark.BackgroundColor3 = Color3.fromRGB(204, 42, 52)
					mark.BorderSizePixel = 0
					mark.Parent = mask
				end
			end
		else
			-- Boca / expressão amigável ou séria
			local mouth = Instance.new("Frame")
			mouth.AnchorPoint = Vector2.new(0.5, 0)
			mouth.Position = UDim2.fromOffset(64, 86)
			mouth.Size = UDim2.fromOffset(if isTeuchi or isTenten then 24 else 18, 4)
			mouth.BackgroundColor3 = Color3.fromRGB(96, 52, 46)
			mouth.BorderSizePixel = 0
			mouth.Parent = faceGui
			local mc = Instance.new("UICorner")
			mc.CornerRadius = UDim.new(1, 0)
			mc.Parent = mouth

			if isJiraiya then
				-- Marcas rubras verticais sob os olhos (Sannin)
				for _, jx in { 36, 84 } do
					local streak = Instance.new("Frame")
					streak.Position = UDim2.fromOffset(jx, 62)
					streak.Size = UDim2.fromOffset(6, 26)
					streak.BackgroundColor3 = Color3.fromRGB(196, 44, 48)
					streak.BorderSizePixel = 0
					streak.Parent = faceGui
				end
			end
		end
	end

	for _, desc in model:GetChildren() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			local col = partColors[desc.Name]
			if col then
				desc.Color = col
				desc.Material = Enum.Material.SmoothPlastic
			end
		end
	end

	-- Cabelo anime estilizado por personagem/arquétipo (sem depender de catálogo externo!)
	if head and head:IsA("BasePart") and archetype ~= "GolemPedra" and archetype ~= "MonstroBesta" then
		local s = spec.Scale or 1.0
		if isTeuchi then
			-- Lenço/chapéu de chef do Ichiraku Ramen
			weldDecor(head, model, "ChefBand", Vector3.new(1.30 * s, 0.34 * s, 1.30 * s), CFrame.new(0, 0.42 * s, 0), Color3.fromRGB(244, 240, 232), Enum.Material.Fabric)
			weldDecor(head, model, "ChefTop", Vector3.new(1.18 * s, 0.36 * s, 1.18 * s), CFrame.new(0, 0.64 * s, 0.04 * s), Color3.fromRGB(244, 240, 232), Enum.Material.Fabric, Enum.PartType.Ball)
		elseif isTenten then
			-- Cabelo castanho com os 2 coques laterais característicos (Kunoichi)
			weldDecor(head, model, "HairCap", Vector3.new(1.28 * s, 0.88 * s, 1.28 * s), CFrame.new(0, 0.24 * s, 0.06 * s), hairColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			weldDecor(head, model, "BunLeft", Vector3.new(0.56 * s, 0.56 * s, 0.56 * s), CFrame.new(-0.74 * s, 0.42 * s, 0.06 * s), hairColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			weldDecor(head, model, "BunRight", Vector3.new(0.56 * s, 0.56 * s, 0.56 * s), CFrame.new(0.74 * s, 0.42 * s, 0.06 * s), hairColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		elseif isKakashi then
			-- Cabelo prateado espetado inclinado para o lado (Kakashi)
			weldDecor(head, model, "HairCap", Vector3.new(1.30 * s, 0.86 * s, 1.30 * s), CFrame.new(0, 0.26 * s, 0.06 * s), hairColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			for i = 1, 5 do
				local angleZ = math.rad(-26 + (i - 1) * 9)
				weldDecor(head, model, "KakashiSpike_" .. tostring(i), Vector3.new(0.32 * s, 0.82 * s, 0.34 * s), CFrame.new((-0.26 + i * 0.14) * s, 0.72 * s, (0.18 - i * 0.06) * s) * CFrame.Angles(math.rad(-14), 0, angleZ), hairColor, Enum.Material.SmoothPlastic, nil, true)
			end
		elseif isJiraiya then
			-- Juba branca longa e espetada (Sannin)
			weldDecor(head, model, "HairCap", Vector3.new(1.34 * s, 0.94 * s, 1.34 * s), CFrame.new(0, 0.24 * s, 0.08 * s), hairColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			weldDecor(head, model, "SanninMane", Vector3.new(1.52 * s, 1.95 * s, 0.54 * s), CFrame.new(0, -0.45 * s, 0.68 * s) * CFrame.Angles(math.rad(12), 0, 0), hairColor, Enum.Material.SmoothPlastic, nil, true)
		else
			-- Cabelo shinobi espetado padrão (Sensei, Guardas, Bandidos, Nukenin)
			weldDecor(head, model, "HairCap", Vector3.new(1.28 * s, 0.86 * s, 1.28 * s), CFrame.new(0, 0.24 * s, 0.06 * s), hairColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			weldDecor(head, model, "HairSpikeL", Vector3.new(0.30 * s, 0.58 * s, 0.32 * s), CFrame.new(-0.34 * s, 0.62 * s, 0.06 * s) * CFrame.Angles(0, 0, math.rad(24)), hairColor, Enum.Material.SmoothPlastic, nil, true)
			weldDecor(head, model, "HairSpikeC", Vector3.new(0.32 * s, 0.66 * s, 0.34 * s), CFrame.new(0, 0.68 * s, 0.04 * s) * CFrame.Angles(math.rad(-10), 0, 0), hairColor, Enum.Material.SmoothPlastic, nil, true)
			weldDecor(head, model, "HairSpikeR", Vector3.new(0.30 * s, 0.58 * s, 0.32 * s), CFrame.new(0.34 * s, 0.62 * s, 0.06 * s) * CFrame.Angles(0, 0, math.rad(-24)), hairColor, Enum.Material.SmoothPlastic, nil, true)
		end
	end
end

-- Acessórios shinobi leves e proporcionais (sem caixas opacas cobrindo o corpo!)
function ShinobiNpcVisuals.AttachSlimShinobiAccents(model: Model, head: BasePart, torso: BasePart, spec: any, s: number)
	local archetype = spec.Archetype
	local lowerName = string.lower(spec.DisplayName or spec.Name)
	local isKakashi = string.find(lowerName, "kakashi", 1, true) ~= nil
	local isJiraiya = string.find(lowerName, "jiraiya", 1, true) ~= nil
	local isTenten = string.find(lowerName, "tenten", 1, true) ~= nil
	local isTeuchi = string.find(lowerName, "teuchi", 1, true) ~= nil

	-- Bandana fina na testa (faixa de tecido envolvendo a testa + placa metálica frontal)
	if archetype ~= "BossSeisVias" and archetype ~= "BossKyuubi" and archetype ~= "GolemPedra" and archetype ~= "MonstroBesta" and not isTeuchi then
		local bandCol = if archetype == "Batedor" or isKakashi then Color3.fromRGB(38, 58, 44)
			elseif isJiraiya then Color3.fromRGB(168, 42, 46)
			else Color3.fromRGB(30, 36, 54)
		weldDecor(head, model, "HeadbandStrap", Vector3.new(1.24 * s, 0.22 * s, 1.22 * s), CFrame.new(0, 0.26 * s, 0), bandCol, Enum.Material.Fabric)
		weldDecor(head, model, "HeadbandPlate", Vector3.new(0.62 * s, 0.20 * s, 0.08 * s), CFrame.new(0, 0.26 * s, -0.62 * s), Color3.fromRGB(204, 212, 226), Enum.Material.Metal)
		weldDecor(head, model, "HeadbandTail", Vector3.new(0.14 * s, 0.06 * s, 0.50 * s), CFrame.new(0, 0.14 * s, 0.72 * s) * CFrame.Angles(math.rad(-25), 0, 0), bandCol, Enum.Material.Fabric)
	end

	-- Detalhes táticos leves no colete / faixa shinobi (dá leitura imediata de uniforme ninja no R15)
	if isKakashi or archetype == "Batedor" then
		-- Gola alta + 2 bolsos de pergaminho do colete Jōnin/Chūnin da Folha
		weldDecor(torso, model, "VestCollar", Vector3.new(1.52 * s, 0.34 * s, 1.06 * s), CFrame.new(0, 0.78 * s, 0.04 * s), Color3.fromRGB(54, 92, 54), Enum.Material.Fabric)
		weldDecor(torso, model, "VestPocketL", Vector3.new(0.46 * s, 0.38 * s, 0.14 * s), CFrame.new(-0.46 * s, 0.14 * s, -0.58 * s), Color3.fromRGB(48, 84, 48), Enum.Material.Fabric)
		weldDecor(torso, model, "VestPocketR", Vector3.new(0.46 * s, 0.38 * s, 0.14 * s), CFrame.new(0.46 * s, 0.14 * s, -0.58 * s), Color3.fromRGB(48, 84, 48), Enum.Material.Fabric)
	elseif isTeuchi then
		-- Avental frontal do Ichiraku Ramen
		weldDecor(torso, model, "ChefApron", Vector3.new(1.42 * s, 1.48 * s, 0.12 * s), CFrame.new(0, -0.18 * s, -0.58 * s), Color3.fromRGB(246, 242, 234), Enum.Material.Fabric)
	elseif archetype == "Bandido" or archetype == "Nukenin" or archetype == "Mercenario" then
		-- Faixa diagonal / cinto de kunai
		weldDecor(torso, model, "NinjaSash", Vector3.new(1.88 * s, 0.24 * s, 1.08 * s), CFrame.new(0, -0.58 * s, 0), spec.AccentColor, Enum.Material.Fabric)
	end

	-- Acessório único característico por personagem/arquétipo (leve e limpo)
	if isTenten then
		weldDecor(torso, model, "TentenScroll", Vector3.new(1.7 * s, 0.42 * s, 0.42 * s), CFrame.new(0, 0.05 * s, 0.72 * s) * CFrame.Angles(0, 0, math.rad(35)), Color3.fromRGB(218, 198, 146), Enum.Material.Fabric, Enum.PartType.Cylinder)
	elseif isJiraiya then
		weldDecor(torso, model, "JiraiyaScroll", Vector3.new(2.0 * s, 0.56 * s, 0.56 * s), CFrame.new(0, 0.05 * s, 0.80 * s) * CFrame.Angles(0, 0, math.rad(28)), Color3.fromRGB(218, 198, 142), Enum.Material.Fabric, Enum.PartType.Cylinder)
	elseif archetype == "Viajante" then
		-- Chapéu cônico Kasa leve (alinhado no topo da cabeça)
		weldDecor(head, model, "TravelHatBrim", Vector3.new(0.14 * s, 2.55 * s, 2.55 * s), CFrame.new(0, 0.56 * s, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(214, 182, 118), Enum.Material.Wood, Enum.PartType.Cylinder)
		weldDecor(head, model, "TravelHatMid", Vector3.new(0.22 * s, 1.55 * s, 1.55 * s), CFrame.new(0, 0.72 * s, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(196, 162, 102), Enum.Material.Wood, Enum.PartType.Cylinder)
		weldDecor(head, model, "TravelHatTip", Vector3.new(0.22 * s, 0.72 * s, 0.72 * s), CFrame.new(0, 0.90 * s, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(178, 142, 86), Enum.Material.Wood, Enum.PartType.Cylinder)
	elseif archetype == "Cacador" and not isKakashi then
		-- Espada curta ANBU nas costas
		weldDecor(torso, model, "AnbuBlade", Vector3.new(0.12 * s, 2.3 * s, 0.20 * s), CFrame.new(0.1 * s, 0.1 * s, 0.68 * s) * CFrame.Angles(0, 0, math.rad(32)), Color3.fromRGB(52, 56, 68), Enum.Material.Metal)
	elseif archetype == "BossSeisVias" then
		for i = -2, 2 do
			local angle = math.rad(i * 34)
			local ox = math.sin(angle) * 2.4 * s
			local oy = 0.6 * s + math.cos(angle) * 1.8 * s
			weldDecor(torso, model, "Gudodama_" .. tostring(i + 3), Vector3.new(0.70 * s, 0.70 * s, 0.70 * s), CFrame.new(ox, oy, 1.25 * s), Color3.fromRGB(20, 18, 28), Enum.Material.Neon, Enum.PartType.Ball)
		end
	elseif archetype == "BossKyuubi" then
		for i = -2, 2 do
			local tailYaw = math.rad(i * 22)
			local tailPitch = math.rad(28 + math.abs(i) * 8)
			weldDecor(
				torso,
				model,
				"KyuubiTail_" .. tostring(i + 3),
				Vector3.new(0.40 * s, 0.40 * s, 3.4 * s),
				CFrame.new(i * 0.42 * s, -0.35 * s, 1.8 * s) * CFrame.Angles(tailPitch, tailYaw, 0),
				Color3.fromRGB(255, 134, 38),
				Enum.Material.Neon
			)
		end
	elseif archetype == "GolemPedra" then
		weldDecor(torso, model, "GolemCore", Vector3.new(0.75 * s, 0.75 * s, 0.22 * s), CFrame.new(0, 0.1 * s, -0.58 * s), spec.AccentColor, Enum.Material.Neon, Enum.PartType.Ball)
	elseif archetype == "MonstroBesta" then
		weldDecor(head, model, "BeastEarL", Vector3.new(0.28 * s, 0.66 * s, 0.30 * s), CFrame.new(-0.40 * s, 0.68 * s, 0) * CFrame.Angles(0, 0, math.rad(18)), spec.TorsoColor, Enum.Material.SmoothPlastic, nil, true)
		weldDecor(head, model, "BeastEarR", Vector3.new(0.28 * s, 0.66 * s, 0.30 * s), CFrame.new(0.40 * s, 0.68 * s, 0) * CFrame.Angles(0, 0, math.rad(-18)), spec.TorsoColor, Enum.Material.SmoothPlastic, nil, true)
		weldDecor(torso, model, "BeastTail", Vector3.new(0.36 * s, 0.36 * s, 2.4 * s), CFrame.new(0, -0.5 * s, 1.45 * s) * CFrame.Angles(math.rad(24), 0, 0), spec.TorsoColor, Enum.Material.SmoothPlastic)
	end
end

function ShinobiNpcVisuals.CreateBillboard(head: BasePart, title: string, subtitle: string, accent: Color3, humanoid: Humanoid, isBoss: boolean)
	local isFriendlyNpc = (not isBoss) and humanoid.MaxHealth >= 50000
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyStatus"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(if isBoss then 210 else 156, if isFriendlyNpc then 34 elseif isBoss then 58 else 46)
	gui.StudsOffset = Vector3.new(0, if isBoss then 3.2 else 2.25, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = if isBoss then 90 else 40
	gui.Parent = head

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 14, 22)
	bg.BackgroundTransparency = 0.16
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 7)
	bc.Parent = bg
	local bs = Instance.new("UIStroke")
	bs.Color = accent
	bs.Thickness = if isBoss then 1.5 else 1.1
	bs.Transparency = 0.35
	bs.Parent = bg

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Position = UDim2.fromOffset(6, 3)
	nameLbl.Size = UDim2.new(1, -12, 0, 17)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBlack
	nameLbl.Text = title
	nameLbl.TextSize = if isBoss then 12 else 11
	nameLbl.TextColor3 = accent
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Parent = bg

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(6, 20)
	subLbl.Size = UDim2.new(1, -12, 0, 13)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamMedium
	subLbl.Text = subtitle
	subLbl.TextSize = 9
	subLbl.TextColor3 = Color3.fromRGB(210, 216, 230)
	subLbl.Parent = bg

	if isFriendlyNpc then
		return
	end

	local track = Instance.new("Frame")
	track.Position = UDim2.new(0, 8, 0, 36)
	track.Size = UDim2.new(1, -16, 0, 14)
	track.BackgroundColor3 = Color3.fromRGB(32, 32, 44)
	track.BorderSizePixel = 0
	track.Parent = bg
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0, 4)
	tc.Parent = track

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = if isBoss then accent else Color3.fromRGB(64, 214, 128)
	fill.BorderSizePixel = 0
	fill.Parent = track
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0, 4)
	fc.Parent = fill

	local hpLbl = Instance.new("TextLabel")
	hpLbl.Size = UDim2.fromScale(1, 1)
	hpLbl.BackgroundTransparency = 1
	hpLbl.Font = Enum.Font.GothamBold
	hpLbl.TextSize = 9
	hpLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	hpLbl.TextStrokeTransparency = 0.35
	hpLbl.ZIndex = 2
	hpLbl.Parent = track

	local function refreshHp()
		local maxHp = math.max(1, humanoid.MaxHealth)
		local curHp = math.clamp(humanoid.Health, 0, maxHp)
		local r = curHp / maxHp
		fill.Size = UDim2.fromScale(r, 1)
		if not isBoss then
			fill.BackgroundColor3 = if r > 0.5
				then Color3.fromRGB(64, 214, 128)
				elseif r > 0.25 then Color3.fromRGB(246, 178, 52)
				else Color3.fromRGB(235, 74, 86)
		end
		hpLbl.Text = string.format("%d / %d", math.ceil(curHp), math.ceil(maxHp))
	end
	refreshHp()
	humanoid.HealthChanged:Connect(refreshHp)
end

return ShinobiNpcVisuals
