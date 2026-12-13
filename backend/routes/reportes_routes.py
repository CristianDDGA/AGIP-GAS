"""Reportes para el administrador: ventas de un rango de fechas en CSV (se abre en Excel)."""
import csv
import io
from datetime import timedelta

from flask import Blueprint, Response, current_app, g, request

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
        escritor.writerow([_seguro(venta[c]) for c in COLUMNAS[:4]] + [_seguro(venta["vendedor_id"]),
                          _seguro(venta["cantidad"]), _seguro(venta["precio_centavos"]),
                          _seguro(venta["total_centavos"]), _seguro(venta["forma_pago"]),
                          "sí" if venta["anulada"] else "no", "sí" if venta["requiere_revision"] else "no"])
    nombre = f"ventas_{desde.isoformat()}_{hasta.isoformat()}.csv"
    return Response(
        "\ufeff" + salida.getvalue(),  # BOM: Excel reconoce los acentos
        mimetype="text/csv",
        headers={"Content-Disposition": f'attachment; filename="{nombre}"', "Cache-Control": "no-store"},
    )
