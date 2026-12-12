"""Modelos: lo que representa cada fila. No conocen SQL ni HTTP."""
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
        return cls(**{c: fila[c] for c in cls.__dataclass_fields__})

    def __repr__(self) -> str:  # sin la clave en los registros
        return f"<Usuario {self.usuario} {self.rol}>"


@dataclass(frozen=True)
class Dispositivo:
    id: int
    usuario_id: int
    nombre: str
    token_huella: str
    expira_en: datetime | None
    revocado_en: datetime | None

    @classmethod
    def from_row(cls, fila: dict) -> "Dispositivo":
        return cls(**{c: fila[c] for c in cls.__dataclass_fields__})

    def __repr__(self) -> str:  # sin el token ni su huella
        return f"<Dispositivo {self.id} usuario={self.usuario_id}>"
