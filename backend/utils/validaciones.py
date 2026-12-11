"""Validaciones de entrada: lista blanca. Lo que no cumple se rechaza con 400."""
from __future__ import annotations

import re

from utils.excepciones import datos_invalidos
from utils.limites import (
    LARGO_CLAVE_ADMIN_MIN,
    LARGO_CLAVE_MAX,
    LARGO_NOMBRE_DISPOSITIVO_MAX,
    LARGO_USUARIO_MAX,
    LARGO_USUARIO_MIN,
)

PATRON_USUARIO = re.compile(rf"^[a-z0-9_]{{{LARGO_USUARIO_MIN},{LARGO_USUARIO_MAX}}}$")


def usuario_valido(usuario: str) -> str:
    if not PATRON_USUARIO.match(usuario):
        raise datos_invalidos(
            f"El usuario debe tener de {LARGO_USUARIO_MIN} a {LARGO_USUARIO_MAX} letras minúsculas, dígitos o _"
        )
    return usuario


def clave_valida(clave: str, minimo: int = 1) -> str:
    if not minimo <= len(clave) <= LARGO_CLAVE_MAX:
        raise datos_invalidos(f"La clave debe tener entre {minimo} y {LARGO_CLAVE_MAX} caracteres")
    if any(ord(c) < 32 for c in clave):
        raise datos_invalidos("La clave contiene caracteres no permitidos")
    return clave


def clave_admin_valida(clave: str) -> str:
    return clave_valida(clave, minimo=LARGO_CLAVE_ADMIN_MIN)


def nombre_dispositivo_valido(nombre: str) -> str:
    return nombre.strip()[:LARGO_NOMBRE_DISPOSITIVO_MAX] or "Sin nombre"
