"""Script de arranque del servidor Rommy 500 para red local (LAN) o TLS (WSS).

Ubicación: server/scripts/run_dev.py
Uso rápido en LAN:
    python scripts/run_dev.py
    python scripts/run_dev.py --port 8765

Uso con TLS (WSS):
    python scripts/run_dev.py --port 8443 --certfile certs/cert.pem --keyfile certs/key.pem
"""

from __future__ import annotations

import argparse
import logging
import sys
from pathlib import Path

# Asegurar que `entregable/server` esté en sys.path al ejecutar como script directo
SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(SERVER_ROOT))

from rommy.config import ServerConfig, WS_ENDPOINT, detect_lan_ip
from rommy.net.ws_server import run_server


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Servidor autoritativo y Lobby multijugador LAN/WSS de Rommy 500"
    )
    parser.add_argument(
        "--host",
        default="0.0.0.0",
        help="Interfaz de escucha (por defecto 0.0.0.0 para aceptar conexiones LAN).",
    )
    parser.add_argument(
        "--port",
        type=int,
        default=8765,
        help="Puerto TCP del servidor WebSocket (por defecto 8765).",
    )
    parser.add_argument(
        "--certfile",
        default=None,
        help="Ruta al certificado TLS (.pem). Si se indica junto con --keyfile activa WSS.",
    )
    parser.add_argument(
        "--keyfile",
        default=None,
        help="Ruta a la llave privada TLS (.pem).",
    )
    return parser.parse_args()


def main() -> None:
    logging.basicConfig(
        level=logging.INFO,
        format="[%(asctime)s] %(levelname)s %(name)s: %(message)s",
    )
    args = parse_args()
    use_tls = bool(args.certfile and args.keyfile)

    config = ServerConfig(
        host=args.host,
        port=args.port,
        use_tls=use_tls,
        certfile=args.certfile,
        keyfile=args.keyfile,
    )

    scheme = "wss" if use_tls else "ws"
    http_scheme = "https" if use_tls else "http"
    lan_ip = detect_lan_ip()

    print("=" * 64)
    print("  ROMMY 500 — SERVIDOR DE LOBBY MULTIJUGADOR (PROTOCOLO v1)")
    print("=" * 64)
    print(f"  Modo:         {'TLS / WSS' if use_tls else 'LAN local (WS)'}")
    print(f"  Localhost:    {scheme}://127.0.0.1:{config.port}{WS_ENDPOINT}")
    print(f"  Red LAN:      {scheme}://{lan_ip}:{config.port}{WS_ENDPOINT}")
    print(f"  Salud HTTP:   {http_scheme}://{lan_ip}:{config.port}/health")
    print("=" * 64)
    print("  Comparte la URL de 'Red LAN' con los clientes Godot en tu Wi-Fi.")
    print("  Pulsa Ctrl+C para detener el servidor.")
    print("=" * 64)

    run_server(config)


if __name__ == "__main__":
    main()
