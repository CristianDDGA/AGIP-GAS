"""Rutas de sesión (administrador y vendedor): POST inicia, DELETE cierra. Solo leen la petición y delegan."""
from flask import Blueprint, current_app, g, jsonify, request

from utils.autenticacion import token_requerido
from utils.excepciones import ErrorNegocio
from utils.peticiones import cuerpo_json, texto_requerido
from utils.validaciones import nombre_dispositivo_valido, usuario_valido

bp = Blueprint("sesion", __name__)


@bp.post("")
def iniciar():
    limitador = current_app.extensions["limitador_inicio"]
    if not limitador.permitir(request.remote_addr or "desconocida"):
        raise ErrorNegocio("demasiados_intentos", "Demasiados intentos. Espera un minuto", 429, retry_after=60)

    datos = cuerpo_json()
    nombre = usuario_valido(texto_requerido(datos, "usuario"))
    clave = texto_requerido(datos, "clave")
    dispositivo = nombre_dispositivo_valido(str(datos.get("dispositivo") or ""))

    token, usuario = current_app.extensions["auth_service"].iniciar(nombre, clave, dispositivo)
    return jsonify({"token": token, "rol": usuario.rol, "nombre": usuario.nombre})


@bp.delete("")
@token_requerido
def cerrar():
    current_app.extensions["auth_service"].cerrar(g.dispositivo)
    return jsonify({"estado": "cerrada"})
