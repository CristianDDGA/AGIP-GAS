"""Valores fijos del negocio y de la base, definidos una sola vez.

Los largos coinciden con los VARCHAR de database/schema.sql. La prueba test_limites lo comprueba.
"""

LARGO_USUARIO_MIN = 3
LARGO_USUARIO_MAX = 20          # usuarios.usuario VARCHAR(20)
LARGO_NOMBRE_MAX = 60           # usuarios.nombre VARCHAR(60)
LARGO_NOMBRE_DISPOSITIVO_MAX = 60
LARGO_CLAVE_ADMIN_MIN = 10
LARGO_CLAVE_MAX = 128
ROLES = ("admin", "vendedor")

FALLOS_PARA_BLOQUEO = 5
MINUTOS_DE_BLOQUEO = 15
HORAS_SESION_ADMIN = 8
PETICIONES_INICIO_POR_MINUTO = 10
