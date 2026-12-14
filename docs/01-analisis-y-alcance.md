# Análisis y alcance – Venta diaria de cilindros GLP

**Cliente:** Distribuidor de GLP "Comercial Dieguito" – VEPAGAS
**Plataformas:** app móvil Flutter para vendedores (Android, APK, **funciona sin internet**) y **aplicación web** para el administrador.
**Fase actual:** 1 – Análisis y prototipo (sin código de producción todavía)

## 1. Flujo del negocio
1. Un cliente llega a la bodega y pide N tanques.
2. El vendedor registra en la app la **cédula**, la **cantidad** y la **forma de pago** (con foto del comprobante si es transferencia).
3. La app valida la cédula y calcula: `total = cantidad × precio oficial`.
4. La app indica **en qué fila (Nro.)** de la hoja impresa anotar los datos.
5. A mano, en la hoja impresa: nombres y apellidos, dirección y firma.
6. Al cerrar el día, la app imprime la hoja con el formato oficial (20 filas por hoja, TOTAL al pie).

## 2. Requerimientos funcionales (fase 1)
| ID | Requerimiento |
|----|---------------|
| RF-01 | Registrar venta con cédula + cantidad. No se capturan nombres. |
| RF-02 | Validar la cédula por algoritmo (módulo 10). La existencia real se verifica después, de forma manual, en el SRI (ver R-1). |
| RF-03 | Precio oficial parametrizado; solo el administrador lo modifica. Hoy: **USD 1.65**. |
| RF-04 | **Sin IVA ni facturación:** el gas es subsidiado y el registro al SRI reemplaza la factura. No existe parámetro de IVA. |
| RF-05 | Un cambio de precio rige solo hacia adelante; las ventas guardadas conservan su precio. |
| RF-06 | Historial de cambios de precio (fecha, valor anterior, nuevo, quién). |
| RF-07 | Hoja con numeración 1–20 y TOTAL. Al llenarse se abre automáticamente la hoja 2, 3… (como el proceso manual: ~3 hojas por día). |
| RF-08 | Generar PDF con el formato `Registro_Venta_GAS.pdf` (lugar, fecha, distribución, filas, TOTAL). |
| RF-09 | Avisar si la misma cédula ya compró en el día (aviso, no bloqueo). |
| RF-10 | **Historial:** el vendedor ve en el móvil el suyo (lo registrado en su teléfono). El administrador ve en la **web** el de todos, filtra por fechas y vendedor, imprime las hojas con el formato oficial y descarga los registros. |
| RF-11 | Las hojas guardadas son de solo lectura: no se editan ni borran; la reimpresión se marca como "Reimpresión". Cada hoja conserva el precio vigente el día de la venta. |
| RF-12 | **Anulación:** si hay un error, la venta se anula (no se borra): la fila queda marcada ANULADA, no suma al total y se tacha también en el papel. Pide confirmación y deja constancia. |
| RF-13 | **Usuarios:** el vendedor entra en el móvil con usuario + PIN (debe funcionar sin internet después del primer ingreso). El administrador entra en la web con su propia contraseña. Cada venta queda asociada a su vendedor. |
| RF-14 | **Gestión de vendedores (administrador):** crear vendedores con nombre completo, usuario único (3–20 caracteres) y PIN de 6 dígitos. |
| RF-15 | **Hojas por vendedor:** cada vendedor lleva su propia numeración de hojas (1–20, luego 2, 3…) por día. |
| RF-16 | **Sin internet:** registrar, anular, ver hoja e historial propio funcionan sin conexión; los datos se guardan en el teléfono. |
| RF-17 | **Envío por internet:** cuando hay conexión, el teléfono envía ventas y anulaciones pendientes y recibe precio y vendedores. La app muestra cuántas faltan y la web, el último envío de cada teléfono. |
| RF-18 | **Descarga (web):** exportar los registros filtrados (CSV en el prototipo; Excel/PDF en la versión final). |
| RF-19 | **Camino sin red – registros:** el móvil exporta un archivo; se pasa por USB o Bluetooth y se importa en la web. |
| RF-20 | **Camino sin red – actualización:** la web genera un archivo con precio y vendedores que el móvil importa, con confirmación. |
| RF-21 | **Sin duplicados:** cada venta tiene un identificador único; importar o enviar dos veces no la repite, y una anulación posterior actualiza la venta existente. |
| RF-22 | **Control al importar:** la web rechaza filas con cédula inválida, cantidad fuera de 1–4, total que no cuadra o fila ya ocupada, y marca para revisión precios que no están en el historial. |
| RF-23 | **Cuenta para transferencias:** el administrador asigna banco, tipo, número y titular en la web; el vendedor la ve en el móvil (también sin internet). Llega por internet o por el archivo de actualización, mostrando el cambio antes de aplicarlo. |
| RF-24 | **Pago dentro de la venta:** el vendedor elige Efectivo (por defecto) o Transferencia. Con Transferencia ve la cuenta y debe tomar la foto del comprobante (o elegir una imagen) antes de guardar. La foto queda con la venta, sin internet, y se envía o exporta con ella. No hay una pantalla de pago aparte. |
| RF-25 | **Consulta de comprobantes (web):** ver, ampliar y descargar los comprobantes filtrados por fecha y vendedor. |
| RF-26 | **Respaldo en Google Drive del administrador:** cada comprobante que llegue (por internet o por archivo importado) se copia a la carpeta `VEPAGAS/Comprobantes/AAAA/MM/`, con nombre `fecha_vendedor_hoja-nro.jpg` (sin la cédula en el nombre) y sin duplicarse. La carpeta queda privada. Si Drive falla, la copia queda pendiente y se reintenta. |

## 3. Reglas de negocio
- Cantidad: entero entre **1 y 4 tanques por venta** (regla definida por el negocio).
- Roles y permisos:

| Acción | Vendedor | Administrador |
|---|:-:|:-:|
| Registrar ventas / anular la propia | ✔ | — |
| Imprimir hojas | ✔ (las suyas) | ✔ (todas) |
| Ver historial | ✔ (el suyo) | ✔ (todos, filtro por vendedor) |
| Cambiar el precio oficial | — | ✔ |
| Crear vendedores | — | ✔ |

- El administrador **no registra ventas** y trabaja solo en la **web**; la app móvil es solo para vendedores. Más funciones de administración quedan para después.
- La app **no captura dirección** por ahora (la columna del PDF queda en blanco).
- Las columnas Nombres, Dirección y Firma del PDF salen **en blanco**.

## 4. Decisiones pendientes (necesito tu respuesta)
- **P-3 Tope por cédula al día:** el límite es de 4 tanques por venta. ¿Una misma persona puede volver a comprar el mismo día? Hoy solo se avisa, no se bloquea.
- **P-4 (decidido):** se construyen los dos caminos: envío automático por internet y archivo manual. La computadora del administrador tiene internet.
- **P-5 Vendedores:** se decidió que habrá varios y que el administrador los crea. Pendiente: ¿cuántos y cuántos teléfonos? ¿Cada vendedor tiene su propio celular o se comparte uno? (afecta si los datos deben sincronizarse, ver P-4).
- **P-8 Hojas por vendedor (supuesto mío):** asumí que cada vendedor tiene sus propias hojas, como si cada uno llevara su hoja impresa. ¿Es así, o la numeración de hojas es única por bodega y por día?
- **P-7 Estado de verificación (opcional, no solicitado):** marcar cada hoja o registro como *Pendiente / Verificada* en el SRI. El historial ya permite imprimir; esto solo añadiría el control de qué falta revisar.
- **P-6 (decidido):** cuenta y foto del comprobante entran ahora; el **QR** queda para otra actualización.
- **P-9 (decidido):** las fotos se guardan en el Google Drive del administrador (RF-26).
- **P-11 Servicio central (por decidir en fase 2):** (a) **Google Apps Script** + Hojas de cálculo + Drive: sin costo de servidor y Drive viene integrado, pero tiene cuotas y el inicio de sesión de vendedores se programa aparte; (b) Firebase + copia a Drive: más robusto, con más piezas que configurar. Recomendación: (a) para este volumen, aislando el acceso a datos para poder cambiarlo.
- **P-10 Conservación:** ¿cuánto tiempo se guardan las fotos? Contienen datos bancarios de terceros.

## 5. Riesgos
- **R-1 Existencia de la cédula (resuelto por proceso).** El algoritmo solo prueba que el número está bien formado. La verificación de que existe se hace después, a mano, en el SRI, como ya se hace hoy. No se integra ningún servicio externo, así que la app funciona sin internet y sin costo por consulta. Se siguen tratando datos personales (Ley Orgánica de Protección de Datos Personales): se guardan solo cédula, cantidad y precio.
- **R-5 Archivos manipulados o filtrados.** El archivo contiene cédulas y en el prototipo es texto legible y editable. En la versión final debe ir **cifrado y firmado**, con una clave propia de cada teléfono (no una sola clave dentro del APK), y los PIN nunca viajan en claro.
- **R-6 Comprobantes falsos.** Una foto no prueba que el dinero llegó; hay que confirmarlo en la cuenta del banco.
- **R-2 Sin internet.** El móvil guarda localmente. Riesgo: si un teléfono se daña o se pierde antes de enviar, esas ventas se pierden (queda la hoja de papel).
- **R-4 Precio desactualizado.** Un teléfono sin conexión sigue usando el precio anterior hasta que se conecte; hay que conectar los teléfonos al cambiar el precio.
- **R-3 Manipulación del precio.** Mitigado con rol administrador y PIN/contraseña, e historial (RF-06).

## 6. Propuesta técnica (para fase 2)
- **Flutter 3.47 / Dart**, Material 3, arquitectura por capas: `presentation` (pantallas) → `domain` (reglas: validar cédula, calcular total) → `data` (SQLite local con `drift` o `sqflite`).
- Estado: Riverpod. PDF: paquetes `pdf` + `printing`.
- Móvil: base local SQLite (`drift`) como fuente principal y cola de envío; identificador único por venta para no duplicar al reenviar.
- Web de administración: Flutter Web (reutiliza las reglas y el formato de hoja) + servicio en la nube con autenticación y reglas de acceso (las cédulas son datos personales).
- Pruebas unitarias del dominio (cédula, totales, numeración de hoja) antes de las pantallas.
- Entrega: `flutter build apk --release` con firma propia (keystore guardada fuera del repositorio).
- Control de versiones con Git y commits pequeños.

## 7. Hoja de ruta
1. **Prototipos y alcance:** hecho. Los archivos están fuera del repositorio (carpeta local `Documents\AGIP-prototipo`).
2. **Backend Flask (MVC):** pasos 1 y 2 hechos; siguiente, autenticación. Detalle en `docs/03-arquitectura-backend.md`, sección 10.
3. Panel web del administrador conectado a datos reales.
4. Copia de comprobantes a Google Drive y despliegue (Render + Supabase).
5. App móvil en Flutter, sin internet, con envío de registros.
6. APK firmado y prueba en un teléfono real.
7. Más adelante: pago con QR.

Para retomar el trabajo ver `docs/00-reanudar-trabajo.md`.
