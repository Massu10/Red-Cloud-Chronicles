# CONTENT_BLUEPRINT_1_300.md — Red Cloud Chronicles (Progressão, Inimigos & Bosses)

> **Diretriz Técnica:** Este documento define conteúdo **orientado a dados (Data-Driven)** para ser consumido por `ShinobiNpcFactory`, `SpawnService` e `DropService` sem duplicação de scripts.
> **Plataforma:** 100% PC (teclado/mouse). **StreamingEnabled:** `MinRadius = 128`, `TargetRadius = 384`.

---

## Parte 1 — Tabela de Progressão & Regiões (Nível 1 ao 300)

| Faixa de Nível | Patente / Marco RPG | Regiões & Sub-Zonas Liberadas | Famílias de Inimigos Ativas | Bosses & Marcos Obrigatórios | Sistemas & Desbloqueios |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **1 – 10** | **Estudante da Academia** | Konoha (Praça, Campo de Treinamento 7, Bosque das Cerejeiras, Lago `AguaLago`) | Dummies (`100/500/250 HP`), Desertores Novatos, Lobos Sombrios | **Capitão dos Desertores** (Treino Avançado) | Kit Base (Estilo Konoha, Shuriken, Clone 2 cargas, 1º jutsu molde), Missões Rank D, Zona Segura ativa |
| **11 – 25** | **Genin** (`StarterClass`) | Floresta Densa de Konoha (copa navegável), Postos de Guarda, Passagens de Fronteira | Genin Renegado, Escoteiro, Javali Blindado, Sombra da Floresta | **Guardião da Fronteira** (Sub-boss de rota) | Escolha de `StarterClass` (Taijutsu / Ninjutsu / Armamento), **Exame de Afinidade (Nv. 15–25)** -> 1º Slot Elemental (Tier 1) |
| **26 – 59** | **Genin Veterano** | Floresta da Morte / Campo 44 (Ponte Tenchi, Torre Central), Rotas Comerciais | Chūnin Tático, Elementalista (Tier 1), Armadilheiro, Espírito de Chakra | **Comandante Nukenin**, **Construto Quebrado** | Maestria por uso (A/B/C/Jutsus), contratos iniciais de caçada, equipamentos com `Requirements` |
| **60 – 89** | **Chūnin** (Exame Chūnin) | Sunagakure (Dunas, Oásis, Mercado Negro), Vale do Fim (Estátuas, Cachoeira) | Chūnin da Areia, Marionete de Suna, Cão de Guerra, Mercenário Jōnin | **Mestre de Marionetes**, **Guardião do Vale** | **Exame Chūnin (Nv. 60–75)** -> 2º Slot Elemental + **Reações Elementais** (`Condução`, `Combustão`, `Lama`, `Solo Quente`, `Vapor`), Party (2–4) e Duelo `[K]` |
| **90 – 129** | **Chūnin de Elite** | Kirigakure (Docas, Ponte da Névoa), Amegakure (Torres de Chuva, Becos) | Infiltrador de Névoa, Caçador de Recompensa, Golem de Pedra/Argila | **Espadachim da Névoa**, **Barão do Contrabando** | **Despertar de Linhagem (Nv. 90–110)** -> Slot de Genética Especial (ex.: Sharingan 1–2 Tomoe, Byakugan), roupas de clã |
| **130 – 179** | **Jōnin** | Kumogakure (Desfiladeiro, Pico do Raio), Iwagakure (Cânion, Minas), País do Ferro | Samurai do Ferro, Monge de Pedra, Ilusionista (Yin), Médico de Campo (Yang) | **Senhor das Tempestades**, **Colosso de Argila** | **Promoção a Jōnin (Nv. 130–160)** -> Tier 2 (`Inton` / Yin e `Yōton` / Yang), Forja `+1..+5` |
| **180 – 249** | **ANBU / Sannin** | Monte Myōboku, Caverna Ryūchi, Floresta Shikkotsu, Biblioteca Selada, Pântano Instável | Operativo ANBU, Executor de Clã, Cultista de Juinjutsu, Sentinela de Selo | **Juiz das Ruínas**, **Arquimago de Selos**, **Ceifador de Fronteira** | **Rank ANBU/Sannin (Nv. 180–230)** -> Tier 3 (Sub-elementos & *Kekkei Genkai* via Maestria dupla + Boss Drop), **4º Eixo (`Trunfo [T]`)**, Forja `+6..+10` |
| **250 – 300** | **Lenda Shinobi (Endgame)** | Covil/Fronteira Akatsuki, Monólitos de Eco (ANBU Simulator), Dimensão de Selamento | Elites com 2+ *Affixes*, Guardas de Bijū, Ecos Corrompidos | **3 Bosses Shinobi Endgame**, **Portador das 9 Caudas (Kyuubi)**, **Bijūs (1–10)** | Tier 4 (`Jinton`, `Onmyōton`), estágios finais de genética (`EMS`, `Rinnegan`), `Modo Sábio` completo, `DropTable` + `Pity` |

---

## Parte 2 — Matriz de Variantes de Inimigos (Sem Duplicar Scripts)

Em vez de criar dezenas de scripts separados, cada inimigo gerado pelo `ShinobiNpcFactory` é montado pela combinação:
`NPC = FamíliaBase + Elemento/Estilo + TierDePatente + Affix(es)`

### 2.1 Famílias Base (`BaseArchetype`)

| Família | Rig & Visual | Padrão de IA (`Patrulha -> Perseguição -> Ataque`) | Vulnerabilidade / Mecânica de Resposta |
| :--- | :--- | :--- | :--- |
| **Shinobi Equilibrado** | R6 Articulado (`Motor6D`), bandana/colete | Combo 3 hits (A), Shuriken à distância (C), bloqueio ocasional (RMB) | Punido por `Guard Break` (Slot 2 carregado `>= 95%`) |
| **Assassino / Flanqueador** | R6 leve, máscara/capa curta | `Dash/Shunshin` lateral, combo rápido 4 hits, recuo após golpe | `Perfect Guard / Parry` (`0.22s`) abre janela longa de stagger |
| **Tanque / Bruiser** | R6 robusto / armadura pesada | Avanço lento com super-armadura (`Poise`), golpe sísmico telegraphed | Lento para girar; vulnerável a ataques pelas costas e `Heavy Charge` |
| **Controlador / Marionetista** | R6 + construto/fios acoplados | Mantém distância média, dispara projéteis de área e invoca lacaios | Quebrar o construto ou fechar gap com `Shunshin (Q)` interrompe canalização |
| **Fera / Matilha** | Modelo quadrúpede/besta articulado | Investida linear em grupo (`lunge`), mordida rápida, sem bloqueio | Fácil de punir no `Parry` frontal ou controle em área |
| **Construto / Golem** | Golem de Pedra/Argila ou Sentinela | Golpes lentos de alto dano em cone + pulso de empurrão | Baixa velocidade; sofre dano bônus de `Guard Break` e reações elementais |

### 2.2 Modificadores Elementais & de Estilo (`StyleModifier`)

| Modificador | Alteração Visual (`VfxKitRegistry`) | Efeito em Combate | StatusTag Aplicada |
| :--- | :--- | :--- | :--- |
| **Katon** | Aura/rastro ígneo nas mãos/armas | Projétil em cone + dano contínuo leve | `Burn` (ativa `Combustão` com `Futon` / `Vapor` com `Suiton`) |
| **Suiton** | Rastro azul/névoa hídrica | Empurrão em onda + lentidão breve | `Wet` (ativa `Condução` com `Raiton` / `Lama` com `Doton`) |
| **Raiton** | Faíscas elétricas no corpo | Ataques mais rápidos + micro-choque em cadeia | `Shock` (ativa `Condução` com `Suiton`) |
| **Futon** | Cortes de vento translúcidos | Alcance estendido no Taijutsu + quebra de projéteis leves | `Wind` (ativa `Combustão` com `Katon`) |
| **Doton** | Placas rochosas nos braços | Defesa física aumentada + barreira curta | `Earth` (ativa `Lama` com `Suiton` / `Solo Quente` com `Katon`) |
| **Kenjutsu / Correntes** | Espada ou Kusarigama equipada | Alcance corpo a corpo maior + sangramento leve | `Bleed` |
| **Inton / Yōton (Nv. 130+)** | Brilho violeta (Yin) ou dourado (Yang) | Yin aplica desorientação/inversão curta; Yang regenera aliados próximos | `Yin` / `Yang` |

### 2.3 Affixes de Elite & Endgame (`EliteAffix` — Nv. 60+)

| Affix | Frequência | Comportamento Adicionado | Recompensa Extra |
| :--- | :--- | :--- | :--- |
| **Blindado** | Comum (Elites) | Barra extra de postura; exige `Heavy Charge >= 0.24s` para quebrar guarda | `+25%` Ryō e materiais de forja |
| **Veloz** | Comum (Elites) | Reduz cooldown de `Dash` da IA em `35%` | `+25%` XP |
| **Explosivo** | Incomum (Nv. 100+) | Solta selo explosivo telegraphed (`1.2s` de aviso) ao atingir `30% HP` | Chance dobrada de pergaminho |
| **Regenerativo** | Incomum (Nv. 130+) | Recupera `1.5% HP/s` se ficar `4s` sem sofrer dano | Fragmentos de elemento |
| **Mestre de Parry** | Raro (Nv. 180+) | Executa `Parry` contra spam previsível de Slot 1 (força uso de Slot 2/Jutsu) | `+50%` XP/Ryō + chance de item raro |

---

## Parte 3 — Os 5 Arquétipos de Bosses de Endgame (Nv. 250–300)

Todos os bosses abaixo operam com **autoridade 100% no servidor**, suportam **Party (2–4 jogadores)** com **rolagem individual de drop** e alimentam o `PityCounters` no `ProfileSchema`.

---

### Arquétipo 1 — O Soberano Ocular (Lenda do Clã — Genjutsu & Espaço-Tempo)
* **Local / Acesso:** Santuário Subterrâneo Uchiha / Ruínas de Clã (Instância Nv. 250+).
* **Perfil de Combate:** Alta mobilidade, teleporte curto com pós-imagem, rajadas de Shuriken/Fogo e ilusões de área.
* **Fases:**
  * **Fase 1 (`100% – 60% HP`):** Alterna combos de `Kenjutsu` rápido com `Katon: Goukakyuu`. Teleporta atrás do alvo se sofrer 4 hits seguidos sem `Guard Break`.
  * **Fase 2 (`60% – 25% HP` — Despertar Mangekyō):** Invoca chamas negras (`Enton`) persistentes no chão da arena e cria 2 clones ilusórios (1 hit dissipa o clone).
  * **Fase 3 (`< 25% HP` — Avatar Espectral):** Forma gigante parcial com golpes amplos telegraphed que exigem `Parry (RMB — 0.22s)` ou `Shunshin (Q)` no timing exato.
* **Contraplay:** `Perfect Guard` reflete o projétil ocular e abre `2.5s` de vulnerabilidade.
* **DropTable & Pity (`PityId = "boss_ocular"`):**
  * `0.8%`: Pergaminho de Evolução Ocular (`EMS` / material Tier 4)
  * `3.5%`: Manto / Traje Lendário de Clã (`+StatsBonus` Ninjutsu/Chakra)
  * `100%`: `1x Fragmento Ocular` (Garantido no **Pity = 50 abates** para trocar pelo pergaminho).

---

### Arquétipo 2 — O Arquimago de Selos & Colosso de Chakra (Controle de Zona)
* **Local / Acesso:** Câmara Central da Biblioteca Selada (Instância Nv. 260+).
* **Perfil de Combate:** Tanque estático/semi-móvel que manipula pilares de selamento, correntes de supressão e explosões elementais combinadas.
* **Fases:**
  * **Fase 1 (`100% – 50% HP`):** Ativa 3 Pilares de Selo na arena que drenam `2.0 Chakra/s` enquanto ativos e lançam correntes de imobilização.
  * **Fase 2 (`50% – 0% HP` — Liberação Onmyōton):** Destrói os pilares e passa a alternar esferas de `Inton` (escudo mágico — fraco a `Taijutsu/Guard Break`) e `Yōton` (escudo físico — fraco a `Ninjutsu`).
* **Contraplay:** Priorizar destruição dos pilares na Fase 1 e alternar `Slot 2 (Heavy Charge)` com `Jutsus` na Fase 2 conforme a cor da aura do boss.
* **DropTable & Pity (`PityId = "boss_selos"`):**
  * `1.0%`: Tomo de `Onmyōton` (Yin-Yang — Tier 4)
  * `4.0%`: Pergaminho de `Fūinjutsu` / `Juinjutsu` (Trunfo `[T]`)
  * `100%`: `1x Runas de Selamento` (Garantido no **Pity = 45 abates**).

---

### Arquétipo 3 — O Executor de Kekkei Tōta (Mestre da Poeira — `Jinton`)
* **Local / Acesso:** Pico Desolado / Fortaleza de Pedra (Instância Nv. 270+).
* **Perfil de Combate:** Combate aéreo/vertical de altíssimo dano em área com cubos e cilindros de desintegração (`Jinton`), exigindo domínio de `WallRun`, `JumpCharge` e `Dash`.
* **Fases:**
  * **Fase 1 (`100% – 50% HP`):** Flutua em altura média; dispara feixes lineares telegraphed (`1.4s` de marcação no solo) e muros de `Doton`.
  * **Fase 2 (`50% – 0% HP` — Expansão Atômica):** Reduz a área segura da plataforma com zonas de desintegração e desce ao solo para combos curtos de alta letalidade.
* **Contraplay:** Usar `Pulo Carregado (Espaço)` + `Shunshin (Q)` para evitar zonas no chão e punir com `Lock-on` aéreo ou durante a recuperação pós-feixe.
* **DropTable & Pity (`PityId = "boss_jinton"`):**
  * `0.75%`: Núcleo de `Jinton` (Poeira — Tier 4)
  * `3.0%`: Armadura / Bandana Lendária de Defesa Elemental
  * `100%`: `1x Cristal de Poeira` (Garantido no **Pity = 50 abates**).

---

### Arquétipo 4 — Portador das 9 Caudas / Evento de Extração da Kyuubi (Rank S+)
* **Local / Acesso:** Dimensão de Selamento (Requer **Selo / Pergaminho de Extração** dropado pelo Boss Portador no mundo/instância).
* **Estrutura do Evento Supremo (Conforme Etapa J):**
  * **Etapa 1 — Drop do Acesso:** Derrotar o Boss Portador das 9 Caudas (`2.5%` de chance de dropar o `Pergaminho de Extração`, com Pity próprio em `30` abates).
  * **Etapa 2 — Missão Rank S+ (Instância Cronometrada — `8 minutos`):**
    1. *Onda de Manifestação:* Derrotar 3 ondas de ecos de chakra enquanto mantém a barra de estabilidade do selo acima de `0%`.
    2. *Teste de Parry & Resistência:* Sobreviver ao rugido/onda de choque executando ao menos `3 Perfect Guards (0.22s)` e resistindo ao dreno intenso de chakra (`ChargeChakra [C]` nos intervalos).
    3. *Quebra do Núcleo:* Reduzir o HP da manifestação da Kurama a `0` dentro do tempo limite.
  * **Etapa 3 — Rolagem Autoritativa de Extração (Servidor):**
    * Taxa base validada no servidor: **`2.5%`** (faixa de configuração `1%–5%`).
    * **Sucesso:** Desbloqueia **Kurama (9 Caudas)** permanente no perfil + anúncio global no servidor + Badge exclusivo + Título `"Jinchūriki da Nove Caudas"`.
    * **Falha:** Consome o `Pergaminho de Extração`, entrega recompensa parcial robusta (`XP`, `Ryō` e **`+1 Fragmento de Extração da Kyuubi`**). Ao acumular **`15 Fragmentos`** (`Pity` absoluto da extração), a próxima tentativa tem **`100%` de sucesso**.

---

### Arquétipo 5 — Manifestações de Bijū (1 a 8 Caudas & Evento Mítico 10 Caudas)
* **Local / Acesso:** Santuários Elementais específicos por Bijū (Instâncias Nv. 250–300).
* **Mecânica Unificada (Base Compartilhada):**
  * Cada Bijū utiliza o mesmo controlador de Boss Colossal (`BijuuBossController`), variando apenas **elemento, padrão de cauda e fraqueza de reação elemental**:
    * **1 Cauda (Shukaku):** `Jiton` / Areia -> Fraco a `Condução` (`Suiton + Raiton`).
    * **2 Caudas (Matatabi):** `Katon` Azul -> Fraco a `Vapor` (`Katon + Suiton`).
    * **3 Caudas (Isobu):** `Suiton` / Coral -> Fraco a `Lama` (`Doton + Suiton`).
    * **4 Caudas (Son Gokū):** `Youton` / Lava -> Fraco a `Suiton` puro / `Solo Quente`.
    * **5 Caudas (Kokuō):** `Futton` / Vapor -> Fraco a `Futon` / `Raiton`.
    * **6 Caudas (Saiken):** Bolhas / Ácido -> Fraco a `Combustão` (`Futon + Katon`).
    * **7 Caudas (Chōmei):** Voo / Pó de Escama -> Exige `Shuriken Lock-on` / `JumpCharge` para derrubar.
    * **8 Caudas (Gyūki):** Tinta / Força / Raio -> Exige `Guard Break` nas investidas e `Parry` nos tentáculos.
    * **10 Caudas (Jūbi — Evento Mítico Global):** Todas as naturezas / `Onmyōton`; raid cooperativa com ranking de contribuição.
* **DropTable & Pity por Bijū (`PityId = "bijuu_<1..10>"`):**
  * `1.5%`: Essência da Bijū correspondente (libera transformação/trunfo parcial)
  * `5.0%`: Equipamento Temático da Bijū (`StatsBonus` específico)
  * `100%`: `1x Fragmento da Bijū` (Garantido no **Pity = 40 abates**).

---

## Parte 4 — Esquema de Configuração Recomendado (`ReplicatedStorage/Shared/BossAndEnemyConfig.luau`)

Para evitar que o agente de código espalhe números mágicos pelo projeto, toda tabela acima deve residir em um único módulo de dados validado no servidor:

```lua
-- Estrutura esperada (contrato de dados — não duplicar lógica fora deste módulo)
return {
	PityRules = {
		boss_ocular = { HardPity = 50, FragmentItemId = "frag_ocular", RewardItemId = "scroll_ems" },
		boss_selos  = { HardPity = 45, FragmentItemId = "frag_selos",  RewardItemId = "scroll_onmyoton" },
		boss_jinton = { HardPity = 50, FragmentItemId = "frag_jinton", RewardItemId = "scroll_jinton" },
		kyuubi_drop = { HardPity = 30, FragmentItemId = "frag_kyuubi_seal", RewardItemId = "kyuubi_extraction_scroll" },
		kyuubi_extract = { BaseChance = 0.025, HardPityFragments = 15, FragmentItemId = "frag_kyuubi_extract" },
	},
	EnemyModifiers = {
		Affixes = {
			Blindado     = { MinLevel = 60,  PoiseMult = 1.6, RyoMult = 1.25 },
			Veloz        = { MinLevel = 60,  DashCdMult = 0.65, XpMult = 1.25 },
			Explosivo    = { MinLevel = 100, TriggerHpPct = 0.30, TelegraphSec = 1.2 },
			Regenerativo = { MinLevel = 130, RegenPctPerSec = 0.015, OutOfCombatDelay = 4.0 },
			MestreParry  = { MinLevel = 180, ParryChance = 0.35, XpMult = 1.50, RyoMult = 1.50 },
		},
	},
}
```

---

## Parte 5 — Catálogo Expandido de Mapas, Inimigos, Bosses & Sistemas Originais

> **Princípio de Escala Sem Inflar o Código:**
> - **Mapas (`~12 → 35+` pontos):** dividir cada vila em sub-zonas jogáveis (portões, becos, distritos de clã, campos de teste, ruínas, docas, passagens de fronteira) em vez de um "quadrado com 1 prédio".
> - **Inimigos (`~12 → 60+` arquétipos):** cruzar `Família × Elemento/Estilo × Rank × Affix` (ex.: *Genin Desertor Katon*, *Chūnin ANBU Raiton*, *Marionete Venenosa*, *Golem de Magma*).
> - **Bosses (`~9 → 25+` encontros):** separar *Iniciante/Treino*, *Mid-Game de Vila/Rota*, *Rank S / Santuários*, *3 Bosses Endgame*, *Extração da Kyuubi*, *Bijūs (1–10)* e *Boss Rush / Eco*.
> - **Corpo de RPG de Verdade:** elites com affixes, patrulhas móveis, emboscadas em rotas, quadros de caçada, contratos semanais, time attacks, torneios, colecionáveis e economia viva (forja `+1..+10`, materiais de bioma, taxas de reset/re-afinidade e trade-offs).

### 5.1 Mapas & Sub-Regiões (Temática Completa)

#### País do Fogo / Konoha (Base & Safe Zones)
- **Konohagakure (Vila da Folha):** Portão Principal & Muralha Externa, Postos de Guarda, Praça Central, Avenida Comercial, Ichiraku Ramen, Loja de Armas (Tenten), Monte dos Kages, Mansão Hokage, casas escaláveis, Lago (`AguaLago`) & Ponte, Arena de Escalada, Mirante Pagode, Bosque das Cerejeiras, **Distrito Uchiha (ruínas/santuário)**, **Distrito Hyūga**, **Distrito Nara/Akimichi**.
- **Campo de Treinamento 7:** Portão Torii, 3 estacas, alvos de Shuriken, dummies (`100 HP`, `500 HP`, Contra-Ataque `250 HP`) e pista de Parkour (6 checkpoints).
- **Floresta Densa de Konoha:** copa navegável para `WallRun`, `JumpCharge`, saltos em galhos e rotas de emboscada.
- **Campo de Treinamento 44 / Floresta da Morte:** árvores gigantes, névoa densa, Ponte Tenchi, Torre Central e zonas de armadilha (zona de risco / exame).

#### Outras Grandes Vilas & Países
- **Sunagakure (Vila da Areia):** Dunas Exteriores, Cúpulas, Torre do Kazekage, Oásis, Mercado Negro de Suna, Ruínas do Deserto.
- **Vale do Fim:** 2 estátuas monumentais, cachoeira, lago de disputa PvP/Duelo e ruínas de combate.
- **Kirigakure (Vila da Névoa):** Docas, Ponte da Névoa, Distrito dos Espadachins, Arenas Submersas, Cemitério de Lâminas (neblina baixa e arenas fechadas para emboscada/Kenjutsu).
- **Kumogakure (Vila da Nuvem):** Desfiladeiro da Tempestade, Passarelas em altitude, Pico do Raio, Dojo de Força Bruta.
- **Iwagakure (Vila da Pedra):** Cânion de Basalto, Minas de Argila, Fortaleza Vertical, Campos de Pedra.
- **Amegakure (Vila da Chuva):** Torres de Chuva metálicas, Becos Industriais estreitos, Reservatórios, Passarela Superior (chuva contínua).
- **País do Ferro & Fronteiras:** Neve, Pátio de Samurais, Salão de Iai/Kenjutsu, pátios de duelo, Passagens de Fronteira e Vilas Menores (*Oculta da Cachoeira*, *Som*, *Grama*, *Chuva/Relâmpago*).

#### Locais de Lore, Instâncias Especiais & Conteúdo Original
- **Santuários Sábios (Instâncias):** *Monte Myōboku* (pilares de pedra, cachoeiras de energia natural, santuário/arena de Senjutsu), *Caverna Ryūchi* (névoa densa, altares de chakra, arenas de teste) e *Floresta Shikkotsu* (Lesmas).
- **Ruínas & Endgame:** *Esconderijo / Ruínas Uchiha & Clãs* (santuários subterrâneos, armadilhas e salas de selos), *Fronteira / Covil Akatsuki* (corredores escuros, estátuas de pedra, salas de chefe) e *Dimensão de Selamento / Espaço Mental das Bijūs* (arena abstrata com selos, pilares de chakra e ondas de Boss).
- **Originais (Mesma Temática, Fora do Cânone):**
  - **Arquivos de Pergaminhos Submersos / Biblioteca Selada:** masmorra vertical de puzzle e guardiões de tinta/selos; receitas de forja e *Trade-Offs* raros.
  - **Mercado Negro de Fronteira (Zona Neutra):** área de troca entre facções com NPCs mascarados, leilão de pergaminhos e risco de emboscada fora do perímetro seguro.
  - **Pântano de Chakra Instável:** bioma onde reações elementais ganham bônus ou efeito colateral imprevisível, incentivando builds híbridas.
  - **Monólitos de Eco / Arena de Treino Espectral (Simulador ANBU):** desafios de *Boss Rush* com versões "corrompidas por tinta" dos próprios estilos do jogador + sala de simulação com modifiers de treino (dano zero/letal, cooldown reduzido, IA com Parry forçado) para testar combos de PC sem gastar Ryō.

---

### 5.2 Catálogo Completo de Inimigos (Comuns, Elites & Monstros)

#### Humanos / Shinobi (Padrão `ShinobiNpcFactory` — por Patente e Especialidade)
- **Academia / Civis Armados:** Estudante Rebelde / Desertor Novato (ataques básicos, bloqueio fraco, baixa mobilidade), Guardião de Vila, Mensageiro Armado.
- **Genin:** Genin Renegado (*Nukenin*: combos 2–3 hits, Shuriken, Dash curto), Escoteiro, Arremessador, Duelista de Kunai.
- **Chūnin:** Chūnin da Areia / Folha / Névoa (defesa ocasional, projéteis elementais simples, flanqueamento), Tático, Elementalista (`Katon/Suiton/Raiton/Futon/Doton`), Médico de Campo (Yang), Armadilheiro.
- **Jōnin:** Jōnin Mercenário (`Parry` pontual, selos rápidos, clones de distração), Caçador de Recompensa, Mestre de Selos, Ilusionista (Yin).
- **ANBU / Caçadores:** Operativo Mascarado (alta velocidade, emboscadas, fechamento de gap), Executor de Clã, Infiltrador de Névoa, Guarda de Kage.
- **Clãs, Ruínas & Estilos:** Membro de Clã Corrompido (*Kenjutsu*, *Correntes*, *Taijutsu*, *Juinjutsu*), Sacerdote / Selador de Ruínas (suporte de área com buff/cura e projéteis de contenção), Samurai do Ferro (armadura pesada, cortes amplos e *Guard Break* frontal), Monge de Pedra, Cultista de Juinjutsu, Mestre de Correntes, Usuário de Bōjutsu.

#### Monstros, Bestas & Construtos
- **Matilhas & Feras:** Lobo Sombrio (matilha rápida, *lunge* telegraphed), Cão de Guerra (pressão em grupo, sangramento/atordoamento leve), Javali Blindado, Serpente de Caverna, Corvo de Cinzas, Falcão de Rapina, Sapo Selvagem.
- **Construtos & Elementais:** Golem de Pedra / Argila (`Poise` alto, socos sísmicos, fraco a `Guard Break` carregado), Marionete de Suna / Combate (ataques à distância com fios/lâminas e reposicionamento), Sentinela de Selo, Espírito de Chakra / Sombra da Floresta (evasão em Floresta da Morte e Ruínas).

---

### 5.3 Escada Completa de Bosses (Iniciante → Endgame)
- **Iniciante / Treino Avançado:** *Capitão dos Desertores*, *Mestre do Dojo*, *Construto Quebrado*.
- **Mid-Game (Vilas & Rotas):** *Comandante Nukenin* (clones, fumaça, espada), *Mestre de Marionetes* (ondas de marionetes + fios de área), *Espadachim da Névoa* (névoa cega, cortes rápidos, punição de recuo), *Guardião do Vale* (ondas de choque, agarrões, transições de fase), *Colosso de Argila*, *Barão do Contrabando*.
- **Rank S / Santuários:** *Juiz das Ruínas*, *Avatar do Clã Ocular*, *Arquimago de Selos*, *Ceifador de Fronteira*, *Senhor das Tempestades*.
- **Endgame (Nv. 250–300 — `DropTable + Pity`):** os **3 Bosses Shinobi principais** (*Soberano Ocular*, *Arquimago de Selos*, *Executor de Jinton*), **Portador das 9 Caudas / Extração da Kyuubi** (Rank S+ com ondas/Parries/tempo limite), **Manifestações de Bijū (1–10 Caudas)** e **Boss Rush / Eco** no Simulador ANBU.

---

### 5.4 Sistemas, Eventos & Facções Complementares
- **Quadros de Caçada / Contratos (*Bounty Board*):** alvos específicos com modificadores opcionais (ex.: *Sem Cura*, *Apenas Taijutsu*) e contratos semanais.
- **Invasões de Fronteira / Eventos Dinâmicos:** cercos temporários em portões ou caravanas atacadas no mundo aberto.
- **Torneio / Arena Ranqueada:** chaves `1v1` ou `2v2` com regras de banimento de *Trunfo / Bijū*.
- **Ruínas de Selamento (*Time Attack / Dungeons*):** salas curtas cronometradas focadas em materiais de forja (`+1..+10`) e fragmentos de `Pity`.
- **Eventos de Clima com Impacto Mecânico:** tempestade de areia (reduz visibilidade/projéteis), chuva densa/ácida (amplifica `Suiton`/`Raiton`), eclipse de chakra.
- **Facção "Forjadores de Selos" (Ofício Original):** NPCs que aplicam affixes experimentais em armas com *Trade-Off* (ex.: risco de auto-dano em troca de crítico massivo), mantendo a identidade visual shinobi.

