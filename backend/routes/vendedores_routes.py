"""Vendedores (solo administrador): listar, crear, activar o desactivar y revocar teléfonos."""
from flask import Blueprint, current_app, g, jsonify

from utils.autenticacion import rol_requerido
from utils.excepciones import datos_invalidos
from utils.peticiones import cuerpo_json
from utils.validaciones import revisar_json

bp = Blueprint("vendedores", __name__)


def _vista(usuario) -> dict:
    return {"id": usuario.id, "usuario": usuario.usuario, "nombre": usuario.nombre,
            "activo": usuario.activo, "bloqueado_hasta": usuario.bloqueado_hasta}


@bp.get("")
@rol_requerido("admin")
def listar():
    vendedores = current_app.extensions["vendedor_service"].listar()
    return jsonify({"vendedores": [_vista(v) for v in vendedores]})


@bp.post("")
@rol_requerido("admin")
def crear():
    datos = cuerpo_json()
    revisar_json(datos)
    vendedor = current_app.extensions["vendedor_service"].crear(g.usuario, datos)
    return jsonify(_vista(vendedor)), 201


@bp.post("/<int:vendedor_id>/estado")
@rol_requerido("admin")
def cambiar_estado(vendedor_id):
    datos = cuerpo_json()
    if not isinstance(datos.get("activo"), bool):
        raise datos_invalidos("El campo «activo» debe ser true o false.")
    vendedor = current_app.extensions["vendedor_service"].cambiar_estado(g.usuario, vendedor_id, datos["activo"])
    return jsonify(_vista(vendedor))


@bp.put("/<int:vendedor_id>")
@rol_requerido("admin")
def renombrar(vendedor_id):
    datos = cuerpo_json()
    revisar_json(datos)
    vendedor = current_app.extensions["vendedor_service"].cambiar_nombre(g.usuario, vendedor_id, datos)
    return jsonify(_vista(vendedor))


@bp.post("/<int:vendedor_id>/pin")
@rol_requerido("admin")
def cambiar_pin(vendedor_id):
    datos = cuerpo_json()
    revisar_json(datos)
    revocados = current_app.extensions["vendedor_service"].cambiar_pin(g.usuario, vendedor_id, datos)
    return jsonify({"telefonos_revocados": revocados})


@bp.post("/<int:vendedor_id>/revocar")
@rol_requerido("admin")
def revocar(vendedor_id):
    revocados = current_app.extensions["vendedor_service"].revocar_telefonos(g.usuario, vendedor_id)
    return jsonify({"telefonos_revocados": revocados})
