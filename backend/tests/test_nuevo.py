"""Vendedores, comprobantes, reportes y validaciones nuevas."""
import hashlib
import unittest
from datetime import datetime, timezone

from models.usuario import Usuario
from services.auditoria_service import AuditoriaService
from services.venta_service import VentaService
from services.vendedor_service import VendedorService
from tests.fakes import BaseDatosFalsa, FakeAuditoria, FakeDispositivos, FakeUsuarios
from utils.excepciones import ErrorNegocio
from utils.seguridad import hash_clave
from utils.validaciones import nombre_persona, pin_valido
from routes.reportes_routes import COLUMNAS, _seguro, fila_csv

AHORA = datetime(2026, 12, 13, tzinfo=timezone.utc)
ADMIN = Usuario(1, "admin", "Administrador", "admin", "h", True, 0, None)
VENDEDOR = Usuario(7, "vendedor1", "Vendedor", "vendedor", "h", True, 0, None)
ID = "0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
JPEG = b"\xff\xd8\xff" + b"datos de prueba" * 10


class Vendedores(unittest.TestCase):
    def setUp(self):
        self.usuarios, self.dispositivos, self.auditoria = FakeUsuarios(), FakeDispositivos(), FakeAuditoria()
        self.usuarios.crear("admin", "Administrador", "admin", hash_clave("clave-admin-123"))
        self.servicio = VendedorService(self.usuarios, self.dispositivos, self.auditoria, ahora=lambda: AHORA)

    def test_crear_vendedor_con_pin_de_seis_digitos(self):
        v = self.servicio.crear(ADMIN, {"usuario": "ana_1", "nombre": "Ana Pérez", "pin": "123456"})
        self.assertEqual(v.rol, "vendedor")
        self.assertNotEqual(v.clave_hash, "123456")

    def test_rechaza_pin_nombre_y_usuario_repetido(self):
        for datos in ({"usuario": "ana_1", "nombre": "Ana", "pin": "12345"},
                      {"usuario": "ana_1", "nombre": "Ana123", "pin": "123456"},
                      {"usuario": "ana_1", "nombre": "Ana", "pin": "12345a"}):
            with self.assertRaises(ErrorNegocio):
                self.servicio.crear(ADMIN, datos)
        self.servicio.crear(ADMIN, {"usuario": "ana_1", "nombre": "Ana Pérez", "pin": "123456"})
        with self.assertRaises(ErrorNegocio) as ctx:
            self.servicio.crear(ADMIN, {"usuario": "ana_1", "nombre": "Ana Pérez", "pin": "123456"})
        self.assertEqual(ctx.exception.estado, 409)

    def test_desactivar_corta_los_telefonos(self):
        v = self.servicio.crear(ADMIN, {"usuario": "ana_1", "nombre": "Ana Pérez", "pin": "123456"})
        self.dispositivos.crear(v.id, "Tel", "x" * 64, None)
        self.servicio.cambiar_estado(ADMIN, v.id, False)
        self.assertTrue(all(d.revocado_en for d in self.dispositivos.filas))
        self.assertFalse(self.usuarios.buscar_por_id(v.id).activo)

    def test_no_se_gestiona_al_administrador_como_vendedor(self):
        with self.assertRaises(ErrorNegocio) as ctx:
            self.servicio.cambiar_estado(ADMIN, 1, False)
        self.assertEqual(ctx.exception.estado, 404)

    def test_listar_solo_vendedores(self):
        self.servicio.crear(ADMIN, {"usuario": "ana_1", "nombre": "Ana Pérez", "pin": "123456"})
        self.assertEqual([u.usuario for u in self.servicio.listar()], ["ana_1"])


class Comprobantes(unittest.TestCase):
    def _servicio(self, fila):
        return VentaService(BaseDatosFalsa([fila]), None, None, AuditoriaService(BaseDatosFalsa()))

    def test_foto_correcta_queda_guardada(self):
        huella = hashlib.sha256(JPEG).hexdigest()
        fila = {"vendedor_id": 7, "forma_pago": "Transferencia", "sha256": huella, "estado": "pendiente"}
        self.assertEqual(self._servicio(fila).guardar_foto(VENDEDOR, ID, JPEG), "guardada")

    def test_rechaza_archivo_que_no_es_jpeg(self):
        with self.assertRaises(ErrorNegocio):
            self._servicio(None).guardar_foto(VENDEDOR, ID, b"%PDF-1.4 no es foto")

    def test_rechaza_foto_distinta_a_la_registrada(self):
        fila = {"vendedor_id": 7, "forma_pago": "Transferencia", "sha256": "0" * 64, "estado": "pendiente"}
        with self.assertRaises(ErrorNegocio) as ctx:
            self._servicio(fila).guardar_foto(VENDEDOR, ID, JPEG)
        self.assertEqual(ctx.exception.estado, 400)

    def test_rechaza_foto_mayor_a_dos_megas(self):
        with self.assertRaises(ErrorNegocio) as ctx:
            self._servicio(None).guardar_foto(VENDEDOR, ID, b"\xff\xd8\xff" + b"0" * (2 * 1024 * 1024))
        self.assertEqual(ctx.exception.estado, 413)

    def test_otro_vendedor_no_ve_la_venta(self):
        huella = hashlib.sha256(JPEG).hexdigest()
        fila = {"vendedor_id": 7, "forma_pago": "Transferencia", "sha256": huella, "estado": "pendiente"}
        otro = Usuario(9, "otro", "Otro", "vendedor", "h", True, 0, None)
        with self.assertRaises(ErrorNegocio) as ctx:
            self._servicio(fila).guardar_foto(otro, ID, JPEG)
        self.assertEqual(ctx.exception.estado, 404)


class ValidacionesNuevas(unittest.TestCase):
    def test_nombre_de_persona(self):
        self.assertEqual(nombre_persona({"nombre": "María Ñúñez"}), "María Ñúñez")
        for malo in ("Juan123", "<script>", "A", "x" * 61):
            with self.assertRaises(ErrorNegocio):
                nombre_persona({"nombre": malo})

    def test_pin(self):
        self.assertEqual(pin_valido({"pin": "123456"}), "123456")
        for malo in ("12345", "1234567", "12a456", 123456):
            with self.assertRaises(ErrorNegocio):
                pin_valido({"pin": malo})


class Reportes(unittest.TestCase):
    def test_celdas_que_empiezan_con_formula_se_neutralizan(self):
        self.assertEqual(_seguro("=HYPERLINK(x)"), "'=HYPERLINK(x)")
        self.assertEqual(_seguro("+1"), "'+1")
        self.assertEqual(_seguro("Efectivo"), "Efectivo")
        self.assertEqual(_seguro(None), "")

    def test_fila_csv_tiene_todas_las_columnas(self):
        venta = {"fecha_venta": "2026-12-13", "hoja": 3, "fila": 2, "cedula": "1712340007", "vendedor_id": 7,
                 "cantidad": 2, "precio_centavos": 165, "total_centavos": 330, "forma_pago": "Efectivo",
                 "anulada": False, "requiere_revision": True}
        fila = fila_csv(venta)
        self.assertEqual(len(fila), len(COLUMNAS))
        self.assertEqual(fila[0], "2026-12-13")
        self.assertEqual(fila[-2:], ["no", "sí"])


if __name__ == "__main__":
    unittest.main()


class AnulacionesLote(unittest.TestCase):
    ID_2 = "22222222-2222-4222-8222-222222222222"

    def test_varias_anulaciones_cada_una_con_su_resultado(self):
        from services.venta_service import VentaService
        from tests.fakes import BaseDatosFalsa
        base = {"registro_id": 1, "vendedor_id": 7}
        # 1.ª: base + venta anulada ahora; 2.ª: otra venta de otro vendedor (404)
        registro = {"id": 1, "hoja": 1, "fecha": "2026-12-16", "fila": 2, "vendedor_id": 7}
        filas = [base, registro, {"cantidad": 2}, {"tanques": 1}, {"registro_id": 2, "vendedor_id": 9}]
        servicio = VentaService(BaseDatosFalsa(filas), None, None, FakeAuditoria())
        resultados = servicio.anular_lote(VENDEDOR, [ID, self.ID_2])
        self.assertEqual(resultados[0]["estado"], "anulada")
        self.assertEqual(resultados[1]["estado"], "rechazada")
        self.assertEqual(resultados[1]["codigo"], "no_encontrado")
