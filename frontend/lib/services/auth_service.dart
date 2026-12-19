import '../models/sesion.dart';
import 'api_client.dart';

/// Inicio y cierre de sesión contra la API (`/sesion`).
class AuthService {
  AuthService(this._api);

  final ApiClient _api;

  Future<Sesion> iniciar({
    required String usuario,
    required String clave,
    required String dispositivo,
  }) async {
    final datos = await _api.post('/sesion', cuerpo: {
      'usuario': usuario,
      'clave': clave,
      'dispositivo': dispositivo,
    });
    return Sesion(
      token: datos['token'] as String,
      rol: datos['rol'] as String,
      nombre: datos['nombre'] as String? ?? usuario,
      usuario: usuario.trim().toLowerCase(),
    );
  }

  Future<void> cerrar(String token) async {
    await _api.delete('/sesion', token: token);
  }
}
