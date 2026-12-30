# Catálogo de Imagens & Prompts Padronizados — Red Cloud Chronicles

Guia oficial para manter **100% de consistência visual** em todos os ícones de HUD, Inventário, Jutsus, Itens de Boss, Mapas e Thumbnails do jogo.

---

## 1. Prompt Base Mestre (Padrão Oficial de Ícones `512×512`)

Sempre combine o **Prefixo + Descrição do Item + Sufixo** abaixo para garantir o mesmo traço, iluminação e paleta dos 15 ícones já ativos no jogo:

- **Prefixo (copie sempre):**
  > `Anime RPG game UI icon, 1:1 square, centered object, crisp dark cel-shaded Japanese shinobi anime lineart, vibrant saturated colors, subtle glowing rim light, set on a clean dark obsidian-navy radial vignette background (#0D1119), high contrast readable at 48x48 pixels.`
- **Sufixo (copie sempre):**
  > `STRICT RULE: NO text, NO letters, NO numbers, NO watermarks, NO UI borders or frames around the edges.`

---

## 2. O que JÁ temos pronto (`17` assets ativos no `AssetRegistry.luau`)

- **Menus & Logo (5):** `GameLogo`, `Inventory`, `Customization`, `Shop`, `Settings`
- **Combate & Jutsus Base (10):** `Shunshin`, `ShadowClone`, `TaijutsuLight`, `TaijutsuHeavy`, `Shuriken`, `KatonGoukakyuu`, `DotonDoryuheki`, `FutonReppushou`, `UchihaSharingan`, `HyugaByakugan`
- **Mapas Ilustrados (2):** `WorldMapShinobi` (`89477525117432`), `KonohaVillageMap` (`105943412148343`)

---

## 3. Lista Completa do que FALTA Gerar (com Prompts Prontos)

### Categoria A — HUD, Controles & Indicadores (`512×512`)

| Key no `AssetRegistry` | Onde aparece | Prompt específico (inserir entre Prefixo e Sufixo) |
| :--- | :--- | :--- |
| `HudMap` | Botão `[M]` / Minimapa | `A rolled Japanese shinobi parchment map slightly unfurled with a glowing golden compass pin and red wax seal, cyan and gold rim lighting.` |
| `HudQuests` | Rastreador de Missões / NPCs | `A traditional Japanese mission scroll tied with a crimson silk ribbon, warm golden aura behind it, clean iconic silhouette.` |
| `HudEndgame` | Painel `[K]` (Social/Forja/Bijū) | `A golden shinobi crest emblem merging crossed kunai blades and a glowing crimson nine-tailed aura ring, epic prestige icon.` |
| `HudTrunfo` | Slot Trunfo Ativo `[T]` | `A blazing golden-purple shinobi power seal medallion radiating energy waves, dynamic anime aura burst.` |
| `HudBlockParry` | Indicador Defesa/Parry (`RMB`) | `Crossed steel kunai deflecting a bright cyan-gold chakra spark shield wave, sharp defensive impact glow.` |
| `HudChakraFeet` | Indicador Chakra nos Pés (`F`) | `A shinobi sandal stepping vertically with swirling bright cyan chakra flames wrapping around the sole, crisp dynamic motion.` |
| `HudChargeChakra` | Indicador Concentrar (`C`) | `Two anime shinobi hands forming a classic ram hand-seal surrounded by rising translucent cyan chakra flames.` |
| `HudLockOn` | Indicador Lock-on (`Tab`) | `A sleek glowing crimson-gold shinobi targeting reticle shaped like a four-point shuriken ring.` |
| `CurrencyRyo` | HUD / Lojas (`¥ Ryō`) | `A gleaming stack of traditional Japanese oval gold Koban coins (Ryō) with subtle warm sparkle.` |

---

### Categoria B — Inventário: Equipáveis (`512×512`)

| Item ID (`InventoryConfig`) | Slot | Prompt específico (inserir entre Prefixo e Sufixo) |
| :--- | :--- | :--- |
| `BandanaFolha` | Cabeça | `A classic navy-blue cloth shinobi forehead protector headband with a polished silver metal plate engraved with a stylized leaf spiral emblem.` |
| `BandanaUchiha` | Cabeça (Elite) | `A dark obsidian-red elite clan shinobi headband with a sleek metallic plate glowing with faint crimson energy and trailing cloth ties.` |
| `ColeteChunin` | Tronco | `A traditional forest-green Konoha tactical flak vest with two front scroll pockets and high collar, crisp anime shading.` |
| `MantoNuvemVermelha` | Tronco (Relíquia) | `A dramatic black high-collared shinobi cloak decorated with stylized crimson red clouds outlined in white, subtle red rim glow.` |
| `ArmaduraLendaria` | Tronco (Lendário) | `Traditional Japanese red-lacquered samurai shinobi layered chest armor plates (Do and Sode) with gold trim and glowing cyan chakra veins.` |
| `CalcaShinobi` | Perna | `Dark navy shinobi combat trousers with a white thigh bandage wrap and a dark leather kunai holster pouch strapped to the side.` |
| `SandaliaNinja` | Pés | `A pair of dark navy open-toe Japanese shinobi sandals with white ankle wraps, clean three-quarter angle.` |
| `KunaiTreino` | Arremessável | `A gleaming steel Japanese shinobi kunai dagger with a white cloth-wrapped handle and circular ring pommel, diagonal composition.` |
| `KatanaKenjutsu` | Arma | `A sleek Japanese shinobi katana sword unsheathed diagonally with a dark wrapped hilt, gold tsuba guard, and subtle white-cyan wind gleam along the blade.` |

---

### Categoria C — Consumíveis & Drops de Boss (`512×512`)

| Item ID | Categoria | Prompt específico (inserir entre Prefixo e Sufixo) |
| :--- | :--- | :--- |
| `RamenIchiraku` | Consumível (HP) | `A steaming Japanese porcelain bowl of Ichiraku pork ramen with narutomaki spiral fishcake, sliced chashu, soft-boiled egg, nori, and chopsticks resting on top, warm appetizing glow.` |
| `PilulaChakra` | Consumível (Chakra) | `A glowing translucent cyan-blue shinobi chakra energy pill inside a small glass corked vial with swirling blue chakra wisps.` |
| `PilulaStamina` | Consumível (Stamina) | `A glowing golden-amber shinobi soldier stamina pill wrapped in a small traditional green leaf pouch with warm yellow energy sparks.` |
| `NucleoElemental` | Boss Drop (Tier 3) | `A floating crystalline elemental core orb swirling with fire, water, wind, lightning, and earth chakra ribbons, radiant purple-gold aura.` |
| `ReliquiaOnmyoton` | Boss Drop (Tier 4) | `A mystical floating Yin-Yang Onmyōton relic sphere split into luminous white-gold and deep black-violet energy encircled by tiny dark orbs.` |
| `PergaminhoExtracaoKyuubi` | Boss Drop (Rank S+) | `An ancient crimson-and-gold forbidden sealing scroll bound in glowing orange chakra chains radiating fiery nine-tails embers.` |
| `FragmentoChakraKyuubi` | Pity Fragment | `A jagged glowing fiery-orange chakra crystal shard pulsing with intense red-orange fox flame energy.` |

---

### Categoria D — Elementos, Sub-Elementos, Trunfos & Bijū (`512×512`)

| Key no `AssetRegistry` | Uso | Prompt específico (inserir entre Prefixo e Sufixo) |
| :--- | :--- | :--- |
| `ElemSuiton` | Elemento Água | `A swirling anime crest of crashing deep-blue ocean waves and glowing turquoise water droplets forming a dynamic circular vortex.` |
| `ElemRaiton` | Elemento Raio | `Jagged crackling electric-cyan and white anime lightning bolts converging into a sharp glowing plasma orb.` |
| `ElemInton` | Tier 2 (Yin) | `A mysterious deep-violet spiritual chakra crescent and swirling illusion mist with glowing magenta eyes motif.` |
| `ElemYoton` | Tier 2 (Yang) | `A radiant emerald-and-gold life-force chakra lotus glowing with warm healing light rays.` |
| `ElemJinton` | Tier 4 (Poeira) | `A brilliant translucent white-cyan atomic cube enclosing a glowing golden energy sphere suspended in mid-air, blinding geometric light.` |
| `TrunfoOitoPortoes` | Trunfo `[T]` | `An intense anime burst of glowing emerald-green and crimson steam erupting around a stylized shinobi lotus aura.` |
| `TrunfoSenjutsu` | Trunfo `[T]` | `Golden natural energy aura with orange toad-sage eye markings and floating green nature-chakra wisps.` |
| `TrunfoKuchiyose` | Trunfo `[T]` | `A glowing black-and-crimson summoning contract seal circle on parchment bursting with white smoke puffs.` |
| `BijuuKurama` | Bijū (9 Caudas) | `A fierce stylized silhouette of a glowing fiery-orange nine-tailed fox spirit head with piercing crimson eyes and blazing chakra flames.` |

---

### Categoria E — Mapas Ilustrados Futuros (`16:9` — Mesmo Padrão dos Mapas Atuais)

- **Prefixo de Mapa:**
  > `High-detail 16:9 landscape top-down anime RPG map illustration in warm aged Japanese hand-painted parchment and ink cartography style (inspired by Naruto), crisp architectural rooftops and natural terrain.`
- **Sufixo de Mapa:**
  > `STRICT RULE: ZERO text, ZERO letters, ZERO numbers, ZERO labels anywhere on the image.`
- **Mapas futuros a gerar quando cada instância for expandida:**
  1. `map_floresta_morte.png` — Torre Central cercada por árvores colossais verde-escuras, rio ao Sul atravessado pela Ponte Tenchi vermelha suspensa e cerca metálica da Zona 44.
  2. `map_vale_do_fim.png` — Grande lago azul cristalino, cachoeira monumental a Oeste flanqueada pelas duas estátuas de pedra enfrentando-se, 3 ilhas rochosas e cais de madeira com barco a Leste.
  3. `map_sunagakure.png` — Aldeia do deserto cercada por falésias de arenito, entrada estreita no desfiladeiro a Oeste, Mansão do Kazekage com cúpula a Leste, casas de adobe e oásis azul com palmeiras.
  4. `map_kirigakure.png` — Vila da Névoa com docas de madeira, Ponte da Névoa em pedra, canais de água esmeralda, arquitetura azul-acinzentada e neblina suave.

---

### Categoria F — Loja / Página do Jogo no Roblox

- **Ícone do Jogo (`512×512`):**
  > `Vibrant anime action RPG game icon for Roblox, a cool young shinobi warrior in dark navy-and-red cloak leaping dynamically forward with a glowing fiery orange chakra orb in one hand and cyan lightning in the other, Konoha village rooftops and red clouds in the dramatic sunset sky behind, bold clean cel-shaded anime art, NO text.`
- **Thumbnail Principal (`1920×1080`):**
  > `Epic 16:9 anime open-world RPG key art for Roblox, shinobi warriors clashing with glowing fire and wind chakra jutsus over a scenic Japanese hidden leaf village with Hokage cliff mountain, cherry blossom trees, and glowing lanterns at golden hour dusk, crisp cel-shaded anime movie lighting, NO text, NO logo.`
