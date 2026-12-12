"""Reglas de inicio de sesión: bloqueo tras fallos, tokens, cierre y alta de administradores.

No hace consultas por sí mismo: usa los servicios de cada tabla (usuarios, dispositivos, auditoria).
"""
from __future__ import annotations

from collections.abc import Callable
from datetime import datetime, timedelta, timezone

from models.dispositivo import Dispositivo
from models.usuario import Usuario
from utils.excepciones import ErrorNegocio, no_autenticado
from utils.limites import FALLOS_PARA_BLOQUEO, HORAS_SESION_ADMIN, MINUTOS_DE_BLOQUEO
from utils.seguridad import RESUMEN_FALSO, generar_token, hash_clave, huella_token, verificar_clave
from utils.validaciones import clave_admin_valida, usuario_valido


def _ahora_utc() -> datetime:
    return datetime.now(timezone.utc)


class AuthService:
    def __init__(self, usuarios, dispositivos, auditoria, ahora: Callable[[], datetime] = _ahora_utc):
        self._usuarios = usuarios
        self._dispositivos = dispositivos
        self._auditoria = auditoria
        self._ahora = ahora

    def iniciar(self, nombre_usuario: str, clave: str, nombre_dispositivo: str) -> tuple[str, Usuario]:
        """Devuelve (token, usuario). El token solo se entrega aquí; la base guarda su huella."""
        ahora = self._ahora()
        usuario = self._usuarios.buscar_por_nombre(nombre_usuario)

        if usuario is None:
            verificar_clave(RESUMEN_FALSO, clave)  # mismo tiempo que con una cuenta real
            self._auditoria.registrar(None, "sesion.fallo", "usuario desconocido")
            raise _credenciales_incorrectas()

        if usuario.bloqueado_hasta and usuario.bloqueado_hasta > ahora:
            self._auditoria.registrar(usuario.id, "sesion.bloqueada")
            raise _cuenta_bloqueada()

        if not usuario.activo or not verificar_clave(usuario.clave_hash, clave):
            self._registrar_fallo(usuario, ahora)
            raise _credenciales_incorrectas()

        self._usuarios.registrar_fallos(usuario.id, 0, None)
        token = generar_token()
        expira_en = ahora + timedelta(hours=HORAS_SESION_ADMIN) if usuario.rol == "admin" else None
        self._dispositivos.crear(usuario.id, nombre_dispositivo, huella_token(token), expira_en)
        self._auditoria.registrar(usuario.id, "sesion.inicio")
        return token, usuario

    def _registrar_fallo(self, usuario: Usuario, ahora: datetime) -> None:
        intentos = usuario.intentos_fallidos + 1
        if intentos >= FALLOS_PARA_BLOQUEO:
            self._usuarios.registrar_fallos(usuario.id, 0, ahora + timedelta(minutes=MINUTOS_DE_BLOQUEO))
            self._auditoria.registrar(usuario.id, "sesion.bloqueo")
        else:
            self._usuarios.registrar_fallos(usuario.id, intentos, None)
            self._auditoria.registrar(usuario.id, "sesion.fallo")

    def validar(self, token: str) -> tuple[Usuario, Dispositivo]:
        """Devuelve (usuario, dispositivo) si el token sirve; si no, 401."""
        dispositivo = self._dispositivos.buscar_por_huella(huella_token(token))
        if dispositivo is None or dispositivo.revocado_en is not None:
            raise no_autenticado()
        if dispositivo.expira_en and dispositivo.expira_en <= self._ahora():
            raise no_autenticado()
        usuario = self._usuarios.buscar_por_id(dispositivo.usuario_id)
        if usuario is None or not usuario.activo:
            raise no_autenticado()
        return usuario, dispositivo

    def cerrar(self, dispositivo: Dispositivo) -> None:
        self._dispositivos.revocar(dispositivo.id, self._ahora())
        self._auditoria.registrar(dispositivo.usuario_id, "sesion.cierre")

    def crear_admin(self, nombre_usuario: str, clave: str, nombre: str = "Administrador") -> Usuario:
        usuario_valido(nombre_usuario)
        clave_admin_valida(clave)
        if self._usuarios.buscar_por_nombre(nombre_usuario) is not None:
            raise ErrorNegocio("datos_invalidos", "Ese usuario ya existe", 400)
        admin = self._usuarios.crear(nombre_usuario, nombre, "admin", hash_clave(clave))
        self._auditoria.registrar(admin.id, "admin.creado")
        return admin


def _credenciales_incorrectas() -> ErrorNegocio:
    return ErrorNegocio("no_autenticado", "Usuario o clave incorrectos", 401)


def _cuenta_bloqueada() -> ErrorNegocio:
    return ErrorNegocio(
        "demasiados_intentos",
        f"Demasiados intentos. Espera {MINUTOS_DE_BLOQUEO} minutos",
        429,
        retry_after=MINUTOS_DE_BLOQUEO * 60,
    )
