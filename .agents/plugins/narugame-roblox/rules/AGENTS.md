# Red Cloud Chronicles — Regras do Projeto e Roteamento Econômico de Agentes/Modelos

Este repositório desenvolve **Red Cloud Chronicles**, um **jogo de mundo aberto no Roblox com temática de Naruto**, construído com arquitetura modular hexagonal em `src/` e empacotado em `NaruGame.rbxlx` / `NaruGame.rbxl` via `tools/build_rbxlx.py` + `tools/rbxl_writer.py`.

## Padrões Técnicos Obrigatórios (Roblox / Luau)

1. **Autoridade no Servidor**: Dano, consumo de Chakra/Stamina (incluindo dreno passivo no `F`), cargas/cooldowns do Clone, compras (`MarketplaceService`), inventário, clãs e progressão devem ser validados no servidor (`ServerScriptService`). O cliente (`StarterPlayerScripts`) cuida de input, previsão visual, câmera, animações, VFX, SFX e HUD.
2. **Arquitetura Hexagonal & Modularidade**: Use `src/ReplicatedStorage/Shared/` para domínio/contratos (`ProfileSchema`, `RemotesRegistry`, `AnimationRegistry`, `AssetRegistry`), `src/ServerScriptService/Core/` para persistência (`PlayerDataRepository`, `PlayerDataService`) e prefira módulos coesos (200–500 linhas) em vez de monólitos gigantes (reduz bugs e economiza tokens!).
3. **Luau Moderno & Zero Leaks**: Use `--!strict`, `task.wait`, `task.spawn`, `task.delay` (nunca `wait()`/`spawn()`). Limpe toda conexão (`CharacterAdded`, `Stepped`, `RenderStepped`, `InputBegan`, movers, `AnimationTrack`s) ao morrer, trocar personagem ou destruir UI.
4. **Performance de Mundo Aberto**: Evite loops/alocações pesadas no `RenderStepped`, use `CollectionService` para objetos interativos e mantenha geometria organizada em `Workspace/MapaTeste`.
5. **Sincronização `.rbxlx`/`.rbxl` e Publicação**: Sempre que alterar scripts em `src/` ou `tools/build_rbxlx.py`, regere e valide `NaruGame.rbxlx` com `python tools/build_rbxlx.py` (veja `build-narugame-rbxlx`). Ao concluir uma etapa pronta para teste (quando o usuário autorizar publicação), execute `python tools/publish_roblox.py`.
6. **Foco Exclusivo em PC (Sem Mobile por enquanto)**: Não implemente controles touch, botões mobile ou adaptações para celular até o jogo estar redondo no PC.

## Matriz de Especialistas e Roteamento Econômico de Modelos

Objetivo: **máxima qualidade técnica com economia de tokens**, reservando `pro` apenas para arquitetura/física/concorrência crítica e usando `flash` / `flash_lite` onde entregam a mesma qualidade por uma fração do custo:

| Tipo de Tarefa | Agente Especialista | `Model` Recomendado | Motivo (Qualidade vs. Custo) |
| :--- | :--- | :--- | :--- |
| Arquitetura hexagonal, `DataStore` (`SessionLock`), segurança anti-exploit, `MarketplaceService` | `roblox-architect` | `pro` | Evita bugs de persistência/segurança que custam caro para corrigir depois |
| Física de combate/movimento, Parry/RMB, Clone 2 cargas + teleporte espacial, Jutsus autoritativos | `naruto-combat-designer` | `pro` | Lógica complexa de máquina de estados, raycasts espaciais e rede |
| Arquitetura da `AnimationStateMachine` (`Motor6D`/R15/R6/`Animator`) | `animation-vfx-specialist` | `pro` (arquitetura) / `flash` (VFX, SFX e ajustes) | `pro` para acertar o núcleo sem conflito; `flash` para iterar VFX/SFX |
| Menus, Hotbar dividida, Customização UI, Inventário UI, `ShinobiHUD` (`TweenService`) | `ui-hud-specialist` | `flash` | Excelente em layout/UI com ~65% menos custo que `pro` |
| Inventário/equipáveis, Loadout, Loja, Clãs, NPCs, Missões, Painel Debug | `gameplay-systems-designer` | `flash` (padrão) / `pro` (economia/anti-exploit) | Iteração rápida em catálogos e fluxos de RPG |
| Level design Konoha, florestas, alvos de Shuriken, parkour e `tools/build_rbxlx.py` | `world-builder` | `flash` (pequenos ajustes) / `inherit` (novas regiões) | Ótimo equilíbrio espacial sem precisar de `pro` |
| Auditoria de código Luau, caça a memory leaks, conflitos de animação e validação `.rbxlx` | `qa-roblox-auditor` | `flash` (rotina) / `pro` (bugs críticos) | Auditoria rápida e econômica sem editar arquivos |
| Pesquisa de APIs do Roblox ou exploração do projeto | `research` | `flash` | Busca veloz e econômica |
| Tarefas mecânicas em lote (`ROADMAP.md`, tabelas simples, renomeações, resumos) | `self` ou especialista relevante | `flash_lite` | Menor latência e menor consumo de tokens |
| Ícones de Jutsus/HUD, logos, emblemas de clã e artes conceituais | `image-generator` | padrão | Geração visual dedicada |

### Regras de Economia de Tokens
1. **Edições pequenas (1–2 arquivos simples)**: faça diretamente no agente principal sem abrir subagente.
2. **Arquivos menores = menos tokens**: ao evoluir sistemas grandes (`MovementController`, `CombatController`), extraia submódulos coesos em vez de crescer arquivos de 3.000+ linhas.
3. **Paralelismo limpo**: ao delegar para múltiplos especialistas, defina contratos explícitos (nomes de atributos, Remotes e arquivos exclusivos) para evitar retrabalho.
4. **Higiene de contexto**: recomende `/compact` quando a conversa ficar muito extensa para reduzir o custo de reenvio de histórico.
