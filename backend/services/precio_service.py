"""Tabla `precios`: historial del precio oficial. Se agrega un precio nuevo; nunca se edita."""
from __future__ import annotations

from datetime import date, datetime, time, timedelta

from database import Database
from utils.reloj import ECUADOR, ahora_ecuador


class PrecioService:
    def __init__(self, db: Database):
        self._db = db

    def vigente_en(self, cur, fecha: date) -> int | None:
        """Precio que regía al final de `fecha`. Se llama dentro de la transacción de la venta."""
        hasta = datetime.combine(fecha + timedelta(days=1), time.min, tzinfo=ECUADOR)
        cur.execute(
            "SELECT precio_centavos FROM precios WHERE vigente_desde < %s "
            "ORDER BY vigente_desde DESC, id DESC LIMIT 1",
            (hasta,),
        )
        fila = cur.fetchone()
        return fila["precio_centavos"] if fila else None

    def vigente(self) -> int | None:
        with self._db.transaccion() as cur:
            return self.vigente_en(cur, ahora_ecuador().date())

    def cambiar(self, admin_id: int, precio_centavos: int) -> None:
        with self._db.transaccion() as cur:
            cur.execute(
                "INSERT INTO precios (precio_centavos, vigente_desde, creado_por) VALUES (%s, now(), %s)",
                (precio_centavos, admin_id),
            )

    def historial(self, limite: int = 50) -> list[dict]:
        """Cambios de precio, del más reciente al más antiguo. Solo lectura: un precio nunca se edita."""
        with self._db.transaccion() as cur:
            cur.execute(
                "SELECT precio_centavos, vigente_desde FROM precios "
                "ORDER BY vigente_desde DESC, id DESC LIMIT %s",
                (limite,),
            )
            return [
                {"precio_centavos": fila["precio_centavos"], "vigente_desde": fila["vigente_desde"].astimezone(ECUADOR).isoformat()}
                for fila in cur.fetchall()
            ]
