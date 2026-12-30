---
name: design-jutsu-system
description: Runbook padronizado para projetar e implementar novos Jutsus, técnicas ninja ou habilidades de Chakra no NaruGame com segurança cliente-servidor, configuração centralizada e feedback na HUD. Use quando o usuário pedir para criar ou expandir Jutsus, Chakra ou combate ninja.
---

# Padrão de Implementação de Jutsus (NaruGame)

Use esta arquitetura em 4 camadas para manter todo Jutsu modular, seguro contra exploits e fácil de balancear.

## 1. Dados Compartilhados (`src/ReplicatedStorage/`)
- Defina os atributos do Jutsu em um módulo de configuração (ex.: `JutsuConfig.luau`):
  - `Id`, `DisplayName`, `Element` (`Katon`, `Suiton`, `Raiton`, `Futon`, `Doton`, `Taijutsu`, `General`)
  - `ChakraCost`, `Cooldown`, `CastTime`, `Range`, `Damage`, `Keybind`
- Nunca espalhe constantes mágicas em vários scripts.

## 2. Contrato de Rede (`ReplicatedStorage/Remotes`)
- Use um `RemoteEvent` dedicado para solicitação de Jutsu (`CastJutsu`) e outro para replicação de efeitos visuais (`JutsuVFX`) para todos os clientes próximos.

## 3. Autoridade no Servidor (`src/ServerScriptService/`)
- Ao receber `CastJutsu(player, jutsuId, aimDirection)`:
  1. Verifique se o personagem está vivo e não está atordoado/em conjuração.
  2. Verifique `Cooldown` e `Chakra` atual no servidor.
  3. Normalize `aimDirection` e rejeite vetores inválidos (`NaN` ou magnitude zero).
  4. Desconte o Chakra, inicie o cooldown, execute a hitbox/projétil autoritativo no servidor e dispare `JutsuVFX:FireAllClients(...)`.

## 4. Feedback no Cliente (`src/StarterPlayer/StarterPlayerScripts/`)
- Dispare VFX leves (partículas, luz, projétil visual, som, pequeno ajuste de câmera) e limpe tudo com `Debris:AddItem`.
- Atualize a barra de Chakra e o cooldown visual na HUD.
- Regere e valide `NaruGame.rbxlx` usando a skill `build-narugame-rbxlx`.
