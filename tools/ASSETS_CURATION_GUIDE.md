# Guia de Curadoria de Kits Prontos & Libs Luau (Parte 4)

Fluxo padronizado para plugar **packs calibrados de VFX (Flipbooks/Emitters)**, **animações ajustadas no Moon Animator 2** e **áudios SFX/BGM do Creator Hub** no **Red Cloud Chronicles** sem precisar criar tudo do zero.

---

## 1. Kits de VFX (Flipbooks & ParticleEmitters)
- **Onde procurar:** plugins como **Flipdeck** ou packs verificados do **Creator Store** (explosões Katon, raios Raiton, respingos Suiton, poeira de impacto e fumaça de Clone/Shunshin).
- **Como plugar (2 formas suportadas por `VfxKitRegistry.luau`):**
  1. **Model/Part pronto (Recomendado):** importe o pack no Roblox Studio, crie a pasta `ReplicatedStorage/Assets/VfxKits` e nomeie o Model/Part com o mesmo ID do registro (`KatonExplosion`, `SuitonSplash`, `RaitonArc`, `FutonSlash`, `DotonDust`, `ShunshinPoof`, `ClonePoof`, `HitSpark`, `GuardBreakBurst`, `PerfectGuardFlash`, `LevelUpBurst`, `BossRareDropBeam`). Opcionalmente defina o atributo `EmitCount` em cada `ParticleEmitter`.
  2. **Flipbook direto:** cole o `rbxassetid://...` no campo `FlipbookTextureId` em `src/ReplicatedStorage/Shared/VfxKitRegistry.luau`.
- **Orçamento & Performance:** todo kit disparado por `VfxKitRegistry.SpawnKit(...)` passa automaticamente pelo **`VfxBudget.luau`** (limpeza agressiva estilo *Scythe* respeitando `VfxQuality`: Baixo `24`, Médio `64`, Alto `140` efeitos simultâneos).

## 2. Animações (Moon Animator 2 → `AnimationRegistry.luau`)
- Ajuste as animações de referência (R15/R6) no **Moon Animator 2**, publique no Creator Hub com a conta dona do jogo e cole os `rbxassetid://...` em `src/ReplicatedStorage/Shared/AnimationRegistry.luau`.
- A `AnimationStateMachine` prioriza automaticamente qualquer `AnimationTrack` publicada e mantém o fallback procedural limpo para slots ainda vazios.

## 3. SFX & BGM (Creator Hub → `AssetRegistry.luau` & `VfxKitRegistry.luau`)
- **SFX de combate/movimento:** cole os IDs licenciados em `src/ReplicatedStorage/Shared/AssetRegistry.luau` (`Sounds`).
- **BGM por região/instância:** cole os IDs em `VfxKitRegistry.BgmByRegion` (`AldeiaDaFolha`, `FlorestaDaFolha`, `ValeDoFim`, `AldeiaDaAreia`, `FlorestaDaMorte`, `BossBattle`). O `BgmController.client.luau` faz crossfade suave via `Spring` respeitando o volume das Configurações.

## 4. Libs Luau Instaladas (`src/ReplicatedStorage/Shared/`)
- **`Trove.luau`:** gerenciamento e limpeza de instâncias, conexões, threads e `BindToRenderStep` (zero memory leaks).
- **`Signal.luau`:** eventos puros em Luau com *thread recycling* (substitui `BindableEvent` com zero overhead).
- **`Spring.luau`:** mola amortecida analítica para `number` e `Vector3` (câmera, HUD, crossfade de BGM, VFX).
- **`VfxBudget.luau`:** orçamento e limpeza agressiva de VFX (estilo *Scythe*) integrado ao `VfxQuality`.
- **`RpgUtils.luau`:** fachada re-exportando todas as libs acima.
- **Persistência (`ProfileStore`):** a camada hexagonal `PlayerDataRepository.luau` + `PlayerDataService.luau` já implementa **SessionLock**, retry com backoff e migrações versionadas (`v1 → v3`). Migrar para `ProfileStore` externo só será necessário se o jogo escalar para dezenas de milhares de CCU simultâneos com trocas entre múltiplos sub-places.
