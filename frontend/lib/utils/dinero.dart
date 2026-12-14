/// Montos en centavos (como los guarda la API) a texto para la pantalla: 165 -> "USD 1.65".
String formatoDolares(int centavos) {
  final dolares = centavos ~/ 100;
  final resto = (centavos % 100).toString().padLeft(2, '0');
  return 'USD $dolares.$resto';
}
