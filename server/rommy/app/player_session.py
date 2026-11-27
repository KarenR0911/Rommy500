"""Gestión de sesiones, tokens de reconexión (120 s) e idempotencia por seq.

Ubicación: server/rommy/app/player_session.py
Basado en la entrega de ID-0020 (Mariana Villamizar), corregido e integrado con:
- Código estable SESSION_EXPIRED (en lugar de AUTH_REJECTED / sesion_expirada).
- Mensaje WELCOME conforme al Envelope oficial de 6 llaves v1.
- Asociación con WebSocket activo para envíos directos y broadcasts.
- Idempotencia segura ante seq repetidos o atrasados sin devolver None.
- Encapsulación en SessionManager para aislar instancias y tests.
"""

from __future__ import annotations

import secrets
import time
from dataclasses import dataclass
from typing import Any, Awaitable, Callable

from fastapi import WebSocket

from rommy.config import (
    MAX_CACHED_RESPONSES_PER_PLAYER,
    RECONNECT_GRACE_SECONDS,
)
from rommy.net.errors import (
    ROOM_NOT_FOUND,
    SESSION_EXPIRED,
    AuthError,
    RoomError,
    build_envelope,
    build_error_envelope,
)

GRACE_SECONDS = RECONNECT_GRACE_SECONDS


@dataclass(slots=True)
class PlayerSession:
    """Representa la sesión persistente de un jugador y su conexión actual."""

    player_id: str
    player_name: str
    session_token: str
    room_code: str | None = None
    seat: int | None = None
    ready: bool = False
    connected: bool = True
    disconnected_at: float | None = None
    last_seq: int = 0
    websocket: WebSocket | None = None

    async def send(self, message: dict[str, Any]) -> bool:
        """Envía un Envelope JSON al WebSocket activo de esta sesión."""
        if not self.connected or self.websocket is None:
            return False
        try:
            await self.websocket.send_json(message)
            return True
        except Exception:
            return False


class SessionManager:
    """Administra sesiones activas, gracia de 120 s, last_seq y caché idempotente."""

    def __init__(
        self,
        *,
        grace_seconds: int = GRACE_SECONDS,
        max_cached_per_player: int = MAX_CACHED_RESPONSES_PER_PLAYER,
    ) -> None:
        self.grace_seconds = grace_seconds
        self.max_cached_per_player = max_cached_per_player
        self.sessions: dict[str, PlayerSession] = {}
        self.last_seq: dict[str, int] = {}
        self.response_cache: dict[tuple[str, int], dict[str, Any]] = {}
        self._ws_to_token: dict[int, str] = {}
        self._player_to_token: dict[str, str] = {}

    @staticmethod
    def _now_monotonic() -> float:
        return time.monotonic()

    @staticmethod
    def _make_session_token() -> str:
        return secrets.token_urlsafe(24)

    def _trim_response_cache(self, player_id: str) -> None:
        keys = [
            (seq, key)
            for key in self.response_cache.keys()
            for pid, seq in (key,)
            if pid == player_id
        ]
        if len(keys) <= self.max_cached_per_player:
            return
        keys.sort(key=lambda item: item[0])
        excess = len(keys) - self.max_cached_per_player
        for _, key in keys[:excess]:
            self.response_cache.pop(key, None)

    def build_welcome(
        self,
        session: PlayerSession,
        *,
        seq: int = 0,
        msg_id: str | None = None,
        missed_responses: list[dict[str, Any]] | None = None,
    ) -> dict[str, Any]:
        """Construye el Envelope oficial WELCOME con session_token y server_time."""
        payload: dict[str, Any] = {
            "session_token": session.session_token,
            "server_time": time.time(),
            "player_id": session.player_id,
            "player_name": session.player_name,
            "last_seq": self.last_seq.get(session.player_id, session.last_seq),
        }
        if missed_responses:
            payload["missed_responses"] = missed_responses

        return build_envelope(
            "WELCOME",
            payload,
            room=session.room_code or "",
            seq=seq,
            msg_id=msg_id,
        )

    def create_session(
        self,
        *,
        player_id: str | None = None,
        player_name: str = "Jugador",
        websocket: WebSocket | None = None,
        room_code: str | None = None,
        seat: int | None = None,
        seq: int = 0,
        msg_id: str | None = None,
    ) -> tuple[PlayerSession, dict[str, Any]]:
        """Crea una sesión nueva con session_token y retorna (session, welcome_envelope)."""
        pid = player_id or f"p_{secrets.token_hex(6)}"

        # Si el mismo player_id ya tenía un token previo, reemplazarlo limpiamente
        old_token = self._player_to_token.pop(pid, None)
        if old_token:
            old_session = self.sessions.pop(old_token, None)
            if old_session and old_session.websocket is not None:
                self._ws_to_token.pop(id(old_session.websocket), None)

        current_seq = self.last_seq.setdefault(pid, 0)
        token = self._make_session_token()
        session = PlayerSession(
            player_id=pid,
            player_name=player_name,
            session_token=token,
            room_code=room_code,
            seat=seat,
            ready=False,
            connected=True,
            disconnected_at=None,
            last_seq=current_seq,
            websocket=websocket,
        )

        self.sessions[token] = session
        self._player_to_token[pid] = token
        if websocket is not None:
            self._ws_to_token[id(websocket)] = token

        welcome = self.build_welcome(session, seq=seq, msg_id=msg_id)
        return session, welcome

    def get_by_websocket(self, websocket: WebSocket) -> PlayerSession | None:
        token = self._ws_to_token.get(id(websocket))
        if not token:
            return None
        return self.sessions.get(token)

    def get_by_token(self, session_token: str) -> PlayerSession | None:
        return self.sessions.get(session_token)

    def mark_disconnected(
        self,
        *,
        session_token: str | None = None,
        websocket: WebSocket | None = None,
        now: float | None = None,
    ) -> PlayerSession | None:
        """Marca una sesión desconectada e inicia su ventana de gracia de 120 s."""
        token = session_token
        if token is None and websocket is not None:
            token = self._ws_to_token.pop(id(websocket), None)

        if not token:
            return None

        session = self.sessions.get(token)
        if session is None:
            return None

        if session.websocket is not None:
            self._ws_to_token.pop(id(session.websocket), None)
            session.websocket = None

        if not session.connected:
            return session

        session.connected = False
        session.disconnected_at = self._now_monotonic() if now is None else now
        return session

    def is_expired(
        self,
        session: PlayerSession,
        now: float | None = None,
    ) -> bool:
        """Indica si venció el tiempo de gracia (120 s) de una sesión desconectada."""
        if session.connected or session.disconnected_at is None:
            return False
        current = self._now_monotonic() if now is None else now
        return (current - session.disconnected_at) > self.grace_seconds

    def try_reconnect(
        self,
        *,
        session_token: str | None,
        room_code: str | None = None,
        websocket: WebSocket | None = None,
        client_last_seq: int = 0,
        seq: int = 0,
        msg_id: str | None = None,
        now: float | None = None,
    ) -> tuple[PlayerSession, dict[str, Any]]:
        """Reautentica una sesión existente mediante session_token dentro de la gracia."""
        if not session_token or not isinstance(session_token, str):
            raise AuthError(SESSION_EXPIRED, "Token de sesión inválido o ausente.")

        session = self.sessions.get(session_token)
        if session is None:
            raise AuthError(SESSION_EXPIRED, "La sesión no existe o ha expirado.")

        if self.is_expired(session, now=now):
            self.remove_session(session_token)
            raise AuthError(SESSION_EXPIRED, "El periodo de gracia de 120 s ha vencido.")

        if room_code and session.room_code and room_code != session.room_code:
            raise RoomError(ROOM_NOT_FOUND, "La sesión no corresponde a la sala indicada.")

        # Reenlazar el nuevo WebSocket
        if session.websocket is not None:
            self._ws_to_token.pop(id(session.websocket), None)

        session.connected = True
        session.disconnected_at = None
        session.websocket = websocket
        if websocket is not None:
            self._ws_to_token[id(websocket)] = session_token

        missed = self._collect_missed_responses(session.player_id, client_last_seq)
        welcome = self.build_welcome(
            session,
            seq=seq,
            msg_id=msg_id,
            missed_responses=missed,
        )
        return session, welcome

    def _collect_missed_responses(
        self,
        player_id: str,
        client_seq: int,
    ) -> list[dict[str, Any]]:
        items: list[tuple[int, dict[str, Any]]] = [
            (seq, value)
            for (pid, seq), value in self.response_cache.items()
            if pid == player_id and seq > client_seq
        ]
        items.sort(key=lambda item: item[0])
        return [value for _, value in items]

    async def execute_idempotent(
        self,
        session: PlayerSession,
        seq: int,
        execute: Callable[[], Awaitable[dict[str, Any]]],
        *,
        room: str | None = "",
        msg_id: str | None = None,
    ) -> tuple[dict[str, Any], bool]:
        """Ejecuta un comando con idempotencia estricta por (player_id, seq).

        Retorna ``(respuesta_envelope, fue_cacheada)``.
        - Si ``seq == 0``: ejecuta sin afectar last_seq (consultas sin orden estricto).
        - Si ``seq <= last_seq[player_id]``: devuelve respuesta cacheada si existe,
          o un ERROR explícito OUTDATED_SEQ si era un seq atrasado no cacheado.
        - Si ``seq > last_seq[player_id]``: ejecuta, guarda en caché y actualiza last_seq.
        """
        if seq <= 0:
            result = await execute()
            return result, False

        current = self.last_seq.get(session.player_id, 0)
        if seq <= current:
            cached = self.response_cache.get((session.player_id, seq))
            if cached is not None:
                return cached, True
            return (
                build_error_envelope(
                    "OUTDATED_SEQ",
                    f"Secuencia atrasada o duplicada (seq={seq}, last_seq={current}).",
                    room=room,
                    seq=seq,
                    msg_id=msg_id,
                ),
                True,
            )

        result = await execute()
        self.response_cache[(session.player_id, seq)] = result
        self.last_seq[session.player_id] = seq
        session.last_seq = seq
        self._trim_response_cache(session.player_id)
        return result, False

    def cleanup_expired_sessions(self, now: float | None = None) -> list[PlayerSession]:
        """Elimina sesiones cuya gracia de 120 s haya vencido y las retorna."""
        current = self._now_monotonic() if now is None else now
        expired_sessions = [
            session
            for session in list(self.sessions.values())
            if self.is_expired(session, now=current)
        ]
        for session in expired_sessions:
            self.remove_session(session.session_token)
        return expired_sessions

    def remove_session(self, session_token: str) -> PlayerSession | None:
        """Elimina por completo una sesión y libera su caché de respuestas."""
        session = self.sessions.pop(session_token, None)
        if session is None:
            return None

        if session.websocket is not None:
            self._ws_to_token.pop(id(session.websocket), None)

        pid = session.player_id
        if self._player_to_token.get(pid) == session_token:
            self._player_to_token.pop(pid, None)
            self.last_seq.pop(pid, None)
            keys_to_delete = [
                key for key in self.response_cache.keys() if key[0] == pid
            ]
            for key in keys_to_delete:
                self.response_cache.pop(key, None)

        return session

    def clear(self) -> None:
        self.sessions.clear()
        self.last_seq.clear()
        self.response_cache.clear()
        self._ws_to_token.clear()
        self._player_to_token.clear()
