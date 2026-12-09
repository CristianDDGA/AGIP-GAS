"""Modelos: entidades y acceso a datos. No conocen HTTP.

El dinero se guarda en centavos (enteros). Nada se borra: las ventas se anulan,
los vendedores se desactivan y los teléfonos se revocan.
"""
from .auditoria import Auditoria
from .comprobante import Comprobante
from .cuenta_bancaria import CuentaBancaria
from .dispositivo import Dispositivo
from .precio import Precio
from .usuario import Usuario
from .venta import Venta

__all__ = ["Auditoria", "Comprobante", "CuentaBancaria", "Dispositivo", "Precio", "Usuario", "Venta"]
