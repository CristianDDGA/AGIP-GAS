"""Rutas de ventas: el vendedor envía un lote desde el teléfono y anula ventas."""
from flask import Blueprint, current_app, g, jsonify, request

from utils import validaciones as v
from utils.autenticacion import rol_requerido, token_requerido
from utils.excepciones import datos_invalidos
from utils.reloj import hoy_ecuador
from datetime import timedelta
from utils.peticiones import cuerpo_json
from utils.validaciones import revisar_json

bp = Blueprint("ventas", __name__)


@bp.post("")
@rol_requerido("vendedor")
def registrar_lote():
    datos = cuerpo_json()
    revisar_json(datos)
    ventas = datos.get("ventas")
    if not isinstance(ventas, list):
        raise datos_invalidos("Se esperaba una lista «ventas».")
    resultados = current_app.extensions["venta_service"].registrar_lote(g.usuario, g.dispositivo.id, ventas)
    return jsonify({"resultados": resultados})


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
