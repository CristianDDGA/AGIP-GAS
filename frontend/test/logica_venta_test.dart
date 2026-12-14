import 'package:flutter_test/flutter_test.dart';

import 'package:agip_app/models/venta.dart';
import 'package:agip_app/services/ventas_service.dart';
import 'package:agip_app/utils/cedula.dart';
import 'package:agip_app/utils/dinero.dart';

Venta _venta({required int hoja, required int fila, bool anulada = false}) => Venta(
      id: 'x$hoja-$fila',
      vendedorId: 1,
      fechaVenta: '2026-12-14',
      cedula: '1712340007',
      hoja: hoja,
      fila: fila,
      cantidad: 1,
      precioCentavos: 165,
      totalCentavos: 165,
      formaPago: 'Efectivo',
      anulada: anulada,
      requiereRevision: false,
    );

void main() {
  test('cédula válida y no válida (misma regla que la API)', () {
    expect(esCedula('1712340007'), isTrue);
    expect(esCedula('1712345678'), isFalse); // dígito verificador incorrecto
    expect(esCedula('0000000000'), isFalse); // provincia 00
    expect(esCedula('171234000'), isFalse); // 9 dígitos
    expect(esCedula('17123abc07'), isFalse);
  });

  test('montos en centavos a texto', () {
    expect(formatoDolares(165), 'USD 1.65');
    expect(formatoDolares(330), 'USD 3.30');
    expect(formatoDolares(5), 'USD 0.05');
  });

  test('la primera venta del día es hoja 1, fila 1', () {
    final p = siguientePosicion([]);
    expect((p.hoja, p.fila), (1, 1));
  });

  test('la siguiente fila libre de la hoja actual', () {
    final p = siguientePosicion([_venta(hoja: 1, fila: 1), _venta(hoja: 1, fila: 2)]);
    expect((p.hoja, p.fila), (1, 3));
  });

  test('una fila anulada sigue ocupada', () {
    final p = siguientePosicion([_venta(hoja: 1, fila: 1, anulada: true)]);
    expect((p.hoja, p.fila), (1, 2));
  });

  test('con la hoja llena se abre la siguiente', () {
    final ventas = [for (var f = 1; f <= 20; f++) _venta(hoja: 1, fila: f)];
    final p = siguientePosicion(ventas);
    expect((p.hoja, p.fila), (2, 1));
  });
}
