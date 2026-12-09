"""Formato de las respuestas JSON."""


def estado_de_salud():
    return {"estado": "ok"}


def error(mensaje):
    return {"error": mensaje}
