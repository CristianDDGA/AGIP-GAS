/**
 * Distribuidora de gas - Registro de ventas
 * Backend en Google Apps Script. Base de datos: Google Sheets. Fotos: Google Drive.
 */

var HOJAS = {
  VENTAS: ['ID', 'Fecha', 'Cédula', 'Cliente', 'Teléfono', 'Dirección', 'Cantidad',
           'Precio unitario', 'Subtotal', 'IVA %', 'IVA', 'Total', 'Forma de pago',
           'Comprobante (Drive)', 'Observación', 'Registrado por'],
  CLIENTES: ['Cédula', 'Nombre', 'Teléfono', 'Dirección', 'Actualizado'],
  CUENTAS: ['Fecha', 'Descripción', 'Foto (Drive)', 'Registrado por']
};

// Parámetros por defecto (se editan desde la pantalla "Configuración")
var DEFAULTS = {
  PRECIO_OFICIAL: '3.00',
  IVA_PORCENTAJE: '15',
  BANCO: 'Banco Pichincha',
  TIPO_CUENTA: 'Ahorros',
  NUMERO_CUENTA: '',
  TITULAR_CUENTA: '',
  QR_FILE_ID: '',
  ADMIN_PIN: '1234'
};

function doGet() {
  return HtmlService.createHtmlOutputFromFile('index')
    .setTitle('Ventas de gas')
    .addMetaTag('viewport', 'width=device-width, initial-scale=1')
    .setXFrameOptionsMode(HtmlService.XFrameOptionsMode.ALLOWALL);
}

/* ---------- Configuración ---------- */

function props_() { return PropertiesService.getScriptProperties(); }

function getProp_(k) {
  var v = props_().getProperty(k);
  return v === null ? DEFAULTS[k] : v;
}

function getConfig() {
  var qr = '';
  var qrId = getProp_('QR_FILE_ID');
  if (qrId) {
    try {
      var b = DriveApp.getFileById(qrId).getBlob();
      qr = 'data:' + b.getContentType() + ';base64,' + Utilities.base64Encode(b.getBytes());
    } catch (e) { qr = ''; }
  }
  return {
    precioOficial: parseFloat(getProp_('PRECIO_OFICIAL')),
    ivaPorcentaje: parseFloat(getProp_('IVA_PORCENTAJE')),
    banco: getProp_('BANCO'),
    tipoCuenta: getProp_('TIPO_CUENTA'),
    numeroCuenta: getProp_('NUMERO_CUENTA'),
    titularCuenta: getProp_('TITULAR_CUENTA'),
    qr: qr
  };
}

function guardarConfig(pin, cfg) {
  if (String(pin) !== String(getProp_('ADMIN_PIN'))) throw new Error('PIN incorrecto');
  var precio = parseFloat(cfg.precioOficial), iva = parseFloat(cfg.ivaPorcentaje);
  if (!(precio >= 0)) throw new Error('Precio inválido');
  if (!(iva >= 0 && iva <= 100)) throw new Error('IVA inválido');
  var p = props_();
  p.setProperty('PRECIO_OFICIAL', String(precio));
  p.setProperty('IVA_PORCENTAJE', String(iva));
  p.setProperty('BANCO', String(cfg.banco || ''));
  p.setProperty('TIPO_CUENTA', String(cfg.tipoCuenta || ''));
  p.setProperty('NUMERO_CUENTA', String(cfg.numeroCuenta || ''));
  p.setProperty('TITULAR_CUENTA', String(cfg.titularCuenta || ''));
  if (cfg.qrBase64) {
    var blob = blobDesdeDataUrl_(cfg.qrBase64, 'QR_cuenta');
    var f = carpeta_('QR').createFile(blob);
    p.setProperty('QR_FILE_ID', f.getId());
  }
  return getConfig();
}

/* ---------- Validación de cédula (Ecuador, módulo 10) ---------- */

function validarCedula(ced) {
  ced = String(ced || '').trim();
  if (!/^\d{10}$/.test(ced)) return false;
  var prov = parseInt(ced.substr(0, 2), 10);
  if (!((prov >= 1 && prov <= 24) || prov === 30)) return false;
  var tercer = parseInt(ced.charAt(2), 10);
  if (tercer > 5) return false;
  var suma = 0;
  for (var i = 0; i < 9; i++) {
    var n = parseInt(ced.charAt(i), 10) * (i % 2 === 0 ? 2 : 1);
    if (n > 9) n -= 9;
    suma += n;
  }
  var dig = (10 - (suma % 10)) % 10;
  return dig === parseInt(ced.charAt(9), 10);
}

/* ---------- Clientes ---------- */

function buscarCliente(cedula) {
  if (!validarCedula(cedula)) throw new Error('Cédula inválida');
  var sh = hoja_('CLIENTES');
  var datos = sh.getDataRange().getValues();
  for (var i = 1; i < datos.length; i++) {
    if (String(datos[i][0]) === String(cedula)) {
      return { cedula: cedula, nombre: datos[i][1], telefono: datos[i][2], direccion: datos[i][3] };
    }
  }
  return null;
}

function guardarCliente_(c) {
  var sh = hoja_('CLIENTES');
  var datos = sh.getDataRange().getValues();
  var fila = [c.cedula, c.nombre, c.telefono, c.direccion, new Date()];
  for (var i = 1; i < datos.length; i++) {
    if (String(datos[i][0]) === String(c.cedula)) {
      sh.getRange(i + 1, 1, 1, fila.length).setValues([fila]);
      return;
    }
  }
  sh.appendRow(fila);
}

/* ---------- Ventas ---------- */

/**
 * v: { cedula, nombre, telefono, direccion, cantidad, formaPago, observacion,
 *      comprobanteBase64 (data URL, opcional salvo transferencia) }
 * El precio y el IVA SIEMPRE se toman de la configuración del servidor.
 */
function registrarVenta(v) {
  var lock = LockService.getScriptLock();
  lock.waitLock(20000);
  try {
    if (!validarCedula(v.cedula)) throw new Error('Cédula inválida');
    var nombre = String(v.nombre || '').trim();
    if (nombre.length < 3) throw new Error('Ingrese el nombre del cliente');
    var cantidad = parseInt(v.cantidad, 10);
    if (!(cantidad >= 1 && cantidad <= 500)) throw new Error('Cantidad inválida');
    var formas = ['Efectivo', 'Transferencia'];
    if (formas.indexOf(v.formaPago) < 0) throw new Error('Forma de pago inválida');
    if (v.formaPago === 'Transferencia' && !v.comprobanteBase64) {
      throw new Error('Falta la foto del comprobante de transferencia');
    }

    var cfg = getConfig();
    var subtotal = redondear_(cantidad * cfg.precioOficial);
    var iva = redondear_(subtotal * cfg.ivaPorcentaje / 100);
    var total = redondear_(subtotal + iva);

    var id = 'V-' + Utilities.formatDate(new Date(), Session.getScriptTimeZone(), 'yyyyMMdd-HHmmss');
    var url = '';
    if (v.comprobanteBase64) {
      var blob = blobDesdeDataUrl_(v.comprobanteBase64, id + '_' + v.cedula);
      var f = carpeta_('Comprobantes').createFile(blob);
      url = f.getUrl();
    }

    var cliente = {
      cedula: String(v.cedula), nombre: nombre,
      telefono: String(v.telefono || '').trim(), direccion: String(v.direccion || '').trim()
    };
    guardarCliente_(cliente);

    hoja_('VENTAS').appendRow([
      id, new Date(), cliente.cedula, nombre, cliente.telefono, cliente.direccion, cantidad,
      cfg.precioOficial, subtotal, cfg.ivaPorcentaje, iva, total, v.formaPago,
      url, String(v.observacion || ''), Session.getActiveUser().getEmail()
    ]);
    return { id: id, subtotal: subtotal, iva: iva, total: total, comprobante: url };
  } finally {
    lock.releaseLock();
  }
}

function ultimasVentas(n) {
  var sh = hoja_('VENTAS');
  var last = sh.getLastRow();
  if (last < 2) return [];
  n = Math.min(n || 10, last - 1);
  var rows = sh.getRange(last - n + 1, 1, n, HOJAS.VENTAS.length).getValues();
  return rows.reverse().map(function (r) {
    return { id: r[0], fecha: Utilities.formatDate(new Date(r[1]), Session.getScriptTimeZone(), 'dd/MM HH:mm'),
             cliente: r[3], cantidad: r[6], total: r[11], pago: r[12], comprobante: r[13] };
  });
}

/* ---------- Registro de cuenta bancaria (foto) ---------- */

function registrarFotoCuenta(descripcion, fotoBase64) {
  if (!fotoBase64) throw new Error('Falta la foto');
  var blob = blobDesdeDataUrl_(fotoBase64, 'cuenta_' + Date.now());
  var f = carpeta_('Cuentas').createFile(blob);
  hoja_('CUENTAS').appendRow([new Date(), String(descripcion || ''), f.getUrl(),
                              Session.getActiveUser().getEmail()]);
  return { url: f.getUrl() };
}

/* ---------- Utilidades ---------- */

function redondear_(n) { return Math.round(n * 100) / 100; }

function blobDesdeDataUrl_(dataUrl, nombre) {
  var m = /^data:(image\/(?:jpeg|png|webp));base64,(.+)$/.exec(String(dataUrl));
  if (!m) throw new Error('Formato de imagen no permitido');
  var ext = m[1].split('/')[1].replace('jpeg', 'jpg');
  return Utilities.newBlob(Utilities.base64Decode(m[2]), m[1], nombre + '.' + ext);
}

function ss_() {
  var p = props_(), id = p.getProperty('SPREADSHEET_ID');
  if (id) return SpreadsheetApp.openById(id);
  var ss = SpreadsheetApp.create('Ventas de gas - Base de datos');
  p.setProperty('SPREADSHEET_ID', ss.getId());
  return ss;
}

function hoja_(clave) {
  var ss = ss_();
  var nombre = { VENTAS: 'Ventas', CLIENTES: 'Clientes', CUENTAS: 'Cuentas' }[clave];
  var sh = ss.getSheetByName(nombre);
  if (!sh) {
    sh = ss.insertSheet(nombre);
    sh.appendRow(HOJAS[clave]);
    sh.setFrozenRows(1);
    // La cédula debe ser texto para no perder el cero inicial
    if (clave === 'VENTAS') sh.getRange('C:C').setNumberFormat('@');
    if (clave === 'CLIENTES') sh.getRange('A:A').setNumberFormat('@');
    sh.getRange(1, 1, 1, HOJAS[clave].length).setFontWeight('bold');
    var def = ss.getSheetByName('Hoja 1') || ss.getSheetByName('Sheet1');
    if (def && ss.getSheets().length > 1) ss.deleteSheet(def);
  }
  return sh;
}

/** Carpeta raíz "Ventas de gas" en Drive, con subcarpetas por tipo. */
function carpeta_(sub) {
  var p = props_(), rootId = p.getProperty('ROOT_FOLDER_ID'), root;
  if (rootId) root = DriveApp.getFolderById(rootId);
  else {
    root = DriveApp.createFolder('Ventas de gas');
    p.setProperty('ROOT_FOLDER_ID', root.getId());
  }
  var it = root.getFoldersByName(sub);
  return it.hasNext() ? it.next() : root.createFolder(sub);
}
