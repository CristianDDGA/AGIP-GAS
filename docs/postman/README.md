# Pruebas de la API con Postman

## Antes de empezar
1. Arranca la API en tu computadora (PowerShell, dentro de `backend`):
   ```powershell
   .\.venv\Scripts\python.exe app.py
   ```
2. Importa `AGIP-GAS.postman_collection.json` en Postman (**Import**).
3. En la colección, pestaña **Variables**, pon:
   - `admin_clave`: la contraseña del administrador que creaste.
   - `sha256_foto`: el SHA-256 del JPEG que vas a subir. Cálculo en PowerShell:
     ```powershell
     Get-FileHash -Algorithm SHA256 "C:\ruta\foto.jpg"
     ```
4. Ten a mano un JPEG de prueba (el mismo archivo cuyo SHA-256 pusiste).

## Orden de ejecución
Las carpetas se ejecutan en orden, con **Run collection** o una por una:

| Carpeta | Qué comprueba |
|---|---|
| 0 · Preparación | Entra como admin, crea la cuenta para transferencias y el vendedor de prueba |
| 1 · Sesiones | Clave mala (401), vendedor entra, vendedor en ruta de admin (403), sin token (401) |
| 2 · Ventas | Lote, foto correcta, foto distinta (400), límite de 4 tanques, duplicada, anulación |
| 3 · Reporte | CSV de ventas de hoy con la sesión de admin |

En **Lote** se pide elegir el archivo JPEG en el cuerpo de **Subir foto** (pestaña Body, binary).

## Notas
- Las cédulas, la hoja y los IDs de venta se generan solos en cada ejecución.
- Las ventas quedan en la base real de Supabase. La API no borra registros, así que no las elimines a mano sin revisar.
- Si el vendedor ya existe, la petición responde 409 y la prueba lo acepta.
