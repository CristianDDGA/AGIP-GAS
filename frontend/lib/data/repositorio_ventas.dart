import 'dart:math' show min;
import 'dart:typed_data';

import '../models/configuracion.dart';
import '../models/venta.dart';
import '../services/api_exception.dart';
import '../services/ventas_service.dart';
import 'almacen_local.dart';

/// Ventas del vendedor, con o sin internet.
///
/// Lo que el vendedor registra o anula se guarda primero en el teléfono. `sincronizar` lo envía
/// al servidor cuando hay conexión; la API no duplica una venta que ya recibió (cada venta tiene su id).
class RepositorioVentas {
  RepositorioVentas(this._servicio, this._almacen);

  final VentasService _servicio;
  final AlmacenLocal _almacen;

  /// Cuántos días de ventas del servidor se guardan en el teléfono (para imprimir y ver el historial).
  static const diasCopia = 60;
  static const _tamanoLote = 50;

  /// Guarda una venta en el teléfono. No necesita red.
  Future<void> registrarVenta({required Map<String, dynamic> payload, Uint8List? foto}) async {
    final id = payload['id'] as String;
    final ruta = foto == null ? null : await _almacen.guardarFoto(id, foto);
    await _almacen.modificar((d) {
      d.ventas.add({'id': id, 'payload': payload, 'estado': 'pendiente', 'foto': ruta});
    });
  }

  /// Marca una venta como anulada en el teléfono. Se envía al servidor en la próxima sincronización.
  Future<void> anular(String ventaId) => _almacen.modificar((d) {
        if (d.anulaciones.contains(ventaId)) return;
        final todas = _filasDelDia(d);
        d.anulaciones.add(ventaId);
        final venta = todas[ventaId];
        if (venta == null || venta['anulada'] == true) return;
        final quedaLinea = todas.values.any((v) =>
            v['id'] != ventaId &&
            v['anulada'] != true &&
            v['cedula'] == venta['cedula'] &&
            v['fecha_venta'] == venta['fecha_venta']);
        if (!quedaLinea) _subirFilas(d, venta);
      });

  /// Ventas entre dos fechas (AAAA-MM-DD), incluidas las anuladas, combinando la copia del servidor
  /// con lo que todavía está solo en el teléfono.
  Future<List<Venta>> ventasEntre(String desde, String hasta) =>
      _almacen.leer((d) => _ventasEn(d, desde, hasta));

  /// Configuración (precio y cuenta). Si no hay conexión, usa la última que se recibió.
  Future<Configuracion> configuracion(String token) async {
    try {
      final configuracion = await _servicio.configuracion(token);
      await _almacen.modificar((d) {
        d.config = _configJson(configuracion);
      });
      return configuracion;
    } on ApiException catch (error) {
      final guardada = await _almacen.leer((d) => d.config);
      if (guardada != null && _sinRed(error)) return Configuracion.desdeJson(guardada);
      rethrow;
    }
  }

  /// Envía lo pendiente y actualiza la copia del servidor. Devuelve false si no hubo conexión.
  /// No lanza errores de red: el vendedor no tiene que hacer nada; se reintentará después.
  Future<bool> sincronizar(String token) async {
    // Primero las anulaciones de ventas que ya están en el servidor: al anular, las filas siguientes
    // suben, y así los números que se envían después ya están bien.
    var conectado = await _enviarAnulaciones(token);

    // 1. Ventas nuevas, en lotes. Cada una lleva su id, así que reenviarla no la duplica.
    // Si una choca con una fila que ya ocupó otro teléfono, gana la que llegó primero: a esta
    // se le asigna la siguiente fila libre, se reenvía y se avisa al vendedor.
    for (var intento = 0; conectado && intento < 3; intento++) {
      // Se envía el número que el vendedor vio al registrar la venta.
      final (anuladas, vivas) = await _almacen.leer((d) {
        final todas = [
          for (final v in d.ventas)
            if (v['estado'] == 'pendiente') v['payload'] as Map<String, dynamic>,
        ];
        return (
          [for (final p in todas) if (d.anulaciones.contains(p['id'])) p],
          [for (final p in todas) if (!d.anulaciones.contains(p['id'])) p],
        );
      });
      if (anuladas.isEmpty && vivas.isEmpty) break;
      var reasignadas = 0;

      Future<void> enviar(List<Map<String, dynamic>> lote) async {
        try {
          final resultados = await _servicio.enviarLote(token, lote);
          // Antes de elegir otra fila hay que saber qué filas ocupó el servidor (otros teléfonos).
          if (resultados.any((r) => r.codigo == 'conflicto')) await _actualizarCopia(token);
          reasignadas += await _aplicarResultados(resultados);
        } on ApiException catch (error) {
          // Sin red, o cualquier otro error: la venta queda pendiente y se intenta de nuevo más tarde.
          if (_sinRed(error)) conectado = false;
        }
      }

      // Las que se anularon antes de enviarse van primero, una a una y anulándose enseguida,
      // para que no ocupen fila ni tanques cuando lleguen las demás.
      for (final payload in anuladas) {
        if (!conectado) break;
        await enviar([payload]);
        if (conectado) conectado = await _enviarAnulaciones(token);
      }
      for (var i = 0; conectado && i < vivas.length; i += _tamanoLote) {
        await enviar(vivas.sublist(i, min(i + _tamanoLote, vivas.length)));
      }
      if (reasignadas == 0) break;
    }

    // 2. Fotos de transferencias cuya venta ya está en el servidor.
    final fotos = await _almacen.leer((d) => [
          for (final v in d.ventas)
            if (v['estado'] == 'enviada' && v['foto'] != null) {'id': v['id'], 'ruta': v['foto']},
        ]);
    for (final foto in fotos) {
      if (!conectado) break;
      final id = foto['id'] as String;
      final ruta = foto['ruta'] as String;
      final bytes = await _almacen.leerFoto(ruta);
      if (bytes == null) {
        await _quitarRutaFoto(id);
        continue;
      }
      try {
        await _servicio.subirFoto(token, id, bytes);
        await _almacen.borrarFoto(ruta);
        await _quitarRutaFoto(id);
      } on ApiException catch (error) {
        if (_sinRed(error)) conectado = false;
      }
    }

    // Después las de ventas que acaban de llegar al servidor.
    if (conectado) conectado = await _enviarAnulaciones(token);

    // 4. Copia de las ventas del servidor y configuración.
    if (conectado) {
      try {
        await _actualizarCopia(token);
        final configuracion = await _servicio.configuracion(token);
        await _almacen.modificar((d) {
          d.config = _configJson(configuracion);
          // Las que ya están en el servidor salen de la lista local.
          // Las que tienen un aviso pendiente se quedan hasta que el vendedor lo lea.
          d.ventas.removeWhere((v) => v['estado'] == 'enviada' && v['foto'] == null && v['aviso'] == null);
        });
      } on ApiException catch (error) {
        if (_sinRed(error)) conectado = false;
      }
    }
    return conectado;
  }

  /// Envía las anulaciones pendientes. Una venta que todavía no llegó al servidor se deja para después.
  /// Devuelve false si no hubo conexión.
  Future<bool> _enviarAnulaciones(String token) async {
    var conectado = true;
    final anulaciones = await _almacen.leer((d) => List<String>.of(d.anulaciones));
    for (final id in anulaciones) {
      if (!conectado) break;
      final estado = await _almacen.leer((d) {
        final indice = d.ventas.indexWhere((v) => v['id'] == id);
        return indice < 0 ? 'servidor' : d.ventas[indice]['estado'] as String;
      });
      if (estado == 'pendiente') continue;
      if (estado == 'rechazada') {
        // No llegó al servidor: no hay nada que anular allí.
        await _almacen.modificar((d) {
          d.anulaciones.remove(id);
          d.ventas.removeWhere((v) => v['id'] == id);
        });
        continue;
      }
      try {
        await _servicio.anular(token, id);
        await _almacen.modificar((d) => d.anulaciones.remove(id));
      } on ApiException catch (error) {
        if (_sinRed(error)) conectado = false;
      }
    }
    return conectado;
  }

  /// Trae de nuevo las ventas del servidor de los últimos días.
  Future<void> _actualizarCopia(String token) async {
    final hoy = DateTime.now();
    final lista = await _servicio.ventasEntreJson(
      token,
      _iso(hoy.subtract(const Duration(days: diasCopia))),
      _iso(hoy),
    );
    await _almacen.modificar((d) {
      d.servidor = lista;
    });
  }

  /// Avisos que el vendedor todavía no ha leído (cambios de fila y ventas no guardadas).
  Future<List<AvisoVenta>> avisos() => _almacen.leer((d) => [
        for (final v in d.ventas)
          if (v['aviso'] != null) AvisoVenta.desdeJson(v),
      ]);

  /// El vendedor leyó el aviso.
  Future<void> cerrarAviso(String id) => _almacen.modificar((d) {
        final indice = d.ventas.indexWhere((v) => v['id'] == id);
        if (indice < 0) return;
        final copia = Map<String, dynamic>.of(d.ventas[indice])..remove('aviso');
        d.ventas[indice] = copia;
      });

  /// Aplica lo que respondió el servidor. Devuelve cuántas ventas se reasignaron a otra fila.
  Future<int> _aplicarResultados(List<ResultadoVenta> resultados) {
    return _almacen.modificar<int>((d) {
      var reasignadas = 0;
      for (final r in resultados) {
        final indice = d.ventas.indexWhere((v) => v['id'] == r.id);
        if (indice < 0) continue;
        final venta = d.ventas[indice];
        if (r.estado != 'rechazada') {
          d.ventas[indice] = {...venta, 'estado': 'enviada'};
          continue;
        }
        final payload = Map<String, dynamic>.of(venta['payload'] as Map<String, dynamic>);
        if (r.codigo == 'conflicto') {
          // Otro teléfono ya ocupó esta fila. Se busca la siguiente libre entre todas las ventas del día.
          final fecha = payload['fecha'] as String;
          final otras = _ventasEn(d, fecha, fecha).where((v) => v.id != r.id).toList();
          final posicion = siguientePosicion(otras);
          final filaAnterior = payload['fila'];
          payload['hoja'] = posicion.hoja;
          payload['fila'] = posicion.fila;
          d.ventas[indice] = {
            ...venta,
            'estado': 'pendiente',
            'payload': payload,
            'aviso': {
              'id': r.id,
              'tipo': 'fila',
              'cedula': payload['cedula'],
              'filaAnterior': filaAnterior,
              'hoja': posicion.hoja,
              'fila': posicion.fila,
            },
          };
          reasignadas++;
          // Si de todos modos está anulada, el cambio de fila no le interesa al vendedor.
          if (d.anulaciones.contains(r.id)) d.ventas[indice].remove('aviso');
        } else {
          // Otro motivo (por ejemplo, el límite de tanques): no se cuenta como vendida y se avisa.
          d.ventas[indice] = {
            ...venta,
            'estado': 'rechazada',
            'aviso': {
              'id': r.id,
              'tipo': 'rechazo',
              'cedula': payload['cedula'],
              'mensaje': r.mensaje ?? 'La venta no se pudo guardar.',
            },
          };
        }
      }
      return reasignadas;
    });
  }

  Future<void> _quitarRutaFoto(String id) => _almacen.modificar((d) {
        final indice = d.ventas.indexWhere((v) => v['id'] == id);
        if (indice >= 0) d.ventas[indice] = {...d.ventas[indice], 'foto': null};
      });
}

/// Una línea salió de la hoja por una anulación: las filas siguientes suben, igual que en el servidor.
void _subirFilas(Datos d, Map<String, dynamic> quitada) {
  final fecha = quitada['fecha_venta'];
  final hoja = quitada['hoja'];
  final fila = quitada['fila'] as int;
  bool sube(Map<String, dynamic> venta, String campoFecha) =>
      !d.anulaciones.contains(venta['id']) &&
      venta[campoFecha] == fecha &&
      venta['hoja'] == hoja &&
      (venta['fila'] as int) > fila;

  for (final local in d.ventas) {
    final payload = local['payload'] as Map<String, dynamic>;
    if (sube(payload, 'fecha')) local['payload'] = {...payload, 'fila': (payload['fila'] as int) - 1};
  }
  d.servidor = [
    for (final v in d.servidor)
      v['anulada'] != true && sube(v, 'fecha_venta') ? {...v, 'fila': (v['fila'] as int) - 1} : v,
  ];
}

/// Une la copia del servidor con las ventas del teléfono. Lo del teléfono tiene prioridad.
/// Las ventas anuladas no ocupan lugar: en la vista, las demás se numeran sin huecos.
List<Venta> _ventasEn(Datos datos, String desde, String hasta) {
  final filas = _filasDelDia(datos);
  final compactas = _numerosCompactos(filas);
  final ventas = <Venta>[];
  for (final entrada in filas.entries) {
    final json = entrada.value;
    final fecha = json['fecha_venta'] as String;
    if (fecha.compareTo(desde) < 0 || fecha.compareTo(hasta) > 0) continue;
    final copia = Map<String, dynamic>.of(json);
    final numero = compactas[entrada.key];
    if (numero != null) copia['fila'] = numero;
    ventas.add(Venta.desdeJson(copia));
  }
  return ventas;
}

/// Todas las ventas conocidas (servidor y teléfono), por id, con su estado de anulación.
Map<String, Map<String, dynamic>> _filasDelDia(Datos datos) {
  final porId = <String, Map<String, dynamic>>{};
  for (final venta in datos.servidor) {
    porId[venta['id'] as String] = Map<String, dynamic>.of(venta);
  }
  for (final local in datos.ventas) {
    // Una venta que el servidor no aceptó no cuenta como vendida (se avisa al vendedor).
    if (local['estado'] == 'rechazada') continue;
    final payload = local['payload'] as Map<String, dynamic>;
    porId[payload['id'] as String] = _desdePayload(payload);
  }
  final anuladas = datos.anulaciones.toSet();
  for (final json in porId.values) {
    json['anulada'] = (json['anulada'] as bool) || anuladas.contains(json['id']);
  }
  return porId;
}

/// Número de fila de cada venta vigente, sin huecos: por hoja y día, en el orden de su fila.
/// Las compras de una misma cédula forman una sola línea y comparten el número.
Map<String, int> _numerosCompactos(Map<String, Map<String, dynamic>> filas) {
  final grupos = <String, Map<String, List<Map<String, dynamic>>>>{};
  for (final venta in filas.values) {
    if (venta['anulada'] == true) continue;
    final hoja = grupos.putIfAbsent('${venta['fecha_venta']}|${venta['hoja']}', () => {});
    hoja.putIfAbsent(venta['cedula'] as String, () => []).add(venta);
  }
  final numeros = <String, int>{};
  for (final lineas in grupos.values) {
    int primera(List<Map<String, dynamic>> linea) =>
        linea.map((v) => v['fila'] as int).reduce((a, b) => a < b ? a : b);
    final ordenadas = lineas.values.toList()..sort((a, b) => primera(a).compareTo(primera(b)));
    for (var i = 0; i < ordenadas.length; i++) {
      for (final venta in ordenadas[i]) {
        numeros[venta['id'] as String] = i + 1;
      }
    }
  }
  return numeros;
}

/// Venta del teléfono con la misma forma que devuelve `GET /api/ventas`.
/// La hoja y la fila son las que eligió el teléfono; el servidor las confirma al recibirla.
Map<String, dynamic> _desdePayload(Map<String, dynamic> payload) {
  final cantidad = payload['cantidad'] as int;
  final precio = payload['precio_centavos'] as int;
  return {
    'id': payload['id'],
    'fecha_venta': payload['fecha'],
    'vendedor_id': 0,
    'cedula': payload['cedula'],
    'hoja': payload['hoja'],
    'fila': payload['fila'],
    'cantidad': cantidad,
    'precio_centavos': precio,
    'total_centavos': precio * cantidad,
    'forma_pago': payload['forma_pago'],
    'anulada': false,
    'requiere_revision': false,
  };
}

Map<String, dynamic> _configJson(Configuracion c) => {
      'precio_centavos': c.precioCentavos,
      'cuenta': {
        'banco': c.cuenta.banco,
        'tipo': c.cuenta.tipo,
        'numero': c.cuenta.numero,
        'titular': c.cuenta.titular,
      },
    };

/// Sin red: el teléfono no pudo hablar con el servidor. Se reintenta más tarde en silencio.
bool _sinRed(ApiException error) => error.codigo == 'sin_conexion' || error.codigo == 'tiempo_agotado';

String _iso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

/// Aviso para el vendedor: una venta cambió de fila, o el servidor no la aceptó.
class AvisoVenta {
  const AvisoVenta({
    required this.id,
    required this.tipo,
    required this.cedula,
    this.filaAnterior,
    this.hoja,
    this.fila,
    this.mensaje,
  });

  final String id;
  final String tipo; // fila | rechazo
  final String cedula;
  final int? filaAnterior;
  final int? hoja;
  final int? fila;
  final String? mensaje;

  factory AvisoVenta.desdeJson(Map<String, dynamic> venta) {
    final aviso = venta['aviso'] as Map<String, dynamic>;
    return AvisoVenta(
      id: aviso['id'] as String,
      tipo: aviso['tipo'] as String,
      cedula: aviso['cedula'] as String,
      filaAnterior: aviso['filaAnterior'] as int?,
      hoja: aviso['hoja'] as int?,
      fila: aviso['fila'] as int?,
      mensaje: aviso['mensaje'] as String?,
    );
  }
}
