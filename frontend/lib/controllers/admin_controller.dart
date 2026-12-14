import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/configuracion.dart';
import '../services/admin_service.dart';
import 'sesion_controller.dart';

final adminServiceProvider = Provider<AdminService>((ref) => AdminService(ref.watch(apiProvider)));

String _tokenAdmin(Ref ref) {
  final sesion = ref.watch(sesionProvider).value;
  if (sesion == null) throw StateError('No hay sesión');
  return sesion.token;
}

final precioAdminProvider = FutureProvider.autoDispose<int?>((ref) {
  return ref.watch(adminServiceProvider).precioVigente(_tokenAdmin(ref));
});

final cuentaAdminProvider = FutureProvider.autoDispose<CuentaBancaria?>((ref) {
  return ref.watch(adminServiceProvider).cuenta(_tokenAdmin(ref));
});

final vendedoresAdminProvider = FutureProvider.autoDispose<List<VendedorResumen>>((ref) {
  return ref.watch(adminServiceProvider).vendedores(_tokenAdmin(ref));
});

final historialPrecioProvider = FutureProvider.autoDispose<List<PrecioHistorial>>((ref) {
  return ref.watch(adminServiceProvider).historialPrecios(_tokenAdmin(ref));
});
