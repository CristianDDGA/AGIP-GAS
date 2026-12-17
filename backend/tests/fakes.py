"""Dobles de prueba: versiones en memoria de los servicios de tabla. Permiten probar reglas y rutas sin Supabase."""
from contextlib import contextmanager
from dataclasses import replace
from datetime import datetime

from models.dispositivo import Dispositivo
from models.usuario import Usuario


class FakeDb:
    def __init__(self, disponible: bool = True):
        self._disponible = disponible

    def disponible(self) -> bool:
        return self._disponible


class FakeUsuarios:
    def __init__(self):
        self.filas: dict[int, Usuario] = {}
        self._siguiente = 1

    def buscar_por_nombre(self, nombre):
        return next((u for u in self.filas.values() if u.usuario == nombre), None)

    def buscar_por_id(self, usuario_id):
        return self.filas.get(usuario_id)

    def crear(self, usuario, nombre, rol, clave_hash):
        nuevo = Usuario(self._siguiente, usuario, nombre, rol, clave_hash, True, 0, None)
        self.filas[nuevo.id] = nuevo
        self._siguiente += 1
        return nuevo

    def registrar_fallo(self, usuario_id, bloqueo_hasta):
        from utils.limites import FALLOS_PARA_BLOQUEO

        u = self.filas[usuario_id]
        if u.intentos_fallidos + 1 >= FALLOS_PARA_BLOQUEO:
            self.filas[usuario_id] = replace(u, intentos_fallidos=0, bloqueado_hasta=bloqueo_hasta)
            return True
        self.filas[usuario_id] = replace(u, intentos_fallidos=u.intentos_fallidos + 1, bloqueado_hasta=None)
        return False

    def listar_vendedores(self):
        return sorted((u for u in self.filas.values() if u.rol == "vendedor"), key=lambda u: u.usuario)

    def cambiar_nombre(self, usuario_id, nombre):
        self.filas[usuario_id] = replace(self.filas[usuario_id], nombre=nombre)

    def cambiar_activo(self, usuario_id, activo):
        self.filas[usuario_id] = replace(self.filas[usuario_id], activo=activo)

    def limpiar_fallos(self, usuario_id):
        self.filas[usuario_id] = replace(self.filas[usuario_id], intentos_fallidos=0, bloqueado_hasta=None)

    def cambiar_clave(self, usuario_id, clave_hash):
        self.filas[usuario_id] = replace(
            self.filas[usuario_id], clave_hash=clave_hash, intentos_fallidos=0, bloqueado_hasta=None
        )

    def desactivar(self, usuario_id):
        self.filas[usuario_id] = replace(self.filas[usuario_id], activo=False)


class FakeDispositivos:
    def __init__(self):
        self.filas: list[Dispositivo] = []

    def crear(self, usuario_id, nombre, token_huella, expira_en):
        nuevo = Dispositivo(len(self.filas) + 1, usuario_id, nombre, token_huella, expira_en, None)
        self.filas.append(nuevo)
        return nuevo

    def buscar_por_huella(self, token_huella):
        return next((d for d in self.filas if d.token_huella == token_huella), None)

    def revocar_de_usuario(self, usuario_id, cuando):
        n = 0
        for i, d in enumerate(self.filas):
            if d.usuario_id == usuario_id and d.revocado_en is None:
                self.filas[i] = replace(d, revocado_en=cuando)
                n += 1
        return n

    def revocar(self, dispositivo_id, cuando: datetime):
        self.filas = [replace(d, revocado_en=cuando) if d.id == dispositivo_id else d for d in self.filas]


class FakeAuditoria:
    def __init__(self):
        self.registros: list[tuple] = []

    def registrar(self, usuario_id, accion, detalle=""):
        self.registros.append((usuario_id, accion, detalle))


class CursorFalso:
    """Devuelve filas preparadas y guarda el SQL que recibió, para comprobar las consultas."""

    def __init__(self, filas):
        self._filas = list(filas)
        self.consultas: list[tuple[str, tuple]] = []

    def execute(self, sql, params=()):
        self.consultas.append((sql, tuple(params)))

    def fetchone(self):
        return self._filas.pop(0) if self._filas else None

    def fetchall(self):
        restantes, self._filas = self._filas, []
        return restantes


class BaseDatosFalsa:
    def __init__(self, filas=None):
        self.cursor = CursorFalso(filas or [])

    @contextmanager
    def transaccion(self):
        yield self.cursor
