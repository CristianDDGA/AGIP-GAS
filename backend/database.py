"""Conexión a Supabase (PostgreSQL) con un pool pequeño y tiempos máximos.

Uso desde los servicios (services/):

    with db.transaccion() as cur:
        cur.execute("SELECT * FROM usuarios WHERE usuario = %s", (nombre,))
        fila = cur.fetchone()

Cada `transaccion()` hace COMMIT al terminar sin errores y ROLLBACK si hay una excepción.

Aplicar el esquema (desde backend/):

    python database.py
"""
from __future__ import annotations

import logging
import threading
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

from psycopg import Connection, Cursor, InterfaceError, OperationalError
from psycopg.rows import DictRow, dict_row
from psycopg_pool import ConnectionPool, PoolTimeout

from utils.excepciones import ServicioNoDisponible

logger = logging.getLogger(__name__)

CARPETA_SQL = Path(__file__).resolve().parent / "database"
ESQUEMA = "schema.sql"

# Supabase gratis permite 15 conexiones y Render usa 1 proceso: el pool no debe pasar de 5
TAMANO_MAXIMO_POOL = 5
ESPERA_CONEXION_SEGUNDOS = 5.0      # cuánto espera una petición por una conexión libre
TIEMPO_CONEXION_SEGUNDOS = 5        # cuánto tarda como máximo abrir una conexión
TIEMPO_MAXIMO_CONSULTA_MS = 10_000  # PostgreSQL cancela consultas más largas
REINTENTO_SEGUNDOS = 5


class Database:
    """Pool de conexiones. No se conecta hasta la primera consulta: la app arranca aunque la base esté caída."""

    def __init__(self, url: str, max_size: int = TAMANO_MAXIMO_POOL, espera: float = ESPERA_CONEXION_SEGUNDOS):
        self._espera = espera
        self._bloqueo = threading.Lock()
        self._abierto = False
        self._pool = ConnectionPool(
            url,
            min_size=1,
            max_size=max_size,
            open=False,
            kwargs={
                "row_factory": dict_row,          # cada fila llega como dict
                "prepare_threshold": None,        # compatible con el pooler de Supabase
                "connect_timeout": TIEMPO_CONEXION_SEGUNDOS,
            },
            configure=self._configurar,
            name="agip-db",
        )

    @staticmethod
    def _configurar(conexion: Connection) -> None:
        conexion.execute(f"SET statement_timeout = {TIEMPO_MAXIMO_CONSULTA_MS}")
        conexion.commit()

    def _abrir(self) -> None:
        if not self._abierto:
            with self._bloqueo:
                if not self._abierto:
                    self._pool.open(wait=False)  # no bloquea si la base no responde
                    self._abierto = True

    @contextmanager
    def transaccion(self) -> Iterator[Cursor[DictRow]]:
        """Cursor dentro de una transacción. Si la base falla, lanza ServicioNoDisponible (503)."""
        self._abrir()
        try:
            with self._pool.connection(timeout=self._espera) as conexion:
                with conexion.transaction(), conexion.cursor() as cur:
                    yield cur
        except (PoolTimeout, OperationalError, InterfaceError) as error:
            logger.error("Base de datos no disponible (%s)", type(error).__name__)
            raise ServicioNoDisponible(reintentar_en=REINTENTO_SEGUNDOS) from None

    def disponible(self) -> bool:
        """True si la base responde (para /api/salud)."""
        try:
            with self.transaccion() as cur:
                cur.execute("SELECT 1 AS ok")
                return cur.fetchone() == {"ok": 1}
        except ServicioNoDisponible:
            return False

    def ejecutar_script(self, ruta: Path) -> None:
        with self.transaccion() as cur:
            cur.execute(ruta.read_text(encoding="utf-8"))

    def cerrar(self) -> None:
        if self._abierto:
            self._pool.close(timeout=5)


if __name__ == "__main__":
    from config import Settings

    base = Database(Settings.from_env().database_url)
    try:
        base.ejecutar_script(CARPETA_SQL / ESQUEMA)
        print(f"Esquema aplicado: database/{ESQUEMA}")
    finally:
        base.cerrar()
