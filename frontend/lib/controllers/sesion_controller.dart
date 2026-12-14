import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../models/sesion.dart';
import '../services/api_client.dart';
import '../services/api_exception.dart';
import '../services/auth_service.dart';
import '../services/token_storage.dart';

final apiProvider = Provider<ApiClient>((ref) => ApiClient(baseUrl: apiBaseUrl));
final authServiceProvider = Provider<AuthService>((ref) => AuthService(ref.watch(apiProvider)));
final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

/// Estado de la sesión: null = nadie ha entrado. Al abrir la app se lee la sesión guardada.
final sesionProvider = AsyncNotifierProvider<SesionController, Sesion?>(SesionController.new);

class SesionController extends AsyncNotifier<Sesion?> {
  @override
  Future<Sesion?> build() => ref.read(tokenStorageProvider).leer();

  Future<void> iniciar({required String usuario, required String clave}) async {
    final sesion = await ref.read(authServiceProvider).iniciar(
          usuario: usuario,
          clave: clave,
          dispositivo: _nombreDispositivo(),
        );
    if (kIsWeb && !sesion.esAdmin) {
      // La versión web es solo para el administrador: el vendedor no se queda con sesión aquí.
      try {
        await ref.read(authServiceProvider).cerrar(sesion.token);
      } catch (_) {}
      throw const ApiException(
        codigo: 'solo_administrador',
        mensaje: 'La versión web es solo para el administrador. Los vendedores usan la app del teléfono.',
      );
    }
    await ref.read(tokenStorageProvider).guardar(sesion);
    state = AsyncData(sesion);
  }

  Future<void> cerrar() async {
    final actual = state.value;
    if (actual != null) {
      try {
        await ref.read(authServiceProvider).cerrar(actual.token);
      } catch (_) {
        // Si no hay red, la sesión se borra igual aquí; el servidor la vencerá o se revocará.
      }
    }
    await ref.read(tokenStorageProvider).borrar();
    state = const AsyncData(null);
  }

  String _nombreDispositivo() {
    if (kIsWeb) return 'Navegador';
    try {
      if (Platform.isAndroid) return 'Teléfono Android';
    } catch (_) {}
    return 'Aplicación';
  }
}
