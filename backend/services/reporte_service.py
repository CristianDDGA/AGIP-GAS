"""Reportes: arma las hojas de registro (una por vendedor, fecha y número de hoja) desde la base."""
from __future__ import annotations

from collections import OrderedDict
from datetime import date

from database import Database
from utils.hoja_pdf import FilaHoja, HojaImpresa


class ReporteService:
    def __init__(self, db: Database):
        self._db = db

    def hojas(self, desde: date, hasta: date, vendedor_id: int | None = None) -> list[HojaImpresa]:
        """Hojas del rango. Con `vendedor_id`, solo las de ese vendedor (lo usa el vendedor para imprimir las suyas)."""
        with self._db.transaccion() as cur:
            cur.execute(
                "SELECT r.fecha, r.vendedor_id, u.nombre AS vendedor, r.hoja, r.fila, r.cedula, r.tanques, "
                "COALESCE(SUM(v.total_centavos) FILTER (WHERE v.anulada_en IS NULL), 0) AS total_centavos "
                "FROM registros_diarios r "
                "JOIN usuarios u ON u.id = r.vendedor_id "
                "LEFT JOIN ventas v ON v.registro_id = r.id "
                "WHERE r.fecha BETWEEN %s AND %s AND (%s::bigint IS NULL OR r.vendedor_id = %s) "
                "GROUP BY r.id, u.nombre "
                "ORDER BY r.fecha, r.vendedor_id, r.hoja, r.fila",
                (desde, hasta, vendedor_id, vendedor_id),
            )
            filas = cur.fetchall()
        return agrupar_hojas(filas)


def agrupar_hojas(filas: list[dict]) -> list[HojaImpresa]:
    """Agrupa las filas de registro por (fecha, vendedor, hoja).

    Las ventas anuladas no van en la hoja. Las filas válidas se numeran 1, 2, 3… solo en el PDF:
    en la base cada venta conserva su número de fila original.
    """
    hojas: "OrderedDict[tuple, HojaImpresa]" = OrderedDict()
    for fila in filas:
        if fila["tanques"] == 0:
            continue
        clave = (fila["fecha"], fila["vendedor_id"], fila["hoja"])
        if clave not in hojas:
            hojas[clave] = HojaImpresa(fecha=fila["fecha"], vendedor=fila["vendedor"], numero=fila["hoja"])
        hojas[clave].filas.append(FilaHoja(
            nro=fila["fila"],
            cedula=fila["cedula"],
            cantidad=fila["tanques"],
            total_centavos=fila["total_centavos"],
        ))
    for hoja in hojas.values():
        for numero, fila in enumerate(sorted(hoja.filas, key=lambda f: f.nro), start=1):
            fila.nro = numero
    return list(hojas.values())
