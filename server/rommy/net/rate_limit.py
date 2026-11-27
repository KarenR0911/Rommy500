"""Controlador de tráfico (Rate Limiting) de ventana deslizante para WebSockets y HTTP.

Ubicación: server/rommy/net/rate_limit.py
Basado en la entrega de ID-0021 (Pastor Melendez), integrado con:
- Constante estable RATE_LIMITED de rommy.net.errors.
- Aplicación directa sobre frames WebSocket por sesión/IP y por sala
  (máximo 10 comandos por segundo por sala y por sesión).
- Conserva RateLimitMiddleware para eventuales rutas HTTP.
"""

from __future__ import annotations

import asyncio
from collections import deque
import json
import re
import time
from typing import Final

from fastapi import Request, status
from fastapi.responses import JSONResponse, Response
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.types import ASGIApp

from rommy.config import MAX_COMMANDS_PER_SECOND, RATE_LIMIT_WINDOW_SECONDS
from rommy.net.errors import INVALID_PAYLOAD, RATE_LIMITED, RateLimitError

MAX_TRACKED_KEYS_BEFORE_CLEANUP: Final[int] = 1024

DEFAULT_ROOM_ID: Final[str] = "default"
ROOM_HEADER_NAMES: Final[tuple[str, ...]] = ("x-room-id", "x-sala-id")
ROOM_QUERY_KEYS: Final[tuple[str, ...]] = ("room", "room_code", "room_id", "sala_id")
ROOM_BODY_KEYS: Final[tuple[str, ...]] = ("room", "room_code", "room_id", "sala_id")
ROOM_PATH_PATTERN: Final[re.Pattern[str]] = re.compile(
    r"/(?:rooms|salas)/([^/?#]+)",
    re.IGNORECASE,
)
EXCLUDED_PATHS: Final[frozenset[str]] = frozenset(
    {"/docs", "/redoc", "/openapi.json", "/health"}
)

ERR_RATE_LIMIT_EXCEEDED: Final[str] = (
    "Límite de peticiones excedido: máximo 10 comandos por segundo permitidos."
)
ERR_MISSING_KEY: Final[str] = (
    "No se especificó un identificador válido para el control de tráfico."
)

HEADER_RETRY_AFTER: Final[str] = "Retry-After"
HEADER_RATELIMIT_LIMIT: Final[str] = "X-RateLimit-Limit"
HEADER_RATELIMIT_REMAINING: Final[str] = "X-RateLimit-Remaining"
HEADER_RATELIMIT_ROOM: Final[str] = "X-RateLimit-Room"


class RoomRateLimiter:
    """Contador concurrente de ventana deslizante (por sala, sesión o IP)."""

    def __init__(
        self,
        max_requests: int = MAX_COMMANDS_PER_SECOND,
        window_seconds: float = RATE_LIMIT_WINDOW_SECONDS,
    ) -> None:
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self._requests_by_key: dict[str, deque[float]] = {}
        self._lock = asyncio.Lock()

    def _cleanup_inactive(self, cutoff: float) -> None:
        """Elimina llaves inactivas para evitar crecimiento ilimitado en memoria."""
        stale = [
            key
            for key, timestamps in self._requests_by_key.items()
            if not timestamps or timestamps[-1] <= cutoff
        ]
        for key in stale:
            del self._requests_by_key[key]

    async def check_request(self, key: str) -> tuple[bool, int, float]:
        """Evalúa si la llave (sala/sesión/IP) puede ejecutar un comando adicional.

        Retorna ``(permitido, restantes, segundos_para_reintentar)``.
        """
        now = time.monotonic()
        cutoff = now - self.window_seconds

        async with self._lock:
            if len(self._requests_by_key) >= MAX_TRACKED_KEYS_BEFORE_CLEANUP:
                self._cleanup_inactive(cutoff)

            timestamps = self._requests_by_key.get(key)
            if timestamps is None:
                timestamps = deque()
                self._requests_by_key[key] = timestamps

            while timestamps and timestamps[0] <= cutoff:
                timestamps.popleft()

            if len(timestamps) >= self.max_requests:
                retry_after = max(0.0, self.window_seconds - (now - timestamps[0]))
                return False, 0, retry_after

            timestamps.append(now)
            remaining = self.max_requests - len(timestamps)
            return True, remaining, 0.0

    async def enforce(self, key: str) -> int:
        """Verifica el límite y lanza RateLimitError(RATE_LIMITED) si se excede."""
        if not isinstance(key, str) or not key.strip():
            raise RateLimitError(INVALID_PAYLOAD, ERR_MISSING_KEY)

        allowed, remaining, _ = await self.check_request(key.strip())
        if not allowed:
            raise RateLimitError(RATE_LIMITED, ERR_RATE_LIMIT_EXCEEDED)
        return remaining

    async def reset(self, key: str | None = None) -> None:
        """Reinicia el contador de una llave específica o de todas."""
        async with self._lock:
            if key is None:
                self._requests_by_key.clear()
            else:
                self._requests_by_key.pop(key, None)


class WebSocketRateLimiter:
    """Protege frames WebSocket tanto por sesión/IP como por sala (10 cmd/s)."""

    def __init__(
        self,
        max_commands_per_second: int = MAX_COMMANDS_PER_SECOND,
        window_seconds: float = RATE_LIMIT_WINDOW_SECONDS,
    ) -> None:
        self.session_limiter = RoomRateLimiter(
            max_requests=max_commands_per_second,
            window_seconds=window_seconds,
        )
        self.room_limiter = RoomRateLimiter(
            max_requests=max_commands_per_second,
            window_seconds=window_seconds,
        )

    async def enforce_ws(self, session_key: str, room_code: str | None = None) -> None:
        """Valida límite por sesión/conexión y, si aplica, por sala."""
        await self.session_limiter.enforce(session_key)
        if room_code:
            await self.room_limiter.enforce(room_code)

    async def clear_session(self, session_key: str) -> None:
        await self.session_limiter.reset(session_key)

    async def clear_room(self, room_code: str) -> None:
        await self.room_limiter.reset(room_code)

    async def reset_all(self) -> None:
        await self.session_limiter.reset()
        await self.room_limiter.reset()


async def extract_room_id(request: Request) -> str | None:
    """Extrae el identificador de sala en peticiones HTTP (uso auxiliar)."""
    for header_name in ROOM_HEADER_NAMES:
        header_val = request.headers.get(header_name)
        if header_val and header_val.strip():
            return header_val.strip()

    path_match = ROOM_PATH_PATTERN.search(request.url.path)
    if path_match:
        matched = path_match.group(1).strip()
        if matched:
            return matched

    for query_key in ROOM_QUERY_KEYS:
        query_val = request.query_params.get(query_key)
        if query_val and query_val.strip():
            return query_val.strip()

    content_type = request.headers.get("content-type", "").lower()
    if request.method in {"POST", "PUT", "PATCH", "DELETE"} and "application/json" in content_type:
        raw_body = await request.body()
        if raw_body:
            try:
                parsed_body = json.loads(raw_body)
            except (json.JSONDecodeError, UnicodeDecodeError):
                parsed_body = None
            if isinstance(parsed_body, dict):
                for body_key in ROOM_BODY_KEYS:
                    value = parsed_body.get(body_key)
                    if isinstance(value, str) and value.strip():
                        return value.strip()
                    if isinstance(value, int) and not isinstance(value, bool):
                        return str(value)
    return None


class RateLimitMiddleware(BaseHTTPMiddleware):
    """Middleware FastAPI auxiliar para endpoints HTTP (complementario al WS limiter)."""

    def __init__(
        self,
        app: ASGIApp,
        limiter: RoomRateLimiter | None = None,
        max_requests: int = MAX_COMMANDS_PER_SECOND,
        window_seconds: float = RATE_LIMIT_WINDOW_SECONDS,
        require_room: bool = False,
        excluded_paths: frozenset[str] = EXCLUDED_PATHS,
    ) -> None:
        super().__init__(app)
        self.limiter = limiter or RoomRateLimiter(
            max_requests=max_requests,
            window_seconds=window_seconds,
        )
        self.require_room = require_room
        self.excluded_paths = excluded_paths

    async def dispatch(
        self,
        request: Request,
        call_next: RequestResponseEndpoint,
    ) -> Response:
        if request.url.path in self.excluded_paths:
            return await call_next(request)

        room_id = await extract_room_id(request)
        if room_id is None:
            if self.require_room:
                return JSONResponse(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    content={"code": INVALID_PAYLOAD, "message": ERR_MISSING_KEY},
                )
            room_id = DEFAULT_ROOM_ID

        allowed, remaining, _ = await self.limiter.check_request(room_id)
        if not allowed:
            return JSONResponse(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                content={"code": RATE_LIMITED, "message": ERR_RATE_LIMIT_EXCEEDED},
                headers={
                    HEADER_RETRY_AFTER: "1",
                    HEADER_RATELIMIT_LIMIT: str(self.limiter.max_requests),
                    HEADER_RATELIMIT_REMAINING: "0",
                    HEADER_RATELIMIT_ROOM: room_id,
                },
            )

        response = await call_next(request)
        response.headers[HEADER_RATELIMIT_LIMIT] = str(self.limiter.max_requests)
        response.headers[HEADER_RATELIMIT_REMAINING] = str(remaining)
        response.headers[HEADER_RATELIMIT_ROOM] = room_id
        return response


default_room_limiter: Final[RoomRateLimiter] = RoomRateLimiter()
