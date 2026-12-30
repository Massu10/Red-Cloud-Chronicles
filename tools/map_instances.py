"""Construtores modulares da Avenida Comercial de Konoha e das Instâncias Extras (Vale do Fim, Sunagakure, Floresta da Morte)."""

from __future__ import annotations

import math
import random
from typing import Any

# Preenchidos por bind_api() ao ser chamado por build_rbxlx.py (evita import circular)
xml_part: Any = None
xml_model: Any = None
build_sakura_tree: Any = None
build_konoha_lantern: Any = None
build_giant_shinobi_tree: Any = None

MAT_SMOOTH_PLASTIC = 272
MAT_NEON = 288
MAT_WOOD = 512
MAT_WOOD_PLANKS = 528
MAT_SLATE = 800
MAT_CONCRETE = 816
MAT_BRICK = 848
MAT_COBBLESTONE = 864
MAT_METAL = 1088
MAT_GRASS = 1280
MAT_SAND = 1296
MAT_FABRIC = 1312

SHAPE_BALL = 0
SHAPE_BLOCK = 1
SHAPE_CYLINDER = 2


def bind_api(api: Any) -> None:
    global xml_part, xml_model, build_sakura_tree, build_konoha_lantern, build_giant_shinobi_tree
    xml_part = api.xml_part
    xml_model = api.xml_model
    build_sakura_tree = api.build_sakura_tree
    build_konoha_lantern = api.build_konoha_lantern
    build_giant_shinobi_tree = api.build_giant_shinobi_tree


def build_market_stall(
    name: str,
    x: float,
    z: float,
    yaw: float,
    awning_color: tuple[int, int, int],
    theme: str = "generic",
) -> str:
    """
    Loja / Posto shinobi coberto com arquitetura japonesa real (Bloco 3):
    - Base de pedra elevada + piso de tábuas + balcão com tampo e ripas frontais
    - Parede de fundo com prateleiras e props temáticos (armas, pergaminhos ou viagem)
    - Telhado de duas águas em WedgePart + cumeeira + ornamentos dourados
    - 4 cortinas noren pendentes, placa superior emoldurada e 2 lanternas quentes
    (A frente da loja fica voltada para +Z quando yaw = 0.)
    """
    wood = (128, 86, 52)
    wood_dark = (82, 52, 32)
    wood_counter = (154, 108, 66)
    plaster = (228, 214, 186)
    stone = (126, 128, 130)
    roof_tile = (62, 68, 76)
    gold = (228, 184, 72)
    amber = (255, 198, 96)

    parts: list[str] = [
        # Base de pedra + tablado de madeira
        xml_part(f"{name}_BasePedra", (11.6, 0.5, 6.6), (x, 0.25, z), stone, MAT_COBBLESTONE),
        xml_part(f"{name}_PisoMadeira", (10.8, 0.3, 5.8), (x, 0.65, z), wood, MAT_WOOD_PLANKS),
        # Balcão frontal com tampo saliente e ripas decorativas
        xml_part(f"{name}_BalcaoCorpo", (9.4, 2.5, 1.7), (x, 2.05, z + 1.85), wood, MAT_WOOD_PLANKS),
        xml_part(f"{name}_BalcaoTampo", (9.9, 0.34, 2.15), (x, 3.45, z + 1.9), wood_counter, MAT_WOOD),
        xml_part(f"{name}_BalcaoRipaEsq", (0.35, 2.5, 0.25), (x - 3.1, 2.05, z + 2.75), wood_dark, MAT_WOOD),
        xml_part(f"{name}_BalcaoRipaCentro", (0.35, 2.5, 0.25), (x, 2.05, z + 2.75), wood_dark, MAT_WOOD),
        xml_part(f"{name}_BalcaoRipaDir", (0.35, 2.5, 0.25), (x + 3.1, 2.05, z + 2.75), wood_dark, MAT_WOOD),
        # Parede de fundo (reboco claro + rodapé de madeira) e prateleiras
        xml_part(f"{name}_ParedeFundo", (10.2, 6.4, 0.5), (x, 4.0, z - 2.45), plaster, MAT_CONCRETE),
        xml_part(f"{name}_RodapeFundo", (10.3, 2.0, 0.6), (x, 1.8, z - 2.42), wood_dark, MAT_WOOD),
        xml_part(f"{name}_Prateleira1", (8.8, 0.28, 1.1), (x, 3.4, z - 1.75), wood, MAT_WOOD_PLANKS),
        xml_part(f"{name}_Prateleira2", (8.8, 0.28, 1.1), (x, 5.1, z - 1.75), wood, MAT_WOOD_PLANKS),
        # Pilares de canto e vigas superiores
        xml_part(f"{name}_PilarFL", (0.65, 7.2, 0.65), (x - 4.9, 4.4, z + 2.4), wood_dark, MAT_WOOD),
        xml_part(f"{name}_PilarFR", (0.65, 7.2, 0.65), (x + 4.9, 4.4, z + 2.4), wood_dark, MAT_WOOD),
        xml_part(f"{name}_PilarBL", (0.65, 7.2, 0.65), (x - 4.9, 4.4, z - 2.4), wood_dark, MAT_WOOD),
        xml_part(f"{name}_PilarBR", (0.65, 7.2, 0.65), (x + 4.9, 4.4, z - 2.4), wood_dark, MAT_WOOD),
        xml_part(f"{name}_VigaFrontal", (10.6, 0.65, 0.65), (x, 7.8, z + 2.4), wood_dark, MAT_WOOD),
        xml_part(f"{name}_VigaTraseira", (10.6, 0.65, 0.65), (x, 7.8, z - 2.4), wood_dark, MAT_WOOD),
        xml_part(f"{name}_VigaEsq", (0.65, 0.65, 5.4), (x - 4.9, 7.8, z), wood_dark, MAT_WOOD),
        xml_part(f"{name}_VigaDir", (0.65, 0.65, 5.4), (x + 4.9, 7.8, z), wood_dark, MAT_WOOD),
        # Telhado japonês de duas águas (WedgePart frente e trás + cumeeira)
        xml_part(f"{name}_TelhadoFrente", (12.4, 2.3, 4.2), (x, 9.25, z + 2.0), roof_tile, MAT_SLATE, rot=(0, 180, 0), class_name="WedgePart"),
        xml_part(f"{name}_TelhadoTras", (12.4, 2.3, 4.2), (x, 9.25, z - 2.0), roof_tile, MAT_SLATE, rot=(0, 0, 0), class_name="WedgePart"),
        xml_part(f"{name}_Cumeeira", (12.8, 0.75, 0.9), (x, 10.55, z), wood_dark, MAT_SLATE),
        xml_part(f"{name}_OrnamentoEsq", (0.7, 0.9, 0.9), (x - 6.3, 10.85, z), gold, MAT_SMOOTH_PLASTIC),
        xml_part(f"{name}_OrnamentoDir", (0.7, 0.9, 0.9), (x + 6.3, 10.85, z), gold, MAT_SMOOTH_PLASTIC),
        # Placa superior emoldurada
        xml_part(f"{name}_PlacaMoldura", (5.4, 1.5, 0.45), (x, 8.8, z + 3.2), wood_dark, MAT_WOOD),
        xml_part(f"{name}_PlacaFundo", (4.8, 1.05, 0.52), (x, 8.8, z + 3.22), awning_color, MAT_SMOOTH_PLASTIC),
        xml_part(f"{name}_PlacaOuro", (0.9, 0.7, 0.58), (x, 8.8, z + 3.24), gold, MAT_SMOOTH_PLASTIC),
        # Duas lanternas pendentes nos cantos frontais
        xml_part(f"{name}_LanternaEsq", (0.95, 1.35, 0.95), (x - 4.9, 6.7, z + 2.95), amber, MAT_NEON, shape=SHAPE_BALL, can_collide=False),
        xml_part(f"{name}_LanternaDir", (0.95, 1.35, 0.95), (x + 4.9, 6.7, z + 2.95), amber, MAT_NEON, shape=SHAPE_BALL, can_collide=False),
    ]

    # 4 cortinas Noren penduradas sob a viga frontal (CanCollide=False)
    for n_idx, dx in enumerate((-3.3, -1.1, 1.1, 3.3), start=1):
        parts.append(
            xml_part(
                f"{name}_Noren_{n_idx}",
                (1.85, 1.65, 0.14),
                (x + dx, 6.7, z + 2.55),
                awning_color,
                MAT_FABRIC,
                can_collide=False,
            )
        )

    # Props temáticos nas prateleiras e lateral
    if theme == "weapons":
        parts.extend([
            # Suporte de lâminas e pergaminhos de invocação de armas
            xml_part(f"{name}_SuporteLamina1", (3.2, 0.22, 0.3), (x - 2.2, 4.15, z - 1.65), (196, 204, 214), MAT_METAL),
            xml_part(f"{name}_SuporteLamina2", (3.2, 0.22, 0.3), (x - 2.2, 5.75, z - 1.65), (186, 194, 206), MAT_METAL),
            xml_part(f"{name}_PergaminhoArmas1", (1.6, 0.55, 0.55), (x + 2.0, 3.82, z - 1.65), (188, 52, 56), MAT_FABRIC, shape=SHAPE_CYLINDER),
            xml_part(f"{name}_PergaminhoArmas2", (1.6, 0.55, 0.55), (x + 2.0, 5.52, z - 1.65), (224, 186, 78), MAT_FABRIC, shape=SHAPE_CYLINDER),
            xml_part(f"{name}_CaixaArmas", (2.0, 1.6, 1.8), (x + 6.4, 0.8, z + 0.2), wood_dark, MAT_WOOD_PLANKS),
        ])
    elif theme == "missions":
        parts.extend([
            # Pilhas de pergaminhos de missão Rank D / C / B / A
            xml_part(f"{name}_ScrollD", (1.5, 0.52, 0.52), (x - 2.6, 3.82, z - 1.65), (78, 168, 96), MAT_FABRIC, shape=SHAPE_CYLINDER),
            xml_part(f"{name}_ScrollC", (1.5, 0.52, 0.52), (x - 0.6, 3.82, z - 1.65), (72, 146, 206), MAT_FABRIC, shape=SHAPE_CYLINDER),
            xml_part(f"{name}_ScrollB", (1.5, 0.52, 0.52), (x + 1.4, 3.82, z - 1.65), (228, 184, 72), MAT_FABRIC, shape=SHAPE_CYLINDER),
            xml_part(f"{name}_ScrollA", (1.5, 0.52, 0.52), (x + 3.2, 3.82, z - 1.65), (206, 76, 56), MAT_FABRIC, shape=SHAPE_CYLINDER),
            xml_part(f"{name}_LivroRegistro", (1.4, 0.28, 1.0), (x - 2.8, 3.76, z + 1.9), (66, 88, 118), MAT_SMOOTH_PLASTIC),
        ])
    elif theme == "travel":
        parts.extend([
            # Mapas enrolados e caixotes de suprimento de caravana
            xml_part(f"{name}_MapaEnrolado1", (2.0, 0.55, 0.55), (x - 2.0, 3.82, z - 1.65), (218, 198, 152), MAT_FABRIC, shape=SHAPE_CYLINDER),
            xml_part(f"{name}_MapaEnrolado2", (2.0, 0.55, 0.55), (x + 1.6, 5.52, z - 1.65), (72, 158, 134), MAT_FABRIC, shape=SHAPE_CYLINDER),
            xml_part(f"{name}_CaixoteViagem1", (2.0, 1.8, 2.0), (x - 6.4, 0.9, z + 0.4), wood, MAT_WOOD_PLANKS),
            xml_part(f"{name}_CaixoteViagem2", (1.6, 1.4, 1.6), (x - 6.4, 2.5, z + 0.4), wood_dark, MAT_WOOD_PLANKS),
        ])

    return xml_model(name, parts)


def build_mission_board(name: str, x: float, z: float) -> str:
    """Quadro oficial de missões de Konoha com telhadinho de telha e avisos por Rank."""
    wood_dark = (78, 50, 32)
    cork = (156, 122, 82)
    roof_tile = (62, 68, 76)
    stone = (122, 124, 126)
    parts = [
        xml_part(f"{name}_Base", (7.6, 0.5, 2.2), (x, 0.25, z), stone, MAT_COBBLESTONE),
        xml_part(f"{name}_PilarEsq", (0.55, 6.4, 0.55), (x - 3.2, 3.5, z), wood_dark, MAT_WOOD),
        xml_part(f"{name}_PilarDir", (0.55, 6.4, 0.55), (x + 3.2, 3.5, z), wood_dark, MAT_WOOD),
        xml_part(f"{name}_Moldura", (6.6, 3.6, 0.45), (x, 4.3, z), wood_dark, MAT_WOOD),
        xml_part(f"{name}_Quadro", (6.0, 3.0, 0.52), (x, 4.3, z + 0.04), cork, MAT_WOOD_PLANKS),
        # Telhado de duas águas protegendo os avisos
        xml_part(f"{name}_TelhadoF", (7.8, 1.3, 1.7), (x, 7.1, z + 0.8), roof_tile, MAT_SLATE, rot=(0, 180, 0), class_name="WedgePart"),
        xml_part(f"{name}_TelhadoT", (7.8, 1.3, 1.7), (x, 7.1, z - 0.8), roof_tile, MAT_SLATE, rot=(0, 0, 0), class_name="WedgePart"),
        xml_part(f"{name}_Cumeeira", (8.0, 0.45, 0.5), (x, 7.85, z), wood_dark, MAT_SLATE),
        # Pergaminhos afixados (Ranks D, C, B, A, S)
        xml_part(f"{name}_AvisoD", (0.95, 1.15, 0.08), (x - 2.1, 4.8, z + 0.34), (214, 236, 206), MAT_SMOOTH_PLASTIC, can_collide=False),
        xml_part(f"{name}_AvisoC", (0.95, 1.15, 0.08), (x - 0.7, 4.9, z + 0.34), (204, 224, 242), MAT_SMOOTH_PLASTIC, can_collide=False),
        xml_part(f"{name}_AvisoB", (0.95, 1.15, 0.08), (x + 0.7, 4.7, z + 0.34), (244, 232, 196), MAT_SMOOTH_PLASTIC, can_collide=False),
        xml_part(f"{name}_AvisoA", (0.95, 1.15, 0.08), (x + 2.1, 4.85, z + 0.34), (244, 212, 192), MAT_SMOOTH_PLASTIC, can_collide=False),
        xml_part(f"{name}_AvisoS", (1.2, 0.95, 0.08), (x, 3.45, z + 0.34), (236, 178, 178), MAT_SMOOTH_PLASTIC, can_collide=False),
        xml_part(f"{name}_Lanterna", (0.75, 1.0, 0.75), (x + 3.4, 6.0, z + 0.5), (255, 198, 96), MAT_NEON, shape=SHAPE_BALL, can_collide=False),
    ]
    return xml_model(name, parts)


def build_wooden_bench(name: str, x: float, z: float, yaw: float = 0.0) -> str:
    """Banco de madeira estilo vila japonesa para a avenida comercial de Konoha."""
    wood = (132, 92, 56)
    wood_dark = (84, 56, 36)
    parts = [
        xml_part(f"{name}_Assento", (5.2, 0.35, 1.6), (x, 1.45, z), wood, MAT_WOOD_PLANKS, rot=(0, yaw, 0)),
        xml_part(f"{name}_Encosto", (5.2, 1.2, 0.28), (x, 2.35, z - 0.7), wood, MAT_WOOD_PLANKS, rot=(0, yaw, 0)),
        xml_part(f"{name}_PeEsq", (0.45, 1.4, 1.3), (x - 2.0, 0.7, z), wood_dark, MAT_WOOD, rot=(0, yaw, 0)),
        xml_part(f"{name}_PeDir", (0.45, 1.4, 1.3), (x + 2.0, 0.7, z), wood_dark, MAT_WOOD, rot=(0, yaw, 0)),
    ]
    return xml_model(name, parts)


def build_desert_palm(name: str, x: float, z: float, height: float = 15.0) -> str:
    """Palmeira do oásis de Sunagakure com tronco segmentado e 6 folhas arqueadas."""
    trunk = (128, 92, 56)
    frond = (66, 128, 56)
    frond_dark = (52, 106, 46)
    parts: list[str] = [
        xml_part(f"{name}_Tronco1", (1.6, height * 0.45, 1.6), (x, height * 0.22, z), trunk, MAT_WOOD, rot=(4, 0, 5)),
        xml_part(f"{name}_Tronco2", (1.3, height * 0.40, 1.3), (x + 0.5, height * 0.60, z + 0.3), trunk, MAT_WOOD, rot=(8, 0, 9)),
        xml_part(f"{name}_Tronco3", (1.0, height * 0.25, 1.0), (x + 1.2, height * 0.88, z + 0.7), trunk, MAT_WOOD, rot=(10, 0, 12)),
    ]
    top_x, top_y, top_z = x + 1.6, height + 0.2, z + 0.9
    for f_idx in range(6):
        yaw = f_idx * 60.0
        rad = math.radians(yaw)
        fx = top_x + math.sin(rad) * 3.8
        fz = top_z + math.cos(rad) * 3.8
        parts.append(
            xml_part(
                f"{name}_Folha_{f_idx + 1}",
                (2.2, 0.35, 7.6),
                (fx, top_y - 0.6, fz),
                frond if f_idx % 2 == 0 else frond_dark,
                MAT_GRASS,
                rot=(-22.0, yaw, 0.0),
                can_collide=False,
            )
        )
    return xml_model(name, parts)


def build_suna_dome_house(name: str, x: float, z: float, radius: float = 20.0) -> str:
    """Casa tradicional de adobe com cúpula de Sunagakure (base, porta, toldo, cúpula e vigia)."""
    adobe = (206, 170, 114)
    adobe_dark = (176, 138, 86)
    wood_dark = (96, 66, 40)
    cloth = (176, 78, 46)
    glow = (255, 212, 124)
    parts: list[str] = [
        xml_part(f"{name}_Base", (radius + 3.0, 1.6, radius + 3.0), (x, 0.8, z), adobe_dark, MAT_CONCRETE),
        xml_part(f"{name}_Corpo", (radius, 11.0, radius), (x, 7.1, z), adobe, MAT_CONCRETE),
        xml_part(f"{name}_Cornija", (radius + 1.6, 1.2, radius + 1.6), (x, 12.6, z), adobe_dark, MAT_CONCRETE),
        xml_part(f"{name}_Cupula", (radius * 0.92, radius * 0.78, radius * 0.92), (x, 14.5, z), adobe, MAT_CONCRETE, shape=SHAPE_BALL),
        xml_part(f"{name}_ChamineTopo", (3.2, 3.0, 3.2), (x, 14.5 + radius * 0.38, z), adobe_dark, MAT_CONCRETE),
        # Entrada voltada para -X com toldo de tecido
        xml_part(f"{name}_Porta", (0.6, 6.2, 4.2), (x - radius * 0.5 - 0.1, 4.7, z), wood_dark, MAT_WOOD_PLANKS),
        xml_part(f"{name}_ToldoPorta", (3.8, 0.4, 6.4), (x - radius * 0.5 - 1.8, 8.2, z), cloth, MAT_FABRIC, rot=(0, 0, -14)),
        xml_part(f"{name}_Janela1", (0.4, 2.4, 2.2), (x - radius * 0.5 - 0.1, 9.8, z - 4.5), glow, MAT_NEON),
        xml_part(f"{name}_Janela2", (0.4, 2.4, 2.2), (x - radius * 0.5 - 0.1, 9.8, z + 4.5), glow, MAT_NEON),
    ]
    return xml_model(name, parts)


def build_kazekage_mansion(cx: float = 634.0, cz: float = -20.0) -> str:
    """
    Mansão do Kazekage em Sunagakure (Bloco 4C):
    - Terraço escalonado de arenito + escadaria monumental voltada para Oeste (-X)
    - Grande rotunda com cúpula central, emblema do Vento (dourado) e janelas iluminadas
    - 2 torres laterais ligadas por passarelas elevadas navegáveis
    """
    sandstone = (196, 158, 98)
    sandstone_dark = (164, 126, 76)
    sandstone_deep = (134, 98, 58)
    teal_accent = (56, 118, 116)
    gold = (234, 192, 82)
    glow = (255, 218, 126)

    parts: list[str] = [
        # Embasamento e escadaria frontal (-X)
        xml_part("KazekageTerraço", (34.0, 3.0, 44.0), (cx, 1.5, cz), sandstone_dark, MAT_CONCRETE),
        xml_part("KazekageEscada1", (6.0, 1.0, 14.0), (cx - 19.5, 0.5, cz), sandstone_deep, MAT_COBBLESTONE),
        xml_part("KazekageEscada2", (4.0, 2.0, 12.0), (cx - 17.5, 1.0, cz), sandstone_deep, MAT_COBBLESTONE),
        # Corpo principal + cúpula monumental
        xml_part("KazekageCorpo", (26.0, 24.0, 30.0), (cx, 15.0, cz), sandstone, MAT_CONCRETE),
        xml_part("KazekageFaixa1", (27.4, 1.8, 31.4), (cx, 14.0, cz), sandstone_dark, MAT_CONCRETE),
        xml_part("KazekageFaixa2", (27.4, 1.8, 31.4), (cx, 26.2, cz), teal_accent, MAT_CONCRETE),
        xml_part("KazekageCupula", (26.0, 22.0, 26.0), (cx, 29.0, cz), sandstone, MAT_CONCRETE, shape=SHAPE_BALL),
        xml_part("KazekageCoroa", (12.0, 6.0, 12.0), (cx, 40.5, cz), sandstone_dark, MAT_CONCRETE),
        xml_part("KazekagePinaculo", (2.0, 5.0, 2.0), (cx, 46.0, cz), gold, MAT_METAL),
        # Pórtico de entrada e emblema do Vento
        xml_part("KazekagePorticoL", (3.0, 12.0, 2.6), (cx - 13.8, 9.0, cz - 5.2), sandstone_deep, MAT_CONCRETE),
        xml_part("KazekagePorticoR", (3.0, 12.0, 2.6), (cx - 13.8, 9.0, cz + 5.2), sandstone_deep, MAT_CONCRETE),
        xml_part("KazekagePorticoTopo", (4.4, 2.4, 14.4), (cx - 14.0, 15.8, cz), teal_accent, MAT_CONCRETE),
        xml_part("KazekagePorta", (0.8, 9.6, 7.6), (cx - 13.1, 7.8, cz), (82, 54, 34), MAT_WOOD_PLANKS),
        xml_part("KazekageEmblemaBase", (0.8, 4.4, 4.4), (cx - 13.4, 20.8, cz), teal_accent, MAT_SMOOTH_PLASTIC),
        xml_part("KazekageEmblemaOuro", (1.0, 2.6, 2.6), (cx - 13.45, 20.8, cz), gold, MAT_METAL),
        # Torres laterais (Norte e Sul) + passarelas elevadas
        xml_part("KazekageTorreN", (14.0, 22.0, 14.0), (cx + 2.0, 14.0, cz - 30.0), sandstone_dark, MAT_CONCRETE),
        xml_part("KazekageCupulaN", (13.6, 11.0, 13.6), (cx + 2.0, 25.5, cz - 30.0), sandstone, MAT_CONCRETE, shape=SHAPE_BALL),
        xml_part("KazekagePassarelaN", (6.0, 1.4, 10.0), (cx + 1.0, 16.5, cz - 19.5), sandstone_deep, MAT_CONCRETE),
        xml_part("KazekageTorreS", (14.0, 22.0, 14.0), (cx + 2.0, 14.0, cz + 30.0), sandstone_dark, MAT_CONCRETE),
        xml_part("KazekageCupulaS", (13.6, 11.0, 13.6), (cx + 2.0, 25.5, cz + 30.0), sandstone, MAT_CONCRETE, shape=SHAPE_BALL),
        xml_part("KazekagePassarelaS", (6.0, 1.4, 10.0), (cx + 1.0, 16.5, cz + 19.5), sandstone_deep, MAT_CONCRETE),
    ]

    for dz in (-8.5, 8.5):
        parts.append(xml_part("KazekageJanela1", (0.4, 4.4, 3.0), (cx - 13.1, 20.5, cz + dz), glow, MAT_NEON))
        parts.append(xml_part("KazekageJanela2", (0.4, 3.6, 2.8), (cx - 13.1, 9.5, cz + dz), glow, MAT_NEON))

    return xml_model("MansaoKazekage", parts)


def build_suna_bazaar_pavilion(cx: float = 526.0, cz: float = -4.0) -> str:
    """Pavilhão do Mercador Nômade de Sunagakure com toldo terracota, tapetes e ânforas."""
    wood = (114, 78, 46)
    terracotta = (188, 86, 46)
    gold_cloth = (224, 178, 76)
    clay = (176, 114, 72)
    amber = (255, 198, 96)
    parts: list[str] = [
        xml_part("BazarSunaTapete", (12.0, 0.16, 10.0), (cx, 0.08, cz), terracotta, MAT_FABRIC, can_collide=False),
        xml_part("BazarSunaTapeteCentro", (8.4, 0.20, 6.4), (cx, 0.10, cz), gold_cloth, MAT_FABRIC, can_collide=False),
        xml_part("BazarSunaBalcao", (2.4, 2.6, 8.4), (cx - 3.6, 1.3, cz), wood, MAT_WOOD_PLANKS),
        xml_part("BazarSunaPilar1", (0.6, 7.6, 0.6), (cx - 4.8, 3.8, cz - 4.4), wood, MAT_WOOD),
        xml_part("BazarSunaPilar2", (0.6, 7.6, 0.6), (cx - 4.8, 3.8, cz + 4.4), wood, MAT_WOOD),
        xml_part("BazarSunaPilar3", (0.6, 7.6, 0.6), (cx + 4.8, 3.8, cz - 4.4), wood, MAT_WOOD),
        xml_part("BazarSunaPilar4", (0.6, 7.6, 0.6), (cx + 4.8, 3.8, cz + 4.4), wood, MAT_WOOD),
        xml_part("BazarSunaToldo", (11.2, 0.5, 10.4), (cx, 7.7, cz), terracotta, MAT_FABRIC, rot=(0, 0, -6)),
        xml_part("BazarSunaFaixa", (11.4, 0.55, 2.4), (cx, 7.85, cz), gold_cloth, MAT_FABRIC, rot=(0, 0, -6)),
        xml_part("BazarSunaAnfora1", (2.2, 1.4, 1.4), (cx + 2.4, 1.1, cz - 2.6), clay, MAT_CONCRETE, rot=(0, 0, 90), shape=SHAPE_CYLINDER),
        xml_part("BazarSunaAnfora2", (2.0, 1.2, 1.2), (cx + 2.6, 1.0, cz + 2.4), clay, MAT_CONCRETE, rot=(0, 0, 90), shape=SHAPE_CYLINDER),
        xml_part("BazarSunaLanterna1", (0.9, 1.3, 0.9), (cx - 4.8, 6.4, cz - 4.4), amber, MAT_NEON, shape=SHAPE_BALL, can_collide=False),
        xml_part("BazarSunaLanterna2", (0.9, 1.3, 0.9), (cx - 4.8, 6.4, cz + 4.4), amber, MAT_NEON, shape=SHAPE_BALL, can_collide=False),
    ]
    return xml_model("BazarSunagakure", parts)
def build_tenchi_bridge(cx: float = 0.0, cz: float = -430.0) -> str:
    """
    Ponte Tenchi suspensa sobre o Rio da Floresta da Morte (Bloco 4A):
    - Deck navegável em Y = 3.0 (alinhado ao spawn (0, 4.5, -438))
    - Rampas suaves nas extremidades Sul e Norte
    - 4 torres de sustentação com travessas, cabos diagonais, guarda-corpos e lanternas
    - Pilares de pedra mergulhando no leito do rio
    """
    wood_deck = (132, 92, 56)
    wood_dark = (78, 50, 32)
    pylon_red = (146, 46, 42)
    stone = (108, 112, 106)
    cable = (62, 64, 68)
    amber = (255, 198, 92)

    parts: list[str] = [
        # Deck principal (Z = cz-26 .. cz+26, topo em Y = 3.0)
        xml_part("PonteTenchiDeck", (14.4, 1.2, 52.0), (cx, 2.4, cz), wood_deck, MAT_WOOD_PLANKS),
        # Longarinas inferiores de sustentação
        xml_part("PonteTenchiVigaL", (1.2, 1.4, 52.0), (cx - 5.6, 1.3, cz), wood_dark, MAT_WOOD),
        xml_part("PonteTenchiVigaR", (1.2, 1.4, 52.0), (cx + 5.6, 1.3, cz), wood_dark, MAT_WOOD),
        # Rampas de acesso de pedra/madeira (Sul e Norte)
        xml_part("PonteTenchiRampaSul", (14.4, 3.0, 7.0), (cx, 1.5, cz + 29.5), stone, MAT_COBBLESTONE, rot=(0, 180, 0), class_name="WedgePart"),
        xml_part("PonteTenchiRampaNorte", (14.4, 3.0, 7.0), (cx, 1.5, cz - 29.5), stone, MAT_COBBLESTONE, rot=(0, 0, 0), class_name="WedgePart"),
        # Corrimãos longitudinais (esquerdo e direito)
        xml_part("PonteTenchiCorrimaoL", (0.7, 0.7, 52.0), (cx - 6.8, 5.2, cz), wood_dark, MAT_WOOD),
        xml_part("PonteTenchiCorrimaoR", (0.7, 0.7, 52.0), (cx + 6.8, 5.2, cz), wood_dark, MAT_WOOD),
        xml_part("PonteTenchiRodapeL", (0.9, 0.9, 52.0), (cx - 6.8, 3.35, cz), wood_dark, MAT_WOOD),
        xml_part("PonteTenchiRodapeR", (0.9, 0.9, 52.0), (cx + 6.8, 3.35, cz), wood_dark, MAT_WOOD),
    ]

    # Pilares de pedra sob a ponte + balaústres ao longo do guarda-corpo
    for idx, dz in enumerate((-22.0, -11.0, 0.0, 11.0, 22.0), start=1):
        pz = cz + dz
        parts.extend([
            xml_part(f"PonteTenchiBalaustreL_{idx}", (0.55, 2.2, 0.55), (cx - 6.8, 4.1, pz), wood_dark, MAT_WOOD),
            xml_part(f"PonteTenchiBalaustreR_{idx}", (0.55, 2.2, 0.55), (cx + 6.8, 4.1, pz), wood_dark, MAT_WOOD),
        ])
        if dz in (-11.0, 11.0):
            parts.extend([
                xml_part(f"PonteTenchiPilarRioL_{idx}", (2.6, 4.6, 2.6), (cx - 6.0, 0.1, pz), stone, MAT_SLATE),
                xml_part(f"PonteTenchiPilarRioR_{idx}", (2.6, 4.6, 2.6), (cx + 6.0, 0.1, pz), stone, MAT_SLATE),
            ])

    # 2 Pórticos suspensos altos (Norte e Sul) com travessas, cabos e lanternas
    for p_idx, dz in enumerate((-15.0, 15.0), start=1):
        pz = cz + dz
        parts.extend([
            xml_part(f"PontePorticoL_{p_idx}", (1.3, 13.0, 1.3), (cx - 6.9, 9.0, pz), pylon_red, MAT_WOOD),
            xml_part(f"PontePorticoR_{p_idx}", (1.3, 13.0, 1.3), (cx + 6.9, 9.0, pz), pylon_red, MAT_WOOD),
            xml_part(f"PonteTravessa_{p_idx}", (16.4, 1.1, 1.2), (cx, 14.4, pz), wood_dark, MAT_WOOD),
            xml_part(f"PonteCapuz_{p_idx}", (17.2, 0.7, 1.8), (cx, 15.2, pz), (52, 58, 56), MAT_SLATE),
            xml_part(f"PonteLanternaL_{p_idx}", (0.95, 1.35, 0.95), (cx - 6.9, 12.6, pz + (1.1 if dz > 0 else -1.1)), amber, MAT_NEON, shape=SHAPE_BALL, can_collide=False),
            xml_part(f"PonteLanternaR_{p_idx}", (0.95, 1.35, 0.95), (cx + 6.9, 12.6, pz + (1.1 if dz > 0 else -1.1)), amber, MAT_NEON, shape=SHAPE_BALL, can_collide=False),
            # Cabos de suspensão diagonais descendo do topo dos pórticos até o deck
            xml_part(f"PonteCaboCentroL_{p_idx}", (0.28, 0.28, 16.5), (cx - 6.9, 9.8, pz - (7.2 if dz > 0 else -7.2)), cable, MAT_METAL, rot=(34.0 if dz > 0 else -34.0, 0, 0), can_collide=False),
            xml_part(f"PonteCaboCentroR_{p_idx}", (0.28, 0.28, 16.5), (cx + 6.9, 9.8, pz - (7.2 if dz > 0 else -7.2)), cable, MAT_METAL, rot=(34.0 if dz > 0 else -34.0, 0, 0), can_collide=False),
            xml_part(f"PonteCaboExtL_{p_idx}", (0.28, 0.28, 12.5), (cx - 6.9, 9.4, pz + (5.4 if dz > 0 else -5.4)), cable, MAT_METAL, rot=(-42.0 if dz > 0 else 42.0, 0, 0), can_collide=False),
            xml_part(f"PonteCaboExtR_{p_idx}", (0.28, 0.28, 12.5), (cx + 6.9, 9.4, pz + (5.4 if dz > 0 else -5.4)), cable, MAT_METAL, rot=(-42.0 if dz > 0 else 42.0, 0, 0), can_collide=False),
        ])

    return xml_model("PonteTenchi", parts)


def build_death_forest_gate(cx: float = 0.0, cz: float = -466.0) -> str:
    """Portão da Zona de Treinamento 44 (Floresta da Morte) com cercas metálicas e placas de alerta."""
    steel = (82, 88, 94)
    steel_dark = (52, 56, 62)
    concrete = (118, 120, 116)
    warn_yellow = (224, 182, 56)
    warn_red = (178, 46, 42)
    parts: list[str] = [
        # Pilares de concreto e aço do portão (vão central livre de 22 studs)
        xml_part("Portao44BaseL", (3.6, 15.0, 3.6), (cx - 12.5, 7.5, cz), concrete, MAT_CONCRETE),
        xml_part("Portao44BaseR", (3.6, 15.0, 3.6), (cx + 12.5, 7.5, cz), concrete, MAT_CONCRETE),
        xml_part("Portao44FaixaL", (3.8, 1.4, 3.8), (cx - 12.5, 11.2, cz), warn_yellow, MAT_SMOOTH_PLASTIC),
        xml_part("Portao44FaixaR", (3.8, 1.4, 3.8), (cx + 12.5, 11.2, cz), warn_yellow, MAT_SMOOTH_PLASTIC),
        # Travessa superior + placa "Zona 44"
        xml_part("Portao44Arco", (29.0, 1.8, 2.2), (cx, 15.4, cz), steel_dark, MAT_METAL),
        xml_part("Portao44Placa", (10.4, 3.2, 0.8), (cx, 16.4, cz + 0.9), warn_yellow, MAT_SMOOTH_PLASTIC),
        xml_part("Portao44Selo", (3.0, 2.2, 0.95), (cx, 16.4, cz + 0.95), warn_red, MAT_SMOOTH_PLASTIC),
        # Cercas metálicas laterais
        xml_part("Cerca44Esq", (36.0, 8.0, 0.8), (cx - 32.0, 4.0, cz), steel, MAT_METAL),
        xml_part("Cerca44Dir", (36.0, 8.0, 0.8), (cx + 32.0, 4.0, cz), steel, MAT_METAL),
        xml_part("Cerca44TopoEsq", (36.0, 0.7, 1.4), (cx - 32.0, 8.2, cz), steel_dark, MAT_METAL),
        xml_part("Cerca44TopoDir", (36.0, 0.7, 1.4), (cx + 32.0, 8.2, cz), steel_dark, MAT_METAL),
    ]
    return xml_model("PortaoZona44", parts)


def build_central_tower(cx: float = 0.0, cz: float = -530.0) -> str:
    """
    Torre Central do Exame Chūnin (Bloco 4A — Acabamento Arquitetônico Real):
    - Embasamento de pedra escalonado + escadaria monumental ao Sul + portão duplo emoldurado
    - 1º corpo com contrafortes nos cantos, janelas iluminadas e sacada perimetral navegável (Y = 24.5)
    - 2º corpo recuado com beirais em WedgePart verde-floresta, pilares de madeira e vigias
    - Telhado pagode escalonado com cumeeira e pináculo dourado (100% escalável com WallRun)
    """
    stone = (106, 108, 104)
    stone_dark = (78, 82, 78)
    wall_cream = (182, 176, 162)
    wood_dark = (74, 48, 32)
    crimson = (148, 42, 38)
    roof_green = (52, 86, 58)
    gold = (224, 182, 74)
    glow = (255, 214, 122)

    parts: list[str] = [
        # Embasamento de pedra e pátio frontal
        xml_part("TorreBasePedra", (42.0, 2.4, 42.0), (cx, 1.2, cz), stone_dark, MAT_COBBLESTONE),
        xml_part("TorreEscada1", (14.0, 0.8, 4.0), (cx, 0.4, cz + 23.0), stone, MAT_COBBLESTONE),
        xml_part("TorreEscada2", (12.0, 1.6, 2.4), (cx, 0.8, cz + 21.6), stone, MAT_COBBLESTONE),
        # 1º Corpo principal (Y = 2.4 .. 24.4)
        xml_part("TorreCorpo1", (34.0, 22.0, 34.0), (cx, 13.4, cz), wall_cream, MAT_CONCRETE),
        xml_part("TorreFaixaBase", (35.2, 2.2, 35.2), (cx, 3.5, cz), stone, MAT_SLATE),
        xml_part("TorreFaixaMeio", (35.0, 1.4, 35.0), (cx, 14.5, cz), wood_dark, MAT_WOOD),
        # Sacada perimetral escalável no topo do 1º corpo (Y = 24.4)
        xml_part("TorreSacadaPiso", (38.0, 1.2, 38.0), (cx, 24.8, cz), stone, MAT_SLATE),
        xml_part("TorreParapeitoN", (38.0, 2.0, 1.0), (cx, 26.4, cz - 18.5), stone_dark, MAT_SLATE),
        xml_part("TorreParapeitoS", (38.0, 2.0, 1.0), (cx, 26.4, cz + 18.5), stone_dark, MAT_SLATE),
        xml_part("TorreParapeitoO", (1.0, 2.0, 36.0), (cx - 18.5, 26.4, cz), stone_dark, MAT_SLATE),
        xml_part("TorreParapeitoL", (1.0, 2.0, 36.0), (cx + 18.5, 26.4, cz), stone_dark, MAT_SLATE),
        # Entrada monumental voltada para o Sul (+Z)
        xml_part("TorrePorticoL", (2.0, 11.0, 2.4), (cx - 5.2, 7.9, cz + 17.6), crimson, MAT_WOOD),
        xml_part("TorrePorticoR", (2.0, 11.0, 2.4), (cx + 5.2, 7.9, cz + 17.6), crimson, MAT_WOOD),
        xml_part("TorrePorticoTopo", (14.4, 2.0, 3.8), (cx, 13.8, cz + 18.0), roof_green, MAT_SLATE),
        xml_part("TorrePortaDupla", (8.2, 9.4, 0.8), (cx, 7.1, cz + 17.1), wood_dark, MAT_WOOD_PLANKS),
        xml_part("TorreEmblemaPlaca", (4.0, 3.2, 0.6), (cx, 17.8, cz + 17.2), crimson, MAT_WOOD),
        xml_part("TorreEmblemaOuro", (2.0, 2.0, 0.75), (cx, 17.8, cz + 17.25), gold, MAT_SMOOTH_PLASTIC),
        # 2º Corpo recuado (Y = 25.4 .. 45.4)
        xml_part("TorreCorpo2", (24.0, 20.0, 24.0), (cx, 35.4, cz), wall_cream, MAT_CONCRETE),
        xml_part("TorreFaixaTopo", (25.0, 1.4, 25.0), (cx, 44.6, cz), crimson, MAT_WOOD),
        # Beirais inclinados do telhado principal (WedgePart nos 4 lados)
        xml_part("TorreBeiralN", (32.0, 3.4, 4.4), (cx, 46.8, cz - 14.0), roof_green, MAT_SLATE, rot=(0, 0, 0), class_name="WedgePart"),
        xml_part("TorreBeiralS", (32.0, 3.4, 4.4), (cx, 46.8, cz + 14.0), roof_green, MAT_SLATE, rot=(0, 180, 0), class_name="WedgePart"),
        xml_part("TorreBeiralO", (32.0, 3.4, 4.4), (cx - 14.0, 46.8, cz), roof_green, MAT_SLATE, rot=(0, 90, 0), class_name="WedgePart"),
        xml_part("TorreBeiralL", (32.0, 3.4, 4.4), (cx + 14.0, 46.8, cz), roof_green, MAT_SLATE, rot=(0, -90, 0), class_name="WedgePart"),
        # Topo pagode escalonado + pináculo dourado
        xml_part("TorreTelhadoBase", (25.0, 2.2, 25.0), (cx, 46.5, cz), roof_green, MAT_SLATE),
        xml_part("TorreMirante", (14.0, 6.0, 14.0), (cx, 50.6, cz), wood_dark, MAT_WOOD),
        xml_part("TorreTelhadoTopo", (18.0, 2.4, 18.0), (cx, 54.6, cz), roof_green, MAT_SLATE),
        xml_part("TorrePinaculo", (1.8, 5.2, 1.8), (cx, 58.2, cz), gold, MAT_METAL),
    ]

    # Contrafortes de pedra nos 4 cantos do 1º corpo + vigas do 2º corpo
    for c_idx, (sx, sz) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1)), start=1):
        parts.extend([
            xml_part(f"TorreContraforte_{c_idx}", (4.2, 22.0, 4.2), (cx + sx * 16.5, 13.4, cz + sz * 16.5), stone, MAT_SLATE),
            xml_part(f"TorrePilar2_{c_idx}", (1.6, 20.0, 1.6), (cx + sx * 12.0, 35.4, cz + sz * 12.0), wood_dark, MAT_WOOD),
        ])

    # Janelas iluminadas nos 4 lados do 1º e 2º corpos
    for dx in (-8.0, 8.0):
        parts.append(xml_part("TorreJanela1S", (2.6, 4.2, 0.35), (cx + dx, 18.4, cz + 17.1), glow, MAT_NEON))
        parts.append(xml_part("TorreJanela1N", (2.6, 4.2, 0.35), (cx + dx, 18.4, cz - 17.1), glow, MAT_NEON))
        parts.append(xml_part("TorreJanela1O", (0.35, 4.2, 2.6), (cx - 17.1, 18.4, cz + dx), glow, MAT_NEON))
        parts.append(xml_part("TorreJanela1L", (0.35, 4.2, 2.6), (cx + 17.1, 18.4, cz + dx), glow, MAT_NEON))
    for dx in (-5.0, 5.0):
        parts.append(xml_part("TorreJanela2S", (2.4, 4.0, 0.35), (cx + dx, 36.2, cz + 12.1), glow, MAT_NEON))
        parts.append(xml_part("TorreJanela2N", (2.4, 4.0, 0.35), (cx + dx, 36.2, cz - 12.1), glow, MAT_NEON))

    # 2 Braseiros de pedra flanqueando a entrada Sul da Torre
    for b_idx, bx in enumerate((-10.5, 10.5), start=1):
        parts.extend([
            xml_part(f"TorreBraseiroBase_{b_idx}", (2.4, 4.2, 2.4), (cx + bx, 2.1, cz + 25.0), stone_dark, MAT_COBBLESTONE),
            xml_part(f"TorreBraseiroChama_{b_idx}", (1.8, 1.8, 1.8), (cx + bx, 4.9, cz + 25.0), (255, 142, 48), MAT_NEON, shape=SHAPE_BALL, can_collide=False),
        ])

    return xml_model("TorreCentralExameChunin", parts)
def build_monument_statue(
    name: str,
    x: float,
    z: float,
    yaw: float,
    accent_color: tuple[int, int, int],
    variant: str = "hashirama",
) -> str:
    """
    Estátua monumental esculpida do Vale do Fim (Bloco 4B — Hashirama & Madara):
    - Pedestal rochoso escalonado emergindo do lago
    - Armadura shinobi tradicional (placas abdominais, peitoral, ombreiras em camadas)
    - Braço esquerdo junto ao corpo + braço direito erguido no Selo de Confronto (Tairitsu no In)
    - Cabeça esculpida com bandana/cabelo longo e topo plano caminhável (duelo sobre as estátuas!)
    yaw = 0 olha para +Z (Hashirama); yaw = 180 olha para -Z (Madara).
    """
    stone = (128, 132, 138)
    stone_light = (146, 150, 156)
    stone_dark = (94, 98, 104)
    stone_deep = (72, 76, 82)
    dir_z = 1.0 if yaw == 0.0 else -1.0

    parts: list[str] = [
        # Pedestal rochoso em 2 degraus + contraforte traseiro
        xml_part(f"{name}_RochaBase", (26.0, 9.0, 26.0), (x, 4.5, z), stone_deep, MAT_SLATE),
        xml_part(f"{name}_Pedestal", (20.0, 8.0, 20.0), (x, 12.5, z), stone_dark, MAT_SLATE),
        xml_part(f"{name}_PedestalTopo", (17.0, 2.2, 17.0), (x, 17.6, z), stone, MAT_COBBLESTONE),
        # Pernas + saiote da armadura (Kusazuri)
        xml_part(f"{name}_PernaEsq", (5.6, 16.0, 8.0), (x - 3.6, 26.5, z), stone, MAT_SLATE),
        xml_part(f"{name}_PernaDir", (5.6, 16.0, 8.0), (x + 3.6, 26.5, z), stone, MAT_SLATE),
        xml_part(f"{name}_SaioteFrente", (14.4, 7.5, 2.4), (x, 31.5, z + dir_z * 4.4), stone_dark, MAT_SLATE),
        xml_part(f"{name}_SaioteTras", (14.4, 7.5, 2.4), (x, 31.5, z - dir_z * 4.4), stone_dark, MAT_SLATE),
        # Torso e placas de armadura do peitoral
        xml_part(f"{name}_Torso", (15.4, 18.0, 10.2), (x, 43.0, z), stone, MAT_SLATE),
        xml_part(f"{name}_PeitoralPlaca1", (13.6, 5.2, 1.8), (x, 46.5, z + dir_z * 5.2), stone_light, MAT_SLATE),
        xml_part(f"{name}_PeitoralPlaca2", (12.8, 4.4, 1.6), (x, 41.2, z + dir_z * 5.0), accent_color, MAT_SLATE),
        xml_part(f"{name}_Cinto", (16.0, 2.4, 11.0), (x, 35.6, z), stone_deep, MAT_SLATE),
        # Ombreiras em camadas (Sode) + gola alta
        xml_part(f"{name}_OmbreiraEsq", (5.8, 7.2, 11.8), (x - 9.6, 48.5, z), stone_dark, MAT_SLATE),
        xml_part(f"{name}_OmbreiraDir", (5.8, 7.2, 11.8), (x + 9.6, 48.5, z), stone_dark, MAT_SLATE),
        xml_part(f"{name}_Gola", (10.8, 3.0, 9.6), (x, 53.0, z), stone_dark, MAT_SLATE),
        # Braço esquerdo recuado + braço direito estendido fazendo o Selo de Confronto
        xml_part(f"{name}_BracoRepouso", (4.4, 14.0, 4.8), (x - dir_z * 9.8, 39.5, z), stone, MAT_SLATE),
        xml_part(f"{name}_BracoSeloBase", (4.6, 7.0, 10.0), (x + dir_z * 6.0, 46.0, z + dir_z * 5.5), stone, MAT_SLATE),
        xml_part(f"{name}_AntebracoSelo", (4.2, 9.5, 4.6), (x + dir_z * 2.5, 49.5, z + dir_z * 9.6), stone_light, MAT_SLATE),
        xml_part(f"{name}_MaoSelo", (3.2, 6.2, 2.8), (x + dir_z * 2.5, 56.2, z + dir_z * 10.2), accent_color, MAT_SLATE),
        # Cabeça esculpida com topo plano caminhável (Y = 64.5)
        xml_part(f"{name}_Cabeca", (9.2, 9.8, 9.2), (x, 59.4, z), stone_light, MAT_SLATE),
        xml_part(f"{name}_Testa", (9.6, 2.2, 9.6), (x, 62.2, z), stone_dark, MAT_SLATE),
        xml_part(f"{name}_SombraOlhos", (6.8, 1.4, 0.8), (x, 60.0, z + dir_z * 4.5), stone_deep, MAT_SLATE),
        xml_part(f"{name}_Nariz", (1.6, 2.4, 1.2), (x, 58.6, z + dir_z * 4.8), stone_light, MAT_SLATE),
        xml_part(f"{name}_TopoCabeca", (9.4, 1.0, 9.4), (x, 64.5, z), stone, MAT_COBBLESTONE),
    ]

    if variant == "madara":
        # Cabelo espetado e volumoso de Madara descendo pelas costas
        parts.extend([
            xml_part(f"{name}_CabeloFundo", (13.6, 22.0, 5.0), (x, 51.0, z - dir_z * 6.2), stone_deep, MAT_SLATE),
            xml_part(f"{name}_CabeloEsq", (4.2, 16.0, 5.2), (x - 6.8, 54.5, z - dir_z * 3.0), stone_deep, MAT_SLATE, rot=(0, 0, 16)),
            xml_part(f"{name}_CabeloDir", (4.2, 16.0, 5.2), (x + 6.8, 54.5, z - dir_z * 3.0), stone_deep, MAT_SLATE, rot=(0, 0, -16)),
        ])
    else:
        # Cabelo longo reto de Hashirama + placa da bandana na testa
        parts.extend([
            xml_part(f"{name}_CabeloFundo", (11.2, 20.0, 3.8), (x, 50.5, z - dir_z * 5.6), stone_dark, MAT_SLATE),
            xml_part(f"{name}_BandanaPlaca", (5.4, 1.6, 0.7), (x, 62.2, z + dir_z * 4.9), (168, 174, 182), MAT_METAL),
        ])

    return xml_model(name, parts)


def build_vale_dock(cx: float = -496.0, cz: float = -20.0) -> str:
    """Cais de embarque do Vale do Fim com barco atracado, lanternas e pequeno abrigo para o Ancião."""
    wood = (132, 94, 58)
    wood_dark = (82, 54, 34)
    roof = (58, 66, 76)
    stone = (114, 118, 122)
    amber = (255, 198, 96)
    parts: list[str] = [
        # Plataforma principal do cais (alinhada ao spawn (-492, 4.5, -20), Barqueiro (-498, -32) e Ancião (-508, -8))
        xml_part("CaisValeBase", (36.0, 2.2, 48.0), (cx, 1.1, cz), wood, MAT_WOOD_PLANKS),
        xml_part("CaisValeBordaOeste", (1.2, 2.5, 48.0), (cx - 17.6, 1.25, cz), wood_dark, MAT_WOOD),
        # Estacas de sustentação + cabeços de amarração
        xml_part("CaisEstaca1", (1.4, 4.8, 1.4), (cx - 17.5, 1.4, cz - 22.0), wood_dark, MAT_WOOD),
        xml_part("CaisEstaca2", (1.4, 4.8, 1.4), (cx - 17.5, 1.4, cz), wood_dark, MAT_WOOD),
        xml_part("CaisEstaca3", (1.4, 4.8, 1.4), (cx - 17.5, 1.4, cz + 22.0), wood_dark, MAT_WOOD),
        # Barco de travessia atracado ao lado Norte do cais (perto do Barqueiro)
        xml_part("BarcoCasco", (12.0, 1.8, 5.0), (cx - 24.5, 1.4, cz - 14.0), wood_dark, MAT_WOOD_PLANKS, rot=(0, 8, 0)),
        xml_part("BarcoProa", (4.0, 1.8, 5.0), (cx - 31.8, 1.4, cz - 13.0), wood_dark, MAT_WOOD_PLANKS, rot=(0, 98, 0), class_name="WedgePart"),
        xml_part("BarcoBanco", (1.2, 0.4, 4.6), (cx - 24.5, 2.4, cz - 14.0), wood, MAT_WOOD_PLANKS, rot=(0, 8, 0)),
        xml_part("BarcoLanterna", (0.85, 1.15, 0.85), (cx - 29.5, 3.0, cz - 13.3), amber, MAT_NEON, shape=SHAPE_BALL, can_collide=False),
        # Pequeno santuário / caramanchão de pedra atrás do Ancião (Z = +4, fora da posição dele em (-508, -8))
        xml_part("AltarValeBase", (10.0, 0.6, 8.0), (cx - 10.0, 2.5, cz + 22.0), stone, MAT_COBBLESTONE),
        xml_part("AltarValePilarL", (0.7, 6.8, 0.7), (cx - 14.2, 6.0, cz + 22.0), wood_dark, MAT_WOOD),
        xml_part("AltarValePilarR", (0.7, 6.8, 0.7), (cx - 5.8, 6.0, cz + 22.0), wood_dark, MAT_WOOD),
        xml_part("AltarValeTelhadoF", (11.2, 1.8, 3.6), (cx - 10.0, 9.8, cz + 20.2), roof, MAT_SLATE, rot=(0, 0, 0), class_name="WedgePart"),
        xml_part("AltarValeTelhadoT", (11.2, 1.8, 3.6), (cx - 10.0, 9.8, cz + 23.8), roof, MAT_SLATE, rot=(0, 180, 0), class_name="WedgePart"),
    ]
    return xml_model("CaisValeDoFim", parts)


def build_naruto_instances(rng: random.Random) -> tuple[list[str], list[str], list[str], list[str]]:
    """
    Constrói detalhamento extra da Vila da Folha + 3 Instâncias Icônicas de Naruto
    separadas espacialmente (StreamingEnabled):
    - Instância Vale do Fim (X = -560, Z = -20)
    - Instância Aldeia da Areia / Sunagakure (X = 560, Z = -20)
    - Instância Floresta da Morte / Torre Central & Ponte Tenchi (X = 0, Z = -520)
    """
    konoha_details: list[str] = [
        # Calçamento de paralelepípedos conectando a Praça Central à Avenida Comercial e ao Portão
        xml_part("CalcadaAvenidaComercial", (86.0, 0.16, 6.4), (-21.0, 0.08, -12.8), (154, 150, 140), MAT_COBBLESTONE),
        xml_part("CalcadaAcessoTenten", (10.0, 0.16, 8.0), (16.0, 0.08, -16.0), (162, 156, 144), MAT_COBBLESTONE),
        xml_part("CalcadaAcessoKakashi", (16.0, 0.16, 8.0), (-29.0, 0.08, -15.0), (162, 156, 144), MAT_COBBLESTONE),
        xml_part("CalcadaAcessoViagem", (10.0, 0.16, 8.0), (-58.0, 0.08, -16.0), (162, 156, 144), MAT_COBBLESTONE),
        # Avenida comercial de Konoha (posições alinhadas atrás de cada NPC sem colisão)
        build_market_stall("LojaArmasTenten", 16.0, -21.0, 0.0, (168, 42, 48), theme="weapons"),
        build_market_stall("PostoMissoesKakashi", -32.0, -19.0, 0.0, (48, 104, 136), theme="missions"),
        build_mission_board("QuadroMissoesKonoha", -22.5, -19.0),
        build_market_stall("PostoViagemPortao", -58.0, -20.0, 0.0, (52, 118, 78), theme="travel"),
        # Bancos, cercas baixas e paisagismo da avenida
        build_wooden_bench("BancoComercial_1", 5.5, -16.5, 0.0),
        build_wooden_bench("BancoComercial_2", -45.0, -16.5, 0.0),
        xml_part("CercaComercial_1", (10.0, 1.5, 0.35), (-45.0, 0.75, -19.2), (104, 72, 44), MAT_WOOD),
        xml_part("CercaComercial_2", (10.0, 1.5, 0.35), (5.5, 0.75, -19.2), (104, 72, 44), MAT_WOOD),
        build_sakura_tree("SakuraComercial_1", 26.5, -12.0, 1.0, 20.0),
        build_sakura_tree("SakuraComercial_2", -12.0, -27.5, 1.05, 145.0),
        build_konoha_lantern("LanternaComercial_1", 10.0, 0.0, -14.0),
        build_konoha_lantern("LanternaComercial_2", -16.0, 0.0, -13.5),
        build_konoha_lantern("LanternaComercial_3", -39.5, 0.0, -13.5),
        build_konoha_lantern("LanternaComercial_4", -51.5, 0.0, -13.5),
    ]

    # 1. INSTÂNCIA — VALE DO FIM (X = -560, Z = -20) — BLOCO 4B
    vale_items: list[str] = [
        xml_part("TerrenoValeDoFim", (230, 4, 230), (-560, -2, -20), (82, 90, 84), MAT_SLATE),
        # Grande Lago navegável com WaterWalk
        xml_part("AguaValeDoFim", (158, 1.6, 166), (-578, 0.85, -20), (36, 146, 204), MAT_SMOOTH_PLASTIC, can_collide=False, transparency=0.24),
        # Cais detalhado com barco e abrigo do Ancião
        build_vale_dock(-496.0, -20.0),
        # Penhascos escalonados do desfiladeiro + topo vegetado
        xml_part("FalesiaValeCentro", (28, 76, 196), (-656, 38, -20), (92, 96, 102), MAT_SLATE),
        xml_part("FalesiaValeTopoGrama", (30, 3.2, 198), (-656, 77.2, -20), (54, 104, 52), MAT_GRASS),
        xml_part("FalesiaValeNorte", (88, 52, 24), (-610, 26, -118), (84, 88, 94), MAT_SLATE),
        xml_part("FalesiaValeSul", (88, 52, 24), (-610, 26, 78), (84, 88, 94), MAT_SLATE),
        xml_part("FalesiaValeDegrauN", (42, 22, 18), (-630, 11, -104), (102, 106, 112), MAT_SLATE),
        xml_part("FalesiaValeDegrauS", (42, 22, 18), (-630, 11, 64), (102, 106, 112), MAT_SLATE),
        # Cachoeira Monumental em camadas (lâmina d'água + fluxos de espuma + névoa na base)
        xml_part("CachoeiraValeBase", (6.5, 72, 58), (-639, 36, -20), (76, 194, 242), MAT_SMOOTH_PLASTIC, can_collide=False, transparency=0.25),
        xml_part("CachoeiraEspuma_1", (3.2, 72, 14), (-635.5, 36, -34), (210, 244, 255), MAT_NEON, can_collide=False, transparency=0.28),
        xml_part("CachoeiraEspuma_2", (3.4, 72, 16), (-635.0, 36, -20), (224, 248, 255), MAT_NEON, can_collide=False, transparency=0.22),
        xml_part("CachoeiraEspuma_3", (3.2, 72, 14), (-635.5, 36, -6), (210, 244, 255), MAT_NEON, can_collide=False, transparency=0.28),
        xml_part("CachoeiraNevoaBase", (18.0, 4.5, 68.0), (-632, 2.2, -20), (226, 246, 255), MAT_NEON, can_collide=False, transparency=0.45),
        # As Duas Estátuas Monumentais esculpidas (frente a frente sobre a cachoeira)
        build_monument_statue("EstatuaHashirama", -622.0, -72.0, 0.0, (144, 148, 154), variant="hashirama"),
        build_monument_statue("EstatuaMadara", -622.0, 32.0, 180.0, (118, 114, 126), variant="madara"),
        # Ilhas de combate sobre o lago (alinhadas ao centro e aos spawns dos inimigos)
        xml_part("IlhaValeCentro", (2.6, 28, 28), (-575, 1.3, -20), (118, 122, 128), MAT_COBBLESTONE, shape=SHAPE_CYLINDER, rot=(0, 0, 90)),
        xml_part("IlhaValeNorte", (2.2, 22, 22), (-588, 1.1, -56), (110, 114, 120), MAT_SLATE, shape=SHAPE_CYLINDER, rot=(0, 0, 90)),
        xml_part("IlhaValeSul", (2.2, 22, 22), (-588, 1.1, 32), (110, 114, 120), MAT_SLATE, shape=SHAPE_CYLINDER, rot=(0, 0, 90)),
        # Pedras de apoio para parkour sobre o lago
        xml_part("RochaLago_1", (8.0, 3.2, 8.0), (-542, 1.6, -42), (96, 102, 108), MAT_SLATE, rot=(0, 20, 0)),
        xml_part("RochaLago_2", (8.0, 3.2, 8.0), (-542, 1.6, 6), (96, 102, 108), MAT_SLATE, rot=(0, -25, 0)),
        build_konoha_lantern("LanternaVale_1", -484, 2.2, -38),
        build_konoha_lantern("LanternaVale_2", -484, 2.2, -2),
        build_konoha_lantern("LanternaVale_3", -510, 2.2, -38),
        build_konoha_lantern("LanternaVale_4", -510, 2.2, -2),
    ]

    # 2. INSTÂNCIA — ALDEIA DA AREIA / SUNAGAKURE (X = 560, Z = -20) — BLOCO 4C
    sand_col = (218, 184, 116)
    sandstone = (196, 158, 98)
    sandstone_dark = (166, 126, 76)
    suna_items: list[str] = [
        xml_part("TerrenoDesertoSuna", (230, 4, 230), (560, -2, -20), sand_col, MAT_SAND),
        # Avenida central de pedra arenítica ligando a Fenda de Entrada à Mansão do Kazekage
        xml_part("AvenidaSunaCentral", (130, 0.18, 14), (558, 0.09, -20), (186, 156, 108), MAT_COBBLESTONE),
        xml_part("PracaSunaEntrada", (32, 0.18, 36), (502, 0.09, -20), (192, 162, 114), MAT_COBBLESTONE),
        # Fenda / Portão do Desfiladeiro na entrada Oeste (vão livre de 28 studs no spawn em (492, -20))
        xml_part("FalesiaEntradaSunaN", (24, 34, 86), (464, 17, -78), sandstone_dark, MAT_SLATE),
        xml_part("FalesiaEntradaSunaS", (24, 34, 86), (464, 17, 38), sandstone_dark, MAT_SLATE),
        xml_part("TorreVigiaEntradaN", (8, 38, 8), (478, 19, -36), sandstone, MAT_CONCRETE),
        xml_part("TorreVigiaEntradaS", (8, 38, 8), (478, 19, -4), sandstone, MAT_CONCRETE),
        # Muralhas escalonadas de arenito (Norte, Sul, Leste) com contrafortes
        xml_part("MuralhaSunaNorte", (200, 26, 14), (564, 13, -126), sandstone, MAT_CONCRETE),
        xml_part("MuralhaSunaNorteBase", (204, 10, 20), (564, 5, -122), sandstone_dark, MAT_SLATE),
        xml_part("MuralhaSunaSul", (200, 26, 14), (564, 13, 86), sandstone, MAT_CONCRETE),
        xml_part("MuralhaSunaSulBase", (204, 10, 20), (564, 5, 82), sandstone_dark, MAT_SLATE),
        xml_part("MuralhaSunaLeste", (16, 30, 224), (666, 15, -20), sandstone_dark, MAT_SLATE),
        # Mansão do Kazekage com cúpula e torres laterais
        build_kazekage_mansion(634.0, -20.0),
        # Casas tradicionais de adobe com cúpula (posicionadas sem obstruir inimigos em (572,-56) e (586,28))
        build_suna_dome_house("CasaSunaNorte_1", 542.0, -88.0, radius=20.0),
        build_suna_dome_house("CasaSunaNorte_2", 608.0, -86.0, radius=22.0),
        build_suna_dome_house("CasaSunaSul_1", 608.0, 50.0, radius=21.0),
        # Oásis do Deserto com borda rochosa e 3 palmeiras
        xml_part("BordaOasisSuna", (1.2, 40, 34), (542, 0.4, 34), sandstone_dark, MAT_SLATE, shape=SHAPE_CYLINDER, rot=(0, 0, 90)),
        xml_part("AguaOasisSuna", (1.1, 34, 28), (542, 0.55, 34), (44, 174, 212), MAT_SMOOTH_PLASTIC, shape=SHAPE_CYLINDER, rot=(0, 0, 90), can_collide=False, transparency=0.22),
        build_desert_palm("PalmeiraOasis_1", 522.0, 24.0, 15.5),
        build_desert_palm("PalmeiraOasis_2", 526.0, 48.0, 14.0),
        build_desert_palm("PalmeiraOasis_3", 558.0, 46.0, 16.5),
        # Pavilhão do Mercado Nômade atrás do Mercador (518, -8)
        build_suna_bazaar_pavilion(526.0, -4.0),
        # Dunas / formações rochosas naturais e lanternas ao longo da avenida
        xml_part("DunaSuna_1", (18, 4.5, 16), (512, 2.0, -68), sand_col, MAT_SAND, shape=SHAPE_BALL),
        xml_part("DunaSuna_2", (20, 5.0, 18), (566, 2.2, 64), sand_col, MAT_SAND, shape=SHAPE_BALL),
        build_konoha_lantern("LanternaSuna_1", 502, 0.0, -34),
        build_konoha_lantern("LanternaSuna_2", 502, 0.0, -6),
        build_konoha_lantern("LanternaSuna_3", 556, 0.0, -30),
        build_konoha_lantern("LanternaSuna_4", 556, 0.0, -10),
        build_konoha_lantern("LanternaSuna_5", 604, 0.0, -30),
        build_konoha_lantern("LanternaSuna_6", 604, 0.0, -10),
    ]

    # 3. INSTÂNCIA — FLORESTA DA MORTE / TORRE CENTRAL & PONTE TENCHI (X = 0, Z = -520) — BLOCO 4A
    floresta_morte_items: list[str] = [
        xml_part("TerrenoFlorestaMorte", (240, 4, 240), (0, -2, -520), (48, 92, 46), MAT_GRASS),
        # Rio da Floresta da Morte cruzando sob a Ponte Tenchi (navegável com WaterWalk)
        xml_part("RioFlorestaMorte", (236, 1.2, 34), (0, 0.55, -428), (34, 96, 118), MAT_SMOOTH_PLASTIC, can_collide=False, transparency=0.22),
        xml_part("MargemRioSul", (236, 1.4, 6.0), (0, 0.5, -408), (74, 82, 72), MAT_SLATE),
        xml_part("MargemRioNorte", (236, 1.4, 6.0), (0, 0.5, -448), (74, 82, 72), MAT_SLATE),
        # Grande Ponte Tenchi suspensa (deck em Y = 3.0 alinhado ao spawn em Z = -438)
        build_tenchi_bridge(0.0, -430.0),
        # Pátio de entrada (onde ficam Jiraiya e o Guia da Torre) + trilha até a Torre Central
        xml_part("PatioEntradaZona44", (38, 0.18, 18), (0, 0.09, -456), (124, 122, 116), MAT_COBBLESTONE),
        xml_part("TrilhaTorreCentral", (12, 0.18, 46), (0, 0.09, -486), (146, 132, 102), MAT_SAND),
        # Portão da Zona de Treinamento 44 + cercas metálicas
        build_death_forest_gate(0.0, -466.0),
        # Torre Central do Exame Chūnin (arquitetura escalável completa)
        build_central_tower(0.0, -530.0),
        # Árvores gigantes da Floresta da Morte cercando a Torre + galhos-ponte aéreos
        build_giant_shinobi_tree("ArvoreMorte_1", -76, -484, 58, 9.0, [(18, 70, 26, 6.4), (34, -40, 24, 6.0)], rng),
        build_giant_shinobi_tree("ArvoreMorte_2", 76, -484, 60, 9.2, [(18, -70, 26, 6.4), (34, 40, 24, 6.0)], rng),
        build_giant_shinobi_tree("ArvoreMorte_3", -84, -578, 62, 9.4, [(20, 120, 26, 6.4), (36, 15, 24, 6.0)], rng),
        build_giant_shinobi_tree("ArvoreMorte_4", 84, -578, 62, 9.4, [(20, -120, 26, 6.4), (36, -15, 24, 6.0)], rng),
        build_giant_shinobi_tree("ArvoreMorte_5", -96, -530, 56, 8.8, [(18, 90, 24, 6.2), (32, 15, 22, 5.8)], rng),
        build_giant_shinobi_tree("ArvoreMorte_6", 96, -530, 56, 8.8, [(18, -90, 24, 6.2), (32, -15, 22, 5.8)], rng),
        xml_part("GalhoPonte_Morte_1", (6.2, 1.6, 44), (-84, 24, -508), (82, 54, 34), MAT_WOOD, rot=(0, 14, 0)),
        xml_part("GalhoPonte_Morte_2", (6.2, 1.6, 44), (84, 24, -508), (82, 54, 34), MAT_WOOD, rot=(0, -14, 0)),
        # Rochas musgosas, troncos caídos e lanternas (sem obstruir os spawns dos monstros em (-42,-520) e (48,-536))
        xml_part("TroncoMorte_1", (16.0, 2.8, 2.8), (-34, 1.3, -488), (78, 52, 32), MAT_WOOD, rot=(0, 28, 0), shape=SHAPE_CYLINDER),
        xml_part("TroncoMorte_2", (16.0, 2.8, 2.8), (36, 1.3, -492), (78, 52, 32), MAT_WOOD, rot=(0, -24, 0), shape=SHAPE_CYLINDER),
        xml_part("RochaMorte_1", (6.5, 4.0, 5.5), (-58, 2.0, -552), (82, 88, 82), MAT_SLATE, rot=(0, 20, 0)),
        xml_part("RochaMorte_2", (7.0, 4.4, 5.8), (62, 2.2, -558), (82, 88, 82), MAT_SLATE, rot=(0, -30, 0)),
        build_konoha_lantern("LanternaMorte_1", -15, 0.0, -458),
        build_konoha_lantern("LanternaMorte_2", 15, 0.0, -458),
        build_konoha_lantern("LanternaMorte_3", -14, 0.0, -496),
        build_konoha_lantern("LanternaMorte_4", 14, 0.0, -496),
    ]

    return konoha_details, vale_items, suna_items, floresta_morte_items


