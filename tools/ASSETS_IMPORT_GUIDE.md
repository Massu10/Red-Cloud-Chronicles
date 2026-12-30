# Guia de Importação de Ícones & Assets — Red Cloud Chronicles

Todos os **15 arquivos PNG** do jogo já estão prontos localmente em `assets/` e `assets/icons/` (otimizados em `512×512` para o Roblox).

## Passo a passo rápido (Roblox Creator Hub)
1. Acesse **https://create.roblox.com/dashboard/creations?activeTab=Image** (ou **Asset Manager** dentro do Roblox Studio → *Bulk Import*).
2. Selecione todos os arquivos da pasta `assets/icons/` + `assets/logo_red_cloud_chronicles.png` e faça o upload de uma vez.
3. Copie o **Asset ID** de cada imagem (`rbxassetid://...`).
4. Cole os IDs em `src/ReplicatedStorage/Shared/AssetRegistry.luau`.
5. Rode `python tools/publish_roblox.py` — a **ShinobiHUD**, **Hotbar (`1–3` e `4–0`)** e o **Menu Inicial** exibirão todos os ícones automaticamente!

## Tabela de Mapeamento (`AssetRegistry.Icons`)

| Chave em `AssetRegistry.Icons` | Arquivo Local | Onde aparece no jogo |
| :--- | :--- | :--- |
| `GameLogo` | `assets/logo_red_cloud_chronicles.png` | Menu Inicial (`MainMenuUI`) |
| `Inventory` | `assets/icons/icon_inventory.png` | Botão `INVENTÁRIO [I]` na `ShinobiHUD` |
| `Customization` | `assets/icons/icon_customization.png` | Botão `CUSTOMIZAÇÃO` no Menu Inicial |
| `Shop` | `assets/icons/icon_shop.png` | Botão `LOJA (ROBUX)` no Menu Inicial |
| `Settings` | `assets/icons/icon_settings.png` | Botão `CONFIGURAÇÕES` e `MENU [P]` |
| `Shunshin` | `assets/icons/icon_shunshin.png` | Slot `SHUNSHIN [Q]` na `ShinobiHUD` |
| `ShadowClone` | `assets/icons/icon_shadow_clone.png` | Slot `CLONE [AUTO]` na `ShinobiHUD` |
| `TaijutsuLight` | `assets/icons/icon_taijutsu_light.png` | Hotbar Slot `1 (A)` — Taijutsu Leve |
| `TaijutsuHeavy` | `assets/icons/icon_taijutsu_heavy.png` | Hotbar Slot `2 (B)` — Taijutsu Pesado |
| `Shuriken` | `assets/icons/icon_shuriken.png` | Hotbar Slot `3 (C)` — Shuriken |
| `KatonGoukakyuu` | `assets/icons/icon_katon_fireball.png` | Hotbar Jutsu `Katon: Goukakyuu` |
| `DotonDoryuheki` | `assets/icons/icon_doton_wall.png` | Hotbar Jutsu `Doton: Doryuheki` |
| `ShunshinAprimorado` | `assets/icons/icon_shunshin.png` | Hotbar Jutsu `Shunshin Aprimorado` |
| `FutonReppushou` | `assets/icons/icon_futon_wind.png` | Hotbar Jutsu `Futon: Reppushou` |
| `UchihaSharingan` | `assets/icons/icon_sharingan.png` | Hotbar Genética `Sharingan` |
| `HyugaByakugan` | `assets/icons/icon_byakugan.png` | Hotbar Genética `Byakugan` |
