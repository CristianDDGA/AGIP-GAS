"""Rutas de ventas: el vendedor envía un lote desde el teléfono y anula ventas."""
from flask import Blueprint, current_app, g, jsonify

from utils import validaciones as v
from utils.autenticacion import rol_requerido
from utils.excepciones import datos_invalidos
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


@bp.post("/<venta_id>/anulacion")
@rol_requerido("vendedor", "admin")
def anular(venta_id):
    v.id_venta({"id": venta_id})
    estado = current_app.extensions["venta_service"].anular(g.usuario, venta_id)
    return jsonify({"estado": estado})
