# Backend AGIP-GAS (Flask, solo API JSON)

Las interfaces (vendedor y administrador) están en Flutter, en otro proyecto. Este backend solo responde JSON.

## Estructura (igual que kuntur-ec)
| Carpeta / archivo | Responsabilidad |
|---|---|
| `app.py` | `create_app()`: ensambla todo |
| `config.py` | Lee `DATABASE_URL` y `CORS_ORIGINS` desde `.env` o el panel de Render |
| `database.py` | Pool de conexiones a Supabase, tiempos máximos y `python database.py` para aplicar el esquema |
| `database/schema.sql` | Tablas: `usuarios`, `dispositivos` (sesiones), `auditoria` |
| `models/` | Un archivo por tabla: solo describen los datos, sin consultas |
| `services/` | **Aquí van las consultas SQL** (un servicio por tabla) y las reglas de negocio |
| `routes/` | Rutas `/api/...`: leen la petición, llaman al servicio y responden JSON |
| `utils/` | Validaciones, errores JSON, decoradores de acceso, seguridad, límite de peticiones |
| `crear_admin.py` | Crea el primer administrador (pide la clave por teclado) |
| `tests/` | Pruebas sin base de datos (servicios falsos y base falsa) |

Flujo: `routes → services → database → Supabase`.

- `services/usuario_service.py`, `dispositivo_service.py`, `auditoria_service.py`: consultas de cada tabla.
- `services/auth_service.py`: reglas de inicio de sesión (bloqueo, tokens, administradores). Usa los servicios de tabla.

## Puesta en marcha (PowerShell, dentro de `AGIP-GAS\backend`)
Todos los comandos usan el Python del entorno `.venv`, no el del sistema. Así no hay errores de «No module named».
```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
Copy-Item .env.example .env
```
Pon tu `DATABASE_URL` en `.env` (ya está hecho si seguiste los pasos de Supabase). Después:
```powershell
.\.venv\Scripts\python.exe database.py
.\.venv\Scripts\python.exe crear_admin.py --usuario admin
.\.venv\Scripts\python.exe app.py
```
Abre http://127.0.0.1:5000/api/salud

## Pruebas
```powershell
.\.venv\Scripts\python.exe -m pytest -q
```

## Endpoints actuales
| Método y ruta | Quién | Qué hace |
|---|---|---|
| `GET /api/salud` | Público | Estado y si la base responde |
| `POST /api/sesion` | Administrador y vendedor | Inicia sesión; devuelve `token` |
| `DELETE /api/sesion` | Con token | Cierra esa sesión |
| `GET /api/configuracion` | Con token | Precio, cuenta y hora del servidor (para el teléfono) |
| `GET /api/precio` | Con token | Precio vigente |
| `POST /api/precio` | Administrador | Agrega un precio nuevo (no edita el anterior) |
| `GET /api/cuenta` | Con token | Cuenta para transferencias |
| `POST /api/cuenta` | Administrador | Agrega una cuenta nueva (no edita la anterior) |
| `POST /api/ventas` | Vendedor | Lote de hasta 50 elementos: `ventas` (nuevas) y `anulaciones` (IDs). Responde el resultado de cada uno |
| `GET /api/ventas?desde=&hasta=&vendedor_id=&limite=` | Con token | Ventas de un rango (el vendedor solo ve las suyas) |
| `PUT /api/ventas/<id>/comprobante` | Vendedor (propia) o administrador | Sube la foto JPEG de una transferencia; la copia a Drive se intenta al momento |
| `POST /api/comprobantes/reintentar` | Administrador | Reintenta subir a Drive las fotos pendientes |
| `POST /api/ventas/<id>/anulacion` | Vendedor (propias) o administrador | Anula una venta; no la borra |
| `GET /api/vendedores` | Administrador | Lista de vendedores |
| `POST /api/vendedores` | Administrador | Crea un vendedor con PIN de 6 dígitos |
| `POST /api/vendedores/<id>/estado` | Administrador | Activa o desactiva; al desactivar, corta sus teléfonos |
| `POST /api/vendedores/<id>/revocar` | Administrador | Revoca todos los teléfonos del vendedor |
| `GET /api/reportes/ventas.csv?desde=&hasta=` | Administrador | Ventas en CSV para Excel (máximo 5000 filas) |
| `GET /api/reportes/hojas.pdf?desde=&hasta=` | Administrador | Hojas de registro en PDF sobre la plantilla oficial, una página por hoja (máximo dos meses) |
| `POST /api/reportes/drive?desde=&hasta=` | Administrador | Sube a Google Drive un PDF por día (máximo 31 días) |

Token: `Authorization: Bearer <token>`. Errores: `{"error": "código", "mensaje": "texto"}`.

## Ventas: reglas y concurrencia
- **Máximo 4 tanques por cédula y día**, sumando todas las compras del día. Se comprueba en la misma sentencia que suma.
- **Reenviar una venta no la duplica**: cada venta tiene un UUID que genera el teléfono.
- **Una fila de hoja solo la ocupa una cédula** (restricción `UNIQUE` en la base).
- **Anular dos veces no descuenta dos veces**.
- **Cada venta se guarda en una sola transacción.** En un lote, una venta rechazada no impide guardar las demás.
- **Precio**: si el precio que envía el teléfono no coincide con el historial, la venta se guarda con `requiere_revision`.
- **Transferencias**: exigen el SHA-256 de la foto del comprobante.

Prueba de concurrencia contra la base real (crea datos de prueba y los borra):
```powershell
.\.venv\Scripts\python.exe scripts\prueba_concurrencia.py
```

## Reglas que ya cumple
- Sin `DATABASE_URL` el servicio no arranca.
- Sin base disponible responde `503` con `Retry-After: 5`, sin dejar la petición colgada.
- 5 claves incorrectas bloquean la cuenta 15 minutos; 10 inicios por minuto y por IP.
- Administrador: sesión de 8 horas. Vendedor: sin caducidad por tiempo, solo revocación.
- Las claves y tokens nunca se guardan en claro (scrypt y SHA-256).
- Las tablas tienen RLS activo en Supabase.

## Google Drive (una sola vez)
1. Pon `GOOGLE_DRIVE_CLIENT_ID` y `GOOGLE_DRIVE_CLIENT_SECRET` en `.env`.
2. Ejecuta `.\.venv\Scripts\python.exe scripts\autorizar_drive.py`, inicia sesión con la cuenta del administrador y acepta el permiso. El token se guarda solo en `.env`.
3. Reinicia la API.
