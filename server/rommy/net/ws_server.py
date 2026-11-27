"""Servidor asíncrono WebSocket (LAN ws:// y producción TLS wss://) con FastAPI.

Ubicación: server/rommy/net/ws_server.py
Basado en la entrega de ID-0017 (Hugo Muñoz), corregido e integrado con:
- Endpoint exacto /ws.
- Latidos JSON PING / PONG con payload exclusivo {'t': ...} cada 20 segundos
  dentro del Envelope oficial v1 de 6 llaves.
- Lectura de frames crudos (text/bytes) -> intercept_message (64 KB + anti-pickle)
  -> WebSocketRateLimiter -> MatchService (Lobby).
- Callback on_disconnect para disparar periodo de gracia de 120 s y broadcasts.
- Soporte LAN (ws://0.0.0.0:8765/ws) por defecto y TLS (wss://) opcional.
"""

from __future__ import annotations

import asyncio
from contextlib import asynccontextmanager
import logging
import time
from pathlib import Path
from typing import Any, Awaitable, Callable

import uvicorn
from fastapi import FastAPI, WebSocket, WebSocketDisconnect

from rommy.config import (
    HEARTBEAT_INTERVAL_SECONDS,
    PROTOCOL_VERSION,
    WS_ENDPOINT,
    ServerConfig,
)
from rommy.net.errors import (
    INVALID_TRANSPORT,
    RommyError,
    build_envelope,
    build_error_envelope,
)
from rommy.net.protocol import Envelope, HEARTBEAT_KEY, intercept_message
from rommy.net.rate_limit import WebSocketRateLimiter

logger = logging.getLogger("rommy.ws_server")

# Constantes estrictas requeridas en ID-0017
PING: str = "PING"
PONG: str = "PONG"
HEARTBEAT_INTERVAL: int = HEARTBEAT_INTERVAL_SECONDS

EnvelopeHandler = Callable[[WebSocket, Envelope], Awaitable[None]]
DisconnectHandler = Callable[[WebSocket], Awaitable[None]]


def _build_heartbeat_envelope(
    msg_type: str,
    t_value: float | int | None = None,
    *,
    room: str | None = "",
    seq: int = 0,
    msg_id: str | None = None,
) -> dict[str, Any]:
    """Construye un PING o PONG conforme al Envelope v1 con payload único {'t'}."""
    return build_envelope(
        msg_type,
        {HEARTBEAT_KEY: time.time() if t_value is None else t_value},
        room=room,
        seq=seq,
        msg_id=msg_id,
    )


class ConnectionPipeline:
    """Tubería WebSocket que gestiona conexiones, latidos, validación y despacho."""

    def __init__(
        self,
        *,
        heartbeat_interval: int = HEARTBEAT_INTERVAL,
        rate_limiter: WebSocketRateLimiter | None = None,
    ) -> None:
        self.heartbeat_interval = heartbeat_interval
        self.rate_limiter = rate_limiter or WebSocketRateLimiter()
        self.active_connections: set[WebSocket] = set()
        self._modules: list[EnvelopeHandler] = []
        self._disconnect_handlers: list[DisconnectHandler] = []
        self._awaiting_pong: dict[WebSocket, bool] = {}

    def connect_module(self, handler: EnvelopeHandler) -> EnvelopeHandler:
        """Suscribe un módulo consumidor de Envelopes ya validados."""
        self._modules.append(handler)
        return handler

    def on_disconnect(self, handler: DisconnectHandler) -> DisconnectHandler:
        """Suscribe un callback ejecutado cuando un cliente cierra o pierde conexión."""
        self._disconnect_handlers.append(handler)
        return handler

    async def send_json(self, websocket: WebSocket, data: dict[str, Any]) -> bool:
        """Envía un diccionario JSON a un cliente conectado de forma segura."""
        if websocket not in self.active_connections:
            return False
        try:
            await websocket.send_json(data)
            return True
        except Exception:
            await self.disconnect(websocket)
            return False

    def _connection_key(self, websocket: WebSocket) -> str:
        client = websocket.client
        host = client.host if client else "unknown"
        return f"ws:{host}:{id(websocket)}"

    async def handle_client(self, websocket: WebSocket) -> None:
        """Gestiona el ciclo de vida completo de una conexión en /ws."""
        await websocket.accept()
        self.active_connections.add(websocket)
        self._awaiting_pong[websocket] = False
        conn_key = self._connection_key(websocket)

        heartbeat_task = asyncio.create_task(self._heartbeat_loop(websocket))
        try:
            while websocket in self.active_connections:
                raw_event = await websocket.receive()
                event_type = raw_event.get("type")

                if event_type == "websocket.disconnect":
                    break

                if raw_event.get("text") is not None:
                    raw_data: bytes | str = raw_event["text"]
                elif raw_event.get("bytes") is not None:
                    raw_data = raw_event["bytes"]
                else:
                    await self.send_json(
                        websocket,
                        build_error_envelope(
                            INVALID_TRANSPORT,
                            "Frame WebSocket no soportado.",
                        ),
                    )
                    continue

                # 1. Validación estricta de protocolo (64 KB, UTF-8 JSON, anti-pickle, 6 llaves, versión)
                try:
                    envelope = intercept_message(raw_data)
                except RommyError as exc:
                    await self.send_json(
                        websocket,
                        build_error_envelope(exc.code, exc.message),
                    )
                    continue

                # 2. Control de tráfico sobre frames WebSocket (10 comandos/s por sesión/sala)
                # Los PONG de respuesta al heartbeat del servidor no consumen cuota de comandos
                if envelope.type != PONG:
                    try:
                        room_key = envelope.room if envelope.room else None
                        await self.rate_limiter.enforce_ws(conn_key, room_key)
                    except RommyError as exc:
                        await self.send_json(
                            websocket,
                            build_error_envelope(
                                exc.code,
                                exc.message,
                                room=envelope.room,
                                seq=envelope.seq,
                                msg_id=envelope.id,
                            ),
                        )
                        continue

                # 3. Latidos PING / PONG dentro del Envelope estándar
                if envelope.type == PING:
                    t_val = envelope.payload[HEARTBEAT_KEY]
                    await self.send_json(
                        websocket,
                        _build_heartbeat_envelope(
                            PONG,
                            t_val,
                            room=envelope.room,
                            seq=envelope.seq,
                            msg_id=envelope.id,
                        ),
                    )
                    continue

                if envelope.type == PONG:
                    self._awaiting_pong[websocket] = False
                    continue

                # 4. Despacho a módulos suscritos (MatchService / Lobby)
                for module_handler in self._modules:
                    try:
                        await module_handler(websocket, envelope)
                    except RommyError as exc:
                        await self.send_json(
                            websocket,
                            build_error_envelope(
                                exc.code,
                                exc.message,
                                room=envelope.room,
                                seq=envelope.seq,
                                msg_id=envelope.id,
                            ),
                        )
                        break

        except (WebSocketDisconnect, RuntimeError):
            pass
        finally:
            heartbeat_task.cancel()
            await self.rate_limiter.clear_session(conn_key)
            await self.disconnect(websocket)

    async def _heartbeat_loop(self, websocket: WebSocket) -> None:
        """Envía PING cada 20 s y cierra la conexión si no recibió PONG previo."""
        loop = asyncio.get_running_loop()
        next_tick = loop.time() + self.heartbeat_interval

        try:
            while websocket in self.active_connections:
                await asyncio.sleep(max(0.0, next_tick - loop.time()))
                if websocket not in self.active_connections:
                    break

                if self._awaiting_pong.get(websocket, False):
                    await self.disconnect(websocket)
                    break

                self._awaiting_pong[websocket] = True
                if not await self.send_json(websocket, _build_heartbeat_envelope(PING)):
                    break

                next_tick += self.heartbeat_interval
        except asyncio.CancelledError:
            return

    async def disconnect(self, websocket: WebSocket) -> None:
        """Elimina la conexión activa, notifica a los módulos y cierra el socket."""
        if websocket not in self.active_connections:
            return
        self.active_connections.discard(websocket)
        self._awaiting_pong.pop(websocket, None)

        for handler in self._disconnect_handlers:
            try:
                await handler(websocket)
            except Exception:
                logger.exception("Error en handler on_disconnect")

        try:
            await websocket.close()
        except Exception:
            pass


def create_app(
    config: ServerConfig | None = None,
) -> tuple[FastAPI, ConnectionPipeline, Any]:
    """Instancia la aplicación FastAPI completamente cableada al Lobby de Rommy 500."""
    from rommy.app.match_service import MatchService

    cfg = config or ServerConfig()
    rate_limiter = WebSocketRateLimiter(
        max_commands_per_second=cfg.max_commands_per_second,
    )
    ws_pipeline = ConnectionPipeline(
        heartbeat_interval=cfg.heartbeat_interval,
        rate_limiter=rate_limiter,
    )
    match_service = MatchService(
        pipeline=ws_pipeline,
        grace_seconds=cfg.reconnect_grace_seconds,
    )

    ws_pipeline.connect_module(match_service.handle_envelope)
    ws_pipeline.on_disconnect(match_service.handle_disconnect)

    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        cleanup_task = asyncio.create_task(
            match_service.run_cleanup_loop(cfg.session_cleanup_interval)
        )
        try:
            yield
        finally:
            cleanup_task.cancel()
            try:
                await cleanup_task
            except asyncio.CancelledError:
                pass

    fastapi_app = FastAPI(
        title="Rommy 500 Server",
        version="1.0.0",
        lifespan=lifespan,
    )

    @fastapi_app.get("/health")
    async def health() -> dict[str, Any]:
        return {
            "status": "ok",
            "protocol_version": PROTOCOL_VERSION,
            "endpoint": WS_ENDPOINT,
            "active_connections": len(ws_pipeline.active_connections),
            "active_rooms": match_service.room_manager.room_count(),
        }

    @fastapi_app.websocket(WS_ENDPOINT)
    async def websocket_endpoint(websocket: WebSocket) -> None:
        await ws_pipeline.handle_client(websocket)

    fastapi_app.state.pipeline = ws_pipeline
    fastapi_app.state.match_service = match_service
    fastapi_app.state.config = cfg

    return fastapi_app, ws_pipeline, match_service


def build_uvicorn_config(
    config: ServerConfig | None = None,
    *,
    fastapi_app: FastAPI | None = None,
) -> uvicorn.Config:
    """Construye la configuración de Uvicorn para LAN (ws://) o producción TLS (wss://)."""
    cfg = config or ServerConfig()
    target_app = fastapi_app if fastapi_app is not None else create_app(cfg)[0]

    ssl_kwargs: dict[str, Any] = {}
    if cfg.use_tls:
        if not cfg.certfile or not cfg.keyfile:
            raise FileNotFoundError(
                "Se requieren 'certfile' y 'keyfile' válidos cuando use_tls=True."
            )
        cert_path, key_path = Path(cfg.certfile), Path(cfg.keyfile)
        if not cert_path.is_file() or not key_path.is_file():
            raise FileNotFoundError(
                f"Certificados TLS no encontrados: certfile={cert_path}, keyfile={key_path}"
            )
        ssl_kwargs["ssl_certfile"] = str(cert_path)
        ssl_kwargs["ssl_keyfile"] = str(key_path)

    return uvicorn.Config(
        app=target_app,
        host=cfg.host,
        port=cfg.port,
        ws="websockets-sansio",
        ws_max_size=256 * 1024,  # Tope físico de frame; protocol.py filtra estrictamente >64 KB
        ws_ping_interval=None,   # Latido gestionado por PING/PONG JSON cada 20 s
        ws_ping_timeout=None,
        **ssl_kwargs,
    )


def run_server(config: ServerConfig | None = None) -> None:
    """Inicia el servidor Rommy 500 (LAN por defecto, WSS si se configuran certificados)."""
    uvicorn_cfg = build_uvicorn_config(config)
    uvicorn.Server(uvicorn_cfg).run()


# Instancia por defecto lista para `uvicorn rommy.net.ws_server:app`
app, pipeline, match_service = create_app()
