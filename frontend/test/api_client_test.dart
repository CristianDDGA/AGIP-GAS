import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:agip_app/services/api_client.dart';
import 'package:agip_app/services/api_exception.dart';

void main() {
  test('un error de la API se convierte en ApiException con su mensaje', () async {
    final cliente = MockClient((_) async => http.Response(
          jsonEncode({'error': 'no_autenticado', 'mensaje': 'Usuario o clave incorrectos'}),
          401,
          headers: {'content-type': 'application/json'},
        ));
    final api = ApiClient(baseUrl: 'http://api.test/api', cliente: cliente);
    expect(
      () => api.post('/sesion', cuerpo: {'usuario': 'x', 'clave': 'y'}),
      throwsA(isA<ApiException>()
          .having((e) => e.estado, 'estado', 401)
          .having((e) => e.mensaje, 'mensaje', 'Usuario o clave incorrectos')),
    );
  });

  test('una respuesta correcta devuelve el JSON', () async {
    final cliente = MockClient((_) async => http.Response(jsonEncode({'estado': 'ok'}), 200));
    final api = ApiClient(baseUrl: 'http://api.test/api', cliente: cliente);
    expect(await api.get('/salud'), {'estado': 'ok'});
  });

  test('el token va en el encabezado Authorization', () async {
    String? encabezado;
    final cliente = MockClient((peticion) async {
      encabezado = peticion.headers['Authorization'];
      return http.Response('{}', 200);
    });
    final api = ApiClient(baseUrl: 'http://api.test/api', cliente: cliente);
    await api.delete('/sesion', token: 'abc');
    expect(encabezado, 'Bearer abc');
  });
}
