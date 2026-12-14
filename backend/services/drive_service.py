"""Google Drive: guarda las fotos de los comprobantes en la cuenta del administrador.

Permiso `drive.file`: la aplicación solo ve los archivos que ella misma crea.
Sin token configurado, el cliente no existe y las fotos quedan pendientes en la base.
"""
from __future__ import annotations

import json
import uuid

from google.auth.transport.requests import AuthorizedSession
from google.oauth2.credentials import Credentials

ALCANCE = "https://www.googleapis.com/auth/drive.file"
TOKEN_URI = "https://oauth2.googleapis.com/token"
API = "https://www.googleapis.com/drive/v3"
SUBIDA = "https://www.googleapis.com/upload/drive/v3/files"
NOMBRE_CARPETA = "AGIP-GAS Comprobantes"
MIME_CARPETA = "application/vnd.google-apps.folder"
TIEMPO_ESPERA_SEGUNDOS = 30


class ClienteDrive:
    """Habla con la API de Drive. `sesion` es una sesión HTTP autorizada (o una falsa en las pruebas)."""

    def __init__(self, sesion):
        self._sesion = sesion
        self._carpeta_id: str | None = None

    def carpeta(self) -> str:
        if self._carpeta_id is None:
            respuesta = self._sesion.get(
                f"{API}/files",
                params={"q": f"name = '{NOMBRE_CARPETA}' and mimeType = '{MIME_CARPETA}' and trashed = false",
                        "fields": "files(id)"},
                timeout=TIEMPO_ESPERA_SEGUNDOS,
            )
            respuesta.raise_for_status()
            existentes = respuesta.json().get("files", [])
            if existentes:
                self._carpeta_id = existentes[0]["id"]
            else:
                creada = self._sesion.post(
                    f"{API}/files", json={"name": NOMBRE_CARPETA, "mimeType": MIME_CARPETA},
                    params={"fields": "id"}, timeout=TIEMPO_ESPERA_SEGUNDOS,
                )
                creada.raise_for_status()
                self._carpeta_id = creada.json()["id"]
        return self._carpeta_id

    def subir(self, nombre: str, contenido: bytes, mime: str = "image/jpeg") -> str:
        """Sube un archivo a la carpeta del sistema (subida multipart). Devuelve el id de Drive."""
        frontera = uuid.uuid4().hex
        metadatos = json.dumps({"name": nombre, "parents": [self.carpeta()]})
        cuerpo = (
            f"--{frontera}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n{metadatos}\r\n"
            f"--{frontera}\r\nContent-Type: {mime}\r\n\r\n"
        ).encode("utf-8") + contenido + f"\r\n--{frontera}--".encode("utf-8")
        respuesta = self._sesion.post(
            SUBIDA, params={"uploadType": "multipart", "fields": "id"}, data=cuerpo,
            headers={"Content-Type": f"multipart/related; boundary={frontera}"},
            timeout=TIEMPO_ESPERA_SEGUNDOS,
        )
        respuesta.raise_for_status()
        return respuesta.json()["id"]


def crear_cliente(client_id: str, client_secret: str, refresh_token: str) -> ClienteDrive:
    """No hace ninguna llamada de red: el token se renueva la primera vez que se usa."""
    credenciales = Credentials(
        None, refresh_token=refresh_token, token_uri=TOKEN_URI,
        client_id=client_id, client_secret=client_secret, scopes=[ALCANCE],
    )
    return ClienteDrive(AuthorizedSession(credenciales))
