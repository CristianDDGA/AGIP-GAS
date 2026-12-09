import os
import unittest
from unittest import mock

from app import crear_app
from app.config import cargar_configuracion


class Aplicacion(unittest.TestCase):
    def setUp(self):
        self.app = crear_app("pruebas")
        self.cliente = self.app.test_client()

    def test_salud(self):
        r = self.cliente.get("/salud")
        self.assertEqual((r.status_code, r.get_json()), (200, {"estado": "ok"}))

    def test_cabeceras_de_seguridad(self):
        r = self.cliente.get("/salud")
        self.assertEqual(r.headers["X-Content-Type-Options"], "nosniff")
        self.assertEqual(r.headers["X-Frame-Options"], "DENY")
        self.assertIn("max-age", r.headers["Strict-Transport-Security"])

    def test_errores_en_json_sin_detalles(self):
        r = self.cliente.get("/no-existe")
        self.assertEqual((r.status_code, r.get_json()), (404, {"error": "No encontrado"}))
        self.assertEqual(self.cliente.post("/salud").status_code, 405)

    def test_error_interno_no_filtra_informacion(self):
        app = crear_app("pruebas")
        app.config["PROPAGATE_EXCEPTIONS"] = False

        @app.get("/falla")
        def falla():
            raise RuntimeError("dato secreto")

        with self.assertLogs(app.logger, "ERROR"):
            r = app.test_client().get("/falla")
        self.assertEqual(r.status_code, 500)
        self.assertNotIn("secreto", r.get_data(as_text=True))


class Configuracion(unittest.TestCase):
    def test_produccion_exige_secretos(self):
        with mock.patch.dict(os.environ, {}, clear=True):
            with self.assertRaises(RuntimeError):
                cargar_configuracion("produccion")
            with self.assertRaises(RuntimeError):  # sin indicar entorno, es producción
                cargar_configuracion()

    def test_produccion_con_secretos(self):
        with mock.patch.dict(os.environ, {"SECRET_KEY": "x" * 32, "DATABASE_URL": "postgresql://ejemplo"}):
            c = cargar_configuracion("produccion")
        self.assertFalse(c.DEBUG)
        self.assertTrue(c.SESSION_COOKIE_SECURE)

    def test_entorno_desconocido(self):
        with self.assertRaises(ValueError):
            cargar_configuracion("otro")


if __name__ == "__main__":
    unittest.main()
