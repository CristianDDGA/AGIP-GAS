"""Los límites del código deben coincidir con el esquema SQL: si alguien cambia una columna, esto falla."""
import re
import unittest
from pathlib import Path

from utils import limites as L

SQL = (Path(__file__).resolve().parent.parent / "database" / "schema.sql").read_text(encoding="utf-8")


def varchar(tabla: str, columna: str) -> int:
    bloque = SQL[SQL.index(f"CREATE TABLE IF NOT EXISTS {tabla} ("):]
    bloque = bloque[: bloque.index(");")]
    return int(re.search(rf"\b{columna}\s+VARCHAR\((\d+)\)", bloque).group(1))


class LimitesContraEsquema(unittest.TestCase):
    def test_textos_coinciden_con_las_columnas(self):
        self.assertEqual(varchar("usuarios", "usuario"), L.LARGO_USUARIO)
        self.assertEqual(varchar("usuarios", "nombre"), L.LARGO_NOMBRE)
        self.assertEqual(varchar("dispositivos", "nombre"), L.LARGO_NOMBRE_DISPOSITIVO)
        self.assertEqual(varchar("cuentas_bancarias", "banco"), L.LARGO_BANCO)
        self.assertEqual(varchar("cuentas_bancarias", "titular"), L.LARGO_TITULAR)
        self.assertEqual(varchar("cuentas_bancarias", "numero"), L.LARGO_NUMERO_CUENTA)
        self.assertEqual(varchar("auditoria", "detalle"), L.LARGO_DETALLE_AUDITORIA)

    def test_reglas_de_negocio_coinciden_con_los_checks(self):
        self.assertIn(f"tanques BETWEEN 0 AND {L.TANQUES_MAX_POR_DIA}", SQL)
        self.assertIn(f"cantidad BETWEEN 1 AND {L.TANQUES_MAX_POR_VENTA}", SQL)
        self.assertIn(f"fila BETWEEN 1 AND {L.FILAS_POR_HOJA}", SQL)
        self.assertIn(f"precio_centavos BETWEEN 1 AND {L.PRECIO_CENTAVOS_MAX}", SQL)
        self.assertIn(f"hoja BETWEEN 1 AND {L.HOJA_MAX}", SQL)


if __name__ == "__main__":
    unittest.main()
