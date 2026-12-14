import unittest

from app import create_app
from config import Settings
from services.auth_service import AuthService
from tests.fakes import FakeAuditoria, FakeDb, FakeDispositivos, FakeUsuarios
from utils.autenticacion import rol_requerido
from utils.excepciones import ServicioNoDisponible
from utils.seguridad import hash_clave

CLAVE_ADMIN = "clave-admin-123"
PIN = "123456"
SETTINGS = Settings(database_url="postgresql://prueba", cors_origins=("https://panel.ejemplo",), port=5000)


class Rutas(unittest.TestCase):
    def setUp(self):
        usuarios = FakeUsuarios()
        usuarios.crear("admin", "Administrador", "admin", hash_clave(CLAVE_ADMIN))
        usuarios.crear("vendedor1", "Vendedor", "vendedor", hash_clave(PIN))
        self.servicio = AuthService(usuarios, FakeDispositivos(), FakeAuditoria())
        self.db = FakeDb(disponible=True)
        self.app = create_app(SETTINGS, db=self.db, servicios={"auth_service": self.servicio})
        self.app.config["TESTING"] = True
        self.cliente = self.app.test_client()

    def login(self, usuario, clave):
        return self.cliente.post("/api/sesion", json={"usuario": usuario, "clave": clave, "dispositivo": "Tel"})

    def test_salud(self):
        r = self.cliente.get("/api/salud")
        self.assertEqual(r.get_json(), {"estado": "ok", "base_datos": "disponible"})
        self.db._disponible = False
        self.assertEqual(self.cliente.get("/api/salud").get_json()["base_datos"], "no_disponible")

    def test_login_ok_sin_cookies_y_sin_cache(self):
        r = self.login("admin", CLAVE_ADMIN)
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.get_json()["rol"], "admin")
        self.assertIsNone(r.headers.get("Set-Cookie"))
        self.assertEqual(r.headers["Cache-Control"], "no-store")

    def test_login_malo_responde_json_generico(self):
        r = self.login("admin", "mala")
        self.assertEqual((r.status_code, r.get_json()["error"]), (401, "no_autenticado"))

    def test_faltan_campos_400(self):
        self.assertEqual(self.cliente.post("/api/sesion", json={"usuario": "admin"}).status_code, 400)
        self.assertEqual(self.cliente.post("/api/sesion", data="texto").status_code, 400)
        self.assertEqual(self.login("Admin!", "x").status_code, 400)

    def test_limite_de_inicios_por_minuto(self):
        codigos = [self.login("nadie", "x" * 12).status_code for _ in range(11)]
        self.assertEqual(codigos[-1], 429)
        self.assertIn("Retry-After", self.login("nadie", "x" * 12).headers)

    def test_logout_con_token(self):
        token = self.login("vendedor1", PIN).get_json()["token"]
        cabecera = {"Authorization": f"Bearer {token}"}
        self.assertEqual(self.cliente.delete("/api/sesion").status_code, 401)
        self.assertEqual(self.cliente.delete("/api/sesion", headers=cabecera).status_code, 200)
        r = self.cliente.delete("/api/sesion", headers=cabecera)
        self.assertEqual((r.status_code, r.get_json()["error"]), (401, "no_autenticado"))

    def test_rol_requerido_separa_admin_y_vendedor(self):
        @self.app.get("/api/prueba-admin")
        @rol_requerido("admin")
        def solo_admin():
            return {"ok": True}

        v = {"Authorization": "Bearer " + self.login("vendedor1", PIN).get_json()["token"]}
        a = {"Authorization": "Bearer " + self.login("admin", CLAVE_ADMIN).get_json()["token"]}
        self.assertEqual(self.cliente.get("/api/prueba-admin", headers=v).status_code, 403)
        self.assertEqual(self.cliente.get("/api/prueba-admin", headers=a).status_code, 200)

    def test_base_caida_responde_503_con_reintento(self):
        @self.app.get("/api/prueba-caida")
        def caida():
            raise ServicioNoDisponible(reintentar_en=5)

        r = self.cliente.get("/api/prueba-caida")
        self.assertEqual((r.status_code, r.headers["Retry-After"]), (503, "5"))
        self.assertEqual(r.get_json()["error"], "servicio_no_disponible")

    def test_error_inesperado_no_filtra_detalles(self):
        app = create_app(SETTINGS, db=self.db, servicios={"auth_service": self.servicio})
        app.config["PROPAGATE_EXCEPTIONS"] = False

        @app.get("/api/falla")
        def falla():
            raise RuntimeError("secreto-interno")

        with self.assertLogs("utils.manejador_errores", "ERROR"):
            r = app.test_client().get("/api/falla")
        self.assertEqual((r.status_code, r.get_json()), (500, {"error": "error_interno", "mensaje": "Error interno"}))
        self.assertNotIn("secreto", r.get_data(as_text=True))

    def test_404_y_405_en_json(self):
        self.assertEqual(self.cliente.get("/no-existe").get_json()["error"], "no_encontrado")
        self.assertEqual(self.cliente.post("/api/salud").status_code, 405)

    def test_cors_solo_para_origenes_permitidos(self):
        bueno = self.cliente.get("/api/salud", headers={"Origin": "https://panel.ejemplo"})
        malo = self.cliente.get("/api/salud", headers={"Origin": "https://otro.ejemplo"})
        self.assertEqual(bueno.headers.get("Access-Control-Allow-Origin"), "https://panel.ejemplo")
        self.assertIsNone(malo.headers.get("Access-Control-Allow-Origin"))


if __name__ == "__main__":
    unittest.main()
