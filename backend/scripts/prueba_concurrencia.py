"""Prueba de concurrencia contra la base REAL (Supabase).

Lanza varios hilos a la vez para comprobar que la base no deja pasar nada de más:
  A. Límite de 4 tanques por cédula y día (12 compras simultáneas de 1 tanque).
  B. Una fila de hoja solo la ocupa una cédula (2 cédulas, misma fila, a la vez).
  C. Reenvío de la misma venta desde el teléfono (5 envíos iguales a la vez).
  D. Doble anulación (5 anulaciones de la misma venta a la vez).

Crea un vendedor y cédulas de prueba y los BORRA al terminar. Ejecutar desde backend:
    .\\.venv\\Scripts\\python.exe scripts\\prueba_concurrencia.py
"""
from __future__ import annotations

import random
import sys
import threading
import uuid
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from config import Settings  # noqa: E402
from database import Database  # noqa: E402
from models.usuario import Usuario  # noqa: E402
from services.auditoria_service import AuditoriaService  # noqa: E402
from services.cuenta_service import CuentaService  # noqa: E402
from services.precio_service import PrecioService  # noqa: E402
from services.venta_service import VentaService  # noqa: E402
from utils.reloj import hoy_ecuador  # noqa: E402
from utils.seguridad import hash_clave  # noqa: E402
from utils.validaciones import es_cedula  # noqa: E402

NOMBRE_VENDEDOR = "prueba_conc"


def cedula_valida(rng: random.Random) -> str:
    while True:
        base = f"17{rng.randrange(10**7):07d}"  # 9 dígitos; el décimo es el verificador
        for digito in range(10):
            candidata = base + str(digito)
            if es_cedula(candidata) and candidata[2] < "6":
                return candidata


def venta(cedula: str, hoja: int, fila: int, id_: str | None = None, cantidad: int = 1) -> dict:
    return {"id": id_ or str(uuid.uuid4()), "cedula": cedula, "cantidad": cantidad,
            "forma_pago": "Efectivo", "precio_centavos": 165, "fecha": hoy_ecuador().isoformat(),
            "hoja": hoja, "fila": fila}


ERRORES: list[str] = []


def a_la_vez(n: int, tarea) -> list:
    """Ejecuta `tarea(i)` en n hilos que arrancan a la vez (barrera). Un hilo que falla queda registrado."""
    barrera = threading.Barrier(n)
    resultados: list = [None] * n

    def correr(i):
        barrera.wait()
        try:
            resultados[i] = tarea(i)
        except Exception as error:  # noqa: BLE001 - cualquier fallo cuenta como error de la prueba
            ERRORES.append(f"{type(error).__name__}: {error}")
            resultados[i] = {"estado": "error"}

    hilos = [threading.Thread(target=correr, args=(i,)) for i in range(n)]
    for h in hilos:
        h.start()
    for h in hilos:
        h.join()
    return resultados


def main() -> int:
    db = Database(Settings.from_env().database_url)
    rng = random.Random()
    fallos: list[str] = []
    vendedor_id = None
    cedulas: list[str] = []
    try:
        with db.transaccion() as cur:
            cur.execute(
                "INSERT INTO usuarios (usuario, nombre, rol, clave_hash) VALUES (%s, 'Prueba concurrencia', 'vendedor', %s) "
                "ON CONFLICT (usuario) DO UPDATE SET activo = TRUE RETURNING id",
                (NOMBRE_VENDEDOR, hash_clave("clave-prueba-123")),
            )
            vendedor_id = cur.fetchone()["id"]
        vendedor = Usuario(vendedor_id, NOMBRE_VENDEDOR, "Prueba", "vendedor", "", True, 0, None)
        servicio = VentaService(db, PrecioService(db), CuentaService(db), AuditoriaService(db))

        # A. Límite de 4 tanques
        cedula_a = cedula_valida(rng)
        cedulas.append(cedula_a)
        res = a_la_vez(12, lambda i: servicio.registrar_lote(vendedor, None, [venta(cedula_a, 9000, i + 1)])[0])
        aceptadas = sum(r["estado"] == "aceptada" for r in res)
        rechazadas = sum(r["estado"] == "rechazada" for r in res)
        with db.transaccion() as cur:
            cur.execute("SELECT tanques FROM registros_diarios WHERE cedula = %s", (cedula_a,))
            tanques = cur.fetchone()["tanques"]
        print(f"A. límite: aceptadas={aceptadas} rechazadas={rechazadas} tanques_en_base={tanques}")
        if (aceptadas, rechazadas, tanques) != (4, 8, 4):
            fallos.append("A. el límite de 4 tanques no se cumplió")

        # B. Misma fila, dos cédulas
        cedula_b1, cedula_b2 = cedula_valida(rng), cedula_valida(rng)
        cedulas += [cedula_b1, cedula_b2]
        res = a_la_vez(2, lambda i: servicio.registrar_lote(
            vendedor, None, [venta([cedula_b1, cedula_b2][i], 9001, 1)])[0])
        aceptadas = sum(r["estado"] == "aceptada" for r in res)
        print(f"B. fila única: aceptadas={aceptadas} (debe ser 1)")
        if aceptadas != 1:
            fallos.append("B. dos cédulas ocuparon la misma fila")

        # C. Reenvío de la misma venta
        cedula_c = cedula_valida(rng)
        cedulas.append(cedula_c)
        id_c = str(uuid.uuid4())
        res = a_la_vez(5, lambda i: servicio.registrar_lote(
            vendedor, None, [venta(cedula_c, 9002, 1, id_=id_c)])[0])
        aceptadas = sum(r["estado"] == "aceptada" for r in res)
        with db.transaccion() as cur:
            cur.execute("SELECT tanques FROM registros_diarios WHERE cedula = %s", (cedula_c,))
            tanques_c = cur.fetchone()["tanques"]
        print(f"C. reenvío: aceptadas={aceptadas} tanques_en_base={tanques_c} (deben ser 1 y 1)")
        if (aceptadas, tanques_c) != (1, 1):
            fallos.append("C. el reenvío se contó más de una vez")

        # D. Doble anulación
        res = a_la_vez(5, lambda i: servicio.anular(vendedor, id_c))
        anuladas = sum(r == "anulada" for r in res)
        with db.transaccion() as cur:
            cur.execute("SELECT tanques FROM registros_diarios WHERE cedula = %s", (cedula_c,))
            tanques_d = cur.fetchone()["tanques"]
        print(f"D. anulación: anuladas={anuladas} tanques_en_base={tanques_d} (deben ser 1 y 0)")
        if (anuladas, tanques_d) != (1, 0):
            fallos.append("D. la anulación se aplicó más de una vez")
    finally:
        with db.transaccion() as cur:
            if vendedor_id:
                cur.execute("DELETE FROM comprobantes WHERE venta_id IN (SELECT id FROM ventas WHERE vendedor_id = %s)",
                            (vendedor_id,))
                cur.execute("DELETE FROM ventas WHERE vendedor_id = %s", (vendedor_id,))
                cur.execute("DELETE FROM registros_diarios WHERE vendedor_id = %s", (vendedor_id,))
                cur.execute("DELETE FROM auditoria WHERE usuario_id = %s", (vendedor_id,))
                cur.execute("DELETE FROM dispositivos WHERE usuario_id = %s", (vendedor_id,))
                cur.execute("DELETE FROM usuarios WHERE id = %s", (vendedor_id,))
        db.cerrar()
        print("Datos de prueba borrados.")

    if ERRORES:
        fallos.append(f"{len(ERRORES)} hilo(s) terminaron con error: {ERRORES[0]}")
    if fallos:
        print("FALLÓ:", *fallos, sep="\n  ")
        return 1
    print("TODO CORRECTO: la base no dejó pasar nada de más.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
