import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Lo que el vendedor guarda en el teléfono: ventas pendientes de enviar, anulaciones pendientes,
/// una copia de sus ventas del servidor y la última configuración (precio y cuenta).
///
/// Todas las lecturas y escrituras van en serie, para que la pantalla y la sincronización
/// no se pisen al modificar los mismos datos.
class AlmacenLocal {
  AlmacenLocal(this._carpeta);

  final Directory _carpeta;
  Future<void> _turno = Future.value();

  /// Abre (y crea si hace falta) la carpeta privada de la app.
  static Future<AlmacenLocal> abrir() async {
    final base = await getApplicationDocumentsDirectory();
    final carpeta = Directory('${base.path}/agip_vendedor');
    await carpeta.create(recursive: true);
    return AlmacenLocal(carpeta);
  }

  File get _archivo => File('${_carpeta.path}/datos.json');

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
    return Datos.desdeJson(jsonDecode(await _archivo.readAsString()) as Map<String, dynamic>);
  }

  Future<void> _escribir(Datos datos) async {
    final temporal = File('${_archivo.path}.tmp');
    await temporal.writeAsString(jsonEncode(datos.aJson()), flush: true);
    await temporal.rename(_archivo.path);
  }

  /// Guarda la foto de una venta pendiente y devuelve su ruta.
  Future<String> guardarFoto(String ventaId, List<int> bytes) async {
    final dir = Directory('${_carpeta.path}/fotos');
    await dir.create(recursive: true);
    final archivo = File('${dir.path}/$ventaId.jpg');
    await archivo.writeAsBytes(bytes, flush: true);
    return archivo.path;
  }

  Future<Uint8List?> leerFoto(String ruta) async {
    final archivo = File(ruta);
    return await archivo.exists() ? archivo.readAsBytes() : null;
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
