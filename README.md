# AGIP-GAS · Venta diaria de cilindros GLP (VEPAGAS)

Sistema para registrar la venta diaria de cilindros de gas y generar las hojas de registro para el SRI.

- **App móvil** para vendedores (funciona sin internet) — *por construir, en Flutter*
- **Panel del administrador** — *por construir, en Flutter (en otro proyecto)*
- **Backend** Flask (MVC), solo API JSON, en Render; base de datos en Supabase; comprobantes en Google Drive

## Estado
| Parte | Estado |
|---|---|
| Análisis y diseño | `docs/` |
| Prototipos navegables | Fuera del repositorio: carpeta local `Documents\AGIP-prototipo` (abrir los `.html` en el navegador; datos de ejemplo) |
| Backend | `backend/` — pasos 1 a 3 de 9: estructura MVC, modelos, migraciones y autenticación |
| Primer intento con Apps Script | `legacy-apps-script/` (descartado) |

## Documentos
0. **[Cómo retomar el trabajo](docs/00-reanudar-trabajo.md)** (estado, decisiones y preparación de una computadora nueva)
1. [Análisis y alcance](docs/01-analisis-y-alcance.md)
2. [Diseño de interacción](docs/02-diseno-ihc.md)
3. [Arquitectura del backend](docs/03-arquitectura-backend.md)

## Backend
Instrucciones en [backend/README.md](backend/README.md). Los secretos van en variables de entorno, nunca en el repositorio.

> Los datos de los prototipos son inventados. `Registro_Venta_GAS.pdf` es el formato de la hoja de registro.
