"""Aplicación VEPAGAS. Aquí solo se ensamblan las piezas."""
import os

from flask import Flask

from . import models  # noqa: F401  (registra las tablas)
from .config import cargar_configuracion
from .controllers import registrar_controladores
from .extensiones import activar_claves_foraneas, db, migrate
from .security.cabeceras import registrar_cabeceras
from .views.errores import registrar_errores

CARPETA_MIGRACIONES = os.path.join(os.path.dirname(os.path.dirname(__file__)), "migrations")


def crear_app(entorno=None, ajustes=None):
    app = Flask(__name__, template_folder="views/templates")
    app.config.from_object(cargar_configuracion(entorno))
    app.config.update(ajustes or {})
    os.makedirs(app.instance_path, exist_ok=True)

    db.init_app(app)
    migrate.init_app(app, db, directory=CARPETA_MIGRACIONES, render_as_batch=True)
    with app.app_context():
        activar_claves_foraneas(db.engine)

    registrar_controladores(app)
    registrar_cabeceras(app)
    registrar_errores(app)
    return app
