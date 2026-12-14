"""Comprobantes (solo administrador): reintenta subir a Drive las fotos que quedaron pendientes."""
from flask import Blueprint, current_app, jsonify

from utils.autenticacion import rol_requerido

bp = Blueprint("comprobantes", __name__)


@bp.post("/reintentar")
@rol_requerido("admin")
def reintentar():
    resultado = current_app.extensions["comprobante_service"].reintentar_pendientes()
    return jsonify(resultado)
