import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// Lo que el vendedor guarda en el teléfono: ventas pendientes de enviar, anulaciones pendientes,
/// una copia de sus ventas del servidor y la última configuración (precio y cuenta).
///
/// Los datos y las fotos se guardan cifrados (AES-256-GCM). La clave vive en el almacén seguro de Android.
/// Cada vendedor tiene su carpeta: en un teléfono compartido no se mezclan las ventas.
///
/// Todas las lecturas y escrituras van en serie, para que la pantalla y la sincronización
/// no se pisen al modificar los mismos datos.
class AlmacenLocal {
  /// Sin `clave` (solo en pruebas) no cifra.
  AlmacenLocal(this._carpeta, {SecretKey? clave}) : _clave = clave;

  final Directory _carpeta;
  final SecretKey? _clave;
  static final _cifrado = AesGcm.with256bits();
  Future<void> _turno = Future.value();

  /// Abre (y crea si hace falta) la carpeta privada de la app.
  static Future<AlmacenLocal> abrir(String usuario) async {
    final base = await getApplicationDocumentsDirectory();
    final nombre = usuario.toLowerCase().replaceAll(RegExp('[^a-z0-9_]'), '');
    final carpeta = Directory('${base.path}/agip_vendedor/${nombre.isEmpty ? 'local' : nombre}');
    await carpeta.create(recursive: true);
    return AlmacenLocal(carpeta, clave: await _claveDelTelefono());
  }

  /// Clave de cifrado de este teléfono; se crea la primera vez.
  static Future<SecretKey> _claveDelTelefono() async {
    const almacen = FlutterSecureStorage();
    var texto = await almacen.read(key: 'datos.clave');
    if (texto == null) {
      final azar = Random.secure();
      texto = base64Encode(List<int>.generate(32, (_) => azar.nextInt(256)));
      await almacen.write(key: 'datos.clave', value: texto);
    }
    return SecretKey(base64Decode(texto));
  }

  Future<List<int>> _cifrar(List<int> bytes) async {
    final clave = _clave;
    if (clave == null) return bytes;
    return (await _cifrado.encrypt(bytes, secretKey: clave)).concatenation();
  }

  Future<List<int>> _descifrar(List<int> bytes) async {
    final clave = _clave;
    if (clave == null) return bytes;
    final caja = SecretBox.fromConcatenation(bytes, nonceLength: 12, macLength: 16);
    return _cifrado.decrypt(caja, secretKey: clave);
  }

  File get _archivo => File('${_carpeta.path}/datos.bin');

  /// Ejecuta `cambio` con los datos actuales y guarda el resultado, sin solapar otros cambios.
  Future<T> modificar<T>(T Function(Datos datos) cambio) {
    final resultado = _turno.then((_) async {
      final datos = await _leer();
      final salida = cambio(datos);
      await _escribir(datos);
      return salida;
    });
    _turno = resultado.then((_) {}, onError: (_) {});
    return resultado;
  }

  /// Lectura sin cambios (espera a que terminen los cambios en curso).
  Future<T> leer<T>(T Function(Datos datos) consulta) {
    final resultado = _turno.then((_) async => consulta(await _leer()));
    _turno = resultado.then((_) {}, onError: (_) {});
    return resultado;
  }

  Future<Datos> _leer() async {
    if (!await _archivo.exists()) return Datos.vacio();
    try {
      final texto = utf8.decode(await _descifrar(await _archivo.readAsBytes()));
      return Datos.desdeJson(jsonDecode(texto) as Map<String, dynamic>);
    } catch (_) {
      // No se puede leer (clave perdida o archivo dañado): se aparta, sin borrarlo, y se empieza de nuevo.
      await _archivo.rename('${_archivo.path}.danado-${DateTime.now().millisecondsSinceEpoch}');
      return Datos.vacio();
    }
  }

  Future<void> _escribir(Datos datos) async {
    final temporal = File('${_archivo.path}.tmp');
    await temporal.writeAsBytes(await _cifrar(utf8.encode(jsonEncode(datos.aJson()))), flush: true);
    await temporal.rename(_archivo.path);
  }

  /// Guarda la foto de una venta pendiente y devuelve su ruta.
  Future<String> guardarFoto(String ventaId, List<int> bytes) async {
    final dir = Directory('${_carpeta.path}/fotos');
    await dir.create(recursive: true);
    final archivo = File('${dir.path}/$ventaId.jpg');
    await archivo.writeAsBytes(await _cifrar(bytes), flush: true);
    return archivo.path;
  }

  Future<Uint8List?> leerFoto(String ruta) async {
    final archivo = File(ruta);
    if (!await archivo.exists()) return null;
    try {
      return Uint8List.fromList(await _descifrar(await archivo.readAsBytes()));
    } catch (_) {
      return null;
    }
  }

  Future<void> borrarFoto(String ruta) async {
    final archivo = File(ruta);
    if (await archivo.exists()) await archivo.delete();
  }
}

/// Contenido del archivo local. Las ventas se guardan en lista para conservar el orden de envío.
class Datos {
  Datos({
    required this.ventas,
    required this.anulaciones,
    required this.servidor,
    required this.config,
  });

  /// Ventas registradas en el teléfono: `{id, payload, estado, foto, mensaje}`.
  /// Estado: pendiente (falta enviar), enviada (el servidor la aceptó), rechazada (el servidor no la aceptó).
  final List<Map<String, dynamic>> ventas;

  /// Ids de ventas que el vendedor anuló y todavía no se han enviado como anulación.
  final List<String> anulaciones;

  /// Copia de las ventas del servidor (formato de `GET /api/ventas`).
  List<Map<String, dynamic>> servidor;

  /// Última configuración recibida: `{precio_centavos, cuenta: {...}}`, o null si nunca hubo conexión.
  Map<String, dynamic>? config;

  factory Datos.vacio() => Datos(ventas: [], anulaciones: [], servidor: [], config: null);

  factory Datos.desdeJson(Map<String, dynamic> json) => Datos(
        ventas: (json['ventas'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>(),
        anulaciones: (json['anulaciones'] as List<dynamic>? ?? []).cast<String>(),
        servidor: (json['servidor'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>(),
        config: json['config'] as Map<String, dynamic>?,
      );

  Map<String, dynamic> aJson() => {
        'ventas': ventas,
        'anulaciones': anulaciones,
        'servidor': servidor,
        'config': config,
      };
}
