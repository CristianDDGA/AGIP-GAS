"""Rutas del administrador: historial de precios, renombrar vendedor y fotos de comprobantes."""
import unittest
import uuid
from unittest import mock

from app import create_app
from config import Settings
from services.auth_service import AuthService
from services.vendedor_service import VendedorService
from tests.fakes import FakeAuditoria, FakeDb, FakeDispositivos, FakeUsuarios
from utils.seguridad import hash_clave

CLAVE_ADMIN = "clave-admin-123"
PIN = "123456"
SETTINGS = Settings(database_url="postgresql://prueba", cors_origins=("https://panel.ejemplo",), port=5000)


class PreciosFalsos:
    def historial(self, limite=50):
        return [
            {"precio_centavos": 165, "vigente_desde": "2026-12-01T00:00:00-05:00"},
            {"precio_centavos": 160, "vigente_desde": "2026-11-01T00:00:00-05:00"},
        ]


class ComprobantesFalsos:
    def __init__(self, foto):
        self.foto = foto

    def listar(self, desde, hasta):
        return [{"venta_id": "x", "fecha_venta": desde, "vendedor_id": 2, "cedula": "1712345678",
                 "total_centavos": 165, "estado": "pendiente", "drive_id": None,
                 "tiene_foto": True, "anulada": False}]

    def imagen(self, venta_id):
        return self.foto


class AdminExtra(unittest.TestCase):
    def setUp(self):
        self.usuarios = FakeUsuarios()
        self.usuarios.crear("admin", "Administrador", "admin", hash_clave(CLAVE_ADMIN))
        self.usuarios.crear("vendedor1", "Vendedor", "vendedor", hash_clave(PIN))
        self.auditoria = FakeAuditoria()
        self.servicio_auth = AuthService(self.usuarios, FakeDispositivos(), self.auditoria)
        self.vendedores = VendedorService(self.usuarios, FakeDispositivos(), self.auditoria)
        self.foto = b"\xff\xd8\xff\xe0prueba"
        self.app = create_app(
            SETTINGS,
            db=FakeDb(disponible=True),
            servicios={
                "auth_service": self.servicio_auth,
                "precio_service": PreciosFalsos(),
                "comprobante_service": ComprobantesFalsos(self.foto),
                "vendedor_service": self.vendedores,
            },
        )
        self.app.config["TESTING"] = True
        self.cliente = self.app.test_client()

    def cabecera(self, usuario, clave):
        r = self.cliente.post("/api/sesion", json={"usuario": usuario, "clave": clave, "dispositivo": "Panel"})
        return {"Authorization": "Bearer " + r.get_json()["token"]}

    def test_historial_de_precios_solo_admin(self):
        self.assertEqual(self.cliente.get("/api/precio/historial").status_code, 401)
        self.assertEqual(self.cliente.get("/api/precio/historial", headers=self.cabecera("vendedor1", PIN)).status_code, 403)
        r = self.cliente.get("/api/precio/historial", headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.get_json()["historial"][0]["precio_centavos"], 165)

    def test_listar_comprobantes_solo_admin(self):
        self.assertEqual(self.cliente.get("/api/comprobantes", headers=self.cabecera("vendedor1", PIN)).status_code, 403)
        r = self.cliente.get("/api/comprobantes?desde=2026-12-01&hasta=2026-12-14",
                             headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.get_json()["comprobantes"][0]["estado"], "pendiente")

    def test_listar_comprobantes_rechaza_rango_invalido(self):
        r = self.cliente.get("/api/comprobantes?desde=2026-12-14&hasta=2026-12-01",
                             headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 400)

    def test_ver_foto_mientras_esta_en_la_base(self):
        venta = str(uuid.uuid4())
        r = self.cliente.get(f"/api/comprobantes/{venta}/imagen", headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.mimetype, "image/jpeg")
        self.assertEqual(r.data, self.foto)

    def test_foto_ya_copiada_a_drive_responde_404(self):
        self.app.extensions["comprobante_service"] = ComprobantesFalsos(None)
        venta = str(uuid.uuid4())
        r = self.cliente.get(f"/api/comprobantes/{venta}/imagen", headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 404)
        self.assertEqual(r.get_json()["error"], "no_encontrado")

    def test_renombrar_vendedor(self):
        r = self.cliente.put("/api/vendedores/2", json={"nombre": "María Gómez"},
                             headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.get_json()["nombre"], "María Gómez")
        self.assertEqual(self.usuarios.buscar_por_id(2).nombre, "María Gómez")
        self.assertIn((1, "vendedor.renombrado", "id=2"), self.auditoria.registros)

    def test_renombrar_rechaza_nombre_con_emoji(self):
        r = self.cliente.put("/api/vendedores/2", json={"nombre": "Ana 😊"},
                             headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 400)
        self.assertEqual(self.usuarios.buscar_por_id(2).nombre, "Vendedor")

    def test_renombrar_solo_admin_y_solo_vendedores(self):
        self.assertEqual(self.cliente.put("/api/vendedores/2", json={"nombre": "Ana"},
                                          headers=self.cabecera("vendedor1", PIN)).status_code, 403)
        self.assertEqual(self.cliente.put("/api/vendedores/1", json={"nombre": "Ana"},
                                          headers=self.cabecera("admin", CLAVE_ADMIN)).status_code, 404)


class CambiarPin(unittest.TestCase):
    """El administrador pone un PIN nuevo cuando un vendedor lo olvida."""

    setUp = AdminExtra.setUp
    cabecera = AdminExtra.cabecera

    def entrar(self, clave):
        return self.cliente.post("/api/sesion", json={"usuario": "vendedor1", "clave": clave, "dispositivo": "Telefono"})

    def test_el_pin_nuevo_funciona_y_el_viejo_ya_no(self):
        r = self.cliente.post("/api/vendedores/2/pin", json={"pin": "654321"},
                              headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(self.entrar("654321").status_code, 200)
        self.assertEqual(self.entrar(PIN).status_code, 401)

    def test_queda_en_auditoria_sin_guardar_el_pin(self):
        self.cliente.post("/api/vendedores/2/pin", json={"pin": "654321"},
                          headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertIn((1, "vendedor.pin", "id=2"), self.auditoria.registros)
        self.assertFalse(any("654321" in str(r) for r in self.auditoria.registros))

    def test_limpia_el_bloqueo_por_intentos_fallidos(self):
        self.usuarios.registrar_fallo(2, bloqueo_hasta=None)
        self.cliente.post("/api/vendedores/2/pin", json={"pin": "654321"},
                          headers=self.cabecera("admin", CLAVE_ADMIN))
        vendedor = self.usuarios.buscar_por_id(2)
        self.assertEqual((vendedor.intentos_fallidos, vendedor.bloqueado_hasta), (0, None))

    def test_rechaza_un_pin_que_no_tiene_seis_digitos(self):
        for pin in ("12345", "1234567", "abcdef", "12 456"):
            r = self.cliente.post("/api/vendedores/2/pin", json={"pin": pin},
                                  headers=self.cabecera("admin", CLAVE_ADMIN))
            self.assertEqual(r.status_code, 400, pin)
        self.assertEqual(self.entrar(PIN).status_code, 200, "el PIN anterior sigue valiendo")

    def test_solo_el_admin_y_solo_para_vendedores(self):
        self.assertEqual(self.cliente.post("/api/vendedores/2/pin", json={"pin": "654321"},
                                           headers=self.cabecera("vendedor1", PIN)).status_code, 403)
        self.assertEqual(self.cliente.post("/api/vendedores/1/pin", json={"pin": "654321"},
                                           headers=self.cabecera("admin", CLAVE_ADMIN)).status_code, 404)
        self.assertEqual(self.cliente.post("/api/vendedores/2/pin", json={"pin": "654321"}).status_code, 401)


class PdfVendedor(unittest.TestCase):
    """El vendedor imprime solo sus hojas; el administrador, todas."""

    setUp = AdminExtra.setUp
    cabecera = AdminExtra.cabecera

    def test_vendedor_pide_solo_sus_hojas(self):
        with mock.patch("services.reporte_service.ReporteService.hojas", return_value=[]) as hojas, \
                mock.patch("routes.reportes_routes.generar_pdf", return_value=b"%PDF-1.4"):
            r = self.cliente.get("/api/reportes/hojas.pdf?desde=2026-12-01&hasta=2026-12-14",
                                 headers=self.cabecera("vendedor1", PIN))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.mimetype, "application/pdf")
        self.assertEqual(hojas.call_args.args[2], 2)  # id del vendedor1

    def test_admin_pide_todas_las_hojas(self):
        with mock.patch("services.reporte_service.ReporteService.hojas", return_value=[]) as hojas, \
                mock.patch("routes.reportes_routes.generar_pdf", return_value=b"%PDF-1.4"):
            r = self.cliente.get("/api/reportes/hojas.pdf?desde=2026-12-01&hasta=2026-12-14",
                                 headers=self.cabecera("admin", CLAVE_ADMIN))
        self.assertEqual(r.status_code, 200)
        self.assertIsNone(hojas.call_args.args[2])


if __name__ == "__main__":
    unittest.main()
