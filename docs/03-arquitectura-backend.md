# Arquitectura del backend – AGIP-GAS (VEPAGAS)

Estado: **backend funcional en `develop`**. Pendientes: Google Drive (espera el ID de cliente), despliegue en Render y la app Flutter. Última revisión: 2026-12-13.

Sistema para registrar la venta diaria de cilindros de GLP y generar la hoja de registro oficial para el SRI.

## 1. Principios
- Un solo servicio Flask, solo API JSON. Las interfaces (vendedor y administrador) están en **Flutter**, en un proyecto aparte.
- Capas: `routes → services → database → Supabase`. Un servicio por tabla (`usuario_service`, `dispositivo_service`, `auditoria_service`), y reglas de negocio en `auth_service`, `venta_service`, `precio_service`, `cuenta_service`, `vendedor_service` y `reporte_service`.
- La base de datos es la fuente oficial. Las reglas que deben cumplirse aunque dos teléfonos actúen a la vez (límite de tanques, fila ocupada, anulaciones, contador de fallos) están en **restricciones y sentencias atómicas de PostgreSQL**, no solo en Python.
- Nada se borra: las ventas se anulan, los vendedores se desactivan, los teléfonos se revocan.

## 2. Despliegue
| Pieza | Servicio | Nota |
|---|---|---|
| API Flask | Render (plan gratuito) | Un proceso, 4 hilos (`render.yaml`). Se duerme tras 15 minutos sin uso. |
| Base de datos | Supabase, PostgreSQL (São Paulo) | Pool de 5 conexiones (el plan gratuito permite 15). RLS activo en todas las tablas. Sin copias automáticas. |
| Fotos de comprobantes | Google Drive del administrador | Pendiente. Mientras tanto, la foto queda en la tabla `comprobantes`. |

Ver `docs/DESPLIEGUE_RENDER.md`.

## 3. Arquitectura
```mermaid
flowchart LR
  subgraph Cliente
    M["App Flutter (vendedor)<br/>base local + cola de envío"]
    W["App o web Flutter (administrador)"]
  end
  subgraph Render
    F["API Flask (solo JSON)"]
  end
  DB[("Supabase · PostgreSQL")]
  G["Google Drive (pendiente)"]
  M -- "HTTPS · JSON" --> F
  W -- "HTTPS · JSON" --> F
  F --> DB
  F -. "pendiente" .-> G
```

| Problema | Decisión |
|---|---|
| Sin internet | El teléfono guarda primero y envía después (pendiente de la app) |
| Reenvíos | Cada venta tiene un UUID generado por el teléfono; reenviar no duplica |
| Límite de 4 tanques por cédula y día | `INSERT ... ON CONFLICT ... WHERE`, una sola sentencia |
| Una fila de hoja, una cédula | `UNIQUE (vendedor_id, fecha, hoja, fila)` |
| Anular dos veces | Bloqueo del registro del día y `UPDATE` condicional |
| Contador de fallos de login | Un solo `UPDATE` atómico |
| Precio cambiado | Cada venta guarda su precio; si no coincide con el historial, queda `requiere_revision` |

## 4. Modelo de datos (`backend/database/schema.sql`)
| Tabla | Para qué |
|---|---|
| `usuarios` | Administrador y vendedores (`rol`, `activo`, intentos fallidos y bloqueo) |
| `dispositivos` | Sesiones: huella SHA-256 del token, caducidad (solo administrador) y revocación |
| `auditoria` | Quién hizo qué; nunca guarda claves, PIN ni tokens |
| `precios` | Historial del precio. Se agrega, nunca se edita. Precio inicial USD 1.65 |
| `cuentas_bancarias` | Historial de la cuenta para transferencias |
| `registros_diarios` | Una línea por cédula y día, con el total de tanques (máximo 4) |
| `ventas` | Cada compra o anulación; `id` UUID del teléfono |
| `comprobantes` | SHA-256 de la foto de cada transferencia; `contenido` (BYTEA) hasta confirmar la copia en Drive |

Dinero en centavos (enteros). Fechas en hora de Ecuador (UTC-5).

## 5. Reglas de negocio
- **Negocio:** cédula, cantidad (1 a 4 tanques) y forma de pago. Sin nombres ni dirección en la base; las columnas de la hoja quedan vacías. Hojas de 20 filas; la venta 21 abre otra hoja.
- **Cédula:** se valida por algoritmo (dígito verificador, provincia, tercer dígito). No se consulta al Registro Civil.
- **Compras del mismo día:** una cédula suma tanques en su línea del día, aunque venga de otro vendedor. Máximo 4 por día.
- **Anulaciones:** el vendedor anula sus propias ventas, de cualquier día; el administrador, cualquiera. La venta anulada no se borra.
- **Fechas de venta:** entre hoy y 7 días atrás (el teléfono puede enviar ventas de días sin internet).
- **Transferencias:** exigen el SHA-256 de la foto, que debe ser un JPEG real de hasta 2 MB.
- **Hojas PDF:** solo muestran ventas vigentes. Las filas se numeran 1, 2, 3… al imprimir; en la base cada venta conserva su número original.

## 6. Autenticación
| | Administrador | Vendedor |
|---|---|---|
| Credencial | Usuario y contraseña (10 o más caracteres) | Usuario y PIN de 6 dígitos |
| Sesión | Token en `Authorization: Bearer`, caduca a las 8 horas | Token por teléfono, sin caducidad por tiempo |
| Revocación | Al cerrar sesión o revocar el dispositivo | Lo mismo, y al desactivar al vendedor |
| Bloqueo | 5 fallos seguidos bloquean 15 minutos | Igual |
| Límite de inicios | 10 por minuto y por IP | Igual |

Contraseñas y PIN con scrypt; tokens guardados solo como SHA-256. Los errores responden `{"error", "mensaje"}` sin detalles internos.

## 7. Rutas
Ver la tabla completa en `backend/README.md`. Resumen:
- **Sesión:** `POST/DELETE /api/sesion`
- **Configuración para el teléfono:** `GET /api/configuracion`
- **Precio y cuenta:** `GET/POST /api/precio`, `GET/POST /api/cuenta`
- **Ventas:** `POST /api/ventas` (lote de hasta 50), `GET /api/ventas`, `PUT /api/ventas/<id>/comprobante`, `POST /api/ventas/<id>/anulacion`
- **Vendedores (administrador):** `GET/POST /api/vendedores`, `POST /api/vendedores/<id>/estado`, `POST /api/vendedores/<id>/revocar`
- **Reportes (administrador):** `GET /api/reportes/ventas.csv`, `GET /api/reportes/hojas.pdf`

## 8. Seguridad
| Amenaza | Medida |
|---|---|
| Interceptar | HTTPS en Render; sin CORS abierto (lista blanca en `CORS_ORIGENES`) |
| Adivinar claves | Bloqueo, límite por IP y tiempo de respuesta parejo |
| Teléfono perdido | Revocar su sesión; el vendedor desactivado corta todos sus teléfonos |
| Inyección SQL | Solo consultas con parámetros |
| Archivos maliciosos | Solo JPEG verificado por su cabecera, de hasta 2 MB |
| Fórmulas en Excel | Los valores que empiezan por `= + - @` se neutralizan en el CSV |
| Fuga de secretos | Variables de entorno (`backend/.env`, que Git ignora, o el panel de Render) |
| Base expuesta por la API automática de Supabase | RLS activo y sin políticas; solo el backend se conecta |

## 9. Pendiente
1. **Google Drive:** subir las fotos y vaciar `comprobantes.contenido` al confirmar. Necesita el ID de cliente OAuth del administrador.
2. **Despliegue en Render:** `render.yaml` y `docs/DESPLIEGUE_RENDER.md` listos; falta crear el servicio.
3. **App Flutter:** interfaz del vendedor (venta, sin internet, cola de envío) y del administrador.
4. **Anulaciones en lote:** hoy una a la vez.
5. **Modo sin internet:** numeración de filas offline y cola de sincronización; se decide con la app.

## 10. Decisiones tomadas
- Flutter para todas las interfaces; Flask solo como API.
- Render (aplicación) y Supabase (base) en plan gratuito, con sus límites.
- PIN de 6 dígitos para vendedores; contraseña de administrador de 10 o más caracteres.
- Sin segundo factor por ahora.
- Sin CSRF ni cookies: la API usa tokens Bearer.
- Historial de precios y cuentas: se agrega, nunca se edita.
- Las ventas no se borran: se anulan.
