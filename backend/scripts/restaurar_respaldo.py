"""Restaura un respaldo descargado de Drive en una base vacía.

    python scripts/restaurar_respaldo.py respaldo_2026-12-19.json

Antes: apuntar DATABASE_URL a la base nueva y crear el esquema (`python database.py`).
Después: `python scripts/crear_admin.py` y poner PIN nuevos a los vendedores desde el panel.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from config import Settings  # noqa: E402
from database import Database  # noqa: E402
from services.respaldo_service import restaurar  # noqa: E402

if len(sys.argv) != 2:
    sys.exit(__doc__)
datos = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
db = Database(Settings.from_env().database_url)
with db.transaccion() as cur:
    restaurar(cur, datos)
db.cerrar()
print("Restaurado:", {tabla: len(filas) for tabla, filas in datos.items()})
