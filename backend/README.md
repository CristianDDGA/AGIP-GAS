# Backend VEPAGAS (Flask, MVC)

Arquitectura: `../docs/03-arquitectura-backend.md`

| Carpeta | Responsabilidad |
|---|---|
| `app/controllers` | Reciben peticiones y delegan |
| `app/models` | Entidades y acceso a datos |
| `app/views` | Plantillas y formato JSON |
| `app/services` | Reglas de negocio |
| `app/security` | Sesiones, claves, permisos y cabeceras |
| `app/integrations` | Google Drive |

## Ejecutar en tu computadora (PowerShell, dentro de `backend`)
```powershell
flask --app "app:crear_app('desarrollo')" run
```
Luego abre http://127.0.0.1:5000/salud

## Base de datos
Primera vez (en desarrollo usa SQLite en `instance/`):
```powershell
$env:APP_ENTORNO = "desarrollo"
```
```powershell
python -m flask --app wsgi db upgrade
```
Tras cambiar un modelo: `python -m flask --app wsgi db migrate -m "descripción"`, revisar el archivo generado y aplicar con `db upgrade`. Una tabla nueva debe activar RLS en su migración.

## Pruebas
```powershell
python -m unittest -v
```

Estado: paso 2 (modelos y migraciones). Aún no hay autenticación ni lógica de negocio.
