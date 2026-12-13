"""Tabla `cuentas_bancarias`: cuenta para transferencias. Se agrega una nueva; nunca se edita."""
from __future__ import annotations

from database import Database


class CuentaService:
    def __init__(self, db: Database):
        self._db = db

    def vigente(self) -> dict | None:
        with self._db.transaccion() as cur:
            cur.execute(
                "SELECT banco, tipo, numero, titular FROM cuentas_bancarias "
                "WHERE vigente_desde <= now() ORDER BY vigente_desde DESC, id DESC LIMIT 1"
            )
            return cur.fetchone()

    def cambiar(self, admin_id: int, banco: str, tipo: str, numero: str, titular: str) -> None:
        with self._db.transaccion() as cur:
            cur.execute(
                "INSERT INTO cuentas_bancarias (banco, tipo, numero, titular, vigente_desde, creado_por) "
                "VALUES (%s, %s, %s, %s, now(), %s)",
                (banco, tipo, numero, titular, admin_id),
            )
