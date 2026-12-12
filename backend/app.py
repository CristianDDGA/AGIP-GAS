"""AGIP-GAS · API REST (Flask). Solo JSON: las interfaces viven en Flutter.

Punto de entrada:
    python app.py                 (local)
    gunicorn wsgi:app             (Render, ver render.yaml)
"""
from __future__ import annotations

from flask import Flask
from flask_cors import CORS

from config import Settings
from database import Database
from routes.auth_routes import bp as auth_bp
from routes.health_routes import bp as health_bp
from services.auditoria_service import AuditoriaService
from services.auth_service import AuthService
from services.dispositivo_service import DispositivoService
from services.usuario_service import UsuarioService
from utils.limitador import Limitador
from utils.limites import PETICIONES_INICIO_POR_MINUTO
from utils.manejador_errores import registrar_manejadores

API_PREFIX = "/api"
MAX_BYTES_CUERPO = 64 * 1024  # los cuerpos reales pesan menos de 1 KB


def create_app(settings: Settings | None = None, db=None, auth_service=None) -> Flask:
    """Ensambla las piezas. Las pruebas pasan una base falsa (`db`) y servicios en memoria."""
    settings = settings or Settings.from_env()
    db = db or Database(settings.database_url)
    if auth_service is None:
        auth_service = AuthService(UsuarioService(db), DispositivoService(db), AuditoriaService(db))

    app = Flask(__name__)
    app.config["MAX_CONTENT_LENGTH"] = MAX_BYTES_CUERPO
    app.extensions["db"] = db
    app.extensions["auth_service"] = auth_service
    app.extensions["limitador_inicio"] = Limitador(PETICIONES_INICIO_POR_MINUTO, 60)

    CORS(app, resources={rf"{API_PREFIX}/*": {"origins": list(settings.cors_origins)}})
    registrar_manejadores(app)

    @app.after_request
    def cabeceras(respuesta):
        respuesta.headers.setdefault("X-Content-Type-Options", "nosniff")
        if respuesta.mimetype == "application/json":
            respuesta.headers.setdefault("Cache-Control", "no-store")  # datos de sesión: nunca en cachés
        return respuesta

    app.register_blueprint(health_bp, url_prefix=f"{API_PREFIX}/salud")
    app.register_blueprint(auth_bp, url_prefix=f"{API_PREFIX}/sesion")
    return app


if __name__ == "__main__":
    settings = Settings.from_env()
    create_app(settings).run(host="0.0.0.0", port=settings.port, debug=False)
