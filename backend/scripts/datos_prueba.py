"""Datos de prueba para probar el panel del administrador (ventas de los últimos 7 días).

Crea dos vendedores de prueba y sus ventas usando las mismas reglas que la app del teléfono:
cédulas válidas, filas únicas por hoja, fotos JPEG en transferencias y anulaciones.
Todo lo creado usa el prefijo «prueba_», así que se puede borrar sin tocar datos reales.

Uso (desde la carpeta backend):
    .venv\\Scripts\\python.exe scripts\\datos_prueba.py          # crea los datos
    .venv\\Scripts\\python.exe scripts\\datos_prueba.py --borrar  # los quita

Credenciales de prueba (solo para estos vendedores):
    usuario prueba_carlos  PIN 123456   (Carlos Pérez)
    usuario prueba_maria   PIN 123456   (María Gómez)
Las ventas usan el administrador de la base («admin»); el script no lo modifica.
"""
from __future__ import annotations

import hashlib
import io
import random
import sys
import uuid
from datetime import timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app import create_app  # noqa: E402
from config import Settings  # noqa: E402
from utils.reloj import hoy_ecuador  # noqa: E402
from utils.seguridad import hash_clave  # noqa: E402

PREFIJO = "prueba_"
PIN = "123456"
VENDEDORES = [("prueba_carlos", "Carlos Pérez"), ("prueba_maria", "María Gómez")]
PRECIO = 165  # centavos, precio vigente desde 2026-01-01
DIAS = 7
FILAS_POR_DIA = 12  # por vendedor y día, en la hoja 1; algunos días pasan a la hoja 2

_PROVINCIAS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 30]
_COEFICIENTES = [2, 1, 2, 1, 2, 1, 2, 1, 2]


def cedula_valida(rnd: random.Random) -> str:
    provincia = rnd.choice(_PROVINCIAS)
    digitos = [provincia // 10, provincia % 10, rnd.randint(0, 5)]
    digitos += [rnd.randint(0, 9) for _ in range(6)]
    suma = 0
    for d, c in zip(digitos, _COEFICIENTES):
        p = d * c
        suma += p - 9 if p > 9 else p
    digitos.append((10 - suma % 10) % 10)
    return "".join(str(d) for d in digitos)


def foto_jpeg(rnd: random.Random) -> bytes:
    from PIL import Image

    imagen = Image.new("RGB", (64, 64), (rnd.randint(0, 255), rnd.randint(0, 255), rnd.randint(0, 255)))
    salida = io.BytesIO()
    imagen.save(salida, format="JPEG")
    return salida.getvalue()


def crear(app) -> None:
    servicios = app.extensions
    db = servicios["db"]
    from services.usuario_service import UsuarioService

    us = UsuarioService(db)
    admin = us.buscar_por_nombre("admin")
    if admin is None:
        raise SystemExit("No existe el usuario administrador. Créelo primero con crear-admin.")

    hoy = hoy_ecuador()
    rnd = random.Random(20261214)
    ventas_creadas = 0
    anuladas = 0
    for usuario, nombre in VENDEDORES:
        if us.buscar_por_nombre(usuario) is None:
            servicios["vendedor_service"].crear(admin, {"usuario": usuario, "nombre": nombre, "pin": PIN})
        vendedor = us.buscar_por_nombre(usuario)
        for dia in range(DIAS):
            fecha = hoy - timedelta(days=dia)
            lote = []
            for fila in range(1, FILAS_POR_DIA + 1):
                hoja = 1
                pago = "Transferencia" if rnd.random() < 0.3 else "Efectivo"
                venta = {
                    "id": str(uuid.UUID(int=rnd.getrandbits(128), version=4)),
                    "cedula": cedula_valida(rnd),
                    "cantidad": rnd.randint(1, 4),
                    "forma_pago": pago,
                    "precio_centavos": PRECIO,
                    "fecha": fecha.isoformat(),
                    "hoja": hoja,
                    "fila": fila,
                }
                if pago == "Transferencia":
                    foto = foto_jpeg(rnd)
                    venta["sha256"] = hashlib.sha256(foto).hexdigest()
                    venta["_foto"] = foto
                lote.append(venta)
            fotos = {v["id"]: v.pop("_foto") for v in lote if "_foto" in v}
            resultados = servicios["venta_service"].registrar_lote(vendedor, None, lote)
            for r, venta in zip(resultados, lote):
                if r["estado"] not in ("guardada", "aceptada", "duplicada"):
                    continue
                ventas_creadas += 1
                if venta["id"] in fotos:
                    servicios["venta_service"].guardar_foto(vendedor, venta["id"], fotos[venta["id"]])
            # Una anulación por día para probar el listado de anuladas
            vigentes = [v["id"] for v in lote][:1]
            if vigentes and dia in (1, 4):
                servicios["venta_service"].anular(admin, vigentes[0])
                anuladas += 1
    print(f"Ventas creadas: {ventas_creadas}. Anuladas: {anuladas}.")


def borrar(app) -> None:
    db = app.extensions["db"]
    with db.transaccion() as cur:
        cur.execute("SELECT id FROM usuarios WHERE usuario LIKE %s", (PREFIJO + "%",))
        ids = [f["id"] for f in cur.fetchall()]
        if not ids:
            print("No hay datos de prueba.")
            return
        cur.execute("DELETE FROM comprobantes WHERE venta_id IN (SELECT id FROM ventas WHERE vendedor_id = ANY(%s))", (ids,))
        cur.execute("DELETE FROM ventas WHERE vendedor_id = ANY(%s)", (ids,))
        cur.execute("DELETE FROM registros_diarios WHERE vendedor_id = ANY(%s)", (ids,))
        cur.execute("DELETE FROM dispositivos WHERE usuario_id = ANY(%s)", (ids,))
        cur.execute("DELETE FROM usuarios WHERE id = ANY(%s)", (ids,))
    print("Datos de prueba borrados.")


if __name__ == "__main__":
    app = create_app(Settings.from_env())
    if "--borrar" in sys.argv:
        borrar(app)
    else:
        crear(app)
