"""Configuración desde variables de entorno.

En tu computadora van en backend/.env (Git lo ignora). En Render se definen en su panel,
y tienen prioridad sobre el archivo.
"""
from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

from dotenv import load_dotenv

RUTA_ENV = Path(__file__).resolve().parent / ".env"


class ConfigurationError(RuntimeError):
    """Falta una variable obligatoria o tiene un valor no válido."""


def url_de_postgres(url: str) -> str:
    """Adapta la dirección de Supabase: usa psycopg y exige cifrado."""
    for prefijo in ("postgres://", "postgresql://"):
        if url.startswith(prefijo):
            url = "postgresql://" + url[len(prefijo):]
    if "sslmode=" not in url:
        url += ("&" if "?" in url else "?") + "sslmode=require"
    return url


@dataclass(frozen=True)
class Settings:
    database_url: str
    cors_origins: tuple[str, ...]
    port: int
    drive_client_id: str = ""       # cliente OAuth «Aplicación de escritorio»
    drive_client_secret: str = ""
    drive_refresh_token: str = ""   # se obtiene una sola vez con scripts/autorizar_drive.py

    @classmethod
    def from_env(cls, env=None, leer_archivo: bool = True) -> "Settings":
        if env is None:
            if leer_archivo:
                load_dotenv(RUTA_ENV)  # no reemplaza variables que ya existan (las de Render mandan)
            env = os.environ

        url = (env.get("DATABASE_URL") or "").strip()
        if not url:
            # Sin base no hay nada que hacer: el servicio no arranca (en Render se ve en los logs)
            raise ConfigurationError("Falta DATABASE_URL (en backend/.env o en el panel de Render).")

        origenes = tuple(o.strip() for o in (env.get("CORS_ORIGINS") or "").split(",") if o.strip())
        if "*" in origenes:
            raise ConfigurationError("CORS_ORIGINS no admite '*': liste los orígenes del panel.")

        return cls(
            database_url=url_de_postgres(url),
            cors_origins=origenes,
            port=int(env.get("PORT") or "5000"),  # Render asigna PORT; en local, 5000
            drive_client_id=(env.get("GOOGLE_DRIVE_CLIENT_ID") or "").strip(),
            drive_client_secret=(env.get("GOOGLE_DRIVE_CLIENT_SECRET") or "").strip(),
            drive_refresh_token=(env.get("GOOGLE_DRIVE_REFRESH_TOKEN") or "").strip(),
        )
