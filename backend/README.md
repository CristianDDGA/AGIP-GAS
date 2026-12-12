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

Token: `Authorization: Bearer <token>`. Errores: `{"error": "código", "mensaje": "texto"}`.

## Reglas que ya cumple
- Sin `DATABASE_URL` el servicio no arranca.
- Sin base disponible responde `503` con `Retry-After: 5`, sin dejar la petición colgada.
- 5 claves incorrectas bloquean la cuenta 15 minutos; 10 inicios por minuto y por IP.
- Administrador: sesión de 8 horas. Vendedor: sin caducidad por tiempo, solo revocación.
- Las claves y tokens nunca se guardan en claro (scrypt y SHA-256).
- Las tablas tienen RLS activo en Supabase.
