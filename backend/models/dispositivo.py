"""Tabla `dispositivos`: cada sesión de un teléfono o navegador."""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime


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
        return cls(**{campo: fila[campo] for campo in cls.__dataclass_fields__})

    def __repr__(self) -> str:  # sin el token ni su huella
        return f"<Dispositivo {self.id} usuario={self.usuario_id}>"
