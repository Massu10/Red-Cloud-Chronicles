# Roadmap de Desenvolvimento — Red Cloud Chronicles (Roblox Mundo Aberto)

Documento vivo consolidado para acompanhar o que já foi implementado, a sequência em etapas da **base jogável** e o catálogo de expansão futura do jogo.

> **Diretriz de Plataforma:** Foco **100% em PC (teclado e mouse)** por enquanto. **Nenhum tratamento para Mobile/Touch** será implementado até o jogo estar redondo e fechado no PC.
>
> **Fluxo de Acompanhamento:** Tudo que for implementado é marcado com `[x]` imediatamente neste arquivo; qualquer problema encontrado nos testes do Roblox Player entra como item `[ ]` de correção na próxima etapa.
>
> **Estratégia Atual:** Fechar e polir 100% a **base jogável** (Etapas A → E: animações, defesa/clone, hotbar/combate, menus/customização/inventário e game feel) antes de expandir jutsus, mapas grandes, NPCs e missões.

---

## Visão Geral das Etapas

| Etapa | Foco Principal | Status |
| :--- | :--- | :--- |
| **Base Inicial (`v1`–`v10`)** | Movimentação, Combate v1, Aldeia da Folha, Customização v1 e DataStore Hexagonal | ✅ Concluída |
| **Etapa A** | Máquina de Estados de Animação (`WallRun`, `Taijutsu`, `Defesa`, Selos) + Consumo Passivo de Chakra (`F`) | ✅ Concluída (`v11`) |
| **Etapa B** | Defesa no `Mouse 2 (RMB)`, *Perfect Guard* & Clone Automático (2 Cargas + Teleporte 2x Seguro) | ✅ Concluída (`v12`) |
| **Etapa C** | Hotbar Dividida (`A/B/C` + Jutsus), Taijutsu Leve/Pesado Carregado & Shuriken com Mira (*Crosshair*) | ✅ Concluída (`v13`) |
| **Etapa D** | Menu Inicial, Customização Corrigida, Loja (`Robux`), Inventário In-Game & QoL/Debug | ✅ Concluída (`v15`) |
| **Etapa E** | Game Feel (*Hitstop*, VFX), Áudio (SFX), *Lock-on* & Mini-Loops de Treino | ✅ Concluída (`v16`) |
| **Etapa F** | Sistema de Jutsus & Loadout (2 Elementos + 1 Genética) | ✅ Concluída (`v17`) |
| **Correção 1** | Shuriken com Lock-on (sem crosshair), SFX coerentes, Taijutsu limpo, Corrida + Chakra (`F`) & Pulo Carregado | ✅ Concluída (`v19`) |
| **Etapa G** | Expansão do Mundo Aberto (Floresta, Ciclo Dia/Noite, Clima, Regiões & *Streaming*) | 🔜 Próxima |
| **Etapa H** | Progressão, Clãs, Itens Temáticos, NPCs & Missões Shinobi | ⏳ Pendente |
| **Pós-Base** | Adaptação para Mobile / Touch (após versão PC fechada) | 🧊 Congelada |

---

## Base Inicial — Já Implementado (`v1`–`v10`)

### Movimentação Shinobi, Chakra & HUD
- [x] **Mapa de Teste — Distrito Inicial da Aldeia da Folha (`Workspace/MapaTeste`)**: praça central com emblema e lanternas, Portão Principal verde + Muralha, Monte dos Kages (4 bustos), Mansão estilo Hokage, Barraca de Ramen Ichiraku, casas escaláveis, piscina/lago elevado (`AguaLago`) com ponte vermelha, Arena de Escalada, Campo de Treinamento 7 (Portal Torii + 3 estacas), Mirante Pagode e Cerejeiras Sakura.
- [x] **Andar e Correr Shinobi Progressivo (`WASD`, sem `Shift`)**: aceleração progressiva de `18` → `40` studs/s com postura **Naruto Run**, Stamina moderada (`12/s`), poeira e FOV dinâmico *(atualizado em `v14`)*.
- [x] **Pulo Duplo (`Espaço` no ar)** + **Salto Ninja**.
- [x] **Dash / Shunshin (`Q`)**: ~34 studs, postura **Naruto Run**, consome apenas Stamina (`0` Chakra), cooldown validado no servidor e VFX replicado *(atualizado em `v14`)*.
- [x] **Escalada em Paredes e Árvores (`WallRun`) + `Wall Jump` (`Espaço`)**: controle de Chakra nos pés (`F`) com consumo de Chakra reduzido em 50% (`1.0/s` passivo, `5/s` parede, `2.5–4.5/s` água) *(atualizado em `v14`)*.
- [x] **Subir Beiradas (`LedgeVault`)**.
- [x] **Andar sobre a Água (`Suimen Hokou`)**.
- [x] **Concentrar Chakra (Segurar `C`)**.
- [x] **Câmera em 5 Níveis (`V`)** + *camera shake*.
- [x] **HUD Shinobi (`ShinobiHUD`)**: barras de Vida, Chakra e Stamina, estado, cooldown do Dash, `CHAKRA PÉS [F]`, `CÂMERA [V]` e guia recolhível (`H`).

### Combate v1, Customização v1 & Persistência
- [x] **Combo básico M1 (4 golpes)** com hitboxes autoritativas no servidor, knockback e `COMBO xN` *(evoluído para Leve/Pesado/Carregado na Etapa C)*.
- [x] **Arremesso de Shuriken** *(migrado para Slot 3/C com toggle de crosshair e disparo no `Mouse 1` na Etapa C)*.
- [x] **Bloqueio / Defesa** *(migrado de `G` para `Mouse 2 / RMB` + Perfect Guard na Etapa B)*.
- [x] **Clone das Sombras Defensivo** *(evoluído para automático com 2 cargas sequenciais e teleporte 2x na Etapa B)*.
- [x] **Dummies de Treinamento**: 2x 100 HP, 1x 500 HP e 1x Contra-Ataque (250 HP).
- [x] **Customização Base** *(corrigida com Preview 3D, sem HeadScale e migrada para o Menu Inicial na Etapa D)*.
- [x] **Persistência no Servidor (`DataStore` + Arquitetura Hexagonal)**: `ProfileSchema` versionado, `PlayerDataRepository` (*SessionLock* + *retry* + fallback Studio) e `PlayerDataService` (cache RAM + auto-save 120s + `BindToClose`).
- [x] **Infraestrutura de Assets**: `AnimationRegistry.luau`, `AssetRegistry.luau`, logo oficial e ícones 2D gerados em `assets/`.

---

## Etapa A — Máquina de Estados de Animação & Controle Passivo de Chakra *(Concluída em `v11`)*

> **Objetivo da entrega:** eliminar de vez os conflitos com o `Animator` padrão para que **todas** as animações (`WallRun`, `NarutoRun`, `Taijutsu`, `Defesa`, selos) funcionem visivelmente no Roblox Player, e fechar o dreno passivo de Chakra no `F`.

- [x] **Arquitetura Única de Animação (`StateMachine`)**: criada `AnimationStateMachine.luau` + `AnimationController.client.luau` com suporte nativo a **`AnimationConstraint` + `Motor6D`** em `RunService.PreSimulation`, auto-cura pós-`ApplyDescription` (R15 e R6) e suporte híbrido a `AnimationRegistry.luau` *(atualizado em `v12`)*.
- [x] **Corrigir Animação de Corrida na Parede (`WallRun`)**: ciclo contínuo e energético de pernas, braços e tronco na parede (R15 e R6).
- [x] **Adicionar / Corrigir Animações dos Ataques Taijutsu (`Mouse 1`)**: combo 4 golpes (jab, cruzado, chute giratório 360°, finisher duplo) + `HeavyCharge` ativo na Etapa C.
- [x] **Corrigir Animação de Defesa**: postura de guarda shinobi com braços erguidos/cruzados visível enquanto defende.
- [x] **Animações de Selos de Mão Básicas**: 3 selos rápidos e canceláveis ao iniciar `ChargeChakra` (`C`) e prontos para futuros jutsus.
- [x] **Consumo Passivo Lento de Chakra com `F` Ativo**: dreno contínuo de `1.0` chakra/s com `F` ligado (reduzido em 50% em `v14`), desligando automaticamente ao zerar e sincronizando com o servidor.
- [x] **Aviso de Chakra Baixo**: pulso na borda da barra de Chakra (`< 20%` com `F` ativo), alerta `"CHAKRA BAIXO!"` / `"CHAKRA ZERADO (F OFF)"` e aviso sonoro sutil na `ShinobiHUD`.

---

## Etapa B — Defesa no `Mouse 2 (RMB)`, *Perfect Guard* & Clone Automático (2 Cargas) *(Concluída em `v12`)*

> **Objetivo da entrega:** combate defensivo fluido no mouse, *parry* recompensador e Clone das Sombras 100% automático com 2 cargas e teleporte espacialmente seguro.

- [x] **Mover Defesa/Bloqueio de `G` para `Mouse 2 (RMB)`**:
  - Conflito com a rotação de câmera padrão (`CameraType.Custom`) tratado via `isPointerOverInteractiveGui` para garantir defesa responsiva em combate.
  - Todos os textos da `ShinobiHUD` e guia `[H]` atualizados de `G` para `RMB`.
- [x] **Clone das Sombras Defensivo Automático com 2 Barrinhas (Cargas)**:
  - Sempre armado automaticamente (tecla `R` liberada para uso futuro).
  - Ao defender no `RMB` e receber um golpe, dispara automaticamente anulando o dano, deixando um **clone visual do personagem por `0.40s`** antes de virar fumaça (*POOF!*) e teleportando o jogador para uma posição segura.
  - **Sistema de 2 Cargas na `ShinobiHUD`**: 2 barrinhas independentes/segmentadas; cada ativação consome 1 carga. Com `0/2`, o jogador fica apenas com o bloqueio normal (75% redução + consumo de Stamina) até recarregar pelo menos 1 barrinha.
  - **Recarga Sequencial**: `11.0s` por carga (recarrega uma barrinha por vez, sincronizada via `workspace:GetServerTimeNow()`).
  - **Micro-*i-frame* (`0.50s`)** após o *POOF!* para não consumir as 2 cargas no mesmo instante contra combos rápidos/área.
  - **Custo de Chakra**: `0` (as 2 barrinhas são o limitador principal).
- [x] **Dobrar a Distância do Teleporte do Clone com Validação Espacial**:
  - Distância dobrada para **`32` studs**.
  - Validação espacial com `workspace:Blockcast` no trajeto, checagem de teto/chão (`Normal.Y >= 0.65`) e `GetPartBoundsInBox` livre de colisão no destino.
  - Fallback progressivo (`1.0x`, `0.78x`, `0.56x`, `0.38x` + offset lateral seguro de `7` studs).
- [x] **Perfect Guard / Parry (`RMB`)**: janela de `0.22s` que anula 100% do dano/knockback sem gastar carga do Clone, dispara brilho metálico + `"PARRY!"` + som seco e recupera `22` de Stamina.

---

## Etapa C — Hotbar Dividida, Combate Base Personalizável & Shuriken com Mira *(Concluída em `v13`)*

> **Objetivo da entrega:** barra inferior definitiva (`1`–`9`, `0`) dividindo Combate Base (`A/B/C`) de Jutsus (`4`–`9`, `0`), Taijutsu Leve/Pesado com *Heavy Charge* (*Guard Break*) e Shuriken com *crosshair*.

- [x] **Hotbar Inferior (`1`–`9`, `0`) com Divisão Visual**:
  - **Bloco Fixo de Combate Base (3 slots — `1/A`, `2/B`, `3/C`)**:
    - **Slot 1 (`A`) — Taijutsu Fraco (Leve)**: combo rápido de 4 golpes, menor dano por hit, menor consumo de Stamina e menor *recovery*.
    - **Slot 2 (`B`) — Taijutsu Forte (Pesado)**: combo potente de 3 golpes **com chutes**, dano e Stamina maiores + **Ataque Carregado** (segurar `Mouse 1` `>= 0.24s`; dano proporcional à carga validado no servidor; **carga completa `>= 95%` quebra a guarda / *Guard Break* imediatamente** com stun autoritativo).
    - **Regra de Pacote (A + B)**: estrutura `FightingStyles` em `CombatConfig.luau` (`KonohaBase`) preenche automaticamente os slots `1` e `2`.
    - **Slot 3 (`C`) — Arremessável (`ShurikenPadrao`)**: *toggle* na tecla `3` ou clique; **ativa automaticamente a mira (*crosshair*)** alinhada ao centro exato da tela (`ViewportPointToRay`). `Mouse 1` lança a Shuriken na mira, `Mouse 2` continua Defesa/Bloqueio, e desativar remove a mira e volta ao último slot de Taijutsu.
  - **Bloco Reservado de Jutsus (`4`–`9`, `0`)**: separado visualmente por divisor vertical na barra inferior, pronto para receber Jutsus na Etapa F.
  - Arquitetura pronta para trocar o Estilo de Luta (A+B) e o Arremessável (C) pelo Inventário.

---

## Etapa D — Menu Inicial, Customização Corrigida, Loja (`Robux`), Inventário & QoL *(Concluída em `v15`)*

> **Objetivo da entrega:** ciclo completo de menus (Menu Principal → Customização corrigida / Loja / Configurações → Gameplay com Inventário e Pausa).

- [x] **Tela Inicial Básica (Menu Principal)** (`MainMenuUI.client.luau`) com **4 botões**:
  1. **`Jogar` / `Play`**: fecha o menu, restaura câmera/controles e exibe a `ShinobiHUD`.
  2. **`Customização`**: acessada **apenas pelo Menu Inicial** por enquanto.
  3. **`Loja` / `Shopping`**: catálogo Robux via `MarketplaceService` (`InventoryConfig` + `InventoryShopServer`).
  4. **`Configurações`**: volume SFX, sensibilidade do mouse, qualidade de VFX (`Alto`/`Médio`/`Baixo`) e resumo de teclas.
  - **Bloqueio de Input nos Menus**: bloqueia inputs de gameplay (`WASD`, `M1`, `RMB`, `Q`, `F`, `C`, `V`, `1`–`0`) e libera o cursor do mouse (inclusive em 1ª pessoa) enquanto qualquer menu estiver aberto.
- [x] **Remover atalho `[K]` in-game**: removido da `CharacterCustomizationUI` e da `ShinobiHUD` / guia `[H]`.
- [x] **Corrigir Layout & Bugs da Customização**:
  - Painel centralizado em 2 colunas com **preview 3D ao vivo (`ViewportFrame`)** giratório/arrastável ao lado das opções.
  - **Opção de tamanho da cabeça (`HeadScale`) removida** na UI e forçada para `1.0` no servidor.
  - **Sobreposição de Rosto corrigida**: limpa `CustomFaceGui`/`CustomFacePlate` e oculta `Decal`s anteriores no `Head`.
  - **Sobreposição de Cabelo corrigida**: oculta acessórios originais e destrói `CustomHair` anterior antes de aplicar o novo.
  - **Roupa sumindo ao mudar cor corrigida**: preserva `ShirtTemplate`/`PantsTemplate` e aplica tintura via `Shirt.Color3`/`Pants.Color3`.
- [x] **Botão de Inventário In-Game (na `ShinobiHUD` — `INVENTÁRIO [I]`)**:
  - 6 slots equipáveis (`Cabeça`, `Tronco`, `Perna`, `Pés/Sapato`, `Arma`, `Arremessáveis`) com visuais leves e integração com a Hotbar.
  - Aba de **Consumíveis** (`Pílula de Chakra`, `Pílula de Stamina`, `Ramen Ichiraku`) com restauração autoritativa no servidor.
- [x] **Qualidade de Vida / Testes**:
  - Menu de pausa (`MENU [P]`) com **Continuar**, **Teleportar: Praça Konoha**, **Teleportar: Arena de Treino** e **Voltar ao Menu Inicial**.
  - **Painel Debug restrito (`[F8]` / botão na Pausa)** ativo apenas em `RunService:IsStudio()` ou para o dono (`game.CreatorId`), validado no servidor: encher Vida/Chakra/Stamina, resetar Dummies e alternar Dia/Noite.

---

## Etapa E — Game Feel, Áudio (SFX), *Lock-on* & Mini-Loops de Treino *(Concluída em `v16`)*

> **Objetivo da entrega:** fechar o polimento da base jogável no PC com impacto tátil, som, trava de alvo e desafios curtos de treino no mapa.

- [x] **Hitstop (congelamento de frame `0.055s`)** em golpes fortes (4º hit, *Heavy Charged*, *Guard Break*), congelando brevemente pose/track em `AnimationStateMachine`.
- [x] **SFX Shinobi (`ShinobiSound.luau`)**: *poof* do Clone e Shunshin, zumbido em loop de carga de Chakra (`C`), passos rápidos, passos na água, assobio/acerto da Shuriken, impacto de Taijutsu/Defesa/Parry/Guard Break, vento do pulo duplo, slide, super salto, lock-on e checkpoints (respeitando `SfxVolume`).
- [x] **VFX de Impacto**: flash branco rápido no alvo acertado, *telegraph* de contra-ataque e anel de poeira no chão em golpes fortes.
- [x] **Lock-on (Foco no Alvo)** (`LockOnController.client.luau`) com `Tab` ou `MMB` (retículo 3D giratório + câmera assistida + orientação suave de ataques).
- [x] **Alvos de Shuriken** no Campo de Treinamento 7 (`AlvosShuriken` / `ShurikenTarget_1..5`) com pontuação `"NA MOSCA! +100"` / `"ALVO! +50"` para testar mira (`Slot 3` + `Mouse 1`).
- [x] **Percurso de Parkour Cronometrado** (`PercursoParkour` / `ParkourCP_0..5` + `ParkourController.client.luau`) passando por Arena de Escalada + plataformas aéreas + Lago (`WallRun`, `WaterWalk`, `LedgeVault`, `Dash`) com cronômetro e recorde da sessão.
- [x] **Dummy de Treino com Modos (`E`)**: `ProximityPrompt` nos Dummies alternando `Normal` → `Defendendo (Testar Guard Break)` → `Contra-Ataque` → `Resetar Vida`.
- [x] **Opcionais de Movimentação**: *Shunshin Aéreo* (`Q` no ar), *Slide* (`Ctrl`), *Ninja Roll* na aterrissagem de quedas altas e *Super Salto Carregado* (`C + Espaço`).

---

## Etapa F — Sistema de Jutsus & Loadout (2 Elementos + 1 Genética) *(Concluída em `v17`)*

- [x] **Arquitetura de Jutsus (`JutsuConfig.luau` + `JutsuServer.server.luau` + `JutsuController.client.luau`)**: selos de mão curtos e canceláveis (por bloqueio, dano ou cancelamento manual), custo de Chakra, cooldown autoritativo (`GetServerTimeNow`), tag elemental/genética e VFX/SFX anime replicados.
- [x] **Regra de Loadout (Aba `Loadout` no Inventário `[I]`)**: **2 Elementos equipados** (`Katon`, `Suiton`, `Raiton`, `Futon`, `Doton`) + **1 Genética Especial ativa** (`Nenhuma`, `Uchiha`, `Hyūga`, `Uzumaki`) definem o *pool* de jutsus atribuíveis à área reservada da Hotbar (`4`–`9`, `0`). Troca bloqueada durante combate ativo (`5.0s`).
- [x] **Molde Inicial da Base (4 primeiros + 2 demonstrações de Genética)**:
  - Projétil em Área: *Katon: Goukakyuu no Jutsu* (Bola de Fogo — explosão em área `9.5` studs)
  - Defesa/Barreira: *Doton: Doryuheki* (Muro de Terra sólido subindo do chão por `7.5s`)
  - Mobilidade: *Shunshin no Jutsu Aprimorado* (teleporte direcional seguro de `42` studs)
  - Controle/Utilidade: *Futon: Reppushou* (Palma de Vento em cone frontal com empurrão forte)
  - Genéticas base: *Sharingan: Visão Aguçada* (`Uchiha`) e *Byakugan: Pulso de Chakra* (`Hyūga`)

---

## Correção 1 — Polimento de Shuriken, Áudio (SFX), Taijutsu, Corrida & Pulo Carregado *(Concluída em `v19`)*

> **Objetivo da entrega:** corrigir e refinar todos os pontos levantados nos testes até a `v17` antes de expandir o mapa na Etapa G.

- [x] **Shuriken sem Mira (*Crosshair*) — Integrada ao Lock-on (`Tab` / `MMB`)**:
  - Crosshair removida da tela (`ShinobiHUD`) e badge do Slot `3` atualizado para `LOCK`.
  - Ao ativar o Slot `3` (Shuriken), dispara `LockOnRequestEvent("Acquire")` para travar no alvo mais próximo automaticamente e lança direto no alvo travado (ou à frente se não houver alvo).
- [x] **Corrigir Sons (SFX) do Dash e Golpes (`ShinobiSound.luau`)**:
  - `impact_explosion_03.mp3` removido de todo o catálogo (`Dash`, `Taijutsu`, `Block`, `GuardBreak`) e substituído por efeitos secos e coerentes.
- [x] **Melhorar Animações dos Combos Leve/Pesado & Limpar VFX Excessivos**:
  - Animações `Combo1..4` refinadas na `AnimationStateMachine` (movimentos mais fluidos e chute alto limpo sem giro descontrolado).
  - Arcos neon/vento e faíscas exageradas removidos dos golpes Taijutsu, mantendo apenas um **leve impacto de poeira** ao acertar.
- [x] **Corrida Progressiva Mais Lenta + Bônus de Velocidade com Chakra Ativo (`F`)**:
  - Rampa de aceleração mais gradual (`Delay = 0.70s`, `RampTime = 1.85s`).
  - Velocidade final aumentada de `36` para **`46` studs/s** quando o Controle de Chakra (`F`) está ativo.
- [x] **Pulo Aprimorado com Animação, Bônus de Chakra (`F`) & Barra de Carga ao Segurar `Espaço`**:
  - **Pulo com Chakra ativado (`F`)**: pose atlética de salto shinobi (`ChakraJump`) + pulo mais alto (`76` rápido / até `116` carregado).
  - **Barra de Carga de Pulo (segurar `Espaço`)**: funciona com e sem Chakra (`F`) via `JumpChargePanel` + agachamento progressivo (`JumpCharge`), saltando até `94` (sem Chakra) ou `116` (com Chakra) ao encher a barra.

---

## Etapa G — Expansão do Mundo Aberto (Temática Naruto)

- [ ] **Floresta Densa Navegável** com árvores gigantes e galhos largos para saltar de árvore em árvore.
- [ ] **Ciclo Dia/Noite & Clima** + notificação de regiões ao explorar.
- [ ] **Otimização de Mundo Aberto**: `StreamingEnabled` e tags via `CollectionService`.

---

## Etapa H — Progressão, Clãs, Itens Temáticos, NPCs & Missões

- [ ] **Itens Temáticos Naruto na Customização/Inventário**: bandanas, mantos (incluindo Nuvem Vermelha), roupas de clã e olhos especiais.
- [ ] **Sistema de Clãs & Afinidades Elementais** integrado ao Loadout e `ProfileSchema`.
- [ ] **NPCs & Missões Shinobi** (Rank D, C, B, A — exploração, entrega, treino e combate).

---

## Catálogo Futuro de Conteúdo *(Referência para Expansão — Não entra na entrega imediata da base)*

### A. Pacotes de Taijutsu por Aldeia (Slots A + B + Ataque Carregado)
- **Konohagakure (Folha) — Base / Equilibrado**:
  - *A (Leve):* jabs rápidos, diretos e chute baixo no 4º hit.
  - *B (Pesado):* ganchos, joelhada e chute alto giratório com *knockback*.
  - *Carregado:* soco reto com *dash punch* e *Guard Break* na carga máxima.
- **Kumogakure (Nuvem) — Pressão & Velocidade**:
  - *A (Leve):* cotoveladas e jabs curtos de cadência altíssima.
  - *B (Pesado):* chutes angulados e *uppercut* com lançamento vertical leve.
  - *Carregado:* *Lariat* em avanço linear com alto impacto na guarda.
- **Sunagakure (Areia) — Controle & Alcance Curto**:
  - *A (Leve):* golpes secos e fintas curtas com *recovery* limpo.
  - *B (Pesado):* varreduras e chutes pesados que empurram e quebram ritmo.
  - *Carregado:* impacto de palma/areia com onda curta que pune recuo.
- **Kirigakure (Névoa) — Emboscada & *Kenjutsu***:
  - *A (Leve):* cortes/golpes rápidos de curto alcance com *step* lateral.
  - *B (Pesado):* estocada forte e corte descendente com *hitstop* alto.
  - *Carregado:* saque/avanço (*Iai*) com *Guard Break* na carga máxima.
- **Iwagakure (Pedra) — Tanque & *Guard Break***:
  - *A (Leve):* golpes cadenciados com maior resistência a interrupção (*poise*).
  - *B (Pesado):* marretadas, chutes de solo e *knockback* pesado.
  - *Carregado:* soco sísmico em área frontal ampla com *Guard Break* garantido.
- **Estilos Especiais / Clãs**: *Gōken / Oito Portões* (Lee/Guy), *Jūken* (Hyūga), *Inuzuka* e *Kawazu Kumite*.

### B. Armas Arremessáveis (Slot C)
- **Base / Padrão**: *Shuriken Padrão* *(base atual)*, *Kunai Padrão*, *Senbon* (cadência alta/rajada).
- **Táticas & Controle de Área**: *Kunai com Papel Bomba (Kibaku Fuda)*, *Bomba de Fumaça (Kemuridama)*, *Bomba de Luz (Hikari dama)*, *Makibishi* (estrepes com *slow*).
- **Pesadas & Especiais**: *Fuma Shuriken*, *Shuriken Múltipla / Leque (Itachi)*, *Kunai de Hiraishin (teleporte)*, *Senbon Envenenada (Sunagakure)*, *Fio Ninja (Shuriken + Wire)*.

### C. Jutsus por Natureza de Chakra
- **Katon (Fogo)**: *Goukakyuu no Jutsu*, *Housenka no Jutsu*, *Karyuu Endan*, *Haisekishou*, *Goryuuka no Jutsu*, *Gouka Mekkyaku*.
- **Suiton (Água)**: *Suijinheki*, *Mizurappa*, *Suidanha*, *Suiryuudan no Jutsu*, *Suigetsu / Poça de Água*, *Mizu Bunshin*, *Kirigakure no Jutsu*.
- **Raiton (Raio)**: *Chidori / Raikiri*, *Raiton Chakra Mode (Buff)*, *Gian*, *Chidori Nagashi*, *Kuropansa / Raio Teleguiado*, *Raikyuu*.
- **Futon (Vento)**: *Reppushou*, *Kamaitachi*, *Shinkuha*, *Daitoppa*, *Rasengan*, *Futon: Rasenshuriken*.
- **Doton (Terra)**: *Doryuheki*, *Shinju Zanshu*, *Doryuudan*, *Gansho / Armadura de Rochas*, *Iwagakure / Tremor Local*, *Otoshi Buta*.
- **Sem Elemento / Utilidade**: *Kage Bunshin (Ofensivo)*, *Kawarimi (Manual)*, *Shunshin Aprimorado*, *Shōsen Jutsu (Cura Básica)*, *Supressão de Chakra (Stealth)*.
- **Genjutsus**: *Flash de Desorientação*, *Nehan / Sono Curto*, *Miragem de Clone*, *Prisão de Som / Ilusão em Área*.

### D. Genéticas / Linhagens Especiais (1 Ativa por Loadout)
- **Linha Uchiha (Oculares & Evoluções)**:
  - *Sharingan Base (1–2 Tomoe)*
  - *Sharingan Maduro (3 Tomoe)*
  - *Mangekyō Sharingan — Amaterasu*
  - *Mangekyō Sharingan — Tsukuyomi*
  - *Mangekyō Sharingan — Kamui*
  - *Mangekyō Sharingan — Kotoamatsukami*
  - *Mangekyō Sharingan — Susanoo (estágios)*
  - *Eternal Mangekyō Sharingan (EMS)*
  - *Rinnegan / Rinne-Sharingan*
- **Linha Hyūga & Otsutsuki**: *Byakugan*, *Tenseigan*, *Jōgan*.
- **Kekkei Genkai Elementais**: *Mokuton (Madeira)*, *Hyouton (Gelo)*, *Youton (Lava)*, *Futton (Vapor)*, *Shakuton (Calor)*, *Jiton (Magnetismo)*, *Bakuton (Explosão)*, *Ranton (Tempestade)*, *Shotō (Cristal)*, *Jinton (Poeira)*.
- **Clãs & Genéticas Corporais/Táticas**: *Kagemane (Nara)*, *Baika (Akimichi)*, *Shikotsumyaku (Kaguya)*, *Aburame (Kikaichū)*, *Inuzuka*, *Yamanaka*, *Hōzuki (Hidratação)*, *Jugō / Selo da Terra*, *Uzumaki (Vitalidade & Selos)*, *Senju (Vitalidade Base)*.
- **Variações / Endgame**: *Ketsuryūgan (Chinoike)*, *Karma (Selo Otsutsuki)*, *Modo Sábio (Sapos / Cobras / Lesmas)*.

---

## Produção de Assets, Áudio, Cosméticos & Libs *(Curto e Médio Prazo)*

> **Regra de Fidelidade & Segurança (Roblox):** manter estética fiel ao universo Naruto (shinobi, selos, nuvem vermelha, bandanas, dojutsu, mantos) usando apenas **assets originais ou livres de copyright** (nunca ripados de jogos oficiais para evitar DMCA).

### Curto Prazo *(Concluído na Correção 1 — `v19`)*
- [x] **SFX Limpos e Coerentes** (`ShinobiSound.luau`): sons de explosão substituídos por efeitos secos compatíveis para Dash, Taijutsu Leve/Pesado, Bloqueio e Guard Break (pronto para receber `rbxassetid://` reais no `AssetRegistry.luau`).
- [x] **VFX de Combate Limpos**: removido excesso visual nos golpes Taijutsu, mantendo apenas leve impacto de poeira ao acertar.

### Médio Prazo *(Durante Etapas G e H — Salto de Qualidade Anime)*
- [ ] **Pacote de Animações R15 Reais (`AnimationRegistry.luau`)**: importar/criar no Moon Animator 2 ou Blender/Mixamo/Cascadeur e colar `rbxassetid://` para `NarutoRun`, `WallRun`, `ChakraJump`, `Slide`, `NinjaRoll`, `LightCombo 1..4`, `HeavyCombo 1..3`, `HeavyCharge`, `BlockIdle`, `Parry`, `ShurikenThrow` e 3–6 **Selos de Mão**.
- [ ] **Pacote de Áudio Real no Creator Hub (`AssetRegistry.luau`)**: *whoosh* de Shunshin, *poof* clássico de Clone, impactos secos de Taijutsu, *clang* de Parry, *clap* de selos, sons elementais (`Katon`/`Doton`/`Futon`/`Suiton`/`Raiton`), ativação ocular (`Sharingan`/`Byakugan`) e 2 trilhas BGM (Aldeia da Folha + Combate).
- [ ] **Texturas VFX Anime (`Flipbooks` / `ParticleEmitter` / `Beam`)**: fumaça cel-shaded, chamas Katon, anéis de vento Futon, raios Raiton, poeira leve e pétalas de Sakura.
- [ ] **Cosméticos 3D & Roupas 2D (`MeshPart` / `Accessory` / `Decal` PNG)**:
  - Bandanas com placa metálica, 10–15 cabelos anime 3D, manto gola alta com **Nuvens Vermelhas**, colete Chunin/Jounin, sandálias shinobi, pergaminho/espadas nas costas.
  - Rostos e olhos especiais em **`Decal` PNG transparente (512×512)** na `Head` (garante renderização 100% no Preview 3D `ViewportFrame` além de Sharingan/Byakugan/Rinnegan).
- [ ] **Bibliotecas Luau Recomendadas para Escala (Etapas G/H)**: avaliar adoção de **`Trove`/`Janitor`** (limpeza padronizada de instâncias/conexões), **`Signal`** (eventos internos sem `BindableEvent`), **`Spr`** (física de mola para UI/câmera anime) e, se necessário em produção massiva, **`ProfileStore`**.

---

## Pós-Base (Somente após o jogo estar redondo no PC)
- [ ] **Adaptação para Mobile / Touch**: botões na tela via `ContextActionService` e ajustes de HUD para telas pequenas *(adiado intencionalmente até finalizar a versão de PC)*.
