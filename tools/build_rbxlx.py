"""
Gera o arquivo NaruGame.rbxlx pronto para abrir no Roblox Studio,
embutindo os scripts de src/ e montando uma clareira/floresta inicial de teste.

Uso:
    python tools/build_rbxlx.py
"""

from __future__ import annotations

import math
import random
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
OUTPUT = ROOT / "NaruGame.rbxlx"

# Enum.Material values (Roblox)
MAT_SMOOTH_PLASTIC = 272
MAT_NEON = 288
MAT_WOOD = 512
MAT_WOOD_PLANKS = 528
MAT_SLATE = 800
MAT_CONCRETE = 816
MAT_BRICK = 848
MAT_COBBLESTONE = 864
MAT_GRASS = 1280
MAT_SAND = 1296
MAT_FABRIC = 1312

# Part.Shape values
SHAPE_BALL = 0
SHAPE_BLOCK = 1
SHAPE_CYLINDER = 2

_referent_counter = 0


def next_ref() -> str:
    global _referent_counter
    _referent_counter += 1
    return f"RBX{_referent_counter:06d}"


def color3uint8(r: int, g: int, b: int) -> int:
    return (0xFF << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF)


def cframe_from_pos_rot(
    x: float,
    y: float,
    z: float,
    rx_deg: float = 0.0,
    ry_deg: float = 0.0,
    rz_deg: float = 0.0,
) -> tuple[float, ...]:
    """Retorna (X, Y, Z, R00..R22) aplicando rotação Euler XYZ em graus."""
    rx = math.radians(rx_deg)
    ry = math.radians(ry_deg)
    rz = math.radians(rz_deg)

    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)

    # R = Rx * Ry * Rz
    r00 = cy * cz
    r01 = -cy * sz
    r02 = sy

    r10 = sx * sy * cz + cx * sz
    r11 = -sx * sy * sz + cx * cz
    r12 = -sx * cy

    r20 = -cx * sy * cz + sx * sz
    r21 = cx * sy * sz + sx * cz
    r22 = cx * cy

    return (x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22)


def xml_cframe(cf: tuple[float, ...]) -> str:
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf
    return (
        f'<CoordinateFrame name="CFrame">'
        f"<X>{x:.3f}</X><Y>{y:.3f}</Y><Z>{z:.3f}</Z>"
        f"<R00>{r00:.5f}</R00><R01>{r01:.5f}</R01><R02>{r02:.5f}</R02>"
        f"<R10>{r10:.5f}</R10><R11>{r11:.5f}</R11><R12>{r12:.5f}</R12>"
        f"<R20>{r20:.5f}</R20><R21>{r21:.5f}</R21><R22>{r22:.5f}</R22>"
        f"</CoordinateFrame>"
    )


def xml_part(
    name: str,
    size: tuple[float, float, float],
    pos: tuple[float, float, float],
    color: tuple[int, int, int],
    material: int = MAT_SMOOTH_PLASTIC,
    rot: tuple[float, float, float] = (0.0, 0.0, 0.0),
    shape: int = SHAPE_BLOCK,
    can_collide: bool = True,
    transparency: float = 0.0,
    class_name: str = "Part",
    extra_props: str = "",
) -> str:
    cf = cframe_from_pos_rot(pos[0], pos[1], pos[2], rot[0], rot[1], rot[2])
    sx, sy, sz = size
    shape_xml = f'<token name="shape">{shape}</token>' if class_name == "Part" else ""
    return (
        f'<Item class="{class_name}" referent="{next_ref()}">'
        f"<Properties>"
        f'<string name="Name">{escape(name)}</string>'
        f'<bool name="Anchored">true</bool>'
        f'<bool name="CanCollide">{"true" if can_collide else "false"}</bool>'
        f"{xml_cframe(cf)}"
        f'<Vector3 name="size"><X>{sx:.3f}</X><Y>{sy:.3f}</Y><Z>{sz:.3f}</Z></Vector3>'
        f'<Color3uint8 name="Color3uint8">{color3uint8(*color)}</Color3uint8>'
        f'<token name="Material">{material}</token>'
        f'<float name="Transparency">{transparency:.3f}</float>'
        f'<token name="TopSurface">0</token>'
        f'<token name="BottomSurface">0</token>'
        f"{shape_xml}"
        f"{extra_props}"
        f"</Properties>"
        f"</Item>"
    )


def xml_folder(name: str, children: list[str]) -> str:
    body = "\n".join(children)
    return (
        f'<Item class="Folder" referent="{next_ref()}">'
        f'<Properties><string name="Name">{escape(name)}</string></Properties>'
        f"{body}"
        f"</Item>"
    )


def xml_model(name: str, children: list[str]) -> str:
    body = "\n".join(children)
    return (
        f'<Item class="Model" referent="{next_ref()}">'
        f'<Properties><string name="Name">{escape(name)}</string></Properties>'
        f"{body}"
        f"</Item>"
    )


def xml_script(class_name: str, name: str, source_path: Path) -> str:
    code = source_path.read_text(encoding="utf-8")
    # Protege eventual sequência ]]> dentro de CDATA
    safe_code = code.replace("]]>", "]]]]><![CDATA[>")
    return (
        f'<Item class="{class_name}" referent="{next_ref()}">'
        f"<Properties>"
        f'<string name="Name">{escape(name)}</string>'
        f'<ProtectedString name="Source"><![CDATA[{safe_code}]]></ProtectedString>'
        f"</Properties>"
        f"</Item>"
    )


def build_tree(name: str, x: float, z: float, scale: float, yaw: float, rng: random.Random) -> str:
    trunk_h = 10.0 * scale
    trunk_r = 2.0 * scale
    trunk_color = (98, 68, 44)
    leaf_palette = [
        (56, 126, 62),
        (66, 142, 68),
        (48, 112, 54),
        (78, 150, 72),
    ]
    c1 = rng.choice(leaf_palette)
    c2 = rng.choice(leaf_palette)

    parts = [
        # Tronco (Cylinder no Roblox tem eixo ao longo de X; rotacionar 90° em Z deixa em pé)
        xml_part(
            "Tronco",
            size=(trunk_h, trunk_r, trunk_r),
            pos=(x, trunk_h / 2.0, z),
            rot=(0.0, yaw, 90.0),
            color=trunk_color,
            material=MAT_WOOD,
            shape=SHAPE_CYLINDER,
        ),
        # Copa inferior
        xml_part(
            "CopaInferior",
            size=(9.5 * scale, 6.0 * scale, 9.5 * scale),
            pos=(x, trunk_h + 1.5 * scale, z),
            rot=(0.0, yaw, 0.0),
            color=c1,
            material=MAT_GRASS,
            shape=SHAPE_BALL,
        ),
        # Copa superior
        xml_part(
            "CopaSuperior",
            size=(6.5 * scale, 5.2 * scale, 6.5 * scale),
            pos=(x + 0.8 * scale, trunk_h + 4.8 * scale, z - 0.5 * scale),
            rot=(0.0, yaw + 35.0, 0.0),
            color=c2,
            material=MAT_GRASS,
            shape=SHAPE_BALL,
        ),
    ]
    return xml_model(name, parts)


def build_training_giant_tree(
    name: str,
    x: float,
    z: float,
    trunk_h: float = 28.0,
    platform_angle_deg: float = 0.0,
) -> str:
    """Árvore gigante de treinamento (estilo Konoha) com tronco reto escalável e plataformas nos galhos."""
    trunk_d = 4.2
    trunk_color = (96, 66, 42)
    plank_color = (146, 104, 66)
    rad = math.radians(platform_angle_deg)
    dx = math.cos(rad)
    dz = math.sin(rad)

    # Plataforma intermediária (Y = 16) e superior (Y = 25) em lados alternados do tronco
    p1_x, p1_z = x + dx * 6.5, z + dz * 6.5
    p2_x, p2_z = x - dx * 6.5, z - dz * 6.5

    parts = [
        # Tronco reto alto (Cylinder tem eixo em X; rot 90° em Z deixa em pé)
        xml_part(
            "TroncoGigante",
            size=(trunk_h, trunk_d, trunk_d),
            pos=(x, trunk_h / 2.0, z),
            rot=(0.0, 0.0, 90.0),
            color=trunk_color,
            material=MAT_WOOD,
            shape=SHAPE_CYLINDER,
        ),
        # Galho + Plataforma 1 (Y = 16)
        xml_part(
            "Galho1",
            size=(7.5, 1.5, 1.5),
            pos=(x + dx * 3.8, 15.1, z + dz * 3.8),
            rot=(0.0, -platform_angle_deg, 0.0),
            color=trunk_color,
            material=MAT_WOOD,
            shape=SHAPE_CYLINDER,
        ),
        xml_part(
            "PlataformaGalho1",
            size=(7.5, 0.8, 7.5),
            pos=(p1_x, 16.0, p1_z),
            rot=(0.0, -platform_angle_deg, 0.0),
            color=plank_color,
            material=MAT_WOOD_PLANKS,
        ),
        # Galho + Plataforma 2 (Y = 25)
        xml_part(
            "Galho2",
            size=(7.5, 1.5, 1.5),
            pos=(x - dx * 3.8, 24.1, z - dz * 3.8),
            rot=(0.0, -platform_angle_deg, 0.0),
            color=trunk_color,
            material=MAT_WOOD,
            shape=SHAPE_CYLINDER,
        ),
        xml_part(
            "PlataformaGalho2",
            size=(8.0, 0.8, 8.0),
            pos=(p2_x, 25.0, p2_z),
            rot=(0.0, -platform_angle_deg, 0.0),
            color=plank_color,
            material=MAT_WOOD_PLANKS,
        ),
        # Copa frondosa bem acima das plataformas para não atrapalhar saltos
        xml_part(
            "CopaPrincipal",
            size=(18.0, 10.0, 18.0),
            pos=(x, trunk_h + 4.5, z),
            color=(54, 124, 60),
            material=MAT_GRASS,
            shape=SHAPE_BALL,
        ),
        xml_part(
            "CopaTopo",
            size=(13.0, 8.5, 13.0),
            pos=(x + 1.5, trunk_h + 9.5, z - 1.0),
            color=(68, 142, 70),
            material=MAT_GRASS,
            shape=SHAPE_BALL,
        ),
    ]
    return xml_model(name, parts)


def build_rock(name: str, x: float, y_base: float, z: float, sx: float, sy: float, sz: float, yaw: float) -> str:
    return xml_part(
        name,
        size=(sx, sy, sz),
        pos=(x, y_base + sy * 0.42, z),
        rot=(0.0, yaw, 0.0),
        color=(122, 126, 130),
        material=MAT_SLATE,
        shape=SHAPE_BLOCK,
    )


def build_sakura_tree(name: str, x: float, z: float, scale: float, yaw: float) -> str:
    """Árvore de cerejeira (Sakura) com copa rosa suave para pontuar a praça e o lago."""
    trunk_h = 9.5 * scale
    trunk_r = 1.85 * scale
    parts = [
        xml_part(
            "Tronco",
            size=(trunk_h, trunk_r, trunk_r),
            pos=(x, trunk_h / 2.0, z),
            rot=(0.0, yaw, 90.0),
            color=(88, 60, 44),
            material=MAT_WOOD,
            shape=SHAPE_CYLINDER,
        ),
        xml_part(
            "CopaSakuraPrincipal",
            size=(10.0 * scale, 6.2 * scale, 10.0 * scale),
            pos=(x, trunk_h + 1.4 * scale, z),
            rot=(0.0, yaw, 0.0),
            color=(244, 178, 202),
            material=MAT_GRASS,
            shape=SHAPE_BALL,
        ),
        xml_part(
            "CopaSakuraTopo",
            size=(7.0 * scale, 5.2 * scale, 7.0 * scale),
            pos=(x + 1.1 * scale, trunk_h + 4.4 * scale, z - 0.8 * scale),
            rot=(0.0, yaw + 30.0, 0.0),
            color=(252, 202, 220),
            material=MAT_GRASS,
            shape=SHAPE_BALL,
        ),
        xml_part(
            "CopaSakuraLateral",
            size=(6.2 * scale, 4.4 * scale, 6.2 * scale),
            pos=(x - 2.1 * scale, trunk_h + 2.2 * scale, z + 1.4 * scale),
            rot=(0.0, yaw - 25.0, 0.0),
            color=(236, 158, 188),
            material=MAT_GRASS,
            shape=SHAPE_BALL,
        ),
    ]
    return xml_model(name, parts)


def build_konoha_lantern(name: str, x: float, y_base: float, z: float, height: float = 6.2) -> str:
    """Lanterna tradicional de madeira com luz Neon âmbar."""
    wood_dark = (86, 56, 36)
    stone = (138, 136, 130)
    amber = (255, 198, 92)
    parts = [
        xml_part("Base", (1.4, 0.7, 1.4), (x, y_base + 0.35, z), stone, MAT_SLATE),
        xml_part("Poste", (0.7, height, 0.7), (x, y_base + 0.7 + height / 2.0, z), wood_dark, MAT_WOOD),
        xml_part("Suporte", (1.45, 0.28, 1.45), (x, y_base + 0.7 + height + 0.14, z), wood_dark, MAT_WOOD),
        xml_part("Luz", (1.05, 1.2, 1.05), (x, y_base + 0.7 + height + 0.88, z), amber, MAT_NEON),
        xml_part("Telhado", (1.85, 0.42, 1.85), (x, y_base + 0.7 + height + 1.68, z), (64, 42, 28), MAT_WOOD),
        xml_part("Ponta", (0.55, 0.35, 0.55), (x, y_base + 0.7 + height + 2.05, z), (176, 46, 40), MAT_WOOD),
    ]
    return xml_model(name, parts)


def build_konoha_gate() -> str:
    """Portão Monumental Verde-Escuro da Aldeia da Folha (X = -68, Z = -6), Guaritas e Muralha."""
    gx, gz = -68.0, -6.0
    olive_gate = (62, 92, 54)
    olive_dark = (46, 70, 42)
    wood_frame = (78, 50, 32)
    crimson = (176, 42, 38)
    gold = (224, 178, 72)
    wall_plaster = (154, 148, 136)
    wall_stone = (122, 120, 116)
    roof_green = (52, 86, 58)
    cream = (228, 216, 190)
    amber = (255, 196, 90)

    parts: list[str] = [
        # Pilares monumentais ladeando o vão central livre (Z = -12..0, largura 12 studs)
        xml_part("PilarPortaoNorte", (5.2, 25.0, 3.6), (gx, 12.5, gz - 7.8), wall_stone, MAT_SLATE),
        xml_part("PilarPortaoSul", (5.2, 25.0, 3.6), (gx, 12.5, gz + 7.8), wall_stone, MAT_SLATE),
        xml_part("MolduraPilarNorte", (5.6, 25.0, 1.0), (gx, 12.5, gz - 6.0), wood_frame, MAT_WOOD),
        xml_part("MolduraPilarSul", (5.6, 25.0, 1.0), (gx, 12.5, gz + 6.0), wood_frame, MAT_WOOD),

        # Duas grandes folhas de porta verde-oliva (altura 24 studs) abertas para o lado Oeste
        xml_part(
            "FolhaPortaoNorte",
            size=(2.2, 24.0, 10.0),
            pos=(gx - 4.4, 12.0, gz - 8.4),
            rot=(0.0, -26.0, 0.0),
            color=olive_gate,
            material=MAT_WOOD_PLANKS,
        ),
        xml_part(
            "FolhaPortaoNorteMolduraTopo",
            size=(2.5, 1.4, 10.2),
            pos=(gx - 4.4, 23.3, gz - 8.4),
            rot=(0.0, -26.0, 0.0),
            color=wood_frame,
            material=MAT_WOOD,
        ),
        xml_part(
            "FolhaPortaoNorteMolduraMeio",
            size=(2.5, 1.4, 10.2),
            pos=(gx - 4.4, 12.0, gz - 8.4),
            rot=(0.0, -26.0, 0.0),
            color=wood_frame,
            material=MAT_WOOD,
        ),
        xml_part(
            "PlacaKanjiNorte",
            size=(2.6, 5.2, 4.2),
            pos=(gx - 4.4, 17.5, gz - 8.4),
            rot=(0.0, -26.0, 0.0),
            color=crimson,
            material=MAT_WOOD,
        ),
        xml_part(
            "BrasaoOuroNorte",
            size=(2.75, 3.2, 2.2),
            pos=(gx - 4.4, 17.5, gz - 8.4),
            rot=(0.0, -26.0, 0.0),
            color=gold,
            material=MAT_SMOOTH_PLASTIC,
        ),
        xml_part(
            "FolhaPortaoSul",
            size=(2.2, 24.0, 10.0),
            pos=(gx - 4.4, 12.0, gz + 8.4),
            rot=(0.0, 26.0, 0.0),
            color=olive_gate,
            material=MAT_WOOD_PLANKS,
        ),
        xml_part(
            "FolhaPortaoSulMolduraTopo",
            size=(2.5, 1.4, 10.2),
            pos=(gx - 4.4, 23.3, gz + 8.4),
            rot=(0.0, 26.0, 0.0),
            color=wood_frame,
            material=MAT_WOOD,
        ),
        xml_part(
            "FolhaPortaoSulMolduraMeio",
            size=(2.5, 1.4, 10.2),
            pos=(gx - 4.4, 12.0, gz + 8.4),
            rot=(0.0, 26.0, 0.0),
            color=wood_frame,
            material=MAT_WOOD,
        ),
        xml_part(
            "PlacaKanjiSul",
            size=(2.6, 5.2, 4.2),
            pos=(gx - 4.4, 17.5, gz + 8.4),
            rot=(0.0, 26.0, 0.0),
            color=crimson,
            material=MAT_WOOD,
        ),
        xml_part(
            "BrasaoOuroSul",
            size=(2.75, 3.2, 2.2),
            pos=(gx - 4.4, 17.5, gz + 8.4),
            rot=(0.0, 26.0, 0.0),
            color=gold,
            material=MAT_SMOOTH_PLASTIC,
        ),

        # Viga monumental superior e cobertura tradicional do portão
        xml_part("VigaSuperiorPortao", (6.8, 3.2, 22.0), (gx, 25.8, gz), olive_dark, MAT_WOOD),
        xml_part("FrisoMadeiraPortao", (7.4, 1.0, 23.0), (gx, 24.0, gz), wood_frame, MAT_WOOD),
        xml_part("TelhadoPortaoCentro", (8.0, 1.8, 24.0), (gx, 28.2, gz), roof_green, MAT_SLATE),
        xml_part(
            "TelhadoPortaoBeiralLeste",
            size=(24.0, 2.2, 2.8),
            pos=(gx + 5.2, 28.0, gz),
            rot=(0.0, -90.0, 0.0),
            color=roof_green,
            material=MAT_SLATE,
            class_name="WedgePart",
        ),
        xml_part(
            "TelhadoPortaoBeiralOeste",
            size=(24.0, 2.2, 2.8),
            pos=(gx - 5.2, 28.0, gz),
            rot=(0.0, 90.0, 0.0),
            color=roof_green,
            material=MAT_SLATE,
            class_name="WedgePart",
        ),
        # Placa vermelha e dourada no topo do portão (visível de dentro e fora da vila)
        xml_part("EmblemaPortaoBase", (7.8, 3.6, 5.4), (gx, 25.8, gz), crimson, MAT_WOOD),
        xml_part("EmblemaPortaoOuro", (8.1, 2.2, 3.4), (gx, 25.8, gz), gold, MAT_SMOOTH_PLASTIC),
    ]

    # 2 Guaritas laterais dos guardas (lado interno Leste do portão)
    for tag, z_pos in (("Norte", gz - 11.5), ("Sul", gz + 11.5)):
        bx = gx + 5.2
        parts.extend([
            xml_part(f"Guarita{tag}_Base", (6.2, 0.8, 6.2), (bx, 0.4, z_pos), wall_stone, MAT_SLATE),
            xml_part(f"Guarita{tag}_Parede", (5.4, 8.2, 5.4), (bx, 4.9, z_pos), cream, MAT_CONCRETE),
            xml_part(f"Guarita{tag}_Viga1", (0.7, 8.4, 0.7), (bx + 2.5, 4.9, z_pos - 2.5), wood_frame, MAT_WOOD),
            xml_part(f"Guarita{tag}_Viga2", (0.7, 8.4, 0.7), (bx + 2.5, 4.9, z_pos + 2.5), wood_frame, MAT_WOOD),
            xml_part(f"Guarita{tag}_Janela", (0.4, 2.6, 3.2), (bx + 2.7, 5.4, z_pos), amber, MAT_NEON),
            xml_part(f"Guarita{tag}_Telhado", (7.2, 1.4, 7.2), (bx, 9.6, z_pos), roof_green, MAT_SLATE),
            xml_part(f"Guarita{tag}_Cume", (4.8, 1.2, 4.8), (bx, 10.9, z_pos), roof_green, MAT_SLATE),
        ])

    # Muralha da Vila se estendendo para Norte e Sul (altura 20 studs, topo escalável)
    parts.extend([
        xml_part("MuralhaNorte", (5.0, 20.0, 62.0), (gx, 10.0, gz - 40.6), wall_plaster, MAT_CONCRETE),
        xml_part("MuralhaNorteTopo", (5.8, 1.0, 62.0), (gx, 20.5, gz - 40.6), wall_stone, MAT_SLATE),
        xml_part("MuralhaSul", (5.0, 20.0, 62.0), (gx, 10.0, gz + 40.6), wall_plaster, MAT_CONCRETE),
        xml_part("MuralhaSulTopo", (5.8, 1.0, 62.0), (gx, 20.5, gz + 40.6), wall_stone, MAT_SLATE),
    ])
    for idx, bz in enumerate((-26, -42, -58, -72, 14, 30, 46, 62), start=1):
        parts.append(
            xml_part(f"ContrafMuralha_{idx}", (6.4, 20.6, 2.4), (gx, 10.3, float(bz)), wall_stone, MAT_SLATE)
        )

    return xml_model("PortaoPrincipal", parts)


def build_ichiraku_ramen(x: float = -22.0, z: float = 16.0) -> str:
    """Barraca de Ramen estilo Ichiraku perto da praça central, voltada para Leste (+X)."""
    wood_dark = (86, 54, 34)
    wood_mid = (138, 94, 58)
    cream = (232, 220, 194)
    crimson = (186, 40, 36)
    noren_cream = (244, 236, 218)
    roof_tile = (68, 84, 66)
    amber = (255, 194, 88)
    red_glow = (255, 82, 58)

    parts: list[str] = [
        # Plataforma de madeira
        xml_part("DeckIchiraku", (13.0, 0.5, 11.0), (x, 0.25, z), wood_mid, MAT_WOOD_PLANKS),
        # Paredes traseira e laterais
        xml_part("ParedeFundo", (1.0, 7.6, 10.0), (x - 5.2, 4.3, z), cream, MAT_CONCRETE),
        xml_part("ParedeNorte", (9.6, 7.6, 1.0), (x - 0.8, 4.3, z - 4.5), cream, MAT_CONCRETE),
        xml_part("ParedeSul", (9.6, 7.6, 1.0), (x - 0.8, 4.3, z + 4.5), cream, MAT_CONCRETE),
        # Vigas de madeira escura
        xml_part("VigaNO", (0.8, 8.2, 0.8), (x - 5.3, 4.6, z - 4.6), wood_dark, MAT_WOOD),
        xml_part("VigaSO", (0.8, 8.2, 0.8), (x - 5.3, 4.6, z + 4.6), wood_dark, MAT_WOOD),
        xml_part("VigaNE", (0.8, 8.2, 0.8), (x + 3.8, 4.6, z - 4.6), wood_dark, MAT_WOOD),
        xml_part("VigaSE", (0.8, 8.2, 0.8), (x + 3.8, 4.6, z + 4.6), wood_dark, MAT_WOOD),
        # Prateleira interior iluminada (cozinha)
        xml_part("CozinhaLuz", (0.5, 2.2, 6.4), (x - 4.5, 5.2, z), amber, MAT_NEON),
        # Balcão de Ramen voltado para Leste
        xml_part("BalcaoBase", (1.8, 2.6, 8.2), (x + 3.0, 1.8, z), wood_dark, MAT_WOOD),
        xml_part("BalcaoTampo", (2.5, 0.4, 8.6), (x + 3.2, 3.2, z), (168, 122, 76), MAT_WOOD_PLANKS),
        # Letreiro acima da entrada
        xml_part("PlacaIchiraku", (0.5, 1.8, 6.8), (x + 4.4, 8.4, z), noren_cream, MAT_WOOD),
        xml_part("PlacaIchirakuBorda", (0.4, 2.1, 7.2), (x + 4.3, 8.4, z), crimson, MAT_WOOD),
        # Telhado principal inclinado
        xml_part("TelhadoBase", (11.2, 1.0, 11.4), (x - 0.6, 8.6, z), roof_tile, MAT_SLATE),
        xml_part(
            "TelhadoRampaLeste",
            size=(11.8, 2.4, 5.6),
            pos=(x + 2.2, 10.3, z),
            rot=(0.0, -90.0, 0.0),
            color=roof_tile,
            material=MAT_SLATE,
            class_name="WedgePart",
        ),
        xml_part(
            "TelhadoRampaOeste",
            size=(11.8, 2.4, 5.6),
            pos=(x - 3.4, 10.3, z),
            rot=(0.0, 90.0, 0.0),
            color=roof_tile,
            material=MAT_SLATE,
            class_name="WedgePart",
        ),
        # Lanternas vermelhas Neon nas pontas da fachada
        xml_part("LanternaVermelhaN", (1.0, 1.5, 1.0), (x + 5.2, 6.2, z - 4.0), red_glow, MAT_NEON, shape=SHAPE_BALL),
        xml_part("LanternaVermelhaS", (1.0, 1.5, 1.0), (x + 5.2, 6.2, z + 4.0), red_glow, MAT_NEON, shape=SHAPE_BALL),
    ]

    # Banquinhos redondos na frente do balcão
    for i, dz in enumerate((-3.0, -1.0, 1.0, 3.0), start=1):
        parts.extend([
            xml_part(
                f"BanquinhoPe_{i}",
                size=(1.7, 0.55, 0.55),
                pos=(x + 5.2, 1.35, z + dz),
                rot=(0.0, 0.0, 90.0),
                color=wood_dark,
                material=MAT_WOOD,
                shape=SHAPE_CYLINDER,
            ),
            xml_part(
                f"BanquinhoAssento_{i}",
                size=(0.35, 1.45, 1.45),
                pos=(x + 5.2, 2.25, z + dz),
                rot=(0.0, 0.0, 90.0),
                color=(166, 118, 72),
                material=MAT_WOOD,
                shape=SHAPE_CYLINDER,
            ),
        ])

    # Cortinas Noren vermelhas e creme (CanCollide = False) + Toldo listrado
    for i, dz in enumerate((-3.2, -1.6, 0.0, 1.6, 3.2), start=1):
        c_noren = crimson if i % 2 == 1 else noren_cream
        parts.append(
            xml_part(
                f"CortinaNoren_{i}",
                size=(0.18, 2.2, 1.42),
                pos=(x + 4.25, 6.2, z + dz),
                color=c_noren,
                material=MAT_FABRIC,
                can_collide=False,
            )
        )
        parts.append(
            xml_part(
                f"ToldoListra_{i}",
                size=(1.55, 1.1, 2.8),
                pos=(x + 5.1, 7.6, z + dz),
                rot=(0.0, -90.0, 0.0),
                color=c_noren,
                material=MAT_FABRIC,
                class_name="WedgePart",
                can_collide=False,
            )
        )

    return xml_model("BarracaRamenIchiraku", parts)


def build_konoha_house(
    name: str,
    x: float,
    z: float,
    width: float = 16.0,
    depth: float = 14.0,
    height: float = 13.5,
    roof_color: tuple[int, int, int] = (54, 88, 62),
    door_side: str = "S",
) -> str:
    """Casa tradicional de Konoha com vigas de madeira, beirais inclinados e telhado plano escalável."""
    cream = (228, 216, 190)
    wood_dark = (84, 56, 36)
    stone = (132, 130, 126)
    window_glow = (255, 214, 124)

    hw = width / 2.0
    hd = depth / 2.0
    eave_h = 2.4
    eave_run = 2.2

    parts: list[str] = [
        # Fundação de pedra + corpo principal (paredes limpas para WallRun)
        xml_part("BasePedra", (width + 0.8, 1.2, depth + 0.8), (x, 0.6, z), stone, MAT_SLATE),
        xml_part("CorpoCasa", (width, height, depth), (x, 1.2 + height / 2.0, z), cream, MAT_CONCRETE),
        # Faixa horizontal de madeira entre andares
        xml_part(
            "FaixaAndar",
            (width + 0.4, 0.7, depth + 0.4),
            (x, 1.2 + height * 0.5, z),
            wood_dark,
            MAT_WOOD,
        ),
        # Telhado plano acessível no topo (para parkour e saltos entre telhados)
        xml_part(
            "TelhadoPlano",
            (width - 0.8, 0.6, depth - 0.8),
            (x, 1.2 + height + 0.3, z),
            (142, 138, 130),
            MAT_SLATE,
        ),
        # Beirais inclinados nos 4 lados (WedgePart apontando para fora)
        xml_part(
            "BeiralNorte",
            size=(width + 3.2, eave_h, eave_run),
            pos=(x, 1.2 + height + 0.6, z - hd - eave_run / 2.0 + 0.4),
            rot=(0.0, 0.0, 0.0),
            color=roof_color,
            material=MAT_SLATE,
            class_name="WedgePart",
        ),
        xml_part(
            "BeiralSul",
            size=(width + 3.2, eave_h, eave_run),
            pos=(x, 1.2 + height + 0.6, z + hd + eave_run / 2.0 - 0.4),
            rot=(0.0, 180.0, 0.0),
            color=roof_color,
            material=MAT_SLATE,
            class_name="WedgePart",
        ),
        xml_part(
            "BeiralOeste",
            size=(depth + 3.2, eave_h, eave_run),
            pos=(x - hw - eave_run / 2.0 + 0.4, 1.2 + height + 0.6, z),
            rot=(0.0, 90.0, 0.0),
            color=roof_color,
            material=MAT_SLATE,
            class_name="WedgePart",
        ),
        xml_part(
            "BeiralLeste",
            size=(depth + 3.2, eave_h, eave_run),
            pos=(x + hw + eave_run / 2.0 - 0.4, 1.2 + height + 0.6, z),
            rot=(0.0, -90.0, 0.0),
            color=roof_color,
            material=MAT_SLATE,
            class_name="WedgePart",
        ),
    ]

    # Vigas verticais de madeira nos 4 cantos
    for idx, (sx, sz) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1)), start=1):
        parts.append(
            xml_part(
                f"VigaCanto_{idx}",
                (0.9, height + 0.4, 0.9),
                (x + sx * (hw - 0.1), 1.2 + height / 2.0, z + sz * (hd - 0.1)),
                wood_dark,
                MAT_WOOD,
            )
        )

    # Janelas iluminadas no 2º andar (Norte e Sul)
    win_y = 1.2 + height * 0.74
    for dx in (-width * 0.25, width * 0.25):
        parts.append(xml_part("JanelaN", (2.8, 2.4, 0.3), (x + dx, win_y, z - hd - 0.05), window_glow, MAT_NEON))
        parts.append(xml_part("JanelaS", (2.8, 2.4, 0.3), (x + dx, win_y, z + hd + 0.05), window_glow, MAT_NEON))

    # Porta de madeira orientada para a rua mais próxima
    if door_side == "S":
        parts.append(xml_part("Porta", (3.2, 5.2, 0.4), (x, 3.8, z + hd + 0.1), wood_dark, MAT_WOOD))
    elif door_side == "N":
        parts.append(xml_part("Porta", (3.2, 5.2, 0.4), (x, 3.8, z - hd - 0.1), wood_dark, MAT_WOOD))
    elif door_side == "E":
        parts.append(xml_part("Porta", (0.4, 5.2, 3.2), (x + hw + 0.1, 3.8, z), wood_dark, MAT_WOOD))
    else:
        parts.append(xml_part("Porta", (0.4, 5.2, 3.2), (x - hw - 0.1, 3.8, z), wood_dark, MAT_WOOD))

    return xml_model(name, parts)


def build_hokage_tower(x: float = -38.0, z: float = -62.0) -> str:
    """Prédio Administrativo / Torre menor com telhado vermelho estilo Mansão Hokage."""
    cream = (230, 214, 184)
    crimson = (176, 44, 38)
    crimson_dark = (134, 32, 28)
    wood_dark = (82, 52, 34)
    stone = (138, 134, 128)
    gold = (224, 182, 76)
    window_glow = (255, 216, 126)

    parts: list[str] = [
        # Base e corpo principal (20 x 14 x 18)
        xml_part("BaseMansao", (21.0, 1.4, 19.0), (x, 0.7, z), stone, MAT_SLATE),
        xml_part("CorpoMansao", (20.0, 13.0, 18.0), (x, 7.9, z), cream, MAT_CONCRETE),
        # Faixas vermelhas características da Mansão Hokage
        xml_part("FaixaVermelha", (20.6, 1.2, 18.6), (x, 14.0, z), crimson, MAT_WOOD),
        # Terraço plano escalável em Y = 14.8
        xml_part("TerracoMansao", (19.6, 0.6, 17.6), (x, 14.7, z), stone, MAT_SLATE),
        # Torre superior central (Y = 15..25.5)
        xml_part("TorreSuperior", (11.0, 10.5, 11.0), (x, 20.25, z), cream, MAT_CONCRETE),
        xml_part("FaixaTorre", (11.5, 1.0, 11.5), (x, 25.0, z), crimson_dark, MAT_WOOD),
        # Telhado vermelho estilo Hokage com plataforma de observação no topo
        xml_part("TelhadoHokageBase", (13.2, 1.2, 13.2), (x, 26.1, z), crimson, MAT_SLATE),
        xml_part("TelhadoHokageTopo", (9.0, 1.2, 9.0), (x, 27.3, z), crimson, MAT_SLATE),
        xml_part("PinaculoOuro", (1.4, 2.8, 1.4), (x, 29.3, z), gold, MAT_SMOOTH_PLASTIC),
        # Beirais vermelhos da torre superior
        xml_part("BeiralTorreN", (14.4, 2.2, 2.2), (x, 26.0, z - 6.6), crimson, MAT_SLATE, rot=(0, 0, 0), class_name="WedgePart"),
        xml_part("BeiralTorreS", (14.4, 2.2, 2.2), (x, 26.0, z + 6.6), crimson, MAT_SLATE, rot=(0, 180, 0), class_name="WedgePart"),
        xml_part("BeiralTorreO", (14.4, 2.2, 2.2), (x - 6.6, 26.0, z), crimson, MAT_SLATE, rot=(0, 90, 0), class_name="WedgePart"),
        xml_part("BeiralTorreL", (14.4, 2.2, 2.2), (x + 6.6, 26.0, z), crimson, MAT_SLATE, rot=(0, -90, 0), class_name="WedgePart"),
        # Entrada voltada para Leste (em direção ao lago)
        xml_part("EscadaEntrada", (2.6, 1.4, 6.0), (x + 11.4, 0.7, z), stone, MAT_SLATE),
        xml_part("PortaMansao", (0.5, 5.8, 4.0), (x + 10.1, 4.3, z), wood_dark, MAT_WOOD),
        xml_part("EmblemaFogo", (0.5, 3.2, 3.2), (x + 5.7, 20.6, z), crimson, MAT_WOOD),
        xml_part("EmblemaFogoCentro", (0.65, 1.8, 1.8), (x + 5.7, 20.6, z), gold, MAT_SMOOTH_PLASTIC),
    ]

    # Janelas iluminadas na base e na torre
    for dz in (-5.2, 5.2):
        parts.append(xml_part("JanelaMansaoL", (0.35, 3.0, 2.8), (x + 10.05, 9.6, z + dz), window_glow, MAT_NEON))
    for dx in (-5.2, 5.2):
        parts.append(xml_part("JanelaMansaoS", (2.8, 3.0, 0.35), (x + dx, 9.6, z + 9.05), window_glow, MAT_NEON))
        parts.append(xml_part("JanelaMansaoN", (2.8, 3.0, 0.35), (x + dx, 9.6, z - 9.05), window_glow, MAT_NEON))
    parts.append(xml_part("JanelaTorreS", (4.2, 2.6, 0.35), (x, 20.6, z + 5.55), window_glow, MAT_NEON))

    return xml_model("MansaoHokage", parts)


def build_hokage_rock(cx: float = 4.0, cz: float = -132.0) -> str:
    """Monte dos Kages na borda Norte com falésia avermelhada e 4 bustos esculpidos em pedra."""
    cliff_main = (146, 86, 62)
    cliff_dark = (122, 70, 50)
    cliff_mid = (162, 102, 74)
    top_grass = (62, 126, 58)
    carved_stone = (188, 184, 176)
    carved_shade = (142, 138, 132)
    carved_deep = (92, 88, 84)

    parts: list[str] = [
        # Maciço principal da montanha (largura 112, altura 46)
        xml_part("FalesiaCentro", (112.0, 46.0, 24.0), (cx, 23.0, cz), cliff_main, MAT_SLATE),
        xml_part("FalesiaOeste", (28.0, 34.0, 22.0), (cx - 64.0, 17.0, cz + 2.0), cliff_dark, MAT_SLATE),
        xml_part("FalesiaLeste", (28.0, 34.0, 22.0), (cx + 64.0, 17.0, cz + 2.0), cliff_dark, MAT_SLATE),
        # Contrafortes e base rochosa
        xml_part("BaseFalesia", (126.0, 12.0, 10.0), (cx, 6.0, cz + 11.0), cliff_mid, MAT_SLATE),
        # Vegetação verde no topo da falésia
        xml_part("TopoGramaCentro", (114.0, 3.6, 26.0), (cx, 47.2, cz), top_grass, MAT_GRASS),
        xml_part("TopoGramaOeste", (30.0, 3.0, 24.0), (cx - 64.0, 35.0, cz + 2.0), top_grass, MAT_GRASS),
        xml_part("TopoGramaLeste", (30.0, 3.0, 24.0), (cx + 64.0, 35.0, cz + 2.0), top_grass, MAT_GRASS),
    ]

    # 4 Bustos/Rostos estilizados esculpidos em pedra clara olhando para o Sul (+Z)
    kage_positions = [
        ("PrimeiroKage", cx - 36.0, "long_hair"),
        ("SegundoKage", cx - 12.0, "spiky_armor"),
        ("TerceiroKage", cx + 12.0, "helmet_goatee"),
        ("QuartoKage", cx + 36.0, "flared_spikes"),
    ]
    face_z = cz + 12.6
    for kname, kx, style in kage_positions:
        parts.extend([
            # Ombros e pescoço esculpidos
            xml_part(f"{kname}_Ombros", (17.0, 6.0, 5.0), (kx, 18.0, face_z - 0.8), carved_shade, MAT_SLATE),
            xml_part(f"{kname}_Pescoco", (6.5, 4.0, 4.5), (kx, 22.0, face_z - 0.4), carved_stone, MAT_SLATE),
            # Rosto principal
            xml_part(f"{kname}_Rosto", (11.2, 13.5, 5.4), (kx, 30.2, face_z), carved_stone, MAT_SLATE),
            # Testeira / Bandana
            xml_part(f"{kname}_Bandana", (11.8, 2.2, 5.8), (kx, 34.4, face_z + 0.2), carved_shade, MAT_SLATE),
            # Sobrancelha, olhos profundos, nariz e boca
            xml_part(f"{kname}_Sobrancelha", (9.6, 1.1, 1.2), (kx, 32.4, face_z + 2.8), carved_stone, MAT_SLATE),
            xml_part(f"{kname}_OlhoEsq", (2.4, 1.2, 0.8), (kx - 2.6, 30.8, face_z + 2.6), carved_deep, MAT_SLATE),
            xml_part(f"{kname}_OlhoDir", (2.4, 1.2, 0.8), (kx + 2.6, 30.8, face_z + 2.6), carved_deep, MAT_SLATE),
            xml_part(f"{kname}_Nariz", (1.6, 3.2, 1.6), (kx, 29.0, face_z + 3.0), carved_stone, MAT_SLATE),
            xml_part(f"{kname}_Boca", (4.2, 0.8, 0.8), (kx, 26.2, face_z + 2.6), carved_deep, MAT_SLATE),
        ])

        if style == "long_hair":
            parts.extend([
                xml_part(f"{kname}_CabeloTopo", (13.4, 4.2, 6.0), (kx, 38.0, face_z - 0.2), carved_shade, MAT_SLATE),
                xml_part(f"{kname}_CabeloEsq", (2.8, 16.0, 5.2), (kx - 6.8, 29.5, face_z - 0.4), carved_shade, MAT_SLATE),
                xml_part(f"{kname}_CabeloDir", (2.8, 16.0, 5.2), (kx + 6.8, 29.5, face_z - 0.4), carved_shade, MAT_SLATE),
            ])
        elif style == "spiky_armor":
            parts.extend([
                xml_part(f"{kname}_CabeloTopo", (13.0, 4.8, 5.8), (kx, 38.4, face_z - 0.2), carved_stone, MAT_SLATE),
                xml_part(f"{kname}_ArmaduraEsq", (2.2, 10.0, 5.6), (kx - 6.2, 29.0, face_z + 0.1), carved_shade, MAT_SLATE),
                xml_part(f"{kname}_ArmaduraDir", (2.2, 10.0, 5.6), (kx + 6.2, 29.0, face_z + 0.1), carved_shade, MAT_SLATE),
                xml_part(f"{kname}_Gola", (15.0, 3.2, 5.8), (kx, 21.8, face_z + 0.4), carved_stone, MAT_SLATE),
            ])
        elif style == "helmet_goatee":
            parts.extend([
                xml_part(f"{kname}_Capacete", (12.8, 5.0, 6.2), (kx, 38.2, face_z - 0.1), carved_shade, MAT_SLATE),
                xml_part(f"{kname}_LateralEsq", (2.0, 9.0, 5.4), (kx - 6.2, 29.2, face_z - 0.1), carved_shade, MAT_SLATE),
                xml_part(f"{kname}_LateralDir", (2.0, 9.0, 5.4), (kx + 6.2, 29.2, face_z - 0.1), carved_shade, MAT_SLATE),
                xml_part(f"{kname}_Cavanhaque", (2.6, 2.6, 1.4), (kx, 23.6, face_z + 2.6), carved_shade, MAT_SLATE),
            ])
        else:  # flared_spikes
            parts.extend([
                xml_part(f"{kname}_CabeloTopo", (13.2, 4.4, 5.8), (kx, 38.2, face_z - 0.2), carved_stone, MAT_SLATE),
                xml_part(f"{kname}_EspetoEsq", (4.2, 4.2, 4.6), (kx - 7.4, 34.5, face_z - 0.2), carved_stone, MAT_SLATE, rot=(0, 0, 22)),
                xml_part(f"{kname}_EspetoDir", (4.2, 4.2, 4.6), (kx + 7.4, 34.5, face_z - 0.2), carved_stone, MAT_SLATE, rot=(0, 0, -22)),
                xml_part(f"{kname}_MechaEsq", (2.2, 11.0, 4.8), (kx - 6.4, 28.8, face_z + 0.1), carved_stone, MAT_SLATE),
                xml_part(f"{kname}_MechaDir", (2.2, 11.0, 4.8), (kx + 6.4, 28.8, face_z + 0.1), carved_stone, MAT_SLATE),
            ])

    return xml_model("MonteKages", parts)


def build_torii_gate(x: float = 18.6, z: float = 20.0) -> str:
    """Portal Torii vermelho e preto na entrada do Dojo / Campo de Treinamento 7."""
    red = (184, 36, 32)
    black = (38, 38, 42)
    gold = (224, 180, 72)
    parts = [
        # Bases pretas de pedra
        xml_part("ToriiBaseN", (1.6, 1.4, 1.6), (x, 0.7, z - 3.6), black, MAT_SLATE),
        xml_part("ToriiBaseS", (1.6, 1.4, 1.6), (x, 0.7, z + 3.6), black, MAT_SLATE),
        # Colunas cilíndricas vermelhas (rot 90° em Z deixa em pé)
        xml_part("ToriiColunaN", (10.4, 1.1, 1.1), (x, 5.8, z - 3.6), red, MAT_WOOD, rot=(0, 0, 90), shape=SHAPE_CYLINDER),
        xml_part("ToriiColunaS", (10.4, 1.1, 1.1), (x, 5.8, z + 3.6), red, MAT_WOOD, rot=(0, 0, 90), shape=SHAPE_CYLINDER),
        # Travessa inferior (Nuki)
        xml_part("ToriiNuki", (0.85, 0.9, 9.6), (x, 8.8, z), red, MAT_WOOD),
        # Travessa superior vermelha + cobertura preta (Kasagi)
        xml_part("ToriiKasagiVermelho", (1.3, 0.8, 11.4), (x, 10.9, z), red, MAT_WOOD),
        xml_part("ToriiKasagiPreto", (1.6, 0.7, 12.2), (x, 11.6, z), black, MAT_SLATE),
        # Placa central (Gakuzuka)
        xml_part("ToriiPlaca", (0.95, 1.6, 1.4), (x, 9.8, z), black, MAT_WOOD),
        xml_part("ToriiPlacaOuro", (1.05, 1.0, 0.8), (x, 9.8, z), gold, MAT_SMOOTH_PLASTIC),
    ]
    return xml_model("PortalTorii", parts)


def build_training_posts(x: float = 48.5, z_coords: tuple[float, ...] = (22.0, 26.0, 30.0)) -> str:
    """Os 3 troncos clássicos do Campo de Treinamento 7 ao lado do Dojo."""
    trunk_color = (116, 80, 50)
    top_color = (168, 132, 92)
    rope_color = (196, 174, 128)
    parts: list[str] = []
    for i, pz in enumerate(z_coords, start=1):
        parts.extend([
            xml_part(
                f"TroncoTreino7_{i}",
                size=(6.2, 1.45, 1.45),
                pos=(x, 3.1, pz),
                rot=(0.0, 0.0, 90.0),
                color=trunk_color,
                material=MAT_WOOD,
                shape=SHAPE_CYLINDER,
            ),
            xml_part(
                f"TroncoTreino7Topo_{i}",
                size=(0.25, 1.42, 1.42),
                pos=(x, 6.22, pz),
                rot=(0.0, 0.0, 90.0),
                color=top_color,
                material=MAT_WOOD_PLANKS,
                shape=SHAPE_CYLINDER,
            ),
            xml_part(
                f"TroncoTreino7Corda_{i}",
                size=(0.55, 1.56, 1.56),
                pos=(x, 3.6, pz),
                rot=(0.0, 0.0, 90.0),
                color=rope_color,
                material=MAT_FABRIC,
                shape=SHAPE_CYLINDER,
            ),
        ])
    return xml_model("TroncosTreino7", parts)


def build_shuriken_target(
    name: str,
    x: float,
    z: float,
    target_y: float,
    yaw_deg: float,
    disc_diameter: float = 3.8,
) -> str:
    """Alvo circular de Shuriken em poste de madeira voltado para o Dojo (-X rotacionado por yaw_deg)."""
    rad = math.radians(yaw_deg)
    # Local -X apos rotacao em Y(yaw_deg) aponta para (-cos(rad), 0, +sin(rad))
    nx = -math.cos(rad)
    nz = math.sin(rad)

    post_h = max(2.0, target_y - 0.5 + 0.4)
    wood_post = (102, 68, 42)
    stone_base = (128, 130, 134)
    white = (244, 244, 246)
    red = (206, 42, 42)
    gold = (242, 184, 48)

    parts = [
        xml_part("BasePoste", (1.5, 0.5, 1.5), (x, 0.25, z), stone_base, MAT_SLATE),
        xml_part(
            "PosteAlvo",
            size=(post_h, 0.68, 0.68),
            pos=(x, 0.5 + post_h / 2.0, z),
            rot=(0.0, 0.0, 90.0),
            color=wood_post,
            material=MAT_WOOD,
            shape=SHAPE_CYLINDER,
        ),
        xml_part(
            "TargetFace",
            size=(0.34, disc_diameter, disc_diameter),
            pos=(x + nx * 0.48, target_y, z + nz * 0.48),
            rot=(0.0, yaw_deg, 0.0),
            color=white,
            material=MAT_SMOOTH_PLASTIC,
            shape=SHAPE_CYLINDER,
            can_collide=True,
        ),
        xml_part(
            "TargetRingRed",
            size=(0.36, disc_diameter * 0.68, disc_diameter * 0.68),
            pos=(x + nx * 0.51, target_y, z + nz * 0.51),
            rot=(0.0, yaw_deg, 0.0),
            color=red,
            material=MAT_SMOOTH_PLASTIC,
            shape=SHAPE_CYLINDER,
            can_collide=False,
        ),
        xml_part(
            "TargetRingWhite",
            size=(0.38, disc_diameter * 0.42, disc_diameter * 0.42),
            pos=(x + nx * 0.53, target_y, z + nz * 0.53),
            rot=(0.0, yaw_deg, 0.0),
            color=white,
            material=MAT_SMOOTH_PLASTIC,
            shape=SHAPE_CYLINDER,
            can_collide=False,
        ),
        xml_part(
            "TargetBullseye",
            size=(0.40, disc_diameter * 0.20, disc_diameter * 0.20),
            pos=(x + nx * 0.55, target_y, z + nz * 0.55),
            rot=(0.0, yaw_deg, 0.0),
            color=gold,
            material=MAT_SMOOTH_PLASTIC,
            shape=SHAPE_CYLINDER,
            can_collide=False,
        ),
    ]
    return xml_model(name, parts)


def build_parkour_checkpoint(
    name: str,
    x: float,
    y_base: float,
    z: float,
    yaw_deg: float,
    ring_color: tuple[int, int, int],
) -> str:
    """Checkpoint de parkour com anel Neon ('Ring') e 2 postes laterais decorativos."""
    rad = math.radians(yaw_deg)
    # Eixo lateral local X apos rotacao Y(yaw_deg): (cos(rad), 0, -sin(rad))
    lx = math.cos(rad)
    lz = -math.sin(rad)
    offset = 4.6

    post_wood = (72, 48, 34)
    post_base = (118, 122, 128)
    post_h = 5.2

    parts = [
        xml_part(
            "Ring",
            size=(0.38, 8.2, 8.2),
            pos=(x, y_base + 0.35, z),
            rot=(0.0, yaw_deg, 90.0),
            color=ring_color,
            material=MAT_NEON,
            shape=SHAPE_CYLINDER,
            can_collide=False,
            transparency=0.25,
        ),
    ]
    for tag, side in (("Esq", -1.0), ("Dir", 1.0)):
        px = x + lx * offset * side
        pz = z + lz * offset * side
        parts.extend([
            xml_part(
                f"PosteBase_{tag}",
                size=(1.1, 0.5, 1.1),
                pos=(px, y_base + 0.25, pz),
                rot=(0.0, yaw_deg, 0.0),
                color=post_base,
                material=MAT_SLATE,
                can_collide=False,
            ),
            xml_part(
                f"Poste_{tag}",
                size=(0.55, post_h, 0.55),
                pos=(px, y_base + 0.5 + post_h / 2.0, pz),
                rot=(0.0, yaw_deg, 0.0),
                color=post_wood,
                material=MAT_WOOD,
                can_collide=False,
            ),
            xml_part(
                f"PosteTopo_{tag}",
                size=(0.75, 0.65, 0.75),
                pos=(px, y_base + 0.5 + post_h + 0.325, pz),
                rot=(0.0, yaw_deg, 0.0),
                color=ring_color,
                material=MAT_NEON,
                can_collide=False,
                transparency=0.15,
            ),
        ])

    return xml_model(name, parts)


def build_pagoda_lookout(x: float = 112.0, y_base: float = 10.0, z: float = 12.0) -> str:
    """Pequeno mirante/pagode de madeira no topo do Plato2 para recompensar quem sobe as colinas."""
    wood_dark = (88, 56, 36)
    wood_deck = (148, 106, 68)
    red = (176, 42, 38)
    roof_green = (52, 88, 60)
    gold = (224, 180, 72)
    amber = (255, 198, 92)

    parts: list[str] = [
        # Plataforma elevada de madeira
        xml_part("DeckMirante", (11.0, 0.8, 11.0), (x, y_base + 0.4, z), wood_deck, MAT_WOOD_PLANKS),
        # 4 pilares de canto em vermelho-laca
        xml_part("PilarNO", (0.9, 8.2, 0.9), (x - 4.4, y_base + 4.9, z - 4.4), red, MAT_WOOD),
        xml_part("PilarNE", (0.9, 8.2, 0.9), (x + 4.4, y_base + 4.9, z - 4.4), red, MAT_WOOD),
        xml_part("PilarSO", (0.9, 8.2, 0.9), (x - 4.4, y_base + 4.9, z + 4.4), red, MAT_WOOD),
        xml_part("PilarSE", (0.9, 8.2, 0.9), (x + 4.4, y_base + 4.9, z + 4.4), red, MAT_WOOD),
        # Guarda-corpos Norte e Leste (Oeste e Sul livres para entrada)
        xml_part("GuardaCorpoN", (8.8, 1.4, 0.45), (x, y_base + 1.9, z - 4.4), wood_dark, MAT_WOOD),
        xml_part("GuardaCorpoL", (0.45, 1.4, 8.8), (x + 4.4, y_base + 1.9, z), wood_dark, MAT_WOOD),
        # 1º nível do telhado pagode
        xml_part("Telhado1Base", (13.4, 0.9, 13.4), (x, y_base + 9.4, z), roof_green, MAT_SLATE),
        xml_part("Telhado1N", (14.0, 1.8, 2.2), (x, y_base + 10.2, z - 6.6), roof_green, MAT_SLATE, rot=(0, 0, 0), class_name="WedgePart"),
        xml_part("Telhado1S", (14.0, 1.8, 2.2), (x, y_base + 10.2, z + 6.6), roof_green, MAT_SLATE, rot=(0, 180, 0), class_name="WedgePart"),
        xml_part("Telhado1O", (14.0, 1.8, 2.2), (x - 6.6, y_base + 10.2, z), roof_green, MAT_SLATE, rot=(0, 90, 0), class_name="WedgePart"),
        xml_part("Telhado1L", (14.0, 1.8, 2.2), (x + 6.6, y_base + 10.2, z), roof_green, MAT_SLATE, rot=(0, -90, 0), class_name="WedgePart"),
        # 2º nível do telhado pagode + pináculo dourado
        xml_part("CorpoPagode2", (7.4, 2.4, 7.4), (x, y_base + 11.0, z), wood_dark, MAT_WOOD),
        xml_part("Telhado2Base", (9.6, 0.9, 9.6), (x, y_base + 12.6, z), roof_green, MAT_SLATE),
        xml_part("Telhado2Topo", (5.4, 1.1, 5.4), (x, y_base + 13.6, z), roof_green, MAT_SLATE),
        xml_part("PinaculoMirante", (0.9, 2.4, 0.9), (x, y_base + 15.3, z), gold, MAT_SMOOTH_PLASTIC),
        # Lanterna pendurada no centro do mirante
        xml_part("CaboLanterna", (0.2, 1.6, 0.2), (x, y_base + 8.2, z), wood_dark, MAT_WOOD),
        xml_part("LanternaMirante", (1.2, 1.4, 1.2), (x, y_base + 6.9, z), amber, MAT_NEON),
    ]
    return xml_model("MirantePagode", parts)


def build_giant_shinobi_tree(
    name: str,
    x: float,
    z: float,
    trunk_h: float,
    trunk_w: float,
    branch_specs: list[tuple[float, float, float, float]],
    rng: random.Random,
) -> str:
    """
    Árvore gigante navegável (Etapa G):
    - Tronco largo e liso (CanCollide=True) ideal para WallRun vertical
    - Galhos largos horizontais (CanCollide=True) para JumpCharge e saltos entre galhos
    - Copa frondosa elevada (CanCollide=False) para silhueta rica sem travar câmera
    branch_specs: lista de (altura_y, yaw_graus, comprimento, largura)
    """
    bark = (88, 60, 38)
    bark_dark = (72, 48, 30)
    leaf_colors = [(40, 102, 46), (48, 118, 52), (34, 88, 42)]

    parts: list[str] = [
        xml_part(
            f"TroncoGigante_{name}",
            size=(trunk_w, trunk_h, trunk_w),
            pos=(x, trunk_h * 0.5, z),
            color=bark,
            material=MAT_WOOD,
        ),
        # Raízes largas na base para ancoragem visual
        xml_part(
            f"RaizBase_{name}",
            size=(trunk_w + 3.2, 3.0, trunk_w + 3.2),
            pos=(x, 1.5, z),
            color=bark_dark,
            material=MAT_WOOD,
        ),
    ]

    for idx, (by, yaw_deg, length, width) in enumerate(branch_specs, start=1):
        rad = math.radians(yaw_deg)
        dx = math.sin(rad)
        dz = math.cos(rad)
        cx = x + dx * (trunk_w * 0.45 + length * 0.5)
        cz = z + dz * (trunk_w * 0.45 + length * 0.5)
        parts.append(
            xml_part(
                f"Galho_{name}_{idx}",
                size=(width, 1.8, length),
                pos=(cx, by, cz),
                rot=(0.0, yaw_deg, 0.0),
                color=bark,
                material=MAT_WOOD,
                can_collide=True,
            )
        )
        # Folhagem decorativa acima da ponta do galho (sem colisão)
        tip_x = x + dx * (trunk_w * 0.45 + length * 0.85)
        tip_z = z + dz * (trunk_w * 0.45 + length * 0.85)
        parts.append(
            xml_part(
                f"FolhaGalho_{name}_{idx}",
                size=(width * 2.2, 6.0, width * 2.2),
                pos=(tip_x, by + 5.2, tip_z),
                color=rng.choice(leaf_colors),
                material=MAT_GRASS,
                shape=SHAPE_BALL,
                can_collide=False,
            )
        )

    # Copa principal no topo da árvore (CanCollide=False)
    canopy_r = trunk_w * 3.6
    parts.extend([
        xml_part(
            f"CopaCentro_{name}",
            size=(canopy_r, canopy_r * 0.65, canopy_r),
            pos=(x, trunk_h + canopy_r * 0.18, z),
            color=leaf_colors[0],
            material=MAT_GRASS,
            shape=SHAPE_BALL,
            can_collide=False,
        ),
        xml_part(
            f"CopaNorte_{name}",
            size=(canopy_r * 0.72, canopy_r * 0.52, canopy_r * 0.72),
            pos=(x + canopy_r * 0.28, trunk_h + canopy_r * 0.05, z - canopy_r * 0.24),
            color=leaf_colors[1],
            material=MAT_GRASS,
            shape=SHAPE_BALL,
            can_collide=False,
        ),
        xml_part(
            f"CopaSul_{name}",
            size=(canopy_r * 0.7, canopy_r * 0.5, canopy_r * 0.7),
            pos=(x - canopy_r * 0.28, trunk_h + canopy_r * 0.06, z + canopy_r * 0.22),
            color=leaf_colors[2],
            material=MAT_GRASS,
            shape=SHAPE_BALL,
            can_collide=False,
        ),
    ])

    return xml_model(name, parts)


def build_open_world_expansion(rng: random.Random) -> tuple[list[str], list[str], list[str], list[str], list[str]]:
    """Constrói a Etapa G: terrenos extras, Floresta Densa, Bosque Gigante, Desfiladeiro e Clareira Sul."""
    extra_ground: list[str] = [
        # Terreno Oeste (Floresta da Folha)
        xml_part("TerrenoFlorestaOeste", (220, 4, 320), (-270, -2, 0), (74, 132, 62), MAT_GRASS),
        # Terreno Noroeste (Bosque das Árvores Gigantes)
        xml_part("TerrenoBosqueNoroeste", (380, 4, 200), (-190, -2, -260), (62, 118, 56), MAT_GRASS),
        # Terreno Leste (Desfiladeiro das Pedras)
        xml_part("TerrenoDesfiladeiroLeste", (220, 4, 320), (270, -2, 0), (118, 110, 88), MAT_SLATE),
        # Terreno Sul (Clareira dos Renegados)
        xml_part("TerrenoClareiraSul", (360, 4, 200), (0, -2, 260), (88, 120, 68), MAT_GRASS),
        # Trilhas principais conectando Konoha às 4 regiões
        xml_part("TrilhaFlorestaOeste", (210, 0.22, 11), (-195, 0.11, -6), (186, 162, 122), MAT_SAND),
        xml_part("TrilhaBosqueNorte", (11, 0.22, 190), (-210, 0.11, -108), (182, 158, 118), MAT_SAND),
        xml_part("TrilhaDesfiladeiroLeste", (140, 0.22, 10), (195, 0.11, 12), (172, 152, 118), MAT_SAND),
        xml_part("TrilhaClareiraSul", (11, 0.22, 150), (0, 0.11, 185), (176, 154, 116), MAT_SAND),
    ]

    # 1. Floresta da Folha (Oeste: X = -125..-325, Z = -105..105)
    floresta_items: list[str] = []
    floresta_trees = [
        (-132, -42, 50, 7.5, [(16, 110, 22, 6.2), (28, -35, 24, 6.0), (38, 165, 20, 5.5)]),
        (-138, 34, 48, 7.2, [(15, 20, 22, 6.0), (26, -120, 24, 5.8), (36, 75, 20, 5.5)]),
        (-178, -68, 54, 8.0, [(18, 145, 24, 6.4), (30, 35, 24, 6.0), (42, -95, 22, 5.6)]),
        (-182, 18, 52, 7.8, [(16, -60, 24, 6.2), (28, 125, 26, 6.0), (40, 15, 20, 5.6)]),
        (-186, 82, 48, 7.4, [(16, 175, 22, 6.0), (28, -45, 22, 5.8)]),
        (-228, -38, 56, 8.4, [(18, 80, 26, 6.6), (30, -110, 26, 6.2), (42, 10, 22, 5.8)]),
        (-234, 52, 54, 8.0, [(18, -25, 24, 6.4), (30, 150, 24, 6.0), (40, -145, 20, 5.6)]),
        (-280, -76, 58, 8.6, [(18, 120, 26, 6.6), (32, -30, 24, 6.2), (44, 210, 22, 5.8)]),
        (-286, 14, 56, 8.4, [(18, 50, 26, 6.4), (30, -135, 24, 6.2), (42, 165, 22, 5.8)]),
        (-292, 86, 52, 7.8, [(16, -15, 24, 6.0), (28, 105, 22, 5.8)]),
    ]
    for idx, (tx, tz, th, tw, branches) in enumerate(floresta_trees, start=1):
        floresta_items.append(build_giant_shinobi_tree(f"ArvoreFloresta_{idx}", tx, tz, th, tw, branches, rng))

    # Galhos-ponte ligando copas na Floresta da Folha para corrida aérea contínua
    floresta_items.extend([
        xml_part("GalhoPonte_Floresta_1", (6.2, 1.6, 38), (-158, 22, -12), (88, 60, 38), MAT_WOOD, rot=(0, 38, 0)),
        xml_part("GalhoPonte_Floresta_2", (6.2, 1.6, 42), (-206, 26, -10), (88, 60, 38), MAT_WOOD, rot=(0, -52, 0)),
        xml_part("GalhoPonte_Floresta_3", (6.4, 1.6, 40), (-258, 28, -14), (88, 60, 38), MAT_WOOD, rot=(0, 44, 0)),
        build_konoha_lantern("LanternaFloresta_1", -122, 0.0, -13),
        build_konoha_lantern("LanternaFloresta_2", -196, 0.0, 2),
        build_konoha_lantern("LanternaFloresta_3", -262, 0.0, -13),
    ])

    # 2. Bosque das Árvores Gigantes (Norte-Oeste: X = -125..-325, Z = -155..-295)
    bosque_items: list[str] = []
    bosque_trees = [
        (-152, -176, 62, 9.2, [(18, -75, 26, 6.8), (32, 95, 28, 6.6), (46, 10, 24, 6.2)]),
        (-216, -172, 66, 9.6, [(20, 140, 28, 7.0), (34, -40, 28, 6.6), (48, 55, 24, 6.2)]),
        (-284, -184, 64, 9.4, [(18, 65, 26, 6.8), (34, -120, 28, 6.6), (46, 175, 24, 6.2)]),
        (-168, -248, 64, 9.4, [(20, 15, 28, 6.8), (34, -145, 26, 6.4), (48, 115, 24, 6.0)]),
        (-242, -254, 68, 10.0, [(20, -25, 30, 7.2), (36, 130, 28, 6.8), (50, -110, 26, 6.4)]),
        (-306, -248, 62, 9.0, [(18, 85, 26, 6.6), (34, -65, 26, 6.4), (46, 15, 22, 6.0)]),
    ]
    for idx, (tx, tz, th, tw, branches) in enumerate(bosque_trees, start=1):
        bosque_items.append(build_giant_shinobi_tree(f"ArvoreColossal_{idx}", tx, tz, th, tw, branches, rng))

    bosque_items.extend([
        xml_part("GalhoPonte_Bosque_1", (7.0, 1.8, 46), (-184, 32, -174), (82, 56, 36), MAT_WOOD, rot=(0, 88, 0)),
        xml_part("GalhoPonte_Bosque_2", (7.0, 1.8, 48), (-250, 34, -178), (82, 56, 36), MAT_WOOD, rot=(0, 80, 0)),
        xml_part("GalhoPonte_Bosque_3", (7.0, 1.8, 52), (-230, 36, -214), (82, 56, 36), MAT_WOOD, rot=(0, 18, 0)),
        build_pagoda_lookout(-242.0, 36.8, -254.0),
    ])

    # 3. Desfiladeiro das Pedras (Leste: X = 165..345, Z = -95..115)
    desfiladeiro_items: list[str] = [
        xml_part("FalesiaLeste_1", (28, 34, 46), (218, 17, -64), (112, 102, 92), MAT_SLATE),
        xml_part("FalesiaLeste_2", (32, 42, 52), (294, 21, -24), (104, 94, 86), MAT_SLATE),
        xml_part("FalesiaLeste_3", (30, 36, 48), (284, 18, 66), (112, 102, 92), MAT_SLATE),
        xml_part("PlatoDesfiladeiro_1", (26, 14, 26), (186, 7, 42), (124, 114, 100), MAT_COBBLESTONE),
        xml_part("PlatoDesfiladeiro_2", (28, 22, 28), (238, 11, 64), (118, 108, 96), MAT_COBBLESTONE),
        xml_part("PonteDesfiladeiro", (8.0, 1.4, 34), (212, 14.5, 52), (126, 90, 56), MAT_WOOD_PLANKS, rot=(0, 62, 0)),
        build_konoha_lantern("LanternaDesfiladeiro_1", 174, 0.0, 6),
        build_konoha_lantern("LanternaDesfiladeiro_2", 248, 0.0, 18),
    ]

    # 4. Clareira dos Renegados (Sul: X = -120..120, Z = 170..330)
    clareira_items: list[str] = [
        xml_part("ArenaRuinasBase", (0.35, 58, 58), (0, 0.18, 240), (102, 98, 94), MAT_COBBLESTONE, rot=(0, 0, 90), shape=SHAPE_CYLINDER),
        xml_part("ColunaRuina_1", (5.5, 18, 5.5), (-34, 9, 214), (118, 114, 108), MAT_SLATE),
        xml_part("ColunaRuina_2", (5.5, 14, 5.5), (34, 7, 214), (118, 114, 108), MAT_SLATE),
        xml_part("ColunaRuina_3", (5.5, 22, 5.5), (-38, 11, 268), (118, 114, 108), MAT_SLATE),
        xml_part("ColunaRuina_4", (5.5, 16, 5.5), (38, 8, 268), (118, 114, 108), MAT_SLATE),
        xml_part("MuroRuinaSul", (48, 10, 4.2), (0, 5, 294), (98, 94, 90), MAT_COBBLESTONE),
        xml_part("FogueiraPedra", (4.5, 1.0, 4.5), (0, 0.5, 240), (88, 84, 82), MAT_SLATE, shape=SHAPE_CYLINDER, rot=(0, 0, 90)),
        xml_part("FogueiraBrasa", (2.4, 1.4, 2.4), (0, 1.2, 240), (255, 118, 38), MAT_NEON, shape=SHAPE_BALL, can_collide=False),
        build_giant_shinobi_tree("ArvoreFronteira_1", -88, 232, 52, 8.0, [(16, 75, 24, 6.2), (30, -45, 22, 5.8)], rng),
        build_giant_shinobi_tree("ArvoreFronteira_2", 88, 236, 54, 8.2, [(18, -80, 24, 6.2), (32, 45, 22, 5.8)], rng),
    ]

    return extra_ground, floresta_items, bosque_items, desfiladeiro_items, clareira_items


def build_market_stall(name: str, x: float, z: float, yaw: float, awning_color: tuple[int, int, int]) -> str:
    """Banca comercial shinobi coberta para lojistas em Konoha / Suna."""
    wood = (126, 86, 52)
    wood_dark = (88, 58, 36)
    parts = [
        xml_part(f"{name}_Balcao", (8.0, 2.8, 3.0), (x, 1.4, z), wood, MAT_WOOD_PLANKS, rot=(0, yaw, 0)),
        xml_part(f"{name}_PilarL", (0.6, 7.2, 0.6), (x - 3.6, 3.6, z - 1.2), wood_dark, MAT_WOOD),
        xml_part(f"{name}_PilarR", (0.6, 7.2, 0.6), (x + 3.6, 3.6, z - 1.2), wood_dark, MAT_WOOD),
        xml_part(f"{name}_PilarBL", (0.6, 7.2, 0.6), (x - 3.6, 3.6, z + 1.2), wood_dark, MAT_WOOD),
        xml_part(f"{name}_PilarBR", (0.6, 7.2, 0.6), (x + 3.6, 3.6, z + 1.2), wood_dark, MAT_WOOD),
        xml_part(f"{name}_Toldo", (9.2, 0.8, 5.4), (x, 7.4, z), awning_color, MAT_FABRIC, rot=(8, yaw, 0)),
        xml_part(f"{name}_Lanterna", (0.9, 1.2, 0.9), (x + 3.6, 6.2, z + 1.4), (255, 192, 86), MAT_NEON, shape=SHAPE_BALL, can_collide=False),
    ]
    return xml_model(name, parts)


def build_monument_statue(name: str, x: float, z: float, yaw: float, accent_color: tuple[int, int, int]) -> str:
    """Estátua monumental de pedra do Vale do Fim (Hashirama / Madara)."""
    stone = (124, 126, 132)
    stone_dark = (94, 96, 102)
    parts = [
        xml_part(f"{name}_Pedestal", (18, 12, 18), (x, 6, z), stone_dark, MAT_SLATE),
        xml_part(f"{name}_Pernas", (12, 18, 10), (x, 21, z), stone, MAT_SLATE, rot=(0, yaw, 0)),
        xml_part(f"{name}_Torso", (15, 22, 10), (x, 41, z), stone, MAT_SLATE, rot=(0, yaw, 0)),
        xml_part(f"{name}_Ombreira", (18, 5, 12), (x, 51, z), stone_dark, MAT_SLATE, rot=(0, yaw, 0)),
        xml_part(f"{name}_Cabeca", (9, 9, 9), (x, 58, z), stone, MAT_SLATE, rot=(0, yaw, 0)),
        xml_part(f"{name}_SeloMao", (5, 10, 5), (x, 44, z + (7 if yaw == 0 else -7)), accent_color, MAT_SLATE, rot=(0, yaw, 0)),
    ]
    return xml_model(name, parts)


def build_naruto_instances(rng: random.Random) -> tuple[list[str], list[str], list[str], list[str]]:
    """
    Constrói detalhamento extra da Vila da Folha + 3 Instâncias Icônicas de Naruto
    separadas espacialmente (StreamingEnabled):
    - Instância Vale do Fim (X = -560, Z = -20)
    - Instância Aldeia da Areia / Sunagakure (X = 560, Z = -20)
    - Instância Floresta da Morte / Torre Central & Ponte Tenchi (X = 0, Z = -520)
    """
    konoha_details: list[str] = [
        # Avenida comercial de Konoha (Loja de Armas da Tenten + Posto de Missões + Posto de Viagem)
        build_market_stall("LojaArmasTenten", 16.0, -20.0, 0.0, (168, 42, 48)),
        build_market_stall("PostoMissoesKakashi", -32.0, -18.0, 0.0, (48, 104, 136)),
        build_market_stall("PostoViagemPortao", -58.0, -19.0, 0.0, (52, 118, 78)),
        build_sakura_tree("SakuraComercial_1", 24.0, -12.0, 1.05, 20.0),
        build_sakura_tree("SakuraComercial_2", -24.0, -24.0, 1.1, 145.0),
        build_konoha_lantern("LanternaComercial_1", 10.0, 0.0, -14.0),
        build_konoha_lantern("LanternaComercial_2", -24.0, 0.0, -12.0),
        build_konoha_lantern("LanternaComercial_3", -52.0, 0.0, -12.0),
    ]

    # 1. INSTÂNCIA — VALE DO FIM (X = -560, Z = -20)
    vale_items: list[str] = [
        xml_part("TerrenoValeDoFim", (230, 4, 230), (-560, -2, -20), (88, 96, 86), MAT_SLATE),
        # Grande Lago navegável com WaterWalk
        xml_part("AguaValeDoFim", (150, 1.6, 150), (-575, 0.85, -20), (42, 158, 214), MAT_SMOOTH_PLASTIC, can_collide=False, transparency=0.25),
        # Plataforma de chegada/embarque do Barqueiro
        xml_part("CaisValeDoFim", (34, 2.2, 44), (-496, 1.1, -20), (132, 96, 62), MAT_WOOD_PLANKS),
        # Penhasco e Cachoeira Monumental no fundo Oeste
        xml_part("FalesiaValeFundo", (28, 74, 190), (-654, 37, -20), (96, 98, 104), MAT_SLATE),
        xml_part("CachoeiraValeDoFim", (6, 70, 56), (-638, 35, -20), (92, 208, 246), MAT_NEON, can_collide=False, transparency=0.22),
        # As Duas Estátuas Monumentais (frente a frente sobre a cachoeira)
        build_monument_statue("EstatuaHashirama", -622.0, -72.0, 0.0, (132, 134, 140)),
        build_monument_statue("EstatuaMadara", -622.0, 32.0, 180.0, (118, 114, 124)),
        # Ilhas de pedra para combate no meio do lago
        xml_part("IlhaValeCentro", (26, 2.6, 26), (-575, 1.3, -20), (118, 120, 126), MAT_COBBLESTONE, shape=SHAPE_CYLINDER, rot=(0, 0, 90)),
        build_konoha_lantern("LanternaVale_1", -490, 2.2, -36),
        build_konoha_lantern("LanternaVale_2", -490, 2.2, -4),
    ]

    # 2. INSTÂNCIA — ALDEIA DA AREIA / SUNAGAKURE (X = 560, Z = -20)
    sand_col = (218, 184, 116)
    sandstone = (196, 158, 98)
    suna_items: list[str] = [
        xml_part("TerrenoDesertoSuna", (230, 4, 230), (560, -2, -20), sand_col, MAT_SAND),
        # Muralha circular / paredões de arenito
        xml_part("MuralhaSunaNorte", (190, 22, 10), (560, 11, -126), sandstone, MAT_CONCRETE),
        xml_part("MuralhaSunaSul", (190, 22, 10), (560, 11, 86), sandstone, MAT_CONCRETE),
        xml_part("MuralhaSunaLeste", (10, 22, 210), (664, 11, -20), sandstone, MAT_CONCRETE),
        # Cúpulas residenciais estilo Sunagakure
        xml_part("CupulaSuna_1", (26, 22, 26), (546, 11, -82), sandstone, MAT_CONCRETE, shape=SHAPE_BALL),
        xml_part("CupulaSuna_2", (32, 26, 32), (618, 13, -72), (186, 148, 92), MAT_CONCRETE, shape=SHAPE_BALL),
        xml_part("CupulaSuna_3", (28, 24, 28), (618, 12, 42), sandstone, MAT_CONCRETE, shape=SHAPE_BALL),
        xml_part("TorreKazekage", (22, 34, 22), (636, 17, -20), (176, 138, 86), MAT_CONCRETE),
        # Oásis do Deserto + Mercado do Mercador Nômade
        xml_part("AguaOasisSuna", (34, 1.0, 28), (542, 0.5, 34), (48, 178, 216), MAT_SMOOTH_PLASTIC, can_collide=False, transparency=0.25),
        build_market_stall("MercadoSuna", 518.0, -4.0, 0.0, (196, 116, 48)),
        build_konoha_lantern("LanternaSuna_1", 502, 0.0, -34),
        build_konoha_lantern("LanternaSuna_2", 502, 0.0, -6),
    ]

    # 3. INSTÂNCIA — FLORESTA DA MORTE / TORRE CENTRAL & PONTE TENCHI (X = 0, Z = -520)
    floresta_morte_items: list[str] = [
        xml_part("TerrenoFlorestaMorte", (240, 4, 240), (0, -2, -520), (54, 102, 52), MAT_GRASS),
        # Grande Ponte Tenchi na entrada Sul da instância
        xml_part("PonteTenchiBase", (14, 1.6, 56), (0, 2.2, -430), (124, 86, 52), MAT_WOOD_PLANKS),
        xml_part("PonteTenchiBordaL", (1.2, 3.2, 56), (-6.8, 3.8, -430), (88, 58, 36), MAT_WOOD),
        xml_part("PonteTenchiBordaR", (1.2, 3.2, 56), (6.8, 3.8, -430), (88, 58, 36), MAT_WOOD),
        # Torre Central do Exame Chūnin (escalável)
        xml_part("TorreCentralBase", (34, 26, 34), (0, 13, -530), (112, 108, 102), MAT_CONCRETE),
        xml_part("TorreCentralMeio", (26, 22, 26), (0, 36, -530), (124, 118, 110), MAT_CONCRETE),
        xml_part("TorreCentralTelhado", (34, 4, 34), (0, 49, -530), (62, 92, 66), MAT_SLATE),
        # Árvores gigantes cercando a Torre Central
        build_giant_shinobi_tree("ArvoreMorte_1", -76, -482, 58, 9.0, [(18, 70, 26, 6.4), (34, -40, 24, 6.0)], rng),
        build_giant_shinobi_tree("ArvoreMorte_2", 76, -482, 60, 9.2, [(18, -70, 26, 6.4), (34, 40, 24, 6.0)], rng),
        build_giant_shinobi_tree("ArvoreMorte_3", -82, -578, 62, 9.4, [(20, 120, 26, 6.4), (36, 15, 24, 6.0)], rng),
        build_giant_shinobi_tree("ArvoreMorte_4", 82, -578, 62, 9.4, [(20, -120, 26, 6.4), (36, -15, 24, 6.0)], rng),
        build_konoha_lantern("LanternaMorte_1", -10, 0.0, -456),
        build_konoha_lantern("LanternaMorte_2", 10, 0.0, -456),
    ]

    return konoha_details, vale_items, suna_items, floresta_morte_items


def build_map_items() -> list[str]:
    rng = random.Random(42)

    # 1. Chão principal (320 x 320 studs, superfície em Y = 0)
    ground_parts = [
        xml_part(
            "TerrenoGrama",
            size=(320, 4, 320),
            pos=(0, -2, 0),
            color=(86, 148, 72),
            material=MAT_GRASS,
        ),
        # Praça Central da Folha com anel externo de pedra, marco shinobi espiral vermelho e lanternas
        xml_part(
            "PracaAnelExterno",
            size=(0.24, 22.0, 22.0),
            pos=(0, 0.12, 0),
            rot=(0, 0, 90),
            color=(128, 122, 114),
            material=MAT_COBBLESTONE,
            shape=SHAPE_CYLINDER,
        ),
        xml_part(
            "PracaCentral",
            size=(0.3, 18, 18),
            pos=(0, 0.15, 0),
            rot=(0, 0, 90),
            color=(172, 164, 148),
            material=MAT_SLATE,
            shape=SHAPE_CYLINDER,
        ),
        # Detalhe estilizado do emblema espiral vermelho da Folha (plano, sem colisão)
        xml_part(
            "EmblemaFolhaAnelExt",
            size=(0.06, 10.6, 10.6),
            pos=(0, 0.31, 0),
            rot=(0, 0, 90),
            color=(178, 44, 38),
            material=MAT_SMOOTH_PLASTIC,
            shape=SHAPE_CYLINDER,
            can_collide=False,
        ),
        xml_part(
            "EmblemaFolhaCentro",
            size=(0.07, 9.0, 9.0),
            pos=(0, 0.315, 0),
            rot=(0, 0, 90),
            color=(172, 164, 148),
            material=MAT_SLATE,
            shape=SHAPE_CYLINDER,
            can_collide=False,
        ),
        xml_part(
            "EmblemaFolhaPontaNorte",
            size=(1.1, 0.06, 3.6),
            pos=(0, 0.32, -6.5),
            color=(178, 44, 38),
            material=MAT_SMOOTH_PLASTIC,
            can_collide=False,
        ),
        xml_part(
            "EmblemaFolhaAbaNO",
            size=(2.8, 0.06, 0.9),
            pos=(-4.6, 0.32, -4.6),
            rot=(0, 45, 0),
            color=(178, 44, 38),
            material=MAT_SMOOTH_PLASTIC,
            can_collide=False,
        ),
        xml_part(
            "EmblemaFolhaAbaNE",
            size=(2.8, 0.06, 0.9),
            pos=(4.6, 0.32, -4.6),
            rot=(0, -45, 0),
            color=(178, 44, 38),
            material=MAT_SMOOTH_PLASTIC,
            can_collide=False,
        ),
        # 4 Lanternas tradicionais de madeira ao redor da praça (livres de todas as avenidas)
        build_konoha_lantern("LanternaPraca_NO", -8.5, 0.0, -8.5, height=5.8),
        build_konoha_lantern("LanternaPraca_NE", 8.5, 0.0, -8.5, height=5.8),
        build_konoha_lantern("LanternaPraca_SO", -8.5, 0.0, 8.5, height=5.8),
        build_konoha_lantern("LanternaPraca_SE", 5.8, 0.0, 10.6, height=5.8),
    ]

    # 2. Avenidas de paralelepípedo/arenito quente da vila com meio-fio de pedra sutil
    trail_color = (178, 154, 122)
    curb_color = (136, 132, 124)
    trail_segments = [
        # Norte (até a ponte do lago elevado)
        ("TrilhaNorte1", (8, 0.2, 26), (0, 0.1, -20), (0, 0, 0)),
        ("TrilhaNorte2", (8, 0.2, 12), (2.2, 0.1, -36.5), (0, -18, 0)),
        ("TrilhaNorte3", (8, 0.2, 24), (4, 0.1, -103.5), (0, 0, 0)),
        # Sul (ligando SpawnInicial à ArenaEscalada)
        ("TrilhaSul1", (8, 0.2, 24), (0, 0.1, 19), (0, 0, 0)),
        # Leste (até as elevações/colinas)
        ("TrilhaLeste1", (36, 0.2, 8), (24, 0.1, 0), (0, 0, 0)),
        ("TrilhaLeste2", (28, 0.2, 8), (52, 0.1, 4), (0, -10, 0)),
        # Oeste (até o Portão Principal da Aldeia da Folha)
        ("TrilhaOeste1", (34, 0.2, 8), (-24, 0.1, 0), (0, 0, 0)),
        ("TrilhaOeste2", (32, 0.2, 8), (-52, 0.1, -6), (0, 12, 0)),
        ("TrilhaPortaoOeste", (26, 0.2, 10), (-74, 0.1, -6), (0, 0, 0)),
        # Sudeste (ligando SpawnInicial à entrada da AreaCombate em X=19, Z=20)
        ("TrilhaAreaCombate", (5.5, 0.2, 19.0), (12.3, 0.1, 13.0), (0, 43.5, 0)),
    ]
    trail_parts = [
        xml_part(name, size, pos, trail_color, MAT_COBBLESTONE, rot=rot)
        for name, size, pos, rot in trail_segments
    ]
    # Meio-fio de pedra sutil ao longo das 4 avenidas principais saindo da praça
    curb_segments = [
        ("MeioFioNorteEsq", (0.55, 0.34, 22.0), (-4.25, 0.17, -22.0)),
        ("MeioFioNorteDir", (0.55, 0.34, 22.0), (4.25, 0.17, -22.0)),
        ("MeioFioSulEsq", (0.55, 0.34, 18.0), (-4.25, 0.17, 20.0)),
        ("MeioFioSulDir", (0.55, 0.34, 18.0), (4.25, 0.17, 20.0)),
        ("MeioFioLesteN", (30.0, 0.34, 0.55), (26.0, 0.17, -4.25)),
        ("MeioFioLesteS", (30.0, 0.34, 0.55), (26.0, 0.17, 4.25)),
        ("MeioFioOesteN", (28.0, 0.34, 0.55), (-25.0, 0.17, -4.25)),
        ("MeioFioOesteS", (28.0, 0.34, 0.55), (-25.0, 0.17, 4.25)),
    ]
    for cname, csize, cpos in curb_segments:
        trail_parts.append(xml_part(cname, csize, cpos, curb_color, MAT_SLATE))

    # 3. Lago Elevado / Piscina de Treinamento Shinobi e Ponte ao Norte (Z = -66)
    # Muralha baixa de pedra (Y = 0..4), água não-colidível em Y = 3.2 com fundo em Y = 0.35
    wall_stone = (132, 136, 140)
    pond_parts = [
        # Fundo de areia visível sob a água
        xml_part(
            "FundoLago",
            size=(46, 0.35, 28),
            pos=(4, 0.175, -66),
            color=(172, 148, 108),
            material=MAT_SAND,
        ),
        # Água para WaterWalk: CanCollide = False, superfície superior em Y = 3.2
        xml_part(
            "AguaLago",
            size=(44, 3.0, 26),
            pos=(4, 1.7, -66),
            color=(56, 168, 220),
            material=MAT_SMOOTH_PLASTIC,
            can_collide=False,
            transparency=0.25,
        ),
        # Muralhas de contenção da represa (Y = 0..4.0)
        xml_part("MuralhaLagoNorte", (49, 4.0, 2.5), (4, 2.0, -80.25), wall_stone, MAT_SLATE),
        xml_part("MuralhaLagoSul", (49, 4.0, 2.5), (4, 2.0, -51.75), wall_stone, MAT_SLATE),
        xml_part("MuralhaLagoOeste", (2.5, 4.0, 26.0), (-19.25, 2.0, -66.0), wall_stone, MAT_SLATE),
        xml_part("MuralhaLagoLeste", (2.5, 4.0, 26.0), (27.25, 2.0, -66.0), wall_stone, MAT_SLATE),
        # Rampas de entrada/saída do lago (lado Oeste e Leste da muralha Sul)
        # Externas: sobem de Y=0 até Y=4.0 encostando em Z=-50.5 (rot Y=180 aponta parede alta para -Z)
        xml_part(
            "RampaLagoExtOeste",
            size=(6, 4.0, 8),
            pos=(-10, 2.0, -46.5),
            rot=(0, 180, 0),
            color=trail_color,
            material=MAT_SAND,
            class_name="WedgePart",
        ),
        xml_part(
            "RampaLagoExtLeste",
            size=(6, 4.0, 8),
            pos=(18, 2.0, -46.5),
            rot=(0, 180, 0),
            color=trail_color,
            material=MAT_SAND,
            class_name="WedgePart",
        ),
        # Internas: descem de Z=-53.0 (Y=4.0) até o fundo do lago em Z=-59.0 (Y=0.35)
        xml_part(
            "RampaLagoIntOeste",
            size=(6, 3.65, 6),
            pos=(-10, 2.175, -56.0),
            rot=(0, 0, 0),
            color=(172, 148, 108),
            material=MAT_SAND,
            class_name="WedgePart",
        ),
        xml_part(
            "RampaLagoIntLeste",
            size=(6, 3.65, 6),
            pos=(18, 2.175, -56.0),
            rot=(0, 0, 0),
            color=(172, 148, 108),
            material=MAT_SAND,
            class_name="WedgePart",
        ),
        # Ponte de madeira atravessando o lago (centro em Y = 4.2, topo em Y = 4.6)
        xml_part(
            "PonteTabuleiro",
            size=(8, 0.8, 31),
            pos=(4, 4.2, -66),
            color=(138, 96, 62),
            material=MAT_WOOD_PLANKS,
        ),
        xml_part(
            "PonteRampaSul",
            size=(8, 4.6, 10),
            pos=(4, 2.3, -45.5),
            rot=(0, 180, 0),
            color=(138, 96, 62),
            material=MAT_WOOD_PLANKS,
            class_name="WedgePart",
        ),
        xml_part(
            "PonteRampaNorte",
            size=(8, 4.6, 10),
            pos=(4, 2.3, -86.5),
            rot=(0, 0, 0),
            color=(138, 96, 62),
            material=MAT_WOOD_PLANKS,
            class_name="WedgePart",
        ),
        # Corrimãos laterais da ponte em vermelho-laca tradicional japonês
        xml_part("CorrimaoEsq", (0.5, 2.0, 31), (0.25, 5.6, -66), (178, 38, 34), MAT_WOOD),
        xml_part("CorrimaoDir", (0.5, 2.0, 31), (7.75, 5.6, -66), (178, 38, 34), MAT_WOOD),
        xml_part("CorrimaoTopoEsq", (0.7, 0.3, 31.4), (0.25, 6.7, -66), (56, 36, 26), MAT_WOOD),
        xml_part("CorrimaoTopoDir", (0.7, 0.3, 31.4), (7.75, 6.7, -66), (56, 36, 26), MAT_WOOD),
    ]
    # 4 Postes vermelhos com lanternas âmbar nas 4 pontas da ponte
    bridge_corners = [
        ("SO", 0.25, -50.8),
        ("SE", 7.75, -50.8),
        ("NO", 0.25, -81.2),
        ("NE", 7.75, -81.2),
    ]
    for btag, bx, bz in bridge_corners:
        pond_parts.extend([
            xml_part(f"PostePonte_{btag}", (0.85, 3.8, 0.85), (bx, 6.5, bz), (178, 38, 34), MAT_WOOD),
            xml_part(f"LanternaPonte_{btag}", (0.95, 1.05, 0.95), (bx, 8.9, bz), (255, 198, 88), MAT_NEON),
            xml_part(f"TampaPonte_{btag}", (1.35, 0.35, 1.35), (bx, 9.6, bz), (56, 36, 26), MAT_WOOD),
        ])

    # 4. Elevações / Colinas em degraus com rampas ao Leste (para testar corrida e pulo)
    hill_color_1 = (78, 140, 66)
    hill_color_2 = (70, 132, 60)
    elevation_parts = [
        # Primeiro platô (altura 5)
        xml_part("Plato1", (36, 5, 44), (84, 2.5, 6), hill_color_1, MAT_GRASS),
        # Rampa de subida para o platô 1 (WedgePart tem parede alta em +Z; rot Y=+90 aponta para +X)
        xml_part(
            "RampaPlato1",
            size=(12, 5, 16),
            pos=(58, 2.5, 6),
            rot=(0, 90, 0),
            color=trail_color,
            material=MAT_SAND,
            class_name="WedgePart",
        ),
        # Segundo platô (altura 10)
        xml_part("Plato2", (26, 10, 28), (110, 5.0, 12), hill_color_2, MAT_GRASS),
        xml_part(
            "RampaPlato2",
            size=(10, 5, 14),
            pos=(90, 7.5, 12),
            rot=(0, 90, 0),
            color=trail_color,
            material=MAT_SAND,
            class_name="WedgePart",
        ),
        # Degraus/plataformas de pedra para testar pulo ao lado do platô
        xml_part("DegrauPedra1", (7, 2.5, 7), (72, 1.25, -24), (135, 138, 142), MAT_SLATE),
        xml_part("DegrauPedra2", (7, 5.0, 7), (82, 2.5, -24), (135, 138, 142), MAT_SLATE),
        xml_part("DegrauPedra3", (7, 7.5, 7), (92, 3.75, -24), (135, 138, 142), MAT_SLATE),
        # Mirante/Pagode de madeira no topo do Plato2 (Y = 10)
        build_pagoda_lookout(112.0, 10.0, 12.0),
    ]

    # 5. Obstáculos naturais no Bosque Oeste (tronco caído para pular + clareira)
    west_props = [
        xml_part(
            "TroncoCaido",
            size=(12, 2.2, 2.2),
            pos=(-46, 1.1, -6),
            rot=(0, 82, 0),
            color=(102, 72, 46),
            material=MAT_WOOD,
            shape=SHAPE_CYLINDER,
        ),
    ]

    # 5B. Arena de Treinamento de Escalada, Wall-Jump e Ledge Vault ao Sul (Z = +28 até +95)
    arena_stone = (128, 132, 138)
    arena_wood = (138, 96, 60)
    arena_dark_wood = (104, 70, 44)
    arena_climbing_parts = [
        # Pátio de areia batida da arena
        xml_part(
            "PatioArenaEscalada",
            size=(76, 0.2, 68),
            pos=(0, 0.1, 62),
            color=(172, 144, 104),
            material=MAT_SAND,
        ),
        # --- Torre / Muralha de Escalada em Madeira e Pedra (altura 26, largura 22) ---
        # Face frontal lisa em Z = 72 para WallRun contínuo até LedgeVault no topo (Y = 26.6)
        xml_part("TorreEscaladaBasePedra", (22, 8, 12), (0, 4.0, 78), arena_stone, MAT_SLATE),
        xml_part("TorreEscaladaCorpoMadeira", (22, 18, 12), (0, 17.0, 78), arena_wood, MAT_WOOD_PLANKS),
        xml_part("TorreEscaladaTopo", (22, 0.6, 12), (0, 26.3, 78), (154, 114, 74), MAT_WOOD_PLANKS),
        # Pilares decorativos na borda traseira do topo (Z = 83)
        xml_part("TorrePosteEsq", (1.4, 5.0, 1.4), (-8, 29.1, 83), arena_dark_wood, MAT_WOOD),
        xml_part("TorrePosteDir", (1.4, 5.0, 1.4), (8, 29.1, 83), arena_dark_wood, MAT_WOOD),
        xml_part("TorreVigaTopo", (19, 1.2, 1.6), (0, 31.8, 83), (168, 52, 44), MAT_WOOD),
        # --- Corredor de Wall-Jump (duas paredes paralelas separadas por 14 studs, altura 28) ---
        xml_part("CorredorParedeOeste", (3, 28, 22), (18.5, 14.0, 55), arena_stone, MAT_SLATE),
        xml_part("CorredorParedeLeste", (3, 28, 22), (35.5, 14.0, 55), arena_stone, MAT_SLATE),
        # Faixas de madeira nas faces externas das paredes (estética ninja sem afetar o vão interno)
        xml_part("CorredorMolduraOeste", (0.4, 28, 22), (16.8, 14.0, 55), arena_wood, MAT_WOOD_PLANKS),
        xml_part("CorredorMolduraLeste", (0.4, 28, 22), (37.2, 14.0, 55), arena_wood, MAT_WOOD_PLANKS),
        # Plataforma alta no topo do corredor (Y = 28.0)
        xml_part("PlataformaTopoWallJump", (20, 1.2, 10), (27.0, 27.4, 71.0), arena_wood, MAT_WOOD_PLANKS),
        # Passarela conectando o topo do corredor de Wall-Jump ao topo da Torre de Escalada
        xml_part("PassarelaElevada", (7, 0.8, 6), (14.0, 26.8, 74.0), arena_wood, MAT_WOOD_PLANKS),
        # --- Sequência de Pilares / Beiradas de Ledge Vault (alturas 4, 7 e 10 studs) ---
        xml_part("PilarVault_4", (8, 4.0, 6), (-24, 2.0, 38), arena_stone, MAT_SLATE),
        xml_part("PilarVault_4_Topo", (8, 0.4, 6), (-24, 4.2, 38), arena_wood, MAT_WOOD_PLANKS),
        xml_part("PilarVault_7", (8, 7.0, 6), (-24, 3.5, 48), arena_stone, MAT_SLATE),
        xml_part("PilarVault_7_Topo", (8, 0.4, 6), (-24, 7.2, 48), arena_wood, MAT_WOOD_PLANKS),
        xml_part("PilarVault_10", (8, 10.0, 6), (-24, 5.0, 58), arena_stone, MAT_SLATE),
        xml_part("PilarVault_10_Topo", (8, 0.4, 6), (-24, 10.2, 58), arena_wood, MAT_WOOD_PLANKS),
        # --- Árvores Gigantes de Treinamento (tronco reto ~28 studs + plataformas nos galhos) ---
        build_training_giant_tree("ArvoreTreinoGigante_1", -26.0, 78.0, trunk_h=28.0, platform_angle_deg=25.0),
        build_training_giant_tree("ArvoreTreinoGigante_2", -14.0, 90.0, trunk_h=29.0, platform_angle_deg=-35.0),
        build_training_giant_tree("ArvoreTreinoGigante_3", 22.0, 86.0, trunk_h=28.0, platform_angle_deg=155.0),
    ]

    # 5C. Área de Combate Taijutsu (Dojo ao Ar Livre) centrada em X = 32, Z = 26
    dojo_floor_color = (162, 118, 76)
    dojo_border_color = (92, 60, 38)
    dojo_cap_color = (74, 46, 28)
    dojo_lantern_color = (255, 198, 88)
    dojo_stone_color = (142, 146, 152)
    dojo_counter_stone_color = (112, 48, 52)

    combat_area_parts = [
        # Piso de Treinamento (topo em Y = 0.4)
        xml_part(
            "PisoDojo",
            size=(26.0, 0.4, 24.0),
            pos=(32.0, 0.2, 26.0),
            color=dojo_floor_color,
            material=MAT_WOOD_PLANKS,
        ),
        # Bordas baixas de madeira escura (abertura na face Oeste em Z = 17..23 para a trilha)
        xml_part("BordaNorte", (27.6, 0.65, 0.8), (32.0, 0.325, 13.6), dojo_border_color, MAT_WOOD),
        xml_part("BordaSul", (27.6, 0.65, 0.8), (32.0, 0.325, 38.4), dojo_border_color, MAT_WOOD),
        xml_part("BordaLeste", (0.8, 0.65, 24.0), (45.4, 0.325, 26.0), dojo_border_color, MAT_WOOD),
        xml_part("BordaOesteNorte", (0.8, 0.65, 3.0), (18.6, 0.325, 15.5), dojo_border_color, MAT_WOOD),
        xml_part("BordaOesteSul", (0.8, 0.65, 15.0), (18.6, 0.325, 30.5), dojo_border_color, MAT_WOOD),
        # Degrau/soleira suave na entrada (X = 19, Z = 20)
        xml_part("SoleiraEntrada", (1.2, 0.28, 6.0), (18.4, 0.14, 20.0), dojo_border_color, MAT_WOOD),
        # 4 Bases circulares de pedra exatamente nas posições onde os Dummies nascem
        xml_part(
            "BaseDummy_1",
            size=(0.24, 3.8, 3.8),
            pos=(26.0, 0.42, 22.0),
            rot=(0.0, 0.0, 90.0),
            color=dojo_stone_color,
            material=MAT_SLATE,
            shape=SHAPE_CYLINDER,
        ),
        xml_part(
            "BaseDummy_2",
            size=(0.24, 3.8, 3.8),
            pos=(38.0, 0.42, 22.0),
            rot=(0.0, 0.0, 90.0),
            color=dojo_stone_color,
            material=MAT_SLATE,
            shape=SHAPE_CYLINDER,
        ),
        xml_part(
            "BaseDummy_3",
            size=(0.24, 3.8, 3.8),
            pos=(32.0, 0.42, 32.0),
            rot=(0.0, 0.0, 90.0),
            color=dojo_stone_color,
            material=MAT_SLATE,
            shape=SHAPE_CYLINDER,
        ),
        xml_part(
            "BaseDummy_4",
            size=(0.24, 3.8, 3.8),
            pos=(26.0, 0.42, 32.0),
            rot=(0.0, 0.0, 90.0),
            color=dojo_counter_stone_color,
            material=MAT_SLATE,
            shape=SHAPE_CYLINDER,
        ),
    ]

    # 4 Postes de canto com lanternas quentes (Neon âmbar/dourado)
    dojo_corners = [
        ("NO", 18.6, 13.6),
        ("NE", 45.4, 13.6),
        ("SO", 18.6, 38.4),
        ("SE", 45.4, 38.4),
    ]
    for tag, cx, cz in dojo_corners:
        combat_area_parts.extend([
            xml_part(f"PosteBase_{tag}", (1.4, 0.8, 1.4), (cx, 0.4, cz), dojo_stone_color, MAT_SLATE),
            xml_part(f"PosteColuna_{tag}", (0.85, 6.6, 0.85), (cx, 3.7, cz), dojo_border_color, MAT_WOOD),
            xml_part(f"PosteLanterna_{tag}", (1.05, 1.15, 1.05), (cx, 7.55, cz), dojo_lantern_color, MAT_NEON),
            xml_part(f"PosteTampa_{tag}", (1.5, 0.35, 1.5), (cx, 8.3, cz), dojo_cap_color, MAT_WOOD),
        ])

    # Portal Torii na entrada do Dojo e os 3 troncos clássicos do Campo de Treinamento 7
    combat_area_parts.append(build_torii_gate(18.6, 20.0))
    combat_area_parts.append(build_training_posts(48.5, (22.0, 26.0, 30.0)))

    # 5D. Vila da Folha (Konoha): Portão Principal, Barraca de Ramen, Casas Tradicionais e Mansão Hokage
    vila_konoha_items = [
        build_konoha_gate(),
        build_ichiraku_ramen(-22.0, 16.0),
        build_konoha_house("CasaKonoha_1", -40.0, -28.0, width=18.0, depth=14.0, height=14.0, roof_color=(52, 88, 62), door_side="S"),
        build_konoha_house("CasaKonoha_2", -42.0, 26.0, width=14.0, depth=12.0, height=13.0, roof_color=(156, 78, 56), door_side="N"),
        build_konoha_house("CasaKonoha_3", 34.0, -28.0, width=16.0, depth=14.0, height=14.0, roof_color=(52, 88, 62), door_side="S"),
        build_hokage_tower(-38.0, -62.0),
    ]

    # 5E. Monte dos Kages na borda Norte (X = 4, Z = -132)
    monte_kages_items = [
        build_hokage_rock(4.0, -132.0),
    ]

    # 5F. Alvos de Shuriken no Campo de Treinamento 7 (X = 48..58, Z = 14..38, voltados para X=32, Z=26)
    shuriken_targets_items = [
        build_shuriken_target("ShurikenTarget_1", 52.5, 16.5, target_y=4.6, yaw_deg=24.0, disc_diameter=3.8),
        build_shuriken_target("ShurikenTarget_2", 55.5, 24.0, target_y=5.2, yaw_deg=5.0, disc_diameter=3.8),
        build_shuriken_target("ShurikenTarget_3", 52.5, 35.5, target_y=4.6, yaw_deg=-24.0, disc_diameter=3.8),
        build_shuriken_target("ShurikenTarget_4", 57.5, 19.5, target_y=10.5, yaw_deg=14.0, disc_diameter=4.2),
        build_shuriken_target("ShurikenTarget_5", 57.5, 32.5, target_y=12.2, yaw_deg=-14.0, disc_diameter=4.2),
    ]

    # 5G. Percurso de Parkour Cronometrado (Praça -> ArenaEscalada -> Plataformas -> AguaLago -> Ponte Norte)
    parkour_plank = (146, 106, 68)
    parkour_trim = (56, 178, 212)
    parkour_items = [
        # Plataformas aéreas conectando o topo do corredor de Wall-Jump (27, 28, 71) ao telhado da CasaKonoha_3 (34, 15.8, -28)
        xml_part("PlataformaParkour_1", (10.0, 0.8, 10.0), (44.0, 22.0, 48.0), parkour_plank, MAT_WOOD_PLANKS),
        xml_part("PlataformaParkour_1_Friso", (10.4, 0.25, 10.4), (44.0, 21.55, 48.0), parkour_trim, MAT_NEON),
        xml_part("PlataformaParkour_2", (10.0, 0.8, 10.0), (60.0, 16.5, 22.0), parkour_plank, MAT_WOOD_PLANKS),
        xml_part("PlataformaParkour_2_Friso", (10.4, 0.25, 10.4), (60.0, 16.05, 22.0), parkour_trim, MAT_NEON),
        xml_part("PlataformaParkour_3", (11.0, 0.8, 11.0), (50.0, 17.1, -4.0), parkour_plank, MAT_WOOD_PLANKS),
        xml_part("PlataformaParkour_3_Friso", (11.4, 0.25, 11.4), (50.0, 16.65, -4.0), parkour_trim, MAT_NEON),
        # 6 Checkpoints (0 = Início verde, 1..4 = Ciano, 5 = Chegada dourada)
        build_parkour_checkpoint("ParkourCP_0", 0.0, 0.2, 16.0, 0.0, (62, 232, 122)),
        build_parkour_checkpoint("ParkourCP_1", -24.0, 10.4, 58.0, 0.0, (48, 212, 255)),
        build_parkour_checkpoint("ParkourCP_2", 27.0, 28.0, 71.0, 25.0, (48, 212, 255)),
        build_parkour_checkpoint("ParkourCP_3", 50.0, 17.5, -4.0, -25.0, (48, 212, 255)),
        build_parkour_checkpoint("ParkourCP_4", 17.0, 3.2, -66.0, -20.0, (48, 212, 255)),
        build_parkour_checkpoint("ParkourCP_5", 4.0, 0.2, -95.0, 0.0, (255, 200, 62)),
    ]

    # 6. Árvores espalhadas (mantendo a clareira central, trilhas, lago, colinas, arena e construções de Konoha livres)
    trees: list[str] = []
    tree_idx = 0

    def is_clear_for_tree(x: float, z: float) -> bool:
        # Clareira central
        if math.hypot(x, z) < 25:
            return False
        # Trilha Norte + Lago Elevado e Rampas
        if -12 <= x <= 20 and -122 <= z <= -12:
            return False
        if -26 <= x <= 34 and -96 <= z <= -40:
            return False
        # Monte dos Kages (Borda Norte)
        if -68 <= x <= 76 and z <= -112:
            return False
        # Trilha Sul + ArenaEscalada
        if -10 <= x <= 10 and 8 <= z <= 32:
            return False
        if -44 <= x <= 44 and 24 <= z <= 102:
            return False
        # AreaCombate (Dojo + Portal Torii + Troncos de Treino 7 + Alvos de Shuriken)
        if 13 <= x <= 65 and 10 <= z <= 42:
            return False
        # Corredor aéreo do PercursoParkour
        if 36 <= x <= 68 and -12 <= z <= 56:
            return False
        # Trilha Leste + Colinas + Mirante
        if 12 <= x <= 132 and -32 <= z <= 34:
            return False
        # Trilha Oeste + Portão Principal + Muralha da Vila
        if -86 <= x <= -12 and -18 <= z <= 10:
            return False
        if -78 <= x <= -56 and -82 <= z <= 70:
            return False
        # Barraca de Ramen Ichiraku (-22, 16)
        if -32 <= x <= -11 and 6 <= z <= 26:
            return False
        # Casa 1 (-40, -28)
        if -54 <= x <= -26 and -40 <= z <= -16:
            return False
        # Casa 2 (-42, 26)
        if -54 <= x <= -30 and 15 <= z <= 38:
            return False
        # Casa 3 (34, -28)
        if 21 <= x <= 47 and -40 <= z <= -16:
            return False
        # Casa 4 / Mansão Hokage (-38, -62)
        if -53 <= x <= -23 and -76 <= z <= -48:
            return False
        return True

    # Cerejeiras (Sakura) pontuando a praça central e as margens do lago
    sakura_spots = [
        (-16.0, -15.0, 0.92, 18.0),
        (15.0, -15.0, 0.95, 72.0),
        (-11.0, 21.0, 0.88, 130.0),
        (-24.0, -44.0, 1.05, 45.0),
        (33.0, -52.0, 1.02, 210.0),
        (34.0, -84.0, 1.08, 305.0),
    ]
    for idx, (sx, sz, sscale, syaw) in enumerate(sakura_spots, start=1):
        trees.append(build_sakura_tree(f"CerejeiraSakura_{idx}", sx, sz, sscale, syaw))

    # Anel natural ao redor da borda do mapa (evitando o Monte dos Kages)
    for angle_deg in range(0, 360, 12):
        rad = math.radians(angle_deg)
        dist = rng.uniform(128, 148)
        x = math.cos(rad) * dist
        z = math.sin(rad) * dist
        if -72 <= x <= 80 and z <= -110:
            continue
        tree_idx += 1
        trees.append(build_tree(f"ArvoreBorda_{tree_idx}", x, z, rng.uniform(1.0, 1.45), rng.uniform(0, 360), rng))

    # Árvores internas espalhadas pela floresta
    attempts = 0
    placed_coords: list[tuple[float, float]] = [(sx, sz) for sx, sz, _, _ in sakura_spots]
    while len(placed_coords) < 38 + len(sakura_spots) and attempts < 450:
        attempts += 1
        x = rng.uniform(-118, 118)
        z = rng.uniform(-118, 118)
        if not is_clear_for_tree(x, z):
            continue
        if any(math.hypot(x - px, z - pz) < 16 for px, pz in placed_coords):
            continue
        placed_coords.append((x, z))
        tree_idx += 1
        trees.append(build_tree(f"Arvore_{tree_idx}", x, z, rng.uniform(0.85, 1.35), rng.uniform(0, 360), rng))

    # 7. Pedras decorativas pelo mapa (sem sobrepor construções, portão, Torii ou pagode)
    rock_spots = [
        (-23, 0, -14, 4.5, 2.8, 4.0, 25),
        (21, 0, -14, 4.5, 2.8, 4.0, 15),
        (-56, 0, 10, 5.2, 3.0, 4.6, 40),
        (-56, 0, -26, 6.2, 4.0, 5.4, 12),
        (-56, 0, 42, 5.8, 3.2, 5.0, 50),
        (32, 0, -58, 4.8, 2.6, 4.2, 33),
        (-24, 0, -84, 5.4, 3.2, 4.6, 80),
        (102, 10, 2, 3.8, 2.4, 3.4, 20),   # Pedra no topo do platô 2 (longe do mirante)
        (120, 10, 22, 3.5, 2.2, 3.2, 55),
    ]
    rocks = [
        build_rock(f"Pedra_{i + 1}", x, yb, z, sx, sy, sz, yaw)
        for i, (x, yb, z, sx, sy, sz, yaw) in enumerate(rock_spots)
    ]

    # 7B. Etapa G — Expansão do Mundo Aberto (Floresta Densa, Bosque Gigante, Desfiladeiro e Clareira Sul)
    extra_ground, floresta_densa_items, bosque_gigante_items, desfiladeiro_items, clareira_renegados_items = (
        build_open_world_expansion(rng)
    )
    ground_parts.extend(extra_ground)

    # 7C. Detalhamento extra de Konoha + 3 Instâncias Icônicas de Naruto (Vale do Fim, Sunagakure, Floresta da Morte)
    konoha_market_items, vale_do_fim_items, suna_items, floresta_morte_items = build_naruto_instances(rng)
    vila_konoha_items.extend(konoha_market_items)

    # 8. SpawnLocation na clareira central
    spawn = xml_part(
        "SpawnInicial",
        size=(6, 0.4, 6),
        pos=(0, 0.35, 0),
        color=(214, 212, 204),
        material=MAT_SLATE,
        class_name="SpawnLocation",
        extra_props='<int name="Duration">0</int><bool name="Neutral">true</bool>',
    )

    return [
        spawn,
        xml_folder(
            "MapaTeste",
            [
                xml_folder("Chao", ground_parts),
                xml_folder("Trilha", trail_parts),
                xml_folder("VilaKonoha", vila_konoha_items),
                xml_folder("MonteKages", monte_kages_items),
                xml_folder("LagoEPonte", pond_parts),
                xml_folder("ArenaEscalada", arena_climbing_parts),
                xml_folder("AreaCombate", combat_area_parts),
                xml_folder("AlvosShuriken", shuriken_targets_items),
                xml_folder("PercursoParkour", parkour_items),
                xml_folder("Elevacoes", elevation_parts),
                xml_folder("DetalhesBosque", west_props),
                xml_folder("Arvores", trees),
                xml_folder("Pedras", rocks),
                xml_folder("FlorestaDensa", floresta_densa_items),
                xml_folder("BosqueArvoresGigantes", bosque_gigante_items),
                xml_folder("DesfiladeiroPedras", desfiladeiro_items),
                xml_folder("ClareiraRenegados", clareira_renegados_items),
                xml_folder("Instancia_ValeDoFim", vale_do_fim_items),
                xml_folder("Instancia_AldeiaDaAreia", suna_items),
                xml_folder("Instancia_FlorestaDaMorte", floresta_morte_items),
            ],
        ),
    ]


def build_rbxlx() -> str:
    workspace_children = "\n".join(build_map_items())

    replicated_storage_scripts = [
        xml_script(
            "ModuleScript",
            "MovementConfig",
            SRC / "ReplicatedStorage" / "MovementConfig.luau",
        ),
    ]
    combat_config_path = SRC / "ReplicatedStorage" / "CombatConfig.luau"
    if combat_config_path.exists():
        replicated_storage_scripts.append(
            xml_script("ModuleScript", "CombatConfig", combat_config_path)
        )
    else:
        print(f"Aviso: {combat_config_path} ainda nao existe; CombatConfig sera incluido no proximo build.")
    custom_config_path = SRC / "ReplicatedStorage" / "CharacterCustomizationConfig.luau"
    if custom_config_path.exists():
        replicated_storage_scripts.append(
            xml_script("ModuleScript", "CharacterCustomizationConfig", custom_config_path)
        )

    shared_dir = SRC / "ReplicatedStorage" / "Shared"
    if shared_dir.exists():
        shared_modules = [
            xml_script("ModuleScript", p.stem, p)
            for p in sorted(shared_dir.glob("*.luau"))
        ]
        if shared_modules:
            replicated_storage_scripts.append(xml_folder("Shared", shared_modules))

    replicated_storage_scripts_xml = "\n\t\t".join(replicated_storage_scripts)

    server_scripts = [
        xml_script(
            "Script",
            "PlayerSetup",
            SRC / "ServerScriptService" / "PlayerSetup.server.luau",
        ),
    ]
    data_bootstrap_path = SRC / "ServerScriptService" / "DataBootstrap.server.luau"
    if data_bootstrap_path.exists():
        server_scripts.append(
            xml_script("Script", "DataBootstrap", data_bootstrap_path)
        )
    core_dir = SRC / "ServerScriptService" / "Core"
    if core_dir.exists():
        core_modules = [
            xml_script("ModuleScript", p.stem, p)
            for p in sorted(core_dir.glob("*.luau"))
        ]
        if core_modules:
            server_scripts.append(xml_folder("Core", core_modules))
    combat_server_path = SRC / "ServerScriptService" / "CombatServer.server.luau"
    if combat_server_path.exists():
        server_scripts.append(
            xml_script("Script", "CombatServer", combat_server_path)
        )
    else:
        print(f"Aviso: {combat_server_path} ainda nao existe; CombatServer sera incluido no proximo build.")
    custom_server_path = SRC / "ServerScriptService" / "CharacterCustomizationServer.server.luau"
    if custom_server_path.exists():
        server_scripts.append(
            xml_script("Script", "CharacterCustomizationServer", custom_server_path)
        )
    inv_shop_server_path = SRC / "ServerScriptService" / "InventoryShopServer.server.luau"
    if inv_shop_server_path.exists():
        server_scripts.append(
            xml_script("Script", "InventoryShopServer", inv_shop_server_path)
        )
    jutsu_server_path = SRC / "ServerScriptService" / "JutsuServer.server.luau"
    if jutsu_server_path.exists():
        server_scripts.append(
            xml_script("Script", "JutsuServer", jutsu_server_path)
        )
    g2_server_path = SRC / "ServerScriptService" / "G2Server.server.luau"
    if g2_server_path.exists():
        server_scripts.append(
            xml_script("Script", "G2Server", g2_server_path)
        )
    world_env_server_path = SRC / "ServerScriptService" / "WorldEnvironmentServer.server.luau"
    if world_env_server_path.exists():
        server_scripts.append(
            xml_script("Script", "WorldEnvironmentServer", world_env_server_path)
        )
    social_server_path = SRC / "ServerScriptService" / "SocialSystemsServer.server.luau"
    if social_server_path.exists():
        server_scripts.append(
            xml_script("Script", "SocialSystemsServer", social_server_path)
        )
    endgame_server_path = SRC / "ServerScriptService" / "ProgressionEndgameServer.server.luau"
    if endgame_server_path.exists():
        server_scripts.append(
            xml_script("Script", "ProgressionEndgameServer", endgame_server_path)
        )
    world_npcs_server_path = SRC / "ServerScriptService" / "WorldNpcsServer.server.luau"
    if world_npcs_server_path.exists():
        server_scripts.append(
            xml_script("Script", "WorldNpcsServer", world_npcs_server_path)
        )
    server_scripts_xml = "\n\t\t".join(server_scripts)

    starter_player_scripts = [
        xml_script(
            "LocalScript",
            "MovementController",
            SRC / "StarterPlayer" / "StarterPlayerScripts" / "MovementController.client.luau",
        ),
    ]
    shinobi_hud_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "ShinobiHUD.client.luau"
    if shinobi_hud_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "ShinobiHUD", shinobi_hud_path)
        )
    else:
        print(f"Aviso: {shinobi_hud_path} ainda nao existe; ShinobiHUD sera incluido no proximo build.")
    combat_controller_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "CombatController.client.luau"
    if combat_controller_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "CombatController", combat_controller_path)
        )
    else:
        print(f"Aviso: {combat_controller_path} ainda nao existe; CombatController sera incluido no proximo build.")
    anim_controller_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "AnimationController.client.luau"
    if anim_controller_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "AnimationController", anim_controller_path)
        )
    custom_ui_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "CharacterCustomizationUI.client.luau"
    if custom_ui_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "CharacterCustomizationUI", custom_ui_path)
        )
    main_menu_ui_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "MainMenuUI.client.luau"
    if main_menu_ui_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "MainMenuUI", main_menu_ui_path)
        )
    inventory_ui_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "InventoryUI.client.luau"
    if inventory_ui_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "InventoryUI", inventory_ui_path)
        )
    lock_on_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "LockOnController.client.luau"
    if lock_on_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "LockOnController", lock_on_path)
        )
    else:
        print(f"Aviso: {lock_on_path} ainda nao existe; LockOnController sera incluido no proximo build.")
    parkour_controller_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "ParkourController.client.luau"
    if parkour_controller_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "ParkourController", parkour_controller_path)
        )
    else:
        print(f"Aviso: {parkour_controller_path} ainda nao existe; ParkourController sera incluido no proximo build.")
    jutsu_controller_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "JutsuController.client.luau"
    if jutsu_controller_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "JutsuController", jutsu_controller_path)
        )
    g2_mission_ui_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "G2MissionUI.client.luau"
    if g2_mission_ui_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "G2MissionUI", g2_mission_ui_path)
        )
    world_env_client_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "WorldEnvironmentController.client.luau"
    if world_env_client_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "WorldEnvironmentController", world_env_client_path)
        )
    world_map_ui_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "WorldMapUI.client.luau"
    if world_map_ui_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "WorldMapUI", world_map_ui_path)
        )
    endgame_ui_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "EndgameSocialUI.client.luau"
    if endgame_ui_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "EndgameSocialUI", endgame_ui_path)
        )
    world_npc_ui_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "WorldNpcUI.client.luau"
    if world_npc_ui_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "WorldNpcUI", world_npc_ui_path)
        )
    bgm_client_path = SRC / "StarterPlayer" / "StarterPlayerScripts" / "BgmController.client.luau"
    if bgm_client_path.exists():
        starter_player_scripts.append(
            xml_script("LocalScript", "BgmController", bgm_client_path)
        )
    starter_player_scripts_xml = "\n\t\t\t".join(starter_player_scripts)

    return f"""<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">
	<External>null</External>
	<External>nil</External>
	<Meta name="ExplicitAutoJoints">true</Meta>
	<Item class="Workspace" referent="{next_ref()}">
		<Properties>
			<string name="Name">Workspace</string>
			<float name="Gravity">196.2</float>
			<bool name="StreamingEnabled">true</bool>
			<int name="StreamingMinRadius">128</int>
			<int name="StreamingTargetRadius">384</int>
			<token name="StreamingIntegrityMode">1</token>
			<token name="StreamOutBehavior">2</token>
		</Properties>
		{workspace_children}
	</Item>
	<Item class="Lighting" referent="{next_ref()}">
		<Properties>
			<string name="Name">Lighting</string>
			<float name="Brightness">2.4</float>
			<float name="ClockTime">15.2</float>
			<bool name="GlobalShadows">true</bool>
			<Color3 name="Ambient"><R>0.42</R><G>0.39</G><B>0.36</B></Color3>
			<Color3 name="OutdoorAmbient"><R>0.58</R><G>0.54</G><B>0.48</B></Color3>
		</Properties>
		<Item class="Atmosphere" referent="{next_ref()}">
			<Properties>
				<string name="Name">Atmosphere</string>
				<float name="Density">0.26</float>
				<float name="Offset">0.22</float>
				<Color3 name="Color"><R>0.92</R><G>0.85</G><B>0.76</B></Color3>
				<Color3 name="Decay"><R>0.58</R><G>0.56</G><B>0.64</B></Color3>
				<float name="Glare">0.28</float>
				<float name="Haze">1.35</float>
			</Properties>
		</Item>
	</Item>
	<Item class="ReplicatedStorage" referent="{next_ref()}">
		<Properties>
			<string name="Name">ReplicatedStorage</string>
		</Properties>
		{replicated_storage_scripts_xml}
	</Item>
	<Item class="ServerScriptService" referent="{next_ref()}">
		<Properties>
			<string name="Name">ServerScriptService</string>
		</Properties>
		{server_scripts_xml}
	</Item>
	<Item class="StarterGui" referent="{next_ref()}">
		<Properties>
			<string name="Name">StarterGui</string>
		</Properties>
	</Item>
	<Item class="StarterPlayer" referent="{next_ref()}">
		<Properties>
			<string name="Name">StarterPlayer</string>
		</Properties>
		<Item class="StarterPlayerScripts" referent="{next_ref()}">
			<Properties>
				<string name="Name">StarterPlayerScripts</string>
			</Properties>
			{starter_player_scripts_xml}
		</Item>
	</Item>
	<SharedStrings></SharedStrings>
</roblox>
"""


def main() -> None:
    xml_content = build_rbxlx()
    OUTPUT.write_text(xml_content, encoding="utf-8", newline="\n")
    print(f"Gerado com sucesso: {OUTPUT} ({len(xml_content.encode('utf-8')):,} bytes)")


if __name__ == "__main__":
    main()
