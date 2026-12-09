from datetime import datetime

from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..extensiones import db
from .comun import ConFechaDeCreacion


class Dispositivo(ConFechaDeCreacion, db.Model):
    """Teléfono registrado. Su token se puede revocar sin afectar a otros."""
    __tablename__ = "dispositivo"

    id: Mapped[int] = mapped_column(primary_key=True)
    usuario_id: Mapped[int] = mapped_column(db.ForeignKey("usuario.id"), index=True)
    nombre: Mapped[str] = mapped_column(db.String(60))
    token_hash: Mapped[str] = mapped_column(db.String(64), unique=True)
    ultimo_envio: Mapped[datetime | None] = mapped_column(db.DateTime(timezone=True))
    revocado_en: Mapped[datetime | None] = mapped_column(db.DateTime(timezone=True))

    usuario = relationship("Usuario")
