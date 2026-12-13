"""Configuración para el teléfono: precio, cuenta y hora del servidor (la hora oficial)."""
from flask import Blueprint, current_app, jsonify

from utils.autenticacion import token_requerido
from utils.excepciones import ErrorNegocio
from utils.reloj import ahora_ecuador

bp = Blueprint("configuracion", __name__)


@bp.get("")
@token_requerido
def consultar():
    cuenta = current_app.extensions["cuenta_service"].vigente()
    if cuenta is None:
        raise ErrorNegocio("no_encontrado", "Todavía no hay una cuenta para transferencias", 404)
    return jsonify({
        "precio_centavos": current_app.extensions["precio_service"].vigente(),
        "cuenta": cuenta,
        "hora_servidor": ahora_ecuador().isoformat(),
    })
