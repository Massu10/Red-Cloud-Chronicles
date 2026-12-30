--!strict
-- AssetRegistry.luau
-- Registro centralizado de ícones 2D e efeitos sonoros (rbxassetid://) de Red Cloud Chronicles.
-- Todos os PNGs 512x512 gerados localmente ficam em assets/ e assets/icons/.
-- Após subir no Roblox Creator Hub (Decals / Images), cole os rbxassetid:// abaixo
-- que a ShinobiHUD, Hotbar e MainMenuUI passam a exibi-los automaticamente!

local AssetRegistry = {
	Icons = {
		-- Logo & Menus
		GameLogo = "rbxassetid://90880268588369", -- assets/logo_red_cloud_chronicles.png
		Inventory = "rbxassetid://73587588092409", -- assets/icons/icon_inventory.png
		Customization = "rbxassetid://115200140382458", -- assets/icons/icon_customization.png
		Shop = "rbxassetid://89071268225062", -- assets/icons/icon_shop.png
		Settings = "rbxassetid://136218899775282", -- assets/icons/icon_settings.png

		-- Movimentação & Defesa
		Shunshin = "rbxassetid://136324809958972", -- assets/icons/icon_shunshin.png
		ShadowClone = "rbxassetid://84106407845037", -- assets/icons/icon_shadow_clone.png
		HudBlockParry = "rbxassetid://111605092146916", -- assets/icons/icon_hud_block_parry.png
		HudChakraFeet = "rbxassetid://122578784686128", -- assets/icons/icon_hud_chakra_feet.png
		HudChargeChakra = "rbxassetid://115961119551945", -- assets/icons/icon_hud_charge_chakra.png
		HudLockOn = "rbxassetid://93555463156175", -- assets/icons/icon_hud_lockon.png

		-- HUD, Sistemas & Economia
		HudMap = "rbxassetid://89031594430000", -- assets/icons/icon_hud_map.png
		HudQuests = "rbxassetid://87017560713104", -- assets/icons/icon_hud_quests.png
		HudEndgame = "rbxassetid://91113938530045", -- assets/icons/icon_hud_endgame.png
		HudTrunfo = "rbxassetid://137220543326504", -- assets/icons/icon_hud_trunfo.png
		CurrencyRyo = "rbxassetid://137824671686984", -- assets/icons/icon_currency_ryo.png

		-- Itens Equipáveis
		ItemKunaiTreino = "rbxassetid://96929301708727", -- assets/icons/icon_item_kunai_treino.png
		ItemSandaliaNinja = "rbxassetid://108608310896532", -- assets/icons/icon_item_sandalia_ninja.png
		ItemMantoNuvemVermelha = "rbxassetid://118763447405361", -- assets/icons/icon_item_manto_nuvem_vermelha.png

		-- Combate Base (Hotbar Slots 1-3)
		TaijutsuLight = "rbxassetid://104368165352388", -- assets/icons/icon_taijutsu_light.png
		TaijutsuHeavy = "rbxassetid://99581581432653", -- assets/icons/icon_taijutsu_heavy.png
		Shuriken = "rbxassetid://125766887500453", -- assets/icons/icon_shuriken.png

		-- Mapas Ilustrados (Cartografia Anime / Pergaminho)
		WorldMapShinobi = "rbxassetid://89477525117432", -- assets/map_world_shinobi.png
		KonohaVillageMap = "rbxassetid://105943412148343", -- assets/map_konoha_village.png

		-- Jutsus & Genéticas (Hotbar Slots 4-0)
		KatonGoukakyuu = "rbxassetid://75715800502452", -- assets/icons/icon_katon_fireball.png
		DotonDoryuheki = "rbxassetid://84199657243881", -- assets/icons/icon_doton_wall.png
		ShunshinAprimorado = "rbxassetid://136324809958972", -- assets/icons/icon_shunshin.png
		FutonReppushou = "rbxassetid://85295473110807", -- assets/icons/icon_futon_wind.png
		UchihaSharingan = "rbxassetid://86646158992634", -- assets/icons/icon_sharingan.png
		HyugaByakugan = "rbxassetid://111318731212120", -- assets/icons/icon_byakugan.png
	},
	Sounds = {
		ShunshinPoof = "",
		ShurikenThrow = "",
		ShurikenHit = "",
		TaijutsuHit = "",
		TaijutsuHeavy = "",
		BlockHit = "",
		Parry = "",
		GuardBreak = "",
		ChakraChargeLoop = "",
		DoubleJumpWind = "",
	},
}

function AssetRegistry.HasIcon(key: string): boolean
	local id = (AssetRegistry.Icons :: { [string]: string })[key]
	return id ~= nil and id ~= "" and string.find(id, "rbxassetid://", 1, true) ~= nil
end

function AssetRegistry.GetIcon(key: string): string?
	local id = (AssetRegistry.Icons :: { [string]: string })[key]
	if id ~= nil and id ~= "" and string.find(id, "rbxassetid://", 1, true) ~= nil then
		return id
	end
	return nil
end

function AssetRegistry.HasSound(key: string): boolean
	local id = (AssetRegistry.Sounds :: { [string]: string })[key]
	return id ~= nil and id ~= "" and string.find(id, "rbxassetid://", 1, true) ~= nil
end

return AssetRegistry
