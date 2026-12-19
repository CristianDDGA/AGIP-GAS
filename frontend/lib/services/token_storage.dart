import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/sesion.dart';

/// Guarda la sesión en el almacén seguro del dispositivo (Android Keystore) o del navegador.
class TokenStorage {
  TokenStorage({FlutterSecureStorage? almacen}) : _almacen = almacen ?? const FlutterSecureStorage();

  final FlutterSecureStorage _almacen;

  static const _claveToken = 'sesion.token';
  static const _claveRol = 'sesion.rol';
  static const _claveNombre = 'sesion.nombre';
  static const _claveUsuario = 'sesion.usuario';

  Future<void> guardar(Sesion sesion) async {
    await _almacen.write(key: _claveToken, value: sesion.token);
    await _almacen.write(key: _claveRol, value: sesion.rol);
    await _almacen.write(key: _claveNombre, value: sesion.nombre);
    await _almacen.write(key: _claveUsuario, value: sesion.usuario);
  }

  Future<Sesion?> leer() async {
    final token = await _almacen.read(key: _claveToken);
    final rol = await _almacen.read(key: _claveRol);
    final nombre = await _almacen.read(key: _claveNombre);
    if (token == null || rol == null || nombre == null) return null;
    final usuario = await _almacen.read(key: _claveUsuario) ?? '';
    return Sesion(token: token, rol: rol, nombre: nombre, usuario: usuario);
  }

  Future<void> borrar() async {
    await _almacen.delete(key: _claveToken);
    await _almacen.delete(key: _claveRol);
    await _almacen.delete(key: _claveNombre);
    await _almacen.delete(key: _claveUsuario);
  }
}
