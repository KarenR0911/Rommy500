"""Persistencia mínima en memoria para salas (extensible a SQLite en fases futuras).

Ubicación: server/rommy/persistence/repository.py
"""

from __future__ import annotations

from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from rommy.app.game_room import GameRoom


class InMemoryRoomRepository:
    """Almacena salas activas en memoria RAM con acceso O(1) por código."""

    def __init__(self) -> None:
        self._rooms: dict[str, GameRoom] = {}

    def get(self, code: str) -> GameRoom | None:
        return self._rooms.get(code)

    def exists(self, code: str) -> bool:
        return code in self._rooms

    def save(self, room: GameRoom) -> None:
        self._rooms[room.code] = room

    def delete(self, code: str) -> GameRoom | None:
        return self._rooms.pop(code, None)

    def list_all(self) -> list[GameRoom]:
        return list(self._rooms.values())

    def count(self) -> int:
        return len(self._rooms)

    def clear(self) -> None:
        self._rooms.clear()
