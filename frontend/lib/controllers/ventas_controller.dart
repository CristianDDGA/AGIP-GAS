import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/almacen_local.dart';
import '../data/repositorio_ventas.dart';
import '../models/configuracion.dart';
import '../models/venta.dart';
import '../services/ventas_service.dart';
import 'sesion_controller.dart';

final ventasServiceProvider = Provider<VentasService>((ref) => VentasService(ref.watch(apiProvider)));

/// Carpeta privada (cifrada) del vendedor donde se guardan las ventas pendientes.
final almacenProvider = FutureProvider<AlmacenLocal>((ref) {
  final usuario = ref.watch(sesionProvider.select((s) => s.value?.usuario));
  return AlmacenLocal.abrir(usuario ?? '');
});

final repositorioProvider = FutureProvider<RepositorioVentas>((ref) async {
  final almacen = await ref.watch(almacenProvider.future);
  return RepositorioVentas(ref.watch(ventasServiceProvider), almacen);
});

String _tokenActual(Ref ref) {
  final sesion = ref.watch(sesionProvider).value;
  if (sesion == null) throw StateError('No hay sesión');
  return sesion.token;
}

/// Precio y cuenta vigentes. Sin conexión usa la última que se recibió.
final configuracionProvider = FutureProvider.autoDispose<Configuracion>((ref) async {
  final repositorio = await ref.watch(repositorioProvider.future);
  return repositorio.configuracion(_tokenActual(ref));
});

/// Ventas del vendedor entre dos fechas (AAAA-MM-DD), incluidas las anuladas.
final ventasEntreProvider = FutureProvider.autoDispose.family<List<Venta>, (String, String)>((ref, rango) async {
  final repositorio = await ref.watch(repositorioProvider.future);
  return repositorio.ventasEntre(rango.$1, rango.$2);
});

/// Ventas del vendedor de hoy. Se recalcula al invalidarlo, por ejemplo después de guardar.
final ventasHoyProvider = FutureProvider.autoDispose<List<Venta>>((ref) async {
  final ahora = DateTime.now();
  final fecha = '${ahora.year.toString().padLeft(4, '0')}-'
      '${ahora.month.toString().padLeft(2, '0')}-${ahora.day.toString().padLeft(2, '0')}';
  final repositorio = await ref.watch(repositorioProvider.future);
  return repositorio.ventasEntre(fecha, fecha);
});

/// Avisos para el vendedor: cambios de fila y ventas que el servidor no aceptó.
final avisosProvider = FutureProvider.autoDispose<List<AvisoVenta>>((ref) async {
  final repositorio = await ref.watch(repositorioProvider.future);
  return repositorio.avisos();
});

/// Envía lo pendiente en segundo plano. Nunca se ejecutan dos a la vez.
final sincronizacionProvider = Provider<Sincronizacion>((ref) => Sincronizacion(ref));

class Sincronizacion {
  Sincronizacion(this._ref);

  final Ref _ref;
  bool _enCurso = false;

  Future<void> ejecutar() async {
    if (_enCurso) return;
    _enCurso = true;
    try {
      final sesion = _ref.read(sesionProvider).value;
      if (sesion == null) return;
      final repositorio = await _ref.read(repositorioProvider.future);
      await repositorio.sincronizar(sesion.token);
    } finally {
      _enCurso = false;
      _ref.invalidate(ventasHoyProvider);
      _ref.invalidate(ventasEntreProvider);
      _ref.invalidate(configuracionProvider);
      _ref.invalidate(avisosProvider);
    }
  }
}
