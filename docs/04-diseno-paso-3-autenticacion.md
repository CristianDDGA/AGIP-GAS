> **Estado:** implementado en `develop`. Este documento describe el diseño aprobado del paso 3; el estado actual del backend está en `docs/03-arquitectura-backend.md`.

# Diseño del paso 3 – Autenticación y roles

Estado: **aprobado y construido** (paso 3 completado). Decisiones tomadas: sin segundo factor por ahora; token del administrador de 8 horas (migración `0002`); mensaje "Demasiados intentos" aceptado; usuario inicial `admin` por defecto, elegible con `--usuario`; CORS por lista blanca en `CORS_ORIGENES`.
Base: `docs/03-arquitectura-backend.md` (secciones 7, 8, 8b y 9b) y el esquema actual (`0001`).

**Cambio de alcance:** el backend es solo API JSON. No hay páginas HTML, plantillas ni cookies. El panel del administrador y la app del vendedor se construyen en **Flutter**, en un proyecto aparte. Por eso desaparecen las vistas HTML, el CSRF y las rutas `/entrar` y `/salir`.

## 1. Alcance
Incluye:
- Inicio y cierre de sesión de **ambos roles** con la misma API y el mismo mecanismo de token.
- Roles `admin` y `vendedor`, comprobados en el servidor en cada petición.
- Bloqueo tras intentos fallidos y límite de peticiones en los inicios de sesión.
- Creación del primer administrador por línea de comandos.
- Auditoría de inicios, fallos, cierres y revocaciones.

No incluye (pasos posteriores): crear o editar vendedores (paso 5), las funciones del administrador (paso 6), segundo factor (decisión pendiente, sección 9).

Endpoints de este paso:

| Ruta | Quién | Qué hace |
|---|---|---|
| `POST /api/v1/sesion` | Administrador y vendedor | Inicia sesión y registra el dispositivo; devuelve su token |
| `DELETE /api/v1/sesion` | Administrador y vendedor | Cierra la sesión y revoca el token de ese dispositivo |
| `GET /salud` | Público | Monitoreo (ya existe) |

## 2. Esquema de datos
**No se crean tablas nuevas.** La migración `0001` ya tiene lo necesario:

| Tabla | Campos usados |
|---|---|
| `usuario` | `usuario`, `rol`, `clave_hash`, `activo`, `intentos_fallidos`, `bloqueado_hasta` |
| `dispositivo` | `usuario_id`, `token_hash` (único), `ultimo_envio`, `revocado_en` |
| `auditoria` | `usuario_id`, `accion`, `detalle` (sin cédulas, claves ni tokens) |

Excepción propuesta: caducidad del token del administrador (decisión 2). Requeriría una columna `expira_en` en `dispositivo`, con migración `0002`. Sin esa decisión, el paso no necesita migración nueva ni política RLS adicional.

## 3. Credenciales
| | Administrador | Vendedor |
|---|---|---|
| Identificador | `usuario` (3 a 20 letras minúsculas, dígitos o `_`) | `usuario` |
| Secreto | Contraseña de **10 o más caracteres** | **PIN de 6 dígitos** |
| Almacenamiento | `clave_hash` con scrypt (`werkzeug.security`, ya instalado) | `clave_hash` con scrypt; el PIN se trata como secreto igual que una clave |
| Alta | Comando `flask crear-admin` | Paso 5 (el administrador crea al vendedor y fija su PIN inicial) |

- Ni la contraseña ni el PIN se guardan en texto, se registran en el log ni aparecen en errores.
- `crear-admin` pide la contraseña con `getpass` (no como argumento, para que no quede en el historial de la consola).
- **Riesgo:** un PIN de 6 dígitos tiene solo un millón de combinaciones. Si la base de datos se filtrara, el scrypt lo protege solo en parte. Por eso el bloqueo y el límite de peticiones son obligatorios (sección 5).

## 4. Tokens
Ambos roles usan el mismo flujo:
- Al iniciar sesión se crea un registro en `dispositivo` y se devuelve un token aleatorio de 32 bytes (`secrets.token_urlsafe`).
- En la base solo se guarda el resumen SHA-256 (`token_hash`, 64 caracteres, único).
- Se envía en cada petición como `Authorization: Bearer <token>`.
- El token se revoca al cerrar sesión, al revocar el dispositivo (`revocado_en`) o al desactivar la cuenta.
- La identidad y el rol salen de la base, nunca de los datos enviados.

Diferencia por rol:
- **Vendedor:** el token no caduca por tiempo; solo se revoca por las causas anteriores.
- **Administrador:** el token caduca a las **8 horas** (decisión 2).

Este enfoque sirve igual para la app del vendedor y para el panel en Flutter (en el teléfono o en el navegador).

## 5. Protección contra abusos
| Regla | Valor propuesto |
|---|---|
| Fallos seguidos antes de bloquear | 5 (administrador y vendedor) |
| Duración del bloqueo | 15 minutos (`bloqueado_hasta`) |
| Límite de inicios de sesión por IP | 10 por minuto |
| Límite general de la API por dispositivo | Se implementa en el paso 4, con las ventas |

- Los fallos se cuentan por usuario. Al iniciar sesión bien, el contador se reinicia.
- Si el usuario no existe, se compara igual contra un resumen falso. Así el tiempo de respuesta no revela si la cuenta existe.
- Límites por IP con **Flask-Limiter** (nueva dependencia, almacenamiento en memoria: basta porque Render usa una sola instancia).

## 6. Roles y permisos
- `app/security/permisos.py` con dos decoradores:
  - `@token_requerido`: sin token válido, responde `401`.
  - `@rol_requerido("admin")` / `("vendedor")`: responde `403` si el rol no coincide.
- Regla: **denegar por defecto**. Cada ruta nueva debe declarar su permiso; una prueba debe fallar si una ruta de administrador queda sin `@rol_requerido`.
- Los controladores solo llaman a los decoradores y al servicio. Las reglas de inicio de sesión están en `app/services/autenticacion.py`, sin Flask, para probarlas solas.
- Los errores se responden en JSON (`app/views/serializers.py`). `errores.py` añade los mensajes de `401` y `403`.

## 7. Respuestas de la API
| Caso | Respuesta |
|---|---|
| Usuario o clave incorrectos | `401` "Usuario o clave incorrectos" (mismo texto siempre) |
| Cuenta bloqueada | `429` "Demasiados intentos. Espera 15 minutos" |
| Cuenta desactivada | `401` con el mismo texto que un fallo (no revela que existe) |
| Token revocado, caducado o inválido | `401` "Sesión no válida" |
| Rol insuficiente | `403` "No tienes permiso para esta acción" |

## 8. Pruebas (unittest, en memoria)
- Servicio: hash y verificación de clave y PIN; bloqueo a los 5 fallos y desbloqueo al vencer el plazo; reinicio del contador tras éxito; usuario inexistente sin revelarlo.
- Token: se guarda solo el resumen; token revocado, caducado o de cuenta desactivada → `401`; un dispositivo revocado no afecta a otro.
- Permisos: vendedor en ruta de administrador → `403`; sin token → `401`.
- Respuestas: el cuerpo es JSON y no contiene detalles internos.
- Auditoría: se registra inicio, fallo, bloqueo, cierre y revocación, y en ningún registro aparecen la clave, el PIN ni el token.
- `GET /salud` sigue respondiendo sin token.

## 9. Decisiones que necesito de ti
1. **Segundo factor del administrador:** ¿lo dejamos para más adelante (recomendado) o lo incluimos ya? Si se incluye, requiere una migración `0002` y más pruebas.
2. **Caducidad del token del administrador:** propongo 8 horas, con una columna `expira_en` (migración `0002`). ¿Te parece bien? Si no quieres la migración, el token del administrador no caduca y solo se revoca al cerrar sesión.
3. **Mensaje al bloquear la cuenta:** la propuesta muestra "Demasiados intentos" (el vendedor necesita saber qué pasa). Ese mensaje revela que la cuenta existe. ¿Lo aceptas o prefieres el mismo mensaje en todos los casos?
4. **Usuario del administrador:** ¿un nombre fijo (`admin`) o uno que tú elijas al crearlo?
5. **Origen del panel Flutter web (nuevo):** si el panel del administrador corre en un navegador, llamará a la API desde otro dominio. Propongo una lista blanca de orígenes (CORS) configurable por variable de entorno, sin comodines. La app móvil no necesita CORS.

## 10. Archivos que se crearían o cambiarían
| Archivo | Cambio |
|---|---|
| `app/services/autenticacion.py` | Nuevo: reglas de inicio de sesión, bloqueo, tokens |
| `app/security/permisos.py` | Nuevo: decoradores de token y de rol |
| `app/security/claves.py` | Nuevo: hash, verificación y generación de tokens |
| `app/controllers/autenticacion.py` | Nuevo: rutas `/api/v1/sesion` (POST y DELETE) |
| `app/views/errores.py` | Mensajes de 401 y 403 en JSON |
| `app/__init__.py` | Registrar Flask-Limiter; comando `crear-admin`; CORS si se aprueba la decisión 5 |
| `requirements.txt` | Añadir Flask-Limiter (y Flask-CORS si se aprueba la decisión 5) |
| `tests/test_autenticacion.py` | Nuevo, con las pruebas de la sección 8 |

Se actualizarán `backend/README.md`, `docs/00-reanudar-trabajo.md` y `docs/03` (secciones 4, 7, 9b y 10) al terminar.

## 11. Orden de trabajo propuesto
1. Hash, tokens y servicio con sus pruebas (sin Flask).
2. Decoradores de permisos y pruebas de roles.
3. Rutas de la API de sesión y comando `crear-admin`.
4. Límites de peticiones y auditoría.
5. Revisión completa: `python -m unittest` y prueba con una herramienta HTTP (por ejemplo, `curl`) contra la API en desarrollo.
