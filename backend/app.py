"""AGIP-GAS · API REST (Flask). Solo JSON: las interfaces viven en Flutter.

Punto de entrada:
    python app.py                 (local)
    gunicorn wsgi:app             (Render, ver render.yaml)
"""
from __future__ import annotations

from flask import Flask, request
from flask_cors import CORS

from config import Settings
from database import Database
from routes.auth_routes import bp as auth_bp
from routes.configuracion_routes import bp as configuracion_bp
from routes.comprobantes_routes import bp as comprobantes_bp
from routes.cuenta_routes import bp as cuenta_bp
from routes.health_routes import bp as health_bp
from routes.precio_routes import bp as precio_bp
from routes.reportes_routes import bp as reportes_bp
from routes.ventas_routes import bp as ventas_bp
from routes.vendedores_routes import bp as vendedores_bp
from services.auditoria_service import AuditoriaService
from services.auth_service import AuthService
from services.comprobante_service import ComprobanteService
from services.drive_service import crear_cliente
from services.reporte_drive_service import ReporteDriveService
from services.respaldo_service import RespaldoService
from services.cuenta_service import CuentaService
from services.dispositivo_service import DispositivoService
from services.precio_service import PrecioService
from services.usuario_service import UsuarioService
from services.vendedor_service import VendedorService
from services.venta_service import VentaService
from utils.limitador import Limitador
from utils.limites import PETICIONES_INICIO_POR_MINUTO
from utils.manejador_errores import registrar_manejadores

API_PREFIX = "/api"
MAX_BYTES_CUERPO = 2 * 1024 * 1024 + 64 * 1024  # foto del comprobante (2 MB) + margen; un lote pesa pocos KB


def create_app(settings: Settings | None = None, db=None, servicios: dict | None = None) -> Flask:
    """Ensambla las piezas. Las pruebas pasan una base falsa (`db`) y servicios en memoria."""
    settings = settings or Settings.from_env()
    db = db or Database(settings.database_url)
    auditoria = AuditoriaService(db)
    precios = PrecioService(db)
    cuentas = CuentaService(db)
    por_defecto = {
        "auth_service": AuthService(UsuarioService(db), DispositivoService(db), auditoria),
        "precio_service": precios,
        "cuenta_service": cuentas,
        "venta_service": VentaService(db, precios, cuentas, auditoria),
        "vendedor_service": VendedorService(UsuarioService(db), DispositivoService(db), auditoria),
    }
    if "comprobante_service" not in (servicios or {}):
        cliente_drive = None
        if settings.drive_client_id and settings.drive_client_secret and settings.drive_refresh_token:
            cliente_drive = crear_cliente(settings.drive_client_id, settings.drive_client_secret,
                                          settings.drive_refresh_token)
        por_defecto["comprobante_service"] = ComprobanteService(db, cliente_drive)
        if cliente_drive is not None:
            por_defecto["reporte_drive_service"] = ReporteDriveService(db, cliente_drive)
            por_defecto["respaldo_service"] = RespaldoService(db, cliente_drive)
    servicios = {**por_defecto, **(servicios or {})}

    app = Flask(__name__)
    app.config["MAX_CONTENT_LENGTH"] = MAX_BYTES_CUERPO
    app.extensions["db"] = db
    app.extensions.update(servicios)
    app.extensions["limitador_inicio"] = Limitador(PETICIONES_INICIO_POR_MINUTO, 60)

    CORS(app, resources={rf"{API_PREFIX}/*": {"origins": list(settings.cors_origins)}})
    registrar_manejadores(app)

    @app.after_request
    def cabeceras(respuesta):
        respuesta.headers.setdefault("X-Content-Type-Options", "nosniff")
        if respuesta.mimetype == "application/json":
            respuesta.headers.setdefault("Cache-Control", "no-store")  # datos de sesión: nunca en cachés
        return respuesta

    cambian_datos = tuple(f"{API_PREFIX}/{r}" for r in ("ventas", "precio", "cuenta", "vendedores"))

    @app.after_request
    def respaldar_cambios(respuesta):
        respaldo = app.extensions.get("respaldo_service")
        if (respaldo and request.method in ("POST", "PUT") and respuesta.status_code < 400
                and request.path.startswith(cambian_datos)):
            respaldo.programar()
        return respuesta

    app.register_blueprint(health_bp, url_prefix=f"{API_PREFIX}/salud")
    app.register_blueprint(auth_bp, url_prefix=f"{API_PREFIX}/sesion")
    app.register_blueprint(precio_bp, url_prefix=f"{API_PREFIX}/precio")
    app.register_blueprint(cuenta_bp, url_prefix=f"{API_PREFIX}/cuenta")
    app.register_blueprint(configuracion_bp, url_prefix=f"{API_PREFIX}/configuracion")
    app.register_blueprint(ventas_bp, url_prefix=f"{API_PREFIX}/ventas")
    app.register_blueprint(vendedores_bp, url_prefix=f"{API_PREFIX}/vendedores")
    app.register_blueprint(reportes_bp, url_prefix=f"{API_PREFIX}/reportes")
    app.register_blueprint(comprobantes_bp, url_prefix=f"{API_PREFIX}/comprobantes")
    return app


if __name__ == "__main__":
    settings = Settings.from_env()
    create_app(settings).run(host="0.0.0.0", port=settings.port, debug=False)
