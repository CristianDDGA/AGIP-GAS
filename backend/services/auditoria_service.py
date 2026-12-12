"""Tabla `auditoria`: registro de quién hizo qué. Nunca guarda claves, PIN ni tokens."""
from __future__ import annotations

from database import Database


class AuditoriaService:
    def __init__(self, db: Database):
        self._db = db

    def registrar(self, usuario_id: int | None, accion: str, detalle: str = "") -> None:
        with self._db.transaccion() as cur:
            cur.execute(
                "INSERT INTO auditoria (usuario_id, accion, detalle) VALUES (%s, %s, %s)",
                (usuario_id, accion, detalle[:200]),
            )
