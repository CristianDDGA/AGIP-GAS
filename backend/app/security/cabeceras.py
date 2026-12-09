"""Cabeceras de seguridad para todas las respuestas."""

CABECERAS = {
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Content-Security-Policy": "default-src 'self'; img-src 'self' data:; frame-ancestors 'none'",
    "Strict-Transport-Security": "max-age=31536000",
    "Cache-Control": "no-store",
}


def registrar_cabeceras(app):
    @app.after_request
    def agregar(respuesta):
        respuesta.headers.update(CABECERAS)
        return respuesta
