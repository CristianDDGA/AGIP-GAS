"""Reportes para el administrador: ventas de un rango de fechas en CSV (se abre en Excel)."""
import csv
import io
from datetime import timedelta

from flask import Blueprint, Response, current_app, g, jsonify, request

from services.reporte_service import ReporteService
from utils.hoja_excel import generar_excel
from utils.hoja_pdf import generar_pdf

from utils import validaciones as v
from utils.autenticacion import rol_requerido
from utils.excepciones import datos_invalidos
from utils.reloj import hoy_ecuador

bp = Blueprint("reportes", __name__)

COLUMNAS = ["fecha", "hoja", "fila", "cedula", "vendedor_id", "cantidad", "precio_centavos",
            "total_centavos", "forma_pago", "anulada", "requiere_revision"]
MAX_FILAS = 5000


def _seguro(valor) -> str:
    """Evita la inyección de fórmulas en Excel: un valor que empieza por = + - @ se muestra como texto."""
    texto = "" if valor is None else str(valor)
    return "'" + texto if texto[:1] in ("=", "+", "-", "@") else texto


def fila_csv(venta: dict) -> list[str]:
    """Una venta como fila del CSV, en el orden de COLUMNAS."""
    return [
        _seguro(venta["fecha_venta"]), _seguro(venta["hoja"]), _seguro(venta["fila"]), _seguro(venta["cedula"]),
        _seguro(venta["vendedor_id"]), _seguro(venta["cantidad"]), _seguro(venta["precio_centavos"]),
        _seguro(venta["total_centavos"]), _seguro(venta["forma_pago"]),
        "sí" if venta["anulada"] else "no", "sí" if venta["requiere_revision"] else "no",
    ]


@bp.get("/ventas.csv")
@rol_requerido("admin")
def ventas_csv():
    hoy = hoy_ecuador()
    desde = v.fecha_iso(request.args.get("desde", (hoy - timedelta(days=30)).isoformat()), "desde")
    hasta = v.fecha_iso(request.args.get("hasta", hoy.isoformat()), "hasta")
    if desde > hasta or (hasta - desde).days > 366:
        raise datos_invalidos("El rango de fechas no es válido (máximo un año).")
    ventas = current_app.extensions["venta_service"].listar(g.usuario, desde, hasta, None, MAX_FILAS)

    salida = io.StringIO()
    escritor = csv.writer(salida, delimiter=";")
    escritor.writerow(COLUMNAS)
    for venta in ventas:
        escritor.writerow(fila_csv(venta))
    nombre = f"ventas_{desde.isoformat()}_{hasta.isoformat()}.csv"
    return Response(
        "\ufeff" + salida.getvalue(),  # BOM: Excel reconoce los acentos
        mimetype="text/csv",
        headers={"Content-Disposition": f'attachment; filename="{nombre}"', "Cache-Control": "no-store"},
    )


@bp.get("/hojas.pdf")
@rol_requerido("admin", "vendedor")
def hojas_pdf():
    """Hojas de registro en PDF, sobre la plantilla oficial: una página por hoja.
    El administrador ve todas; el vendedor, solo las suyas."""
    hoy = hoy_ecuador()
    desde = v.fecha_iso(request.args.get("desde", hoy.isoformat()), "desde")
    hasta = v.fecha_iso(request.args.get("hasta", hoy.isoformat()), "hasta")
    if desde > hasta or (hasta - desde).days > 62:
        raise datos_invalidos("El rango de fechas no es válido (máximo dos meses para las hojas).")
    solo_de = None if g.usuario.rol == "admin" else g.usuario.id
    hojas = ReporteService(current_app.extensions["db"]).hojas(desde, hasta, solo_de)
    nombre = f"hojas_{desde.isoformat()}_{hasta.isoformat()}.pdf"
    return Response(
        generar_pdf(hojas),
        mimetype="application/pdf",
        headers={"Content-Disposition": f'attachment; filename="{nombre}"', "Cache-Control": "no-store"},
    )


@bp.get("/hojas.xlsx")
@rol_requerido("admin")
def hojas_excel():
    """Las mismas hojas que el PDF, en Excel: una pestaña por hoja."""
    hoy = hoy_ecuador()
    desde = v.fecha_iso(request.args.get("desde", hoy.isoformat()), "desde")
    hasta = v.fecha_iso(request.args.get("hasta", hoy.isoformat()), "hasta")
    if desde > hasta or (hasta - desde).days > 62:
        raise datos_invalidos("El rango de fechas no es válido (máximo dos meses para las hojas).")
    hojas = ReporteService(current_app.extensions["db"]).hojas(desde, hasta)
    nombre = f"hojas_{desde.isoformat()}_{hasta.isoformat()}.xlsx"
    return Response(
        generar_excel(hojas),
        mimetype="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        headers={"Content-Disposition": f'attachment; filename="{nombre}"', "Cache-Control": "no-store"},
    )


@bp.post("/respaldo")
@rol_requerido("admin")
def respaldar():
    """Copia de seguridad de la base en Drive, en el momento."""
    servicio = current_app.extensions.get("respaldo_service")
    if servicio is None:
        raise datos_invalidos("Google Drive no está configurado en este servidor.")
    return jsonify({"archivo": servicio.respaldar()})


@bp.post("/drive")
@rol_requerido("admin")
def subir_a_drive():
    """Sube a Google Drive el PDF de cada día del rango (un archivo por día, en carpetas por año y mes)."""
    hoy = hoy_ecuador()
    desde = v.fecha_iso(request.args.get("desde", hoy.isoformat()), "desde")
    hasta = v.fecha_iso(request.args.get("hasta", hoy.isoformat()), "hasta")
    if desde > hasta or (hasta - desde).days + 1 > 31:
        raise datos_invalidos("El rango no es válido (máximo 31 días).")
    servicio = current_app.extensions.get("reporte_drive_service")
    if servicio is None:
        raise datos_invalidos("Google Drive no está configurado en este servidor.")
    return jsonify({"resultados": servicio.subir_rango(desde, hasta)})
