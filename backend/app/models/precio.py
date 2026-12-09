from sqlalchemy.orm import Mapped, mapped_column

from ..extensiones import db
from .comun import ConFechaDeCreacion


class Precio(ConFechaDeCreacion, db.Model):
    """Historial del precio oficial: el vigente es el más reciente."""
    __tablename__ = "precio"
    __table_args__ = (db.CheckConstraint("centavos > 0", name="positivo"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    centavos: Mapped[int]
    creado_por: Mapped[int | None] = mapped_column(db.ForeignKey("usuario.id"))
