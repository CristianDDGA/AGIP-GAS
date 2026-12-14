"""Validaciones de entrada: lista blanca. Lo que no cumple se rechaza con 400.

Reglas tomadas de kuntur-ec (utils/validaciones.py): cédula con dígito verificador, textos sin caracteres
de control, enteros con rango explícito y JSON con profundidad limitada.
"""
from __future__ import annotations

import math
import re
import unicodedata
from datetime import date
from typing import Any

from utils import limites as L
from utils.excepciones import datos_invalidos

_CATEGORIAS_PROHIBIDAS = frozenset({"Cc", "Cs", "Co", "Cn"})  # control, sustitutos, privado, sin asignar
_PATRON_USUARIO = re.compile(rf"[a-z0-9_]{{{L.LARGO_USUARIO_MIN},{L.LARGO_USUARIO}}}")
_PATRON_UUID = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
_PATRON_FECHA = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}")
_PATRON_NUMERO_CUENTA = re.compile(r"[0-9]{6,30}")

_COEFICIENTES_CEDULA = (2, 1, 2, 1, 2, 1, 2, 1, 2)
_PROVINCIAS = frozenset(range(1, 25)) | {30}  # 01-24 provincias; 30 = ecuatorianos en el exterior


# ---------------------------------------------------------------- textos

def revisar_texto(valor: str, campo: str) -> None:
    """Rechaza caracteres de control (incluido NUL), que PostgreSQL no admite."""
    if any(unicodedata.category(c) in _CATEGORIAS_PROHIBIDAS for c in valor):
        raise datos_invalidos(f"El campo «{campo}» contiene caracteres no permitidos.")


def texto_obligatorio(datos: dict, campo: str, maximo: int, minimo: int = 1) -> str:
    valor = datos.get(campo)
    if not isinstance(valor, str):
        raise datos_invalidos(f"El campo «{campo}» es obligatorio y debe ser texto.")
    valor = valor.strip()
    if not minimo <= len(valor) <= maximo:
        raise datos_invalidos(f"El campo «{campo}» debe tener entre {minimo} y {maximo} caracteres.")
    revisar_texto(valor, campo)
    return valor


def usuario_valido(usuario: str) -> str:
    if not _PATRON_USUARIO.fullmatch(usuario):
        raise datos_invalidos(
            f"El usuario debe tener de {L.LARGO_USUARIO_MIN} a {L.LARGO_USUARIO} letras minúsculas, dígitos o _"
        )
    return usuario


def clave_valida(clave: str, minimo: int = 1) -> str:
    if not minimo <= len(clave) <= L.CLAVE_MAX:
        raise datos_invalidos(f"La clave debe tener entre {minimo} y {L.CLAVE_MAX} caracteres.")
    revisar_texto(clave, "clave")
    return clave


def clave_admin_valida(clave: str) -> str:
    return clave_valida(clave, minimo=L.CLAVE_ADMIN_MIN)


def nombre_dispositivo_valido(nombre: str) -> str:
    return nombre.strip()[: L.LARGO_NOMBRE_DISPOSITIVO] or "Sin nombre"


# ---------------------------------------------------------------- identificadores

def es_cedula(valor: str) -> bool:
    """Cédula ecuatoriana: 10 dígitos, provincia 01-24 (o 30), tercer dígito menor que 6 y dígito
    verificador correcto (módulo 10). No consulta al Registro Civil: no prueba que la persona exista."""
    if not re.fullmatch(rf"[0-9]{{{L.LARGO_CEDULA}}}", valor):
        return False
    digitos = [int(c) for c in valor]
    if int(valor[:2]) not in _PROVINCIAS or digitos[2] >= 6:
        return False
    suma = 0
    for digito, coeficiente in zip(digitos[:9], _COEFICIENTES_CEDULA):
        producto = digito * coeficiente
        suma += producto - 9 if producto > 9 else producto
    return (10 - suma % 10) % 10 == digitos[9]


def cedula(datos: dict, campo: str = "cedula") -> str:
    valor = texto_obligatorio(datos, campo, L.LARGO_CEDULA, minimo=L.LARGO_CEDULA)
    if not es_cedula(valor):
        raise datos_invalidos("La cédula no es válida: revise los 10 dígitos.")
    return valor


def id_venta(datos: dict, campo: str = "id") -> str:
    valor = datos.get(campo)
    if not isinstance(valor, str) or not _PATRON_UUID.fullmatch(valor):
        raise datos_invalidos(f"El campo «{campo}» debe ser un identificador UUID en minúsculas.")
    return valor


def sha256_valido(datos: dict, campo: str = "sha256") -> str:
    valor = datos.get(campo)
    if not isinstance(valor, str) or not re.fullmatch(r"[0-9a-f]{64}", valor):
        raise datos_invalidos(f"El campo «{campo}» debe ser un SHA-256 en minúsculas (64 caracteres).")
    return valor


def numero_cuenta(valor: str) -> str:
    if not _PATRON_NUMERO_CUENTA.fullmatch(valor):
        raise datos_invalidos("El número de cuenta debe tener de 6 a 30 dígitos.")
    return valor


# ---------------------------------------------------------------- números y fechas

def entero(datos: dict, campo: str, minimo: int, maximo: int) -> int:
    """Entero en un rango. Rechaza texto, decimales, booleanos y valores gigantes."""
    valor = datos.get(campo)
    if isinstance(valor, bool) or not isinstance(valor, int) or not minimo <= valor <= maximo:
        raise datos_invalidos(f"El campo «{campo}» es obligatorio y debe ser un entero entre {minimo} y {maximo}.")
    return valor


def identificador(valor: Any, campo: str = "id") -> int:
    if isinstance(valor, bool) or not isinstance(valor, int) or not 1 <= valor <= L.MAX_ID:
        raise datos_invalidos(f"El campo «{campo}» debe ser un identificador numérico válido.")
    return valor


def forma_de_pago(datos: dict, campo: str = "forma_pago") -> str:
    valor = datos.get(campo)
    if valor not in L.FORMAS_DE_PAGO:
        raise datos_invalidos(f"La forma de pago debe ser: {', '.join(L.FORMAS_DE_PAGO)}.")
    return valor


def fecha_iso(valor: Any, campo: str = "fecha") -> date:
    """Fecha AAAA-MM-DD estricta. Rechaza 01/12/2026, 2026-02-30 y similares."""
    if not isinstance(valor, str) or not _PATRON_FECHA.fullmatch(valor):
        raise datos_invalidos(f"El campo «{campo}» debe tener el formato AAAA-MM-DD.")
    try:
        return date.fromisoformat(valor)
    except ValueError:
        raise datos_invalidos(f"El campo «{campo}» no es una fecha real.") from None


def precio_centavos(datos: dict, campo: str = "precio_centavos") -> int:
    return entero(datos, campo, 1, L.PRECIO_CENTAVOS_MAX)


# ---------------------------------------------------------------- JSON completo

def revisar_json(valor: Any, campo: str = "cuerpo", nivel: int = 0) -> None:
    """Recorre todo el JSON recibido: textos sin control, números finitos y poca profundidad."""
    if nivel > L.MAX_PROFUNDIDAD_JSON:
        raise datos_invalidos("La estructura del JSON es demasiado profunda.")
    if isinstance(valor, str):
        revisar_texto(valor, campo)
    elif isinstance(valor, float) and not math.isfinite(valor):
        raise datos_invalidos(f"El campo «{campo}» debe ser un número finito.")
    elif isinstance(valor, dict):
        for clave, contenido in valor.items():
            revisar_texto(str(clave), campo)
            revisar_json(contenido, str(clave), nivel + 1)
    elif isinstance(valor, list):
        for contenido in valor:
            revisar_json(contenido, campo, nivel + 1)

_LETRAS_NOMBRE = re.compile(r"[^\W\d_]+(?:[ .'’-]+[^\W\d_]+)*")


def nombre_persona(datos: dict, campo: str = "nombre") -> str:
    """Nombre de persona: letras (con tildes y ñ), espacios, apóstrofes, puntos y guiones. Mín. 2 letras."""
    valor = texto_obligatorio(datos, campo, L.LARGO_NOMBRE, minimo=2)
    if not _LETRAS_NOMBRE.fullmatch(valor) or sum(c.isalpha() for c in valor) < 2:
        raise datos_invalidos(f"El campo «{campo}» solo admite letras, espacios, apóstrofes, puntos y guiones.")
    return valor


def pin_valido(datos: dict, campo: str = "pin") -> str:
    """PIN del vendedor: exactamente 6 dígitos."""
    valor = datos.get(campo)
    if not isinstance(valor, str) or not re.fullmatch(rf"[0-9]{{{L.LARGO_PIN}}}", valor):
        raise datos_invalidos(f"El PIN debe tener exactamente {L.LARGO_PIN} dígitos.")
    return valor
