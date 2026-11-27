"""Validador estricto del Protocolo v1 (Envelope JSON de 6 llaves).

Ubicación: server/rommy/net/protocol.py
Basado en la entrega de ID-0018 (Isai Urdaneta), corregido e integrado con:
- Código estable VERSION_MISMATCH cuando 'v' != 1.
- Llave 'room' opcional ("" o None) únicamente para mensajes previos a sala.
- Lista blanca de tipos de mensaje v1 y validación estricta de PING/PONG {'t'}.
- Rechazo de payloads > 64 KB y de formatos binarios / pickle.
"""

from __future__ import annotations

import json
from typing import Any, Final, Literal

from pydantic import BaseModel, ConfigDict, Field, ValidationError

from rommy.config import MAX_PAYLOAD_BYTES, PROTOCOL_VERSION
from rommy.net.errors import (
    INVALID_ENCODING,
    INVALID_FORMAT,
    INVALID_PAYLOAD,
    INVALID_TRANSPORT,
    PAYLOAD_TOO_LARGE,
    SCHEMA_VIOLATION,
    VERSION_MISMATCH,
    ProtocolError,
)

EXPECTED_ENVELOPE_KEYS: Final[frozenset[str]] = frozenset(
    {"v", "type", "id", "seq", "room", "payload"}
)

# Comandos permitidos antes de pertenecer a una sala (room puede ser "" o None)
PRE_ROOM_MESSAGE_TYPES: Final[frozenset[str]] = frozenset(
    {
        "HELLO",
        "AUTH",
        "LIST_ROOMS",
        "CREATE_ROOM",
        "JOIN_ROOM",
        "PING",
        "PONG",
    }
)

# Comandos que requieren un código de sala válido (o estar en sala)
IN_ROOM_MESSAGE_TYPES: Final[frozenset[str]] = frozenset(
    {
        "LEAVE_ROOM",
        "SET_READY",
        "START_MATCH",
        "CMD_DRAW",
        "CMD_TAKE_DISCARD",
        "CMD_MELD",
        "CMD_EXTEND",
        "CMD_REPLACE_JOKER",
        "CMD_DISCARD",
        "CMD_PASS",
        "REQUEST_SNAPSHOT",
    }
)

CLIENT_MESSAGE_TYPES: Final[frozenset[str]] = (
    PRE_ROOM_MESSAGE_TYPES | IN_ROOM_MESSAGE_TYPES
)

HEARTBEAT_KEY: Final[str] = "t"


class Envelope(BaseModel):
    """Envelope obligatorio v1 con exactamente las 6 llaves estándar."""

    model_config = ConfigDict(
        strict=True,     # Rechaza "1" en 'v', bool en 'seq', etc.
        extra="forbid",  # Exige exactamente las 6 llaves declaradas.
    )

    v: Literal[1]
    type: str = Field(min_length=1)
    id: str = Field(min_length=1)
    seq: int = Field(ge=0)
    room: str | None
    payload: dict[str, Any]


def validate_heartbeat_payload(payload: dict[str, Any]) -> float | int:
    """Valida que PING/PONG contenga únicamente la llave numérica 't'."""
    if set(payload.keys()) != {HEARTBEAT_KEY}:
        raise ProtocolError(
            INVALID_PAYLOAD,
            "El payload de PING/PONG debe contener únicamente la llave 't'.",
        )
    t_val = payload[HEARTBEAT_KEY]
    if isinstance(t_val, bool) or not isinstance(t_val, (int, float)):
        raise ProtocolError(
            INVALID_PAYLOAD,
            "El valor de 't' en PING/PONG debe ser numérico.",
        )
    return t_val


def intercept_message(raw_data: bytes | str) -> Envelope:
    """Intercepta, filtra y valida todo mensaje entrante antes del router de salas."""
    # 1. Normalización y bloqueo de tipos no soportados
    if isinstance(raw_data, str):
        raw_bytes = raw_data.encode("utf-8")
    elif isinstance(raw_data, (bytes, bytearray)):
        raw_bytes = bytes(raw_data)
    else:
        raise ProtocolError(
            INVALID_TRANSPORT,
            "El mensaje debe recibirse como texto UTF-8 o bytes JSON.",
        )

    # 2. Control estricto de tamaño (64 KB)
    if len(raw_bytes) > MAX_PAYLOAD_BYTES:
        raise ProtocolError(
            PAYLOAD_TOO_LARGE,
            f"El mensaje excede el límite máximo de {MAX_PAYLOAD_BYTES} bytes.",
        )

    # 3. Verificación de codificación UTF-8 (bloquea pickle binario)
    try:
        decoded_text = raw_bytes.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise ProtocolError(
            INVALID_ENCODING,
            "Codificación inválida; solo se admite JSON UTF-8.",
        ) from exc

    # 4. Bloqueo de pickle protocolo 0 (ASCII) y JSON que no sea objeto raíz
    if not decoded_text.lstrip().startswith("{"):
        raise ProtocolError(
            INVALID_FORMAT,
            "Se esperaba un objeto JSON raíz.",
        )

    # 5. Parseo JSON seguro
    try:
        parsed = json.loads(decoded_text)
    except json.JSONDecodeError as exc:
        raise ProtocolError(
            INVALID_FORMAT,
            f"JSON malformado: {exc.msg}",
        ) from exc

    if not isinstance(parsed, dict):
        raise ProtocolError(
            INVALID_FORMAT,
            "El mensaje raíz debe ser un objeto JSON.",
        )

    # 6. Verificar primero compatibilidad de versión para emitir VERSION_MISMATCH
    if "v" in parsed:
        version = parsed["v"]
        if isinstance(version, bool) or not isinstance(version, int) or version != PROTOCOL_VERSION:
            raise ProtocolError(
                VERSION_MISMATCH,
                f"Versión de protocolo incompatible: recibido {version!r}, esperado {PROTOCOL_VERSION}.",
            )

    # 7. Exigir exactamente las 6 llaves del Envelope v1
    if set(parsed.keys()) != EXPECTED_ENVELOPE_KEYS:
        missing = sorted(EXPECTED_ENVELOPE_KEYS - set(parsed.keys()))
        extra = sorted(set(parsed.keys()) - EXPECTED_ENVELOPE_KEYS)
        raise ProtocolError(
            SCHEMA_VIOLATION,
            f"Envelope inválido: faltan={missing}, sobran={extra}.",
        )

    # 8. Validación estricta con Pydantic v2
    try:
        envelope = Envelope.model_validate(parsed)
    except ValidationError as exc:
        raise ProtocolError(
            SCHEMA_VIOLATION,
            f"Envelope inválido: {exc.errors()}",
        ) from exc

    # 9. Lista blanca de comandos del cliente
    if envelope.type not in CLIENT_MESSAGE_TYPES:
        raise ProtocolError(
            SCHEMA_VIOLATION,
            f"Tipo de mensaje no soportado: {envelope.type!r}.",
        )

    # 10. Validación específica de payload para latidos PING/PONG
    if envelope.type in ("PING", "PONG"):
        validate_heartbeat_payload(envelope.payload)

    return envelope
