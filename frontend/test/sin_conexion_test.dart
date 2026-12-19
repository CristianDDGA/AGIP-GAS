import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:agip_app/data/almacen_local.dart';
import 'package:agip_app/data/repositorio_ventas.dart';
import 'package:agip_app/models/configuracion.dart';
import 'package:agip_app/services/api_client.dart';
import 'package:agip_app/services/api_exception.dart';
import 'package:agip_app/services/ventas_service.dart';

String _fechaHoy() {
  final h = DateTime.now();
  return '${h.year}-${h.month.toString().padLeft(2, '0')}-${h.day.toString().padLeft(2, '0')}';
}

final _hoy = _fechaHoy();

/// Servidor de prueba con las reglas reales de la hoja: una línea por cédula, filas únicas,
/// máximo 4 tanques, sin huecos al recibir y las filas suben al anular.
class ServidorConHoja extends VentasService {
  ServidorConHoja() : super(ApiClient(baseUrl: 'http://prueba'));

  bool sinRed = false;
  final ventas = <String, Map<String, dynamic>>{};
  final lineas = <String, ({int tanques, int? fila})>{}; // por cédula

  void _revisar() {
    if (sinRed) throw const ApiException(codigo: 'sin_conexion', mensaje: 'sin red');
  }

  @override
  Future<List<ResultadoVenta>> enviarLote(String token, List<Map<String, dynamic>> lote) async {
    _revisar();
    return [for (final v in lote) _guardar(v)];
  }

  ResultadoVenta _guardar(Map<String, dynamic> v) {
    final id = v['id'] as String;
    if (ventas.containsKey(id)) return ResultadoVenta(id: id, estado: 'duplicada');
    final cedula = v['cedula'] as String;
    final linea = lineas[cedula];
    final tanques = (linea?.tanques ?? 0) + (v['cantidad'] as int);
    if (tanques > 4) return ResultadoVenta(id: id, estado: 'rechazada', codigo: 'conflicto_limite', mensaje: 'límite');
    var fila = linea?.fila;
    if (fila == null) {
      final ocupadas = [for (final l in lineas.values) if (l.fila != null) l.fila!];
      final siguiente = ocupadas.fold(0, (a, b) => a > b ? a : b) + 1;
      fila = (v['fila'] as int) < siguiente ? v['fila'] as int : siguiente;
      if (ocupadas.contains(fila)) return ResultadoVenta(id: id, estado: 'rechazada', codigo: 'conflicto', mensaje: 'ocupada');
    }
    lineas[cedula] = (tanques: tanques, fila: fila);
    ventas[id] = {...v, 'anulada': false};
    return ResultadoVenta(id: id, estado: 'aceptada');
  }

  @override
  Future<String> anular(String token, String ventaId) async {
    _revisar();
    final venta = ventas[ventaId]!;
    venta['anulada'] = true;
    final cedula = venta['cedula'] as String;
    final linea = lineas[cedula]!;
    final tanques = linea.tanques - (venta['cantidad'] as int);
    if (tanques > 0) {
      lineas[cedula] = (tanques: tanques, fila: linea.fila);
    } else {
      final quitada = linea.fila!;
      lineas.remove(cedula);
      for (final e in lineas.entries.toList()) {
        if (e.value.fila! > quitada) lineas[e.key] = (tanques: e.value.tanques, fila: e.value.fila! - 1);
      }
    }
    return 'anulada';
  }

  @override
  Future<List<Map<String, dynamic>>> ventasEntreJson(String token, String desde, String hasta) async {
    _revisar();
    return [
      for (final v in ventas.values)
        {
          'id': v['id'], 'fecha_venta': v['fecha'], 'vendedor_id': 1, 'cedula': v['cedula'], 'hoja': 1,
          'fila': lineas[v['cedula']]?.fila ?? v['fila'], 'cantidad': v['cantidad'], 'precio_centavos': 165,
          'total_centavos': 165 * (v['cantidad'] as int), 'forma_pago': 'Efectivo', 'anulada': v['anulada'],
          'requiere_revision': false,
        },
    ];
  }

  @override
  Future<Configuracion> configuracion(String token) async {
    _revisar();
    return Configuracion(
      precioCentavos: 165,
      cuenta: const CuentaBancaria(banco: 'B', tipo: 'Ahorros', numero: '123456', titular: 'T'),
    );
  }

  List<(String, int, int)> get hoja => [for (final e in lineas.entries) (e.key, e.value.fila!, e.value.tanques)]
    ..sort((a, b) => a.$2.compareTo(b.$2));
}

Map<String, dynamic> _venta(String id, String cedula, int fila, {int cantidad = 1}) => {
      'id': id, 'cedula': cedula, 'cantidad': cantidad, 'forma_pago': 'Efectivo', 'precio_centavos': 165,
      'fecha': _hoy, 'hoja': 1, 'fila': fila,
    };

void main() {
  late Directory carpeta;
  late ServidorConHoja servidor;
  late RepositorioVentas repo;

  setUp(() {
    carpeta = Directory.systemTemp.createTempSync('agip_offline_');
    servidor = ServidorConHoja();
    repo = RepositorioVentas(servidor, AlmacenLocal(carpeta));
  });
  tearDown(() => carpeta.deleteSync(recursive: true));

  test('anular sin internet una venta sin enviar: la hoja queda sin huecos y sin avisos', () async {
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _venta('a', '1111111111', 1));
    await repo.registrarVenta(payload: _venta('b', '2222222222', 2));
    await repo.registrarVenta(payload: _venta('c', '3333333333', 3));
    await repo.anular('a');
    servidor.sinRed = false;
    await repo.sincronizar('t');

    expect(servidor.hoja, [('2222222222', 1, 1), ('3333333333', 2, 1)]);
    expect(await repo.avisos(), isEmpty);
  });

  test('anular 4 tanques y volver a vender a la misma cédula sin internet no se rechaza', () async {
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _venta('a', '1111111111', 1, cantidad: 4));
    await repo.anular('a');
    await repo.registrarVenta(payload: _venta('b', '1111111111', 1, cantidad: 4));
    servidor.sinRed = false;
    await repo.sincronizar('t');

    expect(servidor.hoja, [('1111111111', 1, 4)]);
    expect(await repo.avisos(), isEmpty);
  });

  test('anular sin internet una venta ya enviada y seguir vendiendo mantiene las filas', () async {
    await repo.registrarVenta(payload: _venta('a', '1111111111', 1));
    await repo.registrarVenta(payload: _venta('b', '2222222222', 2));
    await repo.sincronizar('t');
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _venta('c', '3333333333', 3));
    await repo.anular('a');
    final vista = {for (final v in await repo.ventasEntre(_hoy, _hoy)) v.id: v.fila};
    expect((vista['b'], vista['c']), (1, 2));
    await repo.registrarVenta(payload: _venta('d', '4444444444', 3));
    servidor.sinRed = false;
    await repo.sincronizar('t');

    expect(servidor.hoja, [('2222222222', 1, 1), ('3333333333', 2, 1), ('4444444444', 3, 1)]);
    expect(await repo.avisos(), isEmpty);
  });

  test('si el administrador anuló mientras el teléfono no tenía internet, no queda un hueco', () async {
    await repo.registrarVenta(payload: _venta('a', '1111111111', 1));
    await repo.sincronizar('t');
    await servidor.anular('admin', 'a');
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _venta('b', '2222222222', 2));
    servidor.sinRed = false;
    await repo.sincronizar('t');

    expect(servidor.hoja, [('2222222222', 1, 1)]);
  });

  test('los datos y las fotos quedan cifrados en el teléfono y se leen de nuevo', () async {
    final clave = SecretKey(List<int>.generate(32, (i) => i));
    final cifrado = AlmacenLocal(carpeta, clave: clave);
    await cifrado.modificar((d) => d.ventas.add({'id': 'x', 'cedula': '1712345675'}));
    final ruta = await cifrado.guardarFoto('x', utf8.encode('foto-secreta'));

    final enDisco = String.fromCharCodes(await File('${carpeta.path}/datos.bin').readAsBytes());
    expect(enDisco.contains('1712345675'), isFalse);
    expect(String.fromCharCodes(await File(ruta).readAsBytes()).contains('foto-secreta'), isFalse);
    expect(await AlmacenLocal(carpeta, clave: clave).leer((d) => d.ventas.single['cedula']), '1712345675');
    expect(utf8.decode((await cifrado.leerFoto(ruta))!), 'foto-secreta');
  });

  test('con otra clave no se lee, pero el archivo se aparta en vez de borrarse', () async {
    await AlmacenLocal(carpeta, clave: SecretKey(List.filled(32, 1))).modificar((d) => d.ventas.add({'id': 'x'}));
    final otro = AlmacenLocal(carpeta, clave: SecretKey(List.filled(32, 2)));
    expect(await otro.leer((d) => d.ventas), isEmpty);
    expect(carpeta.listSync().any((f) => f.path.contains('datos.bin.danado')), isTrue);
  });

  test('el cliente avisa cuando el servidor rechaza el token, pero no al fallar el ingreso', () async {
    final api = ApiClient(
      baseUrl: 'http://prueba',
      cliente: MockClient((_) async => http.Response('{"error":"no_autenticado","mensaje":"x"}', 401)),
    );
    final vencidos = <String>[];
    api.alVencerSesion = vencidos.add;
    await expectLater(api.get('/ventas', token: 'abc'), throwsA(isA<ApiException>()));
    await expectLater(api.post('/sesion', cuerpo: {}), throwsA(isA<ApiException>()));
    expect(vencidos, ['abc']);
  });
}
