"""Módulo de autenticación y hasheo criptográfico Argon2id para salas privadas.

Ubicación: server/rommy/net/auth.py
Basado en la entrega de ID-0021 (Pastor Melendez), integrado con:
- Constantes estables de protocolo (WRONG_PASSWORD, INVALID_PAYLOAD) en lugar
  de HTTPException REST.
- Ejecución no bloqueante mediante asyncio.to_thread + semáforo para no congelar
  el Event Loop de FastAPI.
"""

from __future__ import annotations

import asyncio
from collections.abc import Mapping
from typing import Any, Final

from argon2 import PasswordHasher, Type
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

from rommy.net.errors import INVALID_PAYLOAD, WRONG_PASSWORD, AuthError

# A) Variable objetivo estricta
PASSWORD_KEY: Final[str] = "password"

# Parámetros Argon2id entregados en ID-0021 (nota: optimizables en fase futura)
ARGON2_TIME_COST: Final[int] = 3
ARGON2_MEMORY_COST_KIB: Final[int] = 65536  # 64 MiB
ARGON2_PARALLELISM: Final[int] = 4
ARGON2_HASH_LEN: Final[int] = 32
ARGON2_SALT_LEN: Final[int] = 16

ERR_INVALID_PAYLOAD_TYPE: Final[str] = (
    "El conjunto de datos de credenciales debe ser un diccionario válido."
)
ERR_MISSING_PASSWORD_KEY: Final[str] = (
    "Falta la llave obligatoria 'password' en las credenciales proporcionadas."
)
ERR_INVALID_PASSWORD_VALUE: Final[str] = (
    "El valor de 'password' debe ser una cadena de texto no vacía."
)
ERR_INVALID_HASH_FORMAT: Final[str] = (
    "El hash de contraseña almacenado es inválido o está corrupto."
)
ERR_WRONG_PASSWORD: Final[str] = (
    "Credenciales inválidas: la contraseña proporcionada no es correcta."
)
ERR_HASHING_FAILURE: Final[str] = (
    "Error interno al verificar o procesar el hash criptográfico."
)

# Instancia configurada con Argon2id
password_hasher: Final[PasswordHasher] = PasswordHasher(
    time_cost=ARGON2_TIME_COST,
    memory_cost=ARGON2_MEMORY_COST_KIB,
    parallelism=ARGON2_PARALLELISM,
    hash_len=ARGON2_HASH_LEN,
    salt_len=ARGON2_SALT_LEN,
    type=Type.ID,
)

# Semáforo para limitar hashes concurrentes en memoria (evita picos de RAM)
_HASH_CONCURRENCY_LIMIT: Final[int] = 2
_hash_semaphore: asyncio.Semaphore | None = None
_hash_semaphore_loop: asyncio.AbstractEventLoop | None = None


def _get_hash_semaphore() -> asyncio.Semaphore:
    """Obtiene un semáforo ligado al event loop activo."""
    global _hash_semaphore, _hash_semaphore_loop
    loop = asyncio.get_running_loop()
    if _hash_semaphore is None or _hash_semaphore_loop is not loop:
        _hash_semaphore = asyncio.Semaphore(_HASH_CONCURRENCY_LIMIT)
        _hash_semaphore_loop = loop
    return _hash_semaphore


def _validate_plain_password(password: Any) -> str:
    """Valida que la contraseña sea un string no vacío."""
    if not isinstance(password, str) or not password.strip():
        raise AuthError(WRONG_PASSWORD, ERR_INVALID_PASSWORD_VALUE)
    return password


def hash_password(password: str) -> str:
    """Genera un hash criptográfico Argon2id con sal aleatoria única."""
    valid_password = _validate_plain_password(password)
    return password_hasher.hash(valid_password)


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Compara en tiempo constante una contraseña en texto claro contra su hash Argon2id."""
    if not isinstance(plain_password, str) or not plain_password:
        return False

    if not isinstance(hashed_password, str) or not hashed_password.strip():
        raise AuthError(INVALID_PAYLOAD, ERR_INVALID_HASH_FORMAT)

    try:
        return password_hasher.verify(hashed_password, plain_password)
    except VerifyMismatchError:
        return False
    except InvalidHashError as exc:
        raise AuthError(INVALID_PAYLOAD, ERR_INVALID_HASH_FORMAT) from exc
    except VerificationError as exc:
        raise AuthError(INVALID_PAYLOAD, ERR_HASHING_FAILURE) from exc


async def hash_password_async(password: str) -> str:
    """Hashea la contraseña en un hilo del pool sin bloquear el Event Loop."""
    valid_password = _validate_plain_password(password)
    async with _get_hash_semaphore():
        return await asyncio.to_thread(password_hasher.hash, valid_password)


async def verify_password_async(plain_password: str | None, hashed_password: str) -> bool:
    """Verifica una contraseña contra su hash Argon2id sin bloquear el Event Loop."""
    if not isinstance(plain_password, str) or not plain_password:
        return False
    async with _get_hash_semaphore():
        return await asyncio.to_thread(verify_password, plain_password, hashed_password)


def hash_payload_password(payload: Mapping[str, Any]) -> dict[str, Any]:
    """Aplica el hash criptográfico únicamente a la llave 'password' del diccionario."""
    if not isinstance(payload, Mapping):
        raise AuthError(INVALID_PAYLOAD, ERR_INVALID_PAYLOAD_TYPE)

    if PASSWORD_KEY not in payload:
        raise AuthError(INVALID_PAYLOAD, ERR_MISSING_PASSWORD_KEY)

    secured_payload = dict(payload)
    secured_payload[PASSWORD_KEY] = hash_password(secured_payload[PASSWORD_KEY])
    return secured_payload


def authenticate_payload(payload: Mapping[str, Any], stored_password_hash: str) -> bool:
    """Verifica la llave 'password' de un diccionario; lanza AuthError(WRONG_PASSWORD) si falla."""
    if not isinstance(payload, Mapping):
        raise AuthError(INVALID_PAYLOAD, ERR_INVALID_PAYLOAD_TYPE)

    if PASSWORD_KEY not in payload:
        raise AuthError(WRONG_PASSWORD, ERR_MISSING_PASSWORD_KEY)

    if not verify_password(payload[PASSWORD_KEY], stored_password_hash):
        raise AuthError(WRONG_PASSWORD, ERR_WRONG_PASSWORD)

    return True


def needs_rehash(hashed_password: str) -> bool:
    """Indica si un hash válido debe regenerarse tras actualizar parámetros."""
    if not isinstance(hashed_password, str) or not hashed_password.strip():
        raise AuthError(INVALID_PAYLOAD, ERR_INVALID_HASH_FORMAT)
    try:
        return password_hasher.check_needs_rehash(hashed_password)
    except InvalidHashError as exc:
        raise AuthError(INVALID_PAYLOAD, ERR_INVALID_HASH_FORMAT) from exc
