"""Límite de peticiones en memoria: N peticiones por clave dentro de una ventana de tiempo.

Sirve con un solo proceso (así está configurado en Render). Si algún día hay varios, habrá que moverlo a la base.
"""
from __future__ import annotations

import threading
import time
from collections import deque
from collections.abc import Callable


class Limitador:
    def __init__(self, maximo: int, ventana_segundos: float, reloj: Callable[[], float] = time.monotonic):
        self._maximo = maximo
        self._ventana = ventana_segundos
        self._reloj = reloj
        self._historial: dict[str, deque[float]] = {}
        self._bloqueo = threading.Lock()

    def permitir(self, clave: str) -> bool:
        """True si la clave aún puede hacer una petición; la cuenta como usada."""
        ahora = self._reloj()
        with self._bloqueo:
            usos = self._historial.setdefault(clave, deque())
            while usos and ahora - usos[0] >= self._ventana:
                usos.popleft()
            if len(usos) >= self._maximo:
                return False
            usos.append(ahora)
            return True
