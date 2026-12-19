"""Hojas de registro en Google Drive: un PDF y un Excel por día, en carpetas por año y mes.

    AGIP-GAS Reportes / 2026 / 12-diciembre / 2026-12-13_hojas.pdf y .xlsx

Los archivos de un día se reemplazan cuando cambian (llegan ventas nuevas), así no se acumulan duplicados.
"""
from __future__ import annotations

from datetime import date, timedelta

from services.reporte_service import ReporteService
from utils.hoja_excel import generar_excel
from utils.hoja_pdf import generar_pdf

NOMBRE_RAIZ = "AGIP-GAS Reportes"
MESES = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
         "septiembre", "octubre", "noviembre", "diciembre"]
MAX_DIAS = 31
MIME_EXCEL = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


def nombre_mes(fecha: date) -> str:
    return f"{fecha.month:02d}-{MESES[fecha.month - 1]}"


def nombre_archivo(fecha: date, extension: str = "pdf") -> str:
    return f"{fecha.isoformat()}_hojas.{extension}"


class ReporteDriveService:
    def __init__(self, db, drive, reportes: ReporteService | None = None):
        self._drive = drive
        self._reportes = reportes or ReporteService(db)

    def subir_dia(self, fecha: date) -> dict:
        """Sube el PDF y el Excel de un día. Devuelve el resultado; si no hubo ventas, no crea nada."""
        hojas = self._reportes.hojas(fecha, fecha)
        if not hojas:
            return {"fecha": fecha.isoformat(), "estado": "sin_ventas"}
        raiz = self._drive.carpeta_por_nombre(NOMBRE_RAIZ)
        anio = self._drive.carpeta_por_nombre(str(fecha.year), raiz)
        mes = self._drive.carpeta_por_nombre(nombre_mes(fecha), anio)
        archivo_id = self._drive.subir_o_reemplazar(nombre_archivo(fecha), generar_pdf(hojas), mes)
        excel_id = self._drive.subir_o_reemplazar(
            nombre_archivo(fecha, "xlsx"), generar_excel(hojas), mes, mime=MIME_EXCEL)
        return {"fecha": fecha.isoformat(), "estado": "subido", "hojas": len(hojas), "drive_id": archivo_id,
                "excel_id": excel_id}

    def subir_rango(self, desde: date, hasta: date) -> list[dict]:
        if (hasta - desde).days + 1 > MAX_DIAS:
            raise ValueError("El rango no puede pasar de 31 días")
        resultados = []
        dia = desde
        while dia <= hasta:
            resultados.append(self.subir_dia(dia))
            dia += timedelta(days=1)
        return resultados
