"""Tabla `dispositivos`: consultas de sesiones. Sin reglas de inicio de sesión."""
from __future__ import annotations

from datetime import datetime

from database import Database
from models.dispositivo import Dispositivo


class DispositivoService:
    def __init__(self, db: Database):
        self._db = db

    def crear(self, usuario_id: int, nombre: str, token_huella: str, expira_en: datetime | None) -> Dispositivo:
        with self._db.transaccion() as cur:
            cur.execute(
                "INSERT INTO dispositivos (usuario_id, nombre, token_huella, expira_en) "
                "VALUES (%s, %s, %s, %s) RETURNING *",
                (usuario_id, nombre, token_huella, expira_en),
            )
            return Dispositivo.from_row(cur.fetchone())

    def buscar_por_huella(self, token_huella: str) -> Dispositivo | None:
        with self._db.transaccion() as cur:
            cur.execute("SELECT * FROM dispositivos WHERE token_huella = %s", (token_huella,))
            fila = cur.fetchone()
        return Dispositivo.from_row(fila) if fila else None

    def revocar(self, dispositivo_id: int, cuando: datetime) -> None:
        with self._db.transaccion() as cur:
            cur.execute("UPDATE dispositivos SET revocado_en = %s WHERE id = %s", (cuando, dispositivo_id))

    def revocar_de_usuario(self, usuario_id: int, cuando: datetime) -> int:
        """Revoca todos los dispositivos activos de un usuario. Devuelve cuántos revocó."""
        with self._db.transaccion() as cur:
            cur.execute(
                "UPDATE dispositivos SET revocado_en = %s WHERE usuario_id = %s AND revocado_en IS NULL",
                (cuando, usuario_id),
            )
            return cur.rowcount
