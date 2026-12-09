from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..extensiones import db
from .comun import ConFechaDeCreacion


class Comprobante(ConFechaDeCreacion, db.Model):
    """La foto queda en la base de datos hasta confirmar su copia en Drive."""
    __tablename__ = "comprobante"
    __table_args__ = (db.CheckConstraint("contenido IS NOT NULL OR drive_id IS NOT NULL", name="ubicacion"),)

    venta_id: Mapped[str] = mapped_column(db.ForeignKey("venta.id"), primary_key=True)
    contenido: Mapped[bytes | None] = mapped_column(db.LargeBinary, deferred=True)
    drive_id: Mapped[str | None] = mapped_column(db.String(128))

    venta = relationship("Venta", back_populates="comprobante")
