from datetime import datetime

from sqlalchemy.orm import Mapped, mapped_column

from ..extensiones import db
from ..limites import ROLES
from .comun import ConFechaDeCreacion, en_lista


class Usuario(ConFechaDeCreacion, db.Model):
    __tablename__ = "usuario"
    __table_args__ = (db.CheckConstraint(en_lista("rol", ROLES), name="rol"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    usuario: Mapped[str] = mapped_column(db.String(20), unique=True)
    nombre: Mapped[str] = mapped_column(db.String(60))
    rol: Mapped[str] = mapped_column(db.String(10))
    clave_hash: Mapped[str] = mapped_column(db.String(255))  # nunca la clave en texto
    activo: Mapped[bool] = mapped_column(default=True)
    intentos_fallidos: Mapped[int] = mapped_column(default=0)
    bloqueado_hasta: Mapped[datetime | None] = mapped_column(db.DateTime(timezone=True))

    def __repr__(self):
        return f"<Usuario {self.usuario} {self.rol}>"
