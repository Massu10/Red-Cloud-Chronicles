---
name: build-narugame-rbxlx
description: Procedimento padrão para adicionar novos scripts Luau ou áreas de mapa ao gerador tools/build_rbxlx.py, regerar NaruGame.rbxlx e validar o XML resultante. Use sempre que modificar scripts em src/ ou alterar a geometria do mapa.
---

# Build e Validação do `NaruGame.rbxlx`

Sempre que criar ou editar scripts em `src/` ou alterar o mapa em `tools/build_rbxlx.py`, siga este fluxo para manter `NaruGame.rbxlx` sincronizado e sem erros ao abrir no Roblox Studio.

## Regras de Geometria `.rbxlx`

- **Propriedades serializadas em minúsculas**: use `<Vector3 name="size">` e `<token name="shape">` (não `Size`/`Shape`).
- **`WedgePart`**: a face vertical alta fica em `+Z` local e a rampa desce em direção a `-Z`. Ao rotacionar em `Y`: `+90°` aponta a parede alta para `+X`; `180°` aponta para `-Z`.
- **`Cylinder`**: o eixo do cilindro no Roblox fica ao longo de `X`; rotacione `90°` em `Z` para deixá-lo em pé (troncos, colunas, discos horizontais).
- **Novos scripts**: registre cada novo arquivo `.luau` na função `build_rbxlx()` dentro do serviço correto (`ReplicatedStorage` -> `ModuleScript`, `ServerScriptService` -> `Script`, `StarterPlayerScripts` -> `LocalScript`).

## Passos de Execução e Validação

1. Regere o arquivo:
   ```powershell
   python tools/build_rbxlx.py
   ```
2. Valide o XML e confira que todos os scripts esperados estão presentes:
   ```powershell
   python -c "import xml.etree.ElementTree as ET; root = ET.parse('NaruGame.rbxlx').getroot(); items = root.findall('.//Item'); print('XML OK | Items:', len(items))"
   ```
3. Se o parser acusar erro de XML ou algum script novo não aparecer, corrija antes de concluir a tarefa.
4. **Publicação automática (quando `.env` estiver configurado)**: ao finalizar uma etapa/feature pronta para teste no Roblox Player, rode:
   ```powershell
   python tools/publish_roblox.py --no-build
   ```
   *(Esse comando acessa `https://apis.roblox.com` e requer rede fora do sandbox.)*
