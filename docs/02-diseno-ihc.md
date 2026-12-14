# Diseño de interacción (IHC / UX / UI)

Referencias aplicadas: **ISO 9241-210** (diseño centrado en el usuario), **ISO 9241-110** (principios de diálogo), las **10 heurísticas de Nielsen**, **WCAG 2.2 nivel AA** y **Material Design 3 / Android** (objetivos táctiles de 48 dp).
Estado: aplicado al prototipo `index.html` (fuera del repositorio, en `Documents\AGIP-prototipo`). **No se ha probado con usuarios reales**; ver sección 6.

## 1. Contexto de uso (ISO 9241-210, fase "comprender")
- **Usuario:** vendedor de bodega, atención rápida, probablemente de pie, con una mano ocupada, a veces con poca luz o sol. Nivel técnico básico. Puede haber cola de clientes.
- **Tarea principal:** registrar una venta (cédula + cantidad) en pocos segundos y anotar el resto a mano en la hoja impresa.
- **Tarea del administrador:** fijar el precio, crear vendedores, y consultar e imprimir el historial de todos por fechas.
- **Entorno:** celular Android, posiblemente sin internet.

**Objetivo de usabilidad (a medir):** registrar una venta en ≤ 20 s, con ≤ 1 error por cada 50 ventas.

## 2. Heurísticas de Nielsen → decisión de diseño
| # | Heurística | Cómo se aplica |
|---|-----------|----------------|
| 1 | Visibilidad del estado | Contador "5 de 10 dígitos"; barra y contador de la hoja (7/20); "Venta Nro. 3" siempre visible; mensaje de éxito con la fila a anotar; aviso emergente tras cada acción. |
| 2 | Lenguaje del usuario | Se usan los términos del formato en papel: *Hoja, Nro., Cantidad, Precio unit., Precio total, Firma, TOTAL, Anulada*. Sin jerga técnica. |
| 3 | Control y libertad | Botón Cancelar, "Corregir" en la confirmación y **Anular** (en vez de borrar) con la misma lógica de tachar en papel. |
| 4 | Consistencia | Un solo botón primario por pantalla (naranja), secundarios con borde, destructivos en rojo. Misma barra inferior en todas las pantallas. |
| 5 | Prevención de errores | Cédula validada al escribir; solo acepta dígitos; "Guardar" deshabilitado hasta que todo sea válido; **diálogo de confirmación** antes de guardar (el registro no se edita); aviso si la cédula repite el mismo día; confirmación al cambiar el precio. |
| 6 | Reconocer antes que recordar | Chips de cantidad 1–4; al guardar la app dicta qué escribir y en qué fila; el precio aparece ya aplicado. |
| 7 | Flexibilidad y eficiencia | Chips para el caso más frecuente (1–4 tanques); foco automático en la cédula; teclado numérico; botón de guardar siempre a la vista (barra fija inferior). |
| 8 | Diseño estético y minimalista | Solo cédula y cantidad en la captura. No se piden nombre, dirección ni IVA. El total es lo más grande de la pantalla. |
| 9 | Ayudar a reconocer y corregir errores | Mensajes concretos: "Cédula no válida: revise los dígitos"; y el botón deshabilitado explica por qué: "Falta: una cédula válida." |
| 10 | Ayuda y documentación | Texto de apoyo breve en el punto de uso ("Compare la cédula con el documento del cliente", "Táchela también en el papel"). Pendiente: pantalla de ayuda corta. |

**Camino sin red:** botones con verbo claro (Exportar / Importar), resultado en palabras (cuántas nuevas, repetidas, rechazadas) y confirmación antes de cambiar el precio en el teléfono.

**Pago en la misma venta:** selector grande Efectivo/Transferencia con Efectivo preseleccionado (el caso común no añade pasos); la cuenta y la cámara aparecen solo si se elige Transferencia (revelación progresiva); vista previa con opción de repetir; el botón Guardar explica qué falta; la confirmación muestra la forma de pago.

## 3. ISO 9241-110 (principios de diálogo)
Adecuación a la tarea, autodescripción, controlabilidad, conformidad con las expectativas, tolerancia a errores (confirmar/anular), personalizable (no aplica en v1) y facilidad de aprendizaje: **un flujo lineal de 3 pasos** (cédula → cantidad → confirmar).

## 4. Accesibilidad (WCAG 2.2 AA) – verificado
| Criterio | Aplicación | Resultado |
|---|---|---|
| 1.4.3 Contraste mínimo 4.5:1 | Calculado sobre la paleta VEPAGAS (ver sección 5). | Cumple |
| 1.4.1 No solo color | Estados con icono y texto (✔ ✖ ⚠), no solo color. Anulada: tachado + texto. | Cumple |
| 2.5.8 Tamaño del objetivo | Botones y chips ≥ 48 px; pestañas 58 px; botones del historial ≥ 44 px. | Cumple |
| 2.4.7 Foco visible | Contorno azul de 3 px en todos los controles. | Cumple |
| 3.3.1/3.3.3 Errores | Mensaje en texto y con `aria-live`; sugerencia de corrección. | Cumple |
| 4.1.3 Mensajes de estado | Avisos con `role="status"`; diálogos con `role="dialog"`. | Cumple |
| 1.4.4 Texto escalable | Debe respetar el tamaño de fuente del sistema Android en Flutter. | Pendiente (Flutter) |
| TalkBack | Etiquetas semánticas (`Semantics`) en Flutter. | Pendiente (Flutter) |

## 5. UI: sistema visual VEPAGAS
- **Marca:** logo en la cabecera (`assets/vepagas.png` del prototipo, fuera del repositorio).
- **Color:** rojo #c0183f (acción principal), amarillo #f8d818 (acento: pestaña activa, progreso, pasos; nunca texto sobre blanco), negro #17171a (estructura). Estados de error y éxito van siempre con icono y texto, porque el rojo también es color de marca.
- **Iconos:** un solo juego propio en SVG, trazo de 2 px sobre rejilla de 24. Sin emojis. En Flutter: Material Symbols.
- **Tipografía:** Roboto / sistema. Cifras clave grandes (cédula 24, total 28, vendido hoy 40).
- **Inicio:** resumen del día (vendido, tanques, efectivo y transferencia), acción principal, avance de la hoja y últimas ventas; estado vacío con explicación. El detalle poco frecuente va plegado (revelación progresiva).
- **Venta:** tres pasos numerados (cliente, tanques, pago) y barra fija con total y Guardar.
- **Patrones Material 3:** navegación inferior con indicador, hoja inferior para confirmaciones, botones ≥ 48 px.

**Contraste medido con la paleta nueva** (mínimo AA 4.5:1): blanco/rojo 6.1 · negro/amarillo 12.6 · gris/fondo 6.7 · verde 6.8 · aviso 7.5 · deshabilitado 5.0.

## 5b. Panel de administración (web, solo administrador)
- **Dos tonos:** menú lateral oscuro fijo (navegación) y área de trabajo clara (datos y formularios).
- **Divulgación progresiva:** las subopciones se muestran solo en el módulo activo.
- **Significante de ubicación** (heurística 1): la sección activa es una tarjeta roja elevada con sombra, contenida dentro del menú lateral; se mantiene además el título de la sección, para lectores de pantalla y ventanas angostas.
- **Roles fijos:** Administrador (web) y Vendedor (móvil). Sin sub-administradores ni matriz de permisos; el servidor debe hacer cumplir qué puede hacer cada rol.
- Formulario en rejilla de 12 columnas, etiquetas alineadas a la derecha con * obligatorio. En ventanas ≤ 760 px el menú pasa arriba.

## 6. Plan de evaluación con usuarios (pendiente)
1. Prueba con 3–5 vendedores reales (basta para detectar ~80 % de problemas de usabilidad).
2. Tareas: registrar 2 tanques; corregir un error; abrir la hoja 2; el administrador cambia el precio e imprime las hojas de ayer.
3. Medir: tiempo por tarea, errores, y escala **SUS** (System Usability Scale; objetivo ≥ 80).
4. Probar en un teléfono real, con sol y con una mano.

## 7. Decisiones que dependen del negocio
- En la versión real habrá inicio de sesión con usuario + PIN; en el prototipo el cambio de usuario es un selector solo por demostración. Falta definir qué pasa con un PIN olvidado (el administrador lo restablece).
- Si una misma cédula puede comprar más de una vez al día (el máximo por venta ya es 4).
