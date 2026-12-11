# Arquitectura del backend – VEPAGAS

Estado: **aprobada**. Se construye paso a paso (sección 10); pasos 1, 2 y 3 completados.

**Cambio de alcance:** el backend es solo API JSON. No tiene páginas HTML. Las interfaces del vendedor y del administrador se construyen en **Flutter**, en un proyecto aparte (ver sección 11, decisión 1).

## 1. Principios
- Proyecto pequeño: un solo servicio, pocas piezas y cada una con un motivo.
- MVC, SOLID y código limpio.
- El teléfono funciona sin internet; el servidor es la fuente oficial de los datos ya enviados.
- Se manejan cédulas y comprobantes bancarios: seguridad desde el diseño.

**No usaremos** (no aportan a este tamaño): microservicios, contenedores orquestados (Kubernetes), colas de mensajes externas, caché distribuida ni GraphQL.

## 2. Modelos de servicio y despliegue en la nube
| Modelo | Qué administraríamos | Uso en el proyecto |
|---|---|---|
| IaaS (máquina virtual) | Sistema operativo, parches, servidor web, certificados, copias | No: demasiado mantenimiento |
| **PaaS** | Solo la aplicación y sus datos | **Sí: aquí corre Flask y la base de datos** |
| **SaaS** | Nada; se usa el servicio | **Google Drive** para los comprobantes |

Despliegue: **nube pública**. Dos entornos: *desarrollo* (tu computadora) y *producción* (PaaS).

Propuesta: **Render** (aplicación) y **Supabase** (base de datos); ver sección 12. Criterios: Python, HTTPS incluido, base de datos con copias automáticas, almacenamiento que no se borre al reiniciar y costo. Los planes gratuitos suelen dormir el servicio o borrar el disco: hay que verificarlo antes de elegir.

## 3. Arquitectura distribuida
```mermaid
flowchart LR
  subgraph Cliente
    M["App Flutter (vendedor)<br/>base local + cola de envío"]
    W["App o web Flutter (administrador)"]
  end
  subgraph PaaS
    F["API Flask (MVC, solo JSON)"]
    DB[("Base de datos")]
  end
  G["Google Drive (SaaS)"]
  M -- "HTTPS · API JSON" --> F
  W -- "HTTPS · API JSON" --> F
  F --> DB
  F -- "API de Drive" --> G
  M -. "archivo por USB/Bluetooth" .-> W
```

| Problema distribuido | Decisión |
|---|---|
| Sin conexión | El móvil guarda primero y envía después |
| Envíos repetidos | Identificador único por venta; reenviar no duplica (idempotencia) |
| Datos desfasados | Consistencia eventual: la web muestra el último envío de cada teléfono |
| Conflictos | Las ventas no se editan; solo pasan a anuladas. Una fila ocupada se rechaza |
| Precio cambiado | Cada venta guarda su precio; se valida contra el historial |
| Fallos de red | Reintentos con espera creciente |
| Fallo de Drive | La foto queda pendiente en la base de datos hasta confirmar la copia |

## 4. MVC en Flask
| Capa | Responsabilidad | No debe |
|---|---|---|
| **Modelo** | Entidades y acceso a la base de datos | Conocer peticiones HTTP |
| **Vista** | Formato JSON de la API (no hay HTML: la interfaz es Flutter) | Tomar decisiones de negocio |
| **Controlador** | Recibir la petición, comprobar permisos y delegar | Contener reglas ni consultas |
| Servicios (apoyo) | Reglas de negocio: venta, precio, sincronización | Depender de Flask |

La capa de *servicios* no es parte clásica de MVC; se añade para que los controladores sean delgados y las reglas se prueben solas.

```
backend/
  app/
    controllers/   auth, ventas, precio, vendedores, cuenta
    models/        usuario, venta, precio, cuenta, comprobante
    views/         serializers (JSON) y errores
    services/      reglas de negocio
    security/      sesiones, claves, permisos
    integrations/  Google Drive
    config.py      configuración por entorno
  migrations/      cambios de la base de datos
  tests/
```

## 5. SOLID, aplicado a este proyecto
| Principio | Aplicación concreta |
|---|---|
| **S** responsabilidad única | Un archivo por tema: validar cédula, registrar venta y copiar a Drive van separados |
| **O** abierto/cerrado | Añadir el pago por QR sin reescribir el registro de ventas |
| **L** sustitución | El almacén de fotos de prueba (carpeta local) reemplaza al de Drive sin cambiar nada más |
| **I** interfaces pequeñas | El servicio de ventas solo recibe lo que usa: guardar y consultar ventas |
| **D** inversión de dependencias | Los servicios reciben el repositorio y el almacén; no los crean por dentro |

Código limpio: nombres en español del negocio, funciones cortas, sin valores sueltos (máx. 4 tanques y 20 filas en un solo lugar), pruebas para cada regla.

## 6. Datos
`usuario` · `dispositivo` · `precio` (historial) · `cuenta_bancaria` (historial) · `venta` · `comprobante` · `auditoria`

- Dinero en centavos (enteros).
- Nada se borra: ventas anuladas y vendedores desactivados.
- Base de datos: **PostgreSQL** gestionado en producción. SQLite solo para desarrollo si el comportamiento coincide en las pruebas.

Implementado en `backend/app/models` con la migración `0001`. Las reglas (1–4 tanques, 20 filas, total = precio × cantidad, fila única) también las hace cumplir la base de datos.

## 7. Autenticación y autorización
| | Administrador (Flutter) | Vendedor (Flutter, móvil) |
|---|---|---|
| Credencial | Usuario + contraseña (mín. 10) | Usuario + PIN la primera vez, con internet |
| Después | Token propio del dispositivo, en `Authorization: Bearer`, revocable | Token propio del teléfono, revocable |
| Vigencia | 8 horas (propuesta, paso 3) | Larga; se revoca al desactivar al vendedor o perder el teléfono |
| Sin internet | No aplica | Desbloqueo local con PIN; token en el almacén seguro de Android |
| Extra | Segundo factor (código temporal) recomendado, pendiente | Bloqueo tras 5 intentos |

Detalle del paso 3: `docs/04-diseno-paso-3-autenticacion.md`. Sin cookies ni CSRF: la API no usa sesiones de navegador.

- Contraseñas y PIN: solo se guarda su resumen con sal (scrypt).
- Autorización por **roles** (Administrador, Vendedor), comprobada en el servidor en cada petición.
- El vendedor solo accede a sus ventas; su identidad sale de la sesión, nunca de los datos enviados.
- Tokens opacos guardados como resumen, porque se pueden revocar al instante.
- PIN de **6 dígitos** (aprobado).

## 8. Seguridad
| Amenaza | Medida |
|---|---|
| Interceptar la comunicación | Solo HTTPS |
| Adivinar claves | Límite de intentos y bloqueo temporal |
| Teléfono perdido | Revocar su token; datos locales cifrados |
| Alterar precio o total | El servidor valida contra el historial y recalcula |
| Alterar el archivo sin internet | Firmado y cifrado con una clave propia de cada teléfono |
| Inyección de SQL o de código | Consultas parametrizadas; entradas validadas antes de llegar a la base |
| Archivos maliciosos | Solo imágenes JPEG, con tamaño máximo |
| Fuga de secretos | Variables de entorno; nada de claves en el código ni en el APK |
| Acceso excesivo a Drive | Permiso limitado a los archivos creados por la app (`drive.file`) |
| Pérdida de datos | Copias automáticas y prueba de restauración |
| Disputas | Registro de auditoría: quién cambió precio, cuenta o vendedores y quién anuló |
| Datos personales (LOPDP) | Guardar lo mínimo, definir plazo de conservación y quién accede |

Principios: mínimo privilegio, defensa en capas, denegar por defecto y no confiar en el cliente.

## 8b. Seguridad específica de la API
| Medida | Detalle |
|---|---|
| Transporte | Solo HTTPS; sin respaldo en HTTP |
| Identidad | Token propio de cada teléfono en `Authorization: Bearer`; se guarda solo su resumen; revocable |
| Permisos | Rol y propiedad del registro comprobados en cada petición; denegar por defecto |
| Abuso | Límite de intentos de inicio de sesión y de peticiones por usuario e IP |
| Entradas | Validación estricta de tipos, rangos y tamaño; máximo de ventas por lote; solo JPEG |
| Repeticiones | Identificador único por venta (idempotencia) |
| Origen web | Sin CORS abierto; si el panel Flutter web llama desde otro dominio, lista blanca de orígenes por variable de entorno (decisión 5 del paso 3) |
| Errores y registros | Mensajes genéricos hacia fuera; los registros no guardan cédulas, claves ni tokens |
| Secretos | Variables de entorno del proveedor |
| Base de datos en Supabase | Solo Flask se conecta. Desactivar la API automática de datos o activar RLS en todas las tablas; ninguna clave de Supabase dentro del APK |

## 9. Funciones de la API (contrato, sin código)
| Función | Quién |
|---|---|
| Iniciar y cerrar sesión | Ambos |
| Consultar precio y cuenta | Ambos |
| Enviar ventas y anulaciones | Vendedor |
| Consultar ventas y comprobantes | Vendedor (propios), Administrador (todos) |
| Cambiar precio y cuenta | Administrador |
| Crear, editar, desactivar vendedores y revocar teléfonos | Administrador |
| Importar archivo y descargar registros | Administrador |

La API lleva versión (`/api/v1`) para no romper teléfonos que no se hayan actualizado.

## 9b. Lista de endpoints y rutas
**API móvil (5)**
| # | Método y ruta | Para qué |
|---|---|---|
| 1 | `POST /api/v1/sesion` | Iniciar sesión y registrar el teléfono |
| 2 | `DELETE /api/v1/sesion` | Cerrar sesión |
| 3 | `GET /api/v1/configuracion` | Precio y cuenta bancaria |
| 4 | `POST /api/v1/ventas` | Ventas y anulaciones en lote |
| 5 | `PUT /api/v1/ventas/{id}/comprobante` | Foto del comprobante |

**Rutas del administrador (18, API JSON, prefijo `/api/v1/admin`)**
Son las funciones que antes eran páginas web. Ahora devuelven JSON y la interfaz la pinta Flutter. Los nombres exactos se fijan en cada paso.
| Módulo | Método y ruta (propuesta) |
|---|---|
| Registros (4) | `GET /registros` · `GET /registros/imprimir` · `GET /registros/csv` · `GET /comprobantes/{id}` |
| Importar (2) | `GET /importar` · `POST /importar` |
| Precio (2) | `GET /precio` · `POST /precio` |
| Cuenta (2) | `GET /cuenta` · `POST /cuenta` |
| Vendedores (7) | `GET /vendedores` · `POST /vendedores` · `GET /vendedores/{id}` · `PUT /vendedores/{id}` · `POST /vendedores/{id}/estado` · `POST /vendedores/{id}/revocar` · `GET /vendedores/nuevo` (plantilla de alta, si Flutter la necesita) |
| Sin internet (1) | `GET /actualizacion` |

La sesión del administrador usa las rutas 1 y 2 de la API móvil (`/api/v1/sesion`), porque ambos roles entran igual.

**Monitoreo (1):** `GET /salud`. **Total: 24** (5 + 18 + 1).

## 10. Orden de construcción (tras aprobar)
1. Estructura MVC, configuración y pruebas.
2. Modelos y migraciones.
3. Autenticación y roles.
4. Ventas y sincronización.
5. Precio, cuenta y vendedores.
6. Funciones del administrador en la API (la interfaz va en Flutter).
7. Google Drive.
8. Despliegue en PaaS.
9. App móvil.

## 11. Decisiones por confirmar
1. **Decidido:** Flutter para todas las interfaces (app del vendedor y panel del administrador); Flask solo como API JSON.
2. **Decidido:** Render + Supabase en plan gratuito, aceptando los límites de la sección 12. Pendiente definir la copia de seguridad periódica.
3. **Decidido:** PIN de 6 dígitos para vendedores.
4. **Segundo factor** para el administrador.
5. **Cuánto tiempo** se conservan ventas y comprobantes.
6. **Hecho:** la carpeta `backend/` anterior se reemplazó por la estructura MVC.

## 12. Despliegue gratuito: Render + Supabase
Condiciones consultadas el 2026-12-08; verificar antes de desplegar.

| Pieza | Servicio | Límites del plan gratuito que nos afectan |
|---|---|---|
| Aplicación Flask | Render (servicio web) | Se duerme tras 15 min sin tráfico y tarda cerca de 1 min en despertar; 750 horas al mes; el disco se borra al reiniciar, redesplegar o dormir |
| Base de datos | Supabase (PostgreSQL) | 500 MB; el proyecto se pausa tras 1 semana sin actividad; 2 proyectos activos; **sin copias automáticas** |
| Fotos | Google Drive | Espacio de la cuenta del administrador |
| Dominio y HTTPS | Subdominio `onrender.com` | Incluidos |

- **No usar** la base PostgreSQL gratuita de Render: caduca a los 30 días.
- Conexión desde Render a Supabase: *shared pooler* en modo sesión (la conexión directa del plan gratuito usa IPv6).
- No guardar nada importante en el disco de Render; una foto pendiente de copiar queda en la base de datos.
- Hace falta una exportación periódica propia como copia de seguridad.
- La app móvil debe tolerar la demora del primer envío (tiempo de espera amplio y reintento).

**DuckDNS:** asigna gratis un nombre `*.duckdns.org` a una dirección IP (registros A, AAAA y TXT). Sirve si el servidor está en una máquina propia o virtual. Con Render no es necesario.

Fuentes: <https://render.com/docs/free> · <https://supabase.com/pricing> · <https://supabase.com/docs/guides/database/connecting-to-postgres> · <https://www.duckdns.org/spec.jsp>
