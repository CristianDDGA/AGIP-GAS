"""Extensiones compartidas. Se crean aquí para evitar importaciones circulares."""
from flask_migrate import Migrate
from flask_sqlalchemy import SQLAlchemy
from sqlalchemy import MetaData, event
from sqlalchemy.orm import DeclarativeBase


class Base(DeclarativeBase):
    # Nombres estables para índices y restricciones: las migraciones los necesitan
    metadata = MetaData(naming_convention={
        "ix": "ix_%(column_0_label)s",
        "uq": "uq_%(table_name)s_%(column_0_name)s",
        "ck": "ck_%(table_name)s_%(constraint_name)s",
        "fk": "fk_%(table_name)s_%(column_0_name)s_%(referred_table_name)s",
        "pk": "pk_%(table_name)s",
    })


db = SQLAlchemy(model_class=Base)
migrate = Migrate()


def activar_claves_foraneas(motor):
    """SQLite las ignora si no se activan en cada conexión."""
    if motor.dialect.name != "sqlite":
        return

    @event.listens_for(motor, "connect")
    def activar(conexion, _registro):
        conexion.execute("PRAGMA foreign_keys=ON")
