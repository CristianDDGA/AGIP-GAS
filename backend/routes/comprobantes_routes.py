"""Comprobantes (solo administrador): lista de comprobantes de un rango, ver la foto y reintentar Drive."""
from datetime import timedelta

from flask import Blueprint, Response, current_app, jsonify, request

from utils import validaciones as v
from utils.autenticacion import rol_requerido
from utils.excepciones import ErrorNegocio, datos_invalidos
from utils.reloj import hoy_ecuador

bp = Blueprint("comprobantes", __name__)


@bp.get("")
@rol_requerido("admin")
def listar():
    hoy = hoy_ecuador()
    desde = v.fecha_iso(request.args.get("desde", (hoy - timedelta(days=7)).isoformat()), "desde")
    hasta = v.fecha_iso(request.args.get("hasta", hoy.isoformat()), "hasta")
    if desde > hasta or (hasta - desde).days > 366:
        raise datos_invalidos("El rango de fechas no es válido (máximo un año).")
    comprobantes = current_app.extensions["comprobante_service"].listar(desde, hasta)
    return jsonify({"comprobantes": comprobantes})


@bp.get("/<venta_id>/imagen")
@rol_requerido("admin")
def imagen(venta_id):
    v.id_venta({"id": venta_id})
    contenido = current_app.extensions["comprobante_service"].imagen(venta_id)
    if contenido is None:
        raise ErrorNegocio("no_encontrado", "La foto ya se copió a Google Drive y no está en la base.", 404)
    return Response(contenido, mimetype="image/jpeg", headers={"Cache-Control": "no-store"})


@bp.post("/reintentar")
@rol_requerido("admin")
def reintentar():
    resultado = current_app.extensions["comprobante_service"].reintentar_pendientes()
    return jsonify(resultado)
