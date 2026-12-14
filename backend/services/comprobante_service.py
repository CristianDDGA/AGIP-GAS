"""Comprobantes: sube a Drive las fotos que están pendientes. Si Drive falla, la foto queda en la base."""
from __future__ import annotations

import logging

logger = logging.getLogger(__name__)


class ComprobanteService:
    def __init__(self, db, drive=None):
        self._db = db
        self._drive = drive  # ClienteDrive o None si no hay token configurado

    def listar(self, desde, hasta) -> list[dict]:
        """Comprobantes de un rango. No trae la foto: solo su estado y si todavía está en la base."""
        with self._db.transaccion() as cur:
            cur.execute(
                "SELECT c.venta_id, v.fecha_venta, v.vendedor_id, r.cedula, v.total_centavos, "
                "c.estado, c.drive_id, (c.contenido IS NOT NULL) AS tiene_foto, "
                "(v.anulada_en IS NOT NULL) AS anulada "
                "FROM comprobantes c JOIN ventas v ON v.id = c.venta_id "
                "JOIN registros_diarios r ON r.id = v.registro_id "
                "WHERE v.fecha_venta BETWEEN %s AND %s ORDER BY v.fecha_venta DESC, c.creado_en DESC",
                (desde, hasta),
            )
            return [
                {**fila, "fecha_venta": fila["fecha_venta"].isoformat()}
                for fila in cur.fetchall()
            ]

    def imagen(self, venta_id: str) -> bytes | None:
        """La foto mientras está en la base; None si ya se copió a Google Drive."""
        with self._db.transaccion() as cur:
            cur.execute("SELECT contenido FROM comprobantes WHERE venta_id = %s", (venta_id,))
            fila = cur.fetchone()
        if fila is None or fila["contenido"] is None:
            return None
        return bytes(fila["contenido"])

    def subir(self, venta_id: str) -> str:
        """Devuelve 'subido', 'pendiente', 'ya_subido' o 'sin_drive'."""
        if self._drive is None:
            return "sin_drive"
        with self._db.transaccion() as cur:
            cur.execute(
                "SELECT v.fecha_venta, c.contenido, c.estado FROM comprobantes c "
                "JOIN ventas v ON v.id = c.venta_id WHERE c.venta_id = %s",
                (venta_id,),
            )
            fila = cur.fetchone()
        if fila is None or fila["contenido"] is None:
            return "ya_subido" if fila and fila["estado"] == "subido" else "pendiente"
        nombre = f"comprobante_{fila['fecha_venta'].isoformat()}_{venta_id}.jpg"
        try:
            drive_id = self._drive.subir(nombre, bytes(fila["contenido"]))
        except Exception as error:  # noqa: BLE001 - cualquier fallo de red o de Google deja la foto pendiente
            logger.warning("Comprobante pendiente en Drive: %s", type(error).__name__)
            return "pendiente"
        with self._db.transaccion() as cur:
            cur.execute(
                "UPDATE comprobantes SET estado = 'subido', drive_id = %s, contenido = NULL "
                "WHERE venta_id = %s AND estado = 'pendiente'",
                (drive_id, venta_id),
            )
        return "subido"

    def reintentar_pendientes(self, limite: int = 20) -> dict:
        """Intenta subir las fotos pendientes. Devuelve cuántas subieron y cuántas siguen pendientes."""
        with self._db.transaccion() as cur:
            cur.execute(
                "SELECT venta_id FROM comprobantes WHERE estado = 'pendiente' AND contenido IS NOT NULL "
                "ORDER BY creado_en LIMIT %s",
                (limite,),
            )
            ids = [fila["venta_id"] for fila in cur.fetchall()]
        subidos = sum(self.subir(venta_id) == "subido" for venta_id in ids)
        return {"subidos": subidos, "pendientes": len(ids) - subidos}
