# Ventas de gas (Google Apps Script)

App web para registrar ventas de tanques de gas desde el celular.

- **Cédula** validada (algoritmo ecuatoriano, módulo 10) en pantalla y en el servidor. Si el cliente ya existe, se cargan sus datos.
- **Precio oficial e IVA parametrizados** (pestaña Config.). El servidor recalcula el total, no confía en el celular.
- **Foto del comprobante** de transferencia: se comprime y se guarda en Drive (`Ventas de gas/Comprobantes`). El enlace queda en la hoja `Ventas`.
- **Cuenta Pichincha**: se muestra número, titular y QR (configurables). La pestaña "Cuenta" guarda fotos de cuentas en Drive y las registra en la hoja `Cuentas`.
- Base de datos en una hoja de Google creada automáticamente: `Ventas`, `Clientes`, `Cuentas`.

## Despliegue
1. Entra a https://script.google.com y crea un proyecto nuevo.
2. Pega `Code.gs` en `Code.gs`. Crea un archivo HTML llamado `index` y pega `index.html`.
3. En Configuración del proyecto activa "Mostrar appsscript.json" y pega `appsscript.json`.
4. Ejecuta cualquier función (p. ej. `getConfig`) para autorizar permisos de Drive y Sheets.
5. Implementar → Nueva implementación → Aplicación web → Ejecutar como: **yo**; Acceso: **Cualquier usuario con cuenta de Google**.
6. Abre la URL en el celular. Primer uso: pestaña **Config.** con PIN `1234` para fijar precio, IVA y cuenta.

## Importante
- **Cambia el PIN**: Configuración del proyecto → Propiedades de la secuencia → agrega `ADMIN_PIN`.
- El precio se toma **sin IVA** y el IVA se suma encima. Si el precio oficial ya incluye IVA, dímelo y lo ajusto.
- Si el IVA del GLP doméstico en tu caso es 0 %, ponlo en Config.
- Abrir `index.html` directamente en un navegador funciona en **modo demo** (datos locales, PIN `1234`, no sube nada a Drive).
