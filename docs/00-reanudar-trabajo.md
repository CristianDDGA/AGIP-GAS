# Cómo retomar el trabajo (punto de partida tras formatear)

Último estado documentado: 2026-12-09. Este archivo existe porque el historial de la conversación con Claude **no** se guarda en el repositorio: lo que no esté aquí o en `docs/` se pierde al formatear.

## 1. Qué hay y qué falta
| Parte | Estado |
|---|---|
| Análisis, diseño de interacción y arquitectura | Hechos (`docs/01`, `02`, `03`) |
| Prototipos de la app móvil y del panel web | Hechos y aprobados. Fuera del repositorio: carpeta local `Documents\AGIP-prototipo` |
| Backend Flask (solo API) | **Completo en `develop`**: sesiones, precios, cuentas, vendedores, ventas (con anulaciones en lote), comprobantes, reportes CSV y PDF, y Google Drive. Ver `backend/README.md` |
| Pruebas | 76 con base falsa, más `scripts/prueba_concurrencia.py` y `scripts/prueba_flujo.py` contra Supabase |
| Colección de Postman | `docs/postman/` |
| Google Drive (fotos y hojas diarias) | **Hecho**: fotos de comprobantes y un PDF por día, en carpetas por año y mes |
| Despliegue en Render | **Pendiente**: `render.yaml` y `docs/DESPLIEGUE_RENDER.md` listos; falta crear el servicio |
| App Flutter (vendedor y administrador) | **Pendiente**: el próximo paso del frente |
| Modo sin internet | **Pendiente**: se diseña junto con la app |

Diseño actual del backend: `docs/03-arquitectura-backend.md`. El diseño de autenticación del paso 3 (`docs/04`) está implementado; lo que cambió está en `backend/README.md`.

## 2. Decisiones ya tomadas (no volver a discutirlas sin motivo)
- **Negocio:** la app registra cédula + cantidad (1 a 4 tanques) + forma de pago. Sin nombres, dirección, IVA ni factura. Precio oficial parametrizado (hoy **USD 1.65**); lo cambia solo el administrador. Hojas de 20 filas; la venta 21 abre otra hoja. Las ventas no se editan ni se borran: se **anulan**.
- **Cédula:** se valida solo por algoritmo; la existencia real se verifica a mano en el SRI.
- **Roles:** Administrador (panel en Flutter) y Vendedor (app móvil en Flutter). Sin sub-administradores.
- **Alcance del backend:** solo API JSON, sin HTML ni plantillas. Se prueba con Postman; el consumo lo hace Flutter.
- **Pago por transferencia:** dentro de la pantalla de venta; foto del comprobante obligatoria; las fotos se guardan en el **Google Drive del administrador**. El QR queda para otra actualización.
- **Sin internet:** el móvil guarda primero y envía después, por internet o por archivo exportado (USB/Bluetooth).
- **Tecnología:** móvil y panel en **Flutter** (APK); servidor en **Flask (MVC)**, solo API; **Render** (aplicación) + **Supabase** (PostgreSQL) en plan gratuito, aceptando sus límites (`docs/03`, sección 12).
- **Seguridad:** HTTPS, token por teléfono revocable, **PIN de 6 dígitos**, contraseña de administrador de 10 o más caracteres, RLS activado en Supabase.
- **Diseño visual:** marca VEPAGAS (rojo, amarillo, negro); panel del administrador con menú lateral oscuro.

## 3. Preguntas todavía abiertas
1. ¿Una misma cédula puede comprar más de una vez al día? (hoy solo avisa)
2. ¿Cada vendedor lleva su propia numeración de hojas? (supuesto actual: sí)
3. ¿Cuánto tiempo se conservan ventas y comprobantes? (Ley de Protección de Datos Personales)
4. Copia de seguridad periódica: Supabase gratuito **no** hace copias automáticas.
5. ¿Segundo factor para el administrador?
6. ¿Estado "Pendiente / Verificada" por hoja para el control en el SRI? (opcional)
7. Los prototipos aún muestran PIN de 4 dígitos; la versión real usará 6.
8. La hoja impresa original lleva el logo de Comercial Dieguito, que no está incluido.

## 4. Preparar la computadora nueva
Instalar: **Git**, **Python 3.14** (la versión usada), **VS Code** (opcional), **Claude Code**. Más adelante: **Flutter 3.47** (para la app móvil) y **Docker** (solo si se prueba contra PostgreSQL local).

```powershell
git config --global user.name "CristianDDGA"
git config --global user.email "<tu correo o el noreply de GitHub>"
git clone https://github.com/CristianDDGA/AGIP-GAS.git
cd AGIP-GAS\backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python -m unittest
```
Deben pasar 42 pruebas. Luego la base de desarrollo y el servidor:
```powershell
python -m flask --app wsgi db upgrade
python -m flask --app wsgi run
```
y abrir http://127.0.0.1:5000/salud

> Notas:
> - Este procedimiento no se probó en una computadora limpia. Si algo falla, corregir y anotarlo aquí.
> - Si Windows responde "no se encontró Python", se abrió el atajo de la Microsoft Store: instalar Python desde python.org marcando "Add to PATH", o desactivar ese atajo en Configuración → Aplicaciones → Configuración avanzada → Alias de ejecución de aplicaciones.

## 5. Cuentas y secretos (no están en el repositorio)
- **GitHub:** al primer `git push` se pedirá iniciar sesión de nuevo.
- **Render y Supabase:** crear o volver a entrar a las cuentas. Las claves (contraseña de la base de datos, `DATABASE_URL`) se guardan en un **gestor de contraseñas** y se pegan en las variables de entorno de Render. Nunca en el repositorio ni en una conversación.
- **Google Drive:** la autorización del paso 7 se hace desde la cuenta del administrador.

## 6. Qué se pierde al formatear
- La conversación con Claude y su memoria local (por eso existe este archivo).
- La base de datos de desarrollo `backend/instance/` (se recrea con `db upgrade`).
- Cualquier archivo `.env` (solo existe `backend/.env.example`, con los nombres).

## 7. Cómo seguir con Claude
Abrir la carpeta del proyecto en Claude Code y escribir, por ejemplo:

> Lee `docs/00-reanudar-trabajo.md` y `docs/03-arquitectura-backend.md`. Seguimos con el paso 3 del backend: autenticación y roles. No escribas código antes de mostrarme el diseño. No te pongas como autor ni coautor en commits.
