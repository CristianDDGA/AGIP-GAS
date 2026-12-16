"""Hojas de registro en PDF sobre la plantilla oficial."""
import io
import unittest
from datetime import date

from pypdf import PdfReader

from services.reporte_service import agrupar_hojas
from utils.hoja_pdf import RUTA_PLANTILLA, FilaHoja, HojaImpresa, generar_pdf

FILA = {"fecha": date(2026, 12, 13), "vendedor_id": 7, "vendedor": "Ana", "hoja": 3}


class Agrupacion(unittest.TestCase):
    def test_filas_de_la_misma_hoja_van_juntas(self):
        filas = [
            {**FILA, "fila": 1, "cedula": "1712340007", "tanques": 2, "total_centavos": 330},
            {**FILA, "fila": 2, "cedula": "1550007999", "tanques": 1, "total_centavos": 165},
            {**FILA, "hoja": 4, "fila": 1, "cedula": "1500124100", "tanques": 1, "total_centavos": 165},
        ]
        hojas = agrupar_hojas(filas)
        self.assertEqual([(h.numero, len(h.filas)) for h in hojas], [(3, 2), (4, 1)])

    def test_ventas_anuladas_no_van_en_la_hoja(self):
        filas = [
            {**FILA, "fila": 1, "cedula": "1712340007", "tanques": 0, "total_centavos": 0},
            {**FILA, "fila": 2, "cedula": "1550007999", "tanques": 1, "total_centavos": 165},
        ]
        hojas = agrupar_hojas(filas)
        self.assertEqual([(f.nro, f.cedula) for f in hojas[0].filas], [(2, "1550007999")],
                         msg="la fila se conserva tal cual está en la base: no se renumera")

    def test_hoja_sin_ventas_vigentes_no_se_imprime(self):
        self.assertEqual(agrupar_hojas([{**FILA, "fila": 1, "cedula": "1712340007", "tanques": 0,
                                         "total_centavos": 0}]), [])


class Pdf(unittest.TestCase):
    def test_plantilla_oficial_existe(self):
        self.assertTrue(RUTA_PLANTILLA.exists())

    def test_una_pagina_por_hoja_con_formato_pdf(self):
        hojas = [
            HojaImpresa(date(2026, 12, 13), "Ana", 3, [FilaHoja(1, "1712340007", 2, 330)]),
            HojaImpresa(date(2026, 12, 13), "Ana", 4, [FilaHoja(1, "1550007999", 1, 165, False)]),
        ]
        pdf = generar_pdf(hojas)
        self.assertTrue(pdf.startswith(b"%PDF-"))
        self.assertEqual(len(PdfReader(io.BytesIO(pdf)).pages), 2)

    def test_sin_datos_sale_la_plantilla_vacia(self):
        pdf = generar_pdf([])
        self.assertEqual(len(PdfReader(io.BytesIO(pdf)).pages), 1)

    def test_texto_de_la_cedula_aparece_en_la_pagina(self):
        pdf = generar_pdf([HojaImpresa(date(2026, 12, 13), "Ana", 3, [FilaHoja(1, "1712340007", 2, 330)])])
        texto = PdfReader(io.BytesIO(pdf)).pages[0].extract_text()
        self.assertIn("1712340007", texto)
        self.assertIn("Distribuidor de GLP", texto)  # la plantilla oficial sigue ahí


if __name__ == "__main__":
    unittest.main()
