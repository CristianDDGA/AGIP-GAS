"""Claves y tokens. Solo se guardan resúmenes; nunca el valor original."""
from __future__ import annotations

import hashlib
import secrets

from werkzeug.security import check_password_hash, generate_password_hash


def hash_clave(clave: str) -> str:
    """Resumen scrypt con sal. Sirve para contraseñas de administrador y PIN de vendedor."""
    return generate_password_hash(clave)


def verificar_clave(resumen: str, clave: str) -> bool:
    return check_password_hash(resumen, clave)


# Se compara contra este resumen cuando el usuario no existe, para que el tiempo de respuesta no revele cuentas
RESUMEN_FALSO = hash_clave(secrets.token_hex(16))


def generar_token() -> str:
    return secrets.token_urlsafe(32)


def huella_token(token: str) -> str:
    """SHA-256 del token: lo que se guarda en la base y se busca en cada petición."""
    return hashlib.sha256(token.encode("utf-8")).hexdigest()
