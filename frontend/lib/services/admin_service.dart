import 'dart:typed_data';

import '../models/configuracion.dart';
import '../models/venta.dart';
import 'api_client.dart';
import 'api_exception.dart';

class VendedorResumen {
  const VendedorResumen({required this.id, required this.usuario, required this.nombre, required this.activo});

  final int id;
  final String usuario;
  final String nombre;
  final bool activo;

  factory VendedorResumen.desdeJson(Map<String, dynamic> json) => VendedorResumen(
        id: json['id'] as int,
        usuario: json['usuario'] as String,
        nombre: json['nombre'] as String,
        activo: json['activo'] as bool,
      );
}

/// Todo lo que hace el administrador, contra las rutas que ya existen en la API.
class PrecioHistorial {
  const PrecioHistorial({required this.precioCentavos, required this.desde});

  final int precioCentavos;
  final String desde; // fecha y hora ISO, hora de Ecuador

  factory PrecioHistorial.desdeJson(Map<String, dynamic> json) => PrecioHistorial(
        precioCentavos: json['precio_centavos'] as int,
        desde: json['vigente_desde'] as String,
      );
}

class ComprobanteResumen {
  const ComprobanteResumen({
    required this.ventaId,
    required this.fechaVenta,
    required this.vendedorId,
    required this.cedula,
    required this.totalCentavos,
    required this.estado,
    required this.tieneFoto,
    required this.anulada,
  });

  final String ventaId;
  final String fechaVenta;
  final int vendedorId;
  final String cedula;
  final int totalCentavos;
  final String estado; // pendiente | subido
  final bool tieneFoto;
  final bool anulada;

  factory ComprobanteResumen.desdeJson(Map<String, dynamic> json) => ComprobanteResumen(
        ventaId: json['venta_id'] as String,
        fechaVenta: json['fecha_venta'] as String,
        vendedorId: json['vendedor_id'] as int,
        cedula: json['cedula'] as String,
        totalCentavos: json['total_centavos'] as int,
        estado: json['estado'] as String,
        tieneFoto: json['tiene_foto'] as bool,
        anulada: json['anulada'] as bool,
      );
}

class AdminService {
  AdminService(this._api);

  final ApiClient _api;

  Future<int?> precioVigente(String token) async {
    final datos = await _api.get('/precio', token: token);
    return datos['precio_centavos'] as int?;
  }

  Future<void> cambiarPrecio(String token, int centavos) async {
    await _api.post('/precio', cuerpo: {'precio_centavos': centavos}, token: token);
  }

  /// Devuelve null si todavía no hay cuenta (la API responde 404).
  Future<CuentaBancaria?> cuenta(String token) async {
    try {
      final datos = await _api.get('/cuenta', token: token);
      return CuentaBancaria.desdeJson(datos);
    } on ApiException catch (error) {
      if (error.estado == 404) return null;
      rethrow;
    }
  }

  Future<void> cambiarCuenta(
    String token, {
    required String banco,
    required String tipo,
    required String numero,
    required String titular,
  }) async {
    await _api.post('/cuenta',
        cuerpo: {'banco': banco, 'tipo': tipo, 'numero': numero, 'titular': titular}, token: token);
  }

  Future<List<VendedorResumen>> vendedores(String token) async {
    final datos = await _api.get('/vendedores', token: token);
    return (datos['vendedores'] as List<dynamic>)
        .map((v) => VendedorResumen.desdeJson(v as Map<String, dynamic>))
        .toList();
  }

  Future<void> crearVendedor(String token, {required String usuario, required String nombre, required String pin}) async {
    await _api.post('/vendedores', cuerpo: {'usuario': usuario, 'nombre': nombre, 'pin': pin}, token: token);
  }

  Future<void> cambiarEstadoVendedor(String token, int id, bool activo) async {
    await _api.post('/vendedores/$id/estado', cuerpo: {'activo': activo}, token: token);
  }

  Future<int> revocarTelefonos(String token, int id) async {
    final datos = await _api.post('/vendedores/$id/revocar', token: token);
    return datos['telefonos_revocados'] as int? ?? 0;
  }

  Future<void> renombrarVendedor(String token, int id, String nombre) async {
    await _api.put('/vendedores/$id', cuerpo: {'nombre': nombre}, token: token);
  }

  /// Copia de seguridad de la base en Drive. Devuelve el nombre del archivo.
  Future<String> respaldar(String token) async {
    final datos = await _api.post('/reportes/respaldo', token: token);
    return datos['archivo'] as String;
  }

  /// Pone un PIN nuevo (por ejemplo si el vendedor lo olvidó). Devuelve cuántos teléfonos se cerraron.
  Future<int> cambiarPin(String token, int id, String pin) async {
    final datos = await _api.post('/vendedores/$id/pin', cuerpo: {'pin': pin}, token: token);
    return datos['telefonos_revocados'] as int? ?? 0;
  }

  /// Historial de cambios de precio, del más reciente al más antiguo.
  Future<List<PrecioHistorial>> historialPrecios(String token) async {
    final datos = await _api.get('/precio/historial', token: token);
    return (datos['historial'] as List<dynamic>)
        .map((h) => PrecioHistorial.desdeJson(h as Map<String, dynamic>))
        .toList();
  }

  /// Comprobantes de transferencia de un rango (sin la foto).
  Future<List<ComprobanteResumen>> comprobantes(String token, String desde, String hasta) async {
    final datos = await _api.get('/comprobantes?desde=$desde&hasta=$hasta', token: token);
    return (datos['comprobantes'] as List<dynamic>)
        .map((c) => ComprobanteResumen.desdeJson(c as Map<String, dynamic>))
        .toList();
  }

  /// La foto de un comprobante, mientras todavía está en la base (404 si ya se copió a Drive).
  Future<Uint8List> fotoComprobante(String token, String ventaId) async {
    final respuesta = await _api.getArchivo('/comprobantes/$ventaId/imagen', token: token);
    return respuesta.bodyBytes;
  }

  /// Anula una venta. Devuelve 'anulada' o 'ya_anulada' (la API no repite la anulación).
  Future<String> anularVenta(String token, String ventaId) async {
    final datos = await _api.post('/ventas/$ventaId/anulacion', token: token);
    return datos['estado'] as String? ?? '';
  }

  /// Reintenta subir a Drive las fotos de comprobantes que quedaron pendientes.
  Future<({int subidos, int pendientes})> reintentarFotosDrive(String token) async {
    final datos = await _api.post('/comprobantes/reintentar', token: token);
    return (subidos: datos['subidos'] as int? ?? 0, pendientes: datos['pendientes'] as int? ?? 0);
  }

  /// Ventas del rango (vigentes y anuladas, como las devuelve la API). Máximo 500.
  Future<List<Venta>> ventas(String token, String desde, String hasta, {int? vendedorId}) async {
    final filtro = vendedorId == null ? '' : '&vendedor_id=$vendedorId';
    final datos = await _api.get('/ventas?desde=$desde&hasta=$hasta&limite=500$filtro', token: token);
    return (datos['ventas'] as List<dynamic>)
        .map((v) => Venta.desdeJson(v as Map<String, dynamic>))
        .toList();
  }

  /// Las hojas oficiales en Excel, con el mismo formato que el PDF.
  Future<Uint8List> hojasExcel(String token, String desde, String hasta) async {
    final respuesta = await _api.getArchivo('/reportes/hojas.xlsx?desde=$desde&hasta=$hasta', token: token);
    return respuesta.bodyBytes;
  }

  Future<Uint8List> hojasPdf(String token, String desde, String hasta) async {
    final respuesta = await _api.getArchivo('/reportes/hojas.pdf?desde=$desde&hasta=$hasta', token: token);
    return respuesta.bodyBytes;
  }

  Future<int> subirHojasADrive(String token, String desde, String hasta) async {
    final datos = await _api.post('/reportes/drive?desde=$desde&hasta=$hasta', token: token);
    final resultados = datos['resultados'] as List<dynamic>;
    return resultados.where((r) => (r as Map<String, dynamic>)['estado'] == 'subido').length;
  }
}
