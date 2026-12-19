"""Hojas de registro en Excel, con el mismo formato que la plantilla oficial en PDF.

Una pestaña por hoja: encabezado con el logo de la plantilla, las 20 filas y los totales
(como fórmulas, para que sigan cuadrando si alguien corrige una celda).
"""
from __future__ import annotations

import io
import re
from functools import lru_cache

from openpyxl import Workbook
from openpyxl.drawing.image import Image
from openpyxl.styles import Alignment, Border, Font, Side
from pypdf import PdfReader

from utils.hoja_pdf import FILAS, RUTA_PLANTILLA, HojaImpresa

TITULOS = ('Distribuidor de GLP "Comercial Dieguito"', "VEPAGAS", "Venta Diaria de cilidros GLP")  # como en el PDF
ENCABEZADOS = ("Nro.", "Nombres y Apellidos", "Nro. Cédula", "Dirección", "Cantidad", "Precio\nUnit.",
               "Precio\ntotal", "Firma")
# Anchos proporcionales a las columnas de la plantilla.
ANCHOS = {"A": 5.5, "B": 42, "C": 15.5, "D": 15.5, "E": 11.5, "F": 11.5, "G": 11.5, "H": 14}
FILA_ENCABEZADO = 6
PRIMERA_FILA = FILA_ENCABEZADO + 1
ULTIMA_FILA = PRIMERA_FILA + FILAS - 1
FILA_TOTAL = ULTIMA_FILA + 1

LINEA = Side(style="thin", color="000000")
BORDE = Border(left=LINEA, right=LINEA, top=LINEA, bottom=LINEA)
CENTRO = Alignment(horizontal="center", vertical="center", wrap_text=True)
FUENTE = "Century Gothic"  # la de la plantilla


@lru_cache(maxsize=1)
def _logo() -> bytes:
    return PdfReader(str(RUTA_PLANTILLA)).pages[0].images[0].data


def _nombre_pestana(hoja: HojaImpresa, usados: set[str]) -> str:
    base = re.sub(r"[\[\]:*?/\\']", "", f"{hoja.fecha.strftime('%d-%m')} H{hoja.numero} {hoja.vendedor}")[:28]
    nombre, n = base, 2
    while nombre.lower() in usados:
        nombre, n = f"{base} {n}", n + 1
    usados.add(nombre.lower())
    return nombre


def _encabezado(ws, hoja: HojaImpresa | None) -> None:
    for fila, texto in enumerate(TITULOS, start=1):
        ws.merge_cells(f"A{fila}:H{fila}")
        celda = ws[f"A{fila}"]
        celda.value = texto
        celda.font = Font(name=FUENTE, size=11, bold=fila < 3)
        celda.alignment = CENTRO
    fecha = hoja.fecha.strftime("%d/%m/%Y") if hoja else ""
    ws["A4"] = f"lugar y Fecha: {fecha}".rstrip()
    ws["E4"] = "Distribución:"  # se llena a mano
    for celda in (ws["A4"], ws["E4"]):
        celda.font = Font(name=FUENTE, size=11)
    # Recuadro del encabezado
    for fila in range(1, 5):
        for columna in range(1, 9):
            ws.cell(fila, columna).border = Border(
                left=LINEA if columna == 1 else None, right=LINEA if columna == 8 else None,
                top=LINEA if fila == 1 else None, bottom=LINEA if fila == 4 else None)
    logo = Image(io.BytesIO(_logo()))
    logo.width, logo.height = 160, 54
    ws.add_image(logo, "G2")  # desde la segunda fila, para no tapar el borde del recuadro


def _pestana(ws, hoja: HojaImpresa | None) -> None:
    for columna, ancho in ANCHOS.items():
        ws.column_dimensions[columna].width = ancho
    for fila, alto in {1: 17, 2: 17, 3: 17, 4: 17, 5: 6, FILA_ENCABEZADO: 30, FILA_TOTAL: 18}.items():
        ws.row_dimensions[fila].height = alto
    _encabezado(ws, hoja)

    for columna, texto in enumerate(ENCABEZADOS, start=1):
        celda = ws.cell(FILA_ENCABEZADO, columna, texto)
        celda.font = Font(name=FUENTE, size=10, bold=True)
        celda.alignment = CENTRO
        celda.border = BORDE

    por_numero = {f.nro: f for f in hoja.filas if 1 <= f.nro <= FILAS} if hoja else {}
    for nro in range(1, FILAS + 1):
        r = PRIMERA_FILA + nro - 1
        ws.row_dimensions[r].height = 19.5
        venta = por_numero.get(nro)
        valores = [nro, None, None, None, None, None, None, None]
        if venta:
            unitario = venta.total_centavos // venta.cantidad / 100 if venta.cantidad else 0
            valores[2] = venta.cedula
            valores[4] = venta.cantidad
            valores[5] = unitario
            valores[6] = venta.total_centavos / 100
        for columna, valor in enumerate(valores, start=1):
            celda = ws.cell(r, columna, valor)
            celda.font = Font(name=FUENTE, size=10)
            celda.alignment = CENTRO
            celda.border = BORDE
        ws.cell(r, 3).number_format = "@"  # la cédula es texto: no pierde ceros a la izquierda
        ws.cell(r, 6).number_format = ws.cell(r, 7).number_format = "0.00"

    ws.merge_cells(f"A{FILA_TOTAL}:D{FILA_TOTAL}")
    ws[f"E{FILA_TOTAL}"] = f"=SUM(E{PRIMERA_FILA}:E{ULTIMA_FILA})"
    ws[f"E{FILA_TOTAL}"].number_format = '0"   TOTAL:"'
    ws[f"G{FILA_TOTAL}"] = f"=SUM(G{PRIMERA_FILA}:G{ULTIMA_FILA})"
    ws[f"G{FILA_TOTAL}"].number_format = "0.00"
    for columna in range(1, 9):
        celda = ws.cell(FILA_TOTAL, columna)
        celda.border = BORDE
        celda.font = Font(name=FUENTE, size=10, bold=True)
        celda.alignment = CENTRO

    # Al imprimir: una página horizontal tamaño carta, como el PDF.
    ws.print_area = f"A1:H{FILA_TOTAL}"
    ws.page_setup.orientation = "landscape"
    ws.page_setup.paperSize = ws.PAPERSIZE_LETTER
    ws.sheet_properties.pageSetUpPr.fitToPage = True
    ws.page_setup.fitToWidth = ws.page_setup.fitToHeight = 1
    ws.print_options.horizontalCentered = True
    ws.page_margins.left = ws.page_margins.right = 0.4
    ws.page_margins.top = ws.page_margins.bottom = 0.4
    ws.sheet_view.showGridLines = False


def generar_excel(hojas: list[HojaImpresa]) -> bytes:
    """Un libro con una pestaña por hoja (o la hoja en blanco si no hay ventas)."""
    libro = Workbook()
    libro.remove(libro.active)
    usados: set[str] = set()
    for hoja in hojas:
        _pestana(libro.create_sheet(_nombre_pestana(hoja, usados)), hoja)
    if not hojas:
        _pestana(libro.create_sheet("Hoja"), None)
    salida = io.BytesIO()
    libro.save(salida)
    return salida.getvalue()
