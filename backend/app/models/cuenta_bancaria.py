from sqlalchemy.orm import Mapped, mapped_column

from ..extensiones import db
from ..limites import TIPOS_DE_CUENTA
from .comun import ConFechaDeCreacion, en_lista


class CuentaBancaria(ConFechaDeCreacion, db.Model):
    """Historial de la cuenta para transferencias: la vigente es la más reciente."""
    __tablename__ = "cuenta_bancaria"
    __table_args__ = (db.CheckConstraint(en_lista("tipo", TIPOS_DE_CUENTA), name="tipo"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    banco: Mapped[str] = mapped_column(db.String(60))
    tipo: Mapped[str] = mapped_column(db.String(10))
    numero: Mapped[str] = mapped_column(db.String(20))
    titular: Mapped[str] = mapped_column(db.String(60))
    creado_por: Mapped[int] = mapped_column(db.ForeignKey("usuario.id"))
