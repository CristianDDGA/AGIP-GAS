import 'dart:typed_data';

import '../models/configuracion.dart';
import '../models/venta.dart';
import 'api_client.dart';

/// Resultado de cada venta del lote, en el mismo orden en que se envió.
class ResultadoVenta {
  const ResultadoVenta({required this.id, required this.estado, this.codigo, this.mensaje});

  final String id;
  final String estado; // aceptada | duplicada | rechazada
  final String? codigo; // conflicto (fila ocupada por otra cédula), datos_invalidos, ...
  final String? mensaje;

  factory ResultadoVenta.desdeJson(Map<String, dynamic> json) => ResultadoVenta(
        id: json['id'] as String,
        estado: json['estado'] as String,
        codigo: json['codigo'] as String?,
        mensaje: json['mensaje'] as String?,
      );
}

class VentasService {
  VentasService(this._api);

  final ApiClient _api;

  Future<Configuracion> configuracion(String token) async {
    final datos = await _api.get('/configuracion', token: token);
    return Configuracion.desdeJson(datos);
  }

  /// Ventas del vendedor en un día (fechas en AAAA-MM-DD).
  Future<List<Venta>> ventasDelDia(String token, String fecha) => ventasEntre(token, fecha, fecha);

  /// Ventas del vendedor entre dos fechas (AAAA-MM-DD), incluidas las anuladas.
  Future<List<Venta>> ventasEntre(String token, String desde, String hasta) async {
    final lista = await ventasEntreJson(token, desde, hasta);
    return lista.map(Venta.desdeJson).toList();
  }

  /// Lo mismo que `ventasEntre`, pero en el JSON original (para guardarlo como copia en el teléfono).
  Future<List<Map<String, dynamic>>> ventasEntreJson(String token, String desde, String hasta) async {
    final datos = await _api.get('/ventas?desde=$desde&hasta=$hasta&limite=500', token: token);
    return (datos['ventas'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  /// PDF de las hojas del vendedor en un rango (solo sus ventas).
  Future<Uint8List> hojasPdf(String token, String desde, String hasta) async {
    final respuesta = await _api.getArchivo('/reportes/hojas.pdf?desde=$desde&hasta=$hasta', token: token);
    return respuesta.bodyBytes;
  }

  /// Anula una venta propia. Devuelve 'anulada' o 'ya_anulada'.
  Future<String> anular(String token, String ventaId) async {
    final datos = await _api.post('/ventas/$ventaId/anulacion', token: token);
    return datos['estado'] as String? ?? '';
  }

  Future<List<ResultadoVenta>> enviarLote(String token, List<Map<String, dynamic>> ventas) async {
    final datos = await _api.post('/ventas', cuerpo: {'ventas': ventas}, token: token);
    final lista = datos['resultados'] as List<dynamic>;
    return lista.map((r) => ResultadoVenta.desdeJson(r as Map<String, dynamic>)).toList();
  }

  Future<void> subirFoto(String token, String ventaId, List<int> foto) async {
    await _api.putBytes('/ventas/$ventaId/comprobante', foto, contentType: 'image/jpeg', token: token);
  }
}

/// Hoja y fila que le toca a la siguiente venta nueva: después de la última venta vigente de la
/// hoja más alta. Las anuladas no ocupan lugar: al anular, las filas siguientes suben (sin huecos).
class PosicionHoja {
  const PosicionHoja(this.hoja, this.fila);

  final int hoja;
  final int fila;
}

PosicionHoja siguientePosicion(List<Venta> ventasHoy) {
  final vigentes = ventasHoy.where((v) => !v.anulada).toList();
  if (vigentes.isEmpty) return const PosicionHoja(1, 1);
  final ultimaHoja = vigentes.map((v) => v.hoja).reduce((a, b) => a > b ? a : b);
  final ultimaFila = vigentes
      .where((v) => v.hoja == ultimaHoja)
      .map((v) => v.fila)
      .reduce((a, b) => a > b ? a : b);
  if (ultimaFila >= 20) return PosicionHoja(ultimaHoja + 1, 1);
  return PosicionHoja(ultimaHoja, ultimaFila + 1);
}

/// Posición de una venta nueva de esta cédula. Si la cédula ya tiene una línea vigente ese día, la nueva
/// compra se acumula en esa misma línea; si no, va en la siguiente fila libre.
PosicionHoja posicionParaCedula(List<Venta> ventasHoy, String cedula) {
  for (final venta in ventasHoy) {
    if (!venta.anulada && venta.cedula == cedula) return PosicionHoja(venta.hoja, venta.fila);
  }
  return siguientePosicion(ventasHoy);
}

/// Una línea de la hoja: una cédula en un día. Sus compras (efectivo, transferencia…) se acumulan aquí.
class LineaHoja {
  const LineaHoja({
    required this.fecha,
    required this.hoja,
    required this.fila,
    required this.cedula,
    required this.ventas,
  });

  final String fecha;
  final int hoja;
  final int fila;
  final String cedula;
  final List<Venta> ventas;

  int get cantidad => ventas.fold(0, (suma, v) => suma + v.cantidad);
  int get totalCentavos => ventas.fold(0, (suma, v) => suma + v.totalCentavos);
  int get unitarioCentavos => cantidad == 0 ? 0 : totalCentavos ~/ cantidad;

  /// Formas de pago de la línea, por ejemplo "Efectivo + Transferencia".
  String get formasPago {
    final formas = ventas.map((v) => v.formaPago).toSet().toList()..sort();
    return formas.join(' + ');
  }
}

/// Agrupa las ventas vigentes por línea (fecha, hoja y cédula), ordenadas por fecha, hoja y fila.
List<LineaHoja> agruparLineas(Iterable<Venta> ventas) {
  final grupos = <(String, int, String), List<Venta>>{};
  for (final venta in ventas) {
    if (venta.anulada) continue;
    grupos.putIfAbsent((venta.fechaVenta, venta.hoja, venta.cedula), () => []).add(venta);
  }
  final lineas = [
    for (final entrada in grupos.entries)
      LineaHoja(
        fecha: entrada.key.$1,
        hoja: entrada.key.$2,
        cedula: entrada.key.$3,
        fila: entrada.value.map((v) => v.fila).reduce((a, b) => a < b ? a : b),
        ventas: entrada.value,
      ),
  ];
  lineas.sort((a, b) {
    if (a.fecha != b.fecha) return a.fecha.compareTo(b.fecha);
    if (a.hoja != b.hoja) return a.hoja.compareTo(b.hoja);
    return a.fila.compareTo(b.fila);
  });
  return lineas;
}
