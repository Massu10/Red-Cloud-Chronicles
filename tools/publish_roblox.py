"""
Publica automaticamente o NaruGame na Roblox Open Cloud (Places API)
para testar direto no Roblox Player sem precisar abrir o Roblox Studio.

Fluxo automatico:
    1. Regera e valida NaruGame.rbxlx via tools/build_rbxlx.py (exceto com --no-build)
    2. Converte NaruGame.rbxlx -> NaruGame.rbxl (formato binario exigido pela Open Cloud)
    3. Publica NaruGame.rbxl (versionType=Published) na sua experiencia Roblox

Configuracao unica (arquivo .env na raiz do projeto):
    ROBLOX_API_KEY=sua_chave_open_cloud
    ROBLOX_UNIVERSE_ID=1234567890
    ROBLOX_PLACE_ID=9876543210

Uso:
    python tools/publish_roblox.py            # Build + converte .rbxl + publica
    python tools/publish_roblox.py --no-build # Converte .rbxl atual + publica
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

from rbxl_writer import convert_rbxlx_to_rbxl

ENV_FILE = ROOT / ".env"
RBXLX_FILE = ROOT / "NaruGame.rbxlx"
RBXL_FILE = ROOT / "NaruGame.rbxl"
BUILD_SCRIPT = TOOLS_DIR / "build_rbxlx.py"


def load_dotenv(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.exists():
        return values
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip().strip('"').strip("'")
        if key:
            values[key] = val
    return values


def get_config(dotenv: dict[str, str], key: str) -> str:
    return (os.environ.get(key) or dotenv.get(key) or "").strip()


def build_and_validate() -> None:
    print("[1/4] Gerando NaruGame.rbxlx...")
    result = subprocess.run(
        [sys.executable, str(BUILD_SCRIPT)],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print("Erro ao gerar NaruGame.rbxlx:", result.stderr or result.stdout, file=sys.stderr)
        sys.exit(result.returncode)
    if result.stdout.strip():
        print("     ", result.stdout.strip())

    print("[2/4] Validando XML...")
    root = ET.parse(RBXLX_FILE).getroot()
    items = root.findall(".//Item")
    print(f"      XML OK ({len(items)} instancias)")


def convert_to_binary() -> bytes:
    if not RBXLX_FILE.exists():
        print(f"Arquivo nao encontrado: {RBXLX_FILE}", file=sys.stderr)
        sys.exit(1)
    print("[3/4] Convertendo NaruGame.rbxlx -> NaruGame.rbxl (binario)...")
    data = convert_rbxlx_to_rbxl(RBXLX_FILE, RBXL_FILE)
    print(f"      NaruGame.rbxl gerado ({len(data):,} bytes)")
    return data


def publish(universe_id: str, place_id: str, api_key: str, data: bytes) -> None:
    url = (
        f"https://apis.roblox.com/universes/v1/{universe_id}"
        f"/places/{place_id}/versions?versionType=Published"
    )
    req = urllib.request.Request(
        url=url,
        data=data,
        method="POST",
        headers={
            "x-api-key": api_key,
            "Content-Type": "application/octet-stream",
            "User-Agent": "NaruGame-Publisher/2.0",
        },
    )

    max_attempts = 3
    for attempt in range(1, max_attempts + 1):
        print(
            f"[4/4] Publicando {len(data):,} bytes (.rbxl) no Roblox "
            f"(Universe {universe_id} / Place {place_id}) [tentativa {attempt}/{max_attempts}]..."
        )
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                body = resp.read().decode("utf-8", errors="replace")
                try:
                    parsed = json.loads(body)
                    version = parsed.get("versionNumber", "?")
                except json.JSONDecodeError:
                    version = body.strip()
                print(f"PUBLICADO COM SUCESSO! Nova versao: v{version}")
                print(f"Abra no Roblox Player: https://www.roblox.com/games/{place_id}")
                return
        except urllib.error.HTTPError as err:
            err_body = err.read().decode("utf-8", errors="replace")
            if err.code >= 500 and attempt < max_attempts:
                wait_s = attempt * 2
                print(f"Erro temporario HTTP {err.code} da Roblox; tentando novamente em {wait_s}s...", file=sys.stderr)
                time.sleep(wait_s)
                continue
            print(f"Erro HTTP {err.code} ao publicar no Roblox: {err_body}", file=sys.stderr)
            if err.code in (401, 403):
                print(
                    "Dica: verifique se a API Key tem permissao 'universe-places:write' "
                    "para esta experiencia e se o IP atual esta autorizado na chave.",
                    file=sys.stderr,
                )
            sys.exit(1)
        except urllib.error.URLError as err:
            print(f"Erro de rede ao conectar na API do Roblox: {err}", file=sys.stderr)
            sys.exit(1)


def main() -> None:
    no_build = "--no-build" in sys.argv[1:]
    dotenv = load_dotenv(ENV_FILE)

    api_key = get_config(dotenv, "ROBLOX_API_KEY")
    universe_id = get_config(dotenv, "ROBLOX_UNIVERSE_ID")
    place_id = get_config(dotenv, "ROBLOX_PLACE_ID")

    missing = [
        name
        for name, val in (
            ("ROBLOX_API_KEY", api_key),
            ("ROBLOX_UNIVERSE_ID", universe_id),
            ("ROBLOX_PLACE_ID", place_id),
        )
        if not val or val.startswith("COLOQUE_")
    ]
    if missing:
        print("Configuracao ausente no arquivo .env:", ", ".join(missing), file=sys.stderr)
        print("Copie .env.example para .env e preencha suas credenciais do Roblox Open Cloud.", file=sys.stderr)
        sys.exit(2)

    if not no_build:
        build_and_validate()

    data = convert_to_binary()
    publish(universe_id, place_id, api_key, data)


if __name__ == "__main__":
    main()
