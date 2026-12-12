"""Tabla `usuarios`."""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime


@dataclass(frozen=True)
class Usuario:
    id: int
    usuario: str
    nombre: str
    rol: str
    clave_hash: str
    activo: bool
    intentos_fallidos: int
    bloqueado_hasta: datetime | None

    @classmethod
    def from_row(cls, fila: dict) -> "Usuario":
        return cls(**{campo: fila[campo] for campo in cls.__dataclass_fields__})

    def __repr__(self) -> str:  # sin la clave en los registros
        return f"<Usuario {self.usuario} {self.rol}>"
