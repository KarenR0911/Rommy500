"""Códigos de error estables y constructores de Envelope v1.

Ubicación: server/rommy/net/errors.py
Fuente única de verdad compartida por protocol.py, auth.py, rate_limit.py,
room_manager.py, player_session.py y ws_server.py.
"""

from __future__ import annotations

import uuid
from typing import Any, Final

from rommy.config import PROTOCOL_VERSION

# ============================================================================
# CÓDIGOS DE ERROR ESTABLES — PROTOCOLO / LOBBY / SEGURIDAD
# ============================================================================

ROOM_NOT_FOUND: Final[str] = "ROOM_NOT_FOUND"
ROOM_FULL: Final[str] = "ROOM_FULL"
WRONG_PASSWORD: Final[str] = "WRONG_PASSWORD"
SESSION_EXPIRED: Final[str] = "SESSION_EXPIRED"
VERSION_MISMATCH: Final[str] = "VERSION_MISMATCH"
RATE_LIMITED: Final[str] = "RATE_LIMITED"

PAYLOAD_TOO_LARGE: Final[str] = "PAYLOAD_TOO_LARGE"
INVALID_TRANSPORT: Final[str] = "INVALID_TRANSPORT"
INVALID_ENCODING: Final[str] = "INVALID_ENCODING"
INVALID_FORMAT: Final[str] = "INVALID_FORMAT"
SCHEMA_VIOLATION: Final[str] = "SCHEMA_VIOLATION"
INVALID_PAYLOAD: Final[str] = "INVALID_PAYLOAD"
NOT_AUTHENTICATED: Final[str] = "NOT_AUTHENTICATED"
NOT_IN_ROOM: Final[str] = "NOT_IN_ROOM"
NOT_HOST: Final[str] = "NOT_HOST"
MATCH_NOT_READY: Final[str] = "MATCH_NOT_READY"
ROOM_ALREADY_STARTED: Final[str] = "ROOM_ALREADY_STARTED"

# ============================================================================
# CÓDIGOS DE ERROR ESTABLES — DOMINIO (Reservados para RulesEngine)
# ============================================================================

NOT_YOUR_TURN: Final[str] = "NOT_YOUR_TURN"
INVALID_PHASE: Final[str] = "INVALID_PHASE"
INVALID_MELD: Final[str] = "INVALID_MELD"
INCOMPLETE_REQUIREMENT: Final[str] = "INCOMPLETE_REQUIREMENT"
DUPLICATE_TRIO_VALUE: Final[str] = "DUPLICATE_TRIO_VALUE"
NOT_DOWN: Final[str] = "NOT_DOWN"
CANNOT_DISCARD_TAKEN: Final[str] = "CANNOT_DISCARD_TAKEN"
CARD_NOT_IN_HAND: Final[str] = "CARD_NOT_IN_HAND"


class RommyError(Exception):
    """Excepción base con código estable de protocolo v1."""

    def __init__(self, code: str, message: str) -> None:
        self.code = code
        self.message = message
        super().__init__(f"{code}: {message}")


class ProtocolError(RommyError):
    """Error de validación del Envelope o transporte antes de tocar las salas."""


class AuthError(RommyError):
    """Error de autenticación o validación de contraseñas."""


class RateLimitError(RommyError):
    """Error emitido cuando una sala o sesión supera el límite de comandos/s."""


class RoomError(RommyError):
    """Error de negocio del Lobby / gestión de salas."""


def build_envelope(
    msg_type: str,
    payload: dict[str, Any] | None = None,
    *,
    room: str | None = "",
    seq: int = 0,
    msg_id: str | None = None,
) -> dict[str, Any]:
    """Construye un mensaje JSON conforme al Envelope obligatorio de 6 llaves v1."""
    return {
        "v": PROTOCOL_VERSION,
        "type": msg_type,
        "id": msg_id or str(uuid.uuid4()),
        "seq": seq,
        "room": "" if room is None else room,
        "payload": payload if payload is not None else {},
    }


def build_error_envelope(
    code: str,
    message: str,
    *,
    room: str | None = "",
    seq: int = 0,
    msg_id: str | None = None,
) -> dict[str, Any]:
    """Construye una respuesta estándar de tipo ERROR."""
    return build_envelope(
        "ERROR",
        {"code": code, "message": message},
        room=room,
        seq=seq,
        msg_id=msg_id,
    )


def build_command_rejected_envelope(
    code: str,
    message: str,
    *,
    ack: int,
    room: str | None = "",
    msg_id: str | None = None,
) -> dict[str, Any]:
    """Construye una respuesta estándar COMMAND_REJECTED."""
    return build_envelope(
        "COMMAND_REJECTED",
        {"code": code, "message": message, "ack": ack},
        room=room,
        seq=ack,
        msg_id=msg_id,
    )
