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
    expect(formatoDolares(165), '\$1.65');
    expect(formatoDolares(330), '\$3.30');
    expect(formatoDolares(5), '\$0.05');
  });

  test('la primera venta del día es hoja 1, fila 1', () {
    final p = siguientePosicion([]);
    expect((p.hoja, p.fila), (1, 1));
  });

  test('la siguiente fila libre de la hoja actual', () {
    final p = siguientePosicion([_venta(hoja: 1, fila: 1), _venta(hoja: 1, fila: 2)]);
    expect((p.hoja, p.fila), (1, 3));
  });

  test('una venta anulada no ocupa lugar en la hoja', () {
    final p = siguientePosicion([_venta(hoja: 1, fila: 1, anulada: true)]);
    expect((p.hoja, p.fila), (1, 1));
  });

  test('despues de anular la fila 2 de 3, la siguiente es la fila 3', () {
    // Al anular la fila 2, la venta de la fila 3 ya quedó en la fila 2 (y la anulada no cuenta).
    final p = siguientePosicion([
      _venta(hoja: 1, fila: 1),
      _venta(hoja: 1, fila: 2),
      _venta(hoja: 1, fila: 2, anulada: true),
    ]);
    expect((p.hoja, p.fila), (1, 3));
  });

  test('con la hoja llena se abre la siguiente', () {
    final ventas = [for (var f = 1; f <= 20; f++) _venta(hoja: 1, fila: f)];
    final p = siguientePosicion(ventas);
    expect((p.hoja, p.fila), (2, 1));
  });

  test('una cédula que ya tiene fila hoy usa esa misma fila', () {
    final ventas = [_ventaDe('1712340007', 1), _ventaDe('1500124100', 2)];
    final p = posicionParaCedula(ventas, '1500124100');
    expect((p.hoja, p.fila), (1, 2));
  });

  test('una cédula nueva va en la siguiente fila libre', () {
    final ventas = [_ventaDe('1712340007', 1), _ventaDe('1500124100', 2)];
    final p = posicionParaCedula(ventas, '1550007999');
    expect((p.hoja, p.fila), (1, 3));
  });

  test('si la compra de la cédula está anulada, ya no tiene fila', () {
    final p = posicionParaCedula([_ventaDe('1500124100', 1, anulada: true)], '1500124100');
    expect((p.hoja, p.fila), (1, 1));
  });

  test('las compras de una misma cédula forman una sola línea con los tanques sumados', () {
    final lineas = agruparLineas([
      _ventaDe('1500124100', 2, cantidad: 2),
      _ventaDe('1500124100', 2, cantidad: 1, forma: 'Transferencia'),
      _ventaDe('1550007999', 1, cantidad: 3),
    ]);
    expect(lineas.length, 2);
    expect((lineas[0].fila, lineas[0].cedula, lineas[0].cantidad), (1, '1550007999', 3));
    expect((lineas[1].fila, lineas[1].cedula, lineas[1].cantidad), (2, '1500124100', 3));
    expect(lineas[1].totalCentavos, 495);
    expect(lineas[1].unitarioCentavos, 165);
    expect(lineas[1].formasPago, 'Efectivo + Transferencia');
  });

  test('las ventas anuladas no entran en ninguna línea', () {
    final lineas = agruparLineas([_ventaDe('1500124100', 1, anulada: true)]);
    expect(lineas, isEmpty);
  });
}

Venta _ventaDe(String cedula, int fila, {int cantidad = 1, String forma = 'Efectivo', bool anulada = false}) => Venta(
      id: '$cedula-$fila-$cantidad-$forma',
      vendedorId: 1,
      fechaVenta: '2026-12-14',
      cedula: cedula,
      hoja: 1,
      fila: fila,
      cantidad: cantidad,
      precioCentavos: 165,
      totalCentavos: 165 * cantidad,
      formaPago: forma,
      anulada: anulada,
      requiereRevision: false,
    );
