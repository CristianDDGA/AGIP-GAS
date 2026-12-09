from sqlalchemy.orm import Mapped, mapped_column

from ..extensiones import db
from .comun import ConFechaDeCreacion


class Auditoria(ConFechaDeCreacion, db.Model):
    """Quién hizo qué. No guarda cédulas, claves ni tokens."""
    __tablename__ = "auditoria"

    id: Mapped[int] = mapped_column(primary_key=True)
    usuario_id: Mapped[int | None] = mapped_column(db.ForeignKey("usuario.id"))
    accion: Mapped[str] = mapped_column(db.String(40), index=True)
    detalle: Mapped[str] = mapped_column(db.String(200), default="")
