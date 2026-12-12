"""Cuenta para transferencias: cualquiera con sesión la consulta; solo el administrador la cambia."""
from flask import Blueprint, current_app, g, jsonify

from utils import limites as L
from utils import validaciones as v
from utils.autenticacion import rol_requerido, token_requerido
from utils.excepciones import ErrorNegocio, datos_invalidos
from utils.peticiones import cuerpo_json
from utils.validaciones import revisar_json

bp = Blueprint("cuenta", __name__)


@bp.get("")
@token_requerido
def consultar():
    cuenta = current_app.extensions["cuenta_service"].vigente()
    if cuenta is None:
        raise ErrorNegocio("no_encontrado", "Todavía no hay una cuenta para transferencias", 404)
    return jsonify(cuenta)


@bp.post("")
@rol_requerido("admin")
def cambiar():
    datos = cuerpo_json()
    revisar_json(datos)
    banco = v.texto_obligatorio(datos, "banco", L.LARGO_BANCO, minimo=2)
    titular = v.texto_obligatorio(datos, "titular", L.LARGO_TITULAR, minimo=2)
    numero = v.numero_cuenta(str(datos.get("numero", "")))
    tipo = datos.get("tipo")
    if tipo not in L.TIPOS_DE_CUENTA:
        raise datos_invalidos(f"El tipo de cuenta debe ser: {', '.join(L.TIPOS_DE_CUENTA)}.")
    current_app.extensions["cuenta_service"].cambiar(g.usuario.id, banco, tipo, numero, titular)
    return jsonify({"banco": banco, "tipo": tipo, "numero": numero, "titular": titular})
