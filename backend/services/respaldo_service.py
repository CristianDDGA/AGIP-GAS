"""Copia de seguridad de la base en el Google Drive del administrador (un archivo JSON por día).

No incluye claves, PIN ni sesiones: después de restaurar se vuelve a crear la clave del administrador
y los PIN de los vendedores.
"""
from __future__ import annotations

import base64
import json
import logging
import threading
import time

from utils.reloj import hoy_ecuador

log = logging.getLogger(__name__)

NOMBRE_CARPETA = "AGIP-GAS Respaldos"
ESPERA_SEGUNDOS = 300  # como mucho un respaldo automático cada 5 minutos

# En este orden se puede restaurar sin romper las referencias entre tablas.
TABLAS = {
    "usuarios": "id, usuario, nombre, rol, activo, creado_en",
    "precios": "id, precio_centavos, vigente_desde, creado_por, creado_en",
    "cuentas_bancarias": "id, banco, tipo, numero, titular, vigente_desde, creado_por, creado_en",
    "registros_diarios": "id, cedula, fecha, tanques, vendedor_id, hoja, fila, fila_original, creado_en",
    "ventas": "id, registro_id, vendedor_id, fecha_venta, cantidad, precio_centavos, total_centavos, "
              "forma_pago, recibida_en, anulada_en, requiere_revision",
    "comprobantes": "venta_id, sha256, estado, drive_id, creado_en, contenido",
    "auditoria": "id, usuario_id, accion, detalle, creado_en",
}
CON_SECUENCIA = ("usuarios", "precios", "cuentas_bancarias", "registros_diarios", "auditoria")


def exportar(cur) -> dict:
    datos = {}
    for tabla, columnas in TABLAS.items():
        cur.execute(f"SELECT {columnas} FROM {tabla}")
        filas = [dict(f) for f in cur.fetchall()]
        for fila in filas:
            if fila.get("contenido") is not None:  # foto que todavía no está en Drive
                fila["contenido"] = base64.b64encode(bytes(fila["contenido"])).decode("ascii")
        datos[tabla] = filas
    return datos


def restaurar(cur, datos: dict) -> None:
    """Carga un respaldo en una base recién creada (sin usuarios ni ventas)."""
    cur.execute("SELECT (SELECT count(*) FROM usuarios) + (SELECT count(*) FROM ventas) AS n")
    if cur.fetchone()["n"]:
        raise ValueError("La base ya tiene datos: solo se restaura en una base vacía.")
    cur.execute("DELETE FROM precios")  # el precio inicial que crea el esquema
    for tabla, columnas in TABLAS.items():
        nombres = [c.strip() for c in columnas.split(",")]
        if tabla == "usuarios":
            nombres = nombres + ["clave_hash"]
        marcas = ", ".join(["%s"] * len(nombres))
        for fila in datos.get(tabla, []):
            fila = dict(fila)
            if tabla == "usuarios":
                fila["clave_hash"] = "restaurar"  # no válida: nadie entra hasta poner clave o PIN nuevos
            if fila.get("contenido") is not None:
                fila["contenido"] = base64.b64decode(fila["contenido"])
            cur.execute(f"INSERT INTO {tabla} ({', '.join(nombres)}) VALUES ({marcas})",
                        [fila.get(n) for n in nombres])
    for tabla in CON_SECUENCIA:
        cur.execute(
            f"SELECT setval(pg_get_serial_sequence('{tabla}', 'id'), "
            f"COALESCE((SELECT max(id) FROM {tabla}), 0) + 1, false)"
        )


class RespaldoService:
    def __init__(self, db, drive, espera: float = ESPERA_SEGUNDOS):
        self._db = db
        self._drive = drive
        self._espera = espera
        self._candado = threading.Lock()
        self._programado = False
        self._ultimo = None

    def respaldar(self) -> str:
        """Sube (o reemplaza) el respaldo de hoy y devuelve su nombre."""
        with self._db.transaccion() as cur:
            datos = exportar(cur)
        contenido = json.dumps(datos, default=str, ensure_ascii=False).encode("utf-8")
        nombre = f"respaldo_{hoy_ecuador().isoformat()}.json"
        carpeta = self._drive.carpeta_por_nombre(NOMBRE_CARPETA)
        self._drive.subir_o_reemplazar(nombre, contenido, carpeta, mime="application/json")
        return nombre

    def programar(self) -> None:
        """Respaldo en segundo plano después de un cambio. No retrasa la respuesta ni la hace fallar."""
        with self._candado:
            if self._programado:
                return  # el que está esperando ya incluirá este cambio
            self._programado = True
            falta = 0 if self._ultimo is None else max(0.0, self._ultimo + self._espera - time.monotonic())
        hilo = threading.Timer(falta, self._ejecutar)
        hilo.daemon = True
        hilo.start()

    def _ejecutar(self) -> None:
        with self._candado:
            self._programado = False
            self._ultimo = time.monotonic()
        try:
            self.respaldar()
        except Exception:  # un fallo de Drive no debe afectar a las ventas
            log.exception("No se pudo hacer el respaldo automático")
