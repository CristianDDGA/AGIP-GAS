"""Hora de Ecuador (UTC-5, sin cambio de horario). Todas las fechas del negocio se calculan con esto."""
from __future__ import annotations

from datetime import date, datetime, timedelta, timezone

ECUADOR = timezone(timedelta(hours=-5))


def ahora_ecuador() -> datetime:
    return datetime.now(ECUADOR)


def hoy_ecuador() -> date:
    return ahora_ecuador().date()
