"""Google Drive: comprobantes y reportes en la cuenta del administrador.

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
        self._carpetas: dict[tuple[str, str], str] = {}

    def carpeta_por_nombre(self, nombre: str, padre_id: str | None = None) -> str:
        """Id de una carpeta por nombre, dentro de `padre_id` (o en la raíz). La crea si no existe."""
        clave = (nombre, padre_id or "root")
        if clave in self._carpetas:
            return self._carpetas[clave]
        en_padre = f" and '{padre_id or 'root'}' in parents"
        respuesta = self._sesion.get(
            f"{API}/files",
            params={"q": f"name = '{nombre}' and mimeType = '{MIME_CARPETA}' and trashed = false{en_padre}",
                    "fields": "files(id)"},
            timeout=TIEMPO_ESPERA_SEGUNDOS,
        )
        respuesta.raise_for_status()
        existentes = respuesta.json().get("files", [])
        if existentes:
            carpeta_id = existentes[0]["id"]
        else:
            cuerpo = {"name": nombre, "mimeType": MIME_CARPETA}
            if padre_id:
                cuerpo["parents"] = [padre_id]
            creada = self._sesion.post(f"{API}/files", json=cuerpo, params={"fields": "id"},
                                       timeout=TIEMPO_ESPERA_SEGUNDOS)
            creada.raise_for_status()
            carpeta_id = creada.json()["id"]
        self._carpetas[clave] = carpeta_id
        return carpeta_id

    def carpeta(self) -> str:
        """Carpeta de los comprobantes (se mantiene por compatibilidad)."""
        return self.carpeta_por_nombre(NOMBRE_CARPETA)

    def subir(self, nombre: str, contenido: bytes, mime: str = "image/jpeg", carpeta_id: str | None = None) -> str:
        """Sube un archivo nuevo (subida multipart). Devuelve el id de Drive."""
        frontera = uuid.uuid4().hex
        destino = carpeta_id or self.carpeta()
        metadatos = json.dumps({"name": nombre, "parents": [destino]})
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

    def subir_o_reemplazar(self, nombre: str, contenido: bytes, carpeta_id: str, mime: str = "application/pdf") -> str:
        """Si ya hay un archivo con ese nombre en la carpeta, reemplaza su contenido; si no, lo crea."""
        respuesta = self._sesion.get(
            f"{API}/files",
            params={"q": f"name = '{nombre}' and '{carpeta_id}' in parents and trashed = false",
                    "fields": "files(id)"},
            timeout=TIEMPO_ESPERA_SEGUNDOS,
        )
        respuesta.raise_for_status()
        existentes = respuesta.json().get("files", [])
        if not existentes:
            return self.subir(nombre, contenido, mime=mime, carpeta_id=carpeta_id)
        archivo_id = existentes[0]["id"]
        actualizado = self._sesion.patch(
            f"{SUBIDA}/{archivo_id}", params={"uploadType": "media", "fields": "id"}, data=contenido,
            headers={"Content-Type": mime}, timeout=TIEMPO_ESPERA_SEGUNDOS,
        )
        actualizado.raise_for_status()
        return archivo_id


def crear_cliente(client_id: str, client_secret: str, refresh_token: str) -> ClienteDrive:
    """No hace ninguna llamada de red: el token se renueva la primera vez que se usa."""
    credenciales = Credentials(
        None, refresh_token=refresh_token, token_uri=TOKEN_URI,
        client_id=client_id, client_secret=client_secret, scopes=[ALCANCE],
    )
    return ClienteDrive(AuthorizedSession(credenciales))
