--!strict
-- ProfileSchema.luau
-- Contrato de domínio e schema JSON (estilo documento) do perfil do jogador no NaruGame.
-- Contém tipos exportados, defaults profundos, migrações versionadas e sanitização estrita.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterCustomizationConfig = require(ReplicatedStorage:WaitForChild("CharacterCustomizationConfig"))

export type Meta = {
	SchemaVersion: number,
	CreatedAt: number,
	UpdatedAt: number,
	TotalPlayTime: number,
}

export type Progression = {
	Level: number,
	XP: number,
	Ryo: number,
	Rank: string,
	Clan: string,
	Element: string,
	MaxLevel: number,
	ShinobiRank: string,
	StarterClass: string,
	StatPoints: number,
	UnlockedElements: { string },
}

export type NinjaStats = {
	Ninjutsu: number,
	Taijutsu: number,
	Chakra: number,
	Agilidade: number,
	Vitalidade: number,
}

export type RPG = {
	Stats: NinjaStats,
	Mastery: { [string]: number },
	PityCounters: { [string]: number },
	Titles: { string },
	EquippedTitle: string,
	EquippedTrunfo: string,
	UnlockedTrunfos: { string },
	LineageStage: number,
	ActiveGenetic: string,
	ChuninUnlocked: boolean,
	JoninUnlocked: boolean,
	AnbuUnlocked: boolean,
	Tier4Unlocked: boolean,
	EquipUpgrades: { [string]: number },
	BossItems: { [string]: number },
	EquippedBijuu: string,
	UnlockedBijuus: { string },
	ActiveQuests: { [string]: number },
	MissionProgress: { [string]: number },
	CompletedMissions: { string },
}

export type InventoryData = {
	OwnedEquipables: { [string]: boolean },
	Equipped: { [string]: string },
	Consumables: { [string]: number },
}

export type Customization = CharacterCustomizationConfig.CustomizationProfile

export type Combat = {
	UnlockedJutsus: { string },
	EquippedJutsus: { string },
	DummiesDefeated: number,
}

export type PlayerProfile = {
	Meta: Meta,
	Progression: Progression,
	Customization: Customization,
	Combat: Combat,
	RPG: RPG,
	Inventory: InventoryData,
}

local CURRENT_VERSION = 3

local DEFAULT_LEVEL = 1
local DEFAULT_XP = 0
local DEFAULT_RYO = 100
local DEFAULT_RANK = "Estudante"
local DEFAULT_CLAN = "Sem Clã"
local DEFAULT_ELEMENT = "Nenhum"
local MAX_LEVEL = 300
local DEFAULT_STARTER_CLASS = "Nenhuma"

local MAX_STRING_LENGTH = 64
local MAX_JUTSU_LIST_SIZE = 128
local MAX_EQUIPPED_JUTSUS = 12
local MAX_SAFE_INTEGER = 1_000_000_000

local ProfileSchema = {}

ProfileSchema.CURRENT_VERSION = CURRENT_VERSION
ProfileSchema.MAX_LEVEL = MAX_LEVEL

--------------------------------------------------------------------------------
-- Utilitários puros de validação e cópia profunda
--------------------------------------------------------------------------------

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeNonNegativeInt(raw: any, fallback: number, minVal: number): number
	if not isFiniteNumber(raw) then
		return fallback
	end
	local floored = math.floor(raw :: number)
	return math.clamp(floored, minVal, MAX_SAFE_INTEGER)
end

local function sanitizeNonNegativeNumber(raw: any, fallback: number): number
	if not isFiniteNumber(raw) then
		return fallback
	end
	return math.clamp(raw :: number, 0, MAX_SAFE_INTEGER)
end

local function sanitizeString(raw: any, fallback: string, maxLen: number?): string
	if typeof(raw) ~= "string" then
		return fallback
	end
	local limit = maxLen or MAX_STRING_LENGTH
	local text = raw :: string
	if #text == 0 or #text > limit then
		return fallback
	end
	return text
end

local function sanitizeStringArray(raw: any, maxItems: number): { string }
	local result: { string } = {}
	if typeof(raw) ~= "table" then
		return result
	end

	local seen: { [string]: boolean } = {}
	local count = 0
	for _, value in raw do
		if count >= maxItems then
			break
		end
		if typeof(value) == "string" then
			local str = value :: string
			if #str > 0 and #str <= MAX_STRING_LENGTH and not seen[str] then
				seen[str] = true
				count += 1
				table.insert(result, str)
			end
		end
	end

	return result
end

local function sanitizeScale(rawValue: any, limit: CharacterCustomizationConfig.ScaleLimit, fallback: number): number
	local base = if isFiniteNumber(rawValue) then rawValue :: number else fallback
	local clamped = math.clamp(base, limit.Min, limit.Max)
	return math.round(clamped * 100) / 100
end

local function sanitizeIndex(rawValue: any, maxCount: number, fallback: number): number
	local count = math.max(1, maxCount)
	local base = if isFiniteNumber(rawValue) then rawValue :: number else fallback
	return math.clamp(math.floor(base + 0.5), 1, count)
end

local function deepCopyInternal(value: any, visited: { [any]: any }): any
	if typeof(value) ~= "table" then
		return value
	end
	local cached = visited[value]
	if cached ~= nil then
		return cached
	end
	local copy: { [any]: any } = {}
	visited[value] = copy
	for k, v in value do
		local copiedKey = deepCopyInternal(k, visited)
		local copiedVal = deepCopyInternal(v, visited)
		copy[copiedKey] = copiedVal
	end
	return copy
end

--------------------------------------------------------------------------------
-- Curvas de progressão e classificação shinobi
--------------------------------------------------------------------------------

function ProfileSchema.GetXpForNextLevel(level: number): number
	local safeLevel = if isFiniteNumber(level) then math.max(1, math.floor(level)) else 1
	return 100 + (safeLevel - 1) * 75
end

function ProfileSchema.GetRankForLevel(level: number): string
	local safeLevel = if isFiniteNumber(level) then math.max(1, math.floor(level)) else 1
	if safeLevel >= 250 then
		return "Kage"
	elseif safeLevel >= 180 then
		return "ANBU / Sannin"
	elseif safeLevel >= 130 then
		return "Jonin"
	elseif safeLevel >= 60 then
		return "Chunin"
	elseif safeLevel >= 5 then
		return "Genin"
	end
	return "Estudante"
end

--------------------------------------------------------------------------------
-- Construção, cópia e sanitização do documento do jogador
--------------------------------------------------------------------------------

function ProfileSchema.SanitizeCustomization(raw: any): Customization
	local defaults = CharacterCustomizationConfig.DefaultProfile
	local limits = CharacterCustomizationConfig.ScaleLimits
	local src = if typeof(raw) == "table" then raw :: { [any]: any } else nil

	local function pick(key: string): any
		if src then
			return src[key]
		end
		return nil
	end

	return {
		BodyTypeIndex = sanitizeIndex(pick("BodyTypeIndex"), #CharacterCustomizationConfig.BodyTypes, defaults.BodyTypeIndex),
		HeightScale = sanitizeScale(pick("HeightScale"), limits.HeightScale, defaults.HeightScale),
		WidthScale = sanitizeScale(pick("WidthScale"), limits.WidthScale, defaults.WidthScale),
		DepthScale = sanitizeScale(pick("DepthScale"), limits.DepthScale, defaults.DepthScale),
		HeadScale = sanitizeScale(pick("HeadScale"), limits.HeadScale, defaults.HeadScale),
		SkinToneIndex = sanitizeIndex(pick("SkinToneIndex"), #CharacterCustomizationConfig.SkinTones, defaults.SkinToneIndex),
		FaceIndex = sanitizeIndex(pick("FaceIndex"), #CharacterCustomizationConfig.Faces, defaults.FaceIndex),
		EyeColorIndex = sanitizeIndex(pick("EyeColorIndex"), #CharacterCustomizationConfig.EyeColors, defaults.EyeColorIndex),
		HairStyleIndex = sanitizeIndex(pick("HairStyleIndex"), #CharacterCustomizationConfig.HairStyles, defaults.HairStyleIndex),
		HairColorIndex = sanitizeIndex(pick("HairColorIndex"), #CharacterCustomizationConfig.HairColors, defaults.HairColorIndex),
		TopColorIndex = sanitizeIndex(pick("TopColorIndex"), #CharacterCustomizationConfig.OutfitColors, defaults.TopColorIndex),
		BottomColorIndex = sanitizeIndex(pick("BottomColorIndex"), #CharacterCustomizationConfig.OutfitColors, defaults.BottomColorIndex),
	}
end

function ProfileSchema.CreateDefaultProfile(): PlayerProfile
	local now = os.time()
	return {
		Meta = {
			SchemaVersion = CURRENT_VERSION,
			CreatedAt = now,
			UpdatedAt = now,
			TotalPlayTime = 0,
		},
		Progression = {
			Level = DEFAULT_LEVEL,
			XP = DEFAULT_XP,
			Ryo = DEFAULT_RYO,
			Rank = DEFAULT_RANK,
			Clan = DEFAULT_CLAN,
			Element = DEFAULT_ELEMENT,
			MaxLevel = MAX_LEVEL,
			ShinobiRank = DEFAULT_RANK,
			StarterClass = DEFAULT_STARTER_CLASS,
			StatPoints = 5,
			UnlockedElements = {},
		},
		Customization = ProfileSchema.SanitizeCustomization(CharacterCustomizationConfig.DefaultProfile),
		Combat = {
			UnlockedJutsus = {},
			EquippedJutsus = {},
			DummiesDefeated = 0,
		},
		RPG = {
			Stats = {
				Ninjutsu = 5,
				Taijutsu = 5,
				Chakra = 5,
				Agilidade = 5,
				Vitalidade = 5,
			},
			Mastery = {},
			PityCounters = {},
			Titles = {},
			EquippedTitle = "Nenhum",
			EquippedTrunfo = "Nenhum",
			UnlockedTrunfos = {},
			LineageStage = 0,
			ActiveGenetic = "None",
			ChuninUnlocked = false,
			JoninUnlocked = false,
			AnbuUnlocked = false,
			Tier4Unlocked = false,
			EquipUpgrades = {},
			BossItems = {},
			EquippedBijuu = "Nenhuma",
			UnlockedBijuus = {},
			ActiveQuests = {},
			MissionProgress = {},
			CompletedMissions = {},
		},
		Inventory = {
			OwnedEquipables = {},
			Equipped = {
				Weapon = "EstiloFolha",
				Throwable = "ShurikenPadrao",
			},
			Consumables = {},
		},
	}
end

function ProfileSchema.CloneProfile(profile: PlayerProfile): PlayerProfile
	return deepCopyInternal(profile, {}) :: PlayerProfile
end

--------------------------------------------------------------------------------
-- Pipeline de migrações versionadas
--------------------------------------------------------------------------------

type MigrationFn = (doc: { [any]: any }) -> ()

local MIGRATIONS: { [number]: MigrationFn } = {
	-- Migração v0 (formato ausente/legado) -> v1 (documento estruturado atual)
	[0] = function(doc: { [any]: any })
		if typeof(doc.Meta) ~= "table" then
			doc.Meta = {}
		end
		if typeof(doc.Progression) ~= "table" then
			doc.Progression = {}
		end
		if typeof(doc.Customization) ~= "table" then
			doc.Customization = {}
		end
		if typeof(doc.Combat) ~= "table" then
			doc.Combat = {}
		end

		local progression = doc.Progression :: { [any]: any }
		if progression.Level == nil and doc.Level ~= nil then
			progression.Level = doc.Level
		end
		if progression.XP == nil and doc.XP ~= nil then
			progression.XP = doc.XP
		end
		if progression.Ryo == nil and doc.Ryo ~= nil then
			progression.Ryo = doc.Ryo
		end
		if progression.Clan == nil and doc.Clan ~= nil then
			progression.Clan = doc.Clan
		end
		if progression.Element == nil and doc.Element ~= nil then
			progression.Element = doc.Element
		end

		local meta = doc.Meta :: { [any]: any }
		meta.SchemaVersion = 1
	end,
	[1] = function(doc: { [any]: any })
		local progression = if typeof(doc.Progression) == "table" then doc.Progression :: { [any]: any } else {}
		doc.Progression = progression
		progression.MaxLevel = MAX_LEVEL
		progression.ShinobiRank = ProfileSchema.GetRankForLevel(
			if isFiniteNumber(progression.Level) then progression.Level :: number else 1
		)
		progression.StarterClass = DEFAULT_STARTER_CLASS
		progression.StatPoints = 5
		progression.UnlockedElements = {}

		doc.RPG = {
			Stats = {
				Ninjutsu = 5,
				Taijutsu = 5,
				Chakra = 5,
				Agilidade = 5,
				Vitalidade = 5,
			},
			Mastery = {},
			PityCounters = {},
			Titles = {},
			EquippedTrunfo = "Nenhum",
			MissionProgress = {},
			CompletedMissions = {},
		}
		doc.Inventory = {
			OwnedEquipables = {},
			Equipped = {
				Weapon = "EstiloFolha",
				Throwable = "ShurikenPadrao",
			},
			Consumables = {},
		}

		local meta = if typeof(doc.Meta) == "table" then doc.Meta :: { [any]: any } else {}
		doc.Meta = meta
		meta.SchemaVersion = 2
	end,
	[2] = function(doc: { [any]: any })
		local rpg = if typeof(doc.RPG) == "table" then doc.RPG :: { [any]: any } else {}
		doc.RPG = rpg
		rpg.EquippedTitle = rpg.EquippedTitle or "Nenhum"
		rpg.UnlockedTrunfos = rpg.UnlockedTrunfos or {}
		rpg.LineageStage = rpg.LineageStage or 0
		rpg.ActiveGenetic = rpg.ActiveGenetic or "None"
		rpg.ChuninUnlocked = rpg.ChuninUnlocked == true
		rpg.JoninUnlocked = rpg.JoninUnlocked == true
		rpg.AnbuUnlocked = rpg.AnbuUnlocked == true
		rpg.Tier4Unlocked = rpg.Tier4Unlocked == true
		rpg.EquipUpgrades = rpg.EquipUpgrades or {}
		rpg.BossItems = rpg.BossItems or {}
		rpg.EquippedBijuu = rpg.EquippedBijuu or "Nenhuma"
		rpg.UnlockedBijuus = rpg.UnlockedBijuus or {}

		local meta = if typeof(doc.Meta) == "table" then doc.Meta :: { [any]: any } else {}
		doc.Meta = meta
		meta.SchemaVersion = 3
	end,
}

function ProfileSchema.MigrateAndSanitize(rawData: any): PlayerProfile
	local now = os.time()
	if typeof(rawData) ~= "table" then
		return ProfileSchema.CreateDefaultProfile()
	end

	-- Trabalha sobre cópia profunda para nunca mutar a tabela original recebida
	local working = deepCopyInternal(rawData, {}) :: { [any]: any }
	local rawMeta = if typeof(working.Meta) == "table" then working.Meta :: { [any]: any } else nil
	local rawVersion = if rawMeta then rawMeta.SchemaVersion else working.SchemaVersion
	local version = if isFiniteNumber(rawVersion) then math.max(0, math.floor(rawVersion :: number)) else 0

	while version < CURRENT_VERSION do
		local migrateFn = MIGRATIONS[version]
		if migrateFn then
			migrateFn(working)
		end
		version += 1
	end

	local metaSrc = if typeof(working.Meta) == "table" then working.Meta :: { [any]: any } else {}
	local progSrc = if typeof(working.Progression) == "table" then working.Progression :: { [any]: any } else {}
	local combatSrc = if typeof(working.Combat) == "table" then working.Combat :: { [any]: any } else {}
	local rpgSrc = if typeof(working.RPG) == "table" then working.RPG :: { [any]: any } else {}
	local statsSrc = if typeof(rpgSrc.Stats) == "table" then rpgSrc.Stats :: { [any]: any } else {}
	local invSrc = if typeof(working.Inventory) == "table" then working.Inventory :: { [any]: any } else {}

	local level = sanitizeNonNegativeInt(progSrc.Level, DEFAULT_LEVEL, 1)
	level = math.min(level, MAX_LEVEL)
	local finalVersion = if version > CURRENT_VERSION then version else CURRENT_VERSION
	local rank = ProfileSchema.GetRankForLevel(level)

	local function sanitizeStat(key: string): number
		return sanitizeNonNegativeInt(statsSrc[key], 5, 0)
	end

	local mastery: { [string]: number } = {}
	if typeof(rpgSrc.Mastery) == "table" then
		for key, value in rpgSrc.Mastery do
			if typeof(key) == "string" and isFiniteNumber(value) then
				mastery[key] = sanitizeNonNegativeInt(value, 0, 0)
			end
		end
	end

	local pity: { [string]: number } = {}
	if typeof(rpgSrc.PityCounters) == "table" then
		for key, value in rpgSrc.PityCounters do
			if typeof(key) == "string" and isFiniteNumber(value) then
				pity[key] = sanitizeNonNegativeInt(value, 0, 0)
			end
		end
	end

	local activeQuests: { [string]: number } = {}
	if typeof(rpgSrc.ActiveQuests) == "table" then
		for key, value in rpgSrc.ActiveQuests do
			if typeof(key) == "string" and isFiniteNumber(value) then
				activeQuests[key] = sanitizeNonNegativeInt(value, 0, 0)
			end
		end
	end

	local missionProgress: { [string]: number } = {}
	if typeof(rpgSrc.MissionProgress) == "table" then
		for key, value in rpgSrc.MissionProgress do
			if typeof(key) == "string" and isFiniteNumber(value) then
				missionProgress[key] = sanitizeNonNegativeInt(value, 0, 0)
			end
		end
	end

	local ownedEquipables: { [string]: boolean } = {}
	if typeof(invSrc.OwnedEquipables) == "table" then
		for key, value in invSrc.OwnedEquipables do
			if typeof(key) == "string" and value == true then
				ownedEquipables[key] = true
			end
		end
	end

	local equipped: { [string]: string } = {
		Weapon = "EstiloFolha",
		Throwable = "ShurikenPadrao",
	}
	if typeof(invSrc.Equipped) == "table" then
		for key, value in invSrc.Equipped do
			if typeof(key) == "string" and typeof(value) == "string" and value ~= "" then
				equipped[key] = value
			end
		end
	end

	local consumables: { [string]: number } = {}
	if typeof(invSrc.Consumables) == "table" then
		for key, value in invSrc.Consumables do
			if typeof(key) == "string" and isFiniteNumber(value) then
				consumables[key] = sanitizeNonNegativeInt(value, 0, 0)
			end
		end
	end

	local equipUpgrades: { [string]: number } = {}
	if typeof(rpgSrc.EquipUpgrades) == "table" then
		for key, value in rpgSrc.EquipUpgrades do
			if typeof(key) == "string" and isFiniteNumber(value) then
				equipUpgrades[key] = math.clamp(sanitizeNonNegativeInt(value, 0, 0), 0, 10)
			end
		end
	end

	local bossItems: { [string]: number } = {}
	if typeof(rpgSrc.BossItems) == "table" then
		for key, value in rpgSrc.BossItems do
			if typeof(key) == "string" and isFiniteNumber(value) then
				bossItems[key] = sanitizeNonNegativeInt(value, 0, 0)
			end
		end
	end

	local sanitized: PlayerProfile = {
		Meta = {
			SchemaVersion = finalVersion,
			CreatedAt = sanitizeNonNegativeInt(metaSrc.CreatedAt, now, 0),
			UpdatedAt = sanitizeNonNegativeInt(metaSrc.UpdatedAt, now, 0),
			TotalPlayTime = sanitizeNonNegativeNumber(metaSrc.TotalPlayTime, 0),
		},
		Progression = {
			Level = level,
			XP = sanitizeNonNegativeInt(progSrc.XP, DEFAULT_XP, 0),
			Ryo = sanitizeNonNegativeInt(progSrc.Ryo, DEFAULT_RYO, 0),
			Rank = rank,
			Clan = sanitizeString(progSrc.Clan, DEFAULT_CLAN),
			Element = sanitizeString(progSrc.Element, DEFAULT_ELEMENT),
			MaxLevel = MAX_LEVEL,
			ShinobiRank = rank,
			StarterClass = sanitizeString(progSrc.StarterClass, DEFAULT_STARTER_CLASS),
			StatPoints = sanitizeNonNegativeInt(progSrc.StatPoints, 5, 0),
			UnlockedElements = sanitizeStringArray(progSrc.UnlockedElements, 16),
		},
		Customization = ProfileSchema.SanitizeCustomization(working.Customization),
		Combat = {
			UnlockedJutsus = sanitizeStringArray(combatSrc.UnlockedJutsus, MAX_JUTSU_LIST_SIZE),
			EquippedJutsus = sanitizeStringArray(combatSrc.EquippedJutsus, MAX_EQUIPPED_JUTSUS),
			DummiesDefeated = sanitizeNonNegativeInt(combatSrc.DummiesDefeated, 0, 0),
		},
		RPG = {
			Stats = {
				Ninjutsu = sanitizeStat("Ninjutsu"),
				Taijutsu = sanitizeStat("Taijutsu"),
				Chakra = sanitizeStat("Chakra"),
				Agilidade = sanitizeStat("Agilidade"),
				Vitalidade = sanitizeStat("Vitalidade"),
			},
			Mastery = mastery,
			PityCounters = pity,
			Titles = sanitizeStringArray(rpgSrc.Titles, 64),
			EquippedTitle = sanitizeString(rpgSrc.EquippedTitle, "Nenhum"),
			EquippedTrunfo = sanitizeString(rpgSrc.EquippedTrunfo, "Nenhum"),
			UnlockedTrunfos = sanitizeStringArray(rpgSrc.UnlockedTrunfos, 32),
			LineageStage = math.clamp(sanitizeNonNegativeInt(rpgSrc.LineageStage, 0, 0), 0, 4),
			ActiveGenetic = sanitizeString(rpgSrc.ActiveGenetic, "None"),
			ChuninUnlocked = rpgSrc.ChuninUnlocked == true,
			JoninUnlocked = rpgSrc.JoninUnlocked == true,
			AnbuUnlocked = rpgSrc.AnbuUnlocked == true,
			Tier4Unlocked = rpgSrc.Tier4Unlocked == true,
			EquipUpgrades = equipUpgrades,
			BossItems = bossItems,
			EquippedBijuu = sanitizeString(rpgSrc.EquippedBijuu, "Nenhuma"),
			UnlockedBijuus = sanitizeStringArray(rpgSrc.UnlockedBijuus, 12),
			ActiveQuests = activeQuests,
			MissionProgress = missionProgress,
			CompletedMissions = sanitizeStringArray(rpgSrc.CompletedMissions, 64),
		},
		Inventory = {
			OwnedEquipables = ownedEquipables,
			Equipped = equipped,
			Consumables = consumables,
		},
	}

	return sanitized
end

return ProfileSchema
