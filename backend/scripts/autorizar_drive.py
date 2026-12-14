"""Autoriza una sola vez el acceso a Google Drive y guarda el token en backend/.env.

Se abre el navegador: inicia sesión con la cuenta del administrador y acepta el permiso.
El token no se muestra en pantalla; queda escrito en la línea GOOGLE_DRIVE_REFRESH_TOKEN de .env.

    .\\.venv\\Scripts\\python.exe scripts\\autorizar_drive.py
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from dotenv import dotenv_values  # noqa: E402
from google_auth_oauthlib.flow import InstalledAppFlow  # noqa: E402

from config import RUTA_ENV  # noqa: E402
from services.drive_service import ALCANCE  # noqa: E402

CLAVE = "GOOGLE_DRIVE_REFRESH_TOKEN"


def guardar_en_env(token: str) -> None:
    lineas = RUTA_ENV.read_text(encoding="utf-8").splitlines() if RUTA_ENV.exists() else []
    nueva = f"{CLAVE}={token}"
    if any(linea.startswith(f"{CLAVE}=") for linea in lineas):
        lineas = [nueva if linea.startswith(f"{CLAVE}=") else linea for linea in lineas]
    else:
        lineas.append(nueva)
    RUTA_ENV.write_text("\n".join(lineas) + "\n", encoding="utf-8")


def main() -> int:
    valores = dotenv_values(RUTA_ENV)
    cliente_id = (valores.get("GOOGLE_DRIVE_CLIENT_ID") or "").strip()
    cliente_secreto = (valores.get("GOOGLE_DRIVE_CLIENT_SECRET") or "").strip()
    if not cliente_id or not cliente_secreto:
        print("Faltan GOOGLE_DRIVE_CLIENT_ID o GOOGLE_DRIVE_CLIENT_SECRET en backend/.env.")
        return 1
    configuracion = {"installed": {
        "client_id": cliente_id, "client_secret": cliente_secreto,
        "auth_uri": "https://accounts.google.com/o/oauth2/auth",
        "token_uri": "https://oauth2.googleapis.com/token",
        "redirect_uris": ["http://localhost"],
    }}
    flujo = InstalledAppFlow.from_client_config(configuracion, [ALCANCE])
    credenciales = flujo.run_local_server(port=0, access_type="offline", prompt="consent")
    if not credenciales.refresh_token:
        print("Google no devolvió un token de larga duración. Vuelve a intentarlo.")
        return 1
    guardar_en_env(credenciales.refresh_token)
    print("Autorización lista. El token quedó guardado en backend/.env.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
