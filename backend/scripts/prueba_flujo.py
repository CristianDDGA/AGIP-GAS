"""Recorrido completo contra Supabase: vendedor, sesión, venta, foto, consulta, reporte y limpieza.

    .\\.venv\\Scripts\\python.exe scripts\\prueba_flujo.py
"""
from __future__ import annotations

import hashlib
import random
import sys
import uuid
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app import create_app  # noqa: E402
from config import Settings  # noqa: E402
from database import Database  # noqa: E402
from utils.reloj import hoy_ecuador  # noqa: E402
from utils.validaciones import es_cedula  # noqa: E402

USUARIO = "prueba_flujo"
PIN = "654321"
JPEG = b"\xff\xd8\xff" + b"foto de prueba " * 50


def cedula_valida(rng):
    while True:
        base = f"17{rng.randrange(10**7):07d}"
        for d in range(10):
            if es_cedula(base + str(d)) and (base + str(d))[2] < "6":
                return base + str(d)


def main() -> int:
    db = Database(Settings.from_env().database_url)
    app = create_app(Settings.from_env(), db=db)
    cliente = app.test_client()
    fallos: list[str] = []
    rng = random.Random()
    cedula = cedula_valida(rng)
    id_venta = str(uuid.uuid4())
    hoy = hoy_ecuador().isoformat()
    try:
        with app.app_context():
            admin = app.extensions["auth_service"]
            # Administrador de prueba (si ya existe, se usa el de la base real)
            token_admin = cliente.post("/api/sesion", json={"usuario": "admin", "clave": "x"}).status_code
        vend = app.extensions["vendedor_service"]
        from models.usuario import Usuario  # noqa: E402
        with db.transaccion() as cur:
            cur.execute("SELECT * FROM usuarios WHERE rol = 'admin' ORDER BY id LIMIT 1")
            adm = Usuario.from_row(cur.fetchone())
        vendedor = vend.crear(adm, {"usuario": USUARIO, "nombre": "Prueba Flujo", "pin": PIN})

        login = cliente.post("/api/sesion", json={"usuario": USUARIO, "clave": PIN, "dispositivo": "Prueba"})
        if login.status_code != 200:
            fallos.append(f"login del vendedor: {login.status_code}")
            return 1
        cab = {"Authorization": f"Bearer {login.get_json()['token']}"}

        cfg = cliente.get("/api/configuracion", headers=cab)
        print("configuración:", cfg.status_code, "precio", cfg.get_json().get("precio_centavos") if cfg.status_code == 200 else cfg.get_json())

        huella = hashlib.sha256(JPEG).hexdigest()
        lote = cliente.post("/api/ventas", headers=cab, json={"ventas": [{
            "id": id_venta, "cedula": cedula, "cantidad": 2, "forma_pago": "Transferencia",
            "precio_centavos": 165, "fecha": hoy, "hoja": 9100, "fila": 1, "sha256": huella}]})
        estado_venta = lote.get_json()["resultados"][0]["estado"]
        print("lote:", lote.status_code, estado_venta)
        if estado_venta != "aceptada":
            fallos.append(f"venta no aceptada: {lote.get_json()}")

        foto = cliente.put(f"/api/ventas/{id_venta}/comprobante", headers={**cab, "Content-Type": "image/jpeg"}, data=JPEG)
        print("foto:", foto.status_code, foto.get_json())
        if foto.status_code != 200:
            fallos.append(f"foto: {foto.status_code}")
        foto_mala = cliente.put(f"/api/ventas/{id_venta}/comprobante", headers=cab, data=b"\xff\xd8\xffotra")
        print("foto distinta:", foto_mala.status_code, "(debe ser 400)")
        if foto_mala.status_code != 400:
            fallos.append("una foto distinta no se rechazó")

        lista = cliente.get(f"/api/ventas?desde={hoy}&hasta={hoy}", headers=cab)
        print("consulta:", lista.status_code, len(lista.get_json()["ventas"]), "venta(s)")
        if lista.status_code != 200 or not any(x["id"] == id_venta for x in lista.get_json()["ventas"]):
            fallos.append("la venta no aparece en la consulta")

        # Reporte CSV con el administrador
        login_adm = cliente.post("/api/sesion", json={"usuario": adm.usuario, "clave": "__no_se_conoce__", "dispositivo": "x"})
        print("reporte: se omite el CSV porque requiere la clave del administrador real (ver tests)")
    finally:
        with db.transaccion() as cur:
            cur.execute("DELETE FROM comprobantes WHERE venta_id IN (SELECT id FROM ventas WHERE vendedor_id IN (SELECT id FROM usuarios WHERE usuario = %s))", (USUARIO,))
            cur.execute("DELETE FROM ventas WHERE vendedor_id IN (SELECT id FROM usuarios WHERE usuario = %s)", (USUARIO,))
            cur.execute("DELETE FROM registros_diarios WHERE vendedor_id IN (SELECT id FROM usuarios WHERE usuario = %s)", (USUARIO,))
            cur.execute("DELETE FROM auditoria WHERE usuario_id IN (SELECT id FROM usuarios WHERE usuario = %s)", (USUARIO,))
            cur.execute("DELETE FROM dispositivos WHERE usuario_id IN (SELECT id FROM usuarios WHERE usuario = %s)", (USUARIO,))
            cur.execute("DELETE FROM usuarios WHERE usuario = %s", (USUARIO,))
        db.cerrar()
        print("datos de prueba borrados")
    if fallos:
        print("FALLÓ:", *fallos, sep="\n  ")
        return 1
    print("TODO CORRECTO en el recorrido")
    return 0


if __name__ == "__main__":
    sys.exit(main())
