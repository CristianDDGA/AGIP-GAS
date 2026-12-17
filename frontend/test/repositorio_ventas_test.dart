import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:agip_app/data/almacen_local.dart';
import 'package:agip_app/data/repositorio_ventas.dart';
import 'package:agip_app/models/configuracion.dart';
import 'package:agip_app/services/api_client.dart';
import 'package:agip_app/services/api_exception.dart';
import 'package:agip_app/services/ventas_service.dart';

const _hoy = '2026-12-14';

/// Servidor falso: se puede apagar para simular que no hay internet.
class ServidorFalso extends VentasService {
  ServidorFalso() : super(ApiClient(baseUrl: 'http://localhost'));

  bool sinRed = false;
  final List<String> enviadas = [];
  final List<String> anuladas = [];
  final List<String> fotos = [];
  final List<Map<String, dynamic>> copia = [];
  String estadoLote = 'aceptada';
  String codigoRechazo = 'datos_invalidos';
  Set<int> filasOcupadas = {};
  int precio = 165;

  void _revisar() {
    if (sinRed) throw const ApiException(codigo: 'sin_conexion', mensaje: 'No hay conexión.');
  }

  @override
  Future<List<ResultadoVenta>> enviarLote(String token, List<Map<String, dynamic>> ventas) async {
    _revisar();
    final resultados = <ResultadoVenta>[];
    for (final v in ventas) {
      final id = v['id'] as String;
      enviadas.add(id);
      final fila = v['fila'] as int;
      if (filasOcupadas.contains(fila)) {
        resultados.add(ResultadoVenta(
          id: id,
          estado: 'rechazada',
          codigo: 'conflicto',
          mensaje: 'La fila $fila de la hoja 1 ya está ocupada por otra cédula.',
        ));
        continue;
      }
      resultados.add(ResultadoVenta(id: id, estado: estadoLote, codigo: codigoRechazo));
      filasOcupadas.add(fila);
    }
    return resultados;
  }

  @override
  Future<String> anular(String token, String ventaId) async {
    _revisar();
    anuladas.add(ventaId);
    return 'anulada';
  }

  @override
  Future<void> subirFoto(String token, String ventaId, List<int> foto) async {
    _revisar();
    fotos.add(ventaId);
  }

  @override
  Future<List<Map<String, dynamic>>> ventasEntreJson(String token, String desde, String hasta) async {
    _revisar();
    return List.of(copia);
  }

  @override
  Future<Configuracion> configuracion(String token) async {
    _revisar();
    return Configuracion(
      precioCentavos: precio,
      cuenta: const CuentaBancaria(banco: 'Pichincha', tipo: 'Ahorros', numero: '2213081267', titular: 'Prueba'),
    );
  }
}

Map<String, dynamic> _payload(String id, {int fila = 1, String cedula = '1712345675'}) => {
      'id': id,
      'cedula': cedula,
      'cantidad': 1,
      'forma_pago': 'Efectivo',
      'precio_centavos': 165,
      'fecha': _hoy,
      'hoja': 1,
      'fila': fila,
    };

void main() {
  late Directory carpeta;
  late ServidorFalso servidor;
  late RepositorioVentas repo;

  setUp(() {
    carpeta = Directory.systemTemp.createTempSync('agip_test_');
    servidor = ServidorFalso();
    repo = RepositorioVentas(servidor, AlmacenLocal(carpeta));
  });

  tearDown(() => carpeta.deleteSync(recursive: true));

  test('una venta sin internet se guarda y aparece en el día', () async {
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _payload('a1'));

    final hoy = await repo.ventasEntre(_hoy, _hoy);
    expect(hoy.map((v) => v.id), ['a1']);
    expect(hoy.first.totalCentavos, 165);

    final conectado = await repo.sincronizar('t');
    expect(conectado, isFalse);
    expect(servidor.enviadas, isEmpty);
    expect((await repo.ventasEntre(_hoy, _hoy)).length, 1, reason: 'no se pierde al no haber red');
  });

  test('al volver la conexión se envía, se confirma y sale de la cola local', () async {
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _payload('a1'));
    await repo.sincronizar('t');

    servidor.sinRed = false;
    servidor.copia.add({
      'id': 'a1', 'fecha_venta': _hoy, 'vendedor_id': 2, 'cedula': '1712345675', 'hoja': 1, 'fila': 1,
      'cantidad': 1, 'precio_centavos': 165, 'total_centavos': 165, 'forma_pago': 'Efectivo',
      'anulada': false, 'requiere_revision': false,
    });
    expect(await repo.sincronizar('t'), isTrue);
    expect(servidor.enviadas, ['a1']);
    final ventas = await repo.ventasEntre(_hoy, _hoy);
    expect(ventas.map((v) => v.id), ['a1'], reason: 'no se duplica al estar ya en el servidor');
  });

  test('una anulación sin internet queda marcada y se envía después', () async {
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _payload('a1'));
    await repo.anular('a1');

    final anulada = (await repo.ventasEntre(_hoy, _hoy)).single;
    expect(anulada.anulada, isTrue);
    await repo.sincronizar('t');
    expect(servidor.anuladas, isEmpty);

    servidor.sinRed = false;
    await repo.sincronizar('t');
    expect(servidor.enviadas, ['a1'], reason: 'primero se envía la venta');
    expect(servidor.anuladas, ['a1'], reason: 'y después su anulación');
  });

  test('si otro teléfono ya ocupó la fila, la venta pasa a la siguiente libre y se reenvía', () async {
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _payload('a1', fila: 2));
    servidor.sinRed = false;
    // Otro teléfono registró antes la fila 2 para otra cédula (ya está en el servidor).
    servidor.filasOcupadas.add(2);
    // Una venta anterior del día ya ocupa la fila 1.
    servidor.copia.add({
      'id': 'uno', 'fecha_venta': _hoy, 'vendedor_id': 2, 'cedula': '1712345683', 'hoja': 1, 'fila': 1,
      'cantidad': 1, 'precio_centavos': 165, 'total_centavos': 165, 'forma_pago': 'Efectivo',
      'anulada': false, 'requiere_revision': false,
    });
    servidor.copia.add({
      'id': 'otro', 'fecha_venta': _hoy, 'vendedor_id': 3, 'cedula': '1550007999', 'hoja': 1, 'fila': 2,
      'cantidad': 1, 'precio_centavos': 165, 'total_centavos': 165, 'forma_pago': 'Efectivo',
      'anulada': false, 'requiere_revision': false,
    });

    expect(await repo.sincronizar('t'), isTrue);
    final ventas = await repo.ventasEntre(_hoy, _hoy);
    final mia = ventas.singleWhere((v) => v.id == 'a1');
    expect(mia.fila, 3, reason: 'la siguiente fila libre');
    expect(servidor.enviadas.where((id) => id == 'a1').length, 2, reason: 'se reenvió una vez');
    final avisos = await repo.avisos();
    expect(avisos.single.tipo, 'fila');
    expect(avisos.single.filaAnterior, 2);
    expect(avisos.single.fila, 3);

    await repo.cerrarAviso('a1');
    expect(await repo.avisos(), isEmpty);
  });

  test('una venta que el servidor rechaza por otro motivo no cuenta como vendida y se avisa', () async {
    servidor.estadoLote = 'rechazada';
    await repo.registrarVenta(payload: _payload('a1'));
    expect(await repo.sincronizar('t'), isTrue);

    expect(await repo.ventasEntre(_hoy, _hoy), isEmpty);
    final avisos = await repo.avisos();
    expect(avisos.single.tipo, 'rechazo');
  });

  test('la foto de una transferencia se sube después de la venta', () async {
    servidor.sinRed = true;
    final foto = Uint8List.fromList([1, 2, 3, 4]);
    await repo.registrarVenta(payload: _payload('a1'), foto: foto);
    await repo.sincronizar('t');
    expect(servidor.fotos, isEmpty);

    servidor.sinRed = false;
    await repo.sincronizar('t');
    expect(servidor.fotos, ['a1']);
  });

  test('sin internet se usa el último precio recibido', () async {
    final primera = await repo.configuracion('t');
    expect(primera.precioCentavos, 165);

    servidor.sinRed = true;
    final sinRed = await repo.configuracion('t');
    expect(sinRed.precioCentavos, 165);
    expect(sinRed.cuenta.numero, '2213081267');
  });

  test('las ventas de otro día no aparecen en el día de hoy', () async {
    await repo.registrarVenta(payload: {..._payload('a1'), 'fecha': '2026-12-13'});
    expect(await repo.ventasEntre(_hoy, _hoy), isEmpty);
    expect((await repo.ventasEntre('2026-12-13', _hoy)).length, 1);
  });

  test('al anular sin internet, las filas siguientes suben y la anulada conserva su fila', () async {
    for (final f in [1, 2, 3]) {
      servidor.copia.add({
        'id': 'v$f', 'fecha_venta': _hoy, 'vendedor_id': 2, 'cedula': '171234567$f', 'hoja': 1, 'fila': f,
        'cantidad': 1, 'precio_centavos': 165, 'total_centavos': 165, 'forma_pago': 'Efectivo',
        'anulada': false, 'requiere_revision': false,
      });
    }
    await repo.sincronizar('t'); // con conexión: el teléfono recibe la copia del servidor
    servidor.sinRed = true;
    await repo.anular('v2');

    final ventas = {for (final v in await repo.ventasEntre(_hoy, _hoy)) v.id: v};
    expect((ventas['v1']!.fila, ventas['v3']!.fila), (1, 2), reason: 'la fila 3 sube a la 2');
    expect((ventas['v2']!.anulada, ventas['v2']!.fila), (true, 2), reason: 'la anulada muestra su fila original');
  });

  test('dos compras de la misma cédula quedan en una sola fila y la siguiente cédula no deja hueco', () async {
    servidor.sinRed = true;
    await repo.registrarVenta(payload: _payload('a1', fila: 1, cedula: '1550007999'));
    // La app anterior le daba una fila nueva a cada compra: aquí quedan en las filas 2 y 3.
    await repo.registrarVenta(payload: _payload('a2', fila: 2, cedula: '1500124100'));
    await repo.registrarVenta(payload: _payload('a3', fila: 3, cedula: '1500124100'));
    await repo.registrarVenta(payload: _payload('a4', fila: 4, cedula: '1712345675'));

    final ventas = {for (final v in await repo.ventasEntre(_hoy, _hoy)) v.id: v};
    expect(ventas['a1']!.fila, 1);
    expect((ventas['a2']!.fila, ventas['a3']!.fila), (2, 2), reason: 'la misma cédula comparte la fila');
    expect(ventas['a4']!.fila, 3, reason: 'sin huecos');
  });
}
