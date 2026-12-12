"""Lectura del cuerpo de las peticiones."""
from __future__ import annotations

from flask import request

from utils.excepciones import datos_invalidos


def cuerpo_json() -> dict:
    """El cuerpo como objeto JSON; si no lo es, 400."""
    datos = request.get_json(silent=True)
    if not isinstance(datos, dict):
        raise datos_invalidos("Se esperaba un objeto JSON")
    return datos


def texto_requerido(datos: dict, campo: str) -> str:
    valor = datos.get(campo)
    if not isinstance(valor, str) or not valor.strip():
        raise datos_invalidos(f"Falta el campo «{campo}»")
    return valor
