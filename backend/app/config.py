"""Configuración por entorno. Los secretos llegan por variables de entorno."""
import os

ENTORNOS = ("desarrollo", "pruebas", "produccion")


def url_de_postgres(url):
    """Adapta la dirección que entrega Supabase: usa psycopg y exige cifrado."""
    for prefijo in ("postgres://", "postgresql://"):
        if url.startswith(prefijo):
            url = "postgresql+psycopg://" + url[len(prefijo):]
    if url.startswith("postgresql+psycopg://") and "sslmode=" not in url:
        url += ("&" if "?" in url else "?") + "sslmode=require"
    return url


class Base:
    TESTING = False
    DEBUG = False
    SECRET_KEY = None
    SQLALCHEMY_DATABASE_URI = None
    SQLALCHEMY_ENGINE_OPTIONS = {"pool_pre_ping": True}
    MAX_CONTENT_LENGTH = 2 * 1024 * 1024
    SESSION_COOKIE_HTTPONLY = True
    SESSION_COOKIE_SAMESITE = "Lax"
    SESSION_COOKIE_SECURE = True


class Desarrollo(Base):
    DEBUG = True
    SECRET_KEY = "solo-para-desarrollo"
    SESSION_COOKIE_SECURE = False  # en local no hay HTTPS
    SQLALCHEMY_DATABASE_URI = "sqlite:///vepagas.sqlite3"  # en la carpeta instance/


class Pruebas(Base):
    TESTING = True
    SECRET_KEY = "solo-para-pruebas"
    SQLALCHEMY_DATABASE_URI = "sqlite://"  # en memoria


class Produccion(Base):
    def __init__(self):
        faltan = [v for v in ("SECRET_KEY", "DATABASE_URL") if not os.environ.get(v)]
        if faltan:
            raise RuntimeError("Faltan variables de entorno: " + ", ".join(faltan))
        self.SECRET_KEY = os.environ["SECRET_KEY"]
        self.SQLALCHEMY_DATABASE_URI = url_de_postgres(os.environ["DATABASE_URL"])


def cargar_configuracion(entorno=None):
    # Si no se indica nada se asume producción: el modo seguro es el predeterminado
    entorno = entorno or os.environ.get("APP_ENTORNO", "produccion")
    if entorno not in ENTORNOS:
        raise ValueError(f"Entorno desconocido: {entorno}")
    return {"desarrollo": Desarrollo, "pruebas": Pruebas, "produccion": Produccion}[entorno]()
