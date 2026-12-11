"""Acceso a Supabase: aquí y solo aquí hay SQL. Usa siempre consultas con parámetros (%s)."""
from __future__ import annotations

from datetime import datetime

from database import Database
from models.modelos import Dispositivo, Usuario


class UsuariosRepo:
    def __init__(self, db: Database):
        self._db = db

    def buscar_por_nombre(self, nombre: str) -> Usuario | None:
        with self._db.transaccion() as cur:
            cur.execute("SELECT * FROM usuarios WHERE usuario = %s", (nombre,))
            fila = cur.fetchone()
        return Usuario.from_row(fila) if fila else None

    def buscar_por_id(self, usuario_id: int) -> Usuario | None:
        with self._db.transaccion() as cur:
            cur.execute("SELECT * FROM usuarios WHERE id = %s", (usuario_id,))
            fila = cur.fetchone()
        return Usuario.from_row(fila) if fila else None

    def crear(self, usuario: str, nombre: str, rol: str, clave_hash: str) -> Usuario:
        with self._db.transaccion() as cur:
            cur.execute(
                "INSERT INTO usuarios (usuario, nombre, rol, clave_hash) VALUES (%s, %s, %s, %s) RETURNING *",
                (usuario, nombre, rol, clave_hash),
            )
            return Usuario.from_row(cur.fetchone())

    def registrar_fallos(self, usuario_id: int, intentos: int, bloqueado_hasta: datetime | None) -> None:
        with self._db.transaccion() as cur:
            cur.execute(
                "UPDATE usuarios SET intentos_fallidos = %s, bloqueado_hasta = %s WHERE id = %s",
                (intentos, bloqueado_hasta, usuario_id),
            )


class DispositivosRepo:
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


class AuditoriaRepo:
    def __init__(self, db: Database):
        self._db = db

    def registrar(self, usuario_id: int | None, accion: str, detalle: str = "") -> None:
        with self._db.transaccion() as cur:
            cur.execute(
                "INSERT INTO auditoria (usuario_id, accion, detalle) VALUES (%s, %s, %s)",
                (usuario_id, accion, detalle[:200]),
            )
