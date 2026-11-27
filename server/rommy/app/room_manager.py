"""Gestor concurrente de salas en memoria RAM (Lobby multijugador).

Ubicación: server/rommy/app/room_manager.py
Basado en la entrega de ID-0019 (Jose Flores), corregido e integrado con:
- Capacidad oficial: mínimo 2, máximo 6 jugadores (Rommy500_Arquitectura.html).
- Llaves oficiales del protocolo v1: name, max_players, password?, skin, room_code.
- Contraseñas hasheadas con Argon2id (rommy.net.auth) en threadpool asíncrono.
- Códigos de error estables: ROOM_NOT_FOUND, ROOM_FULL, WRONG_PASSWORD.
- Operaciones completas del Lobby: CREATE_ROOM, LIST_ROOMS, JOIN_ROOM,
  LEAVE_ROOM, SET_READY, START_MATCH y limpieza automática de salas vacías.
"""

from __future__ import annotations

import asyncio
import re
import secrets
import string
from typing import Any

from rommy.app.game_room import GameRoom, STATUS_WAITING
from rommy.app.player_session import PlayerSession
from rommy.config import (
    MAX_NAME_LENGTH,
    MAX_PLAYERS_PER_ROOM,
    MIN_PLAYERS_PER_ROOM,
    ROOM_CODE_LENGTH,
    VALID_SKINS,
)
from rommy.net.auth import hash_password_async, verify_password_async
from rommy.net.errors import (
    INVALID_PAYLOAD,
    ROOM_ALREADY_STARTED,
    ROOM_FULL,
    ROOM_NOT_FOUND,
    WRONG_PASSWORD,
    AuthError,
    RoomError,
)
from rommy.persistence.repository import InMemoryRoomRepository

_CODE_ALPHABET = string.ascii_uppercase + string.digits
_HTML_TAG_RE = re.compile(r"<[^>]*>")


def sanitize_name(raw_name: Any, *, field_label: str = "name") -> str:
    """Elimina etiquetas HTML, recorta espacios y trunca a 20 caracteres (no vacío)."""
    if not isinstance(raw_name, str):
        raise RoomError(INVALID_PAYLOAD, f"El campo '{field_label}' debe ser texto.")
    no_tags = _HTML_TAG_RE.sub("", raw_name)
    cleaned = no_tags.replace("<", "").replace(">", "").strip()
    cleaned = cleaned[:MAX_NAME_LENGTH].strip()
    if not cleaned:
        raise RoomError(
            INVALID_PAYLOAD,
            f"El campo '{field_label}' no puede estar vacío tras sanear HTML.",
        )
    return cleaned


class RoomManager:
    """Administra la creación, consulta, unión, salida y limpieza de salas."""

    def __init__(self, repository: InMemoryRoomRepository | None = None) -> None:
        self._repo = repository or InMemoryRoomRepository()
        self._lock = asyncio.Lock()

    def _generate_unique_code(self) -> str:
        """Genera un código alfanumérico en mayúsculas de exactamente 6 caracteres."""
        while True:
            code = "".join(secrets.choice(_CODE_ALPHABET) for _ in range(ROOM_CODE_LENGTH))
            if not self._repo.exists(code):
                return code

    def get_room(self, room_code: str) -> GameRoom | None:
        return self._repo.get(room_code)

    def room_count(self) -> int:
        return self._repo.count()

    async def create_room(
        self,
        host_session: PlayerSession,
        payload: dict[str, Any],
    ) -> GameRoom:
        """Crea una sala nueva en RAM (CREATE_ROOM) y agrega al anfitrión."""
        if "name" not in payload or "max_players" not in payload or "skin" not in payload:
            raise RoomError(
                INVALID_PAYLOAD,
                "CREATE_ROOM requiere las llaves 'name', 'max_players' y 'skin'.",
            )

        clean_name = sanitize_name(payload["name"], field_label="name")
        max_players = payload["max_players"]
        skin = payload["skin"]
        raw_password = payload.get("password")

        if (
            isinstance(max_players, bool)
            or not isinstance(max_players, int)
            or not (MIN_PLAYERS_PER_ROOM <= max_players <= MAX_PLAYERS_PER_ROOM)
        ):
            raise RoomError(
                INVALID_PAYLOAD,
                f"'max_players' debe ser un entero entre {MIN_PLAYERS_PER_ROOM} y {MAX_PLAYERS_PER_ROOM}.",
            )

        if not isinstance(skin, str) or skin not in VALID_SKINS:
            raise RoomError(
                INVALID_PAYLOAD,
                f"'skin' inválida: debe ser una de {sorted(VALID_SKINS)}.",
            )

        password_hash: str | None = None
        if raw_password is not None and raw_password != "":
            if not isinstance(raw_password, str):
                raise RoomError(INVALID_PAYLOAD, "El campo 'password' debe ser texto.")
            password_hash = await hash_password_async(raw_password)

        async with self._lock:
            # Si el host estaba en otra sala previa, salir primero de forma segura
            if host_session.room_code:
                prev = self._repo.get(host_session.room_code)
                if prev is not None:
                    prev.remove_player(host_session.player_id)
                    if prev.is_empty():
                        self._repo.delete(prev.code)

            code = self._generate_unique_code()
            room = GameRoom(
                code=code,
                name=clean_name,
                max_players=max_players,
                skin=skin,
                host_id=host_session.player_id,
                password_hash=password_hash,
            )
            room.add_player(host_session)
            self._repo.save(room)
            return room

    async def join_room(
        self,
        session: PlayerSession,
        payload: dict[str, Any],
    ) -> GameRoom:
        """Une un jugador a una sala existente (JOIN_ROOM) validando capacidad y clave."""
        room_code = payload.get("room_code")
        raw_password = payload.get("password")

        if not isinstance(room_code, str) or not room_code.strip():
            raise RoomError(ROOM_NOT_FOUND, "Código de sala inexistente o vacío.")

        normalized_code = room_code.strip().upper()

        # 1. Verificación inicial de existencia y obtención del hash sin bloquear el lock durante Argon2
        async with self._lock:
            room = self._repo.get(normalized_code)
            if room is None:
                raise RoomError(ROOM_NOT_FOUND, f"La sala '{normalized_code}' no existe.")
            if room.has_player(session.player_id):
                return room
            if room.status != STATUS_WAITING:
                raise RoomError(ROOM_ALREADY_STARTED, "La partida de esta sala ya comenzó.")
            if room.is_full():
                raise RoomError(ROOM_FULL, f"La sala '{normalized_code}' está llena.")
            password_hash = room.password_hash

        # 2. Verificación criptográfica Argon2id fuera del lock global
        if password_hash is not None:
            is_valid = await verify_password_async(raw_password, password_hash)
            if not is_valid:
                raise AuthError(WRONG_PASSWORD, "Contraseña de sala incorrecta.")

        # 3. Sección crítica atómica: revalidar existencia y capacidad (evita race conditions)
        async with self._lock:
            room = self._repo.get(normalized_code)
            if room is None:
                raise RoomError(ROOM_NOT_FOUND, f"La sala '{normalized_code}' ya no existe.")
            if room.has_player(session.player_id):
                return room
            if room.status != STATUS_WAITING:
                raise RoomError(ROOM_ALREADY_STARTED, "La partida de esta sala ya comenzó.")
            if room.is_full():
                raise RoomError(ROOM_FULL, f"La sala '{normalized_code}' alcanzó su límite de jugadores.")

            # Si estaba en otra sala, sacarlo primero
            if session.room_code and session.room_code != normalized_code:
                old_room = self._repo.get(session.room_code)
                if old_room is not None:
                    old_room.remove_player(session.player_id)
                    if old_room.is_empty():
                        self._repo.delete(old_room.code)

            room.add_player(session)
            return room

    async def leave_room(
        self,
        session: PlayerSession,
    ) -> tuple[GameRoom | None, bool]:
        """Retira a un jugador de su sala actual y elimina la sala si queda vacía."""
        async with self._lock:
            if not session.room_code:
                return None, False

            room = self._repo.get(session.room_code)
            if room is None:
                session.room_code = None
                session.seat = None
                session.ready = False
                return None, False

            room.remove_player(session.player_id)
            deleted = False
            if room.is_empty():
                self._repo.delete(room.code)
                deleted = True
            return room, deleted

    async def set_ready(self, session: PlayerSession, ready: bool) -> GameRoom:
        """Actualiza el estado listo/no listo de un jugador en su sala."""
        async with self._lock:
            if not session.room_code:
                raise RoomError(ROOM_NOT_FOUND, "El jugador no se encuentra en ninguna sala.")
            room = self._repo.get(session.room_code)
            if room is None:
                raise RoomError(ROOM_NOT_FOUND, "La sala no existe.")
            room.set_ready(session.player_id, ready)
            return room

    async def start_match(self, session: PlayerSession) -> tuple[GameRoom, dict[str, Any]]:
        """Inicia la partida de la sala (solo host, >= 2 jugadores y todos listos)."""
        async with self._lock:
            if not session.room_code:
                raise RoomError(ROOM_NOT_FOUND, "El jugador no se encuentra en ninguna sala.")
            room = self._repo.get(session.room_code)
            if room is None:
                raise RoomError(ROOM_NOT_FOUND, "La sala no existe.")
            match_state = room.start_match(session.player_id)
            return room, match_state

    async def list_rooms(self, page: int = 1, page_size: int = 20) -> list[dict[str, Any]]:
        """Lista salas abiertas (WAITING) paginadas sin exponer datos sensibles."""
        safe_page = max(1, page) if isinstance(page, int) and not isinstance(page, bool) else 1
        safe_size = max(1, min(50, page_size))
        async with self._lock:
            open_rooms = [
                room.to_summary()
                for room in self._repo.list_all()
                if room.status == STATUS_WAITING and not room.is_full()
            ]
        start = (safe_page - 1) * safe_size
        return open_rooms[start : start + safe_size]

    async def clear(self) -> None:
        async with self._lock:
            self._repo.clear()
