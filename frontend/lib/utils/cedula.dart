/// Cédula ecuatoriana: 10 dígitos, provincia 01-24 (o 30), tercer dígito menor que 6 y dígito
/// verificador correcto (módulo 10). Igual que la API: no consulta al Registro Civil.
bool esCedula(String valor) {
  if (!RegExp(r'^[0-9]{10}$').hasMatch(valor)) return false;
  final digitos = valor.split('').map(int.parse).toList();
  final provincia = int.parse(valor.substring(0, 2));
  if (!((provincia >= 1 && provincia <= 24) || provincia == 30) || digitos[2] >= 6) return false;
  const coeficientes = [2, 1, 2, 1, 2, 1, 2, 1, 2];
  var suma = 0;
  for (var i = 0; i < 9; i++) {
    final producto = digitos[i] * coeficientes[i];
    suma += producto > 9 ? producto - 9 : producto;
  }
  return (10 - suma % 10) % 10 == digitos[9];
}
