"""Crea el primer administrador. La clave se pide por teclado: no queda en el historial de la consola.

    python crear_admin.py                  (usuario «admin»)
    python crear_admin.py --usuario jefe
"""
from __future__ import annotations

import argparse
import getpass
import sys

from config import Settings
from database import Database
from repositorios import AuditoriaRepo, UsuariosRepo, DispositivosRepo
from services.sesion_service import SesionService
from utils.excepciones import ErrorNegocio


def main() -> int:
    parser = argparse.ArgumentParser(description="Crear un administrador.")
    parser.add_argument("--usuario", default="admin")
    args = parser.parse_args()

    clave = getpass.getpass("Contraseña (10 o más caracteres): ")
    if clave != getpass.getpass("Repite la contraseña: "):
        print("Las contraseñas no coinciden.", file=sys.stderr)
        return 1

    db = Database(Settings.from_env().database_url)
    try:
        servicio = SesionService(UsuariosRepo(db), DispositivosRepo(db), AuditoriaRepo(db))
        servicio.crear_admin(args.usuario, clave)
        print(f"Administrador «{args.usuario}» creado.")
        return 0
    except ErrorNegocio as error:
        print(error.mensaje, file=sys.stderr)
        return 1
    finally:
        db.cerrar()


if __name__ == "__main__":
    sys.exit(main())
