import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'api_exception.dart';

/// Cliente HTTP de la API. Todas las respuestas son JSON; los errores llegan como `{error, mensaje}`.
class ApiClient {
  ApiClient({required this.baseUrl, http.Client? cliente}) : _cliente = cliente ?? http.Client();

  final String baseUrl;
  final http.Client _cliente;

  /// Se llama cuando el servidor ya no acepta el token de una petición (401).
  void Function(String token)? alVencerSesion;

  Future<Map<String, dynamic>> get(String ruta, {String? token}) =>
      _enviar('GET', ruta, token: token);

  Future<Map<String, dynamic>> post(String ruta, {Map<String, dynamic>? cuerpo, String? token}) =>
      _enviar('POST', ruta, cuerpo: cuerpo, token: token);

  Future<Map<String, dynamic>> put(String ruta, {Map<String, dynamic>? cuerpo, String? token}) =>
      _enviar('PUT', ruta, cuerpo: cuerpo, token: token);

  Future<Map<String, dynamic>> delete(String ruta, {String? token}) =>
      _enviar('DELETE', ruta, token: token);

  /// Descarga un archivo binario (CSV o PDF) con el token del usuario.
  Future<http.Response> getArchivo(String ruta, {String? token}) async {
    final uri = Uri.parse('$baseUrl$ruta');
    final cabeceras = <String, String>{if (token != null) 'Authorization': 'Bearer $token'};
    try {
      final respuesta = await _cliente.get(uri, headers: cabeceras).timeout(tiempoEsperaApi);
      if (respuesta.statusCode >= 400) _leer(respuesta, token); // lanza el error con su mensaje
      return respuesta;
    } on TimeoutException {
      throw const ApiException(codigo: 'tiempo_agotado', mensaje: 'El servidor tardó demasiado. Intenta de nuevo.');
    } on SocketException {
      throw const ApiException(codigo: 'sin_conexion', mensaje: 'No hay conexión con el servidor.');
    } on http.ClientException {
      throw const ApiException(codigo: 'sin_conexion', mensaje: 'No se pudo conectar con el servidor.');
    }
  }

  /// Envía bytes crudos (la foto del comprobante) con el tipo de contenido indicado.
  Future<Map<String, dynamic>> putBytes(
    String ruta,
    List<int> contenido, {
    required String contentType,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl$ruta');
    final cabeceras = <String, String>{
      'Accept': 'application/json',
      'Content-Type': contentType,
      if (token != null) 'Authorization': 'Bearer $token',
    };
    try {
      final respuesta = await _cliente
          .put(uri, headers: cabeceras, body: contenido)
          .timeout(tiempoEsperaApi);
      return _leer(respuesta, token);
    } on TimeoutException {
      throw const ApiException(codigo: 'tiempo_agotado', mensaje: 'El servidor tardó demasiado. Intenta de nuevo.');
    } on SocketException {
      throw const ApiException(codigo: 'sin_conexion', mensaje: 'No hay conexión con el servidor.');
    } on http.ClientException {
      throw const ApiException(codigo: 'sin_conexion', mensaje: 'No se pudo conectar con el servidor.');
    }
  }

  Future<Map<String, dynamic>> _enviar(
    String metodo,
    String ruta, {
    Map<String, dynamic>? cuerpo,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl$ruta');
    final cabeceras = <String, String>{
      'Accept': 'application/json',
      if (cuerpo != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final codificado = cuerpo == null ? null : jsonEncode(cuerpo);
    try {
      final http.Response respuesta;
      if (metodo == 'GET') {
        respuesta = await _cliente.get(uri, headers: cabeceras).timeout(tiempoEsperaApi);
      } else if (metodo == 'DELETE') {
        respuesta = await _cliente.delete(uri, headers: cabeceras).timeout(tiempoEsperaApi);
      } else if (metodo == 'PUT') {
        respuesta = await _cliente.put(uri, headers: cabeceras, body: codificado).timeout(tiempoEsperaApi);
      } else {
        respuesta = await _cliente
            .post(uri, headers: cabeceras, body: codificado)
            .timeout(tiempoEsperaApi);
      }
      return _leer(respuesta, token);
    } on TimeoutException {
      throw const ApiException(
        codigo: 'tiempo_agotado',
        mensaje: 'El servidor tardó demasiado. Intenta de nuevo en un momento.',
      );
    } on SocketException catch (error) {
      // El detalle técnico (por ejemplo "Failed host lookup") ayuda a saber si falla el DNS, la red o el servidor.
      final detalle = error.osError?.message.isNotEmpty == true ? error.osError!.message : error.message;
      throw ApiException(
        codigo: 'sin_conexion',
        mensaje: 'No hay conexión con el servidor. Revisa tu internet. ($detalle)',
      );
    } on http.ClientException catch (error) {
      throw ApiException(
        codigo: 'sin_conexion',
        mensaje: 'No se pudo conectar con el servidor. (${error.message})',
      );
    }
  }

  Map<String, dynamic> _leer(http.Response respuesta, String? token) {
    Map<String, dynamic> datos = {};
    try {
      final decodificado = jsonDecode(utf8.decode(respuesta.bodyBytes));
      if (decodificado is Map<String, dynamic>) datos = decodificado;
    } on FormatException {
      // respuesta sin JSON: se trata como error genérico más abajo
    }
    if (respuesta.statusCode >= 400) {
      if (respuesta.statusCode == 401 && token != null) alVencerSesion?.call(token);
      final reintentar = int.tryParse(respuesta.headers['retry-after'] ?? '');
      throw ApiException(
        codigo: datos['error'] as String? ?? 'error_interno',
        mensaje: datos['mensaje'] as String? ?? 'No se pudo completar la solicitud.',
        estado: respuesta.statusCode,
        reintentarEn: reintentar,
      );
    }
    return datos;
  }
}
