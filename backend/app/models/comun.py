"""Piezas que comparten varios modelos."""
from datetime import datetime, timezone

from sqlalchemy.orm import Mapped, mapped_column

from ..extensiones import db


def ahora_utc():
    return datetime.now(timezone.utc)


def en_lista(columna, valores):
    """Texto SQL para limitar una columna a valores fijos."""
    return f"{columna} IN ({', '.join(repr(v) for v in valores)})"


class ConFechaDeCreacion:
    creado_en: Mapped[datetime] = mapped_column(db.DateTime(timezone=True), default=ahora_utc)
