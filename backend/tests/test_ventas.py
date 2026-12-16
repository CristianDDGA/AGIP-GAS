"""Reglas de ventas con una base falsa: cada prueba entrega las filas que la base devolvería."""
import unittest
from datetime import date

from psycopg.errors import UniqueViolation

from models.usuario import Usuario
from services.venta_service import VentaService, validar_venta
from tests.fakes import BaseDatosFalsa
from utils.excepciones import ValidationError
from utils.reloj import hoy_ecuador

CEDULA = "1712340007"  # cédula con dígito verificador correcto
ID = "0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
ID2 = "11111111-2222-4333-8444-555555555555"
HOY = hoy_ecuador().isoformat()
VENDEDOR = Usuario(7, "vendedor1", "Vendedor", "vendedor", "h", True, 0, None)
ADMIN = Usuario(1, "admin", "Administrador", "admin", "h", True, 0, None)
OTRO = Usuario(8, "vendedor2", "Otro", "vendedor", "h", True, 0, None)


def venta(**cambios):
    datos = {"id": ID, "cedula": CEDULA, "cantidad": 1, "forma_pago": "Efectivo", "precio_centavos": 165,
             "fecha": HOY, "hoja": 1, "fila": 1}
    datos.update(cambios)
    return datos


class PrecioFalso:
    """Lee el precio de la primera fila que la base devolvería (igual que PrecioService)."""

    def vigente_en(self, cur, fecha):
        fila = cur.fetchone()
        return fila["precio_centavos"] if fila else None


class Anuladora:
    def registrar(self, *args):
        pass


class Validacion(unittest.TestCase):
    def test_venta_valida_pasa(self):
        self.assertEqual(validar_venta(venta())["cantidad"], 1)

    def test_rechaza_cedula_falsa_y_cantidad_fuera_de_rango(self):
        for malo in (venta(cedula="1234567890"), venta(cantidad=5), venta(cantidad=0), venta(cantidad=True)):
            with self.assertRaises(Exception):
                validar_venta(malo)

    def test_rechaza_fechas_mal_escritas_y_futuras(self):
        for malo in ("01/12/2026", "2026-02-30", "2999-01-01"):
            with self.assertRaises(Exception):
                validar_venta(venta(fecha=malo))

    def test_transferencia_exige_sha256_del_comprobante(self):
        with self.assertRaises(Exception):
            validar_venta(venta(forma_pago="Transferencia"))
        limpia = validar_venta(venta(forma_pago="Transferencia", sha256="a" * 64))
        self.assertEqual(limpia["sha256"], "a" * 64)

    def test_id_debe_ser_uuid(self):
        with self.assertRaises(Exception):
            validar_venta(venta(id="no-es-uuid"))


class Registro(unittest.TestCase):
    def test_venta_nueva_se_guarda_en_una_transaccion(self):
        # precio vigente, registro del día (sumado), venta insertada
        db = BaseDatosFalsa([{"precio_centavos": 165}, {"id": 1}, {"id": ID}])
        resultado = VentaService(db, PrecioFalso(), None, Anuladora()).registrar_lote(VENDEDOR, 3, [venta()])
        self.assertEqual(resultado, [{"id": ID, "estado": "aceptada"}])
        sql_registro = next(s for s, _ in db.cursor.consultas if "registros_diarios" in s)
        self.assertIn("ON CONFLICT (cedula, fecha) DO UPDATE", sql_registro)
        self.assertIn("WHERE registros_diarios.tanques + EXCLUDED.tanques <= %s", sql_registro)

    def test_cuarto_tanque_del_dia_pasa_y_quinto_se_rechaza(self):
        # el UPDATE condicional no devuelve fila cuando ya hay 4
        db = BaseDatosFalsa([{"precio_centavos": 165}, None])
        resultado = VentaService(db, PrecioFalso(), None, Anuladora()).registrar_lote(VENDEDOR, 3, [venta()])
        self.assertEqual(resultado[0]["estado"], "rechazada")
        self.assertEqual(resultado[0]["codigo"], "conflicto")
        self.assertIn("4 tanques", resultado[0]["mensaje"])

    def test_reenvio_de_la_misma_venta_no_duplica(self):
        db = BaseDatosFalsa([{"precio_centavos": 165}, {"id": 1}, None])  # el INSERT no inserta: ya existía
        resultado = VentaService(db, PrecioFalso(), None, Anuladora()).registrar_lote(VENDEDOR, 3, [venta()])
        self.assertEqual(resultado, [{"id": ID, "estado": "duplicada"}])

    def test_fila_ocupada_por_otra_cedula_es_conflicto(self):
        class CursorConChoque:
            consultas = []

            def execute(self, sql, params=()):
                if "INSERT INTO registros_diarios" in sql:
                    raise UniqueViolation("fila ocupada")

            def fetchone(self):
                return {"precio_centavos": 165}

        class BaseConChoque:
            from contextlib import contextmanager

            @contextmanager
            def transaccion(self):
                yield CursorConChoque()

        resultado = VentaService(BaseConChoque(), PrecioFalso(), None, Anuladora()).registrar_lote(
            VENDEDOR, 3, [venta()])
        self.assertEqual(resultado[0]["codigo"], "conflicto")
        self.assertIn("ya está ocupada", resultado[0]["mensaje"])

    def test_precio_distinto_al_historial_marca_revision(self):
        db = BaseDatosFalsa([{"precio_centavos": 170}, {"id": 1}, {"id": ID}])
        VentaService(db, PrecioFalso(), None, Anuladora()).registrar_lote(VENDEDOR, 3, [venta(precio_centavos=165)])
        params_venta = next(p for s, p in db.cursor.consultas if "INSERT INTO ventas" in s)
        self.assertTrue(params_venta[-1])  # requiere_revision

    def test_lote_una_rechazada_no_impide_las_demas(self):
        db = BaseDatosFalsa([
            {"precio_centavos": 165}, None,              # la primera: sin cupo
            {"precio_centavos": 165}, {"id": 2}, {"id": ID2},  # la segunda: aceptada
        ])
        resultado = VentaService(db, PrecioFalso(), None, Anuladora()).registrar_lote(
            VENDEDOR, 3, [venta(), venta(id=ID2)])
        self.assertEqual([r["estado"] for r in resultado], ["rechazada", "aceptada"])

    def test_lote_demasiado_grande_se_rechaza_entero(self):
        servicio = VentaService(BaseDatosFalsa([]), PrecioFalso(), None, Anuladora())
        with self.assertRaises(ValidationError):
            servicio.registrar_lote(VENDEDOR, 3, [venta()] * 51)


class Anulacion(unittest.TestCase):
    BASE = {"registro_id": 1, "vendedor_id": 7}
    # la línea del día: estaba en la fila 2 de la hoja 1
    REGISTRO = {"id": 1, "hoja": 1, "fecha": "2026-12-16", "fila": 2, "vendedor_id": 7}

    def _anular(self, usuario, filas):
        anulador = VentaService(BaseDatosFalsa(filas), None, None, Anuladora())
        return anulador.anular(usuario, ID)

    def test_al_quedar_vacia_la_linea_salen_de_la_hoja_y_las_siguientes_suben(self):
        cursor_filas = [self.BASE, self.REGISTRO, {"cantidad": 1}, {"tanques": 0},
                        {"id": 5, "fila": 3}, {"id": 6, "fila": 4}]
        anulador = VentaService(BaseDatosFalsa(cursor_filas), None, None, Anuladora())
        self.assertEqual(anulador.anular(VENDEDOR, ID), "anulada")
        consultas = anulador._db.cursor.consultas
        self.assertTrue(any("SET fila_original = fila, fila = NULL" in sql for sql, _ in consultas))
        subidas = [params for sql, params in consultas if "SET fila = fila - 1" in sql]
        self.assertEqual(subidas, [(5,), (6,)], msg="de la fila más baja a la más alta")

    def test_si_quedan_tanques_la_linea_se_queda_en_la_hoja(self):
        cursor_filas = [self.BASE, self.REGISTRO, {"cantidad": 1}, {"tanques": 1}]
        anulador = VentaService(BaseDatosFalsa(cursor_filas), None, None, Anuladora())
        self.assertEqual(anulador.anular(VENDEDOR, ID), "anulada")
        consultas = anulador._db.cursor.consultas
        self.assertFalse(any("fila = NULL" in sql for sql, _ in consultas))

    def test_vendedor_anula_su_venta(self):
        self.assertEqual(self._anular(VENDEDOR, [self.BASE, self.REGISTRO, {"cantidad": 2}, {"tanques": 0}]),
                         "anulada")

    def test_no_se_anula_dos_veces(self):
        # el UPDATE condicional no devuelve fila: la venta ya estaba anulada
        self.assertEqual(self._anular(VENDEDOR, [self.BASE, self.REGISTRO, None]), "ya_anulada")

    def test_otro_vendedor_recibe_no_encontrado(self):
        with self.assertRaises(Exception) as ctx:
            self._anular(OTRO, [self.BASE, self.REGISTRO])
        self.assertEqual(ctx.exception.estado, 404)

    def test_venta_inexistente_no_encontrada(self):
        with self.assertRaises(Exception) as ctx:
            self._anular(VENDEDOR, [None])
        self.assertEqual(ctx.exception.estado, 404)

    def test_administrador_puede_anular_cualquiera(self):
        self.assertEqual(self._anular(ADMIN, [self.BASE, self.REGISTRO, {"cantidad": 2}, {"tanques": 0}]),
                         "anulada")


if __name__ == "__main__":
    unittest.main()
