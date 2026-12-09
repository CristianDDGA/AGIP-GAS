"""Respuestas de error sin detalles internos."""
from werkzeug.exceptions import HTTPException

from .serializers import error

MENSAJES = {
    400: "Solicitud no válida",
    404: "No encontrado",
    405: "Método no permitido",
    413: "Contenido demasiado grande",
}


def registrar_errores(app):
    @app.errorhandler(HTTPException)
    def error_http(e):
        return error(MENSAJES.get(e.code, "No se pudo completar la solicitud")), e.code

    @app.errorhandler(Exception)
    def error_inesperado(e):
        app.logger.error("Error inesperado: %s", type(e).__name__, exc_info=e)
        return error("Error interno"), 500
