"""Monitoreo: el proveedor de la nube comprueba que la aplicación responde."""
from flask import Blueprint

from ..views.serializers import estado_de_salud

bp = Blueprint("salud", __name__)


@bp.get("/salud")
def salud():
    return estado_de_salud()
