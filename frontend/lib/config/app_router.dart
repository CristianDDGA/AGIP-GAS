import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../controllers/sesion_controller.dart';
import '../pages/cargando_page.dart';
import '../pages/entrar_page.dart';
import '../pages/inicio_page.dart';
import '../pages/vendedor/nueva_venta_page.dart';

/// Rutas de la app. Sin sesión, solo se ve /entrar; con sesión, se entra a /.
final routerProvider = Provider<GoRouter>((ref) {
  final cambios = ValueNotifier<int>(0);
  ref.onDispose(cambios.dispose);
  ref.listen(sesionProvider, (_, _) => cambios.value++);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: cambios,
    redirect: (context, state) {
      final estado = ref.read(sesionProvider);
      if (estado.isLoading) return state.matchedLocation == '/cargando' ? null : '/cargando';
      final sesion = estado.value;
      final yaEnEntrar = state.matchedLocation == '/entrar';
      if (sesion == null) return yaEnEntrar ? null : '/entrar';
      if (yaEnEntrar || state.matchedLocation == '/cargando') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/cargando', builder: (_, _) => const CargandoPage()),
      GoRoute(path: '/entrar', builder: (_, _) => const EntrarPage()),
      GoRoute(path: '/', builder: (_, _) => const InicioPage()),
      GoRoute(path: '/venta/nueva', builder: (_, _) => const NuevaVentaPage()),
    ],
  );
});
