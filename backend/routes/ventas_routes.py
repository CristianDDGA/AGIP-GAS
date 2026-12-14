"""Rutas de ventas: el vendedor envía un lote desde el teléfono y anula ventas."""
from flask import Blueprint, current_app, g, jsonify, request

from utils import validaciones as v
from utils.autenticacion import rol_requerido, token_requerido
from utils.excepciones import ErrorNegocio, datos_invalidos
from utils.limites import VENTAS_POR_LOTE
from utils.reloj import hoy_ecuador
from datetime import timedelta
from utils.peticiones import cuerpo_json
from utils.validaciones import revisar_json

bp = Blueprint("ventas", __name__)


def _id_valido(valor) -> bool:
    try:
        v.id_venta({"id": valor})
        return True
    except ErrorNegocio:
        return False


@bp.post("")
@rol_requerido("vendedor")
def registrar_lote():
    """Lote del teléfono: ventas nuevas y/o anulaciones. Cada elemento tiene su propio resultado."""
    datos = cuerpo_json()
    revisar_json(datos)
    ventas = datos.get("ventas", [])
    anulaciones = datos.get("anulaciones", [])
    if not isinstance(ventas, list) or not isinstance(anulaciones, list):
        raise datos_invalidos("«ventas» y «anulaciones» deben ser listas.")
    if not ventas and not anulaciones:
        raise datos_invalidos("El lote está vacío.")
    if len(ventas) + len(anulaciones) > VENTAS_POR_LOTE:
        raise datos_invalidos(f"El lote no puede tener más de {VENTAS_POR_LOTE} elementos.")
    servicio = current_app.extensions["venta_service"]
    respuesta = {"resultados": servicio.registrar_lote(g.usuario, g.dispositivo.id, ventas) if ventas else [],
                 "anulaciones": []}
    validas = [x for x in anulaciones if _id_valido(x)]
    respuesta["anulaciones"] = servicio.anular_lote(g.usuario, validas) + [
        {"id": x, "estado": "rechazada", "codigo": "datos_invalidos", "mensaje": "Identificador de venta no válido"}
        for x in anulaciones if not _id_valido(x)
    ]
    return jsonify(respuesta)


@bp.get("")
@token_requerido
def consultar():
    hoy = hoy_ecuador()
    desde = v.fecha_iso(request.args.get("desde", (hoy - timedelta(days=7)).isoformat()), "desde")
    hasta = v.fecha_iso(request.args.get("hasta", hoy.isoformat()), "hasta")
    if desde > hasta or (hasta - desde).days > 366:
        raise datos_invalidos("El rango de fechas no es válido (máximo un año).")
    vendedor_id = request.args.get("vendedor_id")
    vendedor = v.identificador(int(vendedor_id)) if vendedor_id and vendedor_id.isdigit() else None
    limite = min(int(request.args.get("limite", "100")) if request.args.get("limite", "100").isdigit() else 100, 500)
    ventas = current_app.extensions["venta_service"].listar(g.usuario, desde, hasta, vendedor, limite)
    return jsonify({"ventas": ventas})


@bp.put("/<venta_id>/comprobante")
@token_requerido
def subir_comprobante(venta_id):
    v.id_venta({"id": venta_id})
    estado = current_app.extensions["venta_service"].guardar_foto(g.usuario, venta_id, request.get_data(cache=False))
    # Intento inmediato en Drive; si falla, la foto queda pendiente y se reintenta después
    drive = current_app.extensions["comprobante_service"].subir(venta_id)
    return jsonify({"estado": estado, "drive": drive})


@bp.post("/<venta_id>/anulacion")
@rol_requerido("vendedor", "admin")
def anular(venta_id):
    v.id_venta({"id": venta_id})
    estado = current_app.extensions["venta_service"].anular(g.usuario, venta_id)
    return jsonify({"estado": estado})
