import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/configuracion.dart';
import '../models/venta.dart';
import '../services/ventas_service.dart';
import 'sesion_controller.dart';

final ventasServiceProvider = Provider<VentasService>((ref) => VentasService(ref.watch(apiProvider)));

String _tokenActual(Ref ref) {
  final sesion = ref.watch(sesionProvider).value;
  if (sesion == null) throw StateError('No hay sesión');
  return sesion.token;
}

/// Precio y cuenta vigentes (se piden al abrir las pantallas de venta).
final configuracionProvider = FutureProvider.autoDispose<Configuracion>((ref) {
  return ref.watch(ventasServiceProvider).configuracion(_tokenActual(ref));
});

/// Ventas del vendedor entre dos fechas (AAAA-MM-DD), para contar lo que se imprime.
final ventasEntreProvider = FutureProvider.autoDispose.family<List<Venta>, (String, String)>((ref, rango) {
  return ref.watch(ventasServiceProvider).ventasEntre(_tokenActual(ref), rango.$1, rango.$2);
});

/// Ventas del vendedor de hoy. Se recalcula al invalidarlo, por ejemplo después de guardar.
final ventasHoyProvider = FutureProvider.autoDispose<List<Venta>>((ref) {
  final ahora = DateTime.now();
  final fecha = '${ahora.year.toString().padLeft(4, '0')}-'
      '${ahora.month.toString().padLeft(2, '0')}-${ahora.day.toString().padLeft(2, '0')}';
  return ref.watch(ventasServiceProvider).ventasDelDia(_tokenActual(ref), fecha);
});
