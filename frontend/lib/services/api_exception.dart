/// Error que devuelve la API o un fallo de red. El mensaje ya está en español.
class ApiException implements Exception {
  const ApiException({required this.codigo, required this.mensaje, this.estado, this.reintentarEn});

  final String codigo;
  final String mensaje;
  final int? estado;
  final int? reintentarEn;

  @override
  String toString() => mensaje;
}
