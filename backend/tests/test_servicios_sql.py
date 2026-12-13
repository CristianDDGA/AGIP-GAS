"""Comprueba las consultas de cada servicio de tabla con una base falsa (sin Supabase)."""
import unittest
from datetime import datetime, timezone

from models.dispositivo import Dispositivo
from models.usuario import Usuario
from services.auditoria_service import AuditoriaService
from services.dispositivo_service import DispositivoService
from services.usuario_service import UsuarioService
from tests.fakes import BaseDatosFalsa

AHORA = datetime(2026, 12, 11, tzinfo=timezone.utc)
FILA_USUARIO = {"id": 1, "usuario": "admin", "nombre": "Administrador", "rol": "admin", "clave_hash": "h",
                "activo": True, "intentos_fallidos": 0, "bloqueado_hasta": None}
FILA_DISPOSITIVO = {"id": 7, "usuario_id": 1, "nombre": "PC", "token_huella": "x" * 64, "expira_en": None,
                    "revocado_en": None}


class UsuarioServiceSql(unittest.TestCase):
    def test_buscar_por_nombre_usa_parametro_y_devuelve_modelo(self):
        db = BaseDatosFalsa([FILA_USUARIO])
        usuario = UsuarioService(db).buscar_por_nombre("admin")
        sql, params = db.cursor.consultas[0]
        self.assertIn("WHERE usuario = %s", sql)
        self.assertEqual(params, ("admin",))
        self.assertIsInstance(usuario, Usuario)

    def test_buscar_sin_resultado_devuelve_none(self):
        self.assertIsNone(UsuarioService(BaseDatosFalsa([])).buscar_por_id(99))

    def test_registrar_fallo_es_un_solo_update_atomico(self):
        db = BaseDatosFalsa([{"bloqueada": False}])
        bloqueada = UsuarioService(db).registrar_fallo(1, AHORA)
        sql, params = db.cursor.consultas[0]
        self.assertEqual(len(db.cursor.consultas), 1)
        self.assertIn("intentos_fallidos + 1", sql)
        self.assertEqual(params, (5, 5, AHORA, 1, AHORA))
        self.assertFalse(bloqueada)

    def test_quinto_fallo_devuelve_bloqueada(self):
        db = BaseDatosFalsa([{"bloqueada": True}])
        self.assertTrue(UsuarioService(db).registrar_fallo(1, AHORA))


class DispositivoServiceSql(unittest.TestCase):
    def test_crear_guarda_huella_no_token(self):
        db = BaseDatosFalsa([FILA_DISPOSITIVO])
        DispositivoService(db).crear(1, "PC", "x" * 64, None)
        sql, params = db.cursor.consultas[0]
        self.assertIn("INSERT INTO dispositivos", sql)
        self.assertEqual(params, (1, "PC", "x" * 64, None))

    def test_revocar_marca_la_fecha(self):
        db = BaseDatosFalsa()
        DispositivoService(db).revocar(7, AHORA)
        self.assertEqual(db.cursor.consultas[0][1], (AHORA, 7))

    def test_buscar_por_huella_devuelve_modelo(self):
        dispositivo = DispositivoService(BaseDatosFalsa([FILA_DISPOSITIVO])).buscar_por_huella("x" * 64)
        self.assertIsInstance(dispositivo, Dispositivo)


class AuditoriaServiceSql(unittest.TestCase):
    def test_registrar_recorta_el_detalle_a_200(self):
        db = BaseDatosFalsa()
        AuditoriaService(db).registrar(1, "sesion.inicio", "x" * 500)
        params = db.cursor.consultas[0][1]
        self.assertEqual(len(params[2]), 200)


if __name__ == "__main__":
    unittest.main()
