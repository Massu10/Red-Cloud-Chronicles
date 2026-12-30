--!strict
-- AnimationRegistry.luau
-- Registro centralizado de animacoes (rbxassetid://) para o Red Cloud Chronicles.
-- Quando um ID estiver vazio (""), os controladores usam automaticamente
-- o fallback procedural. Basta colar um rbxassetid:// publicado do Mixamo ou
-- Animation Editor do Roblox Studio para ativar a animacao real com Animator!

export type AnimationEntry = {
	Id: string,
	Priority: Enum.AnimationPriority,
	Looped: boolean,
	Speed: number,
	FadeTime: number,
}

local AnimationRegistry = {}

AnimationRegistry.Animations = {
	-- Movimentacao Shinobi
	NarutoRun = {
		Id = "", -- Cole aqui rbxassetid://... (corrida com bracos para tras)
		Priority = Enum.AnimationPriority.Movement,
		Looped = true,
		Speed = 1.15,
		FadeTime = 0.12,
	},
	WallRun = {
		Id = "", -- Cole aqui rbxassetid://... (corrida vertical na parede)
		Priority = Enum.AnimationPriority.Action,
		Looped = true,
		Speed = 1.35,
		FadeTime = 0.1,
	},
	ChargeChakra = {
		Id = "", -- Cole aqui rbxassetid://... (postura concentrando chakra)
		Priority = Enum.AnimationPriority.Action,
		Looped = true,
		Speed = 1.0,
		FadeTime = 0.15,
	},
	HandSeals = {
		Id = "", -- Cole aqui rbxassetid://... (sequencia rapida de selos de mao)
		Priority = Enum.AnimationPriority.Action2,
		Looped = false,
		Speed = 1.25,
		FadeTime = 0.06,
	},

	-- Combate Taijutsu & Defesa
	BlockIdle = {
		Id = "", -- Cole aqui rbxassetid://... (postura de defesa/guarda)
		Priority = Enum.AnimationPriority.Action2,
		Looped = true,
		Speed = 1.0,
		FadeTime = 0.08,
	},
	HeavyCharge = {
		Id = "", -- Cole aqui rbxassetid://... (postura carregando ataque pesado)
		Priority = Enum.AnimationPriority.Action2,
		Looped = true,
		Speed = 1.0,
		FadeTime = 0.08,
	},
	Taijutsu1 = {
		Id = "", -- Golpe 1: Jab Direito
		Priority = Enum.AnimationPriority.Action3,
		Looped = false,
		Speed = 1.25,
		FadeTime = 0.05,
	},
	Taijutsu2 = {
		Id = "", -- Golpe 2: Cruzado Esquerdo
		Priority = Enum.AnimationPriority.Action3,
		Looped = false,
		Speed = 1.25,
		FadeTime = 0.05,
	},
	Taijutsu3 = {
		Id = "", -- Golpe 3: Chute Giratorio
		Priority = Enum.AnimationPriority.Action3,
		Looped = false,
		Speed = 1.2,
		FadeTime = 0.06,
	},
	Taijutsu4 = {
		Id = "", -- Golpe 4: Finisher Shinobi
		Priority = Enum.AnimationPriority.Action4,
		Looped = false,
		Speed = 1.15,
		FadeTime = 0.06,
	},
	ShurikenThrow = {
		Id = "", -- Arremesso de Shuriken
		Priority = Enum.AnimationPriority.Action3,
		Looped = false,
		Speed = 1.4,
		FadeTime = 0.05,
	},
} :: { [string]: AnimationEntry }

function AnimationRegistry.HasAsset(key: string): boolean
	local entry = AnimationRegistry.Animations[key]
	return entry ~= nil and entry.Id ~= "" and string.find(entry.Id, "rbxassetid://", 1, true) ~= nil
end

function AnimationRegistry.LoadTrack(animator: Animator, key: string): AnimationTrack?
	local entry = AnimationRegistry.Animations[key]
	if not entry or not AnimationRegistry.HasAsset(key) then
		return nil
	end

	local anim = Instance.new("Animation")
	anim.Name = "RCC_" .. key
	anim.AnimationId = entry.Id

	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	anim:Destroy()

	if not ok or not track then
		return nil
	end

	track.Priority = entry.Priority
	track.Looped = entry.Looped
	return track
end

return AnimationRegistry
