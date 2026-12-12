"""Errores de negocio. Los servicios los lanzan; manejador_errores.py los convierte en JSON."""


class ErrorNegocio(Exception):
    """Error esperado: lleva un código corto, un mensaje para el usuario y el estado HTTP."""

    def __init__(self, codigo: str, mensaje: str, estado: int, retry_after: int | None = None):
        super().__init__(mensaje)
        self.codigo = codigo
        self.mensaje = mensaje
        self.estado = estado
        self.retry_after = retry_after


class ServicioNoDisponible(Exception):
    """La base de datos no responde. Se responde 503 con Retry-After."""

    def __init__(self, reintentar_en: int = 5):
        super().__init__("Base de datos no disponible")
        self.reintentar_en = reintentar_en


def datos_invalidos(mensaje: str) -> ErrorNegocio:
    return ErrorNegocio("datos_invalidos", mensaje, 400)


def no_autenticado(mensaje: str = "Sesión no válida") -> ErrorNegocio:
    return ErrorNegocio("no_autenticado", mensaje, 401)


def sin_permiso() -> ErrorNegocio:
    return ErrorNegocio("sin_permiso", "No tienes permiso para esta acción", 403)


class ValidationError(ErrorNegocio):
    """Dato que no cumple una regla del negocio (400). Se usa en la lógica de ventas."""

    def __init__(self, mensaje: str):
        super().__init__("datos_invalidos", mensaje, 400)
