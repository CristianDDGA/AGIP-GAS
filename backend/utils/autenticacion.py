"""Decoradores de acceso. Denegar por defecto: una ruta sin decorador de acceso no debe existir."""
from __future__ import annotations

from functools import wraps

from flask import current_app, g, request

from utils.excepciones import no_autenticado, sin_permiso
from services.sesion_service import SesionService


def token_requerido(vista):
    @wraps(vista)
    def envoltorio(*args, **kwargs):
        encabezado = request.headers.get("Authorization", "")
        if not encabezado.startswith("Bearer "):
            raise no_autenticado()
        servicio: SesionService = current_app.extensions["sesion_service"]
        g.usuario, g.dispositivo = servicio.validar(encabezado[len("Bearer "):].strip())
        return vista(*args, **kwargs)

    return envoltorio


def rol_requerido(*roles: str):
    def decorador(vista):
        @token_requerido
        @wraps(vista)
        def envoltorio(*args, **kwargs):
            if g.usuario.rol not in roles:
                raise sin_permiso()
            return vista(*args, **kwargs)

        return envoltorio

    return decorador

