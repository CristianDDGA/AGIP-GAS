"""El Excel de las hojas tiene el formato de la plantilla oficial."""
import io
import unittest
from datetime import date

from openpyxl import load_workbook

from utils.hoja_excel import generar_excel
from utils.hoja_pdf import FilaHoja, HojaImpresa


def abrir(hojas):
    return load_workbook(io.BytesIO(generar_excel(hojas)))


def hoja(vendedor="Ana", numero=1):
    return HojaImpresa(date(2026, 12, 19), vendedor, numero,
                       [FilaHoja(1, "0550007999", 3, 495), FilaHoja(2, "1500124100", 1, 165)])


class HojaExcel(unittest.TestCase):
    def test_encabezado_columnas_y_datos_en_su_fila(self):
        ws = abrir([hoja()]).worksheets[0]
        self.assertEqual(ws["A1"].value, 'Distribuidor de GLP "Comercial Dieguito"')
        self.assertEqual(ws["A4"].value, "lugar y Fecha: 19/12/2026")
        self.assertEqual(ws["E4"].value, "Distribución:")
        self.assertEqual([ws.cell(6, c).value for c in (1, 2, 3, 4, 5, 8)],
                         ["Nro.", "Nombres y Apellidos", "Nro. Cédula", "Dirección", "Cantidad", "Firma"])
        self.assertEqual([ws.cell(7, c).value for c in range(1, 8)], [1, None, "0550007999", None, 3, 1.65, 4.95])
        self.assertEqual(ws["C7"].number_format, "@")  # no pierde el cero inicial
        self.assertEqual(ws["C8"].value, "1500124100")
        self.assertEqual((ws["A26"].value, ws["C26"].value), (20, None))

    def test_totales_con_formulas_logo_y_una_pagina_horizontal(self):
        ws = abrir([hoja()]).worksheets[0]
        self.assertEqual((ws["E27"].value, ws["G27"].value), ("=SUM(E7:E26)", "=SUM(G7:G26)"))
        self.assertIn("TOTAL:", ws["E27"].number_format)
        self.assertEqual(len(ws._images), 1)
        self.assertEqual(ws.page_setup.orientation, "landscape")
        self.assertTrue(ws.sheet_properties.pageSetUpPr.fitToPage)

    def test_una_pestana_por_hoja_con_nombres_distintos(self):
        libro = abrir([hoja(), hoja(), hoja("Juan / Pérez [2] con un nombre larguísimo", 2)])
        self.assertEqual(len(libro.sheetnames), 3)
        self.assertEqual(len(set(libro.sheetnames)), 3)
        self.assertTrue(all(len(n) <= 31 for n in libro.sheetnames))

    def test_sin_ventas_entrega_la_hoja_en_blanco(self):
        ws = abrir([]).worksheets[0]
        self.assertEqual(ws["A4"].value, "lugar y Fecha:")
        self.assertIsNone(ws["C7"].value)


if __name__ == "__main__":
    unittest.main()
