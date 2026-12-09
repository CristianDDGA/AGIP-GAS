"""Controladores: reciben la petición, comprueban permisos y delegan. Sin reglas ni consultas."""
from . import salud


def registrar_controladores(app):
    app.register_blueprint(salud.bp)
