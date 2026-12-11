"""Convierte excepciones en respuestas JSON: {"error": código, "mensaje": texto}. Sin detalles internos."""
from __future__ import annotations

import logging

from flask import Flask, jsonify
from werkzeug.exceptions import HTTPException

from utils.excepciones import ErrorNegocio, ServicioNoDisponible

logger = logging.getLogger(__name__)

MENSAJES_HTTP = {
    400: ("datos_invalidos", "Solicitud no válida"),
    401: ("no_autenticado", "Sesión no válida"),
    403: ("sin_permiso", "No tienes permiso para esta acción"),
    404: ("no_encontrado", "No encontrado"),
    405: ("metodo_no_permitido", "Método no permitido"),
    413: ("cuerpo_demasiado_grande", "Contenido demasiado grande"),
    429: ("demasiados_intentos", "Demasiadas peticiones. Espera un momento"),
}


def _respuesta(codigo: str, mensaje: str, estado: int, retry_after: int | None = None):
    respuesta = jsonify({"error": codigo, "mensaje": mensaje})
    respuesta.status_code = estado
    if retry_after:
        respuesta.headers["Retry-After"] = str(retry_after)
    return respuesta


def registrar_manejadores(app: Flask) -> None:
    @app.errorhandler(ErrorNegocio)
    def negocio(error: ErrorNegocio):
        return _respuesta(error.codigo, error.mensaje, error.estado, error.retry_after)

    @app.errorhandler(ServicioNoDisponible)
    def sin_base(error: ServicioNoDisponible):
        return _respuesta(
            "servicio_no_disponible",
            "El servicio no está disponible temporalmente. Intente nuevamente en unos segundos.",
            503,
            retry_after=error.reintentar_en,
        )

    @app.errorhandler(HTTPException)
    def http(error: HTTPException):
        codigo, mensaje = MENSAJES_HTTP.get(error.code, ("error", "No se pudo completar la solicitud"))
        return _respuesta(codigo, mensaje, error.code)

    @app.errorhandler(Exception)
    def inesperado(error: Exception):
        logger.error("Error inesperado: %s", type(error).__name__, exc_info=error)
        return _respuesta("error_interno", "Error interno", 500)
