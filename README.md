# Red Cloud Chronicles — Jogo Mundo Aberto Shinobi (Roblox)

Protótipo de movimentação estilo Naruto, sistema de **Chakra & Stamina**, HUD shinobi e mapa aberto de treinamento pronto para testar no **Roblox Studio**.

## Como abrir e testar

1. Abra **[NaruGame.rbxlx](NaruGame.rbxlx)** no **Roblox Studio** (`File → Open from File...` ou dois cliques).
2. Pressione **F5 (Play)**.

## Controles Implementados

- **`W / A / S / D`**: andar
- **`Shift`**: correr (consome Stamina, abre o FOV, inclina o corpo e solta poeira nos pés)
- **`Espaço`**: pular / **Salto Ninja** (pular correndo ou segurar `Espaço` brevemente dá impulso extra com Chakra) / **Wall Jump** (durante escalada em parede)
- **`Q`**: **Dash / Shunshin** (impulso rápido com rastro de fumaça/folhas e cooldown)
- **`Shift` / `W` contra paredes ou árvores**: **Escalada em Paredes e Árvores (`WallRun`)** + **Subir Beiradas (`LedgeVault`)** automático ao atingir o topo
- **Andar sobre a Água (`Suimen Hokou`)**: entre no lago ao Norte com o Controle de Chakra ligado (`F`)
- **`C` (segurar)**: **Concentrar Chakra** (regeneração rápida com aura azul)
- **`F`**: ligar/desligar **Controle de Chakra nos Pés** (Parede/Água)
- **`V`**: alternar **Câmera Over-the-Shoulder**
- **`H`**: ocultar/mostrar o guia rápido de controles na tela

## Áreas do Mapa de Teste (`Workspace/MapaTeste`)

- **Centro (`0, 0, 0`)**: Clareira de spawn conectada por 4 trilhas
- **Norte (`LagoEPonte`)**: Piscina/lago elevado (`AguaLago`) com rampas e ponte de madeira para testar `WaterWalk`
- **Sul (`ArenaEscalada`)**: Torre de escalada (26 studs), corredor de paredes paralelas para `Wall Jump`, pilares progressivos para `Ledge Vault` e árvores gigantes com plataformas nos galhos
- **Leste (`Elevacoes`)**: Platôs, rampas e degraus de pedra
- **Oeste (`DetalhesBosque`)**: Bosque com tronco caído, árvores e pedras

## Regerar o `.rbxlx`

Após editar qualquer script em `src/` ou o gerador `tools/build_rbxlx.py`:

```powershell
python tools/build_rbxlx.py
```
