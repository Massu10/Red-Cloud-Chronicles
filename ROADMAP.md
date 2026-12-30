# Roadmap de Desenvolvimento — Red Cloud Chronicles (Roblox Mundo Aberto)

Documento vivo consolidado para acompanhar o que já foi implementado (`v1`–`v31`), a refatoração estrutural em blocos (`Blocos 1–5`) e o plano de conteúdo *Data-Driven* do nível 1 ao 300 detalhado em [`CONTENT_BLUEPRINT_1_300.md`](./CONTENT_BLUEPRINT_1_300.md).

> **Diretriz de Plataforma:** Foco **100% em PC (teclado e mouse)** por enquanto. Nenhum tratamento para Mobile/Touch será implementado até o jogo estar redondo e fechado no PC.
>
> **Fluxo de Acompanhamento:** Tudo que for implementado é marcado com `[x]` imediatamente neste arquivo; qualquer problema encontrado nos testes do Roblox Player entra como item `[ ]` de correção na etapa seguinte.
>
> **Estratégia Atual:** Fechar a **base RPG mínima (`G0 → G1 → G2`)** em cima da `v24` antes de expandir o mapa gigante (`Etapa G`), e só então escalar o conteúdo de mid/endgame (`H → I → J`).

---

## Visão Geral das Etapas

| Etapa | Foco Principal | Status |
| :--- | :--- | :--- |
| **Base Inicial (`v1`–`v10`)** | Movimentação, Combate v1, Aldeia da Folha, Customização v1 e DataStore Hexagonal | ✅ Concluída |
| **Etapa A** | Máquina de Estados de Animação (`WallRun`, `Taijutsu`, `Defesa`, `Selos`) + Consumo Passivo de Chakra (`F`) | ✅ Concluída (`v11`) |
| **Etapa B** | Defesa no Mouse 2 (`RMB`), *Perfect Guard* & Clone Automático (2 Cargas + Teleporte 2x Seguro) | ✅ Concluída (`v12`) |
| **Etapa C** | Hotbar Dividida (`A/B/C` + Jutsus), Taijutsu Leve/Pesado Carregado & Shuriken | ✅ Concluída (`v13`) |
| **Etapa D** | Menu Inicial, Customização, Loja (Robux), Inventário In-Game & QoL/Debug | ✅ Concluída (`v15`) |
| **Etapa E** | Game Feel (*Hitstop*, VFX), Áudio (SFX), *Lock-on* & Mini-Loops de Treino | ✅ Concluída (`v16`) |
| **Etapa F** | Sistema de Jutsus & Loadout (2 Elementos + 1 Genética) | ✅ Concluída (`v17`) |
| **Correção 1** | Shuriken com *Lock-on* (sem crosshair), SFX coerentes, Taijutsu limpo, Corrida + Chakra (`F`) & Pulo Carregado | ✅ Concluída (`v19`) |
| **Polimento UI & Assets** | Customização ao vivo + fix *Dynamic Head*, 15 ícones/logo ativos, HUD limpa só de ícones, Foto+Nome, Stamina amarela & Comandos em Configurações | ✅ Concluída (`v20`–`v24`) |
| **Etapa G0** | **Fundação RPG Base:** `ProfileSchema` (`MaxLevel = 300`), Stats, Aba Status, `Requirements` em itens, Tags extensíveis & Libs leves | ✅ Concluída |
| **Etapa G1** | **Progressão & Maestria:** Maestria por uso, `Estudante da Academia → Genin` (Classes) & 1º Elemento | ✅ Concluída |
| **Etapa G2** | **Loop Jogável na Aldeia:** 1 Molde de Inimigo com IA, Loot Visual, NPC Sensei, Missões Rank D, Zona Segura & Kit VFX pronto | ✅ Concluída |
| **Etapa G** | **Expansão do Mundo Aberto & Instâncias:** Floresta Densa, **Vale do Fim, Sunagakure, Floresta da Morte**, NPCs/Lojistas/Viajantes, Ciclo Dia/Noite, Clima, Minimapa `[M]` & `StreamingEnabled` | ✅ Concluída (`v29`–`v30`) |
| **Etapa H** | **Conteúdo Mid-Game (Nv. 60–180):** Exame Chūnin, 2º Elemento, Reações Elementais, Genéticas Base, Clãs & Party/Duelo (`[K]`) | ✅ Concluída (`v30`) |
| **Etapa I** | **Avançado & Economia (Nv. 130–250):** *Yin/Yang*, Sub-elementos, *Trunfo Ativo `[T]`*, *Gold Sink* Forja `+1..+10` & Loja Premium | ✅ Concluída (`v30`) |
| **Etapa J** | **Endgame (Nv. 250–300):** *Jinton/Onmyōton*, 3 Bosses Shinobi com `DropTable`/`Pity`, **Bijūs (1–10)** & **Extração da Kyuubi** | ✅ Base (`v30`) / 🔧 Em Refatoração (Bloco 5) |
| **Refatoração Blocos 1–4** | Core Loop (Missões/Inventário/HUD), Combate PvE Real (`Parry`/`Clone`/Telégrafo) & Acabamento Visual Real de Konoha, Floresta da Folha, Floresta da Morte, Vale do Fim e Sunagakure | ✅ Concluída (local, pronto p/ teste) |
| **Refatoração Bloco 5** | **Blueprint 1–300 Data-Driven (`CONTENT_BLUEPRINT_1_300.md`):** `BossAndEnemyConfig.luau`, Famílias/Modificadores/Affixes de Inimigos, Exames Jogáveis, 5 Arquétipos de Bosses Multi-Fase & Extração da Kyuubi Jogável | 🚧 Próximo |
| **Pós-Base** | Adaptação para Mobile / Touch (após versão PC fechada) | 🧊 Congelada |

---

## Parte 1 — O que Já Está Implementado (`v1`–`v24`)

### Base Inicial (`v1`–`v10`) — Movimentação, Combate v1, Aldeia & Persistência
- [x] **Mapa de Teste (`Workspace/MapaTeste`):** praça central, Portão Principal verde + Muralha, Monte dos Kages, Mansão Hokage, Barraca de Ramen Ichiraku, casas escaláveis, lago (`AguaLago`) com ponte, Arena de Escalada, Campo de Treinamento 7 (Torii + 3 estacas), Mirante Pagode e Cerejeiras Sakura.
- [x] **Movimentação Shinobi:** Corrida progressiva (`WASD`, *Naruto Run*), Pulo Duplo, *Dash/Shunshin* (`Q`), *WallRun* + *Wall Jump* (`F` nos pés), *LedgeVault*, *WaterWalk* (`Suimen Hokou`), Concentrar Chakra (`C`), Câmera em 5 níveis (`V`).
- [x] **Combate v1, Dummies & Persistência:** combo M1, Shuriken, Bloqueio, Clone Defensivo, Dummies (`100 HP`, `500 HP`, Contra-Ataque `250 HP`), Customização Base e **DataStore Hexagonal** (`ProfileSchema`, `PlayerDataRepository` com SessionLock, `PlayerDataService` com auto-save 120s + `BindToClose`).
- [x] **Infraestrutura de Assets:** `AnimationRegistry.luau`, `AssetRegistry.luau`, logo e ícones 2D.

### Etapa A — Máquina de Estados de Animação & Chakra Passivo (`v11`)
- [x] `AnimationStateMachine.luau` + `AnimationController.client.luau` (suporte `AnimationConstraint` + `Motor6D`, `RunService.PreSimulation`, auto-cura pós-`ApplyDescription` R15/R6).
- [x] Animações de *WallRun*, *Taijutsu*, *Defesa* e 3 selos rápidos/canceláveis em `ChargeChakra (C)`.
- [x] Dreno passivo contínuo de Chakra (`1.0/s` com `F` ativo) e alerta visual/sonoro abaixo de `20%`.

### Etapa B — Defesa no RMB, Perfect Guard & Clone Automático (`v12`)
- [x] Defesa movida para **Mouse 2 (`RMB`)** com tratamento de conflito de câmera.
- [x] **Clone das Sombras Defensivo Automático** com **2 cargas sequenciais** (`11.0s` por carga, micro-*i-frame* `0.50s`, custo 0 Chakra, decoy `0.40s` → *POOF!*) e teleporte espacial seguro de **32 studs** (`Blockcast` + fallback).
- [x] **Perfect Guard / *Parry*** (`0.22s`): anula 100% do dano/knockback sem gastar Clone e recupera `22` de Stamina (com proteção anti-spam no servidor).

### Etapa C — Hotbar Dividida, Taijutsu Leve/Pesado & Shuriken (`v13`)
- [x] **Bloco Fixo (`1/A`, `2/B`, `3/C`):**
  - `Slot 1 (A)`: Taijutsu Leve (4 golpes rápidos).
  - `Slot 2 (B)`: Taijutsu Pesado (3 golpes com chutes + *Heavy Charge* `>= 0.24s` com *Guard Break* imediato em `>= 95%`).
  - `Slot 3 (C)`: Arremessável (`ShurikenPadrao`). *(Crosshair removida na `v19` em favor do Lock-on.)*
- [x] **Bloco Reservado de Jutsus (`4–9`, `0`)** separado visualmente.

### Etapa D — Menu Inicial, Customização, Loja (Robux), Inventário & QoL (`v15`)
- [x] Menu Inicial (`MainMenuUI.client.luau`) com *Jogar*, *Customização*, *Loja (Robux)* e *Configurações* + bloqueio de inputs de gameplay.
- [x] **Inventário In-Game (`[I]`):** 6 slots equipáveis (`Cabeça`, `Tronco`, `Perna`, `Pés/Sapato`, `Arma`, `Arremessáveis`) + aba de Consumíveis.
- [x] Menu de Pausa (`[P]`) com teleportes (Praça/Arena) + Painel Debug restrito (`[F8]` para Studio/`CreatorId`).

### Etapa E — Game Feel, Áudio, Lock-on & Mini-Loops de Treino (`v16`)
- [x] *Hitstop* (`0.055s`), `ShinobiSound.luau`, VFX de impacto e **Lock-on (`Tab` / `MMB`)**.
- [x] Alvos de Shuriken no Campo de Treinamento 7, Percurso de Parkour cronometrado (6 checkpoints), Dummies com modos (`E`) e opcionais (*Shunshin Aéreo*, *Slide*, *Ninja Roll*, *Super Salto*).

### Etapa F — Sistema de Jutsus & Loadout (`v17`)
- [x] `JutsuConfig.luau` + `JutsuServer` + `JutsuController`: selos canceláveis, cooldown autoritativo (`GetServerTimeNow`), aba **Loadout** (**2 Elementos + 1 Genética**, bloqueio de troca em combate ativo).
- [x] Molde inicial: *Katon: Goukakyuu*, *Doton: Doryuheki*, *Shunshin Aprimorado*, *Futon: Reppushou*, *Sharingan* e *Byakugan*.

### Correção 1 — Polimento Pré-Expansão (`v19`)
- [x] Shuriken integrada ao **Lock-on** (sem crosshair na tela, trava automática no alvo mais próximo ao ativar Slot 3).
- [x] SFX limpos e coerentes (removido `impact_explosion_03.mp3` de Dash/Taijutsu/Bloqueio/Guard Break).
- [x] Animações `Combo1..4` refinadas e VFX exagerados removidos do Taijutsu (apenas leve poeira ao acertar).
- [x] Corrida progressiva mais gradual (`36` sem `F` / `46 studs/s` com `F`) e **Pulo Carregado** ao segurar `Espaço` (`94` sem Chakra / `116` com Chakra + pose de salto shinobi).

### Polimento UI, Customização & Assets (`v20`–`v24`)
- [x] **Customização corrigida ao vivo (`v20` & `v23`):** câmera real focada no personagem em Konoha (sem `ViewportFrame`, zoom automático Rosto/Corpo e rotação 360°), `HeadScale` travado em `1.0`, tintura de roupa sem sumir e limpeza de `Head.TextureID` / `SurfaceAppearance` para *Dynamic Heads* (zero sobreposição de rosto).
- [x] **15 Assets 2D ativos (`v21`–`v22`):** logo oficial *Red Cloud Chronicles* + 14 ícones anime (`512×512`) registrados em `AssetRegistry.luau` e exibidos no Menu Inicial, HUD e Hotbar.
- [x] **HUD de Gameplay Limpa (`v20` & `v24`):** removidos painel guia `[H]` e indicadores de teste (`PARADO/ANDANDO`, `CHAKRA PÉS`, `CÂMERA`); aba **`COMANDOS`** adicionada em **Configurações** (Menu Inicial e Pausa `[P]`); retrato `HeadShot` + nome do usuário no status; barra de **Stamina amarela**; barra inferior em **3 blocos separados só de ícones** (`[Q | Clone]` ✦ `[1 | 2 | 3]` ✦ `[4..9, 0]`).

---

## Parte 2 — Implementação Incremental (Ordem Lógica: `G0 → J`)

### Etapa G0 — Fundação RPG Base *(Próxima — Só o Essencial para Não Migrar Saves Depois)*
> **Objetivo:** preparar `ProfileSchema`, atributos, requisitos de equipamentos e infraestrutura leve em cima da `v24` antes de adicionar inimigos, missões ou mapas novos.

- [x] **Campos de RPG no `ProfileSchema` (`MaxLevel = 300`):**
  - [x] `Level` (`1`–`300`), `XP`, `Ryo`, `ShinobiRank` (*Estudante da Academia → Genin → Chūnin → Jōnin → ANBU/Sannin*), `StarterClass` e `StatPoints`.
  - [x] Campos extensíveis reservados (sem lógica pesada ainda): `Mastery` (por skill/elemento), `UnlockedElements`, `PityCounters`, `Titles`, `EquippedTrunfo` (*Kuchiyose/Modo/Selo*).
- [x] **5 Atributos Base + Aba "Status / Ninja" no Inventário `[I]`:**
  - [x] **Ninjutsu:** dano de jutsus e leve redução de custo/cooldown.
  - [x] **Taijutsu:** dano dos pacotes `A/B` (Leve, Pesado e *Heavy Charge*).
  - [x] **Chakra:** máximo da barra de Chakra e regeneração ao segurar `C`.
  - [x] **Agilidade / Stamina:** máximo/regen de Stamina e leve bônus na corrida.
  - [x] **Vitalidade:** HP máximo e menor tempo de atordoamento ao sofrer *Guard Break*.
- [x] **Equipamentos com Stats & `Requirements` (`InventoryConfig.luau`):**
  - [x] Campos opcionais `StatsBonus` e `Requirements` (`MinLevel`, `Taijutsu`, `Ninjutsu`, `Chakra`, `Agilidade`, `Vitalidade`) validados autoritativamente no servidor.
  - [x] UI do `[I]` exibe requisitos (verde cumprido / vermelho pendente) e trava o botão **Equipar** se faltar nível/pontos.
  - [x] Se um *reset* de atributos deixar algum item inválido, desequipar automaticamente para o inventário (sem perder o item).
- [x] **Tags Extensíveis de Arquitetura (`JutsuConfig` / `InventoryConfig` / `LineageConfig`):**
  - [x] `SourceTag` (`Base`, `LojaRyo`, `MissaoEndgame`, `BossDrop`, `LojaRobux`).
  - [x] `ElementType` preparado para `Inton` (Yin), `Yōton` (Yang), `Onmyōton` (Yin-Yang) e sub-elementos futuros + `StatusTag` para Reações Elementais.
  - [x] Suporte opcional a `TradeOff` (orçamento de poder para evitar *endgame* idêntico) e tags de estilo/arma (`Kenjutsu`, `Bōjutsu`, `Correntes`, `Fūinjutsu`, `Juinjutsu`).
- [x] **Infraestrutura de Libs Leves (`ReplicatedStorage/Shared`):**
  - [x] Utilitário leve de limpeza de recursos (`RpgUtils.luau`) instalado em `Shared`.

---

### Etapa G1 — Progressão Inicial, Classes & Maestria por Uso
> **Objetivo:** dar vida à evolução do personagem do Nível 1 ao 25 com maestria real nas skills já existentes.

- [x] **Estado Inicial — `Estudante da Academia` (Nv. 1–10):**
  - [x] Atributos equilibrados e acesso ao kit base (`Estilo Konoha`, `Shuriken`, `Clone Defensivo` e 1º jutsu molde).
- [x] **Promoção para `Genin` & Escolha de Especialização (`StarterClass`):**
  - [x] Não trava elementos nem genética; concede bônus iniciais, 1 passiva e 1 item/pergaminho inicial.
  - [x] **Base inicial (3 classes):** *Especialista em Taijutsu*, *Mestre de Ninjutsu* e *Shinobi de Armamento*.
  - [x] *(Reservado para expansão)*: *Especialista em Genjutsu* (sinergia Yin) e *Ninja Médico / Suporte* (sinergia Yang).
- [x] **Maestria por Uso (Skills & Elementos):**
  - [x] Barra própria de maestria ao acertar alvos válidos com Taijutsu (`A/B`), Arremessável (`C`) ou Jutsu.
  - [x] Melhorias progressivas por nível de maestria (dano, custo, cooldown e modificadores simples).
- [x] **Exame de Afinidade Elemental (Nv. 15–25):**
  - [x] Desbloqueia o **1º Slot de Elemento** (Tier 1 base: `Katon`, `Suiton`, `Raiton`, `Futon` ou `Doton`).
  - [x] Elementos desbloqueados ficam salvos permanentemente e podem ser trocados fora de combate no `[I]`.

---

### Etapa G2 — Loop Jogável Completo na Aldeia *(Sem Expandir Mapa)*
> **Objetivo:** testar 100% do loop de RPG dentro da Aldeia da Folha / Campo de Treinamento 7 antes de abrir o mundo grande.

- [x] **1 Molde de Inimigo com IA (reutilizável no mundo aberto):**
  - [x] Estados: *Patrulha → Perseguição → Ataque (combo 2–3 hits) → Defesa ocasional → Morte → Respawn*.
  - [x] Drop autoritativo de **XP + Ryō** com feedback visual/sonoro (orbe/pergaminho coletável).
- [x] **NPC Instrutor / Sensei no Campo de Treinamento 7:**
  - [x] Entrega 3 metas iniciais (Alvos de Shuriken, Parkour e Inimigo molde).
  - [x] Permite abrir o quadro de missões e resetar atributos pela infraestrutura G0 existente.
- [x] **Quadro de Missões Simples (Rank D / Treino):** missões repetíveis usando os sistemas existentes.
- [x] **Zona Segura na Aldeia:** bloquear dano PvP dentro da Aldeia da Folha e do Campo de Treinamento 7.
- [x] **Kit Base de VFX & Animações Prontas (Zero Autoria):**
  - [x] Molde preparado com pooling estrutural mínimo, orbe visual e limpeza de instâncias após respawn.
- [x] **Higiene Pré-Etapa G:** compatibilidade preservada para `LockOnController`, checkpoints do Parkour e alvos.

---

### Etapa G — Expansão do Mundo Aberto (Temática Naruto)
> **Objetivo:** ampliar o cenário mantendo a fluidez da base e o loop jogável da G2.

- [x] **Floresta Densa Navegável:** árvores gigantes e galhos largos com *collision* limpa para `WallRun`, *JumpCharge* e saltos entre galhos.
- [x] **Instâncias Icônicas de Naruto & Detalhamento:** Avenida Comercial de Konoha, **Vale do Fim** (2 estátuas monumentais + cachoeira + lago), **Aldeia da Areia / Sunagakure** (dunas, cúpulas, Torre do Kazekage, oásis) e **Floresta da Morte** (Ponte Tenchi + Torre Central).
- [x] **NPCs Vivos, Lojistas & Viagem Rápida:** Lojistas em Ryō (Teuchi Ichiraku, Tenten Armas, Mercador de Suna), NPCs de Missão Rank C/B/A/S (Kakashi, Jiraiya, Ancião do Vale) e NPCs Viajantes conectando todas as instâncias.
- [x] **Ciclo Dia/Noite & Clima** (respeitando qualidade de VFX nas Configurações) + notificação de regiões ao explorar + **Minimapa & Mapa Completo (`[M]`)**.
- [x] **Otimização:** `StreamingEnabled` ativado (`MinRadius = 128`, `TargetRadius = 384`) + tags via `CollectionService`.
- [x] **Inimigos Shinobi Articulados & Monstros (`ShinobiNpcFactory`):** todos os inimigos e bosses em Rig R6 articulado (`Motor6D`) com visuais temáticos, ataques rápidos/fortes, Shuriken, Jutsus reais e monstros (*Lobo Sombrio*, *Bestas*, *Golem de Pedra*, *Marionete de Suna*).
- [x] **Polimento UX & Experiência Nv. 1 (`v26`–`v30`):** animações enriquecidas de Taijutsu/Carregado/Shuriken, pulos mais altos com queda lenta, controle de câmera ao arrastar LMB sem defender, Inventário `[I]` com Preview 3D de corpo inteiro + 6 caixinhas, HUD limpa sem slots vazios, progressão real desde Estudante Nv. 1 e botão *"Zerar Meu Perfil"* no Debug `[F8]`.

---

### Etapa H — Conteúdo Mid-Game (Nv. 60–180): Elementos, Genéticas Base, Clãs & Social
> **Objetivo:** consolidar variedade de builds e jogo em grupo.

- [x] **Exame Chūnin (Nv. 60–75):** desbloqueia o **2º Slot de Elemento** + **Reações Elementais** (*Condução, Combustão, Lama, Solo Quente, Vapor*).
- [x] **Despertar de Linhagem (Nv. 90–110):** libera o **Slot de Genética Especial** (estágios base, ex.: *Sharingan 1–2 Tomoe*, *Byakugan*) com evolução vinculada a metas de combate/RPG.
- [x] **Grupo / Party (2–4 jogadores):** compartilhamento de XP e **rolagem individual de drop** em bosses.
- [x] **Duelo 1v1 Aceito / Arena PvP** opcional (mantendo a Aldeia como Zona Segura).
- [x] **Itens Temáticos & Clãs:** bandanas, mantos, roupas de clã, olhos especiais em Decal PNG 512×512 e missões Rank C/B.

---

### Etapa I — Avançado, Diversidade Horizontal & Economia (Nv. 130–250)
> **Objetivo:** impedir builds idênticas e manter a economia saudável até o nível 300.

- [x] **Promoção a Jōnin (Nv. 130–160):** desbloqueia **Tier 2** — `Inton` (Yin / Genjutsu) e `Yōton` (Yang / Médico).
- [x] **Rank ANBU / Sannin (Nv. 180–230):** desbloqueia **Tier 3** (Sub-elementos & *Kekkei Genkai*) exigindo **Maestria dupla + Boss Drop**.
- [x] **4º Eixo de Build (Trunfo Ativo) & Armas/Estilos:** *Kenjutsu*, *Bōjutsu*, *Kusarigama/Correntes*, *Fūinjutsu*, *Juinjutsu*, *Kuchiyose* (Invocações) e *Modos* (*Oito Portões*, *Senjutsu*).
- [x] **Trade-offs & Variações Horizontais:** aplicar orçamento de poder em skills/genéticas fortes e *affixes*/variantes de comportamento.
- [x] **Economia *Gold Sink*:** aprimoramento de equipamentos (`+1`, `+2`...), consumíveis de alto nível, taxas de reset e re-afinidade elemental.
- [x] **Loja Premium (Robux equilibrada):** cosméticos de elite (Manto Nuvem Vermelha, cabelos/auras), `2x XP/Ryō/Drop`, *Reroll* e slots extras de loadout.
- [x] **Títulos & Badges no Roblox:** conquistas exibíveis (*"Genin da Folha"*, *"Sobrevivente do Exame Chūnin"*, *"Despertar do Sharingan"*).

---

### Etapa J — Endgame (Nv. 250–300): Bosses, *Pity*, Bijūs & Extração da Kyuubi
> **Objetivo:** entregar conteúdo de prestígio, replay e desafio máximo.

- [x] **Tier 4 (Lendários / Rank S):** `Jinton` (Poeira — *Kekkei Tōta*), `Onmyōton` (Yin-Yang), estágios finais de genética (*EMS*, *Rinnegan*), *Modo Sábio* completo e equipamentos lendários.
- [x] **Bosses de Endgame com `DropTable` & `Pity System`:** taxas percentuais reais (`0.5%–5%`), contador de tentativas / *fragmentos de chakra* salvos no `ProfileSchema` e anúncio visual/sonoro em drops raros.
- [x] **Evento / Missão Suprema — Extração da Kyuubi (9 Caudas / Kurama):**
  - [x] Drop raro do *Selo / Pergaminho de Extração* ao derrotar o Boss portador das 9 Caudas.
  - [x] Missão Rank S+ de alta complexidade (ondas, *Parries*, resistência de chakra e tempo limite).
  - [x] Tentativa de extração com baixa chance (`1%–5%` validada no servidor): **Sucesso** libera a Kyuubi + anúncio global + Badge; **Falha** consome o item e dá recompensa parcial (*XP/Ryō/fragmentos de pity*).
- [x] **Escalonamento para as demais Bijūs (1–10 Caudas):** catálogo na Parte 3.

---

## Parte 3 — Catálogo Futuro de Conteúdo *(Referência)*

### A. Pacotes de Taijutsu por Aldeia (`A + B + Carregado`)
- **Konohagakure (Folha):** equilibrado (base atual).
- **Kumogakure (Nuvem):** pressão/velocidade, *Lariat* no carregado.
- **Sunagakure (Areia):** controle/alcance curto, onda que pune recuo.
- **Kirigakure (Névoa):** emboscada/*Kenjutsu*, *Iai* com *Guard Break*.
- **Iwagakure (Pedra):** tanque/*poise*, soco sísmico em área.
- **Especiais / Clãs:** *Gōken / Oito Portões*, *Jūken* (Hyūga), *Inuzuka*, *Kawazu Kumite*.

### B. Armas Arremessáveis (`Slot C`)
- **Base:** Shuriken Padrão, Kunai Padrão, Senbon.
- **Táticas:** Kunai com Papel Bomba (*Kibaku Fuda*), Bomba de Fumaça, Bomba de Luz, *Makibishi*.
- **Especiais:** *Fuma Shuriken*, Shuriken Múltipla, Kunai de *Hiraishin*, Senbon Envenenada, Fio Ninja.

### C. Todos os Elementos & Naturezas de Chakra
- **Tier 1 (Base):** `Katon` (Fogo), `Suiton` (Água), `Raiton` (Raio), `Futon` (Vento), `Doton` (Terra).
- **Tier 2 (Especiais):** `Inton` (Yin — Genjutsu/controle), `Yōton` (Yang — Médico/vitalidade).
- **Tier 3 (Sub-elementos / *Kekkei Genkai*):** `Mokuton` (Madeira), `Hyouton` (Gelo), `Youton` (Lava), `Futton` (Vapor), `Shakuton` (Calor), `Jiton` (Magnetismo), `Bakuton` (Explosão), `Ranton` (Tempestade), `Shōton` (Cristal), `Enton` (Chama Negra), `Kōton` (Aço), `Meiton` (Escuridão), `Jinton` (Velocidade — *Raiton+Futon*).
- **Tier 4 (Endgame):** `Jinton` (Poeira — *Kekkei Tōta*), `Onmyōton` (Yin-Yang).
- **Reações Elementais (2 slots):** *Suiton+Raiton* (Condução), *Futon+Katon* (Combustão), *Doton+Suiton* (Lama), *Doton+Katon* (Solo Quente), *Katon+Suiton* (Vapor).

### D. Todas as Genéticas / Linhagens Especiais (`1 Ativa por Loadout`)
- **Linha Uchiha:** Sharingan Base (1–2 Tomoe), Sharingan Maduro (3 Tomoe), Mangekyō (*Amaterasu*, *Tsukuyomi*, *Kamui*, *Kotoamatsukami*, *Susanoo*), *Eternal Mangekyō (EMS)*, *Rinnegan / Rinne-Sharingan*.
- **Hyūga & Ōtsutsuki:** *Byakugan*, *Tenseigan*, *Jōgan*.
- **Clãs & Corporais:** *Kagemane* (Nara), *Baika* (Akimichi), *Shikotsumyaku* (Kaguya), *Aburame*, *Inuzuka*, *Yamanaka*, *Hōzuki*, *Jūgo / Selo da Terra*, *Uzumaki*, *Senju*.
- **Endgame / Especiais:** *Ketsuryūgan* (Chinoike), *Karma* (Ōtsutsuki), *Modo Sábio / Senjutsu* (Sapos / Cobras / Lesmas).

### E. Armas, Estilos Adicionais, Invocações & Modos
- **Estilos:** *Kenjutsu*, *Bōjutsu*, *Kusarigama/Correntes*, *Fūinjutsu*, *Juinjutsu*.
- **Invocações (*Kuchiyose*):** Sapos, Cobras, Lesmas, Falcões, Cães, Corvos e Tartarugas.
- **Modos & Modificadores:** *Senjutsu*, *Jinchūriki Parcial*, *Oito Portões*, *Chakra Sensorial*, *Controle Cirúrgico*, *Corpo de Selo*.

### F. Todas as Bijūs (Bestas com Cauda — 1 a 10 Caudas)
- **1 Cauda — Shukaku (*Ichibi*):** Areia / Vento / *Jiton*.
- **2 Caudas — Matatabi (*Nibi*):** Fogo Azul (*Katon*).
- **3 Caudas — Isobu (*Sanbi*):** Água (*Suiton*) / Coral.
- **4 Caudas — Son Gokū (*Yonbi*):** Lava (*Youton*).
- **5 Caudas — Kokuō (*Gobi*):** Vapor (*Futton*).
- **6 Caudas — Saiken (*Rokubi*):** Bolhas / Ácido (*Suiton*).
- **7 Caudas — Chōmei (*Nanabi*):** Vento / Voo / Pó de Escama.
- **8 Caudas — Gyūki (*Hachibi*):** Tinta / Força / Raio.
- **9 Caudas — Kurama (*Kyūbi*):** Chakra Puro / Sensorial / Fogo *(Destaque principal da Etapa J)*.
- **10 Caudas — Jūbi (*Evento Mítico Futuro*):** Todas as Naturezas / *Onmyōton*.

### G. Arquétipos Viáveis no Nível 300 *(Referência de Balanceamento)*
- **Duelista de Contra-Ataque:** *Kenjutsu/Taijutsu* + *Parry* + *Sharingan/Byakugan* + *Raiton*.
- **Controlador de Zona / Bruiser:** *Doton/Suiton* + *Reações* + *Invocação/Barreira*.
- **Assassino de Mobilidade:** *Futon/Raiton* + *Shunshin/Kamui* + *Armamento*.
- **Jinchūriki / Colosso:** *Vitalidade/Senjutsu* + *Bijū* + *Guard Break*.
- **Suporte / Tático:** *Yōton/Inton* + *Fūinjutsu* + *Invocação*.

---

## Parte 4 — Produção de Assets, Libs & Pós-Base
- [x] **Curadoria de Kits Prontos (Sem Criar do Zero):** infraestrutura `VfxKitRegistry.luau` + `BgmController.client.luau` + `tools/ASSETS_CURATION_GUIDE.md` pronta para plugar packs de *flipbooks*/*emitters* calibrados (Flipdeck / Creator Store), animações ajustadas no *Moon Animator 2* e *SFX/BGM* do Creator Hub com fallback zero-erro.
- [x] **Libs Luau recomendadas:** `Trove.luau`, `Signal.luau`, `Spring.luau` e `VfxBudget.luau` (limpeza agressiva estilo *Scythe* respeitando `VfxQuality`) instaladas em `ReplicatedStorage/Shared` e re-exportadas via `RpgUtils.luau`. *(Camada `PlayerDataRepository` já possui SessionLock + migrações v1→v3; `ProfileStore` reservado apenas se a escala multi-place pedir.)*
- [ ] **Pós-Base (Mobile/Touch):** descongelar somente após a versão de PC estar fechada.

---

## Parte 5 — Refatoração Estrutural & Alinhamento ao Blueprint 1–300 (`CONTENT_BLUEPRINT_1_300.md`)

> **Diretriz:** Execução disciplinada de **1 bloco por vez**, com arquitetura orientada a dados (`BossAndEnemyConfig.luau`) consumida por `ShinobiNpcFactory`, `SpawnService` e `DropService` sem duplicação de scripts. Ver especificação completa em [`CONTENT_BLUEPRINT_1_300.md`](./CONTENT_BLUEPRINT_1_300.md).

- [x] **Bloco 1 — Fundações & Sincronia (Core Loop Limpo):** `QuestConfig.luau` + `QuestServer` + `QuestBridge` + `QuestTrackerHUD`, `InventoryBridge` sincronizando compras em Ryō e drops de Boss direto no `[I]`, UI de NPCs unificada (`WorldNpcUI`) e remoção da aba de promoções por botão mágico em `[K]`.
- [x] **Bloco 2 — Combate PvE Real:** `CombatBridge.luau` integrando 100% dos ataques de NPCs/Bosses ao `RMB Block`, `Perfect Guard / Parry`, `Guard Break` e `Auto Shadow Clone`; interpolação suave de `Motor6D.C0`, telégrafo visual pré-golpe pesado/Jutsu e hitboxes frontais direcionais.
- [x] **Bloco 3 — Konoha Comercial & Floresta da Folha (Acabamento Visual Real):** lojas japonesas temáticas (`Tenten`, `Kakashi`, `Guia`), Quadro de Missões, calçamento/bancos, árvores gigantes com raízes radiais + escoras nos galhos, Portal Torii e placa direcional da Floresta da Folha.
- [x] **Bloco 4 — Instâncias Extras (Acabamento Visual Real):** reconstrução completa da **Floresta da Morte** (Ponte Tenchi suspensa, Portão Zona 44, Torre Central escalonada), **Vale do Fim** (estátuas esculpidas de Hashirama/Madara, cachoeira em camadas, cais com barco, 3 ilhas de combate) e **Sunagakure** (desfiladeiro, Mansão do Kazekage, casas de adobe com cúpula, oásis com palmeiras e bazar).
- [x] **Bloco 5 — Conteúdo Data-Driven 1–300, Exames & Bosses Jogáveis (`CONTENT_BLUEPRINT_1_300.md`):**
  - [x] Criar `ReplicatedStorage/Shared/BossAndEnemyConfig.luau` centralizando `PityRules` (`boss_ocular`, `boss_selos`, `boss_jinton`, `kyuubi_drop`, `kyuubi_extract`), `BaseArchetype` (6 famílias), `StyleModifier` (elementais/estilos com `StatusTag`) e `EliteAffix` (`Blindado`, `Veloz`, `Explosivo`, `Regenerativo`, `MestreParry`).
  - [x] Consumir `BossAndEnemyConfig` no `ShinobiNpcFactory` e `G2Server` para montar variantes por composição (`Família + Elemento/Estilo + Tier + Affixes`) sem duplicar scripts, com bônus de XP/Ryō e comportamentos reais (`Blindado`, `Veloz`, `Explosivo` telegraphed em `<= 30% HP` e `Regenerativo`).
  - [x] Substituir promoções/exames por encontros jogáveis reais via NPCs (`WorldNpcUI` → Kakashi, Jiraiya, Ancião do Vale): *Exame Chūnin (Nv. 60)*, *Despertar de Linhagem (Nv. 90)*, *Exame Jōnin (Nv. 130)* e *Prova ANBU/Sannin (Nv. 180)* com Examinador real em combate cronometrado.
  - [x] Implementar fases reais (`Fase 2 <= 60% HP` com invocação de 2 clones + `Fase 3 <= 25% HP` Overdrive Crítico) nos Bosses Endgame e **Evento Supremo Jogável de Extração da Kyuubi** (3 ondas de Ecos + Manifestação da Kurama + rolagem autoritativa `2.5%` / Hard Pity em `15` fragmentos).
- [x] **Bloco 6A — Sistemas Complementares de RPG (`CONTENT_BLUEPRINT_1_300.md` — Parte 5):**
  - [x] **Clima com Impacto Mecânico:** `WorldConfig.WeatherCombatEffects` + `WorldEnvironmentServer` sincronizando `WorldWeatherEffect` e `JutsuServer` aplicando bônus/penalidades elementais autoritativos (`Ensolarado` +12% Katon, `FolhasVento` +15% Futon, `Nublado` +10% Doton, `ChuvaLeve` +15% Suiton/Raiton e -8% Katon, `Neblina` +15% Inton/+12% Suiton).
  - [x] **Quadro de Caçadas (`Bounty Board`):** contratos de caçada de alto risco integrados ao `QuestConfig` / `QuestServer` / `QuestTrackerHUD` via Kakashi, Jiraiya e Ancião do Vale.
  - [x] **Simulador ANBU / Arena de Treino Espectral:** NPC `Operativo ANBU (Simulador)` no Campo de Treinamento 7 com 3 modos jogáveis sem custo de Ryō (*Treino de Parry*, *Eco Espelhado* no nível do jogador e *Boss Rush Espectral* de 3 rodadas).
- [ ] **Próximos Blocos (6B / 6C):** Expansão das novas vilas/instâncias Nv. 90–249 (*Kirigakure*, *Amegakure*, *Kumogakure*, *Iwagakure*, *País do Ferro*, *Santuários Sábios* e locais originais) e controlador unificado das **Bijūs (1–8 & 10 Caudas)** documentados em [`CONTENT_BLUEPRINT_1_300.md`](./CONTENT_BLUEPRINT_1_300.md).
