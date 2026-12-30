"""
Converte NaruGame.rbxlx (XML) para NaruGame.rbxl (binario Roblox) em Python puro,
sem dependencias externas, para publicacao automatica via Roblox Open Cloud API.
"""

from __future__ import annotations

import struct
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path
from typing import Any

# Servicos raiz do Roblox (ObjectFormat = 1 no chunk INST)
SERVICE_CLASSES = {
    "Workspace",
    "Lighting",
    "ReplicatedStorage",
    "ServerScriptService",
    "StarterGui",
    "StarterPlayer",
    "Players",
    "SoundService",
    "Teams",
    "StarterPack",
}

# Type IDs do formato binario .rbxl
TYPE_STRING = 0x01
TYPE_BOOL = 0x02
TYPE_INT32 = 0x03
TYPE_FLOAT32 = 0x04
TYPE_COLOR3 = 0x0C
TYPE_VECTOR3 = 0x0E
TYPE_CFRAME = 0x10
TYPE_ENUM = 0x12
TYPE_COLOR3UINT8 = 0x1A


def _zigzag_i32(val: int) -> int:
    return ((val << 1) ^ (val >> 31)) & 0xFFFFFFFF


def _interleave_u32(values: list[int]) -> bytes:
    n = len(values)
    out = bytearray(n * 4)
    for i, v in enumerate(values):
        out[i] = (v >> 24) & 0xFF
        out[n + i] = (v >> 16) & 0xFF
        out[2 * n + i] = (v >> 8) & 0xFF
        out[3 * n + i] = v & 0xFF
    return bytes(out)


def _encode_int32_array(values: list[int]) -> bytes:
    return _interleave_u32([_zigzag_i32(v) for v in values])


def _encode_referents(refs: list[int]) -> bytes:
    deltas: list[int] = []
    prev = 0
    for r in refs:
        deltas.append(r - prev)
        prev = r
    return _encode_int32_array(deltas)


def _encode_enum_array(values: list[int]) -> bytes:
    return _interleave_u32([v & 0xFFFFFFFF for v in values])


def _roblox_float_bits(f: float) -> int:
    raw = struct.unpack(">I", struct.pack(">f", f))[0]
    return ((raw << 1) | (raw >> 31)) & 0xFFFFFFFF


def _encode_float_array(values: list[float]) -> bytes:
    return _interleave_u32([_roblox_float_bits(v) for v in values])


def _encode_string(s: str) -> bytes:
    b = s.encode("utf-8")
    return struct.pack("<I", len(b)) + b


def _make_chunk(chunk_type: bytes, payload: bytes) -> bytes:
    assert len(chunk_type) == 4
    # CompressedLength = 0 => chunk nao comprimido (100% valido no formato .rbxl)
    return chunk_type + struct.pack("<III", 0, len(payload), 0) + payload


def _parse_prop_elem(elem: ET.Element) -> tuple[int, Any]:
    tag = elem.tag
    if tag in ("string", "ProtectedString"):
        return TYPE_STRING, (elem.text or "")
    if tag == "bool":
        return TYPE_BOOL, (elem.text or "").strip().lower() == "true"
    if tag == "int":
        return TYPE_INT32, int((elem.text or "0").strip())
    if tag == "float":
        return TYPE_FLOAT32, float((elem.text or "0").strip())
    if tag == "token":
        return TYPE_ENUM, int((elem.text or "0").strip())
    if tag == "Color3":
        r = float(elem.findtext("R", "0"))
        g = float(elem.findtext("G", "0"))
        b = float(elem.findtext("B", "0"))
        return TYPE_COLOR3, (r, g, b)
    if tag == "Color3uint8":
        packed = int((elem.text or "0").strip())
        r = (packed >> 16) & 0xFF
        g = (packed >> 8) & 0xFF
        b = packed & 0xFF
        return TYPE_COLOR3UINT8, (r, g, b)
    if tag == "Vector3":
        x = float(elem.findtext("X", "0"))
        y = float(elem.findtext("Y", "0"))
        z = float(elem.findtext("Z", "0"))
        return TYPE_VECTOR3, (x, y, z)
    if tag == "CoordinateFrame":
        vals = (
            float(elem.findtext("X", "0")),
            float(elem.findtext("Y", "0")),
            float(elem.findtext("Z", "0")),
            float(elem.findtext("R00", "1")),
            float(elem.findtext("R01", "0")),
            float(elem.findtext("R02", "0")),
            float(elem.findtext("R10", "0")),
            float(elem.findtext("R11", "1")),
            float(elem.findtext("R12", "0")),
            float(elem.findtext("R20", "0")),
            float(elem.findtext("R21", "0")),
            float(elem.findtext("R22", "1")),
        )
        return TYPE_CFRAME, vals
    raise ValueError(f"Tipo de propriedade XML nao suportado: <{tag}>")


def _default_value(type_id: int) -> Any:
    if type_id == TYPE_STRING:
        return ""
    if type_id == TYPE_BOOL:
        return False
    if type_id in (TYPE_INT32, TYPE_ENUM):
        return 0
    if type_id == TYPE_FLOAT32:
        return 0.0
    if type_id == TYPE_COLOR3:
        return (0.0, 0.0, 0.0)
    if type_id == TYPE_COLOR3UINT8:
        return (163, 162, 165)
    if type_id == TYPE_VECTOR3:
        return (0.0, 0.0, 0.0)
    if type_id == TYPE_CFRAME:
        return (0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
    raise ValueError(f"TypeID desconhecido: {type_id}")


def _encode_prop_values(type_id: int, values: list[Any]) -> bytes:
    if type_id == TYPE_STRING:
        return b"".join(_encode_string(v) for v in values)
    if type_id == TYPE_BOOL:
        return bytes(1 if v else 0 for v in values)
    if type_id == TYPE_INT32:
        return _encode_int32_array(values)
    if type_id == TYPE_FLOAT32:
        return _encode_float_array(values)
    if type_id == TYPE_ENUM:
        return _encode_enum_array(values)
    if type_id == TYPE_COLOR3:
        return (
            _encode_float_array([v[0] for v in values])
            + _encode_float_array([v[1] for v in values])
            + _encode_float_array([v[2] for v in values])
        )
    if type_id == TYPE_COLOR3UINT8:
        return (
            bytes(v[0] for v in values)
            + bytes(v[1] for v in values)
            + bytes(v[2] for v in values)
        )
    if type_id == TYPE_VECTOR3:
        return (
            _encode_float_array([v[0] for v in values])
            + _encode_float_array([v[1] for v in values])
            + _encode_float_array([v[2] for v in values])
        )
    if type_id == TYPE_CFRAME:
        rot_buf = bytearray()
        xs: list[float] = []
        ys: list[float] = []
        zs: list[float] = []
        for v in values:
            xs.append(v[0])
            ys.append(v[1])
            zs.append(v[2])
            # orient_id = 0 => matriz 3x3 customizada em 9 float32 little-endian
            rot_buf.append(0)
            rot_buf.extend(struct.pack("<9f", *v[3:12]))
        return (
            bytes(rot_buf)
            + _encode_float_array(xs)
            + _encode_float_array(ys)
            + _encode_float_array(zs)
        )
    raise ValueError(f"TypeID nao suportado para serializacao: {type_id}")


def convert_rbxlx_to_rbxl(rbxlx_path: Path, rbxl_path: Path) -> bytes:
    root = ET.parse(rbxlx_path).getroot()

    # Coleta instancias em pre-ordem (referents 0..N-1)
    instances: list[dict[str, Any]] = []
    class_order: list[str] = []
    class_instances: dict[str, list[dict[str, Any]]] = defaultdict(list)

    def walk(item: ET.Element, parent_ref: int) -> None:
        ref = len(instances)
        cls = item.attrib["class"]
        if cls not in class_instances:
            class_order.append(cls)

        props: dict[str, tuple[int, Any]] = {}
        props_elem = item.find("Properties")
        if props_elem is not None:
            for p in props_elem:
                pname = p.attrib["name"]
                props[pname] = _parse_prop_elem(p)

        inst = {
            "ref": ref,
            "parent": parent_ref,
            "class": cls,
            "props": props,
        }
        instances.append(inst)
        class_instances[cls].append(inst)

        for child in item.findall("Item"):
            walk(child, ref)

    for top_item in root.findall("Item"):
        walk(top_item, -1)

    # Header binario (32 bytes)
    out = bytearray()
    out.extend(b"<roblox!\x89\xff\r\n\x1a\n")
    out.extend(struct.pack("<HII", 0, len(class_order), len(instances)))
    out.extend(b"\x00" * 8)

    # META chunk
    meta_payload = struct.pack("<I", 1) + _encode_string("ExplicitAutoJoints") + _encode_string("true")
    out.extend(_make_chunk(b"META", meta_payload))

    # INST chunks
    class_ids: dict[str, int] = {}
    for cid, cls in enumerate(class_order):
        class_ids[cls] = cid
        insts = class_instances[cls]
        is_service = cls in SERVICE_CLASSES
        refs = [i["ref"] for i in insts]

        payload = bytearray()
        payload.extend(struct.pack("<I", cid))
        payload.extend(_encode_string(cls))
        payload.append(1 if is_service else 0)
        payload.extend(struct.pack("<I", len(insts)))
        payload.extend(_encode_referents(refs))
        if is_service:
            payload.extend(b"\x01" * len(insts))

        out.extend(_make_chunk(b"INST", bytes(payload)))

    # PROP chunks
    for cls in class_order:
        cid = class_ids[cls]
        insts = class_instances[cls]

        prop_types: dict[str, int] = {}
        prop_order: list[str] = []
        for inst in insts:
            for pname, (tid, _) in inst["props"].items():
                if pname not in prop_types:
                    prop_types[pname] = tid
                    prop_order.append(pname)

        for pname in prop_order:
            tid = prop_types[pname]
            default_val = _default_value(tid)
            vals = [inst["props"][pname][1] if pname in inst["props"] else default_val for inst in insts]

            payload = bytearray()
            payload.extend(struct.pack("<I", cid))
            payload.extend(_encode_string(pname))
            payload.append(tid)
            payload.extend(_encode_prop_values(tid, vals))

            out.extend(_make_chunk(b"PROP", bytes(payload)))

    # PRNT chunk (filhos antes dos pais na lista, ou qualquer ordem valida)
    # Ordem reversa garante filhos listados corretamente; ambos funcionam em Roblox
    child_refs = [i["ref"] for i in instances]
    parent_refs = [i["parent"] for i in instances]
    prnt_payload = (
        bytes([0])
        + struct.pack("<I", len(instances))
        + _encode_referents(child_refs)
        + _encode_referents(parent_refs)
    )
    out.extend(_make_chunk(b"PRNT", prnt_payload))

    # END chunk
    out.extend(_make_chunk(b"END\x00", b"</roblox>"))

    result = bytes(out)
    rbxl_path.write_bytes(result)
    return result


if __name__ == "__main__":
    root_dir = Path(__file__).resolve().parent.parent
    src = root_dir / "NaruGame.rbxlx"
    dst = root_dir / "NaruGame.rbxl"
    data = convert_rbxlx_to_rbxl(src, dst)
    print(f"Convertido com sucesso: {dst} ({len(data):,} bytes)")
