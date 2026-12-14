import '../models/configuracion.dart';
import '../models/venta.dart';
import 'api_client.dart';

/// Resultado de cada venta del lote, en el mismo orden en que se envió.
class ResultadoVenta {
  const ResultadoVenta({required this.id, required this.estado, this.mensaje});

  final String id;
  final String estado; // aceptada | duplicada | rechazada
  final String? mensaje;

  factory ResultadoVenta.desdeJson(Map<String, dynamic> json) => ResultadoVenta(
        id: json['id'] as String,
        estado: json['estado'] as String,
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
  Future<List<Venta>> ventasDelDia(String token, String fecha) async {
    final datos = await _api.get('/ventas?desde=$fecha&hasta=$fecha&limite=500', token: token);
    final lista = datos['ventas'] as List<dynamic>;
    return lista.map((v) => Venta.desdeJson(v as Map<String, dynamic>)).toList();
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

/// Hoja y fila que le toca a la siguiente venta nueva. Se calcula con las ventas de hoy:
/// las filas ocupadas (también las anuladas, porque la fila queda ocupada) no se repiten.
class PosicionHoja {
  const PosicionHoja(this.hoja, this.fila);

  final int hoja;
  final int fila;
}

PosicionHoja siguientePosicion(List<Venta> ventasHoy) {
  if (ventasHoy.isEmpty) return const PosicionHoja(1, 1);
  final ultimaHoja = ventasHoy.map((v) => v.hoja).reduce((a, b) => a > b ? a : b);
  final ocupadas = ventasHoy.where((v) => v.hoja == ultimaHoja).map((v) => v.fila).toSet();
  for (var fila = 1; fila <= 20; fila++) {
    if (!ocupadas.contains(fila)) return PosicionHoja(ultimaHoja, fila);
  }
  return PosicionHoja(ultimaHoja + 1, 1);
}
