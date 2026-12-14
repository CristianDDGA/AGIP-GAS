# Despliegue de la API en Render

Solo se publica el **backend**. La base está en Supabase.

## Pasos (los hace el dueño de las cuentas)
1. Crea el proyecto en Supabase y aplica el esquema desde tu computadora: `cd backend` y `python database.py`.
2. Crea el administrador: `python crear_admin.py --usuario admin`.
3. En Render: **New → Blueprint**, elige el repositorio y la rama. Render lee `render.yaml`.
4. Completa en el panel `DATABASE_URL` (la misma de `backend/.env`) y `CORS_ORIGINS` (el origen del panel Flutter web).
5. Espera el despliegue y abre `https://<servicio>.onrender.com/api/salud`: debe responder `"estado":"ok"`.

## Cosas a tener en cuenta
- **Plan gratuito:** el servicio se duerme tras ~15 minutos sin uso; la primera petición tarda 30–60 segundos.
- **Sin base:** el servicio no arranca sin `DATABASE_URL`, y si la base cae responde 503 con `Retry-After`.
- **Un solo proceso:** el límite de peticiones vive en memoria. Con más procesos habría que moverlo a la base.
- **Secretos:** nunca en el repositorio. Las claves de Supabase van al panel de Render.

## Google Drive en Render
Además de `DATABASE_URL` y `CORS_ORIGINS`, agrega en el panel de Render las variables:
- `GOOGLE_DRIVE_CLIENT_ID` y `GOOGLE_DRIVE_CLIENT_SECRET` (los mismos de `backend/.env`).
- `GOOGLE_DRIVE_REFRESH_TOKEN` (el que quedó en `backend/.env` después de `scripts/autorizar_drive.py`).

Con esas tres variables, las fotos y las hojas diarias se suben a la cuenta del administrador.
