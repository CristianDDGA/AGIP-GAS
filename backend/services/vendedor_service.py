"""Administración de vendedores: alta, lista, activar o desactivar y revocar teléfonos. Solo administrador."""
from __future__ import annotations

from collections.abc import Callable
from datetime import datetime, timezone

from models.usuario import Usuario
from utils.excepciones import ErrorNegocio
from utils.seguridad import hash_clave
from utils.validaciones import nombre_persona, pin_valido, texto_obligatorio, usuario_valido


def _ahora_utc() -> datetime:
    return datetime.now(timezone.utc)


class VendedorService:
    def __init__(self, usuarios, dispositivos, auditoria, ahora: Callable[[], datetime] = _ahora_utc):
        self._usuarios = usuarios
        self._dispositivos = dispositivos
        self._auditoria = auditoria
        self._ahora = ahora

    def crear(self, admin: Usuario, datos: dict) -> Usuario:
        usuario = usuario_valido(texto_obligatorio(datos, "usuario", 20, minimo=3))
        nombre = nombre_persona(datos)
        pin = pin_valido(datos)
        if self._usuarios.buscar_por_nombre(usuario) is not None:
            raise ErrorNegocio("conflicto", "Ese nombre de usuario ya existe", 409)
        vendedor = self._usuarios.crear(usuario, nombre, "vendedor", hash_clave(pin))
        self._auditoria.registrar(admin.id, "vendedor.creado", f"id={vendedor.id}")
        return vendedor

    def listar(self) -> list[Usuario]:
        return self._usuarios.listar_vendedores()

    def cambiar_estado(self, admin: Usuario, vendedor_id: int, activo: bool) -> Usuario:
        vendedor = self._buscar_vendedor(vendedor_id)
        self._usuarios.cambiar_activo(vendedor.id, activo)
        if not activo:  # al desactivar, también se cortan sus teléfonos
            self._dispositivos.revocar_de_usuario(vendedor.id, self._ahora())
        self._auditoria.registrar(admin.id, "vendedor.activo" if activo else "vendedor.desactivado", f"id={vendedor.id}")
        return self._usuarios.buscar_por_id(vendedor.id)

    def cambiar_nombre(self, admin: Usuario, vendedor_id: int, datos: dict) -> Usuario:
        vendedor = self._buscar_vendedor(vendedor_id)
        nombre = nombre_persona(datos)
        self._usuarios.cambiar_nombre(vendedor.id, nombre)
        self._auditoria.registrar(admin.id, "vendedor.renombrado", f"id={vendedor.id}")
        return self._usuarios.buscar_por_id(vendedor.id)

    def cambiar_pin(self, admin: Usuario, vendedor_id: int, datos: dict) -> int:
        """Pone un PIN nuevo (por ejemplo si el vendedor lo olvidó). Corta sus teléfonos y devuelve cuántos."""
        vendedor = self._buscar_vendedor(vendedor_id)
        pin = pin_valido(datos)
        self._usuarios.cambiar_clave(vendedor.id, hash_clave(pin))
        revocados = self._dispositivos.revocar_de_usuario(vendedor.id, self._ahora())
        self._auditoria.registrar(admin.id, "vendedor.pin", f"id={vendedor.id}")  # nunca se guarda el PIN
        return revocados

    def revocar_telefonos(self, admin: Usuario, vendedor_id: int) -> int:
        vendedor = self._buscar_vendedor(vendedor_id)
        revocados = self._dispositivos.revocar_de_usuario(vendedor.id, self._ahora())
        self._auditoria.registrar(admin.id, "vendedor.revocados", f"id={vendedor.id} n={revocados}")
        return revocados

    def _buscar_vendedor(self, vendedor_id: int) -> Usuario:
        usuario = self._usuarios.buscar_por_id(vendedor_id)
        if usuario is None or usuario.rol != "vendedor":
            raise ErrorNegocio("no_encontrado", "Vendedor no encontrado", 404)
        return usuario
