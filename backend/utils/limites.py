"""Límites de los campos y reglas del negocio: ÚNICA fuente en el código.

Cada tamaño de texto coincide con su columna en database/schema.sql. La prueba
tests/test_limites.py compara estos valores con el esquema y falla si se desincronizan.
"""

# --- texto (VARCHAR) ---
LARGO_USUARIO_MIN = 3
LARGO_USUARIO = 20              # usuarios.usuario VARCHAR(20)
LARGO_NOMBRE = 60               # usuarios.nombre VARCHAR(60)
LARGO_NOMBRE_DISPOSITIVO = 60   # dispositivos.nombre VARCHAR(60)
LARGO_BANCO = 60                # cuentas_bancarias.banco VARCHAR(60)
LARGO_TITULAR = 100             # cuentas_bancarias.titular VARCHAR(100)
LARGO_NUMERO_CUENTA = 30        # cuentas_bancarias.numero VARCHAR(30)
LARGO_DETALLE_AUDITORIA = 200   # auditoria.detalle VARCHAR(200)
LARGO_CEDULA = 10               # registros_diarios.cedula VARCHAR(10): cédula ecuatoriana
LARGO_ID_VENTA = 36             # ventas.id: UUID con guiones
LARGO_SHA256 = 64               # comprobantes.sha256 CHAR(64)

# --- seguridad ---
CLAVE_ADMIN_MIN = 10
CLAVE_MAX = 128                 # caracteres
PETICIONES_INICIO_POR_MINUTO = 10
FALLOS_PARA_BLOQUEO = 5
MINUTOS_DE_BLOQUEO = 15
HORAS_SESION_ADMIN = 8

# --- negocio ---
TANQUES_MAX_POR_DIA = 4         # por cédula y día, sumando todas sus compras
TANQUES_MAX_POR_VENTA = 4
FILAS_POR_HOJA = 20             # la venta 21 abre otra hoja
HOJA_MAX = 100_000
PRECIO_CENTAVOS_MAX = 1_000_000 # USD 10.000,00
VENTAS_POR_LOTE = 50            # máximo de ventas en una sola petición del teléfono
FORMAS_DE_PAGO = ("Efectivo", "Transferencia")
TIPOS_DE_CUENTA = ("Ahorros", "Corriente")
ROLES = ("admin", "vendedor")
MAX_PROFUNDIDAD_JSON = 4
BYTES_FOTO_MAX = 2 * 1024 * 1024  # foto del comprobante (JPEG)

# --- numéricos ---
MAX_ID = 10**18 - 1             # BIGINT

LARGO_PIN = 6                    # PIN del vendedor (6 dígitos)
