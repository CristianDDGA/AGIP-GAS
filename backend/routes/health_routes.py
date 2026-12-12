"""GET /api/salud: para Render (chequeo de salud) y para ver si la base responde."""
from flask import Blueprint, current_app, jsonify

bp = Blueprint("salud", __name__)


@bp.get("")
def salud():
    db = current_app.extensions["db"]
    return jsonify({
        "estado": "ok",
        "base_datos": "disponible" if db.disponible() else "no_disponible",
    })
