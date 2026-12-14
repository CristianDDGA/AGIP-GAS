"""Precio oficial: cualquiera con sesión lo consulta; solo el administrador lo cambia."""
from flask import Blueprint, current_app, g, jsonify

from utils.autenticacion import rol_requerido, token_requerido
from utils.peticiones import cuerpo_json
from utils.validaciones import precio_centavos, revisar_json

bp = Blueprint("precio", __name__)


@bp.get("")
@token_requerido
def consultar():
    return jsonify({"precio_centavos": current_app.extensions["precio_service"].vigente()})


@bp.get("/historial")
@rol_requerido("admin")
def historial():
    return jsonify({"historial": current_app.extensions["precio_service"].historial()})


@bp.post("")
@rol_requerido("admin")
def cambiar():
    datos = cuerpo_json()
    revisar_json(datos)
    nuevo = precio_centavos(datos)
    current_app.extensions["precio_service"].cambiar(g.usuario.id, nuevo)
    return jsonify({"precio_centavos": nuevo})
