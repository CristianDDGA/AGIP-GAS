from datetime import date, datetime

from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..extensiones import db
from ..limites import FILAS_POR_HOJA, FORMAS_DE_PAGO, MAX_TANQUES_POR_VENTA
from .comun import ahora_utc, en_lista


class Venta(db.Model):
    __tablename__ = "venta"
    __table_args__ = (
        db.UniqueConstraint("vendedor_id", "fecha", "hoja", "nro", name="uq_venta_fila"),
        db.CheckConstraint("hoja >= 1", name="hoja"),
        db.CheckConstraint(f"nro BETWEEN 1 AND {FILAS_POR_HOJA}", name="nro"),
        db.CheckConstraint(f"cantidad BETWEEN 1 AND {MAX_TANQUES_POR_VENTA}", name="cantidad"),
        db.CheckConstraint("precio_centavos > 0", name="precio"),
        db.CheckConstraint("total_centavos = precio_centavos * cantidad", name="total"),
        db.CheckConstraint(en_lista("forma_pago", FORMAS_DE_PAGO), name="forma_pago"),
        db.Index("ix_venta_fecha_vendedor", "fecha", "vendedor_id"),
    )

    # El identificador lo genera el teléfono: así reenviar no duplica
    id: Mapped[str] = mapped_column(db.String(64), primary_key=True)
    vendedor_id: Mapped[int] = mapped_column(db.ForeignKey("usuario.id"))
    dispositivo_id: Mapped[int | None] = mapped_column(db.ForeignKey("dispositivo.id"))  # vacío si vino por archivo
    fecha: Mapped[date]
    hoja: Mapped[int]
    nro: Mapped[int]
    cedula: Mapped[str] = mapped_column(db.String(10))
    cantidad: Mapped[int]
    precio_centavos: Mapped[int]
    total_centavos: Mapped[int]
    forma_pago: Mapped[str] = mapped_column(db.String(15))
    recibida_en: Mapped[datetime] = mapped_column(db.DateTime(timezone=True), default=ahora_utc)
    anulada_en: Mapped[datetime | None] = mapped_column(db.DateTime(timezone=True))
    requiere_revision: Mapped[bool] = mapped_column(default=False)

    vendedor = relationship("Usuario")
    comprobante = relationship("Comprobante", back_populates="venta", uselist=False)

    @property
    def anulada(self):
        return self.anulada_en is not None

    def __repr__(self):  # sin la cédula, para que no termine en los registros
        return f"<Venta {self.id}>"
