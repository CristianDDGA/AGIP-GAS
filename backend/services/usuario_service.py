"""Tabla `usuarios`: consultas y cambios de usuarios. Sin reglas de sesión."""
from __future__ import annotations

from datetime import datetime

from database import Database
from models.usuario import Usuario
from utils.limites import FALLOS_PARA_BLOQUEO


class UsuarioService:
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

    def registrar_fallo(self, usuario_id: int, bloqueo_hasta: datetime) -> bool:
        """Suma un intento fallido de forma atómica. Devuelve True si este fallo bloqueó la cuenta.

        Un solo UPDATE: dos fallos simultáneos suman dos, nunca uno. Al llegar al máximo, el contador
        vuelve a cero y se fija el bloqueo.
        """
        with self._db.transaccion() as cur:
            cur.execute(
                "UPDATE usuarios SET "
                "intentos_fallidos = CASE WHEN intentos_fallidos + 1 >= %s THEN 0 ELSE intentos_fallidos + 1 END, "
                "bloqueado_hasta = CASE WHEN intentos_fallidos + 1 >= %s THEN %s ELSE bloqueado_hasta END "
                "WHERE id = %s RETURNING (bloqueado_hasta = %s) AS bloqueada",
                (FALLOS_PARA_BLOQUEO, FALLOS_PARA_BLOQUEO, bloqueo_hasta, usuario_id, bloqueo_hasta),
            )
            fila = cur.fetchone()
        return fila is not None and bool(fila["bloqueada"])

    def limpiar_fallos(self, usuario_id: int) -> None:
        with self._db.transaccion() as cur:
            cur.execute("UPDATE usuarios SET intentos_fallidos = 0, bloqueado_hasta = NULL WHERE id = %s",
                        (usuario_id,))

    def listar_vendedores(self) -> list[Usuario]:
        with self._db.transaccion() as cur:
            cur.execute("SELECT * FROM usuarios WHERE rol = 'vendedor' ORDER BY usuario")
            return [Usuario.from_row(fila) for fila in cur.fetchall()]

    def cambiar_nombre(self, usuario_id: int, nombre: str) -> None:
        with self._db.transaccion() as cur:
            cur.execute("UPDATE usuarios SET nombre = %s WHERE id = %s", (nombre, usuario_id))

    def cambiar_activo(self, usuario_id: int, activo: bool) -> None:
        with self._db.transaccion() as cur:
            cur.execute("UPDATE usuarios SET activo = %s WHERE id = %s", (activo, usuario_id))

    def cambiar_clave(self, usuario_id: int, clave_hash: str) -> None:
        """Guarda la clave nueva (ya con hash) y limpia los intentos fallidos y el bloqueo."""
        with self._db.transaccion() as cur:
            cur.execute(
                "UPDATE usuarios SET clave_hash = %s, intentos_fallidos = 0, bloqueado_hasta = NULL WHERE id = %s",
                (clave_hash, usuario_id),
            )
