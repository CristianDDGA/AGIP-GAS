"""Copia de seguridad en Drive: qué guarda, cuándo corre y quién puede pedirla."""
import json
import time
import unittest
from contextlib import contextmanager
from datetime import date

from services.respaldo_service import TABLAS, RespaldoService, exportar, restaurar


class Cursor:
    def __init__(self, filas=None, cuenta=0):
        self.filas = filas or {}
        self.cuenta = cuenta
        self.sql = []
        self._tabla = None

    def execute(self, sql, params=()):
        self.sql.append((sql, params))
        self._tabla = sql.rsplit("FROM ", 1)[-1].strip()

    def fetchall(self):
        return [dict(f) for f in self.filas.get(self._tabla, [])]

    def fetchone(self):
        return {"n": self.cuenta}


class Base:
    def __init__(self, cursor):
        self.cursor = cursor

    @contextmanager
    def transaccion(self):
        yield self.cursor


class Drive:
    def __init__(self, falla=False):
        self.archivos = {}
        self.falla = falla
        self.subidas = 0

    def carpeta_por_nombre(self, nombre):
        return "carpeta-" + nombre

    def subir_o_reemplazar(self, nombre, contenido, carpeta, mime):
        if self.falla:
            raise RuntimeError("Drive no responde")
        self.subidas += 1
        self.archivos[nombre] = contenido


class Respaldo(unittest.TestCase):
    def test_no_se_exportan_claves_ni_sesiones(self):
        self.assertNotIn("clave_hash", " ".join(TABLAS.values()))
        self.assertNotIn("dispositivos", TABLAS)
        self.assertNotIn("dispositivo_id", TABLAS["ventas"])

    def test_sube_un_archivo_por_dia_con_las_tablas_y_las_fotos(self):
        cursor = Cursor({"ventas": [{"id": "v1", "fecha_venta": date(2026, 12, 19)}],
                         "comprobantes": [{"venta_id": "v1", "contenido": b"foto"}]})
        drive = Drive()
        nombre = RespaldoService(Base(cursor), drive).respaldar()
        datos = json.loads(drive.archivos[nombre])
        self.assertEqual(datos["ventas"][0]["fecha_venta"], "2026-12-19")
        self.assertEqual(datos["comprobantes"][0]["contenido"], "Zm90bw==")
        self.assertEqual(set(datos), set(TABLAS))
        self.assertEqual(exportar(Cursor())["ventas"], [])

    def test_varios_cambios_seguidos_hacen_un_solo_respaldo_pendiente(self):
        drive = Drive()
        servicio = RespaldoService(Base(Cursor()), drive, espera=0.2)
        servicio.programar()
        time.sleep(0.1)
        for _ in range(5):
            servicio.programar()
        time.sleep(0.4)
        self.assertEqual(drive.subidas, 2)  # el primero y uno más con los cinco cambios

    def test_un_fallo_de_drive_no_se_propaga(self):
        servicio = RespaldoService(Base(Cursor()), Drive(falla=True), espera=0)
        with self.assertLogs("services.respaldo_service", "ERROR"):
            servicio.programar()
            time.sleep(0.2)

    def test_no_se_restaura_sobre_una_base_con_datos(self):
        with self.assertRaises(ValueError):
            restaurar(Cursor(cuenta=3), {})


if __name__ == "__main__":
    unittest.main()
