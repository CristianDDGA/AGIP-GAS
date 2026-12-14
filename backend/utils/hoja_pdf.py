"""Hoja de registro en PDF, sobre la plantilla oficial (plantillas/Registro_Venta_GAS.pdf).

La plantilla ya trae el encabezado, el logo y las celdas. Aquí solo se escribe encima de cada celda.
Coordenadas medidas en la plantilla (página horizontal de 792 x 612 puntos):
  columnas: Nro 37-64 · Nombres 64-290 · Cédula 290-374 · Dirección 374-459 ·
            Cantidad 459-520 · Precio unit. 520-581 · Precio total 581-641 · Firma 641-716
"""
from __future__ import annotations

import io
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path

from pypdf import PdfReader, PdfWriter
from reportlab.pdfgen import canvas

RUTA_PLANTILLA = Path(__file__).resolve().parent.parent / "plantillas" / "Registro_Venta_GAS.pdf"
ALTO_PAGINA = 612
FILAS = 20

# Bordes de columna (x) y de filas (y, desde arriba) medidos en la plantilla
COLUMNA = {"cedula": (290, 374), "cantidad": (459, 520), "unit": (520, 581), "total": (581, 641)}
TOPES_FILAS = [123.8, 145.6, 167.3, 189.0, 210.7, 232.4, 254.2, 275.9, 297.6, 319.3,
               341.0, 362.8, 384.5, 406.2, 427.9, 449.6, 471.4, 493.1, 514.8, 536.5]
FONDO_ULTIMA_FILA = 557.3
Y_TOTAL = 565.0


@dataclass
class FilaHoja:
    nro: int                  # número de fila de la hoja (1 a 20)
    cedula: str
    cantidad: int             # tanques (0 si la venta está anulada)
    total_centavos: int
    anulada: bool = False


@dataclass
class HojaImpresa:
    fecha: date
    vendedor: str
    numero: int
    filas: list[FilaHoja] = field(default_factory=list)


def _y_centro(fila: int) -> float:
    """Línea de texto centrada en la celda de la fila `fila` (1 a 20), en coordenadas de reportlab."""
    arriba = TOPES_FILAS[fila - 1]
    abajo = TOPES_FILAS[fila] - 1 if fila < FILAS else FONDO_ULTIMA_FILA
    return ALTO_PAGINA - (arriba + abajo) / 2 - 3


def _centrado(c: canvas.Canvas, texto: str, columna: tuple[int, int], y: float, tamano: float = 9) -> None:
    x = (columna[0] + columna[1]) / 2
    c.setFont("Helvetica", tamano)
    c.drawCentredString(x, y, texto)


def _formato_dinero(centavos: int) -> str:
    return f"{centavos / 100:.2f}"


def _pagina_superpuesta(hoja: HojaImpresa, cantidad_total: int, total_centavos: int) -> bytes:
    buffer = io.BytesIO()
    c = canvas.Canvas(buffer, pagesize=(792, ALTO_PAGINA))
    # Encabezado: lugar y fecha, distribución (vendedor y número de hoja)
    c.setFont("Helvetica", 9)
    c.drawString(118, ALTO_PAGINA - 86, hoja.fecha.strftime("%d/%m/%Y"))
    c.setFont("Helvetica", 9)
    c.drawString(503, ALTO_PAGINA - 86, f"Hoja {hoja.numero}")  # sin el nombre del vendedor

    for fila in hoja.filas:
        y = _y_centro(fila.nro)
        if fila.anulada:
            c.setFont("Helvetica-Bold", 8)
            c.drawString(70, y, "ANULADA")  # columna de nombres: sin nombre, queda marcada
        _centrado(c, fila.cedula, COLUMNA["cedula"], y)
        _centrado(c, str(fila.cantidad), COLUMNA["cantidad"], y)
        precio_unit = _formato_dinero(fila.total_centavos // fila.cantidad) if fila.cantidad else "0.00"
        _centrado(c, precio_unit, COLUMNA["unit"], y)
        _centrado(c, _formato_dinero(fila.total_centavos), COLUMNA["total"], y)

    # Totales: cantidad a la izquierda de la palabra TOTAL, importe en la columna de precio total
    c.setFont("Helvetica-Bold", 9)
    c.drawCentredString((459 + 480) / 2, ALTO_PAGINA - Y_TOTAL - 3, str(cantidad_total))
    _centrado(c, _formato_dinero(total_centavos), COLUMNA["total"], ALTO_PAGINA - Y_TOTAL - 3)
    c.showPage()
    c.save()
    return buffer.getvalue()


def generar_pdf(hojas: list[HojaImpresa]) -> bytes:
    """Una página por hoja, todas sobre la plantilla oficial."""
    plantilla = RUTA_PLANTILLA
    salida = PdfWriter()
    for hoja in hojas:
        filas = [f for f in hoja.filas if 1 <= f.nro <= FILAS]
        cantidad = sum(f.cantidad for f in filas)
        total = sum(f.total_centavos for f in filas)
        pagina = salida.add_page(PdfReader(str(plantilla)).pages[0])  # ya asociada al documento de salida
        superpuesta = PdfReader(io.BytesIO(_pagina_superpuesta(hoja, cantidad, total))).pages[0]
        pagina.merge_page(superpuesta)
    if not hojas:  # sin datos: la plantilla vacía, para que el archivo siempre sea válido
        salida.add_page(PdfReader(str(plantilla)).pages[0])
    buffer = io.BytesIO()
    salida.write(buffer)
    return buffer.getvalue()
